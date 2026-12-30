# shellcheck shell=bash
# home-assistant-dashboards-probe — post-deploy §32: the dashboards of Home
# Assistant that are files, and what the Airspace card needs (2026-12-30).
#
# The Airspace dashboard opened empty from its first generation (1080) to
# 2026-12-29: the module rendered airspace.yaml under /etc/home-assistant
# and declared the dashboard, and no step linked the file into the state
# directory, so Home Assistant answered config_not_found to every request
# of the page and the browser showed one empty card. The other four YAML
# dashboards each carried a link line of their own, which is why they
# worked. One step of the unit's pre-start links every declared file now
# (services.home-assistant), and this section reads the result on the host:
# for every dashboard the live configuration.yaml declares in YAML mode, the
# file in the state directory is a link to the rendered file and that file
# is readable. Then the Airspace card's own three (the resource link into
# www/community, the resource entry by URL path, the served file) and the
# sensor of the Flightradar24 integration, the owner's step, a WARN while
# it is missing.
#
# The pre-start's "dashboard resources applied from Nix" line is not read:
# the script prints it only when it changed the store, so a start that
# found everything in place leaves no line, and the battery runs after such
# starts.
#
# The verdict table is pure (home_assistant_dashboard_verdicts and
# home_assistant_airspace_verdicts) and fixture-tested by
# scripts/test-post-deploy-home-assistant-dashboards.sh (flake check
# post-deploy-home-assistant-dashboards-selftest). Every surface is
# env-overridable, so the section-only runner and the fixtures never need
# the live instance.
#
# Sourced by post-deploy-check.sh; needs its report_* helpers and
# unit_enabled (lib/unit-enabled-probe.sh).

HD_CONFIG_DIR="${HD_CONFIG_DIR:-/var/lib/hass}"
HD_CONFIG_FILE="${HD_CONFIG_FILE:-/etc/home-assistant/configuration.yaml}"
HD_AIRSPACE_LINK="${HD_AIRSPACE_LINK:-/var/lib/hass/www/community/airspace-3d-card}"
HD_RESOURCES_STORE="${HD_RESOURCES_STORE:-/var/lib/hass/.storage/lovelace_resources}"
HD_AIRSPACE_URL_PATH="${HD_AIRSPACE_URL_PATH:-airspace-3d}"
HD_AIRSPACE_RESOURCE_PATH="${HD_AIRSPACE_RESOURCE_PATH:-/local/community/airspace-3d-card/airspace-3d-card.js}"
HD_AIRSPACE_CARD_MARK="${HD_AIRSPACE_CARD_MARK:-AIRSPACE-3D-CARD}"
HD_SERVED_URL="${HD_SERVED_URL:-}"        # fixture override: skip the HTTP read
HD_SERVED_REPLY="${HD_SERVED_REPLY:-}"    # fixture override: the body
HD_SERVED_HTTP="${HD_SERVED_HTTP:-}"      # fixture override: the status code
HD_SENSOR_ENTITY="${HD_SENSOR_ENTITY:-sensor.flightradar24_current_in_area}"
HD_SENSOR_REPLY="${HD_SENSOR_REPLY:-}"    # fixture override: the API's reply body
HD_SENSOR_HTTP="${HD_SENSOR_HTTP:-}"      # fixture override: the API's status code
HD_TOKEN_FILE="${HD_TOKEN_FILE:-/home/lars/.config/home-assistant/api-token}"
HD_PORT="${HD_PORT:-}"                    # fixture override: the port, for the manifest

# home_assistant_yaml_dashboards <configuration.yaml>
# Prints one line per dashboard the live configuration declares in YAML
# mode: URL path<TAB>file name. The file is rendered by Nix (yaml.dump:
# two spaces per level, keys sorted), so the shape is read line by line
# with the standard library alone. A file that cannot be read, or that
# carries no lovelace.dashboards mapping, prints one ERROR line.
home_assistant_yaml_dashboards() {
  python3 - "$1" <<'PYEOF'
import re
import sys

path = sys.argv[1]
try:
    with open(path, encoding="utf-8") as handle:
        lines = handle.read().splitlines()
except (OSError, ValueError) as err:
    print(f"ERROR\tconfiguration.yaml cannot be read ({type(err).__name__}: {err}); the dashboards in YAML mode are not known")
    sys.exit(0)

name = re.compile(r'^\s*"([^"]+)"\s*:\s*$|^\s*([^\s"#]+)\s*:\s*$')
value = re.compile(r"^\s*([A-Za-z_]+)\s*:\s*(.*?)\s*$")


def unquote(text: str) -> str:
    if len(text) >= 2 and text[0] == text[-1] and text[0] in "'\"":
        return text[1:-1]
    return text


state = "top"
rows = []
current = None
for line in lines:
    if state == "top":
        if line == "lovelace:":
            state = "lovelace"
        continue
    if state == "lovelace":
        if line.startswith("  dashboards:"):
            state = "dashboards"
            continue
        if not line.startswith("  "):
            state = "top"
        continue
    # dashboards: entries at four spaces, their attributes at six
    if not line.startswith("    ") or line.startswith("     "):
        if not line.startswith("  "):
            state = "top"
        elif line.startswith("  ") and not line.startswith("   "):
            state = "lovelace"
        current = None
        continue
    if line.startswith("    "):
        if line.startswith("      "):
            if current is not None:
                match = value.match(line)
                if match:
                    current[match.group(1)] = unquote(match.group(2))
            continue
        match = name.match(line)
        if match:
            current = {"url_path": match.group(1) or match.group(2)}
            rows.append(current)

found = [row for row in rows if row.get("mode") == "yaml" and row.get("filename")]
for row in found:
    print(f"{row['url_path']}\t{row['filename']}")
if not found and state != "dashboards":
    print("ERROR\tconfiguration.yaml declares no lovelace.dashboards mapping (the dashboards in YAML mode are not known)")
PYEOF
}

# home_assistant_dashboard_verdicts <state directory> <rows>
# Prints one verdict per declared dashboard, from the file in the state
# directory: a link to the rendered file under /etc/home-assistant passes;
# a real file there is the owner's and is a WARN; a missing file is the
# shape that opened the Airspace dashboard empty.
home_assistant_dashboard_verdicts() {
  local dir="$1" rows="$2" row="" url_path="" file="" path="" target=""
  if [ -z "$rows" ]; then
    printf 'SKIP\tDashboards in YAML mode - none declared in configuration.yaml\n'
    return 0
  fi
  while IFS=$'\t' read -r url_path file; do
    [ -n "$url_path" ] || continue
    if [ "$url_path" = ERROR ]; then
      printf 'FAIL\tDashboards in YAML mode - %s\n' "$file"
      continue
    fi
    path="${dir}/${file}"
    if [ -L "$path" ]; then
      target="$(readlink "$path" 2>/dev/null || true)"
      if [ "$target" = "/etc/home-assistant/${file}" ] && [ -r "/etc/home-assistant/${file}" ]; then
        printf 'PASS\tDashboard %s - %s in the state directory is a link to the rendered file\n' "$url_path" "$file"
      elif [ "$target" = "/etc/home-assistant/${file}" ]; then
        printf 'FAIL\tDashboard %s - the rendered file /etc/home-assistant/%s cannot be read (the unit answers config_not_found and the page is empty; runbook docs/services/home-assistant.md)\n' "$url_path" "$file"
      else
        printf 'FAIL\tDashboard %s - the link %s in the state directory names %s, not the rendered file /etc/home-assistant/%s (the pre-start links the rendered file; a link that names another target is a hand-made one; runbook docs/services/home-assistant.md)\n' "$url_path" "$file" "${target:-nothing}" "$file"
      fi
    elif [ -e "$path" ]; then
      printf 'WARN\tDashboard %s - %s in the state directory is a real file (the owner'"'"'s: the pre-start leaves it, and the rendered file of this generation stays aside)\n' "$url_path" "$file"
    else
      printf 'FAIL\tDashboard %s - %s is not in the state directory (the pre-start'"'"'s link step did not run or failed; Home Assistant answers config_not_found and the page is empty; journalctl -u home-assistant -n 50; runbook docs/services/home-assistant.md)\n' "$url_path" "$file"
    fi
  done <<<"$rows"
}

# home_assistant_airspace_verdicts <link path> <resources store> <served status> <served body> <sensor status> <sensor body>
# Prints the Airspace card's verdicts: the resource link into www/community,
# the resource entry by URL path (without the store hash), the served file
# (a status and a body carrying the card's own banner), and the sensor of
# the Flightradar24 integration. An empty served status is the fixture
# override for "not read" and is a SKIP. The sensor is the owner's step: a
# missing entity, or one without a number, is a WARN, never a FAIL.
home_assistant_airspace_verdicts() {
  python3 - "$@" <<'PYEOF'
import json
import os
import sys

link, store, served_http, served_body, sensor_http, sensor_body = sys.argv[1:7]
resource_path = os.environ.get("HD_AIRSPACE_RESOURCE_PATH", "/local/community/airspace-3d-card/airspace-3d-card.js")
card_mark = os.environ.get("HD_AIRSPACE_CARD_MARK", "AIRSPACE-3D-CARD")
sensor_entity = os.environ.get("HD_SENSOR_ENTITY", "sensor.flightradar24_current_in_area")
runbook = "runbook docs/services/home-assistant.md"


def emit(verdict, text):
    print(f"{verdict}\t{text}")


target = os.path.realpath(link) if os.path.islink(link) else None
if target and os.path.basename(target).startswith("airspace-3d-card-") and os.path.isdir(target):
    emit("PASS", f"Airspace card link - www/community/airspace-3d-card names the package ({os.path.basename(target)})")
elif os.path.islink(link):
    emit("FAIL", f"Airspace card link - www/community/airspace-3d-card names {target}, not the package (the pre-start links the package of the generation; {runbook})")
elif os.path.exists(link):
    emit("FAIL", f"Airspace card link - www/community/airspace-3d-card is a real directory in the state directory, not a link to the package (the page keeps the file of an older generation; {runbook})")
else:
    emit("FAIL", f"Airspace card link - www/community/airspace-3d-card is missing (the pre-start's link step did not run or failed; {runbook})")

try:
    with open(store, encoding="utf-8") as handle:
        items = json.load(handle)["data"]["items"]
except (OSError, ValueError, KeyError, TypeError) as err:
    items = None
    emit("FAIL", f"Airspace card resource - the store {store} cannot be read ({type(err).__name__}); the dashboard scripts merge the declared resources into it; {runbook}")
if items is not None:
    entries = [item for item in items if isinstance(item, dict) and item.get("type") == "module" and str(item.get("url", "")).split("?")[0] == resource_path]
    if len(entries) == 1:
        emit("PASS", "Airspace card resource - one module entry in .storage/lovelace_resources names the card's URL path")
    elif not entries:
        emit("FAIL", f"Airspace card resource - no module entry in .storage/lovelace_resources names {resource_path} (the page cannot load the card; {runbook})")
    else:
        emit("FAIL", f"Airspace card resource - {len(entries)} entries in .storage/lovelace_resources name {resource_path} (one is the shape the scripts keep; {runbook})")

if not served_http:
    emit("SKIP", "Airspace card file - not served to this run (no URL)")
elif served_http == "200" and card_mark in served_body:
    emit("PASS", "Airspace card file - the page's URL answers 200 with the card's module")
elif served_http == "200":
    emit("FAIL", f"Airspace card file - the page's URL answers 200 with a body that is not the card's module (no {card_mark} banner); {runbook}")
else:
    emit("FAIL", f"Airspace card file - the page's URL answers {served_http}, not 200 (the dashboard resources are not served; {runbook})")

if not sensor_http:
    emit("SKIP", f"{sensor_entity} - not read (no token or no port)")
    sys.exit(0)
if sensor_http == "404":
    emit("WARN", f"{sensor_entity} - not on this instance: the Flightradar24 entry is missing, so the Airspace card shows demo traffic (Settings, Devices and services, Add integration, Flightradar24; the radius is in metres, 25000 fills the card's 20 km ring; the coordinates are the home location's and stay out of the repository)")
    sys.exit(0)
if sensor_http != "200":
    emit("WARN", f"{sensor_entity} - Home Assistant's API answered {sensor_http} (the Airspace card's data source cannot be read this run)")
    sys.exit(0)
try:
    state = json.loads(sensor_body).get("state")
except ValueError:
    state = None
if isinstance(state, str) and state.isdigit():
    emit("PASS", f"{sensor_entity} - {state} aircraft in the area")
else:
    emit("WARN", f"{sensor_entity} - reads {state!r}, not a number: the Flightradar24 integration has not answered since the instance started, or is rate-limited (journalctl -u home-assistant -n 50; {runbook})")
PYEOF
}

# home_assistant_airspace_leg — the card's link, its resource entry, the
# served file and the sensor, through the unit's own surfaces; each read is
# skipped with a reason when its surface is not there.
home_assistant_airspace_leg() {
  local served_http="$HD_SERVED_HTTP" served_body="$HD_SERVED_REPLY"
  local sensor_http="$HD_SENSOR_HTTP" sensor_body="$HD_SENSOR_REPLY"
  local token="" port="" out="" url=""
  if [ -z "$served_http" ] || [ -z "$sensor_http" ]; then
    if [ -n "$HD_PORT" ] && declare -F m_port >/dev/null 2>&1; then :; fi
    port="$HD_PORT"
    if [ -z "$port" ] && declare -F m_port >/dev/null 2>&1; then
      port="$(m_port home-assistant 2>/dev/null || true)"
    fi
    if [ -z "$port" ]; then
      port="$(jq -r '.ports["home-assistant"] // empty' "${SYSTEMNIX_MANIFEST:-/etc/systemnix/integration-manifest.json}" 2>/dev/null || true)"
    fi
    case "$port" in
    "" | *[!0-9]*) port="" ;;
    esac
  fi
  if [ -z "$served_http" ]; then
    if [ -z "$port" ]; then
      served_http=unread
    else
      url="http://127.0.0.1:${port}/local/community/airspace-3d-card/airspace-3d-card.js"
      # The status code is the last line of curl's output.
      out="$(curl -s --max-time 10 -w '\n%{http_code}' "$url" 2>/dev/null || true)"
      served_http="${out##*$'\n'}"
      served_body="${out%$'\n'*}"
      [ -n "$served_http" ] || served_http=none
    fi
  fi
  if [ -z "$sensor_http" ]; then
    if [ -z "$port" ]; then
      sensor_http=unread
    elif [ ! -r "$HD_TOKEN_FILE" ]; then
      sensor_http=unread
    else
      token="$(tr -d '[:space:]' <"$HD_TOKEN_FILE" 2>/dev/null || true)"
      if [ -z "$token" ]; then
        sensor_http=unread
      else
        # The status code is the last line of curl's output.
        out="$(curl -s --max-time 10 -w '\n%{http_code}' -H "Authorization: Bearer $token" "http://127.0.0.1:${port}/api/states/${HD_SENSOR_ENTITY}" 2>/dev/null || true)"
        sensor_http="${out##*$'\n'}"
        sensor_body="${out%$'\n'*}"
        [ -n "$sensor_http" ] || sensor_http=none
      fi
    fi
  fi
  # "unread" is the empty status the verdict table skips on.
  home_assistant_airspace_verdicts "$HD_AIRSPACE_LINK" "$HD_RESOURCES_STORE" "$served_http" "$served_body" "$sensor_http" "$sensor_body"
}

# home_assistant_dashboards_section — §32.
home_assistant_dashboards_section() {
  local enabled="" rows="" verdicts="" verdict="" line="" declared=no url_path="" file=""
  if unit_enabled home-assistant.service; then enabled=yes; else enabled=no; fi
  if [ "$enabled" != yes ]; then
    report_skip "Dashboards in YAML mode - Home Assistant is not deployed"
    return 0
  fi
  rows="$(home_assistant_yaml_dashboards "$HD_CONFIG_FILE")"
  # Captured first: the verdict loop must not run in a pipeline subshell,
  # where the counters it bumps would be lost.
  verdicts="$(home_assistant_dashboard_verdicts "$HD_CONFIG_DIR" "$rows")"
  while IFS=$'\t' read -r verdict line; do
    [ -n "$verdict" ] || continue
    case "$verdict" in
    PASS) report_pass "$line" ;;
    FAIL) report_fail "$line" ;;
    WARN) report_warn "$line" ;;
    *) report_skip "$line" ;;
    esac
  done <<<"$verdicts"
  while IFS=$'\t' read -r url_path file; do
    [ "$url_path" = "$HD_AIRSPACE_URL_PATH" ] && declared=yes
  done <<<"$rows"
  if [ "$declared" != yes ]; then
    report_skip "Airspace card - not deployed (enable services.home-assistant.airspace)"
    return 0
  fi
  verdicts="$(home_assistant_airspace_leg)"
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
