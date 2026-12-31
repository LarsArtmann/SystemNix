# Window re-verification: five tasks of 2026-11-30 to 2026-12-12, fifth reporting run (four closeouts of this task lost to the verify gate)

**Created:** 2026-12-14 19:45:52 CET (the clock at the skeleton commit, `02fcb7b38`, amended into the commit that carries this text; the file name's minute is eight seconds ahead of it) · status reporter for the done prompt of task `000001a26af0da8c49793174f29400000000`, its twenty-third claim

**Scope.** A verification-only pass, as the dedup rule prescribes for a same-window dispatch. No commit lies between `a2812354d` (19:07:36, the commit of the fourth report) and the skeleton of this one, so the tree the fourth pass read is the tree now; every landing was re-grepped at HEAD anyway. Read, 19:43 to 19:47: the node-exporter textfiles, the `llama-vlm-e4b` unit, the pool unit's cgroup files, the kernel log of the current boot since 18:35, the journals of `tq-agent-pool` (since 19:30), `keepalived` and `gatus` (since 19:10) and `forgejo` (since 19:10), all at generation 1053. The queue journal was read fresh at 19:47. Not read, and why: the command line of each killed `nix` process (the kernel log does not keep it); why the pool's main process ends with SIGKILL (the kernel log lists no killed `tq` process); whether the gate's `nix` and the runs of e.2 share one evaluation cache; the Pi (its probe state is the Pi session's reading of 17:29, cited).

**Dispatch-time dedup.** SAME-WINDOW, fifth time. `docs/status/2026-12-14_00-42_window-closeout-five-task-window-forgejo-lock-monitor365-dir-bytes-llama-flags-memcg-oom-kaby-address.md` (`f93cc0373`) is the full pass; its re-verifications are `docs/status/2026-12-14_18-25_window-reverification-five-task-window-20261130-1212-report-of-00-42-requeued-by-slow-verify-gate-pi-dns-probe-deployed.md` (`6de56ea24`), `docs/status/2026-12-14_18-48_window-reverification-five-task-window-20261130-1212-third-reporting-run-after-reports-00-42-and-18-25.md` (`ae7b8a600`) and `docs/status/2026-12-14_19-06_window-reverification-five-task-window-20261130-1212-fourth-reporting-run-after-reports-00-42-18-25-18-48.md` (`a2812354d`). The payload is unchanged: the same five task ids, completion timestamps and `dedupKey`. Sections a) to c) are satisfied by citation to those four; each landing is marked at HEAD below; band drift (h) is read fresh.

| Landing                                                                                                                                                                                      | At HEAD                 | Live, 19:47                                                                                                      | Verdict   |
| -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------- | ---------------------------------------------------------------------------------------------------------------- | --------- |
| Memcg storm-timeout replay (`system-health.nix` lines 463, 475, 1053; `selftests.nix:1826`; the fixture script)                                                                              | unchanged               | `system_memcg_oom_scrape_errors 0`; no gatus alert for the check since 19:10                                     | GREEN     |
| `--no-mmap`/`--direct-io` row (`TODO_LIST.md:477` `[x]`; `docs/services/llama-rag.md:33`) and kaby static address (`platforms/nixos/kaby/default.nix:471`, `:491`; `TODO_LIST.md:491` `[x]`) | unchanged               | not applicable                                                                                                   | GREEN     |
| llama-vlm on the iGPU (`configuration.nix:1720`)                                                                                                                                             | unchanged               | the unit renders `--gpu-layers all --load-mode none`                                                             | GREEN     |
| DNS probe fix (`dns-failover.nix:18`, `:26`; the Pi since `2a21f2baa`)                                                                                                                       | unchanged               | evo-x2: no FAULT or MASTER line and no probe overrun since 19:10                                                 | GREEN     |
| Storage ledger's readings (`TODO_LIST.md:166`, `:168` `[x]`)                                                                                                                                 | unchanged               | the gauge reads 84925503913; `storage_collector_dir_size_last_success_unix_secs` = 19:32:02; `refresh_skipped 0` | GREEN     |
| Storage ledger gate still 1000 bp (`storage-collector.nix:188`; `TODO_LIST.md:178`, `:180` open)                                                                                             | unchanged               | not re-read beyond the stamps                                                                                    | unchanged |
| Forgejo: lock row open (`TODO_LIST.md:600`); `lars/wise-go` failing                                                                                                                          | unchanged               | since 19:10: 1,097 journal lines, no prune line, no `Repository 182` line, no `lars/wise-go` line                | unchanged |
| Documentation of the four earlier passes                                                                                                                                                     | present as they left it | not applicable                                                                                                   | GREEN     |

## a) FULLY DONE

By citation: section a of the 00:42 report (items 1 to 6) and section a of the 18:25 report (the Pi half of the DNS probe fix; the ledger's first reading). Nothing new landed for this window since 18:32:48.

## b) PARTIALLY DONE

By citation: section b of the 18:25 report; every row it names is still open. The ledger's last successful walk read 19:32:02 at 19:47.

## c) NOT STARTED

By citation: section c of the 18:25 report; `TODO_LIST.md:178`, `:179`, `:180`, `:492`, `:496`, `:600`, `:807`, `:808` are all still `[ ]` at HEAD. So are the two rows this day made urgent, `TODO_LIST.md:1661` and `:1664`.

## d) TOTALLY FUCKED UP

By citation for the window (00:42, section d) and for the day (18:25, 18:48 and 19:06, section d). New since 19:07:

1. **The fourth closeout was discarded like the second and the third.** Kernel log: 19:35:50 `nix invoked oom-killer`, `Memory cgroup out of memory: Killed process 1552310 (nix) … anon-rss:7887264kB`; 19:38:31 the same for pid 1626517 (`anon-rss:8021880kB`), both with `oom_memcg=/system.slice/tq-agent-pool.service`. The unit: `Main process exited, code=killed, status=9/KILL`, `Failed with result 'oom-kill'`, `Scheduled restart job, restart counter is at 4`, `Started` at 19:39:02. The task: `task.released` and `task.claimed` (`worker-42400`) at 19:43:23, no `task.completed`; its verdict of 19:15 is gone with its file. This task now counts 23 claims, 19 requeues, 3 releases, 0 completions.
2. **A warm evaluation cache is no way out; measured.** Before the fourth exit the gate's own command had run on the same commit, outside the pool: one complete pass (7 minutes, all checks passed) and a second run under a 3 GB cap that had not finished at 10 minutes. The gate's `nix` still grew to 7.9 GB inside the pool. So either that cache does not shorten this walk, or the gate's process does not use it; which of the two was not read.
3. **Six `nix` processes killed in the pool since 18:35, one pair per exit of this task** (18:39:35 and 18:42:21, 18:57:49 and 19:01:02, 19:35:50 and 19:38:31), each pair a pool restart (restart counter 2, 3, 4) and with it the end of whatever the pool's two other agents were running. `system_memcg_oom_kills_total_24h` is 8 (2 at 18:24, 4 at 18:49, 6 at 19:09), all in `system.slice/tq-agent-pool.service`.
4. **Queue since the previous journal read** (19:09:28 to 19:47, all pool repos): 13 claims, 13 requeues (all the dirty-tree preflight of `/home/lars/projects/CV`), 1 release, 1 `error.observed`, no completion.

## e) WHAT WE SHOULD IMPROVE

1. **The gate, unchanged from the 19:06 report and now measured three times:** `nix flake check --no-build` needs about 8 GB of anonymous memory before it ends, the pool's cgroup stops at 8 GiB, and the walk that passes in 7 minutes outside the pool kills the pool inside it. `TODO_LIST.md:1661` (scope `.tq-verify` for a documentation-only diff to a docs-safe command) has been `[ready]` since before today and describes the gate as failing every SystemNix dispatch's end-of-session verification; `docs/todo/stability.md:410` holds the ceiling decision (16G or 32G; the complete walk outside the pool peaked around 27 GB with file cache).
2. **What this run does about its own exit.** Four exits have each cost a dispatch and a pool restart. This run records its verdict as the others did and then raises one question to the owner through the queue's own channel (`tq ask`), so that the task waits for an answer instead of being re-claimed into the same gate. If the channel is refused from this shell, this exit is the fifth like the others.
3. **A status reporter cannot shorten the gate; only the two rows can.** By citation: section e of the four earlier reports.

## f) Up to 50 next things

**No new queue item and no tick.** The tree has not changed since the second pass and no row's evidence changed. The next things, by the row that owns each:

1. `TODO_LIST.md:1661` (the gate's command for documentation-only diffs), then `:1664` (verdict durability); today's evidence is section d.
2. `docs/todo/stability.md:410` (the pool's ceiling, the owner's decision) and `docs/todo/services.md:200` (the pool's left-over processes).
3. Ledger gate and storm question: `TODO_LIST.md:178`, `:180`; runbook: `:179`.
4. Forgejo mirror health and the lock line: `TODO_LIST.md:807`, `:600`.
5. The `.53` drill and the restart question: `TODO_LIST.md:492`, `:808`.
6. By citation: items 8 to 28 of the 00:42 report.

## g) Questions only the owner can answer

One, and it is asked through `tq ask` rather than minted as a row (`TODO_LIST.md:1661` is the same ask, already `[ready]`): **this task has closed four times and the verify gate has killed the pool each time; which way out do you want: scope `.tq-verify` for documentation-only diffs, raise the pool's memory ceiling, or cancel this status task and let its four reports stand?** The two BLOCKED rows of the first report stand unchanged (`TODO_LIST.md:180`, `:808`).

## h) Band drift

**None recorded** (fresh read, 19:47). The journal's 36,416 facts, from 2026-09-10T02:21:43 to 2026-12-14T19:47, hold no `task.reprioritized` fact. Since the previous read (19:09:28) the fact types are `task.claimed` 13, `task.requeued` 13, `task.released` 1, `error.observed` 1. No priority moved by a recorded decision; what moved moved by requeue and by the releases of section d.

## Verification table of this pass

| Check                                      | Result                                                                                                                                           |
| ------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| Earlier reports                            | the 00:42 report read in full in the second pass; the 18:25, 18:48 and 19:06 reports are this reporter's own text and were not re-read from disk |
| Tree identity                              | `git log a2812354d..HEAD` before the skeleton: empty; landings re-grepped at HEAD: the table above                                               |
| Live reads 19:43 to 19:47, generation 1053 | textfiles, one unit file, the pool cgroup, the kernel log since 18:35, four journals                                                             |
| Queue journal                              | `tq facts` at 19:47: 36,416 facts; 0 `task.reprioritized`; this task: 23 claims, 19 requeues, 3 releases, 0 completions                          |
| `nix flake check`                          | not run by this pass (the fourth pass ran it: all checks passed in 7 minutes outside the pool)                                                   |
| Queue writes                               | none: no row appended, reworded or ticked                                                                                                        |

## Re-verification appendix (2026-12-14 20:04, the queue's sixth reporting run of this window)

This report's run raised its question at 19:50:12 (`tq ask` recorded it and said the run could not park on it) and exited at about 19:50. The kernel OOM killer killed a `nix` process of about 8 GB inside `tq-agent-pool.service` at 19:53:28 and again at 19:56:31, the pool's main process ended with the second (restart counter 5), and the task was released and re-claimed at 20:00:53 with no `task.completed` fact: a recorded question does not stop the re-claim. The text above is left as written; the sixth pass is `docs/status/2026-12-14_20-04_window-reverification-five-task-window-20261130-1212-sixth-reporting-run-parks-on-the-owners-question.md`, and every landing of this report is green there at HEAD.

Task-Queue-ID: 000001a26af0da8c49793174f29400000000
