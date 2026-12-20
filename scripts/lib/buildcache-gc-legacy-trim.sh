#!/usr/bin/env bash
# The legacy lint-cache trim of buildcache-gc (modules/nixos/services/
# buildcache.nix), its root ExecStartPre. Usage: <dir>...
#
# ~/tmp/go-lint held the golangci-lint cache until 2026-10-10; the wrapper
# writes /mnt/buildcache/golangci-lint (or the /tmp/bc-fallback tmpfs when
# that mount is dead) since. The gc has carried a 7-day trim of the old tree
# from the start, but from 2026-11-03 it ran inside the unit's sandbox with
# ProtectHome=read-only: every delete failed, about 17,500 `find: cannot
# delete ...: Read-only file system` lines per run reached the journal (the
# post-deploy service-sanity FAIL of each deploy that ran the unit), and no
# file was reclaimed. As a "+" ExecStartPre this script runs as root outside
# the sandbox (the unit's own sandbox stays as it is: a ReadWritePaths hole
# under the ~/tmp mount point once killed the whole gc with 226/NAMESPACE).
#
# Best effort: an absent, unreadable or dead directory costs a line, never
# the gc. `-mtime +7` is find's unit: a file eight full days old or older.
# Fixture test: scripts/test-buildcache-gc-legacy-trim.sh.
set -euo pipefail

for legacy in "$@"; do
  [ -d "$legacy" ] || continue
  if ! stale_files="$(find "$legacy" -xdev -type f -mtime +7 2>&1)"; then
    # The listing holds find's error here.
    printf 'buildcache-gc: legacy lint cache %s: could not list it (dead mount or permissions); left alone\n    %s\n' "$legacy" "$stale_files" >&2
    continue
  fi
  if [ -n "$stale_files" ]; then
    find "$legacy" -xdev -type f -mtime +7 -delete 2>/dev/null || true
    find "$legacy" -xdev -depth -mindepth 1 -type d -empty -delete 2>/dev/null || true
    echo "buildcache-gc: legacy lint cache $legacy: removed about $(printf '%s\n' "$stale_files" | wc -l) file(s) older than 7 days"
  else
    echo "buildcache-gc: legacy lint cache $legacy: nothing older than 7 days"
  fi
done
