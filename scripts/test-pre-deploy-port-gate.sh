#!/usr/bin/env bash
# Fixture selftest for scripts/lib/port-gate.sh, the §9 port gate of the
# pre-deploy battery. The gate fails a port of the to-be-deployed registry
# when something no configuration declares holds it (the 2026-12-19
# paperless-facts 8124 class: a transient user unit of a trial squatted the
# port, the daemon went start-limit-hit and nothing looked before the
# switch). The legs feed holders, unit files and sockets as fixtures and
# stub the listener reader; the last leg runs the same code under
# `set -Eeuo pipefail`, the discipline of the battery's wrapper. Exits
# non-zero on the first violated expectation. Ports in host form are
# registered ones (8124, 8121, 8125): services.script-port-audit reads this
# file like every script, and an unregistered literal fails every evo-x2
# eval (it did, once, for this file's 8126).
# Wired as checks.<system>.pre-deploy-port-gate-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="${LIB:-$here/lib/port-gate.sh}"

abort() {
  echo "SELFTEST FAIL: $*" >&2
  exit 1
}
PASS=()
ok() {
  PASS+=("$*")
  echo "PASS $*"
}
expect() {
  # expect <label> <got> <want-substring>
  if [[ "$2" != *"$3"* ]]; then
    abort "$1 (got: $2)"
  fi
}
reject() {
  # reject <label> <got> <unwanted-substring>
  if [[ "$2" == *"$3"* ]]; then
    abort "$1 (got: $2)"
  fi
}

scratch="$(mktemp -d "${TMPDIR:-/tmp}/port-gate-selftest.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
root="$scratch/root"
sysdir="$root/etc/systemd/system"
userdir="$root/.config/systemd/user"
mkdir -p "$sysdir" "$userdir" "$scratch/proc" "$scratch/bin" "$scratch/listeners"

# A stub ss: the listener lines of a port come from a fixture file, and
# every call is counted (the run leg must read a shared port once). The
# shebang names the running bash: a build sandbox has no /usr/bin/env.
{
  printf '#!%s\n' "${BASH}"
  cat <<'STUB'
port="${!#}"
port="${port##*:}"
echo "$port" >>"${LISTENER_CALLS:?}"
if [ "${SS_FIXTURE_PRIV:-0}" = 1 ]; then
  cat "${LISTENERS_DIR:?}/$port.privileged" 2>/dev/null
  exit 0
fi
cat "${LISTENERS_DIR:?}/$port.listeners" 2>/dev/null
exit 0
STUB
} >"$scratch/bin/ss"
# A stub elevation: answers the probe with success and runs the re-read
# with the privileged fixture selected.
{
  printf '#!%s\n' "${BASH}"
  cat <<'STUB'
[ "${1:-}" = true ] && exit 0
SS_FIXTURE_PRIV=1 exec "$@"
STUB
} >"$scratch/bin/stub-sudo"
chmod +x "$scratch/bin/ss" "$scratch/bin/stub-sudo"
export PATH="$scratch/bin:$PATH"

export PORT_GATE_SS_CMD="$scratch/bin/ss -ltnpH"
export PORT_GATE_PROC_ROOT="$scratch"
export PORT_GATE_UNIT_ROOT="$root"
export PORT_GATE_SOCKETS="$scratch/sockets.txt"
export LISTENERS_DIR="$scratch/listeners"
export LISTENER_CALLS="$scratch/listener-calls"
RECORD="$scratch/record"

# shellcheck source=scripts/lib/port-gate.sh disable=SC1091
source "$LIB"
reset_gate() {
  PORT_GATE_SUDO_STATE=""
  PORT_GATE_SUDO=""
  PREDEPLOY_PORT_GATE_ALLOW=""
  : >"$PORT_GATE_SOCKETS"
  : >"$LISTENER_CALLS"
  : >"$RECORD"
}
proc_fixture() {
  # proc_fixture <pid> <uid> <cgroup path>
  mkdir -p "$scratch/proc/$1"
  printf 'Name:\tstub\nUid:\t%s\t%s\t%s\t%s\n' "$2" "$2" "$2" "$2" >"$scratch/proc/$1/status"
  printf '0::%s\n' "$3" >"$scratch/proc/$1/cgroup"
}
verdict_of() {
  # verdict_of <holders> [<allow>]
  PREDEPLOY_PORT_GATE_ALLOW="${2-}"
  port_gate_verdict 8124 paperless-facts paperless-facts "$1"
}
run_gate() {
  # run_gate <eval json> - the run with recording verdict callbacks.
  (
    pass() {
      echo "PASS $*" >>"$RECORD"
    }
    warn() {
      echo "WARN $*" >>"$RECORD"
    }
    fail() {
      echo "FAIL $*" >>"$RECORD"
    }
    port_gate_run "$1"
  )
}
count_records() {
  # count_records <PASS|WARN|FAIL>
  grep -c "^$1 " "$RECORD" || true
}
record_line() {
  # record_line <PASS|WARN|FAIL> - the first recorded line of that verdict.
  grep -m 1 "^$1 " "$RECORD" || true
}

# 1. No listener: free.
reset_gate
out="$(verdict_of "")"
expect "free port" "$out" $'PASS\tport 8124 (paperless-facts) is free'
ok "no listener: free"

# 2. Held by its declared system unit: the service of the running generation.
reset_gate
: >"$sysdir/paperless-facts.service"
out="$(verdict_of 'system|paperless-facts.service|4242|0')"
expect "declared system unit" "$out" $'PASS\t'
expect "declared system unit names the holder" "$out" "held by its declared unit: paperless-facts.service"
ok "declared system unit: PASS, holder named"

# 3. An instance of a declared template.
reset_gate
: >"$sysdir/foo@.service"
out="$(verdict_of 'system|foo@bar.service|4242|0')"
expect "template instance" "$out" $'PASS\t'
ok "instance of a declared template: PASS"

# 4. Held by a declared user unit (uid 1000).
reset_gate
: >"$userdir/nextd.service"
out="$(verdict_of 'user|nextd.service|5151|1000')"
expect "declared user unit" "$out" $'PASS\t'
ok "declared user unit: PASS"

# 5. The 2026-12-19 shape: a transient user unit holds the port.
reset_gate
out="$(verdict_of 'user|tv-dashboard-trial.service|1134571|1000')"
expect "transient user unit" "$out" $'FAIL\tport 8124 (paperless-facts) is held by tv-dashboard-trial.service'
expect "transient user unit says why" "$out" "transient user unit: no unit file declares it"
expect "transient user unit names the way out" "$out" "PREDEPLOY_PORT_GATE_ALLOW"
ok "transient user unit: FAIL, named with the way out"

# 6. A login session (a dev server started from a terminal).
reset_gate
out="$(verdict_of 'user|session-12.scope|777|1000')"
expect "login session" "$out" $'FAIL\t'
expect "login session names the scope" "$out" "session-12.scope"
ok "login session scope: FAIL, named"

# 7. A transient unit of the system manager.
reset_gate
out="$(verdict_of 'system|run-r1234.service|900|0')"
expect "transient system unit" "$out" $'FAIL\t'
expect "transient system unit says which manager" "$out" "transient system unit"
ok "transient system unit: FAIL"

# 8. A process in no unit at all (the empty unit field survives the read).
reset_gate
out="$(verdict_of 'user||888|1000')"
expect "no unit" "$out" $'FAIL\t'
expect "no unit names the process" "$out" "pid 888 (uid 1000), a process in no unit"
ok "process in no unit: FAIL"

# 9. A holder accepted deliberately.
reset_gate
out="$(verdict_of 'user|tv-dashboard-trial.service|1134571|1000' "tv-dashboard-trial.service")"
expect "allowed holder" "$out" $'PASS\t'
expect "allowed holder says so" "$out" "allowed by PREDEPLOY_PORT_GATE_ALLOW"
ok "allowed holder: PASS, marked allowed"

# 10. An owner this user cannot see and no elevation: a WARN with the
#     command to read it, never a PASS.
reset_gate
out="$(verdict_of 'unknown|||')"
expect "unknown owner" "$out" $'WARN\tport 8124 (paperless-facts): 1 listener(s) this user cannot attribute'
expect "unknown owner names the command" "$out" "sudo ss -ltnpH 'sport = :8124'"
reject "unknown owner is never a PASS" "$out" "PASS"
ok "unknown owner without elevation: WARN with the reading command"

# 11. PID 1 holds the port: fine behind a socket unit that listens on it.
reset_gate
printf '[::]:8124\n/var/run/nscd/socket\n' >"$PORT_GATE_SOCKETS"
out="$(verdict_of 'systemd||1|0')"
expect "socket unit" "$out" $'PASS\t'
expect "socket unit named" "$out" "a socket unit listens on 8124"
reset_gate
out="$(verdict_of 'systemd||1|0')"
expect "PID 1 without a socket unit" "$out" $'FAIL\t'
expect "PID 1 without a socket unit says so" "$out" "PID 1, and no socket unit"
ok "PID 1: PASS behind a listening socket unit, FAIL without one"

# 12. A declared holder beside a transient one: FAIL names the transient
#     and keeps the declared as context.
reset_gate
: >"$sysdir/paperless-facts.service"
out="$(verdict_of $'system|paperless-facts.service|4242|0\nuser|tv-dashboard-trial.service|1134571|1000')"
expect "mixed holders" "$out" $'FAIL\t'
expect "mixed holders name the transient" "$out" "held by tv-dashboard-trial.service"
expect "mixed holders keep the declared" "$out" "beside paperless-facts.service"
ok "declared beside transient: FAIL names the transient, keeps the declared"

# 13. A manager's unit file declares for that manager alone: a root process
#     in a unit only the user manager declares is not declared.
reset_gate
: >"$userdir/only-user.service"
out="$(verdict_of 'system|only-user.service|31|0')"
expect "manager separation" "$out" $'FAIL\t'
ok "a user-manager unit file does not declare a system process"

# 14. The cgroup reader: a unit, an instance, and the paths that are no unit.
proc_fixture 4242 0 "/system.slice/paperless-facts.service"
expect "cgroup of a system unit" "$(port_gate_unit 4242)" "paperless-facts.service"
proc_fixture 5151 1000 "/user.slice/user-1000.slice/user@1000.service/app.slice/tv-dashboard-trial.service"
expect "cgroup of a user unit" "$(port_gate_unit 5151)" "tv-dashboard-trial.service"
proc_fixture 6000 1000 "/user.slice/user-1000.slice/user@1000.service"
[ -z "$(port_gate_unit 6000)" ] || abort "the user manager's own cgroup is no unit (got: $(port_gate_unit 6000))"
proc_fixture 6001 0 "/init.scope"
[ -z "$(port_gate_unit 6001)" ] || abort "init.scope is no unit (got: $(port_gate_unit 6001))"
proc_fixture 6002 1000 "/user.slice/user-1000.slice/session-12.scope"
expect "cgroup of a login session" "$(port_gate_unit 6002)" "session-12.scope"
ok "cgroup reader: units, scopes and no-unit paths read"

# 14b. The manager comes from the cgroup, never from the uid: a NixOS system
#      service runs as a dedicated non-root user and is still a system unit
#      (a uid==0 rule labelled it user on 2026-12-20 and refused all 41
#      deployed services as "a process in no unit").
proc_fixture 7001 954 "/system.slice/ai-meter.service"
expect "manager of a non-root system unit" "$(port_gate_manager 7001)" "system"
proc_fixture 7002 1000 "/user.slice/user-1000.slice/user@1000.service/app.slice/nextd.service"
expect "manager of a user unit" "$(port_gate_manager 7002)" "user"
reset_gate
printf 'LISTEN 0 128 127.0.0.1:8124 0.0.0.0:* users:(("ai-meter",pid=7001,fd=7))\n' >"$scratch/listeners/8124.listeners"
: >"$sysdir/ai-meter.service"
out="$(port_gate_holders 8124)"
expect "non-root system holder" "$out" 'system|ai-meter.service|7001|954'
expect "non-root system holder passes the verdict" "$(verdict_of "$out")" "PASS"
ok "manager from cgroup: non-root system services read as system units"

# 15. The holder reader over a stubbed ss: owner pids resolve, a line
#     without an owner is unknown, a pid gone meanwhile is gone.
reset_gate
printf 'LISTEN 0 128 127.0.0.1:8124 0.0.0.0:* users:(("paperless",pid=4242,fd=7))\n' >"$scratch/listeners/8124.listeners"
out="$(port_gate_holders 8124)"
expect "holders of a visible owner" "$out" 'system|paperless-facts.service|4242|0'
printf 'LISTEN 0 128 127.0.0.1:8125 0.0.0.0:*\n' >"$scratch/listeners/8125.listeners"
out="$(port_gate_holders 8125)"
expect "holders of an invisible owner" "$out" 'unknown|||'
printf 'LISTEN 0 128 127.0.0.1:8121 0.0.0.0:* users:(("gone",pid=999999,fd=3))\n' >"$scratch/listeners/8121.listeners"
out="$(port_gate_holders 8121)"
expect "holders of a vanished pid" "$out" 'gone||999999|'
out="$(port_gate_holders 8127)"
[ -z "$out" ] || abort "a free port has no holders (got: $out)"
ok "holder reader: owner resolved, invisible owner unknown, vanished pid gone, free port empty"

# 16. The privileged re-read: a hidden owner plus an answering elevation
#     replaces the unprivileged lines; without elevation they stay.
reset_gate
printf 'LISTEN 0 128 127.0.0.1:8124 0.0.0.0:*\n' >"$scratch/listeners/8124.listeners"
printf 'LISTEN 0 128 127.0.0.1:8124 0.0.0.0:* users:(("paperless",pid=4242,fd=7))\n' >"$scratch/listeners/8124.privileged"
out="$(port_gate_listeners 8124)"
expect "no elevation keeps its lines" "$out" "127.0.0.1:8124"
reject "no elevation invents no owner" "$out" "pid="
reset_gate
PORT_GATE_SUDO="$scratch/bin/stub-sudo"
out="$(port_gate_listeners 8124)"
expect "elevation re-reads the owners" "$out" "pid=4242"
ok "privileged re-read: owners read under an answering elevation, none invented without"

# 17. The run over a registry list: a shared port is read once, the summary
#     counts free and held ports, squatters and unknown owners get lines.
reset_gate
printf '{"ports":[{"name":"a","port":1,"unit":"a"},{"name":"b","port":1,"unit":"b"},{"name":"c","port":2,"unit":"c"},{"name":"d","port":3,"unit":"d"},{"name":"e","port":4,"unit":"e"}]}\n' >"$scratch/eval.json"
: >"$sysdir/c.service"
printf 'LISTEN 0 128 127.0.0.1:2 0.0.0.0:* users:(("c",pid=4242,fd=7))\n' >"$scratch/listeners/2.listeners"
printf 'LISTEN 0 128 127.0.0.1:3 0.0.0.0:* users:(("t",pid=5151,fd=7))\n' >"$scratch/listeners/3.listeners"
printf 'LISTEN 0 128 127.0.0.1:4 0.0.0.0:*\n' >"$scratch/listeners/4.listeners"
run_gate "$scratch/eval.json"
[ "$(count_records PASS)" -eq 0 ] || abort "a run with a squatter prints no PASS summary (got $(record_line PASS))"
[ "$(count_records FAIL)" -eq 1 ] || abort "the run prints one FAIL line (got $(count_records FAIL))"
expect "FAIL line" "$(record_line FAIL)" "port 3 (d) is held by tv-dashboard-trial.service"
[ "$(count_records WARN)" -eq 1 ] || abort "the run prints one WARN line (got $(count_records WARN))"
expect "WARN line" "$(record_line WARN)" "port 4 (e)"
calls="$(sort "$LISTENER_CALLS" | uniq -c | tr -s ' ' | tr '\n' ';')"
expect "every port read exactly once, the shared one included" "$calls" " 1 1; 1 2; 1 3; 1 4;"
ok "run with a squatter: FAIL and WARN lines, no PASS, every port read once"

# 18. Clean and warn-only lists: one PASS summary carrying the counts.
reset_gate
printf '{"ports":[{"name":"a","port":1,"unit":"a"},{"name":"b","port":1,"unit":"b"},{"name":"c","port":2,"unit":"c"}]}\n' >"$scratch/eval.json"
run_gate "$scratch/eval.json"
[ "$(count_records PASS)" -eq 1 ] || abort "a clean run prints one PASS summary (got $(count_records PASS))"
expect "clean summary counts" "$(record_line PASS)" "2 registered port(s)"
expect "clean summary free" "$(record_line PASS)" "1 free"
expect "clean summary held" "$(record_line PASS)" "1 held"
[ "$(count_records WARN)" -eq 0 ] && [ "$(count_records FAIL)" -eq 0 ] || abort "a clean run prints no WARN or FAIL line"
reset_gate
printf '{"ports":[{"name":"a","port":1,"unit":"a"},{"name":"e","port":4,"unit":"e"}]}\n' >"$scratch/eval.json"
run_gate "$scratch/eval.json"
[ "$(count_records WARN)" -eq 1 ] || abort "a warn-only run prints one WARN line"
expect "warn-only summary" "$(record_line PASS)" "1 not attributable (see the WARN above)"
ok "clean and warn-only lists: one PASS summary with the counts"

# 19. A registry list without ports: a WARN, never a silent pass.
reset_gate
printf '{"ports":[]}\n' >"$scratch/eval.json"
run_gate "$scratch/eval.json"
[ "$(count_records PASS)" -eq 0 ] || abort "an empty port list prints no PASS"
[ "$(count_records WARN)" -eq 1 ] || abort "an empty port list prints one WARN"
expect "empty list WARN" "$(record_line WARN)" "listed no ports"
ok "empty port list: WARN, no PASS"

# 20. Under the wrapper's discipline (set -Eeuo pipefail): a zero count of
#     hidden owners, a missing /proc file, a no-match sed and a free port
#     are ordinary outcomes, not exits.
reset_gate
PORT_GATE_SUDO="$scratch/bin/stub-sudo"
: >"$scratch/listeners/8130.listeners"
cat >"$scratch/strict.sh" <<STRICT
set -Eeuo pipefail
source "$LIB"
h="\$(port_gate_holders 8125)"          # an owner this user cannot see
v="\$(port_gate_verdict 8125 x x "\$h")"
[ -z "\$(port_gate_holders 8130)" ]     # free
[ -z "\$(port_gate_holders 8127)" ]     # no listener file at all
printf '%s\n' "strict-ok"
STRICT
out="$(bash "$scratch/strict.sh" 2>&1)"
expect "strict discipline" "$out" "strict-ok"
ok "set -Eeuo pipefail: ordinary outcomes do not exit the gate"

echo "pre-deploy-port-gate selftest: ${#PASS[@]} of 21 checks passed"
