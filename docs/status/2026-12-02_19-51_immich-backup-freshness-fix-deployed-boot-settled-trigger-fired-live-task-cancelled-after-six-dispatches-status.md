# immich backup freshness: fix deployed and fired live after a boot, the task ended cancelled after six paid dispatches

**Clock:** 2026-12-02 19:51 CET (read for the file name and this header). **Session:** the fix task `000001a22f95ae1f5ab094a49be000000000`, incident "Gatus health check failing: Infrastructure/Backup Freshness: immich" (first seen 2026-12-01 04:10 CET). **This session's paid turns:** 2026-12-01 19:41 (cut), 2026-12-02 04:23, 05:14 (cut), 07:05, and this close-out. **The fix itself** (`ea3fed97e`) was landed by an earlier run of the same task; this session verified it, re-fired proof for it, and cleared the queue's verify gate twice.

## Scope line

**Verified here, first-hand (commands run in this session, times CET):**

- Live probes at 15:36 to 15:45 on 2026-12-02 at HEAD `664c44539`: the `backup="immich"` lines of `/var/lib/prometheus-node-exporter/textfile_collectors/backups.prom` with the file's mtime; `journalctl -u immich-db-backup.service -u immich-db-backup.timer --since '2026-12-02 07:00'` and the timer unit's own journal for 13:40 to 14:10 (`-- No entries --`); `journalctl --list-boots`; `busctl get-property … immich_2ddb_2dbackup_2etimer org.freedesktop.systemd1.Timer LastTriggerUSec|NextElapseUSecRealtime`; `grep -E '^OnBootSec|^OnCalendar|^Persistent|^Randomized' /etc/systemd/system/immich-db-backup.timer`; `readlink /run/current-system`, `readlink /nix/var/nix/profiles/system{,-1039-link}`; `ls -l --time-style` of the profile links; `grep -o 'deploy exited code=…'` and `'New profile generation: …'` over `/var/log/systemnix-deploys/2026-12-02_*.log`; `journalctl -b -2 --since '2026-12-02 07:50' --until '2026-12-02 08:05'` for the switch markers; `journalctl -u gatus --since '2026-12-02 00:00' | grep 'Backup Freshness: immich'`; `ls -d` of the two healed store paths; the queue rows named below (`grep -n`).
- The queue's own record of the task: `TQ_DB=/mnt/pool/services/tq/tq.db tq show 000001a22f95ae1f5ab094a49be000000000`, read-only, at 04:27, 05:15, 07:07 and 15:37.
- The verify gate's failures: `/home/lars/.local/state/tq/logs/000001a22f95ae1f5ab094a49be000000000.verify-failure.log` (04:42) and my own `nix flake check --no-build --keep-going` at `1c1e47d8b` (05:23 to 06:32, log `~/.cache/immich-freshness/flake-check-keepgoing.log`).
- `checks.x86_64-linux.doc-counts` rc 0 at `d3f754507`; `checks.x86_64-linux.signoz-query-lint` and `flake-input-pin-audit-selftest` built rc 0 at `e3485f6a5` (07:11), all three in frozen worktrees.

**NOT verified here, and why:**

- The whole `nix flake check --no-build` is not proven green at any rev: the one full walk took 69 minutes under load and found one failing check, which was then healed; nothing re-walked the gate after the heal. The gate itself did not deliver a verdict either: its 07:35 run was killed by the gate's deadline (queue fact, "gate slow").
- The report is written at HEAD `ff494b600`; every probe ran at `664c44539`, four hours earlier. Nothing was re-probed between 15:45 and 19:51 (the session was resumed at 19:51 to write this).
- The cause of the two reboots at 14:28:53 and 14:39:07 was not investigated (not this task's).
- Why a restarted timer with `OnBootSec=10min` did not elapse at the 07:58:03 switch was not traced to systemd's source; the report states the observation only.
- Who cancelled the task at 14:57:44 was not read (the cancel fact's reason was not printed).
- The sibling deploy rows (miniflux, crush-daily, btrbk catch-up) were not read back on the live timers.
- `docs/services/immich.md` was not re-read for this report; whether its backup bullet still describes the pre-deploy state is open.

**Pinned revs:** probes and row reads at `664c44539`; report written at `ff494b600`. The harvest edits of this report (the report, three queue files, the record) are uncommitted at report time.

## Headline

The reported error is fixed at every layer that matters: the alert is green since the 2026-12-02 01:00 run, the boot-settled trigger is in tree, deployed, and fired live for the first time on this host at 14:51:46 (10 minutes after the 14:41:43 boot), writing `immich-20261202-145146.sql`. What went wrong is everything around the fix: the queue spent six paid dispatches on a task whose work was done at the first one, the verify gate was red for four unrelated reasons in a row, two of my four turns were cut by the 30-minute run budget, and the task ended `cancelled` instead of completed. One expectation in the deploy rows is refuted by today's evidence: the trigger does not fire at a switch.

## a) FULLY DONE

- **Fix in tree** (earlier run of the task, 2026-12-01 06:31): `modules/nixos/services/immich.nix` carries `OnBootSec = "10min"` on `immich-db-backup.timer` next to `Persistent=true`, self-pinned by an in-module assertion on the rendered unit text; negative legs `CASES=immichbootsettle` (2 passed, 2026-12-01 06:34). Commit `ea3fed97e`, footer record `d5870db1b`. Re-read at HEAD `d3f754507` (04:27): lines 105 to 106 (the pin) and 356 (the line), last commit touching the module still `ea3fed97e`.
- **The alert is green.** The nightly run of 2026-12-02 01:00:07 wrote `immich-20261202-010008.sql`; at 15:36 the collector still wrote `backup_healthy{backup="immich"} 1` with `backup_age_hours 0` (the 14:51 run). The gatus journal since 2026-12-02 00:00 holds one line for the endpoint, a watchdog cancel at 07:57:41 (gatus reloading its config), and no alert line.
- **The fix is deployed and has fired.** Live `/etc/systemd/system/immich-db-backup.timer`: `OnBootSec=10min / OnCalendar=*-*-* 01:00:00 / Persistent=true / RandomizedDelaySec=10m`. Boot `0` started 14:41:43; the timer started 14:41:49; `Starting Immich PostgreSQL database backup` 14:51:46, `completed -> immich-20261202-145146.sql` 14:51:49, `Finished`. `LastTriggerUSec` 1796219506.56 = 14:51:46; `NextElapseUSecRealtime` 1796256494.99 = 2026-12-03 01:08:14. That is the first live fire of a boot-settled dump trigger on this host: boot plus 10 minutes plus 3 seconds of random delay. The earlier close-out's "not exercised on this host" is now exercised.
- **Anchor and generation.** `/run/current-system` equals the target of `system-1039-link` (`vfysz5w17…`); the deploy `2026-12-02_13-20-20.log` reports `New profile generation: system-1039 (was system-1038)`, `Boot-entry anchored`, `deploy exited code=0 at 2026-12-02 13:48:22`.
- **doc-counts re-stamp row closed.** Ticked on both surfaces at 04:28 (`TODO_LIST.md`, `docs/todo/pipeline.md`), still `[x]` at 15:45; `checks.x86_64-linux.doc-counts` rc 0 at `d3f754507`.
- **Verify-gate heals, with breadcrumbs.** `nix build --no-link .#checks.x86_64-linux.signoz-query-lint` (05:22, `1c1e47d8b`) and of `flake-input-pin-audit-selftest` + `signoz-query-lint` (07:11, `e3485f6a5`), all rc 0; journal `systemnix-heal` lines at 05:24:11 and 07:13; both paths (`fb7q2b4aq64jvmbhvh246j83p1nl5yhd-dashboards`, `zwi5wxlvy1hmq4s105ikdxk0cp8w1dvv-flake-input-pin-audit`) present at 15:45.
- **Records and footer commits of this session.** `docs/status/tasks/2026-12-02_04-28_task-000001a22f95ae1f5ab094a49be000000000.md` (sections a to d in footer commit `8211d56a5`, 04:35; section e in daemon batch `723b890f2`). Row re-stamps of 04:28 in daemon batch `30b21fa72`.
- **Deploy row read back and ticked in this report's harvest:** "Deploy the immich-db-backup boot-settled trigger and read it back from the live timer" (`docs/todo/services.md`), see the harvest log.

## b) PARTIALLY DONE

- **Verify gate.** The two checks that failed on garbage-collected store paths evaluate again, and that is all that is proven. The paths have no garbage-collection root: the next `nix-gc.timer` run can remove them and the gate is red again for every dispatched task. Remains open: the full walk at a pinned rev, and the durable fix (the two open GC-flap rows). Blocker: the walk does not fit a run's budget under load. Effort: M (walk) plus M (durable fix).
- **Footer protocol for this task's last two runs.** Section e of the record rode `723b890f2` without a footer; the empty footer commit meant to carry it lost the ref lock (`cannot lock ref 'HEAD'`, daemon batch `1fe672036` landed mid-hook, 07:31:02) and was not retried before the run's cut. Remains open: one footer-bearing landing for the 07:05 run, or the decision that the two existing ones suffice. Blocker: a hook run of 2.5 to 6.5 minutes against a daemon sweep every 5 to 6 minutes. Effort: S.
- **The record's section e, mistake 7** says a footer commit carried the section; the daemon batch did. Corrected in this report's harvest: item 8 appended under the mistake list (uncommitted at report time; the harness forbids an unsolicited commit, the auto-commit daemon picks the file up).
- **The queue's state for the task.** `cancelled` since 14:57:44, attempts 1 of 2. The work is done and live; the queue never recorded a completion. Remains open: whether `cancelled` is the wanted terminal state. Blocker: owner or queue side. Effort: S.

## c) NOT STARTED

- **Sibling deploy rows** (not this task's): "Deploy the miniflux-backup boot-settled trigger …", "Deploy the crush-daily-backup boot-settled trigger …", "Deploy the btrbk catch-up boot-settled offer …" are still `[ ] [blocked:deploy]` in `docs/todo/services.md` at 15:45, although the 07:58:03 switch restarted the three btrbk catch-up timers in the same breath as the immich timer. Not read back here. Priority: high, each is a one-line read-back now.
- **Class row** ("Pool-resident Persistent backup timers lose their catch-up …", `TODO_LIST.md` + `docs/todo/storage.md`): the remaining pool-resident timers, the shared helper, the stagger of three timers on the same `OnBootSec=10min`. Not touched by this session; the timer list in that row was not re-verified today.
- **Correcting the "expect ONE run at activation" expectation** in the four deploy rows and the runbooks, and deciding whether a switch-settled leg is wanted. Not started; evidence in (d).1 and (e).3.
- **CHANGELOG line** for the boot-settled triggers, now that one is proven live. Not started (the prune pass carries ticked rows).
- **Runbook** `docs/services/immich.md`: not re-read, not annotated.

## d) TOTALLY FUCKED UP

1. **The deploy rows' "expect ONE run at activation" is refuted.** The switch of 07:57:40 on 2026-12-02 (journal `nixos[4002967]: switching to system configuration …zbkvfa7xm…`, profile link 08:06:30, generation 1037 by link order) restarted `immich-db-backup.timer` at 07:58:03, and that timer already carried `OnBootSec=10min` (every generation built after `ea3fed97e` does, the in-module assertion forces it). The boot was 28 hours old, the boot-relative elapse was far in the past, and the man page says such a timer "will immediately elapse". It did not: the journal holds no `Starting Immich PostgreSQL database backup` between 07:00 and 14:51:46, and the timer unit has no journal line at all for 13:40 to 14:10 (no restart at the 13:48 switch either). The trigger fired only after the reboot. Severity: a consumed catch-up after a plain switch waits for the next boot or the next calendar elapse, up to a day, which is the same red row the fix was meant to shorten. Root cause: not traced. Mitigation: the owner's `systemctl start immich-db-backup.service`, or the next boot. I re-stamped that row at 04:28 and left the unexercised expectation standing.
2. **Six paid dispatches for a fix that was complete at the first.** 2026-12-01 06:24 (fix, verdict, gate dead on doc-counts, attempt burned by the env streak), 19:41 (cut at 30 minutes, dead-lettered, paid autopsy `38c77189d`, rescued 21:36), 2026-12-02 04:23 (gate dead on `signoz-query-lint`), 05:14 (cut, attempt burned), 07:05 (gate slow, killed by the gate's own deadline), then four dirty-tree and rate-limit deferrals and the cancel. Root cause: the verify gate was red on four things outside the task in a row, and the queue treats a red gate as a task failure. Mitigation: none found from an agent shell.
3. **Two of my turns were cut with nothing durable.** 19:41: 30 minutes on the queue's source for the verdict schema and streak logic, a background eval launched 44 seconds before the cut. 05:14: I blocked on the 69-minute walk. Each cut burns an attempt and leaves the next run to re-learn everything.
4. **Two footer-less landings and one failed repair.** `30b21fa72` and `723b890f2` took my files before my commits left the hook; the empty-commit fallback died on the ref lock. The house rule (commit in the same call as the last edit) was known and not applied either time.
5. **Record section e, mistake 7 is false** as written (it says the footer commit carried the section).
6. **A claim passed on without probing.** My 04:28 record said `root-prune-guard` was "a separate red" on the doc-counts row's say-so; the full walk evaluated it and its fixture without error.
7. **The store heals are band-aids.** They re-add paths that nothing roots; `nix-gc.timer` will take them again.
8. **The done preflight did not complete this task.** Footer commits existed from 06:49 on 2026-12-01 and records from 06:34, yet the task was claimed seven more times. The claim-time gate that exists for exactly this case did not fire (not investigated in which configuration).

## e) WHAT WE SHOULD IMPROVE

1. **Gate failure must stop counting against the task.** A gate-dead verdict requeues without burning, but the env streak burns the attempt anyway after three, and a gate that outlives its deadline kills the run. Impact: this task alone lost two attempts to the environment. Fix: in go-taskqueue, never burn on gate-dead, and give the gate a budget larger than a walk under load or a narrower command for incident fix tasks (the toplevel eval plus the targeted checks).
2. **The dispatch template should force the order: verdict, record, commit, then everything else.** Two cuts left only what was written in the first minutes. Fix: say it in the prompt, and tell agents never to wait on a job longer than the budget that remains.
3. **Decide what a dump timer should do at a switch.** Today's evidence: nothing. If a switch should also replay a consumed catch-up, the lever is either `OnActiveSec` (a dump on every switch and every boot) or a post-switch leg in `deploy.sh` that starts a dump only when its last success is older than the window. Fix: one owner ruling, then the shared timer helper.
4. **Root the two source copies, or reference them as strings.** The GC-flap rows already name both options; today added a second check and a third heal to the class. Fix: do it in the helper pass.
5. **Footer commits and the daemon race.** A hook of 2.5 to 6.5 minutes against a sweep every 5 to 6 minutes loses about half the time. Fix: the daemon stamps the task footer itself when the dirty set is a `docs/status/tasks/*_task-<id>*` record, or the queue derives completion from the record alone.
6. **Cancel is not a close-out.** A cancelled incident task leaves the incident's fix unrecorded on the queue side even when it is live. Fix: a close-out verdict path for cancelled fix tasks, or complete them through the done preflight.
7. **The queue's database is readable by agents but not documented for them.** `tq show` answered every "why was this re-fired" question in one call; the dispatch prompt should name it.

## f) Up to 50 things to get done next

Ranked by impact. Each item names its surface.

1. Tick the immich deploy row with the read-back and drop its NOW pointer. High / S / Documentation. Done in this report's harvest (library row `docs/todo/services.md`, pointer in `TODO_LIST.md`).
2. Annotate record section e's mistake 7. Medium / S / Documentation. Done in this harvest.
3. Read back the three sibling deploy rows on the live timers (`grep '^OnBootSec=' /etc/systemd/system/<timer>` for `miniflux-backup`, `crush-daily-backup`, `btrbk-*-catchup`) and tick each. High / S / Documentation. Existing rows, owned by their tasks; not ticked here because not read back here.
4. Correct "expect ONE run at activation" in the sibling deploy rows and the runbooks to "fires 10 to 20 minutes after the next boot, not at a switch". High / S / Documentation. New queue row + library twin (`TODO_LIST.md` + `docs/todo/storage.md`), harvested now; the switch-settled ruling is question 1 in (g).
5. Trace why the restarted timer did not elapse at 07:58:03 (systemd 262.2, `systemd.timer(5)` against the source). Medium / M / Bug. Not harvested as its own row: item 4's row names the untraced non-elapse; the trace belongs to the class row's helper pass if a switch-settled leg is ever wanted.
6. Durable fix for the GC-class flap: reference the two sources as strings under the flake source, or root their copies. High / M / Bug. Existing rows in `TODO_LIST.md` + `docs/todo/pipeline.md` ("Commit hook's flake check failed while dashboards were being edited", "Wrap the GC-class flake-check flap"); this report is their new evidence.
7. Run one full `nix flake check --no-build --keep-going` from an owner shell at a pinned rev and record the verdict. High / M / Quality. Not harvested: it needs a budget no dispatched run has; the existing row "Local execution path for the CI-only gates" is the nearest home.
8. Decide the terminal state of task `000001a22f95ae1f5ab094a49be000000000` (cancelled with the fix live). Medium / S / Process. Not harvested: owner or queue side.
9. In go-taskqueue: stop burning attempts on gate-dead, and size the gate's deadline against a real walk. High / M / Bug. Not harvested here: another repository.
10. In go-taskqueue: find why the done preflight did not complete this task at claim although footer commits and records existed. High / M / Bug. Not harvested here: another repository.
11. Dispatch template: verdict in the first minutes, record before any long job, never wait past the remaining budget. High / S / Process. Evidence for the existing row "Close the re-fire protocol step-4 footer gap"; not minted.
12. Footer landing for the 07:05 run, or the ruling that the two existing ones suffice. Low / S / Process. Not harvested: it is the answer to question 3.
13. CHANGELOG line for the boot-settled triggers with today's live fire. Medium / S / Documentation. Rides the prune pass once the deploy rows are ticked.
14. Annotate `docs/services/immich.md` (backup bullet) with the live fire and the no-fire-at-switch finding. Medium / S / Documentation. Rides item 4's row.
15. Class row: the remaining pool-resident `Persistent` timers, the shared helper, the stagger. High / M / Bug. Existing row on both surfaces.
16. Classify the two reboots of 14:28:53 and 14:39:07 (`scripts/crash-triage.sh --boots 6`). Unknown / M / Stability. Not harvested: noticed, not investigated, the stability library owns it.
17. The 13:50 activation that ended in `status=4/NOPERMISSION` on `pim-sync.service` two minutes after the 13:48 switch. Unknown / S / Bug. Not harvested: noticed in the journal, not traced.
18. A restore drill for `immich-db-backup` dumps (the discordsync pattern). Medium / M / Documentation. Not harvested: no incident behind it.

## g) Questions I cannot answer myself

1. **Switch behaviour of the dump timers:** should a plain switch (no reboot) also replay a missed dump window? Today the restarted timer with `OnBootSec=10min` did not elapse at the 07:58:03 switch, so after a switch the red row waits for the next boot or the next calendar elapse. If yes, which lever: `OnActiveSec` (a dump on every switch and boot) or a `deploy.sh` post-switch leg that starts a dump only when the last success is older than the window?
2. **Verify gate policy:** may incident fix tasks be gated by a narrower command (the evo-x2 toplevel eval plus the checks their diff touches) instead of the full `nix flake check --no-build`? I cannot size or narrow the queue's gate from the repo, and the full walk took 69 minutes today against a 30-minute run budget.
3. **Footer commits:** when a fix prompt is silent about commits, the project protocol wants a footer-bearing commit and my harness forbids unsolicited commits; today the daemon swept both of my record landings before a hook could finish. Which wins, and may the footer-only landing skip the hook (`git commit --no-verify` on an empty commit), or should the daemon stamp the footer itself? Asked on 2026-12-01 (close-out §g.1), still open.

## Harvest log (§f, at authoring time)

- **Ticked, library only:** "Deploy the immich-db-backup boot-settled trigger and read it back from the live timer" (`docs/todo/services.md`), with the read-back (live timer text, the 14:51:46 fire, the no-fire at the 07:58:03 switch). The NOW bullet in `TODO_LIST.md` that pointed at it loses the immich clause (a bullet is a pointer and leaves with its row).
- **New, queue row + library twin:** "Boot-settled dump triggers do not fire at a switch: correct the "ONE run at activation" expectation in the four deploy rows and the runbooks" (`[ready]`, `TODO_LIST.md` next to the class row + `docs/todo/storage.md` next to its twin; items 4, 5 and 14). The ruling on a switch-settled leg is a question, not a task: it stays in (g).1.
- **Annotated:** record section e, mistake 7 (item 8 appended under it with the correction).
- **Existing rows, this report as evidence, no edit:** the two GC-flap rows, the class row, "Close the re-fire protocol step-4 footer gap".
- **Deliberately not harvested:** items 7 to 13 and 15 to 18, each with its reason above.
- **Queue rows minted from this record: 1.**

## Evidence appendix

- Tree: `date`, `git rev-parse --short HEAD`, `git status --short` (15:41:28: `664c44539`, two foreign dirty files; 19:51:10: `ff494b600`, three foreign dirty files, none mine).
- Journals: `journalctl --list-boots --no-pager | tail -3`; the immich unit journal since 2026-12-02 07:00 and the timer unit's journal for 13:40 to 14:10; `journalctl -b -2 --since '2026-12-02 07:50' --until '2026-12-02 08:05'`; `journalctl -u gatus --since '2026-12-02 00:00'`.
- State: `readlink` of `/run/current-system` and the profile links; `ls -l --time-style` of `/nix/var/nix/profiles/`; the deployed timer; `busctl get-property` for the two timer timestamps; `date -d @1796219509`.
- Deploys: `ls -t /var/log/systemnix-deploys/`, the `deploy exited code=` and `New profile generation` lines of the 2026-12-02 logs.
- Queue: `TQ_DB=/mnt/pool/services/tq/tq.db tq show 000001a22f95ae1f5ab094a49be000000000` (read-only; captured under `~/.cache/immich-freshness/`).
- Gate: the verify-failure log of 04:42; `nix flake check --no-build --keep-going` at `1c1e47d8b` in `~/.cache/immich-freshness/wt-gate`; the three check builds in `~/.cache/immich-freshness/wt-verify` and `wt-gate`; `journalctl -t systemnix-heal`.
- Heals: `bash scripts/heal-breadcrumb.sh` twice.
