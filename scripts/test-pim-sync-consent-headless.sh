#!/usr/bin/env bash
# Synthetic test of scripts/lib/pim-sync-consent-driver.mjs (runbook:
# docs/services/pim-sync.md, "A consent round from an agent session"): an EMPTY
# profile, no cookie is read. Drives the fake pages of
# scripts/lib/pim-sync-consent-fake.mjs through every branch of the decision loop and checks
# the driver's answers and that it leaves no browser behind.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
BROWSER=${1:?browser binary}
pass=0
fail=0
check() {
  if [ "$2" = "$3" ]; then
    pass=$((pass + 1))
    echo "PASS $1"
  else
    fail=$((fail + 1))
    echo "FAIL $1: want '$2', got '$3'"
  fi
}

free_port() {
  node -e 'const s=require("net").createServer();s.listen(0,"127.0.0.1",()=>{console.log(s.address().port);s.close()})'
}
P1=$(free_port)
P2=$(free_port)
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/1000}
W=$(mktemp -d "$XDG_RUNTIME_DIR/pimsync-driver-test.XXXXXXXX")
node "$HERE/scripts/lib/pim-sync-consent-fake.mjs" "$P1" "$P2" >"$W/fake.log" 2>&1 &
FAKE=$!
cleanup() {
  kill "$FAKE" 2>/dev/null || true
  wait "$FAKE" 2>/dev/null || true
  chmod -R u+wX "$W" 2>/dev/null || true
  find "$W" -depth -delete 2>/dev/null || true
}
trap cleanup EXIT INT TERM
for _ in $(seq 1 40); do
  [ "$(grep -c listening "$W/fake.log" || true)" = 2 ] && break
  sleep 0.25
done
[ "$(grep -c listening "$W/fake.log" || true)" = 2 ] || {
  echo "fake servers did not start"
  cat "$W/fake.log"
  exit 1
}

mkdir -m 700 "$W/profile"
base="http://127.0.0.2:$P1"
: >"$W/cmds"
n=0
for page in unverified?x=1\&y=2 consent-text pw unknown; do
  n=$((n + 1))
  printf '%s\n' "$base/$page" >"$W/url$n.txt"
  printf 'AUTO\t%s\t%s\n' lartyhd@gmail.com "$W/url$n.txt" >>"$W/cmds"
done
printf 'QUIT\n' >>"$W/cmds"

timeout 150 node "$HERE/scripts/lib/pim-sync-consent-driver.mjs" --browser "$BROWSER" --profile "$W/profile" --idle-ms 60000 --start-origin "http://127.0.0.2:$P1/" <"$W/cmds" >"$W/driver.log" 2>&1
rc=$?
echo "driver rc=$rc"
sed -E 's#(https?://[^ ]{40})[^ ]*#\1…#g' "$W/driver.log" | cut -c1-220 | head -90
echo "--- verdicts"
check "driver exits 0" 0 "$rc"
check "two RESULT OK" 2 "$(grep -c '^RESULT OK' "$W/driver.log" || true)"
check "unverified advanced clicked" 1 "$(grep -c 'click unverified-app advanced link' "$W/driver.log" || true)"
check "unverified continue clicked" 1 "$(grep -c 'click unverified-app continue link' "$W/driver.log" || true)"
check "account row clicked" 1 "$(grep -c 'click account row' "$W/driver.log" || true)"
check "approve by id clicked" 1 "$(grep -c 'click approve button #' "$W/driver.log" || true)"
check "approve by text clicked" 1 "$(grep -c 'click approve button by text' "$W/driver.log" || true)"
check "password page aborts" 1 "$(grep -c '^RESULT ABORT a password page' "$W/driver.log" || true)"
check "unknown page asks for help" 1 "$(grep -c '^NEED-HELP an unknown page' "$W/driver.log" || true)"
[ "$(grep -c '^\[diag\] clickables:' "$W/driver.log" || true)" -ge 1 ] && r=1 || r=0
check "help lists clickables" 1 "$r"
check "browser closed cleanly" 1 "$(grep -c '^BROWSER-EXIT code=0' "$W/driver.log" || true)"
check "no query string printed" 0 "$(grep -c 'x=1&y=2' "$W/driver.log" || true)"
sleep 1
check "no browser process left" 0 "$(pgrep -fc -- "--user-data-dir=$W/profile" || true)"
echo "PASS: $pass FAIL: $fail"
[ "$fail" = 0 ]
