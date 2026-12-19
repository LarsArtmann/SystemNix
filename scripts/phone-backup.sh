#!/usr/bin/env bash
# phone-backup.sh: copy everything Android lets adb read from a phone to the
# HDD pool as plain files, then prove what landed against the phone's own
# listing. Read-only on the phone: it pulls and it lists; it never pushes,
# deletes or changes anything there. Runbook: docs/agents/storage.md
# "Phones -> pool".
#
# It is the reusable form of the per-directory pull the 2026-08-20 Pixel 6
# recovery ran from /tmp and lost (docs/status/archived/2026-08-20_09-46_
# pixel6-full-phone-recovery-to-hdd-pool.md). That session's failures decide
# the shape of this one:
#   a tar of the whole shared storage stalled for 40 minutes and desynced on
#     files Android refuses to read -> files are pulled in small batches, one
#     remote directory at a time
#   nothing noticed the stall -> a batch whose output stops growing is stopped
#     after PHONE_BACKUP_STALL_SECONDS, and its file carries the verdict
#     "stalled"
#   adb pull stops at the first file it cannot read -> a failed batch is
#     halved until one file is left, so the rest of that directory still
#     arrives and every file that did not has a reason of its own
#   "done" was a feeling -> the phone is listed before and after the copy
#     (path, size and mtime of every regular file) and every file is compared
#   "nothing was deleted" could not be checked -> nothing here deletes: a file
#     that has to be replaced is moved to _transfer-artifacts/, and files that
#     are on the pool but no longer on the phone are listed, not removed
#
# What it copies: every regular file under /sdcard that the adb shell can
# read, as one mirror tree. Android/data and Android/media are pulled app by
# app. What it cannot copy (app-private data, SMS, call logs) is a table in
# the README it writes.
#
# Forms:
#   nix run .#phone-backup -- [options]
#   bash scripts/phone-backup.sh [options]
#
# Exit codes:
#   0  every file the phone lists at the end is on the pool with its size
#   1  stopped before or during the copy: no phone, no permission for the
#      directory, not enough space, or the phone went away
#   2  the copy ran, but files are missing or a batch stalled: the run
#      directory's _meta/unreached.txt names them and says why
#
# A run leaves in its directory: files/ (the mirror), SHA256SUMS (over
# files/), README.md, and _meta/: device.txt, df.txt, packages-user.txt,
# packages-all.txt, dumpsys-package.txt, inventory-1/ and inventory-2/ (the
# phone's listings, size|mtime|path), verdict.tsv (state|size|mtime|path of
# every phone file), unreached.txt, extra.txt, done.tsv (the journal a resumed
# run trusts), inventory-errors.log, pull-<run>.log. Replaced files go to
# _transfer-artifacts/<run>/.
#
# Pipe discipline: every pipeline here reads to EOF, and file tests read the
# file (no `grep -q` on a pipe): under `set -o pipefail` a match found early
# turns into SIGPIPE and reads as "not found" (2026-11-27, two dead gates).
set -euo pipefail

# Callers disagree about PATH (a unit gets none of the NixOS profile), so the
# script brings its own instead of trusting the caller.
export PATH="/run/current-system/sw/bin:/run/current-system/sw/sbin:${PATH:-/usr/bin:/bin}"

ADB="${PHONE_BACKUP_ADB:-adb}"
SERIAL="${PHONE_BACKUP_SERIAL:-}"
NAME_IN="${PHONE_BACKUP_NAME:-}"
DEST_IN="${PHONE_BACKUP_DEST:-}"
ONLY_IN="${PHONE_BACKUP_ONLY:-}"
SKIP_IN="${PHONE_BACKUP_SKIP:-}"
INVENTORY_ONLY="${PHONE_BACKUP_INVENTORY_ONLY:-0}"
HASH="${PHONE_BACKUP_HASH:-1}"
LINK="${PHONE_BACKUP_LINK:-1}"
APKS="${PHONE_BACKUP_APKS:-0}"
STALL_SECONDS="${PHONE_BACKUP_STALL_SECONDS:-300}"
SAMPLE_SECONDS="${PHONE_BACKUP_SAMPLE_SECONDS:-10}"
BATCH_FILES="${PHONE_BACKUP_BATCH_FILES:-200}"
FREE_BYTES_IN="${PHONE_BACKUP_FREE_BYTES:-}"
POOL_ROOT="${PHONE_BACKUP_POOL_ROOT:-/mnt/pool/backups}"
REMOTE_ROOT="/sdcard"
# Directories whose children are pulled one by one, so that one app Android
# refuses to read says nothing about its neighbours.
EXPAND_PARENTS=("$REMOTE_ROOT/Android" "$REMOTE_ROOT/Android/data" "$REMOTE_ROOT/Android/media")
RESERVE_BYTES=$((1024 * 1024 * 1024))
DATE_GLOB='20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]'

usage() {
  cat <<'USAGE'
phone-backup.sh: copy everything Android lets adb read from a phone to the HDD
pool, then prove what landed against the phone's own listing. Read-only on the
phone.

Usage:
  nix run .#phone-backup -- [options]
  bash scripts/phone-backup.sh [options]

Options (each one is also the environment variable named beside it):
  --device SERIAL        PHONE_BACKUP_SERIAL          the phone, when several are attached
  --name NAME            PHONE_BACKUP_NAME            directory of the phone (default: its market name)
  --dest DIR             PHONE_BACKUP_DEST            the run directory (default: /mnt/pool/backups/<name>/<date>)
  --only "UNIT ..."      PHONE_BACKUP_ONLY            copy only these entries of the shared storage
  --skip "UNIT ..."      PHONE_BACKUP_SKIP            leave these entries out
  --inventory-only       PHONE_BACKUP_INVENTORY_ONLY  list the phone and print the table; copy nothing
  --no-hash              PHONE_BACKUP_HASH=0          write no SHA256SUMS
  --no-link              PHONE_BACKUP_LINK=0          do not reuse the previous run's unchanged files as hard links
  --apks                 PHONE_BACKUP_APKS=1          also copy the APKs of the user apps (_meta/apks/)
  --stall-seconds N      PHONE_BACKUP_STALL_SECONDS   a batch that writes nothing for N seconds is stopped (default 300)
  --help                 this text

Exit codes: 0 every file the phone lists is on the pool with its size; 1
stopped before or during the copy (no phone, no permission, no space, the
phone went away); 2 the copy ran and files are missing (names and reasons:
_meta/unreached.txt in the run directory).
USAGE
}

need_arg() {
  [ "$#" -ge 2 ] || {
    printf 'phone-backup.sh: %s needs a value\n\n' "$1" >&2
    usage >&2
    exit 64
  }
}

while [ "$#" -gt 0 ]; do
  case "$1" in
  --device)
    need_arg "$@"
    SERIAL="$2"
    shift 2
    ;;
  --device=*) SERIAL="${1#*=}"; shift ;;
  --name)
    need_arg "$@"
    NAME_IN="$2"
    shift 2
    ;;
  --name=*) NAME_IN="${1#*=}"; shift ;;
  --dest)
    need_arg "$@"
    DEST_IN="$2"
    shift 2
    ;;
  --dest=*) DEST_IN="${1#*=}"; shift ;;
  --only)
    need_arg "$@"
    ONLY_IN="$2"
    shift 2
    ;;
  --only=*) ONLY_IN="${1#*=}"; shift ;;
  --skip)
    need_arg "$@"
    SKIP_IN="$2"
    shift 2
    ;;
  --skip=*) SKIP_IN="${1#*=}"; shift ;;
  --inventory-only) INVENTORY_ONLY=1; shift ;;
  --no-hash) HASH=0; shift ;;
  --no-link) LINK=0; shift ;;
  --apks) APKS=1; shift ;;
  --stall-seconds)
    need_arg "$@"
    STALL_SECONDS="$2"
    shift 2
    ;;
  --stall-seconds=*) STALL_SECONDS="${1#*=}"; shift ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    printf 'phone-backup.sh: unknown option: %s\n\n' "$1" >&2
    usage >&2
    exit 64
    ;;
  esac
done

RUN_ID="$(date +%Y%m%d-%H%M%S)-$$"
TODAY="$(date +%F)"
STARTED_LOCAL="$(date '+%Y-%m-%d %H:%M:%S %Z')"
STARTED_UTC="$(date -u '+%Y-%m-%d %H:%M:%S UTC')"
START_SECONDS=$SECONDS

# The log lives off the pool: it is there to read while a run is still going.
LOG_DIR="${PHONE_BACKUP_LOG_DIR:-${HOME:-/tmp}/.cache/phone-backup}"
mkdir -p -- "$LOG_DIR" 2>/dev/null || LOG_DIR="$(mktemp -d)"
LOG="${PHONE_BACKUP_LOG:-$LOG_DIR/phone-backup-$RUN_ID.log}"

say() {
  printf '%s\n' "$*" | tee -a -- "$LOG"
}

die() {
  say "STOPPED: $*"
  exit 1
}

cleanup() {
  local status=$?
  if [ -n "${WATCH_PID:-}" ]; then
    kill "$WATCH_PID" 2>/dev/null || true
    wait "$WATCH_PID" 2>/dev/null || true
  fi
  if [ -n "${LOCK_DIR:-}" ] && [ -d "$LOCK_DIR" ]; then
    rmdir -- "$LOCK_DIR" 2>/dev/null || true
  fi
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

# Does the whole of a small file hold a string? Reads the file, never a pipe.
file_contains() {
  [[ "$(cat -- "$1" 2>/dev/null)" == *"$2"* ]]
}

# Is the needle one of the words that follow?
in_list() {
  local needle="$1" item
  shift
  for item in "$@"; do
    if [ "$item" = "$needle" ]; then return 0; fi
  done
  return 1
}

bytes_human() {
  local bytes="$1"
  local kib=$((1024)) mib=$((1024 * 1024)) gib=$((1024 * 1024 * 1024)) tib=$((1024 * 1024 * 1024 * 1024))
  if [ "$bytes" -ge "$tib" ]; then
    printf '%d.%d TiB' $((bytes / tib)) $(((bytes % tib) * 10 / tib))
  elif [ "$bytes" -ge "$gib" ]; then
    printf '%d.%d GiB' $((bytes / gib)) $(((bytes % gib) * 10 / gib))
  elif [ "$bytes" -ge "$mib" ]; then
    printf '%d.%d MiB' $((bytes / mib)) $(((bytes % mib) * 10 / mib))
  elif [ "$bytes" -ge "$kib" ]; then
    printf '%d.%d KiB' $((bytes / kib)) $(((bytes % kib) * 10 / kib))
  else
    printf '%d B' "$bytes"
  fi
}

# A path for the phone's shell, in single quotes.
sq() {
  printf "'%s'" "${1//\'/\'\\\'\'}"
}

adb_cli() {
  "$ADB" -s "$SERIAL" "$@"
}

# A property of the phone, or nothing.
phone_prop() {
  adb_cli shell -T "getprop $1" </dev/null 2>>"$LOG" | tr -d '\r' || true
}

# The entries directly under a path on the phone, NUL-separated.
phone_children() {
  adb_cli exec-out "find $(sq "$1") -mindepth 1 -maxdepth 1 -print0 2>/dev/null" </dev/null 2>>"$LOG" || true
}

# The path the phone printed, relative to the shared storage, in REL_OUT.
# find keeps the path it was given, so the unit's own prefix goes first; the
# other three are what a phone that resolves /sdcard itself may print.
path_to_rel() {
  local printed="$1" prefix
  for prefix in "$REMOTE_ROOT/$2/" "$REMOTE_ROOT/" "/storage/emulated/0/" "/storage/self/primary/"; do
    if [[ "$printed" == "$prefix"* ]]; then
      REL_OUT="${printed#"$prefix"}"
      return 0
    fi
  done
  return 1
}

# The phone's own listing of one unit, added to the listing in memory. One
# device-side pipeline: find lists the regular files, stat gives size and
# mtime. The phone's stderr comes back apart from its stdout (`shell -T`
# asks for no terminal), so "stat: '<path>': Permission denied" is counted
# and kept, and a line that does not parse makes the listing suspect instead
# of a file that silently is not there.
phone_inventory() {
  local unit="$1" out_dir="$2"
  local out err count_before bad=0 record size mtime printed index
  INVENTORY_N=$((INVENTORY_N + 1))
  out="$out_dir/$INVENTORY_N-${unit//\//__}.tsv"
  err="${out%.tsv}.err"
  adb_cli shell -T "find $(sq "$REMOTE_ROOT/$unit") -type f -print0 | xargs -0 stat -c '%s|%Y|%n'" </dev/null >"$out" 2>"$err" || true
  count_before=${#P_ORDER[@]}
  while IFS='|' read -r size mtime printed; do
    if ! path_to_rel "$printed" "$unit"; then
      bad=$((bad + 1))
      continue
    fi
    case "${size}${mtime}" in
    '' | *[!0-9]*)
      bad=$((bad + 1))
      continue
      ;;
    esac
    P_ORDER+=("$REL_OUT")
    P_SIZE["$REL_OUT"]=$size
    P_MTIME["$REL_OUT"]=$mtime
    P_UNIT["$REL_OUT"]="$unit"
  done <"$out"
  U_FILES["$unit"]=$((${#P_ORDER[@]} - count_before))
  U_BYTES["$unit"]=0
  for ((index = count_before; index < ${#P_ORDER[@]}; index++)); do
    U_BYTES["$unit"]=$((U_BYTES["$unit"] + P_SIZE["${P_ORDER[index]}"]))
  done
  if [ "$bad" -gt 0 ]; then
    INVENTORY_BAD=$((INVENTORY_BAD + bad))
    say "  WARNING: $bad line(s) of the phone's listing of $unit do not parse; files may be missing from this copy ($out)"
  fi
  if [ -s "$err" ]; then
    local total unreadable
    total=$(grep -c . "$err" || true)
    unreadable=$(grep -cE "^(stat|find): '" "$err" || true)
    UNREADABLE_N=$((UNREADABLE_N + unreadable))
    {
      printf '## %s\n' "$unit"
      cat -- "$err"
    } >>"$INVENTORY_ERR_LOG"
    if [ $((total - unreadable)) -gt 0 ]; then
      say "  WARNING: $((total - unreadable)) other message(s) while listing $unit (kept in _meta/inventory-errors.log)"
    fi
  fi
}

# Runs a command in the background and stops it when the copy on the pool
# stops growing. Returns the command's status, or 99 when it was stopped.
run_watched() {
  local pid status=0 last now grew_at
  "$@" >>"$ONE_LOG" 2>&1 </dev/null &
  pid=$!
  WATCH_PID=$pid
  last=$(dest_bytes)
  grew_at=$SECONDS
  while kill -0 "$pid" 2>/dev/null; do
    sleep "$SAMPLE_SECONDS"
    kill -0 "$pid" 2>/dev/null || break
    now=$(dest_bytes)
    if [ "$now" != "$last" ]; then
      last=$now
      grew_at=$SECONDS
    elif [ $((SECONDS - grew_at)) -ge "$STALL_SECONDS" ]; then
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
      WATCH_PID=""
      return 99
    fi
  done
  wait "$pid" || status=$?
  WATCH_PID=""
  return "$status"
}

dest_bytes() {
  local size total=0
  [ -d "$DEST/files" ] || {
    printf '0\n'
    return 0
  }
  while IFS= read -r size; do
    total=$((total + size))
  done < <(find "$DEST/files" -type f -printf '%s\n' 2>/dev/null)
  printf '%s\n' "$total"
}

# Moves one entry out of files/ into this run's quarantine. Nothing deletes.
quarantine() {
  local rel="$1" target number=1
  target="$QUARANTINE/$rel"
  while [ -e "$target" ]; do
    target="$QUARANTINE/$rel.$number"
    number=$((number + 1))
  done
  mkdir -p -- "${target%/*}"
  mv -- "$DEST/files/$rel" "$target" || die "could not move a file aside: $DEST/files/$rel"
  QUARANTINED=$((QUARANTINED + 1))
  printf '%s\n' "$rel" >>"$QUARANTINE_LIST"
}

journal_add() {
  D_STATE["$2"]="$1"
  D_SIZE["$2"]="$3"
  D_MTIME["$2"]="$4"
  printf '%s\t%s\t%s\t%s\n' "$1" "$3" "$4" "$2" >&3
}

# One adb invocation. The files share one remote directory, so each keeps its
# place under files/. Whatever sits at a file's place already goes to the
# quarantine first: a hard link to an earlier run must never be written
# through, and a partial file must not stay under its name.
pull_batch() {
  local rdir="$1" ldir="$2"
  shift 2
  local name status=0 remotes=()
  for name in "$@"; do
    remotes+=("$rdir/$name")
    if [ -e "$ldir/$name" ] || [ -L "$ldir/$name" ]; then quarantine "$PARENT_REL$name"; fi
  done
  mkdir -p -- "$ldir"
  : >"$ONE_LOG"
  run_watched "$ADB" -s "$SERIAL" pull -a "${remotes[@]}" "$ldir/" || status=$?
  cat -- "$ONE_LOG" >>"$PULL_LOG" 2>/dev/null || true
  return "$status"
}

# The first line of adb's complaint about one file, or nothing.
failure_message() {
  local line
  while IFS= read -r line; do
    case "$line" in
    *error* | *failed* | *denied* | *"No such file"*)
      printf '%s\n' "${line#"${line%%[![:space:]]*}"}"
      return 0
    ;;
    esac
  done <"$ONE_LOG"
}

# One file that did not arrive, with the reason adb gave for it.
record_failure() {
  local rel="$1" status="$2" reason=failed message
  if [ "$status" -eq 99 ]; then
    reason=stalled
    message="no bytes written for ${STALL_SECONDS}s; the transfer was stopped"
  else
    if file_contains "$ONE_LOG" "Permission denied"; then
      reason=denied
    fi
    message="$(failure_message)"
    message="${message:-adb pull exited $status}"
  fi
  TERM["$rel"]="$reason"
  FAIL_MSG["$rel"]="$message"
  say "  $reason: $rel ($message)"
}

# Sets DEVICE_LOST when the phone no longer answers.
device_lost_check() {
  local state
  state=$(adb_cli get-state </dev/null 2>/dev/null || true)
  if [ "$state" != device ]; then
    DEVICE_LOST=1
    say "the phone no longer answers adb (state: ${state:-none}); what is copied stays, and the next run resumes here"
  fi
}

# A batch that fails is halved until one file is left to carry the verdict.
pull_batch_recursive() {
  local rdir="$1" ldir="$2"
  shift 2
  local count=$# status half name
  [ "$count" -eq 0 ] && return 0
  [ "$DEVICE_LOST" = 0 ] || return 0
  status=0
  pull_batch "$rdir" "$ldir" "$@" || status=$?
  if [ "$status" -eq 0 ]; then
    for name in "$@"; do
      journal_add copied "$PARENT_REL$name" "${P_SIZE[$PARENT_REL$name]}" "${P_MTIME[$PARENT_REL$name]}"
    done
    return 0
  fi
  if [ "$count" -eq 1 ]; then
    record_failure "$PARENT_REL$1" "$status"
    return 0
  fi
  if [ "$status" -ne 99 ]; then
    device_lost_check
    [ "$DEVICE_LOST" = 0 ] || return 0
  fi
  half=$(((count + 1) / 2))
  pull_batch_recursive "$rdir" "$ldir" "${@:0:half}"
  pull_batch_recursive "$rdir" "$ldir" "${@:half}"
}

# Copies the files of one remote directory, in batches of BATCH_FILES.
pull_group() {
  local parent="$1" ldir="$2"
  shift 2
  local rdir start count=$#
  if [ "$parent" = . ]; then
    PARENT_REL=""
    rdir="$REMOTE_ROOT"
  else
    PARENT_REL="$parent/"
    rdir="$REMOTE_ROOT/$parent"
  fi
  for ((start = 0; start < count; start += BATCH_FILES)); do
    pull_batch_recursive "$rdir" "$ldir" "${@:start:BATCH_FILES}"
  done
}

run_pull_pass() {
  local number=0 parent names
  for parent in "${G_KEYS[@]}"; do
    [ "$DEVICE_LOST" = 0 ] || break
    number=$((number + 1))
    device_lost_check
    [ "$DEVICE_LOST" = 0 ] || break
    mapfile -t names < <(printf '%s' "${G_LIST[$parent]}")
    say "  [$number/${#G_KEYS[@]}] $parent: ${#names[@]} file(s), $(bytes_human "${GROUP_BYTES[$parent]}")"
    pull_group "$parent" "$DEST/files/$parent" "${names[@]}"
  done
}

# Decides for every file the phone lists now whether it needs a copy, and
# queues the ones that do by directory. A file is left alone when this run
# already copied it (the journal says so and the pool copy still matches the
# phone), or when the previous run's copy has the size and mtime the phone
# lists now (it becomes a hard link). A file whose last pull stalled or was
# refused is not tried again in the same run.
plan_pass() {
  local rel size mtime parent
  G_KEYS=()
  G_LIST=()
  G_BYTES=()
  N_PULL=0
  N_PULL_BYTES=0
  N_KEPT=0
  N_REUSED=0
  N_TERMINAL=0
  for rel in "${P_ORDER[@]}"; do
    size=${P_SIZE["$rel"]}
    mtime=${P_MTIME["$rel"]}
    if [ "${L_SIZE[$rel]:-}" = "$size" ] && [ "${L_MTIME[$rel]:-}" = "$mtime" ]; then
      if [ -n "${D_STATE[$rel]:-}" ] && [ "${D_SIZE[$rel]:-}" = "$size" ] && [ "${D_MTIME[$rel]:-}" = "$mtime" ]; then
        N_KEPT=$((N_KEPT + 1))
        continue
      fi
      if [ -n "$PREV" ] && [ "${PREV_SIZE[$rel]:-}" = "$size" ] && [ "${PREV_MTIME[$rel]:-}" = "$mtime" ] && link_previous "$rel"; then
        N_REUSED=$((N_REUSED + 1))
        continue
      fi
    fi
    case "${TERM[$rel]:-}" in
    stalled | denied)
      N_TERMINAL=$((N_TERMINAL + 1))
      continue
      ;;
    esac
    parent=${rel%/*}
    if [ "$parent" = "$rel" ]; then parent=.; fi
    if [ -z "${G_LIST[$parent]+x}" ]; then
      G_KEYS+=("$parent")
      G_BYTES[$parent]=0
    fi
    G_LIST[$parent]+="${rel##*/}"$'\n'
    G_BYTES[$parent]=$((G_BYTES[$parent] + size))
    N_PULL=$((N_PULL + 1))
    N_PULL_BYTES=$((N_PULL_BYTES + size))
  done
}

# The previous run's copy of one file becomes this run's: a hard link, so
# the bytes are stored once and each run's directory is still complete.
link_previous() {
  local rel="$1" target="$DEST/files/$1"
  mkdir -p -- "${target%/*}"
  if ln -- "$PREV/files/$rel" "$target" 2>>"$LOG"; then
    journal_add reused "$rel" "${P_SIZE[$rel]}" "${P_MTIME[$rel]}"
    return 0
  fi
  return 1
}

# Loads every regular file under <1>/files: size, mtime (whole seconds) and
# order, into the arrays named by the prefix <2>_.
load_tree() {
  local -n sizes="${2}_SIZE" mtimes="${2}_MTIME" order="${2}_ORDER"
  local record rest
  sizes=()
  mtimes=()
  order=()
  [ -d "$1/files" ] || return 0
  while IFS= read -r -d '' record; do
    rest=${record#*|}
    order+=("${rest#*|}")
    sizes["$order"]=${record%%|*}
    mtimes["$order"]=${rest%%|*}
    mtimes["$order"]=${mtimes["$order"]%%.*}
  done < <(find "$1/files" -type f -printf '%s|%T@|%P\0' 2>>"$LOG")
}

# The journal of this run directory: what an earlier invocation copied here.
load_done() {
  local state size mtime rel
  [ -f "$DONE_TSV" ] || return 0
  while IFS=$'\t' read -r state size mtime rel; do
    D_STATE["$rel"]="$state"
    D_SIZE["$rel"]="$size"
    D_MTIME["$rel"]="$mtime"
  done <"$DONE_TSV"
}

# The previous run's manifest: the hashes of the files this run hard links.
load_prev_hashes() {
  local line hash rest
  [ -f "$PREV/SHA256SUMS" ] || return 0
  while IFS= read -r line; do
    hash=${line:0:64}
    case "$hash" in
    *[!0-9a-f]*) continue ;;
    esac
    rest=${line:66}
    case "$rest" in
    files/*) PREV_HASH["${rest#files/}"]="$hash" ;;
    esac
  done <"$PREV/SHA256SUMS"
}

# The newest dated directory beside this run that holds a copy.
find_previous() {
  local candidate parent
  PREV=""
  parent=$(dirname -- "$DEST")
  case $(basename -- "$DEST") in
  20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
  *) return 0 ;;
  esac
  for candidate in "$parent"/$DATE_GLOB; do
    [ -d "$candidate/files" ] || continue
    if [[ "$candidate" < "$DEST" ]]; then PREV="$candidate"; fi
  done
}

# Reads the copy on the pool again (files were pulled, moved, linked).
reload_local() {
  load_tree "$DEST" L
}

# ---- the unit list: what the shared storage holds, and in which order ----

discover_units() {
  local entry child grandchild
  UNITS=()
  while IFS= read -r -d '' entry; do
    if in_list "$entry" "${EXPAND_PARENTS[@]}"; then
      while IFS= read -r -d '' child; do
        if in_list "$child" "${EXPAND_PARENTS[@]}"; then
          while IFS= read -r -d '' grandchild; do
            UNITS+=("${grandchild#"$REMOTE_ROOT/"}")
          done < <(phone_children "$child")
        else
          UNITS+=("${child#"$REMOTE_ROOT/"}")
        fi
      done < <(phone_children "$entry")
    else
      UNITS+=("${entry#"$REMOTE_ROOT/"}")
    fi
  done < <(phone_children "$REMOTE_ROOT")
}

# The order of the copy: photos and documents first, what apps left behind
# last.
unit_rank() {
  case "$1" in
  DCIM) echo 00 ;;
  Pictures) echo 01 ;;
  Documents) echo 02 ;;
  Download) echo 03 ;;
  Recordings | Records) echo 04 ;;
  Movies) echo 05 ;;
  Music) echo 06 ;;
  Android/media*) echo 10 ;;
  Android/obb*) echo 11 ;;
  Android) echo 12 ;;
  Android/data*) echo 90 ;;
  *) echo 50 ;;
  esac
}

# Keeps the units the caller named, or all but the ones the caller skipped.
filter_units() {
  local unit
  local only=() skip=() kept=()
  read -r -a only <<<"$ONLY_IN"
  read -r -a skip <<<"$SKIP_IN"
  for unit in "${UNITS[@]}"; do
    if [ "${#only[@]}" -gt 0 ]; then
      if in_list "$unit" "${only[@]}"; then kept+=("$unit"); fi
    elif ! in_list "$unit" "${skip[@]}"; then
      kept+=("$unit")
    fi
  done
  UNITS=("${kept[@]}")
  [ "${#UNITS[@]}" -gt 0 ] || die "no unit is left to copy: --only names none of the entries the phone has"
}

sort_units() {
  local unit
  UNITS_DISCOVERED=("${UNITS[@]}")
  UNITS=()
  while read -r unit; do
    UNITS+=("$unit")
  done < <(for unit in "${UNITS_DISCOVERED[@]}"; do
    printf '%s %s\n' "$(unit_rank "$unit")" "$unit"
  done | sort | cut -d' ' -f2-)
}

# ---- the passes ----

inventory_pass() {
  local pass="$1" unit out_dir dirs=() targets=() entry rel start
  out_dir="$INV_ROOT/inventory-$pass"
  mkdir -p -- "$out_dir"
  P_SIZE=()
  P_MTIME=()
  P_UNIT=()
  P_ORDER=()
  U_FILES=()
  U_BYTES=()
  for unit in "${UNITS[@]}"; do
    phone_inventory "$unit" "$out_dir"
    if [ "$pass" = 1 ] && [ "$INVENTORY_ONLY" = 0 ]; then
      mapfile -d '' dirs < <(adb_cli exec-out "find $(sq "$REMOTE_ROOT/$unit") -type d -print0 2>/dev/null" </dev/null 2>>"$LOG" || true)
      targets=()
      for entry in "${dirs[@]}"; do
        path_to_rel "$entry" "$unit" || continue
        targets+=("$DEST/files/$REL_OUT")
      done
      for ((start = 0; start < ${#targets[@]}; start += 200)); do
        mkdir -p -- "${targets[@]:start:200}"
      done
    fi
  done
}

listing_total() {
  local rel total=0
  for rel in "${P_ORDER[@]}"; do
    total=$((total + P_SIZE["$rel"]))
  done
  printf '%s\n' "$total"
}

print_unit_table() {
  local unit width=44
  say "$(printf '%-*s %12s %12s %12s %9s' "$width" unit 'phone files' size 'on the pool' missing)"
  for unit in "${UNITS[@]}"; do
    say "$(printf '%-*s %12s %12s %12s %9s' "$width" "${unit:0:width}" "${U_FILES[$unit]:-0}" "$(bytes_human "${U_BYTES[$unit]:-0}")" "${U_GOOD[$unit]:--}" "${U_BAD[$unit]:--}")"
  done
}

dest_free_bytes() {
  if [ -n "$FREE_BYTES_IN" ]; then
    printf '%s\n' "$FREE_BYTES_IN"
  else
    df -B1 --output=avail -- "$DEST" | tail -n 1 | tr -d ' '
  fi
}

# The phone's facts, for a restore and for reading this copy in a year.
write_meta() {
  local property
  : >"$META/device.txt"
  for property in ro.product.marketname ro.product.model ro.product.brand ro.product.manufacturer ro.product.device ro.product.name \
    ro.build.version.release ro.build.version.sdk ro.build.version.security_patch ro.build.fingerprint ro.serialno; do
    printf '%s=%s\n' "$property" "$(phone_prop "$property")" >>"$META/device.txt"
  done
  {
    printf 'host=%s\n' "$(hostname)"
    printf 'run=%s\n' "$RUN_ID"
    printf 'started_local=%s\n' "$STARTED_LOCAL"
    printf 'started_utc=%s\n' "$STARTED_UTC"
  } >>"$META/device.txt"
  adb_cli shell -T "df -k $REMOTE_ROOT" </dev/null >"$META/df.txt" 2>&1 || true
  adb_cli shell -T "pm list packages -3 -f" </dev/null >"$META/packages-user.txt" 2>&1 || true
  adb_cli shell -T "pm list packages -f" </dev/null >"$META/packages-all.txt" 2>&1 || true
  adb_cli shell -T "dumpsys package" </dev/null >"$META/dumpsys-package.txt" 2>&1 || true
}

# With --apks: the APKs of the user apps, so that an app that leaves the
# store can still be installed.
copy_apks() {
  local line apk package directory name apks=() status=0 failures=0
  [ -s "$META/packages-user.txt" ] || return 0
  while read -r line; do
    case "$line" in
    package:*) ;;
    *) continue ;;
    esac
    apk=${line#package:}
    package=${apk##*=}
    apk=${apk%=*}
    directory=$(dirname -- "$apk")
    mapfile -d '' apks < <(adb_cli exec-out "find $(sq "$directory") -maxdepth 1 -name '*.apk' -print0 2>/dev/null" </dev/null 2>>"$LOG" || true)
    [ "${#apks[@]}" -gt 0 ] || apks=("$apk")
    mkdir -p -- "$APK_DIR/$package"
    : >"$ONE_LOG"
    status=0
    run_watched "$ADB" -s "$SERIAL" pull -a "${apks[@]}" "$APK_DIR/$package/" || status=$?
    cat -- "$ONE_LOG" >>"$PULL_LOG" 2>/dev/null || true
    for name in "${apks[@]}"; do
      if [ "$status" -eq 0 ] || [ -e "$APK_DIR/$package/${name##*/}" ]; then
        printf 'copied\t%s\t%s\n' "$package" "${name##*/}" >>"$APK_LIST"
      else
        failures=$((failures + 1))
        printf 'failed\t%s\t%s\n' "$package" "${name##*/}" >>"$APK_LIST"
      fi
    done
    [ "$status" -eq 0 ] || device_lost_check
    [ "$DEVICE_LOST" = 0 ] || break
  done <"$META/packages-user.txt"
  APK_FAILURES=$failures
}

# Every phone file against the pool: one row per file, and the files that are
# not there (or not whole) in unreached.txt with their reason.
write_verdict() {
  local rel size state seen
  local good=0 bad=0 vanished=0
  : >"$VERDICT_TSV"
  : >"$UNREACHED_TXT"
  for seen in "${SEEN_ORDER[@]}"; do
    if [ -z "${P_SIZE[$seen]+x}" ]; then
      vanished=$((vanished + 1))
      printf 'vanished\t%s\t%s\t%s\n' 0 0 "$seen" >>"$VERDICT_TSV"
    fi
  done
  for rel in "${P_ORDER[@]}"; do
    size=${P_SIZE["$rel"]}
    state=${D_STATE[$rel]:-}
    if [ -z "$state" ] || [ "${D_SIZE[$rel]:-}" != "$size" ] || [ "${L_SIZE[$rel]:-}" != "$size" ]; then
      state=${TERM[$rel]:-failed}
      if [ "$state" = failed ] && [ -n "${L_SIZE[$rel]:-}" ]; then state=partial; fi
      bad=$((bad + 1))
      U_BAD["${P_UNIT[$rel}"]=$((${U_BAD[${P_UNIT[$rel]}]:-0} + 1))
      if [ -n "${L_SIZE[$rel]:-}" ]; then quarantine "$rel"; fi
      printf '%s\t%s\t%s\t%s\n' "$state" "$size" "${P_MTIME[$rel]}" "$rel" >>"$UNREACHED_TXT"
      printf '%s\t%s\t%s\t%s\n' "$state" "$size" "${P_MTIME[$rel]}" "$rel" >>"$VERDICT_TSV"
      continue
    fi
    good=$((good + 1))
    U_GOOD["${P_UNIT[$rel}"]}=$((${U_GOOD[${P_UNIT[$rel]}]:-0} + 1))
    printf '%s\t%s\t%s\t%s\n' "$state" "$size" "${P_MTIME[$rel]}" "$rel" >>"$VERDICT_TSV"
  done
  N_GOOD=$good
  N_BAD=$bad
  N_VANISHED=$vanished
}

# SHA256SUMS over files/. A file this run hard linked from the previous run
# takes its hash from that run's manifest: the bytes were not read again, and
# the hash says so as little as a new one would.
write_manifest() {
  local rel batch=() out="$DEST/SHA256SUMS.new"
  : >"$out"
  for rel in "${L_ORDER[@]}"; do
    if [ "${D_STATE[$rel]:-}" = reused ] && [ -n "${PREV_HASH[$rel]:-}" ]; then
      printf '%s  %s\n' "${PREV_HASH[$rel]}" "$(gnu_escaped "files/$rel")" >>"$out"
      continue
    fi
    batch+=("files/$rel")
    if [ "${#batch[@]}" -ge 500 ]; then
      hash_batch "$out" "${batch[@]}"
      batch=()
    fi
  done
  if [ "${#batch[@]}" -gt 0 ]; then hash_batch "$out" "${batch[@]}"; fi
  mv -- "$out" "$DEST/SHA256SUMS"
}

hash_batch() {
  local out="$1"
  shift
  (cd -- "$DEST" && sha256sum -- "$@") >>"$out"
}

# A name the way sha256sum writes one that holds a backslash or a newline.
gnu_escaped() {
  local name="$1"
  if [[ "$name" == *\\* || "$name" == *$'\n'* ]]; then
    name="\\${name//\\/\\\\}"
    name=${name//$'\n'/\\n}
  fi
  printf '%s\n' "$name"
}

write_readme() {
  local status="$1" rel unit
  {
    printf '# Phone backup: %s, %s\n\n' "$NAME" "$TODAY"
    printf 'Made by `scripts/phone-backup.sh` (SystemNix) on %s on %s (%s).\n\n' "$(hostname)" "$STARTED_LOCAL" "$STARTED_UTC"
    printf -- '- Device: %s (%s), Android %s (SDK %s), build %s, serial %s\n' "$(phone_prop ro.product.marketname)" "$(phone_prop ro.product.model)" "$(phone_prop ro.build.version.release)" "$(phone_prop ro.build.version.sdk)" "$(phone_prop ro.build.display.id)" "$SERIAL"
    printf -- '- Status: **%s**\n' "$status"
    printf -- '- On the phone at the end: %s files, %s (%s units). On the pool and whole: %s files. Not on the pool: %s. Vanished from the phone during the run: %s.\n' "${#P_ORDER[@]}" "$(bytes_human "$(listing_total)")" "${#UNITS[@]}" "$N_GOOD" "$N_BAD" "$N_VANISHED"
    if [ "$QUARANTINED" -gt 0 ]; then
      printf -- '- Replaced or partial files, kept in `_transfer-artifacts/%s/`: %s (nothing here deletes)\n' "$RUN_ID" "$QUARANTINED"
    fi
    if [ "$N_REUSED" -gt 0 ]; then
      printf -- '- Hard links to the previous run `%s`: %s files (same size and mtime as the phone lists; their bytes were not read again, and editing one edit
s both)\n' "${PREV#"$POOL_ROOT"/}" "$N_REUSED_TOTAL"
    fi
  } >>"$README"
}
