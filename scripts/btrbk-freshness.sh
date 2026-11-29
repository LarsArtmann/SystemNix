#!/usr/bin/env bash
# btrbk-freshness: first ExecCondition leg of a btrbk service that has a
# catch-up timer (platforms/nixos/system/snapshots.nix, btrbkFreshness and
# btrbkCatchupLegs).
#
# Why (2026-11-28): a nightly btrbk slot is the only offer of the day, and
# the second leg (btrbk-admission) refuses it during an IO storm or within
# 60 min of a memory-emergency-guard trip. A refusal is a clean skip (no
# OnFailure, the unit is not failed), so a refused night has no snapshot
# and no pool backup until the next slot. Root was refused eight nights in
# a row (2026-11-20..27), and on 2026-11-28 one guard trip at 23:06 refused
# projects (23:10) and pool (23:45) as well.
#
# Contract: btrbk-<name>-catchup.timer offers the same service once an
# hour (00..22 h). This leg answers "has the most recent nightly slot been
# served?" so an extra offer never makes a second snapshot on a night that
# already has one (snapshot_preserve_min = 2d: every extra snapshot pins
# extents for two days on the space-tight QLC root). A slot is served when
# EVERY --prefix has a snapshot stamped at or after it in --snapshot-dir
# and, unless --no-target is given, a received backup stamped at or after
# it in --target-dir (a send that died after the snapshot leaves the pool
# copy unserved).
#   exit 0  run owed: some prefix is older than the slot, missing or unknown
#   exit 1  skip: every prefix is served, or the unit's last run FAILED
#   exit 64  usage error (the unit wiring escalates it to a failure, see
#           btrbkFreshness in snapshots.nix: a usage error must never skip)
# The slot is the most recent --slot wall-clock instant (the instance's
# own onCalendar): the nightly fire itself is always owed unless a catch-up
# already served that night.
#
# A FAILED unit stands down. While btrbk-<name>.service is in state
# "failed" (its last run died for real and OnFailure toasted), an offer is
# skipped, so a broken leg alerts once instead of once an hour. The next
# nightly fire starts the unit regardless (a start leaves the failed state
# behind) and retries as it always did. An unreadable state is not
# "failed": the offer is judged on the directories alone.
#
# Ages are parsed from the NAME (btrbk names a snapshot
# `<subvolume basename>.<YYYYMMDDTHHMM>`; received subvols keep the
# snapshot name), never from stat: a snapshot inherits the source
# directory's mtime (docs/agents/storage.md). Entries whose name carries
# no parseable stamp are ignored.
#
# Fixture-tested via checks.x86_64-linux.btrbk-freshness-fixture (fixture
# dirs, --now pins the clock, SYSTEMCTL names a stub; nothing else is
# stubbed).
set -euo pipefail

export LC_ALL=C

NAME=""
SLOT=""
SNAPSHOT_DIR=""
TARGET_DIR=""
# "dir": --target-dir given. "none": --no-target given (snapshot-only leg).
TARGET_MODE=""
NOW=""
PREFIXES=()
SYSTEMCTL=${SYSTEMCTL:-systemctl}

usage() {
  echo "usage: btrbk-freshness --name UNIT --slot HH:MM --snapshot-dir DIR --prefix NAME [--prefix NAME ...] (--target-dir DIR | --no-target) [--now EPOCH]" >&2
  echo "  exit 0 = run owed, exit 1 = skip (nightly slot served, or the unit's last run failed), exit 64 = usage error" >&2
  exit 64
}

# need_value: an option that takes a value must have one.
need_value() {
  if [ "$#" -lt 2 ]; then
    usage
  fi
}

while [ "$#" -gt 0 ]; do
  case "$1" in
  --name)
    need_value "$@"
    NAME=$2
    shift 2
    ;;
  --slot)
    need_value "$@"
    SLOT=$2
    shift 2
    ;;
  --snapshot-dir)
    need_value "$@"
    SNAPSHOT_DIR=$2
    shift 2
    ;;
  --prefix)
    need_value "$@"
    PREFIXES+=("$2")
    shift 2
    ;;
  --target-dir)
    need_value "$@"
    if [ -n "$TARGET_MODE" ]; then
      usage
    fi
    TARGET_MODE=dir
    TARGET_DIR=$2
    shift 2
    ;;
  --no-target)
    if [ -n "$TARGET_MODE" ]; then
      usage
    fi
    TARGET_MODE=none
    shift
    ;;
  --now)
    need_value "$@"
    NOW=$2
    shift 2
    ;;
  *)
    usage
    ;;
  esac
done

if [ -z "$NAME" ] || [ -z "$SNAPSHOT_DIR" ] || [ "${#PREFIXES[@]}" -eq 0 ] || [ -z "$TARGET_MODE" ]; then
  usage
fi
case "$SLOT" in
[0-9][0-9]:[0-9][0-9]) ;;
*)
  usage
  ;;
esac
if [ -z "$NOW" ]; then
  NOW=$(date +%s)
fi
case "$NOW" in
'' | *[!0-9]*)
  echo "btrbk-freshness: --now wants an epoch, got '$NOW'" >&2
  exit 64
  ;;
esac

# Prints the creation epoch of the newest "<prefix>.<YYYYMMDDTHHMM>" entry
# of a directory. Prints nothing and fails when there is none or when no
# entry name carries a parseable stamp.
newest_epoch() {
  local dir="$1" prefix="$2" entry stamp best=""
  for entry in "$dir/$prefix".*; do
    [ -d "$entry" ] || continue
    stamp="${entry##*/}"
    stamp="${stamp#"$prefix".}"
    case "$stamp" in
    [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]T[0-9][0-9][0-9][0-9]) ;;
    *)
      continue
      ;;
    esac
    if [ -z "$best" ] || [ "$stamp" \> "$best" ]; then
      best=$stamp
    fi
  done
  if [ -z "$best" ]; then
    return 1
  fi
  date -d "${best:0:4}-${best:4:2}-${best:6:2} ${best:9:2}:${best:11:2}:00" +%s 2>/dev/null || return 1
}

# The most recent nightly slot at or before NOW (wall clock, DST-safe).
today=$(date -d "@$NOW" +%Y-%m-%d)
slot_today=$(date -d "$today $SLOT:00" +%s 2>/dev/null) || usage
if [ "$NOW" -ge "$slot_today" ]; then
  slot=$slot_today
else
  slot=$(date -d "$today yesterday $SLOT:00" +%s) || usage
fi
slot_text=$(date -d "@$slot" '+%Y-%m-%d %H:%M')

# when <epoch>: one leg's newest entry for the journal line.
when() {
  if [ -z "$1" ]; then
    printf 'none'
  else
    date -d "@$1" '+%Y-%m-%d %H:%M'
  fi
}

# served <epoch>: known, and stamped at or after the slot.
served() {
  [ -n "$1" ] && [ "$1" -ge "$slot" ]
}

# A failed unit stands down (see the header).
unit_state=$("$SYSTEMCTL" show -p ActiveState --value "$NAME.service" 2>/dev/null || true)
if [ "$unit_state" = "failed" ]; then
  echo "SKIP: $NAME - its last run FAILED (OnFailure toasted): the catch-up stands down, the nightly slot $slot_text is retried by the nightly timer"
  exit 1
fi

summary=""
unserved=0
for prefix in "${PREFIXES[@]}"; do
  snapshot_epoch=""
  snapshot_epoch="$(newest_epoch "$SNAPSHOT_DIR" "$prefix")" || snapshot_epoch=""
  part="$prefix snapshot $(when "$snapshot_epoch")"
  prefix_served=0
  if served "$snapshot_epoch"; then
    prefix_served=1
  fi
  if [ "$TARGET_MODE" = dir ]; then
    target_epoch=""
    target_epoch="$(newest_epoch "$TARGET_DIR" "$prefix")" || target_epoch=""
    part="$part, $prefix pool backup $(when "$target_epoch")"
    if ! served "$target_epoch"; then
      prefix_served=0
    fi
  fi
  if [ -n "$summary" ]; then
    summary="$summary; "
  fi
  summary="$summary$part"
  if [ "$prefix_served" -eq 0 ]; then
    unserved=$((unserved + 1))
  fi
done

if [ "$unserved" -eq 0 ]; then
  echo "SKIP: $NAME - $summary: the nightly slot $slot_text is served"
  exit 1
fi
echo "RUN OWED: $NAME - $summary: the nightly slot $slot_text is not served ($unserved of ${#PREFIXES[@]} subvolumes)"
exit 0
