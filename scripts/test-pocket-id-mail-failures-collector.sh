#!/usr/bin/env bash
# Fixture selftest of scripts/pocket-id-mail-failures-collector.sh: a fake
# journalctl answers from a fixture of real-shaped Pocket ID 2.19.3 lines
# (short-unix) and honours --since, so each leg runs the real collector on
# the window it would see live. Runs in the build sandbox (flake check
# pocket-id-mail-failures-selftest) and on a host:
#   bash scripts/test-pocket-id-mail-failures-collector.sh [another copy of the collector]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
COLLECTOR="${1:-$HERE/pocket-id-mail-failures-collector.sh}"
PROM="pocket-id-mail-failures.prom"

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

NOW="$(date +%s)"

# make_env <dir>: the fake journalctl of <dir>, reading <dir>/journal.fixture
# from the epoch --since names (the argument after it); JOURNALCTL_FAIL=1
# makes it exit 1 like a journal no user can read.
make_env() {
  local d="$1"
  mkdir -p "$d/state" "$d/textfile"
  cat > "$d/journalctl" <<EOF
#!/bin/sh
if [ "\${JOURNALCTL_FAIL:-0}" = 1 ]; then exit 1; fi
since=0
prev=""
for arg in "\$@"; do
  if [ "\$prev" = "--since" ]; then since="\${arg#@}"; fi
  prev="\$arg"
done
awk -v s="\$since" '\$1 >= s' "$d/journal.fixture"
EOF
  chmod +x "$d/journalctl"
}

# A failure line of each caller (onetimeaccess/service.go, the error
# middleware for the test mail, apikey/expiry_job.go) and three lines that
# must not count. <epoch> is replaced by the caller.
line_templates() {
  cat <<'EOF'
<e>.000000 evo-x2 pocket-id-start[2769089]: Dec 21 02:00:07 ERR Failed to send one-time access token email error="failed to send email: x509: certificate signed by unknown authority" address=l@example.test
<e>.000000 evo-x2 pocket-id-start[2769089]: Dec 21 02:00:08 ERR Request failed error_code=internal_server_error error_type=*errorsx.Error http_status=500 request_id=7f1c http_method=POST http_path=/api/application-configuration/test-email error="failed to configure emailer: SMTP host is not configured\ngithub.com/ory/x/errorsx.WithStack\n\tgithub.com/ory/x@v0.1.0/errorsx/errorsx.go:22"
<e>.000000 evo-x2 pocket-id-start[2769089]: Dec 21 02:00:09 ERR Failed to send expiring API key notification email key=9d2c user=1a1a error="failed to send email: 550 Invalid `from` field"
<e>.000000 evo-x2 pocket-id-start[2769089]: Dec 21 02:00:10 INF HTTP request completed app=pocket-id version=2.19.3 status=200 method=GET path=/authorize route=/authorize latency=69.06586ms referer=history.home.lan scope=openid profile email
<e>.000000 evo-x2 pocket-id-start[2769089]: Dec 21 02:00:11 INF Cron job run completed app=pocket-id version=2.19.3 cronJob=ExpiredApiKeyEmailJob duration=20.159117ms
<e>.000000 evo-x2 pocket-id-start[2769089]: Dec 21 02:00:12 INF Email verification requested for user
EOF
}

write_fixture() { # dir <epoch>...
  local d="$1"
  shift
  : > "$d/journal.fixture"
  local e
  for e in "$@"; do
    line_templates | awk -v e="$e" 'sub(/^<e>/, e)' >> "$d/journal.fixture"
  done
}

run() { # dir [JOURNALCTL_FAIL]
  local rc=0
  JOURNALCTL_FAIL="${2:-0}" \
    OUT="$1/textfile/$PROM" TEXTFILE_DIR="$1/textfile" STATE_DIR="$1/state" WINDOW=3600 \
    JOURNALCTL="$1/journalctl" \
    bash "$COLLECTOR" > "$1/stdout" 2> "$1/stderr" || rc=$?
  echo "$rc"
}
metric() { # dir metric
  awk -v m="$2" '$1 == m { print $2 }' "$1/textfile/$PROM"
}
state_field() { # dir n
  awk -v n="$2" '{ print $n }' "$1/state/state"
}

# ── a first run on a journal with three failures ───────────────────────────
d="$(mktemp -d)"
make_env "$d"
write_fixture "$d" $((NOW - 60))
rc="$(run "$d")"
assert_eq "first run: exit 0" 0 "$rc"
assert_eq "first run: every caller's failure line counts, the rest does not" 3 "$(metric "$d" node_pocket_id_mail_failed_total)"
assert_eq "first run: three inside the window" 3 "$(metric "$d" node_pocket_id_mail_failures_last_window)"
assert_eq "first run: the newest failure's epoch (the epoch of the fixture's lines)" "$((NOW - 60))" "$(metric "$d" node_pocket_id_mail_last_failure_epoch)"
assert_eq "first run: no scrape error" 0 "$(metric "$d" node_pocket_id_mail_scrape_errors)"
assert_eq "first run: the state carries the total" 3 "$(state_field "$d" 1)"
assert_eq "first run: HELP and TYPE for every metric" 8 "$(grep -cE '^# (HELP|TYPE) node_pocket_id_mail_' "$d/textfile/$PROM")"

# ── a run that reads nothing new keeps the window from its stored copy ─────
cp "$d/state/state" "$d/state/state.before"
rc="$(run "$d")"
assert_eq "quiet run: exit 0" 0 "$rc"
assert_eq "quiet run: the total stays" 3 "$(metric "$d" node_pocket_id_mail_failed_total)"
assert_eq "quiet run: the window stays (stored events)" 3 "$(metric "$d" node_pocket_id_mail_failures_last_window)"
assert_eq "quiet run: the last epoch stays" "$((NOW - 60))" "$(metric "$d" node_pocket_id_mail_last_failure_epoch)"

# ── the next failure ───────────────────────────────────────────────────────
echo "$((NOW + 5)).000000 evo-x2 pocket-id-start[2769089]: Dec 21 02:00:07 ERR Failed to send one-time access token email error=\"failed to send email: connection refused\" address=l@example.test" >> "$d/journal.fixture"
rc="$(run "$d")"
assert_eq "new failure: the total grows by one" 4 "$(metric "$d" node_pocket_id_mail_failed_total)"
assert_eq "new failure: the window grows by one" 4 "$(metric "$d" node_pocket_id_mail_failures_last_window)"
assert_eq "new failure: the newest epoch is the new line's" "$((NOW + 5))" "$(metric "$d" node_pocket_id_mail_last_failure_epoch)"

# ── a run boundary between two failures counts each once ───────────────────
d="$(mktemp -d)"
make_env "$d"
write_fixture "$d" $((NOW - 39))
printf '0 %s 0\n' "$((NOW - 38))" > "$d/state/state"
rc="$(run "$d")"
assert_eq "resume: nothing new since the last run counts nothing" 0 "$(metric "$d" node_pocket_id_mail_failed_total)"

# ── events older than the window leave it ──────────────────────────────────
d="$(mktemp -d)"
make_env "$d"
: > "$d/journal.fixture"
printf '0 %s 0\n' "$NOW" > "$d/state/state"
printf '%s\n%s\n%s\n' "$((NOW - 4000))" "$((NOW - 3601))" "$((NOW - 10))" > "$d/state/window"
rc="$(run "$d")"
assert_eq "window: only the event inside it stays" 1 "$(metric "$d" node_pocket_id_mail_failures_last_window)"
assert_eq "window: the stored copy is pruned to the window" 1 "$(wc -l < "$d/state/window" | tr -d ' ')"

# ── a first run reads the last quarter of an hour only ─────────────────────
d="$(mktemp -d)"
make_env "$d"
echo "$((NOW - 3600)).000000 evo-x2 pocket-id-start[2769089]: Dec 21 02:00:07 ERR Failed to send one-time access token email error=\"failed to send email: old\" address=l@example.test" > "$d/journal.fixture"
echo "$((NOW - 100)).000000 evo-x2 pocket-id-start[2769089]: Dec 21 02:00:07 ERR Failed to send one-time access token email error=\"failed to send email: new\" address=l@example.test" >> "$d/journal.fixture"
rc="$(run "$d")"
assert_eq "first run: a failure older than 15 minutes is not replayed" 1 "$(metric "$d" node_pocket_id_mail_failed_total)"

# ── a journal that cannot be read ──────────────────────────────────────────
d="$(mktemp -d)"
make_env "$d"
write_fixture "$d" $((NOW - 60))
rc="$(run "$d")"
assert_eq "unreadable, control: the readable run passes" 0 "$rc"
printf '3 1700000000 1700000005\n' > "$d/state/state"
printf '1700000004\n' > "$d/state/window"
cp "$d/state/state" "$d/state/state.before"
cp "$d/state/window" "$d/state/window.before"
rc="$(run "$d" 1)"
assert_eq "unreadable journal: the collector still exits 0 and publishes the error" 0 "$rc"
assert_eq "unreadable journal: scrape_errors 1" 1 "$(metric "$d" node_pocket_id_mail_scrape_errors)"
assert_eq "unreadable journal: the total stays where the state left it" 3 "$(metric "$d" node_pocket_id_mail_failed_total)"
assert_eq "unreadable journal: the newest epoch stays where the state left it" 1700000005 "$(metric "$d" node_pocket_id_mail_last_failure_epoch)"
if cmp -s "$d/state/state" "$d/state/state.before"; then same=yes; else same=no; fi
assert_eq "unreadable journal: the state is not advanced" yes "$same"
if cmp -s "$d/state/window" "$d/state/window.before"; then same=yes; else same=no; fi
assert_eq "unreadable journal: the stored window is not rewritten" yes "$same"
grep -q "exited 1" "$d/stderr" && named=yes || named=no
assert_eq "unreadable journal: the run names the read failure" yes "$named"

# ── a state file without the newest-epoch field ────────────────────────────
d="$(mktemp -d)"
make_env "$d"
: > "$d/journal.fixture"
printf '7 %s\n' "$NOW" > "$d/state/state"
rc="$(run "$d")"
assert_eq "old state shape: exit 0" 0 "$rc"
assert_eq "old state shape: the total is kept" 7 "$(metric "$d" node_pocket_id_mail_failed_total)"
assert_eq "old state shape: the epoch reads as none" 0 "$(metric "$d" node_pocket_id_mail_last_failure_epoch)"

echo
if [ "$fail" -ne 0 ]; then
  echo "$fail selftest assertion(s) failed"
  exit 1
fi
echo "all pocket-id-mail-failures selftest assertions passed ($pass)"
