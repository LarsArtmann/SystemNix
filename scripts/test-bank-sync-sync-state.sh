#!/usr/bin/env bash
# Fixture selftest for scripts/lib/bank-sync-sync-state.sh: the verdict the
# post-deploy battery reads for bank-sync's sync cycles.
#
# The battery used to fail on a non-zero since-start error counter, on the
# premise that a deploy restarts the unit. It does not, so one storm-time
# SQLITE_BUSY kept every later deploy red (2026-12-16 10:42, exit 3) while
# the service had recovered by itself. The verdict reads the live state:
#   1 no errors, no provider failing                     → clean
#   2 one isolated failure, storage-timeout causes      → storage-timeouts
#   3 the sustained-failure sentinel                     → failing
#   4 a provider two failures deep                      → failing
#   5 a non-storage cause beside storage ones           → failing (names it)
#   6 a non-storage cause alone                         → failing
#   7 errors above zero with no cause logged            → failing
#   8 metrics without the counter                       → failing
#   9 errors above zero, no provider line at all        → failing (unknown depth)
#  10 the live shapes of 2026-12-16 (metrics + journal) → storage-timeouts
#  11 errors above zero, every provider back at 0      → recovered (even with
#                                                       an auth cause logged)
#  12 one deep, a canceled context among the causes   → storage-timeouts
#
# Usage: bash scripts/test-bank-sync-sync-state.sh. Exit 0 only when every
# leg lands its expected verdict. Wired as
# checks.<system>.bank-sync-sync-state-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/bank-sync-sync-state.sh disable=SC1091
source "$here/lib/bank-sync-sync-state.sh"

pass=0
fail=0
ok() {
  pass=$((pass + 1))
  printf 'PASS: %s\n' "$*"
}
bad() {
  fail=$((fail + 1))
  printf 'FAIL: %s\n' "$*"
}

# leg <name> <expected-prefix> <marker-regex> <metrics> <causes>
leg() {
  local name="$1" expect="$2" marker="$3" got
  got="$(bank_sync_sync_state "$4" "$5")"
  case "$got" in
    "$expect"*) ;;
    *)
      bad "$name: expected '$expect', got '$got'"
      return
      ;;
  esac
  if [ -n "$marker" ] && ! grep -qE "$marker" <<<"$got"; then
    bad "$name: verdict '$expect' but '$marker' absent: $got"
    return
  fi
  ok "$name: $expect"
}

M_CLEAN=$'bank_sync_sync_total 90\nbank_sync_sync_errors_total 0\nbank_sync_sync_consecutive_failures{provider="wise"} 0\nbank_sync_sync_sustained_failure 0\n'
M_ISOLATED=$'bank_sync_sync_errors_total 4\nbank_sync_sync_consecutive_failures{provider="mercury"} 1\nbank_sync_sync_consecutive_failures{provider="wise"} 1\nbank_sync_sync_sustained_failure 0\n'
M_SUSTAINED="${M_ISOLATED%bank_sync_sync_sustained_failure 0$'\n'}bank_sync_sync_sustained_failure 1"$'\n'
M_DEEP=$'bank_sync_sync_errors_total 9\nbank_sync_sync_consecutive_failures{provider="wise"} 2\nbank_sync_sync_consecutive_failures{provider="mercury"} 1\nbank_sync_sync_sustained_failure 0\n'
M_NO_COUNTER=$'bank_sync_sync_total 90\n'
M_NO_PROVIDER=$'bank_sync_sync_errors_total 1\nbank_sync_sync_sustained_failure 0\n'
M_CLEAN_W_ERRORS=$'bank_sync_sync_errors_total 4\nbank_sync_sync_consecutive_failures{provider="mercury"} 0\nbank_sync_sync_consecutive_failures{provider="wise"} 0\nbank_sync_sync_sustained_failure 0\n'

C_STORAGE=$'  caused by: sqliteengine: begin immediate tx: database is locked (5) (SQLITE_BUSY)\n  caused by: [transient:idempotency.check_and_record] claim idempotency key 01M: claimkit.DedupCheckAndRecord: database is locked (5) (SQLITE_BUSY)\n  caused by: typed reader scan balance_lifecycle: context deadline exceeded'
C_MIXED="${C_STORAGE}"$'\n  caused by: wise: 401 invalid grant token expired'
C_AUTH=$'  caused by: wise: 401 invalid grant token expired'
C_DEADLINE_ONLY=$'  caused by: projections.status_timeout: projection status probe exceeded deadline'
C_CANCELED="${C_DEADLINE_ONLY}"$'\n  caused by: typed reader scan balance_lifecycle: context canceled'

leg "1-clean" clean '^clean$' "$M_CLEAN" ""
leg "2-isolated-storage-timeouts" storage-timeouts '4 failed cycle.*most 1 failure deep.*context deadline exceeded$' "$M_ISOLATED" "$C_STORAGE"
leg "3-sustained-sentinel" failing 'sustained_failure=1' "$M_SUSTAINED" "$C_STORAGE"
leg "4-two-deep" failing 'worst provider 2 consecutive' "$M_DEEP" "$C_STORAGE"
leg "5-mixed-causes" failing 'not a storage timeout: .*401 invalid grant' "$M_ISOLATED" "$C_MIXED"
leg "6-auth-cause" failing '401 invalid grant' "$M_ISOLATED" "$C_AUTH"
leg "7-no-cause-logged" failing 'no cause logged' "$M_ISOLATED" ""
leg "8-counter-absent" failing 'lack bank_sync_sync_errors_total' "$M_NO_COUNTER" "$C_STORAGE"
leg "9-no-provider-line" failing 'no bank_sync_sync_consecutive_failures line' "$M_NO_PROVIDER" "$C_STORAGE"
leg "10-live-2026-12-16" storage-timeouts '4 failed cycle' "$M_ISOLATED" "$C_DEADLINE_ONLY"
leg "11-recovered" recovered 'every provider is at 0 consecutive failures' "$M_CLEAN_W_ERRORS" "$C_AUTH"
leg "12-canceled-context" storage-timeouts 'most 1 failure deep' "$M_ISOLATED" "$C_CANCELED"

# Under the battery's own options an empty cause text and a metrics text
# without a newline must not abort the caller (errexit: every read is a
# verdict, never an exit).
out="$(
  set -euo pipefail
  bank_sync_sync_state "$M_ISOLATED" "" >/dev/null
  printf 'continued'
)" || out=""
[ "$out" = continued ] || bad "errexit: the verdict aborted the caller (out='$out')"

printf '=== bank-sync-sync-state-selftest: %s passed, %s failed ===\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
