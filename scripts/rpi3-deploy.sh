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

  # The block-page listener binds one LAN address. A firewall without its
  # ports turns every block page into a connection timeout while every DNS
  # probe above stays green, so the listener is probed on its own.
  listener="$(nix eval --json "${FLAKE}#nixosConfigurations.rpi3-dns" \
    --apply 'c: {
      ip = c.config.services.dns-blocker.blockIP;
      http = c.config.services.dns-blocker.blockPort;
      tls = c.config.services.dns-blocker.blockTLSPort;
    }' 2>/dev/null)" || listener=""
  BLOCK_IP="$(printf '%s' "$listener" | sed -n 's/.*"ip":"\([^"]*\)".*/\1/p')"
  BLOCK_PORT="$(printf '%s' "$listener" | sed -n 's/.*"http":\([0-9]*\).*/\1/p')"
  BLOCK_TLS_PORT="$(printf '%s' "$listener" | sed -n 's/.*"tls":\([0-9]*\).*/\1/p')"
  if [ -z "$BLOCK_IP" ] || [ -z "$BLOCK_PORT" ] || [ -z "$BLOCK_TLS_PORT" ]; then
    echo "✗ block-page probe skipped: the listener's address and ports did not evaluate"
  else
    # The listener's address and ports ride stdin in front of the script, so
    # the remote command stays a constant.
    probe_script="$(
      cat <<'PROBE'
      export PATH=/run/current-system/sw/bin:/usr/local/bin:/usr/bin:/bin
      accepted=0
      for port in "$BLOCK_PORT" "$BLOCK_TLS_PORT"; do
        hits="$(iptables -S nixos-fw 2>/dev/null | grep -c -- "--dport ${port} ")"
        [ "$hits" -gt 0 ] && accepted=$((accepted + 1))
      done
      printf 'block ports    %s of 2 accepted by nixos-fw (%s, %s)\n' "$accepted" "$BLOCK_PORT" "$BLOCK_TLS_PORT"
      code="$(timeout 6 bash -c "exec 3<>/dev/tcp/${BLOCK_IP}/${BLOCK_PORT} && printf 'GET / HTTP/1.0\r\nHost: doubleclick.net\r\n\r\n' >&3 && head -n 1 <&3" 2>&1 | tr -d '\r')"
      printf 'block page     %s\n' "${code:-no answer on ${BLOCK_IP}:${BLOCK_PORT}}"
PROBE
    )"
    probe_rc=0
    {
      printf 'BLOCK_IP=%s\nBLOCK_PORT=%s\nBLOCK_TLS_PORT=%s\n' "$BLOCK_IP" "$BLOCK_PORT" "$BLOCK_TLS_PORT"
      printf '%s\n' "$probe_script"
    } | ssh -o BatchMode=yes -o ConnectTimeout=10 "$TARGET" 'bash -s' || probe_rc=$?
    [ "$probe_rc" -eq 0 ] || echo "✗ the block-page probe could not run; check the Pi by hand"
  fi
fi
