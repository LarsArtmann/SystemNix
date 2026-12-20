#!/usr/bin/env bash
# Fixture selftest for scripts/lib/buildcache-gc-legacy-trim.sh, the root
# ExecStartPre of buildcache-gc that trims the legacy ~/tmp/go-lint tree.
# Inside the unit's read-only sandbox the same trim only filled the journal
# (about 17,500 `cannot delete` lines per run) and reclaimed nothing; the
# fixtures pin what goes (files eight days old or older), what stays (fresh
# files, the directories that still hold them), the emptied directories
# that go with them, and that a directory the script cannot read costs a
# line, never the gc. Exits non-zero on the first violated expectation.
# Wired as checks.<system>.buildcache-gc-legacy-trim-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TRIM="${TRIM:-$here/lib/buildcache-gc-legacy-trim.sh}"

fail() {
  echo "SELFTEST FAIL: $*" >&2
  exit 1
}
PASS=()
ok() {
  PASS+=("$*")
  echo "PASS $*"
}

scratch="$(mktemp -d "${TMPDIR:-/tmp}/buildcache-gc-legacy-trim-selftest.XXXXXX")"
trap 'chmod -R u+rX "$scratch" 2>/dev/null; rm -rf "$scratch"' EXIT

RC=99 OUT="" ERR=""
run() {
  OUT="$(bash "$TRIM" "$@" 2>"$scratch/stderr")"
  RC=$?
  ERR="$(cat "$scratch/stderr")"
}

fresh() {
  touch "$1"
}
stale() {
  touch -d '9 days ago' "$1"
}

# 1. An absent directory (every host without the legacy tree): skipped,
#    silent, exit 0.
run "$scratch/absent"
[ "$RC" -eq 0 ] || fail "an absent directory must exit 0 (exit $RC)"
[ -z "$OUT" ] || fail "an absent directory must print nothing (got: $OUT)"
ok "absent directory: skipped, silent"

# 2. A stale file and a fresh one: the stale goes, the fresh stays, and a
#    directory left empty by the trim goes with it.
dir="$scratch/go-lint"
mkdir -p "$dir/00" "$dir/ff"
stale "$dir/00/stale-a"
stale "$dir/ff/stale-b"
fresh "$dir/00/fresh"
run "$dir"
[ "$RC" -eq 0 ] || fail "a trim must exit 0 (exit $RC)"
[ ! -e "$dir/00/stale-a" ] || fail "a stale file must go"
[ -e "$dir/00/fresh" ] || fail "a fresh file must stay"
[ ! -e "$dir/ff" ] || fail "a directory emptied by the trim must go"
[ -d "$dir/00" ] || fail "a directory that still holds a file must stay"
if [[ "$OUT" != *"removed about 2 file(s) older than 7 days"* ]]; then
  fail "the trim must report its count (got: $OUT)"
fi
ok "stale files removed, fresh kept, emptied directory gone, count reported"

# 3. Nothing older than the gate: nothing changes.
mkdir -p "$dir/ff"
fresh "$dir/ff/fresh-too"
before="$(find "$dir" | sort | wc -l)"
run "$dir"
[ "$RC" -eq 0 ] || fail "a trim with nothing to do must exit 0 (exit $RC)"
[ "$(find "$dir" | sort | wc -l)" -eq "$before" ] || fail "nothing to do must change nothing"
if [[ "$OUT" != *"nothing older than 7 days"* ]]; then
  fail "a trim with nothing to do must say so (got: $OUT)"
fi
ok "nothing older than the gate: unchanged, reported"

# 4. Two directories in one call: the absent one is skipped, the other is
#    trimmed and stays behind as the empty directory it then is.
other="$scratch/go-lint-analysis"
mkdir -p "$other/aa"
stale "$other/aa/only"
run "$scratch/absent" "$other"
[ "$RC" -eq 0 ] || fail "two directories must exit 0 (exit $RC)"
[ -d "$other" ] || fail "the trimmed directory itself must stay (mindepth 1)"
[ -z "$(ls -A "$other")" ] || fail "the trimmed directory must be empty"
if [[ "$OUT" != *"$other"* || "$OUT" == *"absent"* ]]; then
  fail "the report must name the trimmed directory alone (got: $OUT)"
fi
ok "two directories: absent skipped, trimmed one reported and kept as an empty directory"

# 5. A directory the script cannot read: named on stderr with find's own
#    error, untouched, exit 0 (best effort).
locked="$scratch/locked"
mkdir -p "$locked/bb"
stale "$locked/bb/entry"
chmod 000 "$locked"
run "$locked"
[ "$RC" -eq 0 ] || fail "an unreadable directory must exit 0 (exit $RC)"
chmod 755 "$locked"
[ -e "$locked/bb/entry" ] || fail "an unreadable directory must be left as it was"
if [[ "$ERR" != *"$locked: could not list it"* ]]; then
  fail "an unreadable directory must be named on stderr (got: $ERR)"
fi
ok "unreadable directory: named with find's error, untouched, exit 0"

# 6. A file where a directory was named: skipped like an absent one.
run "$scratch/stderr"
[ "$RC" -eq 0 ] || fail "a file in place of a directory must exit 0 (exit $RC)"
ok "a file in place of a directory: skipped"

echo "buildcache-gc-legacy-trim selftest: ${#PASS[@]} of 6 checks passed"
