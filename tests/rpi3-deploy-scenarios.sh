#!/usr/bin/env bash
# scripts/rpi3-deploy.sh against a stand-in machine
# (tests/test-rpi3-deploy.nix). No network and no store is touched: `nix`,
# `nixos-rebuild` and `ssh` are fakes on PATH that record every call. The
# scripts the wrapper feeds a login run here, in the sandbox, with the Pi's
# tools standing in as exported functions: `dig` answers from a counter, so a
# resolver that stays silent for a while is a scenario and not a wait, and
# `sleep` moves the clock of the wait instead of the session's. What stays
# real is the wrapper's own logic: its parsing, what it refuses and before
# what, what it puts on the Pi's stdin, the order of its probe legs, and its
# exit code.
#
# Every line starts with ok or FAIL. The exit code is 0 only when nothing
# failed.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
deployScript="${deployScript:-$here/../scripts/rpi3-deploy.sh}"
app="${app:-}"
[ -f "$deployScript" ] || {
  echo "FAIL  the deploy script was not found beside this test ($here/../scripts); set deployScript"
  exit 1
}
tmp="$(mktemp -d)"
fake="$tmp/fake"
export HOME="$tmp/home"
export PATH="$fake:$PATH"
export TOPLEVEL=/nix/store/00000000000000000000000000000000-nixos-system-rpi3-dns
mkdir -p "$fake" "$HOME"

# The fakes. Each names itself in the record of calls, then answers.
cat >"$fake/nix" <<'FAKE'
#!/usr/bin/env bash
set -uo pipefail
printf 'nix %s\n' "$*" >> "$CALLS"
case "$*" in
"eval --raw "*"#nixosConfigurations.rpi3-dns.config.networking.local.piIP")
  printf '192.0.2.151\n'
  ;;
"eval --json "*"#nixosConfigurations.rpi3-dns --apply "*)
  [ "${LISTENER_EVAL_FAILS:-0}" = 1 ] && exit 1
  printf '{"ip":"192.0.2.151","http":80,"tls":443}\n'
  ;;
"eval --raw "*"#nixosConfigurations.rpi3-dns.config.system.build.toplevel")
  printf '%s\n' "$TOPLEVEL"
  ;;
*)
  echo "fake nix: unexpected call: $*" >&2
  exit 1
  ;;
esac
FAKE
cat >"$fake/nixos-rebuild" <<'FAKE'
#!/usr/bin/env bash
set -uo pipefail
printf 'nixos-rebuild %s\n' "$*" >> "$CALLS"
exit "${REBUILD_EXIT:-0}"
FAKE
cat >"$fake/ssh" <<'FAKE'
#!/usr/bin/env bash
set -uo pipefail
printf 'ssh' >> "$CALLS"
printf ' %s' "$@" >> "$CALLS"
printf '\n' >> "$CALLS"
[ "${UNREACHABLE:-0}" = 1 ] && exit 255
# Reached for the check, gone for every later login.
[ "${DROP_LATER:-0}" = 1 ] && [[ $* != *" true" ]] && exit 255
case "$*" in
*" true") exit 0 ;;
*" bash -s")
  # The script on stdin runs here as the Pi would run it. Its tools are
  # functions, so the script's own PATH line (directories the sandbox does
  # not have) cannot hide them; the text tools the sandbox has too keep
  # their real binaries, bound before that line is read.
  count="$(( $(cat "$STDIN/count" 2> /dev/null || echo 0) + 1 ))"
  echo "$count" > "$STDIN/count"
  cat > "$STDIN/$count"
  real_cat="$(command -v cat)"
  real_head="$(command -v head)"
  real_grep="$(command -v grep)"
  real_tr="$(command -v tr)"
  real_cut="$(command -v cut)"
  real_tail="$(command -v tail)"
  (
    systemctl() {
      printf 'systemctl %s\n' "$*" >> "$MACHINE"
      case "$*" in
      "is-active "*) printf 'active\n' ;;
      *" -p MemoryCurrent --value") printf '341794816\n' ;;
      *" -p NRestarts --value") printf '%s\n' "${DNSBLOCKD_RESTARTS:-0}" ;;
      "--failed"*) ;;
      *)
        echo "stand-in systemctl: unexpected call: $*" >&2
        return 1
        ;;
      esac
    }
    # dig +short ... <name> @127.0.0.1: home.lan answers nothing for the
    # first SILENT_DIGS calls, or for every call while DIG_SILENT_HOME is 1.
    dig() {
      local name="" argument seen
      for argument in "$@"; do
        case "$argument" in
        +* | @*) ;;
        *) name="$argument" ;;
        esac
      done
      case "$name" in
      home.lan)
        seen="$(( $(cat "$DIGS" 2> /dev/null || echo 0) + 1 ))"
        echo "$seen" > "$DIGS"
        if [ "${DIG_SILENT_HOME:-0}" = 1 ] || [ "$seen" -le "${SILENT_DIGS:-0}" ]; then
          printf 'dig home.lan silent\n' >> "$MACHINE"
          return 1
        fi
        printf 'dig home.lan answers\n' >> "$MACHINE"
        printf '192.0.2.150\n'
        ;;
      example.com)
        printf 'dig example.com answers\n' >> "$MACHINE"
        printf '203.0.113.10\n'
        ;;
      *)
        echo "stand-in dig: unexpected call: $*" >&2
        return 1
        ;;
      esac
    }
    timedatectl() {
      printf 'timedatectl %s\n' "$*" >> "$MACHINE"
      printf 'yes\n'
    }
    journalctl() {
      printf 'journalctl %s\n' "$*" >> "$MACHINE"
      printf 'dnsblockd stand-in journal line\n'
    }
    readlink() { printf '%s\n' "$TOPLEVEL"; }
    iptables() {
      printf 'iptables %s\n' "$*" >> "$MACHINE"
      [ "${PORTS_MISSING:-0}" = 1 ] && return 0
      printf -- '--dport 80 -j nixos-fw-accept\n--dport 443 -j nixos-fw-accept\n'
    }
    # The block page: the script's fetch is recorded, and answered or not.
    timeout() {
      printf 'block page fetch\n' >> "$MACHINE"
      [ "${BLOCK_PAGE_SILENT:-0}" = 1 ] && return 1
      printf 'HTTP/1.0 200 OK\n'
    }
    # The clock of the wait: each sleep is two seconds of the Pi's time, kept
    # exact however long the sandbox takes for the round.
    sleep() {
      FAKE_SLEEPS=$((${FAKE_SLEEPS:-0} + 1))
      SECONDS=$((began + 2 * FAKE_SLEEPS))
    }
    cat() { "$real_cat" "$@"; }
    head() { "$real_head" "$@"; }
    grep() {
      # The Pi's resolv.conf, where the sandbox has none.
      if [ "$*" = "^nameserver /etc/resolv.conf" ]; then
        printf 'nameserver 127.0.0.1\nnameserver 9.9.9.9\n'
        return 0
      fi
      "$real_grep" "$@"
    }
    tr() { "$real_tr" "$@"; }
    cut() { "$real_cut" "$@"; }
    tail() { "$real_tail" "$@"; }
    export real_cat real_head real_grep real_tr real_cut real_tail
    export -f systemctl dig timedatectl journalctl readlink iptables timeout sleep cat head grep tr cut tail
    bash -s < "$STDIN/$count"
  )
  exit $?
  ;;
*)
  echo "fake ssh: unexpected call: $*" >&2
  exit 1
  ;;
esac
FAKE
chmod +x "$fake"/*
# The build sandbox has no /usr/bin/env: each fake names the bash of here.
for program in nix nixos-rebuild ssh; do
  sed -i "1s|^#!/usr/bin/env bash\$|#!$(command -v bash)|" "$fake/$program"
done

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
runs=0
# run <args>: the script once, with a fresh record. Sets OUT, RC, CALLS
# (what the script called), STDIN (what it fed each login) and MACHINE (what
# the Pi's tools were asked).
run() {
  runs=$((runs + 1))
  export CALLS="$tmp/calls-$runs" STDIN="$tmp/stdin-$runs" MACHINE="$tmp/machine-$runs" DIGS="$tmp/digs-$runs"
  mkdir -p "$STDIN"
  OUT="$(bash "$deployScript" "$@" 2>&1)"
  RC=$?
}
count_lines() {
  if [ -f "$1" ]; then grep -c -- "$2" "$1" || true; else echo 0; fi
}
# expect <name> <kind> <text> [n]: a claim about the last run.
#   rc_is N | says T | lacks T | called T | uncalled T | count P N
expect() {
  local name=$1 kind=$2 text=$3 want=${4:-} got
  case "$kind" in
  rc_is)
    if [ "$RC" = "$text" ]; then ok "$name (exit $RC)"; else
      bad "$name: exit $RC, want $text"
      show "$OUT"
    fi
    ;;
  says) if has_text "$OUT" "$text"; then ok "$name"; else
    bad "$name: the output does not say: $text"
    show "$OUT"
  fi ;;
  lacks) if has_text "$OUT" "$text"; then bad "$name: the output says: $text"; else ok "$name"; fi ;;
  called) if has_text "$(cat "$CALLS" 2>/dev/null)" "$text"; then ok "$name"; else bad "$name: nothing was called with: $text"; fi ;;
  uncalled) if has_text "$(cat "$CALLS" 2>/dev/null)" "$text"; then bad "$name: something was called with: $text"; else ok "$name"; fi ;;
  count)
    got="$(count_lines "$CALLS" "$text")"
    if [ "$got" = "$want" ]; then ok "$name ($got)"; else bad "$name: $got times, want $want"; fi
    ;;
  *) bad "expect: unknown kind '$kind'" ;;
  esac
}
# expect_fed <name> <login N> <kind> <a> [b]: the same, about what the script
# put on the stdin of the Nth `bash -s` login.
#   starts <lines> <text>  the first LINES lines are TEXT (\n between them)
#   says <text>
expect_fed() {
  local name=$1 n=$2 kind=$3 a=${4:-} got fed
  if [ ! -f "$STDIN/$n" ]; then
    bad "$name: there was no login $n on stdin"
    return
  fi
  fed="$(cat "$STDIN/$n")"
  case "$kind" in
  starts)
    got="$(head -n "$a" "$STDIN/$n")"
    if [ "$got" = "$(printf '%b' "$5")" ]; then ok "$name"; else
      bad "$name: stdin starts with:"
      show "$got"
    fi
    ;;
  says) if has_text "$fed" "$a"; then ok "$name"; else bad "$name: stdin does not carry: $a"; fi ;;
  *) bad "expect_fed: unknown kind '$kind'" ;;
  esac
}
# expect_machine <name> <kind> <text> [n]: a claim about what the Pi's tools
# were asked in the last run.   says T | lacks T | count T N
expect_machine() {
  local name=$1 kind=$2 text=$3 want=${4:-} got
  case "$kind" in
  says) if [ -f "$MACHINE" ] && has_text "$(cat "$MACHINE")" "$text"; then ok "$name"; else bad "$name: the Pi was not asked: $text"; fi ;;
  lacks) if [ -f "$MACHINE" ] && has_text "$(cat "$MACHINE")" "$text"; then bad "$name: the Pi was asked: $text"; else ok "$name"; fi ;;
  count)
    got="$(count_lines "$MACHINE" "$text")"
    if [ "$got" = "$want" ]; then ok "$name ($got)"; else bad "$name: $got times, want $want"; fi
    ;;
  *) bad "expect_machine: unknown kind '$kind'" ;;
  esac
}
# expect_order <name> <text>...: in the Pi's record of the last run, each
# text first appears on a later line than the one before it.
expect_order() {
  local name=$1
  shift
  local previous=0 line text problem=""
  for text in "$@"; do
    line="$(grep -nF -- "$text" "$MACHINE" 2>/dev/null | head -n 1 | cut -d: -f1)"
    if [ -z "$line" ]; then
      problem="$problem"$'\n'"      '$text' is not in the record"
    elif [ "$line" -le "$previous" ]; then
      problem="$problem"$'\n'"      '$text' is at line $line, not after line $previous"
    fi
    [ -n "$line" ] && previous="$line"
  done
  if [ -z "$problem" ]; then
    ok "$name"
  else
    bad "$name:"
    echo "$problem"
    show "$(cat "$MACHINE" 2>/dev/null)"
  fi
}

echo "--- usage and parsing"
run --help
expect "help exits 0" rc_is 0
expect "help names the wait" says "RPI3_RESOLVER_WAIT"
expect "help names what exit code 3 means" says "the switch completed and the"
expect "help runs nothing" uncalled "nix "

run frobnicate
expect "an unknown action exits 1" rc_is 1
expect "an unknown action prints the usage" says "usage: nix run .#deploy-rpi3"
expect "an unknown action says nothing was deployed" says "nothing was deployed"
expect "an unknown action evaluates nothing" uncalled "nix "

echo "--- the machine"
UNREACHABLE=1 run switch
expect "an unreachable machine exits 1" rc_is 1
expect "an unreachable machine is named" says "cannot SSH to root@192.0.2.151"
expect "an unreachable machine deploys nothing" uncalled "nixos-rebuild "

run test
expect "a non-switch action exits 0" rc_is 0
expect "the address comes from the configuration" called "nix eval --raw .#nixosConfigurations.rpi3-dns.config.networking.local.piIP"
expect "it rebuilds with the action and the target" called "nixos-rebuild test --flake .#rpi3-dns --target-host root@192.0.2.151 --no-write-lock-file"
expect "it rebuilds exactly once" count "^nixos-rebuild " 1
expect "a non-switch action logs in for no probe" uncalled "bash -s"
expect "a non-switch action asks the Pi nothing" uncalled "ssh -o BatchMode=yes -o ConnectTimeout=10 root@192.0.2.151 bash -s"

RPI3_TARGET=lars@192.0.2.99 run test /some/flake
expect "RPI3_TARGET overrides the target" called "nixos-rebuild test --flake /some/flake#rpi3-dns --target-host lars@192.0.2.99 --no-write-lock-file"
expect "an overridden target needs no address from the configuration" uncalled "config.networking.local.piIP"

echo "--- switch, the resolver answers at once"
run switch
expect "a switch exits 0" rc_is 0
expect "it rebuilds with switch" called "nixos-rebuild switch --flake .#rpi3-dns --target-host root@192.0.2.151 --no-write-lock-file"
expect "it says the resolver answered at once" says "resolver ready 0 s later (home.lan answers 192.0.2.150)"
expect "it reads the resolver line" says "resolver       nameserver 127.0.0.1 nameserver 9.9.9.9"
expect "it reads the local answer" says "local answer   192.0.2.150"
expect "it reads the forward answer" says "forward answer 203.0.113.10"
expect "it reads NTP" says "ntp synced     yes"
expect "it reads the block ports" says "block ports    2 of 2 accepted by nixos-fw (80, 443)"
expect "it reads the block page" says "block page     HTTP/1.0 200 OK"
expect "it says nothing about a silent resolver" lacks "no answer to home.lan"
expect "it logs in twice, for the resolver and for the block page" count " bash -s" 2
expect_fed "the resolver login's stdin starts with the wait" 1 starts 1 "RESOLVER_WAIT=120"
# The text is compared as it is written for the Pi: nothing may expand here.
# shellcheck disable=SC2016
expect_fed "the resolver login carries the wait for home.lan" 1 says 'while [ "$RESOLVER_WAIT" -gt 0 ] && [ $((SECONDS - began)) -lt "$RESOLVER_WAIT" ]'
expect_fed "the resolver login carries the exit that names a silent resolver" 1 says '|| exit 3'
expect_fed "the block-page login's stdin starts with its three facts" 2 starts 3 "BLOCK_IP=192.0.2.151\nBLOCK_PORT=80\nBLOCK_TLS_PORT=443"
expect_order "the local answer is read after the resolver answered" "dig home.lan answers" "dig example.com answers" "block page fetch"
expect_machine "nothing was silent" count "dig home.lan silent" 0

echo "--- switch, the resolver loads its blocklists first"
SILENT_DIGS=5 run switch
expect "a slow resolver is no failure" rc_is 0
expect "it says how long the answer took" says "resolver ready 10 s later (home.lan answers 192.0.2.150)"
expect "it says it waited first" says "resolver wait  up to 120 s for an answer to home.lan @127.0.0.1"
expect "it read real answers after the wait" says "local answer   192.0.2.150"
expect_order "five silent asks, then the answer, then the other legs" "dig home.lan silent" "dig home.lan answers" "dig example.com answers" "timedatectl" "block page fetch"
expect_machine "exactly the first five asks were silent" count "dig home.lan silent" 5
expect_machine "the forward name was asked once" count "dig example.com answers" 1

echo "--- switch, the resolver stays silent"
DIG_SILENT_HOME=1 RPI3_RESOLVER_WAIT=20 run switch
expect "a silent resolver exits 3" rc_is 3
expect "the Pi's line names the wait and the unit" says "✗ resolver     no answer to home.lan @127.0.0.1 in 20 s: dnsblockd active, 0 restarts"
expect "the Pi's last lines are printed" says "dnsblockd stand-in journal line"
expect "the wrapper says the switch itself succeeded" says "nixos-rebuild exited 0, but the Pi's resolver answered nothing for 20 s after the switch"
expect "it names where to read next" says "read the dnsblockd journal on the Pi (docs/services/rpi3-dns.md)"
expect "the wait was the one asked for" called "ssh -o BatchMode=yes -o ConnectTimeout=10 root@192.0.2.151 bash -s"
expect_fed "the resolver login carried the short wait" 1 starts 1 "RESOLVER_WAIT=20"
expect_order "the last lines, then the DNS legs, then the block page" "journalctl" "dig example.com answers" "block page fetch"
expect_machine "the wait asked ten times, the local leg once more" count "dig home.lan silent" 11
expect "the block-page login still runs" count " bash -s" 2
expect "the block page is still read after the wait" says "block page     HTTP/1.0 200 OK"

DIG_SILENT_HOME=1 DNSBLOCKD_RESTARTS=2 RPI3_RESOLVER_WAIT=4 run switch
expect "a restart count other than zero is printed" says "dnsblockd active, 2 restarts"
expect "a short wait is kept" says "no answer to home.lan @127.0.0.1 in 4 s"

echo "--- the wait budget"
RPI3_RESOLVER_WAIT=6 run switch
expect "an overridden budget is no failure" rc_is 0
expect_fed "the budget overrides the 120 s" 1 starts 1 "RESOLVER_WAIT=6"

RPI3_RESOLVER_WAIT=abc run switch
expect "a budget that is no number exits 1" rc_is 1
expect "it is named" says "RPI3_RESOLVER_WAIT must be a whole number of seconds, not 'abc'"
expect "it says the switch itself completed" says "the switch itself completed; the probe did not run"
expect "no login is made for the probe" count " bash -s" 0

DIG_SILENT_HOME=1 RPI3_RESOLVER_WAIT=0 run switch
expect "a budget of 0 skips the wait and the verdict" rc_is 0
expect "it says it did not wait" says "resolver ready not waited for (RPI3_RESOLVER_WAIT=0)"
expect "it does not blame a silent resolver it did not wait for" lacks "no answer to home.lan"
expect_machine "only the local leg asked" count "dig home.lan silent" 1

echo "--- a failed switch"
REBUILD_EXIT=100 run switch
expect "a failed switch exits with nixos-rebuild's code" rc_is 100
expect "a failed switch runs the triage" says "--- triage: nixos-rebuild exited with code 100"
expect "the triage names the expected system" says "expected  $TOPLEVEL"
expect "the triage names the running system" says "running   $TOPLEVEL"
expect "the triage compares them" says "system    the running system is the expected one"
expect "the failed switch logs in once, for the triage" count " bash -s" 1
expect_fed "the triage's stdin starts with the expected system" 1 starts 1 "EXPECTED='$TOPLEVEL'"
expect_machine "no probe ran after the failed switch" lacks "dig home.lan"
expect "no resolver verdict after the failed switch" lacks "resolver ready"

echo "--- the block-page listener"
LISTENER_EVAL_FAILS=1 run switch
expect "a listener that does not evaluate is skipped, not failed" rc_is 0
expect "it is named" says "✗ block-page probe skipped: the listener's address and ports did not evaluate"
expect "only the resolver login was made" count " bash -s" 1

PORTS_MISSING=1 run switch
expect "missing firewall ports are counted" says "block ports    0 of 2 accepted by nixos-fw (80, 443)"

BLOCK_PAGE_SILENT=1 run switch
expect "a block page that does not answer is named" says "block page     no answer on 192.0.2.151:80"

echo "--- the machine is gone after the switch"
DROP_LATER=1 run switch
expect "a probe that could not run is named" says "✗ the post-switch probe could not run; check the Pi by hand"
expect "it does not blame the resolver" lacks "answered nothing"

echo "--- the app"
if [ -z "$app" ]; then
  echo "skip   the app: not given (app=<store path of the deploy-rpi3 program>)"
else
  if [ -x "$app" ]; then ok "the app's program is executable"; else bad "the app's program is not executable: $app"; fi
  OUT="$("$app" --help 2>&1)"
  RC=$?
  if [ "$RC" -eq 0 ] && has_text "$OUT" "RPI3_RESOLVER_WAIT"; then ok "the shipped wrapper answers --help with the wait"; else bad "the shipped wrapper does not answer --help with the wait (exit $RC)"; fi
  OUT="$("$app" frobnicate 2>&1)"
  RC=$?
  if [ "$RC" -eq 1 ] && has_text "$OUT" "nothing was deployed"; then ok "the shipped wrapper refuses an unknown action"; else bad "the shipped wrapper does not refuse an unknown action (exit $RC)"; fi
fi

echo "--- $pass passed, $failed failed"
[ "$failed" -eq 0 ]
