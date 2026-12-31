# Window re-verification: five tasks of 2026-11-30 to 2026-12-12, third reporting run (after the 00:42 closeout and the 18:25 re-verification)

**Created:** 2026-12-14 18:47:47 CET (the clock at the skeleton commit, `420705c42`, amended into the commit that carries this text) · status reporter for the done prompt of task `000001a26af0da8c49793174f29400000000`, its twenty-first claim · the minute in the file name is thirteen seconds ahead of that clock and is kept, because a rename would make the pre-commit hook run the whole-flake walk for a documentation-only commit

**Scope.** A verification-only pass, as the dedup rule prescribes for a same-window dispatch. No commit lies between `6de56ea24` (18:32:48, the commit of the second report) and the skeleton of this one, so the tree the second pass read is the tree now; every landing was re-grepped at HEAD anyway. Live, read-only, 18:49 to 18:51 at generation 1053 (`/run/current-system` and the newest profile link both `5mx1d6d0…`): the node-exporter textfiles, the `llama-vlm-e4b` unit, the pool unit's cgroup files, and the journals of `tq-agent-pool` (18:30 on), `keepalived` and `gatus` (18:24 on) and `forgejo` (18:24 on). The queue journal was read fresh at 18:49:19. Not run, and why: no `nix flake check`, no check build, no VM test (the queue's own verify gate runs that walk when this session exits, inside the pool's cgroup); the Pi was not read (its probe state is the Pi session's reading of 17:29, cited); which process the OOM killer took at 18:39:35 was not read; who removed the second run's verdict file was not read.

**Dispatch-time dedup.** SAME-WINDOW, third time. `docs/status/2026-12-14_00-42_window-closeout-five-task-window-forgejo-lock-monitor365-dir-bytes-llama-flags-memcg-oom-kaby-address.md` (`f93cc0373`) is the full pass; `docs/status/2026-12-14_18-25_window-reverification-five-task-window-20261130-1212-report-of-00-42-requeued-by-slow-verify-gate-pi-dns-probe-deployed.md` (`6de56ea24`) is its re-verification. The payload is unchanged: the same five task ids, the same completion timestamps, the same `dedupKey`. Sections a) to c) are satisfied by citation to those two; each landing is marked at HEAD below; band drift (h) is read fresh.

| Landing                                                                                                         | At HEAD                                  | Live, 18:49 to 18:51                                                                                                                                               | Verdict   |
| --------------------------------------------------------------------------------------------------------------- | ---------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------- |
| Memcg storm-timeout replay (`system-health.nix` lines 463, 475, 1053; `selftests.nix:1826`; the fixture script) | unchanged                                | `system_memcg_oom_scrape_errors 0`; no gatus alert for the check since 18:24                                                                                       | GREEN     |
| `--no-mmap`/`--direct-io` row ticked (`TODO_LIST.md:477`); runbook bullet (`docs/services/llama-rag.md:33`)     | unchanged                                | not applicable                                                                                                                                                     | GREEN     |
| llama-vlm on the iGPU (`configuration.nix:1720`)                                                                | unchanged                                | the unit renders `--gpu-layers all --load-mode none`                                                                                                               | GREEN     |
| kaby static address (`platforms/nixos/kaby/default.nix:471`, `:491`; `TODO_LIST.md:491` `[x]`)                  | unchanged                                | not applicable                                                                                                                                                     | GREEN     |
| DNS probe fix (`dns-failover.nix:18`, `:26`; the Pi since `2a21f2baa`)                                          | unchanged                                | evo-x2: no FAULT or MASTER line and no probe overrun since 18:24                                                                                                   | GREEN     |
| Storage ledger's first reading (`TODO_LIST.md:166`, `:168` `[x]`)                                               | unchanged                                | the gauge reads 84925478815 (84,925,478,815 bytes, 1.8 MB more than at 18:24); `storage_collector_dir_size_last_success_unix_secs` = 18:32:02; `refresh_skipped 0` | GREEN     |
| Storage ledger gate still 1000 bp (`storage-collector.nix:188`; `TODO_LIST.md:178`, `:180` open)                | unchanged                                | io PSI `some avg10` 1.82 at 18:49; two scheduled walks passed the gate, at 18:12:02 and 18:32:02                                                                   | unchanged |
| Forgejo: lock row open (`TODO_LIST.md:600`); `lars/wise-go` failing                                             | unchanged                                | since 18:24: 551 journal lines, no prune line, no `Repository 182` line, no `lars/wise-go` line (its last failure is the 18:04:05 one of the second report)        | unchanged |
| Documentation (FEATURES row 66, README line 136, AGENTS.md llama-vlm sentence, the 00:42 appendix)              | all present as the second pass left them | not applicable                                                                                                                                                     | GREEN     |

## a) FULLY DONE

By citation: section a of the 00:42 report (items 1 to 6) and section a of the 18:25 report (the Pi half of the DNS probe fix; the ledger's first reading). Nothing new landed for this window since 18:32:48.

## b) PARTIALLY DONE

By citation: section b of the 18:25 report. One number moved: the ledger has a second point. The walks of 18:12:02 and 18:32:02 both passed the unchanged gate while the box was calm, and the gauge rose by 1,809,841 bytes between the two textfile reads; on a stormy day it still does not refresh (29 logged skips on 2026-12-14 alone, the 18:25 report). Open as before: the gate decision (`TODO_LIST.md:178`, `:180`), the 84.9 GB against the 145G of row 166's text, the `.53` drill (`:492`), the forgejo lock row (`:600`), the `storage-collector` runbook (`:179`).

## c) NOT STARTED

By citation: section c of the 18:25 report; every row it names is still open at HEAD (`TODO_LIST.md:178`, `:179`, `:180`, `:492`, `:496`, `:600`, `:807`, `:808`).

## d) TOTALLY FUCKED UP

By citation for the window (00:42, section d) and for the day (18:25, section d). New since 18:32:

1. **The second closeout was discarded as well, this time by the pool's own OOM kill.** `journalctl -u tq-agent-pool`: 18:39:35 and 18:42:21 `The kernel OOM killer killed some processes in this unit`, then `Main process exited, code=killed, status=9/KILL`, `Failed with result 'oom-kill'`, `Scheduled restart job, restart counter is at 2`, `Started` at 18:42:51. The worker that held this task (`worker-10710`) died with it: the journal shows `task.released … [effect=unknown]` at 18:47:06 and `task.claimed worker-71684` in the same second, and no `task.completed`. The second run had recorded its verdict at 18:36:30 (`/tmp/tq-verdict-531810561.json`, 182 bytes, read back); at 18:49 that file no longer exists and `/tmp` holds only the empty file of the present claim.
2. **The pool is still being killed with both limits live.** Its cgroup reads `memory.max` 8 GiB, `memory.swap.max` 4 GiB (the value set by hand on 2026-12-14) and `memory.peak` 8,590,151,680, the maximum; `system_memcg_oom_kills_total_24h` is 4 (2 at 18:24), all four in `system.slice/tq-agent-pool.service`.
3. **Three reporting runs for one window, none completed.** This status task's journal: 21 claims, 19 requeues, 1 release, 0 completions. The first run lost its verdict to the verify gate's deadline (18:25 report, d.1), the second to the kill above. What survives of all three is the commits: `f93cc0373`, `6de56ea24`, this one.
4. **Queue since the previous journal read** (18:19:37 to 18:49:19, all pool repos): 9 claims, 8 requeues (all `preflight: … /home/lars/projects/CV has uncommitted changes`), 1 release, 1 `error.observed`, no completion.

## e) WHAT WE SHOULD IMPROVE

1. **The double dispatch, third record.** Two different mechanisms have now discarded a written closeout of this task, and the agent-side rule is exhausted: the second run wrote its verdict one minute after its commit, as `TODO_LIST.md:1664` asks, and the file was gone eleven minutes later because the worker that would read it was killed. What remains is queue-side: read the verdict when the agent exits, before the verify gate, and keep it across a worker restart. That is a go-taskqueue change; no SystemNix row is minted for it, because `TODO_LIST.md:1664` owns the class and a second row would be a reworded duplicate.
2. **The pool's ceiling is the owner's decision, with new evidence.** `docs/todo/stability.md:410` (`tq-agent-pool memory/IO budget raise`, MemoryMax 8G, 16G or 32G) is still `[decision]`; four kills in 24 hours, two of them tonight with the swap limit live, and one of those costing a paid dispatch.
3. **The verify gate runs inside the pool's cgroup** (the pool starts it; the kill line names the unit, not a process). An OOM kill there takes the gate with the worker: an inference from the unit's journal, not read from a process table.
4. **The skeleton commit is what a killed closeout leaves behind**, and it worked three times: each run's first commit carried the a) to h) headers with the queue footer.
5. By citation, unchanged: sections e of the 00:42 and 18:25 reports.

## f) Up to 50 next things

**No new queue item and no tick.** Every candidate is an existing row; the tree has not changed since the second pass, so no row's evidence changed either. The next things, by the row that owns each:

1. Verdict durability across a worker restart and the gate's scope: `TODO_LIST.md:1664`, `:1661` (queue-side; the evidence is d.1).
2. The pool's memory ceiling: `docs/todo/stability.md:410` (owner's decision; the evidence is d.2).
3. Ledger gate and storm question: `TODO_LIST.md:178`, `:180`; runbook: `:179`.
4. Forgejo mirror health and the lock line: `TODO_LIST.md:807`, `:600`.
5. The `.53` drill and the restart question: `TODO_LIST.md:492`, `:808`.
6. By citation: items 8 to 28 of the 00:42 report.

## g) Questions only the owner can answer

No new question. The two BLOCKED rows of the first report stand unchanged (`TODO_LIST.md:180`, `:808`).

## h) Band drift

**None recorded** (fresh read, 18:49:19). The journal's 36,381 facts, from 2026-09-10T02:21:43 to 2026-12-14T18:49:19, hold no `task.reprioritized` fact. Since the previous read (18:19:37) the fact types are `task.claimed` 9, `task.requeued` 8, `task.released` 1, `error.observed` 1. So no priority moved by a recorded decision; what moved moved by requeue and by the release of d.1. The caveat of the two earlier reports stands: a section that can only say "none recorded" is blind, not clean.

## Verification table of this pass

| Check                                                    | Result                                                                                                                                   |
| -------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| Both earlier reports                                     | the 00:42 report read in full in the second pass (133 lines); the 18:25 report is this reporter's own text and was not re-read from disk |
| Tree identity                                            | `git log 6de56ea24..HEAD` before the skeleton: empty; landings re-grepped at HEAD: the table above                                       |
| Live reads 18:49 to 18:51, generation 1053               | textfiles, one unit file, the pool cgroup, four journals                                                                                 |
| Queue journal                                            | `tq facts` at 18:49:19: 36,381 facts; 0 `task.reprioritized`; this task: 21 claims, 19 requeues, 1 release, 0 completions                |
| Pool unit                                                | `journalctl -u tq-agent-pool --since 18:30`: two OOM lines, the main process killed 18:42:21, restarted 18:42:51                         |
| `nix flake check`, check builds, VM tests, memcg fixture | not run (scope line)                                                                                                                     |
| Queue writes                                             | none: no row appended, reworded or ticked                                                                                                |

## Re-verification appendix (2026-12-14 19:06, the queue's fourth reporting run of this window)

This report's run recorded its verdict at 18:54:49 and exited; the kernel OOM killer killed a `nix` process of about 8 GB inside `tq-agent-pool.service` at 18:57:49 and again at 19:01:02, the pool's main process ended with the second, and the task was released and re-claimed at 19:05:52 with no `task.completed` fact. The verdict file no longer exists. The text above is left as written; the fourth pass is `docs/status/2026-12-14_19-06_window-reverification-five-task-window-20261130-1212-fourth-reporting-run-after-reports-00-42-18-25-18-48.md`, and every landing of this report is green there at HEAD.

Task-Queue-ID: 000001a26af0da8c49793174f29400000000
