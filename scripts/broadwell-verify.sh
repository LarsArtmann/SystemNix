#!/usr/bin/env bash
# Proves an installed broadwell from inside it: what the configuration promised
# against what the machine does. Nothing here changes the machine.
#
# Fed on stdin, as root:
#   nix run .#deploy-broadwell -- verify          (scripts/broadwell-deploy.sh)
#   EXPECTED=<toplevel> ARMED=true HEALTH=<url> KEY_PATH=<path> \
#   LAN_ADDRESS1=<address/prefix,gateway> LAN_DNS="<ip;ip;>" \
#   RUNNER=false RUNNER_TOKEN=false RUNNER_URL=<url> RUNNER_UNIT=<unit> \
#   RUNNER_STATE=<dir> RUNNER_LABELS="<label label>" RUNNER_SHARED=<true|false> RUNNER_JOBS=<n> RUNNER_CORES=<n> \
#   RUNNER_TOKEN_PATH=<path> RUNNER_CACHE=<dir> \
#   BTOP_UNIT=<user unit> BTOP_UPDATE_MS=<ms> \
#   NETBIRD=false NETBIRD_ARMED=false NETBIRD_UNIT=<unit> NETBIRD_LOGIN_UNIT=<unit> \
#   NETBIRD_MANAGEMENT=<url> NETBIRD_INTERFACE=<iface> \
#   NETBIRD_MESH=false NETBIRD_KEY_PATH=<path> \
#   [CHECKS=<sections>] [CALL=1] [CRUSH=1] bash -s < scripts/broadwell-verify.sh
#
# Every input is the configuration's, read by one evaluation of the broadwell
# module (platforms/nixos/broadwell): nothing is spelled out a second time
# here. ARMED says whether the ai-meter client key is declared for this host.
# LAN_ADDRESS1 and LAN_DNS are the `broadwell-lan` profile's own
# `ipv4.address1` and `ipv4.dns` (NetworkManager's keyfile syntax).
# The RUNNER facts are the Forgejo runner's (broadwell.forgejoRunner): RUNNER
# says whether the configuration declares it, RUNNER_TOKEN whether its
# registration token is declared, the rest what it connects to and where it
# keeps its identity. The BTOP facts are the desktop's btop window's
# (broadwell.desktop.btopWindow): empty for a configuration from before it.
# The NETBIRD facts are the NetBird client's (broadwell.netbird): NETBIRD says
# whether the configuration declares it, NETBIRD_ARMED whether the enrollment
# key's file is armed for this host, the rest what it is called and where it
# logs in; empty for a configuration from before it. The WATCHDOG facts are
# the off-box watchdog's (broadwell.watchdog): WATCHDOG says whether the
# configuration declares it, WATCHDOG_ARMED whether its webhook's file is armed
# for this host, the rest what it is called, where it writes its readings and
# what it watches; empty for a configuration from before it.
#
# CHECKS selects what to prove (default all): system units key route door
# network disk boot hardware desktop runner netbird watchdog. A VM proves the
# first five and the runner (tests/test-broadwell-boot.nix,
# tests/test-broadwell-runner.nix); disk, boot, hardware, desktop, netbird and
# watchdog need the laptop. CALL=1 adds ONE tiny chat
# completion through the door with the
# rendered key; CRUSH=1 adds ONE headless crush run as lars, which proves
# crush itself calls through the door (and leaves one short session in lars'
# crush data).
#
# Every line starts with ok, FAIL or info. The last line is VERIFY PASS or
# VERIFY FAILED, and the exit code is 0 only for VERIFY PASS.
set -uo pipefail
export PATH=/run/current-system/sw/bin:/run/wrappers/bin:$PATH

# This script arrives on stdin (`bash -s`), and a command that reads stdin
# would eat the rest of it (a pty relay did: everything after it was gone,
# and the script still ended 0). So the script is moved to fd 3 and read
# from there, as a whole, while every command gets an empty stdin.
if [ -z "${BROADWELL_VERIFY_FED:-}" ]; then
  export BROADWELL_VERIFY_FED=1
  exec 3<&0 0</dev/null
  # shellcheck source=/dev/null
  source /dev/fd/3
  exit $?
fi

all_checks="system units key route door network disk boot hardware desktop runner netbird watchdog"
expected=${EXPECTED:-}
armed_text=${ARMED:-}
health=${HEALTH:-}
key_path=${KEY_PATH:-}
lan_address1=${LAN_ADDRESS1:-}
lan_dns=${LAN_DNS:-}
runner_declared=${RUNNER:-false}
runner_token=${RUNNER_TOKEN:-false}
runner_url=${RUNNER_URL:-}
runner_unit=${RUNNER_UNIT:-}
runner_state=${RUNNER_STATE:-}
runner_labels=${RUNNER_LABELS:-}
runner_shared=${RUNNER_SHARED:-false}
runner_jobs=${RUNNER_JOBS:-}
runner_cores=${RUNNER_CORES:-}
runner_token_path=${RUNNER_TOKEN_PATH:-}
runner_cache=${RUNNER_CACHE:-}
btop_unit=${BTOP_UNIT:-}
btop_update_ms=${BTOP_UPDATE_MS:-}
netbird_declared=${NETBIRD:-false}
netbird_armed=${NETBIRD_ARMED:-false}
netbird_unit=${NETBIRD_UNIT:-}
netbird_login_unit=${NETBIRD_LOGIN_UNIT:-}
netbird_management=${NETBIRD_MANAGEMENT:-}
netbird_interface=${NETBIRD_INTERFACE:-}
netbird_mesh=${NETBIRD_MESH:-false}
netbird_key_path=${NETBIRD_KEY_PATH:-}
watchdog_declared=${WATCHDOG:-false}
watchdog_armed=${WATCHDOG_ARMED:-false}
watchdog_service=${WATCHDOG_UNIT:-}
watchdog_timer=${WATCHDOG_TIMER:-}
watchdog_state=${WATCHDOG_STATE:-}
watchdog_watched=${WATCHDOG_WATCHED:-}
watchdog_dns=${WATCHDOG_DNS:-}
watchdog_name=${WATCHDOG_NAME:-}
on_expected_system=''
checks=${CHECKS:-all}
call=${CALL:-0}
crush_call=${CRUSH:-0}
fail=0

ok() { echo "ok    $*"; }
bad() {
  echo "FAIL  $*"
  fail=1
}
info() { echo "info  $*"; }
check() {
  local name=$1
  shift
  if "$@" >/dev/null 2>&1; then ok "$name"; else bad "$name"; fi
}
equals() {
  local name=$1 want=$2 got=$3
  if [[ $got == "$want" ]]; then ok "$name ($got)"; else bad "$name: got '$got', want '$want'"; fi
}
# grep over a text already read into a variable (`producer | grep -q` under
# pipefail dies of SIGPIPE, 141, whenever grep leaves first and the producer
# writes on).
has() {
  local name=$1 pattern=$2 text=$3
  if grep -qE -- "$pattern" <<<"$text"; then ok "$name"; else bad "$name"; fi
}
lacks() {
  local name=$1 pattern=$2 text=$3
  if grep -qE -- "$pattern" <<<"$text"; then bad "$name"; else ok "$name"; fi
}
want() { [[ $checks == all ]] || [[ " $checks " == *" $1 "* ]]; }
lars_uid="$(id -u lars 2>/dev/null || echo 1000)"
# From a directory lars can read: the caller's may be root's home, and crush
# 1.0.0 exits on a working directory it cannot stat ("Failed to get current
# working directory"), which is what the laptop answered on 2026-12-15.
as_lars_in() {
  local directory=$1
  shift
  (cd "$directory" && runuser -u lars -- env HOME=/home/lars XDG_RUNTIME_DIR=/run/user/"$lars_uid" "$@")
}
as_lars() { as_lars_in / "$@"; }
key_mode() { stat -c '%U %G %a' "$1" 2>/dev/null | grep -qx 'lars users 400'; }
first_boot_entry_is_linux() {
  local order first
  order="$(efibootmgr 2>/dev/null | sed -n 's/^BootOrder: //p')"
  first="${order%%,*}"
  [[ -n $first ]] && efibootmgr 2>/dev/null | grep -q "^Boot$first\* Linux Boot Manager"
}
lid_state_readable() {
  # Where nothing matches, the loop runs on the pattern itself, not a file.
  local file
  for file in /proc/acpi/button/lid/*/state; do
    [ -r "$file" ]
  done
}
# A process's parent, and the program it runs: the binary its `exe` links to,
# matched as a shell pattern (`*-sudo-*/bin/sudo`); callers pass theirs quoted.
# A process's command line (NUL-separated, as the kernel keeps it) on one line,
# and its resident memory in KiB.
parent_of() { awk '{print $4}' "/proc/$1/stat" 2>/dev/null; }
# shellcheck disable=SC2053  # The right-hand side is the pattern.
exe_is() { [[ $(readlink "/proc/$2/exe" 2>/dev/null) == $1 ]]; }
cmdline_of() { tr '\0' ' ' <"/proc/$1/cmdline" 2>/dev/null; }
resident_kib_of() { awk '/^VmRSS/ {print $2}' "/proc/$1/status" 2>/dev/null; }
sshd_setting() {
  local dump
  dump="$(sshd -T 2>/dev/null)" || return 1
  awk -v key="$1" 'tolower($1) == key { print $2; exit }' <<<"$dump"
}
sshd_says() {
  local name=$1 key_=$2 want_=$3 got
  got="$(sshd_setting "$key_")" || {
    bad "$name: sshd -T does not dump its configuration"
    return
  }
  if [[ -n $got && ${got,,} == "${want_,,}" ]]; then
    ok "$name ($key_ $got)"
  else bad "$name: sshd says $key_ '$got', want '$want_'"; fi
}
# One request to the door as lars, with the rendered key. Prints the body, a
# newline, and the HTTP code. The key rides stdin into curl's header file
# syntax (`-H @-`): neither in curl's command line nor on disk.
# `-o -`, never a path that names stdout: curl 8.23.0 writes the body through
# such a path into a pipe with error 23 ("client returned ERROR on write"),
# and only the HTTP code is left.
door_request() {
  local method=$1 path=$2 body=${3:-} max_time=${4:-30}
  local args=(-sS --max-time "$max_time" -o - -w $'\n%{http_code}' -X "$method" -H @- "$base$path")
  if [[ -n $body ]]; then args+=(-H "Content-Type: application/json" -d "$body"); fi
  printf 'Authorization: Bearer %s\n' "$(cat "$key_path")" | runuser -u lars -- env HOME=/home/lars curl "${args[@]}"
}
# What crush makes of lars' rc, through a TTY: whether a provider is
# configured prints only there (scripts/crush-rc-test.sh, --expect-live).
provider_header() {
  grep -E "^[^a-zA-Z0-9_-]*$1( |$)" <<<"$crush_models_tty" | head -n 1
}
# The addresses a text names, sorted: NetworkManager prints a profile's
# resolvers in its own punctuation, the configuration in keyfile syntax.
addresses_in() { grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' <<<"$1" | sort | tr '\n' ' '; }
# What a 429 of the door says when the provider is full: ai-meter on evo-x2
# let the key in, queued the call under the client's name and dropped it at
# its time limit without a slot. Nothing on this machine is wrong then.
door_full_hint() {
  grep -qiE 'concurrency limit|held this call' <<<"$1" &&
    info "the key is fine: evo-x2's ai-meter queued this call and dropped it when the provider had no slot in time. Run --calls again when evo-x2 is quieter"
}
# The runner's identity: both halves of the pair, readable by their owner
# alone, and no second connection source beside them (v13 refuses the two
# together). `test` and stat follow the symlink a DynamicUser's state
# directory is.
runner_identity_present() {
  [ -s "$runner_state/.uuid" ] && [ -s "$runner_state/.token" ] &&
    [ "$(stat -c '%a' "$runner_state/.token" 2>/dev/null)" = 400 ] &&
    [ ! -e "$runner_state/.runner" ]
}
# The registration token as sops-nix renders it: for root alone.
runner_token_rendered() {
  [[ -n "$(ls "$runner_token_path" 2>/dev/null)" ]] &&
    [ "$(stat -c '%U %a' "$runner_token_path" 2>/dev/null)" = "root 400" ]
}

# The inputs, named: a missing one is a caller's mistake, not a machine's.
for name in $checks; do
  if [[ $name != all && " $all_checks " != *" $name "* ]]; then
    bad "CHECKS names '$name', which is none of:$all_checks"
  fi
done
for name in ARMED HEALTH KEY_PATH; do
  [[ -n ${!name:-} ]] || bad "$name is not set: nix run .#deploy-broadwell -- verify feeds this script (docs/services/broadwell.md, \"Deploy\")"
done
if want network; then
  for name in LAN_ADDRESS1 LAN_DNS; do
    [[ -n ${!name:-} ]] || bad "$name is not set: nix run .#deploy-broadwell -- verify feeds this script (docs/services/broadwell.md, \"Deploy\")"
  done
fi
case "$armed_text" in
true | false) ;;
*) bad "ARMED is '$armed_text', not true or false" ;;
esac
for name in call crush_call; do
  case "${!name}" in
  0 | 1) ;;
  *) bad "${name^^} is '${!name}', not 0 or 1" ;;
  esac
done
# Named as the deploy app feeds them (the variables' names are not).
for entry in runner_declared:RUNNER runner_token:RUNNER_TOKEN; runner_shared:RUNNER_SHARED runner_shared:RUNNER_SHARED; do
  variable=${entry%%:*}
  case "${!variable}" in
  true | false) ;;
  *) bad "${entry##*:} is '${!variable}', not true or false" ;;
  esac
done
if want runner; then
  for name in runner_url runner_unit runner_state runner_labels runner_jobs runner_cores runner_token_path runner_cache; do
    [[ -n ${!name:-} ]] || bad "${name^^} is not set: nix run .#deploy-broadwell -- verify feeds this script (docs/services/broadwell.md, \"Deploy\")"
  done
fi
# The NetBird facts come as a block: none (a configuration from before the
# client) or all of them.
netbird_facts=0
for name in netbird_unit netbird_login_unit netbird_management netbird_interface netbird_key_path; do
  [[ -n ${!name:-} ]] && netbird_facts=$((netbird_facts + 1))
done
if ((netbird_facts == 0)); then
  netbird_declared=false
else
  for entry in netbird_declared:NETBIRD netbird_armed:NETBIRD_ARMED netbird_mesh:NETBIRD_MESH; do
    variable=${entry%%:*}
    case "${!variable}" in
    true | false) ;;
    *) bad "${entry##*:} is '${!variable}', not true or false" ;;
    esac
  done
  for name in netbird_unit netbird_login_unit netbird_management netbird_interface netbird_key_path; do
    [[ -n ${!name:-} ]] || bad "$name is not set: nix run .#deploy-broadwell -- verify feeds this script (docs/services/broadwell.md, \"Deploy\")"
  done
  case "$netbird_unit" in *.service) ;; *) bad "NETBIRD_UNIT is '$netbird_unit', not a unit's name" ;; esac
fi
# The watchdog's facts come as a block: none (a configuration from before the
# watchdog) or all of them.
watchdog_facts=0
for name in watchdog_service watchdog_timer watchdog_state watchdog_watched watchdog_dns watchdog_name; do
  [[ -n ${!name:-} ]] && watchdog_facts=$((watchdog_facts + 1))
done
if ((watchdog_facts == 0)); then
  watchdog_declared=false
else
  for entry in watchdog_declared:WATCHDOG watchdog_armed:WATCHDOG_ARMED; do
    variable=${entry%%:*}
    case "${!variable}" in
    true | false) ;;
    *) bad "${entry##*:} is '${!variable}', not true or false" ;;
    esac
  done
  for name in watchdog_service watchdog_timer watchdog_state watchdog_watched watchdog_dns watchdog_name; do
    [[ -n ${!name:-} ]] || bad "$name is not set: nix run .#deploy-broadwell -- verify feeds this script (docs/services/broadwell.md, \"Deploy\")"
  done
  case "$watchdog_service" in *.service) ;; *) bad "WATCHDOG_UNIT is '$watchdog_service', not a unit's name" ;; esac
  case "$watchdog_timer" in *.timer) ;; *) bad "WATCHDOG_TIMER is '$watchdog_timer', not a timer's name" ;; esac
fi
if ((fail)); then
  echo "VERIFY FAILED"
  exit 1
fi
if [[ $armed_text == true ]]; then armed=1; else armed=0; fi
base="${health%/health}"
rc=/home/lars/.config/crush/crushrc

if want system; then
  running="$(readlink /run/current-system)"
  if [[ -n $expected ]]; then
    equals "the running system is the configuration's toplevel" "$expected" "$running"
    [[ $running == "$expected" ]] && on_expected_system=1 || on_expected_system=0
  else
    info "running system: $running"
  fi
  # The kernel carries the short name; the fully qualified one is what
  # resolves (the line /etc/hosts carries for this host).
  equals "the short hostname" "broadwell" "$(hostname -s)"
  equals "the fully qualified hostname" "broadwell.home.lan" "$(hostname -f)"
  info "hosts file, this host: $(grep -w broadwell /etc/hosts 2>/dev/null | tr '\t' ' ' | tr '\n' ';')"
  info "kernel $(uname -r), $(nproc) CPUs, up $(cut -d' ' -f1 /proc/uptime)s, state: $(systemctl is-system-running 2>&1)"
  equals "no unit failed" "" "$(systemctl --failed --no-legend --plain 2>/dev/null | tr '\n' ';')"
  # The console map is the German one (platforms/nixos/broadwell/keyboard.nix):
  # what /etc/vconsole.conf names, and what the second console really holds.
  # A US map has y on 21, z on 44 and a bracket on 26.
  equals "the console keymap is the German one" de-latin1 "$(sed -n 's/^KEYMAP=//p' /etc/vconsole.conf)"
  has "the second console holds the German map (keycode 21 gives z)" '^keycode +21 = z( |$)' "$(dumpkeys -C /dev/tty2 2>/dev/null)"
  info "journal: $(journalctl -b -p err --no-pager -q 2>/dev/null | wc -l | tr -d ' ') lines at priority err or worse this boot; the last 8:"
  journalctl -b -p err --no-pager -o short-iso 2>/dev/null | tail -n 8 | sed 's/^/      /'
fi

if want units; then
  # acpid and broadwell-lid-backlight: a closed lid keeps the machine running
  # and turns the panel off (platforms/nixos/broadwell/lid.nix).
  for unit in sshd NetworkManager acpid broadwell-lid-backlight home-manager-lars; do
    check "unit $unit is active" systemctl is-active "$unit"
  done
fi

# The client key. With an empty secrets set sops-nix adds no unit, so there is
# no unit to ask: the key file is the fact. This box holds no provider key.
if want key; then
  if ((armed)); then
    check "the ai-meter client key is rendered for lars, mode 0400" key_mode "$key_path"
    check "the client key is not empty" test -s "$key_path"
    check "lars can read the client key" runuser -u lars -- test -r "$key_path"
  else
    check "no client key is rendered (unarmed)" test ! -e "$key_path"
  fi
  lacks "no provider key is on this machine" '_api_key$' "$(ls /run/secrets/ 2>/dev/null)"
  lacks "lars' crushrc carries no key material" 'sk-[A-Za-z0-9_-]{16,}|AIza[0-9A-Za-z_-]{30,}|[0-9a-f]{40,}' "$(cat "$rc" 2>/dev/null)"
  # And by what a file holds, wherever it is named: the secrets, lars' crushrc
  # and crush's configuration files, by the shape of a provider's key. A
  # random client key has none of these shapes.
  key_shapes='sk-[A-Za-z0-9_-]{20,}|AIza[0-9A-Za-z_-]{30,}|ghp_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|glpat-[A-Za-z0-9_-]{20,}|xai-[A-Za-z0-9]{20,}|[0-9a-f]{32}\.[A-Za-z0-9]{16}'
  key_files="$(grep -RIlE -- "$key_shapes" /run/secrets "$rc" /home/lars/.config/crush /home/lars/.local/share/crush/crush.json 2>/dev/null | tr '\n' ' ')"
  if [[ -n $key_files ]]; then
    bad "no file holds a provider key: a key's shape is in $key_files"
  else
    ok "no file holds a provider key (/run/secrets, lars' crushrc, crush's configuration files)"
  fi
fi

# The AI route: evo-x2's ai-meter over the LAN door (platforms/common/ai-meter-api.nix).
if want route; then
  check "lars' crushrc is rendered" test -f "$rc"
  check "lars' crush.json is rendered" test -f /home/lars/.config/crush/crush.json
  check "crushrc gates the metered providers on the door's health body" grep -qF -- "if [ -f $key_path ] && [ \"\$(curl -fsS --max-time 3 \"$health\" 2>/dev/null)\" = '{\"status\":\"ok\"}' ]; then" "$rc"
  check "crushrc routes zai through the door, with the client key" grep -qF -- "provider add zai --base-url \"$base/v1/zai\" --api-key \"\$(cat $key_path)\" --disable false" "$rc"
  check "crushrc routes gemini through the door, with the client key" grep -qF -- "provider add gemini --base-url \"$base/v1/gemini\" --api-key \"\$(cat $key_path)\" --disable false" "$rc"
  # What crush makes of it, as lars. A bad statement in an rc aborts the
  # WHOLE config load, so `crush models` exiting 0 is the load's proof; the
  # gate above decides whether the two metered providers are configured.
  if as_lars timeout 120 crush models >/dev/null 2>&1; then
    ok "lars' crushrc loads (crush models)"
  else
    bad "lars' crushrc does not load: crush models failed"
  fi
  crush_models_tty="$(as_lars timeout 120 script -qec "crush models" /dev/null 2>/dev/null | tr -d '\r')"
  info "crush models as lars, first lines: $(head -n 3 <<<"$crush_models_tty" | tr '\n' '|')"
  for provider in zai gemini; do
    header="$(provider_header "$provider")"
    if [[ -z $header ]]; then
      bad "crush does not list provider $provider"
    elif ((armed)); then
      if [[ $header == *"not configured"* ]]; then
        bad "crush shows $provider as not configured: the gate stayed closed ($header)"
      else
        ok "crush has $provider configured: the gate opened"
      fi
    elif [[ $header == *"not configured"* ]]; then
      ok "crush keeps $provider unconfigured while the door is closed"
    else
      bad "crush shows $provider configured although this host is unarmed: $header"
    fi
  done
fi

# The door as this machine's own user sees it: the name resolves here, the
# route to evo-x2 exists, the system bundle trusts the certificate (the
# dnsblockd CA), and the vHost admits this machine's address.
if want door; then
  door_host="$(sed -E 's#^[a-z]+://([^/]+).*#\1#' <<<"$health")"
  check "the door's name resolves here" getent hosts "$door_host"
  info "the door's name from here: $(getent hosts "$door_host" 2>/dev/null | awk '{print $1}')"
  body="$(as_lars curl -fsS --max-time 5 "$health" 2>/dev/null)"
  equals "the door answers lars with its health body" '{"status":"ok"}' "$body"
  if ((armed)); then
    code="$(as_lars curl -sS --max-time 5 -o /dev/null -w '%{http_code}' "$base/v1/stats" 2>/dev/null)"
    equals "the door refuses lars without a key" 401 "$code"
    stats="$(door_request GET /v1/stats "" 30)"
    code="${stats##*$'\n'}"
    info "the proxy's ledger with lars' key: HTTP $code, $((${#stats} - 4)) bytes"
    equals "the door accepts lars' rendered client key" 200 "$code"
  fi
fi

# The static wired profile (broadwell.staticAddress.enable), as declared.
if want network; then
  lan_cidr="${lan_address1%,*}"
  lan_gateway="${lan_address1#*,}"
  lan_resolvers="$(addresses_in "$lan_dns")"
  check "the declared profile is an address with its prefix, then its gateway" grep -qE '^[0-9.]+/[0-9]+,[0-9.]+$' <<<"$lan_address1"
  info "addresses: $(hostname -I 2>/dev/null)"
  info "interfaces: $(for n in /sys/class/net/*; do printf '%s=%s ' "$(basename "$n")" "$(cat "$n/address")"; done)"
  # The jack that carries the default route is the one the profile runs on.
  routes="$(ip -4 route show default)"
  device="$(awk '{print $5; exit}' <<<"$routes")"
  info "default routes: $(tr '\n' ';' <<<"$routes")"
  if [[ -z $device ]]; then
    bad "there is no default route: the wired profile did not come up"
  else
    check "the default route leaves through a wired jack ($device)" test ! -d "/sys/class/net/$device/wireless"
    # `ethernet.macAddress = "permanent"`: the jack runs with the address
    # ethtool reports as permanent.
    permanent="$(ethtool -P "$device" 2>/dev/null | sed 's/^Permanent address: //')"
    equals "$device runs with its permanent address" "$permanent" "$(cat "/sys/class/net/$device/address")"
    active="$(nmcli --terse --fields NAME,DEVICE connection show --active 2>/dev/null)"
    info "active connections: $(tr '\n' ';' <<<"$active")"
    has "the static profile broadwell-lan is what $device runs" "^broadwell-lan:$device\$" "$active"
    equals "the address on $device is the declared one, with its prefix" "$lan_cidr " "$(ip -4 -o addr show dev "$device" 2>/dev/null | awk '{print $4}' | sort | tr '\n' ' ')"
    has "a default route goes through the declared gateway on $device" "via $lan_gateway dev $device" "$routes"
  fi
  declared="$(nmcli --terse --fields ipv4.method,ipv4.dns connection show broadwell-lan 2>/dev/null)"
  equals "the profile's IPv4 method" "ipv4.method:manual" "$(grep '^ipv4.method:' <<<"$declared")"
  equals "the profile's resolvers are the declared ones" "$lan_resolvers" "$(addresses_in "$(grep '^ipv4.dns:' <<<"$declared")")"
  profiles="$(nmcli --terse --fields NAME connection show 2>/dev/null)"
  lacks "NetworkManager made no profile of its own for the wired jack" '^Wired connection [0-9]*$' "$profiles"
  # While the wifi is not associated these are exactly the declared two; a
  # network joined over wifi may add its own, which is reported, not failed.
  in_use="$(grep '^nameserver' /etc/resolv.conf 2>/dev/null | awk '{print $2}' | sort | tr '\n' ' ')"
  info "resolvers in use: $in_use(declared: $lan_resolvers)"
  for resolver in $lan_resolvers; do
    has "the declared resolver $resolver is in use" "^nameserver $resolver\$" "$(cat /etc/resolv.conf)"
  done
  check "broadwell.home.lan resolves here" getent hosts broadwell.home.lan
  info "broadwell.home.lan from here: $(getent hosts broadwell.home.lan 2>/dev/null | awk '{print $1}')"
  info "cpu driver $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver 2>/dev/null), governor $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null)"
  info "ntp synced: $(timedatectl show -p NTPSynchronized --value 2>/dev/null), time $(date -Is)"
  info "memory: $(free -m | awk '/^Mem:/ {print $2 " MiB total, " $7 " MiB available" }')"
fi

if want disk; then
  equals "root filesystem" "btrfs" "$(findmnt -n -o FSTYPE /)"
  equals "root volume label" "nixos-broadwell" "$(findmnt -n -o LABEL /)"
  equals "/boot filesystem" "vfat" "$(findmnt -n -o FSTYPE /boot)"
  equals "/boot volume label" "broadwell" "$(findmnt -n -o LABEL /boot)"
  info "root options: $(findmnt -n -o OPTIONS /)"
  info "disk: $(df -h / | awk 'NR == 2 {print $2 " size, " $3 " used, " $5 }')"
  lacks "btrfs reports no device errors" ' [1-9][0-9]*$' "$(btrfs device stats / 2>/dev/null)"
  check "zram swap is in use" swapon --show
  equals "zram swap devices" "1" "$(swapon --noheadings --show | wc -l | tr -d ' ')"
fi

if want boot; then
  check "systemd-boot is on the ESP" test -s /boot/EFI/BOOT/BOOTX64.EFI
  has "the ESP carries nixos boot entries" '^nixos-.*\.conf$' "$(ls /boot/loader/entries 2>/dev/null)"
  info "boot entries: $(find /boot/loader/entries -name 'nixos-*.conf' -printf '%f ' 2>/dev/null)"
  info "efi: $(efibootmgr 2>/dev/null | grep -E '^Boot(Current|Order)' | tr '\n' ';')"
  check "Linux Boot Manager is first in the firmware boot order" first_boot_entry_is_linux
fi

if want hardware; then
  has "i915 drives the panel" '^i915 ' "$(cat /proc/modules)"
  lacks "nouveau stays unloaded" '^nouveau ' "$(cat /proc/modules)"
  info "display controllers: $(lspci -n -d ::03xx 2>/dev/null | awk '{print $1, $3}' | tr '\n' ';')"
  info "microcode: $(dmesg 2>/dev/null | grep -i -m 2 "microcode" | sed 's/^\[[^]]*\] //' | tr '\n' ';')"
  info "backlight: $(for b in /sys/class/backlight/*; do printf '%s=%s/%s ' "$(basename "$b")" "$(cat "$b/brightness" 2>/dev/null)" "$(cat "$b/max_brightness" 2>/dev/null)"; done)"
  # The lid backlight handler (platforms/nixos/broadwell/lid.nix) reads the
  # kernel's lid state, and runs once at boot.
  info "lid: $(cat /proc/acpi/button/lid/*/state 2>/dev/null | tr '\n' ';')"
  check "the lid state is readable (the lid backlight handler reads it)" lid_state_readable
  equals "the lid handler's last run ended in success" success "$(systemctl show -p Result --value broadwell-lid-backlight.service 2>/dev/null)"
  info "battery: $(cat /sys/class/power_supply/BAT0/capacity 2>/dev/null)% ($(cat /sys/class/power_supply/BAT0/status 2>/dev/null)), AC online: $(cat /sys/class/power_supply/AC/online 2>/dev/null)"
  info "rfkill: $(rfkill list 2>/dev/null | tr '\n' ';' | tr -s ' ')"
  # The wifi is not associated: wifi.scan-rand-mac-address=true gives an
  # unassociated radio a scan address, so only the permanent one is reported.
  info "wifi permanent address: $(ethtool -P wlp2s0 2>/dev/null | sed 's/^Permanent address: //'), state $(nmcli -g GENERAL.STATE device show wlp2s0 2>/dev/null)"
  info "wifi radio: $(nmcli radio wifi 2>/dev/null), networks seen: $(nmcli --terse --fields SSID device wifi list 2>/dev/null | grep -c .)"
fi

if want desktop; then
  for unit in greetd bluetooth; do
    check "unit $unit is active" systemctl is-active "$unit"
  done
  # A passwd line is name:password:uid:gid:GECOS:home:shell; GECOS may hold anything but a colon.
  has "lars exists with fish" '^lars:[^:]*:[^:]*:[^:]*:[^:]*:/home/lars:[^:]*/fish$' "$(getent passwd lars)"
  sshd_says "ssh refuses passwords" passwordauthentication no
  sshd_says "sshd refuses root passwords" permitrootlogin prohibit-password
  sshd_says "sshd refuses interactive prompts" kbdinteractiveauthentication no
  has "root has no password" ' L ' "$(passwd -S root)"
  has "lars has no password" ' L ' "$(passwd -S lars)"
  has "lars may sudo without a password" 'NOPASSWD: ALL' "$(sudo -l -U lars)"
  check "crush runs as lars" runuser -u lars -- crush --version
  check "labwc session is up" pgrep -x labwc
  # labwc read its environment file before it built its keymap, so a process
  # the session started carries the layout (platforms/nixos/broadwell/keyboard.nix).
  # The compositor's own environ is what it was started with: setenv leaves no
  # trace there, so every process is read. Kernel threads have no environment:
  # the group's redirect swallows that (2026-12-15: 133 error lines without it).
  session_environments="$(for environ in /proc/[0-9]*/environ; do { tr '\0' '\n' <"$environ"; } 2>/dev/null; done)"
  has "labwc's session runs on the German layout" '^XKB_DEFAULT_LAYOUT=de$' "$session_environments"
  # A session started before the file existed carries nothing: an old session,
  # not a wrong machine. `systemctl restart greetd` is not the way: the running
  # session is not part of that unit and survives it, and greetd starts a second
  # compositor on the same seat (seen on the laptop, 2026-12-15).
  grep -qEx -- 'XKB_DEFAULT_LAYOUT=de' <<<"$session_environments" || info "no process carries XKB_DEFAULT_LAYOUT=de: the session is older than labwc/environment. End it from labwc's menu (Log out), and greetd starts a new one about 30 s later, or reboot"
  has "a Wayland socket exists for lars" '^wayland-' "$(ls "/run/user/$lars_uid/" 2>/dev/null)"
  # The desktop's one window at start (platforms/nixos/broadwell/desktop.nix):
  # btop as root in a fullscreen ghostty, at the configuration's update rate.
  # It is a unit of lars' own manager, so it is asked as lars. Two things no
  # command here can read: that the window is fullscreen, and that it is on
  # top. Both are a screenshot by hand (grim is installed for it:
  # WAYLAND_DISPLAY=wayland-0 grim shot.png).
  if [[ -z $btop_unit ]]; then
    info "the configuration names no btop window: a generation from before it, nothing is asked"
  elif ! as_lars systemctl --user cat "$btop_unit" >/dev/null 2>&1; then
    info "no user unit $btop_unit on the running system: a generation from before the btop window (the switch brings the unit, the next session start opens the window)"
  else
    btop_state="$(as_lars systemctl --user is-active "$btop_unit" 2>/dev/null)"
    equals "the btop window's unit is active ($btop_unit)" active "$btop_state"
    if [[ $btop_state != active ]]; then
      info "the btop window's unit: $(as_lars systemctl --user show -p SubState -p Result -p ExecMainStatus -p NRestarts --value "$btop_unit" 2>/dev/null | tr '\n' ' '); its last lines: $(as_lars journalctl --user -u "$btop_unit" -b -n 3 -q -o cat 2>/dev/null | tr '\n' ';' | cut -c1-240)"
    fi
    btop_main="$(as_lars systemctl --user show -p MainPID --value "$btop_unit" 2>/dev/null)"
    check "the unit's main process is a ghostty" exe_is '*-ghostty-*/bin/*ghostty*' "$btop_main"
    # btop as root, under one or two sudo, under that ghostty: `sudo btop`
    # itself. A btop of somebody else's session (the owner's own, over ssh)
    # has another parent and is not the window's.
    window_btop=""
    for pid in $(pgrep -u root -x btop 2>/dev/null); do
      parent="$(parent_of "$pid")"
      while exe_is '*/bin/sudo' "$parent"; do
        grand="$(parent_of "$parent")"
        [ -n "$grand" ] && [ "$grand" != 1 ] && [ "$grand" != "$parent" ] || break
        parent=$grand
      done
      if [ "$parent" = "$btop_main" ]; then window_btop=$pid; fi
    done
    check "btop runs as root under sudo under the window's ghostty (sudo btop)" test -n "$window_btop"
    if [ -n "$window_btop" ]; then
      has "btop is started at the configuration's update rate (--update $btop_update_ms ms)" "(^| )--update $btop_update_ms( |\$)" "$(cmdline_of "$window_btop")"
      info "the window's resident memory: ghostty $(resident_kib_of "$btop_main") KiB, btop $(resident_kib_of "$window_btop") KiB"
    fi
  fi
  check "the Helium user service exists" as_lars systemctl --user cat helium.service
  info "graphical session units: $(as_lars systemctl --user --no-legend --plain list-units 'graphical-session.target' 'labwc-session.target' 'pipewire.service' 'pipewire-pulse.service' 'wireplumber.service' 2>/dev/null | awk '{print $1, $3, $4}' | tr '\n' ';')"
  info "greeter: $(systemctl show -p ActiveState --value greetd.service), seat sessions: $(loginctl list-sessions --no-legend 2>/dev/null | awk '{print $1, $3, $5}' | tr '\n' ';')"
fi

# The Forgejo runner (platforms/nixos/broadwell/forgejo-runner.nix): what the
# machine does with the job a workflow sends it. Two things are never
# printed: the connection file (it holds the runner's token) and the jobs'
# own output (a job may echo what its secrets are; the journal is not masked
# as the web log is). The connection file is asked line by line; of the
# journal only the runner's own lines are shown.
if want runner; then
  if ! systemctl cat "$runner_unit" >/dev/null 2>&1; then
    # A generation from before the runner has no unit to ask.
    if [[ $runner_declared == true && $on_expected_system == 1 ]]; then
      bad "the configuration declares the runner, but the running system has no unit $runner_unit"
    else
      info "no unit $runner_unit on the running system: a generation from before the runner (the switch brings it)"
    fi
  else
    runner_short=${runner_unit%.service}
    # A first start registers the runner (a call to the Forgejo), and the
    # ensure timer starts the unit a moment after a switch: give an
    # activation up to a minute before it is read as a failure.
    state="$(systemctl is-active "$runner_unit" 2>/dev/null)"
    for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do
      [[ $state == activating ]] || break
      sleep 5
      state="$(systemctl is-active "$runner_unit" 2>/dev/null)"
    done
    # Enabled is not registered. With neither an identity nor a token the
    # unit's condition skips every start (inactive, not failed): the state of
    # a machine between its install and the minting of a token, not a fault
    # (the laptop's first day, 2026-12-16: 110 failed starts in two hours).
    # What needs a registered runner is not asked of such a machine.
    # No identity at all, and no token declared. A pair that is there and
    # wrong (a .runner beside it, a token others can read) is a fault of a
    # registered machine, and is asked for below.
    unregistered=0
    if [[ ! -e "$runner_state/.uuid" && ! -e "$runner_state/.token" && $runner_token != true ]]; then
      unregistered=1
    fi
    # A registered runner that is not running is the timer's to start, and
    # nothing else's: a minute after a stop, two after a boot, at the next
    # tick for a machine that just got its first token. So that long is
    # waited before the unit is read as not running (right after a reboot,
    # `verify` is there before the timer is).
    if [[ $unregistered != 1 && $state == inactive ]]; then
      for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30; do
        sleep 5
        state="$(systemctl is-active "$runner_unit" 2>/dev/null)"
        [[ $state == inactive ]] || break
      done
      info "the runner was not running: waited up to 150 s for the timer to start it (state now: $state)"
    fi
    if [[ $unregistered == 1 ]]; then
      check "not registered yet: no token declared, no identity, and the runner unit is inactive ($runner_unit)" test "$state" = inactive
      # is-failed answers 0 exactly when the unit is failed.
      check "not registered yet: the runner unit is not failed (a start is skipped)" test "$(
        systemctl is-failed --quiet "$runner_unit" >/dev/null 2>&1
        echo $?
      )" != 0
      info "the runner is enabled and not registered: no token is declared and no identity is written. To register it, mint a token on evo-x2 and deploy it (docs/services/broadwell.md, \"The runner\")."
    else
      check "the runner unit is active ($runner_unit)" test "$state" = active
      # What a unit that is not active died of: its result, the exit status of
      # its main process, how often it restarted (226 is a set-up step, before
      # any line of the unit ran).
      [[ $state == active ]] ||
        info "the runner unit's state: $(systemctl show -p SubState -p Result -p ExecMainStatus -p NRestarts --value "$runner_unit" 2>/dev/null | tr '\n' ' ')"
    fi
    journal_text="$(journalctl -u "$runner_unit" -b --no-pager -q -o cat 2>/dev/null || true)"
    # Only the runner's own words, and of a unit that runs, only those of its
    # last start (the laptop's first day, 2026-12-16: the words of three
    # earlier attempts were what the line showed). Its registration leg and
    # its error lines; a job's output is not among them.
    words_text="$journal_text"
    if [[ $state == active ]]; then
      words_text="$(journalctl -u "$runner_unit" -b --since "$(systemctl show -p InactiveExitTimestamp --value "$runner_unit" 2>/dev/null)" --no-pager -q -o cat 2>/dev/null || true)"
    fi
    words="$(grep -E '^registration: |level=(error|fatal)' <<<"$words_text" | tail -n 4 | tr '\n' '|' | cut -c1-500)"
    [[ -z $words ]] || info "the runner's own words, the last of them: $words"
    # What needs a registered runner: its identity, its declaration, the
    # connection the daemon runs on.
    if [[ $unregistered != 1 ]]; then
      if runner_identity_present; then
        ok "the runner's identity is written (uuid and token, 0400, no .runner beside them)"
        [[ $runner_token != true ]] ||
          info "the runner is registered while the registration token is still declared: the token has done its work, retire it (docs/services/broadwell.md, \"The runner\")"
      else
        bad "the runner's identity is written (uuid and token, 0400, no .runner beside them)"
      fi
      has "the runner declared itself at the Forgejo (journal since boot)" 'declared successfully' "$journal_text"
      # What matters is whether the runner fails now. It asks the Forgejo
      # every two seconds, so an error it repeats is seconds old; one hours
      # old that it did not repeat is history (2026-12-19: twenty seconds of
      # a restarting Forgejo on evo-x2 failed every verify until a reboot).
      errors_since_declaration="$(grep -cE 'level=(error|fatal)' <<<"${journal_text##*declared successfully}" || true)"
      recent_text="$(journalctl -u "$runner_unit" -b --since "-5min" --no-pager -q -o cat 2>/dev/null || true)"
      recent_errors="$(grep -cE 'level=(error|fatal)' <<<"${recent_text##*declared successfully}" || true)"
      if [[ ${recent_errors:-0} -gt 0 ]]; then
        bad "no error of the runner's in the last five minutes ($recent_errors: it asks the Forgejo every two seconds, so it is failing now)"
      else
        ok "no error of the runner's in the last five minutes"
        if [[ ${errors_since_declaration:-0} -gt 0 ]]; then
          journal_dated="$(journalctl -u "$runner_unit" -b --no-pager -q -o short-iso 2>/dev/null || true)"
          last_error="$(grep -E 'level=(error|fatal)' <<<"$journal_dated" | tail -n 1 | cut -c1-19 || true)"
          info "the runner logged $errors_since_declaration error line(s) since its last declaration, the last at ${last_error:-an unknown time}: none in the last five minutes (its words are above)"
        fi
      fi
      jobs="$(grep -c 'msg="task [0-9]* repo is ' <<<"$journal_text" || true)"
      last="$(grep 'msg="task [0-9]* repo is ' <<<"$journal_text" | tail -n 1 | sed -E 's/.*msg="task ([0-9]+) repo is ([^ ]+) .*/task \1 of \2/')"
      info "jobs taken since boot: $jobs, the last: ${last:-none}"
      connection="$(cat "$runner_state/connection-config.yaml" 2>/dev/null || true)"
      if [[ -z $connection ]]; then
        bad "the rendered connection exists ($runner_state/connection-config.yaml)"
      else
        ok "the rendered connection exists ($runner_state/connection-config.yaml)"
        # The daemon reads it, and only the daemon's own user may: 0400, and
        # not root's (the daemon is a dynamic user; the root leg that renders
        # the file hands it to that user).
        equals "the rendered connection is for its owner alone (0400)" 400 "$(stat -c '%a' "$runner_state/connection-config.yaml" 2>/dev/null)"
        check "the rendered connection is not root's (the daemon must be able to read it)" test "$(stat -c '%u' "$runner_state/connection-config.yaml" 2>/dev/null)" != 0
        lacks "the rendered connection holds no placeholder" '@(UUID|TOKEN)@' "$connection"
        has "the rendered connection names the Forgejo the configuration names" "^[[:space:]]*url:[[:space:]]*${runner_url//./\\.}[[:space:]]*\$" "$connection"
        for label in $runner_labels; do
          # The type's colon in a bracket: `\:` is undefined in a POSIX regex,
          # and GNU grep warns about it.
          has "the rendered connection carries the label $label" "^[[:space:]]*-[[:space:]]+${label//:/[:]}[[:space:]]*\$" "$connection"
        done
      fi
    fi
    # A runner that shares evo-x2's labels carries both of them; one that does
    # not carries neither. `evo-x2` is never this machine's label.
    if [[ $runner_shared == true ]]; then
      for label in native ubuntu-latest; do
        has "the runner shares evo-x2's label $label, as the configuration says" "(^|[[:space:]])${label}(:|[[:space:]]|\$)" "$runner_labels"
      done
    else
      lacks "the labels carry none of evo-x2's (native)" '(^|[[:space:]])native(:|[[:space:]]|$)' "$runner_labels"
    fi
    lacks "the labels do not carry evo-x2 (a job says runs-on: evo-x2 to stay off this machine)" '(^|[[:space:]])evo-x2(:|[[:space:]]|\$)' "$runner_labels"
    if [[ $runner_token == true ]]; then
      if runner_token_rendered; then
        ok "the registration token is rendered for root alone (0400)"
      else
        bad "the registration token is declared ($runner_token_path) but not rendered for root alone (0400)"
      fi
    else
      check "no registration token is rendered" test ! -e "$runner_token_path"
    fi
    equals "the runner is a dynamic user (no account, no home of an owner)" yes "$(systemctl show -p DynamicUser --value "$runner_unit" 2>/dev/null)"
    # The tools ride the unit's PATH, as systemd holds it. A `path` inside
    # serviceConfig is a key systemd does not read: the laptop's first deploy
    # (2026-12-16) logged "Unknown key 'path'" ten times and gave a job no tool.
    unit_environment="$(systemctl show -p Environment --value "$runner_unit" 2>/dev/null)"
    for tool in nix go git nodejs curl; do
      # A tool's directory is <hash>-<tool>-<version>/bin in the store path.
      case " $unit_environment " in
      *"-${tool}-"*/bin[[:space:]:]*)
        ok "a job finds ${tool} on the unit's PATH"
        ;;
      *) bad "a job finds no ${tool} on the unit's PATH (the unit's environment names no such directory)" ;;
      esac
    done
    nix_config="$(nix config show 2>/dev/null || true)"
    equals "nix builds one derivation at a time (the shared 4 are evo-x2's)" "$runner_jobs" "$(sed -n 's/^max-jobs = //p' <<<"$nix_config")"
    equals "a build gets the machine's threads, not the shared eight" "$runner_cores" "$(sed -n 's/^cores = //p' <<<"$nix_config")"
    # As the root leg makes it at every start: owned by the static group the
    # runner joins (a DynamicUser cannot own a directory), setgid so what a
    # job makes inherits the group.
    equals "the cache tree is root's, of the runner's cache group, setgid" root:forgejo-runner-cache:2770 "$(stat -c '%U:%G:%a' "$runner_cache" 2>/dev/null | tr -d ' ')"
    check "the ensure timer is active" systemctl is-active "$runner_short-ensure.timer"
    check "the trim timer is active" systemctl is-active "$runner_short-cache-trim.timer"
    equals "the last cache trim ended in success" success "$(systemctl show -p Result --value "$runner_short-cache-trim.service" 2>/dev/null)"
    info "runner unit: memory cap, CPU used since boot, active since: $(systemctl show -p MemoryMax -p CPUUsageNSec -p ActiveEnterTimestamp --value "$runner_unit" 2>/dev/null | tr '\n' ' ')"
    info "disk: $(df -h /nix/store 2>/dev/null | awk 'NR == 2 {print $3 " used, " $4 " free of " $2 " (" $5 ")"}')"
  fi
fi

# NetBird (platforms/nixos/broadwell/netbird.nix): is this machine a peer of
# the owner's mesh. Declared is not enrolled: the enrollment needs a key only
# the owner can mint (docs/services/broadwell.md, "NetBird"), and until its
# file is armed for this host the daemon runs and is no peer, which is a
# state, not a fault. What is never printed: the key file. Of the journal
# only the login unit's own last lines are shown.
netbird_says() { jq -r "$1" <<<"$netbird_json" 2>/dev/null; }
if want netbird; then
  if [[ $netbird_declared != true ]]; then
    info "NetBird: the configuration declares no client"
  elif ! systemctl cat "$netbird_unit" >/dev/null 2>&1; then
    # A generation from before the client has no unit to ask.
    if [[ $on_expected_system == 1 ]]; then
      bad "the configuration declares the NetBird client, but the running system has no unit $netbird_unit"
    else
      info "no unit $netbird_unit on the running system: a generation from before the client (the switch brings it)"
    fi
  else
    netbird_cli=${netbird_unit%.service}
    # The daemon is Restart = always: a moment after a switch or a boot it
    # is still starting. Give an activation up to a minute.
    state="$(systemctl is-active "$netbird_unit" 2>/dev/null)"
    for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do
      [[ $state == activating ]] || break
      sleep 5
      state="$(systemctl is-active "$netbird_unit" 2>/dev/null)"
    done
    equals "the NetBird daemon is active ($netbird_unit)" active "$state"
    # What the daemon says, in its own words, read as JSON (status --json).
    netbird_json="$("$netbird_cli" status --json 2>/dev/null || true)"
    daemon_status="$(netbird_says '.daemonStatus // ""')"
    # Once the machine was logged in, its stored configuration names the
    # control plane (the daemon writes it at the first `up`; a fresh daemon
    # names NetBird's cloud). From then on a lost connection is a failure
    # whether or not an enrollment key is armed. Read as scheme://host, with
    # the default port left off.
    netbird_stored="$(cat "/var/lib/$netbird_cli/config.json" 2>/dev/null | jq -r '.ManagementURL | if type == "object" then "\(.Scheme)://\(.Host)" else tostring end' 2>/dev/null | sed -E 's#^(https://[^/]+):443$#\1#')"
    netbird_enrolled=false
    [[ $netbird_stored == "$netbird_management" ]] && netbird_enrolled=true
    # With the key armed the login starts with the switch, and an enrolled daemon
    # connects a few seconds after its start: either is given a minute before a
    # missing connection is read as one.
    if [[ $daemon_status != Connected && $state == active && ($netbird_armed == true || $netbird_enrolled == true) ]]; then
      for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do
        sleep 5
        netbird_json="$("$netbird_cli" status --json 2>/dev/null || true)"
        daemon_status="$(netbird_says '.daemonStatus // ""')"
        [[ $daemon_status == Connected ]] && break
      done
    fi
    if [[ $daemon_status == Connected ]]; then
      ok "NetBird is connected (Daemon status: Connected)"
      info "mesh: address $(netbird_says '.netbirdIp // "?"'), name $(netbird_says '.fqdn // "?"'); control plane $(netbird_says '.management.url // "?"'): $(netbird_says 'if .management.connected then "connected" else "not connected" end'), signal $(netbird_says 'if .signal.connected then "connected" else "not connected" end'); relays $(netbird_says '.relays.available // 0') of $(netbird_says '.relays.total // 0') available; peers $(netbird_says '.peers.connected // 0') of $(netbird_says '.peers.total // 0') connected"
      info "peers: $(netbird_says '[.peers.details[]? | "\(.fqdn) \(.status) (\(.connectionType))"] | join("; ")' | cut -c1-300)"
      # A peer is `Idle` until the first packet reaches it: the client
      # connects a peer lazily (the laptop read four Idle peers while
      # connected, and two pings made two of them `Connected P2P`,
      # 2026-12-18).
      netbird_idle="$(netbird_says '[.peers.details[]? | select(.status == "Idle") | .fqdn] | join(", ")' | cut -c1-200)"
      [[ -z $netbird_idle ]] || info "an Idle peer is one no packet has reached yet; the client connects a peer at its first packet (idle: $netbird_idle)"
      # The data plane is asked with one ping: a daemon may be
      # connected to its control plane while no packet reaches a peer.
      # evo-x2 is asked, the machine on this LAN; its address is read from
      # the daemon's own list. Silence is information, not a failure: a
      # peer that is off is not this machine's fault, and the connection
      # above is this machine's verdict.
      netbird_probe_peer="evo-x2"
      netbird_probe_ip="$(netbird_says "[.peers.details[]? | select(.fqdn | split(\".\")[0] == \"$netbird_probe_peer\") | .netbirdIp] | first // \"\"" | cut -d/ -f1)"
      if [[ -z $netbird_probe_ip ]]; then
        info "the mesh's data plane is not probed: the control plane lists no peer $netbird_probe_peer"
      else
        netbird_ping="$(ping -c 3 -W 3 "$netbird_probe_ip" 2>&1 || true)"
        netbird_answered="$(sed -n 's/^.* \([0-9][0-9]*\) received.*/\1/p' <<<"$netbird_ping" | tail -n 1)"
        netbird_rtt="$(sed -n 's#^rtt min/avg/max/mdev = [0-9.]*/\([0-9.]*\)/.*#\1#p' <<<"$netbird_ping" | tail -n 1)"
        if [[ ${netbird_answered:-0} -ge 1 ]]; then
          ok "the mesh carries packets: $netbird_probe_peer ($netbird_probe_ip) answered $netbird_answered of 3 pings${netbird_rtt:+, ${netbird_rtt} ms average}"
        else
          info "the mesh carried no packet to $netbird_probe_peer ($netbird_probe_ip): 0 of 3 pings answered (a peer that is off answers nothing; this machine's own connection is the verdict above)"
        fi
      fi
      # The control plane rides the client's command line: the wrapper is a
      # makeWrapper script whose --set-default names NB_MANAGEMENT_URL (the
      # daemon unit's own environment does not carry it, 2026-12-18). A
      # daemon that was logged in keeps it in its stored configuration too.
      netbird_wrapper="$(systemctl show -p ExecStart --value "$netbird_unit" 2>/dev/null | sed -n 's/.*path=\([^ ;]*\).*/\1/p')"
      netbird_control_plane_pattern="$(printf '%s' "$netbird_management" | sed -e 's/[.[\*^$]/\\&/g')"
      has "the client's command names the control plane ($netbird_management)" "NB_MANAGEMENT_URL-['\"]?${netbird_control_plane_pattern}" "$(cat "$netbird_wrapper" 2>/dev/null)"
      # A WireGuard interface reports `unknown`, not `up`, when it is up (the
      # laptop read `unknown` while connected, 2026-12-18). `down`, and a
      # missing interface, are the failures.
      netbird_link="$(cat "/sys/class/net/$netbird_interface/operstate" 2>/dev/null)"
      case "$netbird_link" in
      up | unknown) ok "the mesh interface is up ($netbird_interface: $netbird_link)" ;;
      *) bad "the mesh interface is up ($netbird_interface): got '${netbird_link}', want up or unknown" ;;
      esac
      netbird_config="$(cat "/etc/$netbird_cli/config.d/50-nixos.json" 2>/dev/null)"
      if [[ $netbird_mesh != true ]]; then
        has "NetBird routes none of this machine's traffic (DisableClientRoutes)" '"DisableClientRoutes":[[:space:]]*true' "$netbird_config"
        has "NetBird does not manage this machine's DNS (DisableDNS)" '"DisableDNS":[[:space:]]*true' "$netbird_config"
        # This machine is IN the LAN the mesh routes to: its subnet is reached
        # by its own cable, and by nothing else.
        device="$(awk '{print $5; exit}' <<<"$(ip -4 route show default)")"
        IFS=./ read -r o1 o2 o3 o4 lan_prefix <<<"${lan_address1%%,*}"
        lan_net=$(((o1 << 24) + (o2 << 16) + (o3 << 8) + o4 & 0xffffffff << (32 - lan_prefix)))
        lan_subnet="$((lan_net >> 24)).$((lan_net >> 16 & 255)).$((lan_net >> 8 & 255)).$((lan_net & 255))/$lan_prefix"
        equals "the LAN ($lan_subnet) is reached through $device alone: the mesh routes nothing here" "$device " "$(ip -4 route show "$lan_subnet" 2>/dev/null | awk '{for (i = 1; i < NF; i++) if ($i == "dev") print $(i + 1)}' | sort -u | tr '\n' ' ')"
      fi
    elif [[ $netbird_enrolled == true ]]; then
      bad "NetBird is not connected, although this machine was enrolled (its stored configuration names $netbird_management; the daemon says: ${daemon_status:-nothing})"
    elif [[ $netbird_armed != true ]]; then
      info "not enrolled yet: no enrollment key is armed for this host, so no login is declared (docs/services/broadwell.md, \"NetBird\"); the daemon says: ${daemon_status:-nothing}"
    else
      bad "NetBird is not connected, although the enrollment key is armed (the daemon says: ${daemon_status:-nothing}; waited a minute)"
    fi
    if [[ $netbird_armed == true ]]; then
      login_state="$(systemctl is-active "$netbird_login_unit" 2>/dev/null)"
      info "the login unit ($netbird_login_unit): $login_state"
      # is-failed answers 0 exactly when the unit is failed. A login that
      # retries (no control plane answers, or the key is refused) is
      # "activating", and what it says is read above.
      if systemctl is-failed --quiet "$netbird_login_unit" >/dev/null 2>&1; then
        bad "the login unit failed ($netbird_login_unit): the enrollment key may be refused or expired"
      else
        ok "the login unit is not failed ($netbird_login_unit: $login_state)"
      fi
      if [[ $daemon_status != Connected ]]; then
        journalctl -u "$netbird_login_unit" -b --no-pager -q -o cat -n 6 2>/dev/null | sed 's/^/      /'
      fi
      equals "the enrollment key is rendered for root alone (0400)" "root root 400" "$(stat -c '%U %G %a' "$netbird_key_path" 2>/dev/null)"
    else
      # The nixpkgs module writes the login unit's file for every client (it
      # carries the debug bundle's environment); what a login has and a stub
      # has not is its ExecStart.
      check "no login is declared: no enrollment key is armed" test -z "$(systemctl show -p ExecStart --value "$netbird_login_unit" 2>/dev/null | tr -d '{}')"
    fi
    # The watchdog (the same module): a timer asks every five minutes
    # whether this machine is still a peer, and restarts the daemon after
    # three runs without a connection, at most once an hour. Its timer must
    # be active and its last run must not have failed: a script that cannot
    # read its state fails, a lost connection does not (that is counted,
    # and the connection itself is the verdict above). What it alerted this
    # boot is shown, priority err alone.
    netbird_watch_timer="${netbird_unit%.service}-watch.timer"
    if systemctl cat "$netbird_watch_timer" >/dev/null 2>&1; then
      equals "the NetBird watchdog's timer is active ($netbird_watch_timer)" active "$(systemctl is-active "$netbird_watch_timer" 2>/dev/null)"
      equals "the NetBird watchdog's last run did not fail" success "$(systemctl show -p Result --value "${netbird_watch_timer%.timer}.service" 2>/dev/null)"
      netbird_watch_alerts="$(journalctl -u "${netbird_watch_timer%.timer}.service" -b -p err --no-pager -q -o cat 2>/dev/null | grep -c .)"
      info "the watchdog's alerts this boot: $netbird_watch_alerts"
      if [[ ${netbird_watch_alerts:-0} -gt 0 ]]; then
        journalctl -u "${netbird_watch_timer%.timer}.service" -b -p err --no-pager -q -o cat -n 3 2>/dev/null | sed 's/^/      /'
      fi
      # The watch's own last read, from the two files each of its runs
      # writes. On 2026-12-18 the watch read nothing on every run (no client
      # on its unit's PATH), counted a connected daemon as lost and restarted
      # it once an hour, with a result of success: the connection alone did
      # not show it.
      netbird_watch_state="$(cat "/var/lib/${netbird_unit%.service}/watch/state" 2>/dev/null)"
      netbird_watch_ran="$(cat "/var/lib/${netbird_unit%.service}/watch/last-run" 2>/dev/null)"
      [[ $netbird_watch_ran =~ ^[0-9]+$ ]] || netbird_watch_ran=
      netbird_watch_age=$(($(date +%s) - ${netbird_watch_ran:-0}))
      if [[ -z $netbird_watch_ran ]]; then
        info "the NetBird watchdog has not written its state yet (its first run is ten minutes after the boot)"
      elif [[ $netbird_watch_state == Connected ]]; then
        ok "the NetBird watchdog's last run read the daemon connected ($netbird_watch_age s ago)"
      elif [[ $daemon_status == Connected ]] && ((netbird_watch_age > 360)); then
        bad "the NetBird watchdog's last run read '$netbird_watch_state' ($netbird_watch_age s ago) while the daemon is connected: it counts a connection it cannot see"
      else
        info "the NetBird watchdog's last run read '$netbird_watch_state' ($netbird_watch_age s ago)"
      fi
    else
      info "no NetBird watchdog on the running system: a generation from before it (the switch brings it)"
    fi
  fi
fi

# The metered calls themselves, on request. Measured on 2026-12-15 through the
# door: the direct completion is a few tokens, and the headless `crush run`
# sends about 25,000 prompt tokens (its own system prompt) and makes a side
# call on glm-5-turbo. Neither model has a price row in ai-meter.
if ((call)); then
  if ((armed)); then
    # 300 s for a five-token answer: z.ai served glm-4.7-flash in 12 to 82
    # seconds per call on 2026-12-14 (ten calls through this door, median
    # 40, whatever the token count; the door itself answers in 20 ms).
    waited=$SECONDS
    completion="$(door_request POST /v1/zai/chat/completions '{"model":"glm-4.7-flash","messages":[{"role":"user","content":"Reply with the single word ok."}],"max_tokens":5,"stream":false}' 300)"
    code="${completion##*$'\n'}"
    body="${completion%$'\n'*}"
    info "a chat completion through the door (glm-4.7-flash, max_tokens 5): HTTP $code in $((SECONDS - waited)) s, $(cut -c1-160 <<<"$body")"
    equals "the door serves lars a chat completion with the rendered key" 200 "$code"
    door_full_hint "$body"
  else
    bad "CALL=1 on an unarmed host: there is no client key to call with"
  fi
fi
if ((crush_call)); then
  # The evo-x2 probe shape (scripts/crush-rc-test.sh, --probe): one trivial
  # answer through crush's own streaming client. 420 s because one call on
  # this model took up to 82 seconds (above) and crush may make two.
  # crush run keeps its project directory, `.crush`, where it is started (from
  # `/` the laptop answered "mkdir /.crush: permission denied"): it starts in
  # a directory of lars' own under his runtime directory, gone at the next boot.
  crush_scratch="$(runuser -u lars -- mktemp -d "/run/user/$lars_uid/broadwell-verify.XXXXXX" 2>/dev/null || echo /home/lars)"
  crush_rc=0
  waited=$SECONDS
  crush_answer="$(as_lars_in "$crush_scratch" timeout 420 crush run -q -m zai/glm-4.7-flash "Reply with exactly: RC-OK" 2>&1)" || crush_rc=$?
  info "headless crush run as lars on zai/glm-4.7-flash: exit code $crush_rc in $((SECONDS - waited)) s, said: $(tr '\n' ' ' <<<"$crush_answer" | cut -c1-160)"
  has "crush itself completes a call through the door (zai/glm-4.7-flash said RC-OK)" 'RC-OK' "$crush_answer"
  door_full_hint "$crush_answer"
fi

# The off-box watchdog (platforms/nixos/broadwell/watchdog.nix): is this
# machine still watching evo-x2. Declared is not armed: the webhook is a
# secret only the owner puts in the tree, and until its file is armed for
# this host the probes run and no page can leave, which is a state, not a
# fault (the watchdog says so in its journal). What is never printed: the
# webhook. Of the journal only the unit's own last lines are shown. No VM
# runs this section (docs/services/broadwell.md, "What verify proves").
if want watchdog; then
  if [[ $watchdog_declared != true ]]; then
    info "watchdog: the configuration declares none"
  elif ! systemctl cat "$watchdog_service" >/dev/null 2>&1; then
    if [[ $on_expected_system == 1 ]]; then
      bad "the configuration declares the watchdog, but the running system has no unit $watchdog_service"
    else
      info "no unit $watchdog_service on the running system: a generation from before the watchdog (the switch brings it)"
    fi
  else
    equals "the watchdog's timer is active ($watchdog_timer)" active "$(systemctl is-active "$watchdog_timer" 2>/dev/null)"
    watchdog_result="$(systemctl show -p Result --value "$watchdog_service" 2>/dev/null)"
    if [[ $watchdog_result == success ]]; then
      ok "the watchdog's newest run did not fail"
    else
      bad "the watchdog's newest run ended as '$watchdog_result': $(journalctl -u "$watchdog_service" -b -n 3 --no-pager -q -o cat 2>/dev/null | tr '\n' '|' | cut -c1-300)"
    fi
    # Its own last reading, from the file each run writes, beside this
    # script's own read of the same probes: a watchdog that reads nothing and
    # counts every run bad was the NetBird watch's first shape (2026-12-18).
    watchdog_last="$(cat "$watchdog_state/last-run" 2>/dev/null)"
    watchdog_ran="$(sed -n 's/^at //p' <<<"$watchdog_last")"
    [[ $watchdog_ran =~ ^[0-9]+$ ]] || watchdog_ran=
    watchdog_age=$(($(date +%s) - ${watchdog_ran:-0}))
    watchdog_verdict="$(sed -n 's/^verdict //p' <<<"$watchdog_last")"
    watchdog_reading="$(sed -n '4p' <<<"$watchdog_last")"
    if [[ -z $watchdog_ran ]]; then
      info "the watchdog has not written a reading yet (its first run is two minutes after a boot, or at once after a switch)"
    else
      case "$watchdog_verdict" in
        good) ok "the watchdog's last run read evo-x2 and the DNS answering, $watchdog_age s ago" ;;
        recovered) info "the watchdog's last run saw evo-x2 answer again, $watchdog_age s ago" ;;
        pending | bad) info "the watchdog counts evo-x2 or the DNS as not answering: $watchdog_verdict, $watchdog_age s ago ($watchdog_reading)" ;;
        alert | remind) bad "the watchdog is paging: $watchdog_verdict, $watchdog_age s ago ($watchdog_reading)" ;;
        *) bad "the watchdog's last reading names no known verdict: '$watchdog_verdict'" ;;
      esac
      if ((watchdog_age > 240)); then
        bad "the watchdog's last run is $watchdog_age s old: its timer is active and starts nothing (read journalctl -u $watchdog_service)"
      fi
      if ping -c 1 -W 2 "$watchdog_watched" >/dev/null 2>&1; then watchdog_ping=ok; else watchdog_ping=fail; fi
      watchdog_ping_by_watchdog="${watchdog_reading#ping=}"
      equals "the watchdog's reading of evo-x2's ping is this script's own" "$watchdog_ping" "${watchdog_ping_by_watchdog%% *}"
      watchdog_dns_read=fail
      watchdog_dns_answer="$(dig "@$watchdog_dns" +time=2 +tries=1 +short "$watchdog_name" 2>/dev/null | head -n 1)"
      [ -n "$watchdog_dns_answer" ] && watchdog_dns_read=ok
      watchdog_dns_by_watchdog="${watchdog_reading#* dns=}"
      equals "the watchdog's reading of the DNS virtual address is this script's own" "$watchdog_dns_read" "${watchdog_dns_by_watchdog%% *}"
    fi
    # Armed or not: the unit loads the webhook as a credential, the secret
    # is rendered for root alone, and the reading says so.
    watchdog_unit_text="$(cat "/etc/systemd/system/$watchdog_service" 2>/dev/null)"
    if [[ $watchdog_armed == true ]]; then
      has "the watchdog's unit loads the webhook as a credential" '^LoadCredential=webhook:' "$watchdog_unit_text"
      equals "the webhook is rendered for root alone" "root 400" "$(stat -c '%U %a' /run/secrets/broadwell-watchdog-webhook 2>/dev/null)"
      [[ -n $watchdog_ran ]] && has "the watchdog's last reading says armed" '^armed yes$' "$watchdog_last"
    else
      lacks "not armed: the watchdog's unit loads no webhook" '^LoadCredential=' "$watchdog_unit_text"
      [[ -n $watchdog_ran ]] && has "the watchdog's last reading says not armed" '^armed no$' "$watchdog_last"
      info "the watchdog cannot page until the webhook's file is armed for this host (docs/services/broadwell.md, \"The watchdog\")"
    fi
  fi
fi

if ((fail)); then
  echo "VERIFY FAILED"
  exit 1
fi
echo "VERIFY PASS"
