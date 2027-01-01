#!/usr/bin/env bash
# The chunk-headroom line of the pre-deploy battery (section 8 of
# scripts/pre-deploy-check.sh): the space no chunk has claimed yet on the
# root filesystem and on the filesystem that holds the nix store.
#
# Why: on 2027-01-01 the root filesystem had 1.00 MiB of device-unallocated
# space while 4.5 GiB were still free inside its chunks. Section 8 reads
# free bytes ("FAIL < 5G, WARN < 15G") and passed. Unallocated space is what
# a new chunk is made of: at zero none can be added for data or metadata,
# the state before the 2026-06-26 crash (platforms/nixos/system/
# btrfs-health.nix) and the state its GC guard refuses reclamation in.
#
# Rule. A filesystem with less than DISK_HEADROOM_FLOOR_BYTES unallocated
# (5 GiB, the GC guard's floor) draws a WARN that names it. The root is
# always read; the store's filesystem is read too when it is not the root
# (the store is where a deploy builds). The line never fails a deploy: a
# deploy may be what repairs the state, and the bytes an activation needs
# are the question section 8 already answers.
#
# Fail-open: no btrfs-progs, a path that is not BTRFS, an answer that does
# not parse, or a timeout prints nothing about that filesystem.
#
# Override points the fixture test uses, all optional: DISK_HEADROOM_BTRFS
# (the command), DISK_HEADROOM_TIMEOUT (seconds per read, 10),
# DISK_HEADROOM_FLOOR_BYTES, DISK_HEADROOM_STORE_FS (the store's filesystem;
# default: what df names for /nix/store).
# Fixture test: scripts/test-pre-deploy-disk-headroom.sh.

# disk_headroom_warn <text> - the battery's `warn` when the caller has one
# (the line is counted), stderr otherwise.
disk_headroom_warn() {
  if declare -F warn >/dev/null 2>&1; then
    warn "$1"
  else
    echo "WARN: $1" >&2
  fi
}

# disk_headroom_amount <bytes> - the amount in its largest whole unit below
# GiB, else GiB with two decimals (1 MiB reads as "1 MiB", not "0.00 GiB").
disk_headroom_amount() {
  awk -v b="$1" 'BEGIN {
    if (b >= 1073741824) printf "%.2f GiB", b / 1073741824
    else if (b >= 1048576) printf "%d MiB", b / 1048576
    else if (b >= 1024) printf "%d KiB", b / 1024
    else printf "%d B", b
  }'
}

# disk_headroom_unallocated_bytes <filesystem> - its device-unallocated
# space in bytes on stdout, nothing and status 1 when it cannot be read.
# btrfs-progs prints the value inline ("Unallocated: 48.00GiB") or, per
# device, on the line after the heading ("Device unallocated:\t  48.00GiB").
disk_headroom_unallocated_bytes() {
  local value
  # A failing or missing command is "unknown", never the end of the battery
  # (it runs under set -e): `|| true` on the assignment, not only on timeout.
  value=$(timeout "${DISK_HEADROOM_TIMEOUT:-10}" "${DISK_HEADROOM_BTRFS:-btrfs}" filesystem usage "$1" 2>/dev/null \
    | awk '
      /^[[:space:]]*Device unallocated:/ { v = $3 }
      /^[[:space:]]*Unallocated:/ && $2 ~ /^[0-9]/ { v = $2 }
      END {
        if (v != "") {
          n = v + 0; u = v; gsub(/^[0-9.]+/, "", u)
          m = 0
          if (u == "B") m = 1
          else if (u == "KiB") m = 1024
          else if (u == "MiB") m = 1048576
          else if (u == "GiB") m = 1073741824
          else if (u == "TiB") m = 1099511627776
          if (m > 0) printf "%.0f", n * m
        }
      }' || true) || true
  [ -n "$value" ] || return 1
  printf '%s' "$value"
}

# predeploy_disk_headroom - one WARN per filesystem under the floor.
predeploy_disk_headroom() {
  local floor=${DISK_HEADROOM_FLOOR_BYTES:-5368709120}
  local store_fs=${DISK_HEADROOM_STORE_FS:-}
  local fs bytes
  local filesystems=( / )
  if [ -z "$store_fs" ]; then
    store_fs=$(df --output=target /nix/store 2>/dev/null | awk 'NR == 2 { print $1 }' || true)
  fi
  if [ -n "$store_fs" ] && [ "$store_fs" != / ]; then
    filesystems+=( "$store_fs" )
  fi
  for fs in "${filesystems[@]}"; do
    bytes=$(disk_headroom_unallocated_bytes "$fs") || continue
    if [ "$bytes" -lt "$floor" ]; then
      disk_headroom_warn "filesystem $fs has $(disk_headroom_amount "$bytes") of unallocated space (chunk headroom; floor $(disk_headroom_amount "$floor")): no new data or metadata chunk can be made there. Free extents on it, let its local snapshots expire, then one bounded balance at idle IO (the GC guard's runbook in platforms/nixos/system/btrfs-health.nix; docs/agents/storage.md)"
    fi
  done
}
