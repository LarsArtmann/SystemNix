# Five-task window, the done prompt an eighth time: re-verification of the window report of 2026-12-22 07:40 and of its four re-verifications; every landing green again at HEAD and on the host; the cause of the repeat prompts read from the unit's own journal, an OOM kill of the pool before each release (2026-12-23 16:38, filled from 17:07)

**Written:** skeleton placed at 2026-12-23 16:38 CET and committed first as `4d5ba5b79` (its author date 16:45:52; the commit call returned at 16:47:47 after a hook walk of about two minutes); filled in place from 17:07 CET. The fill was to be a new commit, not an amend: in the second the lease marker went (16:47:47) the auto-commit daemon landed three commits past the skeleton (`b1fb6625a`, `949792cc2`, `61015a64b`), and an amend would have rewritten the newest of them. Each lease of this run had a deadman keyed on a nonce of its own; the second was armed again for thirty minutes at 17:06:13, the fill having taken longer than its first twenty-five. **How the fill landed:** not by this run's commit. The pre-commit hook refused that commit at 17:25:54 ("nix-import-lint is not on PATH": a report that cites a `.nix` path makes that leg run, and the commit script's PATH lacked the binary), the script's exit trap released the lease in that second, and the daemon committed the filled report, its index entry and the row pair at 17:25:55 in `0de6f13c2`, beside seven files of another session and without the footer. The lease was taken again at 17:29:24, and the commit after `0de6f13c2` that carries the footer holds this note and the finding it names (d7).
**Provenance:** queue run `000001a29c4087f4bd73492c9fab00000000`, the done prompt of the five-task window, claimed for this run at 2026-12-23 16:25:01 (journal seq 42062), one millisecond after the seventh run's lease was released (seq 42061). This session's first command ran at 16:28:09. The record read at 16:45: 2 attempts of 3 and 44 facts, no completion. The dispatch's dedup check found five reports of the same task set, so this is a verification-only pass: re-greps of their landings at HEAD, one journal read for band drift, no re-derivation. Sections a) to d) are satisfied by citation.

**The earlier reports (same window).**

- The full pass: `docs/status/2026-12-22_07-40_done-prompt-five-task-window-pi-dns-failover-drill-pma-gatus-checks-overview-vhost-pin-two-review-finding-fixes-full-status-self-review.md` (skeleton `5fb9771c0`, its close-out note `d7642fd23`).
- Fourth prompt: `docs/status/2026-12-22_21-58_window-reverification-five-task-window-pi-dns-failover-drill-pma-gatus-checks-overview-vhost-pin-two-review-finding-fixes-fourth-prompt-landings-green-at-head.md` (landed by the daemon's `635e5f8b6`, without the footer).
- Fifth prompt: `docs/status/2026-12-23_12-05_window-reverification-five-task-window-pi-dns-failover-drill-pma-gatus-checks-overview-vhost-pin-two-review-finding-fixes-fifth-prompt-landings-rechecked-at-head-and-on-the-host.md` (skeleton `f2b626c6f`, fill `60506c8f8`).
- Sixth prompt: `docs/status/2026-12-23_12-51_window-reverification-sixth-prompt-five-task-window-pi-dns-failover-drill-pma-gatus-checks-overview-vhost-pin-two-review-finding-fixes-landings-rechecked-at-head.md` (fill `e67b4023d`).
- Seventh prompt: `docs/status/2026-12-23_15-05_window-reverification-seventh-prompt-five-task-window-pi-dns-failover-drill-pma-gatus-checks-overview-vhost-pin-two-review-finding-fixes-landings-rechecked-at-head.md` (skeleton `fc59ea72e`, its correction `ab4abc0ee`).

## Scope line

**Verified here, and with what** (one read-only pass in two batches; its output is kept under `~/.cache/tq-done-20261223-r8/`, `verify.out`, `verify2.out`, `show.json` and the two scripts beside them, a cache directory outside every snapshot and archive):

- HEAD and the tree: `git rev-parse --short HEAD` read `0718c39b1` at 16:28 (a clean tree), `adc719929` at 16:35:51 and `61015a64b` at 16:52:30. The code and row reads of the first batch ran at `adc719929`; those of the second at `61015a64b`; the commits between touch none of the landed code (read: `git log` on the six files of the landings since 15:00 names two daemon commits of 16:08, `CHANGELOG.md` and `docs/agents/monitoring.md`).
- The dedup: `grep -l` of the five ids over `docs/status/` (which names the window report and the task reports; the four re-verifications were found through the index), the index rows of `docs/status/README.md` (each of the five reports: one row), `ls -t docs/status/`.
- The landings: `grep -n` and `sed -n` on the module, the runbook and the queue surfaces; `git log --grep 'Task-Queue-ID:'` for the six ids.
- The host, 16:35 and 16:52: `readlink` of the running system and of the profile, the newest `system-N-link` by number, `/etc/hosts` against the running system's copy (`cmp`), the system-health textfile with its mtime, the last line of the newest deploy log.
- The queue, 16:35 and 16:45: `tq show` of this task (all 44 facts listed), `tq facts --after 0 --type task.reprioritized` and its control (`task.dead-lettered`, 9,009 lines).
- The pool unit, 16:48 to 16:55: `journalctl -u tq-agent-pool.service` of today for the lines systemd writes at a kill and a restart (twenty-four lines read, the startup line three times), `systemctl show` of the unit's memory limits.

**NOT verified here.**

- The Gatus results of the window's checks (the database is root-only) and the PMA commit-failure gauges.
- The outcome of the parity watcher of 2026-12-14.
- What filled the pool's memory before each kill, and which process the kernel took: only systemd's lines were read, not the kernel's OOM report, and the journal window 16:18 to 16:21 was the only one read around a kill beyond the grep.
- Where the result file of a run is read, and whether the seventh run's verdict of 15:15 was ever read by anything: the mechanism in d3 is an inference from the times, named as one.
- Whether the pool's "done-preflight" (its startup line says re-fires of landed work complete without an agent run) covers a task of type status: the line was read, the code was not.
- The deploy log beyond its last line; the other reports under `docs/status/` dated 2026-* (not re-read, not annotated, none archived: the dedup rule limits a repeat to a verification-only pass).

## a) FULLY DONE

By citation, section a of the window report of 2026-12-22 07:40 and of its four re-verifications. Each landing read again at HEAD `adc719929` and `61015a64b` and on the host between 16:35 and 16:52:

| Landing                                   | Read at HEAD and on the host                                                                                                                                                                                                                                      | Verdict                      |
| ----------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------- |
| The pin in the module                     | `modules/nixos/services/overview.nix`, lines 139 and 140: `networking.hosts` set to `overview.${domain}` at the LAN address (the literal name does not occur in the file; a grep for it finds nothing, Contradictions 5)                                      | green                        |
| The pins on the host                      | `/etc/hosts` of the running system, four lines; line 4 names `overview.home.lan` beside `knowledge.home.lan`, `forgejo.home.lan` and `catalog.home.lan` at `192.168.1.150`; `cmp` with the running system's copy: the same file                            | green                        |
| The generation                            | running system `zsaf8qd9akgm…`, equal to the profile link and to the newest link by number, `system-1083-link`; `/run/current-system` dated 13:16:13                                                                                                           | green, unchanged since 13:16 |
| The collector half of the staleness check | `/var/lib/prometheus-node-exporter/textfile_collectors/system_health.prom`, written 16:51:00: `system_journal_last_entry_age_seconds 0`, `system_journal_stale 0`, `system_journal_probe_errors 0`                                                              | green                        |
| The journald-staleness runbook            | `docs/agents/monitoring.md`, line 52 (line 51 at the seventh read; another session's `93154fcb7` added lines above it at 16:08)                                                                                                                              | green, one line down         |
| The probe's launch comment in the module  | `modules/nixos/services/system-health.nix`, line 1024 ("is recomputed from the real clock on every sweep, replayed or not.")                                                                                                                                       | green                        |
| The PMA and journald-staleness row        | `[x]` on both surfaces: `TODO_LIST.md:663`, `docs/todo/services.md:133`                                                                                                                                                                                          | green                        |
| The postfix bounce-metric row             | `[x]` on both surfaces: `TODO_LIST.md:668`, `docs/todo/services.md:193`; its three split rows open: `:669` to `:671` and `:194` to `:196`                                                                                                                      | green, the split rows open   |
| The commits with the window's footers     | drill: 10 commits, `90c7a6548` to `88fae1c3c`; PMA: 5, `759782d14` to `6a117b0a8`; the pin: 6, `1e5401d01` to `4579f395e`; the first review fix: `7b2152594`, `ebc1ee9d9`; the second: `101eb385d`, `e73d40ddd`                                                   | green, the counts unchanged  |
| The two rows the fifth prompt minted      | the retag row `[ready]`: `TODO_LIST.md:837`, `docs/todo/services.md:1497`; the usage-limit requeue row `[ready]`: `TODO_LIST.md:922`, `docs/todo/upstream.md:530`                                                                                               | green, both open              |
| The index                                 | each of the five earlier reports has one entry in `docs/status/README.md` (counted 16:35)                                                                                                                                                                       | green                        |
| The CHANGELOG words of the two pins       | at HEAD, lines 22 and 24 (21 and 23 at the seventh read; `11d83b95e` added a line above them at 16:08): "live on evo-x2 since generation 1080, deployed at 17:24"                                                                                               | green, two lines down        |

No red landing. No deploy since the one that ended at 13:30:44 (the newest log under `/var/log/systemnix-deploys/` is still `2026-12-23_12-52-53.log`), so the host did not move under the landings this time.

## b) PARTIALLY DONE

By citation, section b of the window report. Still open at 16:52:

1. **The drill**: `[blocked:user]` on both surfaces (`TODO_LIST.md:499`, `docs/todo/services.md:22`), its question row too (`TODO_LIST.md:836`, `docs/todo/services.md:1496`). Unchanged since 2026-12-14.
2. **The pin's read row**: `[blocked:deploy]` in the library alone (`docs/todo/services.md:1494`), although two generations, 1082 and 1083, have run with both pins in `/etc/hosts`. The row that retags it is `[ready]` on both surfaces and open.
3. **The three split rows of the postfix tick** (the weekly relay canary, the Pocket ID SMTP failure signal, the bounce triage): open on both surfaces.
4. **The fourth prompt's report stays footer-invisible** (`635e5f8b6`): the class is owned by `TODO_LIST.md:65`, open.

## c) NOT STARTED

By citation, section c of the window report. This pass ticked nothing and archived nothing, and wrote three things: this report, its entry in the index of `docs/status/`, and one row pair for the finding of d1 (Harvest log). `CHANGELOG.md` was read at HEAD: its two status words of 2026-12-22 stand, and nothing of this pass is a user-visible change. `FEATURES.md`, `AGENTS.md`, `README.md` and `ROADMAP.md` were not edited: nothing of this pass is a feature, a new rule for sessions or a routed idea. The lesson of d1 belongs in `AGENTS.md` when the row's fix lands; it was not written there now (the session's clock, and a format run on that file is its own risk, AGENTS.md "A formatter step that is red over the whole tree").

## d) TOTALLY FUCKED UP

By citation, section d of the window report (d1 to d7) and of the seventh report. What this run adds, from the unit's own journal and the task's record:

1. **Every release of this task today followed an OOM kill of the pool, by three to five minutes.** `journalctl -u tq-agent-pool.service` of 2026-12-23 holds the same systemd lines three times: "The kernel OOM killer killed some processes in this unit", "Main process exited, code=killed, status=9/KILL", "Failed with result 'oom-kill'", "Scheduled restart job", at 12:31:50, 14:40:01 and 16:20:41 (a first OOM line each time five to nine minutes before the kill: 12:26:44, 14:31:03, 16:12:19). The unit started again at 12:33:00, 14:40:32 and 16:21:11 (`NRestarts` 2 at 16:55). The leases of the runs in flight were released as `lease-expiry` at 12:36:15, 14:45:01 and 16:25:01, which is 3 min 15 s, 4 min 29 s and 3 min 50 s after each restart, and each release re-claimed the task in the same millisecond (seq 41969 and 41970, 42023 and 42024, 42061 and 42062). The unit is bounded at `MemoryMax` 8 GiB and `MemorySwapMax` 4 GiB; of the unit that lived 14:40:32 to 16:20:41 systemd wrote "8G memory peak, 3.9G memory swap peak".
2. **Three complete reporting runs were ended by those kills, and each earned a new prompt.** The fifth run (claimed 12:01:15, its fill `60506c8f8`), the sixth (claimed 12:36:15, its fill `e67b4023d`) and the seventh (claimed 14:45:01, its correction `ab4abc0ee` at 15:56). Each lease was live in the minute of its kill: the lease of this record is five minutes long (my own: renewed 16:45:01, expiring 16:50:01), so the last heartbeat of the seventh run's lease was about 16:20:01, forty seconds before the kernel killed its pool. The run that follows is told nothing of that: the release carries `effect: unknown`.
3. **The seventh run's early verdict closed nothing.** It wrote its verdict at 15:15, ten minutes after its first command, as the sixth report's e2 asked; its task was released at 16:25:01 all the same. The reader of a run's result file is the pool process that started the run (an inference: not read in the code), and that process was killed at 16:20:41. A verdict written early is no protection against a kill of the pool.
4. **The record after 34 hours: 44 facts, no completion.** One enqueued, 22 claims (this run's the 22nd), 16 requeued, 2 failed, 3 released; 2 attempts of 3, since a release costs no attempt (three observations now). The stored `lastError` is still the usage limit of the 05:30:50 requeue.
5. **Six reports now cover this five-task window** (07:40, 21:58, 12:05, 12:51, 15:05 and this one). Each counts as a live report for the cadence gate and each owes an archive pass.
6. **Noticed in passing, not this window's:** the deploy that switched 1083 is still the newest, and it ended at 13:30:44 with exit 3, "NEW smoke failures vs the previous run's baseline", naming `cvagent scan`.
7. **The fill of this report landed without the footer, by this run's own hand** (the seventh report's d6, again from inside a run): the hook refused this run's commit at 17:25:54 for a binary missing from the script's PATH, the script's exit trap released the lease in that second, and the daemon swept four files of this run with seven of another session (`0de6f13c2`, 17:25:55). The lease was taken again at 17:29:24; the commit after it that carries the footer holds the correction (the Written note).

## e) WHAT WE SHOULD IMPROVE

1. **The repeat dispatch** (the finding the dedup rule asks for). An eighth prompt for five tasks whose last change is now a day and a half old. The seventh report blamed a lease that ends without a completion and asked for the pool's reason; the reason is in d1 and was in the journal all along, in systemd's lines and not in tq's: three OOM kills of the pool unit, each ending the run in flight. The row that owns the class is new this pass (Harvest log); the neighbours are open: "Raise the tq agent-pool lease (or add mid-run renewal / a done-prompt-class lease) so a >45-min dispatch outlives its claim" (`TODO_LIST.md:2009`; a longer lease would not have saved these runs, whose sessions died with their pool), "Done-prompt verdict-loss ordering" (`:3852`), "Freeze-#28 cross-check: tq-agent-pool memcg OOM kills vs the guard's sacrifice-unit choice" (`:240`).
2. **A lease that ends is read from the unit, in both directions of time.** The seventh report read tq's application lines in the minute of each release and found none (its e6); the lines that explain a release sit three to five minutes BEFORE it and are systemd's. A pool that restarts kills nothing on purpose, and it waits out the lease of the run its predecessor had; so the record says `lease-expiry` where the truth is `pool killed`. A restarted pool that finds a lease older than its own start could release it with that reason instead.
3. **One killed child stops the pool and every run in it.** systemd's default after an OOM kill inside a unit is to stop the unit: at 16:20:41 it killed the main process itself ("Killing process 950750 (tq) with signal SIGKILL") after the kernel had taken some process of the cgroup, and with it every agent run. `OOMPolicy=continue` on the unit would let the pool outlive a killed child; the verify gate already runs in a scope of its own since generation 1079 for the same reason (AGENTS.md, the pool's gate bullet). Which process the kernel took in each kill was not read (scope line); that read is the first step of the new row.
4. **The verdict's timing (the seventh report's e2) is settled in one direction.** A verdict written right after the report commit did not close the seventh run's task: the reader died. The half of `TODO_LIST.md:3852` that would have held is its second, a pool that completes a task on a footer-bearing report commit without a result file.
5. **A status run of this kind should be minutes, not an hour.** Three runs spent 35 to 100 minutes each on a re-verification whose reads take eight. The lease and the commit shape that made this run's first commit land whole are the fleet convention with one change: the marker before the first write, one deadman per commit keyed on a nonce of that lease, a real `bash` script for the commit so its exit trap releases the marker when the commit returns (the first lease of this run lived exactly as long as its commit: the daemon landed its held batch in the second the marker went, 16:47:47). The seventh report's e7 asked for that shape; this run is its first use.
6. **The dedup check finds a repeat through the index, not through the ids** (the sixth report's e3 and the seventh's e3, met a third time): the id grep over `docs/status/` named the window report and the task reports alone; the four re-verifications were found through the rows of `docs/status/README.md`.
7. **A "last attempt" read from `attempts` is not a forecast** (the seventh report's e4): after a third release the record still reads 2 of 3.
8. **A commit script must not give the lease away on a refusal.** The exit trap that releases the marker when the commit returns is right for a commit that lands and wrong for one the hook refuses: the daemon sweeps in the next second (d7, and the seventh report's d6). Keep the marker on a non-zero rc, or take it again in the same command; and a report that cites a `.nix` path makes the hook's import-lint leg run, so the script's PATH names that binary's store path (`nix build --no-link --print-out-paths .#nix-import-lint`).

## f) Up to 50 next things

The 24 of the earlier reports stand, unchanged: the 22 of the window report and the two the fifth prompt minted (`TODO_LIST.md:837`, `:922`).

New, minted (one pair): "tq agent pool: an OOM kill of the pool unit ends every run in it, and each comes back as a repeat prompt" (`TODO_LIST.md`, right after the usage-limit row; `docs/todo/services.md`, at its end).

Not minted, by the dedup rule: the lease (`TODO_LIST.md:2009`), the verdict ordering (`:3852`), the memcg OOM cross-check (`:240`), the report policy for repeats (`:1124`), the watermark and the retirement of a repeat (`:4034`, `:1211`), the nonce of the lease marker (`:1293`), the hook's durations (`:2243`), the gate's budget (`:1290`), the harvest cap (`:4197`), the deploy-pending retag (`:1892`).

## g) Questions I cannot answer myself

None new. The three of the window report stand as blocked rows, unanswered since 2026-12-22: "mail-relay: is outbound mail meant to work today" (`TODO_LIST.md:835`, `docs/todo/services.md:1495`), "rpi3-dns .53 failover drill: keep the forced legs, or close the row" (`:836`, `:1496`) and "Queue intake rule: do sub-asks carried out of a row at its tick count as minted rows" (`:1295`). That third one is met by this pass as written: one row minted, none closed, because no row of this window was found done.

## h) BAND DRIFT

**None recorded**, read fresh at 16:35:51: `tq facts --after 0 --type task.reprioritized` prints `(0 facts)` for the whole journal; the control of the same command with `--type task.dead-lettered` prints 9,009 lines, as at 12:07, 13:04 and 15:07. No move of this window needs an explanation, and the journal holds no fact type that could record one (the window report, section h).

## Contradictions found

1. **"The pool's journal is silent where the leases of this task end" (the seventh report, scope line and e6) holds for tq's lines and not for the unit's.** systemd's lines of the same `journalctl -u` read name the OOM kill and the restart three to five minutes before each release (d1).
2. **"This run wrote its verdict at 15:15" (the seventh report, its index entry) did not close the task.** The release came at 16:25:01, after the pool that would have read the file was killed (d3).
3. **"This is the task's last attempt" (the sixth report, d2; already contradicted by the seventh) stands contradicted a second time:** after a third release the record reads 2 attempts of 3 at this run's claim.
4. **Five line numbers of the seventh report moved by one or two** (`docs/agents/monitoring.md` 51 to 52; `CHANGELOG.md` 21 and 23 to 22 and 24), by another session's two commits of 16:08. The rows the sixth and seventh reports cite in `TODO_LIST.md` and the two libraries held their lines for every one this pass read by number (499, 663, 668 to 671, 835 to 837, 922, 1295, 1494 to 1497, 530 read; 65 and the others not).
5. **A grep for the pinned name in the module finds nothing** (`overview.home.lan` is `overview.${domain}` in `overview.nix:140`): the landing is green, and a reader who trusts that grep reads it red.

## Harvest log

- **MINTED:** one pair. Queue: `- [ ] [ready] **tq agent pool: an OOM kill of the pool unit ends every run in it, and each comes back as a repeat prompt**` (inserted after `TODO_LIST.md:922`, the usage-limit row of the same task); library: the same title in `docs/todo/services.md` (appended). No existing row names the kill of the pool as the cause of the releases: `TODO_LIST.md:2009` asks for a longer lease, `:3852` for the verdict's order, `:240` for the memcg OOM kills of an older boot.
- **TICKED:** nothing. No row of this window was found done and unticked.
- **DEDUP, not minted:** the candidates of section f.
- **LIVING DOCS:** `docs/status/README.md` carries the index entry of this report. `CHANGELOG.md`, `AGENTS.md`, `README.md`, `ROADMAP.md`, `FEATURES.md` and `docs/DOMAIN_LANGUAGE.md` not edited.
- **ARCHIVED:** nothing. The five earlier reports of the window hold open owner questions and are cited by rows; the other reports were not read (scope line).

## Self-review

- **Read in passing and followed up:** three landings came back empty from the first grep (the pin in the module, the runbook line, the textfile): the first two were my patterns (a literal name the module builds from `domain`; a capital J in "Journald Stale"), the third a wrong directory, and all three were read again by line and by the module's own `textfileDir`.
- **A trap of the last two runs, met and avoided:** the usage-limit row (`TODO_LIST.md:922`) matches none of its own keywords in a grep, because the queue copy is long; it was read by number.
- **The cause was in the journal for three runs.** The sixth and seventh reports read the pool's application lines in the minute of each release. This run read the unit's lines of the whole day with systemd's words, and found three kills.
- **Stupid that we do anyway:** an eighth reporting run for five tasks whose last change is a day and a half old, and a sixth report in a corpus that is archived by hand.
- **Did I lie?** No reading is rounded up. The Gatus rows, the PMA gauges, the parity watcher, the kernel's OOM reports, the reader of the result file, the done-preflight's scope and the other reports are named as unread or as inference. The counts of the task's record are quoted from `tq show` (16:45).
- **Scope creep:** one row pair beyond the report and its index entry, inside the close-the-loop rule of the prompt.
- **Split brains:** none found. The drill's two rows and the three question rows sit on both surfaces with one wording; the pin's read row keeps its split (library only) until the retag row's run heals it.

## Evidence

- The reads of 16:35 to 16:55: `~/.cache/tq-done-20261223-r8/verify.out` and `verify2.out` (the scripts `verify.sh` and `verify2.sh` beside them).
- The task's record: `show.json` (16:45) in the same directory; the three releases and the claims that follow them are its rows of seq 41969 and 41970, 42023 and 42024, 42061 and 42062.
- The journal: the reprioritized read and its control are in `verify.out`; the pool unit's kill and restart lines and its memory limits are in `verify2.out`.
- The commits of this run: `commit.sh`, `msg-skel.txt` and `commit-skeleton.log` in the same directory; the skeleton is `4d5ba5b79`, and the fill is the commit after it that carries the footer.
- Commits with the footer `000001a29c4087f4bd73492c9fab00000000`: `5fb9771c0`, `d7642fd23`, `f2b626c6f`, `60506c8f8`, `e67b4023d`, `fc59ea72e`, `ab4abc0ee`, `4d5ba5b79` and the fill of this report.
