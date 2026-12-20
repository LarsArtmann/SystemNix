# rpi3-dns, run 20261220T142708Z-systemnix

Second `bench-run` on the Raspberry Pi 3 Model B that is the fleet's `rpi3-dns`, started
2026-12-20T14:27:08Z (15:27:08 CET) on the system deployed from SystemNix. **This is the first clean
run of this board**: 40 manifest rows in 58 min 36 s (3516 s), none with a non-zero exit, nothing skipped,
and the board answering DNS and ssh from its first row to its last, with `dnsblockd` and `keepalived`
never restarted. The first run of this machine (`20261219T220016Z-systemnix`) is the record of the
night's incident; where a row of it stood, the last table here says how far the two runs are apart.

## Machine

Raspberry Pi 3 Model B Rev 1.2, Broadcom BCM2837: 4 cores of Cortex-A53 at 1.2 GHz (`arm64`), 1 GB
of RAM (`MemTotal: 906856 kB`, 885 MiB), an SDHC card of 29.7 GiB as `/dev/mmcblk0` (the root
filesystem on its second partition, ext4), no battery (a 5 V supply), and zram swap of 442 MiB (lz4).
The board has no DMI table: its serial number stands in `environment/cpuinfo.txt` and
`environment/lshw.json` (redacted in the tree, as everywhere else).

## System state during the run

| Item                              | Value                                                                                                                                                                                                                               | Source                                                                                         |
| --------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- |
| System                            | NixOS 27.05 (Axolotl), `BUILD_ID="27.05.20261216.23bf328"`                                                                                                                                                                          | `environment/os-release.txt`                                                                   |
| System switched to before the run | `zrzr0hfd…-nixos-system-rpi3-dns-sd-card-27.05.20261216.23bf328`, deployed by another session on 2026-12-20 before 14:35 CET                                                                                                        | `launcher/board-state.log`                                                                     |
| Booted system                     | `gfp0n6jr…-nixos-system-rpi3-dns-sd-card-27.05.20261201.c555305`, booted 2026-12-06; the board was not rebooted between its two runs (one boot id, `aaa5c444…`)                                                                     | `environment/cmdline.txt` (`init=`), `launcher/board-state.log`                                |
| Kernel                            | 6.18.65                                                                                                                                                                                                                             | `environment/uname.txt`                                                                        |
| Host name                         | `rpi3-dns`                                                                                                                                                                                                                          | `environment/uname.txt`                                                                        |
| cpufreq driver                    | `cpufreq-dt`                                                                                                                                                                                                                        | `environment/cpufreq.txt`                                                                      |
| Governor                          | `schedutil`, 600 MHz to 1200 MHz                                                                                                                                                                                                    | `environment/cpufreq.txt`                                                                      |
| Root filesystem                   | `/dev/mmcblk0p2`, ext4, on the card under test; `/tmp` is a directory of it                                                                                                                                                         | read on the board                                                                              |
| I/O scheduler of the card         | `none [mq-deadline] kyber`, reported as not rotational                                                                                                                                                                              | read on the board after the run                                                                |
| Swap                              | `zram0`, 442.5M, lz4; `SwapTotal: 453116 kB`, `SwapFree: 342728 kB` at the start                                                                                                                                                    | `environment/meminfo.txt`, read on the board                                                   |
| Memory free at the start          | `MemAvailable: 236140 kB` (230 MiB)                                                                                                                                                                                                 | `environment/meminfo.txt`                                                                      |
| Also running                      | `dnsblockd` (the BACKUP node of the DNS failover pair; 348 MB resident when read after the run), `keepalived` (BACKUP), `prometheus-node-exporter`, `chronyd`, `nscd`, the labwc session of `lars`; nothing was stopped for the run | read on the board                                                                              |
| How the runner was started        | `systemd-run --unit=bench-run -p MemoryMax=330M -p MemorySwapMax=64M -p OOMPolicy=continue -p OOMScoreAdjust=1000`, which ran `launcher/bench-on-pi.sh`                                                                             | `launcher/start-on-the-pi.sh`, `launcher/bench-on-pi.sh`                                       |
| What stood beside it              | `bench-watchdog.sh` as its own unit `bench-watchdog`, outside the run's cgroup; and on evo-x2 an observer that asked the board's DNS every ten seconds                                                                              | `launcher/bench-watchdog.sh`, `launcher/bench-watchdog.log`, `launcher/observer-on-evo-x2.log` |
| Tool store                        | `/nix/store/49zb40r72p21f5pkv9qhyc7b36472lw1-bench-tools` and `/nix/store/w39v2iby1aq6kwmvk3v39j0jq5fglswq-bench-tools-unixbench`, the aarch64 build of the pin, copied in again at about 15:09 CET                                 | `environment/toolchain.txt`, `launcher/toolchain-copy.log`                                     |
| Categories given to the runner    | `cpu memory crypto compress mixed disk long`                                                                                                                                                                                        | `launcher/bench-on-pi.sh`                                                                      |
| Disk argument                     | `-d /dev/mmcblk0`                                                                                                                                                                                                                   | `launcher/bench-on-pi.sh`                                                                      |
| Seconds per timed test            | 30                                                                                                                                                                                                                                  | `raw/`                                                                                         |
| Warm-up                           | 60 s, all cores                                                                                                                                                                                                                     | `manifest.tsv` row `warmup`                                                                    |
| `BENCH_SATM_MB`                   | 192: the runner's rule (half of `MemTotal`) would have given `stressapptest` 442 MB; the first run used 256 and filled zram                                                                                                         | `launcher/bench-on-pi.sh`                                                                      |
| `BENCH_7ZIP_DICT`                 | 22: 7-Zip measured one dictionary of 4 MiB instead of choosing its rows by the machine's total RAM                                                                                                                                  | `launcher/bench-on-pi.sh`, `raw/019-7zip-1.txt`                                                |
| Power                             | a 5 V supply and no battery: the last column of `freq-temp.log` is empty in every sample                                                                                                                                            | `freq-temp.log`                                                                                |
| Temperature at the start          | SoC 47.2 C                                                                                                                                                                                                                          | `environment/sensors.txt`                                                                      |
| Before the start                  | load 0.32, 229 MB available, 334 MB swap free; the watchdog proven on this board at 15:25 CET as a system unit (18 of 18 checks)                                                                                                    | `launcher/board-state.log`, `launcher/watchdog-test-on-the-pi.log`                             |

`freq-temp.log` has 1611 samples, one every 2.2 s, with none missing: 1401 of them read 1200 MHz,
134 read the 600 MHz of the pauses between tests, and the average of all is 1138 MHz. The
temperature runs from 49 to 65 C.

## What kept this run from the first one's fate

The first run went into a swap storm in its nineteenth and twentieth tests. Every difference of this
run is one answer to it, and the run shows what each one did:

| Measure                                     | Where               | What it did in this run                                                                                                                                                                                                                                                              |
| ------------------------------------------- | ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `BENCH_7ZIP_DICT=22`                        | the launcher        | 7-Zip printed `RAM usage: 57 MB` at one thread and `130 MB` at four (`raw/019`, `raw/020`); the first run's one-thread test printed 437 MB on the same board                                                                                                                         |
| `BENCH_SATM_MB=192`                         | the launcher        | `stressapptest` worked on 192 MB (`Starting SAT, 192M`); the unit's memory peaked at 201 MiB while it ran, and the board's `MemAvailable` fell to 68 MB, the lowest reading of the run (15:36:20, with 293 MB of swap still free)                                                    |
| `MemoryMax=330M`, `MemorySwapMax=64M`       | the unit of the run | the unit's memory peaked at 239.1 MiB and its swap at 29.8 MiB (`launcher/journal-of-the-units.log`), in the two `xz -9` compressions, the largest tests of the suite (the board's `MemAvailable` fell to 91 MB during `compress-random-xz-9`, at 15:50:17); no test reached the net |
| `OOMPolicy=continue`, `OOMScoreAdjust=1000` | the unit of the run | not needed: no test died                                                                                                                                                                                                                                                             |
| `bench-watchdog.sh`                         | its own unit        | it logged no low reading: `MemAvailable` and `SwapFree` were never low at the same time (the lowest of each that the observer sampled is 68 MB and 213 MB, 22 minutes apart); it ended by itself at 16:25:56                                                                         |
| the observer on evo-x2                      | another machine     | about 330 DNS queries in 57 minutes, every one answered (median of its 55 sampled answers 17 ms, slowest 264 ms during `xz -9`), no ssh failure; it would have killed the run's cgroup after six DNS failures in a row                                                               |

## The two hours between the runs

After the first run another session and I worked on the board. At 03:46:55 CET I ran
`/root/bench-run --help` over ssh without `BENCH_NO_NIX=1`: the runner wrapped itself in
`nix shell --impure nixpkgs#sysbench`, and nix evaluated nixpkgs on a board with 230 MiB free. The
board's `keepalived` entered FAULT at 03:49:36, its journal is silent from 03:50:38 to 06:02:19, and
at 06:02:23 the kernel's OOM killer ended it (`Out of memory: Killed process 513734 (nix) …
anon-rss:314772kB`). evo-x2, the MASTER of the pair, changed no state in those hours, so the LAN
kept its DNS address; `dnsblockd` and `keepalived` on the board came through without a restart, and
no unit is failed. The garbage collector of the store ran at 06:02:21 and deleted the toolchain,
which is why the launcher of this run refused to start at 15:15 and the toolchain was copied in
again through a memory-capped receiver (`launcher/toolchain-copy.log`). The runner no longer wraps
`--help` and `--list` into `nix shell`; the ninety failed attempts to reach the board are in
`launcher/storm-2-recovery-attempts.log`.

## The rows that stand

All forty. "Laptop" is `finn-2019-laptop/20261218T195029Z-systemnix`, the i5-5300U (2 cores, 4
threads) on the system deployed from the same repository, with the same nixpkgs pin and the same
input bytes. Values are copied from the raw files; the "Laptop" column from that run's.

### CPU

| Test                         | Metric                               | Laptop  | This board | Ratio |
| ---------------------------- | ------------------------------------ | ------- | ---------- | ----- |
| sysbench cpu, 1 thread       | events per second                    | 983.06  | 308.82     | 3.2   |
| sysbench cpu, 4 threads      | events per second                    | 2824.52 | 1184.80    | 2.4   |
| sysbench threads, 4 threads  | total events in the timed run        | 31398   | 5686       | 5.5   |
| stress-ng cpu-1-all          | bogo ops per second (real time)      | 1229.12 | 27.56      | 45    |
| stress-ng cpu-max-all        | bogo ops per second (real time)      | 3151.33 | 99.27      | 32    |
| stress-ng cpu-1-ackermann    | bogo ops per second (real time)      | 1856.02 | 118.30     | 16    |
| stress-ng cpu-1-crc16        | bogo ops per second (real time)      | 848.07  | 133.63     | 6.3   |
| stress-ng cpu-1-fft          | bogo ops per second (real time)      | 1565.96 | 80.73      | 19    |
| stress-ng cpu-1-matrixprod   | bogo ops per second (real time)      | 1189.98 | 5.53       | 215   |
| nbench, integer index        | index (BYTEmark baseline Pentium 90) | 169.595 | 17.926     | 9.5   |
| nbench, floating-point index | index (BYTEmark baseline Pentium 90) | 181.499 | 12.419     | 15    |
| nbench, memory index         | index (BYTEmark baseline Pentium 90) | 46.522  | 3.706      | 13    |
| sysbench mutex, 32 threads   | total events in the timed run        | 32      | 32         | 1.0   |

### Memory

| Test                            | Metric                          | Laptop   | This board | Ratio |
| ------------------------------- | ------------------------------- | -------- | ---------- | ----- |
| stress-ng stream-1              | bogo ops per second (real time) | 345.34   | 67.17      | 5.1   |
| stress-ng stream-max            | bogo ops per second (real time) | 1350.65  | 1098.98    | 1.2   |
| stress-ng stream, 1 thread      | MB read per second              | 6266.85  | 812.76     | 7.7   |
| stress-ng memcpy-1              | bogo ops per second (real time) | 212.62   | 15.56      | 14    |
| stress-ng memcpy-max            | bogo ops per second (real time) | 408.64   | 60.26      | 6.8   |
| sysbench memory read, 1 thread  | MiB per second                  | 17507.58 | 1268.76    | 14    |
| sysbench memory write, 1 thread | MiB per second                  | 15196.55 | 1312.23    | 12    |

"Ratio" is the laptop's number divided by this board's, rounded.

`stressapptest` is left out of the table: it copied 3909 MB on the laptop (the runner's rule, half of
8 GB) and 192 MB here, and its rate depends on the size of the region it works on: 6653.34 MB/s
there, 1251.00 MB/s here.

**The stress-ng rows do not say what they seem to.** `sysbench cpu` puts one core of this board at
a third of the laptop's, `crc16` at a sixth, and the four stress-ng rows with `all`, `fft` and
`matrixprod` at a twentieth to a two-hundredth. `all` runs the hundred and more cpu methods of
stress-ng 0.22.02 in turn, and `fft` and `matrixprod` their types; among both are the long double
ones, and on arm64 a long double is a 128-bit floating point number that no hardware of this board
handles. That is a candidate for the size of these four ratios, not a measurement: the single
methods were not timed apart on the two machines.

### Crypto

| Test                                          | Metric                                   | Laptop      | This board | Ratio |
| --------------------------------------------- | ---------------------------------------- | ----------- | ---------- | ----- |
| openssl `speed -evp sha256`                   | 1000s of bytes per second, 16 KiB blocks | 359705.26k  | 38857.39k  | 9.3   |
| openssl `speed -evp sha512`                   | 1000s of bytes per second, 16 KiB blocks | 532594.69k  | 59604.99k  | 8.9   |
| openssl `speed -evp AES-128-CBC`              | 1000s of bytes per second, 16 KiB blocks | 642280.11k  | 27328.51k  | 24    |
| openssl `speed -evp AES-256-CBC`              | 1000s of bytes per second, 16 KiB blocks | 460395.86k  | 19666.26k  | 23    |
| openssl `speed -evp AES-128-GCM`              | 1000s of bytes per second, 16 KiB blocks | 2482705.75k | 16034.47k  | 155   |
| openssl `speed -evp ChaCha20-Poly1305`        | 1000s of bytes per second, 16 KiB blocks | 1530336.60k | 98298.54k  | 16    |
| openssl speed, rsa2048, sign per second       | operations per second                    | 1374.7      | 54.6       | 25    |
| openssl speed, rsa2048, verify per second     | operations per second                    | 46624.3     | 1999.7     | 23    |
| openssl speed, rsa4096, sign per second       | operations per second                    | 207.3       | 8.0        | 26    |
| openssl speed, rsa4096, verify per second     | operations per second                    | 13339.0     | 536.3      | 25    |
| openssl speed, Ed25519, sign per second       | operations per second                    | 22875.0     | 2641.7     | 8.7   |
| openssl speed, Ed25519, verify per second     | operations per second                    | 7098.7      | 898.3      | 7.9   |
| openssl speed, ECDSA P-256, sign per second   | operations per second                    | 33498.0     | 2289.0     | 15    |
| openssl speed, ECDSA P-256, verify per second | operations per second                    | 12025.7     | 804.3      | 15    |

### Compression

| Test                    | Metric                          | Laptop   | This board | Ratio |
| ----------------------- | ------------------------------- | -------- | ---------- | ----- |
| compress random zstd-1  | mean wall time, lower is better | 24.9 ms  | 285.4 ms   | 11    |
| compress random zstd-19 | mean wall time, lower is better | 3.505 s  | 30.288 s   | 8.6   |
| compress random xz-1    | mean wall time, lower is better | 6.211 s  | 40.641 s   | 6.5   |
| compress random xz-9    | mean wall time, lower is better | 5.390 s  | 43.869 s   | 8.1   |
| compress random gzip-6  | mean wall time, lower is better | 531.9 ms | 6.014 s    | 11    |
| compress random bzip2-9 | mean wall time, lower is better | 2.601 s  | 35.847 s   | 14    |
| compress repeat zstd-1  | mean wall time, lower is better | 25.1 ms  | 237.9 ms   | 9.5   |
| compress repeat zstd-19 | mean wall time, lower is better | 666.2 ms | 6.377 s    | 9.6   |
| compress repeat xz-1    | mean wall time, lower is better | 6.178 s  | 40.784 s   | 6.6   |
| compress repeat xz-9    | mean wall time, lower is better | 2.546 s  | 21.225 s   | 8.3   |
| compress repeat gzip-6  | mean wall time, lower is better | 526.1 ms | 6.034 s    | 11    |
| compress repeat bzip2-9 | mean wall time, lower is better | 2.588 s  | 35.644 s   | 14    |

Mean wall time of three hyperfine runs of each command on a 16 MiB input (`random` is 16 MiB of
incompressible bytes, `repeat` one 4 MiB block of them four times over); lower is better, so the ratio is this board's time divided by the
laptop's. `compress random zstd 1` and `compress repeat zstd 1` take under 300 ms here, where one
run of hyperfine starts a process and reads the file: their ratio is mostly that.

### UnixBench

| Test                | Metric                        | Laptop | This board | Ratio |
| ------------------- | ----------------------------- | ------ | ---------- | ----- |
| UnixBench, 1 copy   | System Benchmarks Index Score | 763.9  | 119.6      | 6.4   |
| UnixBench, 4 copies | System Benchmarks Index Score | 1710.4 | 324.6      | 5.3   |

UnixBench's index mixes CPU, process, pipe and file work, and the Pi's files are on an SD card where
the laptop's are on an SSD. One of its twelve tests moved against the first run (below); the other
eleven agree with it within 3.7%.

### Disk

| Test                                              | Metric             | Laptop | This board | Ratio |
| ------------------------------------------------- | ------------------ | ------ | ---------- | ----- |
| fio sequential read, 1 MiB blocks, queue depth 16 | read MB per second | 549.5  | 23.1       | 24    |
| fio sequential read, 1 MiB blocks, queue depth 16 | read IOPS          | 524    | 22         | 24    |
| fio random read, 4 KiB blocks, queue depth 1      | read MB per second | 42.4   | 6.1        | 7.0   |
| fio random read, 4 KiB blocks, queue depth 1      | read IOPS          | 10341  | 1485       | 7.0   |
| fio random read, 4 KiB blocks, queue depth 32     | read MB per second | 396.5  | 7.3        | 54    |
| fio random read, 4 KiB blocks, queue depth 32     | read IOPS          | 96806  | 1776       | 55    |

Read-only, with `--direct=1`, against the whole of each machine's disk: the laptop's SSD (`/dev/sda`)
and this board's SDHC card (`/dev/mmcblk0`), which also holds the system the run was made on.

### 7-Zip

By default 7-Zip measures four dictionaries, 4 to 32 MiB (its rows 22 to 25), and prints the same
memory need for them on an 8 GB laptop as on this 1 GB board: 437 MB at one thread, 889 at four.
This run measured row 22 alone (`BENCH_7ZIP_DICT=22`: 57 MB and 130 MB), so its `Tot` lines are
not the laptop's; a row against the same row is a comparison. The compressing column of row 22:

| Test                                         | Laptop | This board | Ratio |
| -------------------------------------------- | ------ | ---------- | ----- |
| 7-Zip, 1 thread, dictionary 22: R/U MIPS     | 4129   | 467        | 8.8   |
| 7-Zip, 1 thread, dictionary 22: rating MIPS  | 4102   | 453        | 9.1   |
| 7-Zip, 4 threads, dictionary 22: R/U MIPS    | 3454   | 429        | 8.1   |
| 7-Zip, 4 threads, dictionary 22: rating MIPS | 10839  | 1205       | 9.0   |

"Ratio" is the laptop's number divided by this board's. The laptop's `Tot: 100 4719 4700` and
`Tot: 352 3311 11526` average its four rows; this run's are `Tot: 98 672 656` and `Tot: 327 641
2194`. The first run of this board measured rows 22 to 25 with the board at the edge of its
memory.

## Against the first run

The first run's seventeen rows before its first test that filled the board's memory, and this run's,
measured on the same board sixteen hours apart:

| Test                            | First run (2026-12-19) | This run (2026-12-20) | This against the first |
| ------------------------------- | ---------------------- | --------------------- | ---------------------- |
| sysbench cpu, 1 thread          | 309.02                 | 308.82                | -0.1%                  |
| sysbench cpu, 4 threads         | 1089.41                | 1184.80               | +8.8%                  |
| sysbench threads, 4 threads     | 5558                   | 5686                  | +2.3%                  |
| stress-ng cpu-1-all             | 27.40                  | 27.56                 | +0.6%                  |
| stress-ng cpu-max-all           | 90.50                  | 99.27                 | +9.7%                  |
| stress-ng cpu-1-ackermann       | 117.91                 | 118.30                | +0.3%                  |
| stress-ng cpu-1-crc16           | 133.11                 | 133.63                | +0.4%                  |
| stress-ng cpu-1-fft             | 79.77                  | 80.73                 | +1.2%                  |
| stress-ng cpu-1-matrixprod      | 5.38                   | 5.53                  | +2.8%                  |
| stress-ng stream-1              | 64.16                  | 67.17                 | +4.7%                  |
| stress-ng stream-max            | 1059.60                | 1098.98               | +3.7%                  |
| stress-ng memcpy-1              | 15.55                  | 15.56                 | +0.1%                  |
| stress-ng memcpy-max            | 52.67                  | 60.26                 | +14.4%                 |
| sysbench memory read, 1 thread  | 1228.47                | 1268.76               | +3.3%                  |
| sysbench memory write, 1 thread | 1234.07                | 1312.23               | +6.3%                  |
| sysbench mutex, 32 threads      | 32                     | 32                    | 0.0%                   |

The single-thread rows agree within 2.8% and the one-thread memory rows within 6.3%. Of the six
all-thread rows, `sysbench threads` and `stress-ng stream-max` are within 4% of the first run's, and
the other three, `sysbench cpu`, `stress-ng cpu-max-all` and `stress-ng memcpy-max`, are 8.8% to
14.4% above them. Both runs held 1200 MHz through these tests and ran on kernel 6.18.65, so neither
frequency nor kernel explains that spread; two runs are too few to say which of them is the board's
usual value. Until there are more, a number of this board is known to about one part in ten.

The first run's rows after its storm were measured with zram full or right after it; this run says how
far off they were:

| Test                                                   | First run, after its storm | This run  | This against the first |
| ------------------------------------------------------ | -------------------------- | --------- | ---------------------- |
| openssl `speed -evp sha256`, 1000s of bytes per second | 24887.30k                  | 38857.39k | +56.1%                 |
| openssl `speed -evp sha512`, 1000s of bytes per second | 35897.34k                  | 59604.99k | +66.0%                 |
| compress random zstd 19, mean wall time                | 58.820 s                   | 30.288 s  | -48.5%                 |
| nbench, integer index                                  | 17.959                     | 17.926    | -0.2%                  |
| UnixBench, 1 copy, index score                         | 120.2                      | 119.6     | -0.5%                  |
| UnixBench, 4 copies, index score                       | 349.9                      | 324.6     | -7.2%                  |
| fio sequential read, MB per second                     | 23.5                       | 23.1      | -1.7%                  |
| fio random read 4k, queue depth 1, MB per second       | 6.3                        | 6.1       | -3.2%                  |

## Rows that need an explanation

- `sysbench-mutex-max` finished in under a second (32 events in 0.94 s; 32 in 0.87 s in the first run,
  and 32 on the laptop). The test does a fixed number of lock and unlock rounds, so its count says
  nothing about the machine, as in every run of this suite.
- `stressapptest` ran on 192 MB (`BENCH_SATM_MB=192`), not on the 442 MB of the runner's rule; its
  1251.00 MB/s belongs to that region size.
- The two 7-Zip tests measured dictionary 22 alone (`BENCH_7ZIP_DICT=22`): their row compares
  with row 22 of any run, the laptop's included (above); their `Tot` lines compare with those of a
  run that sets the same dictionary.
- UnixBench's `File Copy 4096 bufsize 8000 maxblocks` with four copies read 113408 KBps here and
  227931 KBps in the first run (one copy: 214678 and 214079). The four copies fill the page cache
  with 32 MB files each, and the cache of this run's unit was capped at 330M, so they waited for the
  card; the first run's unit could hold 600M of them. Neither figure is the card's write speed, and
  this one test carries most of the 7.2% by which the four-copy index (324.6) is below the first
  run's (349.9). The cap shaped the row: a run that wants this row unshaped needs a wider net, with
  the watchdog as the guard.
- `skipped.txt` is empty: nothing was skipped.

## Provenance and integrity

The directory was copied from the board on 2026-12-20 (16:34 CET) and verified file by file: sha256
lists computed on the board and on the archive were identical for all 91 files. Nothing in the run
was edited. File modes were set to 0644 and 0755 when the files were archived; the content is
unchanged, which the hashes show.

`SHA256SUMS` covers the 91 files of the run: everything in the directory except `SHA256SUMS`
itself, `launcher/` and this `README.md`. Check it with:

`cd rpi3-dns/20261220T142708Z-systemnix && sha256sum -c SHA256SUMS`

`launcher/` holds `bench-on-pi.sh`, the script that ran the benchmark, with the three settings that
differ from the first run in its first lines; the stdout, stderr and exit files of the run's unit
(`bench-run exit 0`; its stderr is empty); `bench-run-outdir`; `start-on-the-pi.sh`, the script that
started both units, and `journal-of-the-units.log`, what the board's journal says about them
(their CPU time, memory peaks and clean end); `bench-watchdog.sh` and its log;
`observer-on-evo-x2.log`, one line every ten seconds of whether the board's DNS answered, and a
sample of the board every minute; `board-state.log`; `watchdog-test-on-the-pi.log`, the watchdog's
test run on this board as root an hour before the run; `nix-serve-capped` and
`toolchain-copy.log`, how the toolchain came back into the board's store; and
`storm-2-recovery-attempts.log`, the ninety attempts that did not reach the board in the night.

The runner is the maintained `bench-run` of the tree: sha256
`8c5808017cb4ea9d7bcaa21edaa1697b37bb9680672b67b4f02de3bbb6a27acf`. It differs from the first
run's in the memory floor of `7zip-max`, in `BENCH_7ZIP_DICT`, and in `--help` and `--list`, which
no longer start `nix shell`.

As in every run, what identifies one physical machine reads `<redacted>` in the copy under
`bench/results`; the pool archive holds the originals.
