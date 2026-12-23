#!/usr/bin/env bash
# Regression fixture for the cause line of the failure toast
# (platforms/nixos/system/scheduled-tasks.nix, the notify-failure@ unit).
#
# WHY (2026-12-23): the hook watch of the television failed 127 runs in
# twenty hours. The failure route fired 127 times and the 22 toasts that
# were shown said "failed" and the name of the unit, so each of them cost a
# journal read before it said anything. The toast now carries how the unit
# stands and the last line of its journal that says why, masked by the one
# redaction program of the fleet (hooks/redact.sed of crush-config), or
# nothing when the journal cannot be read or that program is missing.
#
# What is pinned, by driving the REAL functions extracted from the module
# (never a hand-copied twin) under set -euo pipefail, the mode the unit's
# script runs in, with journalctl and systemctl answered by fixtures:
#   the last line that says why beats a later quiet line, and an earlier one
#   systemd's own lines about the unit are never the cause
#   a line in the JSON log format is found the same way
#   only systemd's lines, or blanks        -> empty
#   a journal without a line that says why -> its last line
#   a journal that cannot be read          -> empty
#   a secret in the line                   -> masked (the value never printed)
#   no redaction program                   -> empty (fail closed)
#   runs of blanks become one, 200 characters at most
#   the journal is asked by unit name, the last 60 lines, messages only
#   failure_state: exit-code 1, signal 15, running, auto-restart, nothing
# Wiring pins: the call sites, the two runtime inputs the cause needs, the
# redaction program's path, the dry run, the body's last words.
# Four mutation legs prove the fixture can fail: systemd's exit line taken
# for the cause, the first line taken instead of the last, the missing
# program not failing closed, the cut widened past the toast.
#
# usage: test-notify-failure-cause.sh <scheduled-tasks.nix> <redact.sed>
set -uo pipefail

MODULE="${1:?usage: test-notify-failure-cause.sh <path/to/scheduled-tasks.nix> <path/to/redact.sed>}"
REDACT="${2:?usage: test-notify-failure-cause.sh <path/to/scheduled-tasks.nix> <path/to/redact.sed>}"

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
# Nix indented string to shell: `''${` is `${`. Fails closed on a `''`
# that these rules cannot undo.
unescape_nix() {
  local out
  out="$(sed -e "s/''\\\$[{]/\${/g")" || return 1
  case "$out" in
  *"'${EMPTY_MARK}"*) return 1 ;;
  esac
  printf '%s\n' "$out"
}

# extract_fn <module file> <function name> -> dedented, unescaped source
extract_fn() {
  local module="$1" name="$2" body
  body="$(awk -v n="$2" '
    index($0, "                  " n "() {") == 1 { on = 1 }
    on { print }
    on && index($0, "                  }") == 1 { exit }
  ' "$module")"
  if [ -z "$body" ]; then
    return 1
  fi
  printf '%s\n' "$body" | sed 's/^ \{18\}//' | sed -e "s/''\\\$[{]/\${/g"
}

# write_functions <module file> <target file>: both functions, or fail.
write_functions() {
  local module="$1" target="$2" cause state
  cause="$(extract_fn "$module" failure_cause)" || { bad "wiring: failure_cause not found in $(basename "$module") (moved, renamed or reformatted past extraction)"; return 1; }
  state="$(extract_fn "$module" failure_state)" || { bad "wiring: failure_state not found in $(basename "$module") (moved, renamed or reformatted past extraction)"; return 1; }
  {
    printf '%s\n\n%s\n' "$cause" "$state"
  } >"$target"
  bash -n "$target" || { bad "the extracted functions do not parse as bash"; return 1; }
}

# ── Fixtures ────────────────────────────────────────────────────────────
# journalctl and systemctl are shell functions of the names the extracted
# code calls; they answer from the FIX_* variables.
FIXTURES="$WORK/fixtures.sh"
cat >"$FIXTURES" <<'EOF'
journalctl() {
  JOURNAL_ARGS="$*"
  [ "${FIX_JOURNAL_RC:-0}" = 0 ] || return 1
  printf '%s\n' "$FIX_JOURNAL"
}
systemctl() {
  case "$3" in
  SubState) printf '%s\n' "${FIX_SUB:-failed}" ;;
  Result) printf '%s\n' "${FIX_RESULT:-exit-code}" ;;
  ExecMainStatus) printf '%s\n' "${FIX_STATUS:-1}" ;;
  *) return 1 ;;
  esac
}
EOF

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

# check <leg name> <expected> <actual>
check() {
  if [ "$2" = "$3" ]; then
    ok
  else
    bad "$1: expected [$2], got [$3]"
  fi
}

# ── The legs, against one module file ───────────────────────────────────
# run_legs <module file> -> 0 when every leg passes
run_legs() {
  local module="$1" funcs="$WORK/functions.sh" out rc before
  write_functions "$module" "$funcs" || return 1

  # 1. the last line that says why beats a later quiet line
  FIX_JOURNAL='Starting up
television-apply: cannot read the key: permission denied
all done for now'
  out="$(run_strict "$funcs" 'failure_cause television-hook.service')" || bad "leg 1: the function did not end well"
  check "the line that says why is chosen over a later quiet line" 'television-apply: cannot read the key: REDACTED denied' "$out"

  # 2. an earlier line that says why loses to a later one
  FIX_JOURNAL='ERROR: the first cause
level=warn something else
television-apply: ERROR: the second cause
done'
  out="$(run_strict "$funcs" 'failure_cause x.service')" || bad "leg 2: the function did not end well"
  check "the last of two lines that say why" 'television-apply: ERROR: the second cause' "$out"

  # 3. systemd's own lines about the unit are never the cause
  FIX_JOURNAL='Started The screen.
television-dashboard[99]: time=2026-12-22T22:16:08+01:00 level=INFO msg=shutting down
television-dashboard: shutting down: context deadline exceeded
television-dashboard.service: Main process exited, code=exited, status=1/FAILURE
television-dashboard.service: Failed with result '"'"'exit-code'"'"'.
television-dashboard.service: Consumed 1min 46s CPU time'
  out="$(run_strict "$funcs" 'failure_cause television-dashboard.service')" || bad "leg 3: the function did not end well"
  check "systemd'"'"'s lines are not the cause" 'television-dashboard: shutting down: context deadline exceeded' "$out"

  # 4. a line of the JSON log format
  FIX_JOURNAL='{"time":"2026-12-23T01:00:00+01:00","level":"INFO","msg":"starting"}
{"time":"2026-12-23T01:00:01+01:00","level":"ERROR","msg":"apply: ssh: connect to address 192.168.1.10 port 22: connection refused"}'
  out="$(run_strict "$funcs" 'failure_cause y.service')" || bad "leg 4: the function did not end well"
  check "a line in the JSON log format" '{"time":"2026-12-23T01:00:01+01:00","level":"ERROR","msg":"apply: ssh: connect to address 192.168.1.10 port 22: connection refused"}' "$out"

  # 5. only systemd's lines and blanks
  FIX_JOURNAL='
Started x.

Stopping x...
x.service: Deactivated successfully.
Stopped x.
x.service: Consumed 5s CPU time'
  out="$(run_strict "$funcs" 'failure_cause x.service')" || bad "leg 5: the function did not end well"
  check "only systemd lines and blanks: empty" '' "$out"

  # 6. a journal with no line that says why: its last line
  FIX_JOURNAL='hello
bye'
  out="$(run_strict "$funcs" 'failure_cause x.service')" || bad "leg 6: the function did not end well"
  check "a quiet journal gives its last line" 'bye' "$out"

  # 7. a journal that cannot be read
  FIX_JOURNAL='ERROR: never seen'
  FIX_JOURNAL_RC=1
  out="$(run_strict "$funcs" 'failure_cause x.service')" || bad "leg 7: the function did not end well"
  check "an unreadable journal: empty" '' "$out"
  unset FIX_JOURNAL_RC

  # 8. a secret in the line is masked
  FIX_JOURNAL='login with --token abcdef123456789012345678 failed'
  out="$(run_strict "$funcs" 'failure_cause x.service')" || bad "leg 8: the function did not end well"
  case "$out" in
  *abcdef123456789012345678*) bad "leg 8: the secret reached the toast: [$out]" ;;
  *REDACTED*) ok ;;
  *) bad "leg 8: nothing marks the masked value: [$out]" ;;
  esac

  # 9. no redaction program: empty, and no error
  FIX_JOURNAL='ERROR: the cause is here'
  out="$(REDACT_PROGRAM= run_strict "$funcs" 'failure_cause x.service')" || bad "leg 9: the function did not end well without the program"
  check "no redaction program: empty" '' "$out"

  # 10. blanks become one, and 200 characters at most
  FIX_JOURNAL="$(printf 'ERROR:\ttabbed   blanks\n%s' "$(head -c 400 /dev/zero | tr '\0' x)")"
  FIX_JOURNAL="ERROR:$(printf '\t\t')tabbed   blanks $(head -c 400 /dev/zero | tr '\0' x)"
  out="$(run_strict "$funcs" 'failure_cause x.service')" || bad "leg 10: the function did not end well"
  check "blanks squeezed" 'ERROR: tabbed blanks' "${out%% x*}"
  check "200 characters at most" 200 "${#out}"

  # 11. the journal is asked by unit name, the last 60 lines, messages only
  FIX_JOURNAL='ERROR: cause'
  out="$(run_strict "$funcs" 'failure_cause the-unit.service')" || bad "leg 11: the function did not end well"
  out="$(run_strict "$funcs" 'JOURNAL_ARGS=; failure_cause the-unit.service >/dev/null; printf "%s" "$JOURNAL_ARGS"')" || bad "leg 11b: the function did not end well"
  check "the journal read" '-u the-unit.service -n 60 -o cat --no-pager' "$out"

  # 12. how the unit stands
  out="$(FIX_SUB=failed FIX_RESULT=exit-code FIX_STATUS=1 run_strict "$funcs" 'failure_state x.service')" || bad "leg 12: the function did not end well"
  check "a failed unit" 'exit-code 1' "$out"
  out="$(FIX_SUB=failed FIX_RESULT=signal FIX_STATUS=15 run_strict "$funcs" 'failure_state x.service')" || bad "leg 13: the function did not end well"
  check "a killed unit" 'signal 15' "$out"
  out="$(FIX_SUB=running run_strict "$funcs" 'failure_state x.service')" || bad "leg 14: the function did not end well"
  check "a unit that is back" 'running' "$out"
  out="$(FIX_SUB=auto-restart run_strict "$funcs" 'failure_state x.service')" || bad "leg 15: the function did not end well"
  check "a unit waiting for its restart" 'auto-restart' "$out"
  out="$(FIX_SUB=failed FIX_RESULT=success run_strict "$funcs" 'failure_state x.service')" || bad "leg 16: the function did not end well"
  check "a unit that ended well: nothing" '' "$out"
}

before="$FAIL_CNT"
run_legs "$MODULE"
[ "$FAIL_CNT" = "$before" ] || { echo "the module fails its own legs"; exit 1; }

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
pin "the dry run" 'NOTIFY_FAILURE_DRY_RUN'
pin "journalctl is on the path of the unit" 'pkgs.systemd'
pin "sed is on the path of the unit" 'pkgs.gnused'
pin "the body goes through stdin to the journal" "printf '%s\\n' \"\$BODY\" | logger -t \"\$UNIT\" -p user.err"
# The two runtime inputs must sit in the toast's list, not the page's.
awk '/"notify-failure@" = \{/ { on = 1 } /"notify-failure-p0@" = \{/ { on = 0 } on' "$MODULE" >"$WORK/toast.nix"
pin "journalctl in the toast's own list" 'pkgs.systemd' "$WORK/toast.nix"
pin "sed in the toast's own list" 'pkgs.gnused' "$WORK/toast.nix"

# ── Mutation legs: the same legs against a planted defect ───────────────
# mutate <name> <sed expression> <the leg that must fail> <its expected text>
mutate() {
  local name="$1" expression="$2" must_fail="$3" copy="$WORK/mutant-$1.nix" log="$WORK/mutant-$1.log"
  sed -e "$expression" "$MODULE" >"$copy"
  if cmp -s "$copy" "$MODULE"; then
    bad "mutation $name: the expression changed nothing (the anchored text moved)"
    return 0
  fi
  if run_legs "$copy" >"$log" 2>&1 && grep -q "FAIL: $must_fail" "$log"; then
    bad "mutation $name: the leg [$must_fail] still passes"
    return 0
  fi
  if grep -q "FAIL: $must_fail" "$log"; then
    ok
  else
    bad "mutation $name: failed for another reason:" >&2
    sed 's/^/    /' "$log" >&2
  fi
}
mutate "systemd-exit-line" 's/|Main process exited)/)/' "systemd's lines are not the cause"
mutate "first-line" '0,/tail -n 1 || true)"/s//head -n 1 || true)"/' "the last of two lines that say why"
mutate "no-fail-closed" "/REDACT_PROGRAM:-}\" \] || return 0/d" "no redaction program: empty"
mutate "wide-cut" 's/cut -c1-200/cut -c1-400/' "200 characters at most"

echo "PASS: $PASS_CNT  FAIL: $FAIL_CNT"
[ "$FAIL_CNT" = 0 ]
