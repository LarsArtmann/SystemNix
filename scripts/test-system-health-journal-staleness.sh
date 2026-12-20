#!/usr/bin/env bash
# Regression fixture for the journald staleness consume of the system-health
# collector (modules/nixos/services/system-health.nix).
#
# WHY (2026-12-20): journald has no self-monitoring. On 2026-08-18 it froze
# at 13:25:36 and every journal read went dark for hours, with zero alerts.
# The collector now reads the newest entry each sweep (journal_tail_probe)
# and derives system_journal_stale from its age (journal_consume). Every
# journalctl call pays a fixed cold read that times out under the IO storms
# (the memcg-oom lesson of 2026-12-11: 229 of 4905 runs), so a FAILED read
# replays the last completed reading while it is younger than its budget and
# recomputes the verdict against the real clock; only a read that has failed
# for longer than that fails closed.
#
# What is pinned, by driving the REAL consume function extracted from the
# staged module (never a hand-copied twin) under set -euo pipefail:
#   completed read            → age, stale 0, errors 0, reading persisted
#   boundary (age = budget)   → stale 1 (the budget is `-ge`, inclusive)
#   boundary-1                → stale 0
#   entry newer than the clock → age 0 (the clamp; never negative)
#   failed read, young reading → replayed: aged by the real clock, errors 0
#   failed read, replayed entry past the budget → stale 1 (a freeze seen
#                                through failed reads)
#   failed read, reading exactly replay-budget old → fail closed; -1 replays
#   failed read, no usable reading (missing, corrupt, empty, one field,
#                                stamped in the future) → fail closed
#   failed read shapes: empty answer, non-numeric answer, missing file
#   four mutation legs prove the fixture can fail (the budget operator, the
#   replay-budget clamp, the age clamp, the fail-closed launch default)
# Static wiring pins: the emission lines, the Gatus anchored patterns, the
# launch line, the call site, the state-file name, the tail-read command,
# the collector_errors aggregate line, both budget literals.
set -uo pipefail

MODULE="${1:?usage: test-system-health-journal-staleness.sh <path/to/system-health.nix>}"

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

FN_CONSUME=""
FN_PROBE=""
FN_CONSUME="$(extract_fn journal_consume)" || true
FN_PROBE="$(extract_fn journal_tail_probe)" || true
for name in FN_CONSUME FN_PROBE; do
  if [ -z "${!name}" ]; then
    echo "$PASS_CNT passed, $FAIL_CNT failed"
    exit 1
  fi
done
ok
ok

# Both budgets are read from the module so the boundary legs always follow
# its literals; each must be defined exactly once.
read_budget() { # read_budget <grep -oE pattern> <name>
  local n=""
  n="$(grep -oE "$1" "$MODULE" | cut -d= -f2)" || true
  if [ "$(printf '%s\n' "$n" | grep -c .)" -eq 1 ] && [ "${n:-0}" -gt 0 ]; then
    ok
    printf '%s\n' "$n"
  else
    bad "wiring: $2 is not defined exactly once"
    printf '%s\n' "${3:-900}"
  fi
}
THRESHOLD=""
THRESHOLD="$(grep -oE 'journalStaleThresholdSeconds = [0-9]+' "$MODULE" | cut -d= -f2 | tr -d ' ')"
if [ "$(printf '%s\n' "$THRESHOLD" | grep -c .)" -eq 1 ] && [ "${THRESHOLD:-0}" -gt 0 ]; then ok; else bad "wiring: journalStaleThresholdSeconds is not defined exactly once"; fi
THRESHOLD="${THRESHOLD:-900}"
REPLAY=""
REPLAY="$(read_budget 'journal_replay_max_age=[0-9]+' journal_replay_max_age 1800)"

# run_case <tail answer> <reading on hand> [entry age of the stored reading]
#   tail answer:   AGE:<seconds> (an entry this old; negative = newer than
#                  the clock), EMPTYFILE (the probe printed nothing), TEXT,
#                  MISSING (the probe never wrote its file)
#   reading:       <age in seconds> | NOSTATE | CORRUPT | EMPTY | ONEFIELD |
#                  FUTURE (the reading is stamped ahead of the clock)
# Sets OUT to "age=[..] stale=[..] errors=[..]".
run_case() {
  local tail="$1" state="$2" entry_age="${3:-300}" dir="$WORK/case" now
  rm -rf "$dir"
  mkdir -p "$dir/walk"
  now=$(date +%s)
  case "$tail" in
  MISSING) ;;
  EMPTYFILE) : >"$dir/walk/journal-tail" ;;
  AGE:*)
    printf '%s\n' "$(( (now - ${tail#AGE:}) * 1000000 + 500000 ))" >"$dir/walk/journal-tail"
    ;;
  *)
    # shellcheck disable=SC2059  # the answer is written verbatim
    printf '%s\n' "$tail" >"$dir/walk/journal-tail"
    ;;
  esac
  case "$state" in
  NOSTATE) ;;
  CORRUPT) printf 'garbage 12\n' >"$dir/state" ;;
  EMPTY) : >"$dir/state" ;;
  ONEFIELD) printf '%s\n' "$now" >"$dir/state" ;;
  FUTURE) printf '%s %s\n' "$((now + 60))" "$((now - entry_age))" >"$dir/state" ;;
  *)
    printf '%s %s\n' "$((now - state))" "$((now - entry_age))" >"$dir/state"
    ;;
  esac
  {
    echo "set -euo pipefail"
    printf '%s\n' "${CONSUME_OVERRIDE:-$FN_CONSUME}"
    # The launch-block state the function starts from.
    echo 'JOURNAL_AGE_SECONDS=""'
    echo 'JOURNAL_STALE=""'
    echo 'JOURNAL_PROBE_ERRORS="${DEFAULT_ERRORS:-1}"'
    echo 'JOURNAL_PROBE_PID=""'
    echo 'journal_consume'
    echo 'printf "age=[%s] stale=[%s] errors=[%s]\n" "$JOURNAL_AGE_SECONDS" "$JOURNAL_STALE" "$JOURNAL_PROBE_ERRORS"'
  } >"$dir/run.sh"
  OUT=""
  OUT="$(NOW_EPOCH="$now" WALK_DIR="$dir/walk" JOURNAL_STATE="$dir/state" DEFAULT_ERRORS="${DEFAULT_ERRORS:-1}" \
    journal_stale_after="$THRESHOLD" journal_replay_max_age="$REPLAY" \
    bash "$dir/run.sh" 2>"$dir/stderr")" || OUT="$OUT rc=$?"
  NOW="$now"
}

assert_out() { # assert_out <description> <expected OUT>
  if [ "$OUT" = "$2" ]; then ok; else bad "$1: got '$OUT', want '$2'"; fi
}

assert_stderr() { # assert_stderr <description> <fixed text that must be logged>
  if grep -qF -- "$2" "$WORK/case/stderr"; then ok; else bad "$1: stderr lacks '$2'"; fi
}

assert_state() { # assert_state <description> <exact state file content|MISSING>
  local got="MISSING"
  if [ -f "$WORK/case/state" ]; then got="$(cat "$WORK/case/state")"; fi
  if [ "$got" = "$2" ]; then ok; else bad "$1: state is '$got', want '$2'"; fi
}

# ── Completed reads ─────────────────────────────────────────────────────
run_case "AGE:20" NOSTATE
assert_out "completed read, entry 20s old" "age=[20] stale=[0] errors=[0]"
assert_state "a completed read is persisted as <probe epoch> <entry epoch>" "$NOW $((NOW - 20))"

run_case "AGE:$THRESHOLD" NOSTATE
assert_out "entry exactly the staleness budget old (inclusive: stale)" "age=[$THRESHOLD] stale=[1] errors=[0]"

run_case "AGE:$((THRESHOLD - 1))" NOSTATE
assert_out "entry one second under the staleness budget (fresh)" "age=[$((THRESHOLD - 1))] stale=[0] errors=[0]"

run_case "AGE:-5" NOSTATE
assert_out "entry newer than the clock (age clamped to 0)" "age=[0] stale=[0] errors=[0]"

run_case "AGE:7" 60 300
assert_out "a completed read after an older reading" "age=[7] stale=[0] errors=[0]"
assert_state "a completed read replaces the stored reading" "$NOW $((NOW - 7))"
if [ -s "$WORK/case/stderr" ]; then bad "a completed read must not log a failure"; else ok; fi

leftover=""
for entry in "$WORK"/case/* "$WORK"/case/walk/*; do
  case "${entry##*/}" in
  case | walk | state | run.sh | stderr | journal-tail) ;;
  *) leftover="$leftover ${entry##*/}" ;;
  esac
done
if [ -z "$leftover" ]; then ok; else bad "persist left a tmp corpse behind:$leftover"; fi

# ── Failed reads with a usable reading on hand: replay ──────────────────
run_case EMPTYFILE 60 300
assert_out "failed read replays a 60s-old reading (entry now 300s old)" "age=[300] stale=[0] errors=[0]"
assert_stderr "the replay is logged" "replaying the last good reading (60s old"
assert_state "a replay never rewrites the stored reading" "$((NOW - 60)) $((NOW - 300))"

run_case EMPTYFILE 60 "$((THRESHOLD + 10))"
assert_out "a replayed entry past the budget reads stale (a freeze seen through failed reads)" "age=[$((THRESHOLD + 10))] stale=[1] errors=[0]"

run_case MISSING 5 40
assert_out "a probe that never wrote its file replays too" "age=[40] stale=[0] errors=[0]"

run_case EMPTYFILE "$((REPLAY - 1))" 100
assert_out "reading exactly replay-budget-1 old (replays)" "age=[100] stale=[0] errors=[0]"

run_case EMPTYFILE "$REPLAY" 100
assert_out "reading exactly replay-budget old (fail closed)" "age=[] stale=[] errors=[1]"
assert_stderr "fail-closed is logged" "no reading younger than ${REPLAY}s is on hand"

run_case EMPTYFILE "$((REPLAY + 1))" 100
assert_out "reading replay-budget+1 old (fail closed)" "age=[] stale=[] errors=[1]"

# ── Failed reads without a usable reading: fail closed ──────────────────
run_case EMPTYFILE NOSTATE
assert_out "failed read, nothing on hand" "age=[] stale=[] errors=[1]"

run_case EMPTYFILE CORRUPT
assert_out "failed read, corrupt reading" "age=[] stale=[] errors=[1]"

run_case EMPTYFILE EMPTY
assert_out "failed read, empty reading" "age=[] stale=[] errors=[1]"

run_case EMPTYFILE ONEFIELD
assert_out "failed read, reading without an entry epoch" "age=[] stale=[] errors=[1]"

run_case EMPTYFILE FUTURE 40
assert_out "failed read, reading stamped ahead of the clock" "age=[] stale=[] errors=[1]"

run_case MISSING NOSTATE
assert_out "probe never wrote its file, nothing on hand" "age=[] stale=[] errors=[1]"

# ── Every other answer shape is a failed read ───────────────────────────
run_case "not-a-timestamp" NOSTATE
assert_out "non-numeric answer, nothing on hand" "age=[] stale=[] errors=[1]"

run_case "123 456" NOSTATE
assert_out "two-field answer, nothing on hand" "age=[] stale=[] errors=[1]"

run_case "not-a-timestamp" 30 200
assert_out "non-numeric answer replays a young reading" "age=[200] stale=[0] errors=[0]"

# An answer that still carries the export field name is not a timestamp:
# only the stripped digits count.
run_case "__REALTIME_TIMESTAMP=1797773551157284" NOSTATE
assert_out "unstripped export line, nothing on hand" "age=[] stale=[] errors=[1]"

# ── Mutation legs: the fixture must be able to fail ─────────────────────
CONSUME_OVERRIDE="$(printf '%s\n' "$FN_CONSUME" | sed 's/-ge "\$journal_stale_after"/-gt "$journal_stale_after"/')"
if [ "$CONSUME_OVERRIDE" = "$FN_CONSUME" ]; then
  bad "mutation leg 1: the staleness budget operator line was not found in the extracted function"
else
  run_case "AGE:$THRESHOLD" NOSTATE
  if [ "$OUT" = "age=[$THRESHOLD] stale=[0] errors=[0]" ]; then ok; else bad "mutation leg 1 (-ge to -gt) did not turn the boundary fresh: got '$OUT'"; fi
fi

CONSUME_OVERRIDE="$(printf '%s\n' "$FN_CONSUME" | sed 's/ || \[ "\$probe_age" -ge "\$journal_replay_max_age" \]//')"
if [ "$CONSUME_OVERRIDE" = "$FN_CONSUME" ]; then
  bad "mutation leg 2: the replay-budget clamp line was not found in the extracted function"
else
  run_case EMPTYFILE "$REPLAY" 100
  if [ "$OUT" = "age=[100] stale=[0] errors=[0]" ]; then ok; else bad "mutation leg 2 (replay clamp removed) did not replay a too-old reading: got '$OUT'"; fi
fi

CONSUME_OVERRIDE="$(printf '%s\n' "$FN_CONSUME" | grep -v -F '[ "$JOURNAL_AGE_SECONDS" -lt 0 ] && JOURNAL_AGE_SECONDS=0')"
if [ "$CONSUME_OVERRIDE" = "$FN_CONSUME" ]; then
  bad "mutation leg 3: the age clamp line was not found in the extracted function"
else
  run_case "AGE:-5" NOSTATE
  if [ "$OUT" = "age=[-5] stale=[0] errors=[0]" ]; then ok; else bad "mutation leg 3 (age clamp removed) did not emit a negative age: got '$OUT'"; fi
fi

# ── The fail-closed default is launch-block state ──────────────────────
# journal_consume only ever CLEARS JOURNAL_PROBE_ERRORS (a reading on
# hand); the flag starts at 1 in the launch block. A launch block that
# started it at 0 would read every failed read as a clean sweep: mutation
# leg 4 drives exactly that through the same composed script, and the
# launch-block line is then pinned by count.
DEFAULT_ERRORS=0
run_case EMPTYFILE NOSTATE
if [ "$OUT" = "age=[] stale=[] errors=[0]" ]; then ok; else bad "mutation leg 4 (launch-block default flipped to 0) did not mask a failed read: got '$OUT'"; fi
DEFAULT_ERRORS=1
if [ "$(grep -c '^          JOURNAL_PROBE_ERRORS=1$' "$MODULE")" -eq 1 ]; then ok; else bad "wiring: the launch block's fail-closed default JOURNAL_PROBE_ERRORS=1 is not defined exactly once"; fi

# ── The probe function ──────────────────────────────────────────────────
# It must hand the consume a bare timestamp (the field name stripped) and
# nothing on failure. Driven with a fake journalctl on the PATH. The stub's
# shebang names the running bash: a build sandbox has no /usr/bin/env.
probe_dir="$WORK/probe"
mkdir -p "$probe_dir/bin" "$probe_dir/walk"
{
  printf '#!%s\n' "$BASH"
  printf '%s\n' 'printf "%s\n" "__CURSOR=s=abc" "__REALTIME_TIMESTAMP=1797773551157284" "__MONOTONIC_TIMESTAMP=123"'
} >"$probe_dir/bin/journalctl"
chmod +x "$probe_dir/bin/journalctl"
{
  echo "set -euo pipefail"
  printf '%s\n' "$FN_PROBE"
  echo "WALK_DIR='$probe_dir/walk'"
  echo 'journal_tail_probe'
} >"$probe_dir/run.sh"
if PATH="$probe_dir/bin:$PATH" bash "$probe_dir/run.sh" 2>"$probe_dir/stderr" && [ "$(cat "$probe_dir/walk/journal-tail")" = "1797773551157284" ]; then
  ok
else
  bad "probe: the probe did not hand over the bare __REALTIME_TIMESTAMP (got '$(cat "$probe_dir/walk/journal-tail" 2>/dev/null)')"
fi
{
  printf '#!%s\n' "$BASH"
  echo 'exit 1'
} >"$probe_dir/bin/journalctl"
rm -f "$probe_dir/walk/journal-tail"
if PATH="$probe_dir/bin:$PATH" bash "$probe_dir/run.sh" 2>"$probe_dir/stderr" && [ -z "$(cat "$probe_dir/walk/journal-tail" 2>/dev/null)" ]; then
  ok
else
  bad "probe: a failing journalctl must leave an empty answer, not a failure and not a value (got '$(cat "$probe_dir/walk/journal-tail" 2>/dev/null)')"
fi

# ── Static wiring pins ──────────────────────────────────────────────────
pin() { # pin <description> <fixed string>
  if grep -qF -- "$2" "$MODULE"; then ok; else bad "wiring: $1"; fi
}
pin "the age gauge lost its emission line" "echo \"system_journal_last_entry_age_seconds ''"
pin "the stale gauge lost its emission line" "echo \"system_journal_stale ''"
pin "the probe_errors gauge lost its emission line" "echo \"system_journal_probe_errors ''"
pin "the anchored Gatus probe_errors condition vanished" '\nsystem_journal_probe_errors 0\n'
pin "the anchored Gatus stale condition vanished" '\nsystem_journal_stale 0\n'
pin "the tail probe is no longer launched in the background" 'journal_tail_probe &'
if [ "$(grep -cxF '          journal_consume' "$MODULE")" -eq 1 ]; then ok; else bad "wiring: the unconditional journal_consume call site is not defined exactly once"; fi
pin "the state file left the tmp reaper pattern" 'JOURNAL_STATE="${textfileDir}/.system_health_journal_state"'
pin "the .?????? state tmp reaper vanished" "-name '.system_health_*_state.??????'"
pin "the tail read lost its bounded, unfiltered, reversed form" 'timeout 60 journalctl --reverse -n 1 --output export --no-pager'
pin "the staleness budget left its option seam" 'journal_stale_after=${toString journalStaleThresholdSeconds}'
pin "a failed probe no longer counts as a collector error" '[ "$JOURNAL_PROBE_ERRORS" = 1 ] && collector_errors=$((collector_errors + 1))'
if grep -qE 'journalStaleThresholdSeconds = [0-9]+;' "$MODULE" && [ "$(grep -cE 'journalStaleThresholdSeconds = [0-9]+;' "$MODULE")" -eq 1 ]; then ok; else bad "wiring: journalStaleThresholdSeconds is not defined exactly once"; fi

echo "$PASS_CNT passed, $FAIL_CNT failed"
[ "$FAIL_CNT" -eq 0 ] || exit 1
