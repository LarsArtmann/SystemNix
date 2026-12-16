# Memory management on evo-x2, reviewed read-only: the brain's 40 GiB outside every cgroup, slice lines never touched this boot, 100 open sessions, the pool's ten kills; nothing edited; full status and self-review

**Scope.** This report covers one session on 2026-12-16 (about 16:00 to 18:50 CET) that answered four questions about memory limits on `evo-x2` with live, read-only probes. The session changed no configuration, built nothing, evaluated nothing, deployed nothing and ran no test. Its only writes are this report, two corrected lines and one new bullet in `docs/agents/stability.md`, and the library rows named in the harvest log. HEAD at report time: `ab25921c7` (`232568585` at 17:35, moved by other sessions' commits).

**Verified here** (fresh command output, all read-only):

- `date` (18:43:51 CET), `git rev-parse --short HEAD`, `git status --short`.
- `/proc/meminfo`, `/proc/vmstat`, `/proc/pressure/memory`, `/proc/swaps`, `/proc/sys/vm/*`, `/sys/kernel/mm/transparent_hugepage/*`, `/sys/kernel/mm/lru_gen/enabled`, `/sys/block/zram0/{comp_algorithm,disksize,mm_stat,backing_dev}`, `/sys/class/drm/card1/device/mem_info_*`: read four times between 16:05 and 18:35.
- The cgroup tree under `/sys/fs/cgroup`: `memory.current`, `memory.swap.current`, `memory.low`, `memory.high`, `memory.max`, `memory.swap.max`, `memory.peak`, `memory.events` and `memory.events.local`, plus `cgroup.procs` and `/proc/<pid>/{comm,status,stat}` for the 100 login session scopes and the desktop subtree.
- `journalctl`: the kernel's OOM lines of this boot, `llama-chat.service` since 16:10, `tq-agent-pool.service` from 2026-12-14 17:50 to 20:00 (first 40 matching lines), `systemd-oomd.service`, `--list-boots`.
- `systemctl show user@1000.service` and `systemctl cat llama-chat.service` (read-only).
- Tree files read: `platforms/nixos/system/boot.nix` (lines 1 to 15, 479 to 499, 593, 641 to 790), `lib/systemd.nix` (1 to 140), `modules/nixos/services/llama-chat.nix` (714 to 772, 940 to 950), `modules/nixos/services/tq-agent-pool.nix` (596 to 612), `platforms/nixos/system/networking.nix` (125 to 165), the header of `modules/nixos/services/memory-watermark-audit.nix`, `docs/agents/stability.md` (314 to 334), rows 21, 40, 79, 216, 222, 410, 411, 572, 588 of `docs/todo/stability.md`, row 35 of `docs/todo/ai-stack.md`, the queue header of `TODO_LIST.md`.
- Four sibling reports, by targeted greps only: 2026-12-13 20:26 (the 64-minute cold load), 2026-12-13 20:27 (27 sessions still stopped), 2026-12-14 00:42 (the memcg OOM closeout), 2026-12-14 22:27 (the movie storm). The 2026-12-10 IO plan, lines 96 and 361 (D2, G7).
- `bash scripts/check-todo-system.sh` before the library edits: rc 0, "OK: TODO queue/library structure clean", 179 unharvested §f-bearing reports (WARN).

**NOT verified here:**

- No claim in this report comes from a build, an eval, a VM test or a deploy. Every proposal is a design with live numbers behind it.
- Not read: the 17:25 hydra report (title only), the 2026-12-14 22:27 report beyond the grepped lines, `docs/services/llama-chat.md`, the memory-emergency-guard runbook and its thresholds, ADR-009, the kernel documentation.
- Not established: which units produced the 690,562 `max` events under `app.slice` (they no longer exist); why `llama-chat.service` stopped at 16:21:31, four minutes after a start; which pool task ran the ten killed `nix` processes; what watchdogd's 98 % watermark measures (its manual says only "free RAM based on data from /proc/meminfo"); the real `psi-wait-gate` flags (the live unit text names no gate path; the gate sits in a bridge script; the store path found was `psi-wait-gate-stub`, whose help prints nothing); who uses huge-page advice; whether the sessions older than a day are unused (age and size are measured, use is not); the exact time of one `MemAvailable` read (36.5 GiB) inside the 16:17:35 to 16:21:31 reload window.
- Not run: `scripts/session-start-probe.sh`.
- Quoted from the tree, from AGENTS.md or from sibling reports, not re-measured: the freeze #54 numbers (77.9 G resident and 53.6 G swap under an 80G ceiling), oomd killing `niri.service` on 2026-11-14 and on 2026-12-06, the GTT blind-spot measurement of 2026-11-28 (5.2 GB in the cgroup against 27 GB in GTT), "a flake check costs about 20 GB RSS", the pool's 207 GB eval read on 2026-12-14, `helium.service` limits not bounding the live browser.
- The tree carried modified files of other sessions at 17:35 (`home-assistant.nix`, `quickshell.nix`, `amd-npu.nix`, `configuration.nix`, `home.nix`, `scripts/deploy.sh`, two `tests/test-broadwell-*.nix`). None is this session's; none was read.

## Summary

- The tuning knobs are in good shape: swappiness, watermarks, zram, MGLRU, huge pages, the desktop floor and every limit are live as configured, and the slice's own lines were not touched once in 3.8 days.
- What costs memory is what stays resident: the chat brain (about 40 GiB in GTT while loaded, one third of the box, charged to no cgroup), 100 open login sessions (the 54 older than a day hold 13.6 GiB of RAM and 12.3 GiB of zram), and services that sit in zram.
- The brain is loaded most of the day. It came back two minutes after the unload I measured.
- The agent pool is the only unit the kernel killed this boot: ten `nix` processes at 7.9 GiB against its 8G ceiling on 2026-12-14, and each of the first two kills took the pool's main process and all three agents' runs with it.
- Four of the seven improvements I proposed were already open follow-ups of the 2026-12-14 22:27 report, which I had not read.
- Three answers need correction (section 2). Six library rows carry the open rulings; no queue row was minted.

## 1. The four questions and what was measured

| Question                                 | Answer given then                                                                                                                                                                                                                                                                                     | What holds after this report's re-reads                                                                              |
| ---------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| Explain `MemoryMax=100G`                 | Not a rendered unit on this box; the nearest is `user-1000.slice` with `MemoryHigh=80G`, `MemoryMax=90G`, `MemorySwapMax=48G` (`boot.nix:693`). `G` is binary. A `max` line is a hard per-cgroup limit: charge is reclaimed and pages go to zram; a cgroup OOM kill follows only when nothing is left | Holds. The slice's lines were not touched this boot                                                                  |
| Would we up that?                        | No, not on that evidence                                                                                                                                                                                                                                                                              | The conclusion stands; two of its numbers were wrong (section 2)                                                     |
| I paid for 128 GB and want to use 126 GB | Flat lines on a box whose largest consumer is invisible to cgroups are wrong in both directions: 23 GiB promised that do not exist while the brain is loaded, 16 GiB withheld while it sleeps                                                                                                         | Holds as arithmetic. It was not observed as an event this boot                                                       |
| Can we improve anything?                 | Seven items, ranked                                                                                                                                                                                                                                                                                   | Four were already listed by the 2026-12-14 22:27 report; one decision row on the pool has been open since 2026-10-20 |

### Where the RAM was (this boot, started 2026-12-12 22:03:20; MemTotal 123.9 GiB)

| Reading                     | Brain loaded (about 16:05) | Two minutes after its 16:15:44 unload (16:17:30) | Reload window (16:17:35 to 16:21:31, time not pinned) | Loaded again (18:35, `model loaded` at 17:40:32) |
| --------------------------- | -------------------------- | ------------------------------------------------ | ----------------------------------------------------- | ------------------------------------------------ |
| `MemAvailable`              | 31.2, then 28.2 GiB        | 66.8 GiB                                         | 36.5 GiB                                              | 23.7 GiB                                         |
| `MemFree`                   | 7.0 GiB                    | 48.7 GiB                                         | 15.6 GiB                                              | 11.1 GiB                                         |
| Cached                      | 30.5 GiB                   | not read                                         | 29.9 GiB                                              | 21.0 GiB                                         |
| `GPUActive`                 | 39.7 GiB                   | 4.5 GiB                                          | not read                                              | 42.7 GiB                                         |
| `mem_info_gtt_used`         | 40G                        | 4.5G                                             | not read                                              | 43G                                              |
| `llama-chat.service` cgroup | not read                   | not read                                         | not read                                              | 6.1 GiB resident, 674 MiB swap                   |

Other readings of the first pass: `user.slice` 30G resident and 18G swap, `system.slice` 28G and 14G, zram 29.9 GiB of originals in 8.3 GiB of RAM (ratio 3.6 to 3.7), SwapTotal 62.0 GiB.

### Login sessions (100 scopes, read at about 17:05)

| Oldest process in the scope                     | Scopes | Resident | In zram |
| ----------------------------------------------- | ------ | -------- | ------- |
| under 6 hours                                   | 22     | 4.7 GiB  | 0.4 GiB |
| 6 to 24 hours                                   | 24     | 1.5 GiB  | 2.3 GiB |
| 1 to 2 days                                     | 34     | 8.3 GiB  | 6.5 GiB |
| over 2 days                                     | 20     | 5.3 GiB  | 5.8 GiB |
| of which with a process still stopped (state T) | 8      | 4.3 GiB  | 5.2 GiB |

By 18:35 three newer scopes held 3.3, 2.8 and 1.5 GiB (`session-10956`, `session-10951`, `session-10600`).

### The boot's counters (uptime 327,438 s at the read)

| Counter                                  | Value                                             | Reading                           |
| ---------------------------------------- | ------------------------------------------------- | --------------------------------- |
| `pgsteal_file`                           | 7,663,323,877 pages (28.5 TiB)                    | file pages reclaimed              |
| `workingset_refault_file`                | 2,681,563,482 pages (9.98 TiB)                    | about a third of it read back     |
| `pswpout` / `pswpin`                     | 727,711,578 / 580,848,107 pages (2.71 / 2.16 TiB) | zram traffic                      |
| memory PSI `some` / `full`, total        | 9,320 s / 5,518 s                                 | 2.8 % / 1.7 % of uptime           |
| `pgmajfault`                             | 654,724,205                                       | about 2,000 per second            |
| `compact_stall` / `compact_fail`         | 1,507,225 / 1,061,580                             | 70 % of direct compactions failed |
| `thp_fault_alloc` / `thp_fault_fallback` | 632,220 / 850,098                                 | more fallbacks than allocations   |
| `oom_kill`                               | 10                                                | all in `tq-agent-pool.service`    |

Settings read live: `swappiness` 100, `page-cluster` 0, `watermark_scale_factor` 100, `watermark_boost_factor` 0, `vfs_cache_pressure` 150, `dirty_ratio` 5, `dirty_background_ratio` 1, huge pages `madvise` and `defrag` `madvise`, MGLRU on with `min_ttl_ms` 1000, zram zstd at 62.0 GiB with no backing device.

## 2. Corrections to this session's own answers

1. **"About 37 GiB sits outside the two slices" was wrong.** The slices held 30 and 28 GiB of 123.9 GiB, so about 66 GiB sat outside them: GTT 39.7, zram 8.4, free 7.0, kernel and the rest about 11.
2. **The 690,562 `max` events are not the slice's.** `memory.events` is hierarchical; I quoted it as the slice's own. Beside it, `memory.events.local` on `user-1000.slice` reads `low 0 high 0 max 0`: the slice never reached its own 80G or 90G line this boot. The inherited events sit under `user@1000.service/app.slice` (282,387 `high`, 690,562 `max` at 18:43); none of the 162 living descendants holds one (sample of 18:39:45), so short-lived units that no longer exist produced them. The claim "your slice is throttled by its line in agent storms" is not supported by this boot.
3. **"Leave as is: the guard" was unearned.** I did not examine the guard's thresholds or rules. It is not judged either way in this report.
4. **The brain did not stay asleep.** My "asleep" reading lasted two minutes: the service started again at 16:17:35, stopped at 16:21:31, and started at 17:30:35. The 36.5 GiB reading I could not explain was taken inside that reload window.
5. **The pool lost more than ten evals.** Its journal shows `Failed with result 'oom-kill'` at 18:13:00 and 18:42:21 on 2026-12-14, the main `tq` process killed with SIGKILL, left-over `gortex` and `ssh` processes staying in the cgroup, and a restart 30 seconds later each time with three agents over CV, SystemNix and go-taskqueue. Each death loses every agent's run ("batch deaths dead-letter the whole run").

## a) FULLY DONE

1. **The four questions answered with live evidence.** Scope: chat answers only. Evidence: the probe list in the scope line; nothing to commit.
2. **Verification gaps closed during the report pass** (read-only):
   - `memory.events` is hierarchical on this kernel, proven by `.local` beside it on four cgroups (`user-1000.slice`, `user@1000.service`, `system.slice`, `tq-agent-pool.service`).
   - The brain's afternoon timeline from its unit journal: stops at 16:15:44 and 16:21:31, starts at 16:17:35 and 17:30:35, `model loaded` at 17:40:32.
   - The pool's deaths and restarts on 2026-12-14 from its unit journal.
   - The location of the inherited throttle events (`app.slice`).
   - Four sibling reports and the 2026-12-10 IO plan grepped for the rulings that outrank a fresh design.
3. **Documentation fixed on sight** (the owner's standing rule for trivial, already-understood staleness):
   - `docs/agents/stability.md`, "ZRAM sizing for zram-only swap": the opening sentence said the live device was about 47 GiB on about 94 GiB of visible RAM; it now names 62 GiB on 123.9 GiB and dates the older figures.
   - Same file, "zram compression ratio": 3.2x became 3.6x with the date.
   - Same file, one new bullet with this session's measured facts (the brain's GTT weight, the two boxes the flat lines make, the hierarchical counter, the sessions, the pool).
   - Not done, and why: `docs/todo/stability.md` row "tq-agent-pool memory/IO budget raise" (open since 2026-10-20) still cites `tq-agent-pool.nix:472` (the line is 605 today) and lacks the 2026-12-14 data point. I wrote that edit before pre-flighting it, the auto-commit captured it at 18:59 under the report's first, longer file name, and I reverted it so the living docs stayed at their pre-edit state for the gate; the data point is in section d.

## b) PARTIALLY DONE

1. **Lines that follow the box (the "follower").** Done: the design and its numbers (a root timer that rewrites `memory.high`, `memory.max` and `memory.swap.max` on `user-1000.slice` from `MemAvailable` and GTT: asleep 84G high, 76G max, 45G swap; loaded 45G, 37G, 24G). Open: not built, not tested, no VM test, no ruling, and the owner's policy order is unstated (services keep their lines, the user's slice gets what is left). Blocker: owner ruling. Effort: L.
2. **Brain residency.** Done: the measurements and the two levers (a headroom check before a cold load; a shorter idle time). Open: the gate binary's real flags; the ruling (a 2026-12-13 report asked for the opposite direction, a longer idle time, to cut cold starts). Effort: S to rule, M to build.
3. **Compositor and oomd.** Done: located (`niri.service` under the desktop manager, `ManagedOOMPreference=none`, `KillMode=mixed`), and this boot has no oomd kill line. Open: the fix was not written; the decision row of 2026-12-06 is still open. Effort: S.
4. **`harden` without a swap bound.** Done: read in `lib/systemd.nix` (102 to 116), one live example measured. Open: the unit list and the default ratio. Effort: M.
5. **Huge pages.** Done: the counters. Open: no cause, no experiment. Effort: M.

## c) NOT STARTED

- Every configuration change: the slice lines, the brain's gate and idle time, the pool ceiling, `harden`, `ManagedOOMPreference` on the compositor, huge-page `defrag`. Why: each waits on a ruling (rows in the harvest log), and no message in this session asked for an edit.
- A capture script for "where the RAM is" and the two metric additions. Why: library rows only, see the harvest log.
- The five open follow-ups of the 2026-12-14 22:27 report (its "what is missing" list: the swap-bound audit, the brain's admission rule, the pool's eval refusal, the stopped sessions, the browser's limits). Why: another report's items; named here so the next harvest finds them together with mine.

## d) TOTALLY FUCKED UP

### In the system (found or confirmed inside this session's scope)

1. **The agent pool kills its own work.** `MemoryMax=8G` against `nix` processes of 7.9 GiB: ten kernel kills on 2026-12-14 between 17:58:11 and 19:56:31, 963,400 touches of the line, the unit dead twice in the first 45 minutes. Severity: high (wasted work, restarted runs, load). Root cause: a ceiling sized before whole-repo evals ran in the pool. Mitigation: none; no kill since 2026-12-14 19:56. The ruling (16G or 32G) has been open since 2026-10-20 (`docs/todo/stability.md:410`).
2. **A cold load of the brain asks PSI, not the box.** 43.65 GB go into GTT whenever a request names the model and the pressure gate passes; `MemAvailable` is not read. Severity: critical when it meets a full or storming box (64 minutes inside the IO storm of 2026-12-13, a sibling report's number). Root cause: the gate predates the 35B brain. Mitigation: none.
3. **Sessions accumulate.** 100 login scopes; the 54 older than a day hold 13.6 GiB and 12.3 GiB of zram, about 17 GiB physical on a box that runs with 24 to 31 GiB available. 8 scopes still hold a process stopped by the 2026-12-13 pause. Severity: medium. Root cause: no session admission or reaping, and an owner decision open since 2026-12-13. Mitigation: none.
4. **690,562 `max` and 282,387 `high` events from unidentified short-lived units under `app.slice`.** Severity: unknown until the units are named (a small cap on a short collector is harmless; a thrashing one is not). Root cause: unknown. Mitigation: none.
5. **Flat slice lines.** Severity: medium as design, zero as event this boot. Root cause: the lines were sized for anonymous memory; GTT is not charged.
6. **`harden` caps resident memory only.** `monitor365-server` holds 3.1 GiB in zram on 971 MiB resident. Severity: low today, the storm class of 2026-12-14. Root cause: no default for `MemorySwapMax`.
7. **Stale documentation** (two lines fixed here): the zram sizing sentence and the compression ratio; the pool row's line reference. Severity: low.

### This session's own mistakes

1. The first session histogram was wrong and silent: `/run/systemd/sessions/*.leader` is not readable for this user, so the read produced 100 empty records ("under 6 hours, state unknown"). Caught because the output was implausible; redone from `/proc/<pid>/stat`. This is the swallowed-error read the AGENTS.md rules name.
2. The first desktop-swap read was empty: `cgroup.procs` of `user@1000.service` lists no child processes. Redone recursively.
3. A mis-escaped unit path made `busctl get-property` time out; `systemctl show` answered at once.
4. Hand date arithmetic produced a phantom 40-minute clock step at boot; `date -d` showed none. Nearly a false anomaly.
5. I suspected oomd dead since 2026-12-12 from a four-line unit journal. Wrong: the stop line belongs to the previous boot and the cgroup holds one process.
6. The second answer answered the literal question and missed the policy behind it, and carried two wrong numbers (section 2, items 1 and 2).
7. Skipped at the start: `scripts/session-start-probe.sh`, the sibling-report pre-read (`rg -il docs/status/`), and a HEAD pin. The planning pre-read listed three files; I opened none until this report pass.
8. I read the stale zram sentence at 16:10 and did not fix it on sight.
9. I walked the cgroup tree by hand three times instead of capturing it once to a file.
10. `xargs` is blocked in this shell; one report-preparation command was lost whole and rerun.
11. The psi-wait-gate check stopped at a stub binary in the store instead of reading the live unit.
12. I proposed four improvements that the 2026-12-14 22:27 report had already listed as open. Reading it first would have saved an hour and made the answers better.
13. Wall-clock: about 2 hours 50 minutes for a read-only review, much of it exploratory.

## e) WHAT WE SHOULD IMPROVE

| Pattern                                              | Impact                                                      | Fix                                                                                                           |
| ---------------------------------------------------- | ----------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| A review starts probing before it reads its siblings | duplicate findings (four of seven here), wrong attributions | first command of any diagnosis: `rg -il <topic> docs/status/ docs/todo/`, then read the hits' follow-up lists |
| Hand-rolled probes, repeated                         | three walks, one wrong read                                 | one capture script to a file (`scripts/memory-where.sh`), then grep                                           |
| A hierarchical cgroup counter quoted alone           | a parent blamed for its children                            | quote `memory.events.local` beside `memory.events`, always                                                    |
| A ceiling sized without its workload                 | the pool kills its own evals                                | size from measured peaks per task class; the ruling row exists since October                                  |
| A load that reads pressure but not headroom          | a 40 GiB load into a full box                               | a `MemAvailable` floor before the model start                                                                 |
| A hardening helper without a swap default            | capped units spill into zram                                | a default `MemorySwapMax`, or an audit that fails the gap                                                     |
| Sessions without an end                              | 17 GiB physical in day-old scopes                           | admission cap (row exists) and a keep-list                                                                    |
| Old decision rows get no new data                    | a two-month-old ruling waits with stale numbers             | append dated data points to the row itself                                                                    |

## Self-review

1. **What did you forget?** The sibling reports, the session-start probe, the HEAD pin, the on-sight doc fix, and that `memory.events` counts children. All five are corrected or recorded here.
2. **What is stupid that we do anyway?** Flat ceilings on a box whose largest consumer is invisible to them; agent sessions that never end; a pool ceiling below its tasks' measured size; my reflex to answer a sizing question with more probes instead of the reports that already held the answer.
3. **What could you have done better?** Recognize the policy in the third question one turn earlier; one capture instead of three; read the four reports first.
4. **What could you still improve?** Section f.
5. **Did you lie?** No intentional lie. Five statements were wrong or unearned and are corrected in section 2: the 37 GiB, the attribution of the 690,562 events, "leave the guard as is", the sleeping brain, and the pool's loss.
6. **How can we be less stupid?** The four rules in section e.
7. **Ghost systems?** Found, not re-verified by me: `helium.service` carries 16G and 24G limits while the live browser runs in an app scope outside that unit (2026-12-14 22:27 report, item 5). Should it be integrated? Yes: the limit belongs where the browser runs. Value: a real bound on the largest desktop process. Second: oomd's `SwapUsedLimit` arms no unit (a queued row already says so).
8. **Scope creep?** Yes. The fourth question turned an explanation into a whole-box audit, and the follower is a new unit where the owner asked for a bigger number. It is a proposal, clearly marked.
9. **Did we remove something useful?** Nothing was removed.
10. **Split brains created?** None. Observed: the brain's residency trade-off is now asked in two directions (a 2026-12-13 report: longer idle to cut cold starts; this report: shorter idle to free RAM). One row holds both sides.
11. **Tests?** None of the proposals has an eval-time assertion or a negative leg; the follower would need a VM test and the `harden` default an audit leg plus negative tests. This session changed no code and ran no test.
12. **Inherited claims re-verified?** Live: the slice lines, the floor (6.0G), the pool's two limits, the compositor's cgroup, zram's algorithm and size, the sysctls, oomd's process. Inherited and labelled: everything in the scope line's last paragraphs.

## f) Next (ordered by value)

1. Rule on the slice lines: keep them flat and re-size, or build the follower. High. S to rule, L to build. Decision.
2. Rule on the brain's residency: a `MemAvailable` floor before a cold load, and how many idle minutes the 40 GiB may stay. Critical. S to rule, M to build. Decision.
3. Name the since-removed units behind the 690,562 `max` and 282,387 `high` events under `app.slice` (two older items ask the neighbouring questions: 2026-10-10 05:24 §f.50 on counter semantics for short-lived units, and 2026-11-26 08:05 item 7 on a `memory.events.local high` metric per AI unit). Medium until named. M. Investigation.
4. Name the sessions to keep; close the 8 with a stopped process and the rest older than a day. High. S. Decision.
5. Pool ceiling: rule on the row open since 2026-10-20 (16G or 32G); its line reference has moved to `tq-agent-pool.nix:605`, and the 2026-12-14 data point is in section d. High. S. Decision.
6. Default `MemorySwapMax` in `harden`, or an eval-time audit for the gap. Medium. M. Quality.
7. One capture script for "where the RAM is". Medium. M. Tooling.
8. Measured facts into `docs/agents/stability.md`. High for the next session. S. Documentation. Done in this pass.
9. Stale zram lines in the stability guide. Low. S. Documentation. Done in this pass.
10. Compositor exempt from oomd: the decision row of 2026-12-06 stands; this boot had no kill. Medium. S. Decision.
11. Session admission cap: the decision row exists. High. M. Decision.
12. Session-age metrics in `system-health` (count over one and two days, their resident and swap). Medium. M. Monitoring.
13. `memory.swap.peak` of the big units in the collector (root has no `swap.peak`; units do). Low. S. Monitoring.
14. Put the GTT series beside `MemAvailable` on the memory panel, after checking it is not there. Medium. S. Monitoring.
15. Baseline before any change: the table in section 1 is the 2026-12-16 baseline; re-read the same counters at equal uptime. Medium. S. Process.
16. One boot with huge-page `defrag` set to `defer`; compare `compact_stall`, `compact_fail` and `thp_fault_fallback` per hour. Low. M. Experiment.
17. Attribute the 632,220 huge-page faults to their processes. Low. S. Investigation.
18. watchdogd's 98 % watermark: read its source and state the measured field at `boot.nix:762`. Medium. S. Documentation.
19. Read the real `psi-wait-gate` flags; can it take a `MemAvailable` condition (needed by item 2). Medium. S. Investigation.
20. Pool eval refusal under pressure: the ready row "tq pool quiet-host gate / tq pool pause" exists. High. S to M. Feature.
21. Row the five open follow-ups of the 2026-12-14 22:27 report. Medium. S. Process.
22. The `hydra` units inside the desktop manager's cgroup share its 6 GiB floor (`hydra-chain-3` 4.7 GiB, `hydra-final-1` 1.6 GiB under a 40G line); whether they belong there is the hydra session's question. Low. M. Decision.
23. Trash the wrong first-pass scratch file. Low. S. Cleanup. Done in this pass.
24. The pool row's moved line reference and its missing data point. Low. S. Documentation. Not done (section a, item 3).
25. A rule for the next read-only review: siblings first, session-start probe, one capture, `local` beside hierarchical. Low. S. Process. Recorded in section e.

## g) Questions

1. **Which login sessions are yours to keep?** I can date the 100 scopes and sum their memory; I cannot see intent. Is it right to close the 8 scopes with a process stopped since 2026-12-13 and every other scope older than a day, unless you name one?
2. **How long may the warm brain keep its 40 GiB?** Today it stays 60 minutes after the last request and was loaded most of this afternoon. A shorter idle time frees the RAM and makes the next request wait for a cold load (10 minutes today under load, 141 seconds measured on 2026-12-11). And may a cold load wait when `MemAvailable` is below the model's size?
3. **The pool:** when an agent task needs more than 8 GiB, should the ceiling rise (16G, or 24G to 32G), or should pool tasks be barred from whole-repository evaluations? The row from 2026-10-20 asks 16G or 32G.

## Harvest log

Intake: no queue row was minted (the queue's rule: a session closes as many rows as it mints; this session closed none). The six new rows are library-only; the two ready ones carry the note the library already uses for a row that owes its queue twin.

The rows were pre-flighted with the docs gate before they landed (`docs-gates freshness . --pre-flight`): the first attempt did not finish in 240 s, the second ran 10 minutes 42 s and judged the first wording UNSAFE (41 items would flip; the word "improvements" in the report's first, longer file name, plus `MemAvailable`, `zram` and "slices", crossed the gate's generic threshold), the third refused a rewrite target, the fourth returned SAFE. That is why the report carries a shorter name than the one it was first written under, and why the rows avoid those words.

| §f | Disposition                  | Destination or reason                                                                                                                                                                                                     |
| -- | ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1  | new row, decision            | `docs/todo/stability.md`, "user-1000.slice ceilings: keep the flat 80G/90G/48G lines or make them follow the chat brain's load state"                                                                                     |
| 2  | new row, decision            | `docs/todo/ai-stack.md`, "Chat brain residency against a full box"                                                                                                                                                        |
| 3  | new row, ready, library only | `docs/todo/stability.md`, "Name the since-removed user units behind 690,562 max and 282,387 high events under app.slice" (queue twin owed)                                                                                |
| 4  | new row, blocked:user        | `docs/todo/stability.md`, "Close the login sessions nobody uses"                                                                                                                                                          |
| 5  | existing row, kept as is     | `docs/todo/stability.md` row "tq-agent-pool memory/IO budget raise" (open since 2026-10-20); premise re-checked 2026-12-16: limit live at 8G, the code line is 605 now; the row itself was not edited (section a, item 3) |
| 6  | new row, decision            | `docs/todo/stability.md`, "Default MemorySwapMax in harden"; the 2026-12-14 22:27 report's item 2 is the same ask                                                                                                         |
| 7  | new row, ready, library only | `docs/todo/stability.md`, "One capture command for where the RAM is" (queue twin owed)                                                                                                                                    |
| 8  | done in this pass            | `docs/agents/stability.md`, new bullet in "ZRAM & Memory Reclaim"                                                                                                                                                         |
| 9  | done in this pass            | `docs/agents/stability.md`, two lines corrected                                                                                                                                                                           |
| 10 | existing row                 | `docs/todo/stability.md` row "Exempt the compositor from systemd-oomd kills" (decision since 2026-12-06)                                                                                                                  |
| 11 | existing row                 | `docs/todo/stability.md` row "Parallel-agent-session concurrency cap"                                                                                                                                                     |
| 12 | not rowed                    | intake control; re-row with the next pass that has queue budget                                                                                                                                                           |
| 13 | not rowed                    | intake control                                                                                                                                                                                                            |
| 14 | not rowed                    | intake control; check first whether the panel has it                                                                                                                                                                      |
| 15 | recorded here                | this report's section 1 is the baseline                                                                                                                                                                                   |
| 16 | declined                     | cause not attributed; re-open when a stall is tied to compaction                                                                                                                                                          |
| 17 | declined                     | same reason                                                                                                                                                                                                               |
| 18 | not rowed                    | intake control; the manual's wording is quoted in the scope line                                                                                                                                                          |
| 19 | not rowed                    | intake control; it is a prerequisite of §f.2's build step                                                                                                                                                                 |
| 20 | existing row                 | `docs/todo/stability.md` row "tq pool quiet-host gate / tq pool pause"                                                                                                                                                    |
| 21 | not rowed                    | another report's items; named in section c for the next harvest                                                                                                                                                           |
| 22 | not rowed                    | the hydra session's area (its 17:25 report, unread here)                                                                                                                                                                  |
| 23 | done in this pass            | the first-pass session file under `~/.cache/memory-review/` is trashed; the corrected one and the captures stay                                                                                                           |
| 24 | not done                     | the pool row is left as it is (section a, item 3)                                                                                                                                                                         |
| 25 | recorded here                | section e                                                                                                                                                                                                                 |

Not harvested into `TODO_LIST.md` or `ROADMAP.md`: the three questions in section g (questions are not tasks) and every item marked "not rowed".

After landing:

- `bash scripts/check-todo-system.sh` before and after: rc 0, "OK: TODO queue/library structure clean", 3 WARN lines and 179 unharvested reports both times; this report is now cited by the libraries.
- The gate's land-parity check reports all six rows as missing, before and after the auto-commit. Each stamped line is present once in the libraries, byte-identical to the batch (`cmp`). The cause is in the gate's defaults: its living docs are `TODO_LIST.md`, `ROADMAP.md` and `CHANGELOG.md` (`internal/config/config_defaults.go:12` in the local `docs-gates` checkout), and this repository's `.docs-gates.json` sets only `audit_max`, so the domain libraries are outside the set the check reads. In this repository that check is blind for library rows; the rows are proven by the byte comparison and by the repository's own todo gate.
- The pre-flight reports that five foreign items would read as harvested through token overlap (accidental, not a harvest): 2026-09-17 00:39 item 9, 2026-09-17 02:54 item 20, 2026-12-08 16:58 item 39, 2026-12-16 03:25 item 12, and one item of 2026-12-16 08:50.
- The gate's stamp file `.docs-gates-preflight.json` is tracked in this repository; the tool calls it local editor state that should be git-ignored.

## How to reproduce the main readings

```console
rg 'GPUActive|MemAvailable|MemFree' /proc/meminfo
cat /sys/fs/cgroup/user.slice/user-1000.slice/memory.events /sys/fs/cgroup/user.slice/user-1000.slice/memory.events.local
cat /sys/fs/cgroup/system.slice/tq-agent-pool.service/memory.max /sys/fs/cgroup/system.slice/tq-agent-pool.service/memory.events.local
journalctl -k --no-pager -o short-iso | rg 'Memory cgroup out of memory|Killed process'
journalctl -u llama-chat.service --since '2026-12-16 16:10' --no-pager -o short-iso | rg 'Started|Stopped|model loaded'
journalctl -u tq-agent-pool.service --since '2026-12-14 17:50' --until '2026-12-14 20:00' --no-pager -o short-iso | rg 'Failed with result|Killing process|agent-pool:'
rg -n 'user-1000.slice|desktopFloor' platforms/nixos/system/boot.nix
```

The corrected session census is `~/.cache/memory-review/sessions2.txt` (one line per scope: resident, swap, age of the oldest process, stopped member or not).
