#!/usr/bin/env bash
# subvol-backup-freshness — publish <name>_subvol_backup_* textfile metrics
# for a btrbk receive target (projects, forgejo).
#
# Why (2026-11-29): the first version took the lexically newest directory
# under the target and accepted "at least N top-level entries" as proof of a
# usable backup. `btrfs receive` writes into the FINAL subvolume name, so an
# in-flight receive carries a fresh mtime and thousands of entries within
# seconds: the projects Gatus endpoint read fresh=1 for
# projects.20261129T1328 while the stream was still running. A received
# snapshot is read-only only after the stream completes
# (`btrfs property get -ts <dir> ro` -> ro=true), so completeness is a
# property of the subvolume, not of its mtime or its listing. The metric
# describes the newest COMPLETE receive; an in-flight one is counted by
# <name>_subvol_backup_incomplete_receives, so the reason behind fresh=0 is
# one scrape away.
#
# Contract (fixture: checks.x86_64-linux.subvol-backup-freshness-selftest):
#   --dir DIR           btrbk target directory holding <prefix>.<stamp> subvols
#   --prefix PREFIX     subvolume basename prefix (projects, forgejo, ...)
#   --max-age SECONDS   freshness threshold against the newest COMPLETE receive
#   --min-entries N     content floor (an empty tree is not a backup)
#   --textfile-dir DIR  node-exporter textfile collector directory
#   --prom-name NAME    published file name; default <metric>_subvol_backup.prom
#   --now EPOCH         clock seam for the fixture
#   --btrfs CMD         btrfs binary seam for the fixture (default: $BTRFS or btrfs)
#
# Exit 0 when metrics were published (including scrape_errors 1), 64 on a
# usage error. A failed publish is a WARN on stderr and still exit 0: a
# foreign-owned leftover in the sticky textfile dir must not turn the
# collector into a failed unit.
set -euo pipefail

export LC_ALL=C

DIR=""
PREFIX=""
MAX_AGE=""
MIN_ENTRIES=""
TF_DIR=""
PROM_NAME=""
NOW=""
BTRFS_BIN="${BTRFS:-btrfs}"

usage() {
  printf '%s\n' \
    "usage: subvol-backup-freshness --dir DIR --prefix PREFIX --max-age SECONDS" \
    "                               --min-entries N --textfile-dir DIR" \
    "                               [--prom-name NAME] [--now EPOCH] [--btrfs CMD]" >&2
  exit 64
}

require_value() {
  [ -n "${2:-}" ] || {
    echo "subvol-backup-freshness: $1 requires a value" >&2
    exit 64
  }
}

require_number() {
  case "${2:-}" in
  "" | *[!0-9]*)
    echo "subvol-backup-freshness: $1 requires a non-negative integer" >&2
    exit 64
    ;;
  esac
}

while [ "$#" -gt 0 ]; do
  case "$1" in
  --dir)
    require_value "$1" "${2:-}"
    DIR="$2"
    shift 2
    ;;
  --prefix)
    require_value "$1" "${2:-}"
    PREFIX="$2"
    shift 2
    ;;
  --max-age)
    require_value "$1" "${2:-}"
    MAX_AGE="$2"
    shift 2
    ;;
  --min-entries)
    require_value "$1" "${2:-}"
    MIN_ENTRIES="$2"
    shift 2
    ;;
  --textfile-dir)
    require_value "$1" "${2:-}"
    TF_DIR="$2"
    shift 2
    ;;
  --prom-name)
    require_value "$1" "${2:-}"
    PROM_NAME="$2"
    shift 2
    ;;
  --now)
    require_value "$1" "${2:-}"
    NOW="$2"
    shift 2
    ;;
  --btrfs)
    require_value "$1" "${2:-}"
    BTRFS_BIN="$2"
    shift 2
    ;;
  --help | -h) usage ;;
  *)
    echo "subvol-backup-freshness: unknown argument: $1" >&2
    exit 64
    ;;
  esac
done

[ -n "$DIR" ] || {
  echo "subvol-backup-freshness: missing --dir" >&2
  exit 64
}
[ -n "$PREFIX" ] || {
  echo "subvol-backup-freshness: missing --prefix" >&2
  exit 64
}
[ -n "$MAX_AGE" ] || {
  echo "subvol-backup-freshness: missing --max-age" >&2
  exit 64
}
[ -n "$MIN_ENTRIES" ] || {
  echo "subvol-backup-freshness: missing --min-entries" >&2
  exit 64
}
[ -n "$TF_DIR" ] || {
  echo "subvol-backup-freshness: missing --textfile-dir" >&2
  exit 64
}
require_number --max-age "$MAX_AGE"
require_number --min-entries "$MIN_ENTRIES"
if [ -n "$NOW" ]; then
  require_number --now "$NOW"
fi

metric="${PREFIX//[^A-Za-z0-9_]/_}_subvol_backup"
prom="${PROM_NAME:-${metric}.prom}"

publish() {
  local tmp
  tmp=$(mktemp "${TF_DIR}/.${metric}.XXXXXX")
  cat >"$tmp"
  chmod 644 "$tmp"
  if ! mv "$tmp" "${TF_DIR}/${prom}" 2>/dev/null; then
    echo "subvol-backup-freshness: warn: could not publish ${TF_DIR}/${prom} (foreign-owned leftover?)" >&2
    rm -f "$tmp"
  fi
}

if [ ! -d "$DIR" ]; then
  echo "subvol-backup-freshness: ${DIR} missing (btrbk target never created?)" >&2
  # Scrape error — the fresh metric is deliberately ABSENT so a Gatus check
  # on it fails (fail-closed absence class).
  printf '# %s subvol backup metrics\n%s_scrape_errors 1\n' "$PREFIX" "$metric" | publish
  exit 0
fi

now=${NOW:-$(date +%s)}
complete=""
incomplete=0

# Newest COMPLETE receive wins; a partial (ro=false) is counted, never
# described. Names are `<prefix>.<YYYYMMDDTHHMM>`, so reverse lexical order
# is newest first (btrbk's own naming, same assumption as btrbk-freshness.sh).
while IFS= read -r name; do
  [ -n "$name" ] || continue
  [ -d "${DIR}/${name}" ] || continue
  case "$name" in
  "$PREFIX".*) ;;
  *) continue ;;
  esac
  if ro=$("$BTRFS_BIN" property get -ts "${DIR}/${name}" ro 2>/dev/null) && [ "$ro" = "ro=true" ]; then
    complete="$name"
    break
  fi
  incomplete=$((incomplete + 1))
done < <(find "$DIR" -mindepth 1 -maxdepth 1 -printf '%f\n' | sort -r || true)

# A candidate that vanishes between the listing and stat is btrbk's own
# prune; that is not a reason to fail the unit (and not a completed backup).
if [ -n "$complete" ] && recv=$(stat -c %Y "${DIR}/${complete}" 2>/dev/null); then
  age=$((now - recv))
  entries=$(find "$DIR/$complete" -mindepth 1 -maxdepth 1 -printf . 2>/dev/null | wc -c)
  if [ "$age" -lt "$MAX_AGE" ] && [ "$entries" -ge "$MIN_ENTRIES" ]; then
    fresh=1
  else
    fresh=0
  fi
  {
    printf '# %s subvol backup metrics\n' "$PREFIX"
    printf '%s_scrape_errors 0\n' "$metric"
    printf '%s_last_age_seconds %s\n' "$metric" "$age"
    printf '%s_top_level_entries %s\n' "$metric" "$entries"
    printf '%s_fresh %s\n' "$metric" "$fresh"
    printf '%s_incomplete_receives %s\n' "$metric" "$incomplete"
  } | publish
else
  # No completed receive yet (or every receive is still streaming): fresh=0
  # pages by design, and the incomplete count says whether one is in flight.
  {
    printf '# %s subvol backup metrics\n' "$PREFIX"
    printf '%s_scrape_errors 0\n' "$metric"
    printf '%s_last_age_seconds -1\n' "$metric"
    printf '%s_fresh 0\n' "$metric"
    printf '%s_incomplete_receives %s\n' "$metric" "$incomplete"
  } | publish
fi
