#!/usr/bin/env bash
# bench/bench-watchdog.sh on a made-up board, started the way bench/README.md
# starts it, as a transient unit: it waits for the run's cgroup, leaves a board
# with memory to spare alone, survives a shortage that ends before its third
# reading, kills the run's whole cgroup when memory and swap are low for three
# readings in a row, and ends by itself when the run's cgroup is gone. The
# watchdog reads /proc/meminfo by a fixed path: the board is a copy of that
# file with the path swapped in a copy of the script. With a regular file where
# its timer pipe should be, it ends at once and says why.
#
# Usage: tests/bench-watchdog-test.sh           user units, as the user who runs it;
#                                               the watchdog unit gets the PATH a system unit gets
#        tests/bench-watchdog-test.sh --system  system units, as root: the real start
#                                               (tests/test-bench-watchdog.nix runs it in a VM)
# Needs a running systemd with cgroup v2. Every line starts with ok or FAIL.
# The exit code is 0 only when nothing failed. The files stay in the directory
# the last line names.
set -uo pipefail
export LC_ALL=C

watchdog="${watchdog:-$(dirname "${BASH_SOURCE[0]}")/../bench/bench-watchdog.sh}"
case ${1:-} in
"")
  manager=(--user)
  # The PATH the service manager gives a unit that names none: no NixOS
  # directory in it. The first start on the Pi ended at "mkfifo: command not
  # found" because the watchdog relied on one.
  unit_path=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
  cgroup_root=/sys/fs/cgroup/user.slice/user-$(id -u).slice/user@$(id -u).service/app.slice
  ;;
--system)
  manager=()
  unit_path=
  cgroup_root=/sys/fs/cgroup/system.slice
  ;;
*)
  echo "FAIL  unknown argument '$1': nothing for user units, --system for system units"
  exit 2
  ;;
esac
if [[ ! -f $watchdog ]]; then
  echo "FAIL  the watchdog was not found at $watchdog (set watchdog)"
  exit 1
fi
if [[ -d ${XDG_CACHE_HOME:-$HOME/.cache} ]]; then
  tmp=$(mktemp -d "${XDG_CACHE_HOME:-$HOME/.cache}/bench-watchdog-test.XXXXXX")
else
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/bench-watchdog-test.XXXXXX")
fi
run=bench-watchdog-test-$$
watch=bench-watchdog-test-$$-watchdog
cgroup=$cgroup_root/$run.service
manager_systemctl() { systemctl "${manager[@]}" "$@"; }
manager_systemd_run() { systemd-run --quiet "${manager[@]}" "$@"; }
sleep_bin=$(command -v sleep)
bash_bin=$(command -v bash)

cp /proc/meminfo "$tmp/meminfo"
sed "s|</proc/meminfo|<$tmp/meminfo|" "$watchdog" >"$tmp/watchdog.sh"

failures=0
passes=0
check() {
  local name=$1
  shift
  if "$@" >/dev/null 2>&1; then
    echo "ok    $name"
    passes=$((passes + 1))
  else
    echo "FAIL  $name"
    failures=$((failures + 1))
  fi
}
holds() { grep -q -- "$1" "$2"; }
lacks() { ! grep -q -- "$1" "$2"; }
# Each line of the log starts with the time it was written.
last_line_is() {
  local line
  line=$(tail -n 1 "$2")
  [[ $line == *" $1" ]]
}
unit_state() { manager_systemctl is-active "$1"; }
# A killed transient unit reads failed until systemd forgets it, then inactive.
unit_gone() {
  local state
  state=$(unit_state "$1")
  [[ $state == inactive || $state == failed ]]
}
unit_ends() {
  local i
  for ((i = 0; i < 20; i++)); do
    [[ $(manager_systemctl show "$1" -p MainPID --value) == 0 ]] && return 0
    sleep 1
  done
  return 1
}
status_zero() { [[ $(manager_systemctl show "$1" -p ExecMainStatus --value) == 0 ]]; }
status_one() { [[ $(manager_systemctl show "$1" -p ExecMainStatus --value) == 1 ]]; }
journal_holds() { journalctl "${manager[@]}" --quiet --no-pager -o cat -u "$1" 2>/dev/null | grep -q -- "$2"; }
# The watchdog's environment: $1 its log, $2 its pipe. A user unit gets the PATH
# a system unit gets.
env_lines() {
  printf '%s\n' "BENCH_UNIT=$run" "BENCH_WATCHDOG_LOG=$1" "BENCH_WATCHDOG_FIFO=$2" "BENCH_UNIT_CGROUP=$cgroup"
  if [[ -n $unit_path ]]; then printf '%s\n' "PATH=$unit_path"; fi
}
env_args() {
  local line
  ENV_ARGS=()
  while IFS= read -r line; do
    ENV_ARGS+=(-E "$line")
  done < <(env_lines "$1" "$2")
}

set_low() {
  sed -i 's/^MemAvailable:.*/MemAvailable:        55296 kB/; s/^SwapFree:.*/SwapFree:        8192 kB/' "$tmp/meminfo"
}
set_normal() {
  sed -i 's/^MemAvailable:.*/MemAvailable:        9437184 kB/; s/^SwapFree:.*/SwapFree:        8388608 kB/' "$tmp/meminfo"
}

check "the copy of the script reads the made-up meminfo" grep -q "$tmp/meminfo" "$tmp/watchdog.sh"

# --remain-after-exit keeps the watchdog's unit after its process ended, so its
# exit status can be read.
env_args "$tmp/log" "$tmp/pipe"
manager_systemd_run --unit="$watch" --remain-after-exit "${ENV_ARGS[@]}" "$bash_bin" "$tmp/watchdog.sh"
check "the watchdog is a unit and starts" grep -qx active <(unit_state "$watch")
sleep 3
check "it waits for a run that is not there yet" holds "watchdog waits for the run's cgroup" "$tmp/log"

manager_systemd_run --unit="$run" "$sleep_bin" 900
sleep 6
check "a board with memory to spare: the run lives" grep -qx active <(unit_state "$run")
check "nothing was logged as low" lacks "low:" "$tmp/log"

# Three readings come at least four seconds apart: 3.2 s of shortage give two.
set_low
sleep 3.2
set_normal
sleep 6
check "a shortage that ends before the third reading: the run lives" grep -qx active <(unit_state "$run")
check "the log says the board recovered" holds "recovered: MemAvailable 9216 MiB, SwapFree 8192 MiB" "$tmp/log"
check "nothing was killed for it" lacks "KILLED" "$tmp/log"

set_low
for ((i = 0; i < 20; i++)); do
  unit_gone "$run" && break
  sleep 1
done
check "a board with 54 MiB available and 8 MiB of swap free: the run is killed" unit_gone "$run"
check "the log counts three low readings in a row" holds "low: MemAvailable 54 MiB, SwapFree 8 MiB, reading 3" "$tmp/log"
check "the log says it killed the run" holds "KILLED the run's whole cgroup" "$tmp/log"
check "the watchdog ended by itself" unit_ends "$watch"
check "the watchdog ended with status 0" status_zero "$watch"
sleep 1
check "the log's last line is the end" last_line_is "watchdog ends: MemAvailable 54 MiB, SwapFree 8 MiB" "$tmp/log"


# A second watchdog whose pipe's path is taken by a regular file: without its
# timer it must not wait, it must end and say why.
watch_blocked=$watch-blocked
touch "$tmp/not-a-pipe"
env_args "$tmp/log-blocked" "$tmp/not-a-pipe"
manager_systemd_run --unit="$watch_blocked" --remain-after-exit "${ENV_ARGS[@]}" "$bash_bin" "$tmp/watchdog.sh"
check "a regular file where its pipe should be: the watchdog ends instead of waiting without a timer" unit_ends "$watch_blocked"
check "it ends with status 1" status_one "$watch_blocked"
check "its log says why" holds "exists and is not a pipe" "$tmp/log-blocked"
check "its unit's journal says why too" journal_holds "$watch_blocked" "exists and is not a pipe"

manager_systemctl stop "$watch" "$run" "$watch_blocked" 2>/dev/null
echo "--- $passes passed, $failures failed"
echo "--- the log:"
cat "$tmp/log"
echo "--- kept in $tmp"
((failures == 0))
