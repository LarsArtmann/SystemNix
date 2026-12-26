#!/usr/bin/env bash
# Regression fixture for the cause line of the failure toast
# (platforms/nixos/system/scheduled-tasks.nix, the notify-failure@ unit).
#
# WHY (2026-12-23): the hook watch of the television failed 127 runs in
# twenty hours. The failure route fired 127 times and the 22 toasts that
# were shown said "failed" and the name of the unit, so each of them cost a
# journal read before it said anything. The toast now carries how the unit
# stands and the last line of its last run that says why, masked by the one
# redaction program of the fleet (hooks/redact.sed of crush-config), or
# nothing when the journal cannot be read or that program is missing.
#
# What is pinned, by driving the REAL functions extracted from the module
# (never a hand-copied twin) under set -euo pipefail, the mode the unit's
# script runs in, with journalctl and systemctl answered by fixtures:
#   the line that says why beats a later quiet line
#   of two lines that say why, the last one
#   systemd's own lines about the unit are never the cause
#   a line in the JSON log format is found the same way
#   only systemd's lines, or blanks        -> empty (Finished and Failed to start too)
#   a unit that ended well                 -> empty
#   what the stop steps print after the run -> never the cause
#   the run before the last one             -> never read
#   a line that says abort or gave up       -> a cause (a guard's stop)
#   a fault that counts nothing ("errors=0") -> not a cause; a fault named
#                                              elsewhere on the line still is
#   a journal without a line that says why -> its last line
#   a journal that cannot be read          -> empty
#   a secret in the line                   -> masked (the value never printed)
#   no redaction program                   -> shows nothing, and says so in the journal
#   runs of blanks become one; 200 characters at most
#   the journal is asked by unit name, the last 200 lines, messages only
#   failure_state: exit 1, signal 15, timed out, start limit hit, a step
#                   before the main command, running, auto-restart, nothing
# Wiring pins: the call sites, the body, the redaction program's path, the
# dry run, and the two runtime inputs in the toast's own list.
# Seven mutation legs prove the fixture can fail: reading past the exit line
# into the stop steps, the run before the last one read instead of the last,
# systemd's Finished line taken for the cause, the first line taken instead
# of the last, the missing program not failing closed, the cut widened past
# the toast, a count of zero taken for a cause.
#
# usage: test-notify-failure-cause.sh <scheduled-tasks.nix> <redact.sed>
set -uo pipefail

MODULE="${1:?usage: test-notify-failure-cause.sh <path/to/scheduled-tasks.nix> <path/to/redact.sed>}"
REDACT="${2:?usage: test-notify-failure-cause.sh <path/to/scheduled-tasks.nix> <path/to/redact.sed>}"
test -r "$REDACT" || {
  echo "FAIL: the redaction program is not readable: $REDACT" >&2
  exit 1
}

PASS_CNT=0
FAIL_CNT=0
ok() { PASS_CNT=$((PASS_CNT + 1)); }
bad() {
  echo "FAIL: $1" >&2
  FAIL_CNT=$((FAIL_CNT + 1))
}

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# ── Extraction from the module ──────────────────────────────────────────
# The functions sit in the Nix indented string at eighteen spaces. Nix to
# shell: `''${` is `${`.
extract_fn() { # extract_fn <function name> -> dedented, unescaped source
  local body
  body="$(awk -v n="$1" '
    index($0, "                  " n "() {") == 1 { on = 1 }
    on { print }
    on && index($0, "                  }") == 1 { exit }
  ' "$MODULE")"
  [ -n "$body" ] || return 1
  printf '%s\n' "$body" | sed -e 's/^ \{18\}//' -e "s/''\\\$[{]/\${/g"
}

write_functions() { # -> both functions in $1, or fail
  local cause state
  cause="$(extract_fn failure_cause)" || {
    bad "wiring: failure_cause not found in $(basename "$MODULE") (moved, renamed or reformatted past extraction)"
    return 1
  }
  state="$(extract_fn failure_state)" || {
    bad "wiring: failure_state not found in $(basename "$MODULE") (moved, renamed or reformatted past extraction)"
    return 1
  }
  printf '%s\n\n%s\n' "$cause" "$state" >"$1"
  bash -n "$1" || {
    bad "the extracted functions do not parse as bash"
    return 1
  }
}

# ── Fixtures ────────────────────────────────────────────────────────────
# journalctl and systemctl are shell functions of the names the extracted
# code calls; they answer from the FIX_* variables of the caller.
FIXTURES="$WORK/fixtures.sh"
cat >"$FIXTURES" <<'EOF'
journalctl() {
  printf '%s' "$*" >"$JOURNAL_ARGS_FILE"
  [ "${FIX_JOURNAL_RC:-0}" = 0 ] || return 1
  printf '%s\n' "$FIX_JOURNAL"
}
systemctl() {
  case "$4" in
  SubState) printf '%s\n' "${FIX_SUB:-failed}" ;;
  Result) printf '%s\n' "${FIX_RESULT:-exit-code}" ;;
  ExecMainStatus) printf '%s\n' "${FIX_STATUS:-1}" ;;
  *) return 1 ;;
  esac
}
# logger keeps its text and nothing reaches a journal.
logger() { cat >"$LOGGER_FILE"; }
EOF
export REDACT_PROGRAM="$REDACT"
export UNIT="x.service"
export LOGGER_FILE="$WORK/logger-text"
: >"$LOGGER_FILE"
# The arguments of the journal read go through a file: a command
# substitution is a subshell, and a variable set there stays there.
export JOURNAL_ARGS_FILE="$WORK/journal-args"

# run_strict <functions file> <shell code>: the code under the unit's mode.
run_strict() {
  (
    set -euo pipefail
    # shellcheck source=/dev/null
    source "$1"
    # shellcheck source=/dev/null
    source "$FIXTURES"
    eval "$2"
  )
}

check() { # check <leg> <expected> <actual>
  if [ "$2" = "$3" ]; then
    ok
  else
    bad "$1: expected [$2], got [$3]"
  fi
}

# ── The legs, against one module file ───────────────────────────────────
run_legs() {
  local funcs="$WORK/functions.sh" out failed_before
  failed_before="$FAIL_CNT"
  write_functions "$funcs" || return 1

  # the line that says why beats a later quiet line
  FIX_JOURNAL='Starting up
television-apply: ssh: connect to host 192.168.1.10 port 22: Connection refused
all done for now'
  out="$(run_strict "$funcs" 'failure_cause television-hook.service')" || bad "leg 1: the function did not end well"
  check "the line that says why beats a later quiet line" 'television-apply: ssh: connect to host 192.168.1.10 port 22: Connection refused' "$out"

  # of two lines that say why, the last one
  FIX_JOURNAL='ERROR: the first cause
level=info something else
television-apply: ERROR: the second cause
done'
  out="$(run_strict "$funcs" 'failure_cause x.service')" || bad "leg 2: the function did not end well"
  check "the last of two lines that say why" 'television-apply: ERROR: the second cause' "$out"

  # systemd's own lines about the unit are never the cause
  FIX_JOURNAL="Started The screen.
television-dashboard[99]: time=2026-12-22T22:16:08+01:00 level=INFO msg=shutting down
television-dashboard: shutting down: context deadline exceeded
television-dashboard.service: Main process exited, code=exited, status=1/FAILURE
television-dashboard.service: Failed with result 'exit-code'.
television-dashboard.service: Consumed 1min 46s CPU time"
  out="$(run_strict "$funcs" 'failure_cause television-dashboard.service')" || bad "leg 3: the function did not end well"
  check "systemd's lines are not the cause" 'television-dashboard: shutting down: context deadline exceeded' "$out"

  # a line of the JSON log format
  FIX_JOURNAL='{"time":"2026-12-23T01:00:00+01:00","level":"INFO","msg":"starting"}
{"time":"2026-12-23T01:00:01+01:00","level":"ERROR","msg":"apply: the set did not answer in 30 s"}'
  out="$(run_strict "$funcs" 'failure_cause y.service')" || bad "leg 4: the function did not end well"
  check "a line in the JSON log format" '{"time":"2026-12-23T01:00:01+01:00","level":"ERROR","msg":"apply: the set did not answer in 30 s"}' "$out"

  # only systemd's lines and blanks (the newer wording too: Finished, Failed to start)
  FIX_JOURNAL='
Started x.

Stopping x...
x.service: Control process exited, code=exited, status=1/FAILURE
x.service: Failed with result 'exit-code'.
x.service: Finished x.
Failed to start x, the description of the unit.
x.service: Triggering OnFailure= dependencies.
x.service: Consumed 5s CPU time'
  out="$(run_strict "$funcs" 'failure_cause x.service')" || bad "leg 5: the function did not end well"
  check "only systemd lines and blanks: empty" '' "$out"

  # a journal with no line that says why: its last line
  FIX_JOURNAL='hello
bye'
  out="$(run_strict "$funcs" 'failure_cause x.service')" || bad "leg 6: the function did not end well"
  check "a quiet journal gives its last line" 'bye' "$out"

  # a unit that ended well: its Finished line is not a cause (the dry run
  # on the host of 2026-12-23 offered the hook watch's as one)
  FIX_JOURNAL='Starting Keep the television as this generation declares it: its boot hook applied, or applied from here.
Finished Keep the television as this generation declares it: its boot hook applied, or applied from here.
television-hook.service: Consumed 2s CPU time'
  out="$(run_strict "$funcs" 'failure_cause television-hook.service')" || bad "leg 5c: the function did not end well"
  check "a unit that ended well: empty" '' "$out"

  # what the stop steps print after the run is not the cause, even when it
  # says why (read on the host 2026-12-23: pim-sync prints "published
  # metrics to" after systemd's exit line)
  FIX_JOURNAL='the grant of the account expired at 03:00
pim-sync.service: Main process exited, code=exited, status=1/FAILURE
pim-sync: ERROR: the metrics could not be published
pim-sync.service: Failed with result '"'"'exit-code'"'"'.'
  out="$(run_strict "$funcs" 'failure_cause pim-sync.service')" || bad "leg 5b: the function did not end well"
  check "a stop step's line is not the cause" 'the grant of the account expired at 03:00' "$out"

  # the last run of the unit, never the one before it (read on the host
  # 2026-12-23: the first exit line inside the window was the previous
  # run's, and the toast offered a line of that run)
  FIX_JOURNAL='ERROR: the earlier run said this
x.service: Main process exited, code=exited, status=1/FAILURE
x.service: Failed with result '"'"'exit-code'"'"'.
Starting x, the description of the unit...
x[7]: all quiet here'
  out="$(run_strict "$funcs" 'failure_cause x.service')" || bad "leg 11: the function did not end well"
  check "the last run of the unit is read, not the one before" 'x[7]: all quiet here' "$out"

  # a guard that stops a job in a word of its own (read on the host
  # 2026-12-23: the build cleaner stops before its main command)
  FIX_JOURNAL='OK: the guard read the disk
BTRFS GUARD: ABORT — device-unallocated at 0%, below the floor
  1. Free extents first, then the runbook steps'
  out="$(run_strict "$funcs" 'failure_cause nix-build-cleanup.service')" || bad "leg 12: the function did not end well"
  check "a line that says abort is a cause" 'BTRFS GUARD: ABORT — device-unallocated at 0%, below the floor' "$out"

  # a run that counts its faults (read on the host 2026-12-26: the last line
  # of the sync is "errors=0" on a good run, and it was offered as the cause)
  FIX_JOURNAL='Starting x, the description of the unit...
ERROR: the token refresh answered invalid_grant
OUT: google sync (incremental): created=0 updated=0 errors=0
x[5]: Main process exited, code=exited, status=1/n/a'
  out="$(run_strict "$funcs" 'failure_cause x.service')" || bad "leg 13: the function did not end well"
  check "a line that counts nothing is not a cause" 'ERROR: the token refresh answered invalid_grant' "$out"

  # a count of zero does not hide a fault named elsewhere on the line
  FIX_JOURNAL='Starting x, the description of the unit...
sync done: 0 errors, but the upload was refused by the server'
  out="$(run_strict "$funcs" 'failure_cause x.service')" || bad "leg 14: the function did not end well"
  check "a fault beside a zero count is a cause" 'sync done: 0 errors, but the upload was refused by the server' "$out"

  # a line that counts nothing and says nothing else leaves the last line
  FIX_JOURNAL='Starting x, the description of the unit...
the run compared 12 facts
OUT: google sync (incremental): created=0 updated=0 errors=0'
  out="$(run_strict "$funcs" 'failure_cause x.service')" || bad "leg 15: the function did not end well"
  check "a line that counts nothing alone is the last line, not a cause" 'OUT: google sync (incremental): created=0 updated=0 errors=0' "$out"

  # a journal that cannot be read
  FIX_JOURNAL='ERROR: never seen'
  FIX_JOURNAL_RC=1
  out="$(run_strict "$funcs" 'failure_cause x.service')" || bad "leg 7: the function did not end well"
  check "an unreadable journal: empty" '' "$out"
  unset FIX_JOURNAL_RC

  # a secret in the line is masked
  FIX_JOURNAL='login with --token abcdef123456789012345678 failed'
  out="$(run_strict "$funcs" 'failure_cause x.service')" || bad "leg 8: the function did not end well"
  case "$out" in
  *abcdef123456789012345678*)
    bad "leg 8: the secret reached the toast: [$out]"
    ;;
  *REDACTED*)
    ok
    ;;
  *)
    bad "leg 8: nothing marks the masked value: [$out]"
    ;;
  esac

  # no redaction program: nothing is shown, the function ends well, and
  # the journal says that the cause is withheld (the toast that says
  # nothing without a word is the class of 2026-12-21 and 22)
  FIX_JOURNAL='ERROR: the cause is here'
  : >"$LOGGER_FILE"
  out="$(REDACT_PROGRAM= run_strict "$funcs" 'failure_cause x.service')" || bad "leg 9: the function did not end well without the program"
  check "leg 9: no redaction program shows nothing" '' "$out"
  check "leg 9: no redaction program is said in the journal" 'the cause of x.service is withheld: this host has no redaction program' "$(tr -d '\n' <"$LOGGER_FILE")"

  # with the program nothing is written to the journal by this function
  : >"$LOGGER_FILE"
  FIX_JOURNAL='ERROR: the cause is here'
  run_strict "$funcs" 'failure_cause x.service' >/dev/null || bad "leg 9b: the function did not end well"
  check "leg 9b: with the program the journal gets nothing from this function" '' "$(cat "$LOGGER_FILE")"

  # blanks become one, and 200 characters at most
  FIX_JOURNAL="ERROR:$(printf '\t\t')tabbed   blanks $(head -c 400 /dev/zero | tr '\0' x)"
  out="$(run_strict "$funcs" 'failure_cause x.service')" || bad "leg 10: the function did not end well"
  check "blanks squeezed" 'ERROR: tabbed blanks' "${out%% x*}"
  check "200 characters at most" 200 "${#out}"

  # the journal is asked by unit name, the last 200 lines, messages only
  FIX_JOURNAL='ERROR: cause'
  : >"$JOURNAL_ARGS_FILE"
  run_strict "$funcs" 'failure_cause the-unit.service >/dev/null' || bad "leg 11: the function did not end well"
  check "the journal read" '-u the-unit.service -n 200 -o cat --no-pager' "$(cat "$JOURNAL_ARGS_FILE")"

  # how the unit stands
  out="$(FIX_SUB=failed FIX_RESULT=exit-code FIX_STATUS=1 run_strict "$funcs" 'failure_state x.service')" || bad "leg 12: the function did not end well"
  check "a failed unit" 'exit 1' "$out"
  out="$(FIX_SUB=failed FIX_RESULT=signal FIX_STATUS=15 run_strict "$funcs" 'failure_state x.service')" || bad "leg 13: the function did not end well"
  check "a killed unit" 'signal 15' "$out"
  out="$(FIX_SUB=running run_strict "$funcs" 'failure_state x.service')" || bad "leg 14: the function did not end well"
  check "a unit that is back" 'running' "$out"
  out="$(FIX_SUB=auto-restart run_strict "$funcs" 'failure_state x.service')" || bad "leg 15: the function did not end well"
  check "a unit waiting for its restart" 'auto-restart' "$out"
  out="$(FIX_SUB=failed FIX_RESULT=success run_strict "$funcs" 'failure_state x.service')" || bad "leg 16: the function did not end well"
  check "a unit that ended well: nothing" '' "$out"
  out="$(FIX_SUB=failed FIX_RESULT=exit-code FIX_STATUS=0 run_strict "$funcs" 'failure_state x.service')" || bad "leg 17: the function did not end well"
  check "a unit that failed around its main command" 'a step before the main command failed' "$out"
  out="$(FIX_SUB=failed FIX_RESULT=timeout FIX_STATUS=1 run_strict "$funcs" 'failure_state x.service')" || bad "leg 18: the function did not end well"
  check "a unit that ran out of time" 'timed out' "$out"
  out="$(FIX_SUB=failed FIX_RESULT=start-limit-hit FIX_STATUS=0 run_strict "$funcs" 'failure_state x.service')" || bad "leg 19: the function did not end well"
  check "a unit that hit its start limit" 'start limit hit' "$out"
  [ "$FAIL_CNT" = "$failed_before" ]
}

run_legs "$MODULE"
LEGS_FAILED=$FAIL_CNT

# ── Wiring pins ─────────────────────────────────────────────────────────
pin() { # pin <what> <fixed string> [file]
  if grep -qF -- "$2" "${3:-$MODULE}"; then
    ok
  else
    bad "wiring: $1 not found in $(basename "${3:-$MODULE}")"
  fi
}
pin "the cause is asked for the failed unit" 'CAUSE="$(failure_cause "$UNIT")"'
pin "the state is read for the failed unit" 'STATE="$(failure_state "$UNIT")"'
pin "the cause goes into the body" 'BODY="$BODY: $CAUSE"'
pin "the state goes into the body" 'BODY="$BODY [$STATE]"'
pin "the redaction program is set for the script" 'REDACT_PROGRAM="${redactProgram}"'
pin "the program is the one of the fleet" 'hooks/redact.sed'
# The inputs of a real host reach a module through its arguments, those of
# a bare test host through `_module.args`: both are read (2026-12-23: the
# second alone left the program empty on evo-x2 while the VM test passed).
pin "the inputs are read from the module arguments first" 'if moduleArgs ? inputs then'
pin "the inputs are read from _module.args second" 'config._module.args ? inputs'
pin "a host that renders the toast must have the program" 'assertion = redactProgram != "";'
pin "the dry run" 'NOTIFY_FAILURE_DRY_RUN'
pin "the body goes to the journal through stdin" "printf '%s\\n' \"\$BODY\" | logger -t \"\$UNIT\" -p user.err"
# The two runtime inputs must sit in the toast's list, not the page's.
awk '/"notify-failure@" = \{/ { on = 1 } /"notify-failure-p0@" = \{/ { on = 0 } on' "$MODULE" >"$WORK/toast.nix"
pin "journalctl in the toast's own list" 'pkgs.systemd' "$WORK/toast.nix"
pin "sed in the toast's own list" 'pkgs.gnused' "$WORK/toast.nix"
pin "grep in the toast's own list" 'pkgs.gnugrep' "$WORK/toast.nix"
pin "awk in the toast's own list" 'pkgs.gawk' "$WORK/toast.nix"

# ── Mutation legs: the same legs against a planted defect ───────────────
# The mutant's failures are counted inside a subshell, never as ours.
mutate() { # mutate <name> <sed expression> <text the failing leg's line carries>
  local name="$1" expression="$2" must_fail="$3" copy="$WORK/mutant-$1.nix" log="$WORK/mutant-$1.log"
  sed -e "$expression" "$MODULE" >"$copy"
  if cmp -s "$copy" "$MODULE"; then
    bad "mutation $name: the expression changed nothing (the anchored text moved)"
    return 0
  fi
  if (MODULE="$copy" run_legs) >"$log" 2>&1; then
    bad "mutation $name: every leg still passes"
    return 0
  fi
  if grep -q -- "FAIL: $must_fail" "$log"; then
    ok
  else
    bad "mutation $name: failed for another reason than [$must_fail]:"
    sed 's/^/    /' "$log" >&2
  fi
}
mutate "read-past-the-exit-line" 's/^ *break$/  continue/' "a stop step's line is not the cause"
# The run before the last one is kept out by one assignment in the awk
# program (start = i at every line in which systemd starts the unit).
mutate "earlier-run" 's/^ *start = i$/  start = 1/' "the last run of the unit is read, not the one before"
mutate "finished-line" 's/|Finished |Failed with result/|Failed with result/' "a unit that ended well: empty"
mutate "first-line" '0,/tail -n 1 || true)"/s//head -n 1 || true)"/' "the last of two lines that say why"
# The three blanking passes: each commented out, the count of a run is a cause again.
mutate "zero-count-is-a-cause" 's/^ *gsub(/  #gsub(/' "a line that counts nothing is not a cause"
# The guard is the whole if block: five lines from the test of the program.
mutate "no-fail-closed" '/if \[ -z "..\${REDACT_PROGRAM:-}" \]; then/,+4d' "leg 9"
mutate "wide-cut" 's/cut -c1-200/cut -c1-400/' "200 characters at most"

echo "PASS: $PASS_CNT  FAIL: $FAIL_CNT (legs against the module: $LEGS_FAILED failed)"
[ "$FAIL_CNT" = 0 ] && [ "$LEGS_FAILED" = 0 ]
