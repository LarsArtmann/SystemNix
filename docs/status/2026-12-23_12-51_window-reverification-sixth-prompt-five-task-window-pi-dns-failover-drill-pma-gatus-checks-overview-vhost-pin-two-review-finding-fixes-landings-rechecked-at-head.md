# Five-task window, the done prompt a sixth time: re-verification of the window report of 2026-12-22 07:40, of the re-verifications of 21:58 and of 2026-12-23 12:05, landings read again at HEAD, band drift read fresh, no row minted (2026-12-23 12:51)

**Written:** skeleton placed at 2026-12-23 12:51 CET on `60506c8f8` and committed first (its author date 12:56:13 is the start of the hook walk; the commit landed at about 13:00:04) as `e25bce5f8`; filled in place from 13:26 CET, landed about 14:00. The skeleton commit was amended for the fill (the hash `e25bce5f8` is on no branch now; the commit that carries this report is the newest the task's footer names). The file keeps the time of its skeleton.
**Provenance:** queue run `000001a29c4087f4bd73492c9fab00000000`, the done prompt of the five-task window, claimed for this run at 2026-12-23 12:36:15 (journal seq 41970), in the same millisecond in which the fifth run's lease was released (seq 41969). The task's record reads 2 attempts of 3. The dispatch's dedup check found three reports of the same task set, so this is a verification-only pass: re-greps of their landings at HEAD, one journal read for band drift, no re-derivation. Sections a) to d) are satisfied by citation.

**The earlier reports (same window).**

- `docs/status/2026-12-22_07-40_done-prompt-five-task-window-pi-dns-failover-drill-pma-gatus-checks-overview-vhost-pin-two-review-finding-fixes-full-status-self-review.md`: the full pass (skeleton `5fb9771c0`, its close-out note `d7642fd23`).
- `docs/status/2026-12-22_21-58_window-reverification-five-task-window-pi-dns-failover-drill-pma-gatus-checks-overview-vhost-pin-two-review-finding-fixes-fourth-prompt-landings-green-at-head.md`: the fourth prompt's re-verification, landed by the auto-commit daemon's `635e5f8b6` without the task's footer.
- `docs/status/2026-12-23_12-05_window-reverification-five-task-window-pi-dns-failover-drill-pma-gatus-checks-overview-vhost-pin-two-review-finding-fixes-fifth-prompt-landings-rechecked-at-head-and-on-the-host.md`: the fifth prompt's re-verification (skeleton `f2b626c6f`, fill `60506c8f8` with the report, its index entry and two rows).

## Scope line

**Verified here, and with what** (one read-only pass; its output is kept under `~/.cache/tq-done-20261223/`, `verify.out`, `verify2.out`, `verify3b.out`, with the three scripts beside them):

- HEAD and the tree: `git rev-parse --short HEAD` (`60506c8f8` at 12:39, `e25bce5f8` after the skeleton commit). The reads ran on the working tree. At 13:04 other sessions held uncommitted edits of `AGENTS.md`, `CHANGELOG.md`, `FEATURES.md`, `docs/agents/nix-flakes.md`, `docs/services/hydra.md`, `docs/services/lg-tv.md`, `docs/todo/pipeline.md` and `scripts/verify-lock-float.sh`, and one untracked report; `TODO_LIST.md`, `docs/todo/services.md`, `docs/todo/upstream.md` and `docs/status/README.md` were unmodified, so their working lines are HEAD's. `docs/todo/pipeline.md`, `CHANGELOG.md` and `FEATURES.md` were read at HEAD (`git grep … HEAD`, `git show HEAD:<file>`).
- The dedup: `grep -l <id>` over `docs/status/*.md` and `docs/status/README.md` for the five ids of the window, the index of `docs/status/README.md`, `ls -t docs/status/*.md`, and `git log --grep` on this task's own footer.
- The landings: `git grep -n <fragment> HEAD -- TODO_LIST.md docs/todo`, `grep -n` on the module and the runbook, `git log --grep 'Task-Queue-ID: …'` for the six ids (the five of the window and this task's).
- The host, 13:04 to 13:11: `readlink` of the running system and of the profile, the newest `system-N-link` by number, `/etc/hosts` against the running system's copy (`cmp`), the collector's textfile with its mtime, and the last line of the four newest deploy logs under `/var/log/systemnix-deploys/`.
- The queue: `tq show 000001a29c4087f4bd73492c9fab00000000` (12:45 and 13:04), `tq facts --after 0 --type task.reprioritized` and its control (13:04).
- The hook: the log of the skeleton commit, `commit-skeleton.log`.

**NOT verified here.**

- The Gatus results of the window's checks (the database is root-only; not read).
- The PMA commit-failure gauges.
- The outcome of the parity watcher of 2026-12-14.
- The deploy logs, beyond each last line: which gate refused the attempt of 07:53 on 2026-12-23 (code 12 after 1086 s), and how the two deploys of 2026-12-22 that ended with code 3 ended. The attempt of 12:52:53 on 2026-12-23 (another session's) was in its battery, at its section 20, at 13:11; its outcome is not known to this report.
- Why the fifth run went silent: its process, its provider stream and the executor's own log were not read. The record shows the release of its lease and nothing else.
- The other reports under `docs/status/` dated 2026-*: not re-read, not annotated, none archived (the dedup rule limits a repeat to a verification-only pass).
- `FEATURES.md` in the working tree (another session's uncommitted edits): read at HEAD only.

## a) FULLY DONE

By citation, section a of the window report of 2026-12-22 07:40 (four landings) and of its two re-verifications. Each landing read again at HEAD `e25bce5f8` and on the host between 13:04 and 13:11:

| Landing                                   | Read at HEAD and on the host                                                                                                                                                                                                          | Verdict                                              |
| ----------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------- |
| The pin in the module                     | `modules/nixos/services/overview.nix`, lines 139 and 140 (`networking.hosts = lib.optionalAttrs (options ? networking.local.lanIP)`, `"overview.${domain}"`)                                                                          | green                                                |
| The pins on the host                      | `/etc/hosts`, four lines; line 4: `192.168.1.150 overview.home.lan knowledge.home.lan forgejo.home.lan catalog.home.lan`; `cmp` with the running system's copy: the same file                                                         | green                                                |
| The generation                            | running system `914c491jgnmm…`, equal to the profile link and to the newest link by number, `system-1082-link` (13:11)                                                                                                                | green, unchanged since the fifth run's read at 12:07 |
| The collector half of the staleness check | `/var/lib/prometheus-node-exporter/textfile_collectors/system_health.prom`, written 13:10:53: `system_journal_last_entry_age_seconds 0`, `system_journal_stale 0`, `system_journal_probe_errors 0`                                    | green                                                |
| The journald-staleness runbook            | `docs/agents/monitoring.md`, line 51 ("`Journald Stale` check: the journal watches itself (2026-12-20; live on evo-x2)")                                                                                                              | green                                                |
| The probe's launch comment in the module  | `modules/nixos/services/system-health.nix`: the comment above `journal_tail_probe &` (lines 1018 to 1031) ends "at most the rest of its 60 s. The verdict is recomputed from the real clock on every sweep, replayed or not."         | green                                                |
| The PMA and journald-staleness row        | `[x]` on both surfaces: `TODO_LIST.md:663`, `docs/todo/services.md:133`                                                                                                                                                               | green                                                |
| The postfix bounce-metric row             | `[x]` on both surfaces: `TODO_LIST.md:668`, `docs/todo/services.md:193`; its three split rows open: `TODO_LIST.md:669`, `:670`, `:671` and `docs/todo/services.md:194`, `:195`, `:196`                                                | green, the split rows open                           |
| The commits with the window's footers     | drill: 10 commits, `90c7a6548` to `88fae1c3c` (2026-12-12 to 12-14); PMA: 5, `759782d14` to `6a117b0a8`; the pin: 6, `1e5401d01` to `4579f395e`; the first review fix: `7b2152594`, `ebc1ee9d9`; the second: `101eb385d`, `e73d40ddd` | green                                                |
| The two rows the fifth prompt minted      | the retag row `[ready]` on both surfaces, `TODO_LIST.md:837` and `docs/todo/services.md:1497`; the usage-limit requeue row `[ready]` on both, `TODO_LIST.md:922` and `docs/todo/upstream.md:530`                                      | green, both open                                     |
| The fifth run's fill commit               | `60506c8f8` carries the task's footer (`git log --grep` lists it)                                                                                                                                                                     | green                                                |
| The commits with this task's footer       | `5fb9771c0`, `d7642fd23`, `f2b626c6f`, `60506c8f8`, and the skeleton of this report, `e25bce5f8`                                                                                                                                      | green                                                |
| The index entry of the fifth report       | `docs/status/README.md`, its first entry; its link named a file that does not exist and is corrected in this pass (Contradictions, 5)                                                                                                 | green after the correction                           |
| The CHANGELOG words of the two pins       | at HEAD: two lines "live on evo-x2 since generation 1080, deployed at 17:24"; no hosts-pin line says "next deploy"                                                                                                                    | green                                                |

The window report cites its rows by line; a title is the stable reference (the line numbers moved by the rows later sessions added).

## b) PARTIALLY DONE

By citation, section b of the window report. Still open at 13:08:

1. **The drill**: `[blocked:user]` on both surfaces (`TODO_LIST.md:499`, `docs/todo/services.md:22`), its question row too (`TODO_LIST.md:836`, `docs/todo/services.md:1496`). Unchanged since 2026-12-14.
2. **The pin's read row**: `[blocked:deploy]` in the library (`docs/todo/services.md:1494`) with no queue copy, although generation 1082 runs with both pins in `/etc/hosts`. The row that retags it has been `[ready]` on both surfaces since the fifth run's fill (`TODO_LIST.md:837`, `docs/todo/services.md:1497`) and is open.
3. **The three split rows of the postfix tick** (the weekly relay canary, the Pocket ID SMTP failure signal, the bounce triage): open on both surfaces.
4. **The fourth prompt's report stays footer-invisible**: the footer grep on this task lists five commits and `635e5f8b6` is not among them. The class is owned by "Close the re-fire protocol step-4 footer gap" (`TODO_LIST.md:65`), open.

## c) NOT STARTED

By citation, section c of the window report. This pass ticked nothing, appended nothing, archived nothing and edited no living doc other than the index of `docs/status/`: `TODO_LIST.md` was not opened for writing (every candidate of section f is an open row already). `CHANGELOG.md` was read at HEAD: its two status words of 2026-12-22 stand. `FEATURES.md` was read at HEAD: no row names the staleness check, the bounce metric or the hosts pins (four lines match the search words by chance: the CrowdSec, PMA and offline-banner rows and one history line), as on 2026-12-22, so there is no row to add; another session holds uncommitted edits of the file. `AGENTS.md`, `README.md` and `ROADMAP.md` were not edited: nothing of this pass is a user-visible change or a new rule.

## d) TOTALLY FUCKED UP

By citation, section d of the window report (d1 to d7). What this run adds, from the task's own record (`tq show` at 13:04: 40 facts since 2026-12-22 06:36:44, which are 20 claims, 16 requeues, 2 failed, 1 released and 1 enqueued; attempts 2 of 3):

1. **The fifth run landed everything and lost its lease all the same.** Its fill commit `60506c8f8` carries its report, its index entry and two rows with the task's footer. Its lease was released at 12:36:15 (seq 41969) and this run was claimed in the same millisecond (seq 41970). The record holds no completion and no verdict of it. Why it went silent is not known (not read).
2. **This is the task's last attempt.** A third run that ends without a verdict puts the task in the dead-letter queue with four reports of its window on disk. This run wrote its verdict at 13:11, before its fill, and writes it again at its end.
3. **The cost of the task so far.** Of its 20 claims before this one, 16 were requeued at the dirty-tree preflight or on the provider's limits, and 2 failed after their reports were written (one on a verify gate that also failed at the pre-attempt revision, one on a run that could not start). From its first claim (2026-12-22 06:36:44) to this one (2026-12-23 12:36:15) lie 30 hours.
4. **The corpus grows with every repeat prompt.** Four reports now cover this five-task window (07:40, 21:58, 12:05 and this one). Each counts as a live report for the cadence gate and each owes an archive pass later.

## e) WHAT WE SHOULD IMPROVE

1. **The repeat dispatch** (the finding the dedup rule asks for). Today's cause is d1: a run whose report, index entry and rows are complete loses its lease, and the task is claimed again at once, because only a verdict at exit closes it. The class is owned by open rows, so nothing is minted: "Done-prompt verdict-loss ordering" (`TODO_LIST.md:3852`), "Done-signal semantics once the dedup preflight ships" (`:1161`), "Closeout-verdict channel reliability" (`:3677`), "tq: watermark done-prompt windows by the max completed_at they cover" (`:4034`), "Give the re-fire protocol a retirement clause" (`:1211`).
2. **A repeat prompt should end as an addendum, not as a new report.** The fifth report left this without a row. At HEAD a blocked row asks it in so many words, "Encode the repeat-dispatch report policy for verification-only queue repeats" (`TODO_LIST.md:1124`); it waits on the owner's answer, and this pass is the fourth report it would have saved.
3. **The dispatch's dedup check finds a repeat by the completed task ids, and the reports of a repeat carry none.** The grep of the five ids over `docs/status/*.md` names two files (the re-verification of 2026-12-14 18:25 and the window report of 07:40). The re-verifications of 21:58 and 12:05 cite the window by file name; they were found here through the index and the newest file names. A run that stops at the id grep reads a fourth dispatch as a full pass. The check should also read the index of `docs/status/README.md`. That is a change to the prompt of the queue, the owner's; the watermark row (`:4034`) would make it moot, so it is not a row.
4. **The deadman of an earlier run can remove the lease of a later one.** The lease marker carries the task id, and each run's deadman removes the marker when it finds that id. The fifth run armed a second deadman at 12:13:46 for a duration its report does not name; this run's marker of 12:51:57 carries the same id and stood at 13:14, when only this run's timer was left (due at 13:36:57). The holder line should carry a nonce of its run and the deadman should look for that. This belongs in the row that will script the shape, "scripts/tq-commit.sh: one command for a footer-last commit under the daemon-pause lease" (`TODO_LIST.md:1293`).
5. **A commit's author date is the start of its hook walk, not its landing.** The skeleton is dated 12:56:13 and landed at about 13:00:04: the pre-commit walk took 3 min 50 s for one docs file, against 101 s measured by the fifth run at 12:08, while another session's deploy battery ran (its log starts 12:52:53). A duration read from two commit dates is wrong by one walk; the per-leg logs row (`TODO_LIST.md:2243`) would give the real figures.
6. **A report's index link is not checked by the hook.** The fifth report's entry linked `./window-reverification-five-task-….md`, a name without its date prefix that exists nowhere, through one commit that passed the hook's link check. A link is proven by resolving it once after the commit, as this pass did for the three entries of this window.

## f) Up to 50 next things

The 24 of the earlier reports stand, unchanged: the 22 of the window report and the two the fifth prompt minted, which are rows now (`TODO_LIST.md:837`, `:922`).

New: none. Every candidate of this pass is an open row: the verdict after the fill commit (`TODO_LIST.md:3852`), the addendum instead of a report (`:1124`), the watermark and the retirement of a repeat (`:4034`, `:1211`), the nonce in the lease marker (`:1293`), the hook's durations (`:2243`), journal access for a dispatched shell (`:3899`), the harvest cap (`:4197`). A reworded copy of any of them would be a fresh paid dispatch of work that is queued.

## g) Questions I cannot answer myself

None new. The three of the window report stand as blocked rows, unanswered since 2026-12-22: "mail-relay: is outbound mail meant to work today" (`TODO_LIST.md:835`), "rpi3-dns .53 failover drill: keep the forced legs, or close the row" (`:836`) and "Queue intake rule: do sub-asks carried out of a row at its tick count as minted rows" (`:1295`).

## h) BAND DRIFT

**None recorded**, read fresh at 13:04:05: `tq facts --after 0 --type task.reprioritized` prints `(0 facts)` for the whole journal; the control of the same command with `--type task.dead-lettered` prints 9,009 lines, as at 12:07 and at 20:53 the day before. No move of this window needs an explanation, and the journal holds no fact type that could record one (the window report, section h).

## Contradictions found

1. **The line of the intake-rule question.** The fifth report places it at `TODO_LIST.md:1293` (sections a and g). At HEAD it is `:1295`, and `:1293` is the `scripts/tq-commit.sh` row. A move, not a fault: the fifth run's own fill added one row at `:837` and one at `:922`, two lines above it, after its report was written.
2. **The lines of the probe's launch comment.** The window report cites lines 1018 to 1026 of `modules/nixos/services/system-health.nix`; the block runs to line 1031 at HEAD (the file's last change is the daemon's `10b8a4b47` of 2026-12-22 07:05). The sentence the review finding corrected is there; the citation is short by five lines.
3. **The fifth report's index link did not resolve.** Its entry in `docs/status/README.md` linked a file name without the date prefix; no file of that name exists under `docs/status/`. Corrected in this pass: the link now names `2026-12-23_12-05_window-reverification-…md`, the file that exists. The fifth report's own words ("`docs/status/README.md` carries the index row of this report") were true of the entry and false of its link.
4. **A "17 minutes after its last commit" reading of the fifth run is too long.** Its fill commit is dated 12:18:23, which is the start of its hook walk; the commit landed some minutes later, and the lease release of 12:36:15 came less than 18 minutes after that. How much less is not read.
5. **No red landing, and one state to know:** at this run's claim the tree was clean (the preflight requires it); at 13:04 nine paths were modified or untracked by other sessions, so the next claim of any task is refused until they commit.

## Harvest log

- **MINTED:** nothing. No item of this pass is new against the open rows (sections e and f).
- **TICKED:** nothing. No row of this window was found done and unticked: the drill, the pin's read row and the three split rows are open by their own state.
- **DEDUP, not minted:** the repeat dispatch after a complete report (`TODO_LIST.md:3852`, `:1161`, `:3677`, `:4034`, `:1211`), the addendum instead of a new report (`:1124`), the footless landing of the fourth report (`:65`), the nonce of the lease marker (`:1293`), the hook's durations (`:2243`), the harvest cap (`:4197`).
- **LIVING DOCS:** `docs/status/README.md` carries the index entry of this report, and the link of the fifth report's entry is corrected. `CHANGELOG.md`, `AGENTS.md`, `README.md`, `ROADMAP.md`, `FEATURES.md` not edited (no user-visible change; `CHANGELOG.md`, `AGENTS.md` and `FEATURES.md` also carry another session's uncommitted edits).
- **ARCHIVED:** nothing. The four task reports of the window hold open owner questions and are cited by rows; the other reports were not read (scope line).

## Self-review

- **Forgotten, then caught:** a sentence that blamed a four-minute post-commit hook for the gap between the skeleton's date and the return of its command. The commit log's birth time (12:56:13.165) is the same second as the commit's author date: the command started then, the pre-commit walk took the time, and git dates a commit before its hook runs. Section e5 says what is true.
- **Read in passing and followed up:** the index link of the fifth report. A grep for its file name in the index found nothing; the entry existed and its link was wrong.
- **A near loss, caught in the output:** the script that moves master to the amended commit restores this report's working copy from HEAD, and its first run stopped on a typo before the move; the restore ran anyway, against a HEAD that was still the skeleton, and the filled report in the working tree was the skeleton for three minutes. The filled text was in the worktree's commit, and the corrected script restored it from there. A restore from HEAD belongs after the step that moves HEAD, behind an exit.
- **Why the fill was committed in a detached worktree:** the index of `docs/status/` carried another session's uncommitted entry, and the hook re-stages every staged path from the working tree (its whitespace pass and its formatter each `git add` the file), so a staged path cannot be committed without the other session's lines. The commit was built at the skeleton, master was moved with `git update-ref` against the expected old value, and the index entry of this report was merged back into the working file above theirs.
- **Stupid that we do anyway:** a sixth reporting run for five tasks whose last change is a day old, and a fourth report in a corpus that is archived by hand.
- **Did I lie?** No reading is rounded up. The Gatus rows, the PMA gauges, the deploy logs, the fifth run's cause of silence and the other reports are named as unread. The counts of the task's record are quoted from `tq show`.
- **Scope creep:** one link repaired in the index of `docs/status/`, reported here. `TODO_LIST.md` and every other living doc untouched.
- **Split brains:** none found. The drill's two rows and the three question rows sit on both surfaces with one wording; the pin's read row keeps its split (library only) until the retag row's run heals it.

## Evidence

- The reads of 13:04, 13:08 and 13:14: `~/.cache/tq-done-20261223/verify.out`, `verify2.out`, `verify3.out`, `verify3b.out` (scripts `verify.sh`, `verify2.sh`, `verify3.sh` beside them), a cache directory outside every snapshot and archive.
- The task's record: `show.json` (12:45) and `show2.json` (13:04) in the same directory; the release and the two claims are its rows of seq 41969 and 41970.
- The journal: the reprioritized read and its control are at the end of `verify.out`.
- The hook: `commit-skeleton.log` (21 lines, gitleaks on the staged tree passed).
- Commits with the footer `000001a29c4087f4bd73492c9fab00000000`: `5fb9771c0`, `d7642fd23`, `f2b626c6f`, `60506c8f8`, and this report: its skeleton `e25bce5f8` was amended (it is on no branch now); the commit that carries this report is the newest the footer names.
