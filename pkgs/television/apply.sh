#!/usr/bin/env bash
# @description Puts SystemNix's files on the rooted television and reads every one of them back
# shellcheck shell=bash

function usage() {
  cat <<'USAGE'
television-apply: the rooted television, as SystemNix declares it

  --host <address>    the television (default: its host record, baked in by the tree)
  --identity <file>   a key whose public half may enter; repeatable (default: ~/.ssh/id_ed25519)
  --check             compare only: write nothing, exit 1 on any difference
  -h, --help          this text

It puts the boot hook, the dnsblockd certificate, the public keys, the login profile, the hwid CLI and btop on the
television, asks the Homebrew Channel to keep LG's updates blocked, starts the hook the way the boot does
(BusyBox's run-parts) and reads each of them back, with the proof that the hook ran since the kernel of the
television started and with the entry of the certificate authority in the database of the set's browser (where
the browser decides). The key file on the television holds exactly the keys named here: one given by hand is
replaced. The hwid CLI runs on the set alone: the line it prints is the set's fingerprint, a note and not a
comparison. btop runs through a launcher in the set's PATH (/home/root/.local/bin/btop) that gives it the locale
the set lacks; the login profile (/home/root/.profile) puts that directory on the PATH of the set's login shell.
USAGE
}

function die() {
  printf 'television-apply: %s\n' "$*" >&2
  exit 1
}

host="${TELEVISION_HOST:-}"
identities=()
mode=apply
while [[ $# -gt 0 ]]; do
  case "$1" in
  --host)
    [[ $# -ge 2 ]] || die "--host needs an address"
    host="$2"
    shift 2
    ;;
  --identity)
    [[ $# -ge 2 ]] || die "--identity needs a file"
    identities+=("$2")
    shift 2
    ;;
  --check)
    mode=check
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
[[ -n "$host" ]] || die "--host is required (try --help)"
((${#identities[@]} > 0)) || identities=("${HOME}/.ssh/id_ed25519")

files="${TELEVISION_FILES:-$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../share/television}"
[[ -r $files/50-systemnix && -r $files/dnsblockd-ca.pem && -r $files/host-key.sha256 && -r $files/install-browser.sh && -r $files/btop-run && -r $files/profile ]] || die "missing files beside the script: $files"
# The second browser's package (pkgs/television.nix, `browserPackage`): there when the tree pins one.
browser_version='@browserVersion@'
browser_ipk=""
if [[ -e $files/browser.ipk ]]; then browser_ipk="$files/browser.ipk"; fi
# The `hwid` CLI of the set (pkgs/television.nix, `hwidArmv7lStatic`): there when the tree carries one.
hwid_file=""
if [[ -e $files/hwid ]]; then hwid_file="$files/hwid"; fi
# The `btop` of the set (pkgs/television.nix, `btopArmv7lStatic`): there when the tree carries one; the launcher
# in the set's PATH goes with it.
btop_file=""
if [[ -e $files/btop ]]; then btop_file="$files/btop"; fi
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
: >"$work/authorized_keys"
for identity in "${identities[@]}"; do
  [[ -r $identity && -r ${identity}.pub ]] || die "cannot read the key $identity and its .pub file"
  [[ -s ${identity}.pub ]] || die "${identity}.pub is empty"
  tr -d '\n' <"${identity}.pub" >>"$work/authorized_keys"
  printf '\n' >>"$work/authorized_keys"
done

# The television proves its identity before anything is sent: the host key it presents against the fingerprint in the tree.
if ! ssh-keyscan -T 6 -t ed25519 "$host" >"$work/known_hosts" 2>/dev/null; then
  die "no SSH answer from $host"
fi
presented="$(ssh-keygen -lf "$work/known_hosts" -E sha256 | awk '{print $2}')"
expected="$(tr -d ' \t\n' <"$files/host-key.sha256")"
[[ -n $presented ]] || die "the key scan of $host gave no key"
[[ $presented == "$expected" ]] || die "$host presents host key $presented, the tree says $expected: nothing was sent"

ssh_options=(-i "$identity" -o "UserKnownHostsFile=$work/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=10 -o LogLevel=ERROR)

function on_television() {
  # The words are meant to expand here: the arguments are formed on this host and sent as they are.
  # A session that does not end well is named with the words that were sent: before 2026-12-26 the script ended on
  # the exit code of the session alone, and a write that could not land on the set read as silence.
  local status=0
  # shellcheck disable=SC2029
  ssh "${ssh_options[@]}" "root@$host" "$@" || status=$?
  if ((status != 0)); then
    printf 'television-apply: the set did not run this, exit status %s: %s\n' "$status" "$*" >&2
    return "$status"
  fi
}

function on_television_with_a_terminal() {
  # luna-send prints what the set answers only on a terminal, so this one asks for a pseudo-terminal and reads
  # it, without the spaces and the line ends of the terminal.
  # shellcheck disable=SC2029
  ssh -tt "${ssh_options[@]}" "root@$host" "$@" </dev/null 2>/dev/null | tr -d ' \r'
}

function read_state() {
  # One "name value" line per fact, read on the television.
  on_television 'sh -s' <<'REMOTE'
hook_sha=$(sha256sum /var/lib/webosbrew/init.d/50-systemnix 2>/dev/null | cut -c1-64)
ca_sha=$(sha256sum /var/lib/webosbrew/systemnix/dnsblockd-ca.pem 2>/dev/null | cut -c1-64)
stamp=$(cat /var/lib/webosbrew/systemnix-boot-stamp 2>/dev/null)
shebang=$(head -n 1 /var/lib/webosbrew/init.d/50-systemnix 2>/dev/null)
ran_uptime=$(cat /tmp/systemnix-hook-ran 2>/dev/null)
uptime=$(cut -d. -f1 /proc/uptime)
rules=$(iptables -S 2>/dev/null | grep -c -E '^-A SYSTEMNIX')
telnet_rule=$(iptables -S SYSTEMNIX_IN 2>/dev/null | grep -c -E -- "^-A SYSTEMNIX_IN ! -s @ownerBox@/32 -p tcp -m tcp --dport 23 -j DROP\$")
dns_rule=$(iptables -S SYSTEMNIX_OUT 2>/dev/null | grep -c -E -- '-d @dns@/32 -j RETURN')
dropbear=$(pidof dropbear 2>/dev/null | wc -w)
insecure=0
for pid in $(pidof dropbear 2>/dev/null); do
    tr '\000' ' ' < "/proc/$pid/cmdline" 2>/dev/null | grep -q ' -s ' || insecure=$((insecure + 1))
done
# The browser decides through its own NSS database (pkgs/television/README.md, "Where the browser's trust lives").
nssdb=/mnt/lg/cache/webbrowser/chrome/nssdb
if [ ! -f "$nssdb/cert9.db" ]; then
    browser_ca=no-database
else
    browser_ca=$(certutil -L -a -d "sql:$nssdb" -n dnsblockd-CA 2>/dev/null | openssl x509 -noout -fingerprint -sha256 2>/dev/null)
    [ -n "$browser_ca" ] || browser_ca=missing
fi
# WebOS Chromium, the second browser: its store under its data directory, the flags file its launcher reads at
# every start (in the app's directory: it lasts over a restart of the set, and an update of the app removes it) and
# the version it is installed at.
browser2=/media/developer/apps/usr/palm/applications/io.github.sarahahzub.chromium
browser2_version=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$browser2/appinfo.json" 2>/dev/null | head -n 1)
[ -n "$browser2_version" ] || browser2_version=none
if [ ! -d "$browser2/data" ]; then
    browser2_ca=no-browser
elif [ ! -f "$browser2/data/.pki/nssdb/cert9.db" ]; then
    browser2_ca=no-database
else
    browser2_ca=$(certutil -L -a -d "sql:$browser2/data/.pki/nssdb" -n dnsblockd-CA 2>/dev/null | openssl x509 -noout -fingerprint -sha256 2>/dev/null)
    [ -n "$browser2_ca" ] || browser2_ca=missing
fi
browser2_flags=$(tr '\n' ' ' < "$browser2/browser.flags" 2>/dev/null | sed 's/ *$//')
[ -n "$browser2_flags" ] || browser2_flags=none
if test -e /var/luna/preferences/webosbrew_block_updates; then updates=blocked; else updates=allowed; fi
update_hosts=$(grep -c lge.com /etc/hosts 2>/dev/null)
key_sha=$(sha256sum /home/root/.ssh/authorized_keys 2>/dev/null | cut -c1-64)
hwid_sha=$(sha256sum /var/lib/webosbrew/systemnix/hwid 2>/dev/null | cut -c1-64)
[ -n "$hwid_sha" ] || hwid_sha=none
btop_sha=$(sha256sum /var/lib/webosbrew/systemnix/btop 2>/dev/null | cut -c1-64)
[ -n "$btop_sha" ] || btop_sha=none
btop_run_sha=$(sha256sum /home/root/.local/bin/btop 2>/dev/null | cut -c1-64)
[ -n "$btop_run_sha" ] || btop_run_sha=none
profile_sha=$(sha256sum /home/root/.profile 2>/dev/null | cut -c1-64)
[ -n "$profile_sha" ] || profile_sha=none
hwid_path=$(readlink /home/root/.local/bin/hwid 2>/dev/null)
[ -n "$hwid_path" ] || hwid_path=none
arch=$(uname -m)
printf 'hook %s\nca %s\nstamp %s\nshebang %s\nran_uptime %s\nuptime %s\nrules %s\ntelnet_rule %s\ndns_rule %s\ndropbear %s\ninsecure %s\nbrowser_ca %s\nupdates %s\nupdate_hosts %s\nkeys %s\nbrowser2_ca %s\nbrowser2_flags %s\nbrowser2_version %s\nhwid %s\nhwid_path %s\nbtop %s\nbtop_run %s\nprofile %s\narch %s\n' \
    "$hook_sha" "$ca_sha" "$stamp" "$shebang" "$ran_uptime" "$uptime" "$rules" "$telnet_rule" "$dns_rule" "$dropbear" "$insecure" "$browser_ca" "$updates" "$update_hosts" "$key_sha" "$browser2_ca" "$browser2_flags" "$browser2_version" \
    "$hwid_sha" "$hwid_path" "$btop_sha" "$btop_run_sha" "$profile_sha" "$arch"
REMOTE
}

declare -A state=()
differences=0

function load_state() {
  local line lines
  state=()
  # A set that cannot be read is named as that. It is not twenty facts that read as missing.
  lines="$(read_state)" || die "the set could not be read over ssh"
  while read -r line; do
    state["${line%% *}"]="${line#* }"
  done <<<"$lines"
}

function expect() {
  # expect <name> <wanted>: one fact of the television against what this tree carries.
  local got="${state[$1]-<not read>}"
  if [[ $got == "$2" ]]; then
    printf 'ok    %-13s %s\n' "$1" "$got"
  else
    printf 'DIFF  %-13s television: %s, tree: %s\n' "$1" "$got" "$2"
    differences=1
  fi
}

function expect_at_least() {
  # expect_at_least <name> <minimum>: a count that may grow.
  local got="${state[$1]-<not read>}"
  if [[ $got =~ ^[0-9]+$ ]] && ((got >= $2)); then
    printf 'ok    %-13s %s\n' "$1" "$got"
  else
    printf 'DIFF  %-13s television: %s, tree: at least %s\n' "$1" "$got" "$2"
    differences=1
  fi
}

function ran_this_boot() {
  # The proof of the boot, read on the television: /tmp is empty at every boot, so the file the hook writes there
  # exists only after a run since the kernel started, and its content is how old the kernel was then (the set's
  # clock can be hours behind at a boot, so wall-clock times prove nothing). "before" is a reading before this
  # script acts (never a difference); "check" is the comparison.
  local ran="${state[ran_uptime]-}" now="${state[uptime]-}"
  if [[ ! $ran =~ ^[0-9]+$ ]]; then
    if [[ $1 == check ]]; then
      printf 'DIFF  %-13s the hook did not run since the kernel started (up %s s now)\n' "ran this boot" "${now:-?}"
      differences=1
    else
      printf 'before %-13s the hook did not run since the kernel started (up %s s now)\n' "ran this boot" "${now:-?}"
    fi
  elif ((ran <= 300)); then
    printf 'ok    %-13s at boot, %s s after the kernel started\n' "ran this boot" "$ran"
  else
    printf 'ok    %-13s %s s after the kernel started (by hand or from evo-x2, not at boot)\n' "ran this boot" "$ran"
  fi
}

function check_bundle() {
  # The two-places-one-CA rule, read at apply time: this host's dnsblockd authority against the one the tree carries.
  local bundle=/etc/ssl/certs/ca-certificates.crt pem subject theirs ours found=0
  if [[ ! -r $bundle ]]; then
    printf 'note  this host has no trust bundle at %s: nothing to compare\n' "$bundle"
    return 0
  fi
  awk -v dir="$work" '/^-----BEGIN (TRUSTED )?CERTIFICATE-----/ { n += 1; out = dir "/cert-" n ".pem" } n { print > out }' "$bundle"
  for pem in "$work"/cert-*.pem; do
    subject="$(openssl x509 -noout -subject -in "$pem" 2>/dev/null || true)"
    [[ $subject == *"CN = dnsblockd-CA"* || $subject == *"CN=dnsblockd-CA"* ]] || continue
    found=1
    theirs="$(openssl x509 -noout -fingerprint -sha256 -in "$pem" | sed 's/^.*=//')"
    ours="$(openssl x509 -noout -fingerprint -sha256 -in "$files/dnsblockd-ca.pem" | sed 's/^.*=//')"
    [[ $theirs == "$ours" ]] || die "this host's dnsblockd authority differs from pkgs/television/dnsblockd-ca.pem: the tree must follow the rotation first"
  done
  if ((found)); then
    printf 'ok    %-13s this host trusts the authority the tree carries\n' "certificate"
  else
    printf 'note  %-13s this host does not trust a dnsblockd authority: not compared\n' "certificate"
  fi
}

function fingerprint() {
  # The line of a fingerprint as the openssl of the set prints it, without its label. The label is the tool's
  # spelling, not the set's answer: "SHA256 Fingerprint=" up to OpenSSL 3.4, "sha256 Fingerprint=" from 3.5 on (read
  # in the stand-in test of 2026-12-26), the bytes the same.
  local value="${1-}"
  printf '%s\n' "${value#*[Ff]ingerprint=}"
}

function browser_trust() {
  # The entry of the authority in the database of the set's browser against the certificate this tree carries.
  # A set whose browser made no database yet is no difference: the hook adds the entry at its next run.
  local got="${state[browser_ca]-<not read>}" want
  want="$(openssl x509 -noout -fingerprint -sha256 -in "$files/dnsblockd-ca.pem" 2>/dev/null | sed 's/^.*=//')"
  case "$(fingerprint "$got")" in
  "$want")
    printf 'ok    %-13s the browser of the set trusts the authority the tree carries\n' "browser ca"
    ;;
  no-database)
    printf 'note  %-13s the browser of the set has no database yet: the hook adds the entry after its first start\n' "browser ca"
    ;;
  missing)
    printf 'DIFF  %-13s the browser of the set does not trust dnsblockd-CA: its database has no such entry\n' "browser ca"
    differences=1
    ;;
  *)
    printf 'DIFF  %-13s television: %s, tree: %s\n' "browser ca" "$(fingerprint "$got")" "$want"
    differences=1
    ;;
  esac
}

browser_was_running=0
function install_browser() {
  # The package of the second browser is copied whole and checked by its hash on the television, and the set's own
  # service installs it when the version there is another one (pkgs/television/install-browser.sh). The hook that
  # runs next makes the store and the flags an installation may lack: an install can empty the directory of its data.
  # An update closes the app, so whether the set lists the browser as running is read first (the list of its
  # application manager, on a terminal: without one luna-send prints nothing): a browser that ran is asked for
  # the dashboard again below, once the hook has made what the new installation lacks.
  [[ -n $browser_ipk && ${state[browser2_version]-} != "$browser_version" ]] || return 0
  case "$(on_television_with_a_terminal "luna-send -n 1 -f luna://com.webos.applicationManager/running '{}'")" in
  *'"id":"io.github.sarahahzub.chromium"'*) browser_was_running=1 ;;
  esac
  local remote=/media/developer/systemnix-chromium.ipk sum
  sum="$(sha256sum "$browser_ipk" | cut -c1-64)"
  on_television "cat > $remote" <"$browser_ipk"
  [[ $(on_television "sha256sum $remote | cut -c1-64") == "$sum" ]] || die "the package did not arrive whole on $host"
  on_television "sh -s $remote $browser_version" <"$files/install-browser.sh" || die "WebOS Chromium $browser_version was not installed on $host"
  on_television "rm -f $remote"
}

function second_browser() {
  # WebOS Chromium (io.github.sarahahzub.chromium), the browser that is not LG's: its store against the certificate
  # this tree carries, and the flags file of its launcher against the line the hook writes (pkgs/television/50-systemnix,
  # the block after the first browser's). A set without that browser is no difference. The file sits in the
  # app's directory and is gone after an update of the app until the hook runs: that is a difference, the same as
  # an entry that is missing.
  local got="${state[browser2_ca]-<not read>}" flags_got="${state[browser2_flags]-<not read>}" want flags_want
  want="$(openssl x509 -noout -fingerprint -sha256 -in "$files/dnsblockd-ca.pem" 2>/dev/null | sed 's/^.*=//')"
  flags_want="--neva-certificates-path=/media/developer/apps/usr/palm/applications/io.github.sarahahzub.chromium/data/.pki/nssdb @browserFlags@"
  flags_want="${flags_want% }"
  case "$(fingerprint "$got")" in
  "$want")
    printf 'ok    %-13s WebOS Chromium trusts the authority the tree carries\n' "browser2 ca"
    ;;
  no-browser)
    printf 'note  %-13s WebOS Chromium is not installed: nothing to keep\n' "browser2 ca"
    ;;
  no-database)
    printf 'DIFF  %-13s WebOS Chromium has no certificate store: the hook makes it at its next run\n' "browser2 ca"
    differences=1
    ;;
  missing)
    printf 'DIFF  %-13s WebOS Chromium does not trust dnsblockd-CA: its store has no such entry\n' "browser2 ca"
    differences=1
    ;;
  *)
    printf 'DIFF  %-13s television: %s, tree: %s\n' "browser2 ca" "$(fingerprint "$got")" "$want"
    differences=1
    ;;
  esac
  case "$flags_got" in
  "$flags_want")
    printf 'ok    %-13s WebOS Chromium starts with the flags the tree carries\n' "browser2 flags"
    ;;
  none)
    if [[ ${state[browser2_ca]-} == no-browser ]]; then
      printf 'note  %-13s WebOS Chromium is not installed: no flags to keep\n' "browser2 flags"
    else
      printf 'DIFF  %-13s the flags file of the launcher is missing from the directory of the app (an update of the app removes it): the hook writes it at its next run\n' "browser2 flags"
      differences=1
    fi
    ;;
  *)
    printf 'DIFF  %-13s television: %s, tree: %s\n' "browser2 flags" "$flags_got" "$flags_want"
    differences=1
    ;;
  esac
  local version="${state[browser2_version]-<not read>}"
  if [[ $version == "$browser_version" || -z $browser_ipk ]]; then
    printf 'ok    %-13s WebOS Chromium %s\n' "browser2 version" "$version"
  elif [[ $version == none ]]; then
    printf 'DIFF  %-13s WebOS Chromium is not installed and the tree pins %s: the watch installs it\n' "browser2 version" "$browser_version"
    differences=1
  else
    printf 'DIFF  %-13s television: %s, tree: %s: the watch installs the pinned package\n' "browser2 version" "$version" "$browser_version"
    differences=1
  fi
}

if [[ $mode == apply ]]; then
  check_bundle
  load_state
  stamp_before="${state[stamp]-}"
  ran_this_boot before
  install_browser

  on_television 'mkdir -p /var/lib/webosbrew/systemnix /var/lib/webosbrew/init.d /home/root/.ssh && chmod 700 /home/root/.ssh'
  on_television 'cat > /var/lib/webosbrew/systemnix/dnsblockd-ca.pem && chmod 644 /var/lib/webosbrew/systemnix/dnsblockd-ca.pem' <"$files/dnsblockd-ca.pem"
  # The hwid CLI beside the certificate, where the tree carries one. A tree that carries none leaves the file of the
  # set alone (the hardware-identity input of a lock may be older than the output): it is named below, not removed.
  if [[ -n $hwid_file ]]; then
    on_television 'cat > /var/lib/webosbrew/systemnix/hwid && chmod 755 /var/lib/webosbrew/systemnix/hwid' <"$hwid_file"
    on_television 'mkdir -p /home/root/.local/bin && ln -sf /var/lib/webosbrew/systemnix/hwid /home/root/.local/bin/hwid'
  fi
  if [[ -n $btop_file ]]; then
    on_television 'cat > /var/lib/webosbrew/systemnix/btop && chmod 755 /var/lib/webosbrew/systemnix/btop' <"$btop_file"
    on_television 'mkdir -p /home/root/.local/bin && cat > /home/root/.local/bin/btop && chmod 755 /home/root/.local/bin/btop' <"$files/btop-run"
  fi
  on_television 'cat > /var/lib/webosbrew/init.d/50-systemnix && chmod 755 /var/lib/webosbrew/init.d/50-systemnix' <"$files/50-systemnix"
  on_television 'cat > /home/root/.profile && chmod 644 /home/root/.profile' <"$files/profile"
  on_television 'umask 077 && cat > /home/root/.ssh/authorized_keys.new && mv /home/root/.ssh/authorized_keys.new /home/root/.ssh/authorized_keys' <"$work/authorized_keys"
  on_television "luna-send -f -n 1 luna://org.webosbrew.hbchannel.service/setConfiguration '{\"blockUpdates\": true}' > /dev/null 2>&1 || true"
  # Started the way the boot starts it: run-parts executes the file through its shebang. A shebang that named an
  # interpreter the television does not have failed every boot from 2026-12-18 to 2026-12-21, unseen by a run
  # through sh. What run-parts says lands in a file of this boot and is read below.
  on_television 'nohup run-parts /var/lib/webosbrew/init.d > /tmp/systemnix-hook.log 2>&1 < /dev/null &'
  sleep 4
  printf 'applied to %s at %s\n' "$host" "$(date '+%F %T')"
fi

load_state
if [[ $mode == apply ]]; then
  if [[ -n ${state[stamp]-} && ${state[stamp]} != "$stamp_before" ]]; then
    printf 'ok    %-13s %s\n' "hook ran" "${state[stamp]}"
    if ((browser_was_running)); then
      on_television "luna-send -n 1 luna://com.webos.applicationManager/launch '{\"id\":\"io.github.sarahahzub.chromium\",\"params\":{\"target\":\"@bootTarget@\"}}' > /dev/null 2>&1"
      printf 'ok    %-13s WebOS Chromium ran before its update: asked for @bootTarget@ again\n' "browser2 open"
    fi
  else
    printf 'DIFF  %-13s the stamp did not move: the hook did not finish\n' "hook ran"
    differences=1
  fi
fi
expect hook "$(sha256sum "$files/50-systemnix" | cut -c1-64)"
expect shebang '#!/bin/sh'
ran_this_boot check
expect ca "$(sha256sum "$files/dnsblockd-ca.pem" | cut -c1-64)"
expect profile "$(sha256sum "$files/profile" | cut -c1-64)"
if [[ -n $hwid_file ]]; then
  expect hwid "$(sha256sum "$hwid_file" | cut -c1-64)"
  expect hwid_path /var/lib/webosbrew/systemnix/hwid
elif [[ ${state[hwid]-} != none && -n ${state[hwid]-} ]]; then
  printf 'note  %-13s the tree carries none; the set keeps its file (%s)\n' "hwid" "${state[hwid]}"
fi
if [[ -n $btop_file ]]; then
  expect btop "$(sha256sum "$btop_file" | cut -c1-64)"
  expect btop_run "$(sha256sum "$files/btop-run" | cut -c1-64)"
elif [[ ${state[btop]-} != none && -n ${state[btop]-} ]]; then
  printf 'note  %-13s the tree carries none; the set keeps its file (%s)\n' "btop" "${state[btop]}"
fi
expect keys "$(sha256sum "$work/authorized_keys" | cut -c1-64)"
expect updates blocked
expect_at_least update_hosts 2
expect rules 6
expect telnet_rule 1
expect dns_rule 1
expect_at_least dropbear 1
expect insecure 0
browser_trust
second_browser
if [[ ${state[hwid]-} != none && -n ${state[hwid]-} ]]; then
  # The tool runs on the set alone: a stand-in of another architecture receives the file and cannot start it, and a
  # set that is an armv7l machine and cannot start it is a difference, named with the kernel's words for it.
  if [[ ${state[arch]-} == armv7l ]]; then
    hwid_out=""
    hwid_status=0
    hwid_out="$(on_television '/var/lib/webosbrew/systemnix/hwid' 2>/dev/null)" || hwid_status=$?
    hwid_first="${hwid_out%%$'\n'*}"
    if ((hwid_status == 0)) && [[ $hwid_first == fingerprint:* ]]; then
      printf 'note  %-13s the set says %s\n' "hwid" "$hwid_first"
    else
      printf 'DIFF  %-13s the tool did not run on the set (exit %s): %s\n' "hwid" "$hwid_status" "$hwid_first"
      differences=1
    fi
  else
    printf 'note  %-13s not run: the set is %s and the tool is built for armv7l\n' "hwid" "${state[arch]-<not read>}"
  fi
fi
if [[ ${state[btop]-} != none && -n ${state[btop]-} ]]; then
  # As the hwid above: btop runs through the launcher of the set's PATH, which gives it the locale the set lacks.
  if [[ ${state[arch]-} == armv7l ]]; then
    btop_out=""
    btop_status=0
    btop_out="$(on_television '/home/root/.local/bin/btop --version' 2>/dev/null)" || btop_status=$?
    btop_first="${btop_out%%$'\n'*}"
    btop_first_plain="$(printf '%s\n' "$btop_first" | sed -E $'s/\x1b\\[[0-9;]*m//g')"
    if ((btop_status == 0)) && [[ $btop_first == *"btop version:"* ]]; then
      printf 'note  %-13s the set says %s\n' "btop" "$btop_first_plain"
    else
      printf 'DIFF  %-13s the tool did not run on the set (exit %s): %s\n' "btop" "$btop_status" "$btop_first_plain"
      differences=1
    fi
  else
    printf 'note  %-13s not run: the set is %s and the tool is built for armv7l\n' "btop" "${state[arch]-<not read>}"
  fi
fi
hook_log="$(on_television 'cat /tmp/systemnix-hook.log 2>/dev/null || true')"
if [[ -z $hook_log ]]; then
  printf 'ok    %-13s empty\n' "hook log"
else
  printf 'DIFF  %-13s %s\n' "hook log" "$hook_log"
  differences=1
fi
last_run="$(on_television 'tail -n 1 /var/lib/webosbrew/systemnix/hook.log 2>/dev/null || true')"
# The hook writes that line with the clock of the set, and a boot starts hours behind: the date in it is not
# when the boot happened. Its kernel-up figure is true, and "ran this boot" above is the proof of the boot.
if [[ -n $last_run ]]; then
  printf 'note  %-13s %s (the date is what the clock of the set read then; trust the kernel-up figure)\n' "last run" "$last_run"
else
  printf 'note  %-13s none written\n' "last run"
fi

if ((differences)); then
  printf 'television-apply: %s\n' "$host differs from the tree (see the DIFF lines)" >&2
else
  printf 'television-apply: %s carries what the tree carries (%s)\n' "$host" "$mode"
fi
exit "$differences"
