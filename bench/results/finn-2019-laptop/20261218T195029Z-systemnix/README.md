# finn-2019-laptop, run 20261218T195029Z-systemnix

Third `bench-run` on the Dell Latitude E5450, started 2026-12-18T19:50:29Z (20:50:29 CET) on the
system deployed from SystemNix (generation 9 of 2026-12-18 20:38, host name `broadwell`): the
installed NixOS 27.05 with everything the owner's configuration adds by now, among it a labwc
desktop with a fullscreen `btop` updating twice a second, a Forgejo Actions runner and the
NetBird client. It is the third state of the same machine, after `20261211T194554Z-installer`
(the installer, run from RAM) and `20261212T025221Z-nixos` (the installed system, fifty minutes
after its first boot). It answers the open question of 2026-12-14: what the deployed
configuration costs against the bare installed system. Wall time was 2364 s (39 minutes) for 40
manifest rows: the warm-up and 39 tests, all with exit 0. `skipped.txt` is empty. There is no
Geekbench row (the runner selects it by its own name only).

## Machine

The same hardware as the two runs before (the machine table of the installer run applies): Dell
Latitude E5450, Intel Core i5-5300U (2 cores, 4 threads), 8 GiB RAM, Samsung SSD 850 EVO 500 GB as
`/dev/sda` (`environment/lscpu.txt`, `environment/dmidecode.txt`, `environment/lsblk.txt`).

## System state during the run

| Item | Value | Source |
| --- | --- | --- |
| System | NixOS 27.05 (Axolotl), `BUILD_ID="27.05.20261216.23bf328"` | `environment/os-release.txt` |
| System closure | `/nix/store/x09fygd8w6qpb6bfdbask24jppb16rgm-nixos-system-broadwell-27.05.20261216.23bf328` (SystemNix commit `46ddec35f`, booted 20:38:17 and verified: 109 `ok`, no `FAIL`) | `environment/cmdline.txt` (`init=`) |
| Kernel | 6.18.68 (the second run: 6.18.67) | `environment/uname.txt` |
| Host name | `broadwell` | `environment/uname.txt` |
| Kernel command line | `initrd=… init=… root=fstab loglevel=4 lsm=landlock,yama,bpf` | `environment/cmdline.txt` |
| cpufreq driver | `intel_cpufreq`, passive mode, `no_turbo` 0 | `environment/cpufreq.txt` |
| Governor | `schedutil` (500 MHz to 2900 MHz) | `environment/cpufreq.txt` |
| CPU vulnerabilities | mitigations on, as in the second run (`meltdown: Mitigation: PTI`, `spectre_v2: Mitigation: Retpolines; IBPB: conditional; …`); read after the run on the same boot, no `mitigations=` argument | run notes |
| Root filesystem | `/dev/sda2`, btrfs (`compress=zstd:3`, `noatime`, `ssd`), the disk under test; the system ran from it; `/tmp` is a directory of it | `environment/lsblk.txt`, run notes |
| Swap | `zram0`, 3.8G, `SwapTotal: 4003324 kB` | `environment/lsblk.txt`, `environment/memory.txt` |
| MemTotal | 8007472 kB | `environment/memory.txt` |
| I/O scheduler of the disk | `mq-deadline` (the installer: `noop`) | run notes |
| Desktop | the labwc desktop with its fullscreen btop (every 500 ms) was running; nothing was stopped | run notes |
| Also running | the NetBird daemon, the Forgejo runner (idle: no job), nscd, bluetooth, avahi, wpa_supplicant | run notes |
| How the runner was started | `systemd-run --unit=bench-run`, which ran `launcher/bench-on-laptop-systemnix.sh` | run notes |
| Tool store | the same two tool store paths as the two runs before, copied into this system's store | `environment/toolchain.txt` |
| Categories given to the runner | `cpu memory crypto compress mixed disk long` | `launcher/bench-on-laptop-systemnix.sh` |
| Disk argument | `-d /dev/sda` | `launcher/bench-on-laptop-systemnix.sh` |
| Seconds per timed test | 30 (`seconds: 30` in each raw file header) | `raw/` |
| Warm-up | 60 s, all cores | `manifest.tsv` row `warmup` |
| Power | on mains for the whole run, battery full (all 1141 samples) | `freq-temp.log` last column |
| Temperature at the start | CPU 53 C, the fan at 0 rpm (the second run started at 58 C) | `environment/sensors.txt` |
| One interruption | the NetBird daemon was restarted at 20:53:45, inside `stress-ng-cpu-max-all`, by the laptop's own NetBird watch, which was broken in this generation (below) | the laptop's journal |

`freq-temp.log` has 1141 samples taken every 2 s. The average MHz ranges from 629 to 2825 (mean
2121), and the highest temperature is 87 C (second run: 615 to 2833, mean 2019, highest 86 C).
Samples during a mixed workload, not a controlled thermal test.

The interruption in the last row: generation 9 carried the first version of the NetBird watch, a
timer that asks the daemon every five minutes whether it is connected. That version named the
client by its bare name, which a system service's PATH does not hold, so it read no state on
every run, counted the connected daemon as lost and restarted it on its third run (20:53:45),
then once an hour until its timer was stopped at 00:47. One restart of about four seconds fell
into this run, on all four threads busy, in one test of thirty seconds. The watch was fixed the
same night (SystemNix `docs/services/broadwell.md`, "The first night of the watch").

## Toolchain

Identical to the two runs before:

- `environment/toolchain-pin.txt` names the same nixpkgs revision,
  f13cc2263db2091fb4650f8029eb334455cbde33 (27.05.20261206.f13cc22).
- The tools came from the same two store paths, `1s55957nmayg26m6gx929qi323w9lm13-bench-tools`
  and `ywpfb83nqc7g4pr6wkvjlsl8z5y4245l-bench-tools-unixbench`.
- `environment/store-closure.txt` lists the same closure as the second run (no differing line).
- `environment/inputs.sha256` is identical to the second run's, so the generated inputs were the
  same bytes.
- Tool versions are the ones in the second README (sysbench 1.0.20, stress-ng 0.22.02, 7-Zip
  26.06, OpenSSL 3.5.9, zstd 1.5.7, xz 5.8.4, gzip 1.15, bzip2 1.0.8, hyperfine 2.0.0, fio 3.42,
  UnixBench 6.0.1, stressapptest 1.0.11); the full lines are in `environment/toolchain.txt`.

The toolchain flake could not be built on the days before this run: a dead-code fix of
2026-12-15 had removed `self` from its `outputs` function. It was restored as
`{ nixpkgs, ... }` on 2026-12-18, and the build gave the same two store paths again.

The runner is the maintained `bench-run` of the tree (`bench/bench-run` at SystemNix `46ddec35f`):
sha256 `15450676ec1380db0cf94718585368e3aa11b3e6cfa49db7d3aae638d8a7ee0a` (15,410 bytes). The
second run's runner is `34d8a3df5f2c92e861ee278860ebe3d4fe5d9f6190d4b9962050f6e2b3889a11`
(15,288 bytes). The two differ in two lint fixes alone (a shellcheck note for the command
templates, and `N=$(nproc)` declared before it is exported): every test registration and every
command that runs a test are identical.

## Headline numbers

Values are copied exactly from the raw files.

| Test | Number | Raw file |
| --- | --- | --- |
| sysbench cpu, 1 thread | events per second: 983.06 | `raw/002-sysbench-cpu-1.txt` |
| sysbench cpu, 4 threads | events per second: 2824.52 | `raw/003-sysbench-cpu-max.txt` |
| 7-Zip, 1 thread | Tot: 100 4719 4700 (usage %, R/U MIPS, rating MIPS) | `raw/019-7zip-1.txt` |
| 7-Zip, 4 threads | Tot: 352 3311 11526 | `raw/020-7zip-max.txt` |
| nbench integer index | INTEGER INDEX : 169.595 | `raw/036-nbench.txt` |
| nbench floating-point index | FLOATING-POINT INDEX: 181.499 | `raw/036-nbench.txt` |
| UnixBench, 1 copy | System Benchmarks Index Score 763.9 | `raw/037-unixbench.txt` |
| UnixBench, 4 copies | System Benchmarks Index Score 1710.4 | `raw/037-unixbench.txt` |
| stressapptest | Stats: Completed: 199622.00M in 30.00s 6653.34MB/s, with 0 hardware incidents, 0 errors | `raw/018-stressapptest.txt` |
| stressapptest status | Status: PASS - please verify no corrected errors | `raw/018-stressapptest.txt` |

The nbench indices are the ORIGINAL BYTEMARK RESULTS, baseline Pentium 90.

The three fio text files hold only the command, the start time and the exit code. The
numbers are in the JSON beside them (`jobs[].read`):

| fio test | read `bw_bytes` (bytes per second) | read `iops` | File |
| --- | --- | --- | --- |
| seqread 1M, libaio, queue depth 16 | 549533436 | 524.075924 | `raw/fio-seqread-1M-qd16.json` |
| randread 4k, psync, queue depth 1 | 42354914 | 10340.555315 | `raw/fio-randread-4k-qd1.json` |
| randread 4k, libaio, queue depth 32 | 396518631 | 96806.306456 | `raw/fio-randread-4k-qd32.json` |

## Comparison with the second run

"Installed" is `20261212T025221Z-nixos` (the installed NixOS 27.05 of 2026-12-09, kernel 6.18.67,
fifty minutes after its first boot) and "this run" is the system deployed from SystemNix six days
later (nixpkgs of 2026-12-16, kernel 6.18.68). Both used the same tool closure and the same
input bytes, ran from the same partition layout of the same disk, and ran on mains. Each system
was measured once, so a difference of a few percent is within what one run can show; only the
hyperfine rows carry their own spread.

### CPU

| Test | Metric | Installed (2026-12-12) | This run | Change |
| --- | --- | --- | --- | --- |
| sysbench cpu, 1 thread | events per second | 993.52 | 983.06 | -1.1% |
| sysbench cpu, 4 threads | events per second | 2833.92 | 2824.52 | -0.3% |
| sysbench threads, 4 threads | total events in the timed run | 31693 | 31398 | -0.9% |
| stress-ng cpu-1-all | bogo ops per second (real time) | 1244.13 | 1229.12 | -1.2% |
| stress-ng cpu-max-all | bogo ops per second (real time) | 3265.03 | 3151.33 | -3.5% |
| stress-ng cpu-1-ackermann | bogo ops per second (real time) | 1885.17 | 1856.02 | -1.5% |
| stress-ng cpu-1-crc16 | bogo ops per second (real time) | 854.59 | 848.07 | -0.8% |
| stress-ng cpu-1-fft | bogo ops per second (real time) | 1610.03 | 1565.96 | -2.7% |
| stress-ng cpu-1-matrixprod | bogo ops per second (real time) | 1229.32 | 1189.98 | -3.2% |
| 7-Zip, 1 thread | R/U MIPS | 4924 | 4719 | -4.2% |
| 7-Zip, 1 thread | rating MIPS | 4908 | 4700 | -4.2% |
| 7-Zip, 4 threads | R/U MIPS | 3434 | 3311 | -3.6% |
| 7-Zip, 4 threads | rating MIPS | 12245 | 11526 | -5.9% |
| nbench, INTEGER INDEX | index (BYTEmark baseline Pentium 90) | 170.980 | 169.595 | -0.8% |
| nbench, FLOATING-POINT INDEX | index (BYTEmark baseline Pentium 90) | 183.495 | 181.499 | -1.1% |
| nbench, MEMORY INDEX | index (BYTEmark baseline Pentium 90) | 46.722 | 46.522 | -0.4% |

### Memory

| Test | Metric | Installed (2026-12-12) | This run | Change |
| --- | --- | --- | --- | --- |
| stress-ng stream-1 | bogo ops per second (real time) | bogo ops per second (real time) | 360.72 | 345.34 | -4.3% |
| stress-ng stream-max | bogo ops per second (real time) | bogo ops per second (real time) | 1381.27 | 1350.65 | -2.2% |
| stress-ng memcpy-1 | bogo ops per second (real time) | bogo ops per second (real time) | 215.03 | 212.62 | -1.1% |
| stress-ng memcpy-max | bogo ops per second (real time) | bogo ops per second (real time) | 409.96 | 408.64 | -0.3% |
| stress-ng stream, 1 thread | MB read per second | MB read per second | 6547.80 | 6266.85 | -4.3% |
| sysbench memory read, 1 thread | MiB per second | MiB per second | 18132.08 | 17507.58 | -3.4% |
| sysbench memory write, 1 thread | MiB per second | MiB per second | 15834.23 | 15196.55 | -4.0% |
| stressapptest | MB per second (memory copy) | MB per second (memory copy) | 7052.04 | 6653.34 | -5.7% |

### Crypto

| Test | Metric | Installed (2026-12-12) | This run | Change |
| --- | --- | --- | --- | --- |
| openssl speed -evp sha256 | 16384-byte blocks, 1000s of bytes per second | 16384-byte blocks, 1000s of bytes per second | 365619.88k | 359705.26k | -1.6% |
| openssl speed -evp sha512 | 16384-byte blocks, 1000s of bytes per second | 16384-byte blocks, 1000s of bytes per second | 539437.74k | 532594.69k | -1.3% |
| openssl speed -evp AES-128-CBC | 16384-byte blocks, 1000s of bytes per second | 16384-byte blocks, 1000s of bytes per second | 647173.46k | 642280.11k | -0.8% |
| openssl speed -evp AES-256-CBC | 16384-byte blocks, 1000s of bytes per second | 16384-byte blocks, 1000s of bytes per second | 464464.55k | 460395.86k | -0.9% |
| openssl speed -evp AES-128-GCM | 16384-byte blocks, 1000s of bytes per second | 16384-byte blocks, 1000s of bytes per second | 2527057.24k | 2482705.75k | -1.8% |
| openssl speed -evp ChaCha20-Poly1305 | 16384-byte blocks, 1000s of bytes per second | 16384-byte blocks, 1000s of bytes per second | 1554066.09k | 1530336.60k | -1.5% |
| openssl speed, rsa2048 | sign/s | sign/s | 1397.0 | 1374.7 | -1.6% |
| openssl speed, rsa2048 | verify/s | verify/s | 47471.0 | 46624.3 | -1.8% |
| openssl speed, rsa4096 | sign/s | sign/s | 211.3 | 207.3 | -1.9% |
| openssl speed, rsa4096 | verify/s | verify/s | 13652.0 | 13339.0 | -2.3% |
| openssl speed, Ed25519 | sign/s | sign/s | 23369.7 | 22875.0 | -2.1% |
| openssl speed, Ed25519 | verify/s | verify/s | 7224.3 | 7098.7 | -1.7% |
| openssl speed, ECDSA P-256 | sign/s | sign/s | 34851.7 | 33498.0 | -3.9% |
| openssl speed, ECDSA P-256 | verify/s | verify/s | 12202.7 | 12025.7 | -1.5% |

### Compression (hyperfine, mean wall time of 3 runs, lower is better)

| Test | Metric | Installed (2026-12-12) | This run | Change |
| --- | --- | --- | --- | --- |
| compress random-zstd-1 | mean wall time | 24.0 ms | 24.9 ms | +3.7% |
| compress random-zstd-19 | mean wall time | 3.339 s | 3.505 s | +5.0% |
| compress random-xz-1 | mean wall time | 5.889 s | 6.211 s | +5.5% |
| compress random-xz-9 | mean wall time | 5.114 s | 5.390 s | +5.4% |
| compress random-gzip-6 | mean wall time | 515.7 ms | 531.9 ms | +3.1% |
| compress random-bzip2-9 | mean wall time | 2.476 s | 2.601 s | +5.0% |
| compress repeat-zstd-1 | mean wall time | 24.7 ms | 25.1 ms | +1.6% |
| compress repeat-zstd-19 | mean wall time | 616.2 ms | 666.2 ms | +8.1% |
| compress repeat-xz-1 | mean wall time | 5.830 s | 6.178 s | +6.0% |
| compress repeat-xz-9 | mean wall time | 2.352 s | 2.546 s | +8.2% |
| compress repeat-gzip-6 | mean wall time | 520.8 ms | 526.1 ms | +1.0% |
| compress repeat-bzip2-9 | mean wall time | 2.482 s | 2.588 s | +4.3% |

### UnixBench (index, higher is better)

| Test | Metric | Installed (2026-12-12) | This run | Change |
| --- | --- | --- | --- | --- |
| UnixBench, 1 copy | System Benchmarks Index Score | 775.8 | 763.9 | -1.5% |
| UnixBench, 4 copies | System Benchmarks Index Score | 1756.9 | 1710.4 | -2.6% |
| UnixBench 1 copy, Dhrystone 2 using register variables | index | 2234.0 | 2199.8 | -1.5% |
| UnixBench 1 copy, Double-Precision Whetstone | index | 880.3 | 869.4 | -1.2% |
| UnixBench 1 copy, Execl Throughput | index | 635.8 | 612.1 | -3.7% |
| UnixBench 1 copy, File Copy 1024 bufsize 2000 maxblocks | index | 904.5 | 873.9 | -3.4% |
| UnixBench 1 copy, File Copy 256 bufsize 500 maxblocks | index | 572.8 | 560.0 | -2.2% |
| UnixBench 1 copy, File Copy 4096 bufsize 8000 maxblocks | index | 1928.1 | 1908.1 | -1.0% |
| UnixBench 1 copy, Pipe Throughput | index | 692.0 | 675.5 | -2.4% |
| UnixBench 1 copy, Pipe-based Context Switching | index | 324.5 | 337.3 | +3.9% |
| UnixBench 1 copy, Process Creation | index | 461.4 | 468.7 | +1.6% |
| UnixBench 1 copy, Shell Scripts (1 concurrent) | index | 779.7 | 759.4 | -2.6% |
| UnixBench 1 copy, Shell Scripts (8 concurrent) | index | 1626.8 | 1570.0 | -3.5% |
| UnixBench 1 copy, System Call Overhead | index | 289.6 | 283.9 | -2.0% |
| UnixBench 4 copies, Dhrystone 2 using register variables | index | 4579.7 | 4547.3 | -0.7% |
| UnixBench 4 copies, Double-Precision Whetstone | index | 2851.5 | 2828.6 | -0.8% |
| UnixBench 4 copies, Execl Throughput | index | 1563.5 | 1484.4 | -5.1% |
| UnixBench 4 copies, File Copy 1024 bufsize 2000 maxblocks | index | 1831.8 | 1794.3 | -2.0% |
| UnixBench 4 copies, File Copy 256 bufsize 500 maxblocks | index | 1125.3 | 1110.2 | -1.3% |
| UnixBench 4 copies, File Copy 4096 bufsize 8000 maxblocks | index | 4056.1 | 3925.8 | -3.2% |
| UnixBench 4 copies, Pipe Throughput | index | 1530.0 | 1498.8 | -2.0% |
| UnixBench 4 copies, Pipe-based Context Switching | index | 1317.0 | 1283.9 | -2.5% |
| UnixBench 4 copies, Process Creation | index | 1412.9 | 1350.2 | -4.4% |
| UnixBench 4 copies, Shell Scripts (1 concurrent) | index | 1634.7 | 1573.0 | -3.8% |
| UnixBench 4 copies, Shell Scripts (8 concurrent) | index | 1703.9 | 1645.5 | -3.4% |
| UnixBench 4 copies, System Call Overhead | index | 638.9 | 624.5 | -2.3% |

### Disk (fio, read-only against the whole disk /dev/sda)

| Test | Metric | Installed (2026-12-12) | This run | Change |
| --- | --- | --- | --- | --- |
| fio seqread 1M, libaio, queue depth 16 | read MB per second | read MB per second | 391.4 | 549.5 | +40.4% |
| fio seqread 1M, libaio, queue depth 16 | read IOPS | read IOPS | 373.239202 | 524.075924 | +40.4% |
| fio randread 4k, psync, queue depth 1 | read MB per second | read MB per second | 46.1 | 42.4 | -8.0% |
| fio randread 4k, psync, queue depth 1 | read IOPS | read IOPS | 11246.033333 | 10340.555315 | -8.1% |
| fio randread 4k, libaio, queue depth 32 | read MB per second | read MB per second | 385.6 | 396.5 | +2.8% |
| fio randread 4k, libaio, queue depth 32 | read IOPS | read IOPS | 94130.962301 | 96806.306456 | +2.8% |

### How to read the differences

- **This run is one to six percent lower on every CPU, memory and crypto row.** The 16 CPU
  rows lie between -0.3% and -5.9% (the last is 7-Zip's rating MIPS with 4 threads), the 8
  memory rows between -0.3% and -5.7%, the 14 crypto rows between -0.8% and -3.9%. All 38 have
  the same sign, which is not the shape of noise around zero (the installer comparison had
  both signs).
- **Compression is 1% to 8% slower** on all twelve hyperfine rows (5.0% to 8.2% on seven).
- **UnixBench is 1.5% (1 copy) and 2.6% (4 copies) lower**; no single test stands out beyond
  Process Creation with 4 copies (-4.4%) and Execl Throughput with 4 copies (-5.1%), and
  Pipe-based Context Switching with 1 copy is higher (+3.9%).
- **The two systems differ in more than their kernel.** This one runs the fullscreen btop
  (every 500 ms), the NetBird daemon, the Forgejo runner and a second kernel build; the second
  run ran the plain desktop. None of that is large enough on its own for four percent, and the
  mean frequency was higher here (2121 against 2019 MHz), the temperatures the same (87 against
  86 C), the governor and the mitigations the same. The cause is not established: it is either
  the kernel and nixpkgs of a week later, or the sum of what the deployed system runs in the
  background, and one run of each cannot tell them apart. To tell them apart: stop the desktop
  and the two services on this system and run once more, or build the system of the second run
  again (nixpkgs of 2026-12-09) with today's desktop and services and run once more.
- **The disk rows disagree with each other.** The sequential read is 40% faster (549.5 against
  391.4 MB/s; the mean completion latency of a 1 MiB request 30 ms against 42 ms), the
  single-queued random read 8% slower, the deep-queued random read 2.8% faster. Both ran with
  `--direct=1` against the whole disk with the same scheduler (`mq-deadline`). The partition
  layout is the same and the disk now holds more (the system of 2026-12-18 with its store); an
  SSD's sequential read of blocks it has never rewritten against blocks it has is not the same
  test, and that is a candidate, not a cause.

## Rows that need an explanation

- `sysbench-mutex-max` finished in under a second (0 in whole seconds). The test does a fixed
  number of lock and unlock rounds, so its number is noisy, as in the two runs before.
- `compress-random-zstd-1` and `compress-repeat-zstd-1` took 24.9 ms and 25.1 ms per run
  (hyperfine mean of three runs); `manifest.tsv` shows whole seconds, so they read 0 and 1.
- `raw/023-zstd-bench.txt` (`zstd -b`) keeps the tool's progress control characters and is
  readable as text only, as in the two runs before.
- The fio tests were read-only (`fio --readonly`, checked by the launcher before it started)
  because the system under test lives on that disk. The installer ran them while all
  partitions were unmounted.
- `stress-ng-cpu-max-all` (20:53:30 to 20:54:00) ran while the NetBird daemon was restarted
  once (20:53:45 to about 20:53:49, on the same four threads). The row is -3.5% against the
  second run; the four seconds are at most a fifth of a percent of the row's time.

## Provenance and integrity

The directory was copied from the laptop on 2026-12-19 (01:11 CET) and verified file by
file: sha256 lists computed on the laptop and on the archive were identical for all 91 files.
Nothing in the run was edited. Raw is raw: a raw file that shows an error or an odd number
stays as it is. File modes were set to 0644 and 0755 when the files were archived (the run
created them as 0600 and 0700); the content is unchanged, which the hashes show.

`SHA256SUMS` covers the 91 files of the run: everything in the directory except `SHA256SUMS`
itself, `launcher/` and this `README.md`. Check it with:

`cd finn-2019-laptop/20261218T195029Z-systemnix && sha256sum -c SHA256SUMS`

`launcher/` holds the script that ran the benchmark, `bench-on-laptop-systemnix.sh`, the stdout,
stderr and exit files of the systemd unit that ran it, and `bench-run-outdir`, the file in
which the launcher wrote the path of its output directory. The stderr file is empty and the
exit file reads `bench-run exit 0`.

The comparison tables were produced by a script that reads the raw files of both runs,
`compare-installer-vs-nixos.sh` in the archive's top directory (it takes any two runs of the
same layout); the two 7-Zip rows were split by hand from its combined column.

As in the two runs before, what identifies one physical machine reads `<redacted>` in this
copy; the pool archive holds the originals.
