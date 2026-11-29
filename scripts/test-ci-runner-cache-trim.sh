#!/usr/bin/env bash
# Fixture for scripts/ci-runner-cache-trim.sh, executed via
# checks.ci-runner-cache-trim-selftest so the timer is never the script's
# first run. Needs coreutils, findutils, gawk and util-linux on PATH.
# CI_CACHE_TRIM_SCRIPT overrides the script under test: the rendered-fixture
# check points it at the store writeShellApplication output the unit execs.
#
# Fixture sizes are exact: every file is a multiple of 4 KiB of random data
# (incompressible, so st_blocks equals the size on tmpfs, ext4 and btrfs).
set -uo pipefail

FAILURES=0
pass() { echo "PASS: $1"; }
fail() {
  echo "FAIL: $1"
  FAILURES=$((FAILURES + 1))
}

SCRIPT=${CI_CACHE_TRIM_SCRIPT:-$(dirname "$0")/ci-runner-cache-trim.sh}
K=4096
NOW=$(date +%s)
OLD=$((NOW - 30 * 86400))
MID=$((NOW - 10 * 86400))
FRESH=$((NOW - 3600))
A64=$(printf '%064d' 1)
B64=$(printf '%064d' 2)
C64=$(printf '%064d' 3)
T=$'\t'

# mk <path> <blocks> <epoch>: a file of blocks * 4 KiB with that mtime.
mk() {
  head -c "$(($2 * K))" /dev/urandom >"$1"
  touch -d "@$3" "$1"
}

# The nearest ancestor of $1 that is a mountpoint: the script refuses a root
# that does not sit on its configured mount.
mount_of() {
  local m=$1
  while ! grep -qs " $m " /proc/mounts; do
    m=$(dirname "$m")
  done
  echo "$m"
}

# Layout, classes and sizes in KiB (files counted once per inode):
#   state   ec-hub/run-1 280/3 files (OLD)   ec-hub/run-2 256/1 (MID)
#   npm     npm 19/3 (OLD): _cacache 17 + _npx 2
#   gocache gocache/ab/<A> 33/2 (OLD)         gocache/cd/<B> 33/2 (FRESH)
#           ec-hub/gocache-shared/ab/<A> 65/2 (MID)
#   mod     example.com/a@v1.0.0 23/5 (OLD)   example.com/a@v1.1.0 23/5 (MID)
#   keep    golang.org/toolchain 130/4 (OLD), 2 lock files, list: 133/7
#   other   README, trim.txt, npm/_logs, gf-logs/1.log, stray.bin: 5/5
#   total   870 KiB (3.40 MiB) in 35 files
build_fixture() {
  local r=$1 version epoch
  local at=$r/gomodcache/cache/download
  mkdir -p "$at/example.com/a/@v" "$at/golang.org/toolchain/@v"
  for version in v1.0.0 v1.1.0; do
    [ "$version" = v1.0.0 ] && epoch=$OLD || epoch=$MID
    mkdir -p "$r/gomodcache/example.com/a@$version"
    mk "$at/example.com/a/@v/$version.info" 1 "$epoch"
    mk "$at/example.com/a/@v/$version.mod" 1 "$epoch"
    mk "$at/example.com/a/@v/$version.zip" 16 "$epoch"
    mk "$at/example.com/a/@v/$version.ziphash" 1 "$epoch"
    mk "$at/example.com/a/@v/$version.lock" 1 "$epoch"
    mk "$r/gomodcache/example.com/a@$version/x.go" 4 "$epoch"
  done
  mk "$at/example.com/a/@v/list" 1 "$OLD"
  mkdir -p "$r/gomodcache/golang.org/toolchain@v0.0.1-go1.27.1.linux-amd64/bin"
  mk "$at/golang.org/toolchain/@v/v0.0.1-go1.27.1.linux-amd64.zip" 64 "$OLD"
  mk "$at/golang.org/toolchain/@v/v0.0.1-go1.27.1.linux-amd64.info" 1 "$OLD"
  mk "$at/golang.org/toolchain/@v/v0.0.1-go1.27.1.linux-amd64.ziphash" 1 "$OLD"
  mk "$r/gomodcache/golang.org/toolchain@v0.0.1-go1.27.1.linux-amd64/bin/go" 64 "$OLD"
  mkdir -p "$r/gocache/ab" "$r/gocache/cd" "$r/ec-hub/gocache-shared/ab"
  mk "$r/gocache/ab/$A64-d" 32 "$OLD"
  mk "$r/gocache/ab/$A64-a" 1 "$OLD"
  mk "$r/gocache/cd/$B64-d" 32 "$FRESH"
  mk "$r/gocache/cd/$B64-a" 1 "$FRESH"
  mk "$r/ec-hub/gocache-shared/ab/$A64-d" 64 "$MID"
  mk "$r/ec-hub/gocache-shared/ab/$A64-a" 1 "$MID"
  mk "$r/gocache/README" 1 "$OLD"
  mk "$r/gocache/trim.txt" 1 "$FRESH"
  mkdir -p "$r/ec-hub/run-1/site" "$r/ec-hub/run-1/gocache/ab" "$r/ec-hub/run-2/site"
  mk "$r/ec-hub/run-1/site/blob.bin" 256 "$OLD"
  mk "$r/ec-hub/run-1/site/hl" 16 "$OLD"
  ln "$r/ec-hub/run-1/site/hl" "$r/ec-hub/run-1/site/hl-again"
  mk "$r/ec-hub/run-1/gocache/ab/$C64-d" 8 "$OLD"
  ln -s site "$r/ec-hub/run-1/link"
  touch -h -d "@$OLD" "$r/ec-hub/run-1/link"
  mk "$r/ec-hub/run-2/site/blob.bin" 256 "$MID"
  mkdir -p "$r/npm/_cacache/content-v2/sha512/ab/cd" "$r/npm/_cacache/index-v5/ab/cd" "$r/npm/_npx/abc" "$r/npm/_logs"
  mk "$r/npm/_cacache/content-v2/sha512/ab/cd/aaaa" 16 "$OLD"
  mk "$r/npm/_cacache/index-v5/ab/cd/bbbb" 1 "$OLD"
  mk "$r/npm/_npx/abc/x.js" 2 "$OLD"
  mk "$r/npm/_logs/2026-11-29.log" 1 "$OLD"
  mkdir -p "$r/gf-logs"
  mk "$r/gf-logs/1.log" 1 "$OLD"
  mk "$r/stray.bin" 1 "$OLD"
}

# run_trim <root> <mount> [ENV=VALUE ...]: sets OUT (stdout+stderr) and RC.
run_trim() {
  local r=$1 mnt=$2
  shift 2
  RC=0
  OUT=$(env -u CI_CACHE_BUSY_CGROUP -u CI_CACHE_PLAN_FILE -u CI_CACHE_PROM_FILE -u CI_CACHE_DRY_RUN \
    CI_CACHE_ROOT="$r" CI_CACHE_MOUNT="$mnt" CI_CACHE_PSI_FILE="$BASE/pressure-calm" \
    "$@" bash "$SCRIPT" 2>&1) || RC=$?
}

exists() { [ -e "$1" ]; }
gone() { [ ! -e "$1" ]; }

assert_intact() {
  local r=$1
  local at=$r/gomodcache/cache/download
  exists "$r/ec-hub/run-1/site/blob.bin" && exists "$r/ec-hub/run-1/site/hl-again" &&
    exists "$r/ec-hub/run-1/link" && exists "$r/ec-hub/run-2/site/blob.bin" &&
    exists "$r/npm/_cacache/content-v2/sha512/ab/cd/aaaa" && exists "$r/npm/_npx/abc/x.js" &&
    exists "$r/gocache/ab/$A64-d" && exists "$r/gocache/cd/$B64-d" &&
    exists "$r/ec-hub/gocache-shared/ab/$A64-d" &&
    exists "$at/example.com/a/@v/v1.0.0.zip" && exists "$at/example.com/a/@v/v1.1.0.zip" &&
    exists "$r/gomodcache/example.com/a@v1.0.0/x.go" &&
    exists "$r/gomodcache/example.com/a@v1.1.0/x.go"
}

# assert_gone_to_floor: the 800K/200K run of leg 2. Everything older than a
# day went except the younger module version: state and npm first, then the
# older build cache files, then modules oldest first.
assert_gone_to_floor() {
  local r=$1
  local at=$r/gomodcache/cache/download
  gone "$r/ec-hub/run-1" && gone "$r/ec-hub/run-2" &&
    gone "$r/npm/_cacache" && gone "$r/npm/_npx" && exists "$r/npm/_logs/2026-11-29.log" &&
    gone "$r/gocache/ab/$A64-a" && gone "$r/gocache/ab/$A64-d" &&
    exists "$r/gocache/cd/$B64-d" && exists "$r/gocache/cd/$B64-a" &&
    gone "$r/ec-hub/gocache-shared/ab/$A64-d" && gone "$r/ec-hub/gocache-shared/ab/$A64-a" &&
    exists "$r/gocache/README" && exists "$r/gocache/trim.txt" &&
    gone "$at/example.com/a/@v/v1.0.0.zip" && exists "$at/example.com/a/@v/v1.0.0.lock" &&
    gone "$r/gomodcache/example.com/a@v1.0.0" &&
    exists "$at/example.com/a/@v/v1.1.0.zip" && exists "$r/gomodcache/example.com/a@v1.1.0/x.go" &&
    exists "$at/example.com/a/@v/list" && exists "$at/example.com/a/@v" &&
    exists "$at/golang.org/toolchain/@v/v0.0.1-go1.27.1.linux-amd64.zip" &&
    exists "$r/gomodcache/golang.org/toolchain@v0.0.1-go1.27.1.linux-amd64/bin/go" &&
    exists "$r/gf-logs/1.log" && exists "$r/stray.bin"
}

# assert_evicted: every unit older than a day is gone, whatever its class;
# the fresh entry, locks, toolchain and unclassified files stand.
assert_evicted() {
  local r=$1
  local at=$r/gomodcache/cache/download
  gone "$r/ec-hub/run-1" && gone "$r/ec-hub/run-2" &&
    gone "$r/npm/_cacache" && gone "$r/npm/_npx" && exists "$r/npm/_logs/2026-11-29.log" &&
    gone "$r/gocache/ab/$A64-a" && gone "$r/gocache/ab/$A64-d" &&
    exists "$r/gocache/cd/$B64-d" && exists "$r/gocache/cd/$B64-a" &&
    gone "$r/ec-hub/gocache-shared/ab/$A64-d" && gone "$r/ec-hub/gocache-shared/ab/$A64-a" &&
    exists "$r/gocache/README" && exists "$r/gocache/trim.txt" &&
    gone "$at/example.com/a/@v/v1.0.0.zip" && exists "$at/example.com/a/@v/v1.0.0.lock" &&
    gone "$r/gomodcache/example.com/a@v1.0.0" &&
    gone "$at/example.com/a/@v/v1.1.0.zip" && exists "$at/example.com/a/@v/v1.1.0.lock" &&
    gone "$r/gomodcache/example.com/a@v1.1.0" &&
    exists "$at/example.com/a/@v/list" && exists "$at/example.com/a/@v" &&
    exists "$at/golang.org/toolchain/@v/v0.0.1-go1.27.1.linux-amd64.zip" &&
    exists "$r/gomodcache/golang.org/toolchain@v0.0.1-go1.27.1.linux-amd64/bin/go" &&
    exists "$r/gf-logs/1.log" && exists "$r/stray.bin"
}

BASE=$(mktemp -d)
trap 'rm -rf "$BASE"' EXIT
MNT=$(mount_of "$BASE")
# Every leg runs in a calm io window unless it brings its own pressure
# source: the real /proc/pressure/io would defer the legs during a storm.
printf 'some avg10=0.42 avg60=1.00 avg300=2.00 total=0\n' >"$BASE/pressure-calm"

# ── Leg 0: settings and mount guards refuse before touching anything ──
R="$BASE/guards"
build_fixture "$R"
run_trim "$R" "$MNT" CI_CACHE_LIMIT_BYTES=1000 CI_CACHE_TARGET_BYTES=1000
[ "$RC" = 1 ] && grep -q "must be below the limit" <<<"$OUT" &&
  pass "leg0 target below limit is enforced" || fail "leg0 target/limit guard: rc=$RC $OUT"
run_trim "$R" "$BASE" CI_CACHE_LIMIT_BYTES=1000 CI_CACHE_TARGET_BYTES=500
[ "$RC" = 1 ] && grep -q "not a mountpoint" <<<"$OUT" && assert_intact "$R" &&
  pass "leg0 root below a non-mountpoint refused, nothing touched" || fail "leg0 mount guard: rc=$RC $OUT"
run_trim "$MNT" "$MNT" CI_CACHE_LIMIT_BYTES=1000 CI_CACHE_TARGET_BYTES=500
[ "$RC" = 1 ] && grep -q "never the mount itself" <<<"$OUT" &&
  pass "leg0 root equal to the mount refused" || fail "leg0 root=mount guard: rc=$RC $OUT"
run_trim "$R" "$MNT" CI_CACHE_LIMIT_BYTES=abc
[ "$RC" = 1 ] && grep -q "non-negative integers" <<<"$OUT" &&
  pass "leg0 non-numeric setting refused" || fail "leg0 numeric guard: rc=$RC $OUT"

# ── Leg 1: under the cap only measures ──
R="$BASE/under"
build_fixture "$R"
run_trim "$R" "$MNT" CI_CACHE_LIMIT_BYTES=$((1000 * K)) CI_CACHE_TARGET_BYTES=$((800 * K))
[ "$RC" = 0 ] && grep -q "within cap" <<<"$OUT" && assert_intact "$R" &&
  grep -qE "^inventory: 3\.40 MiB in 35 files, each inode once$" <<<"$OUT" &&
  grep -qE "^  state +2\.09 MiB +4 files$" <<<"$OUT" &&
  grep -qE "^  npm +76\.00 KiB +3 files$" <<<"$OUT" &&
  grep -qE "^  gocache +524\.00 KiB +6 files$" <<<"$OUT" &&
  grep -qE "^  mod +184\.00 KiB +10 files$" <<<"$OUT" &&
  grep -qE "^  keep +532\.00 KiB +7 files$" <<<"$OUT" &&
  grep -qE "^  other +20\.00 KiB +5 files$" <<<"$OUT" &&
  pass "leg1 under cap: every class measured exactly, hardlink once, nothing evicted" ||
  fail "leg1: rc=$RC $OUT"

# ── Leg 2: over the cap evicts class by class, oldest first ──
R="$BASE/order"
build_fixture "$R"
FAKE_IDLE="$BASE/cgroup-idle.procs"
echo 123 >"$FAKE_IDLE"
PROM="$BASE/order.prom"
run_trim "$R" "$MNT" CI_CACHE_LIMIT_BYTES=$((800 * K)) CI_CACHE_TARGET_BYTES=$((200 * K)) \
  CI_CACHE_BUSY_CGROUP="$FAKE_IDLE" CI_CACHE_PROM_FILE="$PROM"
[ "$RC" = 0 ] && grep -qE "^  evict state +2 units, 2\.09 MiB$" <<<"$OUT" &&
  grep -qE "^  evict npm +1 units, 76\.00 KiB$" <<<"$OUT" &&
  grep -qE "^  evict gocache +2 units, 392\.00 KiB$" <<<"$OUT" &&
  grep -qE "^  evict mod +1 units, 92\.00 KiB$" <<<"$OUT" &&
  grep -q "freed on $MNT" <<<"$OUT" && assert_gone_to_floor "$R" &&
  pass "leg2 eviction order state, npm, gocache, mod, oldest first; fresh entry, younger module, locks and toolchain stay" ||
  fail "leg2: rc=$RC $OUT"
grep -q "^ci_runner_cache_bytes 3563520$" "$PROM" &&
  grep -q "^ci_runner_cache_after_bytes 794624$" "$PROM" &&
  grep -q "^ci_runner_cache_evicted_bytes 2768896$" "$PROM" &&
  grep -q "^ci_runner_cache_evicted_files 16$" "$PROM" &&
  grep -q "^ci_runner_cache_over_limit 0$" "$PROM" &&
  grep -q "^ci_runner_cache_deferred 0$" "$PROM" &&
  grep -q '^ci_runner_cache_class_bytes{class="state"} 2195456$' "$PROM" &&
  grep -q '^ci_runner_cache_class_bytes{class="npm"} 77824$' "$PROM" &&
  grep -q '^ci_runner_cache_class_bytes{class="gocache"} 536576$' "$PROM" &&
  grep -q '^ci_runner_cache_class_bytes{class="mod"} 188416$' "$PROM" &&
  grep -q '^ci_runner_cache_class_bytes{class="keep"} 544768$' "$PROM" &&
  grep -q '^ci_runner_cache_class_bytes{class="other"} 20480$' "$PROM" &&
  pass "leg2 prom totals exact" || fail "leg2 prom file: $(grep -v '^#' "$PROM" | tr '\n' ' ')"

# ── Leg 3: dry run plans exactly and touches nothing ──
R="$BASE/dry"
build_fixture "$R"
PLAN="$BASE/dry.plan"
run_trim "$R" "$MNT" CI_CACHE_LIMIT_BYTES=$((50 * K)) CI_CACHE_TARGET_BYTES=$((40 * K)) \
  CI_CACHE_DRY_RUN=1 CI_CACHE_PLAN_FILE="$PLAN"
[ "$RC" = 0 ] && grep -q "the plan evicts 2.73 MiB in 21 files, nothing deleted" <<<"$OUT" &&
  assert_intact "$R" && pass "leg3 dry run leaves the tree intact" || fail "leg3: rc=$RC $OUT"
EXPECTED_PLAN=$(printf '%s\n' "state${T}ec-hub/run-1" "state${T}ec-hub/run-2" "npm${T}npm" \
  "gocache${T}gocache/ab/$A64" "gocache${T}ec-hub/gocache-shared/ab/$A64" \
  "mod${T}D${T}gomodcache/cache/download/example.com/a${T}v1.0.0" "mod${T}X${T}gomodcache/example.com/a@v1.0.0" \
  "mod${T}D${T}gomodcache/cache/download/example.com/a${T}v1.1.0" "mod${T}X${T}gomodcache/example.com/a@v1.1.0")
[ "$(cat "$PLAN")" = "$EXPECTED_PLAN" ] &&
  pass "leg3 plan is the exact unit list in eviction order" ||
  fail "leg3 plan: $(tr '\t' '|' <"$PLAN" | tr '\n' ' ')"

# ── Leg 4: a running job defers eviction, nothing is deleted ──
R="$BASE/busy"
build_fixture "$R"
FAKE_BUSY="$BASE/cgroup-busy.procs"
printf '123\n456\n' >"$FAKE_BUSY"
PROM="$BASE/busy.prom"
run_trim "$R" "$MNT" CI_CACHE_LIMIT_BYTES=$((50 * K)) CI_CACHE_TARGET_BYTES=$((40 * K)) \
  CI_CACHE_BUSY_CGROUP="$FAKE_BUSY" CI_CACHE_PROM_FILE="$PROM"
[ "$RC" = 0 ] &&
  grep -q "runner busy after the walk (2 processes in its cgroup), eviction deferred, nothing deleted" <<<"$OUT" &&
  assert_intact "$R" && grep -q "^ci_runner_cache_deferred 1$" "$PROM" &&
  pass "leg4 busy runner defers, tree intact" || fail "leg4: rc=$RC $OUT"

# ── Leg 5: fresh units are never evicted, the cap stays flagged ──
R="$BASE/fresh"
build_fixture "$R"
find "$R" -type f -exec touch -d "@$FRESH" {} +
touch -h -d "@$FRESH" "$R/ec-hub/run-1/link"
PROM="$BASE/fresh.prom"
run_trim "$R" "$MNT" CI_CACHE_LIMIT_BYTES=$((50 * K)) CI_CACHE_TARGET_BYTES=$((40 * K)) \
  CI_CACHE_PROM_FILE="$PROM"
[ "$RC" = 0 ] && grep -q "no unit is older than 86400s" <<<"$OUT" && assert_intact "$R" &&
  grep -q "^ci_runner_cache_over_limit 1$" "$PROM" && grep -q "^ci_runner_cache_deferred 0$" "$PROM" &&
  pass "leg5 all-fresh tree: nothing evicted, over_limit reported, rc 0" || fail "leg5: rc=$RC $OUT"

# ── Leg 6: everything older than a day goes, fresh and pinned stand ──
R="$BASE/pressure"
build_fixture "$R"
PROM="$BASE/pressure.prom"
run_trim "$R" "$MNT" CI_CACHE_LIMIT_BYTES=$((50 * K)) CI_CACHE_TARGET_BYTES=$((40 * K)) \
  CI_CACHE_PROM_FILE="$PROM"
[ "$RC" = 0 ] && grep -q "still over the cap after eviction" <<<"$OUT" &&
  assert_evicted "$R" && exists "$R/gocache/cd/$B64-d" &&
  grep -q "^ci_runner_cache_after_bytes 700416$" "$PROM" &&
  grep -q "^ci_runner_cache_over_limit 1$" "$PROM" &&
  pass "leg6 heavy pressure: fresh entry, locks and toolchain survive, rc 0" ||
  fail "leg6: rc=$RC $OUT"

# ── Leg 7: an io-storm window defers the run before the walk ──
R="$BASE/storm"
build_fixture "$R"
printf 'some avg10=91.50 avg60=80.00 avg300=40.00 total=0\nfull avg10=30.00 avg60=20.00 avg300=10.00 total=0\n' >"$BASE/pressure-storm"
run_trim "$R" "$MNT" CI_CACHE_PSI_FILE="$BASE/pressure-storm" CI_CACHE_LIMIT_BYTES=$((50 * K)) CI_CACHE_TARGET_BYTES=$((40 * K))
[ "$RC" = 0 ] && grep -q "io pressure some avg10=91.5 is at or above 45 (storm window), run deferred" <<<"$OUT" &&
  ! grep -q "inventory walk" <<<"$OUT" && assert_intact "$R" &&
  pass "leg7 storm window: no walk, nothing touched, rc 0" || fail "leg7 storm: rc=$RC $OUT"
run_trim "$R" "$MNT" CI_CACHE_PSI_FILE="$BASE/pressure-calm" CI_CACHE_LIMIT_BYTES=$((50 * K)) CI_CACHE_TARGET_BYTES=$((40 * K))
[ "$RC" = 0 ] && grep -q "inventory walk finished" <<<"$OUT" && assert_evicted "$R" &&
  pass "leg7 calm window runs the eviction" || fail "leg7 calm: rc=$RC $OUT"
run_trim "$R" "$MNT" CI_CACHE_PSI_FILE="$BASE/pressure-storm" CI_CACHE_MAX_IO_PSI=0 CI_CACHE_LIMIT_BYTES=$((900 * K)) CI_CACHE_TARGET_BYTES=$((800 * K))
[ "$RC" = 0 ] && grep -q "within cap" <<<"$OUT" &&
  pass "leg7 pressure gate can be switched off" || fail "leg7 gate off: rc=$RC $OUT"

# ── Leg 7b: a VCS clone of a module cache is one unit, repo plus sidecars ──
R="$BASE/vcs"
VCS="$R/gomodcache/cache/vcs"
V1=$(printf '%064d' 4)
V2=$(printf '%064d' 5)
mkdir -p "$VCS/$V1"
mk "$VCS/$V1/HEAD" 1 "$OLD"
mk "$VCS/$V1/config" 1 "$OLD"
mk "$VCS/$V1.info" 1 "$OLD"
mk "$VCS/$V1.lock" 1 "$OLD"
mk "$VCS/$V2.info" 1 "$OLD"
run_trim "$R" "$MNT" CI_CACHE_LIMIT_BYTES=$((4 * K)) CI_CACHE_TARGET_BYTES=$((2 * K))
[ "$RC" = 0 ] && grep -qE "^  mod +20\.00 KiB +5 files$" <<<"$OUT" &&
  grep -qE "^  evict mod +1 units, 16\.00 KiB$" <<<"$OUT" &&
  gone "$VCS/$V1" && gone "$VCS/$V1.info" && gone "$VCS/$V1.lock" && exists "$VCS/$V2.info" &&
  exists "$R/gomodcache/cache/vcs" &&
  pass "leg7b old vcs clone evicted as one unit (repo, .info, .lock); its neighbour stays" ||
  fail "leg7b: rc=$RC $OUT"

# ── Leg 8: the lock keeps a second run out ──
R="$BASE/lock"
build_fixture "$R"
LOCK="$BASE/trim.lock"
exec 7>"$LOCK"
flock -n 7
run_trim "$R" "$MNT" CI_CACHE_LIMIT_BYTES=$((50 * K)) CI_CACHE_TARGET_BYTES=$((40 * K)) \
  CI_CACHE_LOCK_FILE="$LOCK"
flock -u 7
exec 7>&-
[ "$RC" = 0 ] && grep -q "another trim holds" <<<"$OUT" && assert_intact "$R" &&
  pass "leg8 held lock skips the run" || fail "leg8: rc=$RC $OUT"

echo
if [ "$FAILURES" = 0 ]; then
  echo "ci-runner-cache-trim fixture: all legs passed"
  exit 0
fi
echo "ci-runner-cache-trim fixture: $FAILURES FAILURE(S)"
exit 1
