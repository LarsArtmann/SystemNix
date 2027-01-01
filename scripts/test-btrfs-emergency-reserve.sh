#!/usr/bin/env bash
# Selftest of btrfs-emergency-reserve, the script behind
# btrfs-emergency-reserve.service (platforms/nixos/system/btrfs-health.nix):
# it makes the reserve file, reports one that is present, makes a spent one
# (truncated to 0 bytes, which is how it is spent) whole again, and refuses
# without the headroom it asks. Two planted defects must fail the same legs.
#
# Usage: test-btrfs-emergency-reserve.sh <script> <work dir>
# The script takes RESERVE_FILE and RESERVE_BYTES from the environment; the
# unit sets neither, so every leg names a file of its own and 64 MiB.
# The patterns below are read as written, never expanded.
# shellcheck disable=SC2016
set -uo pipefail

script=$1
work=$2
size=67108864
mkdir -p "$work"
failed=0
passed=0

ok() {
  passed=$((passed + 1))
  echo "PASS: $*"
}

no() {
  failed=$((failed + 1))
  echo "FAIL: $*"
}

check() {
  # check <label> <condition...>
  local label=$1
  shift
  if "$@"; then
    ok "$label"
  else
    no "$label"
  fi
}

check_not() {
  # check_not <label> <condition...>: passes when the condition does not hold
  local label=$1
  shift
  if "$@"; then
    no "$label"
  else
    ok "$label"
  fi
}

bytes_of() {
  stat -c %s "$1" 2>/dev/null || echo 0
}

# suite: the four paths of one script. $3 = the label of the script under test.
suite() {
  local under=$1
  local label=$3
  local file="$work/$label/reserve"
  local out rc
  mkdir -p "$work/$label"

  # 1. No file: made, whole, mode 644.
  out=$(RESERVE_FILE="$file" RESERVE_BYTES=$size "$under" 2>&1)
  rc=$?
  check "$label: created (rc 0)" [ "$rc" -eq 0 ]
  check "$label: created (size)" [ "$(bytes_of "$file")" -eq "$size" ]
  check "$label: created (line)" grep -q '^btrfs-emergency-reserve: creating a reserve of 64 MiB' <<<"$out"
  check "$label: created (mode)" [ "$(stat -c %a "$file")" = "644" ]

  # 2. Present: reported, untouched (same inode time), rc 0.
  local before
  before=$(stat -c '%i %Y %s' "$file")
  sleep 1
  out=$(RESERVE_FILE="$file" RESERVE_BYTES=$size "$under" 2>&1)
  rc=$?
  check "$label: present (rc 0)" [ "$rc" -eq 0 ]
  check "$label: present (line)" grep -q '^btrfs-emergency-reserve: already exists (64 MiB)$' <<<"$out"
  check "$label: present (untouched)" [ "$(stat -c '%i %Y %s' "$file")" = "$before" ]

  # 3. Spent (truncated to 0 bytes): made whole again.
  truncate -s 0 "$file"
  check "$label: spent (the truncation emptied it)" [ "$(bytes_of "$file")" -eq 0 ]
  out=$(RESERVE_FILE="$file" RESERVE_BYTES=$size "$under" 2>&1)
  rc=$?
  check "$label: spent (rc 0)" [ "$rc" -eq 0 ]
  check "$label: spent (line)" grep -q '^btrfs-emergency-reserve: spent (0 GiB left of 64 MiB), making it whole' <<<"$out"
  check "$label: spent (whole again)" [ "$(bytes_of "$file")" -eq "$size" ]

  # 4. Not enough room beside it: refused, rc 1, nothing made.
  local big="$work/$label/too-big"
  out=$(RESERVE_FILE="$big" RESERVE_BYTES=$((1024 ** 6)) "$under" 2>&1)
  rc=$?
  check "$label: no room (rc 1)" [ "$rc" -eq 1 ]
  check "$label: no room (line)" grep -q '^btrfs-emergency-reserve: insufficient free space (' <<<"$out"
  check "$label: no room (nothing made)" [ ! -e "$big" ]
}

echo "btrfs-emergency-reserve selftest: $script"

# The script names the reserve's home itself, under /var/tmp (a nested
# subvolume: no snapshot of @ holds it), and the unit sets no override.
check "home: the default path is in /var/tmp" grep -q 'RESERVE_FILE:-/var/tmp/btrfs-emergency-reserve' "$script"
check "home: the default size is 10 GiB" grep -q 'RESERVE_BYTES:-\$((10 \* 1024 \* 1024 \* 1024))' "$script"
check_not "home: the root filesystem is no longer named" grep -q '"/btrfs-emergency-reserve"' "$script"

suite "$script" "$work" real

# Planted defect 1: any file counts as present (the shape before 2027-01-01
# said "already exists" of a spent file and left it empty).
mkdir -p "$work/mutants"
m1="$work/mutants/m1"
sed 's/-ge "\$RESERVE_BYTES"/-ge 0/' "$script" > "$m1"
chmod +x "$m1"
check_not "mutant 1 was made" cmp -s "$script" "$m1"
before=$failed
suite "$m1" "$work" mutant-present
# A mutant's own failed legs are its verdict, not the suite's.
killed=$((failed - before))
check "mutant 1 (a spent file reads as present) fails the suite" [ "$killed" -gt 0 ]
failed=$((failed - killed))

# Planted defect 2: no headroom check (exit 0 where the script must refuse).
m2="$work/mutants/m2"
sed 's/^ *exit 1$/  exit 0/' "$script" > "$m2"
chmod +x "$m2"
check_not "mutant 2 was made" cmp -s "$script" "$m2"
before=$failed
suite "$m2" "$work" mutant-no-room
# A mutant's own failed legs are its verdict, not the suite's.
killed=$((failed - before))
check "mutant 2 (no refusal without room) fails the suite" [ "$killed" -gt 0 ]
failed=$((failed - killed))

echo "btrfs-emergency-reserve selftest: $passed checks passed, $failed failed"
[ "$failed" -eq 0 ]
