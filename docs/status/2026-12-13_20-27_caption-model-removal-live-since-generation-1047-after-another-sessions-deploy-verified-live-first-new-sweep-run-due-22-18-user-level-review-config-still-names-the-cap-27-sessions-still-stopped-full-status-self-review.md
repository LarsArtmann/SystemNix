# Caption model removal live since generation 1047 (deployed at 16:55 by another session) and verified on the running system; the new sweep script's first run under systemd is due at 22:18:20; the user-level review config still names the removed model; 27 sessions still stopped: full status and self-review

**Written:** 2026-12-13 20:27 CET (Sunday), `date` at 20:27:39. HEAD `2dd30ef81` when this file was written (about 20:45); the box and deploy readings were taken under `d3302c474` (20:27, clean).
**Order in force:** status now, then wait. Nothing deployed, started, resumed or ended by me in this run; no commit by me (the daemon commits).
**Session:** the continuation that resumed at 10:46. This report covers 20:27 to 20:50. The two reports before it are the 10:23 and the 14:07 files of the same title family; both end on "not deployed", which stopped being true at 16:55.

## Scope line (read this first)

**Verified in this run (fresh commands, 20:27 to 20:45):**

| Fact | Command or artifact | Reading |
| --- | --- | --- |
| Time, HEAD | `date`, `git rev-parse --short HEAD`, `git status --short` | 20:27:39, `d3302c474`, clean; 36 commits since `c9fc21876` (14:22) |
| Running system | `readlink -f` of `/nix/var/nix/profiles/system`, `/run/current-system` and `/run/booted-system`; `pgrep -f` for deploy and switch processes | profile and running system are both `/nix/store/dkk65zclkxfhrlacb5kyfkig4dp1g9z3-…` (generation 1047, link written 16:55:50); the booted system is still the one of 2026-12-12 22:03; no deploy or switch process |
| The deploy | `/var/log/systemnix-deploys/2026-12-13_16-34-22.log` (803 lines, last written 17:07:10) | started 16:34:22 from a HEAD 3634 s old; activation exit 4 after 12 min 34 s; "✓ Boot-entry anchored" (line 436); deploy exit 0 at 17:07:10 after 1968 s; 156 checks passed and 0 failed; 8 smoke checks failed after the switch (section d) |
| Live daemon config | `/etc/visionreviewd/config.json` | model `gemma-4-e4b-uncensored`, `baseUrl` `http://127.0.0.1:8127/v1`, timeout 12m |
| Live units and ports | `systemctl list-unit-files`, `ss -ltn` | no unit file names `llama-vlm-cap`; `llama-vlm-e4b.socket` is enabled and listening; of 8127, 8128 and 8138 only `127.0.0.1:8127` listens |
| Live sweep script | `systemctl show -p ExecStart health-dashboard-rediscover.service`, `nix-store -q --deriver`, candidates extracted with `sed`, `tr` and `grep` and compared with the two lists of this morning | the unit runs `/nix/store/cr7ypz6j2iyhc4kvxvfi1zdylgmzqii2-health-dashboard-rediscover`, deriver `0ynbyaichw1qma95xkg06pa4i95nm8cp-health-dashboard-rediscover.drv` (the derivation built and run once at 05:11); 94 candidates, identical to this morning's new list; against the old list exactly `llama-chat=8850`, `llama-vlm-cap=8128`, `llama-vlm-cap-backend=8138` and `llama-vlm-e4b=8127` are gone |
| Next sweep run | `systemctl list-timers`, `journalctl -u health-dashboard-rediscover` | last run 2026-12-12 22:18:20 to 22:18:54 with the old script; next run 2026-12-13 22:18:20; the service has not run since the deploy |
| Socket-started instances since 16:30 | `journalctl --since '2026-12-13 16:30'` | `llama-vlm-cap@`: 0 lines; `llama-vlm-e4b@`: 0 lines; `llama-chat@`: 2143 lines, 1070 bridge instances opened and closed by ordinary chat traffic |
| visionreviewd since 16:30 | `journalctl -u visionreviewd`, `systemctl show` | active, 0 restarts; a pass every 10 minutes, each `projects=17 views=0 … reviewed=0`; no line names a model |
| Leftovers | `systemctl show 'system-llama\x2dvlm\x2dcap.slice'`, `du -sh` of the weights directory, `~/.config/visionreviewd/websites.json`, `systemctl --user show -p NextElapseUSecRealtime fleet-review.timer` | an empty slice `system-llama\x2dvlm\x2dcap.slice` is still loaded; the caption weights are on disk (9.2G); the user-level review config (mtime 2026-12-11 01:26; fields model, baseUrl, dataDir, reviewsDir, interval, timeout, sourceURLs, projects) still names `nsfwcaption-qwen3-vl-8b-v3` on `:8128`; its timer next fires 2027-01-01 00:00 |
| Stopped sessions | `/proc/*/stat` state `T` against my stop list; `readlink /proc/<pid>/cwd`; `VmRSS` and `VmSwap` | 27 of my 98 still stopped, 171 MB resident and 2999 MB swapped; they ran in 21 project directories (3 in CV, 2 each in emeet-pixyd, crm, chats and bank-sync, one in this repo) |
| Box | `/proc/pressure/io`, `/proc/loadavg`, `/proc/meminfo`, `pgrep`, guard journal | avg10 55.8 % at 20:27:39, 15.2 % at 20:28:35, 10.4 % to 14.7 % at 20:31; load 33 falling to 24; MemAvailable 87.6 GB, SwapFree 43.7 GB; 60 `crush`, 18 `golangci-lint`, 1 linker; 34 guard trips since 14:09 |
| My change in HEAD | marker strings of this morning in `README.md`, `FEATURES.md`, the runbooks and the code, counted in the working tree, in HEAD and in `08ac29cb4` | all present with the same counts |
| The two doc gates of the change | `nix build .#checks.x86_64-linux.features-drift --no-link` and the same for `doc-counts`, at idle priority | `features-drift` rc 0 at 20:37:02; `doc-counts` rc 1 twice (README said 166 modules where the eval has 167, then 346 gatus endpoints where it has 349) and rc 0 at 20:39:33 after three stamps; before this run `/nix/var/nix/logs` held no build log of either |
| Cause of the doc-counts failures | `git log --diff-filter=A` on the module directories, `nix eval --json` of the endpoint names, `sed -n 1,14p` of the module | `modules/nixos/services/tracking-papers-web.nix` landed 2026-12-12 18:08 in daemon commit `43f2a67ac` without a stamp (not mine); of the three endpoints, Tracking-papers web and Tracking-papers API are that module's, the third was not attributed |
| Doc gates of the todo system | `scripts/check-todo-system.sh`, `scripts/check-doc-links.sh` | both rc 0 at 20:43 with this file, the README addendum, the two re-tagged rows and the three stamps on disk (WARN lines only: 3593 open queue rows over the ratchet cap 3555, 132 queue-library drifts, 159 unharvested reports, none of my three); `nix fmt --fail-on-change` rc 0 on this file |

**NOT verified:**

- The new sweep script under systemd. Its first run is due at 22:18:20 tonight; I did not start it by hand. The reading that closes it: `journalctl -u health-dashboard-rediscover --since '2026-12-13 22:18'` ends with `Result=success`, and `journalctl --since '2026-12-13 22:18' | grep -c 'llama-vlm-e4b@'` prints 0.
- Who ran the deploy of 16:34. The log names no session and no worktree.
- The eight smoke checks that failed after that deploy (section d row 3). Read in the log, not re-checked, not chased.
- A review made with e4b. The daemon still finds no screenshots.
- `nix flake check --no-build --all-systems` over the change. Not run: about 20 GB of evaluation memory and 17 to 25 minutes.
- Why the 27 sessions stopped again (SIGTTIN remains an inference), what they wrote between 09:55 and their second stop, and whether each of their conversations is on disk (4 of the 27 hold a crush database open).
- `checks.x86_64-linux.nix-import-lint`. Not re-run since this morning.
- The projector soak ("all on Qwen4"). Not started; the decision row is open.

## Self-review

| Question | Answer |
| --- | --- |
| What did I forget? | (1) That a deploy on this box does not wait for my question. I asked "when may I deploy?" in three reports while another session's deploy at 16:55 carried the change. (2) To look: between 14:22 and 20:27 I waited as ordered, so the deploy went unnoticed for 3 h 20 min, the CHANGELOG said "deploy pending" for 3 h 40 min, and nobody read the live state of my change in that time. (3) The leftovers that became due with the deploy: the user-level review config and two rows with a lifted blocker. Done at 20:35 to 20:40. (4) The two doc gates of my change: carried as "not built" for 20 hours; each takes 25 seconds when the box lets me. |
| What could I have done better? | (1) Ask for the right thing: not "may I deploy" but "after any deploy, I read the live state"; a report should say what the next reader must check and when (tonight 22:18). (2) Build the two small checks in the first calm minute instead of carrying them. (3) For the 27 stopped sessions: hand over the facts a decision needs (which projects, how much swap) in the first report, not the third. (4) Stamp counts the day a module lands: `doc-counts` was red for 26 hours and nobody saw it, because CI is dark and the daemon commits without hooks. |
| What can I still improve? | (1) Read the 22:18 sweep run. (2) Re-point the user-level review config in a calm window, then read `/v1/models` on 8127. (3) Trash the caption weights once the 13 older generations are gone. (4) Give every deploy-waiting row the check to run after the deploy. (5) Stop the empty leftover slice. (6) Remove my two worktrees and the ad-hoc scripts. (7) A stopped-process line in the session-start probe. |

## a) FULLY DONE

| # | What | Evidence |
| --- | --- | --- |
| 1 | The caption model is gone from the running system: no cap unit file, ports 8128 and 8138 closed, visionreviewd names `gemma-4-e4b-uncensored` on 8127. | `/etc/visionreviewd/config.json`, `systemctl list-unit-files`, `ss -ltn`, read at 20:28; deployed as generation 1047 by the 16:34 deploy, which I did not run |
| 2 | The sweep fix is live: the deployed script is the derivation proven this morning, and its candidate list has no socket port. | deriver and candidate comparison (scope line) |
| 3 | That deploy is anchored: profile and running system are one store path and the boot entry names it. | log line 436, `readlink -f` |
| 4 | `checks.x86_64-linux.features-drift` and `.doc-counts` are green. | rc 0 at 20:37:02 and at 20:39:33 |
| 5 | The doc-counts drift is stamped: README and FEATURES say 167 modules (177 files, 10 helpers) and README says 349 gatus endpoints. | `README.md` line 82 (two stamps), `FEATURES.md` line 29 |
| 6 | The CHANGELOG entry of my change says "live since generation 1047, deployed 16:55". | `CHANGELOG.md` line 13, 20:35 |
| 7 | Two of my library rows no longer claim a lifted blocker: "Trash the removed caption model…" and "Re-point the user-level fleet-review config…" are `[watch]` with dated notes. | `docs/todo/ai-stack.md` |
| 8 | No socket-started vision instance exists since the deploy. | `llama-vlm-cap@` 0 lines and `llama-vlm-e4b@` 0 lines since 16:30 |

## b) PARTIALLY DONE

| # | What works | What is open | Blocker | Effort |
| --- | --- | --- | --- | --- |
| 1 | Sweep fix: deployed and proven once outside systemd this morning | its first run under systemd at 22:18:20 | time | S |
| 2 | visionreviewd on e4b: wired and live | no request has reached the model; the daemon finds no screenshots; a first request cold-loads 8.4 GB | the daemon's screenshot visibility (rows of the 2026-12-11 reports) | M |
| 3 | End to end removal of the caption model | the user-level review config still names it (two fields); the weights (9.2G) stay while 13 older generations exist | a calm window, then the generations | S |
| 4 | Relief of 06:33 | 27 sessions stopped since between 10:20 and after 11:21 | the owner's decision (question 2) | S |
| 5 | Full check of the change | two doc gates green; the full flake check is not run | about 20 GB of evaluation memory in a stormed box | L |

## c) NOT STARTED

1. Reading the 22:18:20 sweep run: it has not happened yet.
2. Re-pointing the user-level review config (two fields). Waits for a calm window.
3. Trashing the caption weights. Waits for the 13 older generations.
4. The projector soak on the chat brain.
5. The audit of what the 27 sessions wrote between 09:55 and their second stop.
6. A stopped-process line in the session-start probe.
7. A quiet mode in the repo.
8. Removal of my two worktrees and of the ad-hoc scripts.
9. The empty leftover slice: stop it or leave it to the next reboot.
10. The eight failed smoke checks of the 16:34 deploy. Not mine, not started.

## d) TOTALLY FUCKED UP

| # | What | Severity | Root cause | Mitigation |
| --- | --- | --- | --- | --- |
| 1 | 27 agent sessions have been stopped for more than nine hours, holding 3 GB of swap, in 21 project directories. | Their work is frozen: 3 in CV, 2 each in emeet-pixyd, crm, chats and bank-sync, among others. | My pause of 06:33 and my resume of 09:55 (job control; inference). | The owner's decision (question 2). |
| 2 | The monthly `fleet-review` will fail on 2027-01-01: its config names the removed model on a closed port. | A scheduled job is broken by my change; 19 days are left. | The config is a runtime copy outside the repo. I filed the re-point for "after the deploy" and did not look for 3 h 20 min after the deploy. | Two fields; I wait for a calm window because the verifying read cold-loads 8.4 GB. |
| 3 | The deploy that carried my change failed eight smoke checks: the llama-chat router (`/v1/models` unreachable on the manifest port), Bank-Sync (unreachable, sync cycles failing, HTTPS 502), the desktop's polkit agent slot unowned ("GUI auth dead"), sshd at 238 % CPU, clickhouse at 1758 journal lines per minute; the CV render smoke was skipped as storm-suspect. The activation itself ended with exit 4. | Not mine. Read in the log at 20:36, not re-checked, not chased. No status report in `docs/status/` covers that deploy. | Unknown. | None by me. |
| 4 | For 3 h 40 min the CHANGELOG said "deploy pending" about a live change and two of my rows carried a lifted blocker; the README and FEATURES counts were three numbers stale since 2026-12-12 18:08 (26 hours). | A red `doc-counts` for every session; stale status in three living docs. | I was waiting as ordered; the session that deployed does not know my rows; the tracking-papers module landed unstamped through a daemon commit. | Stamped and re-tagged at 20:35 to 20:40. |
| 5 | I asked three times for permission to deploy while this box deploys without asking me. | Three reports ended on a question that was not a gate. | I assumed the deploy waits on my word. | Lesson in the self-review. |
| 6 | The box storms on: avg10 55.8 % at 20:27, 34 guard trips since 14:09, 60 agent processes and 18 linters. | The owner's original complaint is unresolved. | Pool concurrency on the desktop machine; decision open since 2026-10-30. | None. |
| 7 | visionreviewd has reviewed nothing since 2026-12-03: 17 projects, `views=0` on every pass. The new model is live and has never been used. | A running service without an input. | Existing rows. | None. |
| 8 | One of the three new gatus endpoints is stamped without a name. | The stamp history is incomplete by one entry. | I did not trace it. | Said so in the README stamp. |

## e) WHAT WE SHOULD IMPROVE

| # | What is suboptimal | Impact | Suggested fix |
| --- | --- | --- | --- |
| 1 | A change that needs a live check after a deploy carries no check in its row. | The sweep fix went live at 16:55 and nobody looked for 3 h 20 min | Every deploy-waiting row names the command and the reading that close it; the session that deploys reads the rows it unblocks |
| 2 | Status markers depend on the author being awake. | "Deploy pending" lived 3 h 40 min in the CHANGELOG; two rows kept a lifted blocker | A deploy prints the rows whose blocker it lifts, or a timer diffs `[blocked:deploy]` rows against the running generation |
| 3 | Doc counts are stamped by hand after the fact. | `doc-counts` was red for 26 hours and the 16:34 deploy went out with it red | Stamp in the commit that adds a module or an endpoint, or make `doc-counts` a pre-deploy gate |
| 4 | A repeated status prompt is answered from the last report instead of the live state. | A headline can be six hours wrong | Start every report with a diff of the live state against the last one; that is what turned "not deployed" into "live" at 20:28 |
| 5 | A question is repeated without being checked against reality. | "When may I deploy" was moot | Before a question goes into a second report, re-read what it presupposes |
| 6 | A pause leaves the owner with a decision that has no facts attached. | The same question three times | The message that reports a pause lists pids, projects and swap |
| 7 | Carried from the 14:07 report: no safe quiet mode; pool concurrency on the desktop machine; a stopped-process line in the probe; one armed deploy watcher at a time. | See that report | See that report |

## f) Things to do next

Impact: C critical, H high, M medium, L low. Effort: S under 30 min, M 30 min to 2 h, L over 2 h. "Where" names the row by title where one exists (line numbers move).

| # | Task | Impact | Effort | Category | Where |
| --- | --- | --- | --- | --- | --- |
| 1 | Read the sweep run of 22:18:20: service `Result=success`, no `llama-vlm-e4b@` instance in the journal afterwards. | H | S | Bug | `docs/todo/services.md` "Health Hub 8-remote federation + rediscover sweep post-deploy verification" leg 5 |
| 2 | Decide the 27 stopped sessions: leave them or end them. | H | S | Decision | question 2 |
| 3 | Decide the pool's concurrency while the desktop is in use, or accept the storms. | C | S | Decision | `docs/todo/stability.md` "Parallel-agent-session concurrency cap" |
| 4 | In a calm window: re-point `~/.config/visionreviewd/websites.json` (model, baseUrl) and read `/v1/models` on 8127. | H | S | Bug | `docs/todo/ai-stack.md` "Re-point the user-level fleet-review config" (watch) |
| 5 | Chase the eight failed smoke checks of the 16:34 deploy (bank-sync, the llama-chat router, the desktop's polkit agent). | H | M | Bug | not harvested: not my work; named in section d |
| 6 | Decide vision on the chat brain: projector soak once, or keep e4b. | H | M | Decision | `docs/todo/ai-stack.md` (the 2026-12-11 row on the Qwen4 projector) |
| 7 | One real review through visionreviewd with e4b, after the daemon can see screenshots. | M | M | Quality | existing rows of the 2026-12-11 reports |
| 8 | Run `nix flake check --no-build --all-systems` once over the change, in a calm window. | M | L | Quality | not harvested: needs a calm window and about 20 GB free |
| 9 | Audit what the 27 sessions wrote between 09:55 and their second stop. | M | M | Bug | `docs/todo/stability.md` "Parallel-agent-session concurrency cap" (second data point) |
| 10 | Trash the caption weights (9.2G) once the 13 older generations are gone. | L | S | Cleanup | `docs/todo/ai-stack.md` "Trash the removed caption model" (watch) |
| 11 | Stop the empty slice `system-llama\x2dvlm\x2dcap.slice`, or leave it to the next reboot. | L | S | Cleanup | nothing filed: cosmetic |
| 12 | Decide whether a quiet mode belongs in the repo; if yes, write it with a selftest. | H | M | Feature | not harvested: owner decision |
| 13 | Add a stopped-process line to `scripts/session-start-probe.sh`. | M | S | Feature | not harvested: idea, ROADMAP fuel |
| 14 | Make a deploy print the rows whose `[blocked:deploy]` blocker it lifts. | M | M | Feature | not harvested: idea, ROADMAP fuel |
| 15 | Stamp doc counts in the commit that adds a module or an endpoint, or make `doc-counts` a pre-deploy gate. | M | S | Quality | not harvested: idea; the 26-hour red is the evidence |
| 16 | Attribute the third new gatus endpoint and complete the README stamp. | L | S | Documentation | not harvested: one history entry |
| 17 | Fix the guard's zone-6 driver bar. | H | M | Bug | `docs/todo/stability.md` (the guard driver row) |
| 18 | Make `nix-import-lint` green again (absent rpi3 netbird secret). | H | S | Quality | `docs/todo/pipeline.md` (existing row) |
| 19 | Render the user-level `fleet-review` config from home manager. | M | M | Quality | not harvested: follows from item 6 |
| 20 | Re-point the `~/.cache/vision-fix/wt2` draft away from `:8128` before anyone ports it. | M | S | Bug | `docs/todo/ai-stack.md` (the dated note on the 2026-12-12 vision row) |
| 21 | Give visionreviewd a way to see its screenshots. | M | M | Feature | existing rows of the 2026-12-11 reports |
| 22 | `hermes-perms-heal`: stop walking all of `/home/hermes` on every restart. | M | M | Bug | `docs/todo/services.md` (existing row) |
| 23 | Add a lint for todo rows and runbooks that name units the tree no longer defines. | M | M | Quality | not harvested: ROADMAP fuel |
| 24 | Record per-device disk utilisation in the session-start probe. | M | S | Feature | not harvested: ROADMAP fuel |
| 25 | Check the upstream `vision-review-agent` activation template for the stale `:8128`. | L | S | Documentation | not harvested: other repository |
| 26 | Remove my two worktrees (`~/.cache/vlm-cap/wt`, `wt3`) and the ad-hoc scripts under `~/.cache/io-now/`. | L | S | Cleanup | not harvested: my scratch; on the word |

Harvest: no queue row was minted and none closed. Library edits: two of my rows re-tagged from `[blocked:deploy]` to `[watch]` with dated notes. Living docs brought current: CHANGELOG (status of the entry), README and FEATURES (module and endpoint counts). Items 5, 8, 11 to 16, 19, 23 to 26 are deliberately not harvested; their reasons stand in the table.

## g) Questions

1. **Continue, or keep waiting?** The same status prompt has reached me three times since 10:23, each ending "wait for instructions". The removal is live; what is left of it is small (the user-level review config, the empty slice, my worktrees), and the 27 sessions wait on you. Do you want me to finish those myself, or keep waiting?
2. **The 27 stopped sessions.** Leave them stopped, or end them? They are your own `crush -y` jobs in 21 project directories (3 in CV, 2 each in emeet-pixyd, crm, chats and bank-sync), holding 3 GB of swap. I cannot tell whether the work they had in flight still matters, and I will not resume them.
3. **The pool against the desktop.** When you are at the machine, should the agent pool be capped or paused by default, and at how many concurrent agents? Pressure read 55.8 % at 20:27 with 60 agent processes and 18 linters.
