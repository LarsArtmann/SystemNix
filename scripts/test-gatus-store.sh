#!/usr/bin/env bash
# Selftest for scripts/lib/gatus-store.sh (the Gatus store reads of
# scripts/verify-deployment.sh, 2026-12-31): the certificate-expiration count
# names the endpoints whose newest results carry such a condition, the result
# window is load-bearing from both sides, an empty store answers 0, a store
# that cannot be read answers nothing and fails, and the verification script
# is wired to the library and no longer to the sign-in-gated status route
# (which answered 401 to the probe that stood there: a FAIL on every run).
# Exits non-zero on the first violated expectation. Wired as
# checks.<system>.verify-deployment-gatus-selftest.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="$HERE/lib/gatus-store.sh"
SCRIPT="${1:-$HERE/verify-deployment.sh}"
# shellcheck source=lib/gatus-store.sh disable=SC1091
source "$LIB"

fail() {
  echo "SELFTEST FAIL: $*"
  exit 1
}
PASS=0
ok() { PASS=$((PASS + 1)); }
expect() { # expect <description> <got> <expected>
  if [ "$2" = "$3" ]; then ok; else fail "$1: got '$2', expected '$3'"; fi
}

scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
DB="$scratch/gatus.db"

command -v sqlite3 >/dev/null 2>&1 || fail "sqlite3 is not on the PATH"

# The two tables and columns the query reads, in the shape Gatus 5.38 writes.
make_store() { # make_store <db>
  sqlite3 "$1" '
    CREATE TABLE endpoint_results (endpoint_result_id INTEGER PRIMARY KEY, endpoint_id INTEGER NOT NULL);
    CREATE TABLE endpoint_result_conditions (
      endpoint_result_condition_id INTEGER PRIMARY KEY,
      endpoint_result_id INTEGER NOT NULL REFERENCES endpoint_results(endpoint_result_id) ON DELETE CASCADE,
      condition TEXT NOT NULL,
      success INTEGER NOT NULL
    );'
}
# add_result <db> <result id> <endpoint id> <condition>... -> one result with its conditions
add_result() {
  local db="$1" rid="$2" eid="$3"
  shift 3
  sqlite3 "$db" "INSERT INTO endpoint_results VALUES ($rid, $eid);"
  local cond
  for cond in "$@"; do
    sqlite3 "$db" "INSERT INTO endpoint_result_conditions (endpoint_result_id, condition, success) VALUES ($rid, '$cond', 1);"
  done
}

make_store "$DB"
add_result "$DB" 1 11 "[CERTIFICATE_EXPIRATION] > 720h" "[STATUS] == 200"
add_result "$DB" 2 12 "[BODY] == pat(*ok*)" "[STATUS] == 200"
add_result "$DB" 3 11 "[CERTIFICATE_EXPIRATION] (0s) > 168h" "[STATUS] == 200"

expect "one endpoint carries a certificate condition" "$(gatus_tls_endpoint_count "$DB")" "1"

# The window: a third certificate endpoint whose results are older than the
# window does not count, and counts again when the window covers them.
add_result "$DB" 50003 13 "[CERTIFICATE_EXPIRATION] > 168h" "[STATUS] == 200"
expect "a certificate endpoint outside the newest 30000 results does not count" "$(gatus_tls_endpoint_count "$DB")" "1"
expect "the window names the endpoint inside it" \
  "$(GATUS_RESULT_WINDOW=100000 gatus_tls_endpoint_count "$DB")" "2"

# An empty store answers 0 (a reading), an unreadable store answers nothing.
EMPTY="$scratch/empty.db"
make_store "$EMPTY"
expect "an empty store reads 0" "$(gatus_tls_endpoint_count "$EMPTY")" "0"
out="$(gatus_tls_endpoint_count "$scratch/missing.db")"
expect "an unreadable store answers nothing" "$out" ""
if gatus_tls_endpoint_count "$scratch/missing.db" >/dev/null 2>&1; then
  fail "an unreadable store must fail"
fi
ok

# Wiring: the verification script reads the store through this library and
# asks the sign-in-gated route for nothing.
grep -q 'lib/gatus-store.sh' "$SCRIPT" || fail "verify-deployment.sh does not source lib/gatus-store.sh"
ok
grep -q 'gatus_tls_endpoint_count' "$SCRIPT" || fail "verify-deployment.sh does not call gatus_tls_endpoint_count"
ok
if grep -v '^[[:space:]]*#' "$SCRIPT" | grep -q 'endpoints/status'; then fail "verify-deployment.sh still calls the sign-in-gated status route"; fi
ok
grep -v '^[[:space:]]*#' "$SCRIPT" | grep -q 'localhost:9410/health' || fail "verify-deployment.sh does not read /health for liveness"
ok

echo "PASS: $PASS checks (gatus-store)"
