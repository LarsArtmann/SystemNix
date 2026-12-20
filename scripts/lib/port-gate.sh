#!/usr/bin/env bash
# The port gate of the pre-deploy battery (§9 of scripts/pre-deploy-check.sh):
# every TCP port the to-be-deployed configuration registers for a service
# that runs here must be free, or be held by a unit that a configuration
# declares. The §2 eval of that battery emits the port list (services that
# are enabled here and carry a port); this lib reads the live listeners and
# names anything else that holds one of those ports.
#
# Why: paperless-facts registered 8124 on 2026-12-19 and first activated at
# 23:39, but another session's trial (a transient user unit,
# tv-dashboard-trial.service) was already listening there. The daemon died
# on "bind: address already in use" into start-limit-hit, its vHost answered
# the trial's 404s and its sync failed, and nothing looked before the
# switch: §9 was a SearXNG-only check whose two evals returned nothing.
#
# Rule. A listener is fine when its holding process belongs to a unit that
# has a unit file (/etc/systemd/system, or the user's systemd/user
# directories, or the template of an instance), or to a socket unit that
# listens on that port. Anything else fails the gate: a transient unit
# (systemd-run, a trial), a login session, a process without a unit. Such a
# holder is not part of any generation, so the service cannot take its port
# after the switch. PREDEPLOY_PORT_GATE_ALLOW (space-separated holder
# names) accepts one deliberately.
#
# Attribution. An unprivileged read sees the owner of the caller's own
# sockets alone; when a listener's owner is missing and a passwordless
# elevation answers, the read is repeated under it. Without it such a
# listener is a WARN that names the command to read it (never a PASS).
#
# TCP only (ss -ltn): a UDP port of the registry reads as free.
# Fixture test: scripts/test-pre-deploy-port-gate.sh. Override points the
# test uses, all optional: PORT_GATE_SS_CMD, PORT_GATE_SUDO,
# PORT_GATE_PROC_ROOT, PORT_GATE_UNIT_ROOT, PORT_GATE_SOCKETS,
# PORT_GATE_ALLOW.

PORT_GATE_SUDO_STATE=""

# port_gate_sudo_ok - exit 0 when a passwordless elevation answers (read
# once per run).
port_gate_sudo_ok() {
  if [ -z "$PORT_GATE_SUDO_STATE" ]; then
    local how="${PORT_GATE_SUDO-sudo -n --}"
    if [ -n "$how" ] && $how true 2>/dev/null; then
      PORT_GATE_SUDO_STATE=yes
    else
      PORT_GATE_SUDO_STATE=no
    fi
  fi
  [ "$PORT_GATE_SUDO_STATE" = yes ]
}

# port_gate_listeners <port> - the `ss -ltnpH` line of every listener.
port_gate_listeners() {
  local port="$1" out hidden
  out="$(${PORT_GATE_SS_CMD:-ss -ltnpH} "sport = :$port" 2>/dev/null)" || true
  if [ -n "$out" ]; then
    # A count to end of input, not `| grep -q`: under pipefail an early
    # exit of grep turns a present line into a miss.
    hidden="$(printf '%s\n' "$out" | grep -cv 'pid=' || true)"
    if [ "$hidden" -gt 0 ] && port_gate_sudo_ok; then
      # shellcheck disable=SC2086
      out="$(${PORT_GATE_SUDO-sudo -n --} ss -ltnpH "sport = :$port" 2>/dev/null)" || true
    fi
  fi
  printf '%s\n' "$out"
}

port_gate_uid() {
  awk '/^Uid:/ { print $2; exit }' "${PORT_GATE_PROC_ROOT:-}/proc/$1/status" 2>/dev/null || true
}

# port_gate_unit <pid> - the unit (or scope) the process runs in, from its
# cgroup; empty for a process under no unit (a manager itself, PID 1's own
# scope, a slice).
port_gate_unit() {
  local path seg
  path="$(port_gate_cgroup_path "$1")"
  [ -n "$path" ] || return 0
  seg="${path##*/}"
  case "$seg" in
    "" | "-" | init.scope | user.slice | user-*.slice | user@*.service | -.slice) return 0 ;;
    *) printf '%s\n' "$seg" ;;
  esac
}

# port_gate_cgroup_path <pid> - the cgroup path from /proc/<pid>/cgroup.
# The file is `hierarchy-ID:controllers:path` (the cgroup v2 unified line
# `0::/system.slice/foo.service` has an empty controller field); fall back
# to the name=systemd hierarchy of a v1 hybrid mount.
port_gate_cgroup_path() {
  awk -F: '
    $2 == "" {
      p = $3
      for (i = 4; i <= NF; i++) p = p ":" $i
      print p
      found = 1
      exit
    }
    $2 == "name=systemd" {
      q = $3
      for (i = 4; i <= NF; i++) q = q ":" $i
    }
    END { if (!found && q != "") print q }
  ' "${PORT_GATE_PROC_ROOT:-}/proc/$1/cgroup" 2>/dev/null || true
}

# port_gate_manager <pid> - which service manager owns the process: user
# when its cgroup sits under user.slice, system otherwise. Never the uid:
# on NixOS nearly every system service runs as a dedicated non-root user,
# so uid==0 labelled them user units and refused every declared one as a
# transient (live, 2026-12-20: all 41 deployed services read "no unit").
port_gate_manager() {
  case "$(port_gate_cgroup_path "$1")" in
    /user.slice/*) printf 'user\n' ;;
    *) printf 'system\n' ;;
  esac
}

# port_gate_holders <port> - one holder per listener:
#   <kind>|<unit>|<pid>|<uid>   (a "|" separates the fields: a tab would
# collapse an empty unit into its neighbours under IFS)
# kind: system (system manager), user (user manager), systemd (PID 1: a
# socket unit holds the port), unknown (the owner is not visible), gone (it
# vanished between reads).
port_gate_holders() {
  local port="$1" line pid uid unit kind
  port_gate_listeners "$port" | while IFS= read -r line; do
    [ -n "$line" ] || continue
    pid="$(printf '%s' "$line" | sed -n 's/.*pid=\([0-9]\{1,\}\).*/\1/p' | head -n 1 || true)"
    if [ -z "$pid" ]; then
      printf 'unknown|||\n'
      continue
    fi
    uid="$(port_gate_uid "$pid")"
    if [ -z "$uid" ]; then
      printf 'gone||%s|\n' "$pid"
      continue
    fi
    if [ "$pid" = "1" ]; then
      printf 'systemd||1|%s\n' "$uid"
      continue
    fi
    unit="$(port_gate_unit "$pid")"
    kind="$(port_gate_manager "$pid")"
    printf '%s|%s|%s|%s\n' "$kind" "$unit" "$pid" "$uid"
  done
}

# port_gate_declared <unit> <kind> - exit 0 when a unit FILE of that name,
# or of its template, exists for that manager.
port_gate_declared() {
  local unit="$1" kind="$2" dir tmpl
  for dir in ${PORT_GATE_SYSTEM_UNITS:-${PORT_GATE_UNIT_ROOT:-}/etc/systemd/system} \
    ${PORT_GATE_USER_UNITS:-${PORT_GATE_UNIT_ROOT:-${HOME:-/root}}/.config/systemd/user /etc/systemd/user /run/current-system/etc/systemd/user}; do
    if [ "$kind" = system ]; then
      case "$dir" in
        # A system unit is declared in the system directory alone.
        */systemd/user) continue ;;
      esac
    else
      case "$dir" in
        */systemd/user) ;;
        *) continue ;;
      esac
    fi
    if [ -e "$dir/$unit" ]; then return 0; fi
    case "$unit" in
      *@*)
        tmpl="${unit%%@*}@.${unit##*.}"
        [ -e "$dir/$tmpl" ] && return 0
        ;;
    esac
  done
  return 1
}

port_gate_allowed() {
  # An empty name (a process in no unit) matches no allowlist entry.
  [ -n "$1" ] || return 1
  case " ${PREDEPLOY_PORT_GATE_ALLOW:-${PORT_GATE_ALLOW:-}} " in
    *" $1 "*) return 0 ;;
    *) return 1 ;;
  esac
}

# port_gate_socket_addresses - the LISTEN addresses of every socket unit of
# both managers, one per line.
port_gate_socket_addresses() {
  if [ -n "${PORT_GATE_SOCKETS:-}" ]; then
    cat "$PORT_GATE_SOCKETS"
    return 0
  fi
  systemctl list-sockets --all --no-legend --no-pager 2>/dev/null | awk '{ print $1 }' || true
  if [ -n "${XDG_RUNTIME_DIR:-}" ]; then
    systemctl --user list-sockets --all --no-legend --no-pager 2>/dev/null | awk '{ print $1 }' || true
  fi
  return 0
}

# port_gate_socket_listening <port> - exit 0 when a socket unit listens on
# the port.
port_gate_socket_listening() {
  local port="$1" addrs
  addrs="$(port_gate_socket_addresses)"
  [ -n "$addrs" ] || return 1
  printf '%s\n' "$addrs" | awk -v suffix=":$port" '
    substr($0, length($0) - length(suffix) + 1) == suffix { found = 1 }
    END { exit found ? 0 : 1 }
  '
}

# port_gate_verdict <port> <name> <unit> <holders> - "VERDICT<TAB>message"
# for one registry port; <holders> is port_gate_holders output.
port_gate_verdict() {
  local port="$1" name="$2" unit="$3" holders="$4"
  local kind hun pid uid bad="" good="" unknown=0 gone=0
  if [ -z "$holders" ]; then
    printf 'PASS\tport %s (%s) is free\n' "$port" "$name"
    return 0
  fi
  while IFS='|' read -r kind hun pid uid; do
    [ -n "$kind" ] || continue
    case "$kind" in
      unknown)
        unknown=$((unknown + 1))
        ;;
      gone)
        gone=$((gone + 1))
        ;;
      systemd)
        if port_gate_socket_listening "$port"; then
          good="${good:+$good; }systemd (a socket unit listens on $port)"
        else
          bad="${bad:+$bad; }PID 1, and no socket unit of this configuration listens on $port"
        fi
        ;;
      *)
        if port_gate_allowed "$hun"; then
          good="${good:+$good; }${hun:-pid $pid} (allowed by PREDEPLOY_PORT_GATE_ALLOW)"
        elif [ -z "$hun" ]; then
          bad="${bad:+$bad; }pid $pid (uid $uid), a process in no unit"
        elif port_gate_declared "$hun" "$kind"; then
          good="${good:+$good; }$hun"
        else
          bad="${bad:+$bad; }$hun (a transient $kind unit: no unit file declares it)"
        fi
        ;;
    esac
  done <<<"$holders"
  if [ -n "$bad" ]; then
    printf 'FAIL\tport %s (%s) is held by %s - the service cannot bind after the switch. Stop or move the holder, or name it in PREDEPLOY_PORT_GATE_ALLOW to accept it%s\n' \
      "$port" "$name" "$bad" "${good:+ (beside $good)}"
    return 0
  fi
  if [ "$unknown" -gt 0 ]; then
    printf 'WARN\tport %s (%s): %s listener(s) this user cannot attribute (their owner is another user'"'"'s and no passwordless elevation answered)%s. Read them with: sudo ss -ltnpH '"'"'sport = :%s'"'"'\n' \
      "$port" "$name" "$unknown" "${good:+ (attributed: $good)}" "$port"
    return 0
  fi
  printf 'PASS\tport %s (%s) is held by its declared unit: %s\n' "$port" "$name" "${good:-none of this run (the holder left during the read)}"
}

# port_gate_run <eval json> - the §9 body over the port list of the §2 eval
# ({ ports = [ { name, port, unit } ... ] }). One PASS summary line, one
# line per FAIL or WARN. A shared port (two registry names) is read once.
# The verdict callbacks are the battery'"'"'s (pass/warn/fail).
port_gate_run() {
  local json="$1" total=0 free=0 held=0 failures=0 warns=0
  local port name unit holders verdict v msg seen=" "
  while IFS=$'\t' read -r port name unit; do
    [ -n "$port" ] || continue
    case "$seen" in
      *" $port "*) continue ;;
    esac
    seen="$seen$port "
    total=$((total + 1))
    holders="$(port_gate_holders "$port")"
    verdict="$(port_gate_verdict "$port" "$name" "$unit" "$holders")"
    v="${verdict%%$'\t'*}"
    msg="${verdict#*$'\t'}"
    case "$v" in
      PASS)
        if [ -z "$holders" ]; then free=$((free + 1)); else held=$((held + 1)); fi
        [ "${PORT_GATE_VERBOSE:-0}" = 1 ] && pass "$msg"
        ;;
      WARN)
        warns=$((warns + 1))
        warn "$msg"
        ;;
      FAIL)
        failures=$((failures + 1))
        fail "$msg"
        ;;
    esac
  done < <(jq -r '.ports[] | [.port, .name, .unit] | @tsv' "$json")
  if [ "$total" -eq 0 ]; then
    warn "port gate: the §2 eval listed no ports (the registry has no enabled entry with a port, or the port list is missing from the eval)"
    return 0
  fi
  if [ "$failures" -gt 0 ]; then
    return 0
  fi
  pass "port gate: $total registered port(s) of the to-be-deployed configuration are free or held by declared units ($free free, $held held$([ "$warns" -gt 0 ] && printf ', %s not attributable (see the WARN above)' "$warns"))"
}
