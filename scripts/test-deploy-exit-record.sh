#!/usr/bin/env bash
# Fixture for the deploy exit record (scripts/deploy.sh).
#
# Why this exists: on 2026-12-11 22:58 and again on 2026-12-12 21:23 a deploy
# recorded `deploy exited code=0` while its log stopped mid-battery (both
# inside §11), with no summary line and no switch. The cause is the log
# redirect `exec > >(sudo tee -a …)`: when that reader stops, the next write
# raises SIGPIPE, bash dies on it and hands its EXIT trap a status of 0, so a
# truncated run was recorded as a success. The trap now reports a 0 without an
# end-of-script marker as UNFINISHED and exits non-zero.
#
# The trap is EXTRACTED from scripts/deploy.sh, never copied: a copy would pass
# this fixture while the real script drifted back to the old shape.
#
# Run: bash scripts/test-deploy-exit-record.sh
set -uo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
DEPLOY="$REPO/scripts/deploy.sh"
WORK=$(mktemp -d "${TMPDIR:-/tmp}/deploy-exit-record.XXXXXX")
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0
ok() {
  PASS=$((PASS + 1))
  printf '  ok   %s\n' "$1"
}
no() {
  FAIL=$((FAIL + 1))
  printf '  FAIL %s\n' "$1"
}
check_has() { # <file> <needle> <label>
  if grep -qF -- "$2" "$1" 2>/dev/null; then ok "$3"; else no "$3 (missing: $2)"; fi
}
check_lacks() { # <file> <needle> <label>
  if grep -qF -- "$2" "$1" 2>/dev/null; then no "$3 (found: $2)"; else ok "$3"; fi
}

# sudo/docker-free stubs: the trap calls `sudo tee` and `sudo systemd-cat`.
mkdir -p "$WORK/bin"
printf '#!/bin/sh\nexec "$@"\n' >"$WORK/bin/sudo"
printf '#!/bin/sh\ncat >/dev/null\n' >"$WORK/bin/systemd-cat"
chmod +x "$WORK/bin/sudo" "$WORK/bin/systemd-cat"
export PATH="$WORK/bin:$PATH"

# Extract the unit under test: the flag definitions, the PIPE trap and
# deploy_exit_record, exactly as they are in scripts/deploy.sh.
awk '
  /^DEPLOY_LOG_BROKEN=0$/ { inblock = 1 }
  inblock { print }
  inblock && /^[[:space:]]*exit "\$code"[[:space:]]*$/ { getline; print; exit }
' "$DEPLOY" >"$WORK/trap.inc"
if [ ! -s "$WORK/trap.inc" ]; then
  echo "FAIL: could not extract the trap block from $DEPLOY — the fixture would be vacuous" >&2
  exit 1
fi
if ! grep -q 'deploy_exit_record()' "$WORK/trap.inc"; then
  echo "FAIL: extracted block has no deploy_exit_record()" >&2
  exit 1
fi
# A too-large block means the end pattern missed and the driver would execute
# the WHOLE deploy script instead of the trap (happened while writing this
# fixture: an anchored /^exit "\$code"/ never matched the indented line and
# the fixture ran a real deploy attempt).
inc_lines=$(wc -l <"$WORK/trap.inc")
if [ "$inc_lines" -gt 60 ]; then
  echo "FAIL: extracted $inc_lines lines — the end pattern missed, refusing to run a half deploy" >&2
  exit 1
fi

run_case() { # <name> <body>; echoes "<rc>"
  local name=$1 body=$2
  local dir="$WORK/$name"
  mkdir -p "$dir"
  {
    printf 'set -euo pipefail\n'
    printf 'DEPLOY_LOG_FILE=%q\n' "$dir/deploy.log"
    printf 'DEPLOY_LOG_DIR=%q\n' "$dir"
    cat "$WORK/trap.inc"
    printf 'trap deploy_exit_record EXIT\n'
    printf 'cd %q\n' "$dir"
    printf '%s\n' "$body"
  } >"$dir/driver.sh"
  (bash "$dir/driver.sh" >"$dir/stdout" 2>&1)
  echo $?
}

echo "== static shape of scripts/deploy.sh =="
last=$(grep -vE '^[[:space:]]*(#|$)' "$DEPLOY" | tail -1)
if [ "$last" = "DEPLOY_REACHED_END=1" ]; then
  ok "the end marker is the last executable line"
else
  no "the end marker is not the last executable line (found: $last)"
fi
check_has "$DEPLOY" "trap 'DEPLOY_LOG_BROKEN=1' PIPE" "a PIPE trap is installed"
check_has "$DEPLOY" 'DEPLOY_REACHED_END' "the trap knows the end marker"

echo "== recorded verdicts =="
rc=$(run_case finished 'DEPLOY_REACHED_END=1
echo "work done"
exit 0')
[ "$rc" -eq 0 ] && ok "a finished run exits with its own status (0)" || no "a finished run exited $rc, expected 0"
check_has "$WORK/finished/deploy.log" "deploy exited code=0" "a finished run is recorded as a normal exit"
check_lacks "$WORK/finished/deploy.log" "UNFINISHED" "a finished run is not called unfinished"

rc=$(run_case truncated 'echo "work started"
exit 0')
[ "$rc" -ne 0 ] && ok "a 0 without the end marker does NOT exit 0 (rc=$rc)" || no "a 0 without the end marker still exited 0"
check_has "$WORK/truncated/deploy.log" "deploy UNFINISHED code=70" "a truncated run is recorded as UNFINISHED"
check_lacks "$WORK/truncated/deploy.log" "deploy exited code=0" "a truncated run is never recorded as a success"

rc=$(run_case verdict 'echo "gate refused"
exit 12')
[ "$rc" -eq 12 ] && ok "a real non-zero verdict keeps its code (12)" || no "a non-zero verdict exited $rc, expected 12"
check_has "$WORK/verdict/deploy.log" "deploy exited code=12" "a non-zero verdict is recorded as such"

# The live failure mode: the log reader leaves, the shell keeps writing.
rc=$(run_case sigpipe 'exec > >(sleep 1; exit 0) 2>&1
echo "battery line"
sleep 2
echo "written after the reader left"
sleep 1')
check_lacks "$WORK/sigpipe/deploy.log" "deploy exited code=0" "a dead log reader never produces code=0 in the log"
if grep -qE "deploy (UNFINISHED|exited code=[1-9])" "$WORK/sigpipe/deploy.log" 2>/dev/null; then
  ok "a dead log reader is recorded as a failure or as UNFINISHED"
else
  no "a dead log reader produced no failure record (rc=$rc)"
fi

smoke_block=$(awk '
  /^  phase "Post-Deploy Smoke Test ==="$/ { inblock = 1 }
  /^  # Anchor assertion LAST/ { inblock = 0 }
  inblock { print }
' "$DEPLOY")
smoke_exit=$(awk '
  /^  case "\$smoke_rc" in$/ { inblock = 1 }
  inblock { print }
  inblock && /^  esac$/ { exit }
' "$DEPLOY")
if [[ -z $smoke_block || -z $smoke_exit || $(wc -l <<< "$smoke_block") -gt 40 || $(wc -l <<< "$smoke_exit") -gt 12 ]]; then
  echo "FAIL: could not safely isolate deploy smoke handling" >&2
  exit 1
fi

for fixture in '0 passed 0' '1 advisory 0' '3 regression 3' '1 absent 70' '0 absent 70' '3 absent 70' '143 absent 70' '1 passed 70' '1 missing 70'; do
  read -r child_rc receipt expected <<< "$fixture"
  rc=$(run_case "smoke-$child_rc-$receipt" "
phase() { :; }
nix() {
  case $receipt in
    absent) : ;;
    missing) unlink \"\$SYSTEMNIX_SMOKE_RECEIPT\" ;;
    *) printf '%s\\n' $receipt > \"\$SYSTEMNIX_SMOKE_RECEIPT\" ;;
  esac
  return $child_rc
}
$smoke_block
printf '%s\\n' 'anchor checks reached'
$smoke_exit
DEPLOY_REACHED_END=1")
  if [[ $rc == "$expected" ]]; then
    ok "smoke exit $child_rc with $receipt receipt yields deploy exit $expected"
  else
    no "smoke exit $child_rc with $receipt receipt yielded $rc, expected $expected"
  fi
  check_has "$WORK/smoke-$child_rc-$receipt/stdout" 'anchor checks reached' "anchor checks still follow smoke exit $child_rc/$receipt"
done

echo ""
printf '=== %d passed, %d failed ===\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
