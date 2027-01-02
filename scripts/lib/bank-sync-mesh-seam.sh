#!/usr/bin/env bash
# bank-sync-mesh-seam — post-deploy §33: bank-sync's NATS JetStream publish
# seam (mesh.banksync.transactions.v1).
#
# Reads bank-sync's journal (-o cat) on stdin, prints one verdict line
# (PASS / WARN / FAIL), and returns the verdict's exit code:
#   0  PASS — at least one cycle published since the switch and none failed
#   2  WARN — no cycle published since the switch, or failures healed (>=1200s
#             before the newest clean published cycle with none since)
#   3  FAIL — unhealed or unstamped `mesh publish failed` since the switch
#
# Exit codes mirror post-deploy-check.sh (0 PASS, 1/3 FAIL, 2 WARN).
# Coreutils, grep, sed, awk only; dual sourced/executed so post-deploy-check.sh
# sources the section function while standalone callers and fixture tests pipe
# journal text straight into this file.

bank_sync_switch_time() {
  local epoch=""
  epoch="$(stat -c %Y "${BANK_SYNC_MESH_CURRENT_SYSTEM:-/run/current-system}" 2>/dev/null || true)"
  case "$epoch" in
  '' | *[!0-9]*) date -d '-1 hour' '+%F %T' ;;
  *) date -d "@$epoch" '+%F %T' ;;
  esac
}

bank_sync_mesh_seam_verdict() {
  local parsed summary total_fail cycles pub_total fail_cycles skipped_cycles last_skipped unstamped_fail clean_since
  local last_fail_ts last_pub_ts bal_failures fail_iso pub_iso fail_epoch pub_epoch elapsed
  parsed="$(awk '
    BEGIN {
      total_fail = 0
      cycles = 0
      pub_total = 0
      fail_cycles = 0
      skipped_cycles = 0
      last_skipped = 0
      unstamped_fail = 0
      unstamped_pub = 0
      last_fail_ts = ""
      last_pub_ts = ""
      nclean = 0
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
      if ($1 ~ /^[0-9]{4}\/[0-9]{2}\/[0-9]{2}$/ && $2 ~ /^[0-9]{2}:[0-9]{2}:[0-9]{2}$/) {
        ts = $1 " " $2
      } else {
        ts = ""
      }
      if ($0 ~ /(WARN[[:space:]]+mesh publish failed([[:space:]]|$)|msg="mesh publish failed")/) {
        bid = kv_val($0, "balance_id")
        if (bid == "") bid = "unknown"
        bytes = kv_val($0, "bytes")
        if (bytes == "") bytes = kv_val($0, "size")
        maxp = kv_val($0, "max_payload")
        if (maxp == "") maxp = kv_val($0, "limit")
        total_fail++
        if (ts == "") {
          unstamped_fail = 1
        } else if (last_fail_ts == "" || ts > last_fail_ts) {
          last_fail_ts = ts
        }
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
        if (f ~ /^[0-9]+$/ && f + 0 > 0) {
          fail_cycles += f + 0
        } else if (ts != "") {
          nclean++
          clean_ts[nclean] = ts
        }
        if (s != "") {
          skipped_cycles = 1
          if (s ~ /^[0-9]+$/) last_skipped = s + 0
        }
        if (ts == "") {
          unstamped_pub = 1
          last_pub_ts = ""
        } else if (!unstamped_pub && (last_pub_ts == "" || ts > last_pub_ts)) {
          last_pub_ts = ts
        }
        next
      }
    }
    END {
      clean_since = 0
      if (unstamped_fail == 0 && last_fail_ts != "") {
        for (i = 1; i <= nclean; i++) {
          if (clean_ts[i] > last_fail_ts) clean_since++
        }
      }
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
      if (bal == "") bal = "-"
      printf "%d %d %d %d %d %d %d %d|%s|%s|%s\n", total_fail, cycles, pub_total, fail_cycles, skipped_cycles, last_skipped, unstamped_fail, clean_since, last_fail_ts, last_pub_ts, bal
    }
  ')"
  IFS='|' read -r summary last_fail_ts last_pub_ts bal_failures <<<"$parsed"
  read -r total_fail cycles pub_total fail_cycles skipped_cycles last_skipped unstamped_fail clean_since <<<"$summary"

  if [ "${total_fail:-0}" -gt 0 ]; then
    if [ "${unstamped_fail:-0}" -eq 0 ] && [ -n "$last_fail_ts" ] && [ -n "$last_pub_ts" ]; then
      fail_iso="${last_fail_ts//\//-}"
      pub_iso="${last_pub_ts//\//-}"
      fail_epoch="$(date -d "$fail_iso" +%s 2>/dev/null || true)"
      pub_epoch="$(date -d "$pub_iso" +%s 2>/dev/null || true)"
      case "$fail_epoch" in '' | *[!0-9]*) fail_epoch="" ;; esac
      case "$pub_epoch" in '' | *[!0-9]*) pub_epoch="" ;; esac
      if [ -n "$fail_epoch" ] && [ -n "$pub_epoch" ]; then
        elapsed=$((pub_epoch - fail_epoch))
        if [ "$elapsed" -ge 1200 ]; then
          printf 'WARN bank-sync mesh seam - %s publish failure(s) (last %s), %s clean cycle(s) since (%s)\n' \
            "$total_fail" "$last_fail_ts" "${clean_since:-0}" "${bal_failures:-balance_id=unknown}"
          return 2
        fi
      fi
    fi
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
  local since="${BANK_SYNC_MESH_SINCE:-}" journal_text="" verdict="" rc=0
  if [ -n "${BANK_SYNC_MESH_JOURNAL_FILE:-}" ]; then
    journal_text="$(cat "$BANK_SYNC_MESH_JOURNAL_FILE" 2>/dev/null || true)"
    since="${since:-the fixture journal}"
    verdict="$(printf '%s\n' "$journal_text" | bank_sync_mesh_seam_verdict)" || rc=$?
    verdict="${verdict} (since ${since})"
  else
    if [ -z "$since" ]; then
      since="$(bank_sync_switch_time)"
    fi
    journal_text="$(journalctl -u bank-sync.service --no-pager -q -o cat --since "$since" 2>/dev/null || true)"
    verdict="$(printf '%s\n' "$journal_text" | bank_sync_mesh_seam_verdict)" || rc=$?
    verdict="${verdict} (since ${since})"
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
