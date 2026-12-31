> **Corrected 2026-12-15 (`ccc681c33`).** Three claims of this wave did not hold. (1) The `keepassxc` user unit it shipped started KeePassXC bare and without a database: it aborted with a core dump whenever niri was not listening and hit the start limit on 2026-12-11; since 2026-12-15 the unit starts through `pkgs/wayland-wait-gate.nix` with the database path. (2) The Quick Unlock action was unknown after a switch because the running polkitd never re-read its action directory and nothing reloaded it: switch-to-configuration-ng reloads a changed unit only with `X-ReloadIfChanged`, and a `reloadTriggers` entry never fires in a switch that also changed the system path; since 2026-12-15 polkit has `reloadIfChanged = true`, no `reloadTriggers` (nixpkgs warns on the pair), and the rules and policy files as `restartTriggers` entries. (3) The gauges `system_keepassxc_running` and `system_keepassxc_proxy_alive` could never read 1, because `pgrep -x keepassxc` does not match the wrapper's `comm` name `.keepassxc-wrap`; they match the command line since 2026-12-15. Evidence and lessons: `docs/status/2026-12-15_07-27_helium-passkeys-gate-selftest-10-of-10-in-sandbox-polkit-fix-redesigned-to-reload-if-changed-nothing-in-master-probe-evals-still-red-live-state-moved-since-12-12-status-self-review.md` and the 2026-12-15 close-out report beside it; `docs/agents/desktop.md` "GUI user units start through the Wayland gate"; `docs/agents/systemd.md` "polkit reads a new action only after a reload".

# Helium passkeys, owner-gate wave, manager turn: T11 root cause found, gauge patterns proven live, two fix drafts saved unverified, both subagents lost to the usage limit, a four-hour eval outage met and already repaired by another session, no change in master by this session: status and self-review

`date`: 2026-12-11 22:31:55 CET. My work ran 17:52 to about 18:35; the report is written after the owner's request at 22:3x.
HEAD at report time `3f5e220c2`, tree clean. Previous report: `2026-12-11_15-50_helium-passkeys-gate-wave-in-master-proven-live-markers-read-unanchored-switch-pkaction-open-three-silent-turns-status-self-review.md`.
Plan: `docs/planning/2026-12-06_20-22_SUPERB-helium-passkeys-policy-fix-vault-reachability-and-regression-pins.md`, marker still EXECUTING.

## 0. Where everything is

| Item                                   | State at 22:31                                                                                                                                         | Evidence                                                                                                                                     |
| -------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------- |
| Wave in master                         | unchanged since `d04c01621` (9 files, proven in the 15:50 report)                                                                                      | not re-read here                                                                                                                             |
| T11 polkit action                      | still NOT loaded. Root cause FOUND, fix drafted, not in master                                                                                         | `pkaction --action-id org.keepassxc.KeePassXC.unlockDatabase` answers "No action with action id"; polkitd PID 1594 since 2026-12-02 14:41:50 |
| T11 draft                              | 37-line patch, parses (rc 0), never evaluated                                                                                                          | `~/.cache/helium-passkeys/polkit-fix-unverified.patch`, also uncommitted in worktree `wt-fix`                                                |
| Hollow vault gauges                    | still 0 and 0. Root cause made exact, fix drafted, not in master                                                                                       | `system_keepassxc_running 0`, `system_keepassxc_proxy_alive 0` in `system_health.prom` while PIDs 2187054 and 1476269 are alive              |
| Gauge draft                            | 33-line patch, parses (rc 0), render unproven                                                                                                          | `~/.cache/helium-passkeys/gauge-fix-unverified.patch`, also uncommitted in worktree `wt-gauge`                                               |
| Negative legs `policyguards` on master | NOT proven. My run (17:58 to 18:02, worktree `wt-master` at `8e4ab8f0e`) ended 0 passed, 7 failed, every case "caught by EVAL accident"                | `~/.cache/helium-passkeys/policyguards-master.log`                                                                                           |
| Eval health                            | broken from at least 18:05 to 20:22, repaired by another session. Main checkout evaluates again: `evo-x2`, rc 0, 22:35:22                              | section "The eval outage"                                                                                                                    |
| Anchor                                 | settled by another session: `/run/current-system` = `system-1044-link` = `brsqjbad8016a1jpyfwvnvwpkgfhr3zl-nixos-system-evo-x2-27.05.20261206.f13cc22` | read at 22:31                                                                                                                                |
| Deploy                                 | none by me. Another session's deploy started 20:22:31 and was still in flight at 22:31 (2 processes)                                                   | `/var/log/systemnix-deploys/2026-12-11_20-22-31.log`                                                                                         |
| Docs and rows                          | nothing flipped. This report and its README addendum are the only files I wrote in the repo                                                            | `git status` clean apart from them                                                                                                           |
| Cleanup                                | not done. I added three worktrees (`wt-master`, `wt-fix`, `wt-gauge`) to a scratch dir that was already on the cleanup list                            | `git worktree list`                                                                                                                          |
| Owner-gated                            | unchanged: O3 upstream comment, T04 ceremony (no `.kdbx` on evo-x2), MacBook steps, O4                                                                 | section g                                                                                                                                    |

## Scope line

The owner ended the wait at 17:52 with "get all this done", as manager: dispatch z.ai subagents with one item per prompt, at most two at once, and run single commands myself. At 22:3x the owner stopped the work: full status, then wait for instructions. This report covers only this session.

## Verified in this session

| Fact                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        | How                                                                                                                                                  |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- |
| T11 root cause: `platforms/nixos/system/networking.nix:106` sets `polkit.restartIfChanged = false` on purpose ("Prevent dbus-broker and polkit from restarting on every rebuild"). polkitd reads action files only at start, so no switch has ever restarted it since the boot on 2026-12-02 14:41:50                                                                                                                                                                                                                                       | `rg -n "polkit" modules platforms lib systems flake`; `journalctl -u polkit.service -b` shows 6 lines this boot, all polkitd noise, no stop or start |
| A restart is enough: polkitd's action directories include `/run/current-system/sw/share/polkit-1/actions`, where the policy is linked                                                                                                                                                                                                                                                                                                                                                                                                       | `strings /nix/store/ylgd6gwn87ff2ixyi7ffsb5vkaciqsgs-polkit-128/lib/polkit-1/polkitd`; `ls -l /run/current-system/sw/share/polkit-1/actions/`        |
| The handover's "repo has no polkit handling" was true only for `scripts/`, `scripts/lib`, `lib/`. The override sits in `platforms/`                                                                                                                                                                                                                                                                                                                                                                                                         | the grep above                                                                                                                                       |
| The handover's wrapper guess was wrong. nixpkgs wraps KeePassXC with `makeBinaryWrapper`: the real binaries are `.keepassxc-wrapped` and `.keepassxc-proxy-wrapped`, argv 0 is rewritten, so the command lines are `/nix/store/<hash>-keepassxc-2.8.0/bin/keepassxc` and `.../bin/keepassxc-proxy chrome-extension://oboonakemofpalcgghocfoadofidjkkk/`. The kernel truncates the executable name to 15 characters: comm `.keepassxc-wrap` and `.keepassxc-prox`. A pattern on `/bin/\.keepassxc-wrap$` in the command line can never match | `ls -la` of the package's `bin/`; `/proc/<pid>/comm`, `/proc/<pid>/cmdline`, `readlink /proc/<pid>/exe`                                              |
| Correct live patterns: `pgrep -f '^/nix/store/[^ ]*/bin/keepassxc(                                                                                                                                                                                                                                                                                                                                                                                                                                                                          | $)'`prints 2187054,`pgrep -f '^/nix/store/[^ ]*/bin/keepassxc-proxy(                                                                                 |
| Gauge code sits at `modules/nixos/services/system-health.nix:2215-2228` (the handover said about 2167), in the collector `systemHealthMetrics` (line 238, used at line 2842)                                                                                                                                                                                                                                                                                                                                                                | `rg -n -i keepassxc`                                                                                                                                 |
| `sudo -n true` works in this session (rc 0). Used for no mutation                                                                                                                                                                                                                                                                                                                                                                                                                                                                           | probe                                                                                                                                                |
| Both drafts parse                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           | `nix-instantiate --parse` on each worktree file, rc 0                                                                                                |
| The 15:46 deploy of the other session aborted at 16:21:55 with exit 1 after 2151 s                                                                                                                                                                                                                                                                                                                                                                                                                                                          | `/var/log/systemnix-deploys/2026-12-11_15-46-04.log`                                                                                                 |

## The eval outage (found by me, repaired by another session)

- 17:58 to 18:02: the `policyguards` harness in a clean worktree failed all 7 cases with the same error: `NAR hash mismatch in input 'git+ssh://git@github.com/LarsArtmann/media-atlas?ref=refs/heads/master&rev=0179a01927e4f6af2790eb4a0cf59758867c767c&shallow=1', expected 'sha256-4yfBJ/...' but got 'sha256-Je2KCD...'`. The comment control failed too, so the run is no verdict on the legs.
- 18:05 to 18:30: the main checkout failed the same way, four ways: `nix eval --raw .#nixosConfigurations.evo-x2.config.networking.hostName`, the same with `--refresh`, `(builtins.getFlake "git+file:///home/lars/projects/SystemNix").inputs.media-atlas.outPath`, and the same for a `path:` worktree. Every attribute of the flake maps all inputs, so every eval failed, for every session.
- What I checked and found clean: the committed lock (HEAD and the store copy `xmzy1fvv2ja8fxb43x2yjbxigbghbskb-source`) carried `media-atlas` at `0179a019` with `sha256-Je2KCD...` and no `shallow`; `4yfBJ` was in no commit of `flake.lock` (`git log -S`), in no tracked file, in no `*-source/flake.lock` of the nix store, in no `~/projects/*/flake.lock`; `nix flake metadata` printed the node without `shallow=1`. The `--show-trace` chain ends at `call-flake.nix:56` (`fetchTreeFinal` of the node). Where nix took "expected `4yfBJ`" and `shallow=1` from, I did not find out.
- The lock history: the full `nix flake update` that produced the node ran at 16:23:13 from an ssh session (`~/.local/state/nix-flake-update.log` line 769) and was committed at 16:56:41 (`e0bf7c17e`). Another session repaired it at 20:22:22 (`b5b1a2b65`, "fix: re-lock media-atlas so the build's input hash mat..."), and the lock moved again at 21:30:07 (`7906fe5fa`). The node is now `8e6073c9` with `sha256-1v5fuF...`.
- I never touched the lock (another session's change).
- Re-check: the main checkout evaluated again at 22:35:22 (rc 0, 1 min 50 s). Result in `~/.cache/helium-passkeys/eval-recheck-2231.txt`.

<!-- eval-recheck-result -->

Re-check: `nix eval --raw .#nixosConfigurations.evo-x2.config.networking.hostName` in the main checkout (HEAD `3f5e220c2`) printed `evo-x2` with rc 0 at 22:35:22, after 1 min 50 s. The main checkout evaluates again. A full toplevel eval was not run.

## NOT verified here

- Neither draft was evaluated: `restartIfChanged`, `restartTriggers` and the new assertion were not read back from an eval, and no mutation showed the assertion firing.
- The gauge draft's rendered text: `( |''$)'` inside the Nix indented string was parsed, not rendered. Only the shell form of the two patterns was proven live.
- That a polkit restart really loads the action: inferred from the binary's directory list, never exercised.
- `CASES=policyguards` on master: still unproven (the one run was invalid).
- Everything the 15:50 report lists under its own "NOT verified": not re-read.
- Whether the other hosts (rpi3-dns, kaby) evaluate: not read.
- The in-flight deploy since 20:22:31: not mine, not read.

## a) FULLY DONE

1. T11's open "why" is answered: a deliberate `restartIfChanged = false`, not a missing trigger.
2. The gauge defect is exact: wrapper names, comm truncation, the two command-line patterns, proven against the live process table with a negative.
3. Two drafts exist as patch files (`~/.cache/helium-passkeys/polkit-fix-unverified.patch`, `gauge-fix-unverified.patch`), each confined to its one file, each parsing.
4. Session start probe ran (rc 0): CI 3 of 8 workflows green, open queue rows 3588 (ready 2460), pool budget 28 of 30 spent, tq read model trails the journal by 23541 facts, 4 failed units (catalog-inventory-sync, inboxclean-sync, pim-sync, service-health-check).
5. Live state re-read at 22:31: anchor settled (by another session), action still absent, gauges still hollow.

No item of the wave moved in master through this session.

## b) PARTIALLY DONE

| Item                     | Done                                                                    | Missing                                                                          |
| ------------------------ | ----------------------------------------------------------------------- | -------------------------------------------------------------------------------- |
| T11 fix                  | design decided, draft written and parsed                                | eval proof, negative legs, port to master, deploy, live `pkaction`               |
| Gauge fix                | design decided, draft written and parsed, patterns proven in shell form | render proof, port, deploy, live 1 and 1                                         |
| `policyguards` on master | one attempt                                                             | a valid run                                                                      |
| Settle the live state    | re-read                                                                 | nothing left to do by me (settled by another session)                            |
| Report and rows          | this report, README addendum                                            | 11:16 report annotation, TODO gate, row flips, CHANGELOG, FEATURES, agent bullet |

## c) NOT STARTED

- Negative legs for the polkit wiring (two `eval_case` legs and a comment control, group `polkitrestart`).
- Porting either draft into master.
- The deploy through `scripts/deploy-when-quiescent.sh --fire`, and the live proofs after it.
- Rows 210 and 211 of `docs/todo/desktop.md` to done with the generation; row 66 stays `[blocked:user]`.
- CHANGELOG, FEATURES and the `docs/agents/desktop.md` bullet: "deploy pending" to the generation; plan status line.
- Annotation of the 2026-12-08 11:16 report; `bash scripts/check-todo-system.sh`.
- Removal of `wt-gates`, `wt-head` and my three worktrees; the scratch dir.
- The `todos` list the handover asked for: I never created it.
- A lesson in `docs/agents/systemd.md` for the polkit restart class.

## d) TOTALLY FUCKED UP

### Mine

1. **I repeated the critical lesson of the 15:50 report.** My turn ran 17:52 to about 18:35 with no message to the owner. Three findings (T11 root cause, the eval outage, two dead subagents) reached you only through this report.
2. **Both subagents died** ("Usage limit reached for 5 hour. Your limit will reset at 2026-12-12 03:40:48"): `pepper-polkit-restart-fix` (glm-5.4) and `tiago-keepassxc-gauge-fix` (glm-5.3-flash), zai, reasoning high, one file each, two at once. I did not check the pool before dispatch, and I did not save their diffs until 22:3x. Their edits survived only because the worktrees were still there; the handover's cleanup step would have deleted both.
3. **I delegated the two smallest items.** Each draft is about 20 lines. Doing them myself would have cost minutes and no pool budget. The manager rule made me over-delegate the trivial work and under-delegate the investigation: about 30 single commands of lock forensics by hand.
4. **The harness run was wasted.** Four minutes on a broken tree; a one-second lock check before it would have shown that no eval could pass.
5. **Three more worktrees** in `~/.cache/helium-passkeys/`, a directory that sits on the cleanup list and that the owner is asked about. The repo had 61 worktrees at 17:52.
6. **The `todos` tool: never used.**
7. Small ones: a `for` loop with a stray `; do` (parse error); a `find -newermt` filter that returned nothing for a wrong reason (store files carry mtime 1970) and that I nearly read as "no store source carries the hash"; `xargs` and `env | ...` are blocked in this yolo shell; I told the subagents to use `auto_background_after` and `job_output` without knowing they have them.

### Noticed, not mine

1. The eval outage above: every SystemNix eval failed from the 16:56 lock wave until the 20:22 re-lock. I observed it from 17:58; the earlier bound is not measured.
2. A full `nix flake update` run by a person at 16:23:13 moved `media-atlas` from 572 to 776 commits in one step.
3. The 15:46 deploy was forced with `DEPLOY_FORCE_PRESSURE=2` by another session and blocked at section 10 (the 20:56 README addendum).
4. A deploy has been in flight since 20:22:31, more than two hours at 22:31. Load average 164 at 22:31.
5. polkitd logged "Error converting subject to JS object: Process N terminated" six times this boot. Harmless noise, never investigated.
6. Buildflow `--fix` ran `flake update` previews in other repos at 17:58 and 17:59 (the same log, lines 813 to 816).

## e) WHAT WE SHOULD IMPROVE

1. Manager loop: end the turn with a short message at every milestone, as the 15:50 report already said. A finding that stays in my context for four hours helps nobody.
2. Dispatch only what takes longer than the round trip. A 20-line edit in a known file is not a subagent task.
3. Pool hygiene: the z.ai usage limit resets at 2026-12-12 03:40:48. Until then no z.ai subagent can run. After a subagent fails, run `git -C <worktree> diff > <patch>` before anything else.
4. Drafts belong in git, not in `~/.cache`. The two drafts are one `git worktree remove --force` away from gone (question 3 of the 15:50 report is still open).
5. T11 design, recommended: the quick-unlock module owns the restart (`systemd.services.polkit = { restartIfChanged = lib.mkForce true; restartTriggers = lib.mkForce [ config.security.polkit.package policyPackage ]; }`) and asserts both, so a switch restarts polkit only when polkit or the action package changes, which keeps the intent of `networking.nix`. A reload instead of a restart was considered and rejected: polkit 128's unit is `Type=notify-reload`, and nobody has shown that SIGHUP reloads action files. The general class stays open: any other package that ships a polkit action through `systemPackages` is also stale until a reboot.
6. The negative-test harness should run one positive control eval first and stop with a clear message when the tree does not evaluate. Today a broken tree turns every case into "caught by EVAL accident" and reads like seven lint failures.
7. Before writing "the repo has no handling of X": grep `platforms/` and `modules/` too, not only `scripts/` and `lib/`.
8. A lock wave by a full `nix flake update` can break every session for hours. The 20:22 re-lock fixed this one; the mechanism is still unexplained.

## f) Next tasks (24, ranked)

**Agent, as soon as you say go**

1. Read the re-check above: the main checkout evaluated again at 22:35. Before any proof below, re-read that it still does (HEAD moves every few minutes).
2. Port the polkit draft into master (`git apply --check`, then `git apply`, then `nix-instantiate --parse` in the same command) and prove it: `nix eval --json --apply 'c: { restartIfChanged = c.systemd.services.polkit.restartIfChanged; restartTriggers = map (p: "${p}") c.systemd.services.polkit.restartTriggers; }' .#nixosConfigurations.evo-x2.config` must show `true` and exactly two packages.
3. Port the gauge draft and prove the render: the collector script's two `pgrep` lines must end in `( |$)'`.
4. Author the negative legs: remove the wiring, then the `restartIfChanged` line, each must make the toplevel eval throw the assertion message; plus a comment control.
5. Run `CASES=policyguards,<new group> bash scripts/negative-test-lints.sh` in a clean worktree at that HEAD. This is the "re-run on master" that is still owed.
6. Deploy through `scripts/deploy-when-quiescent.sh --fire` once the other session's deploy has ended. Never forced.
7. Live proof: `pkaction --action-id org.keepassxc.KeePassXC.unlockDatabase` prints the action, polkitd has a new PID, `system_keepassxc_running 1` and `system_keepassxc_proxy_alive 1` in `system_health.prom`.
8. Flip `docs/todo/desktop.md` rows 210 and 211 to done with the generation, in `TODO_LIST.md` too where they are queued. Row 66 stays `[blocked:user]`.
9. CHANGELOG, FEATURES and the `docs/agents/desktop.md` bullet: "deploy pending" to the generation; plan status line.
10. Annotate the 2026-12-08 11:16 report; run `bash scripts/check-todo-system.sh`.
11. Lesson in `docs/agents/systemd.md`: a polkit action installed through `systemPackages` is not loaded until polkitd restarts, and `networking.nix` turns that restart off.
12. Remove `wt-gates`, `wt-head`, `wt-master`, `wt-fix`, `wt-gauge`, then trash `~/.cache/helium-passkeys/`, only after both drafts are in master.
13. Lesson for `docs/agents/nix-flakes.md` on the 16:23 wave and the 20:22 re-lock, with the triage ladder I used.

**Decisions (yours)**

14. Should `networking.nix` narrow polkit's restart trigger to the polkit package instead of switching the restart off, so every action-shipping package is covered?
15. Where unported work lives instead of `~/.cache` (still open from the 15:50 report).
16. The harness pre-flight control (section e, item 6): worth a pipeline row?
17. Worktree count (61 before mine): prune the stale ones?

**Owner steps (I cannot do them)**

18. Create the KeePassXC database (T04); none exists on evo-x2.
19. MacBook: `nix run .#deploy`, `sudo chrome-apply-policies`, `chrome://policy`.
20. O3: post, or drop, `docs/drafts/2026-12-07_keepassxc-10471-trigger-unlock-comment.md`.
21. O4.

**Watch (not mine)**

22. The deploy in flight since 20:22:31: read its log when it ends.
23. The unexplained half of the lock mismatch: "expected `4yfBJ`" and `shallow=1` were in no file.
24. z.ai pool: no subagent before 03:40:48.

Harvest note: nothing from this list was written into `TODO_LIST.md` or a domain library. Rows 66, 210 and 211 already exist for this wave, and the owner's standing instruction was report, then wait. Item 11 and item 16 need a queue row and a library twin on your go; say so and they are added.

## g) Questions I cannot answer myself

1. Which KeePassXC database should open at login, and where is it? There is no `.kdbx` on evo-x2, so the autostart unit, the Quick Unlock action and the two gauges protect an empty vault until one exists.
2. O3: post the draft comment to keepassxreboot/keepassxc#10471 as it stands (without the `@varjolintu` mention), or drop it?
3. The eval outage of this evening came from another session's lock wave and is repaired for now. If it returns, do you want me to repair the lock myself, or leave it to the session that owns the wave?
