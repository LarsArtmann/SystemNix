#!/usr/bin/env bash
# media-atlas-wal-trim: one truncating checkpoint of the media-atlas hub's
# database while its write-ahead log file is over a threshold.
#
# WHY (2026-12-24 and 2027-01-01): atlas.db-wal reached 8.76 GiB and, after
# the hub's next start, 8.59 GiB again within four hours. The walkers (the
# lane join, the embedding poll) read for up to their 40-minute timeout
# while the hub keeps writing; no checkpoint can finish under them, so the
# log grows by everything written meanwhile. When the walker ends the
# checkpoint completes and SQLite writes the log again from its first frame,
# but nothing shrinks the file (the hub's DSN sets no journal_size_limit),
# and every snapshot of the root holds those bytes.
#
# WHAT. With no log file (the hub is down: a clean close deletes it) or a
# log under MEDIA_ATLAS_WAL_THRESHOLD_BYTES, print one line and exit 0.
# Above the threshold: PRAGMA wal_checkpoint(TRUNCATE), which waits up to
# MEDIA_ATLAS_WAL_BUSY_TIMEOUT_MS for a moment with no writer and every
# reader on the database file, then truncates the log to zero bytes. While
# it waits it holds no lock, so the hub writes on; a walker or a write
# inside the wait answers "1|-1|-1" (busy): nothing was truncated, and the
# next run tries again.
#
# The unit always exits 0. A log that stays large is read in its line and in
# the file's size; it is a size to watch, not a unit to page on every
# fifteen minutes.
#
# Override points, for the fixture test: MEDIA_ATLAS_WAL_DB (the database;
# the log is its name with -wal), MEDIA_ATLAS_WAL_THRESHOLD_BYTES,
# MEDIA_ATLAS_WAL_BUSY_TIMEOUT_MS, MEDIA_ATLAS_WAL_SQLITE (the sqlite3
# command), MEDIA_ATLAS_WAL_STAT (a stat that prints the size).
# Fixture test: scripts/test-media-atlas-wal-trim.sh. Units:
# media-atlas-wal-trim.service and .timer in
# modules/nixos/services/media-atlas.nix.
set -euo pipefail

db=${MEDIA_ATLAS_WAL_DB:-/var/lib/media-atlas/atlas.db}
wal="$db-wal"
threshold=${MEDIA_ATLAS_WAL_THRESHOLD_BYTES:-268435456}
timeout_ms=${MEDIA_ATLAS_WAL_BUSY_TIMEOUT_MS:-5000}
sqlite=${MEDIA_ATLAS_WAL_SQLITE:-sqlite3}
stat_cmd=${MEDIA_ATLAS_WAL_STAT:-stat}

if [ ! -e "$wal" ]; then
  echo "media-atlas-wal-trim: no write-ahead log at $wal (the hub is down, or has not written yet)"
  exit 0
fi
size=$("$stat_cmd" -c %s "$wal")
if [ "$size" -lt "$threshold" ]; then
  echo "media-atlas-wal-trim: $size bytes, under the threshold ($threshold)"
  exit 0
fi

# `|| true`: an answer is read below whatever the command's status was (it
# exits 1 when the checkpoint answered busy), and the unit exits 0 either way.
answer=$("$sqlite" "$db" "PRAGMA busy_timeout=$timeout_ms; PRAGMA wal_checkpoint(TRUNCATE);" 2>&1 | tail -n 1 || true)
after=$("$stat_cmd" -c %s "$wal")
echo "media-atlas-wal-trim: checkpoint [$answer]; write-ahead log $size -> $after bytes"
case "$answer" in
  0\|*)
    echo "media-atlas-wal-trim: truncated"
    ;;
  1\|*)
    echo "media-atlas-wal-trim: busy, nothing truncated (a reader or a writer held the database for ${timeout_ms} ms); the next run tries again"
    ;;
  *)
    echo "media-atlas-wal-trim: no checkpoint answer (the database could not be opened, or the answer was not understood); read the line above"
    ;;
esac
exit 0
