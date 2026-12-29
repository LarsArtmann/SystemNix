#!/usr/bin/env bash
# Deploy broadwell over SSH: build ON BROADWELL, switch there. Generations and
# boot entries on broadwell are managed by nixos-rebuild. The laptop builds
# its own system (owner direction 2026-12-16: evo-x2 is overloaded, and a
# deploy must not add to it): the flake and its inputs are copied there first
# (inputs that need credentials are read here, not fetched there), then
# nixos-rebuild evaluates and builds on that machine. BROADWELL_BUILD_HOST=here
# builds on this host and copies the closure, which suits a laptop that is
# too small for its own closure.
#
# The shape of scripts/rpi3-deploy.sh, minus the DNS failover probes: broadwell
# is the Dell Latitude E5450 laptop (a desktop box that runs with its lid
# closed), and nothing on it serves the household. What is broadwell's own: the target
# address is broadwell.lanAddress, the static address of its wired jack (the
# NetworkManager profile `broadwell-lan`, docs/services/broadwell.md), and the
# script says whether the ai-meter client key is armed and proves the machine
# can decrypt it, because that decides whether the switch brings crush its AI
# route (evo-x2's ai-meter over the LAN door) or leaves it on the keyless
# providers.
#
# `verify` copies nothing: it feeds scripts/broadwell-verify.sh (packaged
# beside this script) to the machine over stdin, with the same evaluated
# facts in front of it, and exits with the script's verdict.
set -euo pipefail

usage() {
  cat <<'EOF'
usage: nix run .#deploy-broadwell -- [action] [flake-url] [options]

  action     switch (default), boot, test, build, dry-activate, or verify:
             prove the installed machine (nothing is copied)
  flake-url  defaults to the flake in the current directory

  verify's options:
    --any-system   do not require the running system to be the
                   configuration's toplevel (after `test`, which activates
                   without switching)
    --calls        also make one chat completion through the door and one
                   headless crush run as lars (about 25,000 prompt tokens)

The target is root@<broadwell.lanAddress> of the broadwell configuration (the
static address of the laptop's wired jack);
BROADWELL_TARGET=user@host overrides it.
The system is built on the target itself;
BROADWELL_BUILD_HOST=user@host builds on another machine, BROADWELL_BUILD_HOST=here
on this host (the closure is copied from there).

Exit codes: 0 the action is done and, after a switch, the machine answered
again; 1 refused, or verify found the machine wrong; 3 nixos-rebuild exited 0,
but the machine did not answer the probe after the switch; any other code is
nixos-rebuild's own.
EOF
}

die() {
  echo "✗ $*" >&2
  exit 1
}

# A value as one shell word for a script that rides stdin: single quotes.
quote() {
  local value=${1//\'/\'\\\'\'}
  printf "'%s'" "$value"
}

# Every login: no prompt, a bounded connect, and a bounded wait for a machine
# that stops answering halfway (60 s without a reply end the login with 255,
# where TCP's own keepalive would wait hours). The copy of the closure has no
# time limit: it is as long as the closure is.
ssh_options=(-o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=10 -o ServerAliveCountMax=6)

# The facts that explain a failed switch are on broadwell, so they are
# collected in one more login. They only inform: the exit code stays
# nixos-rebuild's.
triage() {
  local code="$1" expected triage_script triage_rc=0
  echo "--- triage: nixos-rebuild exited with code ${code}"

  # Only a failed switch pays for this evaluation, and a failing one must not
  # hide the rest.
  expected="$(nix eval --raw "${FLAKE}#nixosConfigurations.broadwell.config.system.build.toplevel")" || expected=unknown
  printf 'expected  %s\n' "$expected"

  triage_script="$(
    cat <<'TRIAGE'
      export PATH=/run/current-system/sw/bin:/usr/local/bin:/usr/bin:/bin
      running="$(readlink /run/current-system)" || running=unknown
      printf 'running   %s\n' "$running"
      if [ "$running" != unknown ] && [ "$EXPECTED" != unknown ]; then
        [ "$running" = "$EXPECTED" ] && state=is || state="is not"
        echo "system    the running system ${state} the expected one"
      fi
      echo "failed units:"
      systemctl --failed --no-pager --no-legend 2>&1
      echo "switch journal, last 30 lines:"
      journalctl --no-pager -n 30 -u nixos-rebuild-switch-to-configuration.service 2>&1
      echo "user activation failures, last 10 of the switch journal:"
      journalctl --no-pager -u nixos-rebuild-switch-to-configuration.service | grep 'user activation for .* failed' | tail -n 10
      echo "memory:"
      grep -E 'MemAvailable|SwapFree' /proc/meminfo
      exit 0
TRIAGE
  )"
  # The expected system rides stdin in front of the script. The script ends
  # in exit 0, so a non-zero status here means broadwell was not reached, not
  # that a command failed.
  printf 'EXPECTED=%s\n%s\n' "$(quote "$expected")" "$triage_script" |
    ssh "${ssh_options[@]}" "$TARGET" 'bash -s' || triage_rc=$?
  if [ "$triage_rc" -ne 0 ]; then
    echo "✗ broadwell could not be reached for the triage (ssh exit code ${triage_rc}); check it by hand"
  fi
  echo "--- end of triage"
  exit "$code"
}

# The proof, in the machine: scripts/broadwell-verify.sh, fed on stdin with
# the facts in front of it. The script decides the exit code; a failure to
# reach broadwell is one too (ssh's own, 255), never mistaken for a verdict.
verify() {
  local toplevel='' verify_script rc=0
  if [ "$VERIFY_EXPECTED" = true ]; then
    toplevel="$(nix eval --raw "${FLAKE}#nixosConfigurations.broadwell.config.system.build.toplevel")" ||
      die "the broadwell system did not evaluate; nothing was verified"
  fi
  verify_script="$(dirname "${BASH_SOURCE[0]}")/broadwell-verify.sh"
  [ -f "$verify_script" ] ||
    die "scripts/broadwell-verify.sh is not beside this script ($verify_script); nothing was verified"
  echo "--- verify on ${TARGET}: every check of the installed machine"
  {
    printf 'ARMED=%s\n' "$ARMED"
    printf 'HEALTH=%s\nKEY_PATH=%s\n' "$(quote "$DOOR")" "$(quote "$KEY_PATH")"
    printf 'LAN_ADDRESS1=%s\nLAN_DNS=%s\n' "$(quote "$LAN_ADDRESS1")" "$(quote "$LAN_DNS")"
    printf 'RUNNER=%s\nRUNNER_TOKEN=%s\n' "$RUNNER" "$RUNNER_TOKEN"
    printf 'RUNNER_URL=%s\nRUNNER_UNIT=%s\nRUNNER_STATE=%s\n' "$(quote "$RUNNER_URL")" "$(quote "$RUNNER_UNIT")" "$(quote "$RUNNER_STATE")"
    printf 'RUNNER_LABELS=%s\nRUNNER_SHARED=%s\nRUNNER_JOBS=%s\nRUNNER_CORES=%s\n' "$(quote "$RUNNER_LABELS")" "$RUNNER_SHARED" "$(quote "$RUNNER_JOBS")" "$(quote "$RUNNER_CORES")"
    printf 'RUNNER_TOKEN_PATH=%s\nRUNNER_CACHE=%s\n' "$(quote "$RUNNER_TOKEN_PATH")" "$(quote "$RUNNER_CACHE")"
    printf 'BTOP_UNIT=%s\nBTOP_UPDATE_MS=%s\n' "$(quote "$BTOP_UNIT")" "$(quote "$BTOP_UPDATE_MS")"
    if [ "$NETBIRD" != none ]; then
      printf 'NETBIRD=%s\nNETBIRD_ARMED=%s\nNETBIRD_MESH=%s\n' "$NETBIRD" "$NETBIRD_ARMED" "$NETBIRD_MESH"
      printf 'NETBIRD_UNIT=%s\nNETBIRD_LOGIN_UNIT=%s\n' "$(quote "$NETBIRD_UNIT")" "$(quote "$NETBIRD_LOGIN_UNIT")"
      printf 'NETBIRD_MANAGEMENT=%s\nNETBIRD_INTERFACE=%s\nNETBIRD_KEY_PATH=%s\n' "$(quote "$NETBIRD_MANAGEMENT")" "$(quote "$NETBIRD_INTERFACE")" "$(quote "$NETBIRD_KEY_PATH")"
    fi
    if [ "$WATCHDOG" != none ]; then
      printf 'WATCHDOG=%s\nWATCHDOG_ARMED=%s\n' "$WATCHDOG" "$WATCHDOG_ARMED"
      printf 'WATCHDOG_UNIT=%s\nWATCHDOG_TIMER=%s\nWATCHDOG_STATE=%s\n' "$(quote "$WATCHDOG_UNIT")" "$(quote "$WATCHDOG_TIMER")" "$(quote "$WATCHDOG_STATE")"
      printf 'WATCHDOG_WATCHED=%s\nWATCHDOG_DNS=%s\nWATCHDOG_NAME=%s\n' "$(quote "$WATCHDOG_WATCHED")" "$(quote "$WATCHDOG_DNS")" "$(quote "$WATCHDOG_NAME")"
    fi
    [ "$VERIFY_EXPECTED" = false ] || printf 'EXPECTED=%s\n' "$(quote "$toplevel")"
    [ "$VERIFY_CALLS" = true ] && printf 'CALL=1\nCRUSH=1\n'
    cat "$verify_script"
  } |
    ssh "${ssh_options[@]}" "$TARGET" 'bash -s' || rc=$?
  [ "$rc" -eq 0 ] || echo "✗ verify ended with exit code ${rc} (255 means broadwell could not be reached)"
  exit "$rc"
}

# Every attempt, refusals included, goes to one log: the script runs itself
# once more as a child and pipes that run through tee. A child process keeps
# set -e in force in the body, and the log is complete once its path is
# printed again at the end.
if [ -z "${BROADWELL_DEPLOY_LOGGED:-}" ]; then
  LOG_DIR="$HOME/.cache/broadwell"
  mkdir -p "$LOG_DIR"
  LOG="$LOG_DIR/deploy-$(date +%Y%m%d-%H%M%S).log"
  # Two attempts within one second still get a log each.
  n=0
  while [ -e "$LOG" ]; do
    n=$((n + 1))
    LOG="$LOG_DIR/deploy-$(date +%Y%m%d-%H%M%S)-${n}.log"
  done
  rc=0
  {
    echo "log: $LOG"
    BROADWELL_DEPLOY_LOGGED=1 "$BASH" "$0" "$@"
  } 2>&1 | tee "$LOG" || rc=${PIPESTATUS[0]}
  # The last line never changes the exit code.
  echo "log: $LOG (exit code ${rc})" | tee -a "$LOG" || true
  exit "$rc"
fi
unset BROADWELL_DEPLOY_LOGGED

ACTION="${1:-switch}"
case "$ACTION" in
-h | --help)
  usage
  exit 0
  ;;
switch | boot | test | build | dry-activate | verify)
  shift || true
  ;;
*)
  usage >&2
  die "unknown action '$ACTION' (expected switch, boot, test, build, dry-activate or verify); nothing was deployed"
  ;;
esac
FLAKE="."
VERIFY_EXPECTED=true
VERIFY_CALLS=false
for arg in "$@"; do
  case "$arg" in
  --any-system | --calls)
    if [ "$ACTION" != verify ]; then
      usage >&2
      die "$arg belongs to verify; nothing was deployed"
    fi
    [ "$arg" = --any-system ] && VERIFY_EXPECTED=false
    [ "$arg" = --calls ] && VERIFY_CALLS=true
    ;;
  -*)
    usage >&2
    die "unknown option '$arg'; nothing was deployed"
    ;;
  *)
    FLAKE="$arg"
    ;;
  esac
done

# One evaluation for everything the deploy reads from the configuration.
facts="$(nix eval --json "${FLAKE}#nixosConfigurations.broadwell" \
  --apply 'c: {
    address = c.config.broadwell.lanAddress;
    armed = c.config.broadwell.crush.clientKeyArmed;
    recipient = c.config.broadwell.crush.ageRecipient;
    key_path = c.config.broadwell.crush.clientKeyPath;
    door = c.config.broadwell.crush.aiMeterHealthUrl;
    lan = c.config.networking.networkmanager.ensureProfiles.profiles.broadwell-lan.ipv4 or null;
    runner = c.config.broadwell.forgejoRunner or null;
    desktop = c.config.broadwell.desktop.btopWindow or null;
    netbird = c.config.broadwell.netbird or null;
    watchdog = c.config.broadwell.watchdog or null;
  }')" || die "the broadwell configuration did not evaluate; nothing was deployed"
BROADWELL_ADDRESS="$(printf '%s' "$facts" | jq -r .address)"
ARMED="$(printf '%s' "$facts" | jq -r .armed)"
RECIPIENT="$(printf '%s' "$facts" | jq -r .recipient)"
KEY_PATH="$(printf '%s' "$facts" | jq -r .key_path)"
DOOR="$(printf '%s' "$facts" | jq -r .door)"
LAN_ADDRESS1="$(printf '%s' "$facts" | jq -r '.lan.address1 // ""')"
LAN_DNS="$(printf '%s' "$facts" | jq -r '.lan.dns // ""')"
RUNNER="$(printf '%s' "$facts" | jq -r '.runner.enable // false')"
RUNNER_TOKEN="$(printf '%s' "$facts" | jq -r '.runner.registrationArmed // false')"
RUNNER_URL="$(printf '%s' "$facts" | jq -r '.runner.url // ""')"
RUNNER_UNIT="$(printf '%s' "$facts" | jq -r '.runner.unit // ""')"
RUNNER_STATE="$(printf '%s' "$facts" | jq -r '.runner.stateDir // ""')"
# The labels are a list in the configuration; as words, each without its
# type, is what the banner and the verify script read (the first deploy of
# 2026-12-16 printed the list as JSON: `runs-on [ "broadwell ]`).
RUNNER_LABELS="$(printf '%s' "$facts" | jq -r '.runner.labels // [] | if type == "array" then join(" ") else . end')"
RUNNER_JOBS="$(printf '%s' "$facts" | jq -r '.runner.nixBuildJobs // ""')"
RUNNER_CORES="$(printf '%s' "$facts" | jq -r '.runner.nixBuildCores // ""')"
RUNNER_SHARED="$(printf '%s' "$facts" | jq -r '.runner.takeSharedLabels // false')"
RUNNER_TOKEN_PATH="$(printf '%s' "$facts" | jq -r '.runner.registrationTokenPath // ""')"
RUNNER_CACHE="$(printf '%s' "$facts" | jq -r '.runner.cacheRoot // ""')"
# The btop window's facts (platforms/nixos/broadwell/desktop.nix); empty for
# a configuration from before the window.
BTOP_UNIT="$(printf '%s' "$facts" | jq -r '.desktop.unit // ""')"
BTOP_UPDATE_MS="$(printf '%s' "$facts" | jq -r '.desktop.updateMs // ""')"
# The NetBird client's facts (platforms/nixos/broadwell/netbird.nix); `none`
# for a configuration from before the client, which feeds none of them. The
# switch is asked for its value (jq's `//` reads a false as a missing one:
# a client that is off said "no client" until 2026-12-18).
NETBIRD="$(printf '%s' "$facts" | jq -r 'if (.netbird.enable == null) then "none" else (.netbird.enable | tostring) end')"
NETBIRD_ARMED="$(printf '%s' "$facts" | jq -r '.netbird.armed // false')"
NETBIRD_MESH="$(printf '%s' "$facts" | jq -r '.netbird.useMeshNetwork // false')"
NETBIRD_UNIT="$(printf '%s' "$facts" | jq -r '.netbird.unit // ""')"
NETBIRD_LOGIN_UNIT="$(printf '%s' "$facts" | jq -r '.netbird.loginUnit // ""')"
NETBIRD_MANAGEMENT="$(printf '%s' "$facts" | jq -r '.netbird.managementUrl // ""')"
NETBIRD_INTERFACE="$(printf '%s' "$facts" | jq -r '.netbird.interface // ""')"
NETBIRD_KEY_PATH="$(printf '%s' "$facts" | jq -r '.netbird.setupKeyPath // ""')"
# The off-box watchdog's facts (platforms/nixos/broadwell/watchdog.nix); `none`
# for a configuration from before it, read like the client's above.
WATCHDOG="$(printf '%s' "$facts" | jq -r 'if (.watchdog.enable == null) then "none" else (.watchdog.enable | tostring) end')"
WATCHDOG_ARMED="$(printf '%s' "$facts" | jq -r '.watchdog.webhookArmed // false')"
WATCHDOG_UNIT="$(printf '%s' "$facts" | jq -r '.watchdog.unit // ""')"
WATCHDOG_TIMER="$(printf '%s' "$facts" | jq -r '.watchdog.timer // ""')"
WATCHDOG_STATE="$(printf '%s' "$facts" | jq -r '.watchdog.stateDir // ""')"
WATCHDOG_WATCHED="$(printf '%s' "$facts" | jq -r '.watchdog.watchedAddress // ""')"
WATCHDOG_DNS="$(printf '%s' "$facts" | jq -r '.watchdog.dnsAddress // ""')"
WATCHDOG_NAME="$(printf '%s' "$facts" | jq -r '.watchdog.dnsName // ""')"

TARGET="${BROADWELL_TARGET:-root@${BROADWELL_ADDRESS}}"
# Where the system is built: the target itself, unless another host is named.
BUILD_HOST="${BROADWELL_BUILD_HOST:-$TARGET}"

echo "=== broadwell deploy: ${ACTION} -> ${TARGET} (flake ${FLAKE}, built on ${BUILD_HOST}) ==="
case "$ARMED" in
true)
  echo "client key     armed: the switch renders ${KEY_PATH}, and crush's zai and gemini go through evo-x2's ai-meter"
  ;;
false)
  echo "client key     not armed: the encrypted key file does not carry broadwell's age recipient, so crush runs on the keyless providers (docs/services/broadwell.md, \"The client key\")"
  ;;
*)
  echo "client key     state unknown (${ARMED})"
  ;;
esac
echo "ai-meter door  ${DOOR}"
case "$RUNNER" in
true)
  # What a workflow writes after `runs-on`: each label without its type.
  runner_names=""
  for label in $RUNNER_LABELS; do runner_names="$runner_names ${label%%:*}"; done
  runner_token_note=""
  if [ "$RUNNER_TOKEN" = true ]; then
    runner_token_note=" (registration token declared: the first start registers the runner)"
  fi
  if [ "$RUNNER_SHARED" = true ]; then
    echo "runner         on: takes the jobs of evo-x2's labels first while it is idle (a job says runs-on: evo-x2 to stay off this machine), and runs-on${runner_names}, for ${RUNNER_URL}${runner_token_note}"
  else
    echo "runner         on: jobs whose workflow says runs-on${runner_names}, for ${RUNNER_URL}${runner_token_note}"
  fi
  ;;
*)
  echo "runner         off"
  ;;
esac
case "$BTOP_UNIT" in
'')
  echo "desktop        no btop window: a configuration from before it"
  ;;
*)
  echo "desktop        btop window: ${BTOP_UNIT}, btop updating every ${BTOP_UPDATE_MS} ms"
  ;;
esac
case "$NETBIRD" in
none)
  echo "netbird        no client: a configuration from before it"
  ;;
true)
  if [ "$NETBIRD_ARMED" = true ]; then
    echo "netbird        on: a peer of ${NETBIRD_MANAGEMENT} (enrollment key armed: the first start logs in)"
  else
    echo "netbird        on: the daemon runs, and is no peer until the enrollment key's file is armed (docs/services/broadwell.md, \"NetBird\")"
  fi
  ;;
*)
  echo "netbird        off"
  ;;
esac
case "$WATCHDOG" in
none)
  echo "watchdog       none: a configuration from before it"
  ;;
false)
  echo "watchdog       off"
  ;;
true)
  if [ "$WATCHDOG_ARMED" = true ]; then
    echo "watchdog       on: evo-x2 at ${WATCHDOG_WATCHED} and the DNS at ${WATCHDOG_DNS} probed every run (webhook armed: it pages)"
  else
    echo "watchdog       on: evo-x2 at ${WATCHDOG_WATCHED} and the DNS at ${WATCHDOG_DNS} probed every run (no webhook armed for this host: it probes and cannot page, docs/services/broadwell.md, \"The watchdog\")"
  fi
  ;;
esac
if [ -z "$LAN_ADDRESS1" ] || [ -z "$LAN_DNS" ]; then
  die "the broadwell configuration declares no static profile broadwell-lan (broadwell.staticAddress.enable); nothing was deployed"
fi
echo "lan profile    ${LAN_ADDRESS1}  resolvers ${LAN_DNS}"
# What a refusal protects: a deploy copies and activates, verify copies nothing.
if [ "$ACTION" = verify ]; then undone=verified; else undone=deployed; fi
# An installer stick booted at the machine's address leaves its own key in
# known_hosts (that stood from 2026-12-11 to 2026-12-14 on evo-x2, for this
# machine): ssh stops before it authenticates, and its sentence says why.
refuse_unreachable() {
  if [[ $1 == *"Host key verification failed"* ]]; then
    die "cannot SSH to ${TARGET}: its host key is not the one known_hosts holds for that address (an installer stick booted there leaves its own behind). Read the machine's key on its console (cat /etc/ssh/ssh_host_ed25519_key.pub), compare it, then drop the old lines with ssh-keygen -R ${TARGET#*@}; nothing was ${undone}"
  fi
  die "cannot SSH to ${TARGET} (broadwell must be up with root's key authorized); nothing was ${undone}"
}
ssh_err="$(ssh "${ssh_options[@]}" "$TARGET" true 2>&1)" || refuse_unreachable "$ssh_err"

if [ "$ACTION" = verify ]; then
  verify
fi

# Armed means a key file is encrypted for the recipient `.sops.yaml` binds to
# this host (the ai-meter client key, or the runner's registration token).
# That binding is a claim about the machine; this proves it, before anything
# is copied. sops-nix installs every secret in one transaction, so a file the
# machine cannot decrypt fails the activation. The recipient is derived here
# from the PUBLIC key the machine hands out: no private key leaves it.
if [ "$ARMED" = true ] || [ "$RUNNER_TOKEN" = true ]; then
  live_recipient="$(
    ssh "${ssh_options[@]}" "$TARGET" 'cat /etc/ssh/ssh_host_ed25519_key.pub' |
      ssh-to-age
  )" || die "could not derive broadwell's age recipient from its SSH host key; nothing was deployed"
  # ssh-to-age answers nothing, and exits 0, when the machine handed out no key.
  [[ $live_recipient =~ ^age1[a-z0-9]+$ ]] ||
    die "could not derive broadwell's age recipient from its SSH host key (the machine answered '${live_recipient}'); nothing was deployed"
  [ "$live_recipient" = "$RECIPIENT" ] ||
    die "broadwell's host key derives the age recipient ${live_recipient}, not ${RECIPIENT}, the one .sops.yaml binds to &broadwell: the switch could not decrypt the ai-meter client key. Encrypt the key file for this machine (docs/services/broadwell.md, \"The client key\"); nothing was deployed"
fi

build_options=()
if [ "$BUILD_HOST" != here ]; then
  # The flake as a store path, with every input of its lock: copied from
  # here, where the credentials that fetch them live. nixos-rebuild would
  # copy the flake alone and leave the inputs to the build host.
  nix flake archive --to "ssh://${BUILD_HOST}" "${FLAKE}" >/dev/null ||
    die "the flake and its inputs could not be copied to ${BUILD_HOST}; nothing was ${undone}"
  build_options=(--build-host "$BUILD_HOST")
fi
rebuild_rc=0
NIX_SSHOPTS="${ssh_options[*]}" nixos-rebuild "$ACTION" \
  --flake "${FLAKE}#broadwell" \
  --target-host "$TARGET" \
  "${build_options[@]}" \
  --no-write-lock-file || rebuild_rc=$?
if [ "$rebuild_rc" -ne 0 ]; then
  triage "$rebuild_rc"
fi

if [ "$ACTION" = "switch" ]; then
  echo "--- post-switch probe on ${TARGET}"
  # The script rides stdin, so the remote command stays a constant.
  probe_script="$(
    cat <<'PROBE'
      export PATH=/run/current-system/sw/bin:/usr/local/bin:/usr/bin:/bin
      printf 'host           %s\n' "$(hostname)"
      for unit in sshd NetworkManager greetd home-manager-lars; do
        printf '%-20s %s\n' "$unit" "$(systemctl is-active "$unit" 2>&1)"
      done
      printf '%-20s %s\n' "runner" "$(systemctl is-active "$RUNNER_UNIT" 2>&1)"
      # The btop window is a unit of lars' own manager.
      if [ -n "$BTOP_UNIT" ]; then
        printf '%-20s %s\n' "btop window" "$(runuser -u lars -- env XDG_RUNTIME_DIR="/run/user/$(id -u lars)" systemctl --user is-active "$BTOP_UNIT" 2>&1)"
      else
        printf '%-20s %s\n' "btop window" "none"
      fi
      # NetBird: the daemon's unit and what it says; whether this machine is
      # a peer is the verify's to say (it waits for the login).
      if [ -n "$NETBIRD_UNIT" ]; then
        netbird_says="$("${NETBIRD_UNIT%.service}" status 2>/dev/null | sed -n 's/^Daemon status: //p' | sed 's/^/ (/;s/$/)/')"
        printf '%-20s %s%s\n' "netbird" "$(systemctl is-active "$NETBIRD_UNIT" 2>&1)" "$netbird_says"
      else
        printf '%-20s %s\n' "netbird" "none"
      fi
      # The off-box watchdog: its timer, and what its newest run ended with
      # (empty until the first run is over; the verify reads the run itself).
      if [ -n "$WATCHDOG_TIMER" ]; then
        printf '%-20s %s (last run: %s)\n' "watchdog" "$(systemctl is-active "$WATCHDOG_TIMER" 2>&1)" "$(systemctl show -p Result --value "$WATCHDOG_UNIT" 2>&1)"
      else
        printf '%-20s %s\n' "watchdog" "none"
      fi
      # sops-nix adds no unit for an empty secrets set, so the key file is the fact.
      if [ -e "$KEY_PATH" ]; then state=rendered; else state="not rendered"; fi
      printf '%-20s %s\n' "client key" "${state}"
      # The door as this machine sees it: the body its crush rc gates on.
      printf '%-20s %s\n' "ai-meter door" "$(curl -fsS --max-time 3 "$DOOR" 2>&1)"
      printf 'connections  %s\n' "$(nmcli --terse --fields NAME,DEVICE connection show --active 2>&1 | tr '\n' ' ')"
      device="$(ip -4 route show default | awk '{print $5; exit}')"
      address="$(nmcli --terse --fields IP4.ADDRESS device show "$device" 2>&1 | head -n 1)"
      printf 'address       %s (%s)\n' "$address" "$device"
      printf 'resolver       %s\n' "$(grep ^nameserver /etc/resolv.conf | tr '\n' ' ')"
      printf 'ntp synced     %s\n' "$(timedatectl show -p NTPSynchronized --value 2>&1)"
      printf 'failed units   %s\n' "$(systemctl --failed --no-legend --plain 2>&1 | tr '\n' ';')"
PROBE
  )"
  probe_rc=0
  # The door's URL, the key's path and three unit names ride stdin in front of
  # the script, and the watchdog's two when the configuration declares it.
  probe_facts="$(printf 'DOOR=%s\nKEY_PATH=%s\nRUNNER_UNIT=%s\nBTOP_UNIT=%s\nNETBIRD_UNIT=%s\n' "$(quote "$DOOR")" "$(quote "$KEY_PATH")" "$(quote "$RUNNER_UNIT")" "$(quote "$BTOP_UNIT")" "$(quote "$NETBIRD_UNIT")")"
  if [ "$WATCHDOG" != none ]; then
    probe_facts="${probe_facts}"$'\n'"$(printf 'WATCHDOG_TIMER=%s\nWATCHDOG_UNIT=%s' "$(quote "$WATCHDOG_TIMER")" "$(quote "$WATCHDOG_UNIT")")"
  fi
  printf '%s\n%s\n' "$probe_facts" "$probe_script" |
    ssh "${ssh_options[@]}" "$TARGET" 'bash -s' || probe_rc=$?
  if [ "$probe_rc" -ne 0 ]; then
    echo "✗ nixos-rebuild exited 0, but the post-switch probe could not run (ssh exit code ${probe_rc}): broadwell may be restarting its network or sshd, or it may be stuck. Check it by hand before you trust it; on its console or over ssh, nixos-rebuild switch --rollback puts the previous generation back"
    echo "--- the whole machine, with a verdict: nix run .#deploy-broadwell -- verify"
    exit 3
  fi
  echo "--- the whole machine, with a verdict: nix run .#deploy-broadwell -- verify"
fi
