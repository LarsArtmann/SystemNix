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
#                                  cannot be read, rc 2 without a store path.
#                                  A store the caller may not read is read
#                                  through sudo -n.
#   gatus_store_window DB          how many newest results the count reads:
#                                  GATUS_RESULT_WINDOW (30000) at least, and
#                                  four times more while the window is younger
#                                  than GATUS_RESULT_SPAN seconds (7200), so
#                                  an hourly check is always inside however
#                                  dense the stream of results; at most
#                                  GATUS_RESULT_WINDOW_MAX (16 windows).
#   gatus_tls_endpoint_count DB    the endpoints whose results in that window
#                                  carry a certificate-expiration condition
#                                  (7 on evo-x2 on 2026-12-31; two of them
#                                  report once an hour); nothing and rc 1
#                                  when the store cannot be read, so an
#                                  unreadable store never reads as "no check".
#
# Sourced by scripts/verify-deployment.sh; scripts/test-gatus-store.sh is
# its selftest (checks.<system>.verify-deployment-gatus-selftest).

GATUS_RESULT_WINDOW="${GATUS_RESULT_WINDOW:-30000}"
GATUS_RESULT_SPAN="${GATUS_RESULT_SPAN:-7200}"
GATUS_RESULT_WINDOW_MAX="${GATUS_RESULT_WINDOW_MAX:-$((GATUS_RESULT_WINDOW * 16))}"

gatus_store_query() { # gatus_store_query <db> <sql>
  [ -n "${1:-}" ] || { echo "gatus_store_query: no store path given" >&2; return 2; }
  local db="$1" sql="$2"
  if [ -r "$db" ]; then
    sqlite3 -readonly "$db" "$sql" 2>/dev/null
  else
    sudo -n sqlite3 -readonly "$db" "$sql" 2>/dev/null
  fi
}

gatus_store_window() { # gatus_store_window <db>
  local db="$1" window="$GATUS_RESULT_WINDOW" oldest cutoff
  cutoff="$(date -u -d "-${GATUS_RESULT_SPAN} seconds" '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" || {
    printf '%s\n' "$window"
    return 0
  }
  # Gatus writes "2026-12-31 19:51:49.230804196 +0000 UTC"; the cutoff has the
  # same leading date and time, so the two compare as text.
  while :; do
    oldest="$(gatus_store_query "$db" "
      SELECT MIN(timestamp) FROM endpoint_results
      WHERE endpoint_result_id > (SELECT MAX(endpoint_result_id) - ${window} FROM endpoint_results);")" || break
    case "$oldest" in '' | NULL) break ;; esac
    [[ "$oldest" < "$cutoff" ]] && break
    [ "$window" -ge "$GATUS_RESULT_WINDOW_MAX" ] && break
    window=$((window * 4))
    [ "$window" -gt "$GATUS_RESULT_WINDOW_MAX" ] && window="$GATUS_RESULT_WINDOW_MAX"
  done
  printf '%s\n' "$window"
}

gatus_tls_endpoint_count() { # gatus_tls_endpoint_count <db>
  [ -n "${1:-}" ] || { echo "gatus_tls_endpoint_count: no store path given" >&2; return 2; }
  local db="$1" out window
  window="$(gatus_store_window "$db")" || return 1
  out="$(gatus_store_query "$db" "
    SELECT COUNT(DISTINCT r.endpoint_id)
    FROM endpoint_result_conditions c
    JOIN endpoint_results r ON r.endpoint_result_id = c.endpoint_result_id
    WHERE r.endpoint_result_id > (SELECT MAX(endpoint_result_id) - ${window} FROM endpoint_results)
      AND c.condition LIKE '%CERTIFICATE_EXPIRATION%';")" || return 1
  [ -n "$out" ] || return 1
  printf '%s\n' "$out"
}
