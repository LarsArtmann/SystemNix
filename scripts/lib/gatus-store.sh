#!/usr/bin/env bash
# Reads from the sqlite store of Gatus (2026-12-31).
#
# The status API is gated by the sign-in: /api/v1/endpoints/status answers
# 401 without a bearer token, on loopback too, and the routes that answer
# without one list no endpoint (/health is {"status":"UP"}, /api/v1/config
# 54 bytes). An operator script reads what the collector reads: the store
# (docs/agents/monitoring.md, "Read ONE check's verdict from gatus's sqlite").
# scripts/verify-deployment.sh is the consumer.
#
#   gatus_store_query DB SQL       the rows; nothing and rc 1 when the store
#                                  cannot be read. A store the caller may not
#                                  read is read through sudo -n.
#   gatus_tls_endpoint_count DB    the endpoints whose newest results carry a
#                                  certificate-expiration condition (the newest
#                                  GATUS_RESULT_WINDOW results, about an hour
#                                  on evo-x2: 387 endpoints); nothing and rc 1
#                                  when the store cannot be read, so an
#                                  unreadable store never reads as "no check".
#
# Sourced by scripts/verify-deployment.sh; scripts/test-gatus-store.sh is
# its selftest (checks.<system>.verify-deployment-gatus-selftest).

GATUS_RESULT_WINDOW="${GATUS_RESULT_WINDOW:-30000}"

gatus_store_query() { # gatus_store_query <db> <sql>
  local db="$1" sql="$2"
  if [ -r "$db" ]; then
    sqlite3 -readonly "$db" "$sql" 2>/dev/null
  else
    sudo -n sqlite3 -readonly "$db" "$sql" 2>/dev/null
  fi
}

gatus_tls_endpoint_count() { # gatus_tls_endpoint_count <db>
  local db="$1" out
  out="$(gatus_store_query "$db" "
    SELECT COUNT(DISTINCT r.endpoint_id)
    FROM endpoint_result_conditions c
    JOIN endpoint_results r ON r.endpoint_result_id = c.endpoint_result_id
    WHERE r.endpoint_result_id > (SELECT MAX(endpoint_result_id) - ${GATUS_RESULT_WINDOW} FROM endpoint_results)
      AND c.condition LIKE '%CERTIFICATE_EXPIRATION%';")" || return 1
  [ -n "$out" ] || return 1
  printf '%s\n' "$out"
}
