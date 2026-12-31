#!/usr/bin/env bash
# Selftest for scripts/lib/gatus-store.sh (the Gatus store reads of
# scripts/verify-deployment.sh, 2026-12-31): the certificate-expiration count
# names the endpoints whose results in the window carry such a condition, the
# result window is load-bearing from both sides and grows while the stream of
# results is denser than the span it must cover (two of the seven endpoints
# report once an hour), an empty store answers 0, a store that cannot be read
# answers nothing and fails, a missing store path is refused by name, and the
# verification script is wired to the library and no longer to the
# sign-in-gated status route (which answered 401 to the probe that stood
# there: a FAIL on every run), reads the hermes files through hermes (a 0700
# home read as missing on every run) and the dashboards through the drift
# library (the v1 path answered the frontend's HTML: a count of 0 on every
# run). Exits non-zero on the first violated expectation. Wired as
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

command -v sqlite3 >/dev/null 2>&1 || fail "sqlite3 is not on the PATH"

# The two tables and the columns the queries read, in the shape Gatus 5.38
# writes (a result's timestamp is "2026-12-31 19:51:49.230804196 +0000 UTC").
make_store() { # make_store <db>
  sqlite3 "$1" '
    CREATE TABLE endpoint_results (
      endpoint_result_id INTEGER PRIMARY KEY,
      endpoint_id INTEGER NOT NULL,
      timestamp TIMESTAMP NOT NULL
    );
    CREATE TABLE endpoint_result_conditions (
      endpoint_result_condition_id INTEGER PRIMARY KEY,
      endpoint_result_id INTEGER NOT NULL REFERENCES endpoint_results(endpoint_result_id) ON DELETE CASCADE,
      condition TEXT NOT NULL,
      success INTEGER NOT NULL
    );'
}
# stamp <seconds ago> -> the text Gatus writes for a result of that age
stamp() { date -u -d "-$1 seconds" '+%Y-%m-%d %H:%M:%S.000000000 +0000 UTC'; }
# add_result <db> <result id> <endpoint id> <seconds ago> <condition>... -> one result with its conditions
add_result() {
  local db="$1" rid="$2" eid="$3" age="$4"
  shift 4
  sqlite3 "$db" "INSERT INTO endpoint_results VALUES ($rid, $eid, '$(stamp "$age")');"
  local cond
  for cond in "$@"; do
    sqlite3 "$db" "INSERT INTO endpoint_result_conditions (endpoint_result_id, condition, success) VALUES ($rid, '$cond', 1);"
  done
}
# add_stream <db> <first id> <endpoint id> <seconds the stream spans> -> 30000 results without conditions
add_stream() {
  sqlite3 "$1" "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 30000)
    INSERT INTO endpoint_results (endpoint_result_id, endpoint_id, timestamp)
    SELECT $2 + i - 1, $3,
           datetime('now', '-' || CAST(($4.0 * (30001 - i)) / 30000 AS INTEGER) || ' seconds') || '.000000000 +0000 UTC'
    FROM n;"
}

DB="$scratch/gatus.db"
make_store "$DB"
add_result "$DB" 900001 11 0 "[CERTIFICATE_EXPIRATION] > 720h" "[STATUS] == 200"
add_result "$DB" 900002 12 0 "[BODY] == pat(*ok*)" "[STATUS] == 200"
add_result "$DB" 900003 11 0 "[CERTIFICATE_EXPIRATION] (0s) > 168h" "[STATUS] == 200"

expect "one endpoint carries a certificate condition" "$(gatus_tls_endpoint_count "$DB")" "1"

# The window, from both sides: a third certificate endpoint whose last result
# is three hours old, below the window, does not count; a window that reaches
# it names it.
add_result "$DB" 7 13 10800 "[CERTIFICATE_EXPIRATION] > 168h" "[STATUS] == 200"
expect "a certificate endpoint whose last result is below the window does not count" \
  "$(gatus_tls_endpoint_count "$DB")" "1"
expect "a window that reaches the old result names that endpoint too" \
  "$(GATUS_RESULT_WINDOW=100000 gatus_tls_endpoint_count "$DB")" "2"

# The window grows while the newest results are younger than the span: a
# stream of 30000 results inside ten minutes, and the hourly certificate
# check 90 minutes old just below the default window.
DENSE="$scratch/dense.db"
make_store "$DENSE"
add_result "$DENSE" 1 51 5400 "[CERTIFICATE_EXPIRATION] > 720h" "[STATUS] == 200"
add_stream "$DENSE" 2 50 600
expect "a stream denser than the span does not hide the hourly check" "$(gatus_tls_endpoint_count "$DENSE")" "1"
expect "such a window grows to its cap" "$(gatus_store_window "$DENSE")" "480000"

# A stream whose newest 30000 results span three hours keeps the window.
SPREAD="$scratch/spread.db"
make_store "$SPREAD"
add_result "$SPREAD" 1 51 5400 "[CERTIFICATE_EXPIRATION] > 720h" "[STATUS] == 200"
add_stream "$SPREAD" 2 50 10800
sqlite3 "$SPREAD" "INSERT INTO endpoint_result_conditions (endpoint_result_id, condition, success) VALUES (2, '[CERTIFICATE_EXPIRATION] > 720h', 1);"
expect "a window that spans the span stays as configured" "$(gatus_store_window "$SPREAD")" "30000"
expect "the check inside that window counts" "$(gatus_tls_endpoint_count "$SPREAD")" "1"

# An empty store answers 0 (a reading), an unreadable store answers nothing,
# a missing path is refused by name.
EMPTY="$scratch/empty.db"
make_store "$EMPTY"
expect "an empty store reads 0" "$(gatus_tls_endpoint_count "$EMPTY")" "0"
out="$(gatus_tls_endpoint_count "$scratch/missing.db")"
expect "an unreadable store answers nothing" "$out" ""
if gatus_tls_endpoint_count "$scratch/missing.db" >/dev/null 2>&1; then
  fail "an unreadable store must fail"
fi
ok
rc=0
out="$(gatus_tls_endpoint_count 2>&1)" || rc=$?
expect "a call without a store path fails with 2" "$rc" "2"
case "$out" in
  *"no store path given"*) ok ;;
  *) fail "a call without a store path must name the missing path: got '$out'" ;;
esac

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

# Wiring of the reads the same pass found blind beside the Gatus block (the
# same lesson: a read that cannot see its file is a dead check, never a
# reading): the hermes files are read through hermes (their directory is
# 0700), the dashboards through the drift library (the v1 path answered the
# frontend's HTML), and the validator posts no test alert.
grep -q 'sudo -n -u hermes test -f /home/hermes/.ssh/id_ed25519' "$SCRIPT" || fail "verify-deployment.sh reads the hermes key with the caller's own -f"
ok
grep -qF "sudo -n -u hermes grep -q '^[[:space:]]*DISCORD_BOT_TOKEN=' /home/hermes/.env" "$SCRIPT" || fail "verify-deployment.sh reads the bot token line with the caller's own eyes"
ok
grep -qF "sudo -n -u hermes grep -q '^fallback_model' /home/hermes/config.yaml" "$SCRIPT" || fail "verify-deployment.sh reads the fallback model with the caller's own eyes"
ok
grep -qF "sudo -n -u hermes grep '^fallback_model' /home/hermes/config.yaml" "$SCRIPT" || fail "verify-deployment.sh prints the fallback model line with the caller's own eyes"
ok
grep -q 'systemnix_signoz_dashboards_drift' "$SCRIPT" || fail "verify-deployment.sh does not read the dashboards through the drift library"
ok
if grep -v '^[[:space:]]*#' "$SCRIPT" | grep -q 'api/v1/dashboards'; then fail "verify-deployment.sh still asks the v1 dashboards path"; fi
ok
if grep -v '^[[:space:]]*#' "$SCRIPT" | grep -q 'test alert'; then fail "verify-deployment.sh posts a test alert"; fi
ok

echo "PASS: $PASS checks (gatus-store)"
