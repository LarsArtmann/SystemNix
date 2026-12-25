#!/usr/bin/env bash
# @description Wakes the television and opens the dashboard in its second browser
# shellcheck shell=bash

function usage() {
    cat <<'USAGE'
television-open: wake the television and open the dashboard in its second browser

  --host <address>     the television (default: its host record, baked in by the tree)
  --identity <file>    a key whose public half may enter (default: ~/.ssh/id_ed25519)
  --target <url>       what the browser opens (default: the dashboard the boot hook opens at a boot)
  --timeout <seconds>  how long to wait for the set to answer after a wake (default: 60)
  --no-wake            the set is awake: ask for the page only
  -h, --help           this text

A wake is six magic packets (the standard wake-on-LAN frame) to both broadcast addresses and both ports the set
listens on, as the "Turn on TV" tile of Home Assistant sends them. The set then proves its host key against the
fingerprint in the tree before anything else is sent, as television-apply does. Opening the page takes the screen
of the set: whatever it showed is left for the browser.
USAGE
}

function die() {
    printf 'television-open: %s\n' "$*" >&2
    exit 1
}

host="${TELEVISION_HOST:-}"
identity="${HOME}/.ssh/id_ed25519"
target="${TELEVISION_TARGET:-}"
timeout_seconds=60
wake=1
while [[ $# -gt 0 ]]; do
    case "$1" in
        --host)
            host="$2"
            shift 2
            ;;
        --identity)
            identity="$2"
            shift 2
            ;;
        --target)
            target="$2"
            shift 2
            ;;
        --timeout)
            [[ ${2:-} =~ ^[0-9]+$ ]] || die "--timeout needs a number of seconds"
            timeout_seconds="$2"
            shift 2
            ;;
        --no-wake)
            wake=0
            shift
            ;;
        -h | --help)
            usage
            exit 0
            ;;
        *)
            die "unknown argument: $1 (try --help)"
            ;;
    esac
done
[[ -n $host ]] || die "--host is required (try --help)"
[[ -n $target ]] || die "--target is required (try --help)"
[[ -r $identity ]] || die "cannot read the key $identity"
mac="${TELEVISION_MAC:-}"
[[ -n $mac ]] || die "the tree names no hardware address of the television"

files="${TELEVISION_FILES:-$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../share/television}"
[[ -r $files/host-key.sha256 ]] || die "missing files beside the script: $files"

if (( wake )); then
    # The frame is six bytes of 255 and the hardware address sixteen times. Bash writes a datagram per write on a
    # /dev/udp path, so every line of the loop is one packet.
    IFS=: read -r first second third fourth fifth sixth <<< "$mac"
    frame="$(printf '\xff\xff\xff\xff\xff\xff')"
    for _ in {1..16}; do
        frame+="$(printf '%b' "\\x$first\\x$second\\x$third\\x$fourth\\x$fifth\\x$sixth")"
    done
    lan_broadcast="${TELEVISION_LAN_BROADCAST:-}"
    for address in 255.255.255.255 $lan_broadcast; do
        for port in 9 7; do
            printf '%s' "$frame" > "/dev/udp/$address/$port" 2> /dev/null || true
        done
    done
    printf 'sent six magic packets to %s\n' "$mac"
fi

work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
waited=0
until ssh-keyscan -T 4 -t ed25519 "$host" > "$work/known_hosts" 2> /dev/null; do
    (( waited >= timeout_seconds )) && die "no SSH answer from $host after $waited s: the set is off or not on the network"
    sleep 2
    waited=$((waited + 2))
done
(( waited > 0 )) && printf 'the set answered after %s s\n' "$waited"
presented="$(ssh-keygen -lf "$work/known_hosts" -E sha256 | awk 'NR == 1 {print $2}')"
expected="$(tr -d ' \t\n' < "$files/host-key.sha256")"
[[ -n $presented ]] || die "the key scan of $host gave no key"
[[ $presented == "$expected" ]] || die "$host presents host key $presented, the tree says $expected: nothing was sent"
ssh_options=(-i "$identity" -o "UserKnownHostsFile=$work/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=10 -o LogLevel=ERROR)
# luna-send prints what the set answers only on a terminal, so this one asks for a pseudo-terminal and reads it.
ssh "${ssh_options[@]}" -tt "root@$host" "luna-send -n 1 luna://com.webos.applicationManager/launch '{\"id\":\"io.github.sarahahzub.chromium\",\"params\":{\"target\":\"$target\"}}' > /dev/null 2>&1; sleep 3; luna-send -n 1 -f luna://com.webos.applicationManager/running '{}'" < /dev/null |
    tr -d '\r' > "$work/running" 2> /dev/null
if grep -q '"id":"io.github.sarahahzub.chromium"' "$work/running"; then
    printf 'WebOS Chromium is running on %s with %s\n' "$host" "$target"
else
    die "asked $host to open $target in WebOS Chromium, and the set does not list that browser as running"
fi
