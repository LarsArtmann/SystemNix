#!/usr/bin/env bash
# Deploy rpi3-dns to the Pi over SSH: build on this host, copy the closure,
# switch there. Generations and boot entries on the Pi are managed by
# nixos-rebuild.
set -euo pipefail

usage() {
  cat <<'EOF'
usage: nix run .#deploy-rpi3 -- [action] [flake-url]

  action     switch (default), boot, test, build or dry-activate
  flake-url  defaults to the flake in the current directory

The target is root@<networking.local.piIP> of the rpi3-dns configuration, so
the address has one source of truth; RPI3_TARGET=user@host overrides it.
EOF
}

die() {
  echo "✗ $*" >&2
  exit 1
}

ACTION="${1:-switch}"
case "$ACTION" in
-h | --help)
  usage
  exit 0
  ;;
switch | boot | test | build | dry-activate)
  shift || true
  ;;
*)
  usage >&2
  die "unknown action '$ACTION' (expected switch, boot, test, build or dry-activate); nothing was deployed"
  ;;
esac
FLAKE="${1:-.}"

TARGET="${RPI3_TARGET:-}"
if [ -z "$TARGET" ]; then
  PI_IP="$(nix eval --raw "${FLAKE}#nixosConfigurations.rpi3-dns.config.networking.local.piIP")"
  TARGET="root@${PI_IP}"
fi

echo "=== rpi3-dns deploy: ${ACTION} -> ${TARGET} (flake ${FLAKE}) ==="
ssh -o BatchMode=yes -o ConnectTimeout=10 "$TARGET" true ||
  die "cannot SSH to ${TARGET} (the Pi must be up on Ethernet with root's key authorized); nothing was deployed"

nixos-rebuild "$ACTION" \
  --flake "${FLAKE}#rpi3-dns" \
  --target-host "$TARGET" \
  --build-host localhost \
  --no-write-lock-file

if [ "$ACTION" = "switch" ]; then
  echo "--- post-switch probe on ${TARGET}"
  ssh -o BatchMode=yes -o ConnectTimeout=10 "$TARGET" '
    export PATH=/run/current-system/sw/bin:/usr/local/bin:/usr/bin:/bin
    for unit in dnsblockd keepalived; do
      printf "%-14s %s\n" "$unit" "$(systemctl is-active "$unit" 2>&1)"
    done
    printf "dnsblockd mem  %s\n" "$(systemctl show dnsblockd -p MemoryCurrent --value 2>&1)"
    printf "resolver       %s\n" "$(grep ^nameserver /etc/resolv.conf | tr "\n" " ")"
    printf "local answer   %s\n" "$(dig +short +time=3 +tries=1 home.lan @127.0.0.1 2>&1 | head -n 1)"
    printf "forward answer %s\n" "$(dig +short +time=3 +tries=1 example.com @127.0.0.1 2>&1 | head -n 1)"
    printf "ntp synced     %s\n" "$(timedatectl show -p NTPSynchronized --value 2>&1)"
  ' || echo "✗ the post-switch probe could not run; check the Pi by hand"
fi
