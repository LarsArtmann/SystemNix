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
# exists. Then the Airspace card's own three (the resource link into
# www/community, the resource entry by URL path, the served file) and the
# sensor of the Flightradar24 integration, the owner's step, a WARN while
# it is missing.
#
# The pre-start's "dashboard resources applied from Nix" line is not read:
# the script prints it only when it changed the store, so a start that
# found everything in place leaves no line, and the battery runs after such
# starts.
#
# The state directory belongs to the service user (0700), so every read of
# it goes through sudo -n when the battery does not run as root.
#
# The verdict table is pure (home_assistant_dashboard_verdicts and
# home_assistant_airspace_verdicts) and fixture-tested by
# scripts/test-post-deploy-home-assistant-dashboards.sh (flake check
# post-deploy-home-assistant-dashboards-selftest). Every surface is
# env-overridable, so the section-only runner and the fixtures never need
# the live instance: HD_ROOT takes a command in place of the elevation
# (the fixtures pass `env`, which runs what follows it unchanged).
#
# Sourced by post-deploy-check.sh; needs its report_* helpers.

HD_CONFIG_DIR="${HD_CONFIG_DIR:-/var/lib/hass}"
HD_CONFIG_FILE="${HD_CONFIG_FILE:-/etc/home-assistant/configuration.yaml}"
HD_ETC_DIR="${HD_ETC_DIR:-/etc/home-assistant}"
HD_ROOT="${HD_ROOT:-}" # fixture override: a command run before each read ("" = sudo -n, or root)
HD_AIRSPACE_LINK="${HD_AIRSPACE_LINK:-/var/lib/hass/www/community/airspace-3d-card}"
HD_RESOURCES_STORE="${HD_RESOURCES_STORE:-/var/lib/hass/.storage/lovelace_resources}"
HD_AIRSPACE_URL_PATH="${HD_AIRSPACE_URL_PATH:-airspace-3d}"
HD_AIRSPACE_RESOURCE_PATH="${HD_AIRSPACE_RESOURCE_PATH:-/local/community/airspace-3d-card/airspace-3d-card.js}"
# What the served module is known by: its own element definition (the
# module is one minified line of 658 KB; its banner is printed at run time).
HD_AIRSPACE_CARD_MARK="${HD_AIRSPACE_CARD_MARK:-customElements.define(\"airspace-3d-card\"}"
HD_SERVED_REPLY="${HD_SERVED_REPLY:-}" # fixture override: the served body
HD_SERVED_HTTP="${HD_SERVED_HTTP:-}"   # fixture override: the status code
HD_SENSOR_ENTITY="${HD_SENSOR_ENTITY:-sensor.flightradar24_current_in_area}"
# The three the verdict table reads: exported, so its Python sees the same
# values this shell does (a fixture may set them before the lib is sourced).
export HD_AIRSPACE_RESOURCE_PATH HD_AIRSPACE_CARD_MARK HD_SENSOR_ENTITY
HD_SENSOR_REPLY="${HD_SENSOR_REPLY:-}" # fixture override: the API's reply body
HD_SENSOR_HTTP="${HD_SENSOR_HTTP:-}"   # fixture override: the status code
HD_TOKEN_FILE="${HD_TOKEN_FILE:-/home/lars/.config/home-assistant/api-token}"
HD_PORT="${HD_PORT:-}"                 # fixture override: the port, for the manifest

# hd_root <command...> — a read of the service user's directory: through
# sudo -n unless the battery is root (or the fixture set HD_ROOT).
hd_root() {
  if [ -n "$HD_ROOT" ]; then
    $HD_ROOT "$@"
  elif [ "$(id -u)" = 0 ]; then
    "$@"
  else
    sudo -n "$@"
  fi
}

# home_assistant_yaml_dashboards <configuration.yaml>
# Prints one line per dashboard the live configuration declares in YAML
# mode: URL path<TAB>file name. The file is rendered by Nix (yaml.dump:
# two spaces per level, keys sorted), so the shape is read line by line
# with the standard library alone; a file that cannot be read prints one
# ERROR line, and a configuration without dashboards prints nothing.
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


def unquote(text):
    if len(text) >= 2 and text[0] == text[-1] and text[0] in "'\"":
        return text[1:-1]
    return text


rows = []
current = None
in_dashboards = False
for line in lines:
    stripped = line.strip()
    if not stripped or stripped.startswith("#"):
        continue
    level = len(line) - len(line.lstrip(" "))
    if level == 0:
        in_dashboards = stripped == "lovelace:"
        current = None
        continue
    if not in_dashboards:
        continue
    if level == 2:
        in_dashboards = stripped == "dashboards:"
        current = None
        continue
    if level == 4 and stripped.endswith(":"):
        current = {"url_path": unquote(stripped[:-1])}
        rows.append(current)
        continue
    if level > 4 and current is not None:
        match = re.match(r"^([A-Za-z_]+):\s*(.*)$", stripped)
        if match:
            current[match.group(1)] = unquote(match.group(2))

for row in rows:
    if row.get("mode") == "yaml" and row.get("filename"):
        print(f"{row['url_path']}\t{row['filename']}")
PYEOF
}

# home_assistant_dashboard_verdicts <state directory> <etc directory> <rows>
# Prints one verdict per declared dashboard, from the file in the state
# directory: a link to the rendered file passes; a real file there is the
# owner's and is a WARN; a missing file is the shape that opened the
# Airspace dashboard empty. The reads of the state directory go through
# hd_root.
home_assistant_dashboard_verdicts() {
  local dir="$1" etc="$2" rows="$3" row="" url_path="" file="" path="" target=""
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
    if hd_root test -L "$path"; then
      target="$(hd_root readlink "$path" 2>/dev/null || true)"
      if [ "$target" != "${etc}/${file}" ]; then
        printf 'FAIL\tDashboard %s - the link %s in the state directory names %s, not the rendered file %s/%s (the pre-start links the rendered file; a link that names another target is a hand-made one; runbook docs/services/home-assistant.md)\n' "$url_path" "$file" "${target:-nothing}" "$etc" "$file"
      elif ! hd_root test -f "${etc}/${file}"; then
        printf 'FAIL\tDashboard %s - the link %s names %s/%s, which does not exist (the unit answers config_not_found and the page is empty; runbook docs/services/home-assistant.md)\n' "$url_path" "$file" "$etc" "$file"
      else
        printf 'PASS\tDashboard %s - %s in the state directory is a link to the rendered file\n' "$url_path" "$file"
      fi
    elif hd_root test -e "$path"; then
      printf 'WARN\tDashboard %s - %s in the state directory is a real file (the owner'"'"'s: the pre-start leaves it, and the rendered file of this generation stays aside)\n' "$url_path" "$file"
    else
      printf 'FAIL\tDashboard %s - %s is not in the state directory (the pre-start'"'"'s link step did not run or failed; Home Assistant answers config_not_found and the page is empty; journalctl -u home-assistant -n 50; runbook docs/services/home-assistant.md)\n' "$url_path" "$file"
    fi
  done <<<"$rows"
}

# home_assistant_airspace_verdicts <link state> <link target> <resources store copy> <served status> <served body file> <sensor status> <sensor body file>
# Prints the Airspace card's verdicts: the resource link into www/community
# (its state and target, read by the caller), the resource entry by URL
# path (without the store hash; the store is read by the caller into a file
# the service user owns the original of), the served file (a status and a body
# carrying the card's own banner), and the sensor of the Flightradar24
# integration. The bodies are files, never arguments: the card's module is
# some 200 KB, over the length one argument may have. An empty served or
# sensor status is "not read this run" and is a SKIP. The sensor is the
# owner's step: a missing entity, or one without a number, is a WARN,
# never a FAIL.
home_assistant_airspace_verdicts() {
  python3 - "$@" <<'PYEOF'
import json
import os
import sys

link_state, link_target, store, served_http, served_body_file, sensor_http, sensor_body_file = sys.argv[1:8]


def body(path, limit=None):
    try:
        with open(path, encoding="utf-8", errors="replace") as handle:
            return handle.read(limit) if limit else handle.read()
    except OSError:
        return ""

resource_path = os.environ["HD_AIRSPACE_RESOURCE_PATH"]
card_mark = os.environ["HD_AIRSPACE_CARD_MARK"]
sensor_entity = os.environ["HD_SENSOR_ENTITY"]
runbook = "runbook docs/services/home-assistant.md"


def emit(verdict, text):
    print(f"{verdict}\t{text}")


package = os.path.basename(link_target.rstrip("/"))
if link_state == "link" and "airspace-3d-card" in package and os.path.isfile(os.path.join(link_target, "airspace-3d-card.js")):
    emit("PASS", f"Airspace card link - www/community/airspace-3d-card names the package ({package})")
elif link_state == "link":
    emit("FAIL", f"Airspace card link - www/community/airspace-3d-card names {link_target or 'nothing'}, not the package (the pre-start links the package of the generation; {runbook})")
elif link_state == "real":
    emit("FAIL", f"Airspace card link - www/community/airspace-3d-card is a real path in the state directory, not a link to the package (the page keeps the file of an older generation; {runbook})")
else:
    emit("FAIL", f"Airspace card link - www/community/airspace-3d-card is missing (the pre-start's link step did not run or failed; {runbook})")

try:
    with open(store, encoding="utf-8") as handle:
        items = json.load(handle)["data"]["items"]
    if not isinstance(items, list):
        raise TypeError("items is not a list")
except (OSError, ValueError, KeyError, TypeError) as err:
    emit("FAIL", f"Airspace card resource - the store .storage/lovelace_resources cannot be read ({type(err).__name__}); the dashboard scripts merge the declared resources into it; {runbook}")
else:
    entries = [item for item in items if isinstance(item, dict) and item.get("type") == "module" and str(item.get("url", "")).split("?")[0] == resource_path]
    if len(entries) == 1:
        emit("PASS", "Airspace card resource - one module entry in .storage/lovelace_resources names the card's URL path")
    elif not entries:
        emit("FAIL", f"Airspace card resource - no module entry in .storage/lovelace_resources names {resource_path} (the page cannot load the card; {runbook})")
    else:
        emit("FAIL", f"Airspace card resource - {len(entries)} entries in .storage/lovelace_resources name {resource_path} (one is the shape the scripts keep; {runbook})")

if not served_http:
    emit("SKIP", "Airspace card file - not read this run (no port for home-assistant)")
elif served_http == "200" and card_mark in body(served_body_file):
    emit("PASS", "Airspace card file - the page's URL answers 200 with the card's module")
elif served_http == "200":
    emit("FAIL", f"Airspace card file - the page's URL answers 200 with a body that is not the card's module (it does not carry {card_mark}); {runbook}")
else:
    emit("FAIL", f"Airspace card file - the page's URL answers {served_http}, not 200 (the dashboard resources are not served; {runbook})")

if not sensor_http:
    emit("SKIP", f"{sensor_entity} - not read this run (no port for home-assistant, or no token file)")
    sys.exit(0)
if sensor_http == "404":
    emit("WARN", f"{sensor_entity} - not on this instance: the Flightradar24 entry is missing, so the Airspace card shows demo traffic (Settings, Devices and services, Add integration, Flightradar24; the radius is in metres, 25000 fills the card's 20 km ring; the coordinates are the home location's and stay out of the repository)")
    sys.exit(0)
if sensor_http != "200":
    emit("WARN", f"{sensor_entity} - Home Assistant's API answered {sensor_http} (the Airspace card's data source could not be read this run)")
    sys.exit(0)
try:
    state = json.loads(body(sensor_body_file)).get("state")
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
  local link_state="" link_target="" served_http="$HD_SERVED_HTTP" sensor_http="$HD_SENSOR_HTTP"
  local served_body="" sensor_body="" store="" token="" port="" workdir=""
  # The HTTP bodies go to files of a scratch directory (the card's module is
  # too long for an argument); the directory goes before this prints.
  workdir="$(mktemp -d "${TMPDIR:-/tmp}/ha-dashboards.XXXXXX")"
  served_body="$workdir/served"
  sensor_body="$workdir/sensor"
  store="$workdir/resources.json"
  hd_root cat "$HD_RESOURCES_STORE" >"$store" 2>/dev/null || true
  : >"$served_body"
  : >"$sensor_body"
  printf '%s' "$HD_SERVED_REPLY" >"$served_body"
  printf '%s' "$HD_SENSOR_REPLY" >"$sensor_body"
  if hd_root test -L "$HD_AIRSPACE_LINK"; then
    link_state=link
    link_target="$(hd_root readlink -f "$HD_AIRSPACE_LINK" 2>/dev/null || true)"
  elif hd_root test -e "$HD_AIRSPACE_LINK"; then
    link_state=real
  else
    link_state=missing
  fi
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
  if [ -z "$served_http" ] && [ -n "$port" ]; then
    served_http="$(curl -s --max-time 10 -o "$served_body" -w '%{http_code}' "http://127.0.0.1:${port}/local/community/airspace-3d-card/airspace-3d-card.js" 2>/dev/null || true)"
    [ -n "$served_http" ] || served_http=none
  fi
  if [ -z "$sensor_http" ] && [ -n "$port" ] && [ -r "$HD_TOKEN_FILE" ]; then
    token="$(tr -d '[:space:]' <"$HD_TOKEN_FILE" 2>/dev/null || true)"
    if [ -n "$token" ]; then
      sensor_http="$(curl -s --max-time 10 -o "$sensor_body" -w '%{http_code}' -H "Authorization: Bearer $token" "http://127.0.0.1:${port}/api/states/${HD_SENSOR_ENTITY}" 2>/dev/null || true)"
      [ -n "$sensor_http" ] || sensor_http=none
    fi
  fi
  # Captured first: the caller's verdict loop must not run in a pipeline
  # subshell, where the counters it bumps would be lost.
  home_assistant_airspace_verdicts "$link_state" "$link_target" "$store" "$served_http" "$served_body" "$sensor_http" "$sensor_body"
  rm -rf "$workdir"
}

# home_assistant_dashboards_section — §32. The unit is gated by its load
# state, not by unit_enabled: the upstream module wants home-assistant.target,
# not the service, so the wants-symlink read answers no for a deployed
# instance (measured 2026-12-16, lib/display-telemetry-probe.sh).
home_assistant_dashboards_section() {
  local rows="" verdicts="" verdict="" line="" declared=no url_path="" file="" load=""
  load="${HD_HA_LOAD_STATE:-$(systemctl show home-assistant.service -p LoadState --value 2>/dev/null || true)}"
  if [ "$load" != loaded ]; then
    report_skip "Dashboards in YAML mode - not deployed (no home-assistant unit on this system)"
    return 0
  fi
  rows="$(home_assistant_yaml_dashboards "$HD_CONFIG_FILE")"
  verdicts="$(home_assistant_dashboard_verdicts "$HD_CONFIG_DIR" "$HD_ETC_DIR" "$rows")"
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
