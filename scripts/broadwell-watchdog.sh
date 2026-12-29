#!/usr/bin/env bash
# The laptop's off-box watchdog (platforms/nixos/broadwell/watchdog.nix): one
# run probes evo-x2 and the LAN's DNS from this machine and pages Discord
# when they stop answering. Runbook: docs/services/broadwell.md, "The
# watchdog".
#
# Why here: every alert of evo-x2 is sent by evo-x2. When it freezes, sits in
# an emergency boot or is reset by its watchdog, nothing on it can say so
# (nine emergency boots in a row on 2026-11-30 and 12-01; the pool stood
# unmounted for four hours on 2026-12-20 before a session looked). This
# machine is the other one that is on at the desk, with its own route to the
# LAN's gateway and to the Pi's DNS.
#
# What a run does, in this order: ping evo-x2, reach its ssh port, ask the
# DNS virtual address for one name (whichever node holds it answers), and ask
# evo-x2's own resolver (a reading for the message, not a verdict). The first
# three decide. As many bad runs in a row as the fifth argument says page
# once; then one page every sixth-argument seconds while it stays bad, and
# one line when it answers again. The alert's state lives in the state
# directory, so a reboot of this machine during an outage pages again.
#
# What it cannot do: page without its webhook (the secret is not declared for
# this host: the journal says so and the probes still run), and reach Discord
# when the LAN's internet is out.
#
# The arguments are positional, so that tests/broadwell-watchdog-test.sh can
# drive each one: the state directory, evo-x2's address, the virtual DNS
# address, the name asked for, the bad runs before the first page, the
# seconds between two pages, and the time of this run in seconds since the
# epoch (the clock when omitted). WEBHOOK_FILE names the webhook once it is
# armed (the unit's credential).
#
# ping, dig, tcp-probe and curl are commands on the unit's PATH: the test
# puts its own there.
set -euo pipefail

state_dir=${1:?the state directory}
evo_address=${2:?the address of evo-x2}
dns_address=${3:?the virtual address of the DNS of the LAN}
dns_name=${4:?the name the DNS of the LAN must answer}
fail_after=${5:?the bad runs in a row before the first page}
remind_after=${6:?the seconds between two pages}
now=${7:-$(date +%s)}
webhook=${WEBHOOK_FILE:-}
if [ -n "$webhook" ] && [ -s "$webhook" ]; then
  armed=yes
else
  armed=no
fi

number() {
  [[ ${1:-} =~ ^[0-9]+$ ]] || {
    echo "watchdog: '$2' is not a whole number: '${1:-}'" >&2
    exit 2
  }
}
number "$fail_after" "the bad runs before the first page"
number "$remind_after" "the seconds between two pages"
number "$now" "the time of this run"

# ok or fail, and nothing of what the command printed. A failed probe is
# asked once more after a second: a switch that changes the machine's network
# profile activates it again, and the reading of that moment says nothing
# about evo-x2 (the first run after the switch of 2026-12-29 read ping and
# ssh fail beside a dns that answered).
tries() {
  local verdict=fail
  if "$@" > /dev/null 2>&1; then
    verdict=ok
  else
    sleep 1
    if "$@" > /dev/null 2>&1; then verdict=ok; fi
  fi
  echo "$verdict"
}

answered() {
  local answer
  answer="$(dig "@$1" +time=2 +tries=1 +short "$dns_name" 2> /dev/null | head -n 1)"
  if [ -n "$answer" ]; then
    echo ok
  else
    echo fail
  fi
}

page() {
  local message=$1 url
  if [ "$armed" = no ]; then
    echo "watchdog: not armed (this host holds no webhook), so this page was not sent: $message" >&2
    return 0
  fi
  # sops-nix renders the value of the one key the secret names; a whole YAML
  # file with that key is read as well. Without the line feed a file may end
  # with (the 2026-12-24 lesson).
  url="$(sed -n 's/^discord_webhook:[[:space:]]*//p' "$webhook" | head -n 1)"
  [ -n "$url" ] || url="$(head -n 1 "$webhook")"
  url="$(printf '%s' "$url" | tr -d '[:space:]')"
  payload="$(jq -cn --arg content "$message" '{content: $content}')"
  # The address goes to curl through its config on stdin, never on a command
  # line: a process list is readable by every account.
  if ! printf 'url = "%s"\n' "$url" |
    curl --config - --silent --show-error --fail --max-time 10 \
      --header 'Content-Type: application/json' \
      --data-binary "$payload"; then
    echo "watchdog: the page did not go out: $message" >&2
    return 1
  fi
  echo "watchdog: paged: $message"
}

ping="$(tries ping -c 1 -W 2 "$evo_address")"
ssh="$(tries tcp-probe "$evo_address" 22)"
dns="$(answered "$dns_address")"
dns_at_evo_x2="$(answered "$evo_address")"
reading="ping=$ping ssh=$ssh dns=$dns dns_at_evo_x2=$dns_at_evo_x2"

failures=0
alerted=0
reminded=0
if [ -r "$state_dir/state" ]; then
  while read -r key value; do
    case "$key" in
      failures) failures=$value ;;
      alerted) alerted=$value ;;
      reminded) reminded=$value ;;
    esac
  done < "$state_dir/state"
fi
[[ $failures =~ ^[0-9]+$ ]] || failures=0
[[ $alerted =~ ^[0-9]+$ ]] || alerted=0
[[ $reminded =~ ^[0-9]+$ ]] || reminded=0

if [ "$ping" = ok ] && [ "$ssh" = ok ] && [ "$dns" = ok ]; then
  if [ "$alerted" -gt 0 ]; then
    page "evo-x2 answers again (seen from broadwell): $reading, $(( (now - alerted) / 60 )) minutes after the first page."
    verdict=recovered
  else
    verdict=good
  fi
  failures=0
  alerted=0
  reminded=0
else
  failures=$((failures + 1))
  if [ "$alerted" -eq 0 ]; then
    if [ "$failures" -ge "$fail_after" ]; then
      page "evo-x2 or the LAN's DNS does not answer, seen from broadwell: $reading ($failures bad runs in a row). Another page every $((remind_after / 60)) minutes while it stays so."
      alerted=$now
      reminded=$now
      verdict=alert
    else
      verdict=pending
    fi
  elif [ $((now - reminded)) -ge "$remind_after" ]; then
    page "still not answering, seen from broadwell: $reading, $(( (now - alerted) / 60 )) minutes after the first page."
    reminded=$now
    verdict=remind
  else
    verdict=bad
  fi
fi

# The new state first as a file beside the old one: a run that ends between
# the two writes leaves one whole state, never half of one.
printf 'failures %s\nalerted %s\nreminded %s\n' "$failures" "$alerted" "$reminded" > "$state_dir/state.new"
mv "$state_dir/state.new" "$state_dir/state"
printf 'at %s\nverdict %s\narmed %s\n%s\n' "$now" "$verdict" "$armed" "$reading" > "$state_dir/last-run"
echo "watchdog: $verdict ($reading, armed=$armed)"
