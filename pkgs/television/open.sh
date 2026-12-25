#!/usr/bin/env bash
# @description Wakes the television, opens the dashboard in its second browser, and reads what that browser shows
# shellcheck shell=bash

function usage() {
    cat <<'USAGE'
television-open: wake the television and open the dashboard in its second browser

  --host <address>     the television (default: its host record, baked in by the tree)
  --identity <file>    a key whose public half may enter (default: ~/.ssh/id_ed25519)
  --target <url>       what the browser opens (default: the dashboard the boot hook opens at a boot)
  --timeout <seconds>  how long to wait for the set to answer after a wake (default: 60)
  --no-wake            the set is awake: ask for the page only
  --shot <file.jpg>    write a picture of what the browser shows after that
  --text               print the text of the page the browser shows after that
  --no-open            read only (--shot, --text): ask for no page
  -h, --help           this text

A wake is four magic packets (the standard wake-on-LAN frame, sent by wol) to both broadcast addresses and both
ports the set listens on, as the "Turn on TV" tile of Home Assistant sends them. The set then proves its host key against the
fingerprint in the tree before anything else is sent, as television-apply does. Opening the page takes the screen
of the set: whatever it showed is left for the browser. A reading (--shot, --text) forwards the debugging port of
the browser to a port of this host's loopback for the run alone, after the same proof of the host key, and asks the
browser's protocol: the port answers nothing until the browser runs.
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
open=1
text=0
shot=""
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
        --no-open)
            open=0
            shift
            ;;
        --text)
            text=1
            shift
            ;;
        --shot)
            [[ -n ${2:-} ]] || die "--shot needs the name of a file"
            shot="$2"
            shift 2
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
if (( open )); then
    [[ -n $target ]] || die "--target is required (try --help)"
fi
[[ -r $identity ]] || die "cannot read the key $identity"
if (( wake )); then
    mac="${TELEVISION_MAC:-}"
    [[ -n $mac ]] || die "the tree names no hardware address of the television"
fi
[[ -r $files/read-page.py ]] || [[ $text == 0 && -z $shot ]] || die "missing files beside the script: $files"

files="${TELEVISION_FILES:-$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../share/television}"
[[ -r $files/host-key.sha256 ]] || die "missing files beside the script: $files"

files="${TELEVISION_FILES:-$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../share/television}"
if (( wake )); then
    # A datagram to a broadcast address needs a socket that may broadcast: bash cannot make one (its /dev/udp
    # answers "Permission denied"), wol can. A packet that could not be sent is counted and said.
    sent=0
    for address in 255.255.255.255 ${TELEVISION_LAN_BROADCAST:-}; do
        for port in 9 7; do
            if wol -i "$address" -p "$port" "$mac" > /dev/null 2>&1; then
                sent=$((sent + 1))
            fi
        done
    done
    printf 'sent %s of 4 magic packets to %s\n' "$sent" "$mac"
fi

[[ -r $files/host-key.sha256 ]] || die "missing files beside the script: $files"

work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
SECONDS=0
until ssh-keyscan -T 4 -t ed25519 "$host" > "$work/known_hosts" 2> /dev/null; do
    (( SECONDS >= timeout_seconds )) && die "no SSH answer from $host after $SECONDS s: the set is off or not on the network"
    sleep 2
done
(( SECONDS > 1 )) && printf 'the set answered after %s s\n' "$SECONDS"
presented="$(ssh-keygen -lf "$work/known_hosts" -E sha256 | awk 'NR == 1 {print $2}')"
expected="$(tr -d ' \t\n' < "$files/host-key.sha256")"
[[ -n $presented ]] || die "the key scan of $host gave no key"
[[ $presented == "$expected" ]] || die "$host presents host key $presented, the tree says $expected: nothing was sent"
ssh_options=(-i "$identity" -o "UserKnownHostsFile=$work/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=10 -o LogLevel=ERROR)
# luna-send prints what the set answers only on a terminal, so this one asks for a pseudo-terminal and reads it.
# The application manager answers an ask at once, also one it drops: a set that has just woken lists no browser for
# some seconds. So the list is read again until the browser is in it (forty seconds), and each round asks once more.
if (( open )); then
    browser=io.github.sarahahzub.chromium
    SECONDS=0
    until
        ssh "${ssh_options[@]}" -tt "root@$host" "luna-send -n 1 luna://com.webos.applicationManager/launch '{\"id\":\"$browser\",\"params\":{\"target\":\"$target\"}}' > /dev/null 2>&1; sleep 3; luna-send -n 1 -f luna://com.webos.applicationManager/running '{}'" < /dev/null |
            tr -d ' \r' > "$work/running" 2> /dev/null
        grep -q "\"id\":\"$browser\"" "$work/running"
    do
        (( SECONDS < 40 )) || die "asked $host for $target in WebOS Chromium, and after $SECONDS s the set does not list that browser as running: read /tmp/$browser/browser.log on the set"
        sleep 3
    done
    printf 'WebOS Chromium is running on %s and was asked for %s\n' "$host" "$target"
fi

if (( text )) || [[ -n $shot ]]; then
    # The debugging port of the browser answers on the loopback of the set alone: one forwarding carries it to a
    # port of this host that nothing holds, for this run alone. A port that can be connected to is one something
    # holds (bash's /dev/tcp makes the connection, real bash only: this script runs under it).
    port=""
    for candidate in 19229 29229 39229 49229; do
        if ! (exec 3<>"/dev/tcp/127.0.0.1/$candidate") 2> /dev/null; then
            port=$candidate
            break
        fi
    done
    [[ -n $port ]] || die "no free port of the loopback for the forwarding"
    ssh "${ssh_options[@]}" -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=20 \
        -L "127.0.0.1/$port:127.0.0.1:9222" "root@$host" < /dev/null &
    forward=$!
    trap 'kill "$forward" 2> /dev/null; rm -rf -- "$work"' EXIT
    SECONDS=0
    until (exec 3<>"/dev/tcp/127.0.0.1/$port") 2> /dev/null; do
        kill -0 "$forward" 2> /dev/null || die "the forwarding of the debugging port ended at once"
        (( SECONDS < 20 )) || die "the forwarding of the debugging port did not come up in $SECONDS s"
        sleep 1
    done
    if (( text )); then
        python "$files/read-page.py" "$port" text
    fi
    if [[ -n $shot ]]; then
        python "$files/read-page.py" "$port" shot "$shot"
    fi
fi
