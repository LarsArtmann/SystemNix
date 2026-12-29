#!/usr/bin/env bash
# scripts/broadwell-watchdog.sh against commands that answer from files: the
# script's own logic, with ping, dig, tcp-probe and curl recorded
# (tests/test-broadwell-watchdog.nix hands over the built script of the
# installed laptop and the tcp-probe its unit names). No network and no store
# are touched. What stays real: the state files, the time argument, and in the
# last legs tcp-probe itself, against a listener and a closed port.
#
# Every line starts with ok or FAIL. The exit code is 0 only when nothing
# failed.
set -uo pipefail

script=${watchdogScript:?the built script}
probe=${tcpProbe:?the tcp-probe of the unit}
tmp="$(mktemp -d)"
fake="$tmp/fake"
facts="$tmp/facts"
calls="$tmp/calls"
state="$tmp/state"
mkdir -p "$fake" "$facts" "$calls" "$state"

# The watched machine stands in for evo-x2, the virtual address for the DNS.
evo="192.0.2.150"
vip="192.0.2.53"
name="forgejo.example"
fail_after=3
remind_after=1800
webhook="$tmp/webhook"
printf 'discord_webhook: https://discord.example/api/webhooks/1/x\n' > "$webhook"

failed=0
ok() { echo "ok    $*"; }
fail() {
  echo "FAIL  $*"
  failed=$((failed + 1))
}
info() { echo "info  $*"; }
check() {
  local what=$1
  shift
  if "$@"; then ok "$what"; else fail "$what"; fi
}
refutes() {
  local what=$1
  shift
  if "$@"; then fail "$what"; else ok "$what"; fi
}

# The fakes. Each names itself in the record of calls, then answers from its
# file under $FACTS.
cat > "$fake/ping" <<'EOF'
#!/usr/bin/env bash
printf 'ping %s\n' "$*" >> "$CALLS/ping"
if [ -f "$FACTS/ping_fails_once" ]; then
  rm -- "$FACTS/ping_fails_once"
  exit 1
fi
[ "$(cat "$FACTS/ping")" = ok ]
EOF
cat > "$fake/dig" <<'EOF'
#!/usr/bin/env bash
printf 'dig %s\n' "$*" >> "$CALLS/dig"
case "$1" in
"@$DNS_ADDRESS") verdict="$(cat "$FACTS/dns_vip")" ;;
*) verdict="$(cat "$FACTS/dns_evo")" ;;
esac
[ "$verdict" = ok ] || exit 9
echo "192.0.2.10"
EOF
cat > "$fake/tcp-probe" <<'EOF'
#!/usr/bin/env bash
printf 'tcp-probe %s\n' "$*" >> "$CALLS/tcp-probe"
[ "$(cat "$FACTS/ssh")" = ok ]
EOF
cat > "$fake/curl" <<'EOF'
#!/usr/bin/env bash
printf 'curl %s\n' "$*" >> "$CALLS/curl"
cat > "$CALLS/curl.config"
[ "$(cat "$FACTS/curl" 2> /dev/null || echo ok)" = ok ]
EOF
chmod +x "$fake"/*
# The build sandbox has no /usr/bin/env: each fake names the bash of here.
for program in ping dig tcp-probe curl; do
  sed -i "1s|^#!/usr/bin/env bash\$|#!$(command -v bash)|" "$fake/$program"
done
export PATH="$fake:$PATH"

# The reading of every probe, and of curl.
say() {
  local pair
  for pair in "$@"; do
    printf '%s\n' "${pair#*=}" > "$facts/${pair%%=*}"
  done
}
all_good() { say ping=ok ssh=ok dns_vip=ok dns_evo=ok curl=ok; }
fresh() {
  rm -rf "$state" "$calls"
  mkdir -p "$state" "$calls"
  all_good
}

# One run: <label> <time> [VARIABLE=value ...]. Its output is $output, its
# code $rc, the verdict of its last reading $verdict.
run() {
  local label=$1 at=$2
  shift 2
  output="$(env FACTS="$facts" CALLS="$calls" DNS_ADDRESS="$vip" "$@" "$script" "$state" "$evo" "$vip" "$name" "$fail_after" "$remind_after" "$at" 2>&1)"
  rc=$?
  verdict="$(sed -n 's/^verdict //p' "$state/last-run" 2> /dev/null)"
  info "run $label at $at: rc=$rc verdict=$verdict"
}
pages() {
  if [ -f "$calls/curl" ]; then
    grep -c . "$calls/curl"
  else
    echo 0
  fi
}
state_has() { grep -qx "$1" "$state/state"; }

echo "== a good run"
fresh
run first 1000
check "a good first run ends well" test "$rc" = 0
check "a good first run reads good" test "$verdict" = good
check "a good first run pages nothing" test "$(pages)" = 0
check "the last reading names the time of the run" grep -qx "at 1000" "$state/last-run"
check "the last reading names every probe" grep -qx "ping=ok ssh=ok dns=ok dns_at_evo_x2=ok" "$state/last-run"
check "without a webhook the last reading says not armed" grep -qx "armed no" "$state/last-run"
check "the run says what it read" grep -q "watchdog: good (ping=ok ssh=ok dns=ok dns_at_evo_x2=ok, armed=no)" <<<"$output"
check "it asked the virtual address and the machine itself" test "$(sort "$calls/dig" | uniq | wc -l)" = 2
check "it pinged once, with a bound on the wait" grep -q "^ping -c 1 -W 2 $evo\$" "$calls/ping"
check "it reached port 22 of the machine" grep -qx "tcp-probe $evo 22" "$calls/tcp-probe"
check "a good state counts nothing" state_has "failures 0"
check "it wrote one whole state, and no half of one beside it" test ! -e "$state/state.new"

echo "== a probe that fails once"
fresh
: >"$facts/ping_fails_once"
run blip 1000
check "a ping that fails once is asked again, and the run reads good" test "$verdict" = good
check "it asked ping twice" test "$(grep -c . "$calls/ping")" = 2
check "the one miss counts nothing" state_has "failures 0"
fresh
: >"$facts/ping_fails_once"
say ping=fail
run miss 1000
check "a ping that fails twice reads fail" test "$verdict" = pending
check "it asked ping twice for a miss" test "$(grep -c . "$calls/ping")" = 2
fresh

echo "== an outage, three runs deep"
say ping=fail
run bad1 1060
check "the first bad run ends well" test "$rc" = 0
check "the first bad run is pending" test "$verdict" = pending
check "nothing is paged on the first bad run" test "$(pages)" = 0
check "the first bad run counts one" state_has "failures 1"
run bad2 1120
check "the second bad run is pending" test "$verdict" = pending
check "nothing is paged on the second bad run" test "$(pages)" = 0
run bad3 1180 WEBHOOK_FILE="$webhook"
check "the third bad run ends well" test "$rc" = 0
check "the third bad run pages" test "$verdict" = alert
check "one page went out" test "$(pages)" = 1
check "the alert remembers when it paged" state_has "alerted 1180"
check "and when it paged last" state_has "reminded 1180"
check "with a webhook the last reading says armed" grep -qx "armed yes" "$state/last-run"
check "the page names the reading" grep -q "does not answer, seen from broadwell: ping=fail ssh=ok dns=ok dns_at_evo_x2=ok (3 bad runs in a row)" "$calls/curl"
check "the page says when the next one comes" grep -q "Another page every 30 minutes" "$calls/curl"
check "the address went to curl through its config" grep -qx 'url = "https://discord.example/api/webhooks/1/x"' "$calls/curl.config"
refutes "the address is on no command line" grep -q "discord.example" "$calls/curl"
run bad4 1240 WEBHOOK_FILE="$webhook"
check "a bad run inside the half hour is bad" test "$verdict" = bad
check "and pages nothing" test "$(pages)" = 1
run remind1 2979 WEBHOOK_FILE="$webhook"
check "one second before the half hour nothing is paged" test "$(pages)" = 1
run remind2 2980 WEBHOOK_FILE="$webhook"
check "at the half hour the page is repeated" test "$verdict" = remind
check "by a second page" test "$(pages)" = 2
check "the second page says how long it lasts" grep -q "still not answering, seen from broadwell: ping=fail ssh=ok dns=ok dns_at_evo_x2=ok, 30 minutes after the first page" "$calls/curl"
say ping=ok
run back 3000 WEBHOOK_FILE="$webhook"
check "the first good run after an alert is recovered" test "$verdict" = recovered
check "and pages once more" test "$(pages)" = 3
check "the last page says the readings and the length" grep -q "evo-x2 answers again (seen from broadwell): ping=ok ssh=ok dns=ok dns_at_evo_x2=ok, 30 minutes after the first page" "$calls/curl"
check "then the alert is forgotten" state_has "alerted 0"
check "and nothing is counted" state_has "failures 0"
run good-again 3060 WEBHOOK_FILE="$webhook"
check "the next good run is good" test "$verdict" = good
check "and pages nothing" test "$(pages)" = 3

echo "== not armed"
fresh
say ping=fail
for time in 1000 1060 1120; do run "unarmed-$time" "$time"; done
check "unarmed, the third bad run is an alert" test "$verdict" = alert
check "unarmed, nothing is sent" test "$(pages)" = 0
check "the journal says the page was not sent" grep -q "not armed (this host holds no webhook), so this page was not sent: evo-x2 or the LAN's DNS does not answer" <<<"$output"
check "and the run still ends well" test "$rc" = 0
: > "$tmp/empty"
fresh
say ping=fail
for time in 1000 1060 1120; do run "empty-$time" "$time" WEBHOOK_FILE="$tmp/empty"; done
check "an empty webhook file still alerts" test "$verdict" = alert
check "and sends nothing" test "$(pages)" = 0
check "and reads not armed" grep -qx "armed no" "$state/last-run"

echo "== a page that does not go out"
fresh
say ping=fail curl=fail
run failing1 1000 WEBHOOK_FILE="$webhook"
run failing2 1060 WEBHOOK_FILE="$webhook"
run failing3 1120 WEBHOOK_FILE="$webhook"
check "a page curl refused fails the run" test "$rc" = 1
check "the journal says it did not go out" grep -q "the page did not go out" <<<"$output"
check "the alert is not remembered as sent" state_has "alerted 0"
check "curl was asked once" test "$(pages)" = 1
say curl=ok
run retry 1180 WEBHOOK_FILE="$webhook"
check "the next run pages again" test "$verdict" = alert
check "by a second call" test "$(pages)" = 2
check "remembered at the time it went out" state_has "alerted 1180"

echo "== every probe decides"
fresh
say ssh=fail
for time in 1000 1060 1120; do run "ssh-$time" "$time" WEBHOOK_FILE="$webhook"; done
check "a machine that pings and takes no ssh pages" test "$verdict" = alert
check "the page names the ssh port" grep -q "ssh=fail" "$calls/curl"
fresh
say dns_vip=fail dns_evo=ok
for time in 1000 1060 1120; do run "dns-$time" "$time" WEBHOOK_FILE="$webhook"; done
check "a DNS virtual address that does not answer pages while the machine does" test "$verdict" = alert
check "the page tells both readings of the DNS" grep -q "dns=fail dns_at_evo_x2=ok" "$calls/curl"

echo "== the forms of the webhook file"
printf 'https://discord.example/api/webhooks/2/y\n\n' > "$tmp/bare"
fresh
say ping=fail
for time in 1000 1060 1120; do run "bare-$time" "$time" WEBHOOK_FILE="$tmp/bare"; done
check "a bare address with line feeds after it reaches curl alone" grep -qx 'url = "https://discord.example/api/webhooks/2/y"' "$calls/curl.config"

echo "== a state file with other words in it"
fresh
say ping=fail
printf 'failures many\nalerted 7x\nsomething else\n' > "$state/state"
for time in 1000 1060 1120; do run "garbage-$time" "$time" WEBHOOK_FILE="$webhook"; done
check "a state that is not numbers counts nothing, so the third run pages" test "$verdict" = alert
check "and starts the alert at its own time" state_has "alerted 1120"

echo "== the arguments"
fresh
output="$("$script" "$state" "$evo" "$vip" "$name" x 1800 1000 2>&1)"
rc=$?
check "a threshold that is not a number is refused" test "$rc" = 2
check "and says which" grep -q "is not a whole number" <<<"$output"
output="$("$script" "$state" "$evo" 2>&1)"
rc=$?
check "a missing address is refused" test "$rc" != 0

echo "== tcp-probe itself"
port=21987
nc -l 127.0.0.1 "$port" &
listener=$!
sleep 1
"$probe" 127.0.0.1 "$port" > "$tmp/probe-open.log" 2>&1
rc=$?
check "a port that takes a connection answers 0" test "$rc" = 0
wait "$listener" 2> /dev/null
"$probe" 127.0.0.1 "$port" > "$tmp/probe-closed.log" 2>&1
rc=$?
check "a port nobody listens on is not 0" test "$rc" != 0
"$probe" 127.0.0.1 > "$tmp/probe-usage.log" 2>&1
rc=$?
check "one argument alone is refused" test "$rc" = 2

rm -rf "$tmp"
[ "$failed" = 0 ] && echo "ok    broadwell watchdog: every check passed"
exit "$failed"
