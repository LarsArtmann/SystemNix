#!/usr/bin/env bash
# Selftest for scripts/lib/smoke-fail-streaks.sh (the post-deploy battery's
# standing-failure count, 2026-12-27): a FAIL that persists across batteries
# is counted, seeded from the fail baseline on the first run, reported with
# its age from the third battery on, dropped when it stops failing, and
# cleared by a run that passes; the battery's own summary block is run for
# real (extracted from scripts/post-deploy-check.sh, never copied) through
# four batteries, and its wiring is pinned. Exits non-zero on the first
# violated expectation. Wired as checks.<system>.post-deploy-standing-fails-selftest.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="$HERE/lib/smoke-fail-streaks.sh"
BATTERY="${1:-$HERE/post-deploy-check.sh}"
# shellcheck source=lib/smoke-fail-streaks.sh disable=SC1091
source "$LIB"

fail() {
  echo "SELFTEST FAIL: $*"
  exit 1
}

scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
STATE="$scratch/state"
NAMES="$scratch/names.txt"
STREAKS="$STATE/smoke-fail-streaks.txt"
baseline="$scratch/smoke-fail-baseline.txt"

names() { # names <name>... -> the battery's FAIL-name file
  : >"$NAMES"
  local n
  for n in "$@"; do printf '%s\n' "$n" >>"$NAMES"; done
}

# 1. first run: two FAILs, no streak file, no baseline -> both at 1, nothing standing
names "Check A" "Check B"
standing="$(smoke_fail_streaks_update "$NAMES" "$STATE" "$baseline")"
[ "$standing" = "0" ] || fail "leg 1: expected 0 standing, got $standing"
LC_ALL=C sort "$STREAKS" >"$scratch/sorted.txt"
printf 'Check A\t1\nCheck B\t1\n' >"$scratch/want.txt"
cmp -s "$scratch/sorted.txt" "$scratch/want.txt" || fail "leg 1: streak file is $(tr '\t' ' ' <"$STREAKS" | tr '\n' ';')"
[ -z "$(smoke_fail_streaks_report "$STATE")" ] || fail "leg 1: a one-battery failure was reported as standing"

# 2. the seed: no streak file, a previous baseline that already failed A -> A at 2, B at 1
rm -f "$STREAKS"
names "Check A" "Check B"
printf 'Check A\n' >"$baseline"
standing="$(smoke_fail_streaks_update "$NAMES" "$STATE" "$baseline")"
[ "$standing" = "0" ] || fail "leg 2: expected 0 standing, got $standing"
grep -qxF $'Check A\t2' "$STREAKS" || fail "leg 2: A was not seeded from the baseline: $(tr '\t' ' ' <"$STREAKS" | tr '\n' ';')"
grep -qxF $'Check B\t1' "$STREAKS" || fail "leg 2: B should start at 1"

# 3. third battery for A -> standing, reported with its age
names "Check A"
standing="$(smoke_fail_streaks_update "$NAMES" "$STATE" "$baseline")"
[ "$standing" = "1" ] || fail "leg 3: expected 1 standing, got $standing"
report="$(smoke_fail_streaks_report "$STATE")"
grep -q '^STANDING FAILURES ' <<<"$report" || fail "leg 3: no standing block was printed"
grep -qxF "$(printf '  %3d batteries   %s' 3 'Check A')" <<<"$report" || fail "leg 3: the block lacks the 3-battery line: $(tr '\n' ';' <<<"$report" | cut -c1-200)"

# 4. a name that stops failing leaves the file; a new one starts at 1
names "Check C"
smoke_fail_streaks_update "$NAMES" "$STATE" "$baseline" >/dev/null
[ "$(wc -l <"$STREAKS")" = "1" ] || fail "leg 4: the file should hold one line, holds $(wc -l <"$STREAKS")"
grep -qxF $'Check C\t1' "$STREAKS" || fail "leg 4: C should start at 1"

# 5. the minimum: SMOKE_STANDING_MIN=5 keeps a 3-battery failure out of the block
rm -f "$STREAKS"
names "Check A"
smoke_fail_streaks_update "$NAMES" "$STATE" "$baseline" >/dev/null
smoke_fail_streaks_update "$NAMES" "$STATE" "$baseline" >/dev/null
smoke_fail_streaks_update "$NAMES" "$STATE" "$baseline" >/dev/null
[ -n "$(smoke_fail_streaks_report "$STATE")" ] || fail "leg 5: three batteries should be standing at the default minimum"
[ -z "$(SMOKE_STANDING_MIN=5 smoke_fail_streaks_report "$STATE")" ] || fail "leg 5: a 3-battery failure was reported at minimum 5"
[ -z "$(smoke_fail_streaks_report "$STATE" 5)" ] || fail "leg 5: the minimum argument was not honoured"

# 6. order: the oldest first
printf 'Check B\t3\nCheck A\t7\n' >"$STREAKS"
report="$(smoke_fail_streaks_report "$STATE")"
[ "${report%%$'\n'*Batteries*}" ] >/dev/null
first="$(grep ' batteries   ' <<<"$report" | head -1)"
[ "$first" = "$(printf '  %3d batteries   %s' 7 'Check A')" ] || fail "leg 6: the oldest failure was not listed first: $first"

# 7. a run without a FAIL empties the file
: >"$NAMES"
standing="$(smoke_fail_streaks_update "$NAMES" "$STATE" "$baseline")"
[ "$standing" = "0" ] && [ ! -s "$STREAKS" ] || fail "leg 7: a run without a FAIL left $(tr '\t' ' ' <"$STREAKS" | tr '\n' ';')"

# 8. clear empties an existing file and tolerates a missing one
printf 'Check A\t9\n' >"$STREAKS"
smoke_fail_streaks_clear "$STATE"
[ -s "$STREAKS" ] && fail "leg 8: clear left a non-empty file"
smoke_fail_streaks_clear "$scratch/never" || fail "leg 8: clear failed on a missing directory"

# 9. a malformed line (no count, or a text count) is skipped, never fatal
printf 'Broken\nAlso bad\tnotanumber\nCheck A\t4\n' >"$STREAKS"
names "Check A"
smoke_fail_streaks_update "$NAMES" "$STATE" "$baseline" >/dev/null
[ "$(grep -c '' "$STREAKS")" = "1" ] || fail "leg 9: malformed lines survived the update: $(tr '\t' ' ' <"$STREAKS" | tr '\n' ';')"
grep -qxF $'Check A\t5' "$STREAKS" || fail "leg 9: A should continue at 5"

# 10. the default state directory follows XDG_STATE_HOME
names "Check A"
(
  # shellcheck disable=SC2030
  export XDG_STATE_HOME="$scratch/xdg" HOME="$scratch/home"
  smoke_fail_streaks_update "$NAMES" >/dev/null
)
[ -f "$scratch/xdg/systemnix/smoke-fail-streaks.txt" ] || fail "leg 10: the default state directory ignored XDG_STATE_HOME"

# --- the battery's wiring (static pins on scripts/post-deploy-check.sh) ---
[ -f "$BATTERY" ] || fail "wiring: $BATTERY not found"
grep -n 'source .*lib/smoke-fail-streaks.sh' "$BATTERY" >/dev/null || fail "wiring: post-deploy-check.sh no longer sources lib/smoke-fail-streaks.sh"
summary_line="$(grep -n '^echo "=== Summary ==="' "$BATTERY" | head -1 | cut -d: -f1)"
update_line="$(grep -n 'smoke_fail_streaks_update ' "$BATTERY" | head -1 | cut -d: -f1)"
[ -n "$summary_line" ] && [ -n "$update_line" ] && [ "$update_line" -lt "$summary_line" ] || fail "wiring: the streak update must run before the summary line (update at ${update_line:-none}, summary at ${summary_line:-none})"
grep -n 'STANDING: [$]STANDING' "$BATTERY" >/dev/null || fail "wiring: the summary line no longer carries STANDING"
grep -n 'STANDING=' "$BATTERY" >/dev/null || fail "wiring: STANDING is not set"
write_line="$(grep -n 'cp "[$]SMOKE_FAIL_NAMES" "[$]baseline_file"' "$BATTERY" | head -1 | cut -d: -f1)"
report_line="$(grep -n 'smoke_fail_streaks_report ' "$BATTERY" | head -1 | cut -d: -f1)"
new_line="$(grep -n 'if \[ -n "[$]new_fails" \]' "$BATTERY" | head -1 | cut -d: -f1)"
[ -n "$write_line" ] && [ -n "$report_line" ] && [ -n "$new_line" ] &&
  [ "$write_line" -lt "$report_line" ] && [ "$report_line" -lt "$new_line" ] ||
  fail "wiring: the report must sit between the baseline write (line ${write_line:-none}) and the NEW-failures branch (line ${new_line:-none}); it is at ${report_line:-none}"
passed_line="$(grep -n 'All checks passed' "$BATTERY" | head -1 | cut -d: -f1)"
clear_line="$(grep -n 'smoke_fail_streaks_clear ' "$BATTERY" | head -1 | cut -d: -f1)"
[ -n "$passed_line" ] && [ -n "$clear_line" ] && [ "$clear_line" -gt "$passed_line" ] ||
  fail "wiring: the clear must sit in the all-passed branch (passed at ${passed_line:-none}, clear at ${clear_line:-none})"

# --- the real block: extracted from the battery, run through four batteries ---
BLOCK="$(sed -n '/^# Standing failures of the battery (2026-12-27/,$p' "$BATTERY")"
[ -n "$BLOCK" ] || fail "real read: the summary block was not found in $BATTERY"
grep -q '=== Summary ===' <<<"$BLOCK" || fail "real read: the extracted block does not reach the summary"
rm -rf "$scratch/real"
run_block() { # run_block <fail-count> -> RC, OUT (the battery's own summary block, under its own flags)
  (
    set -euo pipefail
    # The block reads these from its caller; a static reader cannot see that.
    # shellcheck disable=SC2034
    declare PASS=240 FAIL="$1" SKIP=3 WARN=19 STORM_SUSPECT=0 STORM_IO_AVG60=0 GREEN='' RED='' YELLOW='' NC=''
    # shellcheck disable=SC2034
    SMOKE_FAIL_NAMES="$NAMES"
    # The sandbox: these must not leave the subshell.
    # shellcheck disable=SC2031
    export HOME="$scratch/real/home" XDG_STATE_HOME="$scratch/real/state"
    export SYSTEMNIX_SMOKE_RECEIPT="$scratch/receipt"
    : > "$SYSTEMNIX_SMOKE_RECEIPT"
    # shellcheck source=/dev/null
    source "$LIB"
    eval "$BLOCK"
  ) >"$scratch/real.out" 2>&1
  RC=$?
  OUT="$(cat "$scratch/real.out")"
}

names "Check A" "Check B"
run_block 2
[ "$RC" = "1" ] || fail "real read 1: a first battery with no baseline adopts its FAIL set (exit 1), got $RC: $(tr '\n' ';' <<<"$OUT" | cut -c1-300)"
[ "$(<"$scratch/receipt")" = advisory ] || fail "real read 1: missing advisory receipt"
grep -q 'STANDING: 0' <<<"$OUT" || fail "real read 1: the summary line lacks STANDING: 0"
grep -q 'STANDING FAILURES' <<<"$OUT" && fail "real read 1: a standing block was printed on the first battery"

names "Check A" "Check B"
run_block 2
[ "$RC" = "1" ] || fail "real read 2: a battery whose FAILs match the baseline must exit 1, got $RC"
grep -q 'STANDING: 0' <<<"$OUT" || fail "real read 2: expected STANDING: 0"

names "Check A" "Check B"
run_block 2
[ "$RC" = "1" ] || fail "real read 3: expected exit 1, got $RC"
grep -q 'STANDING: 2' <<<"$OUT" || fail "real read 3: the summary line lacks STANDING: 2: $(grep 'PASS:' <<<"$OUT")"
grep -qxF "$(printf '  %3d batteries   %s' 3 'Check A')" <<<"$OUT" || fail "real read 3: the standing block lacks Check A"
grep -qxF "$(printf '  %3d batteries   %s' 3 'Check B')" <<<"$OUT" || fail "real read 3: the standing block lacks Check B"

# a NEW failure beside two standing ones: exit 3 is the NEW one's, the block is still printed, before the verdict
names "Check A" "Check B" "Check C"
run_block 3
[ "$RC" = "3" ] || fail "real read 4: a NEW failure must exit 3, got $RC"
[ "$(<"$scratch/receipt")" = regression ] || fail "real read 4: missing regression receipt"
grep -q 'STANDING: 2' <<<"$OUT" || fail "real read 4: the summary line lacks STANDING: 2"
grep -qxF "$(printf '  %3d batteries   %s' 4 'Check A')" <<<"$OUT" || fail "real read 4: the standing block lacks Check A at 4"
grep -qxF '  - Check C' <<<"$OUT" || fail "real read 4: Check C is not named under the NEW failures"
block_at="$(grep -n 'STANDING FAILURES' "$scratch/real.out" | head -1 | cut -d: -f1)"
new_at="$(grep -n 'NEW failures vs' "$scratch/real.out" | head -1 | cut -d: -f1)"
[ -n "$block_at" ] && [ -n "$new_at" ] && [ "$block_at" -lt "$new_at" ] || fail "real read 4: the standing block must be printed before the NEW-failure verdict (block at ${block_at:-none}, verdict at ${new_at:-none})"

: >"$NAMES"
run_block 0
[ "$RC" = "0" ] || fail "real read 5: a passing battery must exit 0, got $RC"
[ "$(<"$scratch/receipt")" = passed ] || fail "real read 5: missing passing receipt"
grep -q 'STANDING: 0' <<<"$OUT" || fail "real read 5: a passing battery must report STANDING: 0"
[ ! -s "$scratch/real/state/systemnix/smoke-fail-streaks.txt" ] || fail "real read 5: a passing battery left a streak file: $(tr '\t' ' ' <"$scratch/real/state/systemnix/smoke-fail-streaks.txt" | tr '\n' ';')"

names "Check A"
run_block 1
[ "$RC" = "1" ] || fail "real read 6: a FAIL the baseline still holds must exit 1, got $RC"
grep -q 'STANDING: 0' <<<"$OUT" || fail "real read 6: after the clear the count must start again at 1 (STANDING: 0)"

echo "post-deploy-standing-fails selftest: all fixtures green"
