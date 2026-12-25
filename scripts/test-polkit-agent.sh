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
#   2 agent unit inactive                          → unowned (detail names unit, rc)
#   3 agent unit not in the user manager (rc 4)   → unowned
#   4 no graphical session                         → no-session (unit never asked)
#   5 user manager unreachable (rc 1)              → error
#   6 contract file missing                        → undeclared
#   7 contract file empty                          → undeclared
#   8 contract names a path, not a unit            → undeclared
#   9 a failure signature on line 2, journal clean → owned (unit named)
#  10 a failure signature on line 2, journal hit   → unowned (signature named)
#  11 every verdict returns 0 under errexit, in a substitution too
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
    active)
      echo active
      return 0
      ;;
    inactive)
      echo inactive
      return 3
      ;;
    *)
      echo "Failed to connect to user scope bus via local transport: No such file or directory" >&2
      return 1
      ;;
    esac
    ;;
  "--user is-active polkit-gnome.service" | "--user is-active dms.service")
    STUB_UNIT_ASKED=$((STUB_UNIT_ASKED + 1))
    case "$STUB_UNIT" in
    active)
      echo active
      return 0
      ;;
    inactive)
      echo inactive
      return 3
      ;;
    missing)
      echo inactive
      return 4
      ;;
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
  local file
  leg_n=$((leg_n + 1))
  file="$scratch/contract-$leg_n"
  STUB_SESSION="$session"
  STUB_UNIT="$unit"
  STUB_JOURNAL="$journal"
  STUB_UNIT_ASKED=0
  if [ -n "$contract" ]; then
    printf '%s' "$contract" >"$file"
  else
    file="$scratch/absent-$leg_n"
  fi
  # Called in this shell: the answer is the function's globals.
  POLKIT_AGENT_CONTRACT="$file" polkit_agent_state /run/user/4242
  if [ "$POLKIT_AGENT_STATE" = "$expect" ]; then
    ok "$name → $POLKIT_AGENT_STATE"
  else
    bad "$name → got '$POLKIT_AGENT_STATE', expected '$expect'"
  fi
}

leg "1 session active, agent unit active" owned $'polkit-gnome.service\n' active active ""
leg "2 agent unit inactive" unowned $'polkit-gnome.service\n' active inactive ""
if [ "$POLKIT_AGENT_DETAIL" = "polkit-gnome.service inactive (rc 3)" ]; then
  ok "2 unowned: detail '$POLKIT_AGENT_DETAIL'"
else
  bad "2 unowned: detail '$POLKIT_AGENT_DETAIL'"
fi
leg "3 agent unit not in the user manager" unowned $'polkit-gnome.service\n' active missing ""
leg "4 no graphical session" no-session $'polkit-gnome.service\n' inactive active ""
if [ "$STUB_UNIT_ASKED" -eq 0 ]; then
  ok "4 no session: the agent unit was never asked"
else
  bad "4 no session: the agent unit was asked ($STUB_UNIT_ASKED)"
fi
leg "5 user manager unreachable" error $'polkit-gnome.service\n' unreachable active ""
case "$POLKIT_AGENT_DETAIL" in
*"rc 1"*) ok "5 error: detail '$POLKIT_AGENT_DETAIL'" ;;
*) bad "5 error: detail '$POLKIT_AGENT_DETAIL' names no exit" ;;
esac
leg "6 contract file missing" undeclared '' active active ""

: >"$scratch/empty"
POLKIT_AGENT_CONTRACT="$scratch/empty" polkit_agent_state /run/user/4242
if [ "$POLKIT_AGENT_STATE" = undeclared ]; then
  ok "7 contract file empty → $POLKIT_AGENT_STATE"
else
  bad "7 contract file empty → got '$POLKIT_AGENT_STATE'"
fi
leg "8 contract names a path, not a unit" undeclared $'../etc/passwd\n' active active ""

printf 'dms.service\nfailed to register listener\n' >"$scratch/leg9"
STUB_SESSION=active
STUB_UNIT=active
STUB_JOURNAL="some other line"
POLKIT_AGENT_CONTRACT="$scratch/leg9" polkit_agent_state /run/user/4242
if [ "$POLKIT_AGENT_STATE" = owned ]; then
  ok "9 a failure signature on line 2, journal clean → $POLKIT_AGENT_STATE"
else
  bad "9 journal clean → got '$POLKIT_AGENT_STATE'"
fi
if [ "$POLKIT_AGENT_UNIT" = dms.service ]; then
  ok "9 owned: the unit is named for the message"
else
  bad "9 owned: unit '$POLKIT_AGENT_UNIT'"
fi
STUB_JOURNAL="qml: failed to register listener: already exists"
POLKIT_AGENT_CONTRACT="$scratch/leg9" polkit_agent_state /run/user/4242
if [ "$POLKIT_AGENT_STATE" = unowned ]; then
  ok "10 a failure signature on line 2, journal hit → $POLKIT_AGENT_STATE"
else
  bad "10 journal hit → got '$POLKIT_AGENT_STATE'"
fi
case "$POLKIT_AGENT_DETAIL" in
*"failed to register listener"*) ok "10 unowned: the signature is named" ;;
*) bad "10 unowned: detail '$POLKIT_AGENT_DETAIL' names no signature" ;;
esac

# 11 errexit: no verdict may end the caller, in a shell or in a substitution.
out="$(
  set -euo pipefail
  for session in active inactive unreachable; do
    STUB_SESSION="$session"
    POLKIT_AGENT_CONTRACT="$scratch/absent-6" polkit_agent_state /run/user/4242
    [ -n "$POLKIT_AGENT_STATE" ]
    state="$(
      POLKIT_AGENT_CONTRACT="$scratch/leg9" polkit_agent_state /run/user/4242
      printf '%s' "$POLKIT_AGENT_STATE"
    )"
    [ -n "$state" ]
  done
  printf 'continued'
)" || out=""
if [ "$out" = continued ]; then
  ok "11 errexit: every verdict returns 0, also inside a substitution"
else
  bad "11 errexit: a verdict aborted the caller (out='$out')"
fi

# 12 the runtime dir argument is what the probes carry.
STUB_SESSION=active
STUB_UNIT=active
POLKIT_AGENT_CONTRACT="$scratch/leg9" polkit_agent_state /run/user/4242
seen="$(cat "$STUB_RUNTIME_FILE")"
if [ "$seen" = /run/user/4242 ]; then
  ok "12 the runtime dir argument reaches systemctl"
else
  bad "12 systemctl saw runtime '$seen'"
fi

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

[ "$fail" -eq 0 ]

# 14 deploy.sh's polkit_agent_heal rules by the same verdict and leaves a
# healthy polkitd alone: its first version read the bus name and restarted
# polkitd at every deploy with a desktop (2026-12-16 22:30). The function is
# extracted verbatim and run with stubs for sudo and systemctl; its loop
# walks the real /run/user, so the session legs pin where a session bus is.
DEPLOY="$here/deploy.sh"
if [ -r "$DEPLOY" ] && grep -q '^polkit_agent_heal() {$' "$DEPLOY"; then
  mkdir -p "$scratch/h/scripts/lib"
  cp "$here/lib/polkit-agent.sh" "$scratch/h/scripts/lib/polkit-agent.sh"
  sed -n '/^polkit_agent_heal() {$/,/^}$/p' "$DEPLOY" >"$scratch/h/heal-fn.sh"
  printf 'polkit-gnome.service\n' >"$scratch/h/declared"
  : >"$scratch/h/empty"
  (
    cd "$scratch/h" || exit 9
    # shellcheck source=/dev/null disable=SC1091
    source "$scratch/h/heal-fn.sh"
    # shellcheck disable=SC2329  # invoked by the sourced heal
    sudo() {
      echo "SUDO $*" >>"$scratch/h/calls"
      return 0
    }
    # shellcheck disable=SC2329  # invoked by the sourced heal and the lib
    systemctl() {
      case "$*" in
      *" is-active graphical-session.target")
        if [ "$H_SESSION" = active ]; then
          echo active
          return 0
        fi
        echo inactive
        return 3
        ;;
      *"--user is-active polkit-gnome.service")
        if [ "$H_UNIT" = flip ] && grep -q 'RESTART' "$scratch/h/calls" 2>/dev/null; then
          echo active
          return 0
        fi
        case "$H_UNIT" in active)
          echo active
          return 0
          ;;
        *)
          echo inactive
          return 3
          ;;
        esac
        ;;
      *"--user restart polkit-gnome.service")
        echo "RESTART $*" >>"$scratch/h/calls"
        return 0
        ;;
      *)
        echo "unexpected systemctl call: $*" >&2
        return 99
        ;;
      esac
    }
    heal_run() { # heal_run <name> <session> <unit> <contract>
      : >"$scratch/h/calls"
      H_SESSION="$2" H_UNIT="$3" POLKIT_AGENT_CONTRACT="$4" polkit_agent_heal >"$scratch/h/$1.out" 2>&1
      cat "$scratch/h/calls" >>"$scratch/h/$1.out"
    }
    heal_run a active active "$scratch/h/declared"
    heal_run b active flip "$scratch/h/declared"
    heal_run c active active "$scratch/h/empty"
    heal_run d inactive active "$scratch/h/declared"
  ) >"$scratch/h/harness.out" 2>&1
  if grep -q 'no graphical session, nothing to heal' "$scratch/h/d.out" && [ ! -s "$scratch/h/harness.out" ]; then
    ok "14 the heal is a no-op without a graphical session"
  else
    bad "14 the heal without a session: $(tr '\n' '|' "$scratch/h/harness.out" <"$scratch/h/d.out")"
  fi
  if [ ! -S "/run/user/$(id -u)/bus" ]; then
    ok "14 the heal's session legs need a session bus (skipped here: none)"
  else
    if grep -q '✓ Polkit agent registered (uid .*: polkit-gnome.service active)' "$scratch/h/a.out" && ! grep -q 'SUDO\|RESTART' "$scratch/h/a.out"; then
      ok "14 the heal: a registered agent leaves polkitd alone"
    else
      bad "14 the heal, registered: $(tr '\n' '|' <"$scratch/h/a.out")"
    fi
    if grep -q '⚠ Polkit agent not running on uid .* (polkit-gnome.service inactive (rc 3))' "$scratch/h/b.out" &&
      grep -q '✓ Polkit agent healed (uid .*: polkit-gnome.service active)' "$scratch/h/b.out" &&
      [ "$(grep -c 'SUDO systemctl restart polkit.service' "$scratch/h/b.out")" -eq 1 ] &&
      [ "$(grep -c 'RESTART' "$scratch/h/b.out")" -eq 1 ]; then
      ok "14 the heal: a down agent unit gets one polkitd restart and one agent restart, then reads owned"
    else
      bad "14 the heal, down unit: $(tr '\n' '|' <"$scratch/h/b.out")"
    fi
    if grep -q '⚠ Polkit agent: uid .* names no unit' "$scratch/h/c.out" && ! grep -q 'SUDO\|RESTART' "$scratch/h/c.out"; then
      ok "14 the heal: an undeclared agent warns and restarts nothing"
    else
      bad "14 the heal, undeclared: $(tr '\n' '|' <"$scratch/h/c.out")"
    fi
  fi
else
  bad "14 deploy.sh's polkit_agent_heal was not found beside the scripts"
fi

printf '=== polkit-agent-selftest: %s passed, %s failed ===\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
