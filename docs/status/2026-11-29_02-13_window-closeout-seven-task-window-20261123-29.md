# Window closeout: seven-task window 2026-11-23 → 2026-11-29 (reviewfix provenance · gatus-pattern mutation legs · polkit smoke baseline · gatus watch · InboxClean auth_expired · :8099 poller · InboxClean projections regression)

**Created:** 2026-11-29 02:13 CET (skeleton checkpoint, commit `e04516028`) · filled in 02:4x · status reporter, tq done-prompt task 000001a224be508028134990eba300000000 · backlog basis: the 7 completed queue tasks below (27 dispatched items), tree at `ca3b1d80f`, live probes on evo-x2 (gen-1034, boot `56ba232e`)
**Window:** 2026-11-23 18:09 CET (earliest completion) → 2026-11-29 01:38 CET (latest completion); task creation spans 2026-11-23 16:50 → 2026-11-27 06:40. All timestamps from `/mnt/pool/services/tq/tq.db`, read-only.
**Task IDs:** 000001a209237e2c43c90091527c00000000 · 000001a2091a59cedd1da9c605e900000000 · 000001a2099a871042b2623a0e9200000000 · 000001a20af6a29cf201160beb9400000000 · 000001a20b44743a15cd4a670afc00000000 · 000001a20c17084f0876b78f8c4000000000 · 000001a21b854409b50892df397400000000
**Dispatch-time dedup (02:1x):** CLEAN. No report under `docs/status/` names this task set. The newest window report (`2026-11-23_17-32_window-closeout-five-task-window-20261122-23.md`) closes at 16:50 on 2026-11-23, before this window's first completion (18:09); per-ID greps hit only task-level reports (`docs/status/tasks/` for 000001a20c17 and 000001a21b854) and queue/library rows. Fresh full pass, not a re-verification.
**Listing defect in the dispatch:** the done-prompt carried the 7th task id with 37 characters (`…3974000000000`); the real id is 36 characters (`…397400000000`, the footer of `c988b0865` and the tq.db row). `tq show` on the listed form answers "no task with id or prefix". See (e.9).
**Closeout reports read first (per contract):** `docs/status/tasks/2026-11-23_18-45_task-000001a2091a59….md`, `docs/status/2026-11-24_05-37_tq-000001a20b44-five-item-services-batch.md`, `docs/status/2026-11-24_07-51_task-000001a20c17-redispatch-verify-8099-poller.md` (archived by this pass), `docs/status/2026-11-24_08-30_task-000001a20c17-pocketid-sqlite-busy-investigation.md`, `docs/status/tasks/2026-11-28_10-11_task-000001a21b854409b50892df397400000000.md`. Tasks 000001a209237 and 000001a20af6a2 wrote none; they were verified from their commits and the tree.

## TL;DR

- 23 of 27 dispatched items are landed and verified at HEAD; 1 landed as mechanics behind an owner decision (`auth_expired` paging); 3 are `[blocked:user]` by design and stay so.
- **One landing of this window is defective and is hiding a live failure.** The "Polkit Agent Slot" Gatus check (task 000001a20af6) is live since generation 1034 and reads green by construction: its collector is a root system unit that asks `systemctl --user` for the session state, so the session bit is always 0 and the agent lookup never runs. While I probed, `dms.service` had been dead for ten hours (start-limit after 30 failed starts since the generation-1034 activation) and the agent name had no owner. Details in (d.1) and (d.2); two new rows.
- The regression task (000001a21b854) took 43 hours and one dead-letter to close a verify-only job: two attempts were killed by the executor's 30-minute wall. The fix itself held (re-proven at 02:31).
- Queue mechanics in this window (all repos, seq 22511 → 28549): 2,628 claims, 2,543 requeues; 1,845 of the requeues are the dirty-tree preflight, 597 the rate-limit gate.
- This pass: 4 evidence-backed ticks (one queue row + three library rows, all through `scripts/tick-todo-rows.sh`), 3 new queue rows with library twins, one `[watch]` library row, 8 CHANGELOG entries, 3 stale count/port claims corrected in README and FEATURES, 1 report archived.

## The window's tasks at a glance

| # | Task           | Kind                          | Created        | Completed      | Wall                                                          | Claims / requeues                    | Footer commits  |
| - | -------------- | ----------------------------- | -------------- | -------------- | ------------------------------------------------------------- | ------------------------------------ | --------------- |
| 1 | 000001a209237  | review fix, 1 finding         | 11-23 17:00:50 | 11-23 18:09:04 | 1 h 08 m (held until `notBefore` 18:09:03)                    | 4 / 3                                | 1 (`bac9d435b`) |
| 2 | 000001a2091a59 | monitoring batch, 5 items     | 11-23 16:50:51 | 11-23 19:07:57 | 2 h 17 m                                                      | 5 / 4                                | 6               |
| 3 | 000001a2099a87 | services batch, 5 items       | 11-23 19:10:51 | 11-24 01:26:23 | 6 h 16 m                                                      | 5 / 3 (+1 verify failure)            | 5               |
| 4 | 000001a20af6a2 | services batch, 5 items       | 11-24 01:31:05 | 11-24 02:54:54 | 1 h 24 m                                                      | 2 / 1                                | **0**           |
| 5 | 000001a20b447  | services batch, 5 items       | 11-24 02:56:05 | 11-24 06:42:19 | 3 h 46 m                                                      | 14 / 13                              | 5               |
| 6 | 000001a20c17   | services batch, 5 items       | 11-24 06:46:05 | 11-24 16:35:39 | 9 h 49 m                                                      | 16 / 15                              | 5               |
| 7 | 000001a21b854  | incident regression, prio 150 | 11-27 06:40:48 | 11-29 01:38:10 | 43 h (2 attempts dead, 1 dead-letter, rescued 11-29 00:39:44) | 19 / 16 (+2 failed, 1 dead-lettered) | 2               |

All seven reached `completed`. The dispatch listing shows only each batch's item 1; every batch task was a FIVE-ITEM batch, so the window holds 27 dispatched items (1 review finding + 5 × 5 + 1 incident).

## a) FULLY DONE

Verified in this session against HEAD and, where stated, the live system. Row numbers are `TODO_LIST.md` lines at `ca3b1d80f`; "q" = queue row, "lib" = library row.

**1. Review fix 000001a209237 (completed 11-23 18:09:04) — DONE.** The reviewer's finding: the 2026-11-23 crush-daily close-out (`47d51e51`) cited the flake-app swap to the Go binary and the Python script deletion as "landed 2026-11-22 in `0ff20e847`". Fix `bac9d435b` (17:52:54) corrects both surfaces to `bcd47bc5f` (2026-10-15) for swap + deletion and `310d514c9` (2026-11-19) for the lock float. Re-verified: `git log -S 'exec crush-daily backfill' -- flake/parts/apps.nix` returns exactly `bcd47bc5f`; the anchor phrase `landed 2026-11-22 in 0ff20e847` has 0 hits across `TODO_LIST.md` and `docs/todo/` (`rg -c`); q586 and `docs/todo/services.md:902` carry the corrected provenance in sync. The task's own commit message records that its first attempt (`464738dfe`) lost its `TODO_LIST.md` half to a daemon race mid-hook and re-landed as one commit.

**2. Monitoring batch 000001a2091a59 (completed 11-23 19:07:57) — 4 of 5 landed, 1 blocked by design.**

- _Mutation-test fixture legs_ — DONE. `tests/test-gatus-patterns.nix` carries the three fired-state bodies (`/metrics-fs-90`, `/metrics-fs-100`, `/metrics-chronic-10`, lines 170-212); the closeout reports mutation sanity (a regressed `9[5-9]` reject fails the run naming the vacuous leg). Two real findings came out of it: the harness could never fail (`machine.fail` takes a shell command; a paren-bearing message died in bash and the suite false-greened), and Gatus trims `[BODY]` before matching, so a trailing-`\n` anchor can never match a line that ends the body. q413 ticked, lib `monitoring.md:401` ticked.
- _Chronic-red SQL fixture as a flake check_ — DONE. `checks.x86_64-linux.gatus-chronic-red-sql-selftest` (`flake/parts/checks/selftests.nix:1667`) drives `scripts/test-gatus-chronic-red-sql.sh` (10 legs per the closeout); the fixture was corrected to the real sqlite write shape (`… +0000 UTC`). q414 ticked, lib `monitoring.md:402` ticked.
- _Conventions note_ — DONE. `docs/agents/monitoring.md:28` (the harness-must-be-able-to-fail rule) and `:55` (the `(X > N) or absent(X)` pattern). q437 ticked, lib `monitoring.md:109` ticked.
- _Post-deploy verification battery for the 2026-10-12 batch_ — DONE as a battery, with an honest 4-green-1-red result: Leg E is a condition replay against the live body, not a recorded verdict (the sanctioned verdict surface is still an open library row). The battery minted three follow-ups: q409 (CPU thermal flap absorption, open), q410 (unanchored running system, ticked by this pass, see below), q411 (corpse-boot semantics, `[decision]`, open). q438 ticked, lib `monitoring.md:114` ticked.
- _Confirm one live gatus Discord trigger_ — `[blocked:user]`, correctly left open on both surfaces (q415, lib `monitoring.md:403`).

**3. Services batch 000001a2099a87, the polkit batch (completed 11-24 01:26:23) — 5 of 5 DONE.**

- _Smoke baseline adjudication_ — `scripts/adjudicate-smoke-baseline.sh` exists (`cb40cdb05`); q591 and lib `pipeline.md:339` ticked.
- _Session-bus note_ — `docs/agents/shell-devtools.md:61` (`66fdc4ad5`); q592, lib `pipeline.md:340` ticked. The row's premise was corrected on the way: bare `gdbus` fails too, not only `busctl --user`.
- _reset-failed sweep after the unit removal_ — negative result, correctly recorded in the tick (q593, lib `pipeline.md:341`): `niri-flake-polkit.service` is the `-disabled` symlink (still in `/etc/systemd/user/`), so it cannot fail again and no converger step was added.
- _DMS upstream no-retry registration_ — source verification moved the locus from DMS to quickshell; filed as `quickshell-mirror/quickshell#1546`, still OPEN at 02:22 (`gh issue view`); draft in `docs/drafts/2026-11-24_quickshell-polkit-registration-no-retry.md`. q594, lib `upstream.md:135` ticked.
- _nixpkgs polkit-kde-agent-1 fusion defect_ — closed as NOT reproducible at current nixpkgs (the verify-before-filing gate failed to reproduce, so nothing was filed). q595, lib `upstream.md:136` ticked.

**4. Services batch 000001a20af6a2, the watch batch (completed 11-24 02:54:54) — 3 of 5 landed, 2 blocked by design; see (d.1) for the defect in item 1.**

- _Gatus polkit agent slot-ownership check_ — code landed in daemon commit `a3f85c733` (03:11:55, 147 files, no footer): `modules/nixos/desktop/niri-config.nix:509-609` and the check at `modules/nixos/services/gatus-config.nix:1391-1414`. Live: the system timer `polkit-agent-metrics.timer` is active (journal runs at 02:13:28 and 02:18:28), the deploy battery of 2026-11-28 16:01 lists the three metrics present, and the check sits at line 790 of the live `gatus.yaml` (store `adhn9vm8…`). q596 and lib `monitoring.md:88` ticked. The tick said "deploy pending"; that part no longer holds. The check itself cannot fail — (d.1).
- _Nightly dns-blocklist drift automation_ — landed in the same daemon commit: `.github/workflows/dns-blocklist-drift.yml` and `checks.dns-update-selftest` (`selftests.nix:109`). First drift commit by the workflow: `a2926bed6` (11-24 04:36:52 UTC, github-actions bot). Scheduled runs green on 11-26, 11-27 and 11-28 (`gh run list`). q599 ticked on 11-24; its library twin (`docs/todo/services.md:88`) was left open and is ticked by this pass.
- _Root-cause `nix-build-cleanup.service` failure_ — ROOT-CAUSED in q601: every admitted fire dies on the btrfs-gc-guard space leg (`device-unallocated 1048576 bytes (0%) < 5 GiB floor`), which pages by design; the fix is the storage balance row. The unit is still in the failed list of `scripts/session-start-probe.sh` (02:25), consistent with that verdict.
- _hermes config.yaml duplicate key_ and _InboxClean post-re-consent close-out_ — `[blocked:user]`, unchanged (q597, q600).

**5. Services batch 000001a20b447 (completed 11-24 06:42:19) — 4 of 5 landed, 1 mechanics-only by design.**

- _CV TODO_LIST unstick_ — verified moot (CV tree clean, `TODO_LIST.md` committed); q603, lib `services.md:222` ticked.
- _Paperless encrypted-tag consistency alert_ — collector metrics at `modules/nixos/services/paperless.nix:1527-1539`; the Gatus check "Paperless Encrypted Tag Consistency" is in the live `gatus.yaml`. q604 ticked on 11-24; its library twin (`docs/todo/services.md:61`) was left open and is ticked by this pass. Not verified by me: the metric line itself (the textfile directory is not listable from this shell, and the deploy battery does not probe it).
- _Attic-class follow-ups_ — three legs landed: `ConditionPathIsDirectory` on `tq-bootstrap` (`tq-agent-pool.nix:403`), `bank-sync-fresh-start` (`bank-sync.nix:281`) and `media-atlas-archive-perms` (`media-atlas.nix:336`); the post-deploy root-cause line at `scripts/post-deploy-check.sh:479`; the VM wedge leg. q605, lib `services.md:76` ticked. The VM leg's file `tests/test-attic.nix` is gone at HEAD (removed with the attic decommission, daemon commit `cc4adb1e5`, 11-24 22:08), so that proof no longer exists as a test; nothing is owed, attic itself is decommissioned.
- _InboxClean gmail-verdict-cache regression test_ — InboxClean `37f56e44` is on `origin/master` (the "rides next push" clause is satisfied); q606, lib `services.md:324` ticked.
- _Per-account `auth_expired` check_ — mechanics landed: `services.inboxclean.perAccountAuthAlerts.enable` (`modules/nixos/services/inboxclean.nix:196`, default `false`); the live `gatus.yaml` has 0 "Gmail Auth" endpoints, as the default says. The paging call is the owner's; q602 stays open with a BLOCKED note (see (g.2)).

**6. Services batch 000001a20c17 (completed 11-24 16:35:39) — 5 of 5 DONE.**

- _30s /health poller on :8099_ — a re-fire of work landed under task 000001a1f5d5 on 11-19/20 (the PapDashboard services tile probing the InboxClean tile's href); this dispatch only ticked the two surfaces and confirmed the client timeout (5 s) already sits inside the 8 s budget. q607, lib `services.md:325` ticked. Its report is unreferenced and is archived by this pass.
- _templ CLI/library pin_ — closed; q608, lib `services.md:326` ticked.
- _Pocket ID SQLITE_BUSY restart bursts_ — investigated with a verdict, no fix owed: 17 request-level BUSY lines in 30 days, none before a restart; the crash-loop class was fixed upstream in 2.12.0 and 2.19.1 runs. q609, lib `services.md:93` ticked.
- _Caddy reload root-cause fix_ — `c12b8cc3f` pins `enableReload = false` (`modules/nixos/services/caddy.nix:821`) and drops deploy.sh's extra restart. Live at 02:31: `systemctl show -p ExecReload caddy` is empty and the unit is active, so the pin is deployed. q610, lib `services.md:94` ticked.
- _Hermes periodic bump workflow_ — `.github/workflows/hermes-bump.yml` (`3e8b9b857`) and `docs/services/hermes.md` "Bump cadence & pin policy" (line 219). q611, lib `services.md:95` ticked. The workflow has never run; see (b).

**7. Incident regression 000001a21b854 (completed 11-29 01:38:10) — RESOLVED, re-proven in this session.** The original fix (task 000001a21671: `inboxclean-web` moves from the guard's churn list to `ioPause.cgroupPatterns`) was in the tree but not on the machine when Gatus re-alerted on 11-27 06:37:51. I re-ran the autopsy's three commands at 02:31:55 on gen-1034: `CHURN_UNITS` mentions `inboxclean-web` 0 times (`IO_PAUSE_PATTERNS` 1), `Stopping InboxClean` since 11-28 16:25 = 0, Gatus `TRIGGERED` for the check since 11-27 06:38 = 0, with a known-positive control (2 TRIGGERED lines inside the 06:30-06:40 window on 11-27). No config change was made by the task.

**Ticks made by this pass (4 rows, one tool call, `scripts/tick-todo-rows.sh`):**

| Row                                                                                                     | Surfaces flipped                                          | Evidence                                                                                                                                                                                                                                                                                                                                           |
| ------------------------------------------------------------------------------------------------------- | --------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| "Repair the UNANCHORED running system (System Profile Anchor gatus alert LIVE since ≥18:28 2026-11-23)" | q410 + `docs/todo/stability.md:534`                       | Both recorded instances are superseded by later deploys: at 02:20 `readlink -f /run/current-system` = `readlink -f /nix/var/nix/profiles/system` = `system-1034-link` → `c25v4icr…-nixos-system-evo-x2-26.11.20261124.58d0d3e`, also the newest generation by number. The alert still firing is the gauge race of q4040, not an unanchored system. |
| "Nightly dns-blocklist drift automation"                                                                | `docs/todo/services.md:88` (queue row was already ticked) | Scheduled runs green 11-26, 27, 28.                                                                                                                                                                                                                                                                                                                |
| "Paperless encrypted-tag consistency alert (companion; …)"                                              | `docs/todo/services.md:61` (queue row was already ticked) | Metrics in tree, check in the live `gatus.yaml`.                                                                                                                                                                                                                                                                                                   |

The two library-only flips close two of the gate's pairing drifts that this window's own batches left behind.

## b) PARTIALLY DONE

1. **"Polkit Agent Slot" check: shipped and live, but it cannot fail** (task 000001a20af6, item 1). Mechanism and live proof in (d.1). Repair row added.
2. **Per-account `auth_expired` checks: mechanics only.** Default off by design; whether one dead Gmail account should page has been an owner decision since 2026-09-20 (q602).
3. **`audit-serviceconfig-merge` scanner, not taught** (q4077). The blocker is gone: the audit reports `264 files scanned, fail=0` at HEAD (02:20:30) and my own commits passed the hook. But the scanner file is unchanged since 11-28; the trigger line in `llama-chat.nix` was rewritten by the iGPU work (`447e3e7db`, `65dc94b5f`). The row's actual ask (distinguish `lib.mkIf cond (a // {…})` from the shapes rule 2 exists for, plus selftest legs) is not started, so the next such line blocks every hook commit again. The row stays open, correctly.
4. **`hermes-bump.yml`: committed, never ran.** 0 runs as of 02:25 (`scripts/session-start-probe.sh`: "never ran"; `gh run list` empty). Cron `0 5 * * 1`, so the first window is Monday 2026-11-30 05:00 UTC. A `[watch]` library row was added.
5. **Battery follow-ups from task 000001a2091a59, minted and not started:** q409 (thermal flap absorption), q411 (corpse-boot semantics, owner).
6. **Follow-ups minted by task 000001a20b447, not started:** q3982 (InboxClean `TestServedDatastarRuntimePinsCSPMode` failure), q3981/q3470 (pool-bound multi-oneshot classification as an eval-time audit; no such audit exists at HEAD).

## c) NOT STARTED

Backlog the window skipped, in queue order:

- Owner legs the window could not touch: q415 (one live Discord receipt), q597 (hermes duplicate `provider` key), q600 (Cloud Console "In production" + InboxClean re-consent close-out), q602 (auth_expired paging), q411 (corpse-boot semantics).
- q4077 scanner teaching (see b.3) and q4040 (pipefail SIGPIPE race in the profile-anchor gauge): both `[ready]`, both still true at HEAD. q4040 matters more than its rank suggests: the race is still in `modules/nixos/services/system-health.nix:1201` and the alert is live noise (d.3).
- q541 (post-deploy-check generic `--sections=N` filter; only the single-section flags exist) and q884 (first real-session PASS proof of the polkit leg, owner at the machine).
- The paperless metric line was never probed live by anyone in this window (the battery does not check it; not in any row).
- CI: 3 of 9 workflows green, unchanged from the 2026-11-26 state in AGENTS.md (`nix-check.yml` last green 2026-07-29). Not examined further; a red workflow is not a gate.

## d) TOTALLY FUCKED UP

**d.1 A monitoring check from this window is green by construction, and it is hiding a live failure right now.**

- The check: Gatus "Polkit Agent Slot" requires `polkit_agent_session_active *`, `polkit_agent_slot_owned 1`, `polkit_agent_probe_errors 0` from the node-exporter textfile.
- The collector: `polkit-agent-metrics.service` is defined in `systemd.services`/`systemd.timers` of `modules/nixos/desktop/niri-config.nix` (lines 509-609, introduced by `a3f85c733` and untouched since; the comments and the tick call it a "user collector", it is not). The deployed unit has no `User=` and no bus environment (unit file `jh54xdjkq…-unit-polkit-agent-metrics.service`, lines 5-10: `LOCALE_ARCHIVE`, `PATH`, `TZDIR` only), so it runs as root.
- The script (store `5jm46fb7…`, lines 18-39): `session=0; if systemctl --user is-active --quiet graphical-session.target; then session=1; fi` and the `GetNameOwner` lookup runs only when `session` is 1. As root, `systemctl --user` has no user bus to talk to, so `session` is always 0 and `owned=1`, `errors=0` are constants.
- Live, 2026-11-29 02:18-02:25: the textfile (02:18:28) reads `polkit_agent_slot_owned 1`, `polkit_agent_session_active 0`, `polkit_agent_probe_errors 0`. In the user's manager (`busctl --user`) `graphical-session.target` is `active` and `niri.service` is `active`. On the session bus, `GetNameOwner org.freedesktop.PolicyKit1.AuthenticationAgent` answers "The name does not have an owner". `dms.service` (the user unit that provides the agent) reads `inactive`, 0 matching processes.
- So the desktop state the check was built to page on (2026-10-04: graphical session up, agent slot unowned, GUI auth dead) exists on the machine at this moment and the check is green. The window's own monitoring batch wrote the rule the day before in `docs/agents/monitoring.md:28`: the harness must be able to fail. This check never got that proof: its row was ticked on 2026-11-24 with "deploy pending", before the unit had run once.

**d.2 The shell has been down since 2026-11-28 16:26:34, and nobody has rowed it.** `dms.service` journal on this boot: 30 `DMS startup failed (exit code 2)` lines between 16:24:03 and 16:26:34, right after the generation-1034 activation restarted user units: `Failed to create shared Wayland context: no wayland display available: dial unix /run/user/1000/wayland-1: connect: connection refused` → `no Qt platform plugin could be initialized`. The unit has `Restart=always`, `RestartSec=2`, `PartOf=graphical-session.target`; the manager's last lines for it (16:26:36) are `Start request repeated too quickly` and `Failed with result 'start-limit-hit'`; it reads `inactive` through busctl now, and the journal holds nothing after 16:26:34. `loginctl` shows session 875 (lars, seat0, tty1) and niri running, so the machine is at a desktop with no bar, no notifications, no lock screen and no polkit agent. No report or row dated 11-28/29 mentions it (grep over `docs/status/2026-11-28_*`, `2026-11-29_*`, `docs/todo/desktop.md`); the nearest rows are the owner legs q325 and q1074 ("restart dms first if not"). I did not restart the shell: starting a GUI process in the owner's session is not a status pass's call. Row added.

**d.3 The "System Profile Anchor" alert is flapping live while the system is anchored.** Gatus journal since 11-27: 100 `TRIGGERED` lines for the check (first 00:48:51, last 02:02:38 today), 0 `RESOLVED`; each line is a Discord page. Cause known and rowed (q4040): `readlink -f …/system-*-link | grep -qxF "$RUN_SYS"` under `set -o pipefail` in `system-health.nix:1201` dies of SIGPIPE when the generation list is long. The alert text tells the owner the system "was activated manually (banned pattern)", which is false right now. Unstarted.

**d.4 Attribution gaps.** Task 000001a20af6a2 has zero footer commits and no closeout report: `git log --grep 'Task-Queue-ID: 000001a20af6a…'` is empty, its code and ticks rode daemon commit `a3f85c733`, and the only link from task to tree is the "(tq 000001a20af6)" stamp inside three row texts. Task 000001a2091a59's code rode `20777b1fb`, `9dfcd6edc`, `abbf6b7b5` (footer commits carry only docs and ticks); task 000001a20b447's mechanics rode `8efa52af6`, `2a4d73ddd`, `0ba84f6ea`. The queue's "commits via the footer" derivation is blind to all of these.

**d.5 Task 000001a20b447 lost work once.** Per its own report: the session died in the 2026-11-24 z.ai outage; the uncommitted remainder was stash-lost by git-town's failed `git stash pop` (daemon `index.lock` race) and restored from the dropped stash commit `9c07aabf81b1` ("On master: Git Town WIP", 05:38:58, exists); two closure commits were rebased, so the hashes in the first version of the report were stale on arrival (the report carries a post-rebase note).

**d.6 Task 000001a21b854: 43 hours for a verify-only close.** Attempt 1 (11-27 12:59:25 → 13:29:26) and attempt 2 (11-28 09:49:48 → 10:19:49) both died on "agent run cancelled (context deadline exceeded)": the executor's default 30-minute task wall, while the pool's `task-timeout` is 180 minutes. It dead-lettered at 10:19:49 and was rescued on 11-29 00:39:44; the third life recorded its verdict four minutes in. Two structural causes, both already on record in its own report and not rowed: incident fix tasks carry no `timeout_minutes`, and the pipeline has no "fixed in the tree, awaiting deploy" state, so a predicted pre-deploy recurrence mints a prio-150 REGRESSION. The task's footer commits also had to bypass the pre-commit hook (`--no-verify`) because of the scanner blocker (b.3).

**d.7 Task 000001a2099a87 burned an attempt on the verify gate.** 01:26:20 `task.failed`: `nix flake check --no-build` exit 1 on `flake.lock infra-follows audit failed: go-nix-helpers_15 locks its own treefmt-nix deep copy` (verify-failure log, 01:00). That is a lock-audit break from a lock wave, not the batch's change; the next claim completed in 3 seconds. A verify gate that grades the whole tree will keep billing unrelated breaks to whichever task is in flight.

**d.8 Queue mechanics over the window's span (all repos; seq 22511 → 28549, 2026-11-23 16:50:51 → 2026-11-29 01:38:10).**

| Fact                                                             | Count                                                                         |
| ---------------------------------------------------------------- | ----------------------------------------------------------------------------- |
| `task.claimed`                                                   | 2,628                                                                         |
| `task.requeued`                                                  | 2,543 (97 % of claims)                                                        |
| of which dirty-tree preflight ("repo … has uncommitted changes") | 1,845 (73 %)                                                                  |
| of which rate-limit gate                                         | 597 (23 %); deferrals of about six hours were observed on this window's tasks |
| of which daily-budget gate                                       | 88                                                                            |
| `task.enqueued`                                                  | 166                                                                           |
| `task.completed`                                                 | 49                                                                            |
| `task.cancelled`                                                 | 74                                                                            |
| `task.failed`                                                    | 35 (23 "context deadline exceeded", 6 env-streak burnouts)                    |
| `task.dead-lettered`                                             | 7                                                                             |

Command: `tq facts --db /mnt/pool/services/tq/tq.db --after 22510`, record lines with a 36-hex task id, seq ≤ 28549. The seven tasks of this window account for 65 claims and 55 requeues. The dirty-tree class is rowed (q518) but unstarted; with 5+ parallel sessions and a daemon committing every few minutes, the preflight refuses most claims before any agent starts.

**d.9 Stale claims found and corrected in the living docs.** README said "Gatus (298 health checks)" in one place and "(323 health checks)" in another, and listed Gatus on port 9110; FEATURES said "133 health check endpoints". The live generation-1034 `gatus.yaml` holds 327 endpoints (three independent counts: `^  conditions:`, `^  name:`, `^-`), and Gatus listens on `*:9410` (`lib/ports.nix:88`). Fixed in README and FEATURES. `docs/DOMAIN_LANGUAGE.md` still says "320 endpoints (2026-11-25)" (outside this pass's file set).

**d.10 Gate state at 02:25 (`scripts/session-start-probe.sh --gate`).** 3,561 open queue rows (2,431 `[ready]`), +95 in 7 days; the 2026-11-07 block is 1,498 open rows (42.1 %); WARNs: 97 unharvested section-f reports, 133 queue/library pairing drifts (two of them were this window's, closed above). Pool: budget spent today 13 of 30; the read model trails the journal by 17,977 facts (`tq stats` counters are empty until it catches up); SystemNix pool tasks over 7 days: 136, of which 74 cancelled and 25 completed. Nine failed units on the host, including `nix-build-cleanup.service` (expected, see a.4) and `inboxclean-sync.service`.

**d.11 The docs-gates pre-flight cannot pass a monitoring line in this corpus.** Ran as the skill requires before writing candidate lines (`docs-gates freshness . --pre-flight`, 4 m 33 s, 2,908 reports replayed): UNSAFE, 57 historical items "would flip to DRIFT", every one labelled by the gate itself "only generic tokens matched … accidental overlap, not a harvest" (culprit tokens: `gatus`, `check`, `green`, `verify`, `build`, `flag`, `allows`, `source`). Rewording twelve lines away from service names and the report path is not tractable, and seven tokens crossed the generic threshold (DF 7→8) merely by being written. The lines landed as written; the finding is recorded here instead of spending another 4.5-minute replay per attempt.

## e) WHAT WE SHOULD IMPROVE

1. **A textfile-probe check needs a live negative proof before its row is ticked.** Same discipline the window's own gatus-pattern batch installed for pattern matching: render the red input through the real collector and read the metric. For "Polkit Agent Slot" the red state (agent name unowned) was already live on 11-23.
2. **Never ask `systemctl --user` from a system unit.** Either a user unit that writes into the textfile directory (needs the directory writable for the user, or a group), or a system unit with `User=` + `XDG_RUNTIME_DIR` + `DBUS_SESSION_BUS_ADDRESS`. A fixture leg "session active + name unowned → `slot_owned 0`" pins it.
3. **Tick the library twin in the same call** (`scripts/tick-todo-rows.sh` exists for exactly this); two of this window's ticks left a twin open and became two of the 133 pairing drifts.
4. **A footer-less completion is invisible to the queue.** Every batch whose code rode a daemon commit should end with one footer-bearing evidence commit naming the carrier hashes (tasks 000001a2091a59 and 000001a20c17 did; 000001a20af6a2 and most of 000001a20b447 did not).
5. **Give incident fix tasks a `timeout_minutes` and a "fixed, awaiting deploy" state** (go-taskqueue; the 43-hour regression close is the cost).
6. **Dirty-tree preflight against a daemon that commits every few minutes** (q518): 73 % of all requeues in the window. A preflight that waits one daemon interval, or scopes "dirty" to the files the task names, would return most of those claims to work.
7. **Verify gate grades the whole tree** (d.7): a lock-wave break bills a random in-flight task. Skip the eval leg when the task's footer commits touch no eval-relevant path (the pre-commit hook already has that predicate, `scripts/lib/eval-relevant-paths.sh`).
8. **Rate-limit deferrals of six hours** on a prio-150 regression task (d.6) mean an incident fix waits half a day behind routine batches; incident priority should also outrank the rate-limit class.
9. **Done-prompt listing padded one task id to 37 characters.** The reporter had to resolve the real id through the commit footer and a prefix match; the listing should carry the journal's task id verbatim.
10. **Counts in README/FEATURES/AGENTS/DOMAIN_LANGUAGE drift within days** (298 / 323 / 133 / 320 against a live 327). One derived number in one file, cited elsewhere, beats four hand-stamped copies.
11. **The docs-gates generic threshold (8 living lines) makes the pre-flight unusable on a 3,561-row queue** (d.11): either raise `DefaultGenericDF` for this corpus or let the pre-flight ignore lines dated after the report they would "satisfy".
12. **`hermes-bump.yml` first run is unproven**; a workflow with zero runs should sit in the library as `[watch]` until it has one (now it does).

## f) UP TO 50 NEXT THINGS

Ranked. "new" = row appended by this pass; otherwise the existing queue row.

1. **new** Fix the polkit-agent-metrics collector so the slot check can fail, and prove the red path live (`docs/todo/monitoring.md`).
2. **new** Restore the DMS shell (down since 11-28 16:26:34) and make `dms.service` survive a deploy-time Wayland restart (`docs/todo/desktop.md`).
3. q4040: fix the pipefail SIGPIPE race behind the profile-anchor gauge; it pages Discord on every flap while the system is anchored.
4. q4077: teach `audit-serviceconfig-merge.sh` the three shapes, with selftest legs.
5. q3982: InboxClean `TestServedDatastarRuntimePinsCSPMode` failure (upstream repo).
6. q3981/q3470: pin the pool-bound multi-oneshot classification as an eval-time audit.
7. q409: absorb the CPU thermal alert flap (value-threshold class).
8. q541: post-deploy-check generic `--sections=N[,M]` filter.
9. **new (library `[watch]`)** First scheduled run of `hermes-bump.yml`, Monday 2026-11-30 05:00 UTC.
10. Probe `paperless_encrypted_consistency_ok` live once (textfile line + Gatus result); the battery does not check it.
11. q415: one live Discord receipt for a Gatus trigger (owner).
12. q884: first real-session PASS proof of the polkit leg (owner at the machine).
13. q518: queue preflight versus parallel-session churn; the window's numbers are in (d.8).
14. **new (blocked)** Harvest-cap ruling for status passes (`docs/todo/pipeline.md`).
15. q602: auth_expired paging decision (owner).
16. q411: corpse-boot semantics for "Boot Userspace Regression" (owner).
17. q597: delete the earlier `provider: edge` line in `/home/hermes/config.yaml` (owner, one sudo line).
18. q600: Cloud Console "In production" + the InboxClean re-consent close-out (owner).
19. Cross-repo (go-taskqueue): `timeout_minutes` for incident fix tasks and a "fixed, awaiting deploy" state; recorded in the 000001a21b854 closeout, deliberately not rowed there.
20. Re-derive "320 endpoints" in `docs/DOMAIN_LANGUAGE.md` from the live config (outside this pass's file set).

## g) UP TO 3 QUESTIONS

1. **Which harvest cap governs a status pass: the intake rule's 3 rows or the done-prompt's 10?** This pass followed the stricter one (3 new rows against 1 queue tick; net +2 open rows, both under the live-failure exception). Rowed as a blocked item.
2. **Should ONE dead Gmail account page?** (`services.inboxclean.perAccountAuthAlerts.enable`, default off.) Open since 2026-09-20; this window built the switch. Existing row q602, not re-rowed.
3. **Should "Boot Userspace Regression" stay red until the next good boot, or auto-resolve?** It is red on the current boot by design (userspace 5207 s against a 180 s bar). Existing row q411, not re-rowed.

## h) BAND DRIFT

**None recorded.** `tq facts --db /mnt/pool/services/tq/tq.db --type task.reprioritized` → `(0 facts)` at 02:17:49 (the journal holds no such fact at all, so none in the window's span). Cross-check on the window dump (seq 22511 → 28549): the only record text containing "priorit" is an agent log line from another session. The one priority visible in the window is static: task 000001a21b854 carries `priority: 150` from its creation (the incident pipeline's regression class) and was never changed.

## Self-review and landing

- **What this pass changed:** this report; `TODO_LIST.md` (1 tick, 3 appended rows); `docs/todo/{monitoring,desktop,pipeline,services,stability}.md` (3 tick-only flips through `scripts/tick-todo-rows.sh`, 3 twins of the new rows, 1 `[watch]` row); `CHANGELOG.md` (8 entries); `README.md` (2 counts, 1 port, 1 re-stamp clause); `FEATURES.md` (1 count, 3 rows, header stamp); `AGENTS.md` (CI state line: `hermes-bump.yml`); `docs/status/README.md` (addendum); 1 file moved to `docs/status/archived/`.
- **Scope note:** the dispatch's file list names `TODO_LIST.md` and the living docs but not `docs/todo/*.md`. The library edits here are tick-only flips of rows whose queue twin was already ticked or is ticked now (the TODO System's "edit both" rule) and the twins the routing rules require for every new queue row. No code, config or test was touched.
- **Not done on purpose:** the DMS shell was not restarted; `docs/DOMAIN_LANGUAGE.md` was not edited; the docs-gates battery itself was not run after the write (the pre-flight alone took 4 m 33 s, and the audit-all gate is already red on this corpus per the 2026-11-24 audit and the 97 unharvested reports the queue gate reports).
- **Landing:** three commits carry this pass. The skeleton is `e04516028` (02:14:05). The auto-commit daemon then swept this pass's files twice under heuristic messages: `37330fd2a` (02:41:17; the four living-doc edits `AGENTS.md`, `FEATURES.md`, `README.md`, `docs/status/README.md`, exactly those four, verified with `git show --stat`) and `8a81dc919` (02:44:20; the nine files of the queue, CHANGELOG, report and archive steps, taken while the first footer commit was still inside its pre-commit hook; git refused that commit's ref update, so nothing foreign was rewritten). The footer commit amends `8a81dc919` (HEAD identity checked in the same command; origin is 19 commits behind, nothing is pushed), so `37330fd2a` keeps the four living-doc edits without a footer. `git log --grep 'Task-Queue-ID: 000001a224be508028134990eba300000000' --stat` names the two footer commits.
- **Verification of this pass's own claims:** gatus endpoint count by three independent greps on the live store file; anchor equality by `readlink -f` on both sides plus the newest generation by number; the regression commands with a known-positive control; absence claims name their capture (`rg -c` over the named files, `grep -c` on journal windows, `gh run list`).

## Archive manifest (single file, this pass)

| File                                                                                                        | Decision | Reason                                                                                                                                            |
| ----------------------------------------------------------------------------------------------------------- | -------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| `docs/status/2026-11-24_07-51_task-000001a20c17-redispatch-verify-8099-poller.md` → `docs/status/archived/` | ARCHIVE  | Zero open boxes, item closed on both surfaces, zero references (full and partial name); `docs-gates rows` and `rows --bare` clean before the move |
