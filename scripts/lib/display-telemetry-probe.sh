# shellcheck shell=bash
# display-telemetry-probe — post-deploy §29: the display telemetry sampler
# and what Home Assistant makes of its file (2026-12-15).
#
# Two deploys of the sampler passed every check while its data path was
# dead: the first ran a unit its watchdog killed about sixty times in one
# night, and it could not open the monitor's i2c bus; the second carried a
# template whose render fails at runtime, so the lead sensor of the energy
# dashboard read unknown. Nothing looked at either. This section reads four
# things: the unit, the age of the published sample, what the sample says
# about each display's DDC/CI read, whether Home Assistant's journal since
# its start holds a template error, and (2026-12-21) whether the desk
# witness of the sleep detection runs and keeps its file current, and
# whether the minute that decides still runs.
#
# The verdict table is pure (display_telemetry_sample_verdicts) and
# fixture-tested by scripts/test-post-deploy-display-telemetry.sh (flake
# check post-deploy-display-telemetry-selftest). Every surface the section
# reads is env-overridable, so the section-only runner and the fixtures
# never need a live sampler.
#
# Sourced by post-deploy-check.sh; needs its report_* helpers and
# unit_enabled (lib/unit-enabled-probe.sh).

DT_SAMPLE_FILE="${DT_SAMPLE_FILE:-/run/display-telemetry/telemetry.json}"
DT_NOW="${DT_NOW:-}" # fixture override: the epoch the sample's age is taken from
# A sample is seconds old at most (services.display-telemetry.intervalSeconds,
# and a DDC/CI read gives up after 20 s). Two minutes is the unit's own
# watchdog limit: a sample older than that means the sampler stopped.
DT_MAX_AGE="${DT_MAX_AGE:-120}"
# Fixture overrides (empty = read the host).
DT_UNIT_ENABLED="${DT_UNIT_ENABLED:-}"       # yes | no
DT_UNIT_STATE="${DT_UNIT_STATE:-}"           # active | inactive | failed | ...
DT_HA_UNIT_ENABLED="${DT_HA_UNIT_ENABLED:-}" # yes | no
DT_HA_LOAD_STATE="${DT_HA_LOAD_STATE:-}"     # loaded | not-found | ...
DT_HA_ACTIVE_STATE="${DT_HA_ACTIVE_STATE:-}" # active | inactive | failed | ...
DT_HA_JOURNAL_FILE="${DT_HA_JOURNAL_FILE:-}" # a file in place of the journal
DT_HA_SINCE="${DT_HA_SINCE:-}"               # the window the file stands for
# The desk witness the sleep detection reads (desk-activity.service): its
# file is rewritten every fifteen seconds, so three heartbeats is the budget.
DT_DESK_UNIT_ENABLED="${DT_DESK_UNIT_ENABLED:-}"     # yes | no
DT_DESK_UNIT_STATE="${DT_DESK_UNIT_STATE:-}"         # active | inactive | failed | ...
DT_DESK_STATE_FILE="${DT_DESK_STATE_FILE:-/run/desk-activity/last-input}"
DT_DESK_MAX_AGE="${DT_DESK_MAX_AGE:-45}"
# The sleep detection's minute: the age of the sleep tick's last run, read
# through Home Assistant's API. A tick runs every minute; three is its budget.
DT_SLEEP_TICK_TOKEN_FILE="${DT_SLEEP_TICK_TOKEN_FILE:-/home/lars/.config/home-assistant/api-token}"
DT_SLEEP_TICK_ENTITY="${DT_SLEEP_TICK_ENTITY:-automation.lars_sleep_tick}"
DT_SLEEP_TICK_MAX_AGE="${DT_SLEEP_TICK_MAX_AGE:-180}"
DT_SLEEP_TICK_PORT="${DT_SLEEP_TICK_PORT:-}"       # fixture override: the port, for the manifest
DT_SLEEP_TICK_REPLY="${DT_SLEEP_TICK_REPLY:-}"     # fixture override: the API's reply body
DT_SLEEP_TICK_HTTP="${DT_SLEEP_TICK_HTTP:-200}"    # fixture override: the API's status code

# display_telemetry_sample_verdicts <sample file> <now epoch> <max age seconds>
# Prints one line per verdict: VERDICT<TAB>text, VERDICT in PASS, FAIL, WARN,
# SKIP. Never fails: an unreadable or malformed sample is a verdict, not an
# error of the probe.
display_telemetry_sample_verdicts() {
  python3 - "$1" "$2" "$3" <<'PYEOF'
import json
import sys

path, now, max_age = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])


def emit(verdict, text):
    print(f"{verdict}\t{text}")


try:
    with open(path, encoding="utf-8") as handle:
        sample = json.load(handle)
except (OSError, ValueError) as err:
    emit("FAIL", f"Display telemetry sample - cannot be read ({type(err).__name__}: {err}); the sampler has not published, or published something that is not the sample (journalctl -u display-telemetry -n 50; runbook docs/services/display-telemetry.md)")
    sys.exit(0)

if not isinstance(sample, dict) or not isinstance(sample.get("measured_at"), (int, float)):
    emit("FAIL", "Display telemetry sample - carries no measured_at, so it is not the sampler's sample (runbook docs/services/display-telemetry.md)")
    sys.exit(0)

age = now - int(sample["measured_at"])
if age > max_age:
    emit("FAIL", f"Display telemetry sample - {age}s old, past the {max_age}s budget: the sampler stopped publishing, and Home Assistant reads every display sensor as unavailable (journalctl -u display-telemetry -n 50)")
    # The readings in an old sample say nothing about now: no verdict of
    # theirs follows this one.
    sys.exit(0)
else:
    emit("PASS", f"Display telemetry sample - {age}s old (budget {max_age}s)")

displays = sample.get("displays")
if not isinstance(displays, dict) or not displays:
    emit("SKIP", "DDC/CI reads - the sample names no display")
    sys.exit(0)

asked = False
for name in sorted(displays):
    display = displays[name]
    if not isinstance(display, dict):
        continue
    reading = display.get("ddc")
    error = display.get("ddc_error")
    if reading is not None:
        asked = True
        power = reading.get("power_mode") if isinstance(reading, dict) else None
        emit("PASS", f"DDC/CI {name} - answers ({len(reading)} readings, power mode {power})")
    elif error in ("permission", "no-bus"):
        asked = True
        detail = display.get("ddc_error_detail") or "no detail"
        emit("FAIL", f"DDC/CI {name} - {error}: {detail} (a fault of this host: the i2c group rule did not reach the device node, or the connector has no bus; every reading of this display reads unknown; runbook docs/services/display-telemetry.md)")
    elif error == "silent":
        asked = True
        emit("WARN", f"DDC/CI {name} - silent: the sampler asks and the display does not answer (asleep, showing another input, or off at its own button; its readings read unknown until it answers)")

if not asked:
    emit("SKIP", "DDC/CI reads - no connected display is read over DDC/CI in this sample")
PYEOF
}

# display_template_error_count <journal text>
# The lines of the text that are a template render error of any class: a
# test or filter that does not exist, a variable that is not defined, a
# value of the wrong type, and the template variable warning (an attribute
# a template reads that its input lacks: Home Assistant logs it as a warning
# and the automation runs on with an empty result, so nothing else shows it;
# the sleep tick of 2026-12-17 read no verdict for a whole scratch night).
# The text is read in full (a here-string, never a pipe into grep -q).
display_template_error_count() {
  grep -c -E 'No test named|Template(Error|RuntimeError|VariableError)|Error rendering|Template variable warning' <<<"$1" || true
}

# display_template_error_first <journal text>
display_template_error_first() {
  grep -m 1 -E 'No test named|Template(Error|RuntimeError|VariableError)|Error rendering|Template variable warning' <<<"$1" | cut -c1-220
}

# display_template_errors_leg — the journal of home-assistant since its start.
# The gate is the unit's load state, not unit_enabled: NixOS links a wants
# symlink only for wantedBy, and home-assistant.target pulls its service
# through a Wants= line of its own unit text, so no symlink carries the
# service's name and unit_enabled answers no for a deployed instance
# (measured 2026-12-16).
display_template_errors_leg() {
  local enabled="$DT_HA_UNIT_ENABLED" text="" count=0 first="" started=""
  local load="$DT_HA_LOAD_STATE" active="$DT_HA_ACTIVE_STATE"
  if [ -z "$enabled" ]; then
    if [ -z "$load" ]; then
      load="$(systemctl show home-assistant.service -p LoadState --value 2>/dev/null || true)"
    fi
    case "$load" in
    loaded) enabled=yes ;;
    *) enabled=no ;;
    esac
  fi
  if [ "$enabled" != yes ]; then
    report_skip "Home Assistant template render - not deployed (no home-assistant unit on this system)"
    return 0
  fi
  if [ -z "$active" ]; then
    active="$(systemctl is-active home-assistant.service 2>/dev/null || true)"
  fi
  if [ "$active" != active ]; then
    report_skip "Home Assistant template render - unit is ${active:-unknown}, not active (the Home Assistant legs report that; its journal is not read here)"
    return 0
  fi
  if [ -n "$DT_HA_JOURNAL_FILE" ]; then
    text="$(cat "$DT_HA_JOURNAL_FILE" 2>/dev/null || true)"
    started="${DT_HA_SINCE:-the fixture journal}"
  else
    started="$(systemctl show home-assistant -p ExecMainStartTimestamp --value 2>/dev/null || true)"
    local since
    if [ -n "$started" ] && [ "$started" != "n/a" ] && since="$(date -d "$started" '+%F %T' 2>/dev/null)"; then
      text="$(journalctl -u home-assistant --no-pager -q --since "$since" 2>/dev/null || true)"
    else
      # No start time to read: the tail of the journal is the window, and the
      # verdict names it.
      started="the last 5000 journal lines"
      text="$(journalctl -u home-assistant --no-pager -q -n 5000 2>/dev/null || true)"
    fi
  fi
  count="$(display_template_error_count "$text")"
  if [ "$count" -eq 0 ]; then
    report_pass "Home Assistant template render - no template error in its journal since ${started}"
  else
    first="$(display_template_error_first "$text")"
    report_fail "Home Assistant template render - ${count} template error line(s) in its journal since ${started}; first: ${first:-unreadable} (a sensor reads unknown or unavailable for as long as this repeats; the config gate never renders a template; runbook docs/services/home-assistant.md)"
  fi
}

# desk_activity_verdict <state file> <now epoch> <max age seconds>
# Prints one line: VERDICT<TAB>text, from the age of the witness's file.
desk_activity_verdict() {
  local file="$1" now="$2" max_age="$3" text="" seen=""
  text="$(cat "$file" 2>/dev/null || true)"
  seen="${text#*\"seen_at\":}"
  seen="${seen%%,*}"
  case "$seen" in
  "" | *[!0-9]*)
    printf 'FAIL\tDesk witness state - no readable state file at %s (the sleep detection cannot tell a quiet desk from a dead witness; journalctl -u desk-activity -n 50; runbook docs/services/home-assistant.md, Sleep)\n' "$file"
    return 0
    ;;
  esac
  if (( now - seen > max_age )); then
    printf 'FAIL\tDesk witness state - %s s old, over %s s (the witness stopped publishing; the sleep detection cannot tell a quiet desk from a dead witness; journalctl -u desk-activity -n 50; runbook docs/services/home-assistant.md, Sleep)\n' "$(( now - seen ))" "$max_age"
  else
    printf 'PASS\tDesk witness state - %s s old, under %s\n' "$(( now - seen ))" "$max_age"
  fi
}

# desk_activity_leg — the desk witness of the sleep detection: the unit and
# the age of its file. The gate is the unit's load state, as above.
desk_activity_leg() {
  local enabled="$DT_DESK_UNIT_ENABLED" state="$DT_DESK_UNIT_STATE" load=""
  local verdicts="" verdict="" line=""
  if [ -z "$enabled" ]; then
    load="$(systemctl show desk-activity.service -p LoadState --value 2>/dev/null || true)"
    case "$load" in
    loaded) enabled=yes ;;
    *) enabled=no ;;
    esac
  fi
  if [ "$enabled" != yes ]; then
    report_skip "Desk witness - not deployed (no desk-activity unit on this system)"
    return 0
  fi
  if [ -z "$state" ]; then
    state="$(systemctl is-active desk-activity.service 2>/dev/null || true)"
  fi
  if [ "$state" != active ]; then
    report_fail "Desk witness unit - ${state:-unknown} (it publishes nothing; the sleep detection reads the desk as unknown; journalctl -u desk-activity -n 50; runbook docs/services/home-assistant.md, Sleep)"
    return 0
  fi
  verdicts="$(desk_activity_verdict "$DT_DESK_STATE_FILE" "${DT_NOW:-$(date +%s)}" "$DT_DESK_MAX_AGE")"
  while IFS=$'\t' read -r verdict line; do
    [ -n "$verdict" ] || continue
    case "$verdict" in
    PASS) report_pass "$line" ;;
    FAIL) report_fail "$line" ;;
    *) report_warn "$line" ;;
    esac
  done <<<"$verdicts"
}

# sleep_tick_verdict <now epoch> <max age seconds>
# Prints one line: VERDICT<TAB>text, from the age of the sleep tick's last
# run. The call needs the owner's script token, a file outside the tree;
# without it, or without the automation, the verdict is a SKIP.
sleep_tick_verdict() {
  local now="$1" max_age="$2" token="" port="" out="" http="" reply="" triggered="" at="" age=""
  if [ -n "$DT_SLEEP_TICK_REPLY" ] || [ "$DT_SLEEP_TICK_HTTP" != 200 ]; then
    reply="$DT_SLEEP_TICK_REPLY"
    http="$DT_SLEEP_TICK_HTTP"
  else
    if [ ! -r "$DT_SLEEP_TICK_TOKEN_FILE" ]; then
      printf 'SKIP\tSleep tick - not read (no token file at %s)\n' "$DT_SLEEP_TICK_TOKEN_FILE"
      return 0
    fi
    token="$(tr -d '[:space:]' <"$DT_SLEEP_TICK_TOKEN_FILE" 2>/dev/null || true)"
    if [ -z "$token" ]; then
      printf 'SKIP\tSleep tick - not read (the token file %s is empty)\n' "$DT_SLEEP_TICK_TOKEN_FILE"
      return 0
    fi
    port="$DT_SLEEP_TICK_PORT"
    if [ -z "$port" ] && declare -F m_port >/dev/null 2>&1; then
      port="$(m_port home-assistant 2>/dev/null || true)"
    fi
    if [ -z "$port" ]; then
      port="$(jq -r '.ports["home-assistant"] // empty' "${SYSTEMNIX_MANIFEST:-/etc/systemnix/integration-manifest.json}" 2>/dev/null || true)"
    fi
    case "$port" in
    "" | *[!0-9]*)
      printf 'SKIP\tSleep tick - not read (no port for home-assistant in the integration manifest)\n'
      return 0
      ;;
    esac
    # The status code is the last line of curl's output.
    out="$(curl -s --max-time 10 -w '\n%{http_code}' -H "Authorization: Bearer $token" "http://127.0.0.1:${port}/api/states/${DT_SLEEP_TICK_ENTITY}" 2>/dev/null || true)"
    http="${out##*$'\n'}"
    reply="${out%$'\n'*}"
    [ -n "$http" ] || http=none
  fi
  case "$http" in
  200) ;;
  404)
    printf 'SKIP\tSleep tick - not deployed (no %s on this instance)\n' "$DT_SLEEP_TICK_ENTITY"
    return 0
    ;;
  *)
    printf 'FAIL\tSleep tick - Home Assistant'"'"'s API answered %s for %s (the tick cannot be watched; journalctl -u home-assistant -n 50; runbook docs/services/home-assistant.md)\n' "$http" "$DT_SLEEP_TICK_ENTITY"
    return 0
    ;;
  esac
  # An empty time is tested before the conversion: date reads an empty
  # string as today, which would make a tick that never ran look current.
  triggered="$(printf '%s' "$reply" | jq -r '.attributes.last_triggered // empty' 2>/dev/null || true)"
  case "$triggered" in
  "" | null)
    printf 'FAIL\tSleep tick - %s has no time of a last run (it has not run since the instance started, or its answer was unreadable); journalctl -u home-assistant -n 50; runbook docs/services/home-assistant.md\n' "$DT_SLEEP_TICK_ENTITY"
    return 0
    ;;
  esac
  at="$(date -d "$triggered" +%s 2>/dev/null || true)"
  case "$at" in
  "" | *[!0-9]*)
    printf 'FAIL\tSleep tick - %s has no time of a last run (it has not run since the instance started, or its answer was unreadable); journalctl -u home-assistant -n 50; runbook docs/services/home-assistant.md\n' "$DT_SLEEP_TICK_ENTITY"
    return 0
    ;;
  esac
  age=$(( now - at ))
  if (( age > max_age )); then
    printf 'FAIL\tSleep tick - last ran %s s ago, over %s (the minute that decides is not running; journalctl -u home-assistant --since -10min; runbook docs/services/home-assistant.md)\n' "$age" "$max_age"
  else
    printf 'PASS\tSleep tick - last ran %s s ago, under %s\n' "$age" "$max_age"
  fi
}

# sleep_tick_leg — the sleep detection's minute through Home Assistant's
# API, beside the journal count of the render above: a tick that runs and
# decides nothing is the shape a journal does not show.
sleep_tick_leg() {
  local verdicts="" verdict="" line=""
  verdicts="$(sleep_tick_verdict "${DT_NOW:-$(date +%s)}" "$DT_SLEEP_TICK_MAX_AGE")"
  while IFS=$'\t' read -r verdict line; do
    [ -n "$verdict" ] || continue
    case "$verdict" in
    PASS) report_pass "$line" ;;
    FAIL) report_fail "$line" ;;
    WARN) report_warn "$line" ;;
    *) report_skip "$line" ;;
    esac
  done <<<"$verdicts"
}

# display_telemetry_section — §29, called from the battery and by
# --section-29-only.
display_telemetry_section() {
  local enabled="$DT_UNIT_ENABLED" state="$DT_UNIT_STATE" verdicts="" verdict="" line=""
  if [ -z "$enabled" ]; then
    if unit_enabled display-telemetry.service; then enabled=yes; else enabled=no; fi
  fi
  if [ "$enabled" != yes ]; then
    report_skip "Display telemetry - not deployed (enable services.display-telemetry)"
  else
    if [ -z "$state" ]; then
      state="$(systemctl is-active display-telemetry.service 2>/dev/null || true)"
    fi
    if [ "$state" = active ]; then
      report_pass "Display telemetry unit - active"
    else
      report_fail "Display telemetry unit - ${state:-unknown} (the sampler publishes nothing and every display sensor is unavailable; journalctl -u display-telemetry -n 50; runbook docs/services/display-telemetry.md)"
    fi
    # Captured first: the verdict loop must not run in a pipeline subshell,
    # where the counters it bumps would be lost.
    verdicts="$(display_telemetry_sample_verdicts "$DT_SAMPLE_FILE" "${DT_NOW:-$(date +%s)}" "$DT_MAX_AGE")"
    while IFS=$'\t' read -r verdict line; do
      [ -n "$verdict" ] || continue
      case "$verdict" in
      PASS) report_pass "$line" ;;
      FAIL) report_fail "$line" ;;
      WARN) report_warn "$line" ;;
      *) report_skip "$line" ;;
      esac
    done <<<"$verdicts"
  fi
  display_template_errors_leg
  desk_activity_leg
  sleep_tick_leg
}
