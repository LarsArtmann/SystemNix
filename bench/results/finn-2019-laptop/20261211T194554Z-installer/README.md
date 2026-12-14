# finn-2019-laptop, run 20261211T194554Z-installer

First `bench-run` on the Dell Latitude E5450, started 2026-12-11T19:45:54Z (UTC) on the stock
NixOS 24.11 installer (booted from a USB stick), while the disk still held the old Windows
installation. Wall time was 2354 s (39 minutes) for 41 manifest rows: 40 with exit 0 and
`geekbench` with exit 127, because the tool was not on the laptop. There is no Geekbench number
for this machine.

## Machine

The archive keeps the name `finn-2019-laptop` because that is the name of this machine's other
archives on the same file server (a data copy and a full disk image). The hardware is a 2015
model (the BIOS is dated 30 July 2015); the year in the name is the one the owner uses for the
machine.

| Item | Value | Source |
| --- | --- | --- |
| System | Dell Inc. Latitude E5450 | `environment/dmidecode.txt` |
| BIOS | Dell Inc. A08, 07/30/2015 | `environment/dmidecode.txt` |
| CPU | Intel(R) Core(TM) i5-5300U CPU @ 2.30GHz (Broadwell) | `environment/lscpu.txt` |
| Cores, threads | 2 cores, 2 threads per core, 4 CPUs | `environment/lscpu.txt` |
| Cache | L1d 64 KiB, L1i 64 KiB, L2 512 KiB (2 instances each), L3 3 MiB | `environment/lscpu.txt` |
| CPU frequency range | 500 MHz to 2900 MHz | `environment/lscpu.txt` |
| RAM | 8 GiB, one Samsung DDR3 SODIMM, 1600 MT/s, second slot empty | `environment/dmidecode.txt` |
| MemTotal | 8014888 kB (the runner printed 7827 MiB RAM) | `environment/meminfo.txt`, `launcher/` stdout log |
| Disk | `/dev/sda`, Samsung SSD 850 EVO 500GB, 465.8G, SATA, non-rotational | `environment/lsblk.txt` |
| Partitions on the disk | `sda1` to `sda5` (NTFS and vfat, the old Windows installation) | `environment/lsblk.txt` |

## System state during the run

| Item | Value | Source |
| --- | --- | --- |
| System | stock NixOS installer, `VARIANT_ID=installer` | `environment/os-release.txt` |
| BUILD_ID | 24.11.716947.26d499fc9f1d | `environment/os-release.txt` |
| Kernel | 6.6.87 | `environment/uname.txt` |
| Host name | `nixos` | `environment/uname.txt` |
| cpufreq driver | `intel_cpufreq` | `environment/cpufreq.txt` |
| Governor | `schedutil` | `environment/cpufreq.txt` |
| Desktop | GNOME session stopped beforehand with `systemctl isolate multi-user.target` | run notes |
| How the runner was started | `systemd-run --unit=bench-run`, which ran `launcher/bench-on-laptop.sh` | run notes |
| Tool store | tool closure in the installer's RAM-backed store | run notes |
| Categories given to the runner | `cpu memory crypto compress mixed disk long` | `launcher/bench-on-laptop.sh` |
| Disk argument | `-d /dev/sda` | `launcher/bench-on-laptop.sh` |
| Seconds per timed test | 30 (`seconds: 30` in each raw file header) | `raw/` |
| Warm-up | 60 s, all cores | `manifest.tsv` row `warmup` |
| Power | on mains for the whole run, battery full | `freq-temp.log` last column |
| Swap | none | `environment/memory.txt` |

`freq-temp.log` has 1141 samples taken every 2 s: timestamp, average MHz over the 4 CPUs,
hottest sensor in C and the power supply state. The average MHz ranges from a minimum of
574 MHz to a maximum of 2841 MHz, and the highest temperature is 83 C. These are samples
during a mixed workload, not a controlled thermal test. Every row shows
`AC:type=Mains,online=1,BAT0:type=Battery,status=Full,capacity=100`.

## Toolchain

`environment/toolchain-pin.txt` names the nixpkgs revision the tools were built from:
f13cc2263db2091fb4650f8029eb334455cbde33 (27.05.20261206.f13cc22). The core tools came from
the store path `1s55957nmayg26m6gx929qi323w9lm13-bench-tools`, the UnixBench wrapper from
`ywpfb83nqc7g4pr6wkvjlsl8z5y4245l-bench-tools-unixbench` (`environment/toolchain.txt`).

| Tool | Version |
| --- | --- |
| sysbench | 1.0.20 |
| stress-ng | 0.22.02 (gcc 16.2.0, x86_64 Linux 6.6.87) |
| 7zz | 7-Zip (z) 26.06 (x64) |
| openssl | OpenSSL 3.5.9 |
| zstd | v1.5.7 |
| xz | XZ Utils 5.8.4 |
| gzip | 1.15 |
| bzip2 | 1.0.8 |
| hyperfine | 2.0.0 |
| fio | 3.42 |
| ubench | no version string (prints its usage on `--version`); the store path is `unixbench-6.0.1` |
| nbench | no version string; the output header says BYTEmark Native Mode Benchmark ver. 2 |
| stressapptest | 1.0.11_autoconf |

The full lines, with store paths, are in `environment/toolchain.txt`; `environment/store-closure.txt`
lists the closure.

## Headline numbers

Values are copied exactly from the raw files.

| Test | Number | Raw file |
| --- | --- | --- |
| sysbench cpu, 1 thread | events per second: 992.59 | `raw/002-sysbench-cpu-1.txt` |
| sysbench cpu, 4 threads | events per second: 2839.60 | `raw/003-sysbench-cpu-max.txt` |
| 7-Zip, 1 thread | Tot: 100 4856 4836 (usage %, R/U MIPS, rating MIPS) | `raw/019-7zip-1.txt` |
| 7-Zip, 4 threads | Tot: 361 3326 11873 | `raw/020-7zip-max.txt` |
| nbench integer index | INTEGER INDEX : 174.005 | `raw/036-nbench.txt` |
| nbench floating-point index | FLOATING-POINT INDEX: 184.477 | `raw/036-nbench.txt` |
| UnixBench, 1 copy | System Benchmarks Index Score 980.0 | `raw/037-unixbench.txt` |
| UnixBench, 4 copies | System Benchmarks Index Score 2409.8 | `raw/037-unixbench.txt` |
| stressapptest | Stats: Completed: 208290.00M in 30.00s 6942.29MB/s, with 0 hardware incidents, 0 errors | `raw/018-stressapptest.txt` |
| stressapptest status | Status: PASS - please verify no corrected errors | `raw/018-stressapptest.txt` |

The nbench indices are the ORIGINAL BYTEMARK RESULTS, baseline Pentium 90. The second index
block in the same file (INTEGER INDEX 39.851, FLOATING-POINT INDEX 102.319) uses the Linux
baseline AMD K6/233.

The three fio text files hold only the command, the start time and the exit code. The numbers
are in the JSON beside them (`jobs[].read`):

| fio test | read `bw_bytes` (bytes per second) | read `iops` | File |
| --- | --- | --- | --- |
| seqread 1M, libaio, queue depth 16 | 113430032 | 108.175308 | `raw/fio-seqread-1M-qd16.json` |
| randread 4k, psync, queue depth 1 | 24209556 | 5910.536315 | `raw/fio-randread-4k-qd1.json` |
| randread 4k, libaio, queue depth 32 | 106787625 | 26071.197627 | `raw/fio-randread-4k-qd32.json` |

## Rows that need an explanation

### geekbench (exit 127)

`raw/041-geekbench.txt` contains only `bash: line 1: geekbench7: command not found`. The
Geekbench tool closure was deliberately not copied to the laptop: Geekbench is proprietary
software and uploads its results to its vendor. The copy of `bench-run` in this directory
still selected geekbench for the category `mixed`, so the row is a failed launch, not a score.

After the run, `bench-run` was fixed: category `mixed` no longer selects geekbench, and a tool
that is missing goes to `skipped.txt` instead of the manifest. The fixed runner was checked
with two smoke tests of category `mixed` (with a fake `geekbench7` on PATH and with none);
both produced only the nbench row. The copy in this directory is the old one that produced
the run and stays unchanged.

### skipped.txt is empty

The old runner did not write a skip entry for the missing tool, so the missing tool became
a manifest row instead.

### Rows with duration 0 s

Durations in `manifest.tsv` are whole seconds, so 0 means under one second.

- `sysbench-mutex-max` finished in 0.1219 s (`raw/005-sysbench-mutex-max.txt`). The test does
  a fixed number of lock and unlock rounds (32 threads, 2000 each), so the 30 s are only an
  upper bound and its number is noisy.
- `compress-random-zstd-1` and `compress-repeat-zstd-1` took 24 ms per run (hyperfine mean of
  three runs): zstd level 1 is that fast on the generated 16 MiB input.
- `geekbench` failed at once (see above).

### fio

The three fio tests were read-only runs against the whole disk `/dev/sda`, the SSD, while it
still held the old Windows installation with all partitions unmounted. They measure the disk,
not a filesystem. The launcher refuses to start if a partition of `/dev/sda` is mounted.

## Comparing with other runs

The second run on the same laptop, after NixOS was installed, is
`../20261212T025221Z-nixos` (2026-12-12). It uses the nixpkgs revision in
`environment/toolchain-pin.txt` and the same 39 tests. Its README holds the comparison tables.

Compare only with a run whose `environment/toolchain-pin.txt` names the same nixpkgs revision
and that ran on mains.

## Provenance and integrity

The directory was copied from the laptop on 2026-12-11 (about 21:30 CET) and verified file by
file: sha256 lists computed on the laptop and on the archive were identical for all 92 files.
Nothing in the run was edited. Raw is raw: a raw file that shows an error or an odd number
stays as it is.

`SHA256SUMS` covers the 92 files of the run: everything in the directory except `SHA256SUMS`
itself, `launcher/` and this `README.md`. Check it with:

`cd finn-2019-laptop/20261211T194554Z-installer && sha256sum -c SHA256SUMS`

`launcher/` holds the script that ran the benchmark, `bench-on-laptop.sh`, and the stdout,
stderr and exit files of the systemd unit that ran it. The stderr file is empty and the exit
file reads `bench-run exit 0`.
