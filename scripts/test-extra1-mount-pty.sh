#!/usr/bin/env bash
# test-extra1-mount-pty.sh — host test of scripts/extra1-mount-pty.sh.
#
# It runs the helper the way the runbook does, as a transient unit, with a
# stand-in for apfs-fuse that reads its passphrase from the terminal the same
# way (echo off, one line) and mounts a tmpfs on the helper's mountpoint
# argument when the passphrase is this test's own. Nothing but that tmpfs is
# mounted, and the block device is never opened (the helper only checks that
# the path is one).
#
# Run it on the host, by hand; it needs sudo, systemd and a block device path:
#   bash scripts/test-extra1-mount-pty.sh [helper] [block device, default /dev/sde2]
#
# Exit codes: 0 every check passed, 1 a check failed, 2 the test could not
# start (helper missing, block device missing).
#
# Its first run, 2026-12-15, failed on a real defect: the helper's preflight
# for paths with whitespace joined the three paths with spaces before the
# test, so it refused every mount. The helper quotes each path for `sh -c`
# now, and leg 5 mounts through a mountpoint with a space in its name.
set -uo pipefail
export LC_ALL=C

helper="${1:-$(dirname "$0")/extra1-mount-pty.sh}"
# The unit does not inherit this directory.
case "$helper" in
/*) ;;
*)
  helper="$PWD/$helper"
  ;;
esac
part="${2:-/dev/sde2}"
scratch="${XDG_RUNTIME_DIR:-/run/user/1000}/extra1-mount-pty-test.$$"
mountpoint="$scratch/mnt"
spaced="$scratch/with space"
marker="$scratch/stand-in-read.txt"
unit=extra1-mount-test
failed=0
passed=0

check() {
  local what="$1"
  shift
  if "$@"; then
    passed=$((passed + 1))
    echo "  ok   $what"
  else
    failed=$((failed + 1))
    echo "  FAIL $what"
  fi
}

journal_has() {
  journalctl -q -u "$unit" --no-pager --since "$1" 2>/dev/null | grep -a -q -F -e "$2"
}

journal_lacks() {
  ! journal_has "$1" "$2"
}

wait_for() {
  local seconds="$1"
  shift
  local attempt
  for ((attempt = 0; attempt < seconds; attempt++)); do
    if "$@" >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
  done
  return 1
}

unit_ended() {
  ! systemctl is-active --quiet "$unit"
}

marker_says() {
  [ "$(cat "$marker" 2>/dev/null)" = "$1" ]
}

start_unit() {
  trash "$marker" 2>/dev/null
  since="$(date '+%F %T')"
  sudo -n systemd-run --unit="$unit" --collect -p RuntimeMaxSec=120 \
    --setenv="EXTRA1_APFS_FUSE=$scratch/fake-apfs-fuse.sh" \
    /run/current-system/sw/bin/bash "$helper" "$1" "$part" "$2" 2>&1 |
    grep -a -q 'Running as unit'
}

[ -x "$helper" ] || {
  echo "helper not executable: $helper"
  exit 2
}
[ -b "$part" ] || {
  echo "not a block device: $part"
  exit 2
}
mkdir -p "$mountpoint" "$spaced"
cat >"$scratch/fake-apfs-fuse.sh" <<EOF
#!/usr/bin/env bash
export PATH=/run/current-system/sw/bin:/run/current-system/sw/sbin
mountpoint="\${!#}"
marker="$marker"
stty -echo 2>/dev/null
IFS= read -r pass
printf '%s\n' "\$(printf %s "\$pass" | wc -c)" >"\$marker"
stty echo 2>/dev/null
if [ "\$pass" != "dummy-passphrase-for-the-test" ]; then
  echo "Wrong password!" >&2
  exit 1
fi
mount -t tmpfs tmpfs "\$mountpoint" || exit 1
while findmnt -n "\$mountpoint" >/dev/null; do
  sleep 1
done
EOF
chmod 755 "$scratch/fake-apfs-fuse.sh"

echo "1. a refused passphrase: the unit fails and the passphrase file stays"
printf 'refused-secret-1\n' >"$scratch/pass-wrong"
chmod 600 "$scratch/pass-wrong"
start_unit "$scratch/pass-wrong" "$mountpoint"
check "the unit ended" wait_for 40 unit_ended
check "the stand-in read the 16 bytes fed to it" marker_says 16
check "it failed with exit code 1" journal_has "$since" 'status=1/FAILURE'
check "the passphrase file stays" test -s "$scratch/pass-wrong"
check "the passphrase is not in the journal" journal_lacks "$since" 'refused-secret-1'
check "the terminal's output is not in the journal" journal_lacks "$since" 'Wrong password'

echo "2. the accepted passphrase: tmpfs mounted, passphrase file erased, clean end after the unmount"
printf 'dummy-passphrase-for-the-test\n' >"$scratch/pass-right"
chmod 600 "$scratch/pass-right"
start_unit "$scratch/pass-right" "$mountpoint"
check "the stand-in mounted at the mountpoint" wait_for 40 findmnt -n "$mountpoint"
check "the stand-in read the 29 bytes fed to it" marker_says 29
check "the passphrase file is gone" test ! -e "$scratch/pass-right"
check "the passphrase is not in the journal" journal_lacks "$since" 'dummy-passphrase'
sudo -n umount "$mountpoint"
check "the unit ended after the unmount" wait_for 20 unit_ended
check "it ended without a failure line" journal_lacks "$since" 'Failed with result'

echo "3. a passphrase file readable by others is refused"
printf 'x\n' >"$scratch/pass-open"
chmod 644 "$scratch/pass-open"
start_unit "$scratch/pass-open" "$mountpoint"
check "the unit ended" wait_for 20 unit_ended
check "the preflight said why" journal_has "$since" 'readable by group or other'
check "the stand-in never ran" test ! -e "$marker"

echo "4. an occupied mountpoint is refused"
printf 'x\n' >"$scratch/pass-busy"
chmod 600 "$scratch/pass-busy"
sudo -n mount -t tmpfs tmpfs "$mountpoint"
start_unit "$scratch/pass-busy" "$mountpoint"
check "the unit ended" wait_for 20 unit_ended
check "the preflight said why" journal_has "$since" 'already mounted'
check "the stand-in never ran" test ! -e "$marker"
sudo -n umount "$mountpoint"

echo "5. a mountpoint with a space in its name works"
printf 'dummy-passphrase-for-the-test\n' >"$scratch/pass-space"
chmod 600 "$scratch/pass-space"
start_unit "$scratch/pass-space" "$spaced"
check "the stand-in mounted at the mountpoint" wait_for 40 findmnt -n "$spaced"
check "the passphrase file is gone" test ! -e "$scratch/pass-space"
sudo -n umount "$spaced"
check "the unit ended after the unmount" wait_for 20 unit_ended
check "it ended without a failure line" journal_lacks "$since" 'Failed with result'

for f in "$scratch"/pass-*; do
  if [ -e "$f" ]; then
    : >"$f"
    trash "$f" 2>/dev/null
  fi
done
for m in "$mountpoint" "$spaced"; do
  if findmnt -n "$m" >/dev/null; then
    sudo -n umount "$m"
  fi
done
echo "passed $passed, failed $failed (scratch: $scratch)"
[ "$failed" -eq 0 ]
