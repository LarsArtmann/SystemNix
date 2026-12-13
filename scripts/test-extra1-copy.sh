#!/usr/bin/env bash
# Selftest of scripts/extra1-apfs-copy.sh, the tool that copies a FileVault'd
# APFS volume to the HDD pool and then proves what landed.
#
# The verdicts ARE the product. A copy that skips a file, stops before its
# verdicts when one file could not be read, turns a sparse image into a dense
# one, drops the children of an excluded directory back into the comparison,
# or calls a tampered file "identical" looks exactly like a clean run. So
# every leg asserts what the script DID (the destination tree, the files it
# leaves next to its log, the exit code) and what it WROTE (its log), and the
# mutation legs at the end remove one guard each and prove that the case
# built for it then fails.
#
# Run: bash scripts/test-extra1-copy.sh [case ...]
#   no root, no pool and no APFS disk: the legs run the script in its fixture
#   mode (EXTRA1_FIXTURE=1); the refusal leg runs the production preflight
#   against a directory that is not a mountpoint.
set -uo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# EXTRA1_COPY_SCRIPT and the case arguments let the mutation legs run ONE case
# against a mutated copy of the script.
COPY_SCRIPT="${EXTRA1_COPY_SCRIPT:-$REPO_ROOT/scripts/extra1-apfs-copy.sh}"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/extra1-copy-selftest.XXXXXX")"
# EXTRA1_SELFTEST_KEEP=1 leaves the work directory (fixture trees, every run's
# log) behind for a look at what a failing assertion saw.
if [ -z "${EXTRA1_SELFTEST_KEEP:-}" ]; then
  trap 'rm -rf "$WORK"' EXIT
fi

MiB=$((1024 * 1024))
PROBE_BYTES=$((64 * MiB))
SPARSE_BYTES=$((256 * MiB))
MACOS_DIRS=(.Spotlight-V100 .fseventsd .Trashes .TemporaryItems .DocumentRevisions-V100)

TEST_FAILURES=0

fail() {
  echo "  FAIL $*"
  TEST_FAILURES=$((TEST_FAILURES + 1))
}

expect_eq() {
  local got="$1" want="$2" desc="$3"
  if [ "$got" = "$want" ]; then
    echo "  ok   $desc"
  else
    fail "$desc"
    echo "       want: [$want]"
    echo "       got:  [$got]"
  fi
}

# Glob match: `want` is an unquoted shell glob.
expect_match() {
  local got="$1" want="$2" desc="$3"
  # shellcheck disable=SC2254
  case "$got" in
  $want) echo "  ok   $desc" ;;
  *)
    fail "$desc"
    echo "       want: [$want]"
    echo "       got:  [$got]"
    ;;
  esac
}

# A number at most `want`.
expect_le() {
  local got="$1" want="$2" desc="$3"
  if [ "$got" -le "$want" ] 2>/dev/null; then
    echo "  ok   $desc"
  else
    fail "$desc (got: $got)"
  fi
}

# A symlink counts as present whether its target exists or not.
expect_file() {
  if [ -e "$1" ] || [ -L "$1" ]; then echo "  ok   $2"; else fail "$2 (missing: $1)"; fi
}

expect_no_file() {
  if [ -e "$1" ] || [ -L "$1" ]; then fail "$2 (present: $1)"; else echo "  ok   $2"; fi
}

# A fixed string inside a file. These read the file itself, never a pipe, so
# `grep -q` cannot lose a match to SIGPIPE under pipefail.
file_has() {
  if grep -qF -- "$1" "$2" 2>/dev/null; then echo "  ok   $3"; else fail "$3 ($2 does not contain: $1)"; fi
}

file_lacks() {
  if grep -qF -- "$1" "$2" 2>/dev/null; then fail "$3 ($2 contains: $1)"; else echo "  ok   $3"; fi
}

# A fixed string inside the log of the last run.
log_has() {
  file_has "$1" "$CASE_LOG" "$2"
}

log_lacks() {
  file_lacks "$1" "$CASE_LOG" "$2"
}

# The path a log line names after its marker phrase.
path_in_log() {
  sed -n "s/^.*$1//p" "$CASE_LOG" | tail -n 1
}

allocated_kib() {
  echo $(($(stat -c %b -- "$1") * 512 / 1024))
}

CASE_DIR="" CASE_SRC="" CASE_DEST="" CASE_LOG="" CASE_RC=0

new_case() {
  CASE_DIR="$WORK/$1"
  CASE_SRC="$CASE_DIR/src"
  CASE_DEST="$CASE_DIR/dest"
  CASE_LOG=""
  CASE_RC=0
  RUN_N=0
  mkdir -p "$CASE_SRC" "$CASE_DEST"
}

# One run over the fixture tree. The arguments are VAR=value assignments and
# come last, so a case can override anything set here.
run_copy() {
  # A new log per run: the script appends to a log that already exists, and
  # an assertion about "the last run" must not read an earlier one's lines.
  RUN_N=$((RUN_N + 1))
  CASE_LOG="$CASE_DIR/run-$RUN_N.log"
  CASE_RC=0
  env EXTRA1_SRC="$CASE_SRC" EXTRA1_DEST="$CASE_DEST" EXTRA1_LOG="$CASE_LOG" EXTRA1_FIXTURE=1 "$@" \
    bash "$COPY_SCRIPT" >"$CASE_DIR/stdout" 2>&1 || CASE_RC=$?
}

# One run the way a real run starts: no fixture flag, so the preflight is the
# production one.
run_unmounted() {
  RUN_N=$((RUN_N + 1))
  CASE_LOG="$CASE_DIR/run-$RUN_N.log"
  CASE_RC=0
  env EXTRA1_SRC="$1" EXTRA1_DEST="$CASE_DEST" EXTRA1_LOG="$CASE_LOG" \
    bash "$COPY_SCRIPT" >"$CASE_DIR/stdout" 2>&1 || CASE_RC=$?
}

# The base tree: the awkward names of a real disk (spaces, `+`, non-ASCII), a
# symlink, a dangling one, an empty file, and a directory without the execute
# bit for group and other. Nine entries.
make_base_tree() {
  mkdir -p "$CASE_SRC/root/AI" "$CASE_SRC/private-dir"
  printf 'model weights, not zeros\n' >"$CASE_SRC/root/AI/weights.bin"
  printf 'plus and spaces\n' >"$CASE_SRC/root/a file with + plus.bin"
  printf 'umlaut\n' >"$CASE_SRC/root/Grüße.txt"
  : >"$CASE_SRC/root/empty file"
  ln -s "a file with + plus.bin" "$CASE_SRC/root/link to plus"
  ln -s "no such target" "$CASE_SRC/root/dangling link"
  # macOS hands such a directory out as drw-r--r--. An unprivileged fixture
  # (this is one; the build sandbox is another) cannot enter a directory
  # without its owner's execute bit, so the fixture keeps that one bit, and
  # the assertion is about the bits the copy sets for everyone else.
  chmod 700 "$CASE_SRC/private-dir"
}

# A sparse file the way a Docker Desktop image is one: a few real bytes at the
# start, holes for the rest. Without the bytes it would be an all-zero file,
# and the zero verdict would rightly report it.
make_sparse_image() {
  truncate -s "$SPARSE_BYTES" "$1"
  printf 'Docker Desktop raw image, mostly holes\n' | dd of="$1" bs=4096 conv=notrunc status=none
}

# One entry under every default exclude, plus two look-alikes whose names
# must not match (the end anchor is what keeps them in the copy). Twenty-one
# entries, seventeen of them excluded by the default set.
make_exclude_tree() {
  mkdir -p "$CASE_SRC/root/docker/nested" "$CASE_SRC/root/docker-extra" "$CASE_SRC/root/go-cache/a" \
    "$CASE_SRC/root/go-cache-old"
  make_sparse_image "$CASE_SRC/root/docker/Docker.raw"
  printf 'nested\n' >"$CASE_SRC/root/docker/nested/x.bin"
  printf 'kept\n' >"$CASE_SRC/root/docker-extra/keep.txt"
  printf 'cache\n' >"$CASE_SRC/root/go-cache/a/b"
  printf 'kept\n' >"$CASE_SRC/root/go-cache-old/keep.txt"
  for dir in "${MACOS_DIRS[@]}"; do
    mkdir -p "$CASE_SRC/$dir"
    printf 'bookkeeping\n' >"$CASE_SRC/$dir/entry"
  done
}

case_names() {
  echo "case: names, links and modes survive the copy"
  new_case names
  make_base_tree
  run_copy
  expect_eq "$CASE_RC" 0 "exit code 0 (every verdict clean)"
  expect_file "$CASE_DEST/root/a file with + plus.bin" "a name with spaces and + is copied"
  expect_file "$CASE_DEST/root/Grüße.txt" "a non-ASCII name is copied"
  expect_file "$CASE_DEST/root/empty file" "an empty file is copied"
  expect_eq "$(readlink "$CASE_DEST/root/link to plus")" "a file with + plus.bin" "a symlink stays a symlink to the same target"
  expect_eq "$(readlink "$CASE_DEST/root/dangling link")" "no such target" "a dangling symlink is copied as the dangling link it is"
  expect_eq "$(stat -c %a -- "$CASE_DEST/private-dir")" 755 "a directory macOS made untraversable is traversable on the pool"
  expect_match "$(stat -c %A -- "$CASE_DEST/root/AI/weights.bin")" "?rw*" "a file is readable and writable for its owner"
  expect_eq "$(cat "$CASE_DEST/root/AI/weights.bin")" 'model weights, not zeros' "the content is byte-identical"
  log_has "✓ rsync exited 0: it copied every entry it listed" "rsync's own exit code is in the log"
  log_has "✓ every source entry exists on the pool with the same size" "the entry-list verdict is clean"
  log_has "entries: source 9 (excluded entries not counted), destination 9" "every entry of the tree is counted on both sides"
  log_has "✓ no all-zero files" "the zero verdict is clean"
  log_has "checksum pass skipped (EXTRA1_VERIFY=1 enables it)" "the checksum pass is off unless asked for"
  log_has "names with a character outside the Basic Multilingual Plane: none" "a tree without such names is counted as none"
  log_has "✓ the directory walks read every entry of both trees" "no walk complained, and the log says so"
  log_has "script: $(readlink -f -- "$COPY_SCRIPT")" "the log names the script that ran"
  # The progress stream is a carriage-return stream: inside the log it glued
  # itself to every message that followed (2026-12-10).
  log_lacks "xfr#" "the progress stream stays out of the log"
  log_has "Number of files:" "and rsync's statistics are in it"
  progress_files=("$CASE_DIR"/progress-*.txt)
  expect_eq "${#progress_files[@]}" 1 "one progress file per run"
  file_has "xfr#" "${progress_files[0]}" "the progress stream is kept in that file"
  message_files=("$CASE_DIR"/rsync-messages-*.txt)
  expect_eq "${#message_files[@]}" 1 "one message file per run"
  expect_eq "$(wc -c <"${message_files[0]}")" 0 "empty on a clean copy"
}

case_zero_report() {
  echo "case: an all-zero file is reported, and only an all-zero file"
  new_case zeros
  make_base_tree
  head -c "$MiB" /dev/zero >"$CASE_SRC/root/zeros-1MiB.bin"
  head -c 100 /dev/zero >"$CASE_SRC/root/zeros-100B.bin"
  run_copy
  expect_file "$CASE_DEST/root/zeros-1MiB.bin" "the copy completed before the verdict was read"
  log_has "✓ every source entry exists on the pool with the same size" "a zero file has the right size, so the entry list is clean"
  log_has "✗ 2 all-zero file(s)" "the zero verdict counts both files"
  log_has "    $CASE_DEST/root/zeros-1MiB.bin" "the 1 MiB zero file is listed with its path on the pool"
  log_has "    $CASE_DEST/root/zeros-100B.bin" "the 100-byte zero file is listed (the report is not only for big files)"
  log_lacks "    $CASE_DEST/root/AI/weights.bin" "a file with content is not listed"
  log_lacks "    $CASE_DEST/root/empty file" "an empty file is not a failed read"
  zero_list="$(path_in_log 'every hit is in ' | sed 's/:$//')"
  expect_eq "$(wc -l <"$zero_list" 2>/dev/null)" 2 "the same two paths are in a file of their own, for the check on the Mac"
  expect_eq "$CASE_RC" 2 "exit code 2 (the copy is on the pool, a verdict needs a human)"
}

case_probe_window() {
  echo "case: zeros up to the probe window do not make a file all-zero"
  new_case probe_window
  make_base_tree
  {
    head -c "$PROBE_BYTES" /dev/zero
    printf 'x'
  } >"$CASE_SRC/root/zeros-then-one-byte.bin"
  {
    head -c 4096 /dev/zero
    printf 'y'
    head -c 4096 /dev/zero
  } >"$CASE_SRC/root/zero-padded.bin"
  run_copy
  log_has "✓ no all-zero files" "one non-zero byte after 64 MiB keeps a file out of the report"
  log_lacks "zero-padded.bin" "a zero-padded file is not in the report either"
  expect_eq "$CASE_RC" 0 "exit code 0"
}

case_sparse() {
  echo "case: a sparse file stays sparse"
  new_case sparse
  make_base_tree
  make_sparse_image "$CASE_SRC/root/Docker.raw"
  run_copy
  expect_eq "$CASE_RC" 0 "exit code 0"
  expect_eq "$(stat -c %s -- "$CASE_DEST/root/Docker.raw")" "$SPARSE_BYTES" "the logical size is the full file"
  if [ "$SPARSE_TESTABLE" = 1 ]; then
    expect_le "$(allocated_kib "$CASE_DEST/root/Docker.raw")" 64 "the pool holds at most 64 KiB for it, not 256 MiB"
  else
    echo "  SKIP allocated size: this filesystem stores a dense run of zeros as nothing, so the check cannot tell"
  fi
  log_has "✓ every source entry exists on the pool with the same size" "the entry-list verdict is clean"
}

case_default_excludes() {
  echo "case: the default excludes stay out, and only they"
  new_case default_excludes
  make_base_tree
  make_exclude_tree
  run_copy
  expect_eq "$CASE_RC" 0 "exit code 0"
  expect_no_file "$CASE_DEST/root/docker" "the Docker image directory is not copied"
  expect_no_file "$CASE_DEST/root/go-cache" "the Go cache is not copied"
  for dir in "${MACOS_DIRS[@]}"; do
    expect_no_file "$CASE_DEST/$dir" "$dir is not copied"
  done
  expect_file "$CASE_DEST/root/docker-extra/keep.txt" "a directory whose name only STARTS with an excluded one is copied"
  expect_file "$CASE_DEST/root/go-cache-old/keep.txt" "and so is the Go cache's look-alike"
  log_has "excludes (7): /root/docker /root/go-cache .Spotlight-V100 .fseventsd .Trashes .TemporaryItems .DocumentRevisions-V100" "the excluded set is logged"
  log_has "entries: source 13 (excluded entries not counted), destination 13" "the children of an excluded directory are not counted on the source side"
  log_has "✓ every source entry exists on the pool with the same size" "the entry list agrees with the excludes"
}

case_empty_excludes() {
  echo "case: an empty EXTRA1_EXCLUDES copies everything"
  new_case empty_excludes
  make_base_tree
  make_exclude_tree
  run_copy EXTRA1_EXCLUDES=
  expect_eq "$CASE_RC" 0 "exit code 0"
  log_has "excludes: none (every file is copied)" "the log says that nothing was excluded"
  expect_file "$CASE_DEST/root/docker/Docker.raw" "the Docker image is copied"
  expect_file "$CASE_DEST/root/docker/nested/x.bin" "with its neighbour"
  expect_file "$CASE_DEST/root/go-cache/a/b" "the Go cache is copied"
  expect_file "$CASE_DEST/.DocumentRevisions-V100/entry" "and so is a macOS bookkeeping directory"
  expect_eq "$(stat -c %s -- "$CASE_DEST/root/docker/Docker.raw")" "$SPARSE_BYTES" "the logical size of the image is kept"
  log_has "entries: source 30 (excluded entries not counted), destination 30" "every entry is counted on both sides"
  log_has "✓ every source entry exists on the pool with the same size" "the entry-list verdict is clean"
}

case_custom_excludes() {
  echo "case: EXTRA1_EXCLUDES replaces the default set instead of adding to it"
  new_case custom_excludes
  make_base_tree
  make_exclude_tree
  run_copy EXTRA1_EXCLUDES="root/docker private-dir"
  expect_eq "$CASE_RC" 0 "exit code 0"
  expect_no_file "$CASE_DEST/root/docker" "the named directory is not copied"
  expect_no_file "$CASE_DEST/private-dir" "the second named one is not copied"
  expect_file "$CASE_DEST/root/go-cache/a/b" "the default set no longer applies"
  expect_file "$CASE_DEST/root/docker-extra/keep.txt" "the look-alike is still copied"
  log_has "excludes (2): root/docker private-dir" "the replacement set is logged"
  log_has "✓ every source entry exists on the pool with the same size" "the entry list is compared against the replacement set"
}

case_refuses() {
  echo "case: without the fixture flag the production preflight refuses what is not the apfs-fuse mount"
  new_case refuses
  make_base_tree
  run_unmounted "$CASE_SRC"
  expect_eq "$CASE_RC" 1 "exit code 1 (stopped before the copy)"
  log_has "is not a mountpoint (mount the volume first)" "a plain directory is refused as the source"
  expect_no_file "$CASE_DEST/root" "nothing was copied"
  run_unmounted /proc
  expect_eq "$CASE_RC" 1 "exit code 1"
  log_has "is a proc mount, not the apfs-fuse one; refusing" "a mounted filesystem that is not FUSE is refused as well"
}

case_checksum() {
  echo "case: the checksum pass is the only step that sees a change without a size change"
  new_case checksum
  make_base_tree
  run_copy EXTRA1_VERIFY=1
  expect_eq "$CASE_RC" 0 "a clean copy with the checksum pass exits 0"
  log_has "✓ checksum pass: every file identical on both sides" "the checksum verdict is clean"
  verify_file="$(path_in_log 'are listed in ')"
  expect_eq "$(wc -c <"$verify_file" 2>/dev/null)" 0 "its difference list is empty"
  # The tamper keeps the size: one byte, written in place. And the time: a
  # changed mtime would give the pass a second way to notice, and this leg is
  # about the one that needs no time -- the content.
  printf 'X' | dd of="$CASE_DEST/root/AI/weights.bin" bs=1 seek=0 conv=notrunc status=none
  touch -r "$CASE_SRC/root/AI/weights.bin" "$CASE_DEST/root/AI/weights.bin"
  run_copy EXTRA1_VERIFY_ONLY=1 EXTRA1_VERIFY=1
  log_has "no copy (EXTRA1_VERIFY_ONLY=1)" "a verify-only run does not copy"
  log_has "✓ every source entry exists on the pool with the same size" "the entry list cannot see the change"
  expect_eq "$(head -c 1 -- "$CASE_DEST/root/AI/weights.bin")" X "the pool was left exactly as it was"
  log_has "✗ checksum pass found differences" "the checksum pass can"
  tampered_file="$(path_in_log 'are listed in ')"
  if grep -qF "weights.bin" "$tampered_file" 2>/dev/null; then
    echo "  ok   the difference list names the file"
  else
    fail "the difference list names the file (list: $tampered_file)"
  fi
  expect_eq "$CASE_RC" 2 "exit code 2"
}

case_verify_cutoff() {
  echo "case: a checksum pass that breaks off proves nothing"
  new_case verify_cutoff
  if [ "$(id -u)" -eq 0 ]; then
    echo "  SKIP root reads a directory without permission bits, so this leg needs an unprivileged user"
    return
  fi
  make_base_tree
  run_copy
  expect_eq "$CASE_RC" 0 "the first copy is clean"
  # A directory the reader cannot enter: the checksum pass lists less than the
  # tree holds and exits non-zero. Whether its difference list is empty or
  # not, "identical" must not be the verdict.
  chmod 000 "$CASE_SRC/root/AI"
  run_copy EXTRA1_VERIFY_ONLY=1 EXTRA1_VERIFY=1
  chmod 755 "$CASE_SRC/root/AI"
  log_has "✗ checksum pass is not complete: rsync exited " "the verdict says the pass did not cover everything"
  log_lacks "✓ checksum pass: every file identical on both sides" "an unfinished pass is never called identical"
  expect_eq "$CASE_RC" 2 "exit code 2"
}

case_lists() {
  echo "case: a missing, a truncated, a stale and a retargeted entry each fail the entry list"
  new_case lists
  make_base_tree
  run_copy
  expect_eq "$CASE_RC" 0 "the first copy is clean"
  rm "$CASE_DEST/root/empty file"
  : >"$CASE_DEST/root/Grüße.txt"
  printf 'stale\n' >"$CASE_DEST/stale-leftover.txt"
  # A symlink points somewhere else than at the source: same name, and a
  # size that is only the target's length. The target is what is compared.
  ln -sfn "somewhere else" "$CASE_DEST/root/link to plus"
  run_copy EXTRA1_VERIFY_ONLY=1
  log_has "✗ file lists differ: 6 rows" "the entry-list verdict fails and counts the rows"
  # The comparison's own output: one row per differing entry, `<` the
  # source, `>` the pool. Nothing else in the log starts a line that way.
  want_rows="$(printf '%s\n' '< root/Grüße.txt	7' '< root/empty file	0' '< root/link to plus	L	a file with + plus.bin' '> root/Grüße.txt	0' '> root/link to plus	L	somewhere else' '> stale-leftover.txt	6' | LC_ALL=C sort)"
  expect_eq "$(sed -n '/^[<>] /p' "$CASE_LOG" | LC_ALL=C sort)" "$want_rows" \
    "the missing, the truncated, the stale and the retargeted entry are each named in the log, and nothing else is"
  diff_file="$(path_in_log 'every row is in ')"
  expect_eq "$(sed -n '/^[<>] /p' "$diff_file" | LC_ALL=C sort)" "$want_rows" "and the same rows are in a file of their own"
  expect_eq "$CASE_RC" 2 "exit code 2"
  # A real rerun repairs what is missing or truncated, and never deletes.
  run_copy
  expect_file "$CASE_DEST/root/empty file" "the rerun brought the missing file back"
  expect_eq "$(cat "$CASE_DEST/root/Grüße.txt")" umlaut "the rerun repaired the truncated file"
  expect_eq "$(readlink "$CASE_DEST/root/link to plus")" "a file with + plus.bin" "and the symlink's target"
  expect_file "$CASE_DEST/stale-leftover.txt" "the rerun did not delete the stale file"
  expect_eq "$(sed -n '/^[<>] /p' "$CASE_LOG")" '> stale-leftover.txt	6' "after the rerun the stale file is the only difference left"
  expect_eq "$CASE_RC" 2 "so the run still asks for a human"
  rm "$CASE_DEST/stale-leftover.txt"
  run_copy EXTRA1_VERIFY_ONLY=1
  log_has "✓ every source entry exists on the pool with the same size" "with the stale file gone by hand the entry list is clean"
  expect_eq "$CASE_RC" 0 "and the archive verifies clean"
}

case_partial() {
  echo "case: a file rsync cannot read fails the run, but only after every verdict was read"
  new_case partial
  if [ "$(id -u)" -eq 0 ]; then
    echo "  SKIP root reads a file without permission bits, so this leg needs an unprivileged user"
    return
  fi
  make_base_tree
  mkdir -p "$CASE_SRC/root"
  printf 'unreadable\n' >"$CASE_SRC/root/locked.bin"
  chmod 000 "$CASE_SRC/root/locked.bin"
  run_copy EXTRA1_VERIFY=1
  expect_eq "$CASE_RC" 2 "exit code 2 (not 1: the copy is on the pool, and a human has to look)"
  expect_no_file "$CASE_DEST/root/locked.bin" "the unreadable file is not on the pool"
  expect_file "$CASE_DEST/root/AI/weights.bin" "every other file was copied"
  log_has "✗ rsync exited 23" "rsync's exit code is a failed verdict, not the end of the run"
  log_has "rsync messages: 0 vanished, 0 permission bits refused on a symlink, 1 other" "its messages are counted by class"
  log_has "send_files failed to open" "and the one that matters is shown"
  log_has "< root/locked.bin" "the entry-list verdict names the entry that is not on the pool"
  log_has "scanning the destination for all-zero files" "the zero scan ran after the failed copy"
  log_has "checksum differences, if any, are listed in" "and so did the checksum pass"
  log_has "done. destination: ${CASE_DEST}" "the run reached its end"
}

case_walk_errors() {
  echo "case: an entry a directory walk cannot read is a verdict of its own"
  new_case walk_errors
  if [ "$(id -u)" -eq 0 ]; then
    echo "  SKIP root reads a directory without permission bits, so this leg needs an unprivileged user"
    return
  fi
  make_base_tree
  mkdir -p "$CASE_SRC/locked-dir"
  printf 'inside\n' >"$CASE_SRC/locked-dir/f"
  chmod 000 "$CASE_SRC/locked-dir"
  run_copy
  chmod 755 "$CASE_SRC/locked-dir"
  # The directory itself is in both lists (rsync created it on the pool), the
  # file inside it in neither: no walk could read it. That is the blind
  # spot, and the comparison is clean over it.
  log_has "✓ every source entry exists on the pool with the same size" "the comparison cannot see what no walk could read"
  log_has "✗ entries the directory walks could not read: 1" "the walks' messages are counted once per entry, not once per walk"
  log_has "find: '$CASE_SRC/locked-dir': Permission denied" "and the message names the entry and the reason"
  expect_no_file "$CASE_DEST/locked-dir/f" "the file inside was not copied"
  expect_eq "$CASE_RC" 2 "exit code 2 (a human has to look)"
}

case_nonbmp() {
  echo "case: names with a character outside the Basic Multilingual Plane are counted before the copy"
  new_case nonbmp
  make_base_tree
  printf 'euro\n' >"$CASE_SRC/root/€uro.txt"
  printf 'cjk\n' >"$CASE_SRC/root/日本語.txt"
  printf 'emoji\n' >"$CASE_SRC/💯.bin"
  mkdir -p "$CASE_SRC/root/🫂 dir"
  printf 'x\n' >"$CASE_SRC/root/🫂 dir/f"
  run_copy
  expect_eq "$CASE_RC" 0 "such names are counted, not refused: exit code 0"
  # Three-byte characters (ü, ß, €, 日本語) are inside the BMP and do not count.
  log_has "names with a character outside the Basic Multilingual Plane: 3" "a file, a directory, and the file below it carry one"
  nonbmp_list="$(path_in_log '(listed in ' | sed 's/)$//')"
  expect_eq "$(tr '\0' '\n' <"$nonbmp_list" 2>/dev/null | grep -c .)" 3 "the list holds exactly three names"
  expect_eq "$(tr '\0' '\n' <"$nonbmp_list" 2>/dev/null | grep -c '💯.bin')" 1 "and the emoji-named file is one of them"
  expect_eq "$(tr -cd '\0' <"$nonbmp_list" | wc -c)" 3 "the list is NUL-separated: one separator per name, whatever a name holds"
  expect_eq "${nonbmp_list##*.}" nul "and its name says so (.nul): a text reader shows such a file as one line"
  log_has "✓ every source entry exists on the pool with the same size" "and they are copied like any other name"
  expect_file "$CASE_DEST/root/🫂 dir/f" "the file below the emoji-named directory arrived"
}

case_messages() {
  echo "case: rsync's messages are counted by class"
  new_case messages
  cat >"$CASE_DIR/messages.txt" <<'EOF'

file has vanished: "/home/lars/mnt/extra1/root/backups/Golden cage 🪙⛓ note"
rsync: [generator] failed to set permissions on "/mnt/pool/archive/root/AI/.venv/bin/python": Operation not supported (95)
rsync: [generator] failed to set permissions on "/mnt/pool/archive/root/backups/x\#360\#235.go": Operation not supported (95)
rsync: [sender] send_files failed to open "/home/lars/mnt/extra1/root/locked": Permission denied (13)
rsync error: some files/attrs were not transferred (see previous errors) (code 23) at main.c(1416) [sender=3.5.2]
EOF
  # A fixture can neither make a file vanish between listing and reading nor
  # give a symlink a mode of its own, so the classes are checked on the lines
  # the 2026-12-10 copy wrote (its blank first line included). The script is
  # sourced for its function: its last lines run a copy only when it is
  # executed, not when it is sourced.
  # shellcheck disable=SC1090,SC2154
  counts="$(
    set -e
    source "$COPY_SCRIPT"
    rsync_message_counts "$CASE_DIR/messages.txt"
    echo "vanished=$vanished_n symlink_modes=$symlink_mode_n other=$other_n"
  )"
  expect_eq "$counts" "vanished=1 symlink_modes=2 other=1" "each line lands in its class, the blank one in none, and the summary line in none"
}

# The name of a case maps to its function here, so a typo in the list below
# is an error instead of a case that silently never runs.
run_case() {
  case "$1" in
  names) case_names ;;
  zero_report) case_zero_report ;;
  probe_window) case_probe_window ;;
  sparse) case_sparse ;;
  default_excludes) case_default_excludes ;;
  empty_excludes) case_empty_excludes ;;
  custom_excludes) case_custom_excludes ;;
  refuses) case_refuses ;;
  checksum) case_checksum ;;
  verify_cutoff) case_verify_cutoff ;;
  lists) case_lists ;;
  partial) case_partial ;;
  walk_errors) case_walk_errors ;;
  nonbmp) case_nonbmp ;;
  messages) case_messages ;;
  *)
    echo "unknown case: $1 (see run_case in $0)" >&2
    exit 2
    ;;
  esac
}

ALL_CASES=(
  names
  zero_report
  probe_window
  sparse
  default_excludes
  empty_excludes
  custom_excludes
  refuses
  checksum
  verify_cutoff
  lists
  partial
  walk_errors
  nonbmp
  messages
)

# Does this filesystem make a dense run of zeros cheap (tmpfs, compressed
# btrfs)? Then "allocated little" says nothing about sparseness, and the leg
# built on it cannot tell a sparse copy from a dense one.
SPARSE_TESTABLE=1
mkdir -p "$WORK/probe-allocation"
head -c "$MiB" /dev/zero >"$WORK/probe-allocation/zeros.bin"
if [ "$(allocated_kib "$WORK/probe-allocation/zeros.bin")" -le 64 ]; then
  SPARSE_TESTABLE=0
  echo "note: the scratch filesystem stores zeros without allocating space; the sparse legs are skipped"
fi

# Removes one guard from a copy of the script and runs the case built for it
# through this file in single-case mode. `sed` expression, case, guard.
mutate() {
  local expr="$1" case_name="$2" guard="$3" mutant="$WORK/mutant-$2.sh" rc=0
  sed "$expr" "$COPY_SCRIPT" >"$mutant"
  if cmp -s "$COPY_SCRIPT" "$mutant"; then
    fail "the mutation for '$guard' changed nothing (its sed expression no longer matches the script)"
    return
  fi
  EXTRA1_COPY_SCRIPT="$mutant" bash "$0" "$case_name" >"$WORK/mutant-$case_name.out" 2>&1 || rc=$?
  if [ "$rc" -ne 0 ]; then
    echo "  ok   without $guard the '$case_name' case fails, as it must"
  else
    fail "without $guard the '$case_name' case still PASSES"
    sed 's/^/       /' "$WORK/mutant-$case_name.out"
  fi
}

# The mutation legs and the control, for a suite whose cases are all green.
run_mutations() {
  echo "mutations: each removes one guard from a copy of the script"
  if [ "$SPARSE_TESTABLE" = 1 ]; then
    # shellcheck disable=SC2016
    mutate 's|-a --sparse |-a |' sparse "--sparse (a sparse file copied dense)"
  else
    echo "  SKIP the --sparse mutation: sparseness cannot be measured on this filesystem"
  fi
  # The expressions are sed programs: their `$` and `\` are sed's.
  # shellcheck disable=SC2016
  mutate 's|--no-group --checksum --dry-run|--no-group --dry-run|' checksum "--checksum in the verify pass (a tampered file called identical)"
  # shellcheck disable=SC2016
  mutate 's#(/|\[\[:space:\]\]|\$)#(/|$)#' default_excludes "the end anchor of an exclude (an excluded directory leaks into the list)"
  # shellcheck disable=SC2016
  mutate 's#\[ "$whole" -eq 0 \]#[ 0 -eq 0 ]#' probe_window "the whole-file read behind the zero probe"
  # shellcheck disable=SC2016
  mutate 's#exit "\$((verdict_failed \* 2))"#exit 0#' zero_report "the exit code of a failed verdict"
  mutate 's|^    23 \| 24)$|    no-such-status)|' partial "going on to the verdicts after rsync's 23 (a copy with one unreadable file stopped before them)"
  # shellcheck disable=SC2016
  mutate 's/\[\\x80-\\xBF\]/[\\x00-\\x7F]/' nonbmp "the four-byte character pattern of the name count"
  # shellcheck disable=SC2016
  mutate 's/nonbmp-\${RUN_ID}\.nul/nonbmp-${RUN_ID}.txt/' nonbmp "the .nul name of the NUL-separated name list (a .txt that no text reader shows as lines)"
  mutate "s/^VANISHED_RE=.*/VANISHED_RE='^file has NOT vanished: '/" messages "the shape of the vanished message (a skipped file counted as another complaint)"
  mutate 's/\\tL\\t%l/\\tL/g' lists "the target in a symlink's row (a symlink that points somewhere else called equal)"
  # Control: a change that is only a comment must leave the suite green.
  control="$WORK/control.sh"
  sed 's|^# Why each step exists:|# Why each step exists (control):|' "$COPY_SCRIPT" >"$control"
  control_rc=0
  EXTRA1_COPY_SCRIPT="$control" bash "$0" names >"$WORK/control.out" 2>&1 || control_rc=$?
  if [ "$control_rc" -eq 0 ] && ! cmp -s "$COPY_SCRIPT" "$control"; then
    echo "  ok   a comment-only change leaves the suite green (control)"
  else
    fail "the comment-only control did not pass cleanly"
    sed 's/^/       /' "$WORK/control.out"
  fi
}

if [ "$#" -gt 0 ]; then
  for name in "$@"; do
    run_case "$name"
  done
else
  for name in "${ALL_CASES[@]}"; do
    run_case "$name"
  done
  if [ "$TEST_FAILURES" -ne 0 ]; then
    # A mutation leg proves that its case FAILS. While a case is already red
    # (a broken fixture, a missing tool) every mutation fails for the wrong
    # reason and the leg would vouch for a guard it never tested: the first
    # sandbox run had no bash on its PATH and still reported eight effective
    # mutations.
    fail "the mutation legs are not run: they prove nothing while a case is red"
  else
    run_mutations
  fi
fi

if [ "$TEST_FAILURES" -eq 0 ]; then
  echo "extra1-copy selftest OK"
  exit 0
fi
echo "extra1-copy selftest FAILED: $TEST_FAILURES assertion(s)"
exit 1
