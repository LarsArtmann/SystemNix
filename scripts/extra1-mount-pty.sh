#!/usr/bin/env bash
# extra1-mount-pty.sh — mount a FileVault'd APFS volume read-only, unattended,
# for scripts/extra1-apfs-copy.sh. apfs-fuse takes the passphrase only through
# a terminal: it reads piped stdin and then rejects it ("Wrong password!" for
# the right passphrase, 2026-12-15, three attempts, with and without the
# trailing newline), so this gives it a pseudo-terminal through script(1) and
# feeds the passphrase into that terminal from a file. Runbook:
# docs/agents/storage.md "External APFS disks → pool archive".
#
# It is the payload of a transient unit (a unit inherits no PATH, and the mount
# must outlive the shell that started it):
#   # the passphrase: a 0600 file on tmpfs, typed through a hidden prompt
#   sudo systemd-run --unit=extra1-mount -p RuntimeMaxSec=12h \
#     bash scripts/extra1-mount-pty.sh /run/user/1000/extra1-passphrase /dev/sde2
# The verdict is the mount: findmnt /home/lars/mnt/extra1. The unit runs until
# the volume is unmounted (fusermount -u /home/lars/mnt/extra1) or
# RuntimeMaxSec passes.
#
# Run as root: the block device is root-owned. Nothing is written to the
# source (apfs-fuse forces ro).
#
# Exit codes (the unit's):
#   0  the volume was unmounted again: the normal end
#   1  refused by the preflight, or apfs-fuse exited without mounting. A
#      refused passphrase is the likely cause when `apfsutil <partition>`
#      lists the volume
#
# The terminal's output goes to /dev/null, never to the journal: apfs-fuse
# prints the volume's stored password hint before its prompt, and a passphrase
# that arrives before apfs-fuse turned echo off would be echoed.
#
# The passphrase file is truncated and trashed once the mount answers. After a
# refused passphrase it stays, for a retry; erase it by hand when giving up.
#
# Env override: EXTRA1_APFS_FUSE (the apfs-fuse binary; the default is the
# store path proven 2026-12-15, build it with `nix build nixpkgs#apfs-fuse`).
set -euo pipefail

# A transient unit inherits no PATH.
export PATH=/run/current-system/sw/bin:/run/current-system/sw/sbin

mountpoint="${3:-/home/lars/mnt/extra1}"
apfs_fuse="${EXTRA1_APFS_FUSE:-/nix/store/fkl8wh712dac1g3g9iaz8parv2kajg69-apfs-fuse-0-unstable-2023-03-12/bin/apfs-fuse}"
fifo=/run/extra1-mount.fifo
# apfs-fuse turns echo off before it reads; the feed waits for that.
feed_after_seconds=4
# Longest wait for the mount to answer, in seconds.
mount_wait_seconds=60

fail() {
  echo "extra1-mount-pty: $*" >&2
  exit 1
}

[ "$#" -ge 2 ] && [ "$#" -le 3 ] || fail "usage: extra1-mount-pty.sh <passphrase file> <partition> [mountpoint] (default $mountpoint)"
pass_file="$1"
part="$2"

[ "$(id -u)" -eq 0 ] || fail "run as root: the block device is root-owned"
[ -x "$apfs_fuse" ] || fail "apfs-fuse is not executable at $apfs_fuse (set EXTRA1_APFS_FUSE)"
[ -b "$part" ] || fail "not a block device: $part"
[ -d "$mountpoint" ] || fail "mountpoint does not exist: $mountpoint"
[ -f "$pass_file" ] || fail "passphrase file is not a regular file: $pass_file"
[ -s "$pass_file" ] || fail "passphrase file is empty: $pass_file"
[ -z "$(find "$pass_file" -perm /077)" ] || fail "passphrase file is readable by group or other: chmod 600 $pass_file"
if findmnt -n "$mountpoint" >/dev/null; then
  fail "something is already mounted at $mountpoint"
fi
if [ -e "$fifo" ] && [ ! -p "$fifo" ]; then
  fail "$fifo exists and is not a FIFO"
fi
[ -p "$fifo" ] || mkfifo -m 600 "$fifo"

# script(1) hands the command line to `sh -c`, so every path is quoted for it.
command="$(printf '%q ' "$apfs_fuse" -o uid=1000,gid=100 -v 0 "$part" "$mountpoint")"

# The write end stays open: script(1) ends when its stdin reaches EOF. The
# same job erases the passphrase once the mount answers.
(
  {
    sleep "$feed_after_seconds"
    cat "$pass_file"
    for ((attempt = 0; attempt < mount_wait_seconds; attempt++)); do
      if findmnt -n "$mountpoint" >/dev/null; then
        : >"$pass_file"
        trash "$pass_file" || true
        break
      fi
      sleep 1
    done
    sleep 43200
  } >"$fifo"
) &

# This process becomes script(1), so the unit's exit status is apfs-fuse's.
exec script -q -e -c "$command" /dev/null <"$fifo" >/dev/null
