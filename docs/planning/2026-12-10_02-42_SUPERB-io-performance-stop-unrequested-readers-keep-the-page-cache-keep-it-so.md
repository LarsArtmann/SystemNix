# SUPERB: evo-x2 I/O performance: stop the reads nobody asked for, keep the page cache, keep it so

- **Created:** 2026-12-10 02:42 CET (`date`), boot `9d597963`, HEAD `e23055d11` (master, tree clean at 02:38, auto-commit daemon active).
- **EXECUTING (instance crush-io-perf-2026-12-10T0242, 2026-12-10 02:57 CET, HEAD `485a04700`):** executing (see AGENTS.md plan-execution tombstone)
- **Status:** PLANNED. The first executor writes the `**EXECUTING**` line here with `scripts/plan-marker.sh <this file> start <instance>` and commits it at once (AGENTS.md "Plan-execution tombstone").
- **Scope line:** one machine that is out of I/O headroom although its flash is mostly idle, and the work that gives the headroom back and keeps it. Every fact below was measured on this boot; the shares are of all bytes read from physical disks since 2026-12-02 14:41.
- **Owner rulings this plan stands on:** 2026-12-10 00:0x, "GO MAKE A PLAN TO MAKE THINGS FUCKING I/O performant! I do not need overview to pre compute go-hotspot data - basically at all". Earlier rulings that still bind: the Go caches stay on `/mnt/buildcache` (2026-11-30), BFQ is the freeze-prevention design (2026-08), agents do not force deploys past a gate and do not touch other sessions' PIDs.
- **Related:** [status 2026-12-09 21:40](../status/2026-12-09_21-40_io-since-boot-attributed-overview-29-tib-timer-fleet-17-tib-queue-wait-9x-device-time-nothing-contained-status-self-review.md) (the since-boot census), [status 2026-11-27 17:05](../status/2026-11-27_17-05_io-storm-anatomy-nightly-trim-walk-collector-watermarks-bfq-crosscheck-trim-verdict-harvest-wave-status.md) (the storm anatomy, whose open items f1, f2, f4, f5, f6, f7, f34, f35 and rulings g1, g2 this plan absorbs), queue rows `docs/todo/stability.md` 20, 28, 60, 79, 80, 117.

---

## 1. Outcome and its numbers

| # | Outcome | Now | Target | Measured by |
| --- | --- | --- | --- | --- |
| O1 | Bytes read from physical disks per day | 10.08 TiB (73.46 TiB in 7.29 days) | at most 2.0 TiB over any full day | the since-boot census (E03), run after the deploy and again after 24 h |
| O2 | Time the box spends I/O stalled | io PSI some 29.8 % of uptime, full 10.8 % (since boot) | some under 5 % of a day, full under 1 % | `/proc/pressure/io` totals, read at the same two points |
| O3 | Cost of the metric timers | 17.5 TiB in 7.3 days; one `system-health-metrics` run read 8.2 GiB | every timer unit at most 200 MiB read per run on its normal cadence; the one 30-minute long-window refresh of `system-health-metrics` at most 3 GiB | `scripts/collector-read-budget.sh` (E01) in the post-deploy check and on the dashboard |
| O4 | No coverage lost | 10 timers, 13 journal walks in `system-health-metrics`, their Gatus checks and SigNoz alerts | every metric and alert that exists before the deploy exists and is green after | post-deploy metric parity check, Gatus and SigNoz alert lists before and after |
| O5 | It stays so | nothing ranks readers or flags a cold scan | a read budget per timer, a top-reader metric with an alert, a refault-rate metric, a lint for journal walkers under a small budget, the method in the runbook | checks green, metric present, `docs/agents/stability.md` updated |

Secondary effects, not targeted but expected: fewer deploys refused by the pressure gate, less flash wear (17.07 TiB written in 7.3 days), fewer guard trips.

## 2. Facts this plan rests on

| # | Fact | Value | Source, how checked |
| --- | --- | --- | --- |
| F1 | Reads and writes since boot | 73.46 TiB read, 17.07 TiB written; the Samsung partition 64.95 TiB, 88 % of all reads | `/proc/diskstats` at 2026-12-09 21:34, equal to the digit to the root cgroup `io.stat` (status 21:40, E1) |
| F2 | I/O pressure since boot | some 52.2 h (29.8 %), full 18.9 h (10.8 %); some avg10 84 at 2026-12-10 01:08 | `/proc/pressure/io` |
| F3 | `overview.service` | 29.42 TiB read, 40.0 % of all reads | status 21:40, E2 and E7 |
| F4 | Why overview reads that much | 1,976 `go-hotspot` fleet passes in 7.3 days, one per 5-minute discovery commit; the configured interval is 6 h (about 29 passes). One pass: 16.50 and 16.65 GiB in 136 and 137 s, 124 MiB/s, 4 `go-hotspot` and 4 `git` | overview journal `enrichment committed source=hotspot` per day; cgroup `io.stat` sampled once a second on 2026-12-09 from 23:03 to 23:08 |
| F5 | Cause of the cadence | `internal/server/discovery_cache.go:650` calls `c.hotspot.asyncEnrich()` on every discovery commit; the refresh loop at `:229` runs every `OVERVIEW_CACHE_TTL` (5 min). Only two other triggers exist: the 6 h loop (`:167`) and `POST /refresh` | upstream overview at the locked rev `8476becb` (all `asyncEnrich` call sites listed) |
| F6 | Nobody reads the result | `/risk` requested once since boot (2026-12-03), project pages 138 times on 2026-12-03, nothing since; the current life (19.7 h) saw only `GET /` every 27 s and `/healthz` | overview request log, whole boot |
| F7 | `system-health-metrics` | 7.54 TiB, 10.3 %; six runs tonight read 2,479 / 5,954 / 4,669 / 7,566 / 3,968 / 8,188 MiB; MemoryHigh 200 MiB, MemoryMax 256 MiB | status 21:40 E8; fleet watch 2026-12-10 00:45 to 00:59 |
| F8 | What it reads | 13 `journalctl` calls per run: 11 through `walk_journal` (`modules/nixos/services/system-health.nix:411-416`), 8 of them over `-24h`, one over `-72h` (`:925`), three over `-1h`, one over `-30 min`; the kernel scan at `:971`; no cursor anywhere | read-only inventory of `system-health.nix` |
| F9 | The other journal walkers, per run | `llama-vlm-cap-idle` 3,809 to 4,602 MiB (MemoryHigh 410M); `mail-relay-verdicts` 552 to 1,746 MiB (102M); `inboxclean-canary-metrics` 303 to 994 MiB (51M); `signoz-evaluator-deadman` 496 to 961 MiB (205M); `monitor365-server-watchdog` 444 to 850 MiB (no limit, no timeout); `usb-flap-metrics` 423 to 830 MiB (102M); `niri-health-metrics` 386 MiB per 815 s (800M). Their boot total with the two below: 9.96 TiB, 13.6 % | fleet watch; `/etc/systemd/system/<unit>.service` |
| F10 | The two `clickhouse-client` timers | `signoz-coverage-metrics` 74 to 1,183 MiB per run, `signoz-migrator-guard-metrics` 9 to 607 MiB; `clickhouse-client` is a link to the 738 MiB `clickhouse` binary, 3 and 7 invocations per run, MemoryHigh 205 MiB | fleet watch; inventory of `signoz-coverage.nix:129-142`, `signoz-migrator-guard.nix:236-259`; `ls -l` of the store path |
| F11 | The budget is the cause | Same query (`journalctl -u forgejo.service --since -6h --grep ... \| wc -l`), three transient scopes: at MemoryMax 64M it read 737 MiB in 300 s and did not finish, then 1,294 MiB in 290 s; at 4096M it read 367 MiB in 24.3 s cold and 6 MiB in 1.2 s warm (peak charge 655 MiB); at 64M again, with the pages cached by the big scope, 0 MiB in 0.2 s | A/B of 2026-12-10 02:23 to 02:29, `scripts` under `~/.cache/systemnix-forensics/2026-12-09_io-usage/budget-ab/` |
| F12 | The page cache is churning | `workingset_refault_file` 9.88e9 pages = 36.9 TiB; Active(file) 2.46 GiB against Inactive(file) 20.6 GiB; direct reclaim scanned 69.9e9 pages against 10.8e9 by kswapd; MemAvailable 25.6 GiB; file cache 25.3 GiB; anonymous 32.3 GiB; GPUActive 37.9 GiB; swap used 33.9 GiB (zram holds 9.7 GiB) | `/proc/meminfo`, `/proc/vmstat`, `/sys/block/zram0/mm_stat` at 2026-12-10 00:3x |
| F13 | Swap traffic since boot | 5.70 TiB swapped in, 7.28 TiB swapped out; units whose traffic is mostly zram: `tq-agent-pool` (6.2 TiB zram against 482 GiB disk), `cv-server` (591 GiB in its live cgroup), `cvagent` (33 GiB swapped out), `llama-chat` (27 GiB) | status 21:40, E2 and E6 |
| F14 | The journal is big and busy | 7.4 GiB on disk for 7.3 days (cap 8 GiB); 81,746 lines and 15.1 MiB of text in the last hour; top talkers `systemd` 20,389 lines, `crm-server` 8,849, `signoz-wrapper` 5,763, `file-renamer` 4,220, `cv` 4,270 | `journalctl --since -60 min -o short`, counted per identifier |
| F15 | The weekly trim ran into the storm | `fstrim.service` started 2026-12-10 00:56:38 (Thursday) and was still running at 02:2x; timer `OnCalendar=weekly`, `Persistent=true`, `RandomizedDelaySec=100min`; the unit is in `ioTier.maintenance` (`platforms/nixos/system/boot.nix:798`) | `/etc/systemd/system/fstrim.timer`, `pgrep`, unit journal |
| F16 | The buildcache is the slow device | `sdb` (USB bridge, BOT): 1 hardware queue, `nr_requests` 2; 90.6 % busy at 01:08:27 on 1,086 reads/s at 1.07 ms; five tasks waited for its tags at 19:10 on 12-09 | status 21:40, E11; `/proc/diskstats` |
| F17 | The scheduler was not A/B tested | BFQ on all disks (`platforms/nixos/hardware/amd-gpu.nix:39,46`); in one saturated window a request waited 1.289 ms in the queue against 0.147 ms on the device; the IO tiers are built on BFQ (`lib/default.nix:508`) | status 21:40, E5; no run without BFQ |
| F18 | Live system and deploy lane | generation 1043 live (switched 2026-12-08 19:21 after a 7,948 s build); the attempts of 12-09 12:28 and 14:07 were blocked by a red tree eval of another session (`services.crush-daily.chat`), 01:35 was refused by a gate; 177 commits since 12-08 03:00 are undeployed | `/nix/var/nix/profiles/system`, `/var/log/systemnix-deploys/`, `git log` |
| F19 | What the users do | `user.slice` 8.99 TiB read, 2.64 TiB written: `go` builds, tests, linkers, nix; `user-1000.slice` MemoryHigh 80 GiB, MemoryMax 90 GiB | status 21:40, E2; cgroup `memory.high`, `memory.max` |
| F20 | Other large readers | `forgejo` 1.49 TiB read (16 times what it gets from `read()`), `projects-management-automation` 1.23 TiB, `nix-daemon` 0.93 TiB read and 3.12 TiB written (18 % of all writes), `papdashboard` 0.87 TiB (69.5 MB/s in bursts under a 640 MiB cap), `llama-chat` 650 GiB, long tail about 11 TiB | status 21:40, E2, E6, E10 |

Open facts, carried as questions and not planned on:

| # | Question | Why it matters | Closed by |
| --- | --- | --- | --- |
| Q1 | Do zram swap-in faults count toward io PSI on this kernel? | decides how much of PSI is memory thrash and not disk | C01, measured on one unit |
| Q2 | Does BFQ idling cause the queue wait, and do the IO tiers still bind under `none` or `mq-deadline`? | the latency half of the outcome | D02 |
| Q3 | Who issues the Lexar's 7 KiB random reads at 99.9 % busy and its 7 to 11 ms writes? | the second disk | D05 |
| Q4 | Why does `papdashboard` re-read a 51 MiB database at 69.5 MB/s? | 0.87 TiB and PSI | C02 |
| Q5 | Where does `nr_requests=2` on `sdb` come from, and can the bridge queue deeper or use UAS? | build latency | D04 |
| Q6 | Which `llama-vlm-cap-idle` call reads the 3.8 to 4.6 GiB (`llama-vlm.nix:208` or `_llama-idle-activity.nix:60-62`)? | the fix differs | A06 |
| Q7 | Do `mail-relay-verdicts` and `usb-flap-metrics` replay the whole journal because a state file is missing (`since=0`)? | 0.9 to 2.5 GiB per run together | A07 |

## 3. Pareto

Shares are of the 73.46 TiB read since boot. A minus is a point of that total.

| Tier | Share | Tasks | What it is |
| --- | --- | --- | --- |
| The 1 % that carries 51 % | −40.0 % and an estimated −11 to −16 %, so −51 to −56 % | A01, A03 | One line switches overview's hotspot pass off. Ten lines give the journal walkers a memory budget above their scan. The mechanism of the second is proven (F11); its fleet-wide number is measured after the deploy. |
| The 4 % that carries 64 % | a further −8 to −13 % | A04 to A09 | Each walker stops doing work it does not need: newest-match searches walk backwards, the 24 h counts are computed every 30 minutes instead of every 2, rare-event counts use a cursor, the full-replay hazard is clamped. Together with A03 the timer fleet goes from 23.9 % to under 2 %. |
| The 20 % that carries 80 % | a further −16 to −24 % | B01 to B03, C01 to C05, D01 | Delivery (the deploy), then the page cache: the units that thrash inside their own budget, the journal volume that makes every scan dear, the trim that runs into storms, and admission of build load. |
| The other 20 % | the rest, and the latency half | A02, D02 to D05, E01 to E05 | The scheduler, the USB buildcache, the QLC root, and everything that keeps the result: budget check, metrics, lint, scripts, runbook, the 24 h re-census. |

Effort of the first two tiers: about 8 hours of edits, one deploy.

## 4. What already exists

| File | Holds | Use here |
| --- | --- | --- |
| `modules/nixos/services/overview.nix`, `platforms/nixos/system/configuration.nix:2380-2406` | `hotspotSource = "auto"` and the sandbox that lets the pass read `~/projects` | A01 switches it off and removes the sandbox |
| `modules/nixos/services/system-health.nix` | the 2-minute collector with 13 journal walks | A04 |
| `modules/nixos/services/_llama-idle-activity.nix`, `llama-vlm.nix:200-224` | the vlm-cap idle check | A06 |
| `scripts/mail-relay-verdicts-collector.sh`, `scripts/usb-flap-collector.sh` and their tests | state-epoch incremental collectors | A07 |
| `modules/nixos/services/signoz-evaluator-deadman.nix`, `inboxclean-canary.nix`, `signoz-coverage.nix`, `signoz-migrator-guard.nix`, `monitor365.nix:1277-1346`, `desktop/niri-config.nix:308-310` | the other walkers | A05, A08, A09 |
| `flake/parts/checks/lint-static.nix:392-457` | `journal-glob-lint`, with negative cases | model for E02's budget lint |
| `scripts/io-attribution.sh`, `io-psi-crosscheck.sh` (TRIM STORM verdict), `io-psi-forensics.sh`, `nix-admission-gate.sh` | storm probes and the admission gate | C05, D01, D02 |
| `scripts/pre-deploy-check.sh` (23 sections), `scripts/deploy-when-quiescent.sh`, `scripts/post-deploy-check.sh` | the deploy lane | B02, E01 |
| `docs/agents/stability.md` "Unit-budget thrash", "ZRAM and Memory Reclaim" | the budget rule this plan applies fleet-wide | A03, C01, E04 |
| `lib/systemd.nix` | `harden {}`: MemoryHigh is 80 % of MemoryMax | A03, E02 |

Not in the tree yet, only under `~/.cache/systemnix-forensics/2026-12-09_io-usage/`: the since-boot census, the request-stage join, the fleet watcher, the budget A/B. E03 lands the first two.

## 5. Decisions

| # | Decision | Choice | Alternative, and why not |
| --- | --- | --- | --- |
| D1 | How overview stops | `hotspotSource = "off"` in the host config; the dashboard stays | `services.overview.enable = false`: the owner ruled the hotspot data out, not the dashboard |
| D2 | Where the walkers' budget comes from | MemoryMax raised per unit: `system-health-metrics` 4G; `signoz-evaluator-deadman`, `llama-vlm-cap-idle`, `niri-health-metrics`, `signoz-coverage-metrics`, `signoz-migrator-guard-metrics` 2G; `monitor365-server-watchdog` 1G plus `harden {}` and a timeout; `inboxclean-canary-metrics`, `mail-relay-verdicts`, `usb-flap-metrics` 512M | One shared preset: more code for the same ten lines; a preset may follow in E02 if the lint wants one |
| D3 | Why raising a limit is safe here | The charge is page cache, reclaimable under global pressure; the heaps are a shell, `journalctl`, `wc`; an OOM kill needs unreclaimable memory above the limit | Leaving the limits and rewriting every walker first: 8 scripts of semantic change before any relief |
| D4 | `system-health-metrics`' 24 h counts | Keep "count in the trailing window", compute it every 30 minutes from a state file, reuse it in between | Cursor counting: exact, but every threshold and ratio over a 24 h window would need a ring buffer. The oomd kill total is the one rare-event counter that gets a cursor |
| D5 | Newest-match queries | `journalctl --reverse -n 1 --grep` and no `tail`: the walk stops at the first match from the end | A narrower window: changes the verdict |
| D6 | The trim | Gate it on pressure, keep it weekly, take the USB cache disks out of the walk | Rate cap or `--minimum`: more moving parts for the same storm; the owner was asked on 2026-11-27 (gate G2) |
| D7 | The scheduler | Measure first (runtime switch, restored), change the rule only on a measured win and with a probe that the idle tier still yields | Switching the rule now: BFQ is the freeze-prevention design and the IO tiers bind only under it (gate G3) |
| D8 | Deploy | One deploy carries phases A; it goes through the gates, never forced | A hand stop of `overview.service` before the deploy: page noise and against the containment doctrine; only on the owner's word (gate G8) |
| D9 | The Go caches | Stay on `/mnt/buildcache` (owner ruling 2026-11-30); this plan only measures the device and the bridge | Moving them to the Samsung: reverts a ruling taken for space reasons |
| D10 | Journal volume | Reduced only where a line is pure noise (per-request health logs); no service loses an error line | Lowering the journal cap: loses the evidence window the crash forensics need |

## 6. Comprehensive plan (27 tasks, 30 to 100 minutes each)

Sorted by importance, impact, effort and value to the owner. "Needs" names a task or a gate (section 9).

| ID | Task | Tier | Impact | Effort | Needs | Done when |
| --- | --- | --- | --- | --- | --- | --- |
| A01 | overview: `hotspotSource = "off"`, remove the hotspot sandbox from the wrapper, correct the three docs | 1 % | −40 % of all reads | 45 | G1 (closed) | the rendered unit has no `TemporaryFileSystem`, `BindReadOnlyPaths` or `OVERVIEW_HOTSPOT_*`; eval green; docs say off and why |
| A03 | Memory budgets for the ten walkers (D2) and the budget note in `lib/systemd.nix` | 1 % | −11 to −16 % | 30 | none | each unit's `memory.max` evals to the new value; `nix-instantiate --parse` on every file in the same call |
| A04 | `system-health-metrics`: 24 h counts every 30 minutes, oomd total by cursor | 4 % | largest timer: 10.3 % to under 1 % | 90 | A03 | three sandboxed runs read at most 300 MiB each; every metric name of the script is still emitted; selftests green |
| A05 | `signoz-evaluator-deadman`: newest match by `--reverse -n 1` | 4 % | 0.5 to 0.96 GiB per 2 min to a few MiB | 30 | none | the same verdict as the old query on the live journal, measured in two transient scopes |
| A06 | `llama-vlm-cap-idle`: measure both calls, newest-match and cursor with a gap guard, timeouts | 4 % | 3.8 to 4.6 GiB per 5 min to under 50 MiB | 100 | A03, Q6 | three runs read under 50 MiB; the idle decision is unchanged on four constructed cases |
| A07 | `mail-relay-verdicts`, `usb-flap-metrics`: clamp the `since=0` replay, filter inside `journalctl` | 4 % | 1 to 2.5 GiB per cycle to under 100 MiB | 60 | Q7 | both collector selftests green; two runs read under 100 MiB |
| A08 | `monitor365-server-watchdog`, `inboxclean-canary-metrics`: budget, timeout, filter inside `journalctl` | 4 % | 0.9 to 1.8 GiB per 5 min to under 100 MiB | 45 | A03 | one run of each reads under 100 MiB |
| A09 | The two `clickhouse-client` timers and `niri-health-metrics` | 4 % | up to 1.8 GiB per 5 min to under 200 MiB | 90 | A03 | every run under 200 MiB; the Gatus checks of the three collectors stay green |
| B01 | Prove the toplevel at the commit in a frozen worktree (`--keep-going`) | 20 % | makes the deploy safe | 60 to 100 | A01 to A09 | rc 0, or every failing derivation named and repaired |
| B02 | Deploy through the gated lane and read its log | 20 % | all of phase A live | 60 to 100 | B01, G8 not needed | `deploy exited code=0`, boot entry anchored, profile equals `/run/current-system` |
| B03 | Verify the reads after the switch | 20 % | proves O1 and O3 | 45 | B02 | overview's `io.stat` flat over 15 min; every timer under budget; metric parity |
| C01 | The units that thrash inside their budget: `tq-agent-pool`, `cv-server`, `cvagent-scan`, `llama-chat` | 20 % | swap traffic and PSI | 100 | Q1 | per unit: budget against working set written down; every clear raise applied |
| C04 | Journal volume: the top talkers, `systemd`'s 20,389 lines an hour, per-request health logs | 20 % | every scan gets cheaper | 100 | none | lines per hour measured before and after |
| C02 | `papdashboard`: why a 51 MiB database is re-read at 69.5 MB/s | 20 % | 0.87 TiB and PSI | 60 | Q4 | bursts gone in a 10 s sample |
| C03 | `forgejo` mirror sync: schedule, IO tier, its 16-fold read amplification | 20 % | 1.49 TiB | 60 | none | sync moved off the busy hours; per-run bytes measured |
| C05 | Admission of build load: wire the existing gate into the paths that start builds | 20 % | the floor of the storm | 100 | G4 | a `go test` under PSI above the gate's threshold is refused in a fixture |
| D01 | The trim: pressure gate, weekly window, no USB cache disks | 20 % | one storm a week less | 45 | G2 | a trim under PSI above the gate is skipped and the next calm day runs it |
| E01 | `scripts/collector-read-budget.sh` (Consumed lines per timer) in the post-deploy check | rest | keeps O3 | 100 | none | selftest green; the check fails on a fixture with a 900 MiB run |
| E02 | Top-reader and refault-rate metrics, the alert, the budget lint for journal walkers | rest | keeps O1, O2, O3 | 100 | E01 | metric visible; lint fails on a `journalctl` under a 64M unit |
| E03 | Land the census and the request-stage scripts with fixtures | rest | the method out of `~/.cache` | 100 | none | both selftests pinned as flake checks |
| E04 | Runbook, AGENTS.md, CHANGELOG, queue rows | rest | the next session starts here | 60 | none | at most 3 new queue rows, row 60 points here |
| E05 | Re-census after 24 h, compare, status report with self-review | rest | the proof of O1 and O2 | 60 | B03, 24 h | the table "now, target, measured" filled in |
| D02 | Scheduler A/B on `nvme1n1` at runtime, restored after | rest | the latency half | 60 | G3 | three stage joins under one load, PSI beside them |
| A02 | Upstream overview: a discovery commit no longer launches a fleet pass | rest | the defect cannot return | 60 | G5 | upstream test green; input floated after the push |
| D03 | If D02 shows a win: the udev rule for NVMe, IO tiers rescoped | rest | latency | 100 | D02, G3 | eval green; idle tier probe passes under the new scheduler |
| D04 | The buildcache device: queue depth, UAS, a measured answer | rest | build latency | 100 | Q5, G6 | numbers written; a decision row if a move is the answer |
| D05 | The QLC root: who reads 7 KiB blocks and writes at 7 to 11 ms | rest | the second disk | 100 | Q3 | the top three named; a decision row per move |

## 7. Fine breakdown (every step at most 12 minutes)

Minutes are the ceiling. Every step ends with the verification named in its last column. "Scope" means a transient unit with `IOAccounting=yes` whose `Consumed` line gives the bytes read.

### Phase A

| ID | Step | min | Verify |
| --- | --- | --- | --- |
| A01.1 | Pin HEAD and status; re-read `configuration.nix:2380-2406` | 3 | line numbers unchanged |
| A01.2 | Set `hotspotSource = "off"`, drop `hotspotRefreshInterval`, rewrite the comment with F3 to F6 | 5 | `nix-instantiate --parse` rc 0 |
| A01.3 | In `overview.nix` delete the hotspot support (`:56-66`, `:129-135`, `:147-152`, `:193-217`) and leave a note where it went and why | 12 | `nix-instantiate --parse` rc 0 |
| A01.4 | Eval the rendered unit's `serviceConfig` and `environment` | 10 | no hotspot key, no tmpfs home, no bind mount, no `path` entry |
| A01.5 | `docs/services/overview.md`, `FEATURES.md:90`, `docs/DOMAIN_LANGUAGE.md:102` | 12 | the three say "off since 2026-12-10" with the number |
| A01.6 | Commit by pathspec | 5 | `git show --stat HEAD` lists only these files |
| A03.1 | List the ten MemoryMax sites (file and line) | 5 | ten rows |
| A03.2 | Edit the ten limits per D2; add `harden {}` and `TimeoutStartSec` to the watchdog | 12 | `nix-instantiate --parse` on each file, same call |
| A03.3 | Eval all ten `memory.max` values | 8 | ten values equal D2 |
| A03.4 | Budget note in the `lib/systemd.nix` header | 5 | parse rc 0 |
| A03.5 | Commit by pathspec | 3 | stat lists only these files |
| A04.1 | Read `system-health.nix:740-1000` and `:1367-1423`; write the walk table with keys | 10 | 13 rows |
| A04.2 | Add `walk_cached` (state file `<status> <count> <epoch>`, 1800 s) beside `walk_journal` | 12 | `bash -n` on the extracted script |
| A04.3 | Route the six `-24h` count walks through `walk_cached` | 10 | extracted script passes `bash -n` |
| A04.4 | oomd total: `--cursor-file` under `ReadWritePaths`, first run falls back to the window | 12 | a fixture of three runs counts 0, 1, 0 |
| A04.5 | Decide the papdashboard `-1h` pair: unchanged | 3 | note in the commit body |
| A04.6 | Run `system-health-rendered-unique` and the freshness selftest | 12 | both green |
| A04.7 | Three runs of the built script in a scope | 12 | at most 300 MiB each; every metric name present |
| A04.8 | Commit by pathspec | 5 | stat |
| A05.1 | Read `signoz-evaluator-deadman.nix:70-115` | 4 | line 88 located |
| A05.2 | `--reverse -n 1`, drop `tail` | 5 | extracted script passes `bash -n` |
| A05.3 | Old and new query in two scopes, compare verdict and bytes | 12 | same timestamp value; new run under 20 MiB |
| A05.4 | Eval, commit by pathspec | 6 | stat |
| A06.1 | `llama-vlm.nix:208` and `_llama-idle-activity.nix:60-62` in two scopes | 12 | bytes per call, Q6 answered |
| A06.2 | `llama-vlm.nix:208`: `--reverse -n 1`, `timeout 30` | 6 | extracted script passes `bash -n` |
| A06.3 | `_llama-idle-activity.nix`: cursor file and gap guard (a gap longer than the window runs the old query) | 12 | `bash -n` |
| A06.4 | `timeout 30` on the second call | 4 | `bash -n` |
| A06.5 | Cases: idle, active, missed run, corrupt cursor | 12 | four verdicts equal the old logic's |
| A06.6 | Three runs in a scope | 12 | under 50 MiB each |
| A06.7 | `tests/test-llama-chat-accelerator.nix` still passes; commit | 12 | test green, stat |
| A07.1 | Read the state handling of both collectors (`:55-90`) | 8 | two notes |
| A07.2 | Read the two live state files | 5 | `since` values are recent epochs, or Q7 is answered |
| A07.3 | Clamp `since=0` and non-numeric state to the seed window | 6 | `bash -n` |
| A07.4 | `--grep` inside `journalctl`, shell classification kept | 10 | `bash -n` |
| A07.5 | `scripts/test-mail-relay-verdicts-collector.sh`, `scripts/test-usb-flap-collector.sh` | 10 | both green |
| A07.6 | Two runs of each in a scope; commit | 12 | under 100 MiB each, stat |
| A08.1 | `monitor365.nix:1277-1346`: `harden {}`, `TimeoutStartSec`, `timeout 60` around the walk | 10 | `nix-instantiate --parse` |
| A08.2 | `inboxclean-canary.nix:64-66`: `--grep` inside, `wc -l` | 8 | parse rc 0 |
| A08.3 | Eval both scripts and `bash -n` the extracted text | 10 | rc 0 |
| A08.4 | One run of each in a scope; commit | 12 | under 100 MiB, stat |
| A09.1 | Read `signoz-coverage.nix:120-160`, `:520-580`; `signoz-migrator-guard.nix:230-340` | 10 | notes |
| A09.2 | One run of each with the new budget in a scope | 12 | bytes per run |
| A09.3 | If still above 300 MiB: one `clickhouse-client` call per run with a multi-query, or HTTP | 12 | `bash -n` |
| A09.4 | Same, second half and its selftest | 12 | selftest green |
| A09.5 | `niri-config.nix:308`: filter inside, count from a 600 s state window | 12 | `bash -n` |
| A09.6 | Runs in scopes; `niri.prom` present; commit | 12 | under 200 MiB, stat |

### Phase B

| ID | Step | min | Verify |
| --- | --- | --- | --- |
| B01.1 | Commit every tree change of phase A; note the rev | 5 | clean status |
| B01.2 | `git worktree add --detach ~/.cache/io-perf/wt <rev>` | 5 | worktree listed |
| B01.3 | Build the toplevel there with `--keep-going --no-link` (background) | 90 | rc |
| B01.4 | Read the result | 12 | rc 0, or every failing derivation named |
| B01.5 | Stale FODs: feed the log to `scripts/fod-hash-diff.sh --apply` in the real tree, commit, back to B01.1 | 30 | the store's deriver equals the current drv |
| B01.6 | Remove the worktree | 3 | `git worktree list` clean |
| B02.1 | Read live generation, newest deploy log, guard trip age, PSI, trim state | 5 | four values written down |
| B02.2 | `bash scripts/deploy-when-quiescent.sh --probe` | 5 | probe verdict |
| B02.3 | `bash scripts/deploy-when-quiescent.sh --fire` (background) | 12 per check | exit class |
| B02.4 | Read the deploy log tail | 5 | `deploy exited code=0`, boot entry anchored |
| B02.5 | Anchor: newest `system-N-link`, `/run/current-system`, `loader.conf` | 5 | the three agree |
| B02.6 | If refused: classify rc 12, 13, 1 and decide wait or ask | 12 | a line in the execution log |
| B03.1 | overview: cgroup `io.stat` now and after 15 min; hotspot commits in the journal | 12 | 0 MiB read, 0 commits |
| B03.2 | Every timer: last three `Consumed` lines | 12 | under budget |
| B03.3 | `scripts/post-deploy-check.sh`; Gatus "Overview" and "Overview vHost" | 12 | green |
| B03.4 | Write the before and after table into the execution log | 12 | table present |

### Phase C

| ID | Step | min | Verify |
| --- | --- | --- | --- |
| C01.1 | Per unit: `memory.current`, `high`, `max`, anon, file, pswpin, pswpout, `memory.events` | 12 | table |
| C01.2 | Read each module's limit and the working set (file it scans, heap) | 12 | budget against working set |
| C01.3 | Decide per unit: raise, restructure, or a decision row | 12 | four verdicts |
| C01.4 | Apply the clear raises | 12 | parse rc 0 |
| C01.5 | Q1: one unit with swap-in traffic only, its cgroup `io.pressure` against its `memory.pressure` | 12 | a yes or no with numbers |
| C01.6 | Commit; measure `high` growth after the next deploy | 12 | stat |
| C02.1 | Sample `papdashboard` for 60 s: `io.stat`, its SQLite files, the probe cadence in its journal | 12 | burst shape |
| C02.2 | Budget against its database and files | 12 | numbers |
| C02.3 | Fix: budget or probe cadence | 12 | parse rc 0 |
| C02.4 | Commit; note the after-measurement for E05 | 6 | stat |
| C03.1 | Find the mirror schedule and its IO tier | 10 | file and line |
| C03.2 | One sync in a scope: bytes and duration | 12 | numbers |
| C03.3 | Move the schedule off the busy hours, set the tier | 12 | eval green |
| C03.4 | Commit | 6 | stat |
| C04.1 | Talker table by identifier, and the ten most frequent `systemd` message shapes | 12 | table |
| C04.2 | Per shape: the unit that logs it and where its level is set | 12 | list |
| C04.3 | Quiet the per-request health logs that no alert reads | 12 | eval green |
| C04.4 | Re-measure lines per hour | 12 | before and after |
| C04.5 | Commit; remaining talkers as library rows | 12 | at most 3 rows |
| C05.1 | Read `scripts/nix-admission-gate.sh` and `platforms/common/programs/direnv-smart-lib.sh` | 12 | notes |
| C05.2 | Design the hook points (a BuildFlow step wrapper, direnv's `stenter` hook) | 12 | written design |
| C05.3 | Implement behind `G4` default: warn, then refuse | 12 | `bash -n` |
| C05.4 | Fixture: a fake PSI above the threshold refuses a `go test` | 12 | test green |
| C05.5 | Commit; `test-nix-admission-gate.sh` | 12 | green |

### Phase D

| ID | Step | min | Verify |
| --- | --- | --- | --- |
| D01.1 | Confirm the trim honors `x-systemd.notrim` in util-linux 2.42.4 (man page in the store) | 10 | quoted line |
| D01.2 | Add the option to the two USB cache mounts | 12 | eval green |
| D01.3 | `ExecCondition`: PSI above the gate skips, exit 0 with a journal line | 12 | fixture under PSI |
| D01.4 | Window and accuracy | 6 | eval green |
| D01.5 | Selftest and negative case; commit | 12 | green |
| D02.1 | Baseline stage join under BFQ for one load | 12 | table |
| D02.2 | Switch `nvme1n1` to `none`, join, PSI | 12 | table |
| D02.3 | Switch to `mq-deadline`, join, PSI | 12 | table |
| D02.4 | Restore `bfq` | 3 | `/sys/block/nvme1n1/queue/scheduler` |
| D02.5 | Tier probe: an idle-class reader against a BE/1 reader, once per scheduler | 12 | table |
| D02.6 | Write the verdict and the recommendation for G3 | 12 | verdict present |
| D03.1 | Udev rule scoped to the measured result | 12 | eval green |
| D03.2 | IO tiers rescoped; coverage audit updated | 12 | audit green |
| D03.3 | Negative cases; `docs/agents/stability.md` | 12 | harness green |
| A02.1 | Read `discovery_cache.go:596-650`, `hotspot_enrichment.go` | 6 | notes |
| A02.2 | Remove `c.hotspot.asyncEnrich()` from the commit path | 8 | diff of one hunk |
| A02.3 | Test: a discovery commit does not call the hotspot source | 12 | test fails on the old code |
| A02.4 | `go test ./internal/server/...` in `~/projects/overview` | 12 | green |
| A02.5 | Commit there by pathspec (another session's `go.mod` edits stay out) | 6 | stat |
| A02.6 | After G5: push, `nix flake update overview`, read the lock | 12 | lock rev moved |
| D04.1 | Origin of `nr_requests=2`: udev, module option, kernel default | 12 | answer |
| D04.2 | Live probe: `queue_depth`, `max_sectors` on `sdb`, one timed read test, restore | 12 | before and after |
| D04.3 | UAS: `lsusb`, the bridge's quirks, the kernel's table | 12 | answer |
| D04.4 | Numbers and a decision row for G6 | 12 | row present |
| D05.1 | Per-unit `io.stat` on `259:3`, top ten | 12 | table |
| D05.2 | Read sizes and write latency of the top three | 12 | table |
| D05.3 | Candidates for the hot tier, with sizes | 12 | list |
| D05.4 | One decision row per candidate | 12 | rows present |

### Phase E

| ID | Step | min | Verify |
| --- | --- | --- | --- |
| E01.1 | Script: list timer units, read the last N `Consumed` lines per unit, compare with a budget table | 12 | `bash -n` |
| E01.2 | Output shape: one line per unit, bytes per run, verdict | 12 | live run |
| E01.3 | Selftest with a fixture (a 900 MiB run must FAIL) | 12 | selftest green |
| E01.4 | Wire as the next numbered section of `scripts/pre-deploy-check.sh` and `post-deploy-check.sh` | 12 | both scripts' selftests green |
| E01.5 | Flake check pin; commit | 12 | `checks.x86_64-linux.collector-read-budget-selftest` |
| E02.1 | Textfile metric: bytes read since boot per unit, top 15, from the census parser | 12 | metric file present |
| E02.2 | `workingset_refault_file` rate and a `memory.events high` growth metric for budgeted units | 12 | metrics present |
| E02.3 | SigNoz panel and the alert (one unit above 50 GiB a day) | 12 | rule rendered |
| E02.4 | Budget lint next to `journal-glob-lint`: a rendered `journalctl` under a unit with MemoryMax under 512M fails | 12 | lint green on the tree |
| E02.5 | Negative case in `scripts/negative-test-lints.sh` | 12 | harness green |
| E02.6 | Commit | 6 | stat |
| E03.1 | `scripts/io-since-boot-census.sh`: devices, cgroups, stopped lives | 12 | live run |
| E03.2 | Fixtures for the three parsers (device total equal to `io.stat`; a Consumed line with fields after `disk.`) | 12 | fixtures present |
| E03.3 | `scripts/io-request-stages.sh`: `perf record`, the join, `-F` pinned | 12 | live run |
| E03.4 | Both pinned as flake checks; commit | 12 | checks green |
| E04.1 | `docs/agents/stability.md`: method and traps (section 11) | 12 | file reads whole |
| E04.2 | `AGENTS.md`: two bullets, each with its evidence path | 12 | bullets present |
| E04.3 | CHANGELOG entry, FEATURES row | 12 | present |
| E04.4 | Queue: row 60 points here; at most 3 new rows; tick what closed | 12 | `scripts/check-todo-system.sh` WARNs not higher |
| E04.5 | Commit by pathspec | 6 | stat |
| E05.1 | Run the census after 24 h | 12 | outputs |
| E05.2 | Table "now, target, measured" for O1 and O2 | 12 | filled |
| E05.3 | Status report under `docs/status/` with a self-review | 12 | file present |
| E05.4 | `scripts/plan-marker.sh <plan> done`; commit; push | 6 | marker reads EXECUTED |

## 8. Execution graph

```mermaid
flowchart TD
    subgraph A["Phase A: stop the waste (tree)"]
        A01["A01 overview hotspot off"] --> A03["A03 walker budgets"]
        A03 --> A04["A04 system-health scans"]
        A04 --> A05["A05 deadman newest match"]
        A05 --> A06["A06 vlm-cap idle"]
        A06 --> A07["A07 mail-relay and usb-flap"]
        A07 --> A08["A08 watchdog and canary"]
        A08 --> A09["A09 clickhouse timers and niri"]
    end
    A09 --> B01["B01 frozen worktree proof"]
    B01 --> B02["B02 gated deploy"]
    B02 --> B03["B03 verify reads"]
    B03 --> E05["E05 re-census after 24 h"]
    B03 --> C01["C01 budget thrash units"]
    B03 --> C02["C02 papdashboard"]
    B03 --> C03["C03 forgejo sync"]
    B03 --> C04["C04 journal volume"]
    B03 --> C05["C05 build admission, gate G4"]
    C01 --> C04
    C02 --> C04
    C03 --> C04
    C05["C05 build admission, gate G4"] --> E05
    E01["E01 read budget check"] --> B02
    E01 --> E02["E02 metrics and lint"]
    E02 --> E03["E03 census scripts"]
    E03 --> E04["E04 runbook and queue"]
    E04 --> E05
    D01["D01 trim, gate G2"] --> E04
    D02["D02 scheduler A/B, gate G3"] --> D03["D03 scheduler rule"]
    D03 --> E04
    D04["D04 buildcache, gate G6"] --> E04
    D05["D05 QLC root"] --> E04
    A02["A02 upstream overview, gate G5"]
    E05 --> END(["O1 and O2 measured"])
```

`E01` is listed before `B02` because the read-budget check is the proof of B03; it can be built in parallel with phase A.

## 9. Gates (owner decisions)

Each gate carries what makes a yes likely, how often it is asked, and what happens on no.

| Gate | Question | Recommended default | What makes yes likely | Attempts | On no |
| --- | --- | --- | --- | --- | --- |
| G1 | overview hotspot | off | closed 2026-12-10 by the owner | 1, closed | closed |
| G2 | The trim (asked 2026-11-27 as g2) | pressure gate, weekly, no USB cache disks | it ran into tonight's storm for over 90 minutes (F15) | 1 ask, 2026-12-10 | D01 parked; the storm class stays open on row 28 |
| G3 | Scheduler A/B at runtime, then the rule (asked 2026-11-27 as g1) | allow the measured hour; rule only on a win | the switch is one line and restored; the tier probe guards the design | 1 ask, 2026-12-10 | D02 and D03 parked |
| G4 | Build admission (row 20) | wire the existing gate, warn first | it refuses only above the gate's own PSI threshold | 1 ask | C05 parked |
| G5 | Push the upstream overview fix and float the input | yes | one hunk and one test; the defect costs any consumer 280 passes a day | 1 ask | A02 stays a local commit; SystemNix is not affected either way |
| G6 | Go caches (ruling 2026-11-30 stands) | keep; measure only | nothing asks to move them | 0 | D04 ends in numbers |
| G7 | Model weights in GTT against page cache | on-demand load with an idle TTL for units not in use | 38 GiB of GTT against 25 GiB of file cache (F12) | 1 ask, dated | C01 treats the anonymous side only |
| G8 | Hand stop or throttle of `overview.service` before the deploy | only if the deploy is blocked for more than a day | the config change is already in the tree then | 0 unless blocked | wait for the deploy |

## 10. Rollback

| Change | Roll back | Blast radius |
| --- | --- | --- |
| A01, A03 to A09 (module edits) | `git revert` of the commit, next deploy; or the previous generation (`nixos-rebuild switch --rollback` through the owner) | one unit each |
| B02 (the switch) | the previous generation; the profile keeps it | the same as every deploy on this host |
| Runtime probes of D02 | `echo bfq > /sys/block/nvme1n1/queue/scheduler` | gone after the next boot anyway |
| A02 (upstream) | revert in `~/projects/overview` | none for SystemNix |
| E01, E02, E03 (new checks) | delete the check and its pin | none |

## 11. Risks, and what this plan does not do

- **The deploy carries 177 commits of other sessions.** B01 proves the toplevel in a frozen worktree first; a red eval that is not this plan's is reported, not repaired.
- **A bigger budget could hide a leak.** The heaps are small and known; E02's `high` growth metric would show a unit sitting at its new limit.
- **A stale-while-revalidate count delays an alert by up to 30 minutes.** Only the 24 h windows are cached; every crash-loop and 30-minute detector still runs every 2 minutes.
- **The journal shrinks nothing in this plan's first step.** C04 is the slow lever; until it lands the 8 GiB cap stays.
- **Not planned:** moving the Go caches (ruling stands), disabling the dashboard, touching the memory-emergency guard's zones, changing `vm.swappiness` (ADR-009), any forced deploy, any stop of a unit by hand.
- **Not verified at planning time:** Q1 to Q7; the fleet-wide share that A03 recovers; the per-cold-scan footprint of a 24 h window (6 h measured at 655 MiB, 24 h estimated at 2.6 GiB).

## 12. Execution log

Appended by the executor, one line per task: time, HEAD, what, the verifying number.
| 2026-12-10 05:0x | A01 done (HEAD cfdf2383a+) | `hotspotSource = ""` (D1 deviation: upstream treats empty and "off" identically, module.nix:180-187; empty additionally renders no OVERVIEW_HOTSPOT_* env keys, which is this task's done-when); hotspotRefreshInterval dropped; wrapper sandbox/PATH/env/gitconfig/ioTier/path legs removed with a pointer comment; docs/services/overview.md, FEATURES.md:90, docs/DOMAIN_LANGUAGE.md:102 corrected | eval: rendered unit has NO TemporaryFileSystem/BindReadOnlyPaths, ProtectHome = "read-only", NO OVERVIEW_HOTSPOT_* keys |
| 2026-12-10 05:2x | A03 done | D2 budgets applied to all ten walkers + the page-cache charge rule into lib/systemd.nix's header; monitor365 watchdog gained harden{MemoryMax=1G} + TimeoutStartSec=2min (was unbounded, no timeout) | eval: system-health-metrics 4G; deadman/coverage/migrator/niri/llama-vlm-{cap,e4b}-idle 2G; watchdog 1G; canary/mail-relay/usb-flap 512M; nix-instantiate parse rc 0 on all eleven files |
