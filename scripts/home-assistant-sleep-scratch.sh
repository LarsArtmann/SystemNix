#!/usr/bin/env bash
# shellcheck shell=bash
# home-assistant-sleep-scratch.sh [port] — the sleep detection on a scratch
# instance of Home Assistant, driven through a night.
#
# Why: the config gate, a pure replay of the logic and a toplevel evaluation
# all passed on 2026-12-17 and 18 while the automation decided nothing every
# minute (a template that rendered empty, a helper cut from a stamp with a
# fraction more precision). Only an instance that runs the real automations
# shows that. This is that instance, from the checkout's own configuration:
# tests/home-assistant-sleep-scratch/cfg.nix renders the real automations,
# scripts, helpers and sensors of the evo-x2 configuration with thresholds
# of one and two minutes, the phone replaced by template entities that this
# script moves, and script.announce by a script that writes its message into
# a helper.
#
# What must come out: a quiet evening settles and becomes sleep; a glance at
# the phone is forgotten and nothing is said; the real wake-up is recorded at
# the time the phone was picked up and the greeting is said once; a second
# night settles with the desk witness dead (it blocks nothing), is ended by a
# keystroke at the desk and nothing is said with the toggle off; the two
# scripts do what they say; the phone's measured sleep is shown for its own
# period alone, never for a segment from another day.
#
# Needs the host that runs home-assistant.service (the package and the
# environment are the deployed unit's), nix, curl and jq. Takes about twenty
# minutes: the tick runs once a minute, and the instance needs minutes to
# start on a loaded machine. The run directory, its log included, stays
# under ~/.cache/home-assistant-sleep-scratch. Exits 1 when an expectation
# fails, 2 when the instance could not be run.
set -euo pipefail
export PATH=/run/current-system/sw/bin:/usr/bin:/bin

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
work="${XDG_CACHE_HOME:-$HOME/.cache}/home-assistant-sleep-scratch"
run="$work/run"
port="${1:-18123}"
base="http://127.0.0.1:$port"
token=""
token_at=0
refresh_token=""
person=""
phone=""
checks=0
failures=0
last_state=""
instance_pid=""
witness_pid=""

log() { printf '%s %s\n' "$(date +%H:%M:%S)" "$*"; }
stop_instance() {
  [ -z "$witness_pid" ] || kill "$witness_pid" 2>/dev/null || true
  witness_pid=""
  [ -z "$instance_pid" ] || kill "$instance_pid" 2>/dev/null || true
  [ -z "$instance_pid" ] || wait "$instance_pid" 2>/dev/null || true
  instance_pid=""
}
cannot_run() {
  echo "home-assistant-sleep-scratch: $*" >&2
  exit 2
}
trap stop_instance EXIT

# check <name> <yes | no> [detail]
check() {
  checks=$((checks + 1))
  if [ "$2" = yes ]; then
    echo "PASS $1"
  else
    failures=$((failures + 1))
    echo "FAIL $1${3:+: $3}"
  fi
}

# renew_token — an access token lives thirty minutes: renewed before that,
# never by a refused call (five refusals ban the loopback address).
renew_token() {
  local renewed
  [ -n "$refresh_token" ] || return 0
  [ $(($(date +%s) - token_at)) -lt 1500 ] && return 0
  renewed="$(curl -s --max-time 30 -X POST --data-urlencode 'grant_type=refresh_token' --data-urlencode "refresh_token=$refresh_token" --data-urlencode "client_id=$base/" "$base/auth/token" | jq -r '.access_token // empty' 2>/dev/null || true)"
  [ -n "$renewed" ] || return 0
  token=$renewed
  token_at=$(date +%s)
}

# api <method> <path> [json body] — one call; the status is $http, the body $reply.
api() {
  local method=$1 path=$2 body=${3:-} out=""
  renew_token
  if [ -n "$body" ]; then
    out="$(curl -s --max-time 30 -w '\n%{http_code}' -X "$method" -H "Authorization: Bearer $token" -H 'Content-Type: application/json' --data "$body" "$base$path" || true)"
  else
    out="$(curl -s --max-time 30 -w '\n%{http_code}' -X "$method" -H "Authorization: Bearer $token" "$base$path" || true)"
  fi
  http="${out##*$'\n'}"
  reply="${out%$'\n'*}"
  [ -n "$http" ] || http=none
}

# field <jq filter> — a field of the last reply.
field() { printf '%s' "$reply" | jq -r "$1" 2>/dev/null || true; }

# read_entity <entity> — one call; the state is $entity_state (nothing when
# the entity does not exist). Never called in a command substitution when a
# field of the reply is read afterwards: a substitution runs in a subshell.
read_entity() {
  api GET "/api/states/$1"
  [ "$http" = 200 ] || {
    entity_state=""
    return 0
  }
  entity_state="$(field .state)"
}

# st <entity> — the state alone.
st() {
  read_entity "$1"
  printf '%s' "$entity_state"
}

# seconds <ISO time or nothing> — the epoch second, or 0.
seconds() {
  case "$1" in "" | unknown | unavailable | none) echo 0 ;; *) date -d "$1" +%s 2>/dev/null || echo 0 ;; esac
}
within() { [ "$(($1 - $2))" -le "$3" ] && [ "$(($2 - $1))" -le "$3" ]; }

# call <domain> <service> [json body]
call() { api POST "/api/services/$1/$2" "${3:-{\}}"; }
number() { call input_number set_value "{\"entity_id\":\"input_number.$1\",\"value\":$2}"; }
text() { call input_text set_value "{\"entity_id\":\"input_text.$1\",\"value\":\"$2\"}"; }
flag() {
  if [ "$2" = on ]; then
    call input_boolean turn_on "{\"entity_id\":\"input_boolean.$1\"}"
  else call input_boolean turn_off "{\"entity_id\":\"input_boolean.$1\"}"; fi
}
pick_up() {
  flag scr_screen on
  flag scr_locked off
}
put_down() {
  flag scr_screen off
  flag scr_locked on
}
use_count=0
# The last use of the phone: the foreground app changed.
use_app() {
  use_count=$((use_count + 1))
  text scr_app "app$use_count"
}
# report <confidence> <light> — a report of the phone: what it concludes
# about sleep and the light it saw; the companion app reported just now.
report() {
  number scr_confidence "$1"
  number scr_light "$2"
  text scr_feed "report$(date +%s)"
}
# The desk witness as its unit runs it: a heartbeat in the file every
# fifteen seconds and the time of the last input at the desk, which starts
# as none (the wrapper writes 0 until it has seen input).
desk_witness() {
  local last
  while :; do
    last="$(cat "$run/desk-last-input" 2>/dev/null || echo 0)"
    printf '{"seen_at":%s,"last_input":%s,"burst_since":%s}\n' "$(date +%s)" "$last" "$last" >"$run/desk-state.tmp"
    mv -f "$run/desk-state.tmp" "$run/desk-state"
    sleep 15
  done
}
witness_start() {
  desk_witness &
  witness_pid=$!
}
said_count() { printf '%s\n' "$1" | grep -c 'Good morning'; }
# The second of the last announcement, or 0.
said_at() {
  local last="${1##*$'\n'}"
  case "${last%%:*}" in '' | *[!0-9]*) echo 0 ;; *) echo "${last%%:*}" ;; esac
}

# watch — prints a change of the sleep state while the driver waits.
watch() {
  read_entity "input_select.${person}_sleep"
  [ -n "$entity_state" ] && [ "$entity_state" != "$last_state" ] || return 0
  last_state=$entity_state
  log "  the state is $entity_state"
}
sleep_watch() {
  local deadline=$(($(date +%s) + $1))
  while [ "$(date +%s)" -lt "$deadline" ]; do
    watch
    sleep 2
  done
}

# wait_state <wanted> <budget seconds> <what> — sets reached (the second of
# the change) and answers 0, or prints that it gave up and answers 1.
wait_state() {
  local wanted=$1 budget=$2 what=$3 deadline current
  deadline=$(($(date +%s) + budget))
  while :; do
    watch
    read_entity "input_select.${person}_sleep"
    current=$entity_state
    if [ "$current" = "$wanted" ]; then
      reached="$(seconds "$(field .last_changed)")"
      return 0
    fi
    [ "$(date +%s)" -lt "$deadline" ] || break
    sleep 2
  done
  log "  gave up waiting for $what (the state is ${current:-unknown}, wanted $wanted)"
  return 1
}

# ── The instance ──────────────────────────────────────────────────────
hass="$(systemctl show home-assistant.service -p ExecStart --value 2>/dev/null | sed -n 's/.*path=\([^ ;]*\) *;.*/\1/p')"
[ -n "$hass" ] && [ -x "$hass" ] || cannot_run "no home-assistant.service with a package on this host"
# The unit's environment: its PYTHONPATH carries the components' packages.
# It names a PATH of its own (the instance's), so the system's goes back in
# front afterwards: nix, curl and jq are the script's, not the unit's.
# shellcheck disable=SC2046
export $(systemctl show home-assistant.service -p Environment --value)
export PATH="/run/current-system/sw/bin:/usr/bin:/bin:$PATH"

log "building the scratch configuration"
config="$(nix build --impure --no-link --print-out-paths --file "$root/tests/home-assistant-sleep-scratch/cfg.nix" --argstr root "$root" --argstr runDir "$run" --argstr port "$port" 2>"$work.build.err")" || {
  tail -n 30 "$work.build.err" >&2
  cannot_run "the scratch configuration did not build"
}
rm -rf "$work" "$work.build.err"
mkdir -p "$run/custom_templates" "$run/.storage"
cp "$config/configuration.yaml" "$run/configuration.yaml"
cp -P "$config/custom_templates/sleep.jinja" "$run/custom_templates/sleep.jinja"
# The HTTP settings as the store keeps them: no trial of five minutes.
cp "$config/http" "$run/.storage/http"
person="$(jq -r .person "$config/scratch.json")"
phone="$(jq -r .phone "$config/scratch.json")"
printf '{"seen_at":%s,"last_input":0,"burst_since":0}\n' "$(date +%s)" >"$run/desk-state"

log "starting the scratch instance on $base"
(cd "$run" && exec "$hass" --config "$run") >"$run/instance.log" 2>&1 &
instance_pid=$!

# The instance is up once its onboarding status answers (the one read that
# needs no sign-in on 2026.12: the API root and every state do); nothing
# here reads a state before the token: five refusals ban the loopback.
ready=no
deadline=$(($(date +%s) + 600))
while [ "$(date +%s)" -lt "$deadline" ]; do
  [ -d "/proc/$instance_pid" ] || {
    tail -n 30 "$run/instance.log" >&2
    cannot_run "the instance ended before it answered"
  }
  body="$(curl -s --max-time 10 "$base/api/onboarding" || true)"
  case "$body" in *'"step"'*)
    ready=yes
    break
    ;;
  esac
  sleep 3
done
[ "$ready" = yes ] || {
  tail -n 30 "$run/instance.log" >&2
  cannot_run "the instance did not answer its onboarding status in ten minutes"
}

# One admin, by the onboarding's user step, and its token (never printed).
password="$(head -c 24 /dev/urandom | base64 | tr -d '+/=\n')"
code="$(curl -s --max-time 30 -X POST -H 'Content-Type: application/json' --data "{\"client_id\":\"$base/\",\"name\":\"Scratch\",\"username\":\"scratch\",\"password\":\"$password\",\"language\":\"en-US\"}" "$base/api/onboarding/users" | jq -r '.auth_code // empty' 2>/dev/null || true)"
[ -n "$code" ] || {
  tail -n 20 "$run/instance.log" >&2
  cannot_run "the onboarding's user step gave no code"
}
signed_in="$(curl -s --max-time 30 -X POST --data-urlencode 'grant_type=authorization_code' --data-urlencode "code=$code" --data-urlencode "client_id=$base/" "$base/auth/token" || true)"
token="$(printf '%s' "$signed_in" | jq -r '.access_token // empty' 2>/dev/null || true)"
refresh_token="$(printf '%s' "$signed_in" | jq -r '.refresh_token // empty' 2>/dev/null || true)"
token_at=$(date +%s)
[ -n "$token" ] || cannot_run "the sign-in gave no token"

# The instance listens before its helpers exist: nothing is moved until
# the tick is there (a call to a helper that does not exist yet does
# nothing and says so only in the log).
sleep_id="${person}_sleep"
deadline=$(($(date +%s) + 300))
while [ -z "$(st "automation.${sleep_id}_tick")" ] || [ -z "$(st sensor.desk_input_age)" ]; do
  [ "$(date +%s)" -lt "$deadline" ] || {
    tail -n 30 "$run/instance.log" >&2
    cannot_run "the sleep tick or the desk sensor never appeared"
  }
  sleep 3
done
witness_start
missing=""
for entity in "input_select.$sleep_id" "input_datetime.${person}_bedtime" "input_datetime.${person}_wake_time" "input_number.${person}_sleep_stirred" "input_boolean.sleep_announce_wake" "sensor.${person}_bedtime" "sensor.${person}_wake_time" "sensor.${person}_time_in_bed" "sensor.${person}_measured_sleep" "sensor.desk_input_age" "script.${person}_go_to_sleep" "script.${person}_wake_up" "script.announce" "automation.${sleep_id}_tick"; do
  [ -n "$(st "$entity")" ] || missing="$missing $entity"
done
check "the sleep entities exist at the start" "$([ -z "$missing" ] && echo yes || echo no)" "missing:$missing"

# ── The phone as it lies on the desk before the evening ──────────────
text scr_activity still
call input_select select_option '{"entity_id":"input_select.scr_zone","option":"home"}'
sleep 3
check "the phone is home before the evening" "$([ "$(st "device_tracker.${phone}")" = home ] && echo yes || echo no)" "$(st "device_tracker.${phone}")"
number scr_brightness 0
number scr_segment_end 0
put_down
report 10 4
use_app
sleep 3
missing=""
for entity in "binary_sensor.${phone}_interactive" "binary_sensor.${phone}_device_locked" "sensor.${phone}_sleep_confidence" "sensor.${phone}_last_update_trigger" "device_tracker.${phone}"; do
  current="$(st "$entity")"
  case "$current" in "" | unknown | unavailable) missing="$missing $entity=$current" ;; esac
done
check "the phone's entities have a value" "$([ -z "$missing" ] && echo yes || echo no)" "missing:$missing"
check "the state is awake before the evening" "$([ "$(st "input_select.$sleep_id")" = awake ] && echo yes || echo no)"
call input_boolean turn_on '{"entity_id":"input_boolean.sleep_announce_wake"}'

# The instance's start is no event: a change inside two minutes of it is a
# write of the start.
read_entity "sensor.${person}_sleep_instance"
started="$(seconds "$(field .last_changed)")"
wait=$((started + 125 - $(date +%s)))
if [ "$wait" -gt 0 ]; then
  log "  waiting $wait s past the instance's start"
  sleep_watch "$wait"
fi

# ── The first night ──────────────────────────────────────────────────
put_down_time=$(date +%s)
use_app
report 95 1
log "  the phone is put down, and reports sleep"
reached=""
wait_state settling 150 "the settling" || true
check "the quiet evening settles within a minute and a half" "$([ -n "$reached" ] && echo yes || echo no)"
read_entity "sensor.${person}_bedtime"
bedtime="$(seconds "$(field .state)")"
check "the bedtime is when the phone went quiet" "$(within "$bedtime" "$put_down_time" 2 && echo yes || echo no)" "$(field .state)"
reached=""
wait_state asleep 200 "the confirmation" || true
# Minutes are counted whole, rounded: two minutes are reached from 90 s on,
# and the tick that sees them comes within the minute after.
check "the period is asleep two minutes after the bedtime" "$([ -n "$reached" ] && [ "$((reached - put_down_time))" -ge 89 ] && [ "$((reached - put_down_time))" -le 180 ] && echo yes || echo no)" "$((${reached:-0} - put_down_time)) s after the phone was put down"

# A glance at the phone in the night: not the wake-up.
sleep_watch 20
pick_up
sleep 20
put_down
log "  the phone is glanced at for twenty seconds"
sleep_watch 235
check "a glance at the phone leaves the period asleep" "$([ "$(st "input_select.$sleep_id")" = asleep ] && echo yes || echo no)" "$(st "input_select.$sleep_id")"
stirred="$(st "input_number.${person}_sleep_stirred")"
check "the glance opened an episode that is forgotten" "$([ "${stirred%.*}" = 0 ] && echo yes || echo no)" "$stirred"
case "$(st "sensor.${person}_wake_time")" in "" | unknown | unavailable) glance_wrote=no ;; *) glance_wrote=yes ;; esac
check "the glance wrote no wake-up time" "$([ "$glance_wrote" = no ] && echo yes || echo no)" "$(st "sensor.${person}_wake_time")"
said="$(st input_text.scr_announced)"
check "the glance said nothing" "$([ -z "$said" ] || [ "$said" = unknown ] && echo yes || echo no)" "$said"

# The real wake-up: the phone reports awake once it is picked up.
woke=$(date +%s)
pick_up
report 8 6
log "  the phone is picked up for good, and reports awake"
reached=""
wait_state awake 150 "the wake-up" || true
check "the wake-up ends the period within two minutes and a half" "$([ -n "$reached" ] && echo yes || echo no)"
read_entity "sensor.${person}_wake_time"
recorded="$(seconds "$(field .state)")"
check "the wake-up time is when the phone was picked up" "$(within "$recorded" "$woke" 2 && echo yes || echo no)" "$(field .state)"
said="$(st input_text.scr_announced)"
at="$(said_at "$said")"
check "the speaker is told the greeting once, at the wake-up" "$([ "$(said_count "$said")" = 1 ] && [ "$at" -ge "$woke" ] && [ "$((at - woke))" -le 180 ] && echo yes || echo no)" "${said:0:160}"
slept="$(st "sensor.${person}_time_in_bed")"
case "$slept" in '' | *[!0-9]*) slept=0 ;; esac
slept="${slept%.*}"
check "the minutes in bed are the length of the period" "$([ "$slept" -ge 3 ] && echo yes || echo no)" "$slept"
said_before="$said"

# ── The second night, with the toggle off and the desk witness dead ──
check "the state is awake before the second evening" "$([ "$(st "input_select.$sleep_id")" = awake ] && echo yes || echo no)" "$(st "input_select.$sleep_id")"
call input_boolean turn_off '{"entity_id":"input_boolean.sleep_announce_wake"}'
# The witness is stopped here: a night must begin without it.
kill "$witness_pid" 2>/dev/null || true
wait "$witness_pid" 2>/dev/null || true
witness_pid=""
deadline=$(($(date +%s) + 130))
while [ "$(st sensor.desk_input_age)" != unavailable ] && [ "$(date +%s)" -lt "$deadline" ]; do sleep 5; done
check "the desk witness reads unavailable once its heartbeat is stale" "$([ "$(st sensor.desk_input_age)" = unavailable ] && echo yes || echo no)" "$(st sensor.desk_input_age)"
# The phone that was picked up in the morning is put down again.
use_app
put_down
put_down_time=$(date +%s)
report 95 1
reached=""
wait_state settling 150 "the second settling" || true
check "the second evening settles with the desk witness dead" "$([ -n "$reached" ] && echo yes || echo no)"
reached=""
wait_state asleep 200 "the second confirmation" || true
check "the second period is asleep" "$([ -n "$reached" ] && echo yes || echo no)"
sleep_watch 70
# A keystroke at the desk: the witness runs again and has seen it.
typed="$(date +%s)"
date +%s >"$run/desk-last-input"
witness_start
log "  a keystroke at the desk"
reached=""
wait_state awake 150 "the desk's wake-up" || true
check "a keystroke at the desk ends the period" "$([ -n "$reached" ] && echo yes || echo no)"
read_entity "sensor.${person}_wake_time"
recorded="$(seconds "$(field .state)")"
check "the wake-up time is the keystroke" "$(within "$recorded" "$typed" 3 && echo yes || echo no)" "$(field .state)"
check "nothing is said with the toggle off" "$([ "$(st input_text.scr_announced)" = "$said_before" ] && echo yes || echo no)" "$(st input_text.scr_announced)"

# ── By hand ───────────────────────────────────────────────────────────
call script "${person}_go_to_sleep"
sleep 4
check "Sleep now is asleep at once" "$([ "$(st "input_select.$sleep_id")" = asleep ] && echo yes || echo no)" "$(st "input_select.$sleep_id")"
call script "${person}_wake_up"
sleep 4
check "Wake up now is awake at once" "$([ "$(st "input_select.$sleep_id")" = awake ] && echo yes || echo no)" "$(st "input_select.$sleep_id")"
said="$(st input_text.scr_announced)"
check "Wake up now speaks with the toggle off" "$([ "$said" != "$said_before" ] && [ "$(said_count "$said")" -gt "$(said_count "$said_before")" ] && echo yes || echo no)" "${said:0:160}"

# ── The phone's figure for the period ─────────────────────────────────
# The phone's sleep segment sensor keeps its newest segment for days. The
# measured sleep shows a segment only when it ended inside the period the
# bedtime helper names (2026-12-24: 72 minutes from the afternoon before
# stood beside a nap of four hours and nineteen minutes). The helpers still
# hold the period of "Sleep now" and "Wake up now" a moment ago.
bed="$(seconds "$(st "input_datetime.${person}_bedtime")")"
woke="$(seconds "$(st "input_datetime.${person}_wake_time")")"
# segment <minutes> <start> <end> — a sleep segment the phone delivered. Its
# sensor holds the length in milliseconds, as the phone's own does.
segment() {
  number scr_segment "$(($1 * 60000))"
  number scr_segment_start "$2"
  number scr_segment_end "$3"
  sleep 3
}
segment 420 "$((bed - 28800))" "$((bed - 3600))"
check "a segment that ended before the bedtime is not the period's" "$([ "$(st "sensor.${person}_measured_sleep")" = unknown ] && echo yes || echo no)" "$(st "sensor.${person}_measured_sleep")"
segment 259 "$((woke - 15540))" "$woke"
check "a segment that ended inside the period is the phone's figure" "$([ "$(st "sensor.${person}_measured_sleep")" = 259 ] && echo yes || echo no)" "$(st "sensor.${person}_measured_sleep")"
segment 259 "$((woke - 15540))" "$((woke + 1000))"
check "a segment that ended after the period is not the period's" "$([ "$(st "sensor.${person}_measured_sleep")" = unknown ] && echo yes || echo no)" "$(st "sensor.${person}_measured_sleep")"

errors="$(grep -c -E 'Template variable warning|TemplateError|Error rendering|Error executing script|Invalid config|referenced entities .* are missing' "$run/instance.log" || true)"
check "the instance's log holds no template error and no missing entity" "$([ "$errors" = 0 ] && echo yes || echo no)" "$errors lines"
stop_instance
log "the run is under $run"
echo "home-assistant sleep scratch: $((checks - failures)) passed, $failures failed of $checks"
[ "$failures" -eq 0 ]
