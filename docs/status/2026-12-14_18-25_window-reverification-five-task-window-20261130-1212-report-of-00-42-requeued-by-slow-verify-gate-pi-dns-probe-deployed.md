# Window re-verification: five tasks of 2026-11-30 to 2026-12-12, second reporting run (the queue requeued the first)

**Created:** 2026-12-14 18:21 CET (the clock at the skeleton commit; that commit, the daemon's copy `f7e90c74a` of the filled report and the six documentation edits are folded into the one commit that carries this text) · status reporter for the done prompt of task `000001a26af0da8c49793174f29400000000`, its twentieth claim · the minute in the file name was typed four minutes ahead of the clock and is kept, because a rename would make the pre-commit hook run the whole-flake walk for a documentation-only commit

**Scope.** A verification-only pass, as the dedup rule prescribes for a same-window dispatch: no re-derivation. Read at `88fae1c3c` (the last commit before this report): every tree landing the first report names, re-grepped; the queue rows it ticked or minted; the two commits that moved its landings since (`2a21f2baa`, `55f307be3`). Live, read-only, 18:12 to 18:24 at generation 1053 (`/run/current-system` and the newest profile link both `5mx1d6d0…`; the booted system is still generation 1044, `brsqjbad…`): the node-exporter textfiles, the `llama-vlm-e4b` unit, and the journals of `keepalived`, `system-health-metrics`, `storage-collector`, `gatus` and `forgejo` from 2026-12-14 01:00 to the read. The queue journal was read fresh at 18:19:37. Not run, and why: no `nix flake check`, no check build, no VM test (the whole-flake walk costs 17 to 25 minutes and about 20 GB on this box, and the queue's own verify gate runs it when this session exits); the memcg fixture was not re-run (38 of 38 at `c5b5e88e5` in the first report); the Pi was not read from here (its state below is the Pi session's own reading, cited); the cause of each of today's seven `.53` moves was not traced; the reading of the dir-size gauge was not compared with the directory (0700, root).

**Dispatch-time dedup.** SAME-WINDOW. `docs/status/2026-12-14_00-42_window-closeout-five-task-window-forgejo-lock-monitor365-dir-bytes-llama-flags-memcg-oom-kaby-address.md` (commit `f93cc0373`) covers the identical five task ids with the identical completion timestamps; the payload's `dedupKey` is `status:SystemNix:000001a263f65075155433c5971d00000000` in both dispatches. No other report names the five ids. Sections a) to d) are satisfied by citation to that report; each landing is marked at HEAD below; band drift (h) is read fresh.

| Landing of the 00:42 report | At `88fae1c3c` and live at 18:24 | Verdict |
| --------------------------- | -------------------------------- | ------- |
| Memcg storm-timeout replay in tree and wired (`system-health.nix:463`, `:475`, `:1053`; `selftests.nix:1826`; `scripts/test-system-health-memcg-oom.sh`) | unchanged lines; live: 14 scan timeouts and 14 replays since 01:00 (last 02:44:29), `system_memcg_oom_scrape_errors 0`, no gatus alert for the check | GREEN |
| `--no-mmap`/`--direct-io` row ticked on both surfaces; runbook bullet present | `TODO_LIST.md:477` `[x]`; `docs/services/llama-rag.md:33` | GREEN |
| llama-vlm on the iGPU | `platforms/nixos/system/configuration.nix:1720`; the live unit renders `--gpu-layers all --load-mode none`; `llama-vlm-cap.service` does not exist | GREEN |
| kaby static address | `platforms/nixos/kaby/default.nix:471`, `:472`, `:491`; both tests exist; `TODO_LIST.md:491` `[x]` | GREEN |
| DNS probe fix in tree; live on evo-x2 | `modules/nixos/services/dns-failover.nix:18`, `:26`, `:69`; `keepalived_script:943` exists; no `Script user … does not exist` line since 01:00 | GREEN |
| DNS probe fix "unproven on the Pi" | CHANGED: deployed to the Pi at 17:27 on 2026-12-14, generation 10 (`2a21f2baa`: the account exists, no refusal line since the restart, the probe decided from its first run, the node sits in BACKUP); the deploy row is ticked on both queue surfaces by that commit | superseded |
| Storage ledger deployed, never a reading | CHANGED: `storage_collector_dir_bytes{path="/var/lib/monitor365-server"} 84923668974` is in the textfile; `storage_collector_dir_size_last_success_unix_secs` = 18:12:02 | superseded |
| Forgejo lock row open; `lars/auto-deduplicate` logs nothing; `lars/wise-go` fails its commit-graph write | `TODO_LIST.md:600` open; since 00:57 no `Attempting Prune`, `Failed to prune mirror` or `Repository 182` line; `lars/wise-go` 35 more failures, the last at 18:04:05, same missing object `1f764249…` | unchanged |
| Documentation of the first pass (AGENTS.md llama-vlm sentence, FEATURES row 66, README) | AGENTS.md holds; FEATURES row 66 and README line 136 still said the Pi was unproven: corrected by this pass | corrected |

## a) FULLY DONE

By citation: section a of the 00:42 report, items 1 to 6, each re-read green or superseded in the table above. New since that report, and verified:

1. **The DNS probe fix runs on both nodes (the Pi half of task `000001a263f65…`).** Commit `2a21f2baa` (2026-12-14 17:34, footer `000001a26af0d945b16e0883891a00000000`; its task was the pool's second completion since 01:03, at 18:17:05): deploy 6 brought generation 10 to the Pi at 17:27:22; `docs/services/rpi3-dns.md` records `uid=993(keepalived_script)`, a keepalived started 17:28:08 with no refusal line, `now returning 9` at 17:28:09 and `0` at 17:28:40, `Entering BACKUP STATE` at 17:28:43. The row "Deploy the DNS probe fix (`chk_dns`) to evo-x2 and rpi3-dns and prove the probe is tracked on both nodes" is `[x]` on both queue surfaces.
2. **The storage ledger has its first live reading (task `000001a22f8…`).** The textfile `/var/lib/prometheus-node-exporter/textfile_collectors/storage-collector.prom` (mtime 18:24:02) carries the sample above, 84.9 GB (79.1 GiB). The journal names the walk that first bypassed the gate: `2026-12-14T10:32:02 dir-size ledger refresh forced (start-up baseline or staleness cap); the PSI gate is bypassed max_staleness_secs=21600`, the collector's start at the 10:32 activation (its last start). The last-success stamp of 18:12:02 belongs to a later walk that logged nothing, which is what a walk passing the gate does. The capability reaches the 0700 directory: the agent-side `du` of the same tree read 3.9G. This pass ticks `TODO_LIST.md:166` ("Post-adoption verify: first live … reading"; its stated blocker was the deploy that carries `d1c5a8f59`, which is live) and `TODO_LIST.md:168` ("Adopt the storage-ledger capability on evo-x2"; wiring, deploy and gauge proof all landed). Neither row has a library pair to tick (no `docs/todo/*.md` line matches either title).

## b) PARTIALLY DONE

By citation: section b of the 00:42 report. What moved:

1. **The ledger refreshes only when the box is calm.** Since 01:07 today the journal holds 29 `refresh skipped: io PSI above gate` lines (`avg10_bp` 1247 to 9433 against `gate_bp=1000`), the last at 15:12:02, and no dir-size line after it; `dirSizePsiMaxBp` is still 1000 (`storage-collector.nix:188`) and the module file has no commit since the first report. At 18:24 `/proc/pressure/io` read `some avg10=7.08`, under the gate. So the gauge is no longer empty and still does not trend on a stormy day; `TODO_LIST.md:178` (pick a gate this host can pass) keeps its first half open, and the owner's question behind it is `TODO_LIST.md:180`.
2. **The reading is 84.9 GB where row 166's text expected a 145G tree.** The two numbers come from different tools at different times and this run cannot compare them (the directory is root-only). The first job of the seven-day trend is to say which one is wrong.
3. **The `.53` drill** (`TODO_LIST.md:492`, `[blocked:user]`) is still the owner's; `55f307be3` recorded the drill's state after both nodes ran the fix.
4. **The 2026-12-12 closeout still carries `<<…>>` tokens at HEAD** (15 occurrences; the first report counted 12 before its own appendix). Not re-read beyond the count.
5. Unchanged: the forgejo lock row (`TODO_LIST.md:600`), and the `storage-collector` runbook, which still does not exist (`TODO_LIST.md:179` open).

## c) NOT STARTED

By citation: section c of the 00:42 report. Two lines there are out of date: the Pi's half of the probe proof is done (a.1), and the ledger reading exists (a.2). Still not started: the owner's sudo line for the auto-deduplicate lock; the CI deploy key for `knowledge-graph` (`TODO_LIST.md:496`); the `.53` drill (`:492`); the llama-vlm post-deploy watch (`docs/todo/ai-stack.md:221` in the first report; not re-read); the three `[ready]` rows the first pass minted (`TODO_LIST.md:178`, `:179`, `:807`).

## d) TOTALLY FUCKED UP

By citation for the window itself (section d of the 00:42 report, items 1 to 9). New since:

1. **The queue threw away the first closeout.** The journal holds, for this status task, 20 `task.claimed`, 19 `task.requeued`, one `task.enqueued` and no `task.completed`: the run that wrote the 00:42 report (claim 00:40:41, commit 00:43, verdict recorded) was requeued at 03:00:39 with `agent verify gate slow ("nix flake check --no-build"): deadline before a verdict, retry on a warm cache: exit status 1`, two hours twenty minutes after its claim. The other 18 requeues never started an agent: 12 `preflight: … uncommitted changes` refusals and 6 `rate limited (retry after 6h)` whose text is a crush that exits 1 at start (`Model discovery failed provider=llamacpp … 127.0.0.1:8899 … connection refused` beside `Initializing MCP clients`, or after `Fetching Catwalk providers`). This run started 17 h 38 min after the first report and 49 h 35 min after the window closed.
2. **`.53` left evo-x2 seven times today before the Pi ran the fix.** `journalctl -u keepalived --since '2026-12-14 01:00'`: FAULT at 01:00:47, 01:29:34, 04:38:23, 07:40:13, 09:06:23, 10:32:03 and 14:56:13, MASTER again after 103, 13, 13, 44, 14, 24 and 19 seconds, each through BACKUP. Until 17:27 the Pi ran the generation without the probe, which `2a21f2baa` describes as taking the address whenever evo-x2 released it and never releasing it when its own resolver died. The causes were not traced; 10:32 and 14:56 fall inside the two deploys of today's 10:50 and 14:40 reports.
3. **The agent pool was memcg-killed twice in 24 hours** (`system_memcg_oom_kills_24h{memcg="system.slice/tq-agent-pool.service"} 2`; 0 at the first report).
4. **Queue throughput since the first report, all pool repos** (473 facts, 01:03 to 18:19): 162 claims, 158 requeues (138 dirty-tree preflight, 19 `rate limited` with a failed agent start, 1 the verify gate above), 17 cancellations, 2 completions.
5. **A count in the first report is wrong.** It says the journal held 138,564 facts. That was the line count of the `tq facts` dump (details wrap); the journal holds 36,363 facts (18:19:37) and held 4,749 in the window, whose per-type counts in that report are right (recounted: 1,624 claims, 1,507 requeues, 1,211 `error.observed`, 118 enqueued, 83 failed, 67 cancelled, 66 `incident.task-minted`, 35 completed, 22 dead-lettered, 15 questions, 1 released). Annotated there.

## e) WHAT WE SHOULD IMPROVE

1. **The double dispatch itself.** The gate that requeued this task is `.tq-verify`, 27 bytes, `nix flake check --no-build`, unchanged since 2026-09-09. The same diff passed the pre-commit hook in under two minutes because the hook skips that walk for a documentation-only commit; the queue's gate has no such scope and ran into the task's budget. Two open rows own the fix and no third is minted: `TODO_LIST.md:1661` (scope `.tq-verify` for docs-only diffs to a docs-safe command) and `TODO_LIST.md:1664` (write `$TQ_RESULT_FILE` right after the report commit). This pass is evidence for both: a recorded verdict did not save the task, because the gate ran after the agent had spent about seventy minutes of a budget the requeue cut off two hours twenty minutes after the claim.
2. **A status reporter should be short by design**: skeleton, verification, commit, verdict, exit. The queue's gate needs the minutes the report does not spend.
3. **Count facts from the fact lines, never from `wc -l`** on a `tq facts` dump (d.5).
4. **A queue row's expected number ages** (row 166 says "the true 145G"; the gauge says 84.9 GB): a verify row should name the stamp to read (`storage_collector_dir_size_last_success_unix_secs`), not a remembered size.
5. By citation, unchanged: items 1 to 10 of the 00:42 report.

## f) Up to 50 next things

**No new queue item.** Every candidate is an existing row (dedup by title, `TODO_LIST.md` and `docs/todo/*.md`), so nothing is appended and the intake stays at zero. Two rows are ticked (a.2). The next things, by the row that owns each:

1. Ledger gate and the owner's storm question: `TODO_LIST.md:178`, `:180`.
2. `storage-collector` runbook: `TODO_LIST.md:179`.
3. Forgejo mirror health (`lars/wise-go` every sync, `lars/auto-deduplicate` silent): `TODO_LIST.md:807`; the lock line: `:600`.
4. The `.53` drill, owner-gated: `TODO_LIST.md:492`; the question a move on every dnsblockd restart raises, with seven moves today as new evidence: `:808`.
5. The Pi deploy wrapper's post-switch probe (wait for dnsblockd): the row `2a21f2baa` added.
6. Verify gate scope and verdict durability: `TODO_LIST.md:1661`, `:1664`; the dirty-tree preflight (138 of 158 requeues since 01:03): the existing decision row (`docs/todo/services.md:1327` in the first report).
7. By citation: items 8 to 28 of the 00:42 report, of which item 6 (the Pi deploy) is done and item 23 (tick 166 and 168) is done.

Report-only follow-up of this pass (no row): compare the gauge's 84.9 GB with the directory from a root shell once, and read `storage_collector_dir_size_last_success_unix_secs` after the next storm to see whether a forced refresh exists beyond the start-up one.

## g) Questions only the owner can answer

No new question. The two of the first report stand as BLOCKED rows, unchanged in wording: `TODO_LIST.md:180` (may the ledger walk run during an IO storm) and `TODO_LIST.md:808` (is a short move of `.53` to the Pi on every dnsblockd restart acceptable), the second now with seven moves on one day behind it.

## h) Band drift

**None recorded** (fresh read, 18:19:37). The journal's 36,363 facts, from 2026-09-10T02:21:43 to 2026-12-14T18:19:37, hold no `task.reprioritized` fact; `tq facts --type task.reprioritized` answers `(0 facts)`. Since the first report the fact types are `task.claimed` 162, `task.requeued` 158, `error.observed` 102, `task.cancelled` 17, `task.enqueued` 16, `incident.task-minted` 14, `task.released` 2, `task.completed` 2. So no priority moved by a recorded decision in this span either; what moved moved by requeue (d.1, d.4). The caveat of the first report stands: a section that can only say "none recorded" is blind, not clean.

## Verification table of this pass

| Check | Result |
| ----- | ------ |
| First report read in full | yes (`docs/status/2026-12-14_00-42_window-closeout-…md`, 133 lines) |
| Tree landings at `88fae1c3c` | all present: the table above |
| Live reads 18:12 to 18:24, generation 1053 | textfiles, one unit file, five journals (93 + 2,563 + 36,909 + 1,518 + 55,610 lines captured) |
| This report's own commits | skeleton at 18:21; the auto-commit daemon took the filled report at 18:31:28 (`f7e90c74a`, heuristic message) before this session could commit it; both folded into one commit with the six edits, under the daemon-pause lease |
| Queue journal | `tq facts` at 18:19:37: 36,363 facts; 0 `task.reprioritized`; this task: 20 claims, 19 requeues, 0 completions |
| Commits since the first report that touch its landings | `2a21f2baa`, `55f307be3` (read: message, stat, queue-surface diff, runbook additions) |
| `nix flake check`, check builds, VM tests, memcg fixture | not run (scope line) |
| Queue writes | two evidence-backed ticks (`TODO_LIST.md:166`, `:168`); no row appended or reworded |

## Re-verification appendix (2026-12-14 18:47, the queue's third reporting run of this window)

This report's run recorded its verdict at 18:36:30 and exited; `tq-agent-pool.service` was killed by the kernel OOM killer at 18:42:21, the worker that held the task died with it, and the task was released and re-claimed at 18:47:06 with no `task.completed` fact. The verdict file no longer exists. The text above is left as written; the third pass is `docs/status/2026-12-14_18-48_window-reverification-five-task-window-20261130-1212-third-reporting-run-after-reports-00-42-and-18-25.md`, and every landing of this report is green there at HEAD (no commit between `6de56ea24` and that pass).

Task-Queue-ID: 000001a26af0da8c49793174f29400000000
