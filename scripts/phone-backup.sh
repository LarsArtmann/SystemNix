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
#     "stalled"; a listing of the phone that says nothing for
#     PHONE_BACKUP_LIST_SECONDS is stopped the same way, and with it the run,
#     because a listing that is not whole must not be copied from
#   a directory the first listing lost would never be missed by a later step
#     -> a message of the phone while its entries are listed that is not a
#     refusal ends the run before anything is copied
#   adb pull stops at the first file it cannot read -> a failed batch is
#     halved until one file is left, so the rest of that directory still
#     arrives and every file that did not has a reason of its own
#   "done" was a feeling -> the phone is listed before and after the copy
#     (path, size and mtime of every regular file) and every file is compared
#   "nothing was deleted" could not be checked -> nothing here deletes: a file
#     that has to be replaced is moved to _transfer-artifacts/, and files that
#     are on the pool but no longer on the phone are listed, not removed
#   on its first real run the phone answered nothing once, and the run ended
#     after 1746 files -> a phone that stopped answering is asked again for
#     PHONE_BACKUP_RETURN_SECONDS, and a batch that met that blink runs once
#     more
#   the same phone was listed twice, on the cable and over Wi-Fi -> transports
#     that name one hardware serial are one phone, and the cable's is used
#   asked what is open without root (2026-12-22), the adb shell read the
#     telephony, contacts and calendar providers of that phone (2188 SMS, 355
#     MMS, 236 calls, 909 contacts, 385 events), which no file of the shared
#     storage holds -> a run reads them into records/, every column on its
#     own, so that no comma or line break inside a value can cut it
#
# What it copies: every regular file under /sdcard that the adb shell can
# read, as one mirror tree. Android/data and Android/media are pulled app by
# app. It also reads what the phone keeps in tables and not in files (SMS,
# MMS, the call log, contacts, the calendar), as far as Android lets the adb
# shell: records/. What it cannot copy (app-private data, the attachments of
# MMS) is a table in the README it writes.
#
# Forms:
#   nix run .#phone-backup -- [options]
#   bash scripts/phone-backup.sh [options]
#
# Exit codes:
#   0  every file the phone lists at the end is on the pool with its size
#   1  stopped before or during the copy: no phone, no permission for the
#      directory, not enough space, or the phone went away or fell silent
#   2  the copy ran, but a file is missing, a batch stalled, a path outside
#      the app directories was kept from adb, a listing did not parse, or a
#      column of a record was not read or the rows of a table came or went
#      while it was read: the run directory's
#      _meta/unreached.txt, _meta/unlistable.txt and _meta/records.tsv name
#      what and why. Files and paths Android keeps from adb inside
#      Android/data and Android/obb are an exception: they are listed
#      (README, "Kept from adb by Android") and do not fail the run, because
#      nothing on this side can reach them.
#  130  stopped by Ctrl-C, a closed terminal or a stop; the next run resumes
#
# A run leaves in its directory: files/ (the mirror), SHA256SUMS (over
# files/), README.md, and _meta/: device.txt, df.txt, packages-user.txt,
# packages-all.txt, dumpsys-package.txt, inventory-1/ and inventory-2/ (the
# phone's listings, size|mtime|path), verdict.tsv (state|size|mtime|path of
# every phone file), unreached.txt, unlistable.txt, extra.txt (on the pool,
# no longer on the phone), quarantined.txt, done.tsv (the journal a resumed
# run trusts), inventory-errors.log, pull-<run>.log, last-pull.log,
# README-before-<run>.md (the README of the run that a resumed one
# continued), with --apks apks/ and apks.tsv, and records/ beside _meta:
# per table <name>.txt (the phone's whole answer) and <name>.tsv (one row
# per line), settings-{global,secure,system}.txt, SHA256SUMS over them, and
# records-before-<run>/ under _meta when a run continued the directory.
# Replaced files go to _transfer-artifacts/<run>/.
#
# What the phone runs is toybox (options read on 0.8.15, and on 0.8.13 of a
# Motorola edge 60 with Android 17: /sdcard is a symlink there, and find
# follows a path it was given only when it ends in a slash): find -print0 piped
# into xargs -0 -r stat -c '%s|%Y|%n', its stdout and stderr apart. A line
# of its stderr that names a path is the phone refusing that path: a file it
# would not size carries that as its verdict, a path it would not enter is
# kept in _meta/unlistable.txt. Any other message makes the listing suspect,
# and so the run (exit 2).
#
# Pipe discipline: every pipeline here reads to EOF, and file tests read the
# file (no `grep -q` on a pipe): under `set -o pipefail` a match found early
# turns into SIGPIPE and reads as "not found" (2026-11-27, two dead gates).
#
# The script runs under errexit (its nix app puts the same option in front of
# it): a command that fails where nothing reads its exit code ends the run
# there, and the EXIT trap leaves the directory without a lock.
#
# The README this writes is Markdown: its code spans hold backticks inside
# single quotes on purpose (one directive per writing function, see there).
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
RECORDS="${PHONE_BACKUP_RECORDS:-1}"
STALL_SECONDS="${PHONE_BACKUP_STALL_SECONDS:-300}"
LIST_SECONDS="${PHONE_BACKUP_LIST_SECONDS:-900}"
RETURN_SECONDS="${PHONE_BACKUP_RETURN_SECONDS:-30}"
SAMPLE_SECONDS="${PHONE_BACKUP_SAMPLE_SECONDS:-10}"
BATCH_FILES="${PHONE_BACKUP_BATCH_FILES:-200}"
FREE_BYTES_IN="${PHONE_BACKUP_FREE_BYTES:-}"
POOL_ROOT="${PHONE_BACKUP_POOL_ROOT:-/mnt/pool/backups}"
REMOTE_ROOT="/sdcard"
# Entries of the shared storage whose children are pulled one by one, so that
# one app Android refuses to read says nothing about its neighbours (relative
# to the shared storage).
EXPAND_PARENTS=(Android Android/data Android/media)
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
  --skip "UNIT ..."      PHONE_BACKUP_SKIP            leave these entries out (a UNIT is an entry of the
                                                    shared storage, or under Android, Android/data and
                                                    Android/media one of its entries; a name also covers
                                                    everything under it: "Android/data" is every app's)
  --inventory-only       PHONE_BACKUP_INVENTORY_ONLY  list the phone and print the table; copy nothing
  --no-hash              PHONE_BACKUP_HASH=0          write no SHA256SUMS
  --no-link              PHONE_BACKUP_LINK=0          do not reuse the previous run's unchanged files as hard links
  --apks                 PHONE_BACKUP_APKS=1          also copy the APKs of the user apps (_meta/apks/)
  --no-records           PHONE_BACKUP_RECORDS=0        read none of the phone's tables (SMS, MMS, the call log, contacts, the calendar); by default they are in records/
  --stall-seconds N      PHONE_BACKUP_STALL_SECONDS   a batch that writes nothing for N seconds is stopped (default 300)
  --list-seconds N       PHONE_BACKUP_LIST_SECONDS    a listing of the phone that says nothing for N seconds is stopped (default 900)
  --return-seconds N     PHONE_BACKUP_RETURN_SECONDS  how long a phone that stopped answering is asked again before the run ends (default 30)
  --help                 this text

Exit codes: 0 every file the phone lists is on the pool with its size and every column of every record was read; 1
stopped before or during the copy (no phone, no permission, no space, the
phone went away or fell silent); 2 the copy ran and files are missing, or a
column of a record was not read (names and reasons:
_meta/unreached.txt and _meta/records.tsv in the run directory); 130 stopped by Ctrl-C (the next
run resumes).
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
  --device=*)
    SERIAL="${1#*=}"
    shift
    ;;
  --name)
    need_arg "$@"
    NAME_IN="$2"
    shift 2
    ;;
  --name=*)
    NAME_IN="${1#*=}"
    shift
    ;;
  --dest)
    need_arg "$@"
    DEST_IN="$2"
    shift 2
    ;;
  --dest=*)
    DEST_IN="${1#*=}"
    shift
    ;;
  --only)
    need_arg "$@"
    ONLY_IN="$2"
    shift 2
    ;;
  --only=*)
    ONLY_IN="${1#*=}"
    shift
    ;;
  --skip)
    need_arg "$@"
    SKIP_IN="$2"
    shift 2
    ;;
  --skip=*)
    SKIP_IN="${1#*=}"
    shift
    ;;
  --inventory-only)
    INVENTORY_ONLY=1
    shift
    ;;
  --no-hash)
    HASH=0
    shift
    ;;
  --no-link)
    LINK=0
    shift
    ;;
  --apks)
    APKS=1
    shift
    ;;
  --no-records)
    RECORDS=0
    shift
    ;;
  --stall-seconds)
    need_arg "$@"
    STALL_SECONDS="$2"
    shift 2
    ;;
  --stall-seconds=*)
    STALL_SECONDS="${1#*=}"
    shift
    ;;
  --list-seconds)
    need_arg "$@"
    LIST_SECONDS="$2"
    shift 2
    ;;
  --list-seconds=*)
    LIST_SECONDS="${1#*=}"
    shift
    ;;
  --return-seconds)
    need_arg "$@"
    RETURN_SECONDS="$2"
    shift 2
    ;;
  --return-seconds=*)
    RETURN_SECONDS="${1#*=}"
    shift
    ;;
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
SERIAL_GIVEN="${SERIAL:+1}"
TODAY="$(date +%F)"
STARTED_LOCAL="$(date '+%Y-%m-%d %H:%M:%S %Z')"
STARTED_UTC="$(date -u '+%Y-%m-%d %H:%M:%S UTC')"
START_SECONDS=$SECONDS

# The log lives off the pool: it is there to read while a run is still going.
LOG_DIR="${PHONE_BACKUP_LOG_DIR:-${HOME:-/tmp}/.cache/phone-backup}"
mkdir -p -- "$LOG_DIR" 2>/dev/null || LOG_DIR="$(mktemp -d)"
LOG="${PHONE_BACKUP_LOG:-$LOG_DIR/phone-backup-$RUN_ID.log}"
# What the phone printed and said during the last command of it that was
# kept (phone_run).
CHILD_ERR="$LOG_DIR/children-$RUN_ID.err"
CHILD_OUT="$LOG_DIR/children-$RUN_ID.out"
# The phone's answers while a table is being read: its whole answer (kept in
# records/ when the table has rows) and the batch of its column queries.
RECORD_ANSWER_FILE="$LOG_DIR/records-$RUN_ID-answer.txt"
RECORD_IDS_FILE="$LOG_DIR/records-$RUN_ID-ids.txt"
RECORD_KEYS_FILE="$LOG_DIR/records-$RUN_ID-keys.txt"
RECORD_COLUMNS_FILE="$LOG_DIR/records-$RUN_ID-columns.txt"
# The line that starts a section of that answer: this run's id, so that no
# value can hold it.
RECORD_MARK="@@$RUN_ID@@"

# ---- state of the run ----
# The phone's current listing (path relative to the shared storage -> size,
# mtime, unit), the copy on the pool (L_), this run's journal (D_), the
# previous run's copy (PREV_), and per file that did not arrive its verdict.
declare -A P_SIZE=() P_MTIME=() P_UNIT=() P_UNSIZED=()
P_ORDER=()
declare -A L_SIZE=() L_MTIME=()
L_ORDER=()
declare -A D_STATE=() D_SIZE=() D_MTIME=()
declare -A PREV_SIZE=() PREV_MTIME=() PREV_HASH=()
declare -A TERM=() FAIL_MSG=() UNLISTABLE=()
# The tables being read (records): emptied by assigning (), never by unset,
# which would make the next assignment an indexed array whose key `_id` is
# read as a number.
declare -A RECORD_VOTES=() RECORD_SEEN=() RECORD_LINE=() COLUMN_VALUE=()
declare -A RECORD_JOINED=()
RECORD_ORDER=() RECORD_JOIN_ORDER=()
declare -A G_LIST=() G_BYTES=()
G_KEYS=()
declare -A U_FILES=() U_BYTES=() U_GOOD=() U_BAD=()
UNITS=()
SEEN_ORDER=()
DEST="" PREV="" NAME="" META="" LOCK_DIR="" WATCH_PID="" PARENT_REL=""
# The files a run writes, empty until prepare_dest names them.
INV_ROOT="" INVENTORY_ERR_LOG="" UNLISTABLE_TXT="" VERDICT_TSV="" UNREACHED_TXT=""
EXTRA_TXT="" QUARANTINE_LIST="" DONE_TSV="" PULL_LOG="" ONE_LOG="" README="" LISTING_NOISE_LINE=""
QUARANTINE="" APK_DIR="" APK_LIST="" RECORDS_DIR="" RECORDS_LIST=""
# Where esc_into writes a path for one line of output.
SHOWN_PATH=""
DEVICE_LOST=0 PHONE_RETURNED=0 INVENTORY_BAD=0 INVENTORY_NOISE=0 INVENTORY_N=0 UNREADABLE_APP=0 UNREADABLE_OTHER=0
N_PULL=0 N_PULL_BYTES=0 N_KEPT=0 N_REUSED=0 N_TERMINAL=0
N_GOOD=0 N_BAD=0 N_BAD_ACTIONABLE=0 N_VANISHED=0 N_EXTRA=0 N_REUSED_TOTAL=0
QUARANTINED=0 APK_FAILURES=0
# The records of this run: tables read, rows and columns among them, tables
# that are empty or that Android kept from adb, columns not read, tables
# whose rows came or went while they were read, and why the records stopped.
RECORD_TABLES=0 RECORD_ROWS=0 RECORD_COLUMNS=0 RECORD_EMPTY=0 RECORD_UNREADABLE=0
RECORD_NOT_READ_N=0 RECORD_CHANGED_N=0 RECORD_NOIDS_N=0 RECORDS_NOTE=""

say() {
  printf '%s\n' "$*" | tee -a -- "$LOG"
}

log_line() {
  printf '%s\n' "$*" >>"$LOG"
}

die() {
  say "STOPPED: $*"
  exit 1
}

# Invoked by the EXIT trap below, which shellcheck does not count as a call.
# shellcheck disable=SC2329
cleanup() {
  local status=$?
  if [ -n "${WATCH_PID:-}" ]; then
    kill "$WATCH_PID" 2>/dev/null || true
    wait "$WATCH_PID" 2>/dev/null || true
  fi
  if [ -n "${LOCK_DIR:-}" ] && [ -d "$LOCK_DIR" ]; then
    rm -f -- "${LOCK_DIR}/pid"
    rmdir -- "$LOCK_DIR" 2>/dev/null || true
  fi
  [ -z "${CHILD_ERR:-}" ] || rm -f -- "$CHILD_ERR"
  [ -z "${CHILD_OUT:-}" ] || rm -f -- "$CHILD_OUT"
  exit "$status"
}
trap cleanup EXIT
trap 'interrupted_by_signal INT' INT
trap 'interrupted_by_signal TERM' TERM
trap 'interrupted_by_signal HUP' HUP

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

# Writes the path (second argument) into the variable named first, for one
# line of a file or the terminal: a backslash becomes \\, a newline \n and a
# tab \t, so that one path stays one line. The way sha256sum and ls -b write
# such names.
esc_into() {
  local -n target="$1"
  local s="$2" backslash=$'\\'
  case "$s" in
  *\\* | *$'\n'* | *$'\t'*) ;;
  *)
    target="$s"
    return
    ;;
  esac
  s=${s//"$backslash"/"$backslash$backslash"}
  s=${s//$'\n'/"$backslash"$'n'}
  s=${s//$'\t'/"$backslash"$'t'}
  target="$s"
}

# What esc_into wrote, back again.
unesc_into() {
  local -n target="$1"
  local s="$2" mark=$'\x01' backslash=$'\\'
  case "$s" in
  *\\*) ;;
  *)
    target="$s"
    return
    ;;
  esac
  while [[ "$s" == *"$mark"* ]]; do mark="$mark"$'\x01'; done
  s=${s//"$backslash$backslash"/"$mark"}
  s=${s//"$backslash"$'n'/$'\n'}
  s=${s//"$backslash"$'t'/$'\t'}
  s=${s//"$mark"/"$backslash"}
  target="$s"
}

# A file of the shared storage inside an app's own external directory, which
# Android keeps from adb whatever this script does.
is_app_private() {
  case "$1" in
  Android/data/* | Android/obb/*) return 0 ;;
  esac
  return 1
}

bytes_human() {
  local bytes="$1"
  local kib=1024 mib=$((1024 * 1024)) gib=$((1024 * 1024 * 1024)) tib=$((1024 * 1024 * 1024 * 1024))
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

# Every call to the phone. Descriptor 3 is the journal: the adb server that a
# first call may start must not inherit it.
adb_cli() {
  "$ADB" -s "$SERIAL" "$@" 3>&-
}

# A property of the phone, or nothing.
phone_prop() {
  adb_cli shell -T "getprop $1" </dev/null 2>>"$LOG" | tr -d '\r' || true
}

# One find on the phone: its first argument is the path, the rest the
# expression, and the answer comes NUL-separated in CHILD_OUT. What the phone
# says while listing is kept in CHILD_ERR for note_refusals: the phone's stderr
# comes back apart from its stdout, which `-T` (no terminal) asks for.
phone_find() {
  local status=0
  phone_run "$CHILD_OUT" "$CHILD_ERR" shell -T "find $(sq "$1") ${*:2}" || status=$?
  [ "$status" -ne 99 ] || listing_stalled "$1"
  # What the phone refused is in CHILD_ERR (note_refusals); its exit code says
  # nothing beyond that.
  return 0
}

# What ends a listing of the phone that stopped answering: a listing that is
# not whole must be neither judged nor copied from. In a run directory the
# stop is written down like any other; without one it is only said.
listing_stalled() {
  local what="the phone stopped answering while $1 was listed (nothing for ${LIST_SECONDS}s)"
  if [ -n "$README" ]; then finish_stopped "$what" 1; fi
  say ""
  say "STOPPED: $what. Run the same command again."
  exit 1
}

# What ends the listing of the phone's entries when the phone said something
# that is not a refusal: a directory the listing lost would never be missed
# by a later step, so the set of units must be whole before anything is copied.
listing_unwhole() {
  die "the phone said something else than a refusal while its entries were listed, so the set of units is not whole: $LISTING_NOISE_LINE"
}

# A message of the phone while a unit's directories were listed that is not a
# refusal: the listing may be short, and so the run is not clean.
listing_noise() {
  INVENTORY_NOISE=$((INVENTORY_NOISE + 1))
  say "  WARNING: the phone said this while the directories of $1 were listed, and it is not understood; an empty directory may be missing from this copy: $LISTING_NOISE_LINE"
}

# What the phone said during the last phone_find: a refusal is kept
# (record_unlistable), and anything else is a message this side does not
# understand, kept in LISTING_NOISE_LINE. Returns 1 when there was one: what
# was listed is then not whole, and the caller says what that ends.
note_refusals() {
  local line
  LISTING_NOISE_LINE=""
  [ -s "$CHILD_ERR" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    if parse_refusal "$line"; then
      record_unlistable "$REFUSAL_PATH"
    else
      LISTING_NOISE_LINE="${LISTING_NOISE_LINE:-$line}"
    fi
  done <"$CHILD_ERR"
  [ -z "$LISTING_NOISE_LINE" ]
}

# Is this line the phone refusing a path while listing? Sets REFUSAL_TOOL
# (stat or find), REFUSAL_PATH and REFUSAL_WHY (the phone's reason); a line of
# any other shape returns 1. Toybox quotes the path of an entry it could not
# examine and leaves the path of a directory it could not open unquoted
# (both read on toybox 0.8.15), so both shapes are taken.
parse_refusal() {
  local line="$1"
  REFUSAL_TOOL="" REFUSAL_PATH="" REFUSAL_WHY=""
  case "$line" in
  "stat: "* | "find: "*) ;;
  *) return 1 ;;
  esac
  REFUSAL_TOOL=${line%%:*}
  if [[ "$line" == *"'"*"'"* ]]; then
    REFUSAL_PATH=${line#*\'}
    REFUSAL_PATH=${REFUSAL_PATH%%\'*}
    REFUSAL_WHY=${line#*\'"$REFUSAL_PATH"\': }
  else
    REFUSAL_PATH=${line#*: }
    REFUSAL_PATH=${REFUSAL_PATH#"cannot access "}
    REFUSAL_PATH=${REFUSAL_PATH#"cannot open directory "}
    REFUSAL_WHY=${REFUSAL_PATH##*: }
    REFUSAL_PATH=${REFUSAL_PATH%: *}
  fi
  case "$REFUSAL_PATH" in
  /*) ;;
  *) return 1 ;;
  esac
  [ -n "$REFUSAL_PATH" ]
}

# The state a file gets from the phone's reason for refusing it.
refusal_state() {
  case "$1" in
  *"Permission denied"*) printf 'denied' ;;
  *"No such file"*) printf 'vanished' ;;
  *) printf 'failed' ;;
  esac
}

# A path the phone would not let adb enter. It is kept once, whatever the pass
# and the listing, and where it lies decides whether that is Android's rule
# for an app's own directory or a gap in this copy. The rule covers the two
# directories themselves: a phone may keep even their list from adb.
record_unlistable() {
  local path="$1" rel
  # A directory toybox could read but not examine also complains about its
  # own "." and "..": they name nothing beyond it.
  case "$path" in
  '' | */. | */..) return 0 ;;
  esac
  [ -z "${UNLISTABLE[$path]+x}" ] || return 0
  UNLISTABLE["$path"]=1
  if [ -n "$UNLISTABLE_TXT" ]; then printf '%s\n' "$path" >>"$UNLISTABLE_TXT"; fi
  rel="$path"
  path_to_rel "$path" && rel="$REL_OUT"
  case "$rel" in
  Android/data | Android/data/* | Android/obb | Android/obb/*) UNREADABLE_APP=$((UNREADABLE_APP + 1)) ;;
  *) UNREADABLE_OTHER=$((UNREADABLE_OTHER + 1)) ;;
  esac
}

# Starts the run's list of the paths the phone refused and writes what was
# learnt before it (the listings that found the units).
open_unlistable() {
  local path
  : >"$UNLISTABLE_TXT"
  for path in "${!UNLISTABLE[@]}"; do
    printf '%s\n' "$path" >>"$UNLISTABLE_TXT"
  done
}

# The path the phone printed, the way this run names every file of the
# phone: relative to the shared storage (DCIM/Camera/a.jpg), in REL_OUT.
# Returns 1 when the path is not under the shared storage, or lies outside
# the unit it was listed under. The unit's own directory is the unit's name.
# find keeps the path it was given, so the root comes first; the other two
# are what a phone that resolves /sdcard itself may print.
path_to_rel() {
  local printed="$1" unit="${2:-}" prefix
  REL_OUT=""
  for prefix in "$REMOTE_ROOT/" "/storage/emulated/0/" "/storage/self/primary/"; do
    if [[ "$printed" == "$prefix"* ]]; then
      REL_OUT="${printed#"$prefix"}"
      if [ -z "$unit" ] || [ "$REL_OUT" = "$unit" ] || [[ "$REL_OUT" == "$unit/"* ]]; then
        return 0
      fi
      return 1
    fi
  done
  return 1
}

# One line of the phone's listing: size, mtime and the path as the phone
# prints it (the path is last, so it may hold a "|" and a newline). Returns 1
# when the line is not one of the phone's.
add_listing_line() {
  local line="$1" unit="$2" size rest mtime printed
  size=${line%%|*}
  rest=${line#*|}
  mtime=${rest%%|*}
  printed=${rest#*|}
  case "${size}${mtime}" in
  '' | *[!0-9]*) return 1 ;;
  esac
  path_to_rel "$printed" "$unit" || return 1
  if [ -z "${P_SIZE[$REL_OUT]+x}" ]; then
    P_ORDER+=("$REL_OUT")
    P_SIZE["$REL_OUT"]=$size
    P_MTIME["$REL_OUT"]=$mtime
    P_UNIT["$REL_OUT"]="$unit"
  fi
  return 0
}

# The phone refused a path while it was being listed. A file it named but
# would not size (stat) is a file of the phone that cannot arrive: it is part
# of the listing with no size and carries the phone's reason as its verdict
# (denied, vanished or failed). A path it would not enter (find) goes to the
# unlistable ones.
note_refusal() {
  local line="$1" unit="$2" rel state
  parse_refusal "$line" || return 1
  if [ "$REFUSAL_TOOL" = stat ] && path_to_rel "$REFUSAL_PATH" "$unit"; then
    rel="$REL_OUT"
    if [ -z "${P_SIZE[$rel]+x}" ]; then
      P_ORDER+=("$rel")
      P_SIZE["$rel"]=0
      P_MTIME["$rel"]=0
      P_UNIT["$rel"]="$unit"
      P_UNSIZED["$rel"]=1
    fi
    if [ -z "${TERM[$rel]+x}" ]; then
      state=$(refusal_state "$REFUSAL_WHY")
      TERM["$rel"]="$state"
      FAIL_MSG["$rel"]="$line"
      esc_into SHOWN_PATH "$rel"
      if [ "$state" = denied ] && is_app_private "$rel"; then
        log_line "  denied while listing: $SHOWN_PATH ($line)"
      else
        say "  $state while listing: $SHOWN_PATH ($line)"
      fi
    fi
    return 0
  fi
  record_unlistable "$REFUSAL_PATH"
}

# The phone's own listing of one unit, added to the listing in memory. One
# device-side pipeline: find lists the regular files, stat gives size and
# mtime. The phone's stderr comes back apart from its stdout (`shell -T`
# asks for no terminal): a path it refuses is counted and kept (see
# note_refusal), and any other message or line that does not parse makes the
# listing suspect, and so the run, instead of a file silently not being there.
phone_inventory() {
  local unit="$1" out_dir="$2"
  local out err count_before bad=0 index line noise=0 pending="" listing_status=0
  INVENTORY_N=$((INVENTORY_N + 1))
  out="$out_dir/$INVENTORY_N-${unit//\//__}.tsv"
  err="${out%.tsv}.err"
  phone_run "$out" "$err" shell -T "find $(sq "$REMOTE_ROOT/$unit") -type f -print0 | xargs -0 -r stat -c '%s|%Y|%n'" || listing_status=$?
  [ "$listing_status" -ne 99 ] || listing_stalled "$unit"
  count_before=${#P_ORDER[@]}
  while IFS= read -r line || [ -n "$line" ]; do
    if parse_refusal "$line"; then
      # A phone whose stderr is mixed into its stdout.
      note_refusal "$line" "$unit"
      continue
    fi
    if [[ "$line" =~ ^[0-9]+\|[0-9]+\| ]]; then
      if [ -n "$pending" ] && ! add_listing_line "$pending" "$unit"; then bad=$((bad + 1)); fi
      pending="$line"
    elif [ -n "$pending" ]; then
      # The rest of a path that holds a newline.
      pending+=$'\n'"$line"
    else
      bad=$((bad + 1))
    fi
  done <"$out"
  if [ -n "$pending" ] && ! add_listing_line "$pending" "$unit"; then bad=$((bad + 1)); fi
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
    {
      printf '## %s\n' "$unit"
      cat -- "$err"
    } >>"$INVENTORY_ERR_LOG"
    while IFS= read -r line || [ -n "$line" ]; do
      if note_refusal "$line" "$unit"; then :; else noise=$((noise + 1)); fi
    done <"$err"
  fi
  if [ "$noise" -gt 0 ]; then
    INVENTORY_NOISE=$((INVENTORY_NOISE + noise))
    say "  WARNING: $noise message(s) of the phone while listing $unit are not understood; the listing may be short ($err, kept in _meta/inventory-errors.log)"
  fi
}

# ---- the copy ----

# What is watched right now, "bytes count": the regular files under a
# directory, or the files named. The count is there for a run of empty files
# and for a listing that has not started yet.
dir_state() {
  local path size total=0 count=0
  for path in "$@"; do
    if [ -f "$path" ]; then
      size=$(stat -c %s -- "$path" 2>/dev/null) || size=0
      total=$((total + size))
      count=$((count + 1))
    elif [ -d "$path" ]; then
      while IFS= read -r size; do
        total=$((total + size))
        count=$((count + 1))
      done < <(find "$path" -type f -printf '%s\n' 2>/dev/null)
    fi
  done
  printf '%s %s\n' "$total" "$count"
}

# Watches a background command (its pid first) until it ends, or stops it when
# what the rest of the arguments name has not grown for that many seconds
# (the second argument), looking every third argument seconds. Returns the
# command's status, or 99 when it was stopped.
watch_command() {
  local pid="$1" limit="$2" every="$3" status=0 last now grew_at
  shift 3
  last=$(dir_state "$@")
  grew_at=$SECONDS
  while kill -0 "$pid" 2>/dev/null; do
    sleep "$every"
    kill -0 "$pid" 2>/dev/null || break
    now=$(dir_state "$@")
    if [ "$now" != "$last" ]; then
      last="$now"
      grew_at=$SECONDS
    elif [ $((SECONDS - grew_at)) -ge "$limit" ]; then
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

# Runs a command in the background and stops it when the files under the
# first argument stop growing. Returns the command's status, or 99 when it
# was stopped.
run_watched() {
  local watched="$1"
  shift
  "$@" >>"$ONE_LOG" 2>&1 </dev/null 3>&- &
  WATCH_PID=$!
  watch_command "$WATCH_PID" "$STALL_SECONDS" "$SAMPLE_SECONDS" "$watched"
}

# One command of the phone whose output and errors are kept in the two files
# named first. It runs in the background and is stopped when neither file
# grows for LIST_SECONDS: a transport that goes silent must not hold the run.
# Returns the command's status, or 99 when it was stopped. Descriptor 3 is
# closed as in adb_cli.
phone_run() {
  local out="$1" err="$2" status=0 every
  shift 2
  : >"$out"
  : >"$err"
  "$ADB" -s "$SERIAL" "$@" </dev/null >"$out" 2>"$err" 3>&- &
  WATCH_PID=$!
  # A listing is two small files, read cheaply: they are looked at five
  # times a second at most, so a short listing is not kept waiting for the
  # next sample a copy takes (walking the whole tree costs more).
  every=$(printf '%s\n%s\n' "${SAMPLE_SECONDS:-1}" 0.2 | sort -g | head -n 1)
  watch_command "$WATCH_PID" "$LIST_SECONDS" "$every" "$out" "$err" || status=$?
  return "$status"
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
  esc_into SHOWN_PATH "$rel"
  printf '%s\n' "$SHOWN_PATH" >>"$QUARANTINE_LIST"
}

# Records in the run's journal that a file is on the pool, whole.
journal_add() {
  D_STATE["$2"]="$1"
  D_SIZE["$2"]="$3"
  D_MTIME["$2"]="$4"
  esc_into SHOWN_PATH "$2"
  printf '%s\t%s\t%s\t%s\n' "$1" "$3" "$4" "$SHOWN_PATH" >&3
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
  run_watched "$DEST/files" "$ADB" -s "$SERIAL" pull -a "${remotes[@]}" "$ldir/" || status=$?
  cat -- "$ONE_LOG" >>"$PULL_LOG" 2>/dev/null || true
  return "$status"
}

# The first line of adb's complaint about one file, or nothing.
failure_message() {
  local line
  while IFS= read -r line; do
    case "$line" in
    *error* | *failed* | *denied* | *"No such file"*)
      line=${line#"${line%%[![:space:]]*}"}
      printf '%s\n' "$line"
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
    if file_contains "$ONE_LOG" "Permission denied"; then reason=denied; fi
    message="$(failure_message)"
    message="${message:-adb pull exited $status}"
  fi
  TERM["$rel"]="$reason"
  FAIL_MSG["$rel"]="$message"
  esc_into SHOWN_PATH "$rel"
  if [ "$reason" = denied ] && is_app_private "$rel"; then
    log_line "  $reason: $SHOWN_PATH ($message)"
  else
    say "  $reason: $SHOWN_PATH ($message)"
  fi
}

# Sets DEVICE_LOST when the phone no longer answers. One empty answer is not
# a phone that left: a transport blinks for a second when the cable's device
# is listed anew or the same phone logs in over Wi-Fi (read on a Motorola
# edge 60: one such answer ended a run after 1746 files), so the phone is
# asked again for RETURN_SECONDS. PHONE_RETURNED says that it was silent and
# answered again, for the batch that met the blink.
device_lost_check() {
  local state waited=0
  PHONE_RETURNED=0
  state=$(adb_cli get-state </dev/null 2>/dev/null || true)
  while [ "$state" != device ] && [ "$waited" -lt "$RETURN_SECONDS" ]; do
    sleep 1
    waited=$((waited + 1))
    state=$(adb_cli get-state </dev/null 2>/dev/null || true)
  done
  if [ "$state" != device ]; then
    DEVICE_LOST=1
    say "the phone no longer answers adb (asked again for ${waited}s, state: ${state:-none}); what is copied stays, and the next run resumes here"
  elif [ "$waited" -gt 0 ]; then
    PHONE_RETURNED=1
    say "the phone did not answer once and answered again after ${waited}s; the run goes on"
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
  if [ "$status" -ne 0 ] && [ "$status" -ne 99 ]; then
    # A batch that failed may have met a phone that blinked: the phone is
    # asked until it answers again, and then the same batch runs once more,
    # because the blink cut the transfer and said nothing about the files.
    device_lost_check
    [ "$DEVICE_LOST" = 0 ] || return 0
    if [ "$PHONE_RETURNED" = 1 ]; then
      status=0
      pull_batch "$rdir" "$ldir" "$@" || status=$?
    fi
  fi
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
  half=$(((count + 1) / 2))
  local -a first=("${@:1:half}") second=("${@:half+1}")
  pull_batch_recursive "$rdir" "$ldir" "${first[@]}"
  pull_batch_recursive "$rdir" "$ldir" "${second[@]}"
}

# Copies the files of one remote directory, in batches of BATCH_FILES.
pull_group() {
  local parent="$1" ldir="$2"
  shift 2
  local rdir start count=$#
  local -a batch=()
  if [ "$parent" = . ]; then
    PARENT_REL=""
    rdir="$REMOTE_ROOT"
  else
    PARENT_REL="$parent/"
    rdir="$REMOTE_ROOT/$parent"
  fi
  for ((start = 1; start <= count; start += BATCH_FILES)); do
    batch=("${@:start:BATCH_FILES}")
    pull_batch_recursive "$rdir" "$ldir" "${batch[@]}"
  done
}

run_pull_pass() {
  local number=0 parent index rel
  local names=() indices=()
  for parent in "${G_KEYS[@]}"; do
    [ "$DEVICE_LOST" = 0 ] || break
    number=$((number + 1))
    device_lost_check
    [ "$DEVICE_LOST" = 0 ] || break
    names=()
    mapfile -t indices < <(printf '%s' "${G_LIST[$parent]}")
    for index in "${indices[@]}"; do
      rel=${P_ORDER[$index]}
      names+=("${rel##*/}")
    done
    say "  [$number/${#G_KEYS[@]}] $parent: ${#names[@]} file(s), $(bytes_human "${G_BYTES[$parent]}")"
    pull_group "$parent" "$DEST/files/$parent" "${names[@]}"
  done
}

# Decides for every file the phone lists now whether it needs a copy, and
# queues the ones that do by directory. A file is left alone when this run
# already copied it (the journal says so and the pool copy still matches the
# phone), or when the previous run's copy has the size and mtime the phone
# lists now (it becomes a hard link). A file whose first attempt in this run
# ended in a verdict is not tried again in it.
plan_pass() {
  local index rel size mtime parent
  G_KEYS=()
  G_LIST=()
  G_BYTES=()
  N_PULL=0
  N_PULL_BYTES=0
  N_KEPT=0
  N_REUSED=0
  N_TERMINAL=0
  for index in "${!P_ORDER[@]}"; do
    rel=${P_ORDER[$index]}
    size=${P_SIZE["$rel"]}
    mtime=${P_MTIME["$rel"]}
    if [ "${L_SIZE[$rel]:-}" = "$size" ] && [ "${L_MTIME[$rel]:-}" = "$mtime" ] && [ -n "${D_STATE[$rel]:-}" ] && [ "${D_SIZE[$rel]:-}" = "$size" ] && [ "${D_MTIME[$rel]:-}" = "$mtime" ]; then
      N_KEPT=$((N_KEPT + 1))
      continue
    fi
    if [ -n "$PREV" ] && [ "${PREV_SIZE[$rel]:-}" = "$size" ] && [ "${PREV_MTIME[$rel]:-}" = "$mtime" ] && link_previous "$rel"; then
      N_REUSED=$((N_REUSED + 1))
      continue
    fi
    # A file whose first attempt in this run ended in a verdict is not tried
    # again in it: a stalled or refused one would end the same way.
    if [ -n "${TERM[$rel]+x}" ]; then
      N_TERMINAL=$((N_TERMINAL + 1))
      continue
    fi
    parent=${rel%/*}
    if [ "$parent" = "$rel" ]; then parent=.; fi
    if [ -z "${G_LIST[$parent]+x}" ]; then
      G_KEYS+=("$parent")
      G_BYTES[$parent]=0
    fi
    # The group's list holds indexes into P_ORDER, one per line: a name may
    # hold a newline itself.
    G_LIST[$parent]+="$index"$'\n'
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
  if [ -e "$target" ] || [ -L "$target" ]; then quarantine "$rel"; fi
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
  local record rest rel mtime
  sizes=()
  mtimes=()
  order=()
  [ -d "$1/files" ] || return 0
  while IFS= read -r -d '' record; do
    rest=${record#*|}
    rel=${rest#*|}
    order+=("$rel")
    sizes+=(["$rel"]=${record%%|*})
    mtime=${rest%%|*}
    mtimes+=(["$rel"]=${mtime%%.*})
  done < <(find "$1/files" -type f -printf '%s|%T@|%P\0' 2>>"$LOG")
}

# Reads the copy on the pool again: files were pulled, linked or moved.
reload_local() {
  load_tree "$DEST" L
}

# The journal of this run directory: what an earlier invocation copied here.
load_done() {
  local state size mtime rel
  [ -f "$DONE_TSV" ] || return 0
  while IFS=$'\t' read -r state size mtime rel; do
    unesc_into rel "$rel"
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
    '' | *[!0-9a-f]*) continue ;;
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

# ---- the unit list: what the shared storage holds, and in which order ----

# The units of the shared storage: its entries, and under Android, under
# Android/data and under Android/media the entries one level further down.
# The listings run one after the other because each one's stderr is read
# when it is done.
discover_units() {
  local entry child grandchild
  local -a top=() second=() third=()
  UNITS=()
  # /sdcard is a symlink on a phone, and find does not follow a path it was
  # given unless it ends in a slash (read on a Motorola edge 60: without the
  # slash the same command answers nothing, and the run stops).
  phone_find "$REMOTE_ROOT/" '-mindepth 1 -maxdepth 1 -print0'
  mapfile -d '' top <"$CHILD_OUT"
  note_refusals || listing_unwhole
  for entry in "${top[@]}"; do
    path_to_rel "$entry" || continue
    entry="$REL_OUT"
    if ! in_list "$entry" "${EXPAND_PARENTS[@]}"; then
      UNITS+=("$entry")
      continue
    fi
    phone_find "$REMOTE_ROOT/$entry" '-mindepth 1 -maxdepth 1 -print0'
    mapfile -d '' second <"$CHILD_OUT"
    note_refusals || listing_unwhole
    for child in "${second[@]}"; do
      path_to_rel "$child" "$entry" || continue
      child="$REL_OUT"
      if ! in_list "$child" "${EXPAND_PARENTS[@]}"; then
        UNITS+=("$child")
        continue
      fi
      phone_find "$REMOTE_ROOT/$child" '-mindepth 1 -maxdepth 1 -print0'
      mapfile -d '' third <"$CHILD_OUT"
      note_refusals || listing_unwhole
      for grandchild in "${third[@]}"; do
        path_to_rel "$grandchild" "$child" || continue
        UNITS+=("$REL_OUT")
      done
    done
  done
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
  Android/media/*) echo 10 ;;
  Android/obb/*) echo 11 ;;
  Android/data/*) echo 90 ;;
  Android) echo 91 ;;
  Android/*) echo 12 ;;
  *) echo 50 ;;
  esac
}

# Does a unit carry a name the caller gave? The units under Android/data and
# Android/media are one per app, so a name like "Android/data" has to cover
# every app's unit: a name is the unit itself and everything under it.
unit_under() {
  local unit="$1" name
  shift
  for name in "$@"; do
    if [ "$unit" = "$name" ] || [[ "$unit" == "$name/"* ]]; then return 0; fi
  done
  return 1
}

# Keeps the units the caller named, or all but the ones the caller skipped.
filter_units() {
  local unit
  local -a only=() skip=() kept=() discovered=("${UNITS[@]}")
  read -r -a only <<<"$ONLY_IN"
  read -r -a skip <<<"$SKIP_IN"
  for unit in "${UNITS[@]}"; do
    if [ "${#only[@]}" -gt 0 ]; then
      if unit_under "$unit" "${only[@]}"; then kept+=("$unit"); fi
    elif ! unit_under "$unit" "${skip[@]}"; then
      kept+=("$unit")
    fi
  done
  UNITS=("${kept[@]}")
  if [ "${#UNITS[@]}" -eq 0 ]; then
    die "no unit is left to copy: --only and --skip name none of the entries the phone has ($(printf '%s ' "${discovered[@]}"))"
  fi
}

sort_units() {
  local unit
  local -a discovered=("${UNITS[@]}")
  UNITS=()
  while read -r unit; do
    UNITS+=("$unit")
  done < <(for unit in "${discovered[@]}"; do
    printf '%s %s\n' "$(unit_rank "$unit")" "$unit"
  done | sort | cut -d' ' -f2-)
}

# ---- the passes ----

# Lists every unit as the phone sees it now. On the first pass of a real
# run it also creates the phone's (possibly empty) directories on the pool.
inventory_pass() {
  local pass="$1" unit out_dir entry start
  local dirs=() targets=()
  out_dir="$INV_ROOT/inventory-$pass"
  mkdir -p -- "$out_dir"
  INVENTORY_N=0
  P_SIZE=()
  P_MTIME=()
  P_UNIT=()
  P_UNSIZED=()
  P_ORDER=()
  U_FILES=()
  U_BYTES=()
  for unit in "${UNITS[@]}"; do
    phone_inventory "$unit" "$out_dir"
    if [ "$pass" = 1 ] && [ "$INVENTORY_ONLY" = 0 ]; then
      phone_find "$REMOTE_ROOT/$unit" '-type d -print0'
      mapfile -d '' dirs <"$CHILD_OUT"
      note_refusals || listing_noise "$unit"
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

# One row of a table, on the terminal and in the log.
table_row() { # unit, phone files, size, whole on the pool, not on the pool
  say "$(printf '%-44s %12s %12s %12s %12s' "${1:0:44}" "$2" "$3" "$4" "$5")"
}

print_unit_table() {
  table_row unit 'phone files' size 'whole' 'not copied'
  for unit in "${UNITS[@]}"; do
    table_row "$unit" "${U_FILES[$unit]:-0}" "$(bytes_human "${U_BYTES[$unit]:-0}")" "${U_GOOD[$unit]:--}" "${U_BAD[$unit]:--}"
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
    ro.build.version.release ro.build.version.sdk ro.build.version.security_patch ro.build.display.id ro.serialno; do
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
  local line apk package directory name status=0
  local apks=()
  [ -s "$META/packages-user.txt" ] || return 0
  mkdir -p -- "$APK_DIR"
  while read -r line; do
    case "$line" in
    package:*) ;;
    *) continue ;;
    esac
    apk=${line#package:}
    package=${apk##*=}
    apk=${apk%=*}
    directory=$(dirname -- "$apk")
    phone_find "$directory" "-maxdepth 1 -name $(sq '*.apk') -print0"
    mapfile -d '' apks <"$CHILD_OUT"
    [ "${#apks[@]}" -gt 0 ] || apks=("$apk")
    mkdir -p -- "$APK_DIR/$package"
    : >"$ONE_LOG"
    status=0
    run_watched "$APK_DIR/$package" "$ADB" -s "$SERIAL" pull -a "${apks[@]}" "$APK_DIR/$package/" || status=$?
    cat -- "$ONE_LOG" >>"$PULL_LOG" 2>/dev/null || true
    for name in "${apks[@]}"; do
      if [ -e "$APK_DIR/$package/${name##*/}" ]; then
        printf 'copied\t%s\t%s\n' "$package" "${name##*/}" >>"$APK_LIST"
      else
        APK_FAILURES=$((APK_FAILURES + 1))
        printf 'failed\t%s\t%s\n' "$package" "${name##*/}" >>"$APK_LIST"
      fi
    done
    [ "$status" -eq 0 ] || device_lost_check
    [ "$DEVICE_LOST" = 0 ] || break
  done <"$META/packages-user.txt"
}

# Every phone file against the pool: one row per file, and the files that are
# not there (or not whole) in unreached.txt with their reason.
write_verdict() {
  local rel size state seen
  N_GOOD=0
  N_BAD=0
  N_BAD_ACTIONABLE=0
  N_VANISHED=0
  : >"$VERDICT_TSV"
  : >"$UNREACHED_TXT"
  for seen in "${SEEN_ORDER[@]}"; do
    if [ -z "${P_SIZE[$seen]+x}" ]; then
      N_VANISHED=$((N_VANISHED + 1))
      esc_into SHOWN_PATH "$seen"
      printf 'vanished\t0\t0\t%s\n' "$SHOWN_PATH" >>"$VERDICT_TSV"
    fi
  done
  for rel in "${P_ORDER[@]}"; do
    size=${P_SIZE["$rel"]}
    state=${D_STATE[$rel]:-}
    if [ -z "$state" ] || [ "${D_SIZE[$rel]:-}" != "$size" ] || [ "${L_SIZE[$rel]:-}" != "$size" ]; then
      state=${TERM[$rel]:-failed}
      if [ "$state" = failed ] && [ -n "${L_SIZE[$rel]:-}" ]; then state=partial; fi
      N_BAD=$((N_BAD + 1))
      if [ "$state" != denied ] || ! is_app_private "$rel"; then N_BAD_ACTIONABLE=$((N_BAD_ACTIONABLE + 1)); fi
      U_BAD["${P_UNIT[$rel]}"]=$((${U_BAD[${P_UNIT[$rel]}]:-0} + 1))
      if [ -n "${L_SIZE[$rel]:-}" ]; then quarantine "$rel"; fi
      esc_into SHOWN_PATH "$rel"
      printf '%s\t%s\t%s\n' "$state" "$(size_of "$rel")" "$SHOWN_PATH" >>"$UNREACHED_TXT"
      printf '%s\t%s\t%s\t%s\n' "$state" "$(size_of "$rel")" "${P_MTIME[$rel]}" "$SHOWN_PATH" >>"$VERDICT_TSV"
      continue
    fi
    N_GOOD=$((N_GOOD + 1))
    U_GOOD["${P_UNIT[$rel]}"]=$((${U_GOOD[${P_UNIT[$rel]}]:-0} + 1))
    if [ "$state" = reused ]; then N_REUSED_TOTAL=$((N_REUSED_TOTAL + 1)); fi
    esc_into SHOWN_PATH "$rel"
    printf '%s\t%s\t%s\t%s\n' "$state" "$size" "${P_MTIME[$rel]}" "$SHOWN_PATH" >>"$VERDICT_TSV"
  done
}

# The size the phone names for a file, or ? when it would not say.
size_of() {
  if [ -n "${P_UNSIZED[$1]+x}" ]; then printf '?'; else printf '%s' "${P_SIZE[$1]}"; fi
}

# SHA256SUMS over files/. A file this run hard linked from the previous run
# takes its hash from that run's manifest: the bytes were not read again.
write_manifest() {
  local rel
  local batch=()
  local out="$DEST/SHA256SUMS.new"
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

# ---- records: what the phone keeps in tables, not in files ----
#
# The providers Android lets the adb shell read on many phones (name|uri).
# Read on a Motorola edge 60 with Android 17 on 2026-12-22: the first eight
# answered the shell; a phone that keeps one says so, and that is its rule.
RECORD_PROVIDERS=(
  'sms|content://sms'
  'mms|content://mms'
  'mms-parts|content://mms/part'
  'calls|content://call_log/calls'
  'contacts|content://com.android.contacts/contacts'
  'contacts-raw|content://com.android.contacts/raw_contacts'
  'contacts-data|content://com.android.contacts/data'
  'contact-groups|content://com.android.contacts/groups'
  'calendars|content://com.android.calendar/calendars'
  'calendar-events|content://com.android.calendar/events'
  'calendar-reminders|content://com.android.calendar/reminders'
  'calendar-attendees|content://com.android.calendar/attendees'
  'user-dictionary|content://user_dictionary'
)
RECORD_NAMESPACES=(global secure system)

# One command of the phone that reads a table, kept in the file named first.
# The phone is told to send a provider's errors with its answer, so that file
# is the whole of what it said. Returns the command's status. A phone that
# stopped answering ends the records of this run (RECORDS_NOTE); a command
# that failed for any other reason makes the phone be asked again whether it
# is still there (device_lost_check).
record_query() {
  local status=0
  phone_run "$1" "$CHILD_ERR" shell -T "$2" || status=$?
  if [ "$status" -eq 99 ]; then
    RECORDS_NOTE="the phone stopped answering while $3 was read"
    return 99
  fi
  if [ "$status" -ne 0 ]; then device_lost_check; fi
  return "$status"
}

# The rows of a file of the content command, which numbers them 0, 1, 2 ...
# A line starts a row when it carries the next number, so a line inside a
# value that looks like the start of a row is none. Prints how many lines
# start like a row, a space, and how many rows there are.
record_rows_in() {
  local any=0 total=0 number line re='^Row: ([0-9]{1,9}) '
  while IFS= read -r line; do
    case "$line" in
    "Row: "*) any=$((any + 1)) ;;
    *) continue ;;
    esac
    [[ $line =~ $re ]] || continue
    number=$((10#${BASH_REMATCH[1]}))
    if [ "$number" -eq "$total" ]; then total=$((total + 1)); fi
  done <"$1"
  printf '%s %s\n' "$any" "$total"
}

# The first line of a file that says something: the reason of a table the
# phone would not read.
record_reason() {
  local line
  while IFS= read -r line; do
    if [ -n "$line" ]; then
      printf '%s\n' "$line"
      return 0
    fi
  done <"$1"
  return 0
}

# True when a file holds nothing but the content command's own line for a
# table that has no row ("No result found.").
record_no_result() {
  local line found=0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    if [ "$line" != "No result found." ]; then return 1; fi
    found=1
  done <"$1"
  [ "$found" = 1 ]
}

# Counts, for record_keys, one name a row starts a pair with.
record_vote_count() {
  if [ -z "${RECORD_VOTES[$1]+x}" ]; then
    RECORD_VOTES["$1"]=1
    RECORD_ORDER_KEYS+=("$1")
  else
    RECORD_VOTES["$1"]=$((${RECORD_VOTES[$1]} + 1))
  fi
}

# One row for record_keys: every name that starts a pair after a comma in it
# is counted, so that a name inside one value loses against the columns. A
# line break inside a value counts as a comma, so the pairs on the next
# lines of the row are counted as well.
record_vote_row() {
  local body key part
  local -a parts=()
  local re='^Row: ([0-9]{1,9}) (.*)$'
  RECORD_ROWS_SEEN=$((RECORD_ROWS_SEEN + 1))
  [[ "$RECORD_ROW" =~ $re ]] || return 0
  body=${BASH_REMATCH[2]}
  body=${body//$'\n'/, }
  if [[ $body =~ ^([A-Za-z_][A-Za-z0-9_]*)= ]]; then record_vote_count "${BASH_REMATCH[1]}"; fi
  IFS=',' read -r -a parts <<<"${body#*=}"
  for part in "${parts[@]}"; do
    key=${part# }
    key=${key%%=*}
    [[ $part == \ * ]] || continue
    [[ $key =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
    [[ $part == " $key="* ]] || continue
    record_vote_count "$key"
  done
  return 0
}

# The columns of a table, read from the first rows of its file. The content
# command writes "Row: N key=value, key=value" with a value as it is, so a
# value may hold a comma, a line break or the shape of a pair. A name is a
# column when more than half of those rows start a pair with it. Prints them
# in the order of the first row.
record_keys() {
  local line key started=0
  local re='^Row: ([0-9]{1,9}) '
  RECORD_ROW=""
  RECORD_ROWS_SEEN=0
  RECORD_VOTES=()
  RECORD_ORDER_KEYS=()
  while IFS= read -r line; do
    if [[ $line =~ $re ]] && [ "$((10#${BASH_REMATCH[1]}))" -eq "$started" ]; then
      started=$((started + 1))
      [ "$RECORD_ROWS_SEEN" -lt 60 ] || break
      [ -z "$RECORD_ROW" ] || record_vote_row
      RECORD_ROW="$line"
    elif [ -n "$RECORD_ROW" ]; then
      RECORD_ROW+=$'\n'"$line"
    fi
  done <"$1"
  [ -z "$RECORD_ROW" ] || record_vote_row
  for key in "${RECORD_ORDER_KEYS[@]}"; do
    if [ "$((${RECORD_VOTES[$key]} * 2))" -gt "$RECORD_ROWS_SEEN" ]; then printf '%s\n' "$key"; fi
  done
  return 0
}

# The ids of a table's rows, in the phone's own order, from the answer to a
# query of the _id column alone: it holds no value but ids, so no line of it
# can look like anything else. Sets RECORD_ORDER (the ids) and RECORD_SEEN.
# Returns 1 when the answer is not rows numbered 0, 1, 2 ... with an id each,
# and says what it met in RECORD_IDS_WHY.
record_reference_ids() {
  local line number id
  local re='^Row: ([0-9]+) _id=([0-9]+)$'
  RECORD_ORDER=()
  RECORD_SEEN=()
  RECORD_IDS_WHY=""
  while IFS= read -r line || [ -n "$line" ]; do
    if ! [[ "$line" =~ $re ]]; then
      RECORD_IDS_WHY="a line of it is not a row: ${line:0:60}"
      return 1
    fi
    number=${BASH_REMATCH[1]}
    id=${BASH_REMATCH[2]}
    if [ "$number" != "${#RECORD_ORDER[@]}" ]; then
      RECORD_IDS_WHY="its row $number comes where the phone numbered ${#RECORD_ORDER[@]}"
      return 1
    fi
    if [ -n "${RECORD_SEEN[$id]+x}" ]; then
      RECORD_IDS_WHY="it names id $id twice"
      return 1
    fi
    RECORD_SEEN["$id"]=1
    RECORD_ORDER+=("$id")
  done <"$1"
  if [ "${#RECORD_ORDER[@]}" -eq 0 ]; then
    RECORD_IDS_WHY="it names no row"
    return 1
  fi
  return 0
}

# The command that reads every column of a table on the phone in one go.
# Before each answer the phone prints a line with this run's mark and the
# column's name; a value cannot hold that line.
record_columns_command() {
  local uri="$1" key
  local -a projections=()
  shift
  for key in "$@"; do projections+=("_id:$key"); done
  # shellcheck disable=SC2016
  printf 'for p in %s; do echo "%s $p"; content query --uri %s --projection "$p" 2>&1; done' "${projections[*]}" "$RECORD_MARK" "$(sq "$uri")"
}

# Is the line the start of the next row of a section (record_read_columns)?
# 0 when it is. 1 when it is part of the value before it: the content command
# writes a line break inside a value as it is, so a line inside a value can
# look like the start of a row; it is one only when it carries the number of
# the next row and the column of its section. 2 when it carries both and
# still cannot be a row of this table: at that number the table's ids name
# another row, or it is beyond the table's last row (a row that came while
# the table was read, or a line inside a value). Then ROW_WHY says which.
# Sets ROW_ID and ROW_REST.
record_row_starts() {
  local re='^Row: ([0-9]+) _id=([0-9]+), (.*)$'
  ROW_WHY=""
  [[ "$1" =~ $re ]] || return 1
  [ "${BASH_REMATCH[1]}" = "$3" ] || return 1
  [[ ${BASH_REMATCH[3]} == "$2="* ]] || return 1
  ROW_ID=${BASH_REMATCH[2]}
  ROW_REST=${BASH_REMATCH[3]}
  if [ "$3" -ge "${#RECORD_ORDER[@]}" ]; then
    ROW_WHY="beyond the table's last row (row $3 names id $ROW_ID)"
    return 2
  fi
  if [ "${RECORD_ORDER[$3]}" != "$ROW_ID" ]; then
    ROW_WHY="$3 names id $ROW_ID where the table's ids name ${RECORD_ORDER[$3]}"
    return 2
  fi
  return 0
}

# Ends the row a section of record_read_columns is reading.
record_keep_row() {
  if [ -n "$COLUMN_CURRENT" ]; then
    COLUMN_IDS+=("$COLUMN_CURRENT")
    COLUMN_VALUE["$COLUMN_CURRENT"]="$COLUMN_ROW_VALUE"
  fi
  COLUMN_CURRENT=""
}

# Ends the section of one column: what it read is joined to the rows of the
# table, in the order of its ids; a row a column does not have, or has and
# the ids did not, is counted (the table changed while it was read). A
# section without a row is a column not read, and so is one that met a line
# it could not place: such a column is left out whole rather than written
# with a value cut.
record_end_section() {
  local key="$1" id value missing=0
  record_keep_row
  if [ -n "$COLUMN_BROKEN" ]; then
    RECORD_NOT_READ+=("$key")
    RECORD_NOT_READ_WHY+=("$key: a line that looks like the start of a row $COLUMN_BROKEN: a line break inside a value, or the table changed while it was read")
    RECORD_BROKEN_N=$((RECORD_BROKEN_N + 1))
    return 0
  fi
  if [ "${#COLUMN_IDS[@]}" -eq 0 ]; then
    RECORD_NOT_READ+=("$key")
    RECORD_NOT_READ_WHY+=("$key: ${COLUMN_WORDS:-the phone answered no row}")
    return 0
  fi
  for id in "${COLUMN_IDS[@]}"; do
    if [ -z "${RECORD_SEEN[$id]+x}" ]; then RECORD_CHANGED=$((RECORD_CHANGED + 1)); fi
  done
  for id in "${RECORD_ORDER[@]}"; do
    if [ -z "${COLUMN_VALUE[$id]+x}" ]; then
      RECORD_CHANGED=$((RECORD_CHANGED + 1))
      missing=$((missing + 1))
    fi
  done
  if [ "$missing" -gt 0 ]; then RECORD_SHORT+=("$key $((${#RECORD_ORDER[@]} - missing)) of ${#RECORD_ORDER[@]}"); fi
  # A row the ids did not have is joined and printed after the table's rows.
  RECORD_JOIN_ORDER=("${RECORD_ORDER[@]}")
  RECORD_JOINED=()
  for id in "${RECORD_JOIN_ORDER[@]}"; do RECORD_JOINED["$id"]=1; done
  for id in "${COLUMN_IDS[@]}"; do
    if [ -z "${RECORD_JOINED[$id]+x}" ]; then
      RECORD_JOINED["$id"]=1
      RECORD_JOIN_ORDER+=("$id")
      RECORD_ORDER+=("$id")
    fi
  done
  for id in "${RECORD_JOIN_ORDER[@]}"; do
    value=${COLUMN_VALUE[$id]-}
    RECORD_LINE["$id"]+=$'\t'
    case "$value" in
    *\\* | *$'\n'* | *$'\t'*)
      esc_into RECORD_ESCAPED "$value"
      RECORD_LINE["$id"]+="$RECORD_ESCAPED"
      ;;
    *) RECORD_LINE["$id"]+="$value" ;;
    esac
  done
  RECORD_READ+=("$key")
  return 0
}

# Reads the phone's answer to record_columns_command (the file named first)
# for the columns named after it. Each column is a section of rows "Row: N
# _id=<id>, <column>=<value>", and a value runs to the end of its row: a
# line that is not the start of the next row is part of the value before it.
record_read_columns() {
  local file="$1" line section="" expected status
  local -a wanted=()
  shift
  wanted=("$@")
  RECORD_READ=() RECORD_NOT_READ=() RECORD_NOT_READ_WHY=()
  RECORD_LINE=() RECORD_SHORT=()
  RECORD_CHANGED=0
  RECORD_BROKEN_N=0
  COLUMN_CURRENT="" COLUMN_ROW_VALUE="" COLUMN_WORDS="" COLUMN_BROKEN=""
  COLUMN_IDS=()
  COLUMN_VALUE=()
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
    "$RECORD_MARK "*)
      [ -z "$section" ] || record_end_section "$section"
      section=${line#"$RECORD_MARK "}
      section=${section#_id:}
      expected=0
      COLUMN_CURRENT="" COLUMN_ROW_VALUE="" COLUMN_WORDS="" COLUMN_BROKEN=""
      COLUMN_IDS=()
      COLUMN_VALUE=()
      continue
      ;;
    esac
    [ -n "$section" ] || continue
    [ -z "$COLUMN_BROKEN" ] || continue
    status=0
    record_row_starts "$line" "$section" "$expected" || status=$?
    case "$status" in
    0)
      record_keep_row
      COLUMN_CURRENT="$ROW_ID"
      COLUMN_ROW_VALUE=${ROW_REST#"$section="}
      expected=$((expected + 1))
      ;;
    1)
      if [ -n "$COLUMN_CURRENT" ]; then
        COLUMN_ROW_VALUE+=$'\n'"$line"
      elif [ -n "$line" ] && [ -z "$COLUMN_WORDS" ]; then
        COLUMN_WORDS=$line
      fi
      ;;
    *)
      record_keep_row
      COLUMN_BROKEN="$ROW_WHY"
      say "  a line that looks like the start of a row $COLUMN_BROKEN: the column $section is left out"
      ;;
    esac
  done <"$file"
  [ -z "$section" ] || record_end_section "$section"
  # A column whose section never came: the answer ended before it.
  for section in "${wanted[@]}"; do
    if ! in_list "$section" "${RECORD_READ[@]}" && ! in_list "$section" "${RECORD_NOT_READ[@]}"; then
      RECORD_NOT_READ+=("$section")
      RECORD_NOT_READ_WHY+=("$section: the phone's answer ended before this column")
    fi
  done
  return 0
}

# One table's line in _meta/records.tsv, and the run's counts.
record_state_line() {
  local state="$1" rows="$2" read_columns="$3" not_read="$4" name="$5" note="${6:-}"
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$state" "$rows" "$read_columns" "$not_read" "$name" "$note" >>"$RECORDS_LIST"
  case "$state" in
  read | partial)
    RECORD_TABLES=$((RECORD_TABLES + 1))
    RECORD_ROWS=$((RECORD_ROWS + rows))
    RECORD_COLUMNS=$((RECORD_COLUMNS + read_columns))
    ;;
  empty) RECORD_EMPTY=$((RECORD_EMPTY + 1)) ;;
  unreadable) RECORD_UNREADABLE=$((RECORD_UNREADABLE + 1)) ;;
  esac
}

# Reads one table: its whole answer (<name>.txt), the ids of its rows, and
# then every column on its own; writes <name>.tsv and the table's line in
# _meta/records.tsv. A table whose rows came or went in between (a message
# that arrived), whose ids did not come as rows, or in which a line of a
# column's answer could not be placed, is read again from its whole answer,
# and stays not whole when it still is: a table that changed, a column not
# read. What the phone answered then is kept beside the list, in _meta/.
# The answer of a table that turned out empty or kept from adb stays out of
# records/: the line of the list says what the phone said.
record_provider() {
  local name="$1" uri="$2" status=0 rows=0 any=0 key state reason attempt again shown_rows
  local note notes_text whole_short=0
  local -a keys=() columns=() notes=()
  RECORD_READ=() RECORD_NOT_READ=() RECORD_NOT_READ_WHY=()
  RECORD_ORDER=()
  attempt=0
  RECORD_IDS_WHY=""
  while :; do
    attempt=$((attempt + 1))
    whole_short=0
    status=0
    : >"$RECORD_ANSWER_FILE"
    record_query "$RECORD_ANSWER_FILE" "content query --uri $(sq "$uri") 2>&1" "$name" || status=$?
    [ -z "$RECORDS_NOTE" ] || return 0
    if [ "$DEVICE_LOST" != 0 ]; then
      RECORDS_NOTE="the phone went away while $name was read"
      return 0
    fi
    read -r any rows < <(record_rows_in "$RECORD_ANSWER_FILE")
    if [ "$any" -eq 0 ]; then
      reason="$(record_reason "$RECORD_ANSWER_FILE")"
      if [ "$status" -eq 0 ] && record_no_result "$RECORD_ANSWER_FILE"; then reason=""; fi
      if [ -n "$reason" ] || [ "$status" -ne 0 ]; then
        [ -n "$reason" ] || reason="$(record_reason "$CHILD_ERR")"
        record_state_line unreadable 0 0 - "$name" "${reason:-adb said nothing (exit code $status)}"
      else
        record_state_line empty 0 0 - "$name" ""
      fi
      return 0
    fi
    record_keys "$RECORD_ANSWER_FILE" >"$RECORD_KEYS_FILE"
    mapfile -t keys <"$RECORD_KEYS_FILE"
    if ! in_list _id "${keys[@]}" || [ "${#keys[@]}" -lt 2 ]; then
      mv -- "$RECORD_ANSWER_FILE" "$RECORDS_DIR/$name.txt" || die "cannot keep the answer of $name: $RECORDS_DIR/$name.txt"
      record_state_line partial "$rows" 0 - "$name" "the rows of its whole answer name no _id with a second column, so only $name.txt is there"
      RECORD_NOT_READ_N=$((RECORD_NOT_READ_N + 1))
      return 0
    fi
    columns=()
    for key in "${keys[@]}"; do
      if [ "$key" != _id ]; then columns+=("$key"); fi
    done
    status=0
    : >"$RECORD_IDS_FILE"
    record_query "$RECORD_IDS_FILE" "content query --uri $(sq "$uri") --projection _id 2>&1" "$name" || status=$?
    [ -z "$RECORDS_NOTE" ] || return 0
    if [ "$DEVICE_LOST" != 0 ]; then
      RECORDS_NOTE="the phone went away while $name was read"
      return 0
    fi
    RECORD_CHANGED=0
    RECORD_BROKEN_N=0
    if record_reference_ids "$RECORD_IDS_FILE"; then
      status=0
      : >"$RECORD_COLUMNS_FILE"
      record_query "$RECORD_COLUMNS_FILE" "$(record_columns_command "$uri" "${columns[@]}")" "$name" || status=$?
      [ -z "$RECORDS_NOTE" ] || return 0
      if [ "$DEVICE_LOST" != 0 ]; then
        RECORDS_NOTE="the phone went away while $name was read"
        return 0
      fi
      record_read_columns "$RECORD_COLUMNS_FILE" "${columns[@]}"
      # Fewer rows in the whole answer than the table has: a row came between
      # the two, or the phone ended that answer early, so it is not the
      # table just read.
      if [ "$rows" -lt "${#RECORD_ORDER[@]}" ]; then
        RECORD_CHANGED=$((RECORD_CHANGED + 1))
        whole_short=1
      fi
    else
      RECORD_CHANGED=0
      RECORD_BROKEN_N=0
    fi
    again=0
    if [ "$RECORD_CHANGED" -gt 0 ] || [ "$RECORD_BROKEN_N" -gt 0 ] || [ -n "$RECORD_IDS_WHY" ]; then again=1; fi
    if [ "$again" = 1 ] && [ "$attempt" -lt 2 ]; then
      say "  $name: ${RECORD_IDS_WHY:-its rows came or went while its columns were read, or a value looks like the start of a row}; the table is read again"
      RECORD_IDS_WHY=""
      continue
    fi
    break
  done
  mv -- "$RECORD_ANSWER_FILE" "$RECORDS_DIR/$name.txt" || die "cannot keep the answer of $name: $RECORDS_DIR/$name.txt"
  state="read"
  notes=()
  shown_rows=${#RECORD_ORDER[@]}
  if [ -n "$RECORD_IDS_WHY" ]; then
    # Without the ids of its rows no column can be joined to them.
    state=partial
    shown_rows=$rows
    reason="$(record_reason "$CHILD_ERR")"
    notes+=("the phone's answer on the ids of its rows cannot be read: $RECORD_IDS_WHY${reason:+ (adb said: $reason)}")
    cp -- "$RECORD_IDS_FILE" "$META/records-$name-ids-$RUN_ID.txt" || die "cannot keep the ids answer of $name in $META"
    RECORD_NOIDS_N=$((RECORD_NOIDS_N + 1))
  else
    {
      printf '_id'
      for key in "${RECORD_READ[@]}"; do printf '\t%s' "$key"; done
      printf '\n'
      for id in "${RECORD_ORDER[@]}"; do printf '%s%s\n' "$id" "${RECORD_LINE[$id]-}"; done
    } >"$RECORDS_DIR/$name.tsv"
    if [ "${#RECORD_NOT_READ[@]}" -gt 0 ]; then
      state=partial
      notes+=("column(s) the phone would not read: ${RECORD_NOT_READ_WHY[*]}")
    fi
    if [ "$RECORD_CHANGED" -gt 0 ]; then
      state=partial
      notes+=("rows came or went while its columns were read (${#RECORD_ORDER[@]} joined)")
      if [ "$whole_short" = 1 ]; then notes+=("the phone's whole answer held $rows of ${#RECORD_ORDER[@]} rows (records/$name.txt)"); fi
      if [ "${#RECORD_SHORT[@]}" -gt 0 ]; then notes+=("column(s) that held fewer rows than the table: ${RECORD_SHORT[*]}"); fi
    fi
    if [ "${#RECORD_READ[@]}" -eq 0 ]; then notes+=("no column was read, so the file holds the ids of its rows and no value"); fi
    RECORD_NOT_READ_N=$((RECORD_NOT_READ_N + ${#RECORD_NOT_READ[@]}))
    if [ "$RECORD_CHANGED" -gt 0 ]; then RECORD_CHANGED_N=$((RECORD_CHANGED_N + 1)); fi
    if [ "$state" != read ]; then
      cp -- "$RECORD_COLUMNS_FILE" "$META/records-$name-columns-$RUN_ID.txt" || die "cannot keep the columns answer of $name in $META"
    fi
  fi
  notes_text=""
  for note in "${notes[@]}"; do notes_text="${notes_text:+$notes_text; }$note"; done
  record_state_line "$state" "$shown_rows" "${#RECORD_READ[@]}" "${#RECORD_NOT_READ[@]}" "$name" "$notes_text"
  return 0
}

# The records of a run: the tables of the phone that are not files, and its
# settings lists. A table Android keeps from adb is said and does not fail
# the run (the phone's rule, as for an app's own directory). A column the
# phone would not read, rows that came or went, ids that did not come, or a
# phone that stopped answering make the run not clean.
export_records() {
  local entry name uri namespace status=0 earlier
  mkdir -p -- "$RECORDS_DIR"
  # What an earlier run of this date left is kept aside: a table this run
  # cannot read must not show the rows of that one as if they were read now.
  if [ -n "$(ls -A -- "$RECORDS_DIR" 2>/dev/null)" ]; then
    earlier="$META/records-before-$RUN_ID"
    mv -- "$RECORDS_DIR" "$earlier" || die "cannot move the records of the earlier run aside: $RECORDS_DIR"
    mkdir -p -- "$RECORDS_DIR"
  fi
  : >"$RECORDS_LIST"
  for entry in "${RECORD_PROVIDERS[@]}"; do
    name=${entry%%|*}
    uri=${entry#*|}
    record_provider "$name" "$uri"
    [ -z "$RECORDS_NOTE" ] || break
  done
  if [ -z "$RECORDS_NOTE" ]; then
    for namespace in "${RECORD_NAMESPACES[@]}"; do
      status=0
      record_query "$RECORDS_DIR/settings-$namespace.txt" "settings list $namespace 2>&1" "the $namespace settings" || status=$?
      if [ -n "$RECORDS_NOTE" ]; then break; fi
      if [ "$DEVICE_LOST" != 0 ]; then
        RECORDS_NOTE="the phone went away while the $namespace settings were read"
        break
      fi
    done
  fi
  if [ -n "$RECORDS_NOTE" ]; then
    say "  WARNING: the records are not whole: $RECORDS_NOTE. Run the same command again."
  fi
  records_manifest
}

# SHA256SUMS over records/, with paths as seen from the run directory.
records_manifest() {
  local -a files=()
  local path
  [ "$HASH" = 1 ] || return 0
  for path in "$RECORDS_DIR"/*; do
    [ -f "$path" ] || continue
    files+=("records/${path##*/}")
  done
  if [ "${#files[@]}" -gt 0 ]; then
    (cd -- "$DEST" && sha256sum -- "${files[@]}") >"$RECORDS_DIR/SHA256SUMS"
  fi
}

# ---- the document beside the copy ----
#
# Each function below writes Markdown: backticks inside single quotes on
# purpose. A directive in front of each one, not one for the file, because the
# nix app puts commands in front of this script, which ends a file-wide one.

# shellcheck disable=SC2016
readme_header() {
  local status="$1" market model device
  {
    printf '# Phone backup: %s, %s\n\n' "$NAME" "$(basename -- "$DEST")"
    printf 'Made by `scripts/phone-backup.sh` (SystemNix) on %s, started %s (%s). The phone was only read.\n' "$(hostname)" "$STARTED_LOCAL" "$STARTED_UTC"
    if [ "$status" != INTERRUPTED ]; then
      market="$(phone_prop ro.product.marketname)"
      model="$(phone_prop ro.product.model)"
      if [ -n "$market" ] && [ "$market" != "$model" ]; then device="$market ($model)"; else device="$model"; fi
      printf -- '- Device: %s, Android %s (SDK %s), build %s, serial %s\n' "$device" "$(phone_prop ro.build.version.release)" "$(phone_prop ro.build.version.sdk)" "$(phone_prop ro.build.display.id)" "$SERIAL"
    fi
    printf -- '- Status: %s\n\n' "$status"
  } >>"$README"
}

# shellcheck disable=SC2016
readme_counts_table() {
  cat >>"$README" <<'TEXT'
## What this is

`files/` is a plain copy of the phone's shared storage (`/sdcard`): every file the adb shell could read, in its place. `records/` holds what the phone keeps in tables, not in files (SMS, the call log, contacts, the calendar), as far as Android lets the adb shell read it. `_meta/` holds the phone's facts and this run's evidence. `copied` includes what an interrupted earlier run of the same date had already copied whole: its journal is `_meta/done.tsv`.

TEXT
  {
    printf '%s\n' '| What | Count |'
    printf '%s\n' '| --- | --- |'
    printf '| files on the phone at the end of the run | %s (%s) |\n' "${#P_ORDER[@]}" "$(bytes_human "$(listing_total)")"
    printf '| on the pool and whole | %s |\n' "$N_GOOD"
    if [ -n "$PREV" ]; then
      printf '| of which hard links to the run of %s (same size and mtime as the phone lists; not read again; editing one changes both) | %s |\n' "$(basename -- "$PREV")" "$N_REUSED_TOTAL"
    fi
    printf '| not on the pool | %s |\n' "$N_BAD"
    printf '| vanished from the phone while the run was going | %s |\n' "$N_VANISHED"
    printf '| on the pool but no longer on the phone (kept; `_meta/extra.txt`) | %s |\n' "$N_EXTRA"
    printf '| replaced or partial files kept in `_transfer-artifacts/%s/` (nothing here deletes) | %s |\n' "$RUN_ID" "$QUARANTINED"
    printf '| paths Android would not let adb list, under Android/data or Android/obb | %s |\n' "$UNREADABLE_APP"
    printf '| paths Android would not let adb list, anywhere else | %s |\n' "$UNREADABLE_OTHER"
    printf '| lines of a listing that did not parse | %s |\n' "$INVENTORY_BAD"
    printf '| other messages of the phone while it was listed (`_meta/inventory-errors.log`) | %s |\n\n' "$INVENTORY_NOISE"
  } >>"$README"
}

# shellcheck disable=SC2016
readme_units_table() {
  local unit
  {
    printf '%s\n\n' '## Units'
    printf '%s\n' '| Unit (a path under the shared storage) | Files on the phone | Size | Whole on the pool | Not on the pool |'
    printf '%s\n' '| --- | --- | --- | --- | --- |'
    for unit in "${UNITS[@]}"; do
      printf '| `%s` | %s | %s | %s | %s |\n' "${unit//|/\\|}" "${U_FILES[$unit]:-0}" "$(bytes_human "${U_BYTES[$unit]:-0}")" "${U_GOOD[$unit]:--}" "${U_BAD[$unit]:--}"
    done
    printf '| all | %s | %s | %s | %s |\n\n' "${#P_ORDER[@]}" "$(bytes_human "$(listing_total)")" "$N_GOOD" "$N_BAD"
  } >>"$README"
}

# Every file that is not on the pool, with the reason; at most 300 rows.
# shellcheck disable=SC2016
readme_unreached_table() {
  local state size rel message shown=0
  if [ "$N_BAD" -eq 0 ]; then
    printf '%s\n\n' '## Files not on the pool' 'None.' >>"$README"
    return 0
  fi
  {
    printf '%s\n\n' '## Files not on the pool'
    printf '%s\n' '| State | Size | File | Why |'
    printf '%s\n' '| --- | --- | --- | --- |'
  } >>"$README"
  while IFS=$'\t' read -r state size rel; do
    shown=$((shown + 1))
    if [ "$shown" -gt 300 ]; then break; fi
    message="${FAIL_MSG[$rel]:-}"
    if [ "$state" = denied ] && is_app_private "$rel"; then message="Android keeps an app's own directory from adb; ${message}"; fi
    printf '| %s | %s | `%s` | %s |\n' "$state" "$size" "${rel//|/\\|}" "${message//|/\\|}" >>"$README"
  done <"$UNREACHED_TXT"
  if [ "$N_BAD" -gt 300 ]; then
    printf '| ... | | %s more in `_meta/unreached.txt` |\n' "$((N_BAD - 300))" >>"$README"
  fi
  printf '\n' >>"$README"
}

# The tables of the phone that were read, one row of the README per table, or
# why none was.
# shellcheck disable=SC2016
readme_records() {
  local state rows read_columns not_read name note
  if [ "$RECORDS" != 1 ]; then
    {
      printf '%s\n\n' '## Records read through Android'"'"'s providers'
      printf '%s\n\n' 'This run was started with `--no-records`, so it read none of the tables the phone keeps (SMS, the call log, contacts, the calendar).'
    } >>"$README"
    return 0
  fi
  cat >>"$README" <<'TEXT'
## Records read through Android's providers

`records/` holds what the phone keeps in tables, not in files, as far as Android lets the adb shell read it: SMS, MMS, the call log, contacts, the calendar, the user's dictionary. `<table>.txt` is the phone's whole answer to one query, as it came. `<table>.tsv` holds the same rows one per line, `_id` first: every column was read on its own, so no comma or line break inside a value can cut one; a tab, a line break and a backslash inside a value are written `\t`, `\n` and `\\`, and the text of a value is the phone's own (a NULL value prints `NULL` and a blob `BLOB`: the content command's words, not this tool's). The rows of a TSV are in the order of the table's own ids, which are read once more on their own. A line inside a value that looks like the start of the next row (`Row: N _id=...`) stays in its value. A column that met a line it could not place, or a row the table did not have a moment before, is left out whole and named above, and the phone's answers to that table are kept in `_meta/records-<table>-*-<run>.txt`. An empty field is a row the column did not have: its row came or went while the column was read, or the phone's answer to that column ended early. The table's line above says how many rows the whole answer and such a column held, and `<table>.txt` is the whole answer as it came, an error text of the phone included. `records/settings-global.txt`, `settings-secure.txt` and `settings-system.txt` are the phone's settings lists. `records/SHA256SUMS` covers them all (`sha256sum -c records/SHA256SUMS` from this directory); the same is in `_meta/records.tsv`.

| Table | Rows | Columns read | State | Why |
| --- | --- | --- | --- | --- |

TEXT
  if [ ! -s "$RECORDS_LIST" ]; then
    printf '%s\n\n' '| none | | | | this run read no table |' >>"$README"
    return 0
  fi
  while IFS=$'\t' read -r state rows read_columns not_read name note; do
    if [ "$not_read" != - ] && [ "$not_read" != 0 ]; then read_columns="$read_columns of $((read_columns + not_read))"; fi
    printf '| `%s` | %s | %s | %s | %s |\n' "$name" "$rows" "$read_columns" "$state" "${note//|/\\|}" >>"$README"
  done <"$RECORDS_LIST"
  printf '%s\n\n' "The attachments of MMS are files in the private storage of the telephony app and are not here. A table that is empty, that this phone does not have, or that it keeps from adb, says so above: that is Android's rule, not a gap of this run. A column that met a line it could not place is left out whole and named above, like one the phone would not read. A column that was not read, or rows that came or went while they were read, made this run end with exit code 2." >>"$README"
  return 0
}

# The document beside the copy: what it is, what was checked, how to restore,
# and what a copy made this way cannot hold.
write_readme() {
  local status="$1" why="${2:-}"
  readme_header "$status"
  if [ "$status" = INTERRUPTED ]; then
    printf 'The run stopped before its checks because %s.\n' "$why" >>"$README"
    cat >>"$README" <<'TEXT'
What was copied is in `files/`, and `_meta/done.tsv` names every file of it
that arrived whole. Run the tool again (the same directory is the default for
this date) to resume: a file the journal holds is left alone, the rest is
copied.
TEXT
    return 0
  fi
  readme_counts_table
  readme_units_table
  cat >>"$README" <<'TEXT'
## How this was checked

- The phone was listed before and after the copy: the path, size and mtime of every regular file (`_meta/inventory-1/`, `_meta/inventory-2/`).
- `_meta/verdict.tsv` holds one row per phone file: its state, size, mtime and path. A `copied` or `reused` file is on the pool with the size the phone names. `reused` means a hard link to the previous run's copy: same size and mtime as the phone lists, and its bytes were not read again.
- `SHA256SUMS` covers every file under `files/`. From this directory, `sha256sum -c SHA256SUMS` re-checks the copy at any time.
- `_meta/unreached.txt` lists every file that is not on the pool with its state. `denied`: the phone refused to read it. `stalled`: the transfer stopped writing and was stopped. `partial`: what arrived is not the size the phone names (it is kept under `_transfer-artifacts/`). `failed`: anything else; `_meta/pull-*.log` holds adb's words. A `?` as the size: the phone named the file but would not say how big it is.
- `_meta/unlistable.txt` lists the paths the phone would not let adb enter; what they hold is not known here.

## Kept from adb by Android

Files and paths under `Android/data` and `Android/obb` that are not in this copy are an app's own external storage, which Android keeps from adb whatever this script does. They do not fail the run, and they are listed above and in `_meta/unlistable.txt`. A path anywhere else that is missing is a real gap and ends the run with exit code 2.

TEXT
  readme_records
  readme_unreached_table
  cat >>"$README" <<'TEXT'
## Restore

- Files: `adb push files/<unit> /sdcard/<unit>` puts a unit back where it was, or copy the tree from any computer that can read this disk.
- Apps: `_meta/packages-user.txt` names every user app with the APK it was installed from; `_meta/packages-all.txt` the system apps too; `_meta/dumpsys-package.txt` has versions, install times and permissions.

## Not part of a copy made this way

| Data | Where it lives | What covers it |
| --- | --- | --- |
| app-private data (settings, and the databases of apps that keep them inside) | `/data/user/0`, `/data/data` | nothing without root |
| SMS, MMS, the call log, contacts and the calendar in a form an app imports again | the phone's providers; `records/` holds their rows as text | export on the phone (for example "SMS Backup & Restore" to XML, a VCF for the contacts, an ICS for the calendar); the files land in the shared storage and the next run copies them |
| the attachments of MMS | the private storage of the telephony app | nothing without root |
| Signal | a local backup under `Android/media/org.thoughtcrime.securesms`, encrypted with its passphrase | Signal: Settings, Chats, Chat backups, then keep the passphrase |
| WhatsApp | `Android/media/com.whatsapp`, as fresh as the phone's last local backup | WhatsApp: Settings, Chats, Chat backup, Back up now, then run this again |
| photos and videos already uploaded | Immich on the pool | the Immich app on the phone |
| everything Google holds | Google's servers | Google Takeout |
| the APKs themselves | the phone | run again with `--apks` |

## Run it again

    nix run .#phone-backup -- --name <the phone's directory name>

Each run gets its own dated directory. A file the phone still lists with the same size and mtime is a hard link to the run before, so the second run costs only what changed.

TEXT
}

# ---- the end of a run ----

list_extras() {
  local rel
  N_EXTRA=0
  : >"$EXTRA_TXT"
  for rel in "${L_ORDER[@]}"; do
    if [ -z "${P_SIZE[$rel]+x}" ]; then
      N_EXTRA=$((N_EXTRA + 1))
      esc_into SHOWN_PATH "$rel"
      printf '%s\t%s\n' "${L_SIZE[$rel]}" "$SHOWN_PATH" >>"$EXTRA_TXT"
    fi
  done
}

# The verdicts after the last pull: quarantine what is not whole, list what
# is extra, hash what is, write the README, and exit with the run's code.
finish() {
  local status="CLEAN" code=0 duration reason
  local -a reasons=()
  write_verdict
  reload_local
  list_extras
  if [ "$HASH" = 1 ]; then write_manifest; fi
  print_unit_table
  if [ "$N_BAD_ACTIONABLE" -gt 0 ] || [ "$INVENTORY_BAD" -gt 0 ] || [ "$INVENTORY_NOISE" -gt 0 ] || [ "$UNREADABLE_OTHER" -gt 0 ] || [ "$APK_FAILURES" -gt 0 ]; then
    status=PARTIAL
    code=2
  fi
  if [ "$N_BAD_ACTIONABLE" -gt 0 ]; then reasons+=("$N_BAD_ACTIONABLE file(s) are not on the pool (_meta/unreached.txt says which and why)"); fi
  if [ "$UNREADABLE_OTHER" -gt 0 ]; then reasons+=("$UNREADABLE_OTHER path(s) outside Android/data and Android/obb were kept from adb while listing (_meta/unlistable.txt)"); fi
  if [ "$INVENTORY_BAD" -gt 0 ]; then reasons+=("$INVENTORY_BAD line(s) of a listing did not parse"); fi
  if [ "$INVENTORY_NOISE" -gt 0 ]; then reasons+=("$INVENTORY_NOISE message(s) of the phone while it was listed are not understood (_meta/inventory-errors.log)"); fi
  if [ "$APK_FAILURES" -gt 0 ]; then reasons+=("$APK_FAILURES APK(s) of the user apps were not copied (_meta/apks.tsv)"); fi
  if [ "$RECORD_NOT_READ_N" -gt 0 ] || [ "$RECORD_CHANGED_N" -gt 0 ] || [ -n "$RECORDS_NOTE" ]; then
    status=PARTIAL
    code=2
  fi
  if [ "$RECORD_NOIDS_N" -gt 0 ]; then
    status=PARTIAL
    code=2
  fi
  if [ "$RECORD_NOT_READ_N" -gt 0 ]; then reasons+=("$RECORD_NOT_READ_N column(s) of the records were not read (_meta/records.tsv says which tables)"); fi
  if [ "$RECORD_NOIDS_N" -gt 0 ]; then reasons+=("$RECORD_NOIDS_N table(s) of the records named no rows that could be read by their ids (_meta/records.tsv says which)"); fi
  if [ "$RECORD_CHANGED_N" -gt 0 ]; then reasons+=("$RECORD_CHANGED_N table(s) of the records changed while they were read; run again (_meta/records.tsv)"); fi
  if [ -n "$RECORDS_NOTE" ]; then reasons+=("records: $RECORDS_NOTE; run the same command again"); fi
  write_readme "$status"
  duration=$((SECONDS - START_SECONDS))
  say ""
  say "$status: ${#P_ORDER[@]} files ($(bytes_human "$(listing_total)")) on the phone, $N_GOOD on the pool in $DEST/files, each compared with the phone by size ($duration s)"
  if [ "$N_REUSED_TOTAL" -gt 0 ]; then
    say "  $N_REUSED_TOTAL of them are hard links to the run of $(basename -- "$PREV")"
  fi
  if [ "$QUARANTINED" -gt 0 ]; then
    say "  $QUARANTINED replaced or partial file(s) kept in $QUARANTINE"
  fi
  if [ "$N_EXTRA" -gt 0 ]; then
    say "  $N_EXTRA file(s) are on the pool but no longer on the phone (kept; _meta/extra.txt)"
  fi
  if [ "$N_VANISHED" -gt 0 ]; then
    say "  $N_VANISHED file(s) vanished from the phone while the run was going"
  fi
  if [ "$UNREADABLE_APP" -gt 0 ]; then
    say "  $UNREADABLE_APP path(s) under Android/data or Android/obb were kept from adb by Android (README, \"Kept from adb by Android\")"
  fi
  if [ "$RECORDS" = 1 ]; then
    if [ "$RECORD_TABLES" -gt 0 ]; then
      say "  records: $RECORD_TABLES table(s) of the phone read, $RECORD_ROWS row(s) in records/ ($RECORD_COLUMNS column(s))"
    fi
    if [ "$RECORD_EMPTY" -gt 0 ] || [ "$RECORD_UNREADABLE" -gt 0 ]; then
      say "  $RECORD_EMPTY table(s) of the phone were empty and $RECORD_UNREADABLE were kept from adb by Android (README, \"Records read through Android's providers\")"
    fi
  fi
  if [ "$N_BAD" -gt "$N_BAD_ACTIONABLE" ]; then
    say "  $((N_BAD - N_BAD_ACTIONABLE)) file(s) under Android/data or Android/obb were refused to adb (listed in _meta/unreached.txt)"
  fi
  for reason in "${reasons[@]}"; do
    say "  not whole: $reason"
  done
  say "README: $README"
  say "log: $LOG"
  exit "$code"
}

# The end of a run that stopped early: what arrived is described and journaled,
# nothing is judged. Exit 1 for a phone that went away, 130 for a signal.
finish_stopped() {
  reload_local
  write_readme INTERRUPTED "$1"
  say ""
  say "STOPPED: $1 after ${#L_ORDER[@]} file(s) were put on the pool. Nothing was lost: run the same command again to resume (this directory stays the default for today)."
  say "README: $README"
  exit "$2"
}

# Ctrl-C, a closed terminal or a stop: the pull in flight is ended and what
# arrived is described, as for a phone that went away. Invoked by the traps
# above, which shellcheck does not count as a call.
# shellcheck disable=SC2329
interrupted_by_signal() {
  trap - INT TERM HUP
  if [ -n "$WATCH_PID" ]; then
    kill "$WATCH_PID" 2>/dev/null || true
    wait "$WATCH_PID" 2>/dev/null || true
    WATCH_PID=""
  fi
  if [ -n "$META" ] && [ -d "$META" ]; then
    finish_stopped "the run was stopped ($1)" 130
  fi
  exit 130
}

# ---- before anything is copied ----

# The hardware serial a transport's phone names, or nothing (a phone that is
# not ready answers nothing).
phone_serial_of() {
  "$ADB" -s "$1" shell -T getprop ro.serialno </dev/null 2>>"$LOG" 3>&- | tr -d '\r' || true
}

# Several lines of adb's listing, and one phone: with its wireless debugging
# on, a phone on the cable is listed twice, once per transport (read on a
# Motorola edge 60), and without a word the run would stop at "several
# phones". Every transport has to be ready and to name the same hardware
# serial; then the cable's transport is the one used (SERIAL and
# DEVICE_STATE are set). Returns 1 when it is not one phone.
one_phone_on_transports() {
  local serial state rest hardware seen="" cable=""
  while read -r serial state rest; do
    case "$serial" in
    '' | 'List' | '*') continue ;;
    esac
    [ "$state" = device ] || return 1
    hardware=$(phone_serial_of "$serial")
    [ -n "$hardware" ] || return 1
    if [ -z "$seen" ]; then
      seen="$hardware"
    elif [ "$seen" != "$hardware" ]; then
      return 1
    fi
    case "$rest" in
    *usb:*) [ -n "$cable" ] || cable="$serial" ;;
    esac
  done <<<"$1"
  [ -n "$cable" ] || return 1
  SERIAL="$cable"
  DEVICE_STATE=device
  say "one phone on several transports (cable and Wi-Fi): the cable's is used"
}

# Finds the phone and makes sure adb may talk to it.
select_device() {
  local listing serial state found=0
  DEVICE_STATE=""
  listing="$("$ADB" devices -l 2>>"$LOG" | tr -d '\r')" || true
  while read -r serial state _; do
    case "$serial" in
    '' | 'List' | '*') continue ;;
    esac
    found=$((found + 1))
    if [ -z "$SERIAL" ] || [ "$serial" = "$SERIAL" ]; then
      SERIAL="$serial"
      DEVICE_STATE="$state"
    fi
  done <<<"$listing"
  if [ -z "$DEVICE_STATE" ]; then
    if [ -n "${SERIAL_GIVEN:-}" ] && [ "$found" -gt 0 ]; then
      die "adb does not list the phone $SERIAL; it lists: ${listing}"
    fi
    die "adb lists no phone. By cable: plug it in, unlock it, and accept \"Allow USB debugging?\" on it (tick \"Always allow from this computer\"). Over Wi-Fi: on the phone Settings, Developer options, Wireless debugging, Pair device with pairing code, then here: adb pair PHONE_IP:PAIR_PORT, then run this again. USB debugging itself is switched on in Settings, Developer options (shown after seven taps on the build number in Settings, About phone)."
  fi
  if [ "$found" -gt 1 ] && [ -z "${SERIAL_GIVEN:-}" ]; then
    one_phone_on_transports "$listing" ||
      die "several phones are attached; name one with --device. adb lists: ${listing}"
  fi
  case "$DEVICE_STATE" in
  device) ;;
  unauthorized)
    die "the phone has not trusted this computer yet: unlock it and tap Allow on \"Allow USB debugging?\" (tick \"Always allow from this computer\"), then run this again."
    ;;
  *)
    die "the phone answers adb with state \"$DEVICE_STATE\" (serial $SERIAL): it has to be on, unlocked and in Android, and the cable has to carry data."
    ;;
  esac
  say "phone: $SERIAL"
}

resolve_name() {
  local market
  if [ -n "$NAME_IN" ]; then
    NAME="$NAME_IN"
    return 0
  fi
  market="$(phone_prop ro.product.marketname)"
  [ -n "$market" ] || market="$(phone_prop ro.product.model)"
  [ -n "$market" ] || market="$SERIAL"
  NAME="$(printf '%s' "$market" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//')"
  [ -n "$NAME" ] || NAME=phone
}

resolve_dest() {
  if [ -n "$DEST_IN" ]; then
    DEST="$DEST_IN"
  else
    DEST="$POOL_ROOT/$NAME/$TODAY"
  fi
  DEST="$(realpath -m -- "$DEST")"
}

# Creates the run directory, takes its lock, and loads what is already there.
prepare_dest() {
  local parent user group holder stale
  user="$(id -un)"
  group="$(id -gn)"
  parent=$(dirname -- "$DEST")
  if ! mkdir -p -- "$DEST" 2>>"$LOG"; then
    LOCK_DIR=""
    die "cannot create $DEST: $parent is not writable by $user. Once per phone: sudo install -d -o '$user' -g '$group' '$parent', then run this again."
  fi
  [ -w "$DEST" ] || die "$DEST is not writable by $user"
  META="$DEST/_meta"
  mkdir -p -- "$META"
  LOCK_DIR="$META/lock"
  if ! mkdir -- "$LOCK_DIR" 2>/dev/null; then
    holder="$(cat -- "$LOCK_DIR/pid" 2>/dev/null || true)"
    if [ -n "$holder" ] && kill -0 "$holder" 2>/dev/null; then
      LOCK_DIR=""
      die "another run (pid $holder) is writing $DEST: let it finish, or stop that one first."
    fi
    stale="$META/stale-lock-$(date +%Y%m%d-%H%M%S)"
    mv -- "$LOCK_DIR" "$stale" || die "a lock of a run that is gone sits in $LOCK_DIR and cannot be moved: $stale"
    mkdir -- "$LOCK_DIR" || die "cannot lock $DEST"
  fi
  printf '%s\n' "$$" >"$LOCK_DIR/pid"
  INV_ROOT="$META"
  INVENTORY_ERR_LOG="$META/inventory-errors.log"
  : >"$INVENTORY_ERR_LOG"
  UNLISTABLE_TXT="$META/unlistable.txt"
  open_unlistable
  VERDICT_TSV="$META/verdict.tsv"
  UNREACHED_TXT="$META/unreached.txt"
  EXTRA_TXT="$META/extra.txt"
  QUARANTINE_LIST="$META/quarantined.txt"
  DONE_TSV="$META/done.tsv"
  PULL_LOG="$META/pull-$RUN_ID.log"
  ONE_LOG="$META/last-pull.log"
  README="$DEST/README.md"
  # A run that continues the directory of an earlier one writes its own
  # README: the earlier one goes to _meta/README-before-<run>.md, so the first
  # lines of README.md say the latest state (read on the first real run: a
  # clean resume left the word INTERRUPTED on top).
  if [ -s "$README" ]; then
    mv -- "$README" "$META/README-before-$RUN_ID.md" || die "cannot move the earlier README aside: $README"
  fi
  QUARANTINE="$DEST/_transfer-artifacts/$RUN_ID"
  APK_DIR="$META/apks"
  APK_LIST="$META/apks.tsv"
  RECORDS_DIR="$DEST/records"
  RECORDS_LIST="$META/records.tsv"
  find_previous
  if [ "$LINK" = 0 ]; then PREV=""; fi
  load_done
  reload_local
  if [ -n "$PREV" ]; then
    load_tree "$PREV" PREV
    load_prev_hashes
  fi
  # The journal is appended to through descriptor 3 for the whole run.
  exec 3>>"$DONE_TSV"
}

main() {
  local free_bytes previous_label
  command -v -- "$ADB" >/dev/null 2>&1 || die "adb was not found ($ADB). nix run .#phone-backup brings its own."
  select_device
  resolve_name
  resolve_dest
  discover_units
  [ "${#UNITS[@]}" -gt 0 ] || die "the phone lists nothing under $REMOTE_ROOT"
  filter_units
  sort_units
  if [ "$INVENTORY_ONLY" = 1 ]; then
    INV_ROOT="$(mktemp -d "$LOG_DIR/listing.XXXXXX")"
    INVENTORY_ERR_LOG="$INV_ROOT/inventory-errors.log"
    : >"$INVENTORY_ERR_LOG"
    UNLISTABLE_TXT="$INV_ROOT/unlistable.txt"
    open_unlistable
    say "phone: $NAME ($REMOTE_ROOT); the listing is kept in $INV_ROOT"
    inventory_pass 1
    table_row unit 'phone files' size '' ''
    for unit in "${UNITS[@]}"; do
      table_row "$unit" "${U_FILES[$unit]:-0}" "$(bytes_human "${U_BYTES[$unit]:-0}")" '' ''
    done
    say ""
    say "${#P_ORDER[@]} files, $(bytes_human "$(listing_total)"), in ${#UNITS[@]} units (Android/data and Android/media count one unit per app)."
    report_unreadable
    if [ "$INVENTORY_BAD" -eq 0 ] && [ "$INVENTORY_NOISE" -eq 0 ]; then exit 0; fi
    exit 2
  fi
  prepare_dest
  say "run $RUN_ID: $NAME -> $DEST"
  write_meta
  inventory_pass 1
  SEEN_ORDER=("${P_ORDER[@]}")
  say "phone: ${#P_ORDER[@]} files, $(bytes_human "$(listing_total)"), in ${#UNITS[@]} units"
  report_unreadable
  plan_pass
  if [ -n "$PREV" ]; then previous_label="${PREV#"$POOL_ROOT"/}"; else previous_label="no previous run"; fi
  say "to copy: $N_PULL file(s), $(bytes_human "$N_PULL_BYTES"); already whole from an earlier run of this date: $N_KEPT; hard links to $previous_label: $N_REUSED; not tried again after a first attempt failed: $N_TERMINAL"
  if [ "$N_PULL" -gt 0 ]; then
    free_bytes="$(dest_free_bytes)"
    case "$free_bytes" in
    '' | *[!0-9]*) die "could not read the free space of $DEST (df said: $free_bytes)" ;;
    esac
    if [ $((N_PULL_BYTES + RESERVE_BYTES)) -gt "$free_bytes" ]; then
      die "not enough space: the copy needs $(bytes_human "$N_PULL_BYTES") and $DEST has $(bytes_human "$free_bytes") free. Leave units out with --skip (the table above shows their sizes)."
    fi
  fi
  run_pull_pass
  [ "$DEVICE_LOST" = 0 ] || finish_stopped "the phone went away" 1
  # The phone may have changed while it was being read: list it again.
  inventory_pass 2
  reload_local
  plan_pass
  if [ "$N_PULL" -gt 0 ]; then
    say "second pass: $N_PULL file(s) the phone listed since, or that changed while it was being read ($(bytes_human "$N_PULL_BYTES"))"
    run_pull_pass
  fi
  [ "$DEVICE_LOST" = 0 ] || finish_stopped "the phone went away" 1
  if [ "$RECORDS" = 1 ]; then
    say "records: what the phone keeps in tables"
    export_records
  fi
  if [ "$APKS" = 1 ]; then
    say "APKs of the user apps"
    copy_apks
    [ "$DEVICE_LOST" = 0 ] || finish_stopped "the phone went away" 1
  fi
  finish
}

report_unreadable() {
  if [ "$UNREADABLE_APP" -gt 0 ]; then
    say "  $UNREADABLE_APP path(s) under Android/data or Android/obb were kept from adb while listing (Android's rule for an app's own directory)"
  fi
  if [ "$UNREADABLE_OTHER" -gt 0 ]; then
    say "  WARNING: $UNREADABLE_OTHER path(s) elsewhere were kept from adb while listing ($UNLISTABLE_TXT); files inside them cannot be in this copy"
  fi
}

main
