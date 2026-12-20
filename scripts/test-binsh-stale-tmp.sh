#!/usr/bin/env bash
# Fixture selftest for scripts/lib/binsh-stale-tmp.sh, the cleanup that runs
# ahead of NixOS' binsh activation snippet: a stale directory at /.bin.tmp
# made `ln -sfn usr/bin /.bin.tmp` land inside it and the following mv fail
# at every switch of evo-x2 from 2026-12-19 01:37 to 2026-12-20. A directory
# of symlinks goes; a directory with anything else stays and is named; the
# cleanup never fails. Exits non-zero on the first violated expectation.
# Wired as checks.<system>.binsh-stale-tmp-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLEAN="${CLEAN:-$here/lib/binsh-stale-tmp.sh}"

fail() {
  echo "SELFTEST FAIL: $*" >&2
  exit 1
}
PASS=()
ok() {
  PASS+=("$*")
  echo "PASS $*"
}

scratch="$(mktemp -d "${TMPDIR:-/tmp}/binsh-stale-tmp-selftest.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

# run <root> - one cleanup run; fills RC, OUT, ERR.
RC=99 OUT="" ERR=""
run() {
  OUT="$(bash "$CLEAN" "$1" 2>"$scratch/stderr")"
  RC=$?
  ERR="$(cat "$scratch/stderr")"
}

link() {
  ln -s "$2" "$1"
}

# 1. Nothing there (every host but evo-x2): exit 0, no output.
root="$scratch/r1"
mkdir -p "$root"
run "$root"
[ "$RC" -eq 0 ] || fail "no directory must exit 0 (exit $RC)"
[ -z "$OUT$ERR" ] || fail "no directory must print nothing (got: $OUT$ERR)"
ok "no /.bin.tmp: exit 0, silent"

# 2. The live shape: a directory with the two symlinks evo-x2 carried
#    (`bin -> usr/bin` from every activation, `true -> coreutils` from the
#    capture boot): gone after the run.
root="$scratch/r2"
mkdir -p "$root/.bin.tmp"
link "$root/.bin.tmp/bin" "usr/bin"
link "$root/.bin.tmp/true" "/nix/store/g57zg1bh6jvpzvzdpn0x6dlkcdfh55wm-coreutils-9.12/bin/true"
run "$root"
[ "$RC" -eq 0 ] || fail "a directory of symlinks must exit 0 (exit $RC)"
[ ! -e "$root/.bin.tmp" ] || fail "a directory of symlinks must be removed"
if [[ "$OUT" != *"removed the stale symlink directory"* ]]; then
  fail "the removal must be reported (got: $OUT)"
fi
ok "a directory of symlinks: removed, exit 0"

# 3. The link itself (mid-activation state, the normal case): untouched.
root="$scratch/r3"
mkdir -p "$root"
link "$root/.bin.tmp" "usr/bin"
run "$root"
[ "$RC" -eq 0 ] || fail "the temporary link must exit 0 (exit $RC)"
[ -L "$root/.bin.tmp" ] || fail "the temporary link must stay"
[ -z "$OUT" ] || fail "the temporary link must not be reported (got: $OUT)"
ok "the temporary link itself: untouched"

# 4. A directory with a regular file: stays, named, exit 0.
root="$scratch/r4"
mkdir -p "$root/.bin.tmp"
printf 'data\n' >"$root/.bin.tmp/notes"
link "$root/.bin.tmp/bin" "usr/bin"
run "$root"
[ "$RC" -eq 0 ] || fail "a directory with a file must still exit 0 (exit $RC)"
[ -f "$root/.bin.tmp/notes" ] || fail "a directory with a file must stay"
[ -L "$root/.bin.tmp/bin" ] || fail "a directory with a file keeps its links"
if [[ "$ERR" != *"$root/.bin.tmp/notes"* ]]; then
  fail "the kept directory must name its other entry (got: $ERR)"
fi
ok "a directory with a regular file: kept, the file named"

# 5. A directory with a nested directory (of symlinks only): stays.
root="$scratch/r5"
mkdir -p "$root/.bin.tmp/inner"
link "$root/.bin.tmp/inner/bin" "usr/bin"
run "$root"
[ "$RC" -eq 0 ] || fail "a nested directory must still exit 0 (exit $RC)"
[ -d "$root/.bin.tmp/inner" ] || fail "a nested directory must stay"
ok "a directory with a nested directory: kept"

# 6. A dangling symlink (its target gone) still counts as a symlink.
root="$scratch/r6"
mkdir -p "$root/.bin.tmp"
link "$root/.bin.tmp/true" "/nix/store/missing-coreutils/bin/true"
run "$root"
[ "$RC" -eq 0 ] || fail "a dangling symlink must exit 0 (exit $RC)"
[ ! -e "$root/.bin.tmp" ] || fail "a dangling symlink is a symlink: the directory goes"
ok "a dangling symlink: still a symlink, the directory removed"

# 7. A root given with a trailing slash (the default is /): same verdict.
root="$scratch/r7"
mkdir -p "$root/.bin.tmp"
link "$root/.bin.tmp/bin" "usr/bin"
run "$root/"
[ "$RC" -eq 0 ] || fail "a root with a trailing slash must exit 0 (exit $RC, stderr: $ERR)"
[ ! -e "$root/.bin.tmp" ] || fail "a root with a trailing slash must be cleaned"
ok "a root with a trailing slash: removed, exit 0"

echo "binsh-stale-tmp selftest: ${#PASS[@]} of 7 checks passed"
