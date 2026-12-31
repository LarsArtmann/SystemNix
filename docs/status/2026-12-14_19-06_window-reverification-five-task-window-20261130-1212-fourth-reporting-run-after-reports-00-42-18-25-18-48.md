# Window re-verification: five tasks of 2026-11-30 to 2026-12-12, fourth reporting run (after the 00:42 closeout and the 18:25 and 18:48 re-verifications)

**Created:** 2026-12-14 19:06 CET (the file's minute; the skeleton commit `b55e9cea2` followed at 19:07:36 and is amended into the commit that carries this text) · status reporter for the done prompt of task `000001a26af0da8c49793174f29400000000`, its twenty-second claim

**Scope.** A verification-only pass, as the dedup rule prescribes for a same-window dispatch. No commit lies between `ae7b8a600` (18:47:47, the commit of the third report) and the skeleton of this one, so the tree the third pass read is the tree now; every landing was re-grepped at HEAD anyway. Read, 19:06 to 19:10: the node-exporter textfiles, the `llama-vlm-e4b` unit, the pool unit's cgroup files, the kernel log of the current boot since 18:35, the journals of `tq-agent-pool` (since 18:36), `keepalived` and `gatus` (since 18:51) and `forgejo` (since 18:51), all at generation 1053 (`/run/current-system` and the newest profile link both `5mx1d6d0…`). The queue journal was read fresh at 19:09:28. Not read, and why: which command each killed `nix` process ran (the kernel log names the process, not its arguments); why the pool's main process ended with SIGKILL (the kernel log lists no killed `tq` process); the Pi (its probe state is the Pi session's reading of 17:29, cited); `nix flake check` was not run before this commit (e.2 says what runs after it).

**Dispatch-time dedup.** SAME-WINDOW, fourth time. `docs/status/2026-12-14_00-42_window-closeout-five-task-window-forgejo-lock-monitor365-dir-bytes-llama-flags-memcg-oom-kaby-address.md` (`f93cc0373`) is the full pass; `docs/status/2026-12-14_18-25_window-reverification-five-task-window-20261130-1212-report-of-00-42-requeued-by-slow-verify-gate-pi-dns-probe-deployed.md` (`6de56ea24`) and `docs/status/2026-12-14_18-48_window-reverification-five-task-window-20261130-1212-third-reporting-run-after-reports-00-42-and-18-25.md` (`ae7b8a600`) are its re-verifications. The payload is unchanged: the same five task ids, completion timestamps and `dedupKey`. Sections a) to c) are satisfied by citation to those three; each landing is marked at HEAD below; band drift (h) is read fresh.

| Landing                                                                                                            | At HEAD                                          | Live, 19:09                                                                                                                                                    | Verdict   |
| ------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------- |
| Memcg storm-timeout replay (`system-health.nix` lines 463, 475, 1053; `selftests.nix:1826`; the fixture script)    | unchanged                                        | `system_memcg_oom_scrape_errors 0`; no gatus alert for the check since 18:51                                                                                   | GREEN     |
| `--no-mmap`/`--direct-io` row ticked (`TODO_LIST.md:477`); runbook bullet (`docs/services/llama-rag.md:33`)        | unchanged                                        | not applicable                                                                                                                                                 | GREEN     |
| llama-vlm on the iGPU (`configuration.nix:1720`)                                                                   | unchanged                                        | the unit renders `--gpu-layers all --load-mode none`                                                                                                           | GREEN     |
| kaby static address (`platforms/nixos/kaby/default.nix:471`, `:491`; `TODO_LIST.md:491` `[x]`)                     | unchanged                                        | not applicable                                                                                                                                                 | GREEN     |
| DNS probe fix (`dns-failover.nix:18`, `:26`; the Pi since `2a21f2baa`)                                             | unchanged                                        | evo-x2: no FAULT or MASTER line and no probe overrun since 18:51                                                                                               | GREEN     |
| Storage ledger's readings (`TODO_LIST.md:166`, `:168` `[x]`)                                                       | unchanged                                        | third point: the gauge reads 84921758802 (3.7 MB below the 18:49 reading), `storage_collector_dir_size_last_success_unix_secs` = 18:52:02, `refresh_skipped 0` | GREEN     |
| Storage ledger gate still 1000 bp (`storage-collector.nix:188`; `TODO_LIST.md:178`, `:180` open)                   | unchanged                                        | three scheduled walks in a calm hour passed it: 18:12:02, 18:32:02, 18:52:02                                                                                   | unchanged |
| Forgejo: lock row open (`TODO_LIST.md:600`); `lars/wise-go` failing                                                | unchanged                                        | since 18:51: 1,056 journal lines, no prune line, no `Repository 182` line, one more `lars/wise-go` line                                                        | unchanged |
| Documentation (FEATURES row 66, README line 136, AGENTS.md llama-vlm sentence, the appendices of the 00:42 report) | present as the second and third passes left them | not applicable                                                                                                                                                 | GREEN     |

## a) FULLY DONE

By citation: section a of the 00:42 report (items 1 to 6) and section a of the 18:25 report (the Pi half of the DNS probe fix; the ledger's first reading). Nothing new landed for this window since 18:32:48.

## b) PARTIALLY DONE

By citation: section b of the 18:25 report; every row it names is still open. The ledger has three points now, twenty minutes apart, all from a calm hour (io PSI `some avg10` 1.86 at 19:09); whether it refreshes on a stormy day is still the open question of `TODO_LIST.md:178` and `:180`.

## c) NOT STARTED

By citation: section c of the 18:25 report; `TODO_LIST.md:178`, `:179`, `:180`, `:492`, `:496`, `:600`, `:807`, `:808` are all still `[ ]` at HEAD.

## d) TOTALLY FUCKED UP

By citation for the window (00:42, section d) and for the day (18:25 and 18:48, section d). New since 18:47:

1. **The third closeout was discarded the same way as the second.** Kernel log, current boot: 18:57:49 `nix invoked oom-killer`, then `Memory cgroup out of memory: Killed process 383377 (nix) … anon-rss:7961436kB` with `oom_memcg=/system.slice/tq-agent-pool.service`; 19:01:02 the same for pid 460879 (`anon-rss:7902556kB`). The unit's journal: `Main process exited, code=killed, status=9/KILL`, `Failed with result 'oom-kill'`, `Scheduled restart job, restart counter is at 3`, `Started` at 19:01:32. The task: `task.released` at 19:05:52 and `task.claimed` (`worker-92889`) in the same second, no `task.completed`. The third run's verdict (18:54:49, 165 bytes, read back) is gone; `/tmp` holds only the empty file of the present claim.
2. **Both cycles have the same shape, and it fits the verify gate.** This task's agent exited at about 18:37 and at 18:54:49. Each time a `nix` process inside the pool's cgroup was killed at about 8 GB of anonymous memory 2.5 to 3 minutes later (18:39:35, 18:57:49); each time a second `nix` of the same size was killed 3 minutes after that (18:42:21, 19:01:02), and the pool's main process ended with the second one. `.tq-verify` is `nix flake check --no-build`, and the pool's own log prints nothing between its start banners. That the first `nix` of each pair is the gate is an inference from timing and from that file: the kernel log does not record the command.
3. **The arithmetic.** The pool's cgroup: `memory.max` 8 GiB, `memory.swap.max` 4 GiB; the kernel gives each killed process about 7.9 GB anonymous. `system_memcg_oom_kills_total_24h` is 6 (2 at 18:24, 4 at 18:49), all in `system.slice/tq-agent-pool.service`. This task: 22 claims, 19 requeues, 2 releases, 0 completions, four reporting runs. The unit also keeps processes of earlier runs across its restarts (`Found left-over process 3339313 (gortex) … 391327 (ssh) in control group while starting unit`).
4. **Queue since the previous journal read** (18:49:19 to 19:09:28, all pool repos): 5 claims, 4 requeues (all four the dirty-tree preflight of `/home/lars/projects/CV`), 1 release, no completion.

## e) WHAT WE SHOULD IMPROVE

1. **The SystemNix verify gate cannot finish inside the pool as the pool is sized.** Its evaluation reaches the 8 GiB ceiling of the cgroup before it ends, the kernel kills it, and the pool goes with it (twice of two today), with the two other agents' runs. Every SystemNix close-out that reaches the gate repeats this until one of three things changes: the gate's command for a documentation-only diff (`TODO_LIST.md:1661`), the cgroup's ceiling (`docs/todo/stability.md:410`, the owner's 16G or 32G), or a warm evaluation cache. No new row: both exist, and this report is evidence for them.
2. **What this run does about its own exit.** This session's shell is in the pool's cgroup too (`/proc/self/cgroup`: `/system.slice/tq-agent-pool.service`), so the walk is not run here. Right after the commit that carries this report, the gate's own command runs once on the committed tree in a transient unit of the user manager, with the daemon-pause lease held so the commit stays HEAD, and this session exits only when it has returned. If the queue's gate then finds the evaluation cache warm, it needs neither the 8 GB nor the minutes. The outcome cannot be in this file, because a later commit would cold the cache again: the queue journal holds it, `task.completed` for this task or another `task.released`.
3. **Left-over processes of dead runs stay in the pool's cgroup** and count against its ceiling. Rowed: `docs/todo/services.md:200` (the orphan class).
4. **The skeleton commit is what a killed closeout leaves behind**, and it has carried the queue footer four times.
5. By citation, unchanged: section e of the 00:42, 18:25 and 18:48 reports.

## f) Up to 50 next things

**No new queue item and no tick.** The tree has not changed since the second pass and no row's evidence changed. The next things, by the row that owns each:

1. The gate's command for documentation-only diffs and verdict durability: `TODO_LIST.md:1661`, `:1664`. Tonight's evidence: the gate's `nix` process dies at the cgroup's ceiling and takes the pool with it.
2. The pool's memory ceiling: `docs/todo/stability.md:410` (the owner's decision). The pool's orphans: `docs/todo/services.md:200`.
3. Ledger gate and storm question: `TODO_LIST.md:178`, `:180`; runbook: `:179`.
4. Forgejo mirror health and the lock line: `TODO_LIST.md:807`, `:600`.
5. The `.53` drill and the restart question: `TODO_LIST.md:492`, `:808`.
6. By citation: items 8 to 28 of the 00:42 report.

## g) Questions only the owner can answer

No new question. The two BLOCKED rows of the first report stand unchanged (`TODO_LIST.md:180`, `:808`).

## h) Band drift

**None recorded** (fresh read, 19:09:28). The journal's 36,389 facts, from 2026-09-10T02:21:43 to 2026-12-14T19:09:28, hold no `task.reprioritized` fact. Since the previous read (18:49:19) the fact types are `task.claimed` 5, `task.requeued` 4, `task.released` 1. No priority moved by a recorded decision; what moved moved by requeue and by the release of d.1.

## Verification table of this pass

| Check                                      | Result                                                                                                                                    |
| ------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------- |
| Earlier reports                            | the 00:42 report read in full in the second pass; the 18:25 and 18:48 reports are this reporter's own text and were not re-read from disk |
| Tree identity                              | `git log ae7b8a600..HEAD` before the skeleton: empty; landings re-grepped at HEAD: the table above                                        |
| Live reads 19:09 to 19:10, generation 1053 | textfiles, one unit file, the pool cgroup, the kernel log since 18:35, four journals                                                      |
| Queue journal                              | `tq facts` at 19:09:28: 36,389 facts; 0 `task.reprioritized`; this task: 22 claims, 19 requeues, 2 releases, 0 completions                |
| `nix flake check`                          | not run before this commit; one run of the gate's command after it (e.2), outcome not in this file                                        |
| Queue writes                               | none: no row appended, reworded or ticked                                                                                                 |

## Re-verification appendix (2026-12-14 19:45, the queue's fifth reporting run of this window)

This report's run recorded its verdict, ran the gate's command twice outside the pool (one complete pass of 7 minutes) and exited at about 19:33; the kernel OOM killer killed a `nix` process of about 8 GB inside `tq-agent-pool.service` at 19:35:50 and again at 19:38:31, the pool's main process ended with the second, and the task was released and re-claimed at 19:43:23 with no `task.completed` fact. The warm cache did not help the gate. The text above is left as written; the fifth pass is `docs/status/2026-12-14_19-46_window-reverification-five-task-window-20261130-1212-fifth-reporting-run-four-verdicts-lost-to-the-gate.md`, and every landing of this report is green there at HEAD.

Task-Queue-ID: 000001a26af0da8c49793174f29400000000
