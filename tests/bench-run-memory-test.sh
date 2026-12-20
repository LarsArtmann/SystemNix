#!/usr/bin/env bash
# bench/bench-run on the memory floor of 7zip-max (tests/test-bench-run-memory.nix):
# on a board with less memory free than its all-thread benchmark holds, the
# test is skipped, with its reason in skipped.txt and no manifest row, while
# the one-thread test runs there; where that much is free, it runs. The runner
# is the real one; the board and the tool are scripted.
#
# Every line starts with ok or FAIL. The exit code is 0 only when nothing
# failed.
set -uo pipefail

# Bytes, not characters, as in the runner: the build sandbox has no UTF-8 locale.
export LC_ALL=C

# The runner sits beside this test in the tree; the build sandbox names its copy.
runner="${runner:-$(dirname "${BASH_SOURCE[0]}")/../bench/bench-run}"
[ -f "$runner" ] || {
  echo "FAIL  the runner was not found at $runner (set runner)"
  exit 1
}
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

failures=0
passes=0
check() {
  local name="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    echo "ok    $name"
    passes=$((passes + 1))
  else
    echo "FAIL  $name"
    failures=$((failures + 1))
  fi
}

export BENCH_NO_NIX=1
nproc() { echo "$FAKE_NPROC"; }
awk() {
  if [[ $1 == *MemAvailable* && $2 == /proc/meminfo ]]; then echo "$FAKE_FREE_MIB"; else command awk "$@"; fi
}
export -f nproc awk
mkdir -p "$tmp/bin"
printf '#!%s\necho "fake 7zz $*"\n' "$(command -v bash)" >"$tmp/bin/7zz"
chmod +x "$tmp/bin/7zz"
export PATH="$tmp/bin:$PATH"

suite() {
  out="$(mktemp -d "$tmp/run.XXXXXX")"
  rmdir "$out"
  FAKE_FREE_MIB=$1 FAKE_NPROC=$2 bash "$runner" -o "$out" -w 0 -t 1 7zip-1 7zip-max >"$out.log" 2>&1
  rc=$?
}
skipped_row() { grep -qxF "$(printf '7zip-max\t%s' "$1")" "$out/skipped.txt"; }
ran() { grep -q "^$1$(printf '\t')" "$out/manifest.tsv"; }
not_ran() { ! ran "$1"; }

echo "--- rpi3-dns at the start of its run of 2026-12-19: 250 MiB free, four threads"
suite 250 4
check "the runner exits 0" [ "$rc" -eq 0 ]
check "7zip-max is skipped with its reason" skipped_row "needs about 912 MiB free, 250 MiB available"
check "nothing else is skipped" [ "$(wc -l <"$out/skipped.txt")" -eq 1 ]
check "the skipped test has no manifest row" not_ran 7zip-max
check "the skipped test wrote no raw file" [ ! -e "$out/raw/002-7zip-max.txt" ]
check "7zip-1 runs on the same board" ran 7zip-1
check "7zip-1 ran with one thread" grep -q "fake 7zz b -mmt=1" "$out/raw/001-7zip-1.txt"
check "the log names the skip" grep -q "bench-run: skip 7zip-max (needs about 912 MiB free, 250 MiB available)" "$out.log"

echo "--- one MiB below the floor is still a skip, the floor itself runs"
suite 911 4
check "911 MiB free: 7zip-max is skipped" skipped_row "needs about 912 MiB free, 911 MiB available"
suite 912 4
check "912 MiB free: nothing is skipped" [ ! -s "$out/skipped.txt" ]
check "912 MiB free: 7zip-max has a manifest row" ran 7zip-max
check "7zip-max ran with every thread of the board" grep -q "fake 7zz b -mmt=4" "$out/raw/002-7zip-max.txt"

echo "--- a board with one thread owes two threads' worth"
suite 455 1
check "one thread, 455 MiB free: 7zip-max is skipped" skipped_row "needs about 456 MiB free, 455 MiB available"
suite 456 1
check "one thread, 456 MiB free: nothing is skipped" [ ! -s "$out/skipped.txt" ]
check "one thread: 7zip-max ran with that thread" grep -q "fake 7zz b -mmt=1" "$out/raw/002-7zip-max.txt"

echo "--- with a dictionary given (BENCH_7ZIP_DICT), the floor follows it: four threads"
skipped_any() { grep -qxF "$(printf '%s\t%s' "$1" "$2")" "$out/skipped.txt"; }
BENCH_7ZIP_DICT=22 suite 250 4
check "4 MiB dictionary, 250 MiB free: nothing is skipped" [ ! -s "$out/skipped.txt" ]
check "7zip-1 ran with the dictionary" grep -q "fake 7zz b -md=22 -mmt=1" "$out/raw/001-7zip-1.txt"
check "7zip-max ran with the dictionary and every thread" grep -q "fake 7zz b -md=22 -mmt=4" "$out/raw/002-7zip-max.txt"
BENCH_7ZIP_DICT=22 suite 59 4
check "59 MiB free: 7zip-1 is skipped at 60 MiB" skipped_any 7zip-1 "needs about 60 MiB free, 59 MiB available"
check "59 MiB free: 7zip-max is skipped at 144 MiB" skipped_any 7zip-max "needs about 144 MiB free, 59 MiB available"
check "59 MiB free: no 7-Zip test has a manifest row" [ "$(wc -l <"$out/manifest.tsv")" -eq 1 ]
BENCH_7ZIP_DICT=22 suite 143 4
check "143 MiB free: 7zip-1 has a manifest row" ran 7zip-1
check "143 MiB free: 7zip-max is skipped at 144 MiB" skipped_any 7zip-max "needs about 144 MiB free, 143 MiB available"
BENCH_7ZIP_DICT=22 suite 144 4
check "144 MiB free: nothing is skipped" [ ! -s "$out/skipped.txt" ]
BENCH_7ZIP_ITER=3 BENCH_7ZIP_DICT=22 suite 250 4
check "iterations and the dictionary go together" grep -q "fake 7zz b 3 -md=22 -mmt=1" "$out/raw/001-7zip-1.txt"

echo "--- a dictionary that is not a whole number from 12 to 30"
for value in abc 33; do
  rc=0
  BENCH_7ZIP_DICT=$value bash "$runner" -l >"$out.log" 2>&1 || rc=$?
  check "BENCH_7ZIP_DICT=$value is refused with exit 2" [ "$rc" -eq 2 ]
  check "BENCH_7ZIP_DICT=$value: the refusal names the knob" grep -q "bench-run: BENCH_7ZIP_DICT must be a whole number from 12 to 30, .* got '$value'" "$out.log"
done

echo "--- $passes passed, $failures failed"
[ "$failures" -eq 0 ]
