#!/usr/bin/env bash
# The canary gauges of the mail relay for the textfile collector that
# mail-relay-metrics runs (one owner per prom file: this prints the lines,
# the collector writes the file).
#
# Arguments: the canary's state directory, the maximum age of the last
# accepted canary in seconds, and optionally the now to compute against
# (the fixture selftest passes a fixed one).
#
#   mail_relay_canary_last_run_epoch       0 until the canary ran once
#   mail_relay_canary_last_accepted_epoch  0 while no canary was ever relayed
#   mail_relay_canary_stale                1 once a canary ran and none was
#                                          accepted within the maximum age
#
# A fresh deploy reads 0 everywhere and is not red until its first run; a
# bouncing canary is red at its first run; an accepted canary keeps the relay
# green for the maximum age and no longer.
set -euo pipefail

STATE_DIR="${1:?the canary state directory is the first argument}"
MAX_AGE="${2:?the maximum age in seconds is the second argument}"
NOW="${3:-$(date +%s)}"

read_epoch() {
  local value=""
  if [ -r "$1" ]; then
    value="$(head -n 1 -- "$1" 2>/dev/null || true)"
  fi
  case "$value" in
    '' | *[!0-9]*) value=0 ;;
  esac
  printf '%s\n' "$value"
}

last_run="$(read_epoch "${STATE_DIR}/last-run")"
last_accepted="$(read_epoch "${STATE_DIR}/last-accepted")"

stale=0
if [ "$last_run" -gt 0 ]; then
  if [ "$last_accepted" -eq 0 ] || [ "$((NOW - last_accepted))" -gt "$MAX_AGE" ]; then
    stale=1
  fi
fi

echo "# HELP mail_relay_canary_last_run_epoch Unix time of the latest canary run (0: the canary never ran)"
echo "# TYPE mail_relay_canary_last_run_epoch gauge"
echo "mail_relay_canary_last_run_epoch $last_run"
echo "# HELP mail_relay_canary_last_accepted_epoch Unix time of the latest canary the relay relayed (0: none was)"
echo "# TYPE mail_relay_canary_last_accepted_epoch gauge"
echo "mail_relay_canary_last_accepted_epoch $last_accepted"
echo "# HELP mail_relay_canary_stale 1 once a canary ran and none was accepted within the maximum age"
echo "# TYPE mail_relay_canary_stale gauge"
echo "mail_relay_canary_stale $stale"
