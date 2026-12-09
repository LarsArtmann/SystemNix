# Status 2026-12-09 21:40: I/O since boot attributed. overview.service read 29.4 TiB of the Samsung's 65 TiB, the 2 and 5 minute timer fleet read 17.5 TiB, the measured queue wait is 9 times the device time. Nothing was contained. Full status, self-review, next tasks

> **Scope of this session:** one question ("check real I/O usage since start up, why are we maxed out, who are the biggest I/O misusers"), answered with read-only probes on evo-x2. Root was used for read-only tracing only (list in §h). No service, scheduler, cgroup, config or file in this repository was changed before this report.
>
> **NOT verified here:** any scheduler A/B (BFQ against `none`/`mq-deadline` was not run, it is a live mutation); that BFQ is the cause of the measured queue wait (it is the active scheduler, the causal step is an inference); the owner of the `git` burst at priority 4 that read 1 GiB in 6 s at 20:16 (no process sample ran during that trace); why `papdashboard`, `llama-vlm-cap-idle`, `mail-relay-verdicts`, `signoz-evaluator-deadman`, `inboxclean-canary-metrics` and the other timers re-read 0.2 to 1.4 GiB per run (only `system-health-metrics` was observed run by run); which option in the upstream overview module sets the hotspot cadence (the module options were not read); where `sdb`'s `nr_requests=2` comes from (kernel default for the USB bridge or a setting); why `/proc/1/io` mirrors 66.8 TiB (mechanism not determined); a per-hour device utilisation timeline (SigNoz/ClickHouse history was not queried); the state of the Lexar device beyond four short windows; what the five other reports of today found (18-34, 19-10, 19-39, 20-30, 20-35 were not read); everything other sessions did between 21:39 and this write.

## Result

| Question | Answer (readings 18:42 to 21:39) | Evidence |
| --- | --- | --- |
| Real I/O since start up | Boot `9d597963` (2026-12-02 14:41), 174.9 h. 73.5 TiB read and 17.1 TiB written on physical disks, plus 5.7 TiB read and 7.3 TiB written through zram swap. The Samsung partition read 65.0 TiB (88 % of all bytes read) at an average of 108 MiB/s for 7.3 days. | E1, E2 |
| Why maxed out | Not the flash. In the saturated sample the Samsung held 0.62 requests on average and finished each in 0.147 ms, while 5.3 requests on average waited in the scheduler queue (mean 1.29 ms, p99 27 ms). Three things feed the queue: one unthrottled scanner, a timer fleet that re-reads GBs per run, and a page cache that refaults (34.4 TiB of re-read file pages since boot). | E4, E5, E6 |
| Biggest misuser | `overview.service`: 29.4 TiB read, 40 % of every byte read on this box since boot, about 55 to 60 MiB/s whenever it runs. It runs `go-hotspot` and `git` over every repository in `~/projects`, which lives on the Samsung. | E7 |
| Second | `system-health-metrics.service`, every 2 minutes: 7.5 TiB read in 4,840 runs. One observed run read 7.8 GiB, almost all journal files. | E8 |
| Third | The 2 and 5 minute metric timers: 10.0 TiB read in about 26,000 runs on top of that, 17.5 TiB with `system-health-metrics`. | E9 |
| Storm state now | Still on. io PSI some avg10 81 %, avg60 71 % at 21:39:49 with the Samsung at 2.9 % busy: the stalled devices at that instant were the Lexar (99.9 % busy) and the USB buildcache (99.4 % busy). | E4 |

## a. Fully done

| # | What | Numbers | Read at |
| --- | --- | --- | --- |
| 1 | Per-device totals since boot from `/proc/diskstats`, cross-checked against the root cgroup's `io.stat` (same bytes and IO counts to the digit) and against `iostat`'s since-boot line | see E1 | 21:34:52 |
| 2 | Per-cgroup census of the whole tree (300 cgroups) with the per-device split and zram split | E2, E10 | 21:34:52 |
| 3 | Per-unit totals for every stopped unit life of the boot from PID 1's own accounting lines (140,352 lives, full boot, journal goes back to 14:58 on 12-02) | E3 | pass finished before 21:34 |
| 4 | Reconciliation of unit totals against the device totals | system.slice 64.12 TiB + user.slice 8.99 TiB = 73.11 TiB against 73.46 TiB on the devices, 0.35 TiB charged to no cgroup | 21:34:52 |
| 5 | Per-request stage measurement (insert, issue, complete) in two windows, one of them triggered by the Samsung crossing 85 % busy | E5 | 19:50:42 and 20:16:46 |
| 6 | Cause of the number 2 reader, observed during one full run | E8 | 21:18:29 to 21:19:08 |
| 7 | Mechanism of the number 1 reader: process tree sampled, syscall trace, mount location of the projects tree | E7 | 20:18 and 20:40 |
| 8 | Memory side: cache refaults, swap traffic, top anonymous users | E6 | 21:0x |
| 9 | Block layer facts: scheduler, tunables, queue sizes, D-state stacks | E11 | 19:10 and 20:1x |

## Evidence

**E1. Devices since boot (21:34:52, uptime 629,590 s).** Field map of `/proc/diskstats` checked (20 fields).

| Device | Role | Read | Written | Avg IOPS r / w | Avg latency r / w | Busy hours | Util |
| --- | --- | --- | --- | --- | --- | --- | --- |
| nvme1n1 (Samsung 970 EVO Plus) | `/nix`, `/mnt/hot`, `/home/lars/projects`, `/var/log/journal`, `/boot-mirror` | 64.95 TiB | 10.40 TiB | 2,215 / 555 | 0.91 / 4.31 ms | 79.4 | 45.4 % |
| nvme0n1 (Lexar NQ790) | `/`, `/boot`, `/data`, ClickHouse XFS | 4.36 TiB | 4.05 TiB | 433 / 306 | 3.20 / 10.94 ms | 50.3 | 28.7 % |
| sdb (USB DAS disk 01) | `/mnt/buildcache` | 3.10 TiB | 1.47 TiB | 204 / 21 | 2.62 / 5.40 ms | 84.9 | 48.5 % |
| sda, sdd (Toshiba 16 TB) | `/mnt/pool` | 0.48 + 0.47 TiB | 0.53 TiB each | 25 + 25 / 10 + 10 | 20 to 69 / 37 to 42 ms | 29.5 + 29.1 | 16.9 + 16.6 % |
| sdc (USB DAS disk 02) | `/mnt/rust-cache` | 0.10 TiB | 0.10 TiB | 3 / 1 | 6.3 / 10.8 ms | 3.8 | 2.1 % |
| zram0 | swap, 62 GiB | 5.70 TiB | 7.28 TiB | 2,432 / 3,095 | 0.01 / 0.02 ms | 11.1 | 6.4 % |

Sum without zram: 73.46 TiB read, 17.07 TiB written. IO PSI since boot: some 52.2 h (29.8 % of the uptime), full 18.9 h (10.8 %).

**E2. Where the bytes went (since boot, 21:34).** The kernel keeps a removed cgroup's bytes in its parent's `io.stat` (system.slice reads 64.12 TiB, its 300 live children 8.71 TiB), so the slice totals are complete and the unit split comes from E3 plus the live cgroups.

| Rank | Unit | Read since boot | Share of all reads | Written | Note |
| --- | --- | --- | --- | --- | --- |
| 1 | overview.service | 29.42 TiB | 40.0 % | 129 GiB | 4 lives, see E7 |
| 2 | system-health-metrics.service | 7.54 TiB | 10.3 % | 56 GiB | 4,840 runs, see E8 |
| 3 | user.slice (all login and agent sessions) | 8.99 TiB | 12.2 % | 2.64 TiB | go builds, tests, linkers, nix; 5.1 TiB of it from scopes that are closed |
| 4 | Nine metric timers (E9) | 9.96 TiB | 13.6 % | 29 GiB | 0.2 to 1.4 GiB per run |
| 5 | forgejo.service | 1.49 TiB | 2.0 % | 41 GiB | one life since boot |
| 6 | projects-management-automation.service | 1.23 TiB | 1.7 % | 149 GiB | 7 lives plus current |
| 7 | nix-daemon.service | 0.93 TiB | 1.3 % | 3.12 TiB | largest single writer, 18 % of all writes |
| 8 | papdashboard.service | 0.87 TiB | 1.2 % | 21 GiB | 2 lives since 12-07 21:51 |
| 9 | llama-chat.service | 650 GiB | 0.9 % | 208 GiB | 39 lives |
| 10 | cv-server, cvagent-scan, monitor365-server, dnsblockd, clickhouse | 424 + 438 + 411 + 389 + 338 GiB | 2.6 % | 233 + 625 + 183 + 183 + 970 GiB | |
| | Long tail (about 5,900 other unit names) | about 11 TiB | 15 % | | |

`tq-agent-pool.service` is left out of the ranking: its 3.8 TiB "read" and 3.4 TiB "written" are mostly zram swap traffic (live cgroup: 6.2 TiB zram against 482 GiB disk).

**E3. Method for stopped lives.** Every unit stop makes PID 1 log `Consumed … N read from disk, M written to disk` with the unit's lifetime total. One pass over all PID 1 messages of the boot: 1.9 million lines in 34 s. Second pass with timestamps and `--grep Consumed`: 140,352 lines in 45 s. Both in the idle IO class. The line carries a lifetime total, so a long runner's bytes land in the hour it stopped (overview's 18.8 TiB life is one line at 12-06 13:35).

**E4. Pressure and load over the session.** io PSI some avg10 / avg60:

| Time | io PSI some avg10 / avg60 | Samsung | Lexar | Buildcache | What ran |
| --- | --- | --- | --- | --- | --- |
| 18:42:22 | 71.7 / 71.4 | 79.5 MB/s in a 34 s window (papdashboard 69.5) | 27.3 MB/s | 14.6 MB/s | storm as found |
| 19:46:14, 10 s | 22.4 / 23.9 | 99.7 % busy, 3,792 reads/s, 231 MiB/s, 62 KiB, 5.07 ms, 19.8 in flight | 8.0 % | 33.5 % | |
| 19:50:42, 6 s | 40.0 falling to 29.0 | 1,415 requests/s, 22.7 KiB: scheduler wait p50 0.008 ms, device time p50 0.091 ms, 0.21 in the device | 1,278 requests/s, device time 0.164 ms | 913 requests/s, device time 0.616 ms | nix 2,748 requests, cvagent 4,865 on the Lexar, golangci-lint 2,034 on the buildcache |
| 20:16:46, 6 s, triggered at 87.9 % busy | 20.5 / 41.5 | 4,264 requests/s, 70 KiB: see E5 | 513 requests/s | 1,699 requests/s | `git` priority 4: 11,461 requests, 1,048 MiB; `git` priority 6: 6,366 requests, 497 MiB; forgejo wrapper 44 MiB; go-hotspot 13 MiB |
| 21:2x, 3 s | not read | 12,118 reads/s, 691 MiB/s, 0.36 ms, 78.2 % busy | 99.9 % busy, 12.5 in flight, write latency 7.4 ms | 99.8 % busy | streaming reads |
| 21:39:49, 5 s | 81.2 / 71.0 | 2.9 % busy, 60 reads/s | 99.9 % busy, 898 reads/s of 7.2 KiB at 2.32 ms, writes at 10.3 ms, 4.4 in flight | 99.4 % busy, 497 reads/s, writes at 13.5 ms | full pressure with the Samsung idle |

Between 18:42 and 21:39 the PSI "some" total grew by 3,540 s over 10,665 s (33 %), "full" by 1,175 s (11 %). The saturated device changes with the minute: Samsung (scanner plus `git` bursts), Lexar (7 KiB reads and slow writes), buildcache (linkers, `find`, `go`).

**E5. Where a request waits (perf, `block_rq_insert`, `block_rq_issue`, `block_rq_complete`, joined per request; 117,484 events, 0 parse errors).**

Samsung, 20:16:46 to 20:16:52:

| Stage | n | mean | p50 | p90 | p99 | max | Average requests in this stage |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Scheduler queue (insert to issue) | 24,735 | 1.289 ms | 0.015 | 1.537 | 27.358 | 116.8 | 5.30 |
| Device (issue to complete) | 25,568 | 0.147 ms | 0.118 | 0.218 | 0.943 | 4.3 | 0.62 |

Buildcache same window: scheduler mean 0.346 ms (p99 7.9), device mean 0.440 ms (p99 2.1, max 97.5). Lexar: scheduler mean 0.465 ms (p99 10.7), device 0.351 ms.

Reading: the wait is bimodal (half of the requests are dispatched in 15 microseconds, one in ten waits 1.5 ms, one in a hundred 27 ms) and the device is idle for most of it. A serial device at this arrival rate would queue about 0.27 ms on average. The scheduler is BFQ on all three flash devices.

**E6. Memory and the page cache.** Since boot: `workingset_refault_file` 9,227,448,253 pages = 34.4 TiB of file pages evicted and read back (47 % of all reads), 2.05 billion major faults, swap-in 5.65 TiB, swap-out 7.22 TiB, `allocstall_normal` 701,886. At 21:0x: GPUActive 38.0 GiB, anonymous 27.4 GiB, page cache 21.7 GiB, zram holding 40.6 GiB of swapped pages in 11.3 GiB, MemAvailable 28.7 GiB. Largest anonymous users: llama-chat.service 7.7 GiB (27 GiB swapped out), session-18873 1.8 GiB (58 GiB swapped out), cvagent 1.2 GiB (33 GiB). Read amplification (block reads against bytes returned by `read()`), per process at 19:10: cv-server 378 GiB against 9.5 GiB, forgejo 1,513 against 94.5, papdashboard 281 against 24.7, overview main process 2,873 against 270.

**E7. overview.service.** Four lives: 18.8 TiB in 94.9 h (ended 12-06 13:35), 6.1 TiB in 32.3 h (ended 12-07 21:51), 709 GiB in 5.4 h (ended 12-08 03:16), current life since 12-09 03:06:12 with 3,920 GiB at 21:34. That is 55 to 60 MiB/s in every life. The current life: 3.83 TiB on the Samsung in 66.3 million reads (60 KiB average, about 1,000 reads a second), 0 written. At 20:18 the main process (pid 375817) grew by 1.65 GiB in 29 s. A 9 s process sample at 20:40 saw 31 different `go-hotspot` processes, each the child of the overview process, and 25 different `git` processes, each the child of a `go-hotspot`. The syscall trace shows them reading source files of the repositories under `/home/lars/projects` in 4 KiB calls. That tree is the subvolume `/users/lars/projects` on `nvme1n1p2`, the Samsung partition (579G used of 928G). The module sets `hotspotCommand` to `go-hotspot` and puts the unit in the background IO tier (`modules/nixos/services/overview.nix:150`, `:206`); no interval or rate limit is set in the lines I read. The comment at `:204` calls this "bulk IO on the freeze-prone QLC root"; the tree is on the Samsung.

**E8. system-health-metrics.service.** Timer every 2 minutes, oneshot, `MemoryHigh` 200 MiB, `MemoryMax` 256 MiB, `IOAccounting=yes`. Observed run 21:18:29 to 21:19:08 (39 s, 34 samples): cgroup `io.stat` at the end 7,994 MiB read in 140,798 IOs and 26 MiB written; `memory.current` 200 to 205 MiB for the whole run; `memory.events` `high` 27,780; 118 different processes (`journalctl` most of the time, plus `pgrep`, `head`, `sed`, `sort`, `systemctl`, `systemd-run`, `timeout`, `wc`); 4,119 of 4,502 open-file samples were files under `/var/log/journal` (archived `system@*.journal` files of 104 to 128 MiB each and `user-*.journal`). The collector has 36 `journalctl` call sites (`modules/nixos/services/system-health.nix`, for example `:414` one scan per unit and pattern, `:925` a 72 h window, `:971` a 24 h kernel scan). Boot average 1.6 GiB per run. The per-run volume has been high since the boot's first hours (2.1 GiB per run in the 12-02 18h bucket, 2.5 GiB on 12-03, 5.1 GiB on 12-08 18h), so this is not a storm effect.

**E9. The rest of the timer fleet (per run, from E3).** llama-vlm-cap-idle 2,510 GiB in 1,704 runs (1.4 GiB), mail-relay-verdicts 2,431 GiB in 3,392 (0.72 GiB), signoz-evaluator-deadman 1,521 GiB in 3,455 (0.44), inboxclean-canary-metrics 1,469 GiB in 3,589 (0.41), monitor365-server-watchdog 548 GiB in 2,013 (0.27), niri-health-metrics 507 GiB in 9,637 (52 MiB, a 30 s timer), signoz-migrator-guard-metrics 468 GiB in 2,079, usb-flap-metrics 408 GiB in 1,536, signoz-coverage-metrics 334 GiB in 2,084. Sum 9.96 TiB.

**E10. papdashboard.service.** Alive since 12-07 21:51: 244 GiB on the Samsung in 4.58 million reads of 56 KiB and 19 GiB on the Lexar in 2.82 million reads of 7 KiB (a 51 MiB SQLite database with a 1 MiB WAL), against 24.7 GiB returned by `read()`. 69.5 MB/s in the 18:44 window. `MemoryMax` 640 MiB.

**E11. Block layer.** Kernel 7.3.6, systemd 262.2. Scheduler `bfq` on nvme0n1, nvme1n1, sda, sdb, sdd (udev rules `platforms/nixos/hardware/amd-gpu.nix:39` and `:46`, in tree since 2026-05-25, `7fc515bcb`). Samsung: 32 hardware queues, `nr_requests` 256, `slice_idle` 8 ms, `timeout_sync` 125 ms, `low_latency` 1, `back_seek_max` 16384. Every unit and session has its own BFQ group (`io.bfq.weight` exists per cgroup, default 100). Buildcache sdb: 1 hardware queue, `nr_requests` 2, `rotational` 1, `read_ahead_kb` 2048, served by the `usb-storage` kernel thread. D-state scan at 19:10:46 found 7 tasks: five waiting for a request tag on the buildcache (two flush workers, two `keyholderai` threads of session-21999, a `link` of projects-management-automation), the `usb-storage` thread, and `llama-server` (llama-chat.service) waiting for a tag on a btrfs device. Lexar: 16 hardware queues, `nr_requests` 256.

## b. Partially done

| Item | Done | Missing |
| --- | --- | --- |
| Per-unit attribution | Complete for system units and the slice totals | The long tail (about 11 TiB) was not ranked beyond the top 22; the per-session split exists only for scopes that are still open |
| "Why maxed out" | Stage split measured in two windows, three devices | No measurement during the 71 to 81 % pressure peaks at 18:42 and 21:39 themselves (the 19:10 D-state scan is the only peak-time reading); no scheduler A/B |
| Timer fleet | `system-health-metrics` observed run by run | The other eight are quantified from accounting lines only |
| Time profile | PSI totals, six sampled windows, a 6-hour profile of stopped lives | No per-hour device busy history |
| papdashboard | Totals, burst rate, device split, read amplification | Cause of the bursts not observed |

## c. Not started

- Nothing contained or changed: no unit stopped, no scheduler switched, no weight set, no limit raised. Recommendation only, per the attribution-first rule.
- TODO harvest of this report's §f into `TODO_LIST.md` and `docs/todo/stability.md` (deliberately not done: the instruction was report, then wait).
- `AGENTS.md` and `docs/agents/stability.md` lessons (same reason).
- Registration of this report in `docs/status/README.md` (not done; I did not check whether the convention requires it).
- `scripts/session-start-probe.sh` and the NOW block of `TODO_LIST.md` were not run or read: this session was a question, not a queue item.
- Moving the census and trace scripts from `~/.cache` into `scripts/` with fixtures.
- ClickHouse or SigNoz history for the device timeline.

## d. What went wrong

Nothing destructive happened. Mistakes and cost:

1. My first parser of the accounting lines required the line to end in `disk.` and silently dropped every line that has more fields after it, including all three terabyte lines of overview. The summary said 1.5 TiB while the parent cgroup said 64 TiB. Caught by that cross-check after about ten minutes; fixed, re-run.
2. About ten analysis commands failed on my own field handling: a tab-separated file read three times without `-F'\t'`, the perf tracepoint prints `sector + 8` with the plus sign as its own field, `ps` output read with the wrong column. Each was caught by a known-value check, after a wasted round trip. The last script (`final-summary.sh`) still has one such line (the root `io.stat` line prints nothing).
3. Three failed tracing attempts before a working method: this `biosnoop` prints every IO as process `?`, pid 0, disk `<unknown>` and stopped after 0.45 s (1,191 lines of an expected 70,000); `perf trace -p <pid>` follows the children and produced 74 lines in 29 s on a tree that forks several processes a second; the first `journalctl -b <full id>` failed ("Failed to add match … Invalid argument").
4. A background job launched with a nested `bash -c` string died on a quoting error; rewritten as a script file.
5. One command printed all 1,713 root-cgroup process names into the context (noise, no harm).
6. Load I added to a storming box: two full journal passes (34 s and 45 s, idle IO class, 148 MB and about 20 MB of output), eBPF and perf traces of 6, 6 and 12 s plus two `perf trace` runs of 3 s and 2 s, a 3 minute and a 5 minute `/proc` walk under root.
7. One stray empty file, `/tmp/.pidprobe-t0.<pid>` (a script wrote its snapshot path under `$HOME`, which under `sudo` was `/root`; the real snapshot files failed, so the 19:46 probe has no rate lines and was redone with a 10 s pair at 20:5x).
8. `scripts/io-attribution.sh` printed two errors at its line 59 for `llama-chat@…` instance cgroups and exited 141 in my 60 s run (output was complete up to the top 45). Not diagnosed.

## e. What could be better

1. **Measure the peak, not next to it.** The saturated trace (E5) was triggered by device busy share, but the two worst PSI readings of the session were taken when no tracer ran. A PSI-triggered recorder (some avg10 above 60 for 10 s) would have the stage split for the real peaks.
2. **Sample process owners during every trace.** The 1 GiB `git` burst at 20:16 has no owner because the process sampler was written 20 minutes later. The two should always run together.
3. **Query the history that exists.** node_exporter's disk time series are in SigNoz; a per-hour busy line since boot would replace my six samples.
4. **Read the unit before measuring it.** The overview module told in 150 lines what the tracer needed three attempts to show.
5. **One parser, one field check, every time.** A tab-separated file needs `-F'\t'`; a number that contradicts its parent total is a parser bug, not a finding. The second rule saved this session; the first cost ten round trips.
6. **State the reading time with every number.** The storm changed between 71 %, 14 % and 81 % within three hours; a table without times is wrong in an hour.

## f. Next tasks

| # | Task | Impact | Size | Area | Source |
| --- | --- | --- | --- | --- | --- |
| 1 | Owner: decide the fate of the code-risk hotspot pass (throttle, schedule off-peak, or off). It is 40 % of all reads on the box | Critical | S | Decision | E7, question 1 |
| 2 | Until decided: stop `overview.service` by hand (owner call; a deploy restarts it) | Critical | S | Ops | E7 |
| 3 | overview.service: set an IO weight or bandwidth ceiling, after checking which throttle this kernel enforces (BFQ groups are active, default weight 100) | High | S | Design | E5, E11 |
| 4 | overview.nix `:204`: correct the comment (the projects tree is on the Samsung, not the QLC root) | Low | S | Documentation | E7 |
| 5 | system-health-metrics: replace the per-unit `journalctl --grep` scans with state files or incremental cursors, or narrow the 72 h and 24 h windows; re-measure one run | Critical | M | Bug | E8 |
| 6 | system-health-metrics: raise `MemoryHigh` above the run's file working set or stretch the 2 minute timer (alert latency trade-off) | High | S | Design | E8, question 3 |
| 7 | Audit per-run read volume and cause for the other eight timers in E9 (each observed the way E8 was) | High | M | Investigation | E9 |
| 8 | Owner-approved scheduler A/B on nvme1n1: perf join before, `echo none > /sys/block/nvme1n1/queue/scheduler`, join after, restore | Critical | S | Ops | E5, question 2 |
| 9 | If the A/B confirms: restrict the bfq udev rule to rotational devices; note that `lib/default.nix:508` builds its IO tiers on BFQ | High | M | Design | E11 |
| 10 | Buildcache: establish where `nr_requests=2` comes from and whether the bridge can use UAS; or move the Go caches to the Samsung partition | High | M | Design | E11 |
| 11 | Lexar at 99.9 % busy with 7 KiB reads and 7 to 11 ms writes: attribute (clickhouse wrote 970 GiB in 7 days, cvagent reads) | High | M | Investigation | E4 |
| 12 | Owner: GTT-resident model weights (38 GiB) against page cache for everything else; on-demand load and idle TTL for llama-chat | High | M | Decision | E6, question 3 |
| 13 | tq-agent-pool: memory budget against its SQLite working set (6.2 TiB of zram traffic since its last start) | High | M | Bug | E2 |
| 14 | cv-server: budget (591 GiB of zram traffic in its live cgroup, 40 times read amplification) | Medium | M | Bug | E6 |
| 15 | Agent sessions: admission gate for `go test` and `nix build` while io PSI is high (`scripts/nix-admission-gate.sh` exists) | High | M | Design | E2 |
| 16 | Find the owner of the priority 4 `git` burst (1 GiB in 6 s at 20:16): run the process sampler together with the block trace when it recurs | Medium | S | Investigation | E4 |
| 17 | papdashboard: find why it re-reads a 51 MiB database at 69.5 MB/s in bursts (probe cadence, page cache under its 640 MiB cap) | Medium | S | Investigation | E10 |
| 18 | nix-daemon wrote 3.1 TiB in 7 days: which callers and builds | Medium | M | Investigation | E2 |
| 19 | forgejo mirror sync bursts: schedule and IO class (1.5 TiB read in 7 days) | Medium | S | Design | E4 |
| 20 | projects-management-automation: its linker was blocked on the buildcache tag; IO class or cache placement | Medium | S | Design | E11 |
| 21 | PSI "some" is not a saturation signal (81 % at 21:39 with the Samsung at 2.9 % busy): add a device-concurrency leg to the deploy gate next to `io-psi-crosscheck.sh` | Medium | M | Design | E4 |
| 22 | Add a cache thrash signal (`workingset_refault_file` rate) to the dashboard and the guard | Medium | S | Ops | E6 |
| 23 | Land the since-boot census as a repo script (cgroup `io.stat` census plus the accounting-line parser) with fixtures | High | M | Bug | E2, E3 |
| 24 | Land the request-stage join as a repo script (perf record plus the join), with the two failed tools noted as unusable here | High | M | Bug | E5, §d |
| 25 | `docs/agents/stability.md`: the method and the traps (hierarchical `io.stat` keeps dead children; `-b <id>` fails on this journal; accounting lines carry lifetime totals; `/proc/1/io` is not a signal; `biosnoop` and `perf trace -p` limits) | Medium | S | Documentation | §d |
| 26 | Fix `scripts/io-attribution.sh:59` for instance-unit cgroup paths | Low | S | Bug | §d |
| 27 | Verify in the kernel source why `/proc/1/io` mirrors 66.8 TiB before anyone cites it | Low | S | Investigation | §d |
| 28 | Pull the per-hour device busy line since boot from SigNoz or ClickHouse | Medium | S | Investigation | §c |
| 29 | Discards since boot: Samsung about 30 per second of 165 KiB, Lexar about 20 per second of 241 KiB (`iostat` since-boot line, about 2.9 TiB each): check the fstrim cadence and whether they add busy time | Low | S | Investigation | E1 |
| 30 | Re-run this census after the first fixes land and compare against E2 | High | S | Ops | all |
| 31 | Harvest rows 1 to 30 into `TODO_LIST.md` and `docs/todo/stability.md` | High | S | Documentation | this report |
| 32 | Keep timer units' own journal reads out of every 2 minute cycle: a lint that flags `journalctl` with a window longer than the timer interval | Medium | M | Design | E8 |
| 33 | The Samsung partition shares store, projects, journal and forgejo: check whether the journal or the projects tree should move | Low | L | Design | E1, E7 |

## g. Questions I cannot answer myself

1. **overview's hotspot pass:** do you want it continuous, on a cadence (per hour, nightly), or off? It is the single largest reader on the box (29.4 TiB in 7 days), and I cannot see which refresh interval upstream offers or which one you intended.
2. **Scheduler A/B:** may I switch the Samsung's scheduler at runtime for a measured minute (`echo none > /sys/block/nvme1n1/queue/scheduler`, trace, restore `bfq`)? It is reversible and instantaneous, but it changes how every IO of `/nix`, the journal and all repositories is ordered.
3. **Memory trade-off:** when the box is short, what gives way first: the GTT-resident model weights (38 GiB, with llama-chat at 7.7 GiB anonymous and 27 GiB swapped out), or the page cache of everything else? And may `system-health-metrics` get more than 200 MiB or a longer timer than 2 minutes, given that alerts would arrive later?

## h. Root use and side effects

Read-only under root: `/proc/<pid>/io` census (2 min 59 s), a pid probe (5 min 22 s), `cat /proc/1/io` four times, `biosnoop` 12 s, `perf record` on the block tracepoints twice for 6 s, `perf trace -p 1` for 3 s and 2 s, `perf trace -p 375817` for 29 s, a `ps` sampler for 9 s, a cgroup run watcher for 39 s. One ownership change on my own trace file (`perf-sat1.data`). No mutation of any unit, scheduler, cgroup limit or configuration. Side effects: the stray `/tmp/.pidprobe-t0.<pid>` file and the load listed in §d item 6.

## Method and artifacts

Everything is under `~/.cache/systemnix-forensics/2026-12-09_io-usage/`: `since-boot-devices.sh` (device table), `cgroup-io-census.sh` (300 cgroups, per device and zram), `pid1-boot-query.sh` plus `consumed-sum.awk` and `consumed-hourly.awk` (stopped lives), `dev-delta.sh` (N-second device deltas), `perf-block-trace.sh`, `perf-block-parse.awk`, `perf-block-join2.awk` (request stages; the join needs `-F '\t'`), `sat-watch.sh` (trace on saturation), `cg-run-watch.sh` (one unit run, files and memory events), `ps-sampler.sh` plus `ps-aggregate.awk` (process owners), `final-summary.sh`. Outputs: `unit-totals.tsv`, `consumed-hourly.tsv`, `perf-sat1.join.txt`, `shm-run.txt`, `ps-agg.out`.
