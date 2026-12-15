#!/usr/bin/env bash
# Deploy rpi3-dns to the Pi over SSH: build on this host, copy the closure,
# switch there. Generations and boot entries on the Pi are managed by
# nixos-rebuild.
set -euo pipefail

usage() {
  cat <<'EOF'
usage: nix run .#deploy-rpi3 -- [action] [flake-url]

  action     switch (default), boot, test, build or dry-activate
  flake-url  defaults to the flake in the current directory

The target is root@<networking.local.piIP> of the rpi3-dns configuration, so
the address has one source of truth; RPI3_TARGET=user@host overrides it.

After switch the Pi is probed. Its resolver answers nothing for about half a
minute after every start, so the probe waits up to RPI3_RESOLVER_WAIT seconds
(120) for one answer. Exit code 3 then means the switch completed and the
resolver stayed silent; 0 skips the wait.
EOF
}

die() {
  echo "✗ $*" >&2
  exit 1
}

# The facts that explain a failed switch are on the Pi, so they are collected
# in one more login. They only inform: the exit code stays nixos-rebuild's.
triage() {
  local code="$1" expected triage_script triage_rc=0
  echo "--- triage: nixos-rebuild exited with code ${code}"

  # Only a failed switch pays for this evaluation, and a failing one must not
  # hide the rest.
  expected="$(nix eval --raw "${FLAKE}#nixosConfigurations.rpi3-dns.config.system.build.toplevel")" || expected=unknown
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
  # The expected system rides stdin in front of the script, like the
  # block-page probe's address. The script ends in exit 0, so a non-zero
  # status here means the Pi was not reached, not that a command failed.
  printf "EXPECTED='%s'\n%s\n" "${expected//\'/\'\\\'\'}" "$triage_script" |
    ssh -o BatchMode=yes -o ConnectTimeout=10 "$TARGET" 'bash -s' || triage_rc=$?
  if [ "$triage_rc" -ne 0 ]; then
    echo "✗ the Pi could not be reached for the triage (ssh exit code ${triage_rc}); check it by hand"
  fi
  echo "--- end of triage"
  exit "$code"
}

# Every attempt, refusals included, goes to one log: the script runs itself
# once more as a child and pipes that run through tee. A child process keeps
# set -e in force in the body, and the log is complete once its path is
# printed again at the end.
if [ -z "${RPI3_DEPLOY_LOGGED:-}" ]; then
  LOG_DIR="$HOME/.cache/rpi3"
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
    RPI3_DEPLOY_LOGGED=1 "$BASH" "$0" "$@"
  } 2>&1 | tee "$LOG" || rc=${PIPESTATUS[0]}
  # The last line never changes the exit code.
  echo "log: $LOG (exit code ${rc})" | tee -a "$LOG" || true
  exit "$rc"
fi
unset RPI3_DEPLOY_LOGGED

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

TARGET="${RPI3_TARGET:-}"
if [ -z "$TARGET" ]; then
  PI_IP="$(nix eval --raw "${FLAKE}#nixosConfigurations.rpi3-dns.config.networking.local.piIP")"
  TARGET="root@${PI_IP}"
fi

echo "=== rpi3-dns deploy: ${ACTION} -> ${TARGET} (flake ${FLAKE}) ==="
ssh -o BatchMode=yes -o ConnectTimeout=10 "$TARGET" true ||
  die "cannot SSH to ${TARGET} (the Pi must be up on Ethernet with root's key authorized); nothing was deployed"

rebuild_rc=0
nixos-rebuild "$ACTION" \
  --flake "${FLAKE}#rpi3-dns" \
  --target-host "$TARGET" \
  --no-write-lock-file || rebuild_rc=$?
if [ "$rebuild_rc" -ne 0 ]; then
  triage "$rebuild_rc"
fi

if [ "$ACTION" = "switch" ]; then
  echo "--- post-switch probe on ${TARGET}"
  # dnsblockd answers nothing for about 35 s after every start, until its
  # blocklists are loaded (deploy 6: started 17:28:04, first answer 17:28:40),
  # so the DNS legs read right after the switch came out blank while nothing
  # was wrong. This login waits for one answer before it reads them, and the
  # block-page login below runs after it. A resolver that stays silent ends
  # the script with exit code 3: the switch is on the Pi, its DNS is not up.
  resolver_wait="${RPI3_RESOLVER_WAIT:-120}"
  case "$resolver_wait" in
  '' | *[!0-9]*)
    die "RPI3_RESOLVER_WAIT must be a whole number of seconds, not '${resolver_wait}' (the switch itself completed; the probe did not run)"
    ;;
  esac
  # The wait rides stdin in front of the script, like the block-page probe's
  # address and ports, so the remote command stays a constant.
  resolver_script="$(
    cat <<'PROBE'
      export PATH=/run/current-system/sw/bin:/usr/local/bin:/usr/bin:/bin
      for unit in dnsblockd keepalived; do
        printf "%-14s %s\n" "$unit" "$(systemctl is-active "$unit" 2>&1)"
      done
      printf "dnsblockd mem  %s\n" "$(systemctl show dnsblockd -p MemoryCurrent --value 2>&1)"
      printf "resolver       %s\n" "$(grep ^nameserver /etc/resolv.conf | tr "\n" " ")"
      printf "resolver wait  up to %s s for an answer to home.lan @127.0.0.1\n" "$RESOLVER_WAIT"
      began=$SECONDS
      answer=""
      while [ "$RESOLVER_WAIT" -gt 0 ] && [ $((SECONDS - began)) -lt "$RESOLVER_WAIT" ]; do
        answer="$(dig +short +time=2 +tries=1 home.lan @127.0.0.1 2>/dev/null | head -n 1)"
        [ -n "$answer" ] && break
        sleep 2
      done
      waited=$((SECONDS - began))
      if [ -n "$answer" ]; then
        printf "resolver ready %s s later (home.lan answers %s)\n" "$waited" "$answer"
      elif [ "$RESOLVER_WAIT" -eq 0 ]; then
        printf "resolver ready not waited for (RPI3_RESOLVER_WAIT=0)\n"
      else
        printf "✗ resolver     no answer to home.lan @127.0.0.1 in %s s: dnsblockd %s, %s restarts. Its last lines:\n" "$waited" \
          "$(systemctl is-active dnsblockd 2>&1)" "$(systemctl show dnsblockd -p NRestarts --value 2>&1)"
        journalctl -u dnsblockd -n 8 --no-pager -o cat 2>&1 | cut -c1-200
      fi
      printf "local answer   %s\n" "$(dig +short +time=3 +tries=1 home.lan @127.0.0.1 2>&1 | head -n 1)"
      printf "forward answer %s\n" "$(dig +short +time=3 +tries=1 example.com @127.0.0.1 2>&1 | head -n 1)"
      printf "ntp synced     %s\n" "$(timedatectl show -p NTPSynchronized --value 2>&1)"
      [ -n "$answer" ] || [ "$RESOLVER_WAIT" -eq 0 ] || exit 3
PROBE
  )"
  resolver_rc=0
  {
    printf 'RESOLVER_WAIT=%s\n' "$resolver_wait"
    printf '%s\n' "$resolver_script"
  } | ssh -o BatchMode=yes -o ConnectTimeout=10 "$TARGET" 'bash -s' || resolver_rc=$?
  resolver_silent=0
  if [ "$resolver_rc" -eq 3 ]; then
    resolver_silent=1
    echo "✗ nixos-rebuild exited 0, but the Pi's resolver answered nothing for ${resolver_wait} s after the switch: read the dnsblockd journal on the Pi (docs/services/rpi3-dns.md) before trusting this deploy"
  elif [ "$resolver_rc" -ne 0 ]; then
    echo "✗ the post-switch probe could not run; check the Pi by hand"
  fi

  # The block-page listener binds one LAN address. A firewall without its
  # ports turns every block page into a connection timeout while every DNS
  # probe above stays green, so the listener is probed on its own.
  listener="$(nix eval --json "${FLAKE}#nixosConfigurations.rpi3-dns" \
    --apply 'c: {
      ip = c.config.services.dns-blocker.blockIP;
      http = c.config.services.dns-blocker.blockPort;
      tls = c.config.services.dns-blocker.blockTLSPort;
    }' 2>/dev/null)" || listener=""
  BLOCK_IP="$(printf '%s' "$listener" | sed -n 's/.*"ip":"\([^"]*\)".*/\1/p')"
  BLOCK_PORT="$(printf '%s' "$listener" | sed -n 's/.*"http":\([0-9]*\).*/\1/p')"
  BLOCK_TLS_PORT="$(printf '%s' "$listener" | sed -n 's/.*"tls":\([0-9]*\).*/\1/p')"
  if [ -z "$BLOCK_IP" ] || [ -z "$BLOCK_PORT" ] || [ -z "$BLOCK_TLS_PORT" ]; then
    echo "✗ block-page probe skipped: the listener's address and ports did not evaluate"
  else
    # The listener's address and ports ride stdin in front of the script, so
    # the remote command stays a constant.
    probe_script="$(
      cat <<'PROBE'
        export PATH=/run/current-system/sw/bin:/usr/local/bin:/usr/bin:/bin
        accepted=0
        for port in "$BLOCK_PORT" "$BLOCK_TLS_PORT"; do
          hits="$(iptables -S nixos-fw 2>/dev/null | grep -c -- "--dport ${port} ")"
          [ "$hits" -gt 0 ] && accepted=$((accepted + 1))
        done
        printf 'block ports    %s of 2 accepted by nixos-fw (%s, %s)\n' "$accepted" "$BLOCK_PORT" "$BLOCK_TLS_PORT"
        code="$(timeout 6 bash -c "exec 3<>/dev/tcp/${BLOCK_IP}/${BLOCK_PORT} && printf 'GET / HTTP/1.0\r\nHost: doubleclick.net\r\n\r\n' >&3 && head -n 1 <&3" 2>&1 | tr -d '\r')"
        printf 'block page     %s\n' "${code:-no answer on ${BLOCK_IP}:${BLOCK_PORT}}"
PROBE
    )"
    probe_rc=0
    {
      printf 'BLOCK_IP=%s\nBLOCK_PORT=%s\nBLOCK_TLS_PORT=%s\n' "$BLOCK_IP" "$BLOCK_PORT" "$BLOCK_TLS_PORT"
      printf '%s\n' "$probe_script"
    } | ssh -o BatchMode=yes -o ConnectTimeout=10 "$TARGET" 'bash -s' || probe_rc=$?
    [ "$probe_rc" -eq 0 ] || echo "✗ the block-page probe could not run; check the Pi by hand"
  fi
  [ "$resolver_silent" -eq 0 ] || exit 3
fi
