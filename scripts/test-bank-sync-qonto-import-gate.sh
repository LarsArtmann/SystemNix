#!/usr/bin/env bash
# Fixture selftest for scripts/lib/bank-sync-qonto-import-gate.sh, the
# ExecCondition and ExecStartPost of bank-sync-qonto-import: the stamp that
# skips an unchanged import, the wait for bank-sync.service, and the exit
# codes systemd reads (1 skip, 0 run, 255 fail). The unit used to run inside
# every switch transaction and meet the restarting daemon in its startup
# preflight (SQLITE_BUSY, 2026-12-19 23:43); a gate that skipped on a failure
# of its own would hide that import forever, so that leg is a fixture here.
# Exits non-zero on the first violated expectation. Wired as
# checks.<system>.bank-sync-qonto-import-gate-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="${GATE:-$here/lib/bank-sync-qonto-import-gate.sh}"

fail() {
  echo "SELFTEST FAIL: $*" >&2
  exit 1
}
PASS=()
ok() {
  PASS+=("$*")
  echo "PASS $*"
}

scratch="$(mktemp -d "${TMPDIR:-/tmp}/qonto-import-gate-selftest.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

# systemctl stands in for the daemon's unit state. STUB_ACTIVE: yes (active
# at once), no (never), after=N (inactive for N-1 polls, then active),
# never-called (the leg must not ask: an unchanged stamp skips first).
POLLS=0
systemctl() {
  POLLS=$((POLLS + 1))
  case "${STUB_ACTIVE:-yes}" in
    yes) return 0 ;;
    no) return 3 ;;
    after=*)
      if [ "$POLLS" -ge "${STUB_ACTIVE#after=}" ]; then return 0; else return 3; fi
      ;;
    never-called)
      echo "SELFTEST FAIL: the daemon was asked although the stamp says skip" >&2
      exit 99
      ;;
  esac
}
export -f systemctl
export STUB_ACTIVE POLLS

RC=99 OUT="" ERR=""
# run_check <stage> <wait> <file>... - one `check` run; fills RC, OUT, ERR.
run_check() {
  local stage="$1" wait="$2"
  shift 2
  POLLS=0
  OUT="$(bash "$GATE" check "$stage" "$wait" "$@" 2>"$scratch/stderr")"
  RC=$?
  ERR="$(cat "$scratch/stderr")"
}

stage="$scratch/stage"
mkdir -p "$stage"
printf 'a,1\n' >"$stage/a.csv"
printf 'b,2\n' >"$stage/b.csv"

# 1. Never imported, daemon active: run.
STUB_ACTIVE=yes run_check "$stage" 5 a.csv b.csv
[ "$RC" -eq 0 ] || fail "no stamp and an active daemon must run the import (exit $RC, stderr: $ERR)"
if [[ "$OUT" != *"bank-sync.service is active; importing"* ]]; then
  fail "the run verdict must say why it runs (got: $OUT)"
fi
ok "no stamp, daemon active: run (exit 0)"

# 2. Never imported, daemon never active: fail after the wait, naming it.
STUB_ACTIVE=no run_check "$stage" 1 a.csv b.csv
[ "$RC" -eq 255 ] || fail "a daemon that never gets active must fail the unit (exit $RC)"
if [[ "$ERR" != *"did not reach active within 1s"* ]]; then
  fail "the wait verdict must name the wait (got: $ERR)"
fi
ok "no stamp, daemon never active: fail after the wait (exit 255)"

# 3. The daemon gets active on the second poll: run.
STUB_ACTIVE=after=2 run_check "$stage" 3 a.csv b.csv
[ "$RC" -eq 0 ] || fail "a daemon that gets active inside the wait must let the import run (exit $RC, stderr: $ERR)"
ok "daemon active on the second poll: run (exit 0)"

# 4. The daemon gets active only after the wait: fail.
STUB_ACTIVE=after=5 run_check "$stage" 2 a.csv b.csv
[ "$RC" -eq 255 ] || fail "a daemon active only after the wait must fail the unit (exit $RC)"
ok "daemon active after the wait only: fail (exit 255)"

# 5. stamp: records every checksum and leaves no half-written file.
stamp_out="$(bash "$GATE" stamp "$stage" a.csv b.csv)" || fail "stamp exited $?"
[ -n "$stamp_out" ] || fail "stamp printed nothing"
[ -f "$stage/.import.sha256" ] || fail "stamp wrote no $stage/.import.sha256"
[ ! -e "$stage/.import.sha256.new" ] || fail "stamp left the .new file behind"
expected="$(cd "$stage" && sha256sum a.csv b.csv)"
[ "$(cat "$stage/.import.sha256")" = "$expected" ] || fail "the stamp does not hold the two sha256sum lines"
ok "stamp holds one sha256sum line per file"

# 6. Unchanged since the stamp: skip without asking the daemon.
STUB_ACTIVE=never-called run_check "$stage" 5 a.csv b.csv
[ "$RC" -eq 1 ] || fail "unchanged files must skip with exit 1 (exit $RC, stderr: $ERR)"
if [[ "$OUT" != *"byte-identical to the last complete import"* ]]; then
  fail "the skip verdict must say so (got: $OUT)"
fi
ok "unchanged since the stamp: skip (exit 1), the daemon not asked"

# 7. One file changed since the stamp: run again.
printf 'b,3\n' >"$stage/b.csv"
STUB_ACTIVE=yes run_check "$stage" 5 a.csv b.csv
[ "$RC" -eq 0 ] || fail "a changed file must run the import again (exit $RC)"
ok "a changed file since the stamp: run (exit 0)"

# 8. The stamp survives a failed import: `check` never writes one.
[ "$(cat "$stage/.import.sha256")" = "$expected" ] || fail "check rewrote the stamp"
ok "check leaves the stamp alone (a failed import runs again)"

# 9. A file set the stamp does not cover: run.
STUB_ACTIVE=yes run_check "$stage" 5 a.csv
[ "$RC" -eq 0 ] || fail "a file list the stamp does not cover must run (exit $RC)"
ok "a stamp of another file set: run (exit 0)"

# 10. The check's own failures are 255, never the skip code: a stage dir
#     that does not exist, and a mis-wired command line.
STUB_ACTIVE=yes run_check "$scratch/absent" 1 a.csv
[ "$RC" -eq 255 ] || fail "a missing stage dir must fail the condition, not skip (exit $RC)"
if [[ "$ERR" != *"unexpected failure"* ]]; then
  fail "the failure verdict must say it is unexpected (got: $ERR)"
fi
ok "a missing stage dir: fail (exit 255), not a skip"
bash "$GATE" >/dev/null 2>"$scratch/stderr"
[ "$?" -eq 255 ] || fail "a call without a mode must fail loudly"
grep -q '^usage:' "$scratch/stderr" || fail "a call without a mode must print the usage"
bash "$GATE" check "$stage" 5 >/dev/null 2>&1
[ "$?" -eq 255 ] || fail "check without files must fail loudly"
bash "$GATE" stamp "$stage" >/dev/null 2>&1
[ "$?" -eq 255 ] || fail "stamp without files must fail loudly"
ok "a mis-wired command line: fail (exit 255) with the usage"

# 11. A stage dir this user cannot write (the root-owned one the first
#     timer run met, 2026-12-20): the stamp names it and fails (255),
#     never a silent success. Root writes everywhere, so root skips this.
if [ "$(id -u)" -eq 0 ]; then
  echo "SKIP an unwritable stage dir (running as root: every directory is writable)"
else
  locked="$scratch/locked"
  mkdir -p "$locked"
  cp "$stage/a.csv" "$locked/"
  chmod 0555 "$locked"
  ERR="$(bash "$GATE" stamp "$locked" a.csv 2>&1 >/dev/null)"
  RC=$?
  chmod 755 "$locked"
  [ "$RC" -eq 255 ] || fail "an unwritable stage dir must fail the stamp (exit $RC)"
  if [[ "$ERR" != *"cannot write $locked"* ]]; then
    fail "the stamp must name the unwritable directory (got: $ERR)"
  fi
  [ ! -e "$locked/.import.sha256" ] || fail "no stamp may exist for an unwritable directory"
  ok "an unwritable stage dir: the stamp names it and fails (exit 255)"
fi

echo "bank-sync-qonto-import-gate selftest: ${#PASS[@]} checks passed (11 as root, 12 otherwise)"
