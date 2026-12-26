#!/usr/bin/env bash
# mail-relay-collector fixture selftest (the usb-flap selftest pattern):
# exercises the SAME repo file the unit runs, against a fake JOURNALCTL,
# asserting counters, window pruning, rejection-class mapping, the
# fail-closed scrape-error path, and the ABSENCE of the removed queue leg
# (node_mail_queue_held_count — mail-relay-metrics owns queue depth; the
# verdicts unit's postqueue read was structurally impossible and fail-
# closed every run: 0750 postfix:postdrop showq dir vs CAP_FOWNER-only root).
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
COLLECTOR="${1:-$HERE/mail-relay-verdicts-collector.sh}"
failures=0

assert_eq() {
  local label="$1" want="$2" got="$3"
  if [ "$want" = "$got" ]; then
    echo "ok: $label"
  else
    echo "FAIL: $label: want '$want' got '$got'"
    failures=$((failures + 1))
  fi
}

run_case() {
  local journal_fixture="$2"
  local dir
  dir="$(mktemp -d)"
  mkdir -p "$dir/textfile"

  cat >"$dir/journalctl" <<EOF
#!/bin/sh
# fake journalctl: fixture lines to stdout for the read pass; -n 1 probe succeeds
# (#/bin/sh, not #!/usr/bin/env bash — this nix sandbox has NO /usr/bin/env and
# the check execs the fake DIRECTLY; /bin/sh is the sandbox-guaranteed interpreter)
if [ "\$1" = "-n" ]; then exit 0; fi
cat "$journal_fixture"
EOF
  chmod +x "$dir/journalctl"

  OUT="$dir/textfile/mail-relay-verdicts.prom" \
    TEXTFILE_DIR="$dir/textfile" \
    STATE_DIR="$dir/state" \
    THRESHOLD=1 \
    WINDOW=3600 \
    JOURNALCTL="$dir/journalctl" \
    bash "$COLLECTOR" >/dev/null 2>&1
  echo "$dir"
}

metric() { grep -E "^$1 " "$2/textfile/mail-relay-verdicts.prom" | awk '{ print $2 }'; }

NOW="$(date +%s)"
export NOW

# ── case 1: mixed outcomes, domain-unverified bounce ────────────
JOURNAL_FIXTURE="$(mktemp)"
{
  echo "$((NOW - 3000)).000000 evo-x2 postfix/smtp[111]: ABC: to=<a@b.c>, relay=smtp.resend.com[1.2.3.4]:587, status=sent (250 ok)"
  echo "$((NOW - 2000)).000000 evo-x2 postfix/smtp[112]: DEF: to=<x@y.z>, relay=smtp.resend.com[1.2.3.4]:587, status=bounced (host said: 550 The artmann.tech domain is not verified)"
  echo "$((NOW - 1000)).000000 evo-x2 postfix/smtp[113]: GHI: to=<q@r.s>, relay=smtp.resend.com[1.2.3.4]:587, status=deferred (host said: 450 try later)"
  echo "$((NOW - 500)).000000 evo-x2 postfix/cleanup[114]: unrelated line status=sent (client hop — must not match)"
} >"$JOURNAL_FIXTURE"

d1="$(run_case mixed "$JOURNAL_FIXTURE")"
assert_eq "mixed: sent_total" 1 "$(metric node_mail_relay_sent_total "$d1")"
assert_eq "mixed: bounced_total" 1 "$(metric node_mail_relay_bounced_total "$d1")"
assert_eq "mixed: deferred_total" 1 "$(metric node_mail_relay_deferred_total "$d1")"
assert_eq "mixed: last_outcome (deferred is latest)" 2 "$(metric node_mail_relay_last_outcome "$d1")"
assert_eq "mixed: rejection class 1 (domain-unverified)" 1 "$(metric node_mail_relay_last_rejection_class "$d1")"
assert_eq "mixed: bounce over threshold" 1 "$(metric node_mail_relay_bounce_over_threshold "$d1")"
assert_eq "mixed: queue leg absent (removed 2026-11-16)" 0 "$(grep -c '^node_mail_queue_held_count' "$d1/textfile/mail-relay-verdicts.prom" || true)"
assert_eq "mixed: scrape_errors 0" 0 "$(metric node_mail_relay_scrape_errors "$d1")"
assert_eq "mixed: state persisted" "1 1 1 $NOW" "$(cat "$d1/state/state" | awk -v n="$NOW" '{ print $1, $2, $3, n }')"

# ── case 2: quota bounce class ──────────────────────────────────────
JOURNAL_FIXTURE="$(mktemp)"
{
  echo "$((NOW - 100)).000000 evo-x2 postfix/smtp[211]: ZZZ: to=<a@b.c>, relay=smtp.resend.com[1.2.3.4]:587, status=bounced (host said: 550 You have reached your sending quota limit)"
} >"$JOURNAL_FIXTURE"
d2="$(run_case quota "$JOURNAL_FIXTURE")"
assert_eq "quota: rejection class 2" 2 "$(metric node_mail_relay_last_rejection_class "$d2")"
assert_eq "quota: last_outcome bounced" 1 "$(metric node_mail_relay_last_outcome "$d2")"

# ── case 3: window pruning — stale bounce falls out, fresh stays ────────────
JOURNAL_FIXTURE="$(mktemp)"
{
  echo "$((NOW - 10000)).000000 evo-x2 postfix/smtp[311]: OLD: to=<a@b.c>, relay=r[1.2.3.4]:587, status=bounced (550 old)"
  echo "$((NOW - 50)).000000 evo-x2 postfix/smtp[312]: NEW: to=<a@b.c>, relay=r[1.2.3.4]:587, status=bounced (550 new)"
} >"$JOURNAL_FIXTURE"
d3="$(run_case pruning "$JOURNAL_FIXTURE")"
assert_eq "pruning: only fresh bounce in window" 1 "$(metric node_mail_relay_bounces_last_window "$d3")"
assert_eq "pruning: bounced_total counts both" 2 "$(metric node_mail_relay_bounced_total "$d3")"

# ── case 4: fail-closed — journalctl probe fails ────────────────────────────
d4="$(mktemp -d)"
mkdir -p "$d4/textfile"
cat >"$d4/journalctl" <<'EOF'
#!/bin/sh
exit 1
EOF
chmod +x "$d4/journalctl"
OUT="$d4/textfile/mail-relay-verdicts.prom" TEXTFILE_DIR="$d4/textfile" STATE_DIR="$d4/state" \
  THRESHOLD=1 WINDOW=3600 JOURNALCTL="$d4/journalctl" \
  bash "$COLLECTOR" >/dev/null 2>&1
assert_eq "failclosed: prom written" 1 "$(test -f "$d4/textfile/mail-relay-verdicts.prom" && echo 1 || echo 0)"
assert_eq "failclosed: scrape_errors 1" 1 "$(metric node_mail_relay_scrape_errors "$d4")"

# ── case 5: delta accumulation across runs (state resume) ───────────────────
JOURNAL_FIXTURE="$(mktemp)"
d5="$(run_case resume-seed "$JOURNAL_FIXTURE")"
{
  echo "$((NOW - 10)).000000 evo-x2 postfix/smtp[511]: L1: to=<a@b.c>, relay=r[1.2.3.4]:587, status=sent (250)"
  echo "$((NOW - 9)).000000 evo-x2 postfix/smtp[512]: L2: to=<b@b.c>, relay=r[1.2.3.4]:587, status=bounced (550 x)"
} >"$JOURNAL_FIXTURE"
OUT="$d5/textfile/mail-relay-verdicts.prom" TEXTFILE_DIR="$d5/textfile" STATE_DIR="$d5/state" \
  THRESHOLD=1 WINDOW=3600 JOURNALCTL="$d5/journalctl" \
  bash "$COLLECTOR" >/dev/null 2>&1
assert_eq "resume: sent_total 1" 1 "$(metric node_mail_relay_sent_total "$d5")"
assert_eq "resume: bounced_total 1" 1 "$(metric node_mail_relay_bounced_total "$d5")"
assert_eq "resume: a state file without the fifth field starts the NDR total at 0" 0 "$(metric node_mail_relay_ndr_rejected_total "$d5")"

# ── case 6 (2026-12-26): a bounce's own NDR is not a second bounce ─────────
# The live shape of 2026-12-24 05:01:05: the real bounce, postfix/bounce
# naming the notification's queue id, qmgr entering that message with the
# null sender, and the NDR's own relay line two seconds later.
JOURNAL_FIXTURE="$(mktemp)"
{
  echo "$((NOW - 40)).000000 evo-x2 postfix/smtp[611]: AAA111: to=<a@b.c>, relay=smtp.resend.com[1.2.3.4]:587, delay=2.1, delays=0.04/0.04/1.8/0.28, tls=encrypt, dsn=5.0.0, status=bounced (host smtp.resend.com[1.2.3.4] said: 550 The artmann.tech domain is not verified. Please, add and verify your domain on https://resend.com/domains (in reply to end of DATA command))"
  echo "$((NOW - 40)).000000 evo-x2 postfix/bounce[612]: AAA111: sender non-delivery notification: BBB222"
  echo "$((NOW - 40)).000000 evo-x2 postfix/qmgr[613]: BBB222: from=<>, size=2956, nrcpt=1 (queue active)"
  echo "$((NOW - 38)).000000 evo-x2 postfix/smtp[614]: BBB222: to=<x@y.z>, relay=smtp.resend.com[1.2.3.4]:587, delay=1.8, delays=0.01/0/1.7/0.12, tls=encrypt, dsn=5.0.0, status=bounced (host smtp.resend.com[1.2.3.4] said: 550 Invalid \`from\` field. The email address needs to follow the \`email@example.com\` or \`Name <email@example.com>\` format. (in reply to MAIL FROM command))"
} >"$JOURNAL_FIXTURE"
d6="$(run_case ndr "$JOURNAL_FIXTURE")"
assert_eq "ndr: bounced_total counts the real bounce once" 1 "$(metric node_mail_relay_bounced_total "$d6")"
assert_eq "ndr: the rejected NDR has its own counter" 1 "$(metric node_mail_relay_ndr_rejected_total "$d6")"
assert_eq "ndr: rejection class stays the bounce's (1, domain-unverified)" 1 "$(metric node_mail_relay_last_rejection_class "$d6")"
assert_eq "ndr: window holds one bounce" 1 "$(metric node_mail_relay_bounces_last_window "$d6")"
assert_eq "ndr: last_outcome is the real bounce's" 1 "$(metric node_mail_relay_last_outcome "$d6")"
assert_eq "ndr: state carries the NDR total in its fifth field" 1 "$(awk '{ print $5 }' "$d6/state/state")"
assert_eq "ndr: scrape_errors 0" 0 "$(metric node_mail_relay_scrape_errors "$d6")"

# ── case 7: the run boundary falls between a bounce and its NDR ─────────────
# The previous run ended one second after the bounce and counted it; this run
# reads the NDR's relay line alone. The fake honours --since, so the main read
# sees one line and the null-sender read (a quarter of an hour further back)
# still finds the qmgr line.
d7="$(mktemp -d)"
mkdir -p "$d7/textfile" "$d7/state"
echo "0 1 0 $((NOW - 39)) 0" >"$d7/state/state"
JOURNAL_FIXTURE="$d7/journal.fixture"
{
  echo "$((NOW - 40)).000000 evo-x2 postfix/smtp[711]: AAA111: to=<a@b.c>, relay=smtp.resend.com[1.2.3.4]:587, status=bounced (host said: 550 The artmann.tech domain is not verified)"
  echo "$((NOW - 40)).000000 evo-x2 postfix/qmgr[712]: AAA111: from=<a@b.c>, size=729, nrcpt=1 (queue active)"
  echo "$((NOW - 40)).000000 evo-x2 postfix/bounce[713]: AAA111: sender non-delivery notification: BBB222"
  echo "$((NOW - 40)).000000 evo-x2 postfix/qmgr[714]: BBB222: from=<>, size=2956, nrcpt=1 (queue active)"
  echo "$((NOW - 38)).000000 evo-x2 postfix/smtp[715]: BBB222: to=<x@y.z>, relay=smtp.resend.com[1.2.3.4]:587, status=bounced (host said: 550 Invalid \`from\` field)"
} >"$JOURNAL_FIXTURE"
cat >"$d7/journalctl" <<EOF
#!/bin/sh
# like run_case's fake, but it honours --since @N (the fixture lines from N on);
# --until carries an @M of its own, so the argument AFTER --since is the one
if [ "\$1" = "-n" ]; then exit 0; fi
since=0
prev=""
for arg in "\$@"; do
  if [ "\$prev" = "--since" ]; then since="\${arg#@}"; fi
  prev="\$arg"
done
awk -v s="\$since" '\$1 >= s' "$JOURNAL_FIXTURE"
EOF
chmod +x "$d7/journalctl"
OUT="$d7/textfile/mail-relay-verdicts.prom" TEXTFILE_DIR="$d7/textfile" STATE_DIR="$d7/state" \
  THRESHOLD=1 WINDOW=3600 JOURNALCTL="$d7/journalctl" \
  bash "$COLLECTOR" >/dev/null 2>&1
assert_eq "boundary: the NDR's line is no bounce" 1 "$(metric node_mail_relay_bounced_total "$d7")"
assert_eq "boundary: the NDR is counted once" 1 "$(metric node_mail_relay_ndr_rejected_total "$d7")"
assert_eq "boundary: no bounce in this window" 0 "$(metric node_mail_relay_bounces_last_window "$d7")"
assert_eq "boundary: no real traffic this run" 3 "$(metric node_mail_relay_last_outcome "$d7")"
assert_eq "boundary: no rejection class this run" 0 "$(metric node_mail_relay_last_rejection_class "$d7")"

# ── case 8: a bounce whose sender is not null is a bounce ──────────────────
JOURNAL_FIXTURE="$(mktemp)"
{
  echo "$((NOW - 30)).000000 evo-x2 postfix/qmgr[811]: CCC333: from=<x@y.z>, size=900, nrcpt=1 (queue active)"
  echo "$((NOW - 29)).000000 evo-x2 postfix/smtp[812]: CCC333: to=<a@b.c>, relay=smtp.resend.com[1.2.3.4]:587, status=bounced (host said: 550 no such user)"
} >"$JOURNAL_FIXTURE"
d8="$(run_case real-sender "$JOURNAL_FIXTURE")"
assert_eq "real sender: counted as a bounce" 1 "$(metric node_mail_relay_bounced_total "$d8")"
assert_eq "real sender: no NDR counted" 0 "$(metric node_mail_relay_ndr_rejected_total "$d8")"
assert_eq "real sender: last_outcome bounced" 1 "$(metric node_mail_relay_last_outcome "$d8")"
assert_eq "real sender: class 0 (other text)" 0 "$(metric node_mail_relay_last_rejection_class "$d8")"

if [ "$failures" -gt 0 ]; then
  echo "$failures selftest assertion(s) failed" >&2
  exit 1
fi
echo "all mail-relay-collector selftest assertions passed"
