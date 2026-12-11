# shellcheck shell=bash
# Shared metric-absence classifier for the pre-deploy §10 gate.
# Sourced (NEVER executed) by scripts/pre-deploy-check.sh and
# scripts/test-pre-deploy-metrics.sh — the classification cascade is
# the part of the gate whose WARN-vs-FAIL decision decides whether a
# deploy is blocked, so it is fixture-tested (the 2026-09-02 lesson:
# gate logic with no tests twice blocked the deploy carrying its own
# fix).
#
# The sourcer MUST define before calling:
#   pass/warn/fail   — reporting helpers (may be stubs in tests)
#   METRICS_FILE     — the merged live /metrics body to grep
#   KNOWN_NEW_METRICS — space-separated metrics shipping in THIS deploy
#   MONITOR365_METRICS / MONITOR365_UP
#   DISCORDSYNC_METRICS / DISCORDSYNC_API_UP
#   CV_METRICS / CV_ENDPOINT_UP
#   BANKSYNC_METRICS / BANKSYNC_UP
#   FORGEJO_SCAN_FAILED / POCKET_ID_SCAN_FAILED / TEXTFILE_SCRAPE_ERROR
#   NODE_EXPORTER_UP    (false only when the exporter probe itself failed;
#                         unset reads as up, so the default stays fail-closed)
metrics_gate_classify_absence() {
  local metric="$1"
  # Anchor: the metric-name charset is [a-zA-Z0-9_:], so the char after the
  # exact name must be a NON-name char (space, '{', EOL). A bare prefix match
  # here would classify `foo` as present when only `foo_total` exists — the
  # exact phantom-green this gate exists to block (fixture: Prefix Collision).
  if grep -qE "^${metric}([^a-zA-Z0-9_:]|\$)|^# HELP ${metric} |^# TYPE ${metric} " "$METRICS_FILE"; then
    # Self-cleaning loan list: an entry ALREADY present in the running
    # system's /metrics no longer needs its loan — keeping it would mask a
    # future genuine phantom-metric regression under the same name. WARN
    # (never block): the gate's job here is to nag the retirement.
    # Aggregation (2026-09-15): up to 3 stale loans warn individually
    # (visibility); beyond that the per-metric lines are noise — collect and
    # let metrics_gate_stale_loan_summary emit ONE line.
    if echo "$KNOWN_NEW_METRICS" | grep -qw "$metric"; then
      METRICS_GATE_STALE_LOAN_NAMES="${METRICS_GATE_STALE_LOAN_NAMES:-} $metric"
      if [ "$(echo ${METRICS_GATE_STALE_LOAN_NAMES:-} | wc -w)" -le 3 ]; then
        warn "Metric '$metric' present but STILL LISTED in KNOWN_NEW_METRICS — retire the stale loan entry (it masks phantom regressions)"
      fi
    else
      pass "Metric '$metric' present"
    fi
  elif echo "$KNOWN_NEW_METRICS" | grep -qw "$metric"; then
    warn "Metric '$metric' absent (known new metric in this deploy — will appear post-switch)"
  elif echo "$MONITOR365_METRICS" | grep -qw "$metric" && [ "$MONITOR365_UP" = false ]; then
    warn "Metric '$metric' absent (Monitor365 endpoint down — not a phantom metric)"
  elif echo "$DISCORDSYNC_METRICS" | grep -qw "$metric" && [ "$DISCORDSYNC_API_UP" = false ]; then
    warn "Metric '$metric' absent (discordsync endpoint down/stopped — not a phantom metric)"
  elif echo "$CV_METRICS" | grep -qw "$metric" && [ "$CV_ENDPOINT_UP" = false ]; then
    warn "Metric '$metric' absent (cv /metrics answers 401 to the unauthenticated probe — auth-gated, not a phantom metric; the authenticated gatus check owns its visibility)"
  elif echo "$BANKSYNC_METRICS" | grep -qw "$metric" && [ "$BANKSYNC_UP" = false ]; then
    warn "Metric '$metric' absent (bank-sync :8097 down — infrastructure signal, not a phantom metric; the gatus Bank-Sync checks own the outage alerting)"
  elif [ "$FORGEJO_SCAN_FAILED" = true ]; then
    warn "Metric '$metric' absent — running system reports forgejo mirror journal scan FAILED (system_forgejo_mirror_scrape_errors=1): fail-closed absence, infrastructure signal"
  elif [ "$POCKET_ID_SCAN_FAILED" = true ]; then
    warn "Metric '$metric' absent — running system reports pocket-id SQLITE_BUSY journal scan FAILED (system_pocket_id_busy_scrape_errors=1): fail-closed absence, infrastructure signal"
  elif [ "$TEXTFILE_SCRAPE_ERROR" = true ]; then
    warn "Metric '$metric' absent — node exporter textfile collector broken on the RUNNING system (see node_textfile_scrape_error above): infrastructure signal, deploy the collector fix"
  elif [ "${NODE_EXPORTER_UP:-true}" = false ]; then
    # 2026-12-11: the exporter probe itself timed out in an I/O storm while
    # the exporter was alive, and 77 metrics it serves read as phantom. An
    # answer that never came is no evidence of absence.
    warn "Metric '$metric' absent (node exporter endpoint unreachable: infrastructure signal, not a phantom verdict; the gatus checks that scrape it own the outage alerting)"
  else
    fail "Metric '$metric' ABSENT — Gatus health check will be permanently RED (phantom metric)"
    return 1
  fi
}

# Call AFTER the per-metric classify loop: emits the aggregated stale-loan
# WARN when more than 3 accumulated (individual warns are suppressed past 3
# inside metrics_gate_classify_absence).
metrics_gate_stale_loan_summary() {
  local count
  count=$(echo ${METRICS_GATE_STALE_LOAN_NAMES:-} | wc -w)
  if [ "$count" -gt 3 ]; then
    warn "$count stale loan entries already live in /metrics (aggregate — retire them from KNOWN_NEW_METRICS; each masks phantom regressions under its name):${METRICS_GATE_STALE_LOAN_NAMES}"
  fi
}
