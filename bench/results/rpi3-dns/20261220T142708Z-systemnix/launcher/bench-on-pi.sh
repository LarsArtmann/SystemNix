#!/run/current-system/sw/bin/bash
# Second bench-run of the Raspberry Pi 3 Model B that is the fleet's rpi3-dns,
# on the system deployed from SystemNix. Started with
#   systemd-run --unit=bench-run -p MemoryMax=330M -p MemorySwapMax=64M \
#     -p OOMPolicy=continue -p OOMScoreAdjust=1000 \
#     /run/current-system/sw/bin/bash /root/bench-on-pi.sh
# beside /root/bench-watchdog.sh, its own unit bench-watchdog, which kills this
# unit's cgroup when the board's memory runs low.
# The first run of 2026-12-19 23:00 is in this machine's directory of the
# archive too. It went into a swap storm in 7zip-max: 7-Zip sizes its benchmark
# by the machine's total RAM (885 MiB here) and not by what is free (250 MiB
# beside dnsblockd), asked for more than the board had, and the node answered
# nothing for two hours. This run differs from it in three settings, all named:
# - BENCH_7ZIP_DICT=22: 7-Zip measures at one dictionary of 4 MiB (the smallest
#   row of the laptop's runs) instead of its own rows of up to 32 MiB.
# - BENCH_SATM_MB=192: stressapptest works on 192 MB; the runner's rule (half of
#   MemTotal) would be 442 MB, and 256 MB, the first run's value, filled zram.
# - MemoryMax=330M and MemorySwapMax=64M on the unit: a net no test of this run
#   reaches (the largest, xz -9, holds 208 MB); the first run's net was 600M.
#   OOMPolicy=continue: one test that dies at the net is a row with its exit
#   code, not the end of the run; OOMScoreAdjust=1000: in a shortage of the
#   whole board the kernel's OOM killer takes a test of this unit, not
#   dnsblockd, keepalived or sshd.
# The system runs from the card under test, so only its read-only disk tests
# may touch it (bench-run passes fio --readonly; checked below). The same
# categories as the laptop's three runs; geekbench never. The Pi keeps serving
# DNS while the run goes on: nothing is stopped for the run.
set -uo pipefail
export PATH=/run/current-system/sw/bin:$PATH
core=/nix/store/49zb40r72p21f5pkv9qhyc7b36472lw1-bench-tools
ub=/nix/store/w39v2iby1aq6kwmvk3v39j0jq5fglswq-bench-tools-unixbench
for path in "$core/bin/fio" "$ub/bin/ubench" /root/bench-run; do
  [[ -e $path ]] || {
    echo "missing $path" >&2
    exit 3
  }
done
grep -q -- '--readonly' /root/bench-run || {
  echo "bench-run's disk tests are not read-only" >&2
  exit 4
}
grep -q 'BENCH_7ZIP_DICT' /root/bench-run || {
  echo "this bench-run does not know BENCH_7ZIP_DICT: the first run's storm would repeat" >&2
  exit 4
}
[[ -b /dev/mmcblk0 ]] || {
  echo "/dev/mmcblk0 is not a block device" >&2
  exit 4
}
[[ $(findmnt -n -o SOURCE /) == /dev/mmcblk0p2 ]] || {
  echo "the root filesystem is not on /dev/mmcblk0p2" >&2
  exit 4
}
[[ $(systemctl is-active dnsblockd) == active ]] || {
  echo "dnsblockd is not active: this is not the state the run should measure" >&2
  exit 4
}
[[ -e /sys/fs/cgroup/system.slice/bench-watchdog.service/cgroup.procs ]] || {
  echo "bench-watchdog is not running: start it first" >&2
  exit 4
}
stamp=$(date -u +%Y%m%dT%H%M%SZ)
out=/root/rpi3-dns-systemnix-$stamp
[[ -e $out ]] && {
  echo "$out already exists" >&2
  exit 5
}
echo "$out" >/root/bench-run-outdir
echo "runner: $(sha256sum /root/bench-run)"
export PATH="$core/bin:$ub/bin:$PATH"
export BENCH_NO_NIX=1
export BENCH_SATM_MB=192
export BENCH_7ZIP_DICT=22
rc=0
/root/bench-run -o "$out" -d /dev/mmcblk0 cpu memory crypto compress mixed disk long >"$out.stdout.log" 2>"$out.stderr.log" || rc=$?
echo "bench-run exit $rc" >"$out.exit.txt"
