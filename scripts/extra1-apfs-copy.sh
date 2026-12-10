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
# Run as root, because the block device is root-owned and so is the FUSE mount:
#   sudo bash scripts/extra1-apfs-copy.sh
#   nix run .#apfs-copy        (the same script; elevates itself)
#
# Exit codes:
#   0  copied, and every verdict clean
#   1  stopped before or during the copy (preflight refused, rsync failed)
#   2  the copy is on the pool, but a verdict needs a human: a differing entry
#      list, an all-zero file, or a checksum difference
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
#   copy    rsync -a verifies every transferred file with a strong checksum, so
#           the bytes it wrote equal the bytes it read. --sparse is not
#           cosmetic: APFS reports a sparse file at full LOGICAL size, and a
#           dense copy of one would fill the pool (see EXCLUDES).
#   compare counts + sizes catch a silently skipped or truncated file.
#   zero    the reader (apfs-fuse) returns a zero-filled buffer when a read
#           fails and reports no error (ApfsFuse.cpp:472-482 vs ReadFile
#           returning false in ApfsDir.cpp:504,528). A file that is entirely
#           zeros is therefore the signature of a failed read, not of a real
#           empty file -- every hit must be checked by hand on the Mac. The
#           scan runs on the DESTINATION: rsync verified the bytes it wrote,
#           so zeros there mean zeros at the source, and the pool reads far
#           faster than the FUSE mount.
#   verify  optional full pass: reads source AND destination and reports any
#           difference (rsync --checksum --dry-run --itemize-changes). It is
#           the only step that sees a file changed WITHOUT a size change.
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
# overwriting each other's checksum list.
RUN_ID="$(date +%Y%m%d-%H%M%S)-$$"
LOG="${EXTRA1_LOG:-/home/lars/.cache/kaby/extra1-copy-${RUN_ID}.log}"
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

main() {
  log "run ${RUN_ID}: ${SRC} -> ${DEST} (log ${LOG})"
  # Which file ran. The first copy of this tool lived in a cache directory
  # that was swept; a log that names its script stays explainable.
  log "script: $(readlink -f "$0")"
  if [ "${#EXCLUDES[@]}" -eq 0 ]; then
    log "excludes: none (every file is copied)"
  else
    log "excludes (${#EXCLUDES[@]}): ${EXCLUDES[*]}"
  fi

  # --- preflight ------------------------------------------------------------
  # The source checks come before the root check: "this is not the mounted
  # volume" is the more specific refusal, and it is the one that can be proven
  # without root (the selftest does).
  if [ "$FIXTURE" != "1" ]; then
    findmnt -n "$SRC" >/dev/null || die "${SRC} is not a mountpoint (mount the volume first)"
    fstype="$(findmnt -n -o FSTYPE "$SRC")"
    case "$fstype" in
    fuse*) ;;
    *) die "${SRC} is a ${fstype} mount, not the apfs-fuse one; refusing" ;;
    esac
    [ "$(id -u)" -eq 0 ] || die "run me as root: sudo bash $0"
    mkdir -p "$DEST"
    # The pool directory exists on the root filesystem when the pool is not
    # mounted; a copy into that shadow directory fills the system disk.
    findmnt -n -o TARGET /mnt/pool >/dev/null || die "/mnt/pool is not mounted"
    free_kib="$(df --output=avail -k "$DEST" | tail -1 | tr -d ' ')"
    [ "$free_kib" -gt 0 ] || die "no free space under ${DEST}"
    log "destination free space: $((free_kib / 1024 / 1024)) GiB"
  fi
  mkdir -p "$DEST"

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
    rsync "${rsync_args[@]}" "$SRC/" "$DEST/" || die "rsync failed (a rerun is safe: it only moves differing files)"
  fi

  # --- compare counts and sizes --------------------------------------------
  src_list="$(mktemp)"
  dst_list="$(mktemp)"
  zero_list="$(mktemp)"
  trap 'rm -f "$src_list" "$dst_list" "$zero_list"' EXIT

  log "comparing file lists (path + size), excludes applied to the source side ..."
  # Directories are compared by PATH only: a directory's st_size is a property of
  # the filesystem (APFS says 28 for a tree btrfs reports as 0), so comparing it
  # would flag every directory on the box.
  if [ "${#EXCLUDES[@]}" -eq 0 ]; then
    src_filter=(cat)
  else
    src_filter=(grep -zvE "$exclude_re")
  fi
  find "$SRC" -mindepth 1 -type d -printf '%P\tD\0' | "${src_filter[@]}" >"$src_list" || true
  find "$SRC" -mindepth 1 ! -type d -printf '%P\t%s\0' | "${src_filter[@]}" >>"$src_list" || true
  find "$DEST" -mindepth 1 -type d -printf '%P\tD\0' >"$dst_list"
  find "$DEST" -mindepth 1 ! -type d -printf '%P\t%s\0' >>"$dst_list"
  LC_ALL=C sort -z -o "$src_list" "$src_list"
  LC_ALL=C sort -z -o "$dst_list" "$dst_list"
  src_n="$(tr -cd '\0' <"$src_list" | wc -c)"
  dst_n="$(tr -cd '\0' <"$dst_list" | wc -c)"
  log "entries: source ${src_n} (excluded entries not counted), destination ${dst_n}"
  if cmp -s "$src_list" "$dst_list"; then
    log "✓ every source entry exists on the pool with the same size"
  else
    fail_verdict "file lists differ; first 20 differences:"
    diff <(tr '\0' '\n' <"$src_list") <(tr '\0' '\n' <"$dst_list") | head -20 || true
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
        printf '%s\n' "$f" >>"$zero_list"
        zero_count=$((zero_count + 1))
      fi
    fi
  done < <(find "$DEST" -type f -print0)
  if [ "$zero_count" -eq 0 ]; then
    log "✓ no all-zero files (every file read at least its first 64 MiB through)"
  else
    fail_verdict "${zero_count} all-zero file(s) -- check each one on the Mac before deleting anything:"
    sed 's/^/    /' "$zero_list"
  fi

  # --- optional full checksum pass -----------------------------------------
  if [ "$VERIFY" = "1" ]; then
    verify_out="$(dirname "$LOG")/verify-${RUN_ID}.txt"
    log "full checksum pass over source AND destination (slow; reads both sides) ..."
    verify_args=(-a --sparse --no-owner --no-group --checksum --dry-run --itemize-changes)
    for e in "${EXCLUDES[@]}"; do verify_args+=("--exclude=${e}"); done
    rsync "${verify_args[@]}" "$SRC/" "$DEST/" >"$verify_out" || true
    # The path is logged on a clean pass too: the next run writes its own
    # file, and a list that has to be read later needs to be findable now.
    log "checksum differences, if any, are listed in ${verify_out}"
    if [ -s "$verify_out" ]; then
      fail_verdict "checksum pass found differences (first 20 lines below, all of them in ${verify_out}):"
      head -20 "$verify_out"
    else
      log "✓ checksum pass: every file identical on both sides"
    fi
  else
    log "checksum pass skipped (EXTRA1_VERIFY=1 enables it)"
  fi

  log "done. destination: ${DEST}"
  exit "$((verdict_failed * 2))"
}

# The whole run is one pipeline through tee, and bash waits for both ends of a
# pipeline: the last verdict is in the file before this script exits. This
# replaced `exec > >(tee ...)`, where the tee outlives the script for a moment
# -- long enough for a systemd unit's cgroup teardown to cut it off before it
# flushes the final lines.
mkdir -p "$(dirname "$LOG")"
main 2>&1 | tee -a "$LOG"
exit "${PIPESTATUS[0]}"
