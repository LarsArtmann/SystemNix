#!/usr/bin/env bash
# compare.sh <installer-run-dir> <nixos-run-dir>  -> markdown tables on stdout
set -euo pipefail
A=$1
B=$2
row() {
  local test=$1 metric=$2 a=$3 b=$4
  local pct
  pct=$(awk -v a="$a" -v b="$b" 'BEGIN { if (a == "" || b == "" || a + 0 == 0) print "n/a"; else printf "%+.1f%%", (b / a - 1) * 100 }')
  printf '| %s | %s | %s | %s | %s |\n' "$test" "$metric" "$a" "$b" "$pct"
}
sysb() {
  grep -h -m1 'events per second:' "$1/raw/$2" | awk '{ print $NF }'
}
stress() {
  grep -h -E 'metrc: \[[0-9]+\] [a-z0-9]+ +[0-9]+ ' "$1/raw/$2.txt" | awk 'NR == 1 { print $9 }'
}
ev() {
  grep -h -m1 -F "$2" "$1/raw/$3" | awk '{ print $NF }'
}
mibsec() {
  grep -h -m1 'MiB transferred' "$1/raw/$2" | sed -E 's/.*\(([0-9.]+) MiB\/sec\).*/\1/'
}
sat() {
  grep -h -m1 'Stats: Completed:' "$1/raw/018-stressapptest.txt" | awk '{ print $7 }' | sed 's/MB\/s,$//'
}
hyper() {
  grep -h -m1 'Wall Time' "$1"/raw/*-"$2".txt | awk '{ print $3 " " $4 }'
}
evp() {
  awk -v alg="$2" '/^version:/{p = 1; next} p && NF == 7 && tolower($1) == tolower(alg) { print $NF; exit }' "$1/raw/021-openssl-symmetric.txt"
}
asym() {
  awk -v lit="$2" -v k="$3" 'index($0, lit) && $NF ~ /^[0-9.]+$/ { line = $0 } END { n = split(line, f, /[ ]+/); print f[n - 2 + k] }' "$1/raw/022-openssl-asymmetric.txt"
}
fio() {
  /run/current-system/sw/bin/jq -r --arg k "$2" '.jobs[0].read[$k]' "$1/raw/$3"
}
mbps() {
  awk -v v="$1" 'BEGIN { printf "%.1f", v / 1000000 }'
}
# The disk a run's fio tests read, as the tool recorded it (/dev/sda on the laptop, /dev/mmcblk0 on the Pi).
fio_disk() {
  /run/current-system/sw/bin/jq -r '.jobs[0]["job options"].filename' "$1/raw/fio-seqread-1M-qd16.json" 2>/dev/null || echo '?'
}
ub() {
  awk '
    /System Benchmarks Index Values/ { blk++; active = 1; next }
    /System Benchmarks Index Score/ { active = 0; next }
    active && $NF ~ /^[0-9.]+$/ && $(NF - 2) ~ /^[0-9.]+$/ {
      line = $0
      sub(/[ \t]+[0-9.]+[ \t]+[0-9.]+[ \t]+[0-9.]+[ \t]*$/, "", line)
      sub(/^[ \t]+/, "", line)
      gsub(/[ \t]+/, " ", line)
      printf "%d\t%s\t%s\n", blk, line, $NF
    }' "$1/raw/037-unixbench.txt"
}
score() {
  grep -h 'System Benchmarks Index Score' "$1/raw/037-unixbench.txt" | awk '{ print $NF }'
}
seven() {
  grep -h -m1 '^Tot: ' "$1/raw/$2" | awk '{ print $3 " " $4 }'
}
streamrate() {
  grep -h -m1 'memory rate:' "$1/raw/012-stress-ng-stream-1.txt" | awk '{ print $7 }'
}

echo "## CPU"
row 'sysbench cpu, 1 thread' 'events per second' "$(sysb "$A" 002-sysbench-cpu-1.txt)" "$(sysb "$B" 002-sysbench-cpu-1.txt)"
row 'sysbench cpu, 4 threads' 'events per second' "$(sysb "$A" 003-sysbench-cpu-max.txt)" "$(sysb "$B" 003-sysbench-cpu-max.txt)"
row 'sysbench threads, 4 threads' 'total events in the timed run' "$(ev "$A" 'total number of events:' 004-sysbench-threads-max.txt)" "$(ev "$B" 'total number of events:' 004-sysbench-threads-max.txt)"
for t in 006-stress-ng-cpu-1-all 007-stress-ng-cpu-max-all 008-stress-ng-cpu-1-ackermann 009-stress-ng-cpu-1-crc16 010-stress-ng-cpu-1-fft 011-stress-ng-cpu-1-matrixprod; do
  row "stress-ng ${t#*-stress-ng-}" 'bogo ops per second (real time)' "$(stress "$A" "$t")" "$(stress "$B" "$t")"
done
for spec in '019-7zip-1.txt|7-Zip, 1 thread' '020-7zip-max.txt|7-Zip, 4 threads'; do
  f=${spec%%|*}
  name=${spec#*|}
  printf '| %s | R/U MIPS, rating MIPS | %s | %s | |\n' "$name" "$(seven "$A" "$f")" "$(seven "$B" "$f")"
done
for k in 'INTEGER INDEX' 'FLOATING-POINT INDEX' 'MEMORY INDEX'; do
  row "nbench, $k" 'index (BYTEmark baseline Pentium 90)' "$(ev "$A" "$k" 036-nbench.txt)" "$(ev "$B" "$k" 036-nbench.txt)"
done
echo
echo "## Memory"
for t in 012-stress-ng-stream-1 013-stress-ng-stream-max 014-stress-ng-memcpy-1 015-stress-ng-memcpy-max; do
  row "stress-ng ${t#*-stress-ng-}" 'bogo ops per second (real time)' "$(stress "$A" "$t")" "$(stress "$B" "$t")"
done
row 'stress-ng stream, 1 thread' 'MB read per second' "$(streamrate "$A")" "$(streamrate "$B")"
row 'sysbench memory read, 1 thread' 'MiB per second' "$(mibsec "$A" 016-sysbench-memory-read-1.txt)" "$(mibsec "$B" 016-sysbench-memory-read-1.txt)"
row 'sysbench memory write, 1 thread' 'MiB per second' "$(mibsec "$A" 017-sysbench-memory-write-1.txt)" "$(mibsec "$B" 017-sysbench-memory-write-1.txt)"
row 'stressapptest' 'MB per second (memory copy)' "$(sat "$A")" "$(sat "$B")"
echo
echo "## Crypto"
for alg in sha256 sha512 AES-128-CBC AES-256-CBC AES-128-GCM ChaCha20-Poly1305; do
  row "openssl speed -evp $alg" '16384-byte blocks, 1000s of bytes per second' "$(evp "$A" "$alg")" "$(evp "$B" "$alg")"
done
for spec in 'rsa2048|rsa2048 sign/s|1' 'rsa2048|rsa2048 verify/s|2' 'rsa4096|rsa4096 sign/s|1' 'rsa4096|rsa4096 verify/s|2' 'EdDSA (Ed25519)|Ed25519 sign/s|1' 'EdDSA (Ed25519)|Ed25519 verify/s|2' 'ecdsa (nistp256)|ECDSA P-256 sign/s|1' 'ecdsa (nistp256)|ECDSA P-256 verify/s|2'; do
  IFS='|' read -r lit metric k <<<"$spec"
  row "openssl speed, ${metric% *}" "${metric##* }" "$(asym "$A" "$lit" "$k")" "$(asym "$B" "$lit" "$k")"
done
echo
echo "## Compression (hyperfine, mean wall time of 3 runs, lower is better)"
for t in random-zstd-1 random-zstd-19 random-xz-1 random-xz-9 random-gzip-6 random-bzip2-9 repeat-zstd-1 repeat-zstd-19 repeat-xz-1 repeat-xz-9 repeat-gzip-6 repeat-bzip2-9; do
  a=$(hyper "$A" "compress-$t")
  b=$(hyper "$B" "compress-$t")
  pct=$(awk -v a="${a% *}" -v ua="${a#* }" -v b="${b% *}" -v ub="${b#* }" 'BEGIN { if (ua == "s") a *= 1000; if (ub == "s") b *= 1000; printf "%+.1f%%", (b / a - 1) * 100 }')
  printf '| compress %s | %s | %s | %s |\n' "$t" "$a" "$b" "$pct"
done
echo
echo "## UnixBench (index, higher is better)"
row 'UnixBench, 1 copy' 'System Benchmarks Index Score' "$(score "$A" | sed -n 1p)" "$(score "$B" | sed -n 1p)"
row 'UnixBench, 4 copies' 'System Benchmarks Index Score' "$(score "$A" | sed -n 2p)" "$(score "$B" | sed -n 2p)"
echo
paste <(ub "$A") <(ub "$B") | awk -F'\t' '{ c = ($1 == 1 ? "1 copy" : "4 copies"); printf "| UnixBench %s, %s | index | %s | %s | %+.1f%% |\n", c, $2, $3, $6, ($6 / $3 - 1) * 100 }'
echo
echo "## Disk (fio, read-only against the whole disk $(fio_disk "$A") in the first run, $(fio_disk "$B") in the second)"
for spec in 'fio-seqread-1M-qd16|seqread 1M, libaio, queue depth 16' 'fio-randread-4k-qd1|randread 4k, psync, queue depth 1' 'fio-randread-4k-qd32|randread 4k, libaio, queue depth 32'; do
  f=${spec%%|*}
  name=${spec#*|}
  a=$(fio "$A" bw_bytes "$f.json")
  b=$(fio "$B" bw_bytes "$f.json")
  row "fio $name" 'read MB per second' "$(mbps "$a")" "$(mbps "$b")"
  row "fio $name" 'read IOPS' "$(fio "$A" iops "$f.json")" "$(fio "$B" iops "$f.json")"
done
