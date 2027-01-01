#!/usr/bin/env bash
# Fixture selftest for scripts/lib/disk-headroom-gate.sh, the
# chunk-headroom line of the pre-deploy battery (section 8 of
# scripts/pre-deploy-check.sh).
#
# WHY (2027-01-01): the root filesystem reached 1.00 MiB of
# device-unallocated space with 4.5 GiB still free inside its chunks, and
# section 8, which reads free bytes, passed. The line reads the unallocated
# space of the root and of the filesystem that holds the nix store and
# warns below a floor; it never fails a deploy.
#
# The legs answer btrfs and df from stubs (a root under the floor, one over
# it, the store on its own filesystem, the store on the root, a command
# that is missing, one that fails, one that says nothing usable, the floor
# itself and one KiB under it, four units), read the WARN under the
# battery's discipline (`set -Eeuo pipefail`, a `warn` like the battery's),
# pin the battery's wiring and prove that the legs fail on three planted
# defects. Exits non-zero on the first violated expectation.
# Wired as checks.<system>.pre-deploy-disk-headroom-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="${LIB:-$here/lib/disk-headroom-gate.sh}"
BATTERY="${BATTERY:-$here/pre-deploy-check.sh}"

abort() {
  echo "SELFTEST FAIL: $*" >&2
  exit 1
}
PASS=()
ok() {
  PASS+=("$*")
  echo "PASS $*"
}
expect() {
  # expect <label> <got> <want-substring>
  if [[ "$2" != *"$3"* ]]; then
    abort "$1 (got: $2)"
  fi
}
reject() {
  # reject <label> <got> <unwanted-substring>
  if [[ "$2" == *"$3"* ]]; then
    abort "$1 (got: $2)"
  fi
}

scratch="$(mktemp -d "${TMPDIR:-/tmp}/disk-headroom-selftest.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/bin"

# A stub btrfs: the answer comes from BTRFS_FIXTURE_ROOT for the first
# filesystem it is asked about and BTRFS_FIXTURE_STORE for any other;
# BTRFS_FIXTURE_GARBAGE=1 prints text without a value, BTRFS_FIXTURE_RC
# is its exit status (a failing command prints nothing). The line has the
# shape of the pinned btrfs-progs (7.3), heading and value on one line.
# The shebang names the running bash: a build sandbox has no /usr/bin/env.
{
  printf '#!%s\n' "${BASH}"
  cat <<'STUB'
seen=0
for arg in "$@"; do
  case "$arg" in
    /) ;;
    /*) seen=1 ;;
  esac
done
[ "${BTRFS_FIXTURE_RC:-0}" = 0 ] || exit "${BTRFS_FIXTURE_RC}"
if [ "${BTRFS_FIXTURE_GARBAGE:-0}" = 1 ]; then
  printf 'WARNING: cannot read chunk info\n'
  exit 0
fi
if [ "$seen" = 0 ]; then value="${BTRFS_FIXTURE_ROOT:-}"; else value="${BTRFS_FIXTURE_STORE:-}"; fi
[ -n "$value" ] || exit 1
printf 'WARNING: cannot read detail info, some information will be missing\n'
printf '\nUsed:\t\t\t\t  600GiB\n'
printf 'Free (estimated):\t\t\t  4GiB\t(min: 4GiB)\n'
printf 'Device unallocated:\t\t\t  %s\n' "$value"
STUB
} > "$scratch/bin/btrfs"
chmod +x "$scratch/bin/btrfs"

# A stub df: DF_FIXTURE_TARGET is the filesystem it names for /nix/store.
{
  printf '#!%s\n' "${BASH}"
  cat <<'STUB'
printf 'Mounted on\n'
printf '%s\n' "${DF_FIXTURE_TARGET:-/}"
STUB
} > "$scratch/bin/df"
chmod +x "$scratch/bin/df"

# run <label> <env assignments...> -- : sources the gate and runs it under
# the battery's discipline; its output is in $out, its status in $rc.
run() {
  local label=$1
  shift
  out=$(env PATH="$scratch/bin:$PATH" "$@" bash -c '
    set -Eeuo pipefail
    source "$0"
    warn() { echo "WARN: $1"; }
    predeploy_disk_headroom' "$LIB" 2>&1)
  rc=$?
  # A WARN never fails the battery: the gate returns 0 whatever it read.
  [ "$rc" = 0 ] || abort "$label: the gate returned $rc (it must return 0)"
}

warn_lines() {
  printf '%s' "$out" | grep -c '^WARN: ' || true
}

[ -f "$LIB" ] || abort "gate not found: $LIB"
[ -f "$BATTERY" ] || abort "battery not found: $BATTERY"

# 1. The root under the floor, the store on the root: one WARN for /.
run root-under-floor BTRFS_FIXTURE_ROOT=1.00MiB DF_FIXTURE_TARGET=/ -- 
[ "$(warn_lines)" = 1 ] || abort "root under the floor: expected one WARN, got $(warn_lines): $out"
expect root-under-floor-names-the-root "$out" "filesystem / has 1 MiB of unallocated space"
expect root-under-floor-names-the-floor "$out" "floor 5 GiB"
ok "root under the floor: one WARN naming / and the floor"

# 2. The root over the floor: nothing.
run root-over-floor BTRFS_FIXTURE_ROOT=48.00GiB DF_FIXTURE_TARGET=/ -- 
[ -z "$out" ] || abort "root over the floor: expected no line, got: $out"
ok "root over the floor: no line"

# 3. The command missing: nothing, and the battery goes on.
run command-missing BTRFS_FIXTURE_ROOT=1.00MiB DISK_HEADROOM_BTRFS=/nonexistent/btrfs -- 
[ -z "$out" ] || abort "command missing: expected no line, got: $out"
ok "command missing: no line, status 0"

# 4. The command fails: nothing, and `set -e` does not end the battery.
run command-fails BTRFS_FIXTURE_RC=1 BTRFS_FIXTURE_ROOT=1.00MiB -- 
[ -z "$out" ] || abort "command fails: expected no line, got: $out"
ok "command failing under set -e: no line, status 0"

# 5. An answer without a value: nothing.
run garbage BTRFS_FIXTURE_GARBAGE=1 -- 
[ -z "$out" ] || abort "garbage: expected no line, got: $out"
ok "answer without a value: no line"

# 6. The store on its own filesystem under the floor: one WARN, for the store.
run store-under-floor BTRFS_FIXTURE_ROOT=48.00GiB BTRFS_FIXTURE_STORE=1.00MiB DF_FIXTURE_TARGET=/nix -- 
[ "$(warn_lines)" = 1 ] || abort "store under the floor: expected one WARN, got $(warn_lines): $out"
expect store-under-floor-names-the-store "$out" "filesystem /nix has 1 MiB of unallocated space"
ok "store on its own filesystem under the floor: one WARN naming /nix"

# 7. Both under the floor: two WARNs, the root first.
run both-under-floor BTRFS_FIXTURE_ROOT=6.00MiB BTRFS_FIXTURE_STORE=1.00MiB DF_FIXTURE_TARGET=/nix -- 
[ "$(warn_lines)" = 2 ] || abort "both under the floor: expected two WARNs, got $(warn_lines): $out"
[ "${out%%$'\n'*}" = "WARN: filesystem / has 6 MiB of unallocated space"* ] || abort "both under the floor: the root is not named first: $out"
ok "both under the floor: two WARNs, the root first"

# 8. The store named by the caller, the root over the floor: the store alone.
run store-named-by-caller BTRFS_FIXTURE_ROOT=48.00GiB BTRFS_FIXTURE_STORE=2.50GiB DISK_HEADROOM_STORE_FS=/mnt/store -- 
[ "$(warn_lines)" = 1 ] || abort "store by caller: expected one WARN, got $(warn_lines): $out"
expect store-by-caller "$out" "filesystem /mnt/store has 2.50 GiB"
ok "store filesystem named by the caller: one WARN naming it"

# 9. The floor itself is not under it; one KiB under it is.
run at-the-floor BTRFS_FIXTURE_ROOT=5242880KiB DF_FIXTURE_TARGET=/ -- 
[ -z "$out" ] || abort "at the floor: expected no line, got: $out"
ok "exactly the floor: no line"
run under-the-floor BTRFS_FIXTURE_ROOT=5242879KiB DF_FIXTURE_TARGET=/ -- 
[ "$(warn_lines)" = 1 ] || abort "under the floor: expected one WARN, got $(warn_lines): $out"
ok "one KiB under the floor: one WARN"

# 10. Four units: MiB, KiB, bytes, and TiB over the floor.
run unit-mib BTRFS_FIXTURE_ROOT=900MiB DF_FIXTURE_TARGET=/ -- 
expect unit-mib "$out" "has 900 MiB of unallocated"
run unit-bytes BTRFS_FIXTURE_ROOT=1048575B DF_FIXTURE_TARGET=/ -- 
expect unit-bytes "$out" "has 1024 KiB of unallocated"
run unit-tib-over BTRFS_FIXTURE_ROOT=1.00TiB DF_FIXTURE_TARGET=/ -- 
[ -z "$out" ] || abort "TiB over the floor: expected no line, got: $out"
ok "units read: MiB, B (as KiB), TiB over the floor"

# 11. A different floor: 1 TiB makes 48 GiB under it.
run other-floor BTRFS_FIXTURE_ROOT=48.00GiB DISK_HEADROOM_FLOOR_BYTES=1099511627776 -- 
[ "$(warn_lines)" = 1 ] || abort "other floor: expected one WARN, got $(warn_lines): $out"
expect other-floor-names-it "$out" "floor 1024.00 GiB"
ok "a caller's floor is honoured"

# 12. Wiring: the battery sources the gate and calls it in section 8.
grep -q '^source "$(dirname "${BASH_SOURCE\[0\]}")/lib/disk-headroom-gate.sh"$' "$BATTERY" \
  || abort "wiring: the battery does not source scripts/lib/disk-headroom-gate.sh"
section8_start=$(grep -n '^  echo "8\. Disk space"$' "$BATTERY" | cut -d: -f1)
section9_start=$(grep -n '^  # 9\. Port availability' "$BATTERY" | cut -d: -f1)
[ -n "$section8_start" ] && [ -n "$section9_start" ] || abort "wiring: sections 8 and 9 not found in the battery"
call_line=$(grep -n '^[[:space:]]*predeploy_disk_headroom$' "$BATTERY" | cut -d: -f1)
[ -n "$call_line" ] || abort "wiring: the battery does not call predeploy_disk_headroom"
[ "$call_line" -gt "$section8_start" ] && [ "$call_line" -lt "$section9_start" ] \
  || abort "wiring: predeploy_disk_headroom is called at line $call_line, outside section 8 ($section8_start to $section9_start)"
ok "wiring: the battery sources the gate and calls it in section 8"

# Planted defects: each leg below must abort on its copy.
wiring_leg() {
  # The same reads as leg 12, against the battery it is given.
  grep -q 'lib/disk-headroom-gate.sh"$' "$1" || return 1
  grep -q '^[[:space:]]*predeploy_disk_headroom$' "$1" || return 1
}
boundary_leg() {
  LIB=$1 out=$(env PATH="$scratch/bin:$PATH" BTRFS_FIXTURE_ROOT=5242880KiB DF_FIXTURE_TARGET=/ bash -c '
    set -Eeuo pipefail
    source "$0"
    warn() { echo "WARN: $1"; }
    predeploy_disk_headroom' 2>&1)
  [ -z "$out" ]
}
failing_command_leg() {
  LIB=$1 out=$(env PATH="$scratch/bin:$PATH" BTRFS_FIXTURE_RC=1 bash -c '
    set -Eeuo pipefail
    source "$0"
    warn() { echo "WARN: $1"; }
    predeploy_disk_headroom' 2>&1)
  [ $? = 0 ] && [ -z "$out" ]
}
planted() {
  # planted <label> <file> <sed expression> <leg> <what the leg proves>
  local label=$1 file=$2 expr=$3 leg=$4 proves=$5 copy
  cp "$file" "$scratch/planted.$label"
  sed -i "$expr" "$scratch/planted.$label"
  cmp -s "$file" "$scratch/planted.$label" && abort "planted $label: the sed changed nothing"
  if "$leg" "$scratch/planted.$label"; then
    abort "planted $label: the leg still passes ($proves)"
  fi
  ok "planted $label: the leg fails ($proves)"
}
planted call-removed "$BATTERY" '/^[[:space:]]*predeploy_disk_headroom$/d' wiring_leg "the battery without the call"
planted floor-inclusive "$LIB" 's/if \[ "\$bytes" -lt "\$floor" \]/if [ "$bytes" -le "$floor" ]/' boundary_leg "a filesystem exactly at the floor warned about"
planted failing-command-ends-battery "$LIB" 's/^      }\x27 || true) || true$/      }\x27)/' failing_command_leg "a failing command ends the battery"
# The third planted defect only means something if its sed reached the line.
grep -q "}' || true) || true$" "$LIB" || abort "the gate's fail-open assignment changed; update the planted leg"

echo "pre-deploy-disk-headroom selftest: ${#PASS[@]} checks passed"
