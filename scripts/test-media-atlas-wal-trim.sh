#!/usr/bin/env bash
# Fixture selftest for scripts/media-atlas-wal-trim.sh, the body of
# media-atlas-wal-trim.service (modules/nixos/services/media-atlas.nix).
#
# WHY (2027-01-01): the hub's write-ahead log reached 8.76 GiB on 2026-12-24
# and 8.59 GiB on 2027-01-01, four hours after a hub start, and nothing
# shrank it between two starts.
#
# The legs answer sqlite3 and stat from stubs (no log file, a log under the
# threshold, one over it whose checkpoint truncates, one whose checkpoint
# is answered busy, a database that cannot be opened, a caller's threshold
# and timeout), read the unit's lines and its exit status (always 0), pin
# the module's wiring and prove that the legs fail on three planted defects.
# Exits non-zero on the first violated expectation.
# Wired as checks.<system>.media-atlas-wal-trim-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="${SCRIPT:-$here/media-atlas-wal-trim.sh}"
MODULE="${MODULE:-$here/../modules/nixos/services/media-atlas.nix}"

abort() {
  echo "SELFTEST FAIL: $*" >&2
  exit 1
}
PASS=()
ok() {
  PASS+=("$*")
  echo "PASS $*"
}
expect() {
  # expect <label> <got> <want-substring>
  if [[ "$2" != *"$3"* ]]; then
    abort "$1 (got: $2)"
  fi
}

[ -f "$SCRIPT" ] || abort "script not found: $SCRIPT"
[ -f "$MODULE" ] || abort "module not found: $MODULE"

scratch="$(mktemp -d "${TMPDIR:-/tmp}/media-atlas-wal-trim-selftest.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/bin" "$scratch/state"
db="$scratch/atlas.db"
wal="$db-wal"

# A stub stat: prints the size the sqlite stub last wrote (0 until then).
# The shebang names the running bash: a build sandbox has no /usr/bin/env.
printf '#!%s\n' "${BASH}" > "$scratch/bin/stat"
cat >> "$scratch/bin/stat" <<'STUB'
printf '%s' "$(cat "$STATE/size" 2>/dev/null || echo 0)"
STUB
# A stub sqlite3: records its arguments, then acts as SQLITE_FIXTURE_MODE
# says: ok (the log becomes 0 bytes, the answer "0|12|12"), busy (the
# answer "1|-1|-1", exit 1, the log stands), error (a message, exit 1).
printf '#!%s\n' "${BASH}" > "$scratch/bin/sqlite3"
cat >> "$scratch/bin/sqlite3" <<'STUB'
printf '%s\n' "$*" >> "$STATE/calls"
case "${SQLITE_FIXTURE_MODE:-ok}" in
  ok)
    printf '%s' 0 > "$STATE/size"
    printf '0|12|12\n'
    ;;
  busy)
    printf '1|-1|-1\n'
    exit 1
    ;;
  error)
    printf 'Error: unable to open database "%s"\n' "$1" >&2
    exit 1
    ;;
esac
STUB
chmod +x "$scratch/bin/stat" "$scratch/bin/sqlite3"

calls() {
  if [ -f "$scratch/state/calls" ]; then
    wc -l < "$scratch/state/calls"
  else
    echo 0
  fi
}

# with_overrides <script> <env assignments...> -- : the environment every
# run and every planted leg hands the script.
with_overrides() {
  local script=$1
  shift
  local args=() a
  for a in "$@"; do
    [ "$a" != -- ] || continue
    args+=("$a")
  done
  env STATE="$scratch/state" MEDIA_ATLAS_WAL_DB="$db" \
    MEDIA_ATLAS_WAL_SQLITE="$scratch/bin/sqlite3" MEDIA_ATLAS_WAL_STAT="$scratch/bin/stat" \
    "${args[@]}" bash "$script"
}

# run <label> <env assignments...> -- : runs the script; its output is in
# $out, its status in $rc.
run() {
  local label=$1
  shift
  out=$(with_overrides "$SCRIPT" "$@" 2>&1)
  rc=$?
  # The unit always exits 0, whatever it read.
  [ "$rc" = 0 ] || abort "$label: the script returned $rc (it must return 0)"
}

# 1. No log file: the hub is down. Nothing is asked of the database.
run no-log -- 
expect no-log-line "$out" "no write-ahead log"
[ "$(calls)" = 0 ] || abort "no log: sqlite3 was called $(calls) time(s)"
ok "no log file: one line, the database not opened"

# 2. A log under the threshold: one line, the database not opened.
printf 'x' > "$wal"
printf '%s' 1048576 > "$scratch/state/size"
run under-threshold -- 
expect under-threshold-line "$out" "1048576 bytes, under the threshold (268435456)"
[ "$(calls)" = 0 ] || abort "under the threshold: sqlite3 was called $(calls) time(s)"
ok "under the threshold: one line, the database not opened"

# 3. A log over the threshold whose checkpoint truncates it.
printf '%s' 9220049152 > "$scratch/state/size"
run truncated -- 
expect truncated-answer "$out" "checkpoint [0|12|12]; write-ahead log 9220049152 -> 0 bytes"
expect truncated-line "$out" "media-atlas-wal-trim: truncated"
ok "over the threshold, checkpoint done: the log reads 0 bytes after"

# 4. The same log while a walker holds the database: busy, nothing changed.
printf '%s' 9220049152 > "$scratch/state/size"
run busy SQLITE_FIXTURE_MODE=busy -- 
expect busy-answer "$out" "checkpoint [1|-1|-1]; write-ahead log 9220049152 -> 9220049152 bytes"
expect busy-line "$out" "busy, nothing truncated (a reader or a writer held the database for 5000 ms)"
ok "checkpoint answered busy: the size stands, the next run is named"

# 5. A database that cannot be opened: its message is in the line, exit 0.
run cannot-open SQLITE_FIXTURE_MODE=error -- 
expect cannot-open-line "$out" "no checkpoint answer"
expect cannot-open-keeps-message "$out" "unable to open database"
ok "database not opened: its message in the line, exit 0"

# 6. The command's line: the database path as given, then the timeout and
# the truncating checkpoint.
[ -f "$scratch/state/calls" ] || abort "sqlite3 was never called"
last_call=$(tail -n 1 "$scratch/state/calls")
expect call-names-the-database "$last_call" "$db PRAGMA busy_timeout=5000; PRAGMA wal_checkpoint(TRUNCATE);"
ok "the command: the database's path, then busy_timeout and the truncating checkpoint"

# 7. A caller's threshold and timeout.
printf '%s' 2097152 > "$scratch/state/size"
run callers-timeout SQLITE_FIXTURE_MODE=busy MEDIA_ATLAS_WAL_THRESHOLD_BYTES=1048576 MEDIA_ATLAS_WAL_BUSY_TIMEOUT_MS=250 -- 
expect callers-timeout "$out" "held the database for 250 ms"
printf '%s' 2097152 > "$scratch/state/size"
run callers-threshold-under SQLITE_FIXTURE_MODE=busy MEDIA_ATLAS_WAL_THRESHOLD_BYTES=4194304 -- 
expect callers-threshold-under-line "$out" "under the threshold (4194304)"
ok "a caller's threshold and timeout are honoured"

# 8. Wiring: the unit runs this script, behind a timer.
grep -q 'scripts/media-atlas-wal-trim.sh' "$MODULE" || abort "wiring: the module does not read scripts/media-atlas-wal-trim.sh"
grep -q 'systemd.services.media-atlas-wal-trim = ' "$MODULE" || abort "wiring: no media-atlas-wal-trim service in the module"
grep -q 'systemd.timers.media-atlas-wal-trim = ' "$MODULE" || abort "wiring: no media-atlas-wal-trim timer in the module"
ok "wiring: the module reads the script, declares the service and the timer"

# Planted defects: each leg below must fail on its copy.
no_log_leg() {
  local out rc
  out=$(with_overrides "$1" 2>&1)
  rc=$?
  [ "$rc" = 0 ] && [[ "$out" == *"no write-ahead log"* ]] && [ "$(calls)" = 0 ]
}
busy_line_leg() {
  local out rc
  printf '%s' 9220049152 > "$scratch/state/size"
  out=$(with_overrides "$1" SQLITE_FIXTURE_MODE=busy 2>&1)
  rc=$?
  [ "$rc" = 0 ] && [[ "$out" == *"busy, nothing truncated"* ]]
}
wiring_leg() {
  grep -q 'systemd.timers.media-atlas-wal-trim = ' "$1"
}
# planted <label> <original> <copy> <leg> <what the leg proves>
planted() {
  local label=$1 original=$2 copy=$3 leg=$4 proves=$5
  [ -f "$copy" ] || abort "planted $label: no copy"
  cmp -s "$original" "$copy" && abort "planted $label: the copy equals the original"
  if "$leg" "$copy"; then
    abort "planted $label: the leg still passes ($proves)"
  fi
  ok "planted $label: the leg fails ($proves)"
}

# The exit of the missing log removed: a hub that is down reads as a small
# log instead of "no write-ahead log".
rm -f "$wal"
awk 'BEGIN { n = 0 } /^  exit 0$/ { n++; if (n == 1) next } { print }' "$SCRIPT" > "$scratch/no-log-exit"
planted no-log-exit-removed "$SCRIPT" "$scratch/no-log-exit" no_log_leg "the missing log no longer named"
# The busy line dropped: a busy checkpoint reads like a silent success.
sed 's/^    echo "media-atlas-wal-trim: busy, nothing truncated/    echo "media-atlas-wal-trim: quiet/' \
  "$SCRIPT" > "$scratch/busy-line-dropped"
planted busy-line-dropped "$SCRIPT" "$scratch/busy-line-dropped" busy_line_leg "a busy checkpoint without its line"
# The timer removed from the module: the unit never runs.
sed '/systemd.timers.media-atlas-wal-trim = /d' "$MODULE" > "$scratch/timer-removed"
planted timer-removed "$MODULE" "$scratch/timer-removed" wiring_leg "the module without its timer"

echo "media-atlas-wal-trim selftest: ${#PASS[@]} checks passed"
