# Window re-verification: five tasks of 2026-11-30 to 2026-12-12, sixth reporting run (this one parks on the owner's question instead of exiting into the gate)

**Created:** 2026-12-14 20:04:09 CET (the clock at the skeleton commit, `9bbeea877`, amended into the commit that carries this text) · status reporter for the done prompt of task `000001a26af0da8c49793174f29400000000`, its twenty-fourth claim

**Next run of this task, read this first.** Nothing is left to verify: the tree has not moved since `7904ff9d0` and the five earlier reports of this window are complete (named below). Do four things and no more. (1) Write and commit a skeleton, as the prompt demands. (2) Read `.tq-verify` and `/sys/fs/cgroup/system.slice/tq-agent-pool.service/memory.max`. If the gate's command is no longer `nix flake check --no-build`, or the ceiling is above what that walk needs, record the verdict and exit: the gate will pass. (3) Otherwise do not exit into the gate at once. Every exit of this task since 18:33 has killed the pool (eight `nix` processes killed since 18:35, pool restart counters 2 to 5), and the owner's question `8ddea8bd79ca4e3f` is still open. Record the verdict, then hold this run's lease until the owner's answer arrives or the task timeout ends the run; poll once a minute in one long command (the script of this run is `~/.cache/window-reverify6/wait.sh`, a copy outside the repository). (4) Never answer the owner's question yourself and never edit `.tq-verify` or the pool's unit: both are outside a status task's scope.

**Scope.** A verification-only pass, as the dedup rule prescribes for a same-window dispatch. No commit lies between `7904ff9d0` (19:48:32, the commit of the fifth report) and the skeleton of this one; every landing was re-grepped at HEAD anyway. Read, 20:01 to 20:06, at generation 1053: the node-exporter textfiles, the `llama-vlm-e4b` unit, the pool unit's cgroup files, the kernel log of the current boot since 18:35, the journals of `tq-agent-pool` (since 19:50), `keepalived` and `gatus` (since 19:10), this task's facts and the whole queue journal (fresh at 20:05). Not read, and why: the command line of each killed `nix` (the kernel log does not keep it); why the pool's main process ends with SIGKILL (no killed `tq` process is logged); whether an open question stops a re-dispatch (the queue re-claimed this task nine minutes after the question was recorded, so a recorded question alone does not); the Pi (cited).

**Dispatch-time dedup.** SAME-WINDOW, sixth time. `docs/status/2026-12-14_00-42_window-closeout-five-task-window-forgejo-lock-monitor365-dir-bytes-llama-flags-memcg-oom-kaby-address.md` (`f93cc0373`) is the full pass; its re-verifications are the reports of 18:25 (`6de56ea24`), 18:48 (`ae7b8a600`), 19:06 (`a2812354d`) and 19:46 (`7904ff9d0`), all under `docs/status/` with the prefix `2026-12-14_`. The payload is unchanged: the same five task ids, completion timestamps and `dedupKey`. Sections a) to c) are satisfied by citation to those five; each landing is marked at HEAD below; band drift (h) is read fresh.

| Landing                                                                                                                                                     | At HEAD                 | Live, 20:05                                                                  | Verdict   |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------- | ---------------------------------------------------------------------------- | --------- |
| Memcg storm-timeout replay (`system-health.nix` lines 463, 475, 1053; `selftests.nix:1826`)                                                                 | unchanged               | `system_memcg_oom_scrape_errors 0`; no gatus alert for the check since 19:10 | GREEN     |
| `--no-mmap`/`--direct-io` row (`TODO_LIST.md:477` `[x]`) and kaby static address (`platforms/nixos/kaby/default.nix:471`, `:491`; `TODO_LIST.md:491` `[x]`) | unchanged               | not applicable                                                               | GREEN     |
| llama-vlm on the iGPU (`configuration.nix:1720`)                                                                                                            | unchanged               | the unit renders `--gpu-layers all --load-mode none`                         | GREEN     |
| DNS probe fix (`dns-failover.nix:18`, `:26`; the Pi since `2a21f2baa`)                                                                                      | unchanged               | evo-x2: no FAULT or MASTER line since 19:10                                  | GREEN     |
| Storage ledger's readings (`TODO_LIST.md:166`, `:168` `[x]`)                                                                                                | unchanged               | the gauge reads 84921686553; last successful walk 19:52:02                   | GREEN     |
| Storage ledger gate still 1000 bp (`storage-collector.nix:188`; `TODO_LIST.md:178`, `:180` open)                                                            | unchanged               | not re-read beyond the stamps                                                | unchanged |
| Forgejo: lock row open (`TODO_LIST.md:600`); `lars/wise-go` failing                                                                                         | unchanged               | not re-read since 19:47 (nothing then)                                       | unchanged |
| Documentation of the five earlier passes                                                                                                                    | present as they left it | not applicable                                                               | GREEN     |

## a) FULLY DONE

By citation: section a of the 00:42 report (items 1 to 6) and section a of the 18:25 report (the Pi half of the DNS probe fix; the ledger's first reading). Nothing new landed for this window since 18:32:48.

## b) PARTIALLY DONE

By citation: section b of the 18:25 report; every row it names is still open. The ledger's last successful walk read 19:52:02 at 20:05.

## c) NOT STARTED

By citation: section c of the 18:25 report; `TODO_LIST.md:178`, `:179`, `:180`, `:492`, `:496`, `:600`, `:807`, `:808`, `:1661`, `:1664` are all still `[ ]` at HEAD.

## d) TOTALLY FUCKED UP

By citation for the window (00:42, section d) and for the day (18:25, 18:48, 19:06 and 19:46, section d). New since 19:49:

1. **The fifth closeout was discarded like the second, third and fourth.** Kernel log: 19:53:28 `Killed process 2111348 (nix) … anon-rss:7891856kB`, 19:56:31 `Killed process 2174428 (nix) … anon-rss:7922616kB`, both `oom_memcg=/system.slice/tq-agent-pool.service`; the unit's main process ended with the second (`Failed with result 'oom-kill'`, restart counter 5 at 19:57:01); `task.released` and `task.claimed` at 20:00:53, no `task.completed`. The task counts 24 claims, 19 requeues, 4 releases, 0 completions.
2. **Eight `nix` processes killed in the pool since 18:35, and nothing else killed there** (the kernel log's `Killed process` lines since 18:35 are eight and all `(nix)`): four pairs, one per exit of this task. `system_memcg_oom_kills_total_24h` is 10 (6 at 19:09, 8 at 19:47).
3. **A recorded question did not stop the re-dispatch.** The fifth run recorded its question at 19:50:12; the queue re-claimed the task at 20:00:53. `tq ask` had said so ("the question was recorded, but this run cannot park on it": a status task's shell gets a verdict channel, `$TQ_RESULT_FILE`, and no question channel, `$TQ_QUESTION_FILE`).
4. **Queue since the previous journal read** (19:47 to 20:05, all pool repos): 6 claims, 5 requeues, 1 release, 1 `task.question-asked`, 1 `error.observed`, no completion.

## e) WHAT WE SHOULD IMPROVE

1. **The gate, unchanged and now measured four times** (the 19:46 report, section d): `nix flake check --no-build` needs more memory than the pool's 8 GiB cgroup holds, and the walk that passes in 7 minutes outside the pool kills the pool inside it. The rows that own it are `TODO_LIST.md:1661` (`[ready]`) and `docs/todo/stability.md:410`.
2. **What this run does about its own exit.** The owner's question is open and unanswered. After its commit and its verdict this run does not exit into the gate: it holds its lease, polling once a minute for the answer, for a change of `.tq-verify` or of the pool's ceiling, or for the task timeout (three hours from the 20:00:53 claim). One pool restart per three hours instead of one per ten minutes, and no paid re-dispatch while the question waits. The next run of this task is told the same at the top of this report.
3. **For the queue (go-taskqueue), noticed in passing:** a status task's `tq ask` records the question and returns an error; only a task whose prompt names a question file can park. And a status task whose verify gate cannot pass is re-claimed without count: `attempts` stayed 0 through 19 requeues and 4 releases, so no dead-letter path will ever end this loop. The existing rows (`TODO_LIST.md:1661`, `:1664`) cover the first; the second is the same defect seen from the queue's side.

## f) Up to 50 next things

**No new queue item and no tick.** The tree has not changed since the second pass and no row's evidence changed. The next things, by the row that owns each:

1. `TODO_LIST.md:1661` (the gate's command for documentation-only diffs), then `:1664` (verdict durability); today's evidence is section d.
2. `docs/todo/stability.md:410` (the pool's ceiling, the owner's decision) and `docs/todo/services.md:200` (the pool's left-over processes).
3. Ledger gate and storm question: `TODO_LIST.md:178`, `:180`; runbook: `:179`.
4. Forgejo mirror health and the lock line: `TODO_LIST.md:807`, `:600`.
5. The `.53` drill and the restart question: `TODO_LIST.md:492`, `:808`.
6. By citation: items 8 to 28 of the 00:42 report.

## g) Questions only the owner can answer

One, unchanged, recorded in the queue journal at 19:50:12 as ref `8ddea8bd79ca4e3f` (type `input`, options `scope-gate`, `raise-ceiling`, `cancel`, expires 72 hours after it was asked): **this task has closed five times and the verify gate has killed the pool each time; which way out do you want: scope `.tq-verify` for documentation-only diffs, raise the pool's memory ceiling, or cancel this status task and let its reports stand?** It is not minted as a row: `TODO_LIST.md:1661` is the same ask, already `[ready]`. The two BLOCKED rows of the first report stand (`TODO_LIST.md:180`, `:808`).

## h) Band drift

**None recorded** (fresh read, 20:05). The journal's 36,430 facts hold no `task.reprioritized` fact. Since the previous read (19:47) the fact types are `task.claimed` 6, `task.requeued` 5, `task.released` 1, `task.question-asked` 1, `error.observed` 1. No priority moved by a recorded decision; what moved moved by requeue and by the releases of section d.

## Verification table of this pass

| Check                                      | Result                                                                                                                               |
| ------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------ |
| Earlier reports                            | the 00:42 report read in full in the second pass; the four later reports are this reporter's own text and were not re-read from disk |
| Tree identity                              | `git log 7904ff9d0..HEAD` before the skeleton: empty; landings re-grepped at HEAD: the table above                                   |
| Live reads 20:01 to 20:06, generation 1053 | textfiles, one unit file, the pool cgroup, the kernel log since 18:35, three journals                                                |
| Queue journal                              | `tq facts` at 20:05: 36,430 facts; 0 `task.reprioritized`; this task: 24 claims, 19 requeues, 4 releases, 1 question, 0 completions  |
| `nix flake check`                          | not run by this pass (the fourth pass ran it: all checks passed in 7 minutes outside the pool)                                       |
| Queue writes                               | none: no row appended, reworded or ticked                                                                                            |

## Holding outcome (2026-12-14 22:46, written during the same run)

This run has held its lease since 20:08:33, with one command that polls once a minute (cut by its own limit of 2 h 35 min at 22:43:33 and resumed). In that time no process was killed in the pool: the kernel log's last `Killed process` line is still 19:56:31, the pool unit's `oom_kill` counter is 10, and the unit was not restarted after 19:57:01. The owner's question is unanswered, `.tq-verify` and the pool's `memory.max` are unchanged, and the task is still `running` under `worker-22160` with its lease renewing (22:50:53 at 22:45). The queue journaled 25 claims and 25 requeues since 20:05 and 8 `error.observed` facts, no completion. The tree received nine daemon auto-commits of other sessions' work since 21:57 and carried sixteen files of theirs in flight at 22:45; none of that is this task's. The run keeps holding; if the pool's three-hour task timeout ends it at about 23:00:53, the gate runs as after every exit, and the note at the top of this report stands.

## Re-verification appendix (2026-12-16 14:07, the queue's seventh reporting run of this window)

The holding this report describes ended as it expected: the pool's three-hour task timeout ended the run at 23:00:54 on 2026-12-14 and journaled `task.failed` (`class: transient`), the task's first counted attempt. No verify gate ran and no process was killed; the pool unit has run since 19:57:01 that day. The text above is left as written; the seventh pass is `docs/status/2026-12-16_14-07_window-reverification-five-task-window-20261130-1212-seventh-reporting-run-day-and-a-half-later-gate-and-ceiling-unchanged.md`, and every landing of this report is green there at HEAD. Its citations of `TODO_LIST.md` line numbers aged with the queue file: the gate row is 1664 on 2026-12-16.

Task-Queue-ID: 000001a26af0da8c49793174f29400000000
