#!/usr/bin/env bash
# Fixture selftest for scripts/lib/polkit-agent.sh: the verdict the polkit
# collector, deploy.sh's heal and the post-deploy battery read for "is an
# authentication agent there for the graphical session".
#
# The probe it replaces looked for an owner of the session-bus name
# org.freedesktop.PolicyKit1.AuthenticationAgent. libpolkit-agent registers
# the agent's listener object on its SYSTEM bus connection and never takes
# that name, so the old leg could not pass: 19 FAIL, 3 SKIP, 0 PASS in the
# retained deploy logs (2026-11-23 to 2026-12-16), through a night in which
# the agent was registered (pkcheck waited on the desktop session's agent
# while the same request for an agent-less session answered "no agent is
# available" at once). The verdict now reads the agent unit this tree
# declares (the contract file /etc/systemnix/polkit-agent-unit).
#
# Legs:
#   1 session active, agent unit active            → owned
#   2 agent unit inactive                          → unowned (unit, rc named)
#   3 agent unit not in the user manager (rc 4)   → unowned
#   4 no graphical session                         → no-session (unit never asked)
#   5 user manager unreachable (rc 1)              → error
#   6 contract file missing                        → undeclared
#   7 contract file empty                          → undeclared
#   8 contract names a path, not a unit            → undeclared
#   9 a failure signature on line 2, journal clean → owned
#  10 a failure signature on line 2, journal hit   → unowned (signature named)
#  11 every verdict returns 0 under errexit
#  12 the runtime dir argument reaches systemctl
#  13 the lib names the contract path the module writes
#
# Usage: bash scripts/test-polkit-agent.sh. Exit 0 only when every leg lands
# its expected verdict. Wired as checks.<system>.polkit-agent-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/polkit-agent.sh disable=SC1091
source "$here/lib/polkit-agent.sh"

pass=0
fail=0
ok() {
  pass=$((pass + 1))
  printf 'PASS: %s\n' "$*"
}
bad() {
  fail=$((fail + 1))
  printf 'FAIL: %s\n' "$*"
}

scratch="$(mktemp -d)"
printf 'polkit-gnome.service\n' >"$scratch/leg11"
trap 'rm -rf -- "$scratch"' EXIT

STUB_SESSION=active
STUB_UNIT=active
STUB_JOURNAL=""
STUB_UNIT_ASKED=0
STUB_RUNTIME_FILE="$scratch/seen-runtime"

systemctl() {
  case "$*" in
    *" is-active graphical-session.target")
      # Written to a file: the lib calls this inside a substitution.
      printf '%s' "${XDG_RUNTIME_DIR:-}" >"$STUB_RUNTIME_FILE"
      case "$STUB_SESSION" in
        active) echo active; return 0 ;;
        inactive) echo inactive; return 3 ;;
        *)
          echo "Failed to connect to user scope bus via local transport: No such file or directory" >&2
          return 1
          ;;
      esac
      ;;
    "--user is-active polkit-gnome.service" | "--user is-active dms.service")
      STUB_UNIT_ASKED=$((STUB_UNIT_ASKED + 1))
      case "$STUB_UNIT" in
        active) echo active; return 0 ;;
        inactive) echo inactive; return 3 ;;
        missing) echo inactive; return 4 ;;
        *) return 1 ;;
      esac
      ;;
    "--user show polkit-gnome.service -p ExecMainStartTimestamp --value" | "--user show dms.service -p ExecMainStartTimestamp --value")
      echo "Wed 2026-12-16 22:30:41 CET"
      return 0
      ;;
    *)
      echo "systemctl stub: unexpected call: $*" >&2
      return 99
      ;;
  esac
}

journalctl() {
  # The journal read of a registered unit: prints what the leg planted.
  printf '%s\n' "$STUB_JOURNAL"
  return 0
}

leg_n=0
# leg <name> <expected word> <contract text or '' for no file> <session> <unit> <journal>
leg() {
  local name="$1" expect="$2" contract="$3" session="$4" unit="$5" journal="$6"
  local file got
  leg_n=$((leg_n + 1))
  file="$scratch/contract-$leg_n"
  STUB_SESSION="$session"
  STUB_UNIT="$unit"
  STUB_JOURNAL="$journal"
  STUB_UNIT_ASKED=0
  if [ -n "$contract" ]; then
    printf '%s' "$contract" >"$file"
    # Called in this shell, not in a substitution: the verdict's globals and
    # the stubs' counters must reach the assertions.
    POLKIT_AGENT_CONTRACT="$file" polkit_agent_state /run/user/4242 >"$scratch/out"
  else
    POLKIT_AGENT_CONTRACT="$scratch/absent" polkit_agent_state /run/user/4242 >"$scratch/out"
  fi
  got="$(cat "$scratch/out")"
  if [ "$got" = "$expect" ]; then
    ok "$name → $got"
  else
    bad "$name → got '$got', expected '$expect'"
  fi
}

leg "1 session active, agent unit active" owned $'polkit-gnome.service\n' active active ""
leg "2 agent unit inactive" unowned $'polkit-gnome.service\n' active inactive ""
leg "3 agent unit not in the user manager" unowned $'polkit-gnome.service\n' active missing ""
leg "4 no graphical session" no-session $'polkit-gnome.service\n' inactive active ""
if [ "$STUB_UNIT_ASKED" -eq 0 ]; then
  ok "4 no session: the agent unit was never asked"
else
  bad "4 no session: the agent unit was asked ($STUB_UNIT_ASKED)"
fi
leg "5 user manager unreachable" error $'polkit-gnome.service\n' unreachable active ""
leg "6 contract file missing" undeclared '' active active ""
: >"$scratch/empty"
STUB_SESSION=active
STUB_UNIT=active
POLKIT_AGENT_CONTRACT="$scratch/empty" polkit_agent_state /run/user/4242 >"$scratch/out"
got="$(cat "$scratch/out")"
[ "$got" = undeclared ] && ok "7 contract file empty → $got" || bad "7 contract file empty → got '$got'"
leg "8 contract names a path, not a unit" undeclared $'../etc/passwd\n' active active ""

POLKIT_AGENT_UNIT=""
POLKIT_AGENT_DETAIL=""
POLKIT_AGENT_CONTRACT="$scratch/leg9"
printf 'dms.service\nfailed to register listener\n' >"$scratch/leg9"
STUB_SESSION=active
STUB_UNIT=active
STUB_JOURNAL="some other line"
polkit_agent_state /run/user/4242 >"$scratch/out"
got="$(cat "$scratch/out")"
[ "$got" = owned ] && ok "9 a failure signature on line 2, journal clean → $got" || bad "9 journal clean → got '$got'"
[ "$POLKIT_AGENT_UNIT" = dms.service ] && ok "9 owned: the unit is named for the message" || bad "9 owned: unit '$POLKIT_AGENT_UNIT'"
STUB_JOURNAL="qml: failed to register listener: already exists"
polkit_agent_state /run/user/4242 >"$scratch/out"
got="$(cat "$scratch/out")"
[ "$got" = unowned ] && ok "10 a failure signature on line 2, journal hit → $got" || bad "10 journal hit → got '$got'"
case "$POLKIT_AGENT_DETAIL" in
  *"failed to register listener"*) ok "10 unowned: the signature is named" ;;
  *) bad "10 unowned: detail '$POLKIT_AGENT_DETAIL' names no signature" ;;
esac

POLKIT_AGENT_CONTRACT="$scratch/leg2b"
printf 'polkit-gnome.service\n' >"$scratch/leg2b"
STUB_SESSION=active
STUB_UNIT=inactive
polkit_agent_state /run/user/4242 >"$scratch/out"
got="$(cat "$scratch/out")"
[ "$got" = unowned ] && ok "2b unowned with an inactive unit → $got" || bad "2b inactive unit → got '$got'"
case "$POLKIT_AGENT_DETAIL" in
  "polkit-gnome.service inactive (rc 3)") ok "2b unowned: detail '$POLKIT_AGENT_DETAIL'" ;;
  *) bad "2b unowned: detail '$POLKIT_AGENT_DETAIL'" ;;
esac

# 11 errexit: no verdict may end the caller.
out="$(
  set -euo pipefail
  for session in active inactive unreachable; do
    STUB_SESSION="$session"
    POLKIT_AGENT_CONTRACT="$scratch/absent" polkit_agent_state /run/user/4242 >/dev/null
    POLKIT_AGENT_CONTRACT="$scratch/leg11" polkit_agent_state /run/user/4242 >/dev/null
  done
  printf 'continued'
)" || out=""
[ "$out" = continued ] || bad "11 errexit: a verdict aborted the caller (out='$out')"
[ "$out" = continued ] && ok "11 errexit: every verdict returns 0"

# 12 the runtime dir argument is what the probes carry.
STUB_SESSION=active
STUB_UNIT=active
printf 'polkit-gnome.service\n' >"$scratch/leg12"
POLKIT_AGENT_CONTRACT="$scratch/leg12" polkit_agent_state /run/user/4242 >/dev/null
seen="$(cat "$STUB_RUNTIME_FILE")"
[ "$seen" = /run/user/4242 ] && ok "12 the runtime dir argument reaches systemctl" || bad "12 systemctl saw runtime '$seen'"

# 13 the default contract path is the file the module writes.
if grep -q 'POLKIT_AGENT_CONTRACT:-/etc/systemnix/polkit-agent-unit' "$here/lib/polkit-agent.sh"; then
  ok "13 the lib defaults to /etc/systemnix/polkit-agent-unit"
else
  bad "13 the lib's default contract path drifted from the module's file"
fi
if grep -q 'systemnix/polkit-agent-unit' "$here/../modules/nixos/desktop/niri-config.nix"; then
  ok "13 the module writes /etc/systemnix/polkit-agent-unit"
else
  bad "13 niri-config.nix no longer writes the contract file"
fi

printf '=== polkit-agent-selftest: %s passed, %s failed ===\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
