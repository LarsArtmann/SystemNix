#!/usr/bin/env bash
# Selftest of predeploy_eval_failed in scripts/pre-deploy-check.sh: the
# printer of a failed configuration evaluation. The eval's cause is the last
# line nix writes; until 2027-01-01 the printer kept seven lines after the
# first "error", all trace frames, and three batteries of that day ended
# "evaluation failed" with no cause shown.
#
# Usage: test-pre-deploy-eval-failed.sh <path to pre-deploy-check.sh> <work dir>
# The function is read out of the script and run against fixtures; the script
# itself is never started.
set -uo pipefail

source_script=$1
work=$2
mkdir -p "$work"
passed=0
failed=0

ok() {
  passed=$((passed + 1))
  echo "PASS: $*"
}

no() {
  failed=$((failed + 1))
  echo "FAIL: $*"
}

check() {
  local label=$1
  shift
  if "$@"; then
    ok "$label"
  else
    no "$label"
  fi
}

check_absent() {
  # check_absent <label> <text> <needle>: passes when the text holds no line
  # that starts with the needle
  if printf '%s\n' "$2" | grep -q "^$3"; then
    no "$1"
  else
    ok "$1"
  fi
}

# The function, read whole out of the script, with `fail` stubbed.
functext=$(awk '/^predeploy_eval_failed\(\) \{/{p=1} p{print} p&&/^\}/{exit}' "$source_script")
check "the function is in the script" grep -q '^predeploy_eval_failed() {' <<<"$functext"
eval "$functext"
# A call is counted through a file: the stub runs inside $(...), where a
# counter of the parent shell would not move.
calls="$work/fail.calls"
: > "$calls"
fail() {
  echo "$*" >> "$calls"
  echo "FAIL-CALLED: $*"
}
calls_now() {
  wc -l < "$calls"
}

# Fixture 1: what nix wrote on 2027-01-01: settings lines, pin traces, then
# an error with a trace of eighteen frames and the cause as the last line.
{
  echo "Using saved setting for 'warn-dirty = false' from ~/.local/share/nix/trusted-settings.json."
  echo "trace: flake-input-pin-audit: deliberate input pins in effect (LIFT these when their condition clears):"
  echo "    qmd is deliberately pinned — TAG-PINNED at v2.9.0"
  echo "trace: warning: go-standard.vendorHash appears to be a placeholder"
  echo "error:"
  for i in $(seq 1 18); do
    echo "       … while evaluating the attribute '${i}'"
    echo "         at /nix/store/source/modules/number-${i}.nix:${i}:4:"
  done
  echo "       error: attribute 'override' missing"
  echo ""
} > "$work/long.err"

out=$(predeploy_eval_failed "$work/long.err" 2>&1)
printf '%s\n' "$out" | sed 's/^/      | /'
check "long: the failure is reported once" [ "$(calls_now)" -eq 1 ]
check "long: twelve lines at most" [ "$(printf '%s\n' "$out" | grep -vc '^FAIL-CALLED')" -le 12 ]
check "long: the first line is the error" grep -q '^      error:$' <<<"$out"
check "long: the cause is shown" grep -q "attribute 'override' missing" <<<"$out"
check "long: the newest frame is shown" grep -q 'number-18.nix:18:4' <<<"$out"
check "long: the cut is named" grep -q '^      … 27 lines of the trace not shown …$' <<<"$out"
check_absent "long: no settings line" "$out" "      Using saved setting"
check_absent "long: no trace line of the pin audit" "$out" "      trace: flake-input-pin-audit"

# Fixture 2: a short error, shown whole.
{
  echo "error: syntax error, unexpected end of file"
  echo "       at «string»:18:58:"
  echo ""
} > "$work/short.err"
out=$(predeploy_eval_failed "$work/short.err" 2>&1)
printf '%s\n' "$out" | sed 's/^/      | /'
check "short: three lines, whole" [ "$(printf '%s\n' "$out" | grep -vc '^FAIL-CALLED')" -eq 2 ]
check_absent "short: no cut marker" "$out" "      … "
check "short: the failure is reported" [ "$(calls_now)" -eq 2 ]

# Fixture 3: nothing usable.
: > "$work/empty.err"
out=$(predeploy_eval_failed "$work/empty.err" 2>&1)
printf '%s\n' "$out" | sed 's/^/      | /'
check "empty: says so" grep -q '^      (the eval printed no error text)$' <<<"$out"
check "empty: the failure is reported" [ "$(calls_now)" -eq 3 ]

# Fixture 4: nix ends some errors with a second "error" line, in its own
# indentation: it is the last line, so it is among the nine kept.
{
  echo "error:"
  for i in $(seq 1 20); do echo "       … while evaluating frame ${i}"; done
  echo "       … while evaluating something else"
  echo "       error: file 'flake.nix' was not found in the flake"
} > "$work/two-errors.err"
out=$(predeploy_eval_failed "$work/two-errors.err" 2>&1)
printf '%s\n' "$out" | sed 's/^/      | /'
check "a final error line: kept, the last of the nine" grep -q "error: file 'flake.nix' was not found in the flake$" <<<"$out"
check "a final error line: the failure is reported" [ "$(calls_now)" -eq 4 ]

# Planted defect: the printer that stood before 2027-01-01 keeps seven lines
# after the first "error" and loses the cause of the long fixture.
old_printer() {
  local shown=0 line
  while IFS= read -r line; do
    printf '      %s\n' "$line" | cut -c1-300
    shown=$((shown + 1))
    [ "$shown" -lt 12 ] || break
  done < <(grep -A 7 '^error' "$1" 2>/dev/null | grep -v '^ *$' | head -n 12)
  fail "nixosConfigurations.evo-x2 evaluation failed"
}
out=$(old_printer "$work/long.err" 2>&1)
check "the old printer shows the first frames (the fixture reaches past its seven lines)" grep -q "while evaluating the attribute '1'" <<<"$out"
check_absent "the old printer loses the cause (so the fixture tells the two printers apart)" "$out" ".*attribute 'override' missing"

echo "pre-deploy eval-failed selftest: $passed checks passed, $failed failed"
[ "$failed" -eq 0 ]
