#!/usr/bin/env bash
# Fixture selftest for scripts/lib/bank-sync-mesh-seam.sh (post-deploy §33):
# bank-sync's NATS JetStream publish seam (mesh.banksync.transactions.v1).
#
# Legs:
#   1. clean cycle (`published=20 failed=0`) passes (exit 0)
#   2. one `mesh publish failed` line fails (exit 3) and names the balance_id
#      with its failure count; repeated failures for the same balance_id list
#      it once with the total count
#   3. empty journal (no cycle since the switch) warns (exit 2) and does not fail
#   4. newer journal shape (`skipped=` on INFO, `bytes=` and `max_payload=` on
#      WARN) fails (exit 3) and prints the balance_id, count, size, and limit
#   5. transient refusal 30 minutes before newest clean cycle warns (exit 2)
#      and names failure count, last failure time, and clean cycles since
#   6. failure 5 minutes before newest cycle fails (exit 3)
#   7. failure after newest cycle fails (exit 3)
#   8. unstamped failed line fails (exit 3) even with a newer stamped cycle
#   9. refusal 5 minutes before newest clean cycle of the other interleaved
#      shape still fails (exit 3) when the failing shape has not run clean since
#  10. exact 1200s (20-minute) boundary between last failure and newest clean
#      cycle warns (exit 2) with 1 clean cycle since
#
# Exits non-zero on the first violated expectation.
# Wired as checks.<system>.post-deploy-bank-sync-mesh-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="${BANK_SYNC_MESH_LIB:-$here/lib/bank-sync-mesh-seam.sh}"
BATTERY="${PDC_BATTERY:-$here/post-deploy-check.sh}"

fail() {
  printf 'SELFTEST FAIL: %s\n' "$*" >&2
  exit 1
}

[ -r "$LIB" ] || fail "bank-sync-mesh-seam.sh not readable at $LIB"

scratch="$(mktemp -d "${TMPDIR:-/tmp}/pdc-bank-sync-mesh.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

legs=0

# ── Leg 1: clean cycle (published=20 failed=0) passes ──────────────────
cat >"$scratch/clean.log" <<'LOG'
2027/01/02 10:00:00 INFO  starting bank-sync sync cycle
2027/01/02 10:00:12 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=20 failed=0
LOG

rc=0
out="$(bash "$LIB" <"$scratch/clean.log")" || rc=$?
[ "$rc" -eq 0 ] || fail "leg 1 (clean cycle): expected exit 0, got $rc (out: $out)"
case "$out" in
"PASS bank-sync mesh seam - "*"published=20"*"failed=0"*) ;;
*) fail "leg 1 (clean cycle): unexpected verdict: $out" ;;
esac
legs=$((legs + 1))
printf 'PASS leg 1: clean cycle (published=20 failed=0) -> %s\n' "$out"

# ── Leg 2: one mesh publish failed line fails and names balance_id ─────
cat >"$scratch/one-fail.log" <<'LOG'
2027/01/02 11:22:06 WARN  mesh publish failed balance_id=50739256 subject=mesh.banksync.transactions.v1
2027/01/02 11:22:07 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=19 failed=1
LOG

rc=0
out="$(bash "$LIB" <"$scratch/one-fail.log")" || rc=$?
[ "$rc" -ne 0 ] || fail "leg 2 (one publish failure): expected non-zero exit, got 0 (out: $out)"
case "$out" in
"FAIL bank-sync mesh seam - "*"balance_id=50739256 (1 failure)"*) ;;
*) fail "leg 2 (one publish failure): verdict must name balance_id=50739256 with count, got: $out" ;;
esac
legs=$((legs + 1))
printf 'PASS leg 2: single publish failure -> %s\n' "$out"

# ── Leg 3: empty journal warns and does not fail ───────────────────────
: >"$scratch/empty.log"

rc=0
out="$(bash "$LIB" <"$scratch/empty.log")" || rc=$?
[ "$rc" -eq 2 ] || fail "leg 3 (empty journal): expected WARN exit 2 (not FAIL, not PASS), got $rc (out: $out)"
case "$out" in
"WARN bank-sync mesh seam - "*) ;;
*) fail "leg 3 (empty journal): unexpected verdict: $out" ;;
esac
legs=$((legs + 1))
printf 'PASS leg 3: empty journal warns without failing -> %s\n' "$out"

# ── Leg 4: newer shape (skipped=, bytes=, max_payload=) fails with size ─
cat >"$scratch/newer-shape.log" <<'LOG'
2027/01/02 11:22:06 WARN  mesh publish failed balance_id=50739256 subject=mesh.banksync.transactions.v1 bytes=1048577 max_payload=1048576 error="nats: maximum payload exceeded"
2027/01/02 11:22:07 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=19 skipped=4 failed=1
LOG

rc=0
out="$(bash "$LIB" <"$scratch/newer-shape.log")" || rc=$?
[ "$rc" -ne 0 ] || fail "leg 4 (newer shape): expected non-zero exit, got 0 (out: $out)"
case "$out" in
"FAIL bank-sync mesh seam - "*"balance_id=50739256 (1 failure, bytes=1048577, max_payload=1048576)"*) ;;
*) fail "leg 4 (newer shape): verdict must print balance_id, bytes, and max_payload, got: $out" ;;
esac
legs=$((legs + 1))
printf 'PASS leg 4: newer shape (skipped=, bytes=, max_payload=) -> %s\n' "$out"

# ── Deduplication check: repeated balance_id listed once with count ────
cat >"$scratch/dedup.log" <<'LOG'
2027/01/02 11:00:00 WARN  mesh publish failed balance_id=50739256 subject=mesh.banksync.transactions.v1 bytes=1200000 max_payload=1048576 error="nats: maximum payload exceeded"
2027/01/02 11:15:00 WARN  mesh publish failed balance_id=50739256 subject=mesh.banksync.transactions.v1 bytes=1200050 max_payload=1048576 error="nats: maximum payload exceeded"
2027/01/02 11:15:01 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=19 skipped=4 failed=1
LOG

rc=0
out="$(bash "$LIB" <"$scratch/dedup.log")" || rc=$?
[ "$rc" -ne 0 ] || fail "dedup check: expected non-zero exit, got 0 (out: $out)"
case "$out" in
"FAIL bank-sync mesh seam - 2 publish failure(s) "*"balance_id=50739256 (2 failures, bytes=1200050, max_payload=1048576)"*) ;;
*) fail "dedup check: expected one balance_id=50739256 entry with count 2, got: $out" ;;
esac
count_mentions="$(printf '%s\n' "$out" | grep -o 'balance_id=50739256' | wc -l)"
[ "$count_mentions" -eq 1 ] || fail "dedup check: expected balance_id=50739256 listed once, saw $count_mentions in: $out"
legs=$((legs + 1))

# ── Leg 5: transient refusal 30 min before newest clean cycle warns ────
cat >"$scratch/healed-30m.log" <<'LOG'
2027/01/02 11:59:40 WARN  mesh publish failed balance_id=13633733 subject=mesh.banksync.transactions.v1
2027/01/02 11:59:42 WARN  mesh publish failed balance_id=12708707 subject=mesh.banksync.transactions.v1
2027/01/02 11:59:44 WARN  mesh publish failed balance_id=13633732 subject=mesh.banksync.transactions.v1
2027/01/02 11:59:47 WARN  mesh publish failed balance_id=12708708 subject=mesh.banksync.transactions.v1
2027/01/02 11:59:50 WARN  mesh publish failed balance_id=12708709 subject=mesh.banksync.transactions.v1
2027/01/02 12:00:10 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=6 failed=0
2027/01/02 12:14:50 WARN  mesh publish failed balance_id=50739256 subject=mesh.banksync.transactions.v1
2027/01/02 12:14:50 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=18 failed=1
2027/01/02 12:15:10 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=6 failed=0
2027/01/02 12:30:10 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=6 failed=0
2027/01/02 12:44:50 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=19 failed=0
LOG

rc=0
out="$(bash "$LIB" <"$scratch/healed-30m.log")" || rc=$?
[ "$rc" -eq 2 ] || fail "leg 5 (healed 30m): expected WARN exit 2, got $rc (out: $out)"
case "$out" in
"WARN bank-sync mesh seam - 6 publish failure(s)"*"2027/01/02 12:14:50"*"3 clean cycle(s) since"*) ;;
*) fail "leg 5 (healed 30m): verdict must name count, last failure time, and clean cycles since, got: $out" ;;
esac
legs=$((legs + 1))
printf 'PASS leg 5: transient refusal 30m before clean cycle -> %s\n' "$out"

# ── Leg 6: failure 5 min before newest cycle fails ─────────────────────
cat >"$scratch/recent-5m.log" <<'LOG'
2027/01/02 12:00:00 WARN  mesh publish failed balance_id=13633733 subject=mesh.banksync.transactions.v1
2027/01/02 12:05:00 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=6 failed=0
LOG

rc=0
out="$(bash "$LIB" <"$scratch/recent-5m.log")" || rc=$?
[ "$rc" -eq 3 ] || fail "leg 6 (recent 5m): expected FAIL exit 3, got $rc (out: $out)"
case "$out" in
"FAIL bank-sync mesh seam - "*"balance_id=13633733 (1 failure)"*) ;;
*) fail "leg 6 (recent 5m): unexpected verdict: $out" ;;
esac
legs=$((legs + 1))
printf 'PASS leg 6: failure 5m before newest cycle -> %s\n' "$out"

# ── Leg 7: failure after newest cycle fails ────────────────────────────
cat >"$scratch/fail-after-cycle.log" <<'LOG'
2027/01/02 12:00:00 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=6 failed=0
2027/01/02 12:15:00 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=6 failed=0
2027/01/02 12:20:00 WARN  mesh publish failed balance_id=12708707 subject=mesh.banksync.transactions.v1
LOG

rc=0
out="$(bash "$LIB" <"$scratch/fail-after-cycle.log")" || rc=$?
[ "$rc" -eq 3 ] || fail "leg 7 (failure after cycle): expected FAIL exit 3, got $rc (out: $out)"
case "$out" in
"FAIL bank-sync mesh seam - "*"balance_id=12708707 (1 failure)"*) ;;
*) fail "leg 7 (failure after cycle): unexpected verdict: $out" ;;
esac
legs=$((legs + 1))
printf 'PASS leg 7: failure after newest cycle -> %s\n' "$out"

# ── Leg 8: unstamped failed line fails even with newer stamped cycle ───
cat >"$scratch/unstamped-fail.log" <<'LOG'
WARN  mesh publish failed balance_id=13633733 subject=mesh.banksync.transactions.v1
2027/01/02 12:00:00 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=6 failed=0
2027/01/02 12:35:00 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=6 failed=0
LOG

rc=0
out="$(bash "$LIB" <"$scratch/unstamped-fail.log")" || rc=$?
[ "$rc" -eq 3 ] || fail "leg 8 (unstamped failed): expected FAIL exit 3, got $rc (out: $out)"
case "$out" in
"FAIL bank-sync mesh seam - "*"balance_id=13633733 (1 failure)"*) ;;
*) fail "leg 8 (unstamped failed): unexpected verdict: $out" ;;
esac
legs=$((legs + 1))
printf 'PASS leg 8: unstamped failed line -> %s\n' "$out"

# ── Leg 9: interleaved shape with 5m clean cycle after failure fails ───
cat >"$scratch/interleaved-5m.log" <<'LOG'
2027/01/02 12:00:00 WARN  mesh publish failed balance_id=50739256 subject=mesh.banksync.transactions.v1
2027/01/02 12:00:00 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=19 failed=1
2027/01/02 12:05:00 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=6 failed=0
LOG

rc=0
out="$(bash "$LIB" <"$scratch/interleaved-5m.log")" || rc=$?
[ "$rc" -eq 3 ] || fail "leg 9 (interleaved 5m): expected FAIL exit 3, got $rc (out: $out)"
case "$out" in
"FAIL bank-sync mesh seam - "*"balance_id=50739256 (1 failure)"*) ;;
*) fail "leg 9 (interleaved 5m): unexpected verdict: $out" ;;
esac
legs=$((legs + 1))
printf 'PASS leg 9: interleaved shape 5m after failure -> %s\n' "$out"

# ── Leg 10: exact 1200s boundary warns with 1 clean cycle since ────────
cat >"$scratch/healed-exact-1200s.log" <<'LOG'
2027/01/02 12:00:00 WARN  mesh publish failed balance_id=13633733 subject=mesh.banksync.transactions.v1
2027/01/02 12:20:00 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=6 failed=0
LOG

rc=0
out="$(bash "$LIB" <"$scratch/healed-exact-1200s.log")" || rc=$?
[ "$rc" -eq 2 ] || fail "leg 10 (exact 1200s): expected WARN exit 2, got $rc (out: $out)"
case "$out" in
"WARN bank-sync mesh seam - 1 publish failure(s)"*"2027/01/02 12:00:00"*"1 clean cycle(s) since"*) ;;
*) fail "leg 10 (exact 1200s): verdict must name count, last failure time, and 1 clean cycle since, got: $out" ;;
esac
legs=$((legs + 1))
printf 'PASS leg 10: exact 1200s boundary -> %s\n' "$out"

# ── Newer clean cycle with skipped= passes ─────────────────────────────
cat >"$scratch/clean-skipped.log" <<'LOG'
2027/01/02 11:15:01 INFO  mesh seam published subject=mesh.banksync.transactions.v1 published=19 skipped=4 failed=0
LOG

rc=0
out="$(bash "$LIB" <"$scratch/clean-skipped.log")" || rc=$?
[ "$rc" -eq 0 ] || fail "clean-skipped check: expected exit 0, got $rc (out: $out)"
case "$out" in
"PASS bank-sync mesh seam - "*"published=19 skipped=4 failed=0"*) ;;
*) fail "clean-skipped check: unexpected verdict: $out" ;;
esac

# ── Section runner integration check (if battery is present) ───────────
if [ -r "$BATTERY" ]; then
  grep -q 'lib/bank-sync-mesh-seam.sh' "$BATTERY" || fail "wiring: $BATTERY does not source lib/bank-sync-mesh-seam.sh"
  grep -q -- '--section-33-only' "$BATTERY" || fail "wiring: $BATTERY has no --section-33-only runner"
  grep -q '^bank_sync_mesh_seam_section$' "$BATTERY" || fail "wiring: $BATTERY main flow does not call bank_sync_mesh_seam_section"
  grep -q '=== §33 bank-sync mesh seam ===' "$BATTERY" || fail "wiring: $BATTERY prints no §33 header"

  section_out="$(
    PASS=0 FAIL=0 WARN=0
    # shellcheck disable=SC2329
    report_pass() { printf 'PASS %s\n' "$1"; PASS=$((PASS + 1)); }
    # shellcheck disable=SC2329
    report_warn() { printf 'WARN %s\n' "$1"; WARN=$((WARN + 1)); }
    # shellcheck disable=SC2329
    report_fail() { printf 'FAIL %s\n' "$1"; FAIL=$((FAIL + 1)); }
    # shellcheck source=/dev/null disable=SC1091
    source "$LIB"
    BANK_SYNC_MESH_JOURNAL_FILE="$scratch/clean.log" BANK_SYNC_MESH_SINCE="2027-01-02 10:00:00" bank_sync_mesh_seam_section
    BANK_SYNC_MESH_JOURNAL_FILE="$scratch/empty.log" BANK_SYNC_MESH_SINCE="2027-01-02 10:00:00" bank_sync_mesh_seam_section
    BANK_SYNC_MESH_JOURNAL_FILE="$scratch/newer-shape.log" BANK_SYNC_MESH_SINCE="2027-01-02 11:00:00" bank_sync_mesh_seam_section
    printf 'COUNTS PASS=%s WARN=%s FAIL=%s\n' "$PASS" "$WARN" "$FAIL"
  )"
  printf '%s\n' "$section_out" | grep -q '^PASS bank-sync mesh seam - .*published=20.*failed=0' ||
    fail "section runner integration (clean): unexpected output: $section_out"
  printf '%s\n' "$section_out" | grep -q '^WARN bank-sync mesh seam - ' ||
    fail "section runner integration (warn): unexpected output: $section_out"
  printf '%s\n' "$section_out" | grep -q '^FAIL bank-sync mesh seam - .*balance_id=50739256.*bytes=1048577.*max_payload=1048576' ||
    fail "section runner integration (fail): unexpected output: $section_out"
  printf '%s\n' "$section_out" | grep -q '^COUNTS PASS=1 WARN=1 FAIL=1$' ||
    fail "section runner integration: expected PASS=1 WARN=1 FAIL=1, got: $section_out"
fi

[ "$legs" -eq 10 ] || fail "expected 10 fixture legs, ran $legs"
printf 'post-deploy bank-sync mesh seam selftest: %d/10 legs passed\n' "$legs"
