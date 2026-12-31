# Five-task window, the done prompt a fifth time: re-verification of the window report of 2026-12-22 07:40 and of the fourth prompt's re-verification of 21:58, every landing read again at HEAD and on the host, band drift none recorded, two rows minted (2026-12-23 12:05)

**Written:** skeleton placed at 2026-12-23 12:05 CET on `5b13ea5ec` and committed at 12:10:37 as `f2b626c6f` (a first attempt was refused by the commit-msg hook at 12:07:34: its subject had 82 characters against the house limit of 72); filled in place from 12:14 CET. The file keeps the time of its skeleton.
**Provenance:** queue run `000001a29c4087f4bd73492c9fab00000000`, the done prompt of the five-task window, claimed for this run at 2026-12-23 12:01:15 (journal seq 41957). The dispatch's dedup check found two reports of the same task set, so this is a verification-only pass: re-greps of their landings at HEAD, one journal read for band drift, no re-derivation. Sections a) to d) are satisfied by citation.

**The earlier reports (same window).**

- `docs/status/2026-12-22_07-40_done-prompt-five-task-window-pi-dns-failover-drill-pma-gatus-checks-overview-vhost-pin-two-review-finding-fixes-full-status-self-review.md`: the full pass (skeleton `5fb9771c0` at 07:47:16, filled at 20:53, its close-out note `d7642fd23`, landed 21:34:24).
- `docs/status/2026-12-22_21-58_window-reverification-five-task-window-pi-dns-failover-drill-pma-gatus-checks-overview-vhost-pin-two-review-finding-fixes-fourth-prompt-landings-green-at-head.md`: the fourth prompt's re-verification, landed by the auto-commit daemon's `635e5f8b6` (22:04:58) without the task's footer.

## Scope line

**Verified here, and with what** (one read-only pass, its output kept under `~/.cache/tq-done-1a29c408-r4/`):

- HEAD and the tree: `git rev-parse --short HEAD` (`5b13ea5ec` at 12:07, `f2b626c6f` after the skeleton commit; no path outside this report and its rows modified).
- The dedup: `grep -l <id> docs/status/*.md` for the five ids of the window.
- The landings in the tree: `git show HEAD:<file>`, `git grep -n <fragment> HEAD -- TODO_LIST.md docs/todo`, `git log --grep 'Task-Queue-ID: …'`, `git log -S'<title>' -- TODO_LIST.md`.
- The host at 12:07: `readlink /run/current-system`, the profile link, the newest `system-N-link` by number, `/etc/hosts` against the running system's copy, the collector's textfile, the last line of each deploy log under `/var/log/systemnix-deploys/`.
- The queue: `tq show 000001a29c4087f4bd73492c9fab00000000` (12:03), `tq facts --after 0 --type task.reprioritized` and its control (12:07).
- The hook: the logs of the two skeleton commit attempts.

**NOT verified here.**

- The Gatus results of the three checks of the window (the database is root-only; `journalctl -u gatus` since 09:07 holds four lines and none names them).
- The PMA commit-failure gauges (not read again).
- The outcome of the parity watcher of 2026-12-14.
- Which gate refused the deploy attempt of 07:53 on 2026-12-23 (code 12 after 1086 s), and how the two deploys that ended with code 3 on 2026-12-22 (17:24 and 21:56) ended: their logs were not opened.
- The load of the box during the two hook walks.
- The other reports under `docs/status/` dated 2026-*: not re-read and not annotated in this pass (the dedup rule limits a repeat to a verification-only pass).
- Why the third and the fourth run of this task were recorded `task.failed`: their classes are read, the gate or closeout line that set them is not.

## a) FULLY DONE

By citation, section a of the window report of 2026-12-22 07:40 (four landings) and its re-verification of 21:58. Each landing read again at HEAD `f2b626c6f` and on the host at 12:07:

| Landing                                              | Read at HEAD and at 12:07                                                                                                                                                                                                                                           | Verdict                    |
| ---------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------- |
| The pin in the module                                | `modules/nixos/services/overview.nix`, lines 139 and 140                                                                                                                                                                                                            | green                      |
| The pin on the host                                  | `/etc/hosts`, four lines, names `overview.home.lan` and `knowledge.home.lan`; the same file as the running system's                                                                                                                                                 | green                      |
| The generation                                       | running system `914c491jg…`, equal to the profile link and to the newest link by number, `system-1082-link`                                                                                                                                                         | green, moved from 1080     |
| The collector half of the staleness check            | textfile: `system_journal_last_entry_age_seconds 0`, `system_journal_stale 0`; its state file written at 12:06                                                                                                                                                      | green                      |
| The PMA and journald-staleness row                   | `[x]` on both surfaces, `TODO_LIST.md:663`, `docs/todo/services.md:133`                                                                                                                                                                                             | green                      |
| The postfix bounce-metric row                        | `[x]` on both surfaces, `TODO_LIST.md:668`, `docs/todo/services.md:193`; its three split rows open: `TODO_LIST.md:669`, `:670`, `:671` and `docs/todo/services.md:194`, `:195`, `:196`                                                                              | green, the split rows open |
| The journald-staleness runbook                       | `docs/agents/monitoring.md`, line 51; the launch comment of `modules/nixos/services/system-health.nix` above `JOURNAL_STATE`                                                                                                                                        | green                      |
| The five rows of the window report                   | each on both surfaces: `TODO_LIST.md:921` with `docs/todo/upstream.md:529`; `:1292` with `docs/todo/pipeline.md:1391`; `:835` and `:836` with `docs/todo/services.md:1495` and `:1496`; `:1293` with `docs/todo/pipeline.md:1392`                                   | green, all open            |
| The CHANGELOG words of the two pins                  | "live on evo-x2 since generation 1080, deployed at 17:24" twice; no hosts-pin line says "next deploy"                                                                                                                                                               | green                      |
| The rows that own the classes of the earlier reports | footer gap `TODO_LIST.md:65`, hoist `:834`, preflight churn `:901`, gate budget `:1288`, verdict JSON `:1289`, batch close-out check `:1290`, `scripts/tq-commit.sh` `:1291`, per-leg logs `:2241`, verdict-loss `:3850`, done-signal `:1159`, journal boots `:242` | green, all open            |
| The commits with the task's footer                   | `5fb9771c0`, `d7642fd23`, and the skeleton of this report, `f2b626c6f`                                                                                                                                                                                              | green                      |

The window report cites these rows by line (`:1281` to `:1284`, `:831`, `:2232`, `:895`); they sit seven to nine lines higher today, moved by other sessions' rows. A title is the stable reference.

## b) PARTIALLY DONE

By citation, section b of the window report. Still open at 12:12:

1. **The drill**: `[blocked:user]` on both surfaces (`TODO_LIST.md:499`, `docs/todo/services.md:22`), its question row too (`TODO_LIST.md:836`, `docs/todo/services.md:1496`). Unchanged since 2026-12-14.
2. **The pin's read row**: `[blocked:deploy]` in the library (`docs/todo/services.md:1494`) and absent from the queue, two generations after its blocker cleared. The re-verification of 21:58 named the split; nothing moved since. A done prompt may only tick or append, so this pass mints the row that does the retag (f1, the harvest log).
3. **The fourth prompt's report is footer-invisible**: `git log --grep` on the task's footer does not find it (it landed by the daemon's `635e5f8b6`). The class is owned by "Close the re-fire protocol step-4 footer gap" (`TODO_LIST.md:65`).

## c) NOT STARTED

By citation, section c of the window report. This pass ticked nothing, archived nothing, and edited no living doc other than `TODO_LIST.md` and two libraries. `CHANGELOG.md` was read: its two status words of 2026-12-22 stand. `FEATURES.md` was grepped for five names and paths of the window: 0 hits, as on 2026-12-22, so there is no row to add. `AGENTS.md`, `README.md` and `ROADMAP.md` were not edited: nothing of this pass is a user-visible change, and its one rule (the subject length of a commit) is already on record there.

## d) TOTALLY FUCKED UP

By citation, section d of the window report (d1 to d7). What this pass adds, from the task's own record (`tq show`: 38 facts since 2026-12-22 06:36:44, 19 claims, 16 requeues, 2 failed):

1. **The task carries two reports and was still open this morning.** Its third run (claimed 2026-12-22 20:49:31) wrote the window report and its close-out note (`d7642fd23`) and is recorded `task.failed`, class `environment`, at 21:55:23. Its fourth run (claimed 21:55:56) wrote the re-verification of 21:58 and is recorded `task.failed`, class `transient`, at 22:17:00. Neither recorded a completion.
2. **Seven claims followed the fourth run before this one.** Five between 22:39:48 and 23:08:51, each requeued within a second by the preflight (uncommitted changes of other sessions in this tree). Then two runs that died at their first request on the five-hour usage limit of the provider: 23:26:07 (requeued 23:27:17, "rate limited (retry after 6h0m0s)", the error naming a reset at 2026-12-23 08:02:23) and 05:30:13 (requeued 05:30:50, the error naming 13:02:34). The second began 2 h 32 min before the reset the first error named, failed the same way, and the reset moved by five hours. From the fourth report (21:58) to this claim (12:01:15) the task waited 14 h 03 min. This run began before the 13:02:34 the second error named and was not refused. Queued (f2).
3. **The corpus grows with every repeat prompt.** Three reports now cover this five-task window (07:40, 21:58 and this one), as nine cover the window of 2026-11-30 to 12-12. The cadence gate counts each as a live report, and each owes an archive pass later.

## e) WHAT WE SHOULD IMPROVE

1. **The repeat dispatch** (the finding the dedup rule asks for). Its causes are d1 and d2: a run that ends in `task.failed` after its report is written, and a requeue that ends before the provider's own reset. The first is owned by two rows ("Done-prompt verdict-loss ordering", `TODO_LIST.md:3850`; "Done-signal semantics once the dedup preflight ships", `:1159`); the second is new (f2). This run records a verdict right after its first commit with content and again at its end, so that a third death cannot cost a sixth dispatch.
2. **A repeat prompt should end as an addendum, not as a new report.** The dispatch asks a same-window hit for a new file under `docs/status/`. One dated line at the end of the earlier report would carry the same verdict without feeding the cadence gate (d3). That is a change to the prompt of the queue, the owner's to rule on; it is not a row, because the done-signal row (`:1159`) asks the same question from the other side.
3. **A done prompt cannot retag.** The pin's read row sat unharvestable through three reporting runs; the row minted now (f1) is the workaround. The rule (tick or append only) stays right for rows a run has not read. "Blocked on a deploy generation that has switched" is the one case a prompt could be allowed to retag, with the generation named in the row.
4. **The hook walk of a docs-only commit, measured twice under a transient user unit:** 68 s to the commit-msg refusal (12:06:16 to 12:07:34) and 101 s to the commit (12:08:56 to 12:10:37), gitleaks on the index included. The per-leg logs row (`TODO_LIST.md:2241`) has its quiet-box data point; the 10 min 15 s of 2026-12-22 07:47 is the loaded one.
5. **My own miss:** a subject of 82 characters. The limit is on record (AGENTS.md, the 77-character subject of 2026-12-14). The commit script of this run checks its message file for the footer; it should check the length of the first line in the same place.

## f) Up to 50 next things

The 22 of the window report stand, unchanged. Two are new:

1. Retag the pin's read row and take its three reads: generation 1082 runs with the pin. [NEW, a row in `TODO_LIST.md` and `docs/todo/services.md`]
2. Requeue a usage-limit failure until the reset time the error names, not for a flat six hours. [NEW, a row in `TODO_LIST.md` and `docs/todo/upstream.md`]

## g) Questions I cannot answer myself

None new. The three of the window report stand as blocked rows (`TODO_LIST.md:835`, `:836`, `:1293`), unanswered since 2026-12-22.

## h) BAND DRIFT

**None recorded**, read fresh at 12:07: `tq facts --after 0 --type task.reprioritized` prints `(0 facts)` for the whole journal; the control of the same command with `--type task.dead-lettered` prints 618 facts (9,009 lines). No move of this window needs an explanation, and the journal holds no fact type that could record one (the window report, section h).

## Contradictions found

1. **The queue copy of the PMA row.** The window report says it "is no longer found by its title" at 20:53 on 2026-12-22. At HEAD it is `TODO_LIST.md:663`, ticked, and `git log -S'<title>' -- TODO_LIST.md` names no commit after 2026-09-19 that changed how often the title occurs, so no commit removed it. The reading of 20:53 was of a working copy another session was pruning, or of another string; which of the two is not known. The row is closed on both surfaces.
2. **The generation.** The re-verification of 21:58 read `system-1080-link`; 1082 runs now, and the pins stayed in `/etc/hosts`. A move, not a fault.

## Harvest log

- **MINTED, two rows, each on both surfaces:** "Knowledge Graph hosts pin: its read row still waits on a deploy that happened; retag it and do its three reads" (`TODO_LIST.md` and `docs/todo/services.md`, beside the blocked row it names); "go-taskqueue: a run that dies on a usage limit is requeued for six hours, not until the reset time the error names" (`TODO_LIST.md` and `docs/todo/upstream.md`, beside the preflight-cost row of 2026-12-22).
- **TICKED:** nothing. No row of this window was found done and unticked: the drill, the pin's read row and the three split rows of the postfix tick are open by their own state.
- **DEDUP, not minted:** the repeat dispatch after a written report (`TODO_LIST.md:3850`, `:1159`), the footless landing of the fourth report (`:65`), the dirty-tree preflight (`:901`), the clock of a done prompt (`:1288`), the per-leg logs (`:2241`), and the 21:58 report's ask to name the earlier report in a repeat prompt (the done-signal row asks the same thing).
- **LIVING DOCS:** `docs/status/README.md` carries the index row of this report. `CHANGELOG.md`, `AGENTS.md`, `README.md`, `ROADMAP.md`, `FEATURES.md` not edited.
- **ARCHIVED:** nothing. The four task reports of the window hold open owner questions and are cited by rows.

## Self-review

- **Forgotten, then caught:** the first deadman of this run (armed at 12:06:09 for the skeleton, 40 minutes) would have removed the lease of the fill at 12:46:09 while a hook walked. It was stopped before the lease of the fill was taken, and a second one armed at 12:13:46.
- **Stupid that we do anyway:** a fifth reporting run for five tasks whose last change is two days old, and a third report in a corpus that is archived by hand.
- **Did I lie?** No reading is rounded up: the Gatus rows, the PMA gauges, the deploy logs of the day and the other reports are named as unread. The two classes of the two failed runs are quoted from the record; what set them is not claimed.
- **Scope creep:** two rows beyond the verification the dispatch asks for, both evidence-backed and both the only writes outside this report and its index row.
- **Split brains:** none found. The drill's two rows and the three question rows sit on both surfaces with one wording; the pin's read row keeps its split (library only) until the new row's run heals it.

## Evidence

- The reads of 12:07 and 12:09: `~/.cache/tq-done-1a29c408-r4/verify.out` and `verify2.out` (scripts `verify.sh`, `verify2.sh` beside them), a cache directory outside every snapshot and archive.
- The task's record: `show-self.json` (12:03), decoded in `facts-self.tsv`; the two usage-limit reasons are its rows of seq 41807 and 41880 (their error lines were read from that file in the session, not kept apart).
- The journal: `reprio-all.txt` (`(0 facts)`) and `dl-all.txt` (9,009 lines).
- The hook: `commit-skeleton.log` (refused, subject length) and `commit-skeleton2.log` (committed 12:10:37).
- Commits with the footer `000001a29c4087f4bd73492c9fab00000000`: the skeleton `f2b626c6f`; the fill, its index row and the two rows follow in a commit of their own.
