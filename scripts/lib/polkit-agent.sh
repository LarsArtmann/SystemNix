#!/usr/bin/env bash
# polkit-agent.sh: is an authentication agent there for a graphical session?
#
# polkitd reaches an agent through the listener object that libpolkit-agent
# registers on the agent's SYSTEM bus connection (polkit 127,
# src/polkitagent/polkitagentlistener.c:220 and :327). That library takes no
# session-bus name: `org.freedesktop.PolicyKit1.AuthenticationAgent` is the
# INTERFACE of the object, and no agent built on libpolkit-agent (polkit-gnome,
# DMS's Quickshell.Services.Polkit) ever owns it as a bus name. The probe that
# looked for an owner of that name (the post-deploy battery since 2026-11-23,
# the gatus check "Polkit Agent Slot" since 2026-10-04) could therefore not
# pass: 19 FAIL, 3 SKIP and 0 PASS in the retained deploy logs, through days in
# which the agent was registered. Another connection cannot introspect the
# object either (a GDBus connection answers "Sender is not authorized to send
# message").
#
# So the verdict comes from the one thing that cannot lie about this tree's
# agent: its unit. /etc/systemnix/polkit-agent-unit (written next to the
# collector in modules/nixos/desktop/niri-config.nix) names on line 1 the
# user-manager unit of the host's agent and, on an optional line 2, a journal
# signature that means its registration failed. polkit-gnome reaches its main
# loop only after polkit_agent_listener_register succeeds and exits otherwise,
# so an active unit is a registered agent. A program that stays up after a
# failed registration names its failure signature on line 2.
#
# polkit_agent_state <runtime-dir>
#   Called in the caller's shell (its globals are the answer), prints nothing
#   and returns 0. POLKIT_AGENT_STATE is one of:
#     no-session    no graphical session on that runtime dir (no agent is due)
#     undeclared    the contract file is missing or names no unit
#     owned         the agent unit is active and its journal carries no failure
#     unowned       the agent unit is not active, or its journal carries one
#     error         the user manager could not be asked
#   POLKIT_AGENT_UNIT and POLKIT_AGENT_DETAIL carry the unit and the detail.
#
# Consumers: the polkit-agent-metrics collector (the same text, concatenated
# into a writeShellApplication), deploy.sh's polkit_agent_heal and the
# post-deploy battery's desktop leg. Fixture legs: scripts/test-polkit-agent.sh.

polkit_agent_state() {
  local runtime="$1"
  local contract="${POLKIT_AGENT_CONTRACT:-/etc/systemnix/polkit-agent-unit}"
  local unit signature since hits rc detail
  # shellcheck disable=SC2034  # the three are the answer for the caller
  POLKIT_AGENT_STATE=""
  # shellcheck disable=SC2034  # the three are the answer for the caller
  POLKIT_AGENT_UNIT=""
  # shellcheck disable=SC2034  # the three are the answer for the caller
  POLKIT_AGENT_DETAIL=""
  rc=0
  detail="$(XDG_RUNTIME_DIR="$runtime" systemctl --user is-active graphical-session.target 2>/dev/null)" || rc=$?
  case "$rc" in
    0) ;;
    3)
      POLKIT_AGENT_STATE=no-session
      return 0
      ;;
    *)
      POLKIT_AGENT_DETAIL="graphical-session.target unreadable (${detail:-no answer}, rc $rc)"
      POLKIT_AGENT_STATE=error
      return 0
      ;;
  esac
  if [ ! -r "$contract" ]; then
    POLKIT_AGENT_STATE=undeclared
    return 0
  fi
  unit="$(sed -n '1p' "$contract" 2>/dev/null || true)"
  case "$unit" in
    '' | *[![:alnum:]_.@-]*)
      POLKIT_AGENT_STATE=undeclared
      return 0
      ;;
  esac
  # shellcheck disable=SC2034  # the three are the answer for the caller
  POLKIT_AGENT_UNIT="$unit"
  rc=0
  detail="$(XDG_RUNTIME_DIR="$runtime" systemctl --user is-active "$unit" 2>/dev/null)" || rc=$?
  if [ "$rc" -ne 0 ]; then
    POLKIT_AGENT_DETAIL="$unit ${detail:-unreadable} (rc $rc)"
    POLKIT_AGENT_STATE=unowned
    return 0
  fi
  signature="$(sed -n '2p' "$contract" 2>/dev/null || true)"
  if [ -n "$signature" ]; then
    since="$(XDG_RUNTIME_DIR="$runtime" systemctl --user show "$unit" -p ExecMainStartTimestamp --value 2>/dev/null || true)"
    if [ -n "$since" ]; then
      # grep -c reads to EOF (grep -q under pipefail can turn a match into a
      # miss), and the capture carries its own guard.
      hits="$(journalctl --user -u "$unit" --since "$since" --no-pager 2>/dev/null | grep -cF -- "$signature" || true)"
      if [ "${hits:-0}" -gt 0 ]; then
        # shellcheck disable=SC2034  # the three are the answer for the caller
        POLKIT_AGENT_DETAIL="$unit active, but its journal since $since carries: $signature"
        POLKIT_AGENT_STATE=unowned
        return 0
      fi
    fi
  fi
  # shellcheck disable=SC2034  # the three are the answer for the caller
  POLKIT_AGENT_STATE=owned
}
