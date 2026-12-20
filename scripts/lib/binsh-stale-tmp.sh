#!/usr/bin/env bash
# Clears a stale directory at /.bin.tmp before NixOS' binsh activation
# snippet runs (platforms/nixos/system/binsh-stale-tmp.nix).
#
# That snippet links /bin to usr/bin through a temporary name:
#
#   ln -sfn usr/bin /.bin.tmp
#   mv --no-target-directory /.bin.tmp /bin
#
# While /.bin.tmp is already a DIRECTORY, `ln -sfn` puts the link inside it
# (/.bin.tmp/bin) and the mv fails: "cannot overwrite non-directory '/bin'
# with directory '/.bin.tmp'", and every switch reports the snippet failed.
# evo-x2 carried such a directory from the kdump capture boot of 2026-11-29
# 14:17 (a `true` link into coreutils) to 2026-12-20: every activation from
# 2026-12-19 01:37 on printed the error. /bin itself stayed correct.
#
# A directory goes only when it is nothing but symlinks: no regular file and
# no other directory at any depth. Anything else stays and is named, for
# someone to read. Exits 0 in every case: this is a cleanup, not a gate.
# <root> (default /) exists for the fixture test
# scripts/test-binsh-stale-tmp.sh.
set -euo pipefail

root="${1:-/}"
tmp="$root/.bin.tmp"

[ -d "$tmp" ] || exit 0
[ ! -L "$tmp" ] || exit 0

other="$(find "$tmp" -mindepth 1 ! -type l -print -quit)"
if [ -n "$other" ]; then
  echo "binsh-stale-tmp: $tmp is a directory that holds more than symlinks (first other entry: $other); left alone, and NixOS' binsh snippet fails on it at every switch" >&2
  exit 0
fi
find "$tmp" -depth -type l -delete
rmdir "$tmp"
echo "binsh-stale-tmp: removed the stale symlink directory $tmp"
