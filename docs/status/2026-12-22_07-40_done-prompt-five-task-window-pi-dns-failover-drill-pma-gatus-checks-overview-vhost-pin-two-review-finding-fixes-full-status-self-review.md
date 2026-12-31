# Five-task window, done prompt: both hosts pins are live since generation 1080, the PMA and journald-staleness checks are in tree with their rows closed, the two review findings are fixed, and the rpi3-dns .53 drill is still the owner's; three of the five tasks closed on a completion fact of zero cost (2026-12-22, filled at 20:5x)

**Written:** the skeleton at 2026-12-22 07:40 CET (HEAD `b794b12d6`), committed 07:47:16 as `5fb9771c0`; filled in at 2026-12-22 20:53 CET, HEAD `50140facb`, tree clean. The file keeps the name of its skeleton.
**Provenance:** queue run `000001a29c4087f4bd73492c9fab00000000` (the done prompt of a five-task window), agent session in three dispatches (07:19, 14:15, 20:52). Backlog basis: the four closeout reports the window names, the 2026-12-14 window report that covers the first task, the queue's journal and the commits at HEAD.

## Scope line

**Verified here, and with what.**

- The five task records: `TQ_DB=/mnt/pool/services/tq/tq.db tq show <id>` for each (read 08:02 and 14:02 CET): status, attempts, `completedAt`, and every fact of the task (`task.claimed`, `task.requeued`, `task.failed`, `task.dead-lettered`, `task.released`, `task.completed`, with their reasons).
- The commits of each task: `git log --grep 'Task-Queue-ID: <id>'` and `git show --stat` at HEAD.
- The rows of the window on both queue surfaces: `grep -n` over `TODO_LIST.md` and `docs/todo/*.md` (08:02, 14:17 and 20:53 CET).
- The live host, read 08:01, 14:17 and 20:53 CET: `readlink /run/current-system`, the newest `system-N-link`, `/etc/hosts` (four lines), the collector's textfile under `/var/lib/prometheus-node-exporter/textfile_collectors/` (14:31), and the tails of the deploy logs under `/var/log/systemnix-deploys/` (14:20 and 20:53).
- The queue's journal: `tq facts --after 0 --type task.reprioritized`, a positive control with `--type task.dead-lettered`, the `task.*` vocabulary of the whole journal, and the facts from seq 30000 for the window's span (section h and d5).
- The hook of this repository: the log of the skeleton commit (10 min 15 s, 07:47:15 to 07:57:30).

**NOT verified here.**

- The Gatus results of the checks the window touched (`Productivity/Overview vHost`, `Journald Stale`, the PMA commit-failure check): the database is root-only, and `journalctl -u gatus` since 04:00 returned no line at all (an empty read, not a green one).
- The PMA commit-failure gauges: not read again. The ticked row quotes a live scrape of 2026-12-20 15:00.
- The runbook line of task 5 (`docs/agents/monitoring.md`) and the selftest it cites: taken from its closeout and the commit `101eb385d`, not re-read.
- The outcome of the parity watcher of 2026-12-14 (`dns-vip-parity-watch`, six hours from 17:30:29): the 12-14 report and the 12-14 window report were read, the watcher's log was not.
- Why the first two dispatches of this done prompt ended before the report was written (d6), and the exit status of the queue's own gate in the Overview task's fourth run (b4).
- No report was archived and no other report was annotated (c).

**Window dedup.** Run at 07:21 and again at 14:18 CET: no earlier report covers this task set, so this is a full pass and not a re-verification. Of the five ids only `000001a26af0d945b16e0883891a00000000` appears in an earlier window report, `docs/status/2026-12-14_18-25_window-reverification-five-task-window-20261130-1212-report-of-00-42-requeued-by-slow-verify-gate-pi-dns-probe-deployed.md`, which covered five other tasks and says of the drill that it "is still the owner's" (its line 34). The other four ids match no file under `docs/status/` outside `docs/status/tasks/`.

**The window, from its task records** (all times CET):

| Task                                   | What it was                                                                                                  | Completed           | Closed with                                                        |
| -------------------------------------- | ------------------------------------------------------------------------------------------------------------ | ------------------- | ------------------------------------------------------------------ |
| `000001a26af0d945b16e0883891a00000000` | the five-row services batch of 2026-12-12 to 12-14, titled by its first row, the rpi3-dns .53 failover drill | 2026-12-14 18:17:05 | a preflight pass, zero cost                                        |
| `000001a29396a275fac9fc10c7b100000000` | the five-item services batch of 2026-12-20, titled "PMA: commit-failure + journald-staleness Gatus checks"   | 2026-12-22 04:18:31 | a finished run, 27.12 dollars, 234,211 prompt tokens, 929 messages |
| `000001a2981f1f66e3d6b87839ea00000000` | the Gatus page "Productivity/Overview vHost" (a regression task, priority 150)                               | 2026-12-22 05:30:12 | a finished run, 11.23 dollars, 261,033 prompt tokens, 389 messages |
| `000001a29c0509d6896b3c1d61a800000000` | review finding on the batch of 2026-12-20: the postfix bounce-metric row                                     | 2026-12-22 06:01:50 | a preflight pass, zero cost                                        |
| `000001a29c050a38b0fa19982eb200000000` | review finding on the same batch: the journald-staleness runbook                                             | 2026-12-22 06:34:08 | a preflight pass, zero cost                                        |

The window's span by these dates is 2026-12-14 18:17:05 to 2026-12-22 06:34:08.

## a) FULLY DONE

1. **The Overview vHost check resolves through `/etc/hosts`, and the fix is live** (task `…2981f1f66e…`). The pin stands at `modules/nixos/services/overview.nix:139` to 140 at HEAD (`networking.hosts = lib.optionalAttrs (options ? networking.local.lanIP) { … "overview.${domain}" }`). Live, read at 20:53: the running system is `n9jpv9bdf…-nixos-system-evo-x2-…`, equal to the newest profile link `system-1080-link` (its mtime reads 17:46:45; the 18-15 report dates the deploy of generation 1080 at 17:24, from a tree frozen at `cb49cb736` of 07:58), and `/etc/hosts` names `overview.home.lan` and `knowledge.home.lan` (the sibling's pin, in the same generation). Six commits carry the task's footer, `1e5401d01` (01:03:10) to `4579f395e` (05:07:22). At 08:01 and 14:17 the same read still showed generation 1079 and four lines without the name, so the closeouts' verdict "fixed in tree, not deployed" aged out between 14:17 and the deploy of generation 1080 at 17:24.
2. **The PMA commit-failure and journald-staleness checks are in tree and their row is closed** (task `…29396a275f…`). The row "PMA: commit-failure + journald-staleness Gatus checks" was `[x]` on both surfaces at 08:02 (`TODO_LIST.md:663`, `docs/todo/services.md:133`, "DONE 2026-12-20"); at 20:53 the queue copy is no longer found by its title (a prune pass that is not mine owns ticked rows). Five commits carry the footer: `759782d14` (the runbook and the row, 2026-12-20 15:20), `82e48d7da`, `0e38de566`, `9d9e6e985` and `6a117b0a8` (2026-12-21 01:38). Live at 14:31: the collector's textfile carries `system_journal_last_entry_age_seconds 0` and `system_journal_stale 0`, the collector half of the staleness check. `CHANGELOG.md` carries the entry ("Gatus watches the journal itself", 2026-12-20).
3. **The postfix bounce-metric row is ticked, and what it still owed is split into rows of its own** (task `…29c0509d689…`). `TODO_LIST.md:668` reads `[x]` at 20:53 and `docs/todo/services.md:193` read `[x]` at 08:02; the weekly relay canary, the Pocket ID SMTP failure signal and the bounce triage are rows 669 to 671 there and 194 to 196 in the library. Commits `7b2152594` (05:48:27) and `ebc1ee9d9` (06:00:10), both with the footer.
4. **The journald-staleness runbook says where the probe starts and what its budget costs** (task `…29c050a38b…`). Commit `101eb385d` (06:09:32) corrects the sentence in `docs/agents/monitoring.md`; the launch comment of the module, the root of the wrong sentence, is corrected in HEAD (`modules/nixos/services/system-health.nix`, lines 1018 to 1026: started right after the PMA commit walks, at most the rest of its 60 s at the oomd barrier). Two rows were minted on both surfaces: "system-health: hoist the journal-walk wait and consumption out of the oomd block" (`TODO_LIST.md:831`, `docs/todo/services.md:157`) and "scripts/tq-commit.sh" (`TODO_LIST.md:1284`, `docs/todo/pipeline.md:125`).

## b) PARTIALLY DONE

1. **The rpi3-dns .53 failover drill** (task `…26af0d945b16…`): its precondition is met, its forced legs are not started. The batch behind the task did the root-free half: both nodes run the fixed probe since the Pi's deploy of 2026-12-14 17:27 (generation 10, `2a21f2baa`), the evo-x2 half came from another session's deploy. The parity reading from a client while the Pi holds `.53` was never taken inside the short windows, and a passive watcher was armed for six hours from 17:30:29; its result after 23:30 is not read here. The row is `[blocked:user]` on both surfaces (`TODO_LIST.md:499`, `docs/todo/services.md:22`): the forced legs need root on evo-x2 and the owner's go after the Pi's power fix. Ten commits carry the footer (2026-12-12 to 12-14), the last three of the batch are `2a21f2baa`, `55f307be3`, `fb1be05dd` and `88fae1c3c`.
2. **The comment fix of task 5 is committed without its footer.** The module change rides the daemon's `10b8a4b47` (07:05:19, "chore: auto-commit 10 changed file(s)"), so `git log --grep` on the task's footer does not find it, and the commit the closeout launched for it (`tq-fix-1a29c050-commit3`) left nothing with the footer on the file. The existing row "Close the re-fire protocol step-4 footer gap" (`TODO_LIST.md:65`) names the class; no new row.
3. **The window's commit pointer names another row's commit.** The task line of the done prompt cites `6a117b0a8` for the PMA and journald-staleness checks; that commit is "docs(services): close the HaGeZi blocklist refresh workflow row", the last commit of the same batch. The work of the title is in `759782d14` and the four commits after it (a2). The batch itself has no report of its own (its two review fixes say so).
4. **The queue's own gate in the Overview task's fourth run.** The scope `tq-verify-000001a2981f1f66e3d6b87839ea00000000` ended at 05:30:11 after 19 min 27 s of wall time and 26.9 GB at its peak, and the task completed one second later; the user journal holds no failure line for that scope. The scope's exit status was not read, so "the gate passed" is an inference from the completion, not a reading.
5. **The live read the pins still owe.** Generation 1080 carries both pins and `/etc/hosts` names them (read 20:53); the three further reads of the row "Knowledge Graph hosts pin: read it live after the first deploy that carries it" (`docs/todo/services.md:1494`, the Gatus rows among them) are not done, and that row still carries `[blocked:deploy]` although its blocker cleared with generation 1080 (c2).

## c) NOT STARTED

1. **The forced legs of the drill** (root on evo-x2, the Pi's power fix): owner-gated since 2026-12-14.
2. **The tag of the Knowledge Graph pin's read row.** It should be harvestable again now that generation 1080 carries the pin. This run may only tick, append or answer rows, so the tag is reported here, not changed (f1).
3. **The generation that made the `Journald Stale` check live** is not named in its `CHANGELOG.md` entry (item 9 of the 06-26 closeout). The Gatus config is not to be found under `/etc` by its check name (only the integration manifest names it), and the database is root-only.
4. **The rows the window's tasks minted**, none started by this run: the bounce triage, the weekly canary, the Pocket ID SMTP signal, the hoist of the journal-walk barrier, `scripts/tq-commit.sh`, the batch close-out check, the verdict JSON in the tq runbook, the gate's own budget, the journal retention (`TODO_LIST.md:242`).
5. **No report archived, no other report annotated.** The window's four task reports hold open owner questions and are cited by rows; none qualifies for `docs/status/archived/`.
6. **`FEATURES.md`, `README.md`, `ROADMAP.md` and `AGENTS.md` were not edited.** `FEATURES.md` has no row on any of the window's items (a grep for five names and paths at 14:27 found none); the lessons of this run are queue process, queued as rows.

## d) TOTALLY FUCKED UP

1. **Three of the five tasks closed on a completion fact that says nothing was spent.** Each `task.completed` fact whose detail is "done preflight: commit(s) already carry this task's Task-Queue-ID footer" carries `session_cost_usd: 0`, 0 tokens and 0 messages: the drill's task, reclaimed and completed in one second at 18:17:05 on 2026-12-14 after a `task.released` with `effect: unknown` (lease expiry, 1 h 47 min after its claim); the first review fix, failed at 06:01:46 in stage `agent` with exit code 0 (30 min 1 s after its claim) and completed by the next claim at 06:01:50; the second review fix, completed at 06:34:08, 30 min 3 s after its claim of 06:04:05. The two tasks that closed from a finished run carry 27.12 and 11.23 dollars. Whether the doing runs' costs are booked elsewhere was not read. Queued (e1).
2. **The Overview fix needed four dispatches, a dead letter and 14 hours to go live for a change of two lines and one test.** Its record: seven requeues on 2026-12-21 (three by the provider's rate limit, four by a dirty tree), then `task.failed` in stage `verify` at 01:07:11 (the flake walk's `signoz-query-lint`, a store path that was gone), then `task.dead-lettered` with class `exhausted` at 01:58:29 after two attempts, a rescue between 01:58 and 04:18 that left no fact in the record, a third run killed by its own clock at 04:48:36 (`agent verify gate slow … deadline before a verdict`), and the fourth run from 05:03:36. The fix was committed at 01:03:10 and went live with generation 1080, deployed at 17:24 on 2026-12-22 from a tree frozen at `cb49cb736` (07:58).
3. **The comment fix of the second review is footer-invisible** (b2).
4. **The relay has rejected everything it was asked to send for at least 30 days**, and its critical rule pages on each rejection: 40 relay rejections against 0 accepted sends from 2026-11-22 to 2026-12-22 (the closeout's SigNoz read; not repeated here). Queued by that closeout as the triage row; the owner's question is queued now (g1).
5. **The queue, all projects, in the window's span** (`tq facts --after 30000`, 53,816 lines, filtered to the span): 2,005 requeues, of which 1,566 for an uncommitted tree at the preflight, 340 by the provider's rate-limit gate, 54 by the budget, 42 without a class, 2 by the gate and 1 by a question; 43 tasks failed, 14 went to the dead letter, 6 leases were released, 15 tasks completed. About 200 claims a day were spent on trees that other sessions were editing. The existing row "Queue preflight vs parallel-session churn" (`TODO_LIST.md:895`) owns the class; no new row.
6. **This done prompt took three dispatches.** The first (07:19) placed the skeleton at 07:40 and committed it at 07:57 after a hook walk of 10 min 15 s (07:47:15 to 07:57:30, load 70 to 77), then ended after one closeout report had been read; the second (14:15) read everything the report needs and ended at about 14:33 with nothing written; the third (20:52) writes this. The verdict files of the first two pointed at the skeleton with zero rows, so the queue re-dispatched a task whose report was not written, twice. Why those turns ended is not known to me. The skeleton did its job (the artifact was never lost) and cost two paid dispatches.
7. **The deploys of the day, read in passing.** Seven attempts are in the logs after the window: 06:43 (battery 154 passed, `nh os switch` exit 1 on `store path … contents have changed`, 23 min), 11:46, 13:26, 20:29, 20:39 and 20:53 (each refused with code 12 within one to four seconds; which gate refused was not read), 13:54 (battery 157 passed, refused by the guard trip-recency gate for a trip 21 s old). Generation 1080 was deployed at 17:24 from a tree frozen at 07:58 (read from a library row of the 18-15 report, `docs/todo/pipeline.md:1392`); its own log was not read.

## e) WHAT WE SHOULD IMPROVE

1. **Book the cost of a task closed by the preflight pass** (repo: go-taskqueue). Queued as a row.
2. **The done prompt's amend rule.** The prompt calls `git commit --amend` of the skeleton safe; in a repository whose auto-commit daemon moves HEAD within minutes (79 commits between the skeleton and this fill) an amend rewrites another session's commit. This run made a second commit with the same footer instead. Queued as a row.
3. **Let a done prompt unblock a row whose blocker cleared.** The pin's read row should have gone back to `[ready]` when generation 1080 switched; under the append-and-tick-only rule it waits for a human (c2, f1).
4. **A done prompt is a long read under a short clock.** Four reports, five task records, a journal and a commit inside one run; three dispatches were needed (d6). The existing row "Give a queue run's verify gate and closeout a budget of their own" (`TODO_LIST.md:1281`) owns the clock; the short addendum shape for a verification-only dispatch (the 05-06 closeout's item 3) would have served the first re-dispatch.
5. **The hook's walk has no timings.** A docs-only commit took 10 min 15 s at 07:47 against the 3 to 4 minutes on record, and the log cannot say which leg. The existing row "mktemp(+trap rm) pre-commit per-leg logs" (`TODO_LIST.md:2232`) covers it; today's number is its data point.
6. **The journal records no priority change at all** (section h): "none recorded" is a property of the instrument, not only of the window. Rows mentioning `reprioritized` exist in `TODO_LIST.md` (two) and in the pipeline and upstream libraries; none was minted again.
7. **The intake rule against a queue over its cap.** This run mints five rows and closes none; three are owner questions the prompt asks for. The question of whether split-out sub-asks count is queued (g3).

## f) Up to 50 next things

Destinations in brackets. "Row" means an open row exists on both surfaces; NEW marks the rows of this run.

1. Flip "Knowledge Graph hosts pin: read it live after the first deploy that carries it" back to a harvestable tag and do its three reads: generation 1080, deployed at 17:24 on 2026-12-22, carries the pin. [the row, `docs/todo/services.md:1494`; this run may not retag]
2. Read the Gatus rows of `Productivity/Overview vHost` across the next dnsblockd restart: the pin is live, the page it prevents should not return. [rides item 1; one read with root]
3. Triage the bounce-only record of the relay, the NDR pairing and the class overwrite. [row: "mail-relay: triage the bounce-only record since 2026-11-22"]
4. The weekly relay canary with a staleness gauge. [row]
5. The Pocket ID SMTP failure signal. [row]
6. Hoist the journal-walk `wait` and consumption out of the oomd block. [row, `TODO_LIST.md:831`]
7. `scripts/tq-commit.sh`: one command for a footer-last commit under the lease, the deadman and the PATH. [row]
8. Stop the pre-commit hook early when `nix-import-lint` is missing (second live instance on 2026-12-22). [row, `TODO_LIST.md:929`]
9. The batch close-out check. [row, `TODO_LIST.md:1283`]
10. The verdict JSON in the tq runbook. [row, `TODO_LIST.md:1282`]
11. The gate's own budget, or minute 5 for the work turn. [row, `TODO_LIST.md:1281`]
12. Find what removed the boots before 2026-12-20 22:49 while 4.6G of journal remain. [row, `TODO_LIST.md:242`]
13. Name the generation that made the `Journald Stale` check live, in its CHANGELOG entry. [c3; cheapest with item 1]
14. Book the cost of a task closed by the preflight pass. [NEW, upstream library]
15. The done prompt's amend rule. [NEW, pipeline library]
16. Sweep the "deploy pending" claims of the 2026-12-20 batch against generation 1080. [item 8 of the 06-26 closeout, deliberately not harvested there; not harvested here either]
17. Retag the two review-fix reports' open questions in one place: the three of this report's section g are rows now. [done by this run]
18. The pre-commit per-leg logs, with today's 10 min 15 s as the data point. [row, `TODO_LIST.md:2232`]
19. The queue's preflight against a tree other sessions are editing. [row, `TODO_LIST.md:895`]
20. Pin the remaining absolute-URL vHost checks, or hold them for the relay ruling. [decision row, `docs/todo/monitoring.md:501`]
21. Prove the rendered Gatus config in the pinned binary at build time. [row, `docs/todo/monitoring.md:502`]
22. The drill's forced legs, once the owner answers (g2). [row, `TODO_LIST.md:499`]

## g) Questions I cannot answer myself

1. **Is outbound mail meant to work today?** Every relay submission of 30 days was rejected while the rule is critical on Discord. Did those pages reach you, and is about one bounce a day a known state? The answer decides whether the triage row is the next dispatch (queued as a blocked row; asked first by the 05-55 closeout).
2. **The drill: forced legs or closure?** Do you still want the forced legs once the Pi's power fix is done, or should the row close when one parity reading through `.53` is on record? And is that power fix done, or ruled out? (queued as a blocked row; asked first by the 12-14 report).
3. **The intake rule: do sub-asks split out of a ticked row count as minted rows?** If they count, they belong in the library only. (queued as a blocked row; asked first by the 05-55 closeout).

## h) BAND DRIFT

**None recorded.** `tq facts --after 0 --type task.reprioritized` prints `(0 facts)` for the whole journal; the same command with `--type task.dead-lettered` prints 618 facts, so the filter works. The journal's `task.*` vocabulary since its first fact holds no type for a priority change at all: `task.claimed` 17,636, `task.requeued` 14,034, `task.enqueued` 2,230, `task.failed` 2,087, `task.completed` 1,309, `task.dead-lettered` 618, `task.cancelled` 329, `task.released` 205, `task.question-asked` 45, `task.cancel-requested` 1. Four of the window's five tasks carry no priority in their record; the Overview task carries 150 from its creation as a regression. So no move of this window needs an explanation, and the journal could not have recorded one: the accountability section of ADR-0015 has no source to read until a priority change writes a fact (e6).

## Harvest log

- **MINTED, five rows, each on both surfaces** (`TODO_LIST.md` and its library): two ready rows, "go-taskqueue: a task closed by the preflight pass carries a completion fact of zero cost, zero tokens and zero messages" (upstream) and "go-taskqueue: the done prompt's 'amend the skeleton commit' becomes 'a second commit with the same footer' once HEAD has moved" (pipeline); three blocked rows for the questions of section g (two in services, one in pipeline).
- **TICKED:** nothing. No row of this window was found done and unticked with evidence this run could read ("Deploy the 2026-11-23 wave" stayed open: its Gatus half could not be read).
- **DEDUP, not minted:** the footer gap of a daemon-carried landing (`TODO_LIST.md:65`), the preflight against a dirty tree (`:895`), the hook's per-leg logs (`:2232`), the gate's budget (`:1281`), and every item of the two review closeouts, which are rows already.
- **CORRECTED:** the status words of the two CHANGELOG entries for the hosts pins (live since generation 1080, no longer "from its next deploy"); the index row of this report in `docs/status/README.md`.
- **NOT TOUCHED:** `FEATURES.md`, `README.md`, `ROADMAP.md`, `AGENTS.md`, every other report.

## Self-review

- **Forgotten, then caught:** the pins went live with generation 1080, deployed at 17:24, between the second dispatch's reads (14:17) and this fill; a report written at 14:33 would have said "not deployed". Every live number above was re-read at 20:53.
- **Stupid that we do anyway:** two paid dispatches of a done prompt that ended before writing, and a third cut for length at about 21:17 after the rows were written and before the commit was launched; the skeleton rule kept the artifact, not the analysis, which lived only in the session.
- **The fill landed without its footer.** The lease's deadman was armed for 25 minutes and removed the marker at 21:17:57, while the run was still pre-flighting its commit; the auto-commit daemon then committed the filled report, its index row, the five rows on both surfaces and the CHANGELOG correction in five footless commits between 21:17:59 and 21:18:01 (`955e02b48`, `f7f818a90`, `6532dede7`, `1e2427078`, `f01169d33`), two of them beside another session's lines in `AGENTS.md` and the CHANGELOG. The commit that carries this paragraph is the second one with the footer. For the next run: arm the deadman for 40 minutes, and launch the commit before any gate is run by hand.
- **Did I lie?** No reading is rounded up: the gate's exit status, the Gatus rows and the PMA gauges are named as unread. The seven deploy attempts are the ones whose logs were opened, not all attempts of the day.
- **Scope creep:** none. Only documentation moved: this report, its index row, five rows on two surfaces, two status words in the CHANGELOG.
- **Split brains:** none found. The drill's row and its questions now sit on both surfaces with one wording.

## Evidence

- Task records and the journal: `~/.cache/tq-done-1a29c408/` (`show-<id>.json` for the five tasks, `facts.out`, `facts2.out`, `facts-since-30000.txt`), a cache directory, outside every snapshot and archive; the numbers above are the record.
- Commits: `git log --grep 'Task-Queue-ID: <id>'` for the five ids; `git show --stat 10b8a4b47` for the comment fix.
- Deploys: `/var/log/systemnix-deploys/2026-12-22_{06-43-44,11-46-05,13-26-47,13-54-07,20-29-17,20-39-28,20-53-05}.log`.
- The hook of the skeleton commit: `~/.cache/tq-done-1a29c408/commit-skeleton.log`.
- Commits with the footer `000001a29c4087f4bd73492c9fab00000000`: the skeleton `5fb9771c0` (07:47:16) and the commit that carries the last two bullets of the self-review (after 21:25). The fill itself is in five footless daemon commits of 21:17:59 to 21:18:01: `955e02b48` (this report), `f7f818a90` (`docs/status/README.md`, `docs/todo/pipeline.md`), `6532dede7` (`docs/todo/services.md`), `1e2427078` (`CHANGELOG.md`), `f01169d33` (`TODO_LIST.md`); `git log --grep` on the footer does not find them.
