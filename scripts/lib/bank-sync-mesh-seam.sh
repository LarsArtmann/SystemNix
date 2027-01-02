#!/usr/bin/env bash
# bank-sync-mesh-seam — post-deploy §33: bank-sync's NATS JetStream publish
# seam (mesh.banksync.transactions.v1).
#
# Reads bank-sync's journal (-o cat) on stdin, prints one verdict line
# (PASS / WARN / FAIL), and returns the verdict's exit code:
#   0  PASS — at least one cycle published since the switch and none failed
#   2  WARN — no cycle published and none failed since the switch
#   3  FAIL — at least one `mesh publish failed` line since the switch
#
# Exit codes match post-deploy-check.sh (0 PASS, 1 advisory FAIL, 3 regression
# FAIL), with 2 for WARN so a caller can tell WARN from FAIL without parsing
# the line. Uses coreutils, grep, sed, awk only; dual sourced/executed so
# post-deploy-check.sh sources the section function while standalone callers
# and fixture tests pipe journal text straight into this file.

bank_sync_switch_time() {
  local epoch=""
  epoch="$(stat -c %Y "${BANK_SYNC_MESH_CURRENT_SYSTEM:-/run/current-system}" 2>/dev/null || true)"
  case "$epoch" in
  '' | *[!0-9]*) date -d '-1 hour' '+%F %T' ;;
  *) date -d "@$epoch" '+%F %T' ;;
  esac
}

bank_sync_mesh_seam_verdict() {
  local parsed total_fail cycles pub_total fail_cycles skipped_cycles bal_failures
  parsed="$(awk '
    BEGIN {
      total_fail = 0
      cycles = 0
      pub_total = 0
      fail_cycles = 0
      skipped_cycles = 0
      has_skipped = 0
      last_skipped = 0
      nb = 0
    }
    function kv_val(line, key,   n, i, parts, k, v) {
      n = split(line, parts, /[[:space:]]+/)
      for (i = 1; i <= n; i++) {
        if (index(parts[i], "=") > 0) {
          k = substr(parts[i], 1, index(parts[i], "=") - 1)
          if (k == key) {
            v = substr(parts[i], index(parts[i], "=") + 1)
            return v
          }
        }
      }
      return ""
    }
    /^([0-9]{4}\/[0-9]{2}\/[0-9]{2}[[:space:]]+[0-9]{2}:[0-9]{2}:[0-9]{2}[[:space:]]+)?(WARN|INFO)[[:space:]]+/ {
      if ($0 ~ /(WARN[[:space:]]+mesh publish failed([[:space:]]|$)|msg="mesh publish failed")/) {
        bid = kv_val($0, "balance_id")
        if (bid == "") bid = "unknown"
        bytes = kv_val($0, "bytes")
        if (bytes == "") bytes = kv_val($0, "size")
        maxp = kv_val($0, "max_payload")
        if (maxp == "") maxp = kv_val($0, "limit")
        total_fail++
        if (!(bid in b_idx)) {
          nb++
          b_idx[bid] = nb
          b_order[nb] = bid
        }
        b_count[bid]++
        if (bytes != "") b_bytes[bid] = bytes
        if (maxp != "") b_maxp[bid] = maxp
        next
      }
      if ($0 ~ /(INFO[[:space:]]+mesh seam published([[:space:]]|$)|msg="mesh seam published")/) {
        cycles++
        p = kv_val($0, "published")
        f = kv_val($0, "failed")
        s = kv_val($0, "skipped")
        if (p ~ /^[0-9]+$/) pub_total += p + 0
        if (f ~ /^[0-9]+$/ && f + 0 > 0) fail_cycles += f + 0
        if (s != "") {
          has_skipped = 1
          if (s ~ /^[0-9]+$/) last_skipped = s + 0
        }
        next
      }
    }
    END {
      summary = total_fail " " cycles " " pub_total " " fail_cycles " " has_skipped " " last_skipped
      bal = ""
      for (i = 1; i <= nb; i++) {
        id = b_order[i]
        entry = "balance_id=" id " (" b_count[id] " failure"
        if (b_count[id] != 1) entry = entry "s"
        if ((id in b_bytes) && (id in b_maxp)) {
          entry = entry ", bytes=" b_bytes[id] ", max_payload=" b_maxp[id]
        } else if (id in b_bytes) {
          entry = entry ", bytes=" b_bytes[id]
        } else if (id in b_maxp) {
          entry = entry ", limit=" b_maxp[id]
        }
        entry = entry ")"
        if (bal != "") bal = bal "; "
        bal = bal entry
      }
      printf "%s\t%s\n", summary, bal
    }
  ')"
  IFS=$'\t' read -r total_fail cycles pub_total fail_cycles skipped_cycles last_skipped bal_failures <<<"$parsed"

  if [ "${total_fail:-0}" -gt 0 ]; then
    printf 'FAIL bank-sync mesh seam - %s publish failure(s) across %s cycle(s) since switch (%s)\n' \
      "$total_fail" "${cycles:-0}" "${bal_failures:-balance_id=unknown}"
    return 3
  fi

  if [ "${cycles:-0}" -gt 0 ]; then
    if [ "${fail_cycles:-0}" -gt 0 ]; then
      printf 'FAIL bank-sync mesh seam - %s cycle(s) reported failed=%s with published=%s since switch\n' \
        "$cycles" "$fail_cycles" "${pub_total:-0}"
      return 3
    fi
    if [ "${skipped_cycles:-0}" -eq 1 ]; then
      printf 'PASS bank-sync mesh seam - %s cycle(s) since switch (published=%s skipped=%s failed=0)\n' \
        "$cycles" "${pub_total:-0}" "${last_skipped:-0}"
    else
      printf 'PASS bank-sync mesh seam - %s cycle(s) since switch (published=%s failed=0)\n' \
        "$cycles" "${pub_total:-0}"
    fi
    return 0
  fi

  printf 'WARN bank-sync mesh seam - no mesh seam published line since switch (cycle may not have run yet)\n'
  return 2
}

bank_sync_mesh_seam_section() {
  local since="" journal_text="" verdict="" rc=0
  if [ -n "${BANK_SYNC_MESH_JOURNAL_FILE:-}" ]; then
    journal_text="$(cat "$BANK_SYNC_MESH_JOURNAL_FILE" 2>/dev/null || true)"
    since="${BANK_SYNC_MESH_SINCE:-the fixture journal}"
    verdict="$(printf '%s\n' "$journal_text" | bank_sync_mesh_seam_verdict)" || rc=$?
  elif [ -n "${BANK_SYNC_MESH_CURRENT_SYSTEM:-}" ]; then
    since="$(bank_sync_switch_time)"
    journal_text="$(journalctl -u bank-sync.service --no-pager -q -o cat --since "$since" 2>/dev/null || true)"
    verdict="$(printf '%s\n' "$journal_text" | bank_sync_mesh_seam_verdict)" || rc=$?
    verdict="${verdict} (since ${since})"
  else
    verdict="$(journalctl -u bank-sync.service --no-pager -q -o cat --since '-2 hours' 2>/dev/null | bank_sync_mesh_seam_verdict)" || rc=$?
  fi

  case "$rc" in
  0) report_pass "${verdict#PASS }" ;;
  2) report_warn "${verdict#WARN }" ;;
  *) report_fail "${verdict#FAIL }" ;;
  esac
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  set -euo pipefail
  bank_sync_mesh_seam_verdict
fi
