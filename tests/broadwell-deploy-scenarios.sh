#!/usr/bin/env bash
# scripts/broadwell-deploy.sh against a scripted machine
# (tests/test-broadwell-deploy.nix). No network and no store are touched:
# `nix`, `nixos-rebuild` and `ssh` are fakes on PATH that record every call
# and answer from files. What stays real is the script's own logic: its
# parsing, the facts it reads, what it refuses and before what, what it puts
# on a machine's stdin, and its exit code. `ssh-to-age` is real too: the
# recipients are derived from two key pairs made here, so the comparison the
# deploy refuses on is the true one.
#
# Every line starts with ok or FAIL. The exit code is 0 only when nothing
# failed.
set -uo pipefail

# The scripts sit beside this test in the tree; the build sandbox names its
# copies. The app (the store path of the deploy-broadwell program) is given by
# name: without it the last section is skipped.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
deployScript="${deployScript:-$here/../scripts/broadwell-deploy.sh}"
verifyScript="${verifyScript:-$here/../scripts/broadwell-verify.sh}"
app="${app:-}"
[ -f "$deployScript" ] && [ -f "$verifyScript" ] || {
  echo "FAIL  the deploy and verify scripts were not found beside this test ($here/../scripts); set deployScript and verifyScript"
  exit 1
}
tmp="$(mktemp -d)"
fake="$tmp/fake"
facts="$tmp/facts"
export HOME="$tmp/home"
export PATH="$fake:$PATH"
export TOPLEVEL=/nix/store/00000000000000000000000000000000-nixos-system-broadwell
mkdir -p "$fake" "$facts" "$HOME"
# Both scripts where the app keeps them: beside each other. The deploy script
# finds the verify script through its own location, in a store path with no
# siblings it would rightly refuse.
bin="$tmp/bin"
mkdir -p "$bin"
cp "$deployScript" "$bin/broadwell-deploy.sh"
cp "$verifyScript" "$bin/broadwell-verify.sh"

# The fakes. Each names itself in the record of calls, then answers.
cat >"$fake/nix" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
printf 'nix %s\n' "$*" >> "$CALLS"
[ "${EVAL_FAILS:-0}" = 1 ] && exit 1
case "$*" in
"eval --json "*"#nixosConfigurations.broadwell --apply "*)
  cat "$FACTS_JSON"
  ;;
"eval --raw "*"#nixosConfigurations.broadwell.config.system.build.toplevel")
  printf '%s\n' "$TOPLEVEL"
  ;;
"flake archive --to ssh://"*)
  # The flake and its inputs, copied to the build host.
  exit "${ARCHIVE_EXIT:-0}"
  ;;
*)
  echo "fake nix: unexpected call: $*" >&2
  exit 1
  ;;
esac
EOF
cat >"$fake/nixos-rebuild" <<'EOF'
#!/usr/bin/env bash
printf 'nixos-rebuild %s\n' "$*" >> "$CALLS"
printf 'NIX_SSHOPTS=%s\n' "${NIX_SSHOPTS:-}" >> "$CALLS"
exit "${REBUILD_EXIT:-0}"
EOF
cat >"$fake/ssh" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
printf 'ssh' >> "$CALLS"
printf ' %s' "$@" >> "$CALLS"
printf '\n' >> "$CALLS"
[ "${UNREACHABLE:-0}" = 1 ] && exit 255
# The address is known under another key, an installer stick's: ssh stops
# before it authenticates, and says so.
if [ "${HOSTKEY_MISMATCH:-0}" = 1 ]; then
  echo "Host key verification failed." >&2
  exit 255
fi
# Reached for the check, gone for every later login.
[ "${DROP_LATER:-0}" = 1 ] && [[ $* != *" true" ]] && exit 255
case "$*" in
*" true") exit 0 ;;
*"cat /etc/ssh/ssh_host_ed25519_key.pub") cat "$HOST_KEY_PUB" ;;
*" bash -s")
  # A script on stdin is kept, not run: the assertions read what was fed.
  count="$(( $(cat "$STDIN/count" 2> /dev/null || echo 0) + 1 ))"
  echo "$count" > "$STDIN/count"
  cat > "$STDIN/$count"
  if grep -q '^echo "VERIFY PASS"$' "$STDIN/$count"; then
    cat "$VERIFY_ANSWER"
    exit "${VERIFY_EXIT:-0}"
  fi
  # The triage and the post-switch probe only inform: a machine that is fine.
  echo "stand-in: ran the script of stdin $count"
  exit 0
  ;;
*)
  echo "fake ssh: unexpected call: $*" >&2
  exit 1
  ;;
esac
EOF
chmod +x "$fake"/*
# The build sandbox has no /usr/bin/env: each fake names the bash of here.
for program in nix nixos-rebuild ssh; do
  sed -i "1s|^#!/usr/bin/env bash\$|#!$(command -v bash)|" "$fake/$program"
done

ssh-keygen -q -t ed25519 -N '' -C anchored -f "$tmp/anchored"
ssh-keygen -q -t ed25519 -N '' -C other -f "$tmp/other"
: >"$tmp/empty.pub"
echo "not a key at all" >"$tmp/garbage.pub"
anchored="$(ssh-to-age <"$tmp/anchored.pub")"
other="$(ssh-to-age <"$tmp/other.pub")"

# What the real `nix eval` answers: the facts, in the shapes the scenarios
# need. The key pairs exist only here; their recipients are real derivations.
# The runner's facts as the real evaluation answers them for the installed
# laptop (platforms/nixos/broadwell/forgejo-runner.nix). A scenario may pass
# another object, or null for a configuration that predates the runner.
# The btop window's facts as the installed laptop's evaluation answers them
# (platforms/nixos/broadwell/desktop.nix); null for a configuration from
# before the window. The NetBird client's facts as the installed laptop's
# evaluation answers them (platforms/nixos/broadwell/netbird.nix); null for a
# configuration from before the client.
runner_on='{"enable":true,"registrationArmed":false,"url":"https://forgejo.home.lan","unit":"forgejo-runner-broadwell.service","stateDir":"/var/lib/forgejo-runner/broadwell","labels":["broadwell:host"],"nixBuildJobs":1,"nixBuildCores":4,"registrationTokenPath":"/run/secrets/forgejo-runner-registration","cacheRoot":"/var/lib/forgejo-runner-cache"}'
desktop_on='{"unit":"btop-window.service","updateMs":500}'
netbird_on='{"enable":true,"armed":false,"useMeshNetwork":false,"unit":"netbird-broadwell.service","loginUnit":"netbird-broadwell-login.service","managementUrl":"https://netbird.larsartmann.cloud","interface":"nb-broadwell","setupKeyPath":"/run/secrets/netbird_setup_key"}'
# The off-box watchdog's facts as the installed laptop's evaluation answers
# them (platforms/nixos/broadwell/watchdog.nix); null for a configuration from
# before it.
watchdog_on='{"enable":true,"webhookArmed":false,"webhookFile":null,"ageRecipient":"","watchedAddress":"192.0.2.150","dnsAddress":"192.0.2.53","dnsName":"forgejo.example","interval":"1min","failAfter":3,"remindAfter":1800,"unit":"broadwell-watchdog.service","timer":"broadwell-watchdog.timer","stateDir":"/var/lib/broadwell-watchdog"}'
write_facts() {
  jq -n --arg armed "$2" --arg recipient "$3" --arg key_path "$4" --argjson lan "$5" --argjson runner "${6:-$runner_on}" --argjson desktop "${7:-$desktop_on}" --argjson netbird "${8:-null}" --argjson watchdog "${9:-null}" '
    {
      address: "192.0.2.10",
      armed: ($armed == "true"),
      recipient: $recipient,
      key_path: $key_path,
      door: "https://ai-meter-api.home.lan/health",
      lan: $lan,
      runner: $runner,
      desktop: $desktop,
      netbird: $netbird,
      watchdog: $watchdog,
    }' >"$facts/$1.json"
}
the_lan='{"address1":"192.0.2.10/24,192.0.2.1","dns":"192.0.2.53;192.0.2.151;","gateway":"192.0.2.1","method":"manual"}'
write_facts armed true "$anchored" /run/secrets/ai-meter-client-key "$the_lan"
write_facts unarmed false "" /run/secrets/ai-meter-client-key "$the_lan"
write_facts no-lan true "$anchored" /run/secrets/ai-meter-client-key null
write_facts quoted true "$anchored" "/run/secrets/it's" "$the_lan"
write_facts no-runner true "$anchored" /run/secrets/ai-meter-client-key "$the_lan" null
write_facts no-btop true "$anchored" /run/secrets/ai-meter-client-key "$the_lan" "$runner_on" null
write_facts runner-off true "$anchored" /run/secrets/ai-meter-client-key "$the_lan" '{"enable":false}'
write_facts runner-token false "$anchored" /run/secrets/ai-meter-client-key "$the_lan" "$(jq -c '.registrationArmed = true' <<<"$runner_on")"
write_facts runner-two-labels false "$anchored" /run/secrets/ai-meter-client-key "$the_lan" "$(jq -c '.labels = ["broadwell:host", "lint:host"]' <<<"$runner_on")"
write_facts runner-shared true "$anchored" /run/secrets/ai-meter-client-key "$the_lan" "$(jq -c '.takeSharedLabels = true | .labels = ["broadwell:host", "native:host", "ubuntu-latest:host"]' <<<"$runner_on")"
write_facts netbird-on true "$anchored" /run/secrets/ai-meter-client-key "$the_lan" "$runner_on" "$desktop_on" "$netbird_on"
write_facts netbird-armed false "$anchored" /run/secrets/ai-meter-client-key "$the_lan" "$runner_on" "$desktop_on" "$(jq -c '.armed = true' <<<"$netbird_on")"
write_facts netbird-off true "$anchored" /run/secrets/ai-meter-client-key "$the_lan" "$runner_on" "$desktop_on" '{"enable":false}'
write_facts watchdog-on true "$anchored" /run/secrets/ai-meter-client-key "$the_lan" "$runner_on" "$desktop_on" "$netbird_on" "$watchdog_on"
write_facts watchdog-armed true "$anchored" /run/secrets/ai-meter-client-key "$the_lan" "$runner_on" "$desktop_on" "$netbird_on" "$(jq -c '.webhookArmed = true' <<<"$watchdog_on")"
write_facts watchdog-off true "$anchored" /run/secrets/ai-meter-client-key "$the_lan" "$runner_on" "$desktop_on" null '{"enable":false}'
printf 'ok    stand-in machine\nVERIFY PASS\n' >"$facts/verify-answer"

export FACTS_JSON="$facts/armed.json"
export HOST_KEY_PUB="$tmp/anchored.pub"
export VERIFY_ANSWER="$facts/verify-answer"

pass=0
failed=0
ok() {
  echo "ok    $*"
  pass=$((pass + 1))
}
bad() {
  echo "FAIL  $*"
  failed=$((failed + 1))
}
has_text() { grep -qF -- "$2" <<<"$1"; }
show() {
  local line
  while IFS= read -r line; do echo "      | $line"; done <<<"$1"
}
# run <args>: the script once, with a fresh record. Sets OUT and RC.
run() {
  runs=$((runs + 1))
  export CALLS="$tmp/calls-$runs" STDIN="$tmp/stdin-$runs"
  mkdir -p "$STDIN"
  OUT="$(bash "$bin/broadwell-deploy.sh" "$@" 2>&1)"
  RC=$?
}
runs=0
count_calls() {
  if [ -f "$CALLS" ]; then grep -c -- "$1" "$CALLS" || true; else echo 0; fi
}
# expect <name> <kind> <text> [n]: a claim about the last run.
#   rc_is N | says T | lacks T | called T | uncalled T | count P N
#   before A B   the call A comes before the call B in the record
expect() {
  local name=$1 kind=$2 text=$3 want=${4:-} got after
  case "$kind" in
  rc_is) if [ "$RC" = "$text" ]; then ok "$name (exit $RC)"; else
    bad "$name: exit $RC, want $text"
    show "$OUT"
  fi ;;
  says) if has_text "$OUT" "$text"; then ok "$name"; else
    bad "$name: the output does not say: $text"
    show "$OUT"
  fi ;;
  lacks) if has_text "$OUT" "$text"; then bad "$name: the output says: $text"; else ok "$name"; fi ;;
  called) if has_text "$(cat "$CALLS" 2>/dev/null)" "$text"; then ok "$name"; else bad "$name: nothing was called with: $text"; fi ;;
  uncalled) if has_text "$(cat "$CALLS" 2>/dev/null)" "$text"; then bad "$name: something was called with: $text"; else ok "$name"; fi ;;
  count)
    got="$(count_calls "$text")"
    if [ "$got" = "$want" ]; then ok "$name ($got)"; else bad "$name: $got times, want $want"; fi
    ;;
  before)
    got="$(grep -n -F -- "$text" "$CALLS" 2>/dev/null | head -n 1 | cut -d: -f1)"
    after="$(grep -n -F -- "$want" "$CALLS" 2>/dev/null | head -n 1 | cut -d: -f1)"
    if [ -n "$got" ] && [ -n "$after" ] && [ "$got" -lt "$after" ]; then ok "$name"; else
      bad "$name: '$text' does not come before '$want'"
    fi
    ;;
  *) bad "expect: unknown kind '$kind'" ;;
  esac
}
# expect_fed <name> <login N> <kind> <a> [b]: the same, about what the script
# put on the stdin of the Nth `bash -s` login.
#   starts <lines> <text>  the first LINES lines are TEXT (\n between them)
#   rest <lines> <file>    what follows the first LINES lines is FILE
#   says <text> | lacks <text>
expect_fed() {
  local name=$1 n=$2 kind=$3 a=${4:-} b=${5:-} fed got
  if [ ! -f "$STDIN/$n" ]; then
    bad "$name: there was no login $n on stdin"
    return
  fi
  fed="$(cat "$STDIN/$n")"
  case "$kind" in
  starts)
    got="$(head -n "$a" "$STDIN/$n")"
    if [ "$got" = "$(printf '%b' "$b")" ]; then ok "$name"; else
      bad "$name: stdin starts with:"
      show "$got"
    fi
    ;;
  rest)
    if tail -n "+$((a + 1))" "$STDIN/$n" | cmp -s - "$b"; then ok "$name"; else bad "$name: stdin after $a lines is not $b"; fi
    ;;
  says) if has_text "$fed" "$a"; then ok "$name"; else bad "$name: stdin does not carry: $a"; fi ;;
  lacks) if has_text "$fed" "$a"; then bad "$name: stdin carries: $a"; else ok "$name"; fi ;;
  *) bad "expect_fed: unknown kind '$kind'" ;;
  esac
}

echo "--- usage and parsing"
run --help
expect "help exits 0" rc_is 0
expect "help names verify" says "or verify:"
expect "help names verify's options" says "--any-system"
expect "help names where the system is built" says "BROADWELL_BUILD_HOST"
expect "help runs nothing" uncalled "nix "

run frobnicate
expect "an unknown action exits 1" rc_is 1
expect "an unknown action prints the usage" says "usage: nix run .#deploy-broadwell"
expect "an unknown action says nothing was deployed" says "nothing was deployed"
expect "an unknown action evaluates nothing" uncalled "nix "

run switch --calls
expect "a verify option on another action exits 1" rc_is 1
expect "a verify option on another action is named" says "--calls belongs to verify"

run switch --nope
expect "an unknown option exits 1" rc_is 1
expect "an unknown option is named" says "unknown option '--nope'"

echo "--- the facts"
EVAL_FAILS=1 run switch
expect "a configuration that does not evaluate exits 1" rc_is 1
expect "a configuration that does not evaluate is named" says "the broadwell configuration did not evaluate"
expect "a configuration that does not evaluate reaches no machine" uncalled "ssh "

FACTS_JSON="$facts/no-lan.json" run switch
expect "a configuration without the static profile exits 1" rc_is 1
expect "a configuration without the static profile names it" says "declares no static profile broadwell-lan"
expect "a configuration without the static profile copies nothing" uncalled "nixos-rebuild "

echo "--- the machine"
UNREACHABLE=1 run switch
expect "an unreachable machine exits 1" rc_is 1
expect "an unreachable machine is named" says "cannot SSH to root@192.0.2.10"
expect "an unreachable machine copies nothing" uncalled "nixos-rebuild "

# Armed, and the machine's host key is another's: the refusal that matters.
HOST_KEY_PUB="$tmp/other.pub" run switch
expect "an armed deploy to a machine with another host key exits 1" rc_is 1
expect "an armed deploy to another machine names both recipients" says "derives the age recipient $other, not $anchored"
expect "an armed deploy to another machine says nothing was deployed" says "nothing was deployed"
expect "an armed deploy to another machine copies nothing" uncalled "nixos-rebuild "
expect "the host key was asked for once, as the public key" count "cat /etc/ssh/ssh_host_ed25519_key.pub" 1
expect "the private key was never asked for" uncalled "cat /etc/ssh/ssh_host_ed25519_key "

HOST_KEY_PUB="$tmp/empty.pub" run switch
expect "a machine that hands out no host key exits 1" rc_is 1
expect "a machine that hands out no host key is named" says "could not derive broadwell's age recipient"
expect "a machine that hands out no host key is named exactly" says "the machine answered ''"
expect "a machine that hands out no host key gets nothing" says "nothing was deployed"
expect "a machine that hands out no host key copies nothing" uncalled "nixos-rebuild "

HOST_KEY_PUB="$tmp/garbage.pub" run switch
expect "a machine that hands out something that is no key exits 1" rc_is 1
expect "a machine that hands out something that is no key is named" says "could not derive broadwell's age recipient"
expect "a machine that hands out something that is no key copies nothing" uncalled "nixos-rebuild "

run test
expect "an armed deploy to the anchored machine proceeds" rc_is 0
expect "it rebuilds once, with the action, the target and the build host" called "nixos-rebuild test --flake .#broadwell --target-host root@192.0.2.10 --build-host root@192.0.2.10 --no-write-lock-file"
expect "the target builds its own system" says "(flake ., built on root@192.0.2.10)"
expect "the flake and its inputs are copied to the build host first" called "nix flake archive --to ssh://root@192.0.2.10 ."
expect "that copy comes before the rebuild" before "nix flake archive --to ssh://root@192.0.2.10 ." "nixos-rebuild test"
expect "it rebuilds exactly once" count "^nixos-rebuild " 1
expect "nixos-rebuild logs in with the script's own ssh options" called "NIX_SSHOPTS=-o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=10 -o ServerAliveCountMax=6"
expect "it says the key is armed" says "client key     armed: the switch renders /run/secrets/ai-meter-client-key"
expect "it names the door" says "ai-meter door  https://ai-meter-api.home.lan/health"
expect "it names the LAN profile" says "lan profile    192.0.2.10/24,192.0.2.1  resolvers 192.0.2.53;192.0.2.151;"
expect "a non-switch action logs in for no probe" uncalled "bash -s"

FACTS_JSON="$facts/unarmed.json" HOST_KEY_PUB="$tmp/other.pub" run test
expect "an unarmed deploy does not ask for the host key" uncalled "cat /etc/ssh/ssh_host_ed25519_key.pub"
expect "an unarmed deploy proceeds" rc_is 0
expect "an unarmed deploy says the key is not armed" says "client key     not armed"
expect "an unarmed deploy says why" says "does not carry broadwell's age recipient"

BROADWELL_TARGET=lars@192.0.2.99 run test /some/flake
expect "BROADWELL_TARGET overrides the target" called "nixos-rebuild test --flake /some/flake#broadwell --target-host lars@192.0.2.99 --build-host lars@192.0.2.99 --no-write-lock-file"
expect "the copy takes the flake URL too" called "nix flake archive --to ssh://lars@192.0.2.99 /some/flake"
expect "the flake URL is used for the facts" called "nix eval --json /some/flake#nixosConfigurations.broadwell"
expect "the flake URL is used for the recipient pre-check" called "ssh -o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=10 -o ServerAliveCountMax=6 lars@192.0.2.99 cat /etc/ssh/ssh_host_ed25519_key.pub"

echo "--- where the system is built (2026-12-16: the laptop builds itself)"
BROADWELL_BUILD_HOST=here run test
expect "BROADWELL_BUILD_HOST=here builds on this host" rc_is 0
expect "it rebuilds without a build host" called "nixos-rebuild test --flake .#broadwell --target-host root@192.0.2.10 --no-write-lock-file"
expect "it copies no flake to the target" uncalled "nix flake archive"
BROADWELL_BUILD_HOST=builder@192.0.2.7 run test
expect "BROADWELL_BUILD_HOST names another build host" called "nixos-rebuild test --flake .#broadwell --target-host root@192.0.2.10 --build-host builder@192.0.2.7 --no-write-lock-file"
expect "the flake is copied to that host" called "nix flake archive --to ssh://builder@192.0.2.7 ."
ARCHIVE_EXIT=1 run test
expect "a flake that cannot be copied refuses" rc_is 1
expect "it rebuilds nothing" uncalled "nixos-rebuild "
expect "it says what it could not copy" says "the flake and its inputs could not be copied to root@192.0.2.10; nothing was deployed"

echo "--- switch"
run switch
expect "a switch exits 0" rc_is 0
expect "a switch rebuilds with switch" called "nixos-rebuild switch --flake .#broadwell --target-host root@192.0.2.10 --build-host root@192.0.2.10 --no-write-lock-file"
expect "a switch logs in once more, for the probe" count " bash -s" 1
expect_fed "the probe's stdin starts with its four facts" 1 starts 4 "DOOR='https://ai-meter-api.home.lan/health'\nKEY_PATH='/run/secrets/ai-meter-client-key'\nRUNNER_UNIT='forgejo-runner-broadwell.service'\nBTOP_UNIT='btop-window.service'"
expect_fed "the probe's stdin carries the probe" 1 says "client key"
expect "a switch points at the verdict" says "nix run .#deploy-broadwell -- verify"

REBUILD_EXIT=100 run switch
expect "a failed switch exits with nixos-rebuild's code" rc_is 100
expect "a failed switch runs the triage" says "--- triage: nixos-rebuild exited with code 100"
expect "the triage names the expected system" says "expected  $TOPLEVEL"
expect "the failed switch logs in once, for the triage" count " bash -s" 1
expect_fed "the triage's stdin starts with the expected system" 1 starts 1 "EXPECTED='$TOPLEVEL'"

# Switched, and gone: nixos-rebuild said 0, and no probe ran. That is no
# success (unarmed, so the login that asks for the host key is not in the way).
FACTS_JSON="$facts/unarmed.json" DROP_LATER=1 run switch
expect "a machine lost after the switch exits 3" rc_is 3
expect "it says the switch command itself succeeded" says "nixos-rebuild exited 0, but the post-switch probe could not run (ssh exit code 255)"
expect "it names the way back" says "nixos-rebuild switch --rollback puts the previous generation back"
expect "it still points at the verdict" says "nix run .#deploy-broadwell -- verify"

echo "--- verify"
run verify
expect "verify exits 0 on a passing machine" rc_is 0
expect "verify rebuilds nothing" uncalled "nixos-rebuild "
expect "verify evaluated the toplevel" called "nix eval --raw .#nixosConfigurations.broadwell.config.system.build.toplevel"
expect "verify logs in once" count " bash -s" 1
expect "verify relays the machine's verdict" says "VERIFY PASS"
expect_fed "verify's stdin starts with the facts, each a quoted shell word" 1 starts 19 "ARMED=true\nHEALTH='https://ai-meter-api.home.lan/health'\nKEY_PATH='/run/secrets/ai-meter-client-key'\nLAN_ADDRESS1='192.0.2.10/24,192.0.2.1'\nLAN_DNS='192.0.2.53;192.0.2.151;'\nRUNNER=true\nRUNNER_TOKEN=false\nRUNNER_URL='https://forgejo.home.lan'\nRUNNER_UNIT='forgejo-runner-broadwell.service'\nRUNNER_STATE='/var/lib/forgejo-runner/broadwell'\nRUNNER_LABELS='broadwell:host'\nRUNNER_SHARED=false\nRUNNER_JOBS='1'\nRUNNER_CORES='4'\nRUNNER_TOKEN_PATH='/run/secrets/forgejo-runner-registration'\nRUNNER_CACHE='/var/lib/forgejo-runner-cache'\nBTOP_UNIT='btop-window.service'\nBTOP_UPDATE_MS='500'\nEXPECTED='$TOPLEVEL'"
expect_fed "verify's stdin is then the verify script, unchanged" 1 rest 19 "$verifyScript"

run verify --any-system
expect_fed "--any-system leaves the toplevel out of the stdin" 1 rest 18 "$verifyScript"
expect "--any-system does not evaluate the toplevel" uncalled "nix eval --raw"

run verify --calls
expect_fed "--calls asks for the completion" 1 says "CALL=1"
expect_fed "--calls asks for the crush run" 1 says "CRUSH=1"

echo "--- the btop window's facts"
run test
expect "the banner names the btop window and its update rate" says "desktop        btop window: btop-window.service, btop updating every 500 ms"
FACTS_JSON="$facts/no-btop.json" run test
expect "a configuration from before the btop window deploys" rc_is 0
expect "its banner says there is no btop window" says "desktop        no btop window"
FACTS_JSON="$facts/no-btop.json" run switch
expect_fed "the probe is fed no btop window on such a configuration" 1 says "BTOP_UNIT=''"
FACTS_JSON="$facts/no-btop.json" run verify
expect_fed "verify is fed an empty BTOP_UNIT" 1 says "BTOP_UNIT=''"
expect_fed "verify is fed an empty BTOP_UPDATE_MS" 1 says "BTOP_UPDATE_MS=''"

echo "--- the NetBird client's facts"
run test
expect "a configuration from before the NetBird client says so" says "netbird        no client: a configuration from before it"
FACTS_JSON="$facts/netbird-on.json" run test
expect "the banner says the daemon runs and no key is armed" says "netbird        on: the daemon runs, and is no peer until the enrollment key's file is armed"
expect "no key armed, the banner promises no peer" lacks "a peer of"
FACTS_JSON="$facts/netbird-armed.json" run test
expect "the banner names the control plane and the armed key" says "netbird        on: a peer of https://netbird.larsartmann.cloud (enrollment key armed: the first start logs in)"
FACTS_JSON="$facts/netbird-off.json" run test
expect "a configuration that declares no NetBird client deploys" rc_is 0
expect "its banner says the client is off" says "netbird        off"
FACTS_JSON="$facts/netbird-on.json" run switch
expect_fed "the probe is fed the NetBird daemon's unit after the btop window's" 1 starts 5 "DOOR='https://ai-meter-api.home.lan/health'\nKEY_PATH='/run/secrets/ai-meter-client-key'\nRUNNER_UNIT='forgejo-runner-broadwell.service'\nBTOP_UNIT='btop-window.service'\nNETBIRD_UNIT='netbird-broadwell.service'"
FACTS_JSON="$facts/netbird-off.json" run switch
expect_fed "a configuration from before the client feeds the probe an empty unit" 1 starts 5 "DOOR='https://ai-meter-api.home.lan/health'\nKEY_PATH='/run/secrets/ai-meter-client-key'\nRUNNER_UNIT='forgejo-runner-broadwell.service'\nBTOP_UNIT='btop-window.service'\nNETBIRD_UNIT=''"
FACTS_JSON="$facts/netbird-on.json" run verify
expect_fed "verify is fed the NetBird facts after the btop ones, each a quoted shell word" 1 starts 27 "ARMED=true\nHEALTH='https://ai-meter-api.home.lan/health'\nKEY_PATH='/run/secrets/ai-meter-client-key'\nLAN_ADDRESS1='192.0.2.10/24,192.0.2.1'\nLAN_DNS='192.0.2.53;192.0.2.151;'\nRUNNER=true\nRUNNER_TOKEN=false\nRUNNER_URL='https://forgejo.home.lan'\nRUNNER_UNIT='forgejo-runner-broadwell.service'\nRUNNER_STATE='/var/lib/forgejo-runner/broadwell'\nRUNNER_LABELS='broadwell:host'\nRUNNER_SHARED=false\nRUNNER_JOBS='1'\nRUNNER_CORES='4'\nRUNNER_TOKEN_PATH='/run/secrets/forgejo-runner-registration'\nRUNNER_CACHE='/var/lib/forgejo-runner-cache'\nBTOP_UNIT='btop-window.service'\nBTOP_UPDATE_MS='500'\nNETBIRD=true\nNETBIRD_ARMED=false\nNETBIRD_MESH=false\nNETBIRD_UNIT='netbird-broadwell.service'\nNETBIRD_LOGIN_UNIT='netbird-broadwell-login.service'\nNETBIRD_MANAGEMENT='https://netbird.larsartmann.cloud'\nNETBIRD_INTERFACE='nb-broadwell'\nNETBIRD_KEY_PATH='/run/secrets/netbird_setup_key'\nEXPECTED='$TOPLEVEL'"
expect_fed "the verify script follows the NetBird facts, unchanged" 1 rest 27 "$verifyScript"
FACTS_JSON="$facts/netbird-on.json" run verify --any-system
expect_fed "--any-system leaves the toplevel out here too" 1 rest 26 "$verifyScript"
FACTS_JSON="$facts/netbird-armed.json" run verify
expect_fed "an armed enrollment key reaches verify as true" 1 says "NETBIRD_ARMED=true"
FACTS_JSON="$facts/netbird-off.json" run verify
expect_fed "a configuration that declares no client feeds the other facts and off" 1 says "NETBIRD=false"


echo "--- the off-box watchdog's facts"
run test
expect "a configuration from before the watchdog says so" says "watchdog       none: a configuration from before it"
FACTS_JSON="$facts/watchdog-on.json" run test
expect "the banner says the watchdog probes and cannot page" says "watchdog       on: evo-x2 at 192.0.2.150 and the DNS at 192.0.2.53 probed every run (no webhook armed for this host: it probes and cannot page"
FACTS_JSON="$facts/watchdog-armed.json" run test
expect "an armed watchdog's banner says it pages" says "watchdog       on: evo-x2 at 192.0.2.150 and the DNS at 192.0.2.53 probed every run (webhook armed: it pages)"
FACTS_JSON="$facts/watchdog-off.json" run test
expect "a configuration that declares no watchdog deploys" rc_is 0
expect "its banner says the watchdog is off" says "watchdog       off"
FACTS_JSON="$facts/watchdog-on.json" run switch
expect_fed "the probe is fed the watchdog's timer and unit after the NetBird client's" 1 starts 7 "DOOR='https://ai-meter-api.home.lan/health'\nKEY_PATH='/run/secrets/ai-meter-client-key'\nRUNNER_UNIT='forgejo-runner-broadwell.service'\nBTOP_UNIT='btop-window.service'\nNETBIRD_UNIT='netbird-broadwell.service'\nWATCHDOG_TIMER='broadwell-watchdog.timer'\nWATCHDOG_UNIT='broadwell-watchdog.service'"
expect_fed "the probe asks for the watchdog's timer and the result of its newest run" 1 says '"watchdog" "$(systemctl is-active "$WATCHDOG_TIMER" 2>&1)" "$(systemctl show -p Result --value "$WATCHDOG_UNIT" 2>&1)"'
FACTS_JSON="$facts/watchdog-off.json" run switch
expect_fed "a configuration that switches the watchdog off feeds the probe its empty names" 1 says "WATCHDOG_TIMER=''"
FACTS_JSON="$facts/netbird-on.json" run switch
expect_fed "a configuration from before the watchdog feeds the probe nothing of it" 1 lacks "WATCHDOG_TIMER='"
FACTS_JSON="$facts/watchdog-on.json" run verify
expect_fed "verify is fed the watchdog facts after the NetBird ones, each a quoted shell word" 1 starts 35 "ARMED=true\nHEALTH='https://ai-meter-api.home.lan/health'\nKEY_PATH='/run/secrets/ai-meter-client-key'\nLAN_ADDRESS1='192.0.2.10/24,192.0.2.1'\nLAN_DNS='192.0.2.53;192.0.2.151;'\nRUNNER=true\nRUNNER_TOKEN=false\nRUNNER_URL='https://forgejo.home.lan'\nRUNNER_UNIT='forgejo-runner-broadwell.service'\nRUNNER_STATE='/var/lib/forgejo-runner/broadwell'\nRUNNER_LABELS='broadwell:host'\nRUNNER_SHARED=false\nRUNNER_JOBS='1'\nRUNNER_CORES='4'\nRUNNER_TOKEN_PATH='/run/secrets/forgejo-runner-registration'\nRUNNER_CACHE='/var/lib/forgejo-runner-cache'\nBTOP_UNIT='btop-window.service'\nBTOP_UPDATE_MS='500'\nNETBIRD=true\nNETBIRD_ARMED=false\nNETBIRD_MESH=false\nNETBIRD_UNIT='netbird-broadwell.service'\nNETBIRD_LOGIN_UNIT='netbird-broadwell-login.service'\nNETBIRD_MANAGEMENT='https://netbird.larsartmann.cloud'\nNETBIRD_INTERFACE='nb-broadwell'\nNETBIRD_KEY_PATH='/run/secrets/netbird_setup_key'\nWATCHDOG=true\nWATCHDOG_ARMED=false\nWATCHDOG_UNIT='broadwell-watchdog.service'\nWATCHDOG_TIMER='broadwell-watchdog.timer'\nWATCHDOG_STATE='/var/lib/broadwell-watchdog'\nWATCHDOG_WATCHED='192.0.2.150'\nWATCHDOG_DNS='192.0.2.53'\nWATCHDOG_NAME='forgejo.example'\nEXPECTED='$TOPLEVEL'"
expect_fed "the verify script follows the watchdog facts, unchanged" 1 rest 35 "$verifyScript"
FACTS_JSON="$facts/watchdog-armed.json" run verify
expect_fed "an armed webhook reaches verify as true" 1 says "WATCHDOG_ARMED=true"
FACTS_JSON="$facts/watchdog-off.json" run verify
expect_fed "a configuration that switches the watchdog off feeds the rest and off" 1 says "WATCHDOG=false"
FACTS_JSON="$facts/netbird-on.json" run verify
expect_fed "a configuration from before the watchdog feeds verify nothing of it" 1 lacks "WATCHDOG_="
FACTS_JSON="$facts/armed.json" run verify

echo "--- the runner's facts"
run test
expect "the banner says the runner is on" says "runner         on: jobs whose workflow says runs-on broadwell, for https://forgejo.home.lan"
expect "no token declared, the banner says nothing of a registration" lacks "registration token declared"
run switch
expect_fed "the probe asks for the runner's unit" 1 says '"runner" "$(systemctl is-active "$RUNNER_UNIT" 2>&1)"'
FACTS_JSON="$facts/no-runner.json" run test
expect "a configuration from before the runner deploys" rc_is 0
expect "its banner says the runner is off" says "runner         off"
FACTS_JSON="$facts/runner-off.json" run verify
expect_fed "a runner the configuration does not declare is fed as off" 1 says "RUNNER=false"
FACTS_JSON="$facts/runner-token.json" run test
expect "a declared registration token makes the deploy prove the machine's key" called "cat /etc/ssh/ssh_host_ed25519_key.pub"
expect "the banner names the declared registration token" says "registration token declared"
FACTS_JSON="$facts/runner-two-labels.json" run test
expect "two labels are two names in the banner, as words" says "runner         on: jobs whose workflow says runs-on broadwell lint, for https://forgejo.home.lan"
expect "the banner prints no JSON" lacks "[ \""
FACTS_JSON="$facts/runner-two-labels.json" run verify
expect_fed "two labels reach verify as two words" 1 says "RUNNER_LABELS='broadwell:host lint:host'"
FACTS_JSON="$facts/runner-shared.json" run test
expect "the banner of a runner that shares evo-x2's labels says so" says "runner         on: takes the jobs of evo-x2's labels first while it is idle (a job says runs-on: evo-x2 to stay off this machine), and runs-on broadwell native ubuntu-latest, for https://forgejo.home.lan"
FACTS_JSON="$facts/runner-shared.json" run verify
expect_fed "a runner that shares evo-x2's labels reaches verify as that fact" 1 says "RUNNER_SHARED=true"
expect_fed "the three labels reach verify as three words" 1 says "RUNNER_LABELS='broadwell:host native:host ubuntu-latest:host'"

VERIFY_EXIT=1 run verify
expect "verify exits with the script's code on a failing machine" rc_is 1
expect "verify names the exit code" says "verify ended with exit code 1"

UNREACHABLE=1 run verify
expect "verify on an unreachable machine exits 1" rc_is 1
expect "verify on an unreachable machine is named" says "cannot SSH to root@192.0.2.10"
expect "verify on an unreachable machine says nothing was verified" says "nothing was verified"
expect "verify on an unreachable machine does not speak of a deploy" lacks "nothing was deployed"

# The address is known under another key, an installer stick's: the cause
# is named, with what to do about it, and nothing is blamed on root's key.
HOSTKEY_MISMATCH=1 run verify
expect "a changed host key exits 1" rc_is 1
expect "a changed host key names the cause" says "its host key is not the one known_hosts holds"
expect "a changed host key says how to read the machine's key" says "cat /etc/ssh/ssh_host_ed25519_key.pub"
expect "a changed host key names the lines to drop" says "ssh-keygen -R 192.0.2.10"
expect "a changed host key says nothing was verified" says "nothing was verified"
expect "a changed host key does not blame root's key" lacks "root's key authorized"

# Reached for the check, gone before the script could run: ssh's own code,
# never mistaken for a verdict.
DROP_LATER=1 run verify
expect "a machine lost before the script ran is no verdict: ssh's own code" rc_is 255
expect "a machine lost before the script ran is named as one" says "verify ended with exit code 255 (255 means broadwell could not be reached)"

FACTS_JSON="$facts/quoted.json" run verify
expect_fed "a value with a single quote arrives whole" 1 starts 3 "ARMED=true\nHEALTH='https://ai-meter-api.home.lan/health'\nKEY_PATH='/run/secrets/it'\\''s'"

# What the laptop answered on its first real verify (2026-12-15): three
# defects no stand-in above can show, since the script is kept, never run.
echo "--- the verify script's own legs"
run verify
expect_fed "the ledger goes to curl's own stdout" 1 says "-o - -w"
expect_fed "no request names stdout by a path" 1 lacks "/dev/stdout"
expect_fed "the headless crush run starts in a directory of lars' own" 1 says "as_lars_in \"\$crush_scratch\" timeout"
expect_fed "a full provider is named as not this machine's fault" 1 says "the key is fine"

# crush 1.0.0 exits on a working directory it cannot stat, and root's is one:
# lars' commands leave the caller's directory first. runuser is a fake here
# that only drops its own arguments, so the test's user stands in for lars.
cat >"$fake/runuser" <<'EOF'
#!/usr/bin/env bash
while [ "$1" != -- ]; do shift; done
shift
exec "$@"
EOF
sed -i "1s|^#!/usr/bin/env bash\$|#!$(command -v bash)|" "$fake/runuser"
chmod +x "$fake/runuser"
eval "lars_uid=1000
$(sed -n '/^as_lars_in() {$/,/^as_lars() /p' "$verifyScript")"
mkdir "$tmp/locked"
unreadable=0
stat_ok=1
if cd "$tmp/locked"; then
  chmod 000 .
  stat . >/dev/null 2>&1 || unreadable=1
  stat_ok=0
  as_lars stat . >/dev/null 2>&1 && stat_ok=1
  chmod 700 "$tmp/locked"
  cd "$tmp" || exit 1
fi
if [ "$unreadable" = 1 ]; then
  if [ "$stat_ok" = 1 ]; then ok "lars' commands run from a directory lars can read"; else bad "lars' commands inherit a directory lars cannot read"; fi
else
  bad "the stand-in for a directory lars cannot read is readable here (this test must not run as root)"
fi
mkdir "$tmp/writable"
if [ "$(as_lars_in "$tmp/writable" pwd)" = "$tmp/writable" ]; then
  ok "a directory of lars' own can be named for lars' commands"
else
  bad "a named directory does not reach lars' commands"
fi

# A passwd line has seven fields, and the fifth may be empty or any name.
fish_pattern="$(sed -n "s/^  has \"lars exists with fish\" '\([^']*\)'.*/\1/p" "$verifyScript")"
passwd_line_matches() { grep -qE -- "$fish_pattern" <<<"$1"; }
if [ -n "$fish_pattern" ]; then ok "the shell check's pattern is read from the script"; else bad "the shell check's pattern was not found in the script"; fi
if passwd_line_matches 'lars:x:1000:100::/home/lars:/run/current-system/sw/bin/fish' && passwd_line_matches 'lars:x:1000:100:Lars Artmann:/home/lars:/nix/store/0000-fish/bin/fish'; then
  ok "the shell check accepts a passwd line of lars with fish"
else
  bad "the shell check refuses a passwd line of lars with fish: $fish_pattern"
fi
if passwd_line_matches 'lars:x:1000:100::/home/lars:/run/current-system/sw/bin/bash' || passwd_line_matches 'lars:x:1000:100::/home/lars:/run/current-system/sw/bin/fishd'; then
  bad "the shell check accepts a line whose shell is not fish"
else
  ok "the shell check refuses a shell that is not fish"
fi

# The console map is read two ways by the script: the file, and what a console
# holds. Each pattern is read from the script and run on texts of both shapes
# (platforms/nixos/broadwell/keyboard.nix).
keymap_pattern="$(sed -n "s/^  has \"the second console holds the German map (keycode 21 gives z)\" '\([^']*\)'.*/\1/p" "$verifyScript")"
layout_pattern="$(sed -n "s/^  has \"labwc's session runs on the German layout\" '\([^']*\)'.*/\1/p" "$verifyScript")"
matches() { grep -qE -- "$1" <<<"$2"; }
if [ -n "$keymap_pattern" ] && [ -n "$layout_pattern" ]; then ok "the keyboard checks' patterns are read from the script"; else bad "the keyboard checks' patterns were not found in the script"; fi
if matches "$keymap_pattern" $'keymap keycode 1-255\nkeycode  21 = z Z z Z leftarrow Leftarrow leftarrow Leftarrow\nkeycode 210 = z' && ! matches "$keymap_pattern" $'keycode  21 = y Y y Y\nkeycode 210 = z Z'; then
  ok "the console check tells the German map from the US one"
else
  bad "the console check does not tell the German map from the US one: $keymap_pattern"
fi
if matches "$layout_pattern" $'XDG_SESSION_TYPE=wayland\nXKB_DEFAULT_MODEL=pc105\nXKB_DEFAULT_LAYOUT=de' && ! matches "$layout_pattern" $'XKB_DEFAULT_MODEL=pc105\nXKB_DEFAULT_LAYOUT=us'; then
  ok "the session check tells the German layout from the US one"
else
  bad "the session check does not tell the German layout from the US one: $layout_pattern"
fi
if grep -qF 'equals "the console keymap is the German one" de-latin1 "$(sed -n '"'"'s/^KEYMAP=//p'"'"' /etc/vconsole.conf)"' "$verifyScript"; then
  ok "the console keymap is compared with /etc/vconsole.conf"
else
  bad "the console keymap is not read from /etc/vconsole.conf"
fi

# The loop that reads every process's environment, as the script runs it: on a
# live machine it finds a variable of a live process (the shell below exports
# one, and the loop's own children inherit it) and prints no error, although
# most environments are unreadable here and kernel threads have none.
session_loop="$(sed -n 's/^  session_environments="\$(\(.*\))"$/\1/p' "$verifyScript")"
if [ -n "$session_loop" ]; then
  # A process exec'd with the variable, alive while the loop runs: bash's own
  # environ stays the one it was started with, exported or not.
  XKB_DEFAULT_LAYOUT=de sleep 120 &
  with_layout=$!
  session_environments="$(eval "$session_loop" 2>"$tmp/environ-errors")"
  kill "$with_layout" 2>/dev/null
  wait "$with_layout" 2>/dev/null
  if [ ! -s "$tmp/environ-errors" ] && grep -qEx -- 'XKB_DEFAULT_LAYOUT=de' <<<"$session_environments"; then
    ok "the session check reads a live process's environment and prints no error"
  else
    bad "the session check finds no live process with the layout, or prints errors: [$(head -c 200 "$tmp/environ-errors")]"
  fi
else
  bad "the session check's loop was not found in the script"
fi

echo "--- the runner section of the verify script, on a stand-in machine"
# The section and the functions it passes verdicts with are read from the
# script and run here as the script runs them, against a state directory, a
# connection file and a journal of the shapes the laptop writes. systemctl,
# journalctl, nix and stat are fakes (stat for the cache tree alone). What the
# stand-in cannot show (a directory owned by root, a token sops-nix rendered
# for root) is shown by tests/test-broadwell-runner.nix, on a real machine.
# A function of the script, by name: a one-liner is its own end.
runner_function() {
  awk -v fn="$1" '
    index($0, fn "() {") == 1 { found = 1; print; if (/}[ \t]*$/) exit; next }
    found { print }
    found && /^}/ { exit }
  ' "$verifyScript"
}
runner_verdicts=""
for fn in ok bad info check equals has lacks runner_identity_present runner_token_rendered; do
  body="$(runner_function "$fn")"
  if [ -n "$body" ]; then runner_verdicts+="$body
"; else bad "the verify script's $fn was not found"; fi
done
runner_section="$(sed -n '/^if want runner; then$/,/^fi$/p' "$verifyScript")"
runner_inputs="$(sed -n '/^for entry in runner_declared:RUNNER runner_token:RUNNER_TOKEN runner_shared:RUNNER_SHARED; do$/,/^fi$/p' "$verifyScript")"
if [ "$(grep -c '^fi$' <<<"$runner_inputs")" = 1 ] && grep -q '^if want runner; then$' <<<"$runner_inputs"; then
  ok "the section's input checks were found in the script"
else
  bad "the section's input checks were not found in the script"
fi
runner_fakes="$(mktemp -d)"
cat >"$runner_fakes/systemctl" <<'EOF'
#!/usr/bin/env bash
case "$1" in
cat)
  [ "${LEG_ABSENT:-0}" = 1 ] && exit 1
  echo "# /etc/systemd/system/$2"
  ;;
is-active)
  if [ -n "${LEG_QUIET:-}" ] && [ "${2%.service}" = "${LEG_QUIET%.service}" ]; then echo inactive; exit 3; fi
  # A runner the timer starts while verify asks: inactive twice, then active.
  if [ -n "${LEG_LATE_START:-}" ] && [ "${2%.service}" = forgejo-runner-broadwell ]; then
    echo "$(( $(cat "$LEG_ASKS_FILE") + 1 ))" >"$LEG_ASKS_FILE"
    if [ "$(cat "$LEG_ASKS_FILE")" -le 2 ]; then echo inactive; exit 3; fi
  fi
  echo active
  ;;
# 0 exactly when the unit is failed, as the real `is-failed` answers.
is-failed)
  [ "${LEG_FAILED:-0}" = 1 ] && exit 0
  exit 1
  ;;
show)
  prop=""
  prev=""
  for arg in "$@"; do
    if [ "$prev" = -p ]; then prop="$arg"; break; fi
    prev="$arg"
  done
  if [ "$prop" = Result ] && [ -n "${LEG_QUIET:-}" ] && [ "${LEG_QUIET%.service}" = forgejo-runner-broadwell-cache-trim ]; then echo failed; exit 0; fi
  case "$prop" in
  DynamicUser) echo yes ;;
  # The unit's environment as a job inherits it: one PATH with the tools.
  Environment) printf '%s\n' "${LEG_UNIT_PATH-HOME=/var/lib/forgejo-runner/broadwell PATH=/nix/store/00000000000000000000000000000000-nix-2.35.6/bin:/nix/store/11111111111111111111111111111111-go-1.27.4/bin:/nix/store/22222222222222222222222222222222-git-2.56.1/bin:/nix/store/33333333333333333333333333333333-nodejs-24.22.3/bin:/nix/store/44444444444444444444444444444444-curl-8.23.0-bin/bin}" ;;
  Result) echo success ;;
  *) echo "[not set]" ;;
  esac
  ;;
*)
  echo "stand-in systemctl: unexpected call: $*" >&2
  exit 1
  ;;
esac
EOF
# Verify's waits do not take a second here.
cat >"$runner_fakes/sleep" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
cat >"$runner_fakes/journalctl" <<'EOF'
#!/usr/bin/env bash
case " $* " in
*" --since -5min "*) cat "${LEG_JOURNAL_RECENT_FILE-$LEG_JOURNAL_FILE}" ;;
*) cat "$LEG_JOURNAL_FILE" ;;
esac
EOF
cat >"$runner_fakes/nix" <<'EOF'
#!/usr/bin/env bash
[ "$*" = "config show" ] || { echo "stand-in nix: unexpected call: $*" >&2; exit 1; }
printf 'max-jobs = %s\ncores = %s\n' "${LEG_NIX_JOBS:-1}" "${LEG_NIX_CORES:-4}"
EOF
# The cache tree is answered as the root leg makes it: the build sandbox
# refuses a stand-in the setgid bit on a directory of another group (chmod:
# "Operation not permitted", 2026-12-16). The registration token, on a leg
# that says so, as sops-nix renders it: root's, 0400 (the sandbox makes every
# file the builder's). Everything else is the real stat's.
cat >"$runner_fakes/stat" <<'EOF'
#!/usr/bin/env bash
if [ "$1" = -c ] && [ "$2" = '%U:%G:%a' ] && [ "$3" = "$LEG_CACHE_DIR" ]; then
  echo "${LEG_CACHE_STAT-root:forgejo-runner-cache:2770}"
  exit 0
fi
if [ -n "${LEG_TOKEN_AS_SOPS:-}" ] && [ "$1" = -c ] && [ "$2" = '%U %a' ] && [ "$3" = "$LEG_TOKEN_PATH" ]; then
  echo "root 400"
  exit 0
fi
exec "@REAL_STAT@" "$@"
EOF
for program in systemctl journalctl nix sleep; do
  sed -i "1s|^#!/usr/bin/env bash\$|#!$(command -v bash)|" "$runner_fakes/$program"
done
sed -i -e "1s|^#!/usr/bin/env bash\$|#!$(command -v bash)|" -e "s|@REAL_STAT@|$(command -v stat)|" "$runner_fakes/stat"
chmod +x "$runner_fakes"/*
# The journal of a boot, in the shapes of 2026-12-16: the registration
# leg's line, the runner's own lines, a job's output (with something a job
# may echo) and a task line.
runner_journal_good=$'registration: the identity is present, nothing to do\n[ci/quality]   | MY_JOB_SECRET_12345\nlevel=info msg="task 1382 repo is lars/dnsblockd https://github.com http://localhost:3000" func="[run]" file="[runner.go:269]"\nlevel=info msg="declared successfully" func="[poller]" file="[poller.go:88]"\n[ci/quality]   | ::debug::0\nlevel=info msg="task 1383 repo is lars/nextd https://github.com http://localhost:3000" func="[run]" file="[runner.go:269]"'
runner_connection_good=$'log:\n  level: debug\nrunner:\n  capacity: 1\n  labels:\n    - broadwell:host\nserver:\n  connections:\n    default:\n      url: https://forgejo.home.lan\n      uuid: 11111111-2222-3333-4444-555555555555\n      token: the-runner-secret'
# runner_leg: the section once on a healthy stand-in, unless a LEG_ name says
# otherwise. Prints what the script prints. Sets LEG_OUT and LEG_FAILED.
# LEG_JOBS and LEG_CORES are what the configuration declares (the section's
# inputs); LEG_NIX_JOBS and LEG_NIX_CORES what the machine's nix says, the
# declared numbers unless a leg says otherwise: the two must be able to differ,
# or a leg could not show the section comparing them.
runner_leg() {
  local machine owner
  machine="$(mktemp -d)"
  mkdir -p "$machine/bin" "$machine/journal" "$machine/secrets" "$machine/cache" "$machine/state"
  cp "$runner_fakes"/* "$machine/bin/"
  printf '%s\n' "${LEG_JOURNAL-$runner_journal_good}" >"$machine/journal/since-boot"
  case "${LEG_PAIR:-good}" in
  good | runner | open)
    printf 11111111-2222-3333-4444-555555555555 >"$machine/state/.uuid"
    printf the-runner-secret >"$machine/state/.token"
    chmod 400 "$machine/state/.uuid" "$machine/state/.token"
    ;;
  esac
  [ "${LEG_PAIR:-good}" != runner ] || echo '{}' >"$machine/state/.runner"
  [ "${LEG_PAIR:-good}" != open ] || chmod 644 "$machine/state/.token"
  if [ -z "${LEG_CONNECTION_MISSING:-}" ]; then
    printf '%s\n' "${LEG_CONNECTION-$runner_connection_good}" >"$machine/state/connection-config.yaml"
    chmod "${LEG_CONNECTION_MODE:-400}" "$machine/state/connection-config.yaml"
  fi
  if [ -n "${LEG_TOKEN_FILE:-}" ]; then
    printf 'registration_token: the-registration-token\n' >"$machine/secrets/registration"
    chmod "${LEG_TOKEN_MODE:-400}" "$machine/secrets/registration"
  fi
  LEG_OUT="$(
    export PATH="$machine/bin:$PATH"
    export LEG_ABSENT="${LEG_ABSENT:-0}" LEG_QUIET="${LEG_QUIET:-}" LEG_JOURNAL_FILE="$machine/journal/since-boot" LEG_JOURNAL_RECENT_FILE="${LEG_JOURNAL_RECENT_FILE-$machine/journal/since-boot}" LEG_JOBS="${LEG_JOBS:-1}" LEG_CORES="${LEG_CORES:-4}"
    export LEG_CACHE_DIR="$machine/cache" LEG_CACHE_STAT="${LEG_CACHE_STAT-root:forgejo-runner-cache:2770}"
    : >"$machine/asks"
    export LEG_ASKS_FILE="$machine/asks" LEG_TOKEN_PATH="$machine/secrets/registration" LEG_TOKEN_AS_SOPS="${LEG_TOKEN_AS_SOPS:-}"
    export LEG_NIX_JOBS="${LEG_NIX_JOBS-${LEG_JOBS:-1}}" LEG_NIX_CORES="${LEG_NIX_CORES-${LEG_CORES:-4}}"
    eval "$runner_verdicts"
    want() { [ "$1" = runner ]; }
    fail=0
    runner_declared="${LEG_DECLARED:-true}"
    runner_token="${LEG_TOKEN-false}"
    runner_url=https://forgejo.home.lan
    runner_unit=forgejo-runner-broadwell.service
    runner_state="$machine/state"
    runner_labels="${LEG_LABELS:-broadwell:host}"
    runner_shared="${LEG_SHARED:-false}"
    runner_jobs="${LEG_JOBS:-1}"
    runner_cores="${LEG_CORES:-4}"
    runner_token_path="$machine/secrets/registration"
    runner_cache="$machine/cache"
    on_expected_system="${LEG_ON_EXPECTED:-}"
    eval "$runner_section"
    echo "LEG_FAILED=$fail"
  )"
  LEG_FAILED="$(sed -n 's/^LEG_FAILED=//p' <<<"$LEG_OUT")"
  LEG_OUT="$(grep -v '^LEG_FAILED=' <<<"$LEG_OUT")"
}
# leg_says <name> <text>: the last leg printed a line that starts with FAIL and carries the text.
leg_refuses() {
  if grep -q "^FAIL.*$2" <<<"$LEG_OUT"; then ok "$1"; else
    bad "$1: no FAIL line carries '$2':"
    show "$LEG_OUT"
  fi
}
leg_passes() {
  local oks
  if [ "$LEG_FAILED" = 0 ]; then
    oks="$(grep -c '^ok' <<<"$LEG_OUT")"
    ok "$1 ($oks checks)"
  else
    bad "$1: the section failed:"
    show "$LEG_OUT"
  fi
}

runner_leg
leg_passes "a healthy runner passes the section"
if grep -q '^info  jobs taken since boot: 2, the last: task 1383 of lars/nextd$' <<<"$LEG_OUT"; then ok "the jobs since boot are counted, the last one named"; else
  bad "the jobs since boot are not reported: $(grep '^info  jobs' <<<"$LEG_OUT")"
fi
if has_text "$LEG_OUT" "MY_JOB_SECRET_12345"; then bad "a job's own output is shown: a job may echo its secrets"; else ok "a job's own output is never shown"; fi
if has_text "$LEG_OUT" "the-runner-secret"; then bad "the runner's token is shown"; else ok "the runner's token is never shown"; fi

LEG_QUIET=forgejo-runner-broadwell.service runner_leg
leg_refuses "an inactive runner" "the runner unit is active"
LEG_QUIET=forgejo-runner-broadwell-ensure.timer runner_leg
leg_refuses "an idle ensure timer" "the ensure timer is active"
LEG_QUIET=forgejo-runner-broadwell-cache-trim.service runner_leg
leg_refuses "a failed cache trim" "the last cache trim ended in success"
LEG_PAIR=runner runner_leg
leg_refuses "a .runner beside the pair" "the runner's identity is written"
LEG_PAIR=open runner_leg
leg_refuses "a token others can read" "the runner's identity is written"
# Enabled is not registered: neither an identity nor a token, the unit
# inactive and not failed. The section says so and asks nothing else.
LEG_PAIR=absent LEG_QUIET=forgejo-runner-broadwell.service runner_leg
leg_passes "a machine that is enabled and not registered passes the section"
LEG_PAIR=absent LEG_QUIET=forgejo-runner-broadwell.service LEG_FAILED=1 runner_leg
leg_refuses "a machine that is not registered and has a failed unit" "not registered yet: the runner unit is not failed"
LEG_PAIR=absent runner_leg
leg_refuses "no identity, no token, and a unit that says it runs" "not registered yet: no token declared, no identity, and the runner unit is inactive"
LEG_PAIR=absent LEG_TOKEN=true runner_leg
leg_refuses "a declared token and no identity yet" "the runner's identity is written"
LEG_LATE_START=1 LEG_TOKEN=true LEG_TOKEN_FILE=1 LEG_TOKEN_AS_SOPS=1 runner_leg
leg_passes "a declared token and a runner the timer starts while verify asks: the section waits for the start"
LEG_LATE_START=1 runner_leg
leg_passes "a registered runner, no token declared, that the timer starts while verify asks (as right after a reboot): the section waits for the start"
LEG_LATE_START=1 LEG_TOKEN=true LEG_CONNECTION_MISSING=1 runner_leg
leg_refuses "a runner the timer started, without a connection" "the rendered connection exists"
LEG_CONNECTION="$(printf '%s' "$runner_connection_good" | sed 's/^      uuid: .*/      uuid: "@UUID@"/')" runner_leg
leg_refuses "a placeholder left in the connection" "the rendered connection holds no placeholder"
LEG_CONNECTION="$(printf '%s' "$runner_connection_good" | sed 's#url: https://forgejo.home.lan#url: https://forgejo.example.org#')" runner_leg
leg_refuses "a connection to another Forgejo" "names the Forgejo the configuration names"
LEG_CONNECTION="$(printf '%s' "$runner_connection_good" | sed 's/^    - broadwell:host$/    - native:host/')" runner_leg
leg_refuses "a connection without the declared label" "carries the label broadwell:host"
LEG_CONNECTION_MISSING=1 runner_leg
leg_refuses "no rendered connection" "the rendered connection exists"
LEG_CONNECTION_MODE=644 runner_leg
leg_refuses "a connection others can read" "for its owner alone"
LEG_UNIT_PATH="PATH=/nix/store/55555555555555555555555555555555-coreutils-9.12/bin" runner_leg
leg_refuses "a unit whose PATH names no tool (path inside serviceConfig, which systemd ignores)" "a job finds no nix on the unit's PATH"
LEG_UNIT_PATH="PATH=/nix/store/00000000000000000000000000000000-nix-2.35.6/bin" runner_leg
leg_refuses "a unit whose PATH names nix and nothing else" "a job finds no go on the unit's PATH"
LEG_LABELS="broadwell:host native:host" runner_leg
leg_refuses "the native label in the facts" "none of evo-x2's"
LEG_LABELS="broadwell:host evo-x2:host" runner_leg
leg_refuses "the evo-x2 label in the facts" "do not carry evo-x2"
LEG_LABELS="broadwell:host native:host ubuntu-latest:host" LEG_SHARED=true \
  LEG_CONNECTION="$(printf '%s' "$runner_connection_good" | sed 's/^    - broadwell:host$/    - broadwell:host\n    - native:host\n    - ubuntu-latest:host/')" runner_leg
leg_passes "a runner that shares evo-x2's two labels, as the configuration says"
if grep -q "^ok    the runner shares evo-x2's label ubuntu-latest" <<<"$LEG_OUT"; then ok "the shared labels are read as shared"; else
  bad "the shared labels are not read as shared:"
  show "$LEG_OUT"
fi
LEG_SHARED=true runner_leg
leg_refuses "a configuration that shares evo-x2's labels and a connection without them" "shares evo-x2's label native"
LEG_JOBS=4 LEG_NIX_JOBS=1 runner_leg
leg_refuses "a configuration that declares four builds at a time" "one derivation at a time"
LEG_NIX_JOBS=4 runner_leg
leg_refuses "a machine that builds four at a time" "one derivation at a time"
LEG_CORES=8 LEG_NIX_CORES=4 runner_leg
leg_refuses "a configuration that declares eight threads" "a build gets the machine's threads"
LEG_NIX_CORES=8 runner_leg
leg_refuses "a machine that gives a build eight threads" "a build gets the machine's threads"
LEG_CACHE_STAT=root:forgejo-runner-cache:755 runner_leg
leg_refuses "a cache tree that is not setgid" "the cache tree is"
LEG_CACHE_STAT=nixbld1:nixbld:2770 runner_leg
leg_refuses "a cache tree of another owner" "the cache tree is"
LEG_JOURNAL="$(grep -v 'declared successfully' <<<"$runner_journal_good")" runner_leg
leg_refuses "no declaration since boot" "declared itself at the Forgejo"
LEG_JOURNAL="$runner_journal_good
level=error msg=\"connect: connection refused\" func=\"[poller]\"" runner_leg
leg_refuses "an error the runner repeats" "in the last five minutes"
LEG_JOURNAL_RECENT_FILE=/dev/null LEG_JOURNAL="$runner_journal_good
level=error msg=\"connect: connection refused\" func=\"[poller]\"" runner_leg
leg_passes "an error the runner does not repeat: no failure"
if grep -q '^info  the runner logged 1 error line(s) since its last declaration' <<<"$LEG_OUT"; then ok "an error the runner does not repeat is named with its count"; else
  bad "the error the runner does not repeat is not named: $(grep '^info' <<<"$LEG_OUT" | tr '\n' '|')"
fi
LEG_JOURNAL="level=error msg=\"connect: connection refused\" func=\"[poller]\"
$runner_journal_good" runner_leg
leg_passes "an error from before the last declaration is no failure"
if grep -q 'the last of them.*registration: the identity is present' <<<"$LEG_OUT" && grep -q 'the last of them.*connection refused' <<<"$LEG_OUT"; then ok "the runner's own words are reported"; else
  bad "the runner's own complaints are not reported: $(grep '^info' <<<"$LEG_OUT" | tr '\n' '|')"
fi
LEG_TOKEN=true runner_leg
leg_refuses "a declared registration token that is not rendered" "not rendered for root alone"
LEG_TOKEN=true LEG_TOKEN_FILE=1 LEG_TOKEN_MODE=644 runner_leg
leg_refuses "a registration token others can read" "not rendered for root alone"
LEG_TOKEN=true LEG_TOKEN_FILE=1 runner_leg
leg_refuses "a registration token of another owner than root" "not rendered for root alone"
LEG_ABSENT=1 runner_leg
leg_passes "a generation from before the runner is no failure"
if grep -q '^info  no unit forgejo-runner-broadwell.service on the running system: a generation from before the runner' <<<"$LEG_OUT"; then ok "a generation from before the runner is named as one"; else
  bad "a generation from before the runner is not named: $(grep '^info' <<<"$LEG_OUT" | tr '\n' '|')"
fi
LEG_ABSENT=1 LEG_DECLARED=false runner_leg
leg_passes "no runner declared, no unit, no failure"
LEG_ABSENT=1 LEG_ON_EXPECTED=1 runner_leg
leg_refuses "a declared runner that the switched system lacks" "the configuration declares the runner, but the running system has no unit"

# The section's own input checks, apart from the rest.
runner_input_leg() {
  (
    eval "$runner_verdicts"
    want() { [ "$1" = runner ]; }
    fail=0
    runner_declared="${LEG_DECLARED:-true}"
    runner_token="${LEG_TOKEN-false}"
    runner_shared="${LEG_SHARED-false}"
    runner_url="${LEG_URL-https://forgejo.home.lan}"
    runner_unit=forgejo-runner-broadwell.service
    runner_state=/var/lib/forgejo-runner/broadwell
    runner_labels=broadwell:host
    runner_jobs=1
    runner_cores=4
    runner_token_path=/run/secrets/forgejo-runner-registration
    runner_cache=/var/lib/forgejo-runner-cache
    eval "$runner_inputs"
    echo "LEG_FAILED=$fail"
  )
}
LEG_OUT="$(runner_input_leg)"
LEG_FAILED="$(sed -n 's/^LEG_FAILED=//p' <<<"$LEG_OUT")"
leg_passes "the inputs as the deploy app feeds them pass"
LEG_OUT="$(LEG_URL= runner_input_leg)"
LEG_FAILED="$(sed -n 's/^LEG_FAILED=//p' <<<"$LEG_OUT")"
leg_refuses "a missing RUNNER_URL" "RUNNER_URL is not set"
LEG_OUT="$(LEG_SHARED=maybe runner_input_leg)"
LEG_FAILED="$(sed -n 's/^LEG_FAILED=//p' <<<"$LEG_OUT")"
leg_refuses "a RUNNER_SHARED that is neither true nor false" "RUNNER_SHARED is 'maybe', not true or false"
LEG_OUT="$(LEG_DECLARED=yes runner_input_leg)"
LEG_FAILED="$(sed -n 's/^LEG_FAILED=//p' <<<"$LEG_OUT")"
leg_refuses "a RUNNER that is neither true nor false" "RUNNER is 'yes', not true or false"
LEG_OUT="$(LEG_TOKEN= runner_input_leg)"
LEG_FAILED="$(sed -n 's/^LEG_FAILED=//p' <<<"$LEG_OUT")"
leg_refuses "an empty RUNNER_TOKEN" "RUNNER_TOKEN is '', not true or false"

echo "--- the btop window's block of the verify script, on a stand-in machine"
# The block is read from the script and run as the script runs it, against the
# process table the laptop showed on 2026-12-17: ghostty (lars) -> sudo ->
# sudo -> btop (root), and beside it the btop of an ssh session of the owner's.
# systemctl, pgrep and readlink are fakes; what a process runs, whose child it
# is and its command line are answered from one table, a line per process:
# "pid user parent program command line". What no stand-in can show (a window
# that is not fullscreen) is a screenshot by hand.
btop_processes_good=$'23983 lars 1014 ghostty-1.4.0/bin/.ghostty-wrapped ghostty --fullscreen=true -e sudo btop --update 500\n24083 root 23983 sudo-1.9.17p2/bin/sudo sudo btop --update 500\n24087 root 24083 sudo-1.9.17p2/bin/sudo sudo btop --update 500\n24088 root 24087 btop-1.4.8/bin/btop btop --update 500\n5864 root 5842 sudo-1.9.17p2/bin/sudo sudo btop\n5865 root 5864 btop-1.4.8/bin/btop btop'
btop_processes_one_sudo=$'23983 lars 1014 ghostty-1.4.0/bin/.ghostty-wrapped ghostty\n24083 root 23983 sudo-1.9.17p2/bin/sudo sudo btop --update 500\n24088 root 24083 btop-1.4.8/bin/btop btop --update 500'
btop_processes_foot=$'23983 lars 1014 foot-1.28.0/bin/foot foot\n5864 root 5842 sudo-1.9.17p2/bin/sudo sudo btop\n5865 root 5864 btop-1.4.8/bin/btop btop'
btop_processes_no_btop=$'23983 lars 1014 ghostty-1.4.0/bin/.ghostty-wrapped ghostty\n5864 root 5842 sudo-1.9.17p2/bin/sudo sudo btop\n5865 root 5864 btop-1.4.8/bin/btop btop'
btop_processes_lars=$'23983 lars 1014 ghostty-1.4.0/bin/.ghostty-wrapped ghostty\n24088 lars 23983 btop-1.4.8/bin/btop btop --update 500'
btop_processes_slow=$'23983 lars 1014 ghostty-1.4.0/bin/.ghostty-wrapped ghostty\n24083 root 23983 sudo-1.9.17p2/bin/sudo sudo btop --update 2000\n24088 root 24083 btop-1.4.8/bin/btop btop --update 2000'
btop_verdicts="$runner_verdicts
$(runner_function parent_of)
$(runner_function exe_is)
$(runner_function resident_kib_of)"
btop_block="$(sed -n '/^  # The desktop.s one window at start/,/^  check "the Helium user service exists"/p' "$verifyScript" | sed '$d')"
if [ -n "$btop_block" ] && grep -q '^  fi$' <<<"$btop_block" && ! grep -q 'the Helium' <<<"$btop_block"; then
  ok "the btop window's block was found in the script, whole"
else
  bad "the btop window's block was not found in the script"
fi
# btop_leg: the block once, as the script runs it. Sets LEG_OUT and LEG_FAILED.
#   LEG_PROCESSES  the process table (the healthy window, with the owner's own)
#   LEG_UNIT=absent  the running system has no such user unit
#   LEG_STATE        what is-active answers (active)
#   LEG_FACTS=none   a configuration that names no window
#   LEG_RATE         the configuration's update rate (500)
btop_leg() {
  LEG_OUT="$(
    table="${LEG_PROCESSES-$btop_processes_good}" btop_leg_once
  )"
  LEG_FAILED="$(sed -n 's/^LEG_FAILED=//p' <<<"$LEG_OUT")"
  LEG_OUT="$(grep -v '^LEG_FAILED=' <<<"$LEG_OUT")"
}
btop_leg_once() {
  local table="${table-}"
  eval "$btop_verdicts"
  as_lars() { "$@"; }
  systemctl() {
    case "$1 $2" in
    "--user cat")
      [ "${LEG_UNIT:-present}" != absent ] || return 1
      echo "# /home/lars/.config/systemd/user/$3"
      ;;
    "--user is-active") echo "${LEG_STATE:-active}" ;;
    "--user show") echo "23983" ;;
    *)
      echo "stand-in systemctl: unexpected call: $*" >&2
      return 1
      ;;
    esac
  }
  journalctl() { echo "info(gtk_ghostty_surface): surface content scale: x=1 y=1"; }
  pgrep() { command awk '$2 == "root" && $4 ~ /^btop/ { print $1 }' <<<"$table"; }
  readlink() {
    local program pid
    pid="${1#/proc/}"
    pid="${pid%/exe}"
    program="$(command awk -v pid="$pid" '$1 == pid { print $4; exit }' <<<"$table")"
    [ -n "$program" ] || return 1
    echo "/nix/store/00000000000000000000000000000000-$program"
  }
  # The script's own helpers read /proc through awk: the two shapes it asks.
  awk() {
    case "$1" in
    '{print $4}')
      command awk -v pid="$(printf '%s' "$2" | command sed -E 's#^/proc/([0-9]+)/stat$#\1#')" '$1 == pid { print $3; exit }' <<<"$table"
      ;;
    '/^VmRSS/ {print $2}') echo 7244 ;;
    *)
      echo "stand-in awk: unexpected call: $*" >&2
      return 1
      ;;
    esac
  }
  cmdline_of() { command awk -v pid="$1" '$1 == pid { $1 = $2 = $3 = $4 = ""; sub(/^ +/, ""); print; exit }' <<<"$table"; }
  fail=0
  if [ "${LEG_FACTS:-named}" = none ]; then btop_unit=""; else btop_unit=btop-window.service; fi
  btop_update_ms="${LEG_RATE:-500}"
  eval "$btop_block"
  echo "LEG_FAILED=$fail"
}
btop_leg
leg_passes "a healthy window passes the block"
if grep -q "^info  the window's resident memory: ghostty 7244 KiB, btop 7244 KiB" <<<"$LEG_OUT"; then ok "the window's memory is reported"; else
  bad "the window's memory is not reported: $(grep '^info' <<<"$LEG_OUT" | tr '\n' '|')"
fi
LEG_PROCESSES=$btop_processes_one_sudo btop_leg
leg_passes "a window whose btop sits under one sudo (not two) passes the block"
LEG_PROCESSES=$btop_processes_slow LEG_RATE=2000 btop_leg
leg_passes "the rate asked is the configuration's (2000 here), not a number of the script"
LEG_PROCESSES=$btop_processes_foot btop_leg
leg_refuses "a window whose main process is not a ghostty" "the unit's main process is a ghostty"
LEG_PROCESSES=$btop_processes_no_btop btop_leg
leg_refuses "a ghostty without a btop under sudo (the owner's own btop is not the window's)" "btop runs as root under sudo under the window's ghostty"
LEG_PROCESSES=$btop_processes_lars btop_leg
leg_refuses "a btop of lars' own under the window" "btop runs as root under sudo under the window's ghostty"
LEG_PROCESSES=$btop_processes_slow btop_leg
leg_refuses "a window at 2000 ms where the configuration says 500" "update rate (--update 500 ms)"
LEG_STATE=inactive btop_leg
leg_refuses "a closed window, before the restart brings it back" "the btop window's unit is active"
if grep -q '^info  the btop window.s unit: ' <<<"$LEG_OUT"; then ok "a closed window's unit state is reported"; else bad "a closed window's unit state is not reported"; fi
LEG_UNIT=absent btop_leg
leg_passes "a generation from before the btop window is no failure"
LEG_FACTS=none btop_leg
leg_passes "a configuration that names no window asks nothing"
if [ "$(grep -vc '^info' <<<"$LEG_OUT")" = 0 ]; then ok "such a configuration is named, and nothing else is asked"; else bad "a configuration without the window is asked about it: $(grep -v '^info' <<<"$LEG_OUT" | tr '\n' '|')"; fi

echo "--- the NetBird client's section of the verify script, on a stand-in machine"
# The section is read from the script and run as the script runs it. What the
# daemon says is one JSON document (`netbird-broadwell status --json`, the
# shape of 0.85.1); systemctl, ip, cat, stat, sleep, ping and the client's own
# command are fakes. A stand-in answers at once where the section waits.
netbird_block="$(sed -n '/^netbird_says() {/,/^# The metered calls themselves/p' "$verifyScript" | sed '$d')"
if [ -n "$netbird_block" ] && grep -q '^fi$' <<<"$netbird_block" && ! grep -q 'metered calls' <<<"$netbird_block"; then
  ok "the NetBird section was found in the script, whole"
else
  bad "the NetBird section was not found in the script"
fi
netbird_json_connected='{"daemonStatus":"Connected","netbirdIp":"100.64.0.5","fqdn":"broadwell","management":{"url":"https://netbird.larsartmann.cloud","connected":true,"error":""},"signal":{"url":"https://relay.larsartmann.cloud:443","connected":true,"error":""},"relays":{"total":1,"available":1,"details":[]},"peers":{"total":2,"connected":1,"details":[{"fqdn":"evo-x2","netbirdIp":"100.64.0.1","status":"Connected","connectionType":"DIRECT"},{"fqdn":"phone","netbirdIp":"100.64.0.9","status":"Disconnected","connectionType":""}]}}'
netbird_json_connecting='{"daemonStatus":"Connecting","management":{"url":"https://netbird.larsartmann.cloud","connected":false,"error":"context deadline exceeded"},"signal":{"url":"https://relay.larsartmann.cloud:443","connected":false,"error":""},"relays":{"total":1,"available":0,"details":[]},"peers":{"total":0,"connected":0}}'
netbird_config_plain='{
  "DisableClientRoutes": true,
  "DisableDNS": true
}'
netbird_leg() {
  LEG_OUT="$(netbird_leg_once)"
  LEG_FAILED="$(sed -n 's/^LEG_FAILED=//p' <<<"$LEG_OUT")"
  LEG_OUT="$(grep -v '^LEG_FAILED=' <<<"$LEG_OUT")"
}
# netbird_leg_once: the section once. What a leg may set:
#   LEG_FACTS=none     a configuration from before the client (no facts fed)
#   LEG_DECLARED=false a configuration that declares no client
#   LEG_ARMED=true     the enrollment key's file is armed (the login is declared)
#   LEG_MESH=true      the configuration lets the client take the mesh's routes and DNS
#   LEG_UNIT=absent    the running system has no daemon unit
#   LEG_NOT_EXPECTED=1 the running system is not the configuration's (after `test`)
#   LEG_STATE          what is-active answers for the daemon (active)
#   LEG_STATUS_JSON    what the client answers to `status --json` (Connected)
#   LEG_LOGIN_STATE, LEG_LOGIN_FAILED, LEG_LOGIN_EXECSTART   the login unit
#   LEG_MANAGEMENT     the URL in the daemon's environment (the configuration's)
#   LEG_CLIENT_CONFIG  /etc/netbird-broadwell/config.d/50-nixos.json
#   LEG_LAN_ROUTES     the routes of the LAN's subnet (the wired jack's alone)
#   LEG_LINK           the mesh interface's operstate (up)
#   LEG_KEY_MODE       owner, group and mode of the rendered key (root root 400)
#   LEG_PING=silent    evo-x2, the peer asked with one ping, answers nothing
#   LEG_PING_IP        the address the stand-in ping expects (100.64.0.1)
#   LEG_WATCH_TIMER=absent          the running system has no watchdog's timer
#   LEG_WATCH_TIMER_STATE           what is-active answers for that timer (active)
#   LEG_WATCH_RESULT                what the watchdog's last run says (success)
#   LEG_WATCH_JOURNAL               what the watchdog's priority-err journal holds (nothing)
#   LEG_WATCH_STATE                 what the watchdog's last run wrote as the daemon's state (nothing: it has not run)
#   LEG_WATCH_RAN                   when that run wrote its time (seconds of the epoch)
netbird_leg_once() {
  want() { return 0; }
  eval "$btop_verdicts"
  systemctl() {
    case "$1 $2" in
    "cat $netbird_unit") [ "${LEG_UNIT:-present}" != absent ] || return 1 ;;
    "cat $netbird_watch_timer") [ "${LEG_WATCH_TIMER:-present}" != absent ] || return 1 ;;
    "is-active $netbird_unit") echo "${LEG_STATE:-active}" ;;
    "is-active $netbird_watch_timer") echo "${LEG_WATCH_TIMER_STATE:-active}" ;;
    "is-active $netbird_login_unit") echo "${LEG_LOGIN_STATE:-inactive}" ;;
    "is-failed --quiet") [ "${LEG_LOGIN_FAILED:-0}" = 1 ] ;;
    "show -p")
      case "$3" in
      Environment) echo "SYSTEMD_UNIT=netbird-broadwell" ;;
      Result) echo "${LEG_WATCH_RESULT:-success}" ;;
      ExecStart)
        # The daemon's start names the client's wrapper (a file); the login
        # unit's is what the "no login declared" check reads.
        if [ "${!#}" = "$netbird_unit" ]; then
          echo "{ path=$netbird_fake_wrapper ; argv[]=netbird-broadwell service run ; ignore_errors=no ; start_time=[n/a] ; stop_time=[n/a] ; pid=0 ; code=(null) ; status=0/0 }"
        else
          echo "${LEG_LOGIN_EXECSTART:-}"
        fi
        ;;
      *)
        echo "stand-in systemctl: unexpected property: $3" >&2
        return 1
        ;;
      esac
      ;;
    *)
      echo "stand-in systemctl: unexpected call: $*" >&2
      return 1
      ;;
    esac
  }
  netbird-broadwell() {
    [ "$*" = "status --json" ] || {
      echo "stand-in netbird-broadwell: unexpected call: $*" >&2
      return 1
    }
    echo "${LEG_STATUS_JSON-$netbird_json_connected}"
  }
  journalctl() {
    case "$*" in
    *netbird-broadwell-watch.service*) printf '%s\n' "${LEG_WATCH_JOURNAL:-}" ;;
    *) echo "NetBird: after 100 s the daemon says neither Connected nor NeedsLogin (no management server answers yet); the next attempt follows" ;;
    esac
  }
  cat() {
    local file
    for file in "$@"; do
      case "$file" in
      /etc/netbird-broadwell/config.d/50-nixos.json) echo "${LEG_CLIENT_CONFIG:-$netbird_config_plain}" ;;
      /sys/class/net/nb-broadwell/operstate) echo "${LEG_LINK:-up}" ;;
      "$netbird_key_path") echo "THE-ENROLLMENT-KEY" ;;
      /var/lib/netbird-broadwell/config.json) printf '%s\n' "${LEG_STORED:-}" ;;
      /var/lib/netbird-broadwell/watch/state) printf '%s\n' "${LEG_WATCH_STATE:-}" ;;
      /var/lib/netbird-broadwell/watch/last-run) printf '%s\n' "${LEG_WATCH_RAN:-}" ;;
      "$netbird_fake_wrapper") command cat "$netbird_fake_wrapper" ;;
      *)
        echo "stand-in cat: unexpected call: $file" >&2
        return 1
        ;;
      esac
    done
  }
  stat() {
    [ "$*" = "-c %U %G %a $netbird_key_path" ] || {
      echo "stand-in stat: unexpected call: $*" >&2
      return 1
    }
    echo "${LEG_KEY_MODE:-root root 400}"
  }
  ip() {
    case "$*" in
    "-4 route show default") echo "default via 192.0.2.1 dev eno1 proto static" ;;
    "-4 route show 192.0.2.0/24")
      printf '%s\n' "${LEG_LAN_ROUTES:-192.0.2.0/24 dev eno1 proto kernel scope link src 192.0.2.10}"
      ;;
    *)
      echo "stand-in ip: unexpected call: $*" >&2
      return 1
      ;;
    esac
  }
  sleep() { :; }
  ping() {
    # The one ping of the data plane: evo-x2's address in the stand-in's list.
    [ "$*" = "-c 3 -W 3 ${LEG_PING_IP:-100.64.0.1}" ] || {
      echo "stand-in ping: unexpected call: $*" >&2
      return 1
    }
    case "${LEG_PING:-answered}" in
    answered)
      printf '%s\n' "PING ${LEG_PING_IP:-100.64.0.1} 56(84) bytes of data." "--- ${LEG_PING_IP:-100.64.0.1} ping statistics ---" \
        "3 packets transmitted, 3 received, 0% packet loss, time 2000ms" \
        "rtt min/avg/max/mdev = 0.412/0.745/1.024/0.269 ms"
      ;;
    silent)
      printf '%s\n' "--- ${LEG_PING_IP:-100.64.0.1} ping statistics ---" \
        "3 packets transmitted, 0 received, +3 errors, 100% packet loss, time 2000ms"
      ;;
    *)
      echo "stand-in ping: unknown LEG_PING: ${LEG_PING:-answered}" >&2
      return 1
      ;;
    esac
  }
  # The client's command, as makeWrapper writes it: the control plane rides a
  # --set-default line here (the daemon unit's own environment carries none).
  netbird_fake_wrapper="$tmp/netbird-wrapper-fake.$$"
  printf '#!/bin/bash\nexport NB_MANAGEMENT_URL=${NB_MANAGEMENT_URL-%s%s%s}\nexport NB_LOG_LEVEL=${NB_LOG_LEVEL-info}\nexec netbird service run "$@"\n' "'" "${LEG_MANAGEMENT:-https://netbird.larsartmann.cloud}" "'" >"$netbird_fake_wrapper"
  fail=0
  on_expected_system=1
  [ -z "${LEG_NOT_EXPECTED:-}" ] || on_expected_system=0
  lan_address1="192.0.2.10/24,192.0.2.1"
  if [ "${LEG_FACTS:-named}" = none ]; then
    netbird_declared="" netbird_armed="" netbird_mesh="" netbird_unit="" netbird_login_unit="" netbird_management="" netbird_interface="" netbird_key_path=""
  else
    netbird_declared="${LEG_DECLARED:-true}" netbird_armed="${LEG_ARMED:-false}" netbird_mesh="${LEG_MESH:-false}"
    netbird_unit=netbird-broadwell.service netbird_login_unit=netbird-broadwell-login.service
    netbird_management=https://netbird.larsartmann.cloud netbird_interface=nb-broadwell netbird_key_path=/run/secrets/netbird_setup_key
  fi
  netbird_watch_timer=netbird-broadwell-watch.timer
  eval "$netbird_block"
  echo "LEG_FAILED=$fail"
}

LEG_STATUS_JSON=$netbird_json_connecting netbird_leg
leg_passes "a machine that is not enrolled yet passes the section (no key armed)"
if grep -q '^info  not enrolled yet: no enrollment key is armed for this host' <<<"$LEG_OUT"; then ok "the owner's missing step is named"; else
  bad "the owner's missing step is not named: $(grep '^info' <<<"$LEG_OUT" | tr '\n' '|')"
fi
LEG_STATUS_JSON=$netbird_json_connected netbird_leg
leg_passes "an enrolled machine whose key is retired passes the section"
if grep -q '^ok    NetBird is connected (Daemon status: Connected)' <<<"$LEG_OUT"; then ok "the connection is stated in the daemon's words"; else bad "the connection is not stated"; fi
if grep -q '^info  peers: evo-x2 Connected (DIRECT); phone Disconnected ()' <<<"$LEG_OUT"; then ok "the peers are named with their state and connection type"; else
  bad "the peers are not reported: $(grep '^info  peers' <<<"$LEG_OUT")"
fi
if grep -q '^info  mesh: address 100.64.0.5, name broadwell; control plane https://netbird.larsartmann.cloud: connected, signal connected; relays 1 of 1 available; peers 1 of 2 connected' <<<"$LEG_OUT"; then ok "the mesh facts are reported"; else
  bad "the mesh facts are not reported: $(grep '^info  mesh' <<<"$LEG_OUT")"
fi
if grep -q '^ok    the mesh carries packets: evo-x2 (100.64.0.1) answered 3 of 3 pings, 0.745 ms average' <<<"$LEG_OUT"; then ok "the data plane is asked with one ping, and its answer is stated"; else
  bad "the ping's answer is not stated: $(grep -E '^(ok|info).*(mesh carries|carried no packet|not probed)' <<<"$LEG_OUT")"
fi
LEG_PING=silent netbird_leg
leg_passes "a peer that answers nothing is no failure of this machine"
if grep -q '^info  the mesh carried no packet to evo-x2 (100.64.0.1): 0 of 3 pings answered' <<<"$LEG_OUT"; then ok "a silent peer is named as such"; else
  bad "a silent peer is not named: $(grep '^info' <<<"$LEG_OUT" | tr '\n' '|')"
fi
LEG_STATUS_JSON='{"daemonStatus":"Connected","netbirdIp":"100.64.0.5","fqdn":"broadwell","management":{"url":"https://netbird.larsartmann.cloud","connected":true,"error":""},"signal":{"url":"https://relay.larsartmann.cloud:443","connected":true,"error":""},"relays":{"total":1,"available":1,"details":[]},"peers":{"total":1,"connected":0,"details":[{"fqdn":"phone.vpn.larsartmann.cloud","netbirdIp":"100.64.0.9","status":"Idle","connectionType":""}]}}' netbird_leg
leg_passes "a mesh whose list has no evo-x2 passes, with no ping made"
if grep -q '^info  the mesh.s data plane is not probed: the control plane lists no peer evo-x2' <<<"$LEG_OUT"; then ok "the missing probe is named"; else
  bad "the missing probe is not named: $(grep '^info' <<<"$LEG_OUT" | tr '\n' '|')"
fi
if grep -q '^info  an Idle peer is one no packet has reached yet; the client connects a peer at its first packet (idle: phone.vpn.larsartmann.cloud)' <<<"$LEG_OUT"; then ok "an Idle peer is explained"; else
  bad "an Idle peer is not explained: $(grep '^info' <<<"$LEG_OUT" | tr '\n' '|')"
fi
LEG_ARMED=true netbird_leg
leg_passes "an enrolled machine with its key still armed passes the section"
if has_text "$LEG_OUT" "THE-ENROLLMENT-KEY"; then bad "the enrollment key is shown"; else ok "the enrollment key is never shown"; fi
LEG_ARMED=true LEG_MESH=true netbird_leg
leg_passes "a machine that takes the mesh's routes and DNS is not asked about them"
LEG_ARMED=true LEG_STATUS_JSON=$netbird_json_connecting netbird_leg
leg_refuses "an armed key and no connection" "NetBird is not connected, although the enrollment key is armed"
LEG_STORED='{"ManagementURL":{"Scheme":"https","Host":"netbird.larsartmann.cloud:443","Path":""}}' LEG_STATUS_JSON=$netbird_json_connecting netbird_leg
leg_refuses "a machine that was enrolled and lost the connection, with no key armed" "NetBird is not connected, although this machine was enrolled"
LEG_STORED='{"ManagementURL":{"Scheme":"https","Host":"api.netbird.io:443"}}' LEG_STATUS_JSON=$netbird_json_connecting netbird_leg
leg_passes "a daemon whose stored configuration still names the cloud was never logged in: no failure"
LEG_STORED='{"ManagementURL":{"Scheme":"https","Host":"netbird.larsartmann.cloud:443"}}' netbird_leg
leg_passes "an enrolled machine, connected, passes with its stored configuration read"
LEG_ARMED=true LEG_STATUS_JSON=$netbird_json_connecting LEG_LOGIN_FAILED=1 netbird_leg
leg_refuses "a failed login unit is named" "the login unit failed"
LEG_ARMED=true LEG_KEY_MODE="root root 444" netbird_leg
leg_refuses "an enrollment key others can read" "the enrollment key is rendered for root alone"
LEG_MANAGEMENT=https://netbird.example netbird_leg
leg_refuses "a client whose command names another control plane" "the client's command names the control plane"
LEG_CLIENT_CONFIG='{"DisableClientRoutes":true}' netbird_leg
leg_refuses "a client that may manage the machine's DNS" "NetBird does not manage this machine's DNS"
LEG_CLIENT_CONFIG='{"DisableDNS":true}' netbird_leg
leg_refuses "a client that may route the machine's traffic" "NetBird routes none of this machine's traffic"
LEG_LAN_ROUTES=$'192.0.2.0/24 dev eno1 proto kernel scope link src 192.0.2.10\n192.0.2.0/24 dev nb-broadwell metric 1' netbird_leg
leg_refuses "a LAN that is routed through the mesh as well" "the mesh routes nothing here"
LEG_LINK=down netbird_leg
leg_refuses "a mesh interface that is down" "the mesh interface is up"
LEG_LINK=unknown netbird_leg
leg_passes "a WireGuard interface's 'unknown' operstate is an interface that is up"
LEG_WATCH_TIMER=absent netbird_leg
leg_passes "a generation from before the watchdog passes"
if grep -q '^info  no NetBird watchdog on the running system: a generation from before it' <<<"$LEG_OUT"; then ok "the missing watchdog is named as a generation from before it"; else
  bad "the missing watchdog is not named: $(grep '^info' <<<"$LEG_OUT" | tr '\n' '|')"
fi
LEG_WATCH_TIMER_STATE=inactive netbird_leg
leg_refuses "a watchdog whose timer is not active" "the NetBird watchdog's timer is active"
LEG_WATCH_RESULT=exit-code netbird_leg
leg_refuses "a watchdog whose last run failed" "the NetBird watchdog's last run did not fail"
LEG_WATCH_JOURNAL='<3>NetBird watch: ALERT: no connection for 3 runs in a row (Connecting): the daemon is restarted' netbird_leg
leg_passes "a watchdog that alerted is no failure: the connection is the verdict"
if grep -q '^info  the watchdog.s alerts this boot: 1' <<<"$LEG_OUT"; then ok "the watchdog's alerts are counted"; else
  bad "the watchdog's alerts are not counted: $(grep '^info' <<<"$LEG_OUT" | tr '\n' '|')"
fi
if grep -q '^      <3>NetBird watch: ALERT: no connection for 3 runs' <<<"$LEG_OUT"; then ok "the watchdog's last alert is shown"; else bad "the watchdog's alert is not shown"; fi
# The watch's own last read (2026-12-18: it read nothing on every run while
# the daemon was connected, and restarted it once an hour).
LEG_WATCH_STATE=Connected LEG_WATCH_RAN=$(($(date +%s) - 120)) netbird_leg
leg_passes "a watchdog whose last run read the daemon connected"
if grep -q "^ok    the NetBird watchdog's last run read the daemon connected (1[0-9][0-9] s ago)" <<<"$LEG_OUT"; then ok "the watchdog's read is named with its age"; else
  bad "the watchdog's read is not named: $(grep 'watchdog' <<<"$LEG_OUT" | tr '\n' '|')"
fi
LEG_WATCH_STATE=Connecting LEG_WATCH_RAN=$(($(date +%s) - 60)) netbird_leg
leg_passes "a watchdog whose last run read a daemon that was still connecting a minute ago"
LEG_WATCH_STATE=Connecting LEG_WATCH_RAN=$(($(date +%s) - 900)) netbird_leg
leg_refuses "a watchdog whose last run read no connection while the daemon is connected" "while the daemon is connected: it counts a connection it cannot see"
LEG_STATUS_JSON=$netbird_json_connecting LEG_WATCH_STATE=Connecting LEG_WATCH_RAN=$(($(date +%s) - 900)) netbird_leg
leg_passes "a machine that is not enrolled: the watchdog's old read of no connection is no failure"
if grep -q "^info  the NetBird watchdog's last run read 'Connecting' ([0-9]* s ago)" <<<"$LEG_OUT"; then ok "the watchdog's old read is reported as information"; else
  bad "the watchdog's old read is not reported: $(grep 'watchdog' <<<"$LEG_OUT" | tr '\n' '|')"
fi
LEG_STATE=inactive LEG_STATUS_JSON="" netbird_leg
leg_refuses "a daemon that is not running" "the NetBird daemon is active"
LEG_UNIT=absent netbird_leg
leg_refuses "a generation from before the client, on the expected system" "has no unit netbird-broadwell.service"
LEG_UNIT=absent LEG_NOT_EXPECTED=1 netbird_leg
leg_passes "a generation from before the client, after a test, is no failure"
LEG_DECLARED=false netbird_leg
leg_passes "a configuration that declares no client asks nothing more"
if [ "$(grep -vc '^info' <<<"$LEG_OUT")" = 0 ]; then ok "such a configuration is named, and nothing else is asked"; else bad "a configuration without the client is asked about it: $(grep -v '^info' <<<"$LEG_OUT" | tr '\n' '|')"; fi
LEG_FACTS=none netbird_leg
leg_passes "a configuration from before the client asks nothing"
if [ "$(grep -vc '^info' <<<"$LEG_OUT")" = 0 ]; then ok "such a configuration is named, and nothing else is asked"; else bad "a configuration from before the client is asked about it: $(grep -v '^info' <<<"$LEG_OUT" | tr '\n' '|')"; fi

echo "--- the off-box watchdog's section of the verify script, on a stand-in machine"
# The section is read from the script and run as the script runs it. systemctl,
# journalctl, cat, stat, date, ping and dig are fakes. The reading is the file
# the watchdog's run writes (scripts/broadwell-watchdog.sh): four lines.
watchdog_block="$(sed -n '/^if want watchdog; then$/,/^if ((fail)); then$/p' "$verifyScript" | sed '$d')"
if [ -n "$watchdog_block" ] && [ "$(tail -2 <<<"$watchdog_block" | tr -d ' ' | tr '\n' ' ')" = "fi fi " ] && ! grep -q 'VERIFY FAILED' <<<"$watchdog_block"; then
  ok "the watchdog section was found in the script, whole"
else
  bad "the watchdog section was not found in the script"
fi
watchdog_leg() {
  LEG_OUT="$(watchdog_leg_once)"
  LEG_FAILED="$(sed -n 's/^LEG_FAILED=//p' <<<"$LEG_OUT")"
  LEG_OUT="$(grep -v '^LEG_FAILED=' <<<"$LEG_OUT")"
}
# watchdog_leg_once: the section once. What a leg may set:
#   LEG_FACTS=none       a configuration from before the watchdog (no facts fed)
#   LEG_DECLARED=false   a configuration that declares no watchdog
#   LEG_ARMED=true       the webhook's file is armed (the unit loads it)
#   LEG_UNIT=absent      the running system has no watchdog unit
#   LEG_NOT_EXPECTED=1   the running system is not the configuration's (after `test`)
#   LEG_TIMER_STATE      what is-active answers for the timer (active)
#   LEG_RESULT           what the newest run ended as (success)
#   LEG_READING          the file of the last reading (four lines; nothing means none)
#   LEG_NOW              what the clock says (100 s after the reading)
#   LEG_PING=silent      evo-x2 answers this script's ping with nothing
#   LEG_DNS=silent       the DNS virtual address answers this script's dig with nothing
#   LEG_UNIT_TEXT        the unit file's text (a LoadCredential line only when armed)
#   LEG_KEY_MODE         owner and mode of the rendered webhook (root 400)
watchdog_reading_good=$'at 1700000000\nverdict good\narmed no\nping=ok ssh=ok dns=ok dns_at_evo_x2=ok'
watchdog_reading_armed=$'at 1700000000\nverdict good\narmed yes\nping=ok ssh=ok dns=ok dns_at_evo_x2=ok'
watchdog_unit_plain=$'# /etc/systemd/system/broadwell-watchdog.service\n[Service]\nExecStart=/nix/store/00000000000000000000000000000000-broadwell-watchdog/bin/broadwell-watchdog'
watchdog_unit_armed=$'# /etc/systemd/system/broadwell-watchdog.service\n[Service]\nLoadCredential=webhook:/run/secrets/broadwell-watchdog-webhook'
watchdog_leg_once() {
  want() { return 0; }
  eval "$btop_verdicts"
  systemctl() {
    case "$1 $2" in
    "cat $watchdog_service") [ "${LEG_UNIT:-present}" != absent ] || return 1 ;;
    "is-active $watchdog_timer") echo "${LEG_TIMER_STATE:-active}" ;;
    "show -p")
      [ "$3" = Result ] || {
        echo "stand-in systemctl: unexpected property: $3" >&2
        return 1
      }
      echo "${LEG_RESULT:-success}"
      ;;
    *)
      echo "stand-in systemctl: unexpected call: $*" >&2
      return 1
      ;;
    esac
  }
  journalctl() { echo "watchdog: the page did not go out: the reading"; }
  cat() {
    local file
    for file in "$@"; do
      case "$file" in
      "$watchdog_state/last-run") printf '%s\n' "${LEG_READING-$watchdog_reading_good}" ;;
      "/etc/systemd/system/$watchdog_service")
        if [ "${LEG_ARMED:-false}" = true ]; then printf '%s\n' "${LEG_UNIT_TEXT-$watchdog_unit_armed}"; else printf '%s\n' "${LEG_UNIT_TEXT-$watchdog_unit_plain}"; fi
        ;;
      *)
        echo "stand-in cat: unexpected call: $file" >&2
        return 1
        ;;
      esac
    done
  }
  stat() {
    [ "$*" = "-c %U %a /run/secrets/broadwell-watchdog-webhook" ] || {
      echo "stand-in stat: unexpected call: $*" >&2
      return 1
    }
    echo "${LEG_KEY_MODE:-root 400}"
  }
  date() { echo "${LEG_NOW:-1700000100}"; }
  ping() {
    [ "$*" = "-c 1 -W 2 $watchdog_watched" ] || {
      echo "stand-in ping: unexpected call: $*" >&2
      return 1
    }
    [ "${LEG_PING:-answered}" = answered ]
  }
  dig() {
    [ "$*" = "@$watchdog_dns +time=2 +tries=1 +short $watchdog_name" ] || {
      echo "stand-in dig: unexpected call: $*" >&2
      return 1
    }
    [ "${LEG_DNS:-answered}" = answered ] && echo "192.0.2.10"
  }
  fail=0
  on_expected_system=1
  [ -z "${LEG_NOT_EXPECTED:-}" ] || on_expected_system=0
  if [ "${LEG_FACTS:-named}" = none ]; then
    watchdog_declared="" watchdog_armed="" watchdog_service="" watchdog_timer="" watchdog_state="" watchdog_watched="" watchdog_dns="" watchdog_name=""
  else
    watchdog_declared="${LEG_DECLARED:-true}" watchdog_armed="${LEG_ARMED:-false}"
    watchdog_service=broadwell-watchdog.service watchdog_timer=broadwell-watchdog.timer watchdog_state=/var/lib/broadwell-watchdog
    watchdog_watched=192.0.2.150 watchdog_dns=192.0.2.53 watchdog_name=forgejo.example
  fi
  eval "$watchdog_block"
  echo "LEG_FAILED=$fail"
}

watchdog_leg
leg_passes "an unarmed watchdog that reads evo-x2 answering passes the section"
if grep -q "^ok    the watchdog's last run read evo-x2 and the DNS answering, 100 s ago" <<<"$LEG_OUT"; then ok "the watchdog's reading is named with its age"; else
  bad "the watchdog's reading is not named: $(grep 'watchdog' <<<"$LEG_OUT" | tr '\n' '|')"
fi
if grep -q "^info  the watchdog cannot page until the webhook's file is armed for this host" <<<"$LEG_OUT"; then ok "the owner's missing step is named"; else
  bad "the owner's missing step is not named: $(grep '^info' <<<"$LEG_OUT" | tr '\n' '|')"
fi
LEG_ARMED=true LEG_READING="$watchdog_reading_armed" watchdog_leg
leg_passes "an armed watchdog passes the section"
if grep -q 'VERIFY\|cannot page' <<<"$LEG_OUT"; then bad "an armed watchdog is still asked to arm"; else ok "an armed watchdog is not asked to arm"; fi
LEG_ARMED=true LEG_READING="$watchdog_reading_armed" LEG_UNIT_TEXT="$watchdog_unit_plain" watchdog_leg
leg_refuses "an armed webhook the unit does not load" "the watchdog's unit loads the webhook as a credential"
LEG_ARMED=true LEG_READING="$watchdog_reading_armed" LEG_KEY_MODE="root 444" watchdog_leg
leg_refuses "a webhook others can read" "the webhook is rendered for root alone"
LEG_ARMED=true watchdog_leg
leg_refuses "an armed webhook whose reading says not armed" "the watchdog's last reading says armed"
LEG_TIMER_STATE=inactive watchdog_leg
leg_refuses "a watchdog whose timer is not active" "the watchdog's timer is active"
LEG_RESULT=exit-code watchdog_leg
leg_refuses "a watchdog whose newest run failed" "the watchdog's newest run ended as 'exit-code': watchdog: the page did not go out"
LEG_PING=silent watchdog_leg
leg_refuses "a watchdog that read evo-x2 answering while this script's ping hears nothing" "the watchdog's reading of evo-x2's ping is this script's own"
LEG_DNS=silent watchdog_leg
leg_refuses "a watchdog that read the DNS answering while this script's dig hears nothing" "the watchdog's reading of the DNS virtual address is this script's own"
LEG_READING= watchdog_leg
leg_passes "a watchdog that has not written a reading yet passes the section"
if grep -q '^info  the watchdog has not written a reading yet' <<<"$LEG_OUT"; then ok "the missing reading is named"; else bad "the missing reading is not named"; fi
LEG_READING=$'at 1700000000\nverdict alert\narmed yes\nping=fail ssh=fail dns=ok dns_at_evo_x2=fail' LEG_ARMED=true LEG_PING=silent LEG_UNIT_TEXT="$watchdog_unit_armed" watchdog_leg
leg_refuses "a watchdog that is paging" "the watchdog is paging: alert, 100 s ago"
LEG_READING=$'at 1700000000\nverdict pending\narmed no\nping=fail ssh=ok dns=ok dns_at_evo_x2=ok' LEG_PING=silent watchdog_leg
leg_passes "a watchdog in its first bad runs is no failure of this machine"
LEG_NOW=1700000600 watchdog_leg
leg_refuses "a reading ten minutes old" "the watchdog's last run is 600 s old"
LEG_UNIT=absent watchdog_leg
leg_refuses "a generation from before the watchdog, on the expected system" "has no unit broadwell-watchdog.service"
LEG_UNIT=absent LEG_NOT_EXPECTED=1 watchdog_leg
leg_passes "a generation from before the watchdog, after a test, is no failure"
LEG_DECLARED=false watchdog_leg
leg_passes "a configuration that declares no watchdog asks nothing more"
if [ "$(grep -vc '^info' <<<"$LEG_OUT")" = 0 ]; then ok "such a configuration is named, and nothing else is asked"; else bad "a configuration without the watchdog is asked about it: $(grep -v '^info' <<<"$LEG_OUT" | tr '\n' '|')"; fi
LEG_FACTS=none watchdog_leg
leg_passes "a configuration from before the watchdog asks nothing"
if [ "$(grep -vc '^info' <<<"$LEG_OUT")" = 0 ]; then ok "such a configuration is named too, and nothing else is asked"; else bad "a configuration from before the watchdog is asked about it: $(grep -v '^info' <<<"$LEG_OUT" | tr '\n' '|')"; fi

echo "--- the app"
if [ -z "$app" ]; then
  echo "skip   the app: not given (app=<store path of the deploy-broadwell program>)"
else
  app_dir="$(dirname "$app")"
  if [ -x "$app" ]; then ok "the app's program is executable"; else bad "the app's program is not executable: $app"; fi
  if [ -f "$app_dir/broadwell-verify.sh" ] && cmp -s "$app_dir/broadwell-verify.sh" "$verifyScript"; then
    ok "the app ships the verify script beside its wrapper, unchanged"
  else
    bad "the app does not ship scripts/broadwell-verify.sh beside its wrapper"
  fi
  app_text="$(cat "$app" 2>/dev/null)"
  for tool in coreutils gnugrep jq- nixos-rebuild openssh ssh-to-age; do
    if grep -qF -- "-$tool" <<<"$app_text"; then
      ok "the wrapper puts $tool on PATH"
    else
      bad "the wrapper does not put $tool on PATH"
    fi
  done
  # The wrapper as shipped: no fake is needed for these two.
  OUT="$("$app" --help 2>&1)"
  RC=$?
  if [ "$RC" -eq 0 ] && has_text "$OUT" "or verify:"; then ok "the shipped wrapper answers --help"; else bad "the shipped wrapper does not answer --help (exit $RC)"; fi
  OUT="$("$app" frobnicate 2>&1)"
  RC=$?
  if [ "$RC" -eq 1 ] && has_text "$OUT" "nothing was deployed"; then ok "the shipped wrapper refuses an unknown action"; else bad "the shipped wrapper does not refuse an unknown action (exit $RC)"; fi
fi

echo "--- $pass passed, $failed failed"
[ "$failed" -eq 0 ]
