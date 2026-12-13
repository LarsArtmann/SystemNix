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

: "${deployScript:?}" "${verifyScript:?}" "${app:?}"
tmp="$(mktemp -d)"
fake="$tmp/fake"
facts="$tmp/facts"
stdin="$tmp/stdin"
calls="$tmp/calls"
mkdir -p "$fake" "$facts" "$stdin" "$tmp/home"
export HOME="$tmp/home"
export PATH="$fake:$PATH"
export CALLS="$calls" FACTS="$facts" STDIN="$stdin"
export TOPLEVEL=/nix/store/00000000000000000000000000000000-nixos-system-broadwell

# The fakes. Each names itself in the record of calls, then answers.
cat > "$fake/nix" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
printf 'nix %s\n' "$*" >> "$CALLS"
case "$*" in
"eval --json "*"#nixosConfigurations.broadwell --apply "*)
  [ -e "$FACTS/eval-fails" ] && exit 1
  cat "$FACTS/facts.json"
  ;;
"eval --raw "*"#nixosConfigurations.broadwell.config.system.build.toplevel")
  [ -e "$FACTS/eval-fails" ] && exit 1
  printf '%s\n' "$TOPLEVEL"
  ;;
*)
  echo "fake nix: unexpected call: $*" >&2
  exit 1
  ;;
esac
EOF
cat > "$fake/nixos-rebuild" <<'EOF'
#!/usr/bin/env bash
printf 'nixos-rebuild %s\n' "$*" >> "$CALLS"
exit "${REBUILD_EXIT:-0}"
EOF
cat > "$fake/ssh" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
printf 'ssh' >> "$CALLS"
printf ' %s' "$@" >> "$CALLS"
printf '\n' >> "$CALLS"
[ -e "$FACTS/unreachable" ] && exit 255
case "$*" in
*" true") exit 0 ;;
*"cat /etc/ssh/ssh_host_ed25519_key.pub") cat "$HOST_KEY_PUB" ;;
*" bash -s")
  # A script on stdin is kept, not run: the assertions read what was fed.
  count="$(( $(cat "$STDIN/count" 2> /dev/null || echo 0) + 1 ))"
  echo "$count" > "$STDIN/count"
  cat > "$STDIN/$count"
  if grep -q '^echo "VERIFY PASS"$' "$STDIN/$count"; then
    cat "$FACTS/verify-answer"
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

ssh-keygen -q -t ed25519 -N '' -C anchored -f "$tmp/anchored"
ssh-keygen -q -t ed25519 -N '' -C other -f "$tmp/other"
: > "$tmp/empty.pub"
anchored="$(ssh-to-age < "$tmp/anchored.pub")"
other="$(ssh-to-age < "$tmp/other.pub")"

# What the real `nix eval` answers: the facts of an armed host by default.
facts() {
  jq -n --arg armed "$1" --arg recipient "$2" --arg key_path "${3:-/run/secrets/ai-meter-client-key}" '
    {
      address: "192.0.2.10",
      armed: ($armed == "true"),
      recipient: $recipient,
      key_path: $key_path,
      door: "https://ai-meter-api.home.lan/health",
      lan: { address1: "192.0.2.10/24,192.0.2.1", dns: "192.0.2.53;192.0.2.151;", gateway: "192.0.2.1", method: "manual" },
    }' > "$facts/facts.json"
}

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
has_text() { grep -qF -- "$2" <<< "$1"; }
show() { sed 's/^/      | /' <<< "$1"; }
# run <args>: the script once, with the record cleared. Sets OUT and RC.
run() {
  rm -f "$calls" "$stdin"/[0-9]* "$stdin/count"
  OUT="$(bash "$deployScript" "$@" 2>&1)"
  RC=$?
}
count_calls() {
  local pattern=$1
  if [ -f "$calls" ]; then grep -c -- "$pattern" "$calls" || true; else echo 0; fi
}
# expect <name> <kind> <text> [count]: a claim about the last run.
#   rc_is N | says T | lacks T | called T | uncalled T | count P N
expect() {
  local name=$1 kind=$2 text=$3 want=$4 got
  case "$kind" in
  rc_is) if [ "$RC" = "$text" ]; then ok "$name (exit $RC)"; else bad "$name: exit $RC, want $text"; show "$OUT"; fi ;;
  says) if has_text "$OUT" "$text"; then ok "$name"; else bad "$name: the output does not say: $text"; show "$OUT"; fi ;;
  lacks) if has_text "$OUT" "$text"; then bad "$name: the output says: $text"; else ok "$name"; fi ;;
  called) if has_text "$(cat "$calls" 2> /dev/null)" "$text"; then ok "$name"; else bad "$name: nothing was called with: $text"; fi ;;
  uncalled) if has_text "$(cat "$calls" 2> /dev/null)" "$text"; then bad "$name: something was called with: $text"; else ok "$name"; fi ;;
  count)
    got="$(count_calls "$text")"
    if [ "$got" = "$want" ]; then ok "$name ($got)"; else bad "$name: $got times, want $want"; fi
    ;;
  *) bad "expect: unknown kind '$kind'" ;;
  esac
}
# expect_fed <name> <login N> <kind> <text>: the same, about what the script
# put on the stdin of the Nth `bash -s` login. Kinds: starts LINES T | is T
# (the whole stdin, after LINES lines of facts) | says T | lacks T.
expect_fed() {
  local name=$1 n=$2 kind=$3 text=$4 fed
  if [ ! -f "$stdin/$n" ]; then bad "$name: there was no login $n on stdin"; return; fi
  fed="$(cat "$stdin/$n")"
  case "$kind" in
  starts)
    if [ "$(head -n "$text" "$stdin/$n")" = "$(printf '%b' "$4")" ] && [ "$text" = "${4+4}" ]; then :; fi
    ;;
  esac
}
# (expect_fed is defined again below, in one piece: the forms differ in arity.)
expect_fed() {
  local name=$1 n=$2 kind=$3 a=$4 b=$5 fed got
  if [ ! -f "$stdin/$n" ]; then bad "$name: there was no login $n on stdin"; return; fi
  fed="$(cat "$stdin/$n")"
  case "$kind" in
  starts)
    got="$(head -n "$a" "$stdin/$n")"
    if [ "$got" = "$(printf '%b' "$b")" ]; then ok "$name"; else bad "$name: stdin starts with:"; show "$got"; fi
    ;;
  rest)
    if tail -n "+$((a + 1))" "$stdin/$n" | cmp -s - "$b"; then ok "$name"; else bad "$name: stdin after $a lines is not $b"; fi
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
facts true "$anchored"
touch "$facts/eval-fails"
run switch
expect "a configuration that does not evaluate exits 1" rc_is 1
expect "a configuration that does not evaluate is named" says "the broadwell configuration did not evaluate"
expect "a configuration that does not evaluate reaches no machine" uncalled "ssh "
rm "$facts/eval-fails"

jq '.lan = null' "$facts/facts.json" > "$facts/facts.new"
mv "$facts/facts.new" "$facts/facts.json"
run switch
expect "a configuration without the static profile exits 1" rc_is 1
expect "a configuration without the static profile names it" says "declares no static profile broadwell-lan"
expect "a configuration without the static profile copies nothing" uncalled "nixos-rebuild "
facts true "$anchored"

echo "--- the machine"
touch "$facts/unreachable"
run switch
expect "an unreachable machine exits 1" rc_is 1
expect "an unreachable machine is named" says "cannot SSH to root@192.0.2.10"
expect "an unreachable machine copies nothing" uncalled "nixos-rebuild "
rm "$facts/unreachable"

# Armed, and the machine's host key is another's: the refusal that matters.
export HOST_KEY_PUB="$tmp/other.pub"
run switch
expect "an armed deploy to a machine with another host key exits 1" rc_is 1
expect "an armed deploy to another machine names both recipients" says "derives the age recipient $other, not $anchored"
expect "an armed deploy to another machine says nothing was deployed" says "nothing was deployed"
expect "an armed deploy to another machine copies nothing" uncalled "nixos-rebuild "
expect "the host key was asked for once, as the public key" count "cat /etc/ssh/ssh_host_ed25519_key.pub" 1
expect "no private key was asked for" uncalled "ssh_host_ed25519_key'"

export HOST_KEY_PUB="$tmp/empty.pub"
run switch
expect "a host key that is no age identity exits 1" rc_is 1
expect "a host key that is no age identity is named" says "could not derive broadwell's age recipient"
expect "a host key that is no age identity copies nothing" uncalled "nixos-rebuild "

export HOST_KEY_PUB="$tmp/anchored.pub"
run test
expect "an armed deploy to the anchored machine proceeds" rc_is 0
expect "it rebuilds once, with the action and the target" called "nixos-rebuild test --flake .#broadwell --target-host root@192.0.2.10 --no-write-lock-file"
expect "it rebuilds exactly once" count "^nixos-rebuild " 1
expect "it says the key is armed" says "client key     armed: the switch renders /run/secrets/ai-meter-client-key"
expect "it names the door" says "ai-meter door  https://ai-meter-api.home.lan/health"
expect "it names the LAN profile" says "lan profile    192.0.2.10/24,192.0.2.1  resolvers 192.0.2.53;192.0.2.151;"
expect "a non-switch action logs in for no probe" uncalled "bash -s"

facts false ""
export HOST_KEY_PUB="$tmp/other.pub"
run test
expect "an unarmed deploy does not ask for the host key" uncalled "cat /etc/ssh/ssh_host_ed25519_key.pub"
expect "an unarmed deploy proceeds" rc_is 0
expect "an unarmed deploy says the key is not armed" says "client key     not armed"
expect "an unarmed deploy says why" says "does not carry broadwell's age recipient"

facts true "$anchored"
export HOST_KEY_PUB="$tmp/anchored.pub"
BROADWELL_TARGET=lars@192.0.2.99 run test /some/flake
expect "BROADWELL_TARGET overrides the target" called "nixos-rebuild test --flake /some/flake#broadwell --target-host lars@192.0.2.99 --no-write-lock-file"
expect "the flake URL is used for the facts" called "nix eval --json /some/flake#nixosConfigurations.broadwell"
expect "the flake URL is used for the recipient pre-check" called "ssh -o BatchMode=yes -o ConnectTimeout=10 lars@192.0.2.99 cat /etc/ssh/ssh_host_ed25519_key.pub"

echo "--- switch"
run switch
expect "a switch exits 0" rc_is 0
expect "a switch rebuilds with switch" called "nixos-rebuild switch --flake .#broadwell --target-host root@192.0.2.10 --no-write-lock-file"
expect "a switch logs in once more, for the probe" count " bash -s" 1
expect_fed "the probe's stdin starts with its two facts" 1 starts 2 "DOOR='https://ai-meter-api.home.lan/health'\nKEY_PATH='/run/secrets/ai-meter-client-key'"
expect_fed "the probe's stdin carries the probe" 1 says "client key"
expect "a switch points at the verdict" says "nix run .#deploy-broadwell -- verify"

export REBUILD_EXIT=100
run switch
expect "a failed switch exits with nixos-rebuild's code" rc_is 100
expect "a failed switch runs the triage" says "--- triage: nixos-rebuild exited with code 100"
expect "the triage names the expected system" says "expected  $TOPLEVEL"
expect "the failed switch logs in once, for the triage" count " bash -s" 1
expect_fed "the triage's stdin starts with the expected system" 1 starts 1 "EXPECTED='$TOPLEVEL'"
unset REBUILD_EXIT

echo "--- verify"
printf 'ok    stand-in machine\nVERIFY PASS\n' > "$facts/verify-answer"
run verify
expect "verify exits 0 on a passing machine" rc_is 0
expect "verify rebuilds nothing" uncalled "nixos-rebuild "
expect "verify evaluated the toplevel" called "nix eval --raw .#nixosConfigurations.broadwell.config.system.build.toplevel"
expect "verify logs in once" count " bash -s" 1
expect "verify relays the machine's verdict" says "VERIFY PASS"
expect_fed "verify's stdin starts with the facts, each a quoted shell word" 1 starts 6 "ARMED=true\nHEALTH='https://ai-meter-api.home.lan/health'\nKEY_PATH='/run/secrets/ai-meter-client-key'\nLAN_ADDRESS1='192.0.2.10/24,192.0.2.1'\nLAN_DNS='192.0.2.53;192.0.2.151;'\nEXPECTED='$TOPLEVEL'"
expect_fed "verify's stdin is then the verify script, unchanged" 1 rest 6 "$verifyScript"

run verify --any-system
expect "--any-system leaves the toplevel out" fed_lacks_placeholder x
expect_fed "--any-system leaves the toplevel out of the stdin" 1 lacks "EXPECTED="
expect "--any-system does not evaluate the toplevel" uncalled "nix eval --raw"

run verify --calls
expect_fed "--calls asks for the completion" 1 says "CALL=1"
expect_fed "--calls asks for the crush run" 1 says "CRUSH=1"

export VERIFY_EXIT=1
run verify
expect "verify exits with the script's code on a failing machine" rc_is 1
expect "verify names the exit code" says "verify ended with exit code 1"
unset VERIFY_EXIT

touch "$facts/unreachable"
run verify
expect "an unreachable machine is no verdict: ssh's own code" rc_is 255
expect "an unreachable machine is named as one" says "255 means broadwell could not be reached"
rm "$facts/unreachable"

facts true "$anchored" "/run/secrets/it's"
run verify
expect_fed "a value with a single quote arrives whole" 1 starts 3 "ARMED=true\nHEALTH='https://ai-meter-api.home.lan/health'\nKEY_PATH='/run/secrets/it'\\''s'"

echo "--- the app"
app_dir="$(dirname "$app")"
if [ -x "$app" ]; then ok "the app's program is executable"; else bad "the app's program is not executable: $app"; fi
if [ -f "$app_dir/broadwell-verify.sh" ] && cmp -s "$app_dir/broadwell-verify.sh" "$verifyScript"; then
  ok "the app ships the verify script beside its wrapper, unchanged"
else
  bad "the app does not ship scripts/broadwell-verify.sh beside its wrapper"
fi
app_text="$(cat "$app" 2> /dev/null)"
for tool in coreutils gnugrep -jq- nixos-rebuild openssh ssh-to-age; do
  if has_text "$app_text" "/nix/store/" && grep -qF -- "-$tool" <<< "$app_text"; then
    ok "the wrapper puts $tool on PATH"
  else
    bad "the wrapper does not put $tool on PATH"
  fi
done
# The wrapper itself, as shipped: no fake can shadow its PATH, and none is needed.
OUT="$("$app" --help 2>&1)"
RC=$?
if [ "$RC" -eq 0 ] && has_text "$OUT" "or verify:"; then ok "the shipped wrapper answers --help"; else bad "the shipped wrapper does not answer --help (exit $RC)"; fi
OUT="$("$app" frobnicate 2>&1)"
RC=$?
if [ "$RC" -eq 1 ] && has_text "$OUT" "nothing was deployed"; then ok "the shipped wrapper refuses an unknown action"; else bad "the shipped wrapper does not refuse an unknown action (exit $RC)"; fi

echo "--- $pass passed, $failed failed"
[ "$failed" -eq 0 ]
