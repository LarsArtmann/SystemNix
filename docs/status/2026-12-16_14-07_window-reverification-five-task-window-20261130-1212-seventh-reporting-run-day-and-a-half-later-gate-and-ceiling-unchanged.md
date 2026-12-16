# Window re-verification: five tasks of 2026-11-30 to 2026-12-12, seventh reporting run (a day and a half later; gate and pool ceiling unchanged)

**Created:** 2026-12-16 14:07:22 CET (the clock at the skeleton commit, `8436c4ed1`, amended into the commit that carries this text) · status reporter for the done prompt of task `000001a26af0da8c49793174f29400000000`, its fifty-eighth claim

**Next run of this task, read this first.** Nothing is left to verify for this window: the six earlier reports are complete and this one re-checked them at the tree of 2026-12-16. Do four things and no more. (1) Write and commit a skeleton, as the prompt demands. (2) Read `.tq-verify` and `/sys/fs/cgroup/system.slice/tq-agent-pool.service/memory.max`. If the gate's command is no longer `nix flake check --no-build`, or the ceiling is above what that walk needs, record the verdict and exit: the gate will pass. (3) Otherwise do not exit into the gate. An exit runs the gate inside the pool's 8 GiB cgroup and the kernel OOM killer ends it together with the pool (eight `nix` processes killed on 2026-12-14, one pair per exit). Record the verdict, then hold this run's lease until the owner's answer arrives or the pool's three-hour task timeout ends the run: that ending is journaled as `task.failed` (`class: transient`), runs no gate and kills nothing (the sixth run, 20:08 to 23:00:54 on 2026-12-14). Poll once a minute in one long command (the script of the sixth run is `~/.cache/window-reverify6/wait.sh`, a copy outside the repository; pass the deadline as epoch seconds). (4) Never answer the owner's question yourself and never edit `.tq-verify` or the pool's unit: both are outside a status task's scope.

**Scope.** A verification-only pass, as the dedup rule prescribes for a same-window dispatch. The tree moved since the sixth report: 195 commits of other sessions' work lie between `62b27378b` (2026-12-14 22:51) and the skeleton of this one, so the landings were re-grepped at HEAD with their current line numbers and read live again. Read, 14:05 to 14:12: the node-exporter textfiles, the `llama-vlm-e4b` unit, the pool unit's cgroup files, the kernel log of the current boot since 2026-12-14 22:50, the journals of `tq-agent-pool`, `keepalived` and `gatus` (since 2026-12-15 00:00), `forgejo` (since 2026-12-16 00:00) and `storage-collector` (counted, not classified), this task's facts and the whole queue journal (fresh at 14:10). Not read, and why: the command line of each killed `nix` process; why the pool's main process ended with SIGKILL on 2026-12-14; the Pi (cited); the cause of each `.53` move (row open); the maximum number of attempts after which this task dead-letters (not printed by `tq show`).

**Dispatch-time dedup.** SAME-WINDOW, seventh time. `docs/status/2026-12-14_00-42_window-closeout-five-task-window-forgejo-lock-monitor365-dir-bytes-llama-flags-memcg-oom-kaby-address.md` (`f93cc0373`) is the full pass; its re-verifications are the reports of 2026-12-14 18:25 (`6de56ea24`), 18:48 (`ae7b8a600`), 19:06 (`a2812354d`), 19:46 (`7904ff9d0`) and 20:04 (`d7ca80f2b`, with its holding appendix `62b27378b`), all under `docs/status/` with the prefix `2026-12-14_`. The payload is unchanged: the same five task ids, completion timestamps and `dedupKey`. Sections a) to c) are satisfied by citation to those six; each landing is marked at HEAD below; band drift (h) is read fresh.

| Landing | At HEAD, 2026-12-16 | Live, 14:10 | Verdict |
| ------- | ------- | ----------- | ------- |
| Memcg storm-timeout replay (`system-health.nix` lines 463, 475, 1053; `selftests.nix:1908`, was 1826) | unchanged in substance | `system_memcg_oom_scrape_errors 0`, `system_memcg_oom_kills_total_24h 0`; no gatus alert for the check since 2026-12-15 00:00 | GREEN |
| `--no-mmap`/`--direct-io` row (`TODO_LIST.md:477` `[x]`) and kaby static address (`TODO_LIST.md:492` `[x]`, was 491; `platforms/nixos/kaby/default.nix`, two anchors) | rows still ticked | not applicable | GREEN |
| llama-vlm on the iGPU (`platforms/nixos/system/configuration.nix:1770` and `:1910`) | two `accelerator = "igpu";` lines now (was one at 1720); the second was not read | the `llama-vlm-e4b` unit renders `--gpu-layers all --load-mode none` | GREEN |
| DNS probe fix (`modules/nixos/services/dns-failover.nix`, two anchors; the Pi since `2a21f2baa`) | anchors present | evo-x2: 12 FAULT or MASTER transitions of keepalived since 2026-12-15 00:00 (the `.53` question, row open) | GREEN for the probe; the moves continue |
| Storage ledger's readings (`TODO_LIST.md:166`, `:168` `[x]`) | rows still ticked | the gauge reads 86317907592; last successful walk 2026-12-16 14:02:31 | GREEN |
| Storage ledger gate still 1000 bp (`storage-collector.nix:188`; `TODO_LIST.md:178` `[ready]`, `:180` question) | unchanged | `refresh_skipped 0` at the read; 16,632 lines of the collector's journal since 2026-12-15 00:00 contain the word `skipp` (WARN lines of the gate, counted, not classified) | unchanged |
| Forgejo: lock row open (`TODO_LIST.md:602`); `lars/wise-go` failing | row open | since 2026-12-16 00:00: 64,859 journal lines, 22 of them `lars/wise-go`, no prune line | unchanged |
| Verify gate and pool ceiling (the day's finding) | `.tq-verify` last changed 2026-09-09; `TODO_LIST.md:1664` `[ready]` | `memory.max` 8589934592; the pool unit runs since 2026-12-14 19:57:01 with `oom_kill 10`; no process killed in the kernel log since 2026-12-14 22:50 | unchanged |
| Documentation of the six earlier passes | present as they left it | not applicable | GREEN |

**One contradiction, in this reporter's own citations.** The reports of 2026-12-14 cite `TODO_LIST.md:1661` for the gate row and `:1664` for a verdict-durability row. At HEAD the gate row is `TODO_LIST.md:1664` ("Unblock the dispatch verify gate: … scope `.tq-verify` for docs-only diffs …") and line 1661 is another row (`inboxclean-paperless` as a flake app). The queue file moved under the citations; the titles were right and the line numbers aged. Cite the title.

## a) FULLY DONE

By citation: section a of the 00:42 report (items 1 to 6) and section a of the 18:25 report (the Pi half of the DNS probe fix; the ledger's first reading). Nothing new landed for this window since 2026-12-14 18:32:48.

## b) PARTIALLY DONE

By citation: section b of the 18:25 report. The ledger publishes: its last successful walk read 2026-12-16 14:02:31, and the gauge moved from 84925503913 (2026-12-14 19:47) to 86317907592. The walk still skips under pressure (the table), so `TODO_LIST.md:178` stays open.

## c) NOT STARTED

By citation: section c of the 18:25 report. `TODO_LIST.md:178`, `:179`, `:180`, `:602`, `:809`, `:1664` are still `[ ]` at HEAD (line numbers of 2026-12-16); the `.53` drill row and the CI deploy-key row are open by the reads of the sixth pass and were not looked up again.

## d) TOTALLY FUCKED UP

By citation for the window (00:42, section d) and for 2026-12-14 (18:25 to 20:04, section d). New since 2026-12-14 22:46:

1. **The sixth run ended without a kill.** It held its lease from 20:08:33; the pool's three-hour task timeout ended it at 23:00:54 and journaled `task.failed` (`class: transient`), the task's first counted attempt (`attempts` 0 to 1). No verify gate ran and no process was killed: the kernel log's last `Killed process` line is still 2026-12-14 19:56:31 and the pool unit has run since 19:57:01.
2. **The gate and the ceiling are unchanged 42 hours after the question was recorded.** `.tq-verify` still names `nix flake check --no-build`, the pool's `memory.max` is still 8 GiB, `TODO_LIST.md:1664` is still `[ready]`, and the question `8ddea8bd79ca4e3f` is unanswered (it expires 2026-12-17 19:50:12). Between the sixth run and this one the queue claimed this task 34 more times (58 now, 24 at the sixth run): dirty-tree refusals and agent runs that failed at start-up, none an exit into the gate (no process has been killed in the pool since).
3. **The pool has completed no task since 2026-12-14 18:17:05.** The whole journal holds 1,295 `task.completed` facts and its last one is that one. Since 2026-12-14 20:05: 469 claims, 457 requeues, 12 `task.failed`, 3 `task.dead-lettered`, 163 `error.observed`. Why, per repo, was not read: it is outside this window.
4. **Ticked rows persist in the queue file** (`TODO_LIST.md:166`, `:167`, `:168`, `:169`, `:170`, `:174`, `:175` are `[x]` at HEAD although the queue's header says a ticked row must never persist there): the prune pass to `CHANGELOG.md` is owed. Not this task's write.

## e) WHAT WE SHOULD IMPROVE

1. **The gate, unchanged** (the 19:46 report, section d): the row is `TODO_LIST.md:1664` by title, and `docs/todo/stability.md` holds the ceiling decision.
2. **The only exit that harms nothing is the timeout.** A normal exit runs the gate and kills the pool; a run that holds its lease is ended by the pool after three hours as a failed attempt with no gate. This run does that again. The price is one of the pool's three agent slots for three hours per attempt; the gain is no OOM kill and no paid re-dispatch into the same gate. When the attempt limit is reached the task dead-letters, a state the owner can see in `tq dlq` and rescue after the gate is fixed.
3. **For the queue (go-taskqueue), noticed in passing:** a status task has no way to close when its verify gate cannot pass: the verdict channel exists, the question channel does not (`TODO_LIST.md:165` rows the refusal for another task), and the gate runs in the pool's own cgroup. `TODO_LIST.md:1659` (a done-prompt re-fire guard) is the third row on this one defect.

## f) Up to 50 next things

**No new queue item and no tick.** The next things, by the row that owns each:

1. `TODO_LIST.md:1664` (the gate's command for documentation-only diffs); `docs/todo/stability.md` row on the pool's ceiling.
2. `TODO_LIST.md:1659` (done-prompt re-fire guard) and `:165` (the ask-channel refusal).
3. Ledger gate and storm question: `TODO_LIST.md:178`, `:180`; runbook: `:179`.
4. Forgejo mirror health and the lock line: `TODO_LIST.md:809`, `:602`.
5. The `.53` drill and the `.53` restart question (the moves continue: 12 since 2026-12-15 00:00; the drill row was `TODO_LIST.md:492` on 2026-12-14, not looked up again).
6. By citation: items 8 to 28 of the 00:42 report.

## g) Questions only the owner can answer

One, unchanged, recorded 2026-12-14 19:50:12 as ref `8ddea8bd79ca4e3f` (type `input`, options `scope-gate`, `raise-ceiling`, `cancel`; expires 2026-12-17 19:50:12): **this task's verify gate has killed the pool on every normal exit; which way out do you want: scope `.tq-verify` for documentation-only diffs, raise the pool's memory ceiling, or cancel this status task and let its reports stand?** Not minted as a row: `TODO_LIST.md:1664` is the same ask, already `[ready]`. The two BLOCKED rows of the first report stand (`TODO_LIST.md:180`, and the `.53` question row, `:808` on 2026-12-14, not looked up again).

## h) Band drift

**None recorded** (fresh read, 14:10). The journal's 37,551 facts hold no `task.reprioritized` fact. Since the previous read (2026-12-14 20:05) the fact types are `task.claimed` 469, `task.requeued` 457, `error.observed` 163, `task.failed` 12, `incident.task-minted` 8, `task.enqueued` 9, `task.dead-lettered` 3, `task.completed` 0. No priority moved by a recorded decision.

## Verification table of this pass

| Check | Result |
| ----- | ------ |
| Earlier reports | the 00:42 report read in full in the second pass; the five later reports are this reporter's own text and were not re-read from disk |
| Tree | 195 commits of other sessions since the sixth report; landings re-grepped at HEAD with their current lines: the table above |
| Live reads 14:05 to 14:12, generation 1062 current (`w3vkj10x`), booted 1044 (`brsqjbad`) | textfiles, one unit file, the pool cgroup, the kernel log, five journals |
| Queue journal | `tq facts` at 14:10: 37,551 facts; 0 `task.reprioritized`; this task: 58 claims, 52 requeues, 4 releases, 1 failed, 1 question, 0 completions, `attempts` 1 |
| `nix flake check` | not run by this pass |
| Queue writes | none: no row appended, reworded or ticked |

Task-Queue-ID: 000001a26af0da8c49793174f29400000000
