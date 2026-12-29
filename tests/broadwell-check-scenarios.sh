#!/usr/bin/env bash
# scripts/broadwell-check.sh against a scripted laptop
# (tests/test-broadwell-check.nix). No network and no store are touched: `nix`,
# `ssh` and `sleep` are fakes on PATH that record every call and answer from
# files. What stays real is the script's own logic: its parsing, what it
# refuses and before what, the script it writes for the unit on the laptop
# (that script is run here too, with the paths moved into a scratch
# directory), and its exit code.
#
# Every line starts with ok or FAIL. The exit code is 0 only when nothing
# failed.
set -uo pipefail

# The script sits beside this test in the tree; the build sandbox names its
# copy. The app (the store path of the check-on-broadwell program) is given by
# name: without it the last section is skipped.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
checkScript="${checkScript:-$here/../scripts/broadwell-check.sh}"
app="${app:-}"
[ -f "$checkScript" ] || {
  echo "FAIL  the check script was not found beside this test ($here/../scripts); set checkScript"
  exit 1
}
tmp="$(mktemp -d)"
fake="$tmp/fake"
export HOME="$tmp/home"
export PATH="$fake:$PATH"
mkdir -p "$fake" "$HOME"
# The flake the door checks: a directory with a flake.nix, nothing in it.
flake="$tmp/flake"
mkdir -p "$flake"
: >"$flake/flake.nix"
: >"$tmp/not-a-flake"

# The fakes. Each names itself in the record of calls, then answers.
cat >"$fake/nix" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
printf 'nix %s\n' "$*" >>"$CALLS"
case "$*" in
"flake archive --to ssh://"*)
  # ARCHIVE_FAILS copies fail first (a tree that changed under the copy).
  tries="$(( $(cat "$DIR/archive-tries" 2>/dev/null || echo 0) + 1 ))"
  echo "$tries" >"$DIR/archive-tries"
  if [ "$tries" -le "${ARCHIVE_FAILS:-0}" ]; then
    echo "error: mismatch in field 'narHash' of input" >&2
    exit 1
  fi
  cat "$ARCHIVE_JSON"
  ;;
*)
  echo "fake nix: unexpected call: $*" >&2
  exit 1
  ;;
esac
EOF
cat >"$fake/ssh" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
count="$(( $(cat "$DIR/ssh-count" 2>/dev/null || echo 0) + 1 ))"
echo "$count" >"$DIR/ssh-count"
printf '%s\n' "$*" >"$DIR/ssh-$count.args"
# What rides stdin (the unit's script), kept for the assertions.
cat >"$DIR/ssh-$count.stdin"
[ "${UNREACHABLE:-0}" = 1 ] && exit 255
case "$*" in
*" true") exit "${PROBE_EXIT:-0}" ;;
*" mkdir -p /run/check-on-broadwell && cat > "*)
  exit "${WRITE_EXIT:-0}"
  ;;
*"systemd-run "*)
  units="$(( $(cat "$DIR/units" 2>/dev/null || echo 0) + 1 ))"
  echo "$units" >"$DIR/units"
  eval 'exit ${UNIT_EXIT_'"$units"':-${UNIT_EXIT:-0}}'
  ;;
*)
  echo "fake ssh: unexpected call: $*" >&2
  exit 1
  ;;
esac
EOF
cat >"$fake/sleep" <<'EOF'
#!/usr/bin/env bash
printf 'sleep %s\n' "$*" >>"$CALLS"
EOF
chmod +x "$fake"/*
# The build sandbox has no /usr/bin/env: each fake names the bash of here.
for program in nix ssh sleep; do
  sed -i "1s|^#!/usr/bin/env bash\$|#!$(command -v bash)|" "$fake/$program"
done

# What `nix flake archive --json` answers: the flake's store path and each
# input's (two inputs, one of them under a slash).
export ARCHIVE_JSON="$tmp/archive.json"
cat >"$ARCHIVE_JSON" <<'EOF'
{"path":"/nix/store/00000000000000000000000000000000-source","inputs":{"nixpkgs":{"path":"/nix/store/11111111111111111111111111111111-source","narHash":"sha256-AAA="},"dms/nixpkgs":{"path":"/nix/store/22222222222222222222222222222222-source","narHash":"sha256-BBB="},"a-follow":{"narHash":"sha256-CCC="}}}
EOF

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
lacks_text() { ! grep -qF -- "$2" <<<"$1"; }
show() {
  local line
  while IFS= read -r line; do echo "      | $line"; done <<<"$1"
}
runs=0
run() {
  runs=$((runs + 1))
  export CALLS="$tmp/calls-$runs" DIR="$tmp/calls-$runs.d"
  mkdir -p "$DIR"
  RC=0
  OUT="$(cd "$flake" && bash "$checkScript" "$@" 2>&1)" || RC=$?
}
# run_in <directory> <args...>: the door started in another directory.
run_in() {
  local where=$1
  shift
  runs=$((runs + 1))
  export CALLS="$tmp/calls-$runs" DIR="$tmp/calls-$runs.d"
  mkdir -p "$DIR"
  RC=0
  OUT="$(cd "$where" && bash "$checkScript" "$@" 2>&1)" || RC=$?
}
expect() {
  local name=$1 kind=$2 text=$3
  case "$kind" in
  rc_is)
    if [ "$RC" -eq "$text" ]; then
      ok "$name"
    else
      bad "$name: exit $RC, not $text"
      show "$OUT"
    fi
    ;;
  says)
    if has_text "$OUT" "$text"; then ok "$name"; else
      bad "$name: the output does not carry: $text"
      show "$OUT"
    fi
    ;;
  lacks) if lacks_text "$OUT" "$text"; then ok "$name"; else bad "$name: the output carries: $text"; fi ;;
  esac
}
calls() { cat "$CALLS" 2>/dev/null; }

echo "--- the arguments"
run
expect "no check named is refused" rc_is 2
expect "the refusal shows the usage" says "usage: nix run .#check-on-broadwell"
run --help
expect "--help answers 0" rc_is 0
expect "the usage names the options" says "--detach"
run --frobnicate x
expect "an unknown option is refused" rc_is 2
expect "the unknown option is named" says "unknown option '--frobnicate'"
run --timeout
expect "an option without its value is refused" rc_is 2
run --timeout abc a-check
expect "a timeout that is not a number is refused" rc_is 2
run --timeout 0 a-check
expect "a timeout of zero is refused" rc_is 2
run --timeout 60 a-check
expect "a timeout is taken" rc_is 0
run "../etc"
expect "a name with a slash is refused" rc_is 1
expect "the name is called what it is not" says "'../etc' is not a check's name under checks.x86_64-linux"
run "a check"
expect "a space in a name is refused" rc_is 1
expect "nothing was run" says "nothing was run"
run "a..b"
expect "two dots in a name are refused" rc_is 1
run_in "$tmp" a-check
expect "a directory without a flake is refused" rc_is 1
expect "the directory is named" says "'.' is not a flake (no flake.nix there); nothing was run"
[ -e "$DIR/ssh-count" ] || ok "no refusal reached the laptop" || bad "a refusal reached the laptop"

echo "--- the laptop is asked first"
UNREACHABLE=1 run a-check
expect "a laptop that does not answer is refused" rc_is 1
expect "its address is named" says "broadwell does not answer at root@192.168.1.47 (off, asleep or off the LAN); nothing was run"
expect "the Gatus check is named" says "Its Gatus check pages for that; bring it back and run again"
[ -e "$DIR/archive-tries" ] || ok "nothing was copied for a laptop that does not answer" || bad "a copy was tried for a laptop that does not answer"
if has_text "$(cat "$DIR/ssh-1.args")" "-o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=10 -o ServerAliveCountMax=6 root@192.168.1.47 true"; then
  ok "the probe is one bounded, promptless login"
else
  bad "the probe is not one bounded, promptless login: $(cat "$DIR/ssh-1.args")"
fi

echo "--- the copy of the flake and its inputs"
run --flake "$flake" a-check
expect "a quiet tree copies at once" rc_is 0
if [ "$(cat "$DIR/archive-tries")" = 1 ]; then ok "one copy"; else bad "copies: $(cat "$DIR/archive-tries")"; fi
if has_text "$(calls)" "nix flake archive --to ssh://root@192.168.1.47 --json $flake"; then ok "the copy goes to the laptop's store and names its JSON"; else
  bad "the copy was not asked as it should be: $(calls | head -n 2)"
fi
ARCHIVE_FAILS=2 run a-check
expect "a copy that fails twice and then works is one run" rc_is 0
if [ "$(cat "$DIR/archive-tries")" = 3 ]; then ok "the third copy answered"; else bad "copies after two failures: $(cat "$DIR/archive-tries")"; fi
if [ "$(grep -c '^sleep 10$' "$CALLS")" = 2 ]; then ok "ten seconds pass between the tries"; else bad "the waits between the tries: $(grep '^sleep' "$CALLS" | tr '\n' '|')"; fi
expect "the failed tries print no error" lacks "mismatch in field"
ARCHIVE_FAILS=9 run a-check
expect "a copy that fails three times is refused" rc_is 1
expect "the last copy's error is shown" says "mismatch in field 'narHash'"
expect "the refusal says three tries" says "three tries); nothing was run"
[ -e "$DIR/units" ] || ok "no unit is started without the copy" || bad "a unit was started without the copy"
run --target lars@192.0.2.9 a-check
expect "another target is taken" rc_is 0
if has_text "$(cat "$DIR/ssh-1.args")" "lars@192.0.2.9 true" && has_text "$(calls)" "nix flake archive --to ssh://lars@192.0.2.9 --json ."; then
  ok "the target is used for the probe and the copy"
else
  bad "the target is not used: $(cat "$DIR/ssh-1.args") / $(head -n 1 "$CALLS")"
fi
BROADWELL_TARGET=lars@192.0.2.10 run a-check
if has_text "$(cat "$DIR/ssh-1.args")" "lars@192.0.2.10 true"; then ok "BROADWELL_TARGET overrides the default"; else bad "BROADWELL_TARGET is not read"; fi

echo "--- what each unit on the laptop runs"
run a-check b.check
expect "two checks are two units" rc_is 0
if [ "$(cat "$DIR/units")" = 2 ]; then ok "two units were started"; else bad "units started: $(cat "$DIR/units" 2>/dev/null)"; fi
if has_text "$(cat "$DIR/ssh-2.args")" "mkdir -p /run/check-on-broadwell && cat > '/run/check-on-broadwell/check-a-check.sh'" &&
  has_text "$(cat "$DIR/ssh-4.args")" "mkdir -p /run/check-on-broadwell && cat > '/run/check-on-broadwell/check-b-check.sh'"; then
  ok "each unit's script is written under its own name (a dot stays a dot in a file name and a unit's name)"
else
  bad "the scripts' names: $(cat "$DIR"/ssh-*.args | grep -o "cat > .*")"
fi
body="$(cat "$DIR/ssh-2.stdin")"
body_first_line="$(printf '%s\n' "$body" | head -n 1)"
if [ "$body_first_line" = "set -u" ]; then ok "the unit's script starts without errexit, so a failed check reaches its own end"; else bad "the unit's script does not start with set -u"; fi
if has_text "$body" "export PATH=/run/current-system/sw/bin:/usr/local/bin:/usr/bin:/bin"; then ok "the unit's script sets the PATH of a unit"; else bad "the unit's script sets no PATH"; fi
if has_text "$body" "mkdir -p '/nix/var/nix/gcroots/check-on-broadwell/check-a-check'
ln -sfn '/nix/store/00000000000000000000000000000000-source' '/nix/var/nix/gcroots/check-on-broadwell/check-a-check/source'
ln -sfn '/nix/store/11111111111111111111111111111111-source' '/nix/var/nix/gcroots/check-on-broadwell/check-a-check/input-nixpkgs'
ln -sfn '/nix/store/22222222222222222222222222222222-source' '/nix/var/nix/gcroots/check-on-broadwell/check-a-check/input-dms-nixpkgs'"; then
  ok "the source and each input with a path are held by a root of this unit"
else
  bad "the roots are not as they should be:"
  show "$body"
fi
if lacks_text "$body" "a-follow"; then ok "an input that follows another has no path and no root"; else bad "a following input got a root"; fi
if has_text "$body" "nix build --no-link --print-out-paths --print-build-logs '/nix/store/00000000000000000000000000000000-source#checks.x86_64-linux.a-check'
|| rc=\$?
rm -rf '/nix/var/nix/gcroots/check-on-broadwell/check-a-check'
rm -- \"\$0\"
exit \"\$rc\""; then
  ok "the unit builds the check from the archived store path, and ends with its own roots and script removed"
else
  bad "the unit's build line or its end is not as it should be:"
  show "$body"
fi
if lacks_text "$body" "$flake" && lacks_text "$body" "/home/"; then ok "no scratch path is named there"; else bad "a scratch path is named in the unit's script"; fi
if has_text "$(cat "$DIR/ssh-3.args")" "systemd-run --collect --quiet --wait --pipe --unit='check-a-check' -p RuntimeMaxSec=14400 -p MemoryMax=6G '/run/current-system/sw/bin/bash' '/run/check-on-broadwell/check-a-check.sh'"; then
  ok "a waiting run starts the unit with a bounded time and memory, and streams"
else
  bad "the unit is not started as it should be: $(cat "$DIR/ssh-3.args")"
fi
run --timeout 60 a-check
if has_text "$(cat "$DIR/ssh-3.args")" "-p RuntimeMaxSec=60 "; then ok "--timeout bounds the unit"; else bad "the timeout does not reach the unit: $(cat "$DIR/ssh-3.args")"; fi

echo "--- what a failed check costs, and a dropped connection"
UNIT_EXIT_2=1 run a-check b-check
expect "one failed check fails the run" rc_is 1
expect "the first check is reported built" says "✓ a-check built on broadwell"
expect "the failed check is named with its code" says "✗ b-check failed on broadwell (exit code 1); its whole log again: ssh root@192.168.1.47 journalctl -u check-b-check"
expect "the count names both" says "--- 2 started on broadwell, 1 failed"
UNIT_EXIT_1=255 run a-check
expect "a connection that ends is a failure" rc_is 1
expect "the unit is said to run on" says "ssh exit code 255). The unit runs on there: ssh root@192.168.1.47 journalctl -u check-a-check -f"
WRITE_EXIT=255 run a-check
expect "a script that cannot be written starts nothing" rc_is 1
expect "the failed write is named" says "could not be reached to write /run/check-on-broadwell/check-a-check.sh; nothing was started for a-check"
[ -e "$DIR/units" ] || ok "no unit was started after a failed write" || bad "a unit was started after a failed write"

echo "--- detached"
run --detach a-check
expect "a detached run answers at once" rc_is 0
if has_text "$(cat "$DIR/ssh-3.args")" "systemd-run --collect --quiet --no-block --unit='check-a-check'"; then ok "a detached run starts the unit without waiting"; else
  bad "a detached run waits or does not start: $(cat "$DIR/ssh-3.args")"
fi
if lacks_text "$(cat "$DIR/ssh-3.args")" "--pipe"; then ok "a detached run streams nothing"; else bad "a detached run streams"; fi
expect "the follow command is given" says "follow its log:   ssh root@192.168.1.47 journalctl -u check-a-check -f"
UNIT_EXIT_1=1 run --detach a-check
expect "a detached unit that cannot be started fails the run" rc_is 1
expect "the unit that may still run is named" says "a unit named check-a-check may still run there: ssh root@192.168.1.47 journalctl -u check-a-check -n 5"

echo "--- the unit's script, run here with its paths moved"
# The script of the first unit of a waiting run, with the roots directory, the
# source path and the PATH line moved out of the laptop's world. A fake nix
# records whether the roots exist while the build runs.
scratch="$tmp/scratch"
mkdir -p "$scratch/bin"
cat >"$scratch/bin/nix" <<EOF
#!$(command -v bash)
printf 'nix %s\n' "\$*" >>"$scratch/calls"
if [ -d "$scratch/gcroots/check-a-check" ]; then
  echo "roots $(ls "$scratch/gcroots/check-a-check" | wc -l)" >"$scratch/roots-during"
  [ -L "$scratch/gcroots/check-a-check/source" ] && echo "source linked" >>"$scratch/roots-during"
else
  echo "no roots" >"$scratch/roots-during"
fi
exit "\${BODY_NIX_RC:-0}"
EOF
chmod +x "$scratch/bin/nix"
unit_run() {
  # unit_run <nix exit code>: the body of run 1's first unit, as a file.
  rm -f "$scratch/calls" "$scratch/roots-during"
  sed -e "s|^export PATH=.*|: PATH of the stand-in: $scratch/bin on the front; the real line is asserted above|" \
    -e "s|/nix/var/nix/gcroots/check-on-broadwell|$scratch/gcroots|g" \
    -e "s|/nix/store/00000000000000000000000000000000-source|$scratch/source|g" \
    "$tmp/calls-1.d/ssh-2.stdin" >"$scratch/unit.sh"
  BODY_NIX_RC=$1 PATH="$scratch/bin:$PATH" bash "$scratch/unit.sh" >"$scratch/out" 2>&1
  BODY_RC=$?
}
run a-check
unit_run 0
if [ "$BODY_RC" -eq 0 ]; then ok "a check that builds leaves the unit with 0"; else bad "a check that builds left the unit with $BODY_RC: $(cat "$scratch/out")"; fi
if [ "$(cat "$scratch/roots-during" 2>/dev/null | tr '\n' ' ')" = "roots 3 source linked " ]; then ok "the source and both inputs are held while the build runs"; else
  bad "the roots during the build: $(cat "$scratch/roots-during" 2>/dev/null | tr '\n' ' ')"
fi
if has_text "$(cat "$scratch/calls")" "nix build --no-link --print-out-paths --print-build-logs $scratch/source#checks.x86_64-linux.a-check"; then ok "the unit builds the named check"; else
  bad "the unit's build: $(cat "$scratch/calls" 2>/dev/null)"
fi
[ ! -e "$scratch/gcroots/check-a-check" ] && ok "the roots are gone after the build" || bad "the roots stay after the build"
[ ! -e "$scratch/unit.sh" ] && ok "the unit's script removed itself" || bad "the unit's script stays"
unit_run 1
if [ "$BODY_RC" -eq 1 ]; then ok "a failed build is the unit's exit code"; else bad "a failed build left the unit with $BODY_RC"; fi
[ ! -e "$scratch/gcroots/check-a-check" ] && ok "the roots are gone after a failed build too" || bad "the roots stay after a failed build"

echo "--- the app"
if [ -z "$app" ]; then
  echo "skip   the app: not given (app=<store path of the check-on-broadwell program>)"
else
  if [ -x "$app" ]; then ok "the app's program is executable"; else bad "the app's program is not executable: $app"; fi
  OUT="$("$app" --help 2>&1)"
  RC=$?
  if [ "$RC" -eq 0 ] && has_text "$OUT" "usage: nix run .#check-on-broadwell"; then ok "the shipped app answers --help"; else bad "the shipped app does not answer --help (exit $RC)"; fi
fi

echo "--- $pass passed, $failed failed"
[ "$failed" -eq 0 ]
