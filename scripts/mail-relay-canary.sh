#!/usr/bin/env bash
# One canary mail through the mail relay (services.mail-relay.canary).
#
# Why: the relay's bounce rule pages only when something is sent, so a relay
# with no organic traffic stays silent while broken (read 2026-12-22: the
# relay accepted no send since at least 2026-11-22 and nothing was red). One
# mail a week through the client path every other sender uses (SMTP on
# loopback) closes that gap three ways: a canary the relay does not accept
# fails this unit (its onFailure toast), pages through the bounce rule (a
# bounce is a bounce), and turns mail_relay_canary_stale to 1 (the Gatus
# check "Mail Relay Canary").
#
# Inputs (environment): FROM, RCPT, SMTP_PORT (from lib/ports.nix through the
# module, never a literal here), MYORIGIN, WAIT_SECONDS (the relay verdict's
# deadline, default 90), QUEUE_WAIT_SECONDS (the queue id's, default 15).
#
# State (STATE_DIRECTORY, readable by the postfix-user metrics collector that
# derives the gauges from it): last-run on every run, last-accepted only when
# the relay relayed the canary (an older accepted canary outlives a failed
# run, so one bounce is not at once a stale relay), last-verdict and
# last-detail of the latest run.
#
# Exit: 0 when the relay's own line for this canary reads status=sent; 1 on
# a bounce, a deferral, a submission the relay refused (no queue id), no
# verdict within WAIT_SECONDS, or a journal that cannot be read (fail
# closed: an unreadable journal is no verdict).
set -euo pipefail

FROM="${FROM:?FROM is not set}"
RCPT="${RCPT:?RCPT is not set}"
SMTP_PORT="${SMTP_PORT:?SMTP_PORT is not set}"
MYORIGIN="${MYORIGIN:-$(hostname)}"
STATE_DIR="${STATE_DIRECTORY:-/var/lib/mail-relay-canary}"
WAIT_SECONDS="${WAIT_SECONDS:-90}"
QUEUE_WAIT_SECONDS="${QUEUE_WAIT_SECONDS:-15}"

# The metrics collector runs as the postfix user: everything written here is
# world-readable on purpose (the files hold epochs and the relay's verdict
# line, nothing secret).
umask 022
mkdir -p "$STATE_DIR"

NOW="$(date +%s)"
MID="mail-relay-canary-${NOW}-$$@${MYORIGIN}"
printf '%s\n' "$NOW" > "$STATE_DIR/last-run"

record() {
  printf '%s\n' "$1" > "$STATE_DIR/last-verdict"
  printf '%s\n' "$2" > "$STATE_DIR/last-detail"
  echo "mail-relay-canary: verdict=$1 message-id=<${MID}> $2" >&2
}

# The relay's journal is the only place a verdict exists: prove it is
# readable before anything is sent.
if ! journalctl -u postfix -n 1 --no-pager >/dev/null 2>&1; then
  record journal-unreadable "journalctl -u postfix cannot be read, nothing was sent"
  exit 1
fi

MAIL="$(mktemp)"
trap 'rm -f "$MAIL"' EXIT
{
  printf 'From: SystemNix mail relay canary <%s>\r\n' "$FROM"
  printf 'To: <%s>\r\n' "$RCPT"
  printf 'Subject: mail relay canary %s\r\n' "$MID"
  printf 'Date: %s\r\n' "$(date -R)"
  printf 'Message-ID: <%s>\r\n' "$MID"
  printf 'X-SystemNix-Canary: mail-relay\r\n'
  printf '\r\n'
  printf 'One mail a week through the relay, sent by mail-relay-canary.service.\r\n'
  printf 'It proves the relay still accepts a send; nothing to do when you read this.\r\n'
} > "$MAIL"

rc=0
curl --silent --show-error --max-time 60 \
  --url "smtp://127.0.0.1:${SMTP_PORT}" \
  --mail-from "$FROM" --mail-rcpt "$RCPT" --upload-file "$MAIL" || rc=$?
if [ "$rc" -ne 0 ]; then
  record submit-failed "curl could not submit the canary (exit ${rc}); journalctl -u postfix names the relay's answer"
  exit 1
fi

START="$NOW"
journal() {
  journalctl -u postfix --no-pager --output=short-unix --since "@${START}" 2>/dev/null
}

# The queue id: postfix's cleanup names the message id of the message it
# just entered ("<queue id>: message-id=<...>").
QID=""
deadline=$(( $(date +%s) + QUEUE_WAIT_SECONDS ))
while [ -z "$QID" ] && [ "$(date +%s)" -lt "$deadline" ]; do
  line="$(journal | grep -F -- "message-id=<${MID}>" | tail -n 1 || true)"
  if [ -n "$line" ]; then
    candidate="$(printf '%s\n' "$line" | awk '{ print $4 }')"
    candidate="${candidate%:}"
    if [ -n "$candidate" ] && [ -z "${candidate//[0-9A-Za-z]/}" ]; then
      QID="$candidate"
    fi
  fi
  [ -n "$QID" ] || sleep 1
done
if [ -z "$QID" ]; then
  record no-queue-id "no cleanup line for message-id=<${MID}> within ${QUEUE_WAIT_SECONDS}s: the relay refused the submission (journalctl -u postfix since $(date -d "@${START}" -R))"
  exit 1
fi

# The relay's own verdict for that queue id. The first one wins: a deferral
# is a relay that did not get the mail through.
verdict=""
detail=""
deadline=$(( $(date +%s) + WAIT_SECONDS ))
while [ -z "$verdict" ] && [ "$(date +%s)" -lt "$deadline" ]; do
  line="$(journal | grep -E -- "postfix/smtp\[[0-9]+\]: ${QID}: .*status=(sent|bounced|deferred)" | tail -n 1 || true)"
  if [ -n "$line" ]; then
    verdict="$(printf '%s\n' "$line" | grep -oE -- 'status=(sent|bounced|deferred)' | cut -d= -f2)"
    detail="$(printf '%s\n' "$line" | grep -oE -- 'status=.*')"
  fi
  [ -n "$verdict" ] || sleep 2
done

case "${verdict}" in
  sent)
    printf '%s\n' "$NOW" > "$STATE_DIR/last-accepted"
    record sent "$detail"
    ;;
  bounced | deferred)
    record "$verdict" "$detail"
    exit 1
    ;;
  *)
    record no-verdict "no relay verdict for queue id ${QID} within ${WAIT_SECONDS}s"
    exit 1
    ;;
esac
