# Home Assistant sleep detection live since generation 1080: the first real night spoke the wake-up at 12:13:00; my own deploy from a day-old frozen tree rolled generation 1083 back for 42 minutes and was repaired; the Overview's Sleep tile was never declared

## Scope

**What this report covers:** the session that rewrote the sleep detection of Home Assistant (the phone's own sleep classification, no clock window, a desk witness, a wake-up that is spoken), ported it into the main tree on 2026-12-22, found it live the day after through another session's deploy, read its first real night, and then, on the owner's choice to force a deploy, switched the host to a day-old configuration by mistake and repaired that.

**Verified in this session, each by a command run in it (times CET):**

- Tree: `git rev-parse --short HEAD` printed `07a82bef5` at 19:58 and `b259bd302` at 20:42 on 2026-12-23 (the daemon and other sessions committed in between). The report describes that head and the uncommitted edits listed under b.
- Port: `git apply --3way` of both patches returned 0 on `10b8a4b47` at 07:07 on 2026-12-22; the daemon committed 19 files as `be1090f6c` at 07:08; the new files are tracked (`git ls-files`, 3 of 3).
- Gates on the final change (worktree at `89bb23a19` plus the patch, 2026-12-21 17:33 to 17:46; the combined tree at `e73d40ddd` plus both patches, 2026-12-22 06:50 to 06:57; the frozen tree at `e4522f90d`, 08:14 to 08:18): formatter rc 0, config gate rc 0, toplevel evaluation rc 0, `CASES=hasleep-control` rc 0, `CASES=hasleep` rc 0 with 7 of 7 PASS, `registry-matrix-drift`, `doc-counts`, `features-drift`, `statix` rc 0 each. `deadnix` and `nix-import-lint` were red on findings in files of other sessions (named under d).
- The real thing on a scratch instance: unit `ha-sleep-scratch-run6` on 2026-12-21, "26 passed, 0 failed of 26".
- The witness wrapper under the evaluated unit's properties: transient unit `desk-activity-probe` on 2026-12-22 from 08:01 to 08:10, state file read every 10 s (heartbeat 15 s) and `/proc/<pid>/fd` read through sudo (16 input devices open).
- Live: the profile links read at 18:03 on 2026-12-23 (`system-1080-link` of 2026-12-22 17:46 is the first with `desk-activity.service`); the state history of the night read from `/var/lib/hass/home-assistant_v2.db` between 19:05 and 19:30; the journal of the unit read at 19:35 (19,350 lines since 2026-12-22 17:30, 10 starts, 0 template errors, 0 invalid config); the witness file read at 19:01; the loader's preferred entry read at 20:02 on both disks.
- The two deploys: `/var/log/systemnix-deploys/2026-12-23_17-29-54.log` (mine, `deploy exited code=3`) and the console log of the repair (`~/.cache/ha-sleep/build/repair-console.log`, rc 0 at 18:45:24, profile `system-1085`).

**NOT verified here, and why:**

- The `/sleep-overview` page and the Overview in a browser: both need the owner's sign-in; the absence of the Sleep tile is read from code only.
- The wording of the greeting: the trace of the 12:13:00 run is gone (Home Assistant keeps five); what is recorded is the clip (Piper, 12:13:00), the speaker playing it from 12:13:02 to 12:13:08 and its length of 5.6 s.
- What the older configuration did to each service during the 42 minutes of the rollback: not assessed; the failed units before and after are listed, their runs in between are not.
- Three nights against what the owner says: one night exists.
- Why five settling periods ended: read for one (the phone in use at 06:31), not for the other four.
- The scratch proof as a VM test under `nix flake check`: not built.
- The deploys of the other sessions on 2026-12-22 and 23 (generations 1081 to 1083): only their generation records were read.
- The Hydra failure beyond the error text in its database.
- Whether origin holds the commits of this session: not read.

## a) FULLY DONE

1. **The sleep detection without a clock window, in tree and live.** The state is settled, confirmed, follows stirs and ends at the wake-up from the phone's `Sleep confidence`, its awake reports, its lock and screen state, its motion and zone, the feed's freshness and the desk witness; `nightStart`, `earliestWake` and `dayStart` are gone. Files: `modules/nixos/services/home-assistant-sleep.nix`, `home-assistant-sleep.jinja`, `_home-assistant-desk-activity.nix`, `home-assistant-desk-activity.sh`. Evidence: commit `be1090f6c` (2026-12-22 07:08), live since generation 1080 (Home Assistant started 2026-12-22 17:38:51), carried by another session's deploy.
2. **The guards.** Seven negative legs in the `hasleep` group with a green control (`~/.cache/ha-sleep/build/neg-hasleep.log`, `neg-control.log`): a dashboard tile naming an unknown entity, a confirm window not longer than settle, a confidence not above the awake threshold, an arousal window under three minutes, a missing macro, a bare macro call, an unknown trigger key.
3. **The proof by the real thing, in tree.** `scripts/home-assistant-sleep-scratch.sh` with `tests/home-assistant-sleep-scratch/cfg.nix` starts Home Assistant 2026.12.2 from the deployed unit's package on a scratch directory and drives two nights: 26 of 26 checks.
4. **The witness in its real sandbox, and live.** Heartbeat every 15 s, sixteen seat devices open, the file world-readable; live, it recorded the owner's input from 18:23:57 to 18:32:13 on 2026-12-23.
5. **The wake-up spoken, once, on the first real night.** State rows of 2026-12-23: `script.lars_wake_up` on at 12:13:00, `script.announce` on at 12:13:00, a Piper clip at 12:13:00, the Nest Audio `playing` from 12:13:02, idle at 12:13:08, duration 5.6 s; wake time 12:08:40.
6. **The repair of my own rollback.** A deploy of `60506c8f8`, the commit generation 1083 was built from, from a new frozen worktree: generation 1085 with the same system derivation as 1083 (`51lv2dnv40d3hh73f202ws7`), profile and boot entry anchored (preferred entry `nixos-de6f060a…+3.conf` boots the running system on `/boot` and `/boot-mirror`, read at 20:02).
7. **Documents.** Runbook `docs/services/home-assistant.md` (Sleep section with the first night under Live, six trap bullets), `docs/DOMAIN_LANGUAGE.md` (Sleep section, the scratch instance row), `FEATURES.md`, the changelog entry, the lesson in `AGENTS.md`, the registry matrix. Committed: all four (the changelog and the todo row with `752849fbb` at 19:08, the runbook's Live line and the `AGENTS.md` bullet by the daemon at 20:02:31, read back from `git show HEAD:<file>` at 20:42).
8. **Cleanup.** Five worktrees removed (`git worktree list` names none under `ha-sleep/`), the stray file, the tokens and the credential stores of two scratch instances trashed and purged (0 left).

## b) PARTIALLY DONE

1. **The stamps.** All four are committed (runbook, changelog, todo row, agent guide). What waits for the daemon at 20:42 is this report's own work: the queue twin, the two library rows, the report and its index entry (a commit pause of another session is held). Effort: S (none, once the lease lifts; a read of `git show HEAD:<file>` confirms).
2. **The watch row "read the first start and the first nights".** Done: the first start (journal, entities, battery section 29), the first night. Open: three nights with bedtime, wake time and time in bed matching what the owner says. Blocker: time and the owner's account. Effort: S per night.
3. **"Measured sleep".** The tile shows the phone's `Sleep segment` in minutes: 72 on the first night, beside 5 h 28 min that the house recorded from "Sleep now" at 06:40:05 to the pick-up at 12:08:40. Which of the two is the night's sleep is not known. Effort: M.
4. **The battery of the repair deploy.** PASS 241, FAIL 5, SKIP 3, WARN 15; the five failures are in files and services of other sessions (under d). Not mine to fix, and not closed.
5. **The queue twin of the deploy guard.** Minted in this report under the incident exception; the guard itself is not written.

## c) NOT STARTED

1. **The Overview's Sleep tile.** Queue row "Sleep tile of the Overview: two lines read an option no module declares" (`TODO_LIST.md`, library `docs/todo/services.md`), filed by another session on 2026-12-22: not picked up in this session. Priority: the highest of this report, it is user-visible.
2. **The guard in `scripts/deploy.sh`** against a tree older than the running generation (library row widened in this report, queue twin minted). Priority: high; two instances in two days.
3. **The scratch proof under `nix flake check`** as a VM test of the module (library row, queue twin still owed). Priority: medium.
4. **A runbook paragraph on reading a night** from the state history (the database facts this session had to find: only `last_updated_ts` holds a time, a bound needs the `utc` modifier, a row exists only for a change). Priority: medium; the watch row needs it three times.
5. **The decision on the greeting's content** (library row, `[decision]`): untouched.

## d) TOTALLY FUCKED UP

1. **I rolled the host back for 42 minutes.** Severity: high, silent. The owner chose "force past the gates" for a deploy that was no longer needed: the change had been live since the day before. The session paused for 29 hours between the choice and the call, and the call deployed the worktree frozen at `e4522f90d` (2026-12-22 11:42). The host ran generation 1083, built from `60506c8f8` (2026-12-23 12:18), 253 commits newer. The switch (17:40:39) replaced the newer configuration with the older one; the script printed "No new profile generation (system-1083 unchanged, config already active)", which named the profile, not the commit, and I read the deploy's output as a re-apply before I read the generations. Root cause: no step of mine compared the frozen commit with the running system, and the script has no such gate (the library's deploy row of 2026-12-22 asked for a warning on the age of a frozen tree; its queue twin was owed). Mitigation and repair: a deploy of `60506c8f8` started at 18:11:56, Home Assistant restarted at 18:23:07; the rollback lasted from 17:41 to 18:23. Not assessed: what the older configuration did to each service in those minutes. Recorded as a lesson in `AGENTS.md` and in the widened library row.
2. **The Overview never had its Sleep tile.** Severity: medium, user-visible, mine. `modules/nixos/services/home-assistant.nix` lines 2531 and 2532 read `config.services.home-assistant-sleep`, a name no module declares (the module declares `services.home-assistant.sleep`), with `or false`: the flag is always false, so the Overview gets neither the Sleep tile and its shortcut (lines 2621 to 2623), nor the state's label (2578), nor the state entity among the Overview's known entities (1290) and the sleep dashboard among the paths a shortcut may open (1301). Written with the first version (`1cfd5fdae`, 2026-12-18) and alive through every gate of this session: the evaluation stays green on `or false`, the scratch proof drives automations and helpers, not the Overview, and no check looks for the tile. Found by another session (report of 2026-12-22 21:12, section d7) and queued; I did not read that queue row. Root cause: a hyphen for a dot, and no assertion on the thing the user sees.
3. **"Measured sleep" may show the wrong number.** Severity: unknown until read. 72 minutes against 5 h 28 min on the first night. Root cause: not known (what the phone's `Sleep segment` state means over a night was not read).
4. **The first deploy's battery: exit 3** (PASS 236, FAIL 8, SKIP 4, WARN 16), the repair's five failures: all in files and services of other sessions, none in the sleep change: `llama-embeddings` answers 503 on `:8848` and takes 104 % of a core; the CV scan found no `done: scanned=` line in 26 hours; Hydra's `systemnix-evaluates` fails because `services.storage-collector.package` fetches `collector-utils` at `18f52c81`, which GitHub answers with 404 (read from Hydra's database at 18:5x; the library row of 2026-12-23 carries the same read); the first run also had SigNoz without alert rules (`signoz-provision` failed, `signoz-retention` failed on an HTTP 401) and a journal flood from `cv-server` and `crm-server`. On the host at 19:33: three failed units (`pim-sync`, `crm-alarm-projection-lag`, `service-health-check`).
5. **Two lint checks are red in the main tree for reasons outside this change:** `deadnix` on an unused binding in `tests/test-overview.nix:31`, and `nix-import-lint` on three dangling references to encrypted files that exist nowhere in the tree (`platforms/nixos/broadwell/forgejo-runner.nix:70`, `platforms/nixos/rpi3/default.nix:363` and `:368`). Both were read in the dry-run worktree and in the frozen deploy worktree.
6. **My own errors of the session**, each caught in the session and each a cost: a cleanup script tested a list through `git worktree list | grep -q` and removed nothing (the pipefail race this repository already teaches); a database bound built with the `localtime` modifier read a window two hours late until a phone timestamp in the rows disagreed with the clock; two heredocs in the tool shell swallowed the lines after them and left a script that did not parse; a deploy command chained behind a failing `date` never started; a script exported a PATH whose `sudo` is the store binary without the setuid bit; a mis-quoted redirect left a root-owned file named `|` on disk for three days; and the boot entry read printed "MISMATCH" twice before it compared the right things (the entry file's boot-counting suffix, the `init` suffix).

## e) WHAT WE SHOULD IMPROVE

1. **A deploy must not be able to roll the host back by accident.** `scripts/deploy.sh` should compare the tree's commit with the revision of the running generation (`/nix/var/nix/profiles/system/sw/bin/nixos-version --json`) and refuse an older tree unless a token names a deliberate rollback, beside the age warning the library row already asks for. Impact: two instances in two days, one of them a real rollback. Fix: the widened row, with fixture legs.
2. **The deploy script's "config already active" line should say what it compared.** It named the profile while the running system was another commit; one line naming both commits would have shown the rollback at once.
3. **Every user-visible surface of a feature needs one check that looks at the surface.** The Overview's tile list is evaluated nowhere; an eval assertion or a fixture on the rendered tile list, and one screenshot of the Overview in the proof, would have found the missing tile on the first day.
4. **The scratch proof should grow the Overview.** It has a real frontend in the package: one check that the frontend's store holds the Sleep tile after setup.
5. **A session that returns from a pause re-pins before anything irreversible**: clock, head, tree, live generation. The lesson is in `AGENTS.md`; the guard under 1 is what makes it hold when nobody remembers.
6. **Reading a night should be one command.** The facts are in this report and nowhere in the runbook; the watch row asks for the read three more times. Fix: the runbook paragraph, then a small script if it is read often.
7. **My shell hygiene in the tool shell**: write scripts with the file tool, not with nested heredocs; never a `grep -q` on a long list under pipefail; a chain that must run whatever happens is joined with `;`. The first two are already lessons of this repository and I paid for them again today.
8. **A state that cannot be told apart should say why.** "no decision" beside the state (already a trap bullet) cost me two reads tonight; the trace of the 12:13:00 run is gone because five are kept. A cheap fix: the tick writes its verdict into one attribute of the state entity, so a night can be read without the trace.
9. **The queue row in my own domain sat unread for a day.** The Sleep tile defect was queued on 2026-12-22 under my module's name; a session that owns a module should grep the queue for the module's name at its start.

## f) Things to get done next

Ranked by impact. Routing: "row" means a row exists; "minted" means this report created it; "library" means library only, no queue row; "not harvested" means deliberately left out of the queue, with the reason.

| # | Task | Impact | Effort | Category | Routing |
| --- | --- | --- | --- | --- | --- |
| 1 | Fix the two option names in `home-assistant.nix` (lines 2531, 2532), evaluate the Overview with the sleep module on, build the config gate, deploy, and look at the Overview in a browser | Critical | S, plus a deploy | Bug | row exists (queue and library); the deploy needs the owner's wait-or-force |
| 2 | Write the guard in `scripts/deploy.sh` against a tree older than the running generation, with the age warning and fixture legs | High | M | Bug | library row widened, queue twin minted |
| 3 | Read three nights against what the owner says (bedtime, wake time, time in bed) and write the verdict under Proven | High | S per night | Feature | row exists (watch) |
| 4 | Read what the phone's `Sleep segment` delivers over one night (state, attributes, timing) and decide what "Measured sleep" shows | High | M | Bug or feature, after the read | added to the watch row of the thresholds |
| 5 | Let the tick write its verdict into an attribute of the state entity, so a night reads without the trace | Medium | S | Quality | not harvested: an idea of this report, to be decided with 4 |
| 6 | Run the scratch proof under `nix flake check` as a VM test of the module | Medium | L | Quality | row exists (library, queue twin owed; not minted: no row closed besides the incident's) |
| 7 | Add one check for the Overview's tile list (eval assertion or fixture) and one screenshot of the Overview to the proof | Medium | M | Quality | not harvested: it is the test half of 1 and should be written with 1 |
| 8 | Write the runbook paragraph on reading a night from the state history | Medium | S | Documentation | not harvested: done with 3, same session |
| 9 | Make the deploy script's "config already active" line name the tree's commit and the running system's revision | Medium | S | Quality | part of 2 |
| 10 | Read the wording of the greeting once (the script's template with a real helper state, or a recorded announcement) | Medium | S | Feature | row exists (decision on the content) |
| 11 | Grep the queue for the module's name at the start of a session that owns it | Medium | S | Process | not harvested: a habit, stated under e9 |
| 12 | Confirm that the daemon carries this report's harvest (queue twin, two library rows, report, index entry) into a commit | Low | S | Documentation | happens by the daemon; read `git show HEAD:<file>` |
| 13 | `llama-embeddings`: 503 on `/health` and 104 % of a core in both batteries | Medium | S or M | Bug | not harvested: another session's service, not read here |
| 14 | `cvagent-scan`: no `done: scanned=` line in 26 hours, 23 of 31 repository scans failed | Medium | M | Bug | not harvested: another session's service |
| 15 | Hydra `systemnix-evaluates`: the `collector-utils` fetch answers 404 | Medium | S | Bug | row exists (queue and library, updated by another session on 2026-12-23) |
| 16 | Three failed units on the host at 19:33 (`pim-sync`, `crm-alarm-projection-lag`, `service-health-check`) | Medium | S | Bug | not harvested: rows were not looked for |
| 17 | `tests/test-overview.nix:31`: unused binding `ports` (the `deadnix` check is red in the main tree) | Low | S | Cleanup | not harvested: another session's file |
| 18 | Three dangling references to encrypted files (`nix-import-lint` red in the main tree) | Low | S | Cleanup | not harvested: another session's files |
| 19 | Battery section 29 could also report the sleep state and the wake time helper, so a night's end is visible in a deploy log | Low | S | Feature | not harvested: an idea, worth it after 3 |
| 20 | The companion app's other sleep-related sensors (`do_not_disturb`, `last_reboot`, the `light` and `motion` attributes of the confidence) as further witnesses | Low | M | Feature | not harvested: an idea for ROADMAP, nothing asks for it |

**Harvest of this section (done while writing):** the owed queue twin of the deploy guard was minted as the queue's last `pipeline` row, with the library row in `docs/todo/pipeline.md` widened to the second instance and the refusal; the watch row of the thresholds in `docs/todo/services.md` carries the question of item 4. Nothing else was minted: the queue's rule is to close as many rows as a session mints, and the one exception, an incident, covers only the rollback. Items 5, 7, 8, 9, 11 and 19 are deliberately not in the queue: each is done together with an item that has a row or is a habit; items 13 to 18 belong to other sessions and were not read beyond what the batteries and the lints printed; item 20 is ROADMAP material.

## g) Questions I can not answer myself

1. **The Sleep tile fix ends in a deploy.** Fix it now and deploy again with the gates forced, or fix it in the tree and wait for a deploy of any session to carry it? I will not force a second time without your word.
2. **What did you sleep on the night of 22 to 23 December?** You pressed "Sleep now" at 06:40:05 and picked the phone up at 12:08:40; the phone's own `Sleep segment` says 72 minutes. Was the greeting at 12:13 right, and should "Measured sleep" show the phone's number or the house's 5 h 28 min?
3. **The wake-up toggle was on for the whole first night,** though the first nights were meant to be recorded only, and the period from 03:06 to 03:44 stayed silent at 35 minutes (under the three hours of `announceAfterMinutes`). Is that the behaviour you want for a short early sleep, or should a period under three hours be greeted too?

## Self-review

**What did I forget?**

- To look at the thing the user sees. Every proof of this session drove helpers, automations and state; none looked at the Overview, so a tile that never existed passed a week of gates.
- To read the queue for my own module's name. The Sleep tile row waited a day.
- That a "deploy" can be a rollback. I checked the gates, the holder, the pressure and the frozen tree; I did not check what the host already ran.
- To name the sleep-overview page and the greeting's wording as unread until I wrote the scope line.

**What could I have done better?**

- Read the generations before firing, not after: one `nixos-version --json` on the profile link would have shown that the change was live and the deploy needless.
- Written the read scripts for the night once, correctly, instead of five times: the time columns, the bound direction and the suffix of the entry file each cost a round.
- Asked the wait-or-force question with the live generation in it. "The change is live since yesterday; there is nothing to deploy" was the true state at 11:44 on 2026-12-22 already, and I did not know because I had not looked.

**What could I still improve?**

- The guard in the deploy script (item 2), so that the next pause cannot do what mine did.
- The checks that look at surfaces (items 1 and 7), so that the next tile cannot be missing for a week.
- The verdict in the state entity (item 5), so that the next night reads in one query.
- My patience with the clock: every wrong number tonight came from a read whose shape I assumed.
