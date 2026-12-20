#!/run/current-system/sw/bin/bash
# Stands beside the benchmark on the board it runs on, outside the benchmark's
# cgroup. Every two seconds it reads MemAvailable and SwapFree from
# /proc/meminfo; when both are low for three readings in a row it kills the
# benchmark's whole cgroup and says so.
# The loop forks nothing and loads no program from disk: on 2026-12-19 a board
# with 1 GB could not answer ssh for two hours while its memory was that low,
# and every guard that needed ssh ended with it.
# Usage: on the board that runs the benchmark, as root, before the run:
#   systemd-run --unit=bench-watchdog /run/current-system/sw/bin/bash /root/bench-watchdog.sh
# It waits for the run's cgroup, so it may start first. BENCH_UNIT names the
# unit of the run (bench-run), BENCH_WATCHDOG_LOG the log
# (/root/bench-watchdog.log), BENCH_UNIT_CGROUP the run's cgroup
# (/sys/fs/cgroup/system.slice/<unit>.service).
# A unit started by systemd-run gets the service manager's PATH, which has no
# NixOS directory: the first start on the Pi (2026-12-20) ended at once with
# "mkfifo: command not found". The script sets its own PATH; tests/bench-watchdog-test.sh
# starts it as a unit too.
set -u
export PATH=/run/current-system/sw/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
readonly UNIT=${BENCH_UNIT:-bench-run}
readonly LOG=${BENCH_WATCHDOG_LOG:-/root/bench-watchdog.log}
readonly UNIT_CGROUP=${BENCH_UNIT_CGROUP:-/sys/fs/cgroup/system.slice/$UNIT.service}
readonly UNIT_PROCS=$UNIT_CGROUP/cgroup.procs
readonly KILLFILE=$UNIT_CGROUP/cgroup.kill
readonly LOW_AVAIL_MB=70
readonly LOW_SWAP_MB=60
readonly WAIT_SECONDS=1800
if [[ -n ${BENCH_WATCHDOG_FIFO:-} ]]; then
  readonly FIFO=$BENCH_WATCHDOG_FIFO
elif [[ -n ${INVOCATION_ID:-} && -w /run ]]; then
  # One pipe per start. A start under systemd gets its invocation ID here, so a
  # file an earlier start left at a fixed name cannot block the next one.
  readonly FIFO=/run/bench-watchdog-${INVOCATION_ID}.pipe
elif [[ -w /run ]]; then
  readonly FIFO=/run/bench-watchdog.pipe
else
  readonly FIFO=${TMPDIR:-/tmp}/bench-watchdog.pipe
fi
log() { printf '%(%FT%T)T %s\n' -1 "$*" >>"$LOG" 2>/dev/null; }
fail() {
  log "watchdog ends without running: $*"
  echo "bench-watchdog: $*" >&2
  exit 1
}
avail_mb=
swapfree_mb=
meminfo() {
  local key value
  while read -r key value _; do
    case $key in
    MemAvailable:) avail_mb=$((value / 1024)) ;;
    SwapFree:) swapfree_mb=$((value / 1024)) ;;
    esac
  done </proc/meminfo
}

# The timer is a FIFO this process holds open for reading and writing: nothing
# ever delivers a byte, so read -t on it waits without a program. The read-write
# redirection makes a regular file where none exists, so the pipe is made first
# and a file of another kind at its path ends the watchdog: without the timer
# the loop would spin (2026-12-20, the Pi: a spin wrote "never appeared in 1800 s"
# within a second).
if [[ ! -p $FIFO ]]; then
  if [[ -e $FIFO ]]; then
    fail "$FIFO exists and is not a pipe: set BENCH_WATCHDOG_FIFO to a path nothing uses"
  fi
  mkfifo "$FIFO" || fail "cannot make the pipe $FIFO"
fi
exec 9<>"$FIFO" || fail "cannot open the pipe $FIFO"
meminfo
log "watchdog starts: $UNIT_PROCS $([[ -e $UNIT_PROCS ]] && echo exists || echo does not exist yet), MemAvailable $avail_mb MiB, SwapFree $swapfree_mb MiB"
waited=0
while [[ ! -e $UNIT_PROCS ]]; do
  ((waited >= WAIT_SECONDS)) && {
    log "watchdog ends: $UNIT_PROCS never appeared in $WAIT_SECONDS s"
    exit 1
  }
  ((waited)) || log "watchdog waits for the run's cgroup"
  read -r -t 1 -u 9 _
  waited=$((waited + 1))
done
low=0
while [[ -e $UNIT_PROCS ]]; do
  meminfo
  if ((avail_mb < LOW_AVAIL_MB && swapfree_mb < LOW_SWAP_MB)); then
    low=$((low + 1))
    log "low: MemAvailable $avail_mb MiB, SwapFree $swapfree_mb MiB, reading $low"
  else
    ((low)) && log "recovered: MemAvailable $avail_mb MiB, SwapFree $swapfree_mb MiB"
    low=0
  fi
  if ((low >= 3)); then
    echo 1 >"$KILLFILE"
    log "KILLED the run's whole cgroup: MemAvailable $avail_mb MiB and SwapFree $swapfree_mb MiB for three readings"
    break
  fi
  read -r -t 2 -u 9 _
done
meminfo
log "watchdog ends: MemAvailable $avail_mb MiB, SwapFree $swapfree_mb MiB"
