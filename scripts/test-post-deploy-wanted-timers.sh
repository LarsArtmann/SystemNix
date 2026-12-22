#!/usr/bin/env bash
# Fixture selftest for §31 of the post-deploy battery: every timer the
# running generation wants is running (scripts/lib/wanted-timers-probe.sh).
#
# A timer stopped by hand outlives its reason: the watch of the television's
# boot hook was stopped by hand on 2026-12-22 at 07:21 to hold the noise of
# a unit that could not read its key, its fix reached the tree at 08:09, and
# nothing started the timer again, because a switch restarts only the units
# whose text changed.
#
# Legs: A the battery is wired to the library (the source, the section-only
# runner, the call in the main flow, the usage line). B the verdict table is
# pure and says what each state means. C the collector reads a fake systemd
# tree through stand-ins for systemctl and journalctl: wanted by an active
# unit, a duplicate want, a wanting unit that is not active, a state that
# comes back empty twice, and the command that stopped a timer. D the
# section prints the verdicts through the battery's report helpers. E a
# collector without the guard on its journal read must not survive a read
# that finds nothing. Exits non-zero on the first violated expectation.
# Wired as checks.<system>.post-deploy-wanted-timers-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BATTERY="${PDC_BATTERY:-$here/post-deploy-check.sh}"
LIB="${PDC_WANTED_TIMERS_LIB:-$here/lib/wanted-timers-probe.sh}"
tab="$(printf '\t')"

fail() {
  echo "SELFTEST FAIL: $*" >&2
  exit 1
}
[ -r "$BATTERY" ] || fail "post-deploy-check.sh not readable at $BATTERY"
[ -r "$LIB" ] || fail "wanted-timers-probe.sh not readable at $LIB"

scratch="$(mktemp -d "${TMPDIR:-/tmp}/pdc-wanted-timers.XXXXXX")"
trap 'rm -rf -- "$scratch"' EXIT

# ── Leg A: the battery is wired to the library ────────────────────────
grep -q 'lib/wanted-timers-probe.sh' "$BATTERY" || fail "the battery does not source lib/wanted-timers-probe.sh"
grep -q -- '--section-31-only' "$BATTERY" || fail "the battery has no --section-31-only runner"
grep -q '^wanted_timers_section$' "$BATTERY" || fail "the main flow of the battery does not call wanted_timers_section on its own line"
grep -q '=== §31 timers the generation wants ===' "$BATTERY" || fail "the battery prints no header for §31"
# The call follows the call of §30: the section runs at the end of the battery.
line_30="$(grep -n '^hydra_section ' "$BATTERY" | head -n 1 | cut -d: -f1)"
line_31="$(grep -n '^wanted_timers_section$' "$BATTERY" | head -n 1 | cut -d: -f1)"
[ -n "$line_30" ] && [ -n "$line_31" ] || fail "cannot find the calls of §30 ($line_30) and §31 ($line_31)"
[ "$line_31" -gt "$line_30" ] || fail "§31 is called before §30 ($line_31 before $line_30)"

# ── Leg B: the verdict table ──────────────────────────────────────────
# shellcheck source=scripts/lib/wanted-timers-probe.sh disable=SC1091
. "$LIB"
verdicts="$scratch/verdicts"

printf 'a.timer%sactive%s%s\nb.timer%sactive%s%s\n' "$tab" "$tab" "$tab" "$tab" "$tab" "$tab" >"$scratch/states"
wanted_timers_verdicts "$scratch/states" >"$verdicts" || fail "the verdict table failed on two active timers"
[ "$(cat "$verdicts")" = "PASS${tab}wanted timers - 2 timer(s) the generation wants are active" ] || fail "two active timers did not give one PASS line: $(cat "$verdicts")"

printf 'a.timer%sactive%s%s\nb.timer%sinactive%sTue 2026-12-22 07:21:41 CET%s/run/current-system/sw/bin/systemctl stop b.timer\n' \
  "$tab" "$tab" "$tab" "$tab" "$tab" "$tab" >"$scratch/states"
wanted_timers_verdicts "$scratch/states" >"$verdicts" || fail "the verdict table failed on a stopped timer"
grep -q "^WARN${tab}timer b.timer - inactive since Tue 2026-12-22 07:21:41 CET (stopped by hand: /run/current-system/sw/bin/systemctl stop b.timer); " "$verdicts" \
  || fail "a stopped timer is not named with its time and its stop command: $(cat "$verdicts")"
grep -q '(systemctl start b.timer)$' "$verdicts" || fail "the warning does not name how the timer is started again: $(cat "$verdicts")"
[ "$(wc -l <"$verdicts")" -eq 1 ] || fail "a stopped timer beside an active one gave $(wc -l <"$verdicts") lines, want the one WARN: $(cat "$verdicts")"
if grep -q '^FAIL' "$verdicts"; then fail "a stopped timer is a FAIL: it must never fail a deploy"; fi

printf 'c.timer%sfailed%sWed 2026-12-23 01:02:03 CET%s\n' "$tab" "$tab" "$tab" >"$scratch/states"
wanted_timers_verdicts "$scratch/states" >"$verdicts" || fail "the verdict table failed on a failed timer"
grep -q "^WARN${tab}timer c.timer - failed since Wed 2026-12-23 01:02:03 CET (no stop command in the sudo journal around then" "$verdicts" \
  || fail "a failed timer without a stop command is not said so: $(cat "$verdicts")"

printf 'a.timer%sactive%s%s\nboot-metrics-emit.timer%sinactive%sTue 2026-12-22 07:21:41 CET%s\n' "$tab" "$tab" "$tab" "$tab" "$tab" "$tab" >"$scratch/states"
wanted_timers_verdicts "$scratch/states" >"$verdicts" || fail "the verdict table failed on a timer that stops itself"
[ "$(cat "$verdicts")" = "PASS${tab}wanted timers - 2 timer(s) the generation wants are active (1 inactive by design)" ] \
  || fail "a timer that stops itself was not passed over: $(cat "$verdicts")"

printf 'a.timer%sunread%s%s\nb.timer%sactive%s%s\n' "$tab" "$tab" "$tab" "$tab" "$tab" "$tab" >"$scratch/states"
wanted_timers_verdicts "$scratch/states" >"$verdicts" || fail "the verdict table failed on an unread timer"
grep -q "^WARN${tab}timer a.timer - its state could not be read twice" "$verdicts" || fail "an unread timer has no warning of its own: $(cat "$verdicts")"
if grep -q '^PASS' "$verdicts"; then fail "an unread timer let the table print a PASS: $(cat "$verdicts")"; fi

: >"$scratch/states"
wanted_timers_verdicts "$scratch/states" >"$verdicts" || fail "the verdict table failed on an empty file"
grep -q "^SKIP${tab}wanted timers - the running generation wants no timer" "$verdicts" || fail "an empty enumeration is not a SKIP: $(cat "$verdicts")"

# ── Leg C: the collector against a fake systemd tree ──────────────────
# The stand-ins answer as systemd does for the five timers of the tree: a is
# active (wanted twice, listed once), b was stopped by hand, c gives no
# answer twice, d is wanted by a unit that is not active (so not wanted).
# The journal stand-in finds the stop command in the window around the stop
# and nothing otherwise (status 1, the way a --grep read with no match
# answers); each of its calls is counted in a file, since it runs in a
# subshell.
mkdir -p "$scratch/tree/timers.target.wants" "$scratch/tree/x.service.wants" \
  "$scratch/tree/multi-user.target.wants" "$scratch/tree/unreached.target.wants"
for pair in 'timers.target.wants a.timer' 'timers.target.wants b.timer' 'x.service.wants a.timer' \
  'multi-user.target.wants c.timer' 'unreached.target.wants d.timer'; do
  read -r dir name <<<"$pair"
  : >"$scratch/tree/$dir/$name"
done
reads="$scratch/journal-reads"
: >"$reads"
systemctl() {
  case "$1 ${2:-} ${3:-}" in
    "is-active timers.target " | "is-active multi-user.target " | "is-active x.service ") echo active ;;
    "is-active unreached.target ") echo inactive ;;
    "is-active a.timer " | "is-active d.timer ") echo active ;;
    "is-active b.timer ") echo inactive ;;
    "is-active c.timer ") return 1 ;;
    "show b.timer -p")
      [ "${4:-}" = InactiveEnterTimestamp ] || return 1
      echo "Tue 2026-12-22 07:21:41 CET"
      ;;
    *) return 1 ;;
  esac
}
journalctl() {
  echo read >>"$reads"
  case " $* " in
    *" --since 2026-12-22 07:21:39 --until 2026-12-22 07:21:46 "*)
      echo "2026-12-22T07:21:41+01:00 evo-x2 sudo[3851387]:     lars : PWD=/home/lars/projects/SystemNix ; USER=root ; COMMAND=/run/current-system/sw/bin/systemctl stop b.timer"
      ;;
    *) return 1 ;;
  esac
}
export WANTED_TIMERS_ROOT="$scratch/tree"
states_file="$scratch/collected"
(
  set -euo pipefail
  wanted_timers_states
) >"$states_file" || fail "the collector did not end cleanly on the fake tree: $(cat "$states_file")"
expected="$(printf 'a.timer%sactive%s%s\nb.timer%sinactive%sTue 2026-12-22 07:21:41 CET%s/run/current-system/sw/bin/systemctl stop b.timer\nc.timer%sunread%s%s' \
  "$tab" "$tab" "$tab" "$tab" "$tab" "$tab" "$tab" "$tab" "$tab")"
[ "$(cat "$states_file")" = "$expected" ] || fail "the collector printed another table than the fake tree means: $(cat -A "$states_file")"
[ "$(wc -l <"$reads")" -eq 1 ] || fail "the collector read the journal $(wc -l <"$reads") times for one stopped timer, want 1"

# A journal that answers nothing ends nothing: the stop command stays empty.
journalctl() {
  echo read >>"$reads"
  return 1
}
(
  set -euo pipefail
  wanted_timers_states
) >"$states_file" || fail "the collector did not survive a journal read without a match"
grep -q "^b.timer${tab}inactive${tab}Tue 2026-12-22 07:21:41 CET${tab}$" "$states_file" \
  || fail "a journal without the stop line left another line than an empty stopper: $(cat "$states_file")"

# ── Leg D: the section prints the verdicts through the report helpers ──
report_pass() { echo "PASS $1"; }
report_fail() { echo "FAIL $1"; }
report_skip() { echo "SKIP $1"; }
report_warn() { echo "WARN $1"; }
section_out="$(
  set -euo pipefail
  wanted_timers_section
)" || fail "the section did not end cleanly: $section_out"
[ "$(printf '%s\n' "$section_out" | wc -l)" -eq 2 ] || fail "the section printed $(printf '%s\n' "$section_out" | wc -l) lines for one stopped and one unread timer, want 2: $section_out"
grep -q "^WARN timer b.timer - inactive since" <<<"$section_out" || fail "the section does not warn about the stopped timer: $section_out"
grep -q "^WARN timer c.timer - its state could not be read twice" <<<"$section_out" || fail "the section does not warn about the unread timer: $section_out"
if grep -q '^PASS' <<<"$section_out"; then fail "the section printed a PASS beside two timers that are not running: $section_out"; fi

# With every wanted timer active the section prints the one PASS line.
# shellcheck disable=SC2329  # the library under test is what calls this stand-in
systemctl() {
  case "$1 ${2:-} ${3:-}" in
    "is-active timers.target " | "is-active multi-user.target " | "is-active x.service ") echo active ;;
    "is-active unreached.target ") echo inactive ;;
    "is-active "*.timer" ") echo active ;;
    *) return 1 ;;
  esac
}
section_out="$(
  set -euo pipefail
  wanted_timers_section
)" || fail "the section did not end cleanly on an all-active tree: $section_out"
[ "$section_out" = "PASS wanted timers - 3 timer(s) the generation wants are active" ] || fail "three active wanted timers gave another line than one PASS: $section_out"

# ── Leg E: the mutation ───────────────────────────────────────────────
# Without the guard on its journal read the collector must not survive a
# read that finds nothing under the battery's options.
sed 's#| sed -n '"'"'s/\.\*COMMAND=//p'"'"' | head -n 1 || true#| sed -n '"'"'s/.*COMMAND=//p'"'"' | head -n 1#' "$LIB" >"$scratch/lib-mutated.sh"
if cmp -s "$LIB" "$scratch/lib-mutated.sh"; then
  fail "the mutation did not take: the journal read of the library changed shape"
fi
systemctl() {
  case "$1 ${2:-} ${3:-}" in
    "is-active timers.target " | "is-active multi-user.target " | "is-active x.service ") echo active ;;
    "is-active unreached.target ") echo inactive ;;
    "is-active a.timer " | "is-active d.timer ") echo active ;;
    "is-active b.timer ") echo inactive ;;
    "is-active c.timer ") return 1 ;;
    "show b.timer -p") echo "Tue 2026-12-22 07:21:41 CET" ;;
    *) return 1 ;;
  esac
}
journalctl() { return 1; }
mutant_out="$(
  set -euo pipefail
  # shellcheck disable=SC1091  # the mutated copy is made by this test, below
  . "$scratch/lib-mutated.sh"
  wanted_timers_states
)"
mutant_rc=$?
[ "$mutant_rc" -ne 0 ] || fail "the collector without its guard survived a journal read that finds nothing (rc=$mutant_rc): leg E proves nothing"
if grep -q "^b.timer${tab}" <<<"$mutant_out"; then fail "the collector without its guard went on past the journal read: $mutant_out"; fi

echo "post-deploy wanted timers selftest: all expectations held"
