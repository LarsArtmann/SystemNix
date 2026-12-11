#!/usr/bin/env bash
# Regression fixture for the kernel memcg-OOM walk of the system-health
# collector (modules/nixos/services/system-health.nix): the timeout replay.
#
# WHY (2026-12-11): every journalctl call pays a fixed cold read (it opens
# all ~100 journal files and probes an index in each), so under the nightly
# IO storms the walk's `timeout 30` expired on 229 of 4905 runs in 7.4 days,
# and every timed-out run failed the "Memcg OOM Collector" check (123 timeout
# streaks, the longest 36 minutes). The walk now persists its last COMPLETED
# capture, and a TIMED-OUT scan replays it while it is younger than
# MEMCG_OOM_MAX_STALE. Nothing else about the fail-closed contract moved.
#
# What is pinned, by driving the REAL functions and the REAL consume block
# extracted from the staged module (never a hand-copied twin):
#   completed scan             → total, scrape_errors 0, capture persisted
#   timeout + fresh capture    → replayed total, scrape_errors 0, raw refilled
#   timeout at the budget edge (budget-1 replays, budget and budget+1 do not)
#   timeout without a usable capture (missing, empty, corrupt header,
#                                stamped in the future) → fail closed
#   any other failure (rc 2, rc 127, the 2026-11-15 literal `$?` status,
#                                missing status file, missing raw) → fail
#                                closed, never replayed
#   two mutation legs prove the fixture can fail (the budget operator, the
#   124-only gate)
# Static wiring pins: one budget literal, both call sites, the walk line,
# the state-file name under the tmp reaper pattern, the Gatus anchored
# patterns, the emission still reading the (replayed) raw file.
set -uo pipefail

MODULE="${1:?usage: test-system-health-memcg-oom.sh <path/to/system-health.nix>}"

PASS_CNT=0
FAIL_CNT=0
ok() { PASS_CNT=$((PASS_CNT + 1)); }
bad() {
  echo "FAIL: $1" >&2
  FAIL_CNT=$((FAIL_CNT + 1))
}

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# ── Extraction from the staged module ───────────────────────────────────
# Nix indented string to shell: `''${` is `${`, `''` is `'`. Fails closed
# on anything these two rules cannot undo (a `''` left behind).
unescape_nix() {
  local out
  out="$(sed -e "s/''\\\$[{]/\${/g" -e "s/''/'/g")" || return 1
  case "$out" in
    *"''"*) return 1 ;;
  esac
  printf '%s\n' "$out"
}

extract_fn() { # extract_fn <function name> → dedented, unescaped function source
  local name="$1" body
  body="$(awk -v n="$name" '
    index($0, "          " n "() {") == 1 { on = 1 }
    on { print }
    on && $0 == "          }" { exit }
  ' "$MODULE")"
  if [ -z "$body" ]; then
    bad "wiring: function $name not found in $(basename "$MODULE") (moved, renamed or reformatted past extraction)"
    return 1
  fi
  printf '%s\n' "$body" | sed 's/^          //' | unescape_nix
}

extract_block() { # → the memcg consume block, dedented and unescaped
  local body
  body="$(awk '
    index($0, "MEMCG_OOM_WALK_LAUNCHED:-0}\" = 1 ]; then") { on = 1 }
    on { print }
    on && $0 == "            fi" { exit }
  ' "$MODULE")"
  if [ -z "$body" ]; then
    bad "wiring: the memcg consume block was not found in $(basename "$MODULE")"
    return 1
  fi
  printf '%s\n' "$body" | sed 's/^            //' | unescape_nix
}

FN_REMEMBER=""
FN_REPLAY=""
BLOCK=""
FN_REMEMBER="$(extract_fn memcg_oom_remember)" || true
FN_REPLAY="$(extract_fn memcg_oom_replay)" || true
BLOCK="$(extract_block)" || true
for name in FN_REMEMBER FN_REPLAY BLOCK; do
  if [ -z "${!name}" ]; then
    echo "$PASS_CNT passed, $FAIL_CNT failed"
    exit 1
  fi
done
ok
ok
ok

# The budget is read from the module so the boundary legs always follow its
# literal; it must be defined exactly once.
BUDGET=""
BUDGET="$(grep -oE 'MEMCG_OOM_MAX_STALE=[0-9]+' "$MODULE" | cut -d= -f2)"
if [ "$(printf '%s\n' "$BUDGET" | grep -c .)" -eq 1 ] && [ "${BUDGET:-0}" -gt 0 ]; then ok; else bad "wiring: MEMCG_OOM_MAX_STALE is not defined exactly once"; fi
BUDGET="${BUDGET:-7200}"

RAW_A="oom-kill:constraint=CONSTRAINT_MEMCG,nodemask=(null),cpuset=/,mems_allowed=0,oom_memcg=/system.slice/tq-agent-pool.service,task=nix,pid=1,uid=1000"
RAW_B="oom-kill:constraint=CONSTRAINT_MEMCG,nodemask=(null),cpuset=/,mems_allowed=0,oom_memcg=/system.slice/llama-chat.service,task=llama-server,pid=2,uid=1000"

STATE_RAW=""
# run_case <status file text|MISSING> <raw file text|MISSING> <state age in seconds|NOSTATE|CORRUPT|EMPTYSTATE>
# Sets OUT to "total=[..] errors=[..]"; STATE_RAW feeds the capture body.
run_case() {
  local status="$1" raw="$2" state="$3" dir="$WORK/case" now
  rm -rf "$dir"
  mkdir -p "$dir"
  now=$(date +%s)
  if [ "$status" != MISSING ]; then printf '%s\n' "$status" >"$dir/status"; fi
  if [ "$raw" != MISSING ]; then
    if [ -n "$raw" ]; then printf '%s\n' "$raw" >"$dir/raw"; else : >"$dir/raw"; fi
  fi
  case "$state" in
    NOSTATE) ;;
    CORRUPT) printf 'garbage\n' >"$dir/state" ;;
    EMPTYSTATE) : >"$dir/state" ;;
    *)
      {
        printf '%s\n' "$((now - state))"
        if [ -n "$STATE_RAW" ]; then printf '%s\n' "$STATE_RAW"; fi
      } >"$dir/state"
      ;;
  esac
  {
    echo "set -euo pipefail"
    printf '%s\n' "$FN_REMEMBER"
    printf '%s\n' "${REPLAY_OVERRIDE:-$FN_REPLAY}"
    # The launch-block state a launched walk starts from (SCRAPE_ERRORS
    # reset to 0; a failure is what sets it back to 1).
    echo 'MEMCG_OOM_TOTAL=""'
    echo 'MEMCG_OOM_SCRAPE_ERRORS=0'
    echo 'MEMCG_OOM_WALK_LAUNCHED=1'
    printf '%s\n' "$BLOCK"
    echo 'printf "total=[%s] errors=[%s]\n" "$MEMCG_OOM_TOTAL" "$MEMCG_OOM_SCRAPE_ERRORS"'
  } >"$dir/run.sh"
  OUT=""
  OUT="$(NOW_EPOCH="$now" MEMCG_OOM_STATUS_FILE="$dir/status" MEMCG_OOM_RAW="$dir/raw" \
    MEMCG_OOM_STATE="$dir/state" MEMCG_OOM_MAX_STALE="$BUDGET" bash "$dir/run.sh" 2>"$dir/stderr")" || OUT="$OUT rc=$?"
  NOW="$now"
}

# assert_out <description> <expected OUT>
assert_out() {
  if [ "$OUT" = "$2" ]; then ok; else bad "$1: got '$OUT', want '$2'"; fi
}

# ── Completed scans ─────────────────────────────────────────────────────
STATE_RAW=""
run_case 0 "$RAW_A
$RAW_B" NOSTATE
assert_out "completed scan rc 0 with two lines" "total=[2] errors=[0]"
if [ "$(cat "$WORK/case/state")" = "$NOW
$RAW_A
$RAW_B" ]; then ok; else bad "completed scan is not persisted as <epoch> + raw lines"; fi
leftover=""
for entry in "$WORK"/case/*; do
  case "${entry##*/}" in
    status | raw | state | run.sh | stderr) ;;
    *) leftover="$leftover ${entry##*/}" ;;
  esac
done
if [ -z "$leftover" ]; then ok; else bad "persist left a tmp corpse behind:$leftover"; fi

run_case 1 "" NOSTATE
assert_out "completed scan rc 1, zero kills" "total=[0] errors=[0]"
if [ "$(cat "$WORK/case/state")" = "$NOW" ]; then ok; else bad "a zero-kill capture is not persisted as the bare epoch line"; fi

# A second completed scan replaces the capture (no stale lines survive).
run_case 0 "$RAW_B" 3600
assert_out "a later completed scan emits its own lines" "total=[1] errors=[0]"
if [ "$(cat "$WORK/case/state")" = "$NOW
$RAW_B" ]; then ok; else bad "a later completed scan did not replace the persisted capture"; fi

# ── Timed-out scan with a usable capture: replay ────────────────────────
STATE_RAW="$RAW_A
$RAW_B"
run_case 124 MISSING 0
assert_out "timeout, capture from this run" "total=[2] errors=[0]"
if grep -q 'replaying the last good capture' "$WORK/case/stderr" && grep -q 'memcg oom journal scan failed (status 124)' "$WORK/case/stderr"; then ok; else bad "a replay must log the failed scan AND the replay line"; fi
if [ "$(cat "$WORK/case/raw")" = "$RAW_A
$RAW_B" ]; then ok; else bad "the replay did not refill the raw capture file"; fi

run_case 124 MISSING "$((BUDGET - 1))"
assert_out "timeout, capture ${BUDGET}-1s old (replays)" "total=[2] errors=[0]"

STATE_RAW=""
run_case 124 MISSING 60
assert_out "timeout, replay of a zero-kill capture" "total=[0] errors=[0]"

# ── Timed-out scan without a usable capture: fail closed ────────────────
STATE_RAW="$RAW_A"
run_case 124 MISSING "$BUDGET"
assert_out "timeout, capture exactly ${BUDGET}s old (fail closed)" "total=[] errors=[1]"

run_case 124 MISSING "$((BUDGET + 1))"
assert_out "timeout, capture ${BUDGET}+1s old (fail closed)" "total=[] errors=[1]"

run_case 124 MISSING NOSTATE
assert_out "timeout, no capture yet (fail closed)" "total=[] errors=[1]"

run_case 124 MISSING CORRUPT
assert_out "timeout, corrupt capture header (fail closed)" "total=[] errors=[1]"

run_case 124 MISSING EMPTYSTATE
assert_out "timeout, empty capture file (fail closed)" "total=[] errors=[1]"

run_case 124 MISSING -60
assert_out "timeout, capture stamped in the future (fail closed)" "total=[] errors=[1]"
if grep -q 'replaying the last good capture' "$WORK/case/stderr"; then bad "a future-stamped capture must not log a replay"; else ok; fi

# ── Every other failure keeps failing closed, capture or not ────────────
STATE_RAW="$RAW_A"
run_case 2 MISSING 0
assert_out "journalctl rc 2 with a fresh capture (never replayed)" "total=[] errors=[1]"

run_case 127 MISSING 0
assert_out "journalctl rc 127 with a fresh capture (never replayed)" "total=[] errors=[1]"

run_case '$?' MISSING 0
assert_out "the 2026-11-15 literal \$? status with a fresh capture (fail closed)" "total=[] errors=[1]"

run_case MISSING MISSING 0
assert_out "missing status file with a fresh capture (fail closed)" "total=[] errors=[1]"

run_case 0 MISSING 0
assert_out "status 0 but the raw capture is missing (fail closed)" "total=[] errors=[1]"

# ── Mutation legs: the fixture must be able to fail ─────────────────────
REPLAY_OVERRIDE="$(printf '%s\n' "$FN_REPLAY" | sed 's/-lt "\$MEMCG_OOM_MAX_STALE"/-le "$MEMCG_OOM_MAX_STALE"/')"
if [ "$REPLAY_OVERRIDE" = "$FN_REPLAY" ]; then
  bad "mutation leg 1: the budget operator line was not found in the extracted function"
else
  run_case 124 MISSING "$BUDGET"
  if [ "$OUT" = "total=[1] errors=[0]" ]; then ok; else bad "mutation leg 1 (-lt to -le) did not turn the boundary into a replay: got '$OUT'"; fi
fi

REPLAY_OVERRIDE="$(printf '%s\n' "$FN_REPLAY" | grep -v -F '[ "$1" = 124 ] || return 0')"
if [ "$REPLAY_OVERRIDE" = "$FN_REPLAY" ]; then
  bad "mutation leg 2: the 124-only gate line was not found in the extracted function"
else
  run_case 2 MISSING 0
  if [ "$OUT" = "total=[1] errors=[0]" ]; then ok; else bad "mutation leg 2 (124 gate removed) did not replay an rc 2 scan: got '$OUT'"; fi
fi
REPLAY_OVERRIDE=""

# ── Static wiring pins ──────────────────────────────────────────────────
pin() { # pin <description> <fixed string>
  if grep -qF -- "$2" "$MODULE"; then ok; else bad "wiring: $1"; fi
}
pin "the consume block no longer persists a completed scan" 'memcg_oom_remember "$MEMCG_OOM_STATE" "$MEMCG_OOM_RAW"'
pin "the consume block no longer offers a failed scan to the replay" "memcg_oom_replay \"''\${memcg_oom_status:-}\" \"\$MEMCG_OOM_STATE\" \"\$MEMCG_OOM_RAW\""
pin "the walk lost its bounded kernel scan" 'timeout 30 journalctl -k --since "-24h" --grep "oom-kill:constraint=CONSTRAINT_MEMCG" --output cat --no-pager > "$MEMCG_OOM_RAW"'
pin "the state file left the tmp reaper pattern" 'MEMCG_OOM_STATE="${textfileDir}/.system_health_memcg_oom_state"'
pin "the .?????? state tmp reaper vanished" "-name '.system_health_*_state.??????'"
pin "the per-memcg breakdown no longer reads the raw capture" 'oom_memcg=[^,]*'"'"' "$MEMCG_OOM_RAW"'
pin "the anchored Gatus scrape_errors condition vanished" '\nsystem_memcg_oom_scrape_errors 0\n'
pin "the anchored Gatus total condition vanished" '\nsystem_memcg_oom_kills_total_24h *\n'

echo "$PASS_CNT passed, $FAIL_CNT failed"
[ "$FAIL_CNT" -eq 0 ] || exit 1
