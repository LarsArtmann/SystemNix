#!/usr/bin/env bash
# Write an rpi3-dns SD image onto the inserted SD card. Needs root for the
# write and self-elevates through sudo; --dry-run needs neither.
#
# Refuses everything that is not an SD card (udev ID_DRIVE_FLASH_SD), a card
# with a mounted partition or active swap, and a card smaller than the image.
# The first and the last MiB of the card are zeroed before the write, so no
# partition table or boot code of its previous content survives. The written
# bytes are then read back from the media (O_DIRECT, not the page cache) and
# compared before the script reports success.
set -euo pipefail

usage() {
  cat <<'EOF'
usage: nix run .#rpi3-flash -- <image> [device-by-id] [--yes] [--dry-run]

  <image>         the .img file, or a result link from nix run .#rpi3-image or
                  nix run .#rpi3-bootstrap-image (a directory holding one
                  .img, directly or under sd-image/)
  [device-by-id]  a path under /dev/disk/by-id; default: the only SD card the
                  kernel sees
  --dry-run       run every check and print the plan; nothing is written and
                  root is not needed
  --yes           skip the confirmation prompt (required without a TTY)
EOF
}

die() {
  echo "✗ $*" >&2
  exit 1
}

IMAGE_ARG=""
DEVICE_ARG=""
ASSUME_YES=0
DRY_RUN=0
for arg in "$@"; do
  case "$arg" in
  -h | --help)
    usage
    exit 0
    ;;
  --yes) ASSUME_YES=1 ;;
  --dry-run) DRY_RUN=1 ;;
  /dev/disk/by-id/*)
    [ -z "$DEVICE_ARG" ] || die "two devices given ($DEVICE_ARG and $arg); pass one"
    DEVICE_ARG="$arg"
    ;;
  *)
    [ -z "$IMAGE_ARG" ] || die "two images given ($IMAGE_ARG and $arg); pass one"
    IMAGE_ARG="$arg"
    ;;
  esac
done
[ -n "$IMAGE_ARG" ] || {
  usage >&2
  die "no image given; nothing was written"
}

if [ -d "$IMAGE_ARG" ]; then
  IMAGE=""
  # A store output from system.build.sdImage nests the file under sd-image/.
  for candidate in "$IMAGE_ARG"/*.img "$IMAGE_ARG"/sd-image/*.img; do
    [ -e "$candidate" ] || continue
    [ -z "$IMAGE" ] || die "several .img files in $IMAGE_ARG; pass the file to flash"
    IMAGE="$candidate"
  done
  [ -n "$IMAGE" ] || die "no .img file in $IMAGE_ARG (looked there and under sd-image/); nothing was written"
else
  IMAGE="$IMAGE_ARG"
fi
[ -f "$IMAGE" ] || die "$IMAGE is not a regular file; nothing was written"
IMAGE="$(readlink -f "$IMAGE")"

udev_prop() {
  udevadm info --query=property --name="$1" 2>/dev/null |
    grep "^$2=" | head -n 1 | cut -d= -f2- || true
}

if [ -z "$DEVICE_ARG" ]; then
  DEVICE=""
  for link in /dev/disk/by-id/*; do
    [ -e "$link" ] || continue
    case "$link" in
    */wwn-* | *-part[0-9]*) continue ;;
    esac
    candidate="$(readlink -f "$link")"
    [ -b "$candidate" ] || continue
    [ "$(udev_prop "$candidate" ID_DRIVE_FLASH_SD)" = "1" ] || continue
    [ -z "$DEVICE" ] || die "two SD cards are inserted ($DEVICE and $link); pass the one to flash"
    DEVICE="$candidate"
    DEVICE_ARG="$link"
  done
  [ -n "$DEVICE" ] || die "no SD card found (no block device reports ID_DRIVE_FLASH_SD); plug the card in and retry"
else
  [ -e "$DEVICE_ARG" ] || die "$DEVICE_ARG does not exist; nothing was written"
  DEVICE="$(readlink -f "$DEVICE_ARG")"
fi
[ -b "$DEVICE" ] || die "$DEVICE is not a block device (a regular file or a dangling link sits at that name); nothing was written"

[ "$(udev_prop "$DEVICE" ID_DRIVE_FLASH_SD)" = "1" ] ||
  die "$DEVICE_ARG ($DEVICE) is not an SD card; this script only writes SD cards. Nothing was written"

[ "$(lsblk -nr -o TYPE "$DEVICE" | head -n 1)" = "disk" ] ||
  die "$DEVICE is not a whole disk (a partition was passed); nothing was written"

if grep -q "^$DEVICE" /proc/swaps; then
  die "$DEVICE holds active swap; nothing was written"
fi

for name in $(lsblk -nr -o NAME "$DEVICE"); do
  mounts="$(findmnt -rn -o TARGET -S "/dev/$name" || true)"
  [ -z "$mounts" ] || die "/dev/$name is mounted at $mounts; unmount it first. Nothing was written"
done

IMAGE_BYTES="$(stat -c %s "$IMAGE")"
DEVICE_BYTES="$(lsblk -bd -n -o SIZE "$DEVICE" | head -n 1)"
[ -n "$DEVICE_BYTES" ] || die "could not read the size of $DEVICE; nothing was written"
[ "$IMAGE_BYTES" -le "$DEVICE_BYTES" ] ||
  die "the image ($IMAGE_BYTES bytes) is larger than $DEVICE ($DEVICE_BYTES bytes); nothing was written"

MODEL="$(udev_prop "$DEVICE" ID_MODEL)"
[ -n "$MODEL" ] || MODEL="$(udev_prop "$DEVICE" ID_NAME)"
SERIAL="$(udev_prop "$DEVICE" ID_SERIAL)"
IMAGE_SUM="$(sha256sum "$IMAGE" | cut -d' ' -f1)"

echo "=== rpi3-dns SD flash ==="
echo "image : $IMAGE ($IMAGE_BYTES bytes, sha256 $IMAGE_SUM)"
echo "device: $DEVICE_ARG -> $DEVICE ($MODEL, serial $SERIAL, $DEVICE_BYTES bytes)"
echo "--- on the card now (erased by the write)"
lsblk -o NAME,SIZE,FSTYPE,LABEL "$DEVICE"
echo "--- plan"
echo "zero the first and the last MiB of the card, write $IMAGE_BYTES bytes,"
echo "re-read the partition table, read the $IMAGE_BYTES bytes back from the media and compare"

if [ "$DRY_RUN" = "1" ]; then
  echo "✓ dry run: every check passed, nothing was written"
  exit 0
fi

if [ "$ASSUME_YES" != "1" ]; then
  [ -t 0 ] || die "no terminal for the confirmation; re-run with --yes to erase the card above"
  read -r -p "EVERYTHING on this card is erased. Type YES to continue: " answer
  [ "$answer" = "YES" ] || die "aborted; nothing was written"
fi

if [ "$(id -u)" -ne 0 ]; then
  SUDO=/run/wrappers/bin/sudo
  [ -x "$SUDO" ] || SUDO="$(command -v sudo || true)"
  if [ -z "$SUDO" ]; then
    die "writing an SD card needs root and no sudo was found; run it from a root shell"
  fi
  exec "$SUDO" env PATH="$PATH" "$0" "$IMAGE_ARG" "$DEVICE_ARG" --yes
fi

LAST_MIB_SECTOR=$((DEVICE_BYTES / 512 - 2048))
echo "--- writing"
dd if=/dev/zero of="$DEVICE" bs=1M count=1 conv=fsync status=none
dd if=/dev/zero of="$DEVICE" bs=512 seek="$LAST_MIB_SECTOR" count=2048 conv=fsync status=none
dd if="$IMAGE" of="$DEVICE" bs=4M conv=fsync status=progress
blockdev --rereadpt "$DEVICE" || true
udevadm settle

echo "--- verifying (read-back from the media)"
CHUNKS=$((IMAGE_BYTES / 4194304 + 1))
DEVICE_SUM="$({
  dd if="$DEVICE" bs=4M count="$CHUNKS" iflag=direct status=none 2>/dev/null || true
} | head -c "$IMAGE_BYTES" | sha256sum | cut -d' ' -f1)"
[ "$IMAGE_SUM" = "$DEVICE_SUM" ] ||
  die "the card does not read back what was written (image $IMAGE_SUM, card $DEVICE_SUM). Do not boot it: re-seat the card, try another reader or another card"

echo "--- new layout"
lsblk -o NAME,SIZE,FSTYPE,LABEL "$DEVICE"
echo "✓ flashed and verified: $DEVICE_ARG"
echo "next: boot the Pi on Ethernet, then follow docs/services/rpi3-dns.md"
