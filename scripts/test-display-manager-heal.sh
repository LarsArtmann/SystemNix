#!/usr/bin/env bash
# Fixture tests for scripts/display-manager-heal.sh.
#
# The healer runs from two root contexts (display-manager ExecStartPre and
# sddm PAM auth), so its user-bus calls are stubbed here instead of being
# pointed at a real user manager. Every leg asserts the healer's observable
# behaviour: what it stopped, in which order, what it warned about, and that
# a failed bus probe is never read as "no stale session units".
#
# Run: bash scripts/test-display-manager-heal.sh  (also a flake check)
set -uo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
HEALER="$REPO_ROOT/scripts/display-manager-heal.sh"

if [ ! -x "$HEALER" ] && [ ! -f "$HEALER" ]; then
  echo "healer not found: $HEALER" >&2
  exit 2
fi

BASE="${XDG_CACHE_HOME:-$HOME/.cache}"
WORK="$(mktemp -d "$BASE/display-manager-heal-test.XXXXXX" 2>/dev/null || mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/bin" "$WORK/state" "$WORK/run-user/1000"
LOG="$WORK/heal.log"
: >"$LOG"

cat >"$WORK/bin/systemctl" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$HEAL_LOG"
for last; do :; done
case "$*" in
  *"show-environment"*)
    [ "${HEAL_BUS_FAIL:-0}" = 1 ] && exit 1
    exit 0
    ;;
  *"--quiet is-active"*)
    [ -e "$HEAL_STATE/stopped:$last" ] && exit 3
    [ "${HEAL_STALE:-0}" = 1 ] && exit 0
    exit 3
    ;;
  *"--job-timeout"*)
    printf '%s\n' "systemctl: unrecognized option '--job-timeout'" >&2
    exit 1
    ;;
  *"--no-block stop"*)
    if [ "${HEAL_STOP_FAIL:-}" = "$last" ]; then
      exit 1
    fi
    : >"$HEAL_STATE/stopped:$last"
    exit 0
    ;;
  *"unset-environment"*|*"reset-failed"*|*"stop session-"*)
    exit 0
    ;;
  *)
    exit 0
    ;;
esac
EOF

cat >"$WORK/bin/loginctl" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$HEAL_LOG"
case "$*" in
  "list-sessions --no-legend")
    [ -n "${HEAL_SESSIONS:-}" ] && printf '%s\n' "$HEAL_SESSIONS"
    exit 0
    ;;
  "show-session "*"-p State --value")
    id="$2"
    eval "state=\"\${HEAL_STATE_$id:-active}\""
    printf '%s\n' "$state"
    exit 0
    ;;
  "show-session "*"-p Id")
    id="$2"
    [ -e "$HEAL_STATE/terminated:$id" ] && exit 1
    printf '%s\n' "$id"
    exit 0
    ;;
  "terminate-session "*)
    id="$2"
    : >"$HEAL_STATE/terminated:$id"
    exit 0
    ;;
  *)
    exit 0
    ;;
esac
EOF

cat >"$WORK/bin/wall" <<'EOF'
#!/bin/sh
printf 'wall %s\n' "$*" >> "$HEAL_LOG"
exit 0
EOF

cat >"$WORK/bin/jq" <<'EOF'
#!/bin/sh
printf '0\n'
EOF

cat >"$WORK/bin/getent" <<'EOF'
#!/bin/sh
printf 'lars:x:1000:1000::/home/lars:/bin/bash\n'
EOF

cat >"$WORK/bin/id" <<'EOF'
#!/bin/sh
printf '1000\n'
EOF

chmod +x "$WORK/bin/"*

PASS=0
FAIL=0
pass() {
  PASS=$((PASS + 1))
  printf '  ok   %s\n' "$1"
}
fail() {
  FAIL=$((FAIL + 1))
  printf '  FAIL %s\n' "$1"
}
assert_contains() {
  if grep -qF -- "$2" "$1"; then
    pass "contains: $2"
  else
    fail "missing: $2"
    sed 's/^/    /' "$1"
  fi
}
assert_not_contains() {
  if grep -qF -- "$2" "$1"; then
    fail "unexpected: $2"
  else
    pass "absent: $2"
  fi
}
reset() {
  : >"$LOG"
  rm -rf "$WORK/state"
  mkdir -p "$WORK/state"
  rm -rf "$WORK/run-user"
  mkdir -p "$WORK/run-user/1000"
  HEAL_SESSIONS=""
  HEAL_STATE_c8=""
  HEAL_STALE=0
  HEAL_BUS_FAIL=0
  HEAL_STOP_FAIL=""
}
run_healer() {
  env \
    PATH="$WORK/bin:$PATH" \
    HEAL_LOG="$LOG" \
    HEAL_STATE="$WORK/state" \
    HEAL_RUNTIME_ROOT="$WORK/run-user" \
    HEAL_SESSIONS="${HEAL_SESSIONS:-}" \
    HEAL_BUS_FAIL="${HEAL_BUS_FAIL:-0}" \
    HEAL_STALE="${HEAL_STALE:-0}" \
    HEAL_STOP_FAIL="${HEAL_STOP_FAIL:-}" \
    HEAL_STATE_c8="${HEAL_STATE_c8:-}" \
    bash "$HEALER" --user lars --unit niri.service --unit dms.service --storm-threshold 50 "$@" 2>&1 | tee -a "$LOG"
}

echo "=== live graphical session: no stop, no environment scrub ==="
reset
HEAL_SESSIONS=$'14040 1000 lars seat0 4121876 user tty2 no -'
out="$(run_healer)" || {
  fail "healer exited non-zero on a live session"
  printf '%s\n' "$out" | sed 's/^/    /'
}
assert_contains "$LOG" "active graphical session (14040)"
assert_not_contains "$LOG" "--no-block stop"
assert_not_contains "$LOG" "unset-environment"

echo "=== stale niri/dms: target first, units, env scrub, reset, sockets ==="
reset
HEAL_STALE=1
: >"$WORK/run-user/1000/wayland-test"
: >"$WORK/run-user/1000/niri.wayland-1.123.sock"
: >"$WORK/run-user/1000/dms-migrate-1000-test.lock"
out="$(run_healer)" || fail "healer exited non-zero on stale units"
assert_contains "$LOG" "stale headless session unit(s): niri.service dms.service"
assert_contains "$LOG" "unset-environment XDG_SESSION_ID XDG_VTNR WAYLAND_DISPLAY DISPLAY XDG_SESSION_TYPE XDG_CURRENT_DESKTOP NIRI_SOCKET"
assert_contains "$LOG" "--no-block stop graphical-session.target"
assert_contains "$LOG" "--no-block stop niri.service"
assert_contains "$LOG" "--no-block stop dms.service"
assert_contains "$LOG" "reset-failed"
assert_contains "$LOG" "Healed: stopped niri.service dms.service"
if grep -qF -- "--machine=lars@.host" "$LOG"; then
  pass "user-bus calls use --machine=lars@.host"
else
  fail "no --machine=lars@.host call"
fi
target_line=$(grep -nF -- "--no-block stop graphical-session.target" "$LOG" | head -1 | cut -d: -f1)
niri_line=$(grep -nF -- "--no-block stop niri.service" "$LOG" | head -1 | cut -d: -f1)
if [ -n "$target_line" ] && [ -n "$niri_line" ] && [ "$target_line" -lt "$niri_line" ]; then
  pass "graphical-session.target is stopped before niri.service"
else
  fail "target stop is not before niri stop (target=$target_line niri=$niri_line)"
fi
for path in wayland-test niri.wayland-1.123.sock dms-migrate-1000-test.lock; do
  if [ ! -e "$WORK/run-user/1000/$path" ]; then
    pass "removed stale runtime file: $path"
  else
    fail "runtime file survived: $path"
  fi
done

echo "=== unreachable user bus: WARN, no stop ==="
reset
HEAL_BUS_FAIL=1
out="$(run_healer)" || fail "healer exited non-zero on an unreachable bus"
assert_contains "$LOG" "cannot reach the user manager"
assert_not_contains "$LOG" "--no-block stop"

echo "=== no stale units: clean verdict, no stop ==="
reset
out="$(run_healer)" || fail "healer exited non-zero with no stale units"
assert_contains "$LOG" "no stale session units"
assert_not_contains "$LOG" "--no-block stop"

echo "=== no lingering user manager: no systemctl call ==="
reset
rm -rf "$WORK/run-user/1000"
out="$(run_healer)" 2>/dev/null || out="$(run_healer)"
assert_contains "$LOG" "no lingering session manager"
if [ -s "$LOG" ]; then
  if grep -qF -- "systemctl" "$LOG"; then
    fail "called systemctl without a user manager"
  else
    pass "no systemctl call without a user manager"
  fi
else
  pass "no systemctl call without a user manager"
fi

echo "=== closing greeter: reaped by --reap-greeters ==="
reset
HEAL_SESSIONS=$'c8 175 sddm seat0 4105919 greeter tty1 no -'
HEAL_STATE_c8=closing
out="$(run_healer --reap-greeters)" || fail "healer exited non-zero while reaping"
assert_contains "$LOG" "stuck in state 'closing'"
assert_contains "$LOG" "terminate-session c8"
assert_contains "$LOG" "stop session-c8.scope"
assert_contains "$LOG" "Reaped stuck greeter session 'c8'"

echo "=== active greeter: skipped by --reap-greeters ==="
reset
HEAL_SESSIONS=$'c8 175 sddm seat0 4105919 greeter tty1 no -'
out="$(run_healer --reap-greeters)" || fail "healer exited non-zero with an active greeter"
assert_not_contains "$LOG" "terminate-session c8"
assert_not_contains "$LOG" "Reaped stuck greeter session"

echo "=== survivor: WARN names the unit and the --machine fix ==="
reset
HEAL_STALE=1
HEAL_STOP_FAIL=niri.service
out="$(run_healer)" || fail "healer exited non-zero on a survivor"
assert_contains "$LOG" "Could not stop niri.service"
assert_contains "$LOG" "sudo systemctl --user --machine=lars@.host stop niri.service"

echo "=== stale path uses --machine for every user-manager call ==="
reset
HEAL_STALE=1
out="$(run_healer)" >/dev/null || fail "healer exited non-zero"
if grep -E -- '--user --quiet|--user --no-block|--user reset-failed|--user unset-environment' "$LOG" | grep -vq -- '--machine='; then
  fail "a user-manager systemctl call lacks --machine"
else
  pass "every user-manager systemctl call carries --machine"
fi

echo
if [ "$FAIL" -eq 0 ]; then
  echo "PASS: $PASS checks"
  exit 0
fi
echo "FAIL: $FAIL checks failed, $PASS passed"
exit 1
