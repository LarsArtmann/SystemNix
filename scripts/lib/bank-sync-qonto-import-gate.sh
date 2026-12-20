#!/usr/bin/env bash
# Gate and stamp of bank-sync-qonto-import (modules/nixos/services/bank-sync.nix).
#
# The Qonto historical CSV import is idempotent, but every run opens the
# daemon's SQLite database through its own startup preflight. Started inside
# a switch transaction beside the restarting daemon, the two met in that
# window: SQLITE_BUSY on the second file (2026-12-19 23:43, exit 69), and an
# IO storm held one run 16 minutes until its TimeoutStartSec killed it while
# the activation waited (2026-12-20 03:06). The unit is timer-driven now, and
# this script stands in front of it:
#
#   check <stage-dir> <wait-seconds> <file>...    the unit's ExecCondition
#     exit 1    the files are byte-identical to the last COMPLETE import:
#               systemd skips the unit and nothing opens the database
#     exit 0    the files changed or were never imported, and
#               bank-sync.service is `active` (past its own ExecStartPost
#               readiness gate, so its startup preflight is over); the check
#               polls for that up to <wait-seconds>
#     exit 255  bank-sync.service never got there, or the check itself
#               failed: systemd fails the unit
#   stamp <stage-dir> <file>...                   the unit's ExecStartPost
#               (every file imported): records the checksums `check` reads
#
# systemd reads an ExecCondition's exit code as: 0 run, 1..254 skip without
# failing the unit, 255 or a signal fail it. Exit 1 therefore belongs to the
# skip alone (the EXIT trap turns any other failure into 255), or a broken
# check would read as "nothing to import" forever. Only `stamp` writes the
# stamp, after every file was imported, so a run that fails on any of its
# files imports again at the next timer run.
set -euo pipefail

SKIPPED=0
on_exit() {
  rc=$?
  if [ "$rc" -eq 0 ] || [ "$rc" -eq 255 ] || { [ "$rc" -eq 1 ] && [ "$SKIPPED" = 1 ]; }; then
    return
  fi
  echo "bank-sync-qonto-import-gate: unexpected failure (exit $rc); the unit fails, and a stamp it could not write means the next timer run imports again" >&2
  exit 255
}
trap on_exit EXIT

usage() {
  echo "usage: $0 check <stage-dir> <wait-seconds> <file>... | stamp <stage-dir> <file>..." >&2
  exit 255
}

# checksums <stage-dir> <file>... - one sha256sum line per file, names
# relative to the stage dir, so the lines do not move with the mount point.
checksums() {
  local dir="$1"
  shift
  (cd "$dir" && sha256sum "$@")
}

[ "$#" -ge 2 ] || usage
mode="$1"
shift

case "$mode" in
  check)
    [ "$#" -ge 3 ] || usage
    stage="$1"
    wait="$2"
    shift 2
    stamp="$stage/.import.sha256"
    current="$(checksums "$stage" "$@")"
    if [ -f "$stamp" ] && [ "$current" = "$(cat "$stamp")" ]; then
      echo "bank-sync-qonto-import: the staged CSVs are byte-identical to the last complete import ($stamp); nothing to import"
      SKIPPED=1
      exit 1
    fi
    for _ in $(seq 1 "$wait"); do
      if systemctl is-active --quiet bank-sync.service; then
        echo "bank-sync-qonto-import: the staged CSVs changed or were never imported, and bank-sync.service is active; importing"
        exit 0
      fi
      sleep 1
    done
    echo "bank-sync-qonto-import: bank-sync.service did not reach active within ${wait}s; its startup preflight may hold the database, so nothing is imported; the timer runs this again" >&2
    exit 255
    ;;
  stamp)
    [ "$#" -ge 2 ] || usage
    stage="$1"
    shift
    # The directory must belong to this user (the stage unit hands it over):
    # the first timer run on 2026-12-20 met a root-owned one and failed.
    if [ ! -w "$stage" ]; then
      echo "bank-sync-qonto-import-gate: cannot write $stage as $(id -un); the stamp stays unwritten and the next timer run imports again. bank-sync-qonto-stage.service hands the directory to bank-sync" >&2
      exit 255
    fi
    checksums "$stage" "$@" >"$stage/.import.sha256.new"
    mv "$stage/.import.sha256.new" "$stage/.import.sha256"
    echo "bank-sync-qonto-import: every staged CSV imported; stamp $stage/.import.sha256 written"
    ;;
  *)
    usage
    ;;
esac
