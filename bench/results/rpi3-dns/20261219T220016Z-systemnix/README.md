# rpi3-dns, run 20261219T220016Z-systemnix

First `bench-run` on the second machine of the archive: a Raspberry Pi 3 Model B Rev 1.2 (2016),
the fleet's `rpi3-dns`, started 2026-12-19T22:00:16Z (23:00:16 CET) on the system deployed from
SystemNix. **This run is the record of an incident, not a clean measurement.** Its nineteenth test,
`7zip-max`, asked for more memory than the board has beside its services, and the board spent two
hours and four minutes in a swap storm in which it answered neither DNS nor ssh. The 17 rows
measured before that test stand (`sysbench-cpu-1` to `sysbench-memory-write-1`); every row from
`stressapptest` on was measured with the board at the edge of its memory or right after the storm,
and a deploy of another session switched the system in the middle. The second run of this machine
supersedes it.

## Machine

Raspberry Pi 3 Model B Rev 1.2, Broadcom BCM2837: 4 cores of Cortex-A53 at 1.2 GHz (`arm64`), 1 GB
of RAM (`MemTotal: 906856 kB`, 885 MiB), an SDHC card of 29.7 GiB as `/dev/mmcblk0` (the root
filesystem on its second partition, ext4), no battery (a 5 V supply), and zram swap of 442 MiB. The
board has no DMI table: `environment/dmidecode.txt` holds nothing that identifies it, and its
serial number stands in `environment/cpuinfo.txt` and `environment/lshw.json` (redacted in the
tree, as everywhere else).

## System state during the run

| Item                              | Value                                                                                                                                                                                                                                  | Source                                             |
| --------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------- |
| System                            | NixOS 27.05 (Axolotl), `BUILD_ID="27.05.20261209.a349d4b"` at the start                                                                                                                                                                | `environment/os-release.txt`                       |
| Booted system                     | `gfp0n6jr…-nixos-system-rpi3-dns-sd-card-27.05.20261201.c555305`, booted 2026-12-06                                                                                                                                                    | `environment/cmdline.txt` (`init=`)                |
| System switched to before the run | `8v28z7wh…-nixos-system-rpi3-dns-sd-card-27.05.20261209.a349d4b`                                                                                                                                                                       | read on the board before the start                 |
| System switched during the run    | at 01:33:39 another session deployed the next generation (its changelog calls it generation 13): `dnsblockd` and `keepalived` were stopped and started, and `dnsblockd` had its 2,168,800 names loaded again at 01:35:34               | `launcher/journal-timeline.log`                    |
| Kernel                            | 6.18.65                                                                                                                                                                                                                                | `environment/uname.txt`                            |
| Host name                         | `rpi3-dns`                                                                                                                                                                                                                             | `environment/uname.txt`                            |
| Kernel command line               | `init=… console=ttyS0,115200n8 console=ttyAMA0,115200n8 console=tty0 … root=fstab loglevel=7 lsm=landlock,yama,bpf`                                                                                                                    | `environment/cmdline.txt`                          |
| cpufreq driver                    | `cpufreq-dt`                                                                                                                                                                                                                           | `environment/cpufreq.txt`                          |
| Governor                          | `schedutil`, 600 MHz to 1200 MHz                                                                                                                                                                                                       | `environment/cpufreq.txt`                          |
| Root filesystem                   | `/dev/mmcblk0p2`, ext4 (`rw,relatime`), on the card under test; `/tmp` is a directory of it                                                                                                                                            | `environment/lsblk.txt`, read on the board         |
| I/O scheduler of the card         | `none [mq-deadline] kyber`, reported as not rotational                                                                                                                                                                                 | read on the board                                  |
| Swap                              | `zram0`, 442.5M, `SwapTotal: 453116 kB`, `SwapFree: 335524 kB` at the start                                                                                                                                                            | `environment/lsblk.txt`, `environment/meminfo.txt` |
| Memory free at the start          | `MemAvailable: 256484 kB` (250 MiB)                                                                                                                                                                                                    | `environment/meminfo.txt`                          |
| Also running                      | `dnsblockd` (the BACKUP node of the DNS failover pair, 236 to 333 MB resident), `keepalived` (BACKUP), `prometheus-node-exporter`, `nscd`, the labwc session of `lars` on seat0 with its polkit agent; nothing was stopped for the run | read on the board                                  |
| How the runner was started        | `systemd-run --unit=bench-run -p MemoryMax=600M -p MemorySwapMax=200M`, which ran `launcher/bench-on-pi.sh`                                                                                                                            | `launcher/bench-on-pi.sh`                          |
| Tool store                        | `/nix/store/49zb40r72p21f5pkv9qhyc7b36472lw1-bench-tools` and `/nix/store/w39v2iby1aq6kwmvk3v39j0jq5fglswq-bench-tools-unixbench`, the aarch64 build of the pin, copied into the board's store on 2026-12-19 22:20                     | `environment/toolchain.txt`                        |
| Categories given to the runner    | `cpu memory crypto compress mixed disk long`                                                                                                                                                                                           | `launcher/bench-on-pi.sh`                          |
| Disk argument                     | `-d /dev/mmcblk0`                                                                                                                                                                                                                      | `launcher/bench-on-pi.sh`                          |
| Seconds per timed test            | 30 (`seconds: 30` in each raw file header)                                                                                                                                                                                             | `raw/`                                             |
| Warm-up                           | 60 s, all cores                                                                                                                                                                                                                        | `manifest.tsv` row `warmup`                        |
| `BENCH_SATM_MB`                   | 256: the runner's rule (half of `MemTotal`) would have given `stressapptest` 442 MB; the floor of the suite is 256                                                                                                                     | `launcher/bench-on-pi.sh`                          |
| Power                             | a 5 V supply and no battery: the last column of `freq-temp.log` is empty in every sample                                                                                                                                               | `freq-temp.log`                                    |
| Temperature at the start          | SoC 49.4 C                                                                                                                                                                                                                             | `environment/sensors.txt`                          |
| Before the run                    | 150 s on all four cores from a probe (`stress-ng --cpu 4`): 47 to 61 C, 1200 MHz throughout, no line about voltage in the kernel journal, 30 DNS queries all answered (slowest 274 ms)                                                 | `launcher/probe.log`                               |

`freq-temp.log` has 1799 samples, not the 5700 that three hours at one per two seconds hold: the
runner's own sampler wrote nothing from 23:16:07 to 01:20:10, the storm. Before it, the average
frequency is 1200 MHz and the temperature rises from 53 to 63 C; the hottest sample of the run is
66 C.

## What happened

| Time (CET)           | Event                                                                                                                                                                                                                                                                              | Source                                                       |
| -------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------ |
| 23:00:16             | the run starts; the warm-up and seventeen tests run as on any board                                                                                                                                                                                                                | `manifest.tsv`                                               |
| 23:09:35             | `7zip-1` starts. 7-Zip sizes its benchmark by the machine's total RAM and picks its rows 22 to 25 (4 to 32 MB): it prints `RAM usage: 437 MB (LP)` for one thread, on a board with 250 MiB free                                                                                    | `raw/019-7zip-1.txt`                                         |
| 23:13:40             | the guard on evo-x2 reads `MemAvailable` 55 MB and `SwapFree` 8 MB: zram is full                                                                                                                                                                                                   | `launcher/guard-on-evo-x2.log`                               |
| 23:14:06             | `7zip-max` starts: four threads of the same benchmark                                                                                                                                                                                                                              | `manifest.tsv`                                               |
| 23:15:08             | the last sample the guard gets from the board                                                                                                                                                                                                                                      | `launcher/guard-on-evo-x2.log`                               |
| 23:16                | the board stops answering: its journal is silent from 23:16:25, the collector's scrapes of its exporter are absent from 23:16:15, its keepalived enters FAULT at 23:19:36, and the Gatus check `RPi3 DNS Failover Node` fails three times in a row by 23:21:54                     | SystemNix `CHANGELOG.md`, entry of 2026-12-20 on `bench-run` |
| 23:18:17             | the guard cannot reach the board over ssh and ends: every way it had of stopping the run needed ssh                                                                                                                                                                                | `launcher/guard-on-evo-x2.log`                               |
| 23:39:14 to 23:40:23 | evo-x2's keepalived, the MASTER of the pair, goes FAULT too: its own `chk_dns` probe returned 9 (no reply within 2 s) from 23:39:04 to 23:40:14. For 69 s no node held 192.168.1.53. evo-x2's load average was 222 to 267 that night; the cause of this failure is not established | evo-x2's journal                                             |
| 00:14:06             | the runner's `timeout` of 3600 s sends its signal to 7-Zip; the signal reaches nothing while the board thrashes                                                                                                                                                                    | `manifest.tsv` (exit 124)                                    |
| 01:20:27             | 7-Zip dies, 7581 s after it started; the board's journal resumes at 01:20:28. The run goes on with `openssl-symmetric`                                                                                                                                                             | `manifest.tsv`, `raw/020-7zip-max.txt`                       |
| 01:33:39             | another session deploys the next generation: `dnsblockd` and `keepalived` restart, `dnsblockd` answers again from 01:34:54 and has its names loaded at 01:35:34                                                                                                                    | `launcher/journal-timeline.log`                              |
| 02:11:24             | the run ends: 11461 s (3 h 11 min) for 40 manifest rows, one with a non-zero exit                                                                                                                                                                                                  | `summary.txt`                                                |

The kernel killed nothing: its journal holds no line about memory that ran out. The board thrashed
for two hours and four minutes with its swap full, and no command from outside could reach it:
`sshd` accepts a connection and then cannot answer the banner exchange. From evo-x2, 25 minutes of
one ssh attempt (23:27 to 23:52) got nothing.

The node is the BACKUP of the pair, so the LAN kept its DNS address as long as evo-x2 held it:
that was every second of the storm but the 69 above.

## Toolchain

- `environment/toolchain-pin.txt` names the same nixpkgs revision as the three laptop runs,
  f13cc2263db2091fb4650f8029eb334455cbde33 (27.05.20261206.f13cc22).
- The tools are the aarch64 build of that pin, made on evo-x2 on 2026-12-19 with
  `nix build ./bench/toolchain#packages.aarch64-linux.default` (and `…bench-tools-unixbench`) and
  copied with `nix copy`: `/nix/store/49zb40r72p21f5pkv9qhyc7b36472lw1-bench-tools` and
  `/nix/store/w39v2iby1aq6kwmvk3v39j0jq5fglswq-bench-tools-unixbench`. The laptop's runs name the
  x86_64 build of the same pin, `1s55957nma…` and `ywpfb83nq…`.
- The versions are the laptop's: sysbench 1.0.20, stress-ng 0.22.02, 7-Zip 26.06 (arm64), OpenSSL
  3.5.9, zstd 1.5.7, xz 5.8.4, gzip 1.15, bzip2 1.0.8, hyperfine 2.0.0, fio 3.42, UnixBench 6.0.1,
  stressapptest 1.0.11; the full lines are in `environment/toolchain.txt`.
- `environment/inputs.sha256` is identical to the laptop runs': the same generated bytes.

The runner is the maintained `bench-run` of the tree at commit `1ac28a449`: sha256
`928e1347d893b7971a0eb68741fd412fdba31d869c8cb11f70a314e79a6e02d4`. It differs from the runner of
the laptop's third run in one knob, `BENCH_SATM_MB` (the memory `stressapptest` works on), and in
one line it prints at the start.

## The rows that stand

Measured from 23:01 to 23:08, before the first test that filled the board's memory. "Laptop" is
`finn-2019-laptop/20261218T195029Z-systemnix`, the i5-5300U on the system deployed from the same
repository. Values are copied from the raw files; the "Laptop" column from that run's.

### CPU

| Test                        | Metric                          | Laptop  | This board | Ratio |
| --------------------------- | ------------------------------- | ------- | ---------- | ----- |
| sysbench cpu, 1 thread      | events per second               | 983.06  | 309.02     | 3.2   |
| sysbench cpu, 4 threads     | events per second               | 2824.52 | 1089.41    | 2.6   |
| sysbench threads, 4 threads | total events in the timed run   | 31398   | 5558       | 5.6   |
| sysbench mutex, 32 threads  | total events in the timed run   | 32      | 32         | 1.0   |
| stress-ng cpu-1-all         | bogo ops per second (real time) | 1229.12 | 27.40      | 45    |
| stress-ng cpu-max-all       | bogo ops per second (real time) | 3151.33 | 90.50      | 35    |
| stress-ng cpu-1-ackermann   | bogo ops per second (real time) | 1856.02 | 117.91     | 16    |
| stress-ng cpu-1-crc16       | bogo ops per second (real time) | 848.07  | 133.11     | 6.4   |
| stress-ng cpu-1-fft         | bogo ops per second (real time) | 1565.96 | 79.77      | 20    |
| stress-ng cpu-1-matrixprod  | bogo ops per second (real time) | 1189.98 | 5.38       | 221   |

### Memory

| Test                            | Metric                          | Laptop   | This board | Ratio |
| ------------------------------- | ------------------------------- | -------- | ---------- | ----- |
| stress-ng stream-1              | bogo ops per second (real time) | 345.34   | 64.16      | 5.4   |
| stress-ng stream-max            | bogo ops per second (real time) | 1350.65  | 1059.60    | 1.3   |
| stress-ng stream, 1 thread      | MB read per second              | 6266.85  | 776.60     | 8.1   |
| stress-ng memcpy-1              | bogo ops per second (real time) | 212.62   | 15.55      | 14    |
| stress-ng memcpy-max            | bogo ops per second (real time) | 408.64   | 52.67      | 7.8   |
| sysbench memory read, 1 thread  | MiB per second                  | 17507.58 | 1228.47    | 14    |
| sysbench memory write, 1 thread | MiB per second                  | 15196.55 | 1234.07    | 12    |

"Ratio" is the laptop's number divided by this board's, rounded.

**The stress-ng rows do not say what they seem to.** `sysbench cpu` puts one core of this board at
a third of the laptop's, `crc16` at a sixth, and the four stress-ng rows with `all`, `fft` and
`matrixprod` at a twentieth to a two-hundredth. `all` runs the hundred and more cpu methods of
stress-ng 0.22.02 in turn, and `fft` and `matrixprod` their types; among both are the long double
ones, and on arm64 a long double is a 128-bit floating point number that no hardware of this
board handles. That is a candidate for the size of these four ratios, not a measurement: the
single methods were not timed apart on the two machines.

## Measured after the storm, or at its edge

These rows are in `manifest.tsv` and `raw/` like the others, and they are what the board did that
night; none of them is a number of this board.

| Test                                                | What it shows                                                            | Why it does not stand                                                                |
| --------------------------------------------------- | ------------------------------------------------------------------------ | ------------------------------------------------------------------------------------ |
| `stressapptest` (23:08:59, 256 MB)                  | `Stats: Completed: 40652.00M in 34.16s 1189.94MB/s`                      | ran while zram filled: the guard read `SwapFree` 50 MB at 23:09:28                   |
| `7zip-1` (23:09:35)                                 | rows 22 to 25, `Tot: 96 649 627`                                         | its 437 MB are more than the board had free: measured while zram filled to 8 MB free |
| `7zip-max` (23:14:06)                               | `exit: 124`, `duration_s: 7581`, rows 22 and 23 complete, row 24 cut     | the storm                                                                            |
| `openssl-symmetric` to `zstd-bench` (01:20:29 on)   | `raw/021` to `raw/023`                                                   | the first minute after two hours of thrashing, swap still full                       |
| the twelve `compress-*` rows (01:25:49 to 01:47:18) | `raw/024` to `raw/035`                                                   | `dnsblockd` reloading its 2.2 million names beside `compress-random-xz-9` (01:34)    |
| `nbench` (01:47:19)                                 | `raw/036`                                                                | right after that reload, on the system another session had switched at 01:34         |
| `unixbench` (01:51:40, 1091 s)                      | `System Benchmarks Index Score 120.2` (1 copy), `349.9` (4 copies)       | on the system another session had switched at 01:34                                  |
| the three `fio-*` rows (02:09:51 on)                | seqread 23.5 MB/s, randread 4k 6.3 MB/s at queue depth 1, 7.4 MB/s at 32 | on the card the storm had just been thrashing on                                     |

## Rows that need an explanation

- `sysbench-mutex-max` finished in under a second (32 events in 0.87 s, and 32 on the laptop). The
  test does a fixed number of lock and unlock rounds, so its count says nothing about the machine,
  as in the laptop's runs.
- `skipped.txt` is empty: this runner skipped nothing for want of memory. The maintained runner
  does since 2026-12-20 (`bench/README.md`, "Run a machine").
- `launcher/guard-on-evo-x2.log` is the log of a guard that could not do what it was there for:
  its ways of stopping the run all went through ssh, and it ended at its first ssh failure. The
  watchdog of the second run runs on the board and forks nothing.

## Provenance and integrity

The directory was copied from the board on 2026-12-20 (03:42 CET) and verified file by file: sha256
lists computed on the board and on the archive were identical for all 91 files. Nothing in the run
was edited. File modes were set to 0644 and 0755 when the files were archived (the run created
them as 0600 and 0700); the content is unchanged, which the hashes show.

`SHA256SUMS` covers the 91 files of the run: everything in the directory except `SHA256SUMS`
itself, `launcher/` and this `README.md`. Check it with:

`cd rpi3-dns/20261219T220016Z-systemnix && sha256sum -c SHA256SUMS`

`launcher/` holds the script that ran the benchmark, `bench-on-pi.sh`; the stdout, stderr and
exit files of the systemd unit that ran it (`bench-run exit 0`: the runner counts a test that
timed out, it does not fail itself); `bench-run-outdir`; the log of the guard on evo-x2 and of the
probe before the run; and `journal-timeline.log`, what the board's own journal says about the
night (read on the board at 03:42 CET with a script whose first lines name it).

As in the laptop's runs, what identifies one physical machine reads `<redacted>` in the copy under
`bench/results`; the pool archive holds the originals.
