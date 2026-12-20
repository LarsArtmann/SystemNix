#!/run/current-system/sw/bin/bash
# First bench-run of the Raspberry Pi 3 Model B that is the fleet's rpi3-dns,
# on the system deployed from SystemNix. Started with
#   systemd-run --unit=bench-run -p MemoryMax=600M -p MemorySwapMax=200M \
#     /run/current-system/sw/bin/bash /root/bench-on-pi.sh
# The two limits are a net that no planned test reaches: a test that asks for
# more memory than this 1 GB board has beside dnsblockd dies alone, inside its
# cgroup, and takes no service with it.
# The system runs from the card under test, so only its read-only disk tests
# may touch it (bench-run passes fio --readonly; checked below). The same
# categories as the laptop's three runs; geekbench never (it has no arm64
# build, and it uploads every run). The Pi keeps serving DNS while the run
# goes on: dnsblockd and keepalived stay up, nothing is stopped for the run.
# The runner is the maintained copy of the tree (bench/bench-run at commit
# 1ac28a449), with one knob the three laptop runs did not have,
# BENCH_SATM_MB: the board has 885 MiB in all and about 245 MiB free beside
# dnsblockd, and the runner's own rule (half of MemTotal) would hand
# stressapptest 442 MB.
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
export BENCH_SATM_MB=256
rc=0
/root/bench-run -o "$out" -d /dev/mmcblk0 cpu memory crypto compress mixed disk long >"$out.stdout.log" 2>"$out.stderr.log" || rc=$?
echo "bench-run exit $rc" >"$out.exit.txt"
