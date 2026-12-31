#!/usr/bin/env bash
# Post-deploy verification script for SystemNix TODO items
# Run this on evo-x2 after deployment to verify blocked items

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

PASS=0
FAIL=0
WARN=0

log_pass() {
  echo -e "${GREEN}✓${NC} $1"
  ((PASS++)) || true
}
log_fail() {
  echo -e "${RED}✗${NC} $1"
  ((FAIL++)) || true
}
log_warn() {
  echo -e "${YELLOW}⚠${NC} $1"
  ((WARN++)) || true
}
log_info() { echo -e "  → $1"; }

echo "=== SystemNix Post-Deploy Verification ==="
echo "Date: $(date)"
echo ""

# --- Priority 0: Hermes Follow-up -------------------------------------------

echo "--- Hermes Status ---"

if systemctl is-active --quiet hermes.service; then
  log_pass "hermes.service is active"
else
  log_fail "hermes.service is NOT active"
fi

# Check GLM-5.1 rate limit in logs
log_info "Checking GLM-5.1 rate limit logs (last 50 lines)..."
_hermes_log=$(journalctl -u hermes --since "24 hours ago" -n 50 --no-pager 2>/dev/null || true)
if echo "$_hermes_log" | grep -qi "rate.*limit\|429\|402"; then
  log_warn "Rate limit errors found in hermes logs — investigate GLM-5.1 usage"
  echo "$_hermes_log" | grep -i "rate.*limit\|429\|402" | tail -5 || true
else
  log_pass "No rate limit errors in last 24h"
fi

# Check hermes git remote access
# The key sits in a directory only hermes reads (0700): the caller's own -f
# reads an installed key as missing whenever the caller is not hermes or
# root (2026-12-31, a FAIL on every run from the primary user's shell), so
# hermes answers the read.
if [ -f /home/hermes/.ssh/id_ed25519 ] || sudo -n -u hermes test -f /home/hermes/.ssh/id_ed25519 2>/dev/null; then
  log_pass "hermes SSH key installed"
  _ssh_out=$(sudo -u hermes ssh -o ConnectTimeout=5 -T git@github.com 2>&1 || true)
  if echo "$_ssh_out" | grep -q "successfully authenticated"; then
    log_pass "hermes GitHub SSH authentication works"
  else
    log_warn "hermes GitHub SSH not yet configured — add deploy key to GitHub"
  fi
else
  log_fail "hermes SSH key missing — run scripts/hermes-setup/"
fi

# Check essential Hermes env vars (Discord token is required for the bot gateway)
if sudo -n -u hermes grep -q '^[[:space:]]*DISCORD_BOT_TOKEN=' /home/hermes/.env 2>/dev/null; then
  log_pass "DISCORD_BOT_TOKEN present in hermes .env"
else
  log_warn "DISCORD_BOT_TOKEN missing from hermes .env — check sops template + redeploy"
fi

# Check fallback_model config
if sudo -n -u hermes grep -q '^fallback_model' /home/hermes/config.yaml 2>/dev/null; then
  log_pass "fallback_model configured in hermes config.yaml"
  sudo -n -u hermes grep '^fallback_model' /home/hermes/config.yaml | head -1
else
  log_warn "fallback_model not set in config.yaml — run: sudo -u hermes hermes config set fallback_model <model>"
fi

# --- Priority 1: Deploy & Verify ---------------------------------------------

echo ""
echo "--- Boot Performance ---"
# The TOTAL is the duration after the LAST '=' — the first durations on the
# line are the firmware/loader/kernel legs (the old first-match grep reported
# the FIRMWARE leg as "boot time"). Handles "3.662s" and "12min 3.662s".
BOOT_TIME=unknown
_analyze_total=$(systemd-analyze 2>/dev/null | head -1 | awk -F'=' '{
  line = $NF
  mins = 0
  if (match(line, /[0-9]+min/)) { mins = substr(line, RSTART, RLENGTH - 3) + 0 }
  if (match(line, /[0-9]+(\.[0-9]+)?s/)) {
    printf "%.1fs", mins * 60 + substr(line, RSTART, RLENGTH - 1) + 0
  }
}') || true
if [ -n "$_analyze_total" ]; then
  BOOT_TIME="$_analyze_total"
fi
if [ "$BOOT_TIME" != "unknown" ]; then
  # Extract numeric value
  BT_NUM=$(echo "$BOOT_TIME" | sed 's/s//')
  if awk -v t="$BT_NUM" 'BEGIN{exit !(t<60)}' 2>/dev/null; then
    log_pass "Boot time: $BOOT_TIME (target: <60s)"
  else
    log_warn "Boot time: $BOOT_TIME (target: ~35s, investigate if >60s)"
  fi
else
  log_warn "Could not determine boot time — run: systemd-analyze"
fi

echo ""
echo "--- SigNoz Verification ---"

# Check SigNoz is reachable
if curl -sf --max-time 10 --compressed http://localhost:8080/api/v1/health 2>/dev/null | grep -q "ok\|healthy"; then
  log_pass "SigNoz health check OK"
else
  log_fail "SigNoz not reachable on localhost:8080"
fi

# Check the Discord alert channel: the provisioner deploys it into SigNoz (the
# sops key of the channel, `signoz-provision`), no design writes a webhook file
# under /var/lib/signoz any more, and a validator posts no test alert. The
# channel's delivery is not read here (the open row "SigNoz rule→Discord
# delivery E2E dry-fire" carries it).
log_info "SigNoz Discord channel: deployed by signoz-provision, its delivery not read by this script"

# Check provisioned dashboards: every live dashboard is the one its file
# renders (the provisioner's own test, shared with the post-deploy battery).
# The v1 path stood here and answered the frontend's HTML, so the count was 0
# on every run (2026-12-31); the list is the v2 API on the SigNoz port.
# shellcheck source=lib/signoz-dashboards-drift.sh disable=SC1091
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/signoz-dashboards-drift.sh"
PORT_SIGNOZ="${PORT_SIGNOZ:-8080}"
# shellcheck disable=SC2329  # the three adapters are invoked by the sourced library
report_pass() { log_pass "$*"; }
# shellcheck disable=SC2329
report_fail() { log_fail "$*"; }
# shellcheck disable=SC2329
report_skip() { log_warn "$*"; }
systemnix_signoz_dashboards_drift

# Check alert rules
log_info "Checking SigNoz alert rules..."
RULE_COUNT=$(curl -sf --max-time 10 --compressed "http://localhost:8080/api/v3/rules?limit=100" 2>/dev/null | grep -o '"id"' | wc -l) || true
RULE_COUNT="${RULE_COUNT:-0}"
if [ "$RULE_COUNT" -gt 0 ]; then
  log_pass "SigNoz alert rules active: $RULE_COUNT"
else
  log_warn "No SigNoz alert rules found"
fi

echo ""
echo "--- Gatus Verification ---"

# The status API is gated by the sign-in: /api/v1/endpoints/status answered
# 401 to the probe that stood here, a FAIL on every run. Liveness is /health;
# the checks are read from the store through scripts/lib/gatus-store.sh.
# shellcheck source=lib/gatus-store.sh disable=SC1091
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/gatus-store.sh"
GATUS_DB="${GATUS_DB:-/var/lib/gatus/gatus.db}"

if [[ "$(curl -sf --max-time 10 --compressed http://localhost:9410/health 2>/dev/null)" == *'"status"'* ]]; then
  log_pass "Gatus reachable on localhost:9410 (/health)"
else
  log_fail "Gatus not reachable on localhost:9410"
fi

# TLS certificate expiry monitoring, read from the store as the collector reads it
TLS_ENDPOINTS="$(gatus_tls_endpoint_count "$GATUS_DB")" || TLS_ENDPOINTS=""
if [ -n "$TLS_ENDPOINTS" ]; then
  if [ "$TLS_ENDPOINTS" -gt 0 ]; then
    log_pass "TLS certificate expiry checks in Gatus: $TLS_ENDPOINTS endpoint(s) in the newest results"
  else
    log_warn "No TLS certificate expiry check in Gatus's newest results"
  fi
else
  log_warn "Gatus store not readable, certificate checks not read: $GATUS_DB (run with sudo)"
fi

echo ""
echo "--- General System Health ---"

# Memory/swap (Gatus should be monitoring these)
MEM_USED=$(free -m | awk '/^Mem:/{print $3}')
MEM_TOTAL=$(free -m | awk '/^Mem:/{print $2}')
SWAP_USED=$(free -m | awk '/^Swap:/{print $3}')
log_info "Memory: ${MEM_USED}MB / ${MEM_TOTAL}MB used, Swap: ${SWAP_USED}MB used"

# BTRFS snapshot health
# btrbk root snapshots live under /mnt/btrfs-root/.snapshots/ (dot dir,
# subvolid=5 toplevel) — the old '@snapshots' path never existed, so this
# audit silently warned "not mounted" forever.
if [ -d /mnt/btrfs-root/.snapshots ]; then
  LATEST=$(ls -t /mnt/btrfs-root/.snapshots 2>/dev/null | head -1 || true)
  if [ -n "$LATEST" ]; then
    AGE=$((($(date +%s) - $(stat -c %Y "/mnt/btrfs-root/.snapshots/$LATEST" 2>/dev/null || echo 0)) / 86400))
    if [ "$AGE" -le 3 ]; then
      log_pass "BTRFS snapshot fresh: $LATEST (${AGE}d old)"
    else
      log_warn "BTRFS snapshot stale: $LATEST (${AGE}d old)"
    fi
  else
    log_warn "No BTRFS snapshots found"
  fi
else
  log_warn "BTRFS snapshot directory not mounted"
fi

# Disk usage for /data
DATA_USAGE=$(df -h /data 2>/dev/null | awk 'NR==2 {print $5}' | sed 's/%//' || echo "100")
if [ "$DATA_USAGE" -lt 90 ]; then
  log_pass "/data disk usage: ${DATA_USAGE}%"
else
  log_warn "/data disk usage high: ${DATA_USAGE}%"
fi

echo ""
echo "=== Verification Summary ==="
echo -e "${GREEN}Passed:${NC} $PASS"
echo -e "${YELLOW}Warnings:${NC} $WARN"
echo -e "${RED}Failed:${NC} $FAIL"

if [ "$FAIL" -eq 0 ] && [ "$WARN" -eq 0 ]; then
  echo -e "${GREEN}All checks passed!${NC}"
  exit 0
elif [ "$FAIL" -eq 0 ]; then
  echo -e "${YELLOW}All critical checks passed, $WARN warnings to review.${NC}"
  exit 0
else
  echo -e "${RED}$FAIL checks failed — manual intervention required.${NC}"
  exit 1
fi
