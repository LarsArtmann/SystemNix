#!/usr/bin/env bash
# Deploy kaby over SSH: build on this host, copy the closure, switch there.
# Generations and boot entries on kaby are managed by nixos-rebuild.
#
# The shape of scripts/rpi3-deploy.sh, minus the DNS failover probes: kaby is
# a standalone server, nothing on it serves the household. What is kaby's
# own: the target address is the box's DNS record (kaby.lanAddress, the value
# both resolvers hand out for kaby.home.lan), and the script says whether the
# provider keys are armed, because that decides whether the switch brings
# crush its keys or leaves it on the keyless providers.
set -euo pipefail

usage() {
  cat <<'EOF'
usage: nix run .#deploy-kaby -- [action] [flake-url]

  action     switch (default), boot, test, build or dry-activate
  flake-url  defaults to the flake in the current directory

The target is root@<kaby.lanAddress> of the kaby configuration, so the
address has one source of truth (the DNS record of kaby.home.lan);
KABY_TARGET=user@host overrides it.
EOF
}

die() {
  echo "✗ $*" >&2
  exit 1
}

# The facts that explain a failed switch are on kaby, so they are collected
# in one more login. They only inform: the exit code stays nixos-rebuild's.
triage() {
  local code="$1" expected triage_script triage_rc=0
  echo "--- triage: nixos-rebuild exited with code ${code}"

  # Only a failed switch pays for this evaluation, and a failing one must not
  # hide the rest.
  expected="$(nix eval --raw "${FLAKE}#nixosConfigurations.kaby.config.system.build.toplevel")" || expected=unknown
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
  # in exit 0, so a non-zero status here means kaby was not reached, not that
  # a command failed.
  printf "EXPECTED='%s'\n%s\n" "${expected//\'/\'\\\'\'}" "$triage_script" |
    ssh -o BatchMode=yes -o ConnectTimeout=10 "$TARGET" 'bash -s' || triage_rc=$?
  if [ "$triage_rc" -ne 0 ]; then
    echo "✗ kaby could not be reached for the triage (ssh exit code ${triage_rc}); check it by hand"
  fi
  echo "--- end of triage"
  exit "$code"
}

# Every attempt, refusals included, goes to one log: the script runs itself
# once more as a child and pipes that run through tee. A child process keeps
# set -e in force in the body, and the log is complete once its path is
# printed again at the end.
if [ -z "${KABY_DEPLOY_LOGGED:-}" ]; then
  LOG_DIR="$HOME/.cache/kaby"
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
    KABY_DEPLOY_LOGGED=1 "$BASH" "$0" "$@"
  } 2>&1 | tee "$LOG" || rc=${PIPESTATUS[0]}
  # The last line never changes the exit code.
  echo "log: $LOG (exit code ${rc})" | tee -a "$LOG" || true
  exit "$rc"
fi
unset KABY_DEPLOY_LOGGED

ACTION="${1:-switch}"
case "$ACTION" in
-h | --help)
  usage
  exit 0
  ;;
switch | boot | test | build | dry-activate)
  shift || true
  ;;
*)
  usage >&2
  die "unknown action '$ACTION' (expected switch, boot, test, build or dry-activate); nothing was deployed"
  ;;
esac
FLAKE="${1:-.}"

# One evaluation for everything the deploy reads from the configuration.
facts="$(nix eval --json "${FLAKE}#nixosConfigurations.kaby" \
  --apply 'c: {
    address = c.config.kaby.lanAddress;
    armed = c.config.kaby.crush.providerKeysArmed;
  }')" || die "the kaby configuration did not evaluate; nothing was deployed"
KABY_ADDRESS="$(printf '%s' "$facts" | jq -r .address)"
ARMED="$(printf '%s' "$facts" | jq -r .armed)"

TARGET="${KABY_TARGET:-root@${KABY_ADDRESS}}"

echo "=== kaby deploy: ${ACTION} -> ${TARGET} (flake ${FLAKE}) ==="
case "$ARMED" in
true)
  echo "provider keys  armed: the switch installs the three key files under /run/secrets"
  ;;
false)
  echo "provider keys  not armed: kaby's age recipient is not registered, so crush runs on the keyless providers (docs/services/kaby.md, \"Provider keys\")"
  ;;
*)
  echo "provider keys  state unknown (${ARMED})"
  ;;
esac
ssh -o BatchMode=yes -o ConnectTimeout=10 "$TARGET" true ||
  die "cannot SSH to ${TARGET} (kaby must be up with root's key authorized); nothing was deployed"

rebuild_rc=0
nixos-rebuild "$ACTION" \
  --flake "${FLAKE}#kaby" \
  --target-host "$TARGET" \
  --no-write-lock-file || rebuild_rc=$?
if [ "$rebuild_rc" -ne 0 ]; then
  triage "$rebuild_rc"
fi

if [ "$ACTION" = "switch" ]; then
  echo "--- post-switch probe on ${TARGET}"
  # The address rides stdin in front of the script, so the remote command
  # stays a constant.
  probe_script="$(
    cat <<'PROBE'
      export PATH=/run/current-system/sw/bin:/usr/local/bin:/usr/bin:/bin
      printf 'host           %s\n' "$(hostname)"
      for unit in sshd NetworkManager home-manager-lars; do
        printf '%-20s %s\n' "$unit" "$(systemctl is-active "$unit" 2>&1)"
      done
      # A oneshot without RemainAfterExit reads inactive after a good run (the
      # VM test of 2026-12-11): its result is the fact, not its unit state.
      printf '%-20s %s\n' sops-install-secrets "$(systemctl show -p Result --value sops-install-secrets.service 2>&1)"
      printf 'connections    %s\n' "$(nmcli --terse --fields NAME,DEVICE connection show --active 2>&1 | tr '\n' ' ')"
      device="$(nmcli --terse --fields GENERAL.DEVICE connection show kaby-lan 2>&1 | head -n 1)"
      printf 'address        %s\n' "$(nmcli --terse --fields IP4.ADDRESS device show "$device" 2>&1 | head -n 1)"
      printf 'resolver       %s\n' "$(grep ^nameserver /etc/resolv.conf | tr '\n' ' ')"
      answer="$(dig +short +time=3 +tries=1 kaby.home.lan 2>&1 | head -n 1)"
      if [ "$answer" = "$EXPECTED" ]; then verdict=is; else verdict="is NOT"; fi
      printf 'own name       %s (%s %s, so the resolvers do or do not carry the record)\n' "$answer" "$verdict" "$EXPECTED"
      printf 'ntp synced     %s\n' "$(timedatectl show -p NTPSynchronized --value 2>&1)"
      printf 'failed units   %s\n' "$(systemctl --failed --no-legend --plain 2>&1 | tr '\n' ';')"
PROBE
  )"
  probe_rc=0
  {
    printf 'EXPECTED=%s\n' "$KABY_ADDRESS"
    printf '%s\n' "$probe_script"
  } | ssh -o BatchMode=yes -o ConnectTimeout=10 "$TARGET" 'bash -s' || probe_rc=$?
  [ "$probe_rc" -eq 0 ] || echo "✗ the post-switch probe could not run; check kaby by hand"
fi
