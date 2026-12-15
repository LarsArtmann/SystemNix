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
write_facts() {
  jq -n --arg armed "$2" --arg recipient "$3" --arg key_path "$4" --argjson lan "$5" '
    {
      address: "192.0.2.10",
      armed: ($armed == "true"),
      recipient: $recipient,
      key_path: $key_path,
      door: "https://ai-meter-api.home.lan/health",
      lan: $lan,
    }' >"$facts/$1.json"
}
the_lan='{"address1":"192.0.2.10/24,192.0.2.1","dns":"192.0.2.53;192.0.2.151;","gateway":"192.0.2.1","method":"manual"}'
write_facts armed true "$anchored" /run/secrets/ai-meter-client-key "$the_lan"
write_facts unarmed false "" /run/secrets/ai-meter-client-key "$the_lan"
write_facts no-lan true "$anchored" /run/secrets/ai-meter-client-key null
write_facts quoted true "$anchored" "/run/secrets/it's" "$the_lan"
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
expect() {
  local name=$1 kind=$2 text=$3 want=${4:-} got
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
expect "it rebuilds once, with the action and the target" called "nixos-rebuild test --flake .#broadwell --target-host root@192.0.2.10 --no-write-lock-file"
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
expect "BROADWELL_TARGET overrides the target" called "nixos-rebuild test --flake /some/flake#broadwell --target-host lars@192.0.2.99 --no-write-lock-file"
expect "the flake URL is used for the facts" called "nix eval --json /some/flake#nixosConfigurations.broadwell"
expect "the flake URL is used for the recipient pre-check" called "ssh -o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=10 -o ServerAliveCountMax=6 lars@192.0.2.99 cat /etc/ssh/ssh_host_ed25519_key.pub"

echo "--- switch"
run switch
expect "a switch exits 0" rc_is 0
expect "a switch rebuilds with switch" called "nixos-rebuild switch --flake .#broadwell --target-host root@192.0.2.10 --no-write-lock-file"
expect "a switch logs in once more, for the probe" count " bash -s" 1
expect_fed "the probe's stdin starts with its two facts" 1 starts 2 "DOOR='https://ai-meter-api.home.lan/health'\nKEY_PATH='/run/secrets/ai-meter-client-key'"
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
expect_fed "verify's stdin starts with the facts, each a quoted shell word" 1 starts 6 "ARMED=true\nHEALTH='https://ai-meter-api.home.lan/health'\nKEY_PATH='/run/secrets/ai-meter-client-key'\nLAN_ADDRESS1='192.0.2.10/24,192.0.2.1'\nLAN_DNS='192.0.2.53;192.0.2.151;'\nEXPECTED='$TOPLEVEL'"
expect_fed "verify's stdin is then the verify script, unchanged" 1 rest 6 "$verifyScript"

run verify --any-system
expect_fed "--any-system leaves the toplevel out of the stdin" 1 rest 5 "$verifyScript"
expect "--any-system does not evaluate the toplevel" uncalled "nix eval --raw"

run verify --calls
expect_fed "--calls asks for the completion" 1 says "CALL=1"
expect_fed "--calls asks for the crush run" 1 says "CRUSH=1"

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
