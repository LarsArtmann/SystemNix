# finn-2019-laptop, run 20261212T025221Z-nixos

Second `bench-run` on the Dell Latitude E5450, started 2026-12-12T02:52:21Z (UTC) on the
installed NixOS system (host name `broadwell`), about fifty minutes after that system first
booted from the disk. It is the comparison partner of `20261211T194554Z-installer`, the run
on the NixOS 24.11 installer before the disk was erased. Wall time was 2352 s (39 minutes)
for 40 manifest rows: the warm-up and 39 tests, all with exit 0. `skipped.txt` is empty.
There is no Geekbench row: the runner used here no longer selects Geekbench for the category
`mixed`.

## Machine

The same hardware as the installer run (the machine table there applies): Dell Latitude
E5450, Intel Core i5-5300U (2 cores, 4 threads), 8 GiB RAM, Samsung SSD 850 EVO 500 GB as
`/dev/sda` (`environment/dmidecode.txt`, `environment/lscpu.txt`, `environment/lsblk.txt`).

## System state during the run

| Item | Value | Source |
| --- | --- | --- |
| System | NixOS 27.05 (Axolotl), `BUILD_ID="27.05.20261209.a349d4b"` | `environment/os-release.txt` |
| System closure | `/nix/store/30qi8x63ba65xmpxicvap65ldw2cp07k-nixos-system-broadwell-27.05.20261209.a349d4b` | `environment/cmdline.txt` (`init=`) |
| Kernel | 6.18.67 | `environment/uname.txt` |
| Host name | `broadwell` | `environment/uname.txt` |
| Kernel command line | `initrd=… init=… root=fstab loglevel=4 lsm=landlock,yama,bpf` | `environment/cmdline.txt` |
| cpufreq driver | `intel_cpufreq` | `environment/cpufreq.txt` |
| Governor | `schedutil` (500 MHz to 2900 MHz) | `environment/cpufreq.txt` |
| Root filesystem | `/dev/sda2`, btrfs, the disk under test; the system ran from it | `environment/lsblk.txt` |
| Partitions on the disk | `sda1` 1G vfat (EFI), `sda2` 464.8G btrfs | `environment/lsblk.txt` |
| Swap | `zram0`, 3.8G, `SwapTotal: 4003324 kB`, 0 used at the start | `environment/memory.txt`, `environment/lsblk.txt` |
| MemTotal | 8007492 kB | `environment/meminfo.txt` |
| Desktop | the labwc desktop the system starts by default was running; nothing was stopped | run notes |
| How the runner was started | `systemd-run --unit=bench-run`, which ran `launcher/bench-on-laptop-nixos.sh` | run notes |
| Tool store | the same two tool store paths, copied into the installed system's store | `environment/toolchain.txt` |
| Categories given to the runner | `cpu memory crypto compress mixed disk long` | `launcher/bench-on-laptop-nixos.sh` |
| Disk argument | `-d /dev/sda` | `launcher/bench-on-laptop-nixos.sh` |
| Seconds per timed test | 30 (`seconds: 30` in each raw file header) | `raw/` |
| Warm-up | 60 s, all cores | `manifest.tsv` row `warmup` |
| Power | on mains for the whole run, battery full (all 1134 samples) | `freq-temp.log` last column |
| Temperature at the start | CPU 58 C (the installer run started at CPU 48 C) | `environment/sensors.txt` |

`freq-temp.log` has 1134 samples taken every 2 s: timestamp, average MHz over the 4 CPUs,
hottest sensor in C and the power supply state. The average MHz ranges from a minimum of
615 MHz to a maximum of 2833 MHz (mean 2020 MHz), and the highest temperature is 86 C
(installer run: 574 to 2841 MHz, mean 2084 MHz, highest 83 C). Samples during a mixed
workload, not a controlled thermal test.

## Toolchain

Identical to the installer run:

- `environment/toolchain-pin.txt` names the same nixpkgs revision,
  f13cc2263db2091fb4650f8029eb334455cbde33 (27.05.20261206.f13cc22).
- The tools came from the same two store paths, `1s55957nmayg26m6gx929qi323w9lm13-bench-tools`
  and `ywpfb83nqc7g4pr6wkvjlsl8z5y4245l-bench-tools-unixbench`.
- `environment/store-closure.txt` lists the same closure as the installer run (no differing
  line).
- `environment/inputs.sha256` is identical, so the generated inputs were the same bytes.
- Tool versions are the ones in the installer README (sysbench 1.0.20, stress-ng 0.22.02,
  7-Zip 26.06, OpenSSL 3.5.9, zstd 1.5.7, xz 5.8.4, gzip 1.15, bzip2 1.0.8, hyperfine 2.0.0,
  fio 3.42, UnixBench 6.0.1, stressapptest 1.0.11); the full lines are in
  `environment/toolchain.txt`.

The runner is a newer `bench-run`: sha256
`34d8a3df5f2c92e861ee278860ebe3d4fe5d9f6190d4b9962050f6e2b3889a11` (15,288 bytes) against
`b17865bb1d4fd57d577cdf220c7764fa1de9a8ec26aa21f654331179771cc647` (14,634 bytes) in the
installer run. The two differ in 23 lines, all in test selection: Geekbench is selected only
by its own name, and a test whose tool is not on PATH goes to `skipped.txt` instead of the
manifest. The commands that run the tests are unchanged. That is why this run has 40 rows
(the warm-up and 39 tests) where the installer run has 41 (the warm-up, 39 tests and the
failed `geekbench` row).

## Headline numbers

Values are copied exactly from the raw files.

| Test | Number | Raw file |
| --- | --- | --- |
| sysbench cpu, 1 thread | events per second: 993.52 | `raw/002-sysbench-cpu-1.txt` |
| sysbench cpu, 4 threads | events per second: 2833.92 | `raw/003-sysbench-cpu-max.txt` |
| 7-Zip, 1 thread | Tot: 100 4924 4908 (usage %, R/U MIPS, rating MIPS) | `raw/019-7zip-1.txt` |
| 7-Zip, 4 threads | Tot: 361 3434 12245 | `raw/020-7zip-max.txt` |
| nbench integer index | INTEGER INDEX : 170.980 | `raw/036-nbench.txt` |
| nbench floating-point index | FLOATING-POINT INDEX: 183.495 | `raw/036-nbench.txt` |
| UnixBench, 1 copy | System Benchmarks Index Score 775.8 | `raw/037-unixbench.txt` |
| UnixBench, 4 copies | System Benchmarks Index Score 1756.9 | `raw/037-unixbench.txt` |
| stressapptest | Stats: Completed: 211586.00M in 30.00s 7052.04MB/s, with 0 hardware incidents, 0 errors | `raw/018-stressapptest.txt` |
| stressapptest status | Status: PASS - please verify no corrected errors | `raw/018-stressapptest.txt` |

The nbench indices are the ORIGINAL BYTEMARK RESULTS, baseline Pentium 90.

The three fio text files hold only the command, the start time and the exit code. The
numbers are in the JSON beside them (`jobs[].read`):

| fio test | read `bw_bytes` (bytes per second) | read `iops` | File |
| --- | --- | --- | --- |
| seqread 1M, libaio, queue depth 16 | 391369669 | 373.239202 | `raw/fio-seqread-1M-qd16.json` |
| randread 4k, psync, queue depth 1 | 46063752 | 11246.033333 | `raw/fio-randread-4k-qd1.json` |
| randread 4k, libaio, queue depth 32 | 385560421 | 94130.962301 | `raw/fio-randread-4k-qd32.json` |

## Comparison with the installer run

"Installer" is `20261211T194554Z-installer` (NixOS 24.11 installer, kernel 6.6.87, run from
RAM, disk still holding Windows) and "this run" is the installed system (kernel 6.18.67).
Both used the same tool closure and the same input bytes and ran on mains. Each system was
measured once, so a difference of a few percent is within what one run can show; only the
hyperfine rows carry their own spread.

### CPU

| Test | Metric | Installer | This run | Change |
| --- | --- | --- | --- | --- |
| sysbench cpu, 1 thread | events per second | 992.59 | 993.52 | +0.1% |
| sysbench cpu, 4 threads | events per second | 2839.60 | 2833.92 | -0.2% |
| sysbench threads, 4 threads | total events in the timed run | 40510 | 31693 | -21.8% |
| stress-ng cpu-1-all | bogo ops per second (real time) | 1248.09 | 1244.13 | -0.3% |
| stress-ng cpu-max-all | bogo ops per second (real time) | 3255.09 | 3265.03 | +0.3% |
| stress-ng cpu-1-ackermann | bogo ops per second (real time) | 1885.08 | 1885.17 | +0.0% |
| stress-ng cpu-1-crc16 | bogo ops per second (real time) | 854.86 | 854.59 | -0.0% |
| stress-ng cpu-1-fft | bogo ops per second (real time) | 1609.01 | 1610.03 | +0.1% |
| stress-ng cpu-1-matrixprod | bogo ops per second (real time) | 1242.56 | 1229.32 | -1.1% |
| 7-Zip, 1 thread | R/U MIPS | 4856 | 4924 | +1.4% |
| 7-Zip, 1 thread | rating MIPS | 4836 | 4908 | +1.5% |
| 7-Zip, 4 threads | R/U MIPS | 3326 | 3434 | +3.2% |
| 7-Zip, 4 threads | rating MIPS | 11873 | 12245 | +3.1% |
| nbench, INTEGER INDEX | index (BYTEmark baseline Pentium 90) | 174.005 | 170.980 | -1.7% |
| nbench, FLOATING-POINT INDEX | index (BYTEmark baseline Pentium 90) | 184.477 | 183.495 | -0.5% |
| nbench, MEMORY INDEX | index (BYTEmark baseline Pentium 90) | 48.685 | 46.722 | -4.0% |

### Memory

| Test | Metric | Installer | This run | Change |
| --- | --- | --- | --- | --- |
| stress-ng stream-1 | bogo ops per second (real time) | 354.08 | 360.72 | +1.9% |
| stress-ng stream-max | bogo ops per second (real time) | 1382.56 | 1381.27 | -0.1% |
| stress-ng memcpy-1 | bogo ops per second (real time) | 215.31 | 215.03 | -0.1% |
| stress-ng memcpy-max | bogo ops per second (real time) | 410.74 | 409.96 | -0.2% |
| stress-ng stream, 1 thread | MB read per second | 6427.10 | 6547.80 | +1.9% |
| sysbench memory read, 1 thread | MiB per second | 18155.72 | 18132.08 | -0.1% |
| sysbench memory write, 1 thread | MiB per second | 15845.20 | 15834.23 | -0.1% |
| stressapptest | MB per second (memory copy) | 6942.29 | 7052.04 | +1.6% |

### Crypto

| Test | Metric | Installer | This run | Change |
| --- | --- | --- | --- | --- |
| openssl speed -evp sha256 | 16384-byte blocks, 1000s of bytes per second | 365641.73k | 365619.88k | -0.0% |
| openssl speed -evp sha512 | 16384-byte blocks, 1000s of bytes per second | 539557.89k | 539437.74k | -0.0% |
| openssl speed -evp AES-128-CBC | 16384-byte blocks, 1000s of bytes per second | 647604.91k | 647173.46k | -0.1% |
| openssl speed -evp AES-256-CBC | 16384-byte blocks, 1000s of bytes per second | 464360.79k | 464464.55k | +0.0% |
| openssl speed -evp AES-128-GCM | 16384-byte blocks, 1000s of bytes per second | 2519225.69k | 2527057.24k | +0.3% |
| openssl speed -evp ChaCha20-Poly1305 | 16384-byte blocks, 1000s of bytes per second | 1527305.56k | 1554066.09k | +1.8% |
| openssl speed, rsa2048 | sign/s | 1400.0 | 1397.0 | -0.2% |
| openssl speed, rsa2048 | verify/s | 47971.0 | 47471.0 | -1.0% |
| openssl speed, rsa4096 | sign/s | 210.7 | 211.3 | +0.3% |
| openssl speed, rsa4096 | verify/s | 13627.3 | 13652.0 | +0.2% |
| openssl speed, Ed25519 | sign/s | 23421.0 | 23369.7 | -0.2% |
| openssl speed, Ed25519 | verify/s | 7230.0 | 7224.3 | -0.1% |
| openssl speed, ECDSA P-256 | sign/s | 34934.7 | 34851.7 | -0.2% |
| openssl speed, ECDSA P-256 | verify/s | 12241.0 | 12202.7 | -0.3% |

### Compression (hyperfine, mean wall time of 3 runs, lower is better)

| Test | Metric | Installer | This run | Change |
| --- | --- | --- | --- | --- |
| compress random-zstd-1 | mean wall time | 24.2 ms | 24.0 ms | -0.8% |
| compress random-zstd-19 | mean wall time | 3.425 s | 3.339 s | -2.5% |
| compress random-xz-1 | mean wall time | 6.011 s | 5.889 s | -2.0% |
| compress random-xz-9 | mean wall time | 5.279 s | 5.114 s | -3.1% |
| compress random-gzip-6 | mean wall time | 525.7 ms | 515.7 ms | -1.9% |
| compress random-bzip2-9 | mean wall time | 2.502 s | 2.476 s | -1.0% |
| compress repeat-zstd-1 | mean wall time | 24.2 ms | 24.7 ms | +2.1% |
| compress repeat-zstd-19 | mean wall time | 650.3 ms | 616.2 ms | -5.2% |
| compress repeat-xz-1 | mean wall time | 6.018 s | 5.830 s | -3.1% |
| compress repeat-xz-9 | mean wall time | 2.436 s | 2.352 s | -3.4% |
| compress repeat-gzip-6 | mean wall time | 524.3 ms | 520.8 ms | -0.7% |
| compress repeat-bzip2-9 | mean wall time | 2.500 s | 2.482 s | -0.7% |

### UnixBench (index, higher is better)

| Test | Metric | Installer | This run | Change |
| --- | --- | --- | --- | --- |
| UnixBench, 1 copy | System Benchmarks Index Score | 980.0 | 775.8 | -20.8% |
| UnixBench, 4 copies | System Benchmarks Index Score | 2409.8 | 1756.9 | -27.1% |
| UnixBench 1 copy, Dhrystone 2 using register variables | index | 2231.6 | 2234.0 | +0.1% |
| UnixBench 1 copy, Double-Precision Whetstone | index | 880.4 | 880.3 | -0.0% |
| UnixBench 1 copy, Execl Throughput | index | 626.9 | 635.8 | +1.4% |
| UnixBench 1 copy, File Copy 1024 bufsize 2000 maxblocks | index | 1943.4 | 904.5 | -53.5% |
| UnixBench 1 copy, File Copy 256 bufsize 500 maxblocks | index | 1306.6 | 572.8 | -56.2% |
| UnixBench 1 copy, File Copy 4096 bufsize 8000 maxblocks | index | 3279.5 | 1928.1 | -41.2% |
| UnixBench 1 copy, Pipe Throughput | index | 816.0 | 692.0 | -15.2% |
| UnixBench 1 copy, Pipe-based Context Switching | index | 280.7 | 324.5 | +15.6% |
| UnixBench 1 copy, Process Creation | index | 468.6 | 461.4 | -1.5% |
| UnixBench 1 copy, Shell Scripts (1 concurrent) | index | 788.5 | 779.7 | -1.1% |
| UnixBench 1 copy, Shell Scripts (8 concurrent) | index | 1654.9 | 1626.8 | -1.7% |
| UnixBench 1 copy, System Call Overhead | index | 546.3 | 289.6 | -47.0% |
| UnixBench 4 copies, Dhrystone 2 using register variables | index | 4608.8 | 4579.7 | -0.6% |
| UnixBench 4 copies, Double-Precision Whetstone | index | 2851.9 | 2851.5 | -0.0% |
| UnixBench 4 copies, Execl Throughput | index | 1558.7 | 1563.5 | +0.3% |
| UnixBench 4 copies, File Copy 1024 bufsize 2000 maxblocks | index | 5068.4 | 1831.8 | -63.9% |
| UnixBench 4 copies, File Copy 256 bufsize 500 maxblocks | index | 3322.3 | 1125.3 | -66.1% |
| UnixBench 4 copies, File Copy 4096 bufsize 8000 maxblocks | index | 7295.2 | 4056.1 | -44.4% |
| UnixBench 4 copies, Pipe Throughput | index | 2044.9 | 1530.0 | -25.2% |
| UnixBench 4 copies, Pipe-based Context Switching | index | 1036.1 | 1317.0 | +27.1% |
| UnixBench 4 copies, Process Creation | index | 1601.3 | 1412.9 | -11.8% |
| UnixBench 4 copies, Shell Scripts (1 concurrent) | index | 1676.2 | 1634.7 | -2.5% |
| UnixBench 4 copies, Shell Scripts (8 concurrent) | index | 1710.7 | 1703.9 | -0.4% |
| UnixBench 4 copies, System Call Overhead | index | 1566.1 | 638.9 | -59.2% |

### Disk (fio, read-only against the whole disk /dev/sda)

| Test | Metric | Installer | This run | Change |
| --- | --- | --- | --- | --- |
| fio seqread 1M, libaio, queue depth 16 | read MB per second | 113.4 | 391.4 | +245.1% |
| fio seqread 1M, libaio, queue depth 16 | read IOPS | 108.175308 | 373.239202 | +245.0% |
| fio randread 4k, psync, queue depth 1 | read MB per second | 24.2 | 46.1 | +90.5% |
| fio randread 4k, psync, queue depth 1 | read IOPS | 5910.536315 | 11246.033333 | +90.3% |
| fio randread 4k, libaio, queue depth 32 | read MB per second | 106.8 | 385.6 | +261.0% |
| fio randread 4k, libaio, queue depth 32 | read IOPS | 26071.197627 | 94130.962301 | +261.1% |

### How to read the differences

- **CPU, memory, crypto and compression are the same machine.** Every row of those four
  sections lies within 5.2% except one: `sysbench threads` completed 21.8% fewer events
  (40510 against 31693). The twelve hyperfine rows are 0.7% to 5.2% shorter on the installed
  system in eleven cases and 2.1% longer in one.
- **The UnixBench composite score is 20.8% (1 copy) and 27.1% (4 copies) lower, and the drop
  sits in five tests.** The three File Copy tests are 41% to 66% lower, Pipe Throughput 15%
  and 25%, System Call Overhead 47% and 59%. For 4 copies only, Process Creation is 11.8%
  lower. Dhrystone, Whetstone, Execl Throughput and the two Shell Scripts tests are within
  2.5%, and Pipe-based Context Switching is higher, 16% and 27%.
- **File Copy measured two different places to write.** UnixBench wrote its scratch files
  under `/tmp/bench-run-input.*` in both runs (`raw/037-unixbench.txt`, "File I/O tests"). On
  the installer that is RAM. On the installed system `/tmp` is a directory of the btrfs root
  on the SSD (`/dev/sda2`, `compress=zstd:3`), probed on 2026-12-12 with `findmnt /tmp`
  (no separate mount). The installer numbers are writes to memory; these are writes to a
  compressed copy-on-write filesystem on disk. That is a difference between the two systems,
  not of the hardware.
- **System Call Overhead and Pipe Throughput are not explained.** The two kernels differ
  (6.6.87 and 6.18.67). The installed kernel was started without a `mitigations=` argument
  and runs with its mitigations on (`meltdown: Mitigation: PTI`, `spectre_v2: Mitigation:
  Retpolines; ...`, read from `/sys/devices/system/cpu/vulnerabilities/` on 2026-12-12, same
  boot); the installer's state was not recorded, so this is a candidate, not a cause.
- **The three fio tests read 1.9 to 3.6 times faster on the installed system.** Both runs
  used `--direct=1` against the whole disk `/dev/sda`, so the page cache served neither. The
  disk is the same (serial `S21JNXAGA07919B`). What differs: the installer kernel was started
  with `elevator=noop`, the installed system uses `mq-deadline` (probed on 2026-12-12); the
  installer ran from RAM with no partition of the disk mounted, the installed system was
  running from it; and the disk now holds btrfs where it held NTFS. The mean completion
  latency of a 1 MiB sequential read request was 147 ms on the installer and 42 ms here
  (`clat_ns` mean in `raw/fio-seqread-1M-qd16.json`). This was not investigated further.
- **The desktop was up.** The installed system starts a labwc desktop by default and it ran
  during this run; the installer run had its desktop stopped. It is not visible in the
  CPU-bound rows, which agree within 3.2%.

## Rows that need an explanation

- `sysbench-mutex-max` finished in 0.122 s. The test does a fixed number of lock and unlock
  rounds, so its number is noisy, here as in the installer run.
- `compress-random-zstd-1` and `compress-repeat-zstd-1` took 24 ms and 24.7 ms per run
  (hyperfine mean of three runs); `manifest.tsv` shows whole seconds, so they read 1 and 0.
- `raw/023-zstd-bench.txt` (`zstd -b`) keeps the tool's progress control characters and is
  readable as text only, as in the installer run.
- The fio tests were read-only (`fio --readonly`, checked by the launcher before it started)
  because the system under test lives on that disk. The installer ran them while all
  partitions were unmounted.

## Provenance and integrity

The directory was copied from the laptop on 2026-12-12 (17:26 CET) and verified file by
file: sha256 lists computed on the laptop and on the archive were identical for all 91 files.
Nothing in the run was edited. Raw is raw: a raw file that shows an error or an odd number
stays as it is. File modes were set to 0644 and 0755 when the files were archived (the run
created them as 0600 and 0700); the content is unchanged, which the hashes show.

`SHA256SUMS` covers the 91 files of the run: everything in the directory except `SHA256SUMS`
itself, `launcher/` and this `README.md`. Check it with:

`cd finn-2019-laptop/20261212T025221Z-nixos && sha256sum -c SHA256SUMS`

`launcher/` holds the script that ran the benchmark, `bench-on-laptop-nixos.sh`, the stdout,
stderr and exit files of the systemd unit that ran it, and `bench-run-outdir`, the file in
which the launcher wrote the path of its output directory. The stderr file is empty and the
exit file reads `bench-run exit 0`.

The comparison tables were produced by a script that reads the raw files of both runs,
`compare-installer-vs-nixos.sh` in the archive's top directory.
