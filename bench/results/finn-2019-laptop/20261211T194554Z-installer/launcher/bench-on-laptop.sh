#!/run/current-system/sw/bin/bash
set -uo pipefail
export PATH=/run/current-system/sw/bin:$PATH
core=/nix/store/1s55957nmayg26m6gx929qi323w9lm13-bench-tools
ub=/nix/store/ywpfb83nqc7g4pr6wkvjlsl8z5y4245l-bench-tools-unixbench
for path in "$core/bin/fio" "$ub/bin/ubench" /root/bench-run; do
  [[ -e $path ]] || {
    echo "missing $path" >&2; exit 3
  }
done
if grep -q '^/dev/sda[0-9]' /proc/mounts; then
  echo "a partition of sda is mounted" >&2
  exit 4
fi
stamp=$(date -u +%Y%m%dT%H%M%SZ)
out=/root/finn-2019-laptop-installer-$stamp
[[ -e $out ]] && {
  echo "$out already exists" >&2; exit 5
}
echo "$out" >/root/bench-run-outdir
export PATH="$core/bin:$ub/bin:$PATH"
export BENCH_NO_NIX=1
rc=0
/root/bench-run -o "$out" -d /dev/sda cpu memory crypto compress mixed disk long >"$out.stdout.log" 2>"$out.stderr.log" || rc=$?
echo "bench-run exit $rc" >"$out.exit.txt"
