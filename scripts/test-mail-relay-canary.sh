#!/usr/bin/env bash
# Fixture selftest of scripts/mail-relay-canary.sh (one canary mail through
# the relay) and scripts/mail-relay-canary-metrics.sh (its gauges for the
# textfile collector). A fake curl records its call and writes a journal
# fixture from the Message-ID of the mail it was given; a fake journalctl
# answers every read from that fixture. Each leg runs the real script on
# real-shaped postfix lines. Runs in the build sandbox (flake check
# mail-relay-canary-selftest) and on a host:
#   bash scripts/test-mail-relay-canary.sh [another copy of the canary script]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CANARY="${1:-$HERE/mail-relay-canary.sh}"
METRICS="$HERE/mail-relay-canary-metrics.sh"

pass=0
fail=0
assert_eq() { # name want got
  if [ "$2" = "$3" ]; then
    pass=$((pass + 1))
    echo "ok: $1"
  else
    fail=$((fail + 1))
    echo "FAIL: $1: want '$2' got '$3'"
  fi
}
file_value() { # path
  if [ -r "$1" ]; then
    head -n 1 -- "$1"
  else
    echo "<absent>"
  fi
}
has_arg_value() { # recorded-args file option
  if [ -r "$1" ]; then
    awk -v opt="$2" '$0 == opt { getline; print; exit }' "$1"
  fi
}

FROM_ADDR="noreply@example.test"
RCPT_ADDR="system@example.test"
PORT=2525

# run_case <dir> <verdict: sent|bounced|deferred|none> <curl exit> <journal readable: 0|1>
# Writes the two fakes into <dir>/bin and the fixture they share; prints
# nothing. The fake curl derives the Message-ID from the mail it is handed,
# exactly as postfix's cleanup would log it.
make_fakes() {
  local d="$1" verdict="$2" curl_rc="$3" readable="$4"
  mkdir -p "$d/state" "$d/bin"
  cat > "$d/bin/curl" <<EOF
#!/bin/sh
printf '%s\n' "\$@" > "$d/curl.args"
prev=""
for arg in "\$@"; do
  if [ "\$prev" = "--upload-file" ]; then mail="\$arg"; fi
  prev="\$arg"
done
cp "\$mail" "$d/mail.copy"
mid="\$(awk '/^Message-ID: </ { line = \$0; sub(/^Message-ID: </, "", line); sub(/>\r\$/, "", line); print line }' "\$mail")"
now="\$(date +%s)"
{
  if [ "$verdict" != "refused" ]; then
    echo "\$now.000000 evo-x2 postfix/cleanup[301]: CAFE01: message-id=<\$mid>"
  fi
  case "$verdict" in
    sent | bounced | deferred)
      echo "\$now.000000 evo-x2 postfix/smtp[302]: CAFE01: to=<system@example.test>, relay=smtp.example.test[192.0.2.1]:587, delay=1.9, dsn=2.0.0, status=$verdict (250 Ok)"
      ;;
  esac
} > "$d/journal.fixture"
exit $curl_rc
EOF
  cat > "$d/bin/journalctl" <<EOF
#!/bin/sh
if [ "\$1" = "-u" ] && [ "\$3" = "-n" ]; then exit $((1 - readable)); fi
cat "$d/journal.fixture"
EOF
  chmod +x "$d/bin/curl" "$d/bin/journalctl"
}

run_canary() { # dir
  local rc=0
  PATH="$1/bin:$PATH" \
    FROM="$FROM_ADDR" RCPT="$RCPT_ADDR" SMTP_PORT="$PORT" MYORIGIN="host.example.test" \
    STATE_DIRECTORY="$1/state" WAIT_SECONDS=2 QUEUE_WAIT_SECONDS=2 \
    bash "$CANARY" > "$1/stdout" 2> "$1/stderr" || rc=$?
  echo "$rc"
}

# ── the canary the relay relays ────────────────────────────────────────────
d="$(mktemp -d)"
make_fakes "$d" sent 0 1
rc="$(run_canary "$d")"
assert_eq "sent: exit 0" 0 "$rc"
assert_eq "sent: the verdict is recorded" sent "$(file_value "$d/state/last-verdict")"
assert_eq "sent: last-accepted equals last-run" "$(file_value "$d/state/last-run")" "$(file_value "$d/state/last-accepted")"
assert_eq "sent: the detail is the relay's status fragment" "status=sent (250 Ok)" "$(file_value "$d/state/last-detail")"
assert_eq "sent: envelope sender" "$FROM_ADDR" "$(has_arg_value "$d/curl.args" --mail-from)"
assert_eq "sent: envelope recipient" "$RCPT_ADDR" "$(has_arg_value "$d/curl.args" --mail-rcpt)"
assert_eq "sent: submitted over SMTP on loopback at the given port" "smtp://127.0.0.1:$PORT" "$(has_arg_value "$d/curl.args" --url)"
mid="$(awk '/^Message-ID: </ { line = $0; sub(/^Message-ID: </, "", line); sub(/>\r$/, "", line); print line }' "$d/mail.copy")"
case "$mid" in
  mail-relay-canary-*@host.example.test) assert_eq "sent: the Message-ID names the canary and the host origin" yes yes ;;
  *) assert_eq "sent: the Message-ID names the canary and the host origin" yes "$mid" ;;
esac
crlf="$(grep -c $'\r$' "$d/mail.copy" || true)"
assert_eq "sent: the mail carries CRLF lines" 1 "$(echo "$crlf" | awk '{ if ($1 > 0) print 1; else print 0 }')"

# ── the canary the relay bounces ───────────────────────────────────────────
d="$(mktemp -d)"
make_fakes "$d" bounced 0 1
rc="$(run_canary "$d")"
assert_eq "bounced: exit 1" 1 "$rc"
assert_eq "bounced: the verdict is recorded" bounced "$(file_value "$d/state/last-verdict")"
assert_eq "bounced: nothing is accepted" "<absent>" "$(file_value "$d/state/last-accepted")"
assert_eq "bounced: the run still counts as a run" 1 "$(awk '$1 > 0 { print 1 }' "$d/state/last-run")"

# ── a bounce after an accepted canary keeps the older acceptance ───────────
d="$(mktemp -d)"
make_fakes "$d" bounced 0 1
echo 1700000000 > "$d/state/last-accepted"
rc="$(run_canary "$d")"
assert_eq "bounce after acceptance: exit 1" 1 "$rc"
assert_eq "bounce after acceptance: the older acceptance stays" 1700000000 "$(file_value "$d/state/last-accepted")"

# ── a deferral is not a relayed canary ─────────────────────────────────────
d="$(mktemp -d)"
make_fakes "$d" deferred 0 1
rc="$(run_canary "$d")"
assert_eq "deferred: exit 1" 1 "$rc"
assert_eq "deferred: the verdict is recorded" deferred "$(file_value "$d/state/last-verdict")"

# ── the relay enters the mail but never names a verdict ────────────────────
d="$(mktemp -d)"
make_fakes "$d" none 0 1
rc="$(run_canary "$d")"
assert_eq "no verdict: exit 1" 1 "$rc"
assert_eq "no verdict: recorded after the deadline" no-verdict "$(file_value "$d/state/last-verdict")"

# ── the submission itself fails ────────────────────────────────────────────
d="$(mktemp -d)"
make_fakes "$d" sent 56 1
rc="$(run_canary "$d")"
assert_eq "curl failure: exit 1" 1 "$rc"
assert_eq "curl failure: recorded with curl's exit code" "submit-failed" "$(file_value "$d/state/last-verdict")"
if grep -q "exit 56" "$d/state/last-detail"; then
  assert_eq "curl failure: the detail carries the exit code" yes yes
else
  assert_eq "curl failure: the detail carries the exit code" yes no
fi

# ── the relay refuses the submission: no queue id at all ───────────────────
d="$(mktemp -d)"
make_fakes "$d" refused 0 1
rc="$(run_canary "$d")"
assert_eq "no queue id: exit 1" 1 "$rc"
assert_eq "no queue id: recorded" no-queue-id "$(file_value "$d/state/last-verdict")"

# ── a journal that cannot be read sends nothing ────────────────────────────
d="$(mktemp -d)"
make_fakes "$d" sent 0 0
rc="$(run_canary "$d")"
assert_eq "unreadable journal: exit 1" 1 "$rc"
assert_eq "unreadable journal: recorded" journal-unreadable "$(file_value "$d/state/last-verdict")"
if [ -e "$d/curl.args" ]; then called=yes; else called=no; fi
assert_eq "unreadable journal: nothing was sent" no "$called"

# ── the gauges the textfile collector derives from the state ───────────────
metrics_values() { # state-dir max-age now
  bash "$METRICS" "$1" "$2" "$3" | grep -E '^mail_relay_canary_' | awk '{ print $2 }' | tr '\n' ' '
}

d="$(mktemp -d)"
assert_eq "gauges, fresh deploy: nothing ran, not stale" "0 0 0 " "$(metrics_values "$d" 691200 1800000000)"
mkdir -p "$d"
echo 1800000000 > "$d/last-run"
assert_eq "gauges, a first run that bounced: stale at once" "1800000000 0 1 " "$(metrics_values "$d" 691200 1800000060)"
echo 1800000000 > "$d/last-accepted"
assert_eq "gauges, accepted a minute ago: not stale" "1800000000 1800000000 0 " "$(metrics_values "$d" 691200 1800000060)"
assert_eq "gauges, accepted exactly the maximum age ago: not stale" "1800000000 1800000000 0 " "$(metrics_values "$d" 691200 1800691200)"
assert_eq "gauges, accepted past the maximum age: stale" "1800000000 1800000000 1 " "$(metrics_values "$d" 691200 1800691201)"
echo not-a-number > "$d/last-accepted"
assert_eq "gauges, an unreadable acceptance reads as none: stale" "1800000000 0 1 " "$(metrics_values "$d" 691200 1800000060)"
printf '1800000001' > "$d/last-accepted"
assert_eq "gauges, a value without its line feed still reads" "1800000000 1800000001 0 " "$(metrics_values "$d" 691200 1800000060)"
echo 1700000000 > "$d/last-accepted"
: > "$d/last-run"
assert_eq "gauges, no run on record: not stale whatever else the state says" "0 1700000000 0 " "$(metrics_values "$d" 691200 1800000000)"

echo
if [ "$fail" -ne 0 ]; then
  echo "$fail selftest assertion(s) failed"
  exit 1
fi
echo "all mail-relay-canary selftest assertions passed ($pass)"
