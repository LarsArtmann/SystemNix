#!/usr/bin/env bash
# Pocket ID mail send failures (textfile collector for node_exporter).
#
# Why (2026-12-26): Pocket ID sends straight to Resend on :465, outside the
# mail relay, so the relay's bounce rule never sees its failures, and the
# Gatus "Pocket ID" probe reads /healthz. A broken SMTP path sat from
# 2026-08-18 to 2026-09-06 with zero alerts. In the 30 days to 2026-12-26
# the unit logged no send at all (a login code by mail, an API-key expiry
# notice, the test mail of the admin UI), so nothing proves it can send.
#
# What it reads: Pocket ID 2.19.3 wraps every failed send in one of two
# error fragments (backend/internal/email/module.go: "failed to send email:"
# and "failed to configure emailer:"), and every caller logs or returns it
# (read in the source at tag v2.19.3):
#   ERR Failed to send one-time access token email error="failed to send email: ..."
#   ERR Failed to send expiring API key notification email ... error="failed to send email: ..."
#   ERR Request failed ... http_path=/api/application-configuration/test-email error="failed to send email: ..."
# The two fragments therefore catch every failure path, whichever caller
# sent the mail. A send that succeeds logs nothing anywhere, so successes
# cannot be counted from the journal: an absence of failures is all this
# collector can say, and the weekly relay canary is the active proof.
#
# Exports (one owner per prom file):
#   node_pocket_id_mail_failed_total          cumulative send failures
#   node_pocket_id_mail_failures_last_window  failures inside the rolling window
#   node_pocket_id_mail_last_failure_epoch    unix epoch of the newest failure (0 = none)
#   node_pocket_id_mail_scrape_errors         1 = the journal could not be read
#                                             (fail closed: never a silently frozen collector)
#
# Environment:
#   OUT         destination .prom path (atomic via mktemp+mv)
#   TEXTFILE_DIR parent dir to mkdir -p (sticky textfile dir)
#   STATE_DIR   state + rolling-window file directory
#   WINDOW      rolling window length in seconds
#   JOURNALCTL  optional override for tests (defaults to journalctl on PATH)
set -eu

OUT="${OUT:?OUT required}"
TEXTFILE_DIR="${TEXTFILE_DIR:?TEXTFILE_DIR required}"
STATE_DIR="${STATE_DIR:?STATE_DIR required}"
WINDOW="${WINDOW:?WINDOW required}"

: "${JOURNALCTL:=journalctl}"

mkdir -p "${TEXTFILE_DIR}"
TMP="$(mktemp "${TEXTFILE_DIR}/pocket-id-mail-failures.prom.XXXXXX")"
chmod 644 "$TMP"
STATE="$STATE_DIR/state"
RAW=""
EVENTS=""
WINDOW_TMP=""
trap 'rm -f "$TMP" "$RAW" "$EVENTS" "$WINDOW_TMP"' EXIT

NOW="$(date +%s)"

scrape_errors=0
last_failure_epoch=0

# Resume from the stored journal timestamp; a first run reads only the last
# 15 minutes so a fresh deployment does not replay old failures into one
# giant delta.
if [ -f "$STATE" ]; then
  read -r failed_total since last_failure_epoch <"$STATE" 2>/dev/null || true
  failed_total="${failed_total:-0}"
  since="${since:-0}"
  last_failure_epoch="${last_failure_epoch:-0}"
else
  failed_total=0
  since=$((NOW - 900))
fi
case "$failed_total" in
  '' | *[!0-9]*) failed_total=0 ;;
esac
case "$since" in
  '' | *[!0-9]*) since=$((NOW - 900)) ;;
esac
case "$last_failure_epoch" in
  '' | *[!0-9]*) last_failure_epoch=0 ;;
esac

RAW="$(mktemp)"
EVENTS="$(mktemp)"
WINDOW_TMP="$(mktemp)"

rc=0
"$JOURNALCTL" -u pocket-id --no-pager --output=short-unix --since "@$since" --until "@$NOW" >"$RAW" 2>/dev/null || rc=$?
if [ "$rc" -ne 0 ]; then
  # No read, no verdict: the counters stay where the state left them and
  # the state is not advanced, so the next good run reads this window again.
  echo "pocket-id-mail-failures: journalctl -u pocket-id exited $rc; no failure count this run" >&2
  scrape_errors=1
  failed_delta=0
else
  # short-unix puts the epoch first; the two fragments sit anywhere in the
  # line (inside a quoted error="..."), so no field is parsed beyond that.
  # grep exits 1 on a window without a failure: healthy, not an error.
  grep -E 'failed to send email|failed to configure emailer' "$RAW" | awk '{ print int($1) }' >"$EVENTS" || true
  failed_delta="$(wc -l <"$EVENTS" | tr -d ' ')"
  newest="$(tail -n 1 "$EVENTS" 2>/dev/null || true)"
  if [ -n "$newest" ]; then
    last_failure_epoch="$newest"
  fi
fi

failed_total=$((failed_total + failed_delta))

# The rolling window: the events still inside it, the stored ones and this
# run's, pruned by age. The stored copy keeps a window's worth, so a run
# after a pause still finds the events its own read starts too late for.
{
  if [ -f "$STATE_DIR/window" ]; then
    cat "$STATE_DIR/window"
  fi
  cat "$EVENTS"
} | awk -v cut="$((NOW - WINDOW))" '$1 >= cut' >"$WINDOW_TMP"
in_window="$(wc -l <"$WINDOW_TMP" | tr -d ' ')"

{
  echo "# HELP node_pocket_id_mail_failed_total Mail sends Pocket ID reported as failed (failed to send email / failed to configure emailer in its journal), cumulative"
  echo "# TYPE node_pocket_id_mail_failed_total counter"
  echo "node_pocket_id_mail_failed_total $failed_total"
  echo "# HELP node_pocket_id_mail_failures_last_window Mail send failures Pocket ID logged inside the rolling window"
  echo "# TYPE node_pocket_id_mail_failures_last_window gauge"
  echo "node_pocket_id_mail_failures_last_window $in_window"
  echo "# HELP node_pocket_id_mail_last_failure_epoch Unix time of the newest mail send failure Pocket ID logged (0 = none)"
  echo "# TYPE node_pocket_id_mail_last_failure_epoch gauge"
  echo "node_pocket_id_mail_last_failure_epoch $last_failure_epoch"
  echo "# HELP node_pocket_id_mail_scrape_errors 1 when the journal could not be read this run"
  echo "# TYPE node_pocket_id_mail_scrape_errors gauge"
  echo "node_pocket_id_mail_scrape_errors $scrape_errors"
} >"$TMP"
mv "$TMP" "$OUT"

if [ "$scrape_errors" -eq 0 ]; then
  awk -v cut="$((NOW - WINDOW))" '$1 >= cut' "$WINDOW_TMP" >"$STATE_DIR/window.new"
  mv "$STATE_DIR/window.new" "$STATE_DIR/window"
  printf '%s %s %s\n' "$failed_total" "$NOW" "$last_failure_epoch" >"$STATE.new"
  mv "$STATE.new" "$STATE"
fi

echo "pocket-id-mail-failures: failed=$failed_total (+$failed_delta) in_window=$in_window last=$last_failure_epoch scrape_errors=$scrape_errors"
