#!/usr/bin/env bash
# Mail-relay outcome collector body (textfile collector), shared by the
# mail-relay-verdicts systemd unit and its fixture selftest
# (scripts/test-mail-relay-verdicts-collector.sh + the mail-relay-verdicts-selftest
# flake check — the tested artifact is the SAME repo file the unit runs).
#
# The 2026-11-11 Resend outage class: artmann.tech silently lost domain
# verification and EVERY outbound application mail bounced with
# `550 The artmann.tech domain is not verified` for HOURS while the
# pipeline reported success at the client hop (send-hardening closure
# session, docs/status/2026-11-11_09-20 §d.1). The postfix CLIENT 250 is
# local truth only; the relay-hop journal line is the verdict. This
# collector reads those verdicts from the persistent journal between the
# stored resume point and NOW, and renders mail-relay-verdicts.prom:
#
#   node_mail_relay_sent_total            cumulative relay-accepted sends (state file)
#   node_mail_relay_bounced_total         cumulative relay rejections (state file)
#                                         of real mail; a null-sender message
#                                         (a bounce's own non-delivery
#                                         notification) is NOT a bounce
#   node_mail_relay_ndr_rejected_total    cumulative relay rejections of
#                                         null-sender messages (state file):
#                                         senders are never told of those
#                                         bounces (Resend refuses MAIL FROM <>)
#   node_mail_relay_deferred_total        cumulative deferred (transient) relay attempts
#   node_mail_relay_bounces_last_window   rejections inside the rolling window
#   node_mail_relay_bounce_over_threshold 1|0 — window rejections >= THRESHOLD
#   node_mail_relay_last_outcome          0 sent / 1 bounced / 2 deferred (latest relay line)
#   node_mail_relay_last_rejection_class  0 none/other, 1 domain-unverified,
#                                         2 quota/rate-limit, 3 invalid-from
#   node_mail_relay_last_bounce_epoch     unix epoch of the newest rejection (0 = none)
#   node_mail_relay_scrape_errors         1 = journal read failed (fail-closed:
#                                         never a silently frozen collector)
#                                         (the queue-depth leg was REMOVED
#                                         2026-11-16: queue depth is
#                                         services.mail-relay's mail-relay-metrics
#                                         concern (mail_relay_queue_messages), and
#                                         postqueue's showq socket lives under a
#                                         0750 postfix:postdrop dir this root unit
#                                         (CAP_FOWNER-only bounding set) can never
#                                         traverse — it failed EVERY run with
#                                         EACCES and held scrape_errors at 1
#                                         permanently, masking real scrape
#                                         failures)
#
# Why null-sender lines are told apart (2026-12-26, read live 2026-12-24
# 05:01:05): postfix answers every relay bounce with a non-delivery
# notification sent as `from=<>`, the relay rejects that too (`550 Invalid
# from field`), and its relay-hop line looks like any other bounce. So each
# real bounce counted twice, and the NDR's class 3 (invalid-from) overwrote
# the bounce's real class in the same run: five bounces of 2026-12-24/25 read
# class 3 in SigNoz and never class 1. qmgr logs the envelope sender when a
# message enters the queue; those lines name the null senders.
#
# Configuration via environment:
#   OUT         destination .prom path (atomic via mktemp+mv)
#   TEXTFILE_DIR parent dir to mkdir -p (sticky textfile dir)
#   STATE_DIR   state + rolling-window file directory
#   THRESHOLD   bounce_over flips to 1 at this many rejections in the window
#   WINDOW      rolling window length in seconds
#   JOURNALCTL  optional override for tests (defaults to journalctl on PATH)
set -eu

OUT="${OUT:?OUT required}"
TEXTFILE_DIR="${TEXTFILE_DIR:?TEXTFILE_DIR required}"
STATE_DIR="${STATE_DIR:?STATE_DIR required}"
THRESHOLD="${THRESHOLD:?THRESHOLD required}"
WINDOW="${WINDOW:?WINDOW required}"

: "${JOURNALCTL:=journalctl}"

mkdir -p "${TEXTFILE_DIR}"
TMP="$(mktemp "${TEXTFILE_DIR}/mail-relay-verdicts.prom.XXXXXX")"
chmod 644 "$TMP"
STATE="$STATE_DIR/state"
STATE_TMP="$(mktemp)"
EVENTS=""
WINDOW_TMP=""
NULL_SENDERS=""
trap 'rm -f "$TMP" "$STATE_TMP" "$EVENTS" "$WINDOW_TMP" "$NULL_SENDERS"' EXIT

NOW="$(date +%s)"

scrape_errors=0
sent_delta=0
bounced_delta=0
deferred_delta=0
ndr_delta=0
last_outcome=3 # 3 = no relay traffic observed this run
last_class=0
last_bounce_epoch=0

# Resume from the stored journal timestamp; first run reads only the last
# 15 minutes so a fresh deployment does not replay the entire outage
# history into one giant delta (the usb-flap first-run precedent).
since=0
if [ -f "$STATE" ]; then
  # The fifth field (null-sender rejections) is absent in a state file of
  # an earlier collector: it then starts at 0.
  read -r sent_total bounced_total deferred_total since ndr_total <"$STATE" 2>/dev/null || true
  sent_total="${sent_total:-0}"
  bounced_total="${bounced_total:-0}"
  deferred_total="${deferred_total:-0}"
  since="${since:-0}"
  ndr_total="${ndr_total:-0}"
else
  sent_total=0
  bounced_total=0
  deferred_total=0
  ndr_total=0
  since=$((NOW - 900))
fi

EVENTS="$(mktemp)"
WINDOW_TMP="$(mktemp)"

# Relay-hop verdicts only: postfix/smtp transport lines that reached a
# relay (the end-of-DATA hop — the client-250 acceptance lines never
# appear under postfix/smtp). grep exits 1 on a zero-match window —
# healthy, not an error.
"$JOURNALCTL" -u postfix --output=short-unix --since "@$since" --until "@$NOW" 2>/dev/null |
  grep -E 'postfix/smtp\[[0-9]+\]: .*\[[0-9.]+\]:[0-9]+.*status=' >"$EVENTS" || true
# Null-sender queue ids: the messages postfix entered the queue with `from=<>`
# (a bounce's own non-delivery notification, any other DSN). Their relay
# lines are rejections of notifications, not of mail anyone sent. One extra
# journal walk, only in a run that saw a bounce, from a quarter of an hour
# before the window: the NDR follows its bounce by seconds, and a run
# boundary can fall between the two lines.
NULL_SENDERS="$(mktemp)"
if grep -q 'status=bounced' "$EVENTS"; then
  lookback=$((since > 900 ? since - 900 : 0))
  "$JOURNALCTL" -u postfix --output=short-unix --since "@$lookback" --until "@$NOW" 2>/dev/null |
    awk '$3 ~ /^postfix\/qmgr\[[0-9]+\]:$/ && $4 ~ /^[0-9A-Z]+:$/ && $5 == "from=<>," { print substr($4, 1, length($4) - 1) }' >"$NULL_SENDERS" || true
fi
# Fail-closed probe: journalctl itself must still answer.
if ! "$JOURNALCTL" -u postfix -n 1 >/dev/null 2>&1; then
  scrape_errors=1
fi

# Classify each relay line and tally.
mkdir -p "$STATE_DIR"
: >"$WINDOW_TMP"
while IFS= read -r line; do
  [ -n "$line" ] || continue
  epoch="$(printf '%s\n' "$line" | awk '{ print $1 }' | cut -d. -f1)"
  case "$epoch" in *[!0-9]* | "") continue ;; esac
  case "$line" in
  *'status=sent'*)
    sent_delta=$((sent_delta + 1))
    last_outcome=0
    ;;
  *'status=bounced'*)
    qid="$(printf '%s\n' "$line" | awk '{ print $4 }')"
    qid="${qid%:}"
    if [ -n "$qid" ] && grep -qxF -- "$qid" "$NULL_SENDERS" 2>/dev/null; then
      ndr_delta=$((ndr_delta + 1))
      continue
    fi
    bounced_delta=$((bounced_delta + 1))
    last_outcome=1
    last_bounce_epoch="$epoch"
    echo "$epoch" >>"$WINDOW_TMP"
    case "$line" in
    *'not verified'*) last_class=1 ;;
    *quota* | *"rate limit"*) last_class=2 ;;
    *"Invalid \`from\`"*) last_class=3 ;;
    *) last_class=0 ;;
    esac
    ;;
  *'status=deferred'*)
    deferred_delta=$((deferred_delta + 1))
    last_outcome=2
    ;;
  esac
done <"$EVENTS"

# Rolling rejection window: append this run's bounce epochs to the
# persisted window, prune past-cutoff entries.
WINDOW_FILE="$STATE_DIR/window"
touch "$WINDOW_FILE"
cat "$WINDOW_TMP" >>"$WINDOW_FILE" 2>/dev/null || true
awk -v cutoff="$((NOW - WINDOW))" '$1 >= cutoff' "$WINDOW_FILE" >"$WINDOW_TMP" 2>/dev/null || true
mv "$WINDOW_TMP" "$WINDOW_FILE"
bounces_window="$(wc -l <"$WINDOW_FILE")"
case "$bounces_window" in *[!0-9]* | "")
  bounces_window=0
  scrape_errors=1
  ;;
esac
over=0
[ "$bounces_window" -ge "$THRESHOLD" ] && over=1 || true

sent_total=$((sent_total + sent_delta))
bounced_total=$((bounced_total + bounced_delta))
deferred_total=$((deferred_total + deferred_delta))
ndr_total=$((ndr_total + ndr_delta))

{
  echo "# HELP node_mail_relay_sent_total Relay-accepted (status=sent) outbound transactions, cumulative across boots (state-persisted)"
  echo "# TYPE node_mail_relay_sent_total counter"
  echo "node_mail_relay_sent_total $sent_total"
  echo "# HELP node_mail_relay_bounced_total Relay-rejected (status=bounced) outbound transactions of real mail, cumulative (the 2026-11-11 domain-unverified outage class); a null-sender message's rejection is not counted here (node_mail_relay_ndr_rejected_total)"
  echo "# TYPE node_mail_relay_bounced_total counter"
  echo "node_mail_relay_bounced_total $bounced_total"
  echo "# HELP node_mail_relay_ndr_rejected_total Null-sender messages (a bounce's own non-delivery notification) the relay rejected, cumulative: those senders are never told of the bounce"
  echo "# TYPE node_mail_relay_ndr_rejected_total counter"
  echo "node_mail_relay_ndr_rejected_total $ndr_total"
  echo "# HELP node_mail_relay_deferred_total Deferred (transient) relay attempts, cumulative"
  echo "# TYPE node_mail_relay_deferred_total counter"
  echo "node_mail_relay_deferred_total $deferred_total"
  echo "# HELP node_mail_relay_bounces_last_window Rejections inside the rolling ${WINDOW}s window"
  echo "# TYPE node_mail_relay_bounces_last_window gauge"
  echo "node_mail_relay_bounces_last_window $bounces_window"
  echo "# HELP node_mail_relay_bounce_over_threshold 1 when window rejections meet the alert threshold"
  echo "# TYPE node_mail_relay_bounce_over_threshold gauge"
  echo "node_mail_relay_bounce_over_threshold $over"
  echo "# HELP node_mail_relay_last_outcome 0 sent / 1 bounced / 2 deferred / 3 no traffic this run (latest relay line)"
  echo "# TYPE node_mail_relay_last_outcome gauge"
  echo "node_mail_relay_last_outcome $last_outcome"
  echo "# HELP node_mail_relay_last_rejection_class 0 none/other, 1 domain-unverified, 2 quota/rate-limit, 3 invalid-from"
  echo "# TYPE node_mail_relay_last_rejection_class gauge"
  echo "node_mail_relay_last_rejection_class $last_class"
  echo "# HELP node_mail_relay_last_bounce_epoch Unix epoch of the most recent relay rejection (0 = none)"
  echo "# TYPE node_mail_relay_last_bounce_epoch gauge"
  echo "node_mail_relay_last_bounce_epoch $last_bounce_epoch"
  echo "# HELP node_mail_relay_scrape_errors Nonzero when the journal read failed (fail-closed)"
  echo "# TYPE node_mail_relay_scrape_errors gauge"
  echo "node_mail_relay_scrape_errors $scrape_errors"
} >"$TMP"
mv "$TMP" "$OUT"
echo "$sent_total $bounced_total $deferred_total $NOW $ndr_total" >"$STATE_TMP"
mv "$STATE_TMP" "$STATE"
