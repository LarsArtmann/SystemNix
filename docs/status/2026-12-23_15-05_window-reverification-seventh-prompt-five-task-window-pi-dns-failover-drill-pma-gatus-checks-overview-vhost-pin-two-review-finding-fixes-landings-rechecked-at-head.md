# Five-task window, the done prompt a seventh time: re-verification of the window report of 2026-12-22 07:40 and of its re-verifications of 21:58, 12:05 and 12:51; every landing green again at HEAD and on the host, which moved to generation 1083; band drift none recorded, no row minted (2026-12-23 15:05, filled from 15:28)

**Written:** skeleton placed at 2026-12-23 15:05 CET and committed first as `fc59ea72e` (its author date 15:05:06; it landed between 15:07:19 and 15:07:39, a hook walk of about two and a half minutes); filled in place from 15:28 CET. The fill did not amend the skeleton: this run's own deadman removed the lease marker at 15:41:42, seconds after the fill took it, and the auto-commit daemon committed the filled report and its index entry at 15:42:05 in `a8bbaec62`, beside the changed script of another session and without the footer; the commit of this run then died on the moved HEAD. The correction of this note and of the Evidence section, with the finding, is the commit after `fc59ea72e` that carries the footer (d6, e7).
**Provenance:** queue run `000001a29c4087f4bd73492c9fab00000000`, the done prompt of the five-task window, claimed for this run at 2026-12-23 14:45:01 (journal seq 42024) in the same millisecond in which the sixth run's lease was released (seq 42023). This session's first command ran at 14:49:52. The record reads 2 attempts of 3, as at the sixth run's claim. The dispatch's dedup check found four reports of the same task set, so this is a verification-only pass: re-greps of their landings at HEAD, one journal read for band drift, no re-derivation. Sections a) to d) are satisfied by citation.

**The earlier reports (same window).**

- The full pass: `docs/status/2026-12-22_07-40_done-prompt-five-task-window-pi-dns-failover-drill-pma-gatus-checks-overview-vhost-pin-two-review-finding-fixes-full-status-self-review.md` (skeleton `5fb9771c0`, its close-out note `d7642fd23`).
- Fourth prompt: `docs/status/2026-12-22_21-58_window-reverification-five-task-window-pi-dns-failover-drill-pma-gatus-checks-overview-vhost-pin-two-review-finding-fixes-fourth-prompt-landings-green-at-head.md` (landed by the auto-commit daemon's `635e5f8b6` without the footer).
- Fifth prompt: `docs/status/2026-12-23_12-05_window-reverification-five-task-window-pi-dns-failover-drill-pma-gatus-checks-overview-vhost-pin-two-review-finding-fixes-fifth-prompt-landings-rechecked-at-head-and-on-the-host.md` (skeleton `f2b626c6f`, fill `60506c8f8`).
- Sixth prompt: `docs/status/2026-12-23_12-51_window-reverification-sixth-prompt-five-task-window-pi-dns-failover-drill-pma-gatus-checks-overview-vhost-pin-two-review-finding-fixes-landings-rechecked-at-head.md` (fill `e67b4023d`).

## Scope line

**Verified here, and with what** (one read-only pass; its output is kept under `~/.cache/tq-done-20261223-r7/`, `verify.out` to `verify4.out` and `show.json`, the scripts beside them):

- HEAD and the tree: `git rev-parse --short HEAD` read `5812859c4` at 15:07, with one path staged (this skeleton) and nothing else modified, and `fc59ea72e` from 15:15. The code and row reads ran on a tree whose only difference from `fc59ea72e` is this file.
- The dedup: `grep -l` of the five ids over `docs/status/`, the index rows of `docs/status/README.md` (each of the four reports: one row, its link resolved), `ls -t docs/status/`, and `git log --grep` on this task's footer.
- The landings: `git grep -n` and `grep -n` on the module, the runbook and the queue surfaces; `git log --grep 'Task-Queue-ID:'` for the six ids.
- The host, 15:07: `readlink` of the running system and of the profile, the newest `system-N-link` by number, the mtimes of the links 1081 to 1083 and of `/run/current-system`, `/etc/hosts` against the running system's copy (`cmp`), the collector's textfile with its mtime, the last line of the five newest deploy logs and the summary of the one that switched 1083.
- The queue, 15:07 and 15:18: `tq show` of this task (all 42 facts listed), `tq facts --after 0 --type task.reprioritized` and its control (`task.dead-lettered`, 9,009 lines).

**NOT verified here.**

- The Gatus results of the window's checks (the database is root-only) and the PMA commit-failure gauges.
- The outcome of the parity watcher of 2026-12-14.
- Why the sixth run's lease was released at 14:45:01: `journalctl -u tq-agent-pool.service` holds no line in the minute of that release nor in the minute of the fifth run's (12:36); an empty read is no evidence, and nothing else was read.
- Which run wrote the task's stored `lastError` (d3).
- The deploy logs beyond their last lines, and the log of the deploy that switched 1083 beyond its two generation lines and its summary: its five failed checks are named by one line ("cvagent scan" as the new failure); the other four were not read.
- The other reports under `docs/status/` dated 2026-*: not re-read, not annotated, none archived (the dedup rule limits a repeat to a verification-only pass).

## a) FULLY DONE

By citation, section a of the window report of 2026-12-22 07:40 and of its three re-verifications. Each landing read again at HEAD `fc59ea72e` and on the host between 15:07 and 15:21:

| Landing                                   | Read at HEAD and on the host                                                                                                                                                                                                    | Verdict                               |
| ----------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------- |
| The pin in the module                     | `modules/nixos/services/overview.nix`, lines 139 and 140                                                                                                                                                                        | green                                 |
| The pins on the host                      | `/etc/hosts` of the running system, four lines; line 4 names `overview.home.lan` beside `knowledge.home.lan`, `forgejo.home.lan` and `catalog.home.lan` at `192.168.1.150`; `cmp` with the running system's copy: the same file | green                                 |
| The generation                            | running system `zsaf8qd9akgm…`, equal to the profile link and to the newest link by number, `system-1083-link`                                                                                                                  | green, moved from 1082                |
| The collector half of the staleness check | the textfile of the system-health collector, written 15:06:50: `system_journal_last_entry_age_seconds 0`, `system_journal_stale 0`, `system_journal_probe_errors 0`                                                             | green                                 |
| The journald-staleness runbook            | `docs/agents/monitoring.md`, line 51                                                                                                                                                                                            | green                                 |
| The probe's launch comment in the module  | `modules/nixos/services/system-health.nix`, line 1024 ("is recomputed from the real clock on every sweep, replayed or not.")                                                                                                    | green                                 |
| The PMA and journald-staleness row        | `[x]` on both surfaces: `TODO_LIST.md:663`, `docs/todo/services.md:133`                                                                                                                                                         | green                                 |
| The postfix bounce-metric row             | `[x]` on both surfaces: `TODO_LIST.md:668`, `docs/todo/services.md:193`; its three split rows open: `:669` to `:671` and `:194` to `:196`                                                                                       | green, the split rows open            |
| The commits with the window's footers     | drill: 10 commits, `90c7a6548` to `88fae1c3c`; PMA: 5, `759782d14` to `6a117b0a8`; the pin: 6, `1e5401d01` to `4579f395e`; the first review fix: `7b2152594`, `ebc1ee9d9`; the second: `101eb385d`, `e73d40ddd`                 | green, the counts of the sixth report |
| The two rows the fifth prompt minted      | the retag row `[ready]`: `TODO_LIST.md:837`, `docs/todo/services.md:1497`; the usage-limit requeue row `[ready]`: `TODO_LIST.md:922`, `docs/todo/upstream.md:530`                                                               | green, both open                      |
| The sixth run's fill commit               | `e67b4023d` carries this task's footer                                                                                                                                                                                          | green                                 |
| The index                                 | each of the four earlier reports has one entry in `docs/status/README.md` whose link resolves (counted 15:07)                                                                                                                   | green                                 |
| The CHANGELOG words of the two pins       | at HEAD, lines 21 and 23: "live on evo-x2 since generation 1080, deployed at 17:24"                                                                                                                                             | green                                 |

No red landing. The host moved under the landings of the window and they held: the deploy attempt that began at 12:52:53 switched generation 1083 at 13:16:13 (its profile link is dated 13:16:32, and its log reports the boot entry anchored), and `/etc/hosts` of that system carries both pins.

## b) PARTIALLY DONE

By citation, section b of the window report. Still open at 15:21:

1. **The drill**: `[blocked:user]` on both surfaces (`TODO_LIST.md:499`, `docs/todo/services.md:22`), its question row too (`TODO_LIST.md:836`, `docs/todo/services.md:1496`). Unchanged since 2026-12-14.
2. **The pin's read row**: `[blocked:deploy]` in the library alone (`docs/todo/services.md:1494`), although two generations, 1082 and 1083, have run with both pins in `/etc/hosts`. The row that retags it is `[ready]` on both surfaces and open.
3. **The three split rows of the postfix tick** (the weekly relay canary, the Pocket ID SMTP failure signal, the bounce triage): open on both surfaces.
4. **The fourth prompt's report stays footer-invisible**: the footer grep on this task lists six commits and `635e5f8b6` is not among them; the class is owned by `TODO_LIST.md:65`, open.

## c) NOT STARTED

By citation, section c of the window report. This pass ticked nothing, appended nothing, archived nothing and edited no living doc other than the index of `docs/status/`: `TODO_LIST.md` was not opened for writing (every candidate of section f is an open row). `CHANGELOG.md` was read at HEAD: its two status words of 2026-12-22 stand. `FEATURES.md`, `AGENTS.md`, `README.md` and `ROADMAP.md` were not edited: nothing of this pass is a user-visible change or a new rule.

## d) TOTALLY FUCKED UP

By citation, section d of the window report (d1 to d7). What this run adds, from the task's own record (`tq show`, 15:07 and 15:18):

1. **The sixth run landed everything, and its lease was released all the same.** Its fill commit `e67b4023d` carries its report, its index entry and the corrected link of the fifth report; its committer date is 14:17:18. The lease was released at 14:45:01 (seq 42023), 28 minutes later, and this run was claimed in the same millisecond (seq 42024). The record holds no completion.
2. **The record after 32 hours: 42 facts, no completion.** One enqueued, 20 claims before this one (16 requeued, 2 failed, 2 released) and the claim of this run. Two runs, the fifth and the sixth, wrote a complete report and lost their lease.
3. **The stored error of the task reads as a usage limit that ended a run.** Its `lastError` reads "rate limited (retry after 6h0m0s)" and names a reset time of 13:02:34, and `notBefore` is 11:31:33. The journal holds no requeue and no failure of this task since the requeue of 05:30:50, and no fact of the sixth run but its claim and its release. The text is not the sixth run's work ending: that run wrote and committed its report between 12:51 and 14:17. Which run wrote it is not read.
4. **Five reports now cover this five-task window** (07:40, 21:58, 12:05, 12:51 and this one). Each counts as a live report for the cadence gate and each owes an archive pass.
5. **Noticed in passing, not this window's:** the deploy that switched 1083 ended at 13:30:44 with exit 3, "NEW smoke failures vs the previous run's baseline", naming `cvagent scan`; its post-deploy battery reads PASS 240, FAIL 5, SKIP 3, WARN 18.
6. **The fill of this report landed without the footer, by this run's own hand.** The deadman armed at 15:01:40 (40 minutes, before the skeleton commit) fired at 15:41:42 and removed the lease marker the fill had taken seconds before; it knows the task id and nothing of the run (the journal of the unit `tq-deadman-1a29c408-r7-1549.service` and the mtime of `.tq/`, both 15:41:42). The daemon committed the fill at 15:42:05 (`a8bbaec62`, three files, one of another session), and the `git commit` of this run failed with `cannot lock ref 'HEAD'` because master had moved twice under its hook walk. The skeleton `fc59ea72e` is the only commit of this run before the correction.

## e) WHAT WE SHOULD IMPROVE

1. **The repeat dispatch** (the finding the dedup rule asks for). A seventh prompt for five tasks whose last change is a day and a half old. The cause is d1 again: a run whose report is complete ends without a recorded completion, and only a verdict at exit closes the task. The class is owned by open rows, so nothing is minted: "Done-prompt verdict-loss ordering" (`TODO_LIST.md:3852`; it asks for the verdict right after the report commit lands, which this run did), "Done-signal semantics once the dedup preflight ships" (`:1161`), "Closeout-verdict channel reliability" (`:3677`), "tq: watermark done-prompt windows by the max completed_at they cover" (`:4034`), "Give the re-fire protocol a retirement clause" (`:1211`), "Give a queue run's verify gate and closeout a budget of their own" (`:1290`).
2. **A verdict written against a skeleton closes a task on a bare report if the run dies after it.** This run wrote its verdict at 15:15, ten minutes after its first command and eight after its skeleton commit began, as the sixth run did at 13:11. Had the run died between 15:15 and the fill, the queue would have completed the task on a skeleton. The verdict has no word for "committed, not finished". That is a change to the queue, the owner's; the row that owns the verdict's timing is `TODO_LIST.md:3852`, and this trade belongs in its text. Not minted.
3. **The dedup check finds a repeat through the index, not through the ids** (the sixth report's e3, met once more): the id grep over `docs/status/*.md` names the window report and the task reports alone; the three re-verifications were found through the rows of `docs/status/README.md`. A run that stops at the id grep reads a repeat as a full pass.
4. **A "last attempt" read from `attempts` is not a forecast.** The sixth report's d2 called the sixth run the task's last attempt; after that run's release the record still reads 2 of 3, so a release costs no attempt (one observation; the requeue and the failure paths were not read).
5. **Deploy-pending words age with every switch of another session.** `CHANGELOG.md` at HEAD carries "in tree, live at the next deploy" on line 53 (Hydra) and line 56 (the Knowledge Graph Gatus page), and generation 1083 switched at 13:16. Whether it carried them was not read; the row that owns the class is "CHANGELOG deploy-pending mass retag" (`TODO_LIST.md:1892`), open.
6. **The pool's journal is silent where the leases of this task end** (two windows read, no line). A release that re-claims a task in the same millisecond should leave one line naming its reason.
7. **A deadman outlives the commit it was armed for.** The marker is found by the task id alone, so a deadman armed for one commit removes the lease of the next (the sixth report's e4, here from inside one run: 40 minutes covered the walk of the skeleton and ended inside the fill's). Arm one per commit and stop its timer when that commit lands, or key the marker on a nonce of its run; the row is `TODO_LIST.md:1293` (the lease shape as one command), open. And a commit made in the main tree cannot survive a hook walk of minutes while other sessions commit every two to five minutes: build it in a detached worktree and move master with `git update-ref` against the expected old value, as this correction was.

## f) Up to 50 next things

The 24 of the earlier reports stand, unchanged: the 22 of the window report and the two the fifth prompt minted (`TODO_LIST.md:837`, `:922`).

New: none. Every candidate of this pass is an open row (section e): the verdict's timing (`TODO_LIST.md:3852`), the watermark and the retirement of a repeat (`:4034`, `:1211`), the report policy for repeats (`:1124`), the nonce of the lease marker (`:1293`), the hook's durations (`:2243`), the gate's budget (`:1290`), the harvest cap (`:4197`), the deploy-pending retag (`:1892`).

## g) Questions I cannot answer myself

None new. The three of the window report stand as blocked rows, unanswered since 2026-12-22: "mail-relay: is outbound mail meant to work today" (`TODO_LIST.md:835`, `docs/todo/services.md:1495`), "rpi3-dns .53 failover drill: keep the forced legs, or close the row" (`:836`, `:1496`) and "Queue intake rule: do sub-asks carried out of a row at its tick count as minted rows" (`:1295`).

## h) BAND DRIFT

**None recorded**, read fresh at 15:07:38: `tq facts --after 0 --type task.reprioritized` prints `(0 facts)` for the whole journal; the control of the same command with `--type task.dead-lettered` prints 9,009 lines, as at 12:07 and at 13:04. No move of this window needs an explanation, and the journal holds no fact type that could record one (the window report, section h).

## Contradictions found

1. **"This is the task's last attempt" (the sixth report, d2) did not hold.** After that run's lease was released the record still reads 2 attempts of 3 at this run's claim (15:07 and 15:18).
2. **The generation moved under the sixth report's last read.** It read `system-1082-link` at 13:11, while the deploy attempt of 12:52:53 was in its battery. That attempt switched 1083 at 13:16:13, five minutes after the read. Its landing "green, unchanged" was true at its read and is superseded by this one; the landings hold on 1083.
3. **The two dates of `e67b4023d` are 81 minutes apart** (author 12:56:13, committer 14:17:18): the time between that run's skeleton and its amend, not a hook walk. The sixth report's e5 measured its skeleton's walk (3 min 50 s) before the amend; a reader who applies e5 to the amended commit reads a walk that never happened.
4. **The lines the sixth report cites have not moved.** Each of the 21 lines of `TODO_LIST.md` it names that this pass read by number (65, 499, 663, 668 to 671, 835 to 837, 922, 1124, 1161, 1211, 1293, 1295, 2243, 3677, 3852, 4034, 4197) holds the row it names. Not a fault: recorded so that the next pass can skip that re-read.

## Harvest log

- **MINTED:** nothing. No item of this pass is new against the open rows (sections e and f).
- **TICKED:** nothing. No row of this window was found done and unticked: the drill, the pin's read row and the three split rows are open by their own state.
- **DEDUP, not minted:** the repeat dispatch after a complete report (`TODO_LIST.md:3852`, `:1161`, `:3677`, `:4034`, `:1211`, `:1290`), the report policy for repeats (`:1124`), the footless landing of the fourth report (`:65`), the nonce of the lease marker (`:1293`), the hook's durations (`:2243`), the harvest cap (`:4197`), the deploy-pending retag (`:1892`).
- **LIVING DOCS:** `docs/status/README.md` carries the index entry of this report. `CHANGELOG.md`, `AGENTS.md`, `README.md`, `ROADMAP.md` and `FEATURES.md` not edited.
- **ARCHIVED:** nothing. The four earlier reports of the window hold open owner questions and are cited by rows; the other reports were not read (scope line).

## Self-review

- **Forgotten, then caught:** the keyword grep of the first read matched no word of the queue copy of the usage-limit row, so `TODO_LIST.md:922` was missing from that read; the line the sixth report cites was read by number and holds that row. A context grep over the long lines of `CHANGELOG.md` printed nothing; the three lines were read by number instead.
- **Read in passing and followed up:** the generation (1083 at 15:07, where the sixth report had read 1082), then which deploy switched it (the mtimes of the three profile links and of `/run/current-system`, and two lines of that deploy's log).
- **Self-inflicted, read from the system's own record:** the deadman. The first reading of the failed commit blamed the daemon for committing under a lease; the journal of the unit and the mtime of `.tq/` (15:41:42) named the deadman. The lease held for every second it existed.
- **A committed report said an amend that never happened.** The text the daemon committed at 15:42:05 claimed the skeleton was amended; this correction replaces that sentence and the Evidence bullet. The first text is in `a8bbaec62` and stays readable there.
- **An empty read that is no evidence:** the pool's journal in two windows (scope line). It is reported as unread, not as silent by design.
- **Stupid that we do anyway:** a seventh reporting run for five tasks whose last change is a day and a half old, and a fifth report in a corpus that is archived by hand.
- **Did I lie?** No reading is rounded up. The Gatus rows, the PMA gauges, the cause of the sixth run's release, the writer of the stored error, the four other failed checks of the 13:30 battery and the other reports are named as unread. The counts of the task's record are quoted from `tq show`.
- **Scope creep:** none beyond the index entry of this report. `TODO_LIST.md` and every other living doc untouched.
- **Split brains:** none found. The drill's two rows and the three question rows sit on both surfaces with one wording; the pin's read row keeps its split (library only) until the retag row's run heals it.

## Evidence

- The reads of 15:07 to 15:23: `~/.cache/tq-done-20261223-r7/verify.out` to `verify4.out` (scripts `verify.sh` beside them; the later three were typed reads), a cache directory outside every snapshot and archive.
- The task's record: `show.json` (15:18) in the same directory; the two releases and the claims are its rows of seq 41969, 41970, 42023 and 42024.
- The journal: the reprioritized read and its control are at the end of `verify.out`.
- The hook: `commit-skeleton.log` in the same directory.
- Commits with the footer `000001a29c4087f4bd73492c9fab00000000`: `5fb9771c0`, `d7642fd23`, `f2b626c6f`, `60506c8f8`, `e67b4023d`, `fc59ea72e` (the skeleton of this report) and the commit that carries this correction, the newest the footer names. The filled report of 15:28 and its index entry landed by the daemon's `a8bbaec62`, without the footer.
