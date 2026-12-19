#!/run/current-system/sw/bin/bash
# Third bench-run of the laptop, on the system deployed from SystemNix
# (generation 9 of 2026-12-18 20:38: the labwc desktop with its fullscreen
# btop window, the Forgejo runner, NetBird with its watch). Started with
#   systemd-run --unit=bench-run /run/current-system/sw/bin/bash /root/bench-on-laptop-systemnix.sh
# The system itself runs from the disk under test, so only its read-only disk
# tests may touch it (bench-run passes fio --readonly; checked below). The
# same categories as the two runs before, geekbench never. The runner is the
# maintained copy of the tree (bench/bench-run at commit 46ddec35f), not the
# copy that produced the second run: the two differ in two lint fixes alone.
set -uo pipefail
export PATH=/run/current-system/sw/bin:$PATH
core=/nix/store/1s55957nmayg26m6gx929qi323w9lm13-bench-tools
ub=/nix/store/ywpfb83nqc7g4pr6wkvjlsl8z5y4245l-bench-tools-unixbench
for path in "$core/bin/fio" "$ub/bin/ubench" /root/bench-run; do
  [[ -e $path ]] || {
    echo "missing $path" >&2; exit 3
  }
done
grep -q -- '--readonly' /root/bench-run || {
  echo "bench-run's disk tests are not read-only" >&2; exit 4
}
[[ -b /dev/sda ]] || {
  echo "/dev/sda is not a block device" >&2; exit 4
}
[[ $(findmnt -n -o LABEL /) == nixos-broadwell ]] || {
  echo "the root filesystem is not nixos-broadwell" >&2; exit 4
}
stamp=$(date -u +%Y%m%dT%H%M%SZ)
out=/root/finn-2019-laptop-systemnix-$stamp
[[ -e $out ]] && {
  echo "$out already exists" >&2; exit 5
}
echo "$out" >/root/bench-run-outdir
export PATH="$core/bin:$ub/bin:$PATH"
export BENCH_NO_NIX=1
rc=0
/root/bench-run -o "$out" -d /dev/sda cpu memory crypto compress mixed disk long >"$out.stdout.log" 2>"$out.stderr.log" || rc=$?
echo "bench-run exit $rc" >"$out.exit.txt"
