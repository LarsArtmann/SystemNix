#!/usr/bin/env bash
# shellcheck shell=bash
# Fixture selftest for the desk witness of the Home Assistant sleep detection
# (modules/nixos/services/home-assistant-desk-activity.sh). The script runs
# against a fake event stream with the shape of the real one
# (tests/fixtures/home-assistant-desk-activity/libinput). What it must get
# right: a device added or removed is not input; a pointer move and a key
# are; the heartbeat goes on while nothing happens; and a stream that ends
# ends the script. Exits non-zero on the first violated expectation and then
# keeps what it made. Wired as checks.<system>.home-assistant-desk-activity-selftest.
#
# The two ways of running the witness:
# - plain (no DESK_ACTIVITY_WRAPPED): the script composed as writeShellApplication
#   composes it, with the stand-in in front of the caller's PATH;
# - wrapped (DESK_ACTIVITY_WRAPPED is the built package, whose libinput input
#   is the stand-in): the wrapper under a PATH that holds nothing else, so
#   whatever the script calls has to come from its runtime inputs (the first
#   run of the real unit died on mv, 2026-12-20, while the plain run passed
#   on a host).
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="${DESK_ACTIVITY_SCRIPT:-$here/../modules/nixos/services/home-assistant-desk-activity.sh}"
FIXTURES="${DESK_ACTIVITY_FIXTURES:-$here/../tests/fixtures/home-assistant-desk-activity}"
WRAPPED="${DESK_ACTIVITY_WRAPPED:-}"

fail() {
  echo "SELFTEST FAIL: $*" >&2
  # A failed run keeps what it made, with what the witness wrote.
  if [ -n "${scratch:-}" ] && [ -d "$scratch" ]; then
    : >"$scratch/.keep"
    echo "--- the witness's own log:" >&2
    sed -n '1,20p' "$scratch/witness.log" >&2
    echo "--- kept: $scratch" >&2
  fi
  exit 1
}
passed=0
pass() {
  passed=$((passed + 1))
  echo "PASS $*"
}

scratch="$(mktemp -d "${TMPDIR:-/tmp}/desk-activity-selftest.XXXXXX")"
witness_pid=""
cleanup() {
  [ -z "$witness_pid" ] || kill "$witness_pid" 2> /dev/null
  if [ -e "$scratch/.keep" ]; then
    echo "kept the failed run under $scratch" >&2
  else
    rm -rf "$scratch"
  fi
}
trap cleanup EXIT

mkdir -p "$scratch/bin"
if [ -n "$WRAPPED" ]; then
  [ -x "$WRAPPED/bin/desk-activity" ] || fail "no wrapper at $WRAPPED/bin/desk-activity"
  # The script as its unit runs it: the built wrapper, with nothing else.
  witness_exec() {
    exec env PATH="$scratch/bin" "$WRAPPED/bin/desk-activity" "$@"
  }
else
  [ -f "$FIXTURES/libinput" ] || fail "no stand-in libinput under $FIXTURES"
  # The stand-in in front of the caller's PATH, under this host's bash.
  sed "1s|.*|#!$(command -v bash)|" "$FIXTURES/libinput" >"$scratch/bin/libinput"
  chmod +x "$scratch/bin/libinput"
  # The script as writeShellApplication composes it: shebang and three modes.
  {
    printf '#!/usr/bin/env bash\nset -o errexit -o nounset -o pipefail\n'
    cat "$SCRIPT"
  } >"$scratch/witness.sh"
  witness_exec() {
    exec env PATH="$scratch/bin:$PATH" bash "$scratch/witness.sh" "$@"
  }
fi

# value_of <state text> <key>: the number, up to the comma after it or, for
# the last key of the file, its closing brace.
value_of() {
  local rest=${1#*\""$2"\":}
  rest=${rest%%,*}
  printf '%s' "${rest%%\}*}"
}

# start_witness <events scenario> <state file>: starts the witness with the
# heartbeat at four seconds and prints nothing. Not called in a command
# substitution: the pid is the caller's, and a background witness would hold
# the substitution's pipe open anyway. The start second is $start_epoch; the
# witness's errors go to the scratch directory.
start_witness() {
  mkdir -p "$(dirname "$2")"
  export DESK_ACTIVITY_EVENTS="$1"
  # The subshell execs the witness, so the pid is the witness's own.
  ( witness_exec "$2" 4 ) >"$scratch/witness.log" 2>&1 &
  witness_pid=$!
  start_epoch=$(date +%s)
}

# wait_until <epoch second>
wait_until() {
  local now
  while :; do
    now=$(date +%s)
    (( now >= $1 )) && break
    sleep 0.25
  done
}

# read_state <state file>: the file, or the reason there is none.
read_state() {
  [ -f "$1" ] && return 0
  if [ -d "/proc/$witness_pid" ]; then
    fail "no state file at $1 after a second, and the witness is still running"
  fi
  fail "no state file at $1: the witness ended early"
}

# Three devices added at once; a pointer move at five seconds, a key at nine,
# a device removed at twelve; the stream ends at fifteen.
state="$scratch/state-a/last-input"
start_witness with-input "$state"
start=$start_epoch
wait_until $(( start + 1 ))
sleep 0.5
read_state "$state"
text=$(cat "$state")
last=$(value_of "$text" last_input)
[ "$last" = 0 ] || fail "devices added read as input: last_input $last"
seen=$(value_of "$text" seen_at)
(( seen >= start )) || fail "heartbeat $seen is older than the start $start"
pass "a device added is not input, and the heartbeat is current"
wait_until $(( start + 6 ))
sleep 0.75
text=$(cat "$state")
last=$(value_of "$text" last_input)
(( last >= start + 5 && last < start + 8 )) || fail "the pointer move at five seconds is not the last input: $last (start $start)"
burst=$(value_of "$text" burst_since)
[ "$burst" = "$last" ] || fail "the first input did not open the burst: burst $burst, last $last"
pass "a pointer move is input, and it opens the burst"
wait_until $(( start + 11 ))
sleep 0.75
text=$(cat "$state")
last=$(value_of "$text" last_input)
(( last >= start + 9 )) || fail "the key at nine seconds is not the last input: $last (start $start)"
burst=$(value_of "$text" burst_since)
(( burst >= start + 5 && burst < start + 8 )) || fail "the burst moved: $burst (start $start)"
pass "a key is input, inside the same burst"
seen=$(value_of "$text" seen_at)
wait_until $(( start + 14 ))
sleep 0.75
text=$(cat "$state")
last=$(value_of "$text" last_input)
(( last <= start + 10 )) || fail "a device removed read as input: last_input $last (start $start)"
pass "a device removed is not input"
# The heartbeat is four seconds: a publish has come since the read before.
seen_later=$(value_of "$text" seen_at)
(( seen_later > seen )) || fail "the heartbeat stood still at $seen"
pass "the heartbeat goes on while nothing happens"
wait "$witness_pid" && rc=0 || rc=$?
witness_pid=""
(( rc != 0 )) || fail "the witness ended with 0 when its stream ended"
ended=$(date +%s)
(( ended >= start + 14 )) || fail "the witness ended before its stream did: $(( ended - start )) s"
pass "a stream that ends ends the witness, non-zero"

# A quiet desk: a device is added and nothing else happens for fifteen
# seconds. Nothing is input, and the heartbeat goes on.
state="$scratch/state-b/last-input"
start_witness quiet "$state"
start=$start_epoch
wait_until $(( start + 6 ))
sleep 0.75
read_state "$state"
text=$(cat "$state")
last=$(value_of "$text" last_input)
[ "$last" = 0 ] || fail "a quiet desk read as input: last_input $last"
seen=$(value_of "$text" seen_at)
(( seen >= start + 4 )) || fail "no heartbeat by the sixth second: seen_at $seen (start $start)"
pass "a quiet desk is not input, and the heartbeat goes on"

echo "desk-activity selftest: $passed passed"
