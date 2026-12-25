#!/run/current-system/sw/bin/bash
# Starts the second benchmark run on the Pi: the watchdog first, then the run.
# Refuses to start when a unit of either name is active or a bench process is left.
export PATH=/run/current-system/sw/bin
for unit in bench-watchdog bench-run; do
  state=$(systemctl is-active "$unit" 2>&1)
  [[ $state == active ]] && {
    echo "REFUSED: $unit is $state"; exit 3
  }
done
left=$(pgrep -f '^/root/bench-run|nix shell|7zz b|stressapptest|ubench' | tr '\n' ' ')
[[ -n $left ]] && {
  echo "REFUSED: processes left: $left"; exit 3
}
echo "before: $(bash /root/pi-sample.sh)"
systemctl reset-failed bench-watchdog.service bench-run.service 2>/dev/null
systemd-run --unit=bench-watchdog /run/current-system/sw/bin/bash /root/bench-watchdog.sh || {
  echo "REFUSED: the watchdog unit did not start"; exit 4
}
sleep 2
systemd-run --unit=bench-run -p MemoryMax=330M -p MemorySwapMax=64M -p OOMPolicy=continue -p OOMScoreAdjust=1000 /run/current-system/sw/bin/bash /root/bench-on-pi.sh || {
  echo "FAILED: the run unit did not start"
  systemctl stop bench-watchdog.service; exit 4
}
sleep 8
echo "watchdog: $(systemctl is-active bench-watchdog), log: $(tr '\n' '|' </root/bench-watchdog.log)"
echo "run: $(systemctl is-active bench-run)"
systemctl show bench-run -p MemoryMax -p MemorySwapMax -p OOMPolicy -p OOMScoreAdjust -p ControlGroup | tr '\n' ' '
echo
echo "out dir: $(cat /root/bench-run-outdir 2>/dev/null)"
echo "launcher: $(sha256sum /root/bench-on-pi.sh | cut -c1-16) runner: $(sha256sum /root/bench-run | cut -c1-16)"
echo "after 8 s: $(bash /root/pi-sample.sh)"
