#!/usr/bin/env bash
# ci-runner-cache-trim: keep the forgejo runner's cache tree under a size cap.
# Runbook: docs/services/forgejo.md ("Runner cache cap")
#
# The tree holds everything host-mode CI jobs cache on the buildcache SSD:
# the runner's Go build + module caches and npm cache, plus the job state
# roots of repos that point their own state at it (eventcatalog-hub: shared
# caches + per-run dirs). Nothing bounded it: 94 GiB on 2026-11-29, on a
# 220 GiB disk shared with the standard Go caches.
#
# Policy, after one metadata pass over the tree:
#   total = disk usage of the tree, each inode counted once
#   if total <= LIMIT: nothing to do
#   else evict whole units, class by class, oldest (newest file mtime)
#   first, until total <= TARGET:
#     1. job state   per-run dirs (run-*)
#     2. npm         _cacache + _npx of a cache root, wholesale
#     3. go build    one <shard>/<id>-a index entry or <id>-d data file
#     4. go module   one module version (download files + extracted tree)
#                    or one cache/vcs clone; golang.org/toolchain stays
#                    (a re-download is ~100 MiB per job that needs it)
#   A unit is evictable only when its newest file is older than MIN_AGE, so
#   fresh CI output is never touched. Anything the classifier does not
#   recognise is counted, reported and never deleted.
#
# Nothing is deleted while the runner cgroup holds more than IDLE_PROCS
# processes (a job is running): the run is deferred to the next tick.
#
# Deletion is rm / find -delete, not trash: the data is rebuildable cache and
# a trash copy would fill the very volume being capped (the buildcache-gc
# doctrine). Exit codes: 0 = ran, nothing to do, or deferred (busy);
# 1 = real error (bad setting, mount missing, inventory walk failed).
#
# Standalone + repo-file-backed so the fixture
# (checks.ci-runner-cache-trim-selftest) executes the SAME text the timer
# runs. Environment, defaults matching the unit:
#   CI_CACHE_ROOT=/mnt/buildcache/ci-runner-cache
#   CI_CACHE_MOUNT=/mnt/buildcache       ROOT must sit on this mount
#   CI_CACHE_LIMIT_BYTES=53687091200     50 GiB
#   CI_CACHE_TARGET_BYTES=42949672960    40 GiB, the hysteresis floor
#   CI_CACHE_MIN_AGE_SECONDS=86400
#   CI_CACHE_BUSY_CGROUP=                cgroup.procs of the runner unit
#   CI_CACHE_IDLE_PROCS=1
#   CI_CACHE_PROM_FILE=                  textfile collector output
#   CI_CACHE_PLAN_FILE=                  eviction plan, one unit per line
#   CI_CACHE_DRY_RUN=0                   1 = plan only, delete nothing
#   CI_CACHE_LOCK_FILE=                  flock target (none when unset)
#   CI_CACHE_MAX_IO_PSI=45               skip while io "some avg10" is at or above this (0 = never skip)
#   CI_CACHE_PSI_FILE=/proc/pressure/io  pressure source (fixtures substitute one)

set -euo pipefail

log() { echo "ci-runner-cache-trim: $*"; }
die() {
  echo "ci-runner-cache-trim: ERROR: $*" >&2
  exit 1
}

hsize() {
  awk -v bytes="$1" 'BEGIN {
    if (bytes >= 1073741824) printf "%.2f GiB", bytes / 1073741824
    else if (bytes >= 1048576) printf "%.2f MiB", bytes / 1048576
    else printf "%.2f KiB", bytes / 1024
  }'
}

# Fail with the tool's name, not with a bare "command not found" on a timer
# run: the unit's PATH is exactly its runtimeInputs.
for tool in awk find grep sed stat df touch mktemp wc xargs flock; do
  command -v "$tool" >/dev/null 2>&1 || die "tool '$tool' is missing from PATH"
done

ROOT=${CI_CACHE_ROOT:-/mnt/buildcache/ci-runner-cache}
MOUNT=${CI_CACHE_MOUNT:-/mnt/buildcache}
LIMIT=${CI_CACHE_LIMIT_BYTES:-53687091200}
TARGET=${CI_CACHE_TARGET_BYTES:-42949672960}
MIN_AGE=${CI_CACHE_MIN_AGE_SECONDS:-86400}
BUSY_CGROUP=${CI_CACHE_BUSY_CGROUP:-}
IDLE_PROCS=${CI_CACHE_IDLE_PROCS:-1}
PROM_FILE=${CI_CACHE_PROM_FILE:-}
PLAN_FILE=${CI_CACHE_PLAN_FILE:-}
DRY_RUN=${CI_CACHE_DRY_RUN:-0}
LOCK_FILE=${CI_CACHE_LOCK_FILE:-}
MAX_IO_PSI=${CI_CACHE_MAX_IO_PSI:-45}
PSI_FILE=${CI_CACHE_PSI_FILE:-/proc/pressure/io}
ROOT=${ROOT%/}
MOUNT=${MOUNT%/}

for setting in "$LIMIT" "$TARGET" "$MIN_AGE" "$IDLE_PROCS" "$MAX_IO_PSI"; do
  [[ $setting =~ ^[0-9]+$ ]] || die "byte, second and pressure settings must be non-negative integers"
done
[ "$TARGET" -lt "$LIMIT" ] || die "target ($TARGET) must be below the limit ($LIMIT)"
[ "$IDLE_PROCS" -ge 1 ] || die "the idle process count must be at least 1"

[ -d "$ROOT" ] || die "root is not a directory: $ROOT"
[ ! -L "$ROOT" ] || die "root must not be a symlink: $ROOT"
case "$ROOT" in
"$MOUNT"/*) ;;
*)
  die "root ($ROOT) must be a directory below the mount ($MOUNT), never the mount itself"
  ;;
esac
# A dead automount leaves a shadow directory on the root filesystem: same
# path, empty or stale content, and deleting there is meaningless at best.
grep -qs " $MOUNT " /proc/mounts || die "$MOUNT is not a mountpoint, refusing to touch a shadow directory"
[ "$(stat -c %d "$ROOT")" = "$(stat -c %d "$MOUNT")" ] || die "$ROOT is not on the $MOUNT filesystem"

if [ -n "$LOCK_FILE" ]; then
  exec 9>"$LOCK_FILE"
  flock -n 9 || {
    log "another trim holds $LOCK_FILE, exiting"
    exit 0
  }
fi

# The idle daemon is one process; a running job adds the job process tree.
runner_busy() {
  [ -n "$BUSY_CGROUP" ] &&
    [ -r "$BUSY_CGROUP" ] &&
    [ "$(wc -l <"$BUSY_CGROUP")" -gt "$IDLE_PROCS" ]
}

# The inventory walk is a full-disk reader of its own (1.3M inodes on a
# DRAM-less USB SSD). The box's storm signal is io "some avg10" at or above
# ~45 (docs/agents/stability.md, Build-Storm Runbook), so a run in that
# window waits for a calm one instead of piling on.
io_psi() {
  [ -r "$PSI_FILE" ] || {
    echo 0
    return
  }
  awk '/^some / { split($2, field, "="); print field[2] + 0 }' "$PSI_FILE"
}
PSI=$(io_psi)
if [ "$MAX_IO_PSI" != 0 ] && awk -v psi="$PSI" -v ceiling="$MAX_IO_PSI" 'BEGIN { exit !(psi >= ceiling) }'; then
  log "io pressure some avg10=$PSI is at or above $MAX_IO_PSI (storm window), run deferred to the next tick"
  exit 0
fi

NOW=$(date +%s)
CUTOFF=$((NOW - MIN_AGE))
DEFERRED=0
WORK=$(mktemp -d "${TMPDIR:-/tmp}/ci-runner-cache-trim.XXXXXX")
trap 'rm -rf "$WORK"' EXIT

# stdin: device, inode, 512-byte blocks, mtime, path relative to ROOT (the
# path is last so it may contain any character). stdout: the eviction plan,
# one "class<TAB>key" line per unit (mod units: one line per part). sf: human summary,
# mf: machine-readable totals.
read -r -d '' PLAN_AWK <<'AWK' || true
function join(c, from, to,    s, i) {
  if (to < from) return ""
  s = c[from]
  for (i = from + 1; i <= to; i++) s = s "/" c[i]
  return s
}
function hsize(b) {
  if (b >= 1073741824) return sprintf("%.2f GiB", b / 1073741824)
  if (b >= 1048576) return sprintf("%.2f MiB", b / 1048576)
  return sprintf("%.2f KiB", b / 1024)
}
function classify(path,    n, c, i, first, ver, id, module, full) {
  n = split(path, c, "/")
  if (n < 2) return "other\t\t"
  for (i = 1; i <= 2 && i < n; i++)
    if (c[i] ~ /^run-/) return "state\t" join(c, 1, i) "\t"
  for (i = 2; i < n; i++)
    if (c[i] ~ /^_(cacache|npx|update-notifier-last-checked)$/)
      return "npm\t" join(c, 1, i - 1) "\t"
  if (c[n - 1] ~ /^[0-9a-f][0-9a-f]$/ && c[n] ~ /^[0-9a-f]{64}-[ad]$/) {
    id = c[n]
    sub(/-[ad]$/, "", id)
    return "gocache\t" join(c, 1, n - 1) "/" id "\t"
  }
  # VCS cache of a module cache (<modcache>/cache/vcs): one bare git repo
  # per <hash>, with <hash>.info and <hash>.lock beside it.
  for (i = 1; i < n - 1; i++)
    if (c[i] == "cache" && c[i + 1] == "vcs") {
      id = (n >= i + 3) ? c[i + 2] : c[n]
      if (n == i + 2) sub(/\.(info|lock)$/, "", id)
      return "mod\tvcs/" id "\tV\t" join(c, 1, i - 1) "/cache/vcs/" id "\t"
    }
  # Module download tree: <modcache>/cache/download/<module>/@v/<version>.<ext>.
  # The first cache/download pair is the modcache's own; a module path may
  # repeat both names further down.
  first = 0
  for (i = 1; i < n - 1; i++)
    if (c[i] == "cache" && c[i + 1] == "download") {
      first = i
      break
    }
  if (first > 0) {
    if (c[first + 2] == "sumdb" || c[n] == "list") return "keep\t\t"
    if (c[n - 1] != "@v" || n - 1 < first + 4 || c[n] !~ /\.[a-z]+$/) return "other\t\t"
    if (c[n] ~ /\.lock$/) return "keep\t\t"
    module = join(c, first + 2, n - 2)
    ver = c[n]
    sub(/\.[a-z]+$/, "", ver)
    if (module == "golang.org/toolchain") return "keep\t\t"
    return "mod\t" c[n - 2] "@" ver "\tD\t" join(c, 1, first - 1) "/cache/download/" module "\t" ver
  }
  # Extracted module tree: <modcache>/<module>/<name>@<version>/...
  for (i = 1; i < n; i++)
    if (c[i] ~ /@v[0-9]/) {
      full = join(c, 1, i)
      module = full
      sub(/@v.*$/, "", module)
      if (module ~ /(^|\/)golang\.org\/toolchain$/) return "keep\t\t"
      return "mod\t" c[i] "\tX\t" full "\t"
    }
  return "other\t\t"
}
{
  path = $0
  sub(/^[^\t]*\t[^\t]*\t[^\t]*\t[^\t]*\t/, "", path)
  if (seen[$1 ":" $2]++) next
  bytes = $3 * 512
  total += bytes
  files++
  cls = classify(path)
  split(cls, f, "\t")
  cl = f[1]
  cb[cl] += bytes
  cf[cl]++
  if (cl == "other" || cl == "keep") next
  k = cl SUBSEP f[2]
  ub[k] += bytes
  uf[k]++
  if ($4 > um[k]) um[k] = $4
  if (cl == "mod") {
    spec = f[3] "\t" f[4] (f[5] == "" ? "" : "\t" f[5])
    if (!((k, spec) in havespec)) {
      havespec[k, spec] = 1
      uspec[k] = uspec[k] spec "\n"
    }
  }
}
END {
  nc[1] = "state"; nc[2] = "npm"; nc[3] = "gocache"; nc[4] = "mod"; nc[5] = "keep"; nc[6] = "other"
  printf "inventory: %s in %d files, each inode once\n", hsize(total), files > sf
  for (i = 1; i <= 6; i++)
    printf "  %-8s %10s  %d files\n", nc[i], hsize(cb[nc[i]]), cf[nc[i]] > sf
  over = (total > limit) ? 1 : 0
  evicted = 0
  efiles = 0
  if (over) {
    need = total - target
    for (ci = 1; ci <= 4 && need > 0; ci++) {
      delete list
      for (k in ub) {
        if (index(k, nc[ci] SUBSEP) != 1) continue
        if (now - um[k] < min_age) continue
        list[sprintf("%012d\t%s", int(um[k]), k)] = 1
      }
      n = 0
      b = 0
      PROCINFO["sorted_in"] = "@ind_str_asc"
      for (e in list) {
        if (need <= 0) break
        k = substr(e, index(e, "\t") + 1)
        split(k, f, SUBSEP)
        if (f[1] == "mod") {
          ns = split(uspec[k], sp, "\n")
          delete specs
          for (x = 1; x < ns; x++) specs[sp[x]] = 1
          for (spec in specs) print "mod\t" spec
        } else {
          print f[1] "\t" f[2]
        }
        evicted += ub[k]
        efiles += uf[k]
        need -= ub[k]
        n++
        b += ub[k]
      }
      delete PROCINFO["sorted_in"]
      printf "  evict %-8s %d units, %s\n", nc[ci], n, hsize(b) > sf
    }
  }
  after = total - evicted
  printf "total=%d\nover=%d\nevicted=%d\nevicted_files=%d\nafter=%d\nafter_over=%d\n", total, over, evicted, efiles, after, (after > limit) ? 1 : 0 > mf
  for (i = 1; i <= 6; i++) printf "class_%s=%d\n", nc[i], cb[nc[i]] > mf
}
AWK

mval() { sed -n "s/^$1=//p" "$WORK/metrics"; }

write_prom() {
  [ -n "$PROM_FILE" ] || return 0
  local tmp cls
  tmp=$(mktemp "$PROM_FILE.XXXXXX")
  {
    echo "# HELP ci_runner_cache_bytes Disk usage of the forgejo runner cache tree at the start of the last trim run, in bytes, each inode once"
    echo "# TYPE ci_runner_cache_bytes gauge"
    echo "ci_runner_cache_bytes $TOTAL"
    echo "# HELP ci_runner_cache_after_bytes Disk usage of the forgejo runner cache tree after the last trim run, in bytes"
    echo "# TYPE ci_runner_cache_after_bytes gauge"
    echo "ci_runner_cache_after_bytes $AFTER"
    echo "# HELP ci_runner_cache_limit_bytes Configured size cap of the forgejo runner cache tree, in bytes"
    echo "# TYPE ci_runner_cache_limit_bytes gauge"
    echo "ci_runner_cache_limit_bytes $LIMIT"
    echo "# HELP ci_runner_cache_over_limit Whether the forgejo runner cache tree was still above its cap when the last trim run ended"
    echo "# TYPE ci_runner_cache_over_limit gauge"
    echo "ci_runner_cache_over_limit $AFTER_OVER"
    echo "# HELP ci_runner_cache_deferred Whether the last trim run deleted nothing because a CI job was running"
    echo "# TYPE ci_runner_cache_deferred gauge"
    echo "ci_runner_cache_deferred $DEFERRED"
    echo "# HELP ci_runner_cache_evicted_bytes Disk usage removed by the last trim run, in bytes"
    echo "# TYPE ci_runner_cache_evicted_bytes gauge"
    echo "ci_runner_cache_evicted_bytes $EVICTED"
    echo "# HELP ci_runner_cache_evicted_files Files removed by the last trim run"
    echo "# TYPE ci_runner_cache_evicted_files gauge"
    echo "ci_runner_cache_evicted_files $EFILES"
    echo "# HELP ci_runner_cache_class_bytes Disk usage of the forgejo runner cache tree by class at the start of the last trim run, in bytes"
    echo "# TYPE ci_runner_cache_class_bytes gauge"
    for cls in state npm gocache mod keep other; do
      echo "ci_runner_cache_class_bytes{class=\"$cls\"} $(mval "class_$cls")"
    done
    echo "# HELP ci_runner_cache_trim_time_seconds Unix time of the last trim run start"
    echo "# TYPE ci_runner_cache_trim_time_seconds gauge"
    echo "ci_runner_cache_trim_time_seconds $NOW"
  } >"$tmp"
  chmod 644 "$tmp"
  mv -f "$tmp" "$PROM_FILE"
}

apply_victims() {
  local cutoff_ref="$WORK/cutoff" class a b c
  touch -d "@$CUTOFF" "$cutoff_ref"
  : >"$WORK/gocache-paths"
  EVICTED_UNITS=0
  # mod lines carry three fields: a = D (download files of one version), X
  # (the extracted tree) or V (a cache/vcs clone), b = path below ROOT,
  # c = version (D only).
  while IFS=$'\t' read -r class a b c; do
    case "$class" in
    state)
      # Age-filtered on purpose: a file that appeared in the dir after the
      # walk survives, and a dir that still holds one is left in place.
      find "$ROOT/$a" -xdev -depth ! -newer "$cutoff_ref" \( -type f -o -type l \) -delete
      find "$ROOT/$a" -xdev -depth -type d -empty -delete
      ;;
    npm)
      rm -rf -- "$ROOT/$a/_cacache" "$ROOT/$a/_npx"
      ;;
    gocache)
      printf '%s\0' "$ROOT/$a-a" "$ROOT/$a-d" >>"$WORK/gocache-paths"
      ;;
    mod)
      case "$a" in
      D)
        if [ -d "$ROOT/$b/@v" ]; then
          find "$ROOT/$b/@v" -maxdepth 1 -type f -name "$c.*" ! -name "$c.lock" -delete
        fi
        ;;
      X)
        rm -rf -- "${ROOT:?}/${b:?}"
        ;;
      V)
        rm -rf -- "${ROOT:?}/${b:?}"
        rm -f -- "${ROOT:?}/$b.info" "${ROOT:?}/$b.lock"
        ;;
      esac
      ;;
    esac
    EVICTED_UNITS=$((EVICTED_UNITS + 1))
  done <"$WORK/victims"
  xargs -0 -r rm -f -- <"$WORK/gocache-paths"
}

log "start: root=$ROOT cap=$(hsize "$LIMIT"), floor=$(hsize "$TARGET"), min age ${MIN_AGE}s"
log "inventory walk started at $(date +%T)"
find "$ROOT" -xdev -type f -printf '%D\t%i\t%b\t%T@\t%P\n' 2>"$WORK/find.err" |
  awk -v now="$NOW" -v min_age="$MIN_AGE" -v limit="$LIMIT" -v target="$TARGET" \
    -v sf="$WORK/summary" -v mf="$WORK/metrics" "$PLAN_AWK" >"$WORK/victims" || {
    cat "$WORK/find.err" >&2
    die "inventory walk failed"
  }
if [ -s "$WORK/find.err" ]; then
  cat "$WORK/find.err" >&2
  die "inventory walk reported errors"
fi
cat "$WORK/summary" >&2
log "inventory walk finished at $(date +%T)"

TOTAL=$(mval total)
OVER=$(mval over)
EVICTED=$(mval evicted)
EFILES=$(mval evicted_files)
AFTER=$(mval after)
AFTER_OVER=$(mval after_over)

if [ "$OVER" = 0 ]; then
  log "within cap: $(hsize "$TOTAL") <= $(hsize "$LIMIT"), nothing to evict"
  write_prom
  exit 0
fi

if [ ! -s "$WORK/victims" ]; then
  log "WARN over the cap ($(hsize "$TOTAL") > $(hsize "$LIMIT")) and no unit is older than ${MIN_AGE}s: nothing evicted, the next tick retries"
  write_prom
  exit 0
fi

if [ -n "$PLAN_FILE" ]; then
  cp "$WORK/victims" "$PLAN_FILE"
fi
if [ "$DRY_RUN" = 1 ]; then
  log "dry run over the cap ($(hsize "$TOTAL") > $(hsize "$LIMIT")): the plan evicts $(hsize "$EVICTED") in $EFILES files, nothing deleted"
  exit 0
fi

# Re-checked after the walk, which can take minutes: a job that started
# during it must never lose files under its hands.
if runner_busy; then
  log "runner busy after the walk ($(wc -l <"$BUSY_CGROUP") processes in its cgroup), eviction deferred, nothing deleted"
  DEFERRED=1
  write_prom
  exit 0
fi

USED_BEFORE=$(df -B1 --output=used "$MOUNT" | tail -n1 | tr -dc '0-9')
apply_victims
USED_AFTER=$(df -B1 --output=used "$MOUNT" | tail -n1 | tr -dc '0-9')
log "evicted $EVICTED_UNITS cache parts: $(hsize "$EVICTED") in $EFILES files planned, $(hsize "$((USED_BEFORE - USED_AFTER))") freed on $MOUNT"
if [ "$AFTER_OVER" = 1 ]; then
  log "WARN still over the cap after eviction ($(hsize "$AFTER") > $(hsize "$LIMIT")): the rest is younger than ${MIN_AGE}s or pinned, the next tick retries"
fi
write_prom
log "done at $(date +%T)"
