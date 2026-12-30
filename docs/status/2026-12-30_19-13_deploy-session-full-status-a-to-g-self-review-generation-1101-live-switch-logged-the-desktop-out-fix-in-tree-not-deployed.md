# Deploy session of 2026-12-30: full status a to g and self-review. Generation 1101 is live, its switch logged the desktop out, the fix is in tree and not deployed

**Scope:** this session only, 06:41 to 2026-12-30T19:13:11+01:00 on 2026-12-30: the owner's `deploy a new version` (two pasted failed attempts), the two keep-going builds, the deploy of generation 1101, the logout of the live desktop and its recovery, the fix, its pins and its documents. Evidence of the deploy and the incident: [./2026-12-30_18-14_deploy-generation-1101-live-and-anchored-switch-logged-the-desktop-out-login-screen-restored-fix-in-tree-not-deployed-status-self-review.md](./2026-12-30_18-14_deploy-generation-1101-live-and-anchored-switch-logged-the-desktop-out-login-screen-restored-fix-in-tree-not-deployed-status-self-review.md) (sections a to g). This report was not researched beyond that; the few reads behind its state table are listed under it.

**Written at** 2026-12-30T19:13:11+01:00 on `fb5093858`, on the owner's request (a full status update with a self-review, then wait for instructions). Live state re-read at 19:06: generation 1101 (`434a65009`) is the profile, the newest and the running system; the greeter session `c4` is active since 16:35:00; `niri.service` is inactive, so the owner has not logged in again (the pointer moved at 17:04:27). Master did not build evo-x2 at 18:27 (`0bb99ff81`): `The option definition services.forgejo.dump ... no longer has any effect`, another session's nixpkgs bump against `modules/nixos/services/forgejo.nix:492`. Not re-read since.

## 0. Self-review

### What I forgot

1. **The live session.** Before the launch I diffed the units of generations 1100 and 1101, filed `niri.service` as a store-path change, and never asked what a switch does to a running desktop when it restarts the compositor's unit. The answer was in the tree: the module's own comment and the display-manager section of `docs/agents/desktop.md`. I had not read the desktop runbook before launching a deploy that changed the desktop.
2. **To watch the deploy.** I ran it as one blocking call from 14:02 to 15:26 and read its log afterwards. The line `stopping the following user units: ... niri.service` was in that log at 14:11:10.
3. **The lint legs the daemon skips.** My fix went in through `chore: auto-commit` commits, which carry no hook. I ran the legs at 18:59 only, after the close-out: `nix fmt -- modules/nixos/desktop/niri-config.nix --fail-on-change` reports 0 changed; the tree-wide `statix` check builds; `deadnix` is red on two files I did not touch; `dprint check` is clean on my documents.
4. **To persist the mutation legs.** The two flags are pinned by assertions and were proven by legs that exist only in this session's transcript.
5. **The battery after the recovery.** The `Desktop` and `Service Sanity journal` legs have not been run again since the greeter came back; I verified the greeter by hand.
6. **The units the dead session left behind.** Read at 18:34 and left alone: `activitywatch-watcher-aw-watcher-window-wayland.service` (`start-limit-hit`, 101 restarts), `push-stall-watch.service`, `xdg-desktop-portal-gtk.service`.

### What I could have done better

1. **The launch.** A switch that changes the compositor's unit is a logout. I could have launched with the owner logged out, or from a tree that already opted the two units out, or at least have said "this switch will log you out" before 14:02.
2. **Detection.** With the log read every few minutes the logout was visible at 14:11 and the recovery could have started then. It started at 16:30.
3. **Triage speed.** The recovery recipe (stop `graphical-session.target`, then restart the display manager) is in the module's own comment. I reached it after about fifteen journal reads; the runbook's section title was the pointer.
4. **Commit hygiene.** The daemon-pause lease exists for a change that must carry its own message. My fix now rides heuristic commits and its "why" lives in the assertion messages, the runbook, the CHANGELOG and the report.
5. **Output volume.** Tool output long enough to read twice went to the context more than once; the session was compacted three times and cut twice.
6. **The standing failures.** I carried "the llama embeddings and reranker units are stopped by the owner" from the reports of 2026-12-27 and 28 without reading the units myself.

### What I can still improve

1. Persist the two mutation legs (section f, item 2).
2. A pre-deploy leg that names the user-session units a switch will restart and refuses while a graphical session is active (section f, item 1).
3. Run a deploy as a job whose log is read every few minutes, with the turn kept alive.
4. Run the `Desktop` and `Service Sanity` legs of the battery once more, and read the first login after the recovery (the heal through PAM, the three failed units, the polkit agent).
5. Take the lease before the first edit of the next change that must carry its own message.

## a) Fully done

| #  | What                                                                                                                                                                                                                                                                                                                                                                                                                                                        | Evidence                                                                                                  |
| -- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| 1  | Every failing derivation of the evo-x2 toplevel enumerated in one pass, twice: the main tree from 06:59 (2887 derivations) and a clean detached worktree at `434a65009` (51 left)                                                                                                                                                                                                                                                                           | keep-going logs under `~/.cache/deploy-2026-12-30/`; second pass rc=0                                     |
| 2  | The five crate fetchers that failed by name resolution during the storm realised by hand (`crate-inventory-0.3.25.tar.gz`, `crate-interpolator-0.5.0.tar.gz` and three more), and the cascade named (`vendor-cargo-deps`, the `vendor-registry` of monitor365, ciview)                                                                                                                                                                                      | first and second transcript                                                                               |
| 3  | The two deterministic failures of the morning attributed, each fixed by the session that owned it: `taskwarrior-3.6.0` (`failed to select a version for the requirement clap = "^4.3.11" (locked to 4.6.7)`, upstream NixOS/nixpkgs#608140, fix in review as #608888) and the `media-atlas` unit scripts (a stale generated `docs/catalog/domain.d2` behind the input's `TestCatalogArtifactsCurrent`; `doCheck = false` override, `be2ed1494` at 06:41:27) | deploy logs 06:02, 06:21; `git show be2ed1494`                                                            |
| 4  | A clean deploy worktree at `434a65009`, built to the end before the launch, so the deploy built committed bytes only                                                                                                                                                                                                                                                                                                                                        | worktree keep-going log                                                                                   |
| 5  | The deploy, with the owner's own forced command: generation 1101 live since 15:11, profile `system-1101-link`, boot entry anchored on `/boot` and `/boot-mirror` through deploy.sh's self-repair                                                                                                                                                                                                                                                            | `/var/log/systemnix-deploys/2026-12-30_14-02-13.log` (1388 lines, `deploy exited code=3 ... after 5038s`) |
| 6  | Battery: pre-deploy 158 passed, 0 failed; post-deploy 252 passed, 6 failed, 3 skipped, 13 warnings, `STANDING: 4`                                                                                                                                                                                                                                                                                                                                           | the same log                                                                                              |
| 7  | The desktop incident recovered: stale session target stopped 16:30:19, the old session's orphaned browser ended 16:33:40 (eleven processes, by scope name), display manager restarted 16:34:52, greeter at 16:35:00                                                                                                                                                                                                                                         | user and system journals; `loginctl session-status c4`                                                    |
| 8  | Root cause fixed in tree: `X-RestartIfChanged=false` on `niri.service` (`modules/nixos/desktop/niri-config.nix:160`) and `restartIfChanged = false` on the gate (`:251`), pinned by two assertions (`:103`), both proven by a control and two mutation legs in a worktree                                                                                                                                                                                   | `38c1828b3`, `4222967d2`; `niri-fix-eval.log`                                                             |
| 9  | Runbook lesson, report with README row, queue tick of the sticky-env gate row, one queue row minted (the display watchdog), one `[blocked:deploy]` library row, one CHANGELOG bullet                                                                                                                                                                                                                                                                        | `0a85c1688`; the 18:14 report; `TODO_LIST.md:1380`, `:1383`                                               |
| 10 | Gates at 18:16: `bash scripts/check-todo-system.sh` `OK: TODO queue/library structure clean` (132 drift and 204 unharvested warnings, older classes); `bash scripts/check-doc-links.sh` `OK`                                                                                                                                                                                                                                                                | gate output                                                                                               |
| 11 | Cleanup: the deploy worktree removed, no transient unit and no process of mine left, the live state re-pinned at 18:34 and 19:06                                                                                                                                                                                                                                                                                                                            | `git worktree list`, `systemctl --user list-units`                                                        |

## b) Partially done

| # | What is there                                                            | What is missing                                                                                                                                              |
| - | ------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1 | The fix is on master and proven by evaluation and mutation legs          | It is not live: master does not build evo-x2 since another session's nixpkgs bump (18:27). No switch has run with it                                         |
| 2 | The two assertions fail exactly their own flag (legs run 17:07 to 17:19) | The legs are not in `scripts/negative-test-lints.sh`                                                                                                         |
| 3 | The greeter is back and stable since 16:35 (2 h 31 min at 19:06)         | The battery's `Desktop` and `Service Sanity journal` legs were not run again; the login-phase heal and the greeter reap are unproven until the owner logs in |
| 4 | The desktop is documented (runbook bullet, report, CHANGELOG)            | The deploy rule itself (a switch restarts changed user units) is not in AGENTS.md's Build and Deploy section                                                 |
| 5 | Four standing battery failures read and left alone                       | Their cause was not read by me in this session                                                                                                               |
| 6 | My change is committed                                                   | In heuristic daemon commits, without its message                                                                                                             |

## c) Not started

1. The pre-deploy leg of section f, item 1.
2. The audit of the other user units a switch restarts under a live session (`helium.service` hit its start limit at 14:12:18 in the dying session; `dms.service`, the portals, PipeWire, smart-audio, `niri-session-manager` were not read).
3. The SDDM side: why `sddm-helper exited with 1` leaves no greeter (the watchdog row names the question; nothing was read in SDDM's source).
4. The display watchdog's third scenario (queued at 18:14, not begun).
5. The reboot for kernel 7.4.0 (the owner's; `nix run .#pre-reboot-check` first).
6. `ha-touchpad-driver-<n>.service`: transient units that start a Helium instance every few minutes, each gone after 8 to 15 minutes, not declared in this tree. Noticed, not researched.
7. FEATURES.md: no feature changed, nothing to do.

## d) Totally fucked up

1. **I logged the owner out.** I launched the deploy at 14:02 with a nine-day session live, after looking at the unit diff and calling the compositor's change a store path. The switch restarted `niri.service` at 14:11:10, the gate's stop scrubbed `XDG_SESSION_ID`, niri's restart was skipped, and the screen was black until 16:35: 2 h 24 min.
2. **Seventy-five of those minutes I waited.** One blocking call, no log read, while the owner sat in front of a black screen. I had planned the foreground call to keep control of the deploy and gave up the one thing control was for.
3. **Then 64 minutes of triage** before the first recovery step, against a recipe that stood in the module's own comment. Careful, and too slow.
4. **The session's shape.** Twelve hours, three compactions, two cuts, for a deploy that needed two builds and one flag.

## e) What we should improve

1. **The pre-deploy battery should know about the session.** One leg that diffs the user units of the running and the new toplevel and refuses while a graphical session is active would have turned this incident into a three-second refusal (section f, item 1).
2. **A deploy is a job to watch, not a call to wait on.** Read the log every few minutes for the user-unit transaction, the switch and `status 4`.
3. **An assertion is born with its legs.** Two more assertions without a persisted negative group is the pattern the `haoverview` lesson of 2026-12-17 warns about.
4. **SDDM's silence.** A session that ends without a greeter is invisible to every check we have: connectors enabled, display manager `active`, one line in its own log.
5. **The calm gate inside a switch.** `post-crash-calm-gate` refused for its full 60 minutes inside the activation and the switch ended with status 4. Every activation under a storm costs an hour.
6. **Standing failures dilute the exit code.** Four `llama.cpp` legs failed in eight batteries in a row; a battery whose red is normal teaches its readers to skip it.
7. **The daemon commits without the hook.** Today: `deadnix` is red tree-wide on two bindings of other sessions, and `TODO_LIST.md` has seven formatter hunks of other sessions. Every hand commit is refused by the hook until those are fixed.
8. **Session units on a switch in general.** The tree opts a few units out by hand (`platforms/nixos/system/networking.nix`, now the two niri units). There is no list of what a switch may restart under a live desktop.

## f) Up to 50 things to get done next

Harvest state in brackets. Queue and library rows were written in the same command as this report; the gate output is quoted in the close-out.

1. **Pre-deploy battery: name the user-session units the switch will restart and refuse while a graphical session is active** (diff of `etc/systemd/user/*.service` between the running and the new toplevel; exit 12 with a named override). [harvested: queue row and `docs/todo/pipeline.md`]
2. **Persist the mutation legs of the two switch-restart flags** as a negative-test group (control and two fail legs). [harvested: queue row and `docs/todo/desktop.md`]
3. **Audit the user units a switch restarts mid-session** (`helium.service`, `dms.service`, the portals, PipeWire, smart-audio, `niri-session-manager`): per unit, restart or opt out. [harvested: `docs/todo/desktop.md`, library row]
4. **Deploy the fix** with the next master deploy that builds, then run its `[blocked:deploy]` verification row. [harvested at 18:14: `docs/todo/desktop.md:206`; blocked on item 5]
5. **Master's evo-x2 build**: `services.forgejo.dump` no longer exists in the nixpkgs of another session's bump while `modules/nixos/services/forgejo.nix:492` still sets it. [deliberately not harvested: another session's wave in flight; flagged to the owner]
6. **Display watchdog: a third scenario for a session that ended without a greeter.** [harvested at 18:14: queue row]
7. **SDDM: why no greeter follows a session end.** [deliberately not harvested: subject of question 3]
8. **After the owner's next login**: the heal through PAM, the greeter reap, the polkit agent, the three failed units and who starts the ActivityWatch window watcher at login. [harvested: added to `docs/todo/desktop.md:206`]
9. **Run the `Desktop` and `Service Sanity journal` legs of the battery once more** now that the greeter is back. [deliberately not harvested: a one-off read of this session, owed with the close-out]
10. **Reboot for kernel 7.4.0**, after `nix run .#pre-reboot-check`. [owner]
11. **The four standing `llama.cpp` battery failures**: fix the units, or teach the battery to read a stopped posture as expected. [existing rows in `docs/todo/ai-stack.md` from the 2026-12-27 and 28 reports; not re-read in this session]
12. **`post-crash-calm-gate` inside a switch transaction** (activation 1 h 02 min). [deliberately not harvested: a decision row on that gate exists as far as I recall; not re-read in this session]
13. **Tree-wide `deadnix` red**: `modules/nixos/services/integration.nix:42` (`discordAlert`) and `pkgs/television.nix:91` (`lanBroadcast`), unused bindings of other sessions. [deliberately not harvested: foreign files in flight; flagged]
14. **`TODO_LIST.md` under dprint**: hunks at lines 483, 486, 810, 849, 1306, 4231, 4247, none of them mine. [deliberately not harvested: foreign rows; flagged]
15. **Commit messages of the fix.** [question 2]
16. **The deploy rule in AGENTS.md's Build and Deploy section**: a switch restarts changed user units, and a compositor restart is a logout. [mine, next edit; the runbook bullet exists]
17. **`activitywatch-watcher-aw-watcher-window-wayland.service`**: after a logout longer than its start-limit window nothing starts it at login, as far as its unit properties say (`WantedBy=activitywatch.target`, already active). [folded into item 8]
18. **`ha-touchpad-driver-<n>.service`**: who starts a Helium every few minutes, and why for 8 to 15 minutes. [deliberately not harvested: premise not verified]
19. **A second deploy from a clean worktree once master builds.** [question 1]
20. **Evidence housekeeping**: `~/.cache/deploy-2026-12-30/` (build and deploy logs, eval proofs, the placement script) is outside every backup; the deploy log itself is kept 30 days under `/var/log/systemnix-deploys/`. [not harvested: no ask]

## g) Questions I cannot answer myself

1. **Once master builds evo-x2 again:** do you want me to run a second deploy from a clean worktree to make the fix live (I would run it while nobody is logged in), or leave it to the next deploy of any session?
2. **The commits:** my fix and its documents ride the daemon's `chore: auto-commit` commits. Rewrite them into one commit with its own message (a history rewrite of unpushed commits under the daemon-pause lease), or leave them?
3. **SDDM 0.21 started no greeter after the session ended:** should I read SDDM's source and file upstream, or is the watchdog row (heal a session that ended without a greeter) enough for you?
