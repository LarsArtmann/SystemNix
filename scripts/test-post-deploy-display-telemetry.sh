#!/usr/bin/env bash
# Fixture selftest for scripts/lib/display-telemetry-probe.sh (post-deploy
# §29): the display telemetry sampler, Home Assistant's render of its file
# and the desk witness of the sleep detection. Two deploys passed with that path dead (a watchdog kill loop, an
# i2c bus the sampler could not open, a template that fails at render), so
# every one of those shapes is a fixture here and must come out as the
# verdict the battery needs. Exits non-zero on the first violated
# expectation. Wired as checks.<system>.post-deploy-display-telemetry-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="${DT_LIB:-$here/lib/display-telemetry-probe.sh}"
SCRIPT="$here/post-deploy-check.sh"

fail() {
  echo "SELFTEST FAIL: $*" >&2
  exit 1
}

VERDICTS=()
report_pass() { VERDICTS+=("PASS $*"); }
report_warn() { VERDICTS+=("WARN $*"); }
report_fail() { VERDICTS+=("FAIL $*"); }
report_skip() { VERDICTS+=("SKIP $*"); }
record_fail() { :; }
unit_enabled() { return 1; }

scratch="$(mktemp -d "${TMPDIR:-/tmp}/dt-probe-selftest.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
NOW=1800000000
# The sleep tick is read through Home Assistant's API with a token file that
# no fixture has, so every section run below ends with this SKIP; the tick's
# own cases stand the API's reply in its place.
tick_skip="SKIP Sleep tick - not read (no token file at /nonexistent/home-assistant-api-token)"
export DT_SLEEP_TICK_TOKEN_FILE=/nonexistent/home-assistant-api-token

# write_sample <name> <json>
write_sample() { printf '%s' "$2" >"$scratch/$1"; }

# load_lib <path> — in a subshell the report_* stubs above are inherited.
load_lib() {
  # shellcheck source=/dev/null disable=SC1091
  source "$1"
}

# verdicts_of <lib> <sample path> [max age] — the pure table, one line each.
verdicts_of() {
  (
    load_lib "$1"
    display_telemetry_sample_verdicts "$2" "$NOW" "${3:-120}"
  )
}

# desk_verdicts_of <lib> <state file> — the desk witness's one verdict.
desk_verdicts_of() {
  (
    load_lib "$1"
    desk_activity_verdict "$2" "$NOW" 45
  )
}

# expect_lines <description> <output> <line>...
expect_lines() {
  local desc="$1" got="$2"
  shift 2
  local -a want=("$@")
  local -a have
  mapfile -t have <<<"$got"
  [ "${#have[@]}" -eq "${#want[@]}" ] || fail "$desc: expected ${#want[@]} lines, got ${#have[@]}: $(printf '[%s] ' "${have[@]}")"
  local i
  for i in "${!want[@]}"; do
    [[ ${have[$i]} == "${want[$i]}"* ]] || fail "$desc: line $((i + 1)) is '${have[$i]}', want a line starting with '${want[$i]}'"
  done
}

DDC_OK='{"brightness":30,"power_mode":"on","input":"DisplayPort-1"}'
ABSENT='{"model":null,"serial":null,"connected":false,"enabled":false,"dpms":"Off","ddc":null,"ddc_error":null,"ddc_error_detail":null}'

# ── The sample verdict table ──────────────────────────────────────────
# 1. healthy: a fresh sample, the monitor answers over DDC/CI, the TV
#    connector is absent (no verdict of its own).
write_sample healthy "{\"measured_at\":$((NOW - 5)),\"schema\":1,\"displays\":{\"DP-1\":{\"connected\":true,\"enabled\":true,\"dpms\":\"On\",\"ddc\":$DDC_OK,\"ddc_error\":null},\"DP-2\":$ABSENT}}"
expect_lines "healthy sample" "$(verdicts_of "$LIB" "$scratch/healthy")" \
  "PASS	Display telemetry sample - 5s old (budget 120s)" \
  "PASS	DDC/CI DP-1 - answers (3 readings, power mode on)"

# 2. stale: the sampler stopped.
write_sample stale "{\"measured_at\":$((NOW - 600)),\"displays\":{\"DP-1\":{\"connected\":true,\"enabled\":true,\"dpms\":\"On\",\"ddc\":null,\"ddc_error\":null}}}"
expect_lines "stale sample" "$(verdicts_of "$LIB" "$scratch/stale")" \
  "FAIL	Display telemetry sample - 600s old, past the 120s budget"

# 3. the first deploy's blind DDC/CI: a fault of this host.
for err in permission no-bus; do
  write_sample "$err" "{\"measured_at\":$((NOW - 5)),\"displays\":{\"DP-1\":{\"connected\":true,\"enabled\":true,\"dpms\":\"On\",\"ddc\":null,\"ddc_error\":\"$err\",\"ddc_error_detail\":\"/dev/i2c-10: Permission denied\"}}}"
  expect_lines "$err sample" "$(verdicts_of "$LIB" "$scratch/$err")" \
    "PASS	Display telemetry sample - 5s old" \
    "FAIL	DDC/CI DP-1 - $err: /dev/i2c-10: Permission denied"
done

# 4. a display that does not answer is a state of the display, not a deploy defect.
write_sample silent "{\"measured_at\":$((NOW - 5)),\"displays\":{\"DP-1\":{\"connected\":true,\"enabled\":true,\"dpms\":\"On\",\"ddc\":null,\"ddc_error\":\"silent\",\"ddc_error_detail\":null}}}"
expect_lines "silent sample" "$(verdicts_of "$LIB" "$scratch/silent")" \
  "PASS	Display telemetry sample" \
  "WARN	DDC/CI DP-1 - silent"

# 5. no sample at all: missing file, malformed file, an object that is not the sample.
expect_lines "missing file" "$(verdicts_of "$LIB" "$scratch/not-there")" \
  "FAIL	Display telemetry sample - cannot be read"
write_sample malformed '{"measured_at": '
expect_lines "malformed file" "$(verdicts_of "$LIB" "$scratch/malformed")" \
  "FAIL	Display telemetry sample - cannot be read"
write_sample empty '{}'
expect_lines "empty object" "$(verdicts_of "$LIB" "$scratch/empty")" \
  "FAIL	Display telemetry sample - carries no measured_at"
printf '[1,2]' >"$scratch/array"
expect_lines "array" "$(verdicts_of "$LIB" "$scratch/array")" \
  "FAIL	Display telemetry sample - carries no measured_at"

# 6. nothing to read over DDC/CI is a SKIP, never a PASS and never a FAIL.
write_sample nodisplays "{\"measured_at\":$((NOW - 5)),\"displays\":{}}"
expect_lines "no displays" "$(verdicts_of "$LIB" "$scratch/nodisplays")" \
  "PASS	Display telemetry sample" \
  "SKIP	DDC/CI reads - the sample names no display"
write_sample alloff "{\"measured_at\":$((NOW - 5)),\"displays\":{\"DP-1\":$ABSENT,\"DP-2\":$ABSENT}}"
expect_lines "every display absent" "$(verdicts_of "$LIB" "$scratch/alloff")" \
  "PASS	Display telemetry sample" \
  "SKIP	DDC/CI reads - no connected display is read over DDC/CI in this sample"

# 7. the age boundary: the budget itself passes, one second past it fails.
write_sample edge "{\"measured_at\":$((NOW - 120)),\"displays\":{}}"
expect_lines "age equals the budget" "$(verdicts_of "$LIB" "$scratch/edge" 120)" \
  "PASS	Display telemetry sample - 120s old" \
  "SKIP	DDC/CI reads - the sample names no display"
write_sample past "{\"measured_at\":$((NOW - 121)),\"displays\":{}}"
expect_lines "one second past the budget" "$(verdicts_of "$LIB" "$scratch/past" 120)" \
  "FAIL	Display telemetry sample - 121s old"

# ── The journal count ─────────────────────────────────────────────────
count_with() {
  (
    load_lib "$1"
    display_template_error_count "$2"
  )
}
journal_noise="Dec 15 14:42:59 evo-x2 hass[3681366]: 2026-12-15 14:42:59.40 WARNING (MainThread) [homeassistant.setup] Setup of domain sensor took 0.1 seconds
Dec 15 14:43:00 evo-x2 hass[3681366]: starting"

[ "$(count_with "$LIB" "$journal_noise")" = 0 ] || fail "clean journal counted as errors"
# The banner journalctl prints for an empty window is not an error either.
[ "$(count_with "$LIB" "-- No entries --")" = 0 ] || fail "the empty-journal banner counted as an error"
[ "$(count_with "$LIB" "")" = 0 ] || fail "an empty journal counted as errors"

journal_bug="$journal_noise
Dec 15 14:42:59 evo-x2 hass[3681366]: TemplateError('TemplateRuntimeError: No test named 'startswith' found.')
Dec 15 14:42:59 evo-x2 hass[3681366]: 2026-12-15 14:42:59.40 ERROR (MainThread) [homeassistant.helpers.template] TemplateRuntimeError: No test named 'startswith' found while rendering template"
[ "$(count_with "$LIB" "$journal_bug")" = 2 ] || fail "the startswith defect was not counted twice"
journal_undefined="$journal_noise
Dec 15 16:47:46 evo-x2 hass[1]: ERROR (MainThread) [homeassistant.helpers.sensor] Error rendering availability template for sensor.display_telemetry: UndefinedError: 'dict object' has no attribute 'measured_at'"
[ "$(count_with "$LIB" "$journal_undefined")" = 1 ] || fail "an UndefinedError render was not counted"
journal_variable="$journal_noise
Dec 15 16:47:46 evo-x2 hass[1]: ERROR (MainThread) [homeassistant.helpers.template] TemplateVariableError: 'x' is undefined"
[ "$(count_with "$LIB" "$journal_variable")" = 1 ] || fail "a TemplateVariableError was not counted"
journal_hint="$journal_noise
Dec 17 18:41:00 evo-x2 hass[1]: 2026-12-17 18:41:00.379+01:00 WARNING (MainThread) [homeassistant.helpers.template] Template variable warning: 'dict object' has no attribute 'known' when rendering '{% import 'sleep.jinja' as sleep %}'"
[ "$(count_with "$LIB" "$journal_hint")" = 1 ] || fail "a template variable warning was not counted"
(
  load_lib "$LIB"
  first="$(display_template_error_first "$journal_bug")"
  [[ "$first" == *"No test named"* ]] || fail "first error line does not name the error: $first"
)

# ── The section, through the report_* helpers ─────────────────────────
printf '%s\n' "$journal_noise" >"$scratch/journal-clean"
printf '%s\n' "$journal_bug" >"$scratch/journal-bug"

# NOW is exported for the section: the sample's age is taken from it.
export DT_NOW="$NOW"
run_section() { # run_section — with the DT_* overrides of the moment
  VERDICTS=()
  # Home Assistant reads as running unless a case says otherwise: nothing in
  # this file may depend on the state of the host it runs on (the first
  # version read the live unit and failed in the build sandbox).
  DT_HA_ACTIVE_STATE="${DT_HA_ACTIVE_STATE:-active}"
  export DT_HA_ACTIVE_STATE
  # The desk witness too: not deployed unless a case says otherwise.
  DT_DESK_UNIT_ENABLED="${DT_DESK_UNIT_ENABLED:-no}"
  export DT_DESK_UNIT_ENABLED
  (
    load_lib "$LIB"
    display_telemetry_section
    printf '%s\n' "${VERDICTS[@]}"
  )
}

# 8. not deployed: one SKIP, and the Home Assistant leg still reads its journal.
out="$(DT_UNIT_ENABLED=no DT_HA_UNIT_ENABLED=yes DT_HA_JOURNAL_FILE="$scratch/journal-clean" run_section)"
expect_lines "sampler not deployed" "$out" \
  "SKIP Display telemetry - not deployed" \
  "PASS Home Assistant template render - no template error in its journal since the fixture journal" \
  "SKIP Desk witness - not deployed (no desk-activity unit on this system)" \
  "$tick_skip"

# 9. deployed and healthy.
out="$(DT_UNIT_ENABLED=yes DT_UNIT_STATE=active DT_SAMPLE_FILE="$scratch/healthy" DT_HA_UNIT_ENABLED=yes DT_HA_JOURNAL_FILE="$scratch/journal-clean" run_section)"
expect_lines "healthy section" "$out" \
  "PASS Display telemetry unit - active" \
  "PASS Display telemetry sample - 5s old (budget 120s)" \
  "PASS DDC/CI DP-1 - answers (3 readings, power mode on)" \
  "PASS Home Assistant template render - no template error" \
  "SKIP Desk witness - not deployed (no desk-activity unit on this system)" \
  "$tick_skip"

# 10. the first deploy: a unit that is down and a sample that stopped.
out="$(DT_UNIT_ENABLED=yes DT_UNIT_STATE=inactive DT_SAMPLE_FILE="$scratch/stale" DT_HA_UNIT_ENABLED=yes DT_HA_JOURNAL_FILE="$scratch/journal-clean" run_section)"
expect_lines "dead sampler section" "$out" \
  "FAIL Display telemetry unit - inactive" \
  "FAIL Display telemetry sample - 600s old" \
  "PASS Home Assistant template render" \
  "SKIP Desk witness - not deployed (no desk-activity unit on this system)" \
  "$tick_skip"

# 11. the second deploy: the unit is fine and the template fails at render.
out="$(DT_UNIT_ENABLED=yes DT_UNIT_STATE=active DT_SAMPLE_FILE="$scratch/healthy" DT_HA_UNIT_ENABLED=yes DT_HA_JOURNAL_FILE="$scratch/journal-bug" run_section)"
expect_lines "render failure section" "$out" \
  "PASS Display telemetry unit - active" \
  "PASS Display telemetry sample - 5s old" \
  "PASS DDC/CI DP-1 - answers" \
  "FAIL Home Assistant template render - 2 template error line(s) in its journal since the fixture journal; first: Dec 15 14:42:59 evo-x2 hass[3681366]: TemplateError" \
  "SKIP Desk witness - not deployed (no desk-activity unit on this system)" \
  "$tick_skip"

# 12. without Home Assistant the last leg is a SKIP and the FAIL count of the rest stands.
out="$(DT_UNIT_ENABLED=yes DT_UNIT_STATE=failed DT_SAMPLE_FILE="$scratch/not-there" DT_HA_UNIT_ENABLED=no run_section)"
expect_lines "no Home Assistant section" "$out" \
  "FAIL Display telemetry unit - failed" \
  "FAIL Display telemetry sample - cannot be read" \
  "SKIP Home Assistant template render - not deployed" \
  "SKIP Desk witness - not deployed (no desk-activity unit on this system)" \
  "$tick_skip"

# 13. the Home Assistant gate is the unit's load state: a system without the
#     unit skips, a loaded unit that is not running skips, a loaded and
#     running unit is read (unit_enabled answers no for this service: no
#     wants symlink carries its name).
out="$(DT_UNIT_ENABLED=yes DT_UNIT_STATE=active DT_SAMPLE_FILE="$scratch/healthy" DT_HA_LOAD_STATE=not-found DT_HA_JOURNAL_FILE="$scratch/journal-bug" run_section)"
expect_lines "no Home Assistant unit" "$out" \
  "PASS Display telemetry unit - active" \
  "PASS Display telemetry sample" \
  "PASS DDC/CI DP-1 - answers" \
  "SKIP Home Assistant template render - not deployed (no home-assistant unit on this system)" \
  "SKIP Desk witness - not deployed (no desk-activity unit on this system)" \
  "$tick_skip"
out="$(DT_UNIT_ENABLED=yes DT_UNIT_STATE=active DT_SAMPLE_FILE="$scratch/healthy" DT_HA_LOAD_STATE=loaded DT_HA_ACTIVE_STATE=inactive DT_HA_JOURNAL_FILE="$scratch/journal-bug" run_section)"
expect_lines "Home Assistant loaded but not running" "$out" \
  "PASS Display telemetry unit - active" \
  "PASS Display telemetry sample" \
  "PASS DDC/CI DP-1 - answers" \
  "SKIP Home Assistant template render - unit is inactive, not active" \
  "SKIP Desk witness - not deployed (no desk-activity unit on this system)" \
  "$tick_skip"
out="$(DT_UNIT_ENABLED=yes DT_UNIT_STATE=active DT_SAMPLE_FILE="$scratch/healthy" DT_HA_LOAD_STATE=loaded DT_HA_ACTIVE_STATE=active DT_HA_JOURNAL_FILE="$scratch/journal-clean" run_section)"
expect_lines "Home Assistant loaded and running" "$out" \
  "PASS Display telemetry unit - active" \
  "PASS Display telemetry sample" \
  "PASS DDC/CI DP-1 - answers" \
  "PASS Home Assistant template render - no template error" \
  "SKIP Desk witness - not deployed (no desk-activity unit on this system)" \
  "$tick_skip"

# 14. every FAIL of the section carries a stable name and a pointer.
out="$(DT_UNIT_ENABLED=yes DT_UNIT_STATE=inactive DT_SAMPLE_FILE="$scratch/not-there" DT_HA_UNIT_ENABLED=no run_section)"
[[ "$out" == *"FAIL Display telemetry unit - inactive (the sampler publishes nothing"* ]] || fail "the unit FAIL lacks its stable name and diagnosis: $out"
[[ "$out" == *"runbook docs/services/display-telemetry.md"* ]] || fail "a FAIL names no runbook"
out="$(DT_UNIT_ENABLED=yes DT_UNIT_STATE=active DT_SAMPLE_FILE="$scratch/healthy" DT_HA_UNIT_ENABLED=yes DT_HA_JOURNAL_FILE="$scratch/journal-bug" run_section)"
[[ "$out" == *"FAIL Home Assistant template render - 2 template error line(s)"*"runbook docs/services/home-assistant.md"* ]] || fail "the render FAIL lacks its count or its runbook: $out"

# 15. the desk witness of the sleep detection (2026-12-21): not deployed is
#     a SKIP, a unit that is not active is a FAIL, a stale or missing file
#     is a FAIL, a current file a PASS.
out="$(DT_UNIT_ENABLED=no DT_HA_UNIT_ENABLED=no DT_DESK_UNIT_ENABLED=yes DT_DESK_UNIT_STATE=activating run_section)"
expect_lines "desk witness unit not active" "$out" \
  "SKIP Display telemetry - not deployed (enable services.display-telemetry)" \
  "SKIP Home Assistant template render - not deployed" \
  "FAIL Desk witness unit - activating (it publishes nothing" \
  "$tick_skip"
printf '{"seen_at":%s,"last_input":0,"burst_since":0}' "$((NOW - 600))" >"$scratch/desk-stale"
printf '{"seen_at":%s,"last_input":0,"burst_since":0}' "$((NOW - 3))" >"$scratch/desk-fresh"
out="$(DT_UNIT_ENABLED=no DT_HA_UNIT_ENABLED=no DT_DESK_UNIT_ENABLED=yes DT_DESK_UNIT_STATE=active DT_DESK_STATE_FILE="$scratch/not-there" run_section)"
expect_lines "desk witness without a file" "$out" \
  "SKIP Display telemetry - not deployed (enable services.display-telemetry)" \
  "SKIP Home Assistant template render - not deployed" \
  "FAIL Desk witness state - no readable state file at" \
  "$tick_skip"
out="$(DT_UNIT_ENABLED=no DT_HA_UNIT_ENABLED=no DT_DESK_UNIT_ENABLED=yes DT_DESK_UNIT_STATE=active DT_DESK_STATE_FILE="$scratch/desk-stale" run_section)"
expect_lines "desk witness stale file" "$out" \
  "SKIP Display telemetry - not deployed (enable services.display-telemetry)" \
  "SKIP Home Assistant template render - not deployed" \
  "FAIL Desk witness state - 600 s old, over 45 s" \
  "$tick_skip"
out="$(DT_UNIT_ENABLED=no DT_HA_UNIT_ENABLED=no DT_DESK_UNIT_ENABLED=yes DT_DESK_UNIT_STATE=active DT_DESK_STATE_FILE="$scratch/desk-fresh" run_section)"
expect_lines "desk witness fresh file" "$out" \
  "SKIP Display telemetry - not deployed (enable services.display-telemetry)" \
  "SKIP Home Assistant template render - not deployed" \
  "PASS Desk witness state - 3 s old, under 45" \
  "$tick_skip"

# 16. the sleep detection's minute (2026-12-21): a tick that never ran or
#     ran too long ago is a FAIL, a current one a PASS; an instance without
#     the automation a SKIP; an API that does not answer a FAIL.
tick_iso() { date -u -d "@$((NOW - $1))" +%Y-%m-%dT%H:%M:%S.123456+00:00; }
# The state object as the API answers it (read on the live instance,
# 2026-12-21): the time of the last run is an attribute.
tick_reply() { printf '{"entity_id":"automation.lars_sleep_tick","state":"on","attributes":{"id":"lars_sleep_tick","last_triggered":"%s"},"last_changed":"2026-12-20T21:18:42.903366+00:00"}' "$(tick_iso "$1")"; }
tick_verdicts_of() { (
  load_lib "$1"
  VERDICTS=()
  sleep_tick_leg
  printf '%s\n' "${VERDICTS[@]}"
); }
out="$(tick_verdicts_of "$LIB")"
expect_lines "sleep tick without a token file" "$out" "$tick_skip"
out="$(DT_SLEEP_TICK_REPLY='{"entity_id":"automation.lars_sleep_tick","state":"on","attributes":{"id":"lars_sleep_tick","last_triggered":null}}' tick_verdicts_of "$LIB")"
expect_lines "sleep tick that never ran" "$out" \
  "FAIL Sleep tick - automation.lars_sleep_tick has no time of a last run"
out="$(DT_SLEEP_TICK_REPLY="$(tick_reply 600)" tick_verdicts_of "$LIB")"
expect_lines "sleep tick too old" "$out" \
  "FAIL Sleep tick - last ran 600 s ago, over 180"
out="$(DT_SLEEP_TICK_REPLY="$(tick_reply 30)" tick_verdicts_of "$LIB")"
expect_lines "sleep tick current" "$out" \
  "PASS Sleep tick - last ran 30 s ago, under 180"
out="$(DT_SLEEP_TICK_HTTP=404 DT_SLEEP_TICK_REPLY='{"message":"Entity not found"}' tick_verdicts_of "$LIB")"
expect_lines "sleep tick not deployed" "$out" \
  "SKIP Sleep tick - not deployed (no automation.lars_sleep_tick on this instance)"
out="$(DT_SLEEP_TICK_HTTP=000 tick_verdicts_of "$LIB")"
expect_lines "sleep tick api silent" "$out" \
  "FAIL Sleep tick - Home Assistant's API answered 000 for automation.lars_sleep_tick"

# ── Wiring pins ───────────────────────────────────────────────────────
# The battery must run what was tested: the lib is sourced, the section is
# called between §28 and the summary, and it runs alone.
# shellcheck disable=SC2016  # the pattern is the battery's own line, quotes and all
grep -q 'source "$(dirname "${BASH_SOURCE\[0\]}")/lib/display-telemetry-probe.sh"' "$SCRIPT" || fail "post-deploy-check.sh does not source lib/display-telemetry-probe.sh"
s29_line="$(grep -n '^echo "=== §29 Display telemetry ==="$' "$SCRIPT" | cut -d: -f1)"
call_line="$(grep -n '^display_telemetry_section$' "$SCRIPT" | cut -d: -f1 | tail -1)"
summary_line="$(grep -n '^# --- Summary ---$' "$SCRIPT" | cut -d: -f1)"
s28_line="$(grep -n '^echo "=== §28 Parca continuous profiling ==="$' "$SCRIPT" | cut -d: -f1)"
[ -n "$s29_line" ] && [ -n "$call_line" ] && [ -n "$summary_line" ] && [ -n "$s28_line" ] || fail "§29 heading, its call, §28 or the summary heading was not found in post-deploy-check.sh"
[ "$s28_line" -lt "$s29_line" ] && [ "$s29_line" -lt "$call_line" ] && [ "$call_line" -lt "$summary_line" ] || fail "§29 is out of order: §28 at $s28_line, heading $s29_line, call $call_line, summary $summary_line"
grep -q '^--section-29-only)$' "$SCRIPT" || fail "post-deploy-check.sh has no --section-29-only runner"

# ── Mutation leg ──────────────────────────────────────────────────────
# A lib whose age check can never fire must turn the stale verdict into a
# PASS: that is what proves the stale leg above is live.
sed 's/^if age > max_age:$/if False:  # mutated/' "$LIB" >"$scratch/lib-mutated.sh"
grep -q '^if False:  # mutated$' "$scratch/lib-mutated.sh" || fail "the mutation did not take (the age check's line changed shape)"
out="$(verdicts_of "$scratch/lib-mutated.sh" "$scratch/stale")"
[[ "$out" == "PASS	Display telemetry sample - 600s old"* ]] || fail "the mutated lib still fails a stale sample (the mutation leg proves nothing): $out"
# Comment-only control: the pristine lib fails it (already asserted in 2).
out="$(verdicts_of "$LIB" "$scratch/stale")"
[[ "$out" == "FAIL	"* ]] || fail "the pristine lib does not fail a stale sample"

# The desk witness's age check too: a lib where it can never fire turns the
# stale file into a PASS.
sed 's/^  if (( now - seen > max_age )); then$/  if false; then  # mutated/' "$LIB" >"$scratch/lib-mutated-desk.sh"
grep -q '^  if false; then  # mutated$' "$scratch/lib-mutated-desk.sh" || fail "the desk mutation did not take (the age check's line changed shape)"
out="$(desk_verdicts_of "$scratch/lib-mutated-desk.sh" "$scratch/desk-stale")"
[[ "$out" == "PASS	Desk witness state - 600 s old"* ]] || fail "the mutated lib still fails a stale desk file (the mutation leg proves nothing): $out"
out="$(desk_verdicts_of "$LIB" "$scratch/desk-stale")"
[[ "$out" == "FAIL	"* ]] || fail "the pristine lib does not fail a stale desk file"

# The sleep tick's age check too: a lib where it can never fire turns the
# old tick into a PASS.
sed 's/^  if (( age > max_age )); then$/  if false; then  # mutated tick/' "$LIB" >"$scratch/lib-mutated-tick.sh"
grep -q '^  if false; then  # mutated tick$' "$scratch/lib-mutated-tick.sh" || fail "the tick mutation did not take (the age check's line changed shape)"
out="$(DT_SLEEP_TICK_REPLY="$(tick_reply 600)" tick_verdicts_of "$scratch/lib-mutated-tick.sh")"
[[ "$out" == "PASS Sleep tick - last ran 600 s ago"* ]] || fail "the mutated lib still fails an old tick (the mutation leg proves nothing): $out"
out="$(DT_SLEEP_TICK_REPLY="$(tick_reply 600)" tick_verdicts_of "$LIB")"
[[ "$out" == "FAIL "* ]] || fail "the pristine lib does not fail an old tick"

echo "post-deploy display telemetry selftest: all expectations held"
