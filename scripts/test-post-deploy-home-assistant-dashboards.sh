#!/usr/bin/env bash
# Fixture selftest for scripts/lib/home-assistant-dashboards-probe.sh
# (post-deploy §32): the dashboards of Home Assistant that are files, and
# what the Airspace card needs. The Airspace dashboard opened empty from its
# first generation to 2026-12-29 behind a file no step linked into the state
# directory, and nothing looked: every shape of that class is a fixture here
# and must come out as the verdict the battery needs. Exits non-zero on the
# first violated expectation. Wired as
# checks.<system>.post-deploy-home-assistant-dashboards-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="${HD_LIB:-$here/lib/home-assistant-dashboards-probe.sh}"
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

scratch="$(mktemp -d "${TMPDIR:-/tmp}/ha-dashboards-selftest.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
checks=0

load_lib() {
  # shellcheck source=/dev/null disable=SC1091
  source "$LIB"
}

# expect_lines <description> <output> <line>... — the output is exactly
# these lines, in this order.
expect_lines() {
  local desc="$1" got="$2"
  shift 2
  local -a want=("$@") have
  mapfile -t have <<<"$got"
  checks=$((checks + 1))
  [ "${#have[@]}" -eq "${#want[@]}" ] || fail "$desc: expected ${#want[@]} lines, got ${#have[@]}: $(printf '[%s] ' "${have[@]}")"
  local i
  for i in "${!want[@]}"; do
    [ "${have[$i]}" = "${want[$i]}" ] || fail "$desc: line $((i + 1)) is [${have[$i]}], wanted [${want[$i]}]"
  done
}

# expect_empty <description> <output>
expect_empty() {
  checks=$((checks + 1))
  [ -z "$2" ] || fail "$1: expected no output, got [$2]"
}

# expect_grep <description> <pattern> <file>
expect_grep() {
  checks=$((checks + 1))
  grep -qF -- "$2" "$3" || fail "$1: $3 does not carry $2"
}

# --- the dashboards the live configuration declares -----------------------
config="$scratch/configuration.yaml"
cat >"$config" <<'YAML'
homeassistant:
  name: Home
lovelace:
  dashboards:
    airspace-3d:
      filename: airspace.yaml
      icon: mdi:airplane
      mode: yaml
      require_admin: false
      show_in_sidebar: true
      title: Airspace
    "energy-cost":
      filename: energy-cost.yaml
      icon: mdi:cash
      mode: yaml
    notes:
      mode: storage
      require_admin: true
      title: Notes
  mode: yaml
logger:
  default: warning
sensor:
  - platform: template
    sensors:
      a: { value_template: "{{ 'dashboards:' }}" }
YAML
rows="$(
  load_lib
  home_assistant_yaml_dashboards "$config"
)"
expect_lines "the declared dashboards in YAML mode" "$rows" \
  $'airspace-3d\tairspace.yaml' \
  $'energy-cost\tenergy-cost.yaml'

printf 'lovelace:\n  mode: yaml\n' >"$scratch/none.yaml"
expect_empty "a configuration without dashboards" "$(
  load_lib
  home_assistant_yaml_dashboards "$scratch/none.yaml"
)"

expect_lines "a configuration that cannot be read" "$(
  load_lib
  home_assistant_yaml_dashboards "$scratch/absent.yaml"
)" "ERROR	configuration.yaml cannot be read (FileNotFoundError: [Errno 2] No such file or directory: '$scratch/absent.yaml'); the dashboards in YAML mode are not known"

# --- the files in the state directory --------------------------------------
state="$scratch/state" etc="$scratch/etc"
mkdir -p "$state" "$etc/inner" "$etc/home-assistant"
printf 'title: x\n' >"$etc/home-assistant/airspace.yaml"
printf 'title: y\n' >"$etc/home-assistant/energy-cost.yaml"
ln -s "$etc/home-assistant/airspace.yaml" "$state/airspace.yaml"
ln -s "$etc/home-assistant/broken.yaml" "$state/broken.yaml"
ln -s "$state/elsewhere.yaml" "$state/elsewhere.yaml"
printf 'title: mine\n' >"$state/mine.yaml"

rows="$(
  load_lib
  HD_ROOT="env" home_assistant_dashboard_verdicts "$state" "$etc/home-assistant" \
    $'airspace-3d\tairspace.yaml\nbroken\tbroken.yaml\nelsewhere\telsewhere.yaml\nmine\tmine.yaml'
)"
expect_lines "the link verdicts" "$rows" \
  "PASS	Dashboard airspace-3d - airspace.yaml in the state directory is a link to the rendered file" \
  "FAIL	Dashboard broken - the link broken.yaml names $etc/home-assistant/broken.yaml, which does not exist (the unit answers config_not_found and the page is empty; runbook docs/services/home-assistant.md)" \
  "FAIL	Dashboard elsewhere - the link elsewhere.yaml in the state directory names $state/elsewhere.yaml, not the rendered file $etc/home-assistant/elsewhere.yaml (the pre-start links the rendered file; a link that names another target is a hand-made one; runbook docs/services/home-assistant.md)" \
  "WARN	Dashboard mine - mine.yaml in the state directory is a real file (the owner's: the pre-start leaves it, and the rendered file of this generation stays aside)"

# The shape of the outage: the declared file is not in the state directory
# at all (nothing linked airspace.yaml from generation 1080 to 2026-12-29).
rm "$state/airspace.yaml"
rows="$(
  load_lib
  HD_ROOT="env" home_assistant_dashboard_verdicts "$state" "$etc/home-assistant" $'airspace-3d\tairspace.yaml'
)"
expect_lines "a dashboard nobody linked" "$rows" \
  "FAIL	Dashboard airspace-3d - airspace.yaml is not in the state directory (the pre-start's link step did not run or failed; Home Assistant answers config_not_found and the page is empty; journalctl -u home-assistant -n 50; runbook docs/services/home-assistant.md)"

expect_lines "an unreadable configuration is one FAIL" "$(
  load_lib
  HD_ROOT="env" home_assistant_dashboard_verdicts "$state" "$etc/home-assistant" $'ERROR\tconfiguration.yaml cannot be read (x); the dashboards in YAML mode are not known'
)" "FAIL	Dashboards in YAML mode - configuration.yaml cannot be read (x); the dashboards in YAML mode are not known"

expect_lines "no dashboard declared" "$(
  load_lib
  HD_ROOT="env" home_assistant_dashboard_verdicts "$state" "$etc/home-assistant" ""
)" "SKIP	Dashboards in YAML mode - none declared in configuration.yaml"

# --- the Airspace card --------------------------------------------------------
pkg="$scratch/2mp7l1dmd9vcwq27aciij8y06q61h2m8-airspace-3d-card-0.2.4"
mkdir -p "$pkg" "$scratch/www/community"
printf 'x();customElements.define("airspace-3d-card",class{});y();' >"$pkg/airspace-3d-card.js"
ln -s "$pkg" "$scratch/www/community/airspace-3d-card"
store="$scratch/resources.json"
printf '{"data": {"items": [{"id": "1", "type": "module", "url": "/local/community/airspace-3d-card/airspace-3d-card.js?2mp7l1dmd9vcwq27aciij8y06q61h2m8"}]}}\n' >"$store"
empty_store="$scratch/empty.json"
printf '{"data": {"items": []}}\n' >"$empty_store"
double_store="$scratch/double.json"
printf '{"data": {"items": [{"id": "1", "type": "module", "url": "/local/community/airspace-3d-card/airspace-3d-card.js?a"}, {"id": "2", "type": "module", "url": "/local/community/airspace-3d-card/airspace-3d-card.js?b"}]}}\n' >"$double_store"
served="$scratch/served.js"
cp "$pkg/airspace-3d-card.js" "$served"
other="$scratch/other.html"
printf '<html>the app shell</html>' >"$other"
sensor="$scratch/sensor.json"
printf '{"state": "5", "attributes": {}}' >"$sensor"
unknown_sensor="$scratch/unknown.json"
printf '{"state": "unknown"}' >"$unknown_sensor"

airspace_verdicts() {
  (
    load_lib
    home_assistant_airspace_verdicts "$@"
  )
}

expect_lines "the Airspace card whole" "$(
  airspace_verdicts link "$pkg" "$store" 200 "$served" 200 "$sensor"
)" \
  "PASS	Airspace card link - www/community/airspace-3d-card names the package (2mp7l1dmd9vcwq27aciij8y06q61h2m8-airspace-3d-card-0.2.4)" \
  "PASS	Airspace card resource - one module entry in .storage/lovelace_resources names the card's URL path" \
  "PASS	Airspace card file - the page's URL answers 200 with the card's module" \
  "PASS	sensor.flightradar24_current_in_area - 5 aircraft in the area"

expect_lines "a link that names another package" "$(
  airspace_verdicts link "$scratch/elsewhere" "$store" "" "$other" "" "$other"
)" \
  "FAIL	Airspace card link - www/community/airspace-3d-card names $scratch/elsewhere, not the package (the pre-start links the package of the generation; runbook docs/services/home-assistant.md)" \
  "PASS	Airspace card resource - one module entry in .storage/lovelace_resources names the card's URL path" \
  "SKIP	Airspace card file - not read this run (no port for home-assistant)" \
  "SKIP	sensor.flightradar24_current_in_area - not read this run (no port for home-assistant, or no token file)"

expect_lines "a real directory in place of the link" "$(
  airspace_verdicts real "" "$empty_store" 200 "$other" 404 "$other"
)" \
  "FAIL	Airspace card link - www/community/airspace-3d-card is a real path in the state directory, not a link to the package (the page keeps the file of an older generation; runbook docs/services/home-assistant.md)" \
  "FAIL	Airspace card resource - no module entry in .storage/lovelace_resources names /local/community/airspace-3d-card/airspace-3d-card.js (the page cannot load the card; runbook docs/services/home-assistant.md)" \
  "FAIL	Airspace card file - the page's URL answers 200 with a body that is not the card's module (it does not carry customElements.define(\"airspace-3d-card\"); runbook docs/services/home-assistant.md" \
  "WARN	sensor.flightradar24_current_in_area - not on this instance: the Flightradar24 entry is missing, so the Airspace card shows demo traffic (Settings, Devices and services, Add integration, Flightradar24; the radius is in metres, 25000 fills the card's 20 km ring; the coordinates are the home location's and stay out of the repository)"

expect_lines "no link, two entries, a served 404, a sensor without a number" "$(
  airspace_verdicts missing "" "$double_store" 404 "$other" 200 "$unknown_sensor"
)" \
  "FAIL	Airspace card link - www/community/airspace-3d-card is missing (the pre-start's link step did not run or failed; runbook docs/services/home-assistant.md)" \
  "FAIL	Airspace card resource - 2 entries in .storage/lovelace_resources name /local/community/airspace-3d-card/airspace-3d-card.js (one is the shape the scripts keep; runbook docs/services/home-assistant.md)" \
  "FAIL	Airspace card file - the page's URL answers 404, not 200 (the dashboard resources are not served; runbook docs/services/home-assistant.md)" \
  "WARN	sensor.flightradar24_current_in_area - reads 'unknown', not a number: the Flightradar24 integration has not answered since the instance started, or is rate-limited (journalctl -u home-assistant -n 50; runbook docs/services/home-assistant.md)"

expect_lines "an API that answers 503 is a WARN, never a FAIL" "$(
  airspace_verdicts link "$pkg" "$store" 200 "$served" 503 "$other"
)" \
  "PASS	Airspace card link - www/community/airspace-3d-card names the package (2mp7l1dmd9vcwq27aciij8y06q61h2m8-airspace-3d-card-0.2.4)" \
  "PASS	Airspace card resource - one module entry in .storage/lovelace_resources names the card's URL path" \
  "PASS	Airspace card file - the page's URL answers 200 with the card's module" \
  "WARN	sensor.flightradar24_current_in_area - Home Assistant's API answered 503 (the Airspace card's data source could not be read this run)"

expect_lines "a store that is not JSON" "$(
  airspace_verdicts link "$pkg" "$other" "" "$other" "" "$other"
)" \
  "PASS	Airspace card link - www/community/airspace-3d-card names the package (2mp7l1dmd9vcwq27aciij8y06q61h2m8-airspace-3d-card-0.2.4)" \
  "FAIL	Airspace card resource - the store .storage/lovelace_resources cannot be read (JSONDecodeError); the dashboard scripts merge the declared resources into it; runbook docs/services/home-assistant.md" \
  "SKIP	Airspace card file - not read this run (no port for home-assistant)" \
  "SKIP	sensor.flightradar24_current_in_area - not read this run (no port for home-assistant, or no token file)"

# --- the section, end to end, over the fixtures ------------------------------
ln -s "$etc/home-assistant/airspace.yaml" "$state/airspace.yaml"
ln -s "$etc/home-assistant/energy-cost.yaml" "$state/energy-cost.yaml"
export HD_ROOT=env HD_CONFIG_DIR="$state" HD_ETC_DIR="$etc/home-assistant" HD_CONFIG_FILE="$config"
export HD_AIRSPACE_LINK="$scratch/www/community/airspace-3d-card" HD_RESOURCES_STORE="$store"
# No integration manifest: the port lookup finds nothing on a host that has
# one, so the two HTTP reads take their not-read branch here.
export HD_TOKEN_FILE=/nonexistent/home-assistant-api-token HD_HA_LOAD_STATE=loaded
export SYSTEMNIX_MANIFEST=/nonexistent/integration-manifest.json
# The section itself runs in this shell, where the report_* stubs count.
load_lib "$LIB"
VERDICTS=()
home_assistant_dashboards_section 2>/dev/null
checks=$((checks + 1))
[ "${#VERDICTS[@]}" -eq 6 ] || fail "the section over the fixtures: expected 6 verdicts, got ${#VERDICTS[@]}: $(printf '[%s] ' "${VERDICTS[@]}")"
checks=$((checks + 1))
[ "${VERDICTS[0]}" = "PASS Dashboard airspace-3d - airspace.yaml in the state directory is a link to the rendered file" ] || fail "the section's first verdict is [${VERDICTS[0]}]"
checks=$((checks + 1))
[ "${VERDICTS[4]}" = "SKIP Airspace card file - not read this run (no port for home-assistant)" ] || fail "the section's fifth verdict is [${VERDICTS[4]}]"
checks=$((checks + 1))
[ "${VERDICTS[5]}" = "SKIP sensor.flightradar24_current_in_area - not read this run (no port for home-assistant, or no token file)" ] || fail "the section's sixth verdict is [${VERDICTS[5]}]"
checks=$((checks + 1))
[ -z "$(find "${TMPDIR:-/tmp}" -maxdepth 1 -name 'ha-dashboards.*' -newer "$config" 2>/dev/null)" ] || fail "the leg left its scratch directory behind"

HD_HA_LOAD_STATE=not-found
VERDICTS=()
home_assistant_dashboards_section
expect_lines "no Home Assistant on this system" "$(printf '%s\n' "${VERDICTS[@]}")" "SKIP Dashboards in YAML mode - not deployed (no home-assistant unit on this system)"

# A tree without the Airspace dashboard: the card's legs are not deployed.
sed '/airspace-3d:/,/title: Airspace/d' "$config" >"$scratch/no-airspace.yaml"
HD_HA_LOAD_STATE=loaded HD_CONFIG_FILE="$scratch/no-airspace.yaml"
VERDICTS=()
home_assistant_dashboards_section 2>/dev/null
expect_lines "the Airspace dashboard not deployed" "$(printf '%s\n' "${VERDICTS[@]}")" \
  "PASS Dashboard energy-cost - energy-cost.yaml in the state directory is a link to the rendered file" \
  "SKIP Airspace card - not deployed (enable services.home-assistant.airspace)"

# --- the battery wires the section ------------------------------------------
expect_grep "the battery sources the probe" 'lib/home-assistant-dashboards-probe.sh' "$SCRIPT"
expect_grep "the battery runs the section" $'\necho "=== §32 Home Assistant dashboards ==="\nhome_assistant_dashboards_section' "$SCRIPT"
expect_grep "the section-only runner" '--section-32-only)' "$SCRIPT"
expect_grep "the usage line" '(Home Assistant: the dashboards in YAML mode, the Airspace card)' "$SCRIPT"
expect_grep "the runner's supported list" '--section-31-only, --section-32-only)' "$SCRIPT"

echo "post-deploy home-assistant-dashboards selftest: $checks checks passed"
