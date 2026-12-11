#!/usr/bin/env bash
# extra1-apfs-copy.sh — copy a FileVault'd APFS volume (proven on "Extra1", the
# Crucial P3 Plus 2 TB at /dev/sde2, mounted at ~/mnt/extra1) to the HDD pool as
# PLAIN files, then prove what landed. Runbook: docs/agents/storage.md
# "External APFS disks → pool archive".
#
# Repo home since 2026-12-10: this file IS the script. It started life as
# ~/.cache/kaby/extra1-copy.sh in the session that proved it (the previous
# session's tooling was lost from that directory, which is why it moved here).
#
# Run as root, because the block device is root-owned and so is the FUSE mount.
# Every form works; one that starts without root elevates itself once:
#   bash scripts/extra1-apfs-copy.sh
#   nix run .#apfs-copy
#
# Exit codes:
#   0  copied, and every verdict clean
#   1  stopped before or during the copy (preflight refused, rsync broke off)
#   2  the copy is on the pool, but a verdict needs a human: an entry rsync
#      could not copy, a differing entry list, an all-zero file, or a checksum
#      difference
#
# A run leaves these next to its log (each one empty on a clean run):
#   extra1-copy-<run>.log      what happened, in order
#   progress-<run>.txt         rsync's progress stream and its statistics
#   rsync-messages-<run>.txt   everything rsync complained about
#   nonbmp-<run>.nul           names with a character outside the BMP, NUL-separated
#   list-diff-<run>.txt        the complete comparison of the entry lists
#   zero-<run>.txt             the all-zero files
#   walk-errors-<run>.txt      what the directory walks could not read
#   verify-<run>.txt           checksum differences (EXTRA1_VERIFY=1)
#
# Env overrides: EXTRA1_SRC, EXTRA1_DEST, EXTRA1_LOG, EXTRA1_VERIFY=1 (full
# checksum pass, reads both sides), EXTRA1_VERIFY_ONLY=1 (no copy: only the
# checks, against what is already on the pool), EXTRA1_BWLIMIT (KiB/s),
# EXTRA1_EXCLUDES="a b c" (space-separated, SRC-relative, replaces the default
# set below; an EMPTY string copies all), EXTRA1_OWNER="user:group" (default
# lars:users, none in a fixture run; an EMPTY string leaves every file owned
# by whoever runs this), EXTRA1_FIXTURE=1 (a fixture tree, not a disk: needs
# neither root, nor a FUSE mountpoint, nor the pool; the selftest runs on this).
#
# Why each step exists:
#   names   apfs-fuse failed to open 3 files on 2026-12-10 and all 3 carried a
#           character outside the Basic Multilingual Plane (an emoji). That is
#           a pattern, not a proven cause; counting such names before a copy
#           that takes hours costs one directory walk and tells the reader of
#           the log what to expect.
#   copy    rsync -a verifies every transferred file with a strong checksum, so
#           the bytes it wrote equal the bytes it read. --sparse is not
#           cosmetic: APFS reports a sparse file at full LOGICAL size, and a
#           dense copy of one would fill the pool (see EXCLUDES). rsync exits
#           23 (not everything transferred) or 24 (files vanished from the
#           source) after a copy that is otherwise complete, so those two end
#           as a failed verdict and the run goes on to its checks; every other
#           exit code means it broke off, and the run stops there.
#   compare counts + sizes catch a silently skipped or truncated file. An
#           entry a walk could not read is in neither list: it gets a
#           verdict of its own, or the comparison would pass over it.
#   zero    the reader (apfs-fuse) returns a zero-filled buffer when a read
#           fails and reports no error (ApfsFuse.cpp:472-482 vs ReadFile
#           returning false in ApfsDir.cpp:504,528). A file that is entirely
#           zeros is therefore the signature of a failed read, not of a real
#           empty file -- every hit must be checked by hand on the Mac. The
#           scan runs on the DESTINATION: rsync verified the bytes it wrote,
#           so zeros there mean zeros at the source, and the pool reads far
#           faster than the FUSE mount.
#   verify  optional full pass: reads source AND destination and reports any
#           CONTENT difference (rsync --checksum --dry-run --itemize-changes).
#           It is the only step that sees a file changed WITHOUT a size change.
#           Attributes are left out on purpose: the copy sets the modes
#           (--chmod) and drops ownership, so comparing them would flag every
#           directory the copy made traversable. It counts as clean only when
#           rsync itself exited 0.
#
# Pipe discipline: every pipeline here reads to EOF. A `head`/`grep -q` that
# exits early turns into SIGPIPE (141) under `set -o pipefail`, which reads as
# "found nothing" and once shipped two dead gates in this repo (2026-11-27).
set -euo pipefail

# Callers disagree about PATH (a systemd unit gets none of the NixOS profile),
# so the script brings its own instead of trusting the caller.
export PATH="/run/current-system/sw/bin:/run/current-system/sw/sbin:${PATH:-/usr/bin:/bin}"

SRC="${EXTRA1_SRC:-/home/lars/mnt/extra1}"
DEST="${EXTRA1_DEST:-/mnt/pool/archive/extra1-2026-12-09}"
# The pid keeps two runs that start in the same second from sharing a log and
# overwriting each other's lists.
RUN_ID="$(date +%Y%m%d-%H%M%S)-$$"
LOG="${EXTRA1_LOG:-/home/lars/.cache/kaby/extra1-copy-${RUN_ID}.log}"
OUT_DIR="$(dirname "${LOG}")"
PROGRESS_FILE="${OUT_DIR}/progress-${RUN_ID}.txt"
MESSAGE_FILE="${OUT_DIR}/rsync-messages-${RUN_ID}.txt"
NONBMP_FILE="${OUT_DIR}/nonbmp-${RUN_ID}.nul"
LIST_DIFF_FILE="${OUT_DIR}/list-diff-${RUN_ID}.txt"
ZERO_FILE="${OUT_DIR}/zero-${RUN_ID}.txt"
WALK_ERR_FILE="${OUT_DIR}/walk-errors-${RUN_ID}.txt"
VERIFY_FILE="${OUT_DIR}/verify-${RUN_ID}.txt"
FIXTURE="${EXTRA1_FIXTURE:-0}"
VERIFY="${EXTRA1_VERIFY:-0}"
VERIFY_ONLY="${EXTRA1_VERIFY_ONLY:-0}"
BWLIMIT="${EXTRA1_BWLIMIT:-0}"
if [ -n "${EXTRA1_OWNER+set}" ]; then
  OWNER="$EXTRA1_OWNER"
elif [ "$FIXTURE" = "1" ]; then
  OWNER=""
else
  OWNER="lars:users"
fi
ZERO_PROBE_BYTES=$((64 * 1024 * 1024))

# A name with a four-byte UTF-8 character (U+10000 and up: emoji, the CJK
# extensions) is one byte 0xF0..0xF4 followed by three 0x80..0xBF. Counted by
# bytes in the C locale: a systemd unit has no UTF-8 locale, and this needs no
# grep -P. find's records are NUL-terminated, so no name can be split.
NONBMP_BYTES=$'[\xF0-\xF4][\x80-\xBF][\x80-\xBF][\x80-\xBF]'

# Default excludes (SRC-relative; anchored ones are directories):
#   /root/docker    Docker Desktop disk images: 11 files carrying 8.2 TB of
#                   st_size on a volume that holds 348 GB. They are SPARSE --
#                   a dense copy would try to write 8.2 TB into an 11 TB pool
#                   and die half way. Rebuildable (images/VM), so it stays out.
#   /root/go-cache  Go build cache, 0.44 GB, rebuildable by definition.
#   .Spotlight-V100 .fseventsd .Trashes .TemporaryItems .DocumentRevisions-V100
#                   macOS bookkeeping: empty or useless after a restore.
DEFAULT_EXCLUDES=(
  /root/docker
  /root/go-cache
  .Spotlight-V100
  .fseventsd
  .Trashes
  .TemporaryItems
  .DocumentRevisions-V100
)
if [ -n "${EXTRA1_EXCLUDES+set}" ]; then
  read -r -a EXCLUDES <<<"${EXTRA1_EXCLUDES}"
else
  EXCLUDES=("${DEFAULT_EXCLUDES[@]}")
fi

# One ERE for the "did everything arrive?" comparison, built from the same
# list, so the rsync flags and the comparison cannot drift apart. Only "." is
# escaped: these are plain path names, and a sed bracket expression is how the
# first version of this broke (`[.[\*...]` reads as a collating symbol and
# silently mangles the pattern).
# Each entry carries its own end anchor. A shared trailing "/(|$)" after the
# whole alternation reads correctly but fails on CHILDREN: "root/docker(/|$)"
# can consume "root/docker/" and then the outer anchor has nothing left to
# match, so root/docker/Docker.raw leaks into the list (caught 2026-12-10).
exclude_re=""
sep=""
for e in "${EXCLUDES[@]}"; do
  rel="${e#/}"
  esc="${rel//./\\.}"
  # The rows are "path<TAB>size", so the end anchor must also accept the TAB
  # that follows a matched path: a bare "/(|$)" matched nothing at all, which
  # is how the first three fix attempts reported "lists differ" (2026-12-10).
  exclude_re="${exclude_re}${sep}${esc}(/|[[:space:]]|$)"
  sep="|"
done

log() { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*"; }

die() {
  log "✗ $*"
  exit 1
}

# A verdict that needs a human does not stop the run: the remaining checks
# still have things to say, and the exit code carries the verdict at the end.
verdict_failed=0
fail_verdict() {
  log "✗ $*"
  verdict_failed=1
}

# --- rsync's messages, by class ---------------------------------------------
# rsync has no machine-readable error list, so the classes are its message
# shapes (3.5.2). A fixture can neither make a file vanish between listing and
# reading nor give a symlink a mode of its own, so the selftest pins the shapes
# with written-out lines (case "messages").
VANISHED_RE='^file has vanished: '
# apfs-fuse reports a symlink's mode as 0755. A Linux symlink is always 0777
# and cannot be changed, so the pool refuses rsync's attempt (EOPNOTSUPP, 95).
# 1080 of the 1081 such lines of the 2026-12-10 copy were checked on the pool:
# all symlinks, all copied with their targets (the 1081st was a name rsync had
# escaped in the message, so the check could not resolve it). grep reads these
# as BREs, where a bare parenthesis is literal and `\(` would open a group.
SYMLINK_RE='^rsync: \[generator\] failed to set permissions on ".*": Operation not supported (95)$'
# A blank line is not a message: rsync ends a progress line before its first
# one, and that newline lands in the message stream.
BLANK_RE='^$'
# The one or two lines rsync ends a partial run with. They sum up the lines
# above them, so they are not counted again.
TRAILER_RES=(
  '^rsync error: some files/attrs were not transferred'
  '^rsync warning: some files vanished before they could be transferred'
)

# Number of lines of a file that match any of the patterns.
matching_lines() {
  local file="$1"
  shift
  local pattern
  local args=()
  for pattern in "$@"; do args+=(-e "$pattern"); done
  grep -c "${args[@]}" -- "$file" || true
}

# The lines of a file that match none of the patterns.
unmatched_lines() {
  local file="$1"
  shift
  local pattern
  local args=()
  for pattern in "$@"; do args+=(-e "$pattern"); done
  grep -v "${args[@]}" -- "$file" || true
}

# Sets vanished_n, symlink_mode_n and other_n from one rsync message file.
rsync_message_counts() {
  local file="$1"
  local trailers
  vanished_n="$(matching_lines "$file" "$VANISHED_RE")"
  symlink_mode_n="$(matching_lines "$file" "$SYMLINK_RE")"
  trailers="$(matching_lines "$file" "${TRAILER_RES[@]}")"
  other_n=$(($(matching_lines "$file" '.') - vanished_n - symlink_mode_n - trailers))
}

# The paths rsync reported as vanished, relative to the source.
vanished_paths() {
  sed -n -e 's/^file has vanished: "//' -e 's/"$//p' -- "$1" | sed -e "s#^$SRC/##"
}

main() {
  # --- preflight: the source checks that need no root ----------------------
  # They come first: "this is not the mounted volume" is the more specific
  # refusal, and it is the one that can be proven without root (the selftest
  # does, in a sandbox that has no sudo at all).
  if [ "$FIXTURE" != "1" ]; then
    findmnt -n "$SRC" >/dev/null || die "${SRC} is not a mountpoint (mount the volume first)"
    fstype="$(findmnt -n -o FSTYPE "$SRC")"
    case "$fstype" in
    fuse*) ;;
    *) die "${SRC} is a ${fstype} mount, not the apfs-fuse one; refusing" ;;
    esac
    # The device and the mount are root-only, so a run that started without
    # root elevates itself once (pre-reboot-check pattern: PATH is passed on,
    # because sudo's secure_path would drop the tools an app wrapper
    # declares). The EXTRA1_* settings travel as arguments: sudo strips the
    # environment. A fixture run never gets here, it needs no privilege.
    if [ "$(id -u)" -ne 0 ]; then
      sudo_bin=/run/wrappers/bin/sudo
      [ -x "$sudo_bin" ] || sudo_bin="$(command -v sudo || true)"
      if [ -z "$sudo_bin" ]; then
        die "a copy needs root (the device and its FUSE mount are root-only) and no sudo was found; run: sudo bash $0"
      fi
      settings=()
      for name in "${!EXTRA1_@}"; do settings+=("${name}=${!name}"); done
      exec "$sudo_bin" env PATH="$PATH" "${settings[@]}" bash "$0" "$@"
    fi
  fi

  log "run ${RUN_ID}: ${SRC} -> ${DEST} (log ${LOG})"
  # Which file ran. The first copy of this tool lived in a cache directory
  # that was swept; a log that names its script stays explainable.
  log "script: $(readlink -f "$0")"
  if [ "${#EXCLUDES[@]}" -eq 0 ]; then
    log "excludes: none (every file is copied)"
  else
    log "excludes (${#EXCLUDES[@]}): ${EXCLUDES[*]}"
  fi

  # --- preflight: what needs root -------------------------------------------
  if [ "$FIXTURE" != "1" ]; then
    mkdir -p "$DEST"
    # The pool directory exists on the root filesystem when the pool is not
    # mounted; a copy into that shadow directory fills the system disk.
    findmnt -n -o TARGET /mnt/pool >/dev/null || die "/mnt/pool is not mounted"
    free_kib="$(df --output=avail -k "$DEST" | tail -1 | tr -d ' ')"
    [ "$free_kib" -gt 0 ] || die "no free space under ${DEST}"
    log "destination free space: $((free_kib / 1024 / 1024)) GiB"
  fi
  mkdir -p "$DEST" "$OUT_DIR"
  : >"$MESSAGE_FILE"
  : >"$LIST_DIFF_FILE"
  : >"$ZERO_FILE"
  : >"$WALK_ERR_FILE"

  # --- names the reader may skip --------------------------------------------
  log "counting names with a character outside the Basic Multilingual Plane (one walk of the source) ..."
  LC_ALL=C find "$SRC" -mindepth 1 -print0 2>>"$WALK_ERR_FILE" | LC_ALL=C grep -z "$NONBMP_BYTES" >"$NONBMP_FILE" || true
  nonbmp_n="$(tr -cd '\0' <"$NONBMP_FILE" | wc -c)"
  if [ "$nonbmp_n" -eq 0 ]; then
    log "names with a character outside the Basic Multilingual Plane: none (listed in ${NONBMP_FILE})"
  else
    log "names with a character outside the Basic Multilingual Plane: ${nonbmp_n} (listed in ${NONBMP_FILE})"
    log "  the reader could not open 3 files on 2026-12-10 and all 3 carried such a character; whatever it skips is named by the entry-list verdict"
  fi

  # --- copy -----------------------------------------------------------------
  # --chmod=D755,Fu+rw: macOS hands out directories without an execute bit
  # (`private-dir` is drw-r--r--) and files nobody but root may read; a copy
  # that cannot be traversed is not a usable backup. Timestamps stay verbatim.
  if [ "$VERIFY_ONLY" = "1" ]; then
    log "no copy (EXTRA1_VERIFY_ONLY=1): the checks below run against what is already on the pool"
  else
    rsync_args=(
      -a --sparse "--chmod=D755,Fu+rw" # quoted: SC2054 reads the comma as an array separator
      --human-readable --stats --info=progress2
    )
    if [ -n "$OWNER" ]; then
      rsync_args+=("--chown=$OWNER")
    else
      rsync_args+=(--no-owner --no-group)
    fi
    for e in "${EXCLUDES[@]}"; do rsync_args+=("--exclude=${e}"); done
    if [ "$BWLIMIT" != "0" ]; then rsync_args=(--bwlimit="$BWLIMIT" "${rsync_args[@]}"); fi
    log "copying: rsync ${rsync_args[*]} ${SRC}/ ${DEST}/"
    # Progress and statistics are stdout and go to their own file: they are a
    # carriage-return stream, and inside the log they glued themselves to every
    # message that followed (a grep of the 2026-12-10 log answered with
    # megabytes on one "line"). The messages are stderr: a tee keeps them in
    # the message file and passes them on to the log as they happen. The
    # status is rsync's, or the tee's if the tee was the one that failed.
    rsync_rc=0
    { rsync "${rsync_args[@]}" "$SRC/" "$DEST/" 2>&1 >"$PROGRESS_FILE" | tee -a "$MESSAGE_FILE"; } || rsync_rc=$?
    # The statistics close the progress file, and they belong in the log.
    stats="$(tr '\r' '\n' <"$PROGRESS_FILE" | sed -n '/^Number of files:/,$p')"
    if [ -n "$stats" ]; then
      log "rsync statistics:"
      printf '%s\n' "$stats" | sed 's/^/    /'
    fi
    case "$rsync_rc" in
    0) log "✓ rsync exited 0: it copied every entry it listed" ;;
    23 | 24)
      fail_verdict "rsync exited ${rsync_rc} (23: some entries were not transferred, 24: some vanished from the source): the entry-list verdict below names what is missing"
      ;;
    *)
      die "rsync exited ${rsync_rc} and broke off (a rerun is safe: it only moves differing files); its messages are in ${MESSAGE_FILE}"
      ;;
    esac
    if [ -s "$MESSAGE_FILE" ]; then
      rsync_message_counts "$MESSAGE_FILE"
      log "rsync messages: ${vanished_n} vanished, ${symlink_mode_n} permission bits refused on a symlink, ${other_n} other (all of them in ${MESSAGE_FILE})"
      if [ "$symlink_mode_n" -gt 0 ]; then
        log "  (the refused ones are the volume's symlinks: apfs-fuse reports their mode as 0755, a Linux symlink is always 0777 and cannot be changed; the link and its target are copied all the same)"
      fi
      if [ "$vanished_n" -gt 0 ]; then
        log "  vanished (first 20, source-relative):"
        vanished_paths "$MESSAGE_FILE" | sed -n '1,20p' | sed 's/^/    /'
      fi
      if [ "$other_n" -gt 0 ]; then
        log "  other (first 20):"
        unmatched_lines "$MESSAGE_FILE" "$VANISHED_RE" "$SYMLINK_RE" "$BLANK_RE" "${TRAILER_RES[@]}" | sed -n '1,20p' | sed 's/^/    /'
      fi
    fi
  fi

  # --- compare counts and sizes --------------------------------------------
  src_list="$(mktemp)"
  dst_list="$(mktemp)"
  trap 'rm -f "$src_list" "$dst_list"' EXIT

  log "comparing file lists (path + size, a symlink by its target), excludes applied to the source side ..."
  # Directories are compared by PATH only and symlinks by PATH and TARGET: a
  # directory's st_size is a property of the filesystem (APFS says 28 for a
  # tree btrfs reports as 0), and a symlink's is the target's length on Linux
  # but 0 as apfs-fuse reports it -- 1081 false differences on 2026-12-10.
  # Every walk's messages go to the walk-error file: an entry a walk could not
  # read is in neither list (the verdict follows the zero scan).
  if [ "${#EXCLUDES[@]}" -eq 0 ]; then
    src_filter=(cat)
  else
    src_filter=(grep -zvE "$exclude_re")
  fi
  # find's messages are forced into the C locale: one shape, whatever the
  # caller's locale (it quoted with ‘’ in a UTF-8 one and with '' in C).
  {
    LC_ALL=C find "$SRC" -mindepth 1 -type d -printf '%P\tD\0' | "${src_filter[@]}" || true
    LC_ALL=C find "$SRC" -mindepth 1 -type l -printf '%P\tL\t%l\0' | "${src_filter[@]}" || true
    LC_ALL=C find "$SRC" -mindepth 1 ! -type d ! -type l -printf '%P\t%s\0' | "${src_filter[@]}" || true
  } >"$src_list" 2>>"$WALK_ERR_FILE"
  {
    LC_ALL=C find "$DEST" -mindepth 1 -type d -printf '%P\tD\0' || true
    LC_ALL=C find "$DEST" -mindepth 1 -type l -printf '%P\tL\t%l\0' || true
    LC_ALL=C find "$DEST" -mindepth 1 ! -type d ! -type l -printf '%P\t%s\0' || true
  } >"$dst_list" 2>>"$WALK_ERR_FILE"
  LC_ALL=C sort -z -o "$src_list" "$src_list"
  LC_ALL=C sort -z -o "$dst_list" "$dst_list"
  src_n="$(tr -cd '\0' <"$src_list" | wc -c)"
  dst_n="$(tr -cd '\0' <"$dst_list" | wc -c)"
  log "entries: source ${src_n} (excluded entries not counted), destination ${dst_n}"
  if cmp -s "$src_list" "$dst_list"; then
    log "✓ every source entry exists on the pool with the same size"
  else
    # `<` is the source, `>` the pool. The whole comparison goes to a file:
    # a run that was interrupted differs in thousands of rows.
    diff <(tr '\0' '\n' <"$src_list") <(tr '\0' '\n' <"$dst_list") >"$LIST_DIFF_FILE" || true
    fail_verdict "file lists differ: $(grep -c '^[<>]' "$LIST_DIFF_FILE" || true) rows (< the source, > the pool); first 20 below, every row is in ${LIST_DIFF_FILE}"
    sed -n '1,20p' "$LIST_DIFF_FILE"
  fi

  # --- all-zero report (on the destination) --------------------------------
  log "scanning the destination for all-zero files (failed-read signature) ..."
  zero_count=0
  while IFS= read -r -d '' f; do
    [ -s "$f" ] || continue
    probe="$(head -c "$ZERO_PROBE_BYTES" -- "$f" | tr -d '\0' | wc -c)"
    if [ "$probe" -eq 0 ]; then
      # All zeros in the probe window: read the whole file before calling it.
      whole="$(tr -d '\0' <"$f" | wc -c)"
      if [ "$whole" -eq 0 ]; then
        printf '%s\n' "$f" >>"$ZERO_FILE"
        zero_count=$((zero_count + 1))
      fi
    fi
  done < <(LC_ALL=C find "$DEST" -type f -print0 2>>"$WALK_ERR_FILE" || true)
  if [ "$zero_count" -eq 0 ]; then
    log "✓ no all-zero files (every file read at least its first 64 MiB through; the list is in ${ZERO_FILE})"
  else
    fail_verdict "${zero_count} all-zero file(s) -- check each one on the Mac before deleting anything; every hit is in ${ZERO_FILE}:"
    sed 's/^/    /' "$ZERO_FILE"
  fi

  # --- what the directory walks could not read ------------------------------
  # The volume lists 3 entries whose every stat answers "No such file"
  # (2026-12-10). They are in neither list, so the comparison above passed
  # over them: only the walks' own messages show they exist. Counted once per
  # message, not once per walk.
  walk_err_n="$(LC_ALL=C sort -u "$WALK_ERR_FILE" | wc -l)"
  if [ "$walk_err_n" -eq 0 ]; then
    log "✓ the directory walks read every entry of both trees"
  else
    fail_verdict "entries the directory walks could not read: ${walk_err_n} (they are in none of the lists, so nothing else would miss them; every message is in ${WALK_ERR_FILE}), first 20:"
    LC_ALL=C sort -u "$WALK_ERR_FILE" | sed -n '1,20p'
  fi

  # --- optional full checksum pass -----------------------------------------
  if [ "$VERIFY" = "1" ]; then
    log "full checksum pass over source AND destination (slow; reads both sides) ..."
    # Content only. The first version compared attributes too (-a), which
    # flagged every directory the copy's --chmod had made traversable: 25
    # bytes of "difference" on a nine-entry fixture (caught 2026-12-10).
    verify_args=(-r -l --no-perms --no-times --no-owner --no-group --checksum --dry-run --itemize-changes)
    for e in "${EXCLUDES[@]}"; do verify_args+=("--exclude=${e}"); done
    # Same split as the copy: the itemized differences are stdout, the
    # messages are stderr. The pass proves something only when rsync itself
    # exited 0: one that broke off early leaves an empty difference list, and
    # an empty list must never read as "identical".
    verify_rc=0
    { rsync "${verify_args[@]}" "$SRC/" "$DEST/" 2>&1 >"$VERIFY_FILE" | tee -a "$MESSAGE_FILE"; } || verify_rc=$?
    # The path is logged on a clean pass too: the next run writes its own
    # file, and a list that has to be read later needs to be findable now.
    log "checksum differences, if any, are listed in ${VERIFY_FILE}"
    if [ "$verify_rc" -eq 23 ] || [ "$verify_rc" -eq 24 ]; then
      # It compared everything it could list and says nothing about the rest:
      # the 2026-12-10 pass ended with exit 24 for the 3 entries the reader
      # cannot resolve, over an empty difference list.
      fail_verdict "checksum pass is not complete: rsync exited ${verify_rc}. Its difference list ($(wc -l <"$VERIFY_FILE") rows) covers only what it could read, and its messages name what it could not (the last one below, all of them in ${MESSAGE_FILE}):"
      sed -n '$p' "$MESSAGE_FILE"
    elif [ "$verify_rc" -ne 0 ]; then
      fail_verdict "checksum pass broke off (rsync exited ${verify_rc}), so it proves nothing; its messages are in ${MESSAGE_FILE}:"
      sed -n '$p' "$MESSAGE_FILE"
    elif [ -s "$VERIFY_FILE" ]; then
      fail_verdict "checksum pass found differences (first 20 lines below, all of them in ${VERIFY_FILE}):"
      sed -n '1,20p' "$VERIFY_FILE"
    else
      log "✓ checksum pass: every file identical on both sides"
    fi
  else
    log "checksum pass skipped (EXTRA1_VERIFY=1 enables it)"
  fi

  log "done. destination: ${DEST}"
  exit "$((verdict_failed * 2))"
}

# Executed rather than sourced (the selftest sources this file to check the
# message classes with written-out lines): the whole run is one pipeline
# through tee, and bash waits for both ends of a pipeline, so the last verdict
# is in the file before this script exits. This replaced `exec > >(tee ...)`,
# where the tee outlives the script for a moment -- long enough for a systemd
# unit's cgroup teardown to cut it off before it flushes the final lines.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  mkdir -p "$OUT_DIR"
  main "$@" 2>&1 | tee -a "$LOG"
  exit "${PIPESTATUS[0]}"
fi
