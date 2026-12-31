# Helium passkeys, owner-gate wave: in master and proven; its files are live through another session's switch, the live effect is half open; three turn silences

**Report time:** `date` → `2026-12-11 15:50:47 CET`; this file was written until about 16:10.
**Session window:** 2026-12-08 13:19 → 2026-12-11 16:10. Three working stretches in it: 2026-12-10 03:27 to 04:22, 2026-12-10 19:27 to 23:18, 2026-12-11 15:50 to now. The first two ended in a context cut before any message reached the owner (section d, D1).
**Plan:** `docs/planning/2026-12-06_20-22_SUPERB-helium-passkeys-policy-fix-vault-reachability-and-regression-pins.md`, marker line 4 refreshed on 2026-12-10 23:09.
**HEAD at report time:** `git rev-parse --short HEAD` → `1fa8955b7` (2026-12-11 15:41:27). Shared tree: one foreign uncommitted file (`scripts/pre-deploy-check.sh`, another session's, untouched).
**Previous report:** `docs/status/2026-12-10_19-31_helium-passkeys-gate-wave-proven-unported-in-cache-worktree-ini-pin-void-by-shallow-merge-owner-o3-open-status-self-review.md`. It is stale in three places (d, D5); this file supersedes it.

## 0. Where everything is

| What | Where | State |
| --- | --- | --- |
| The upstream comment draft, postable as it stands | `docs/drafts/2026-12-07_keepassxc-10471-trigger-unlock-comment.md` | in the repo since `43ac9fd09`; NOT posted (owner gate O3) |
| The code wave: 9 files, +322/−14 | master: `593bac484` (guard check), `aa5f9a926` (six files), `7752a9489` (negative legs), `f6d04800e` (new module), all committed by the auto-commit daemon on 2026-12-10 22:20:49 to 50 | in master, proven there; no longer only in a worktree |
| Proof logs | `~/.cache/helium-passkeys/logs/prove-head/` (worktree at `8ce1ec674` plus the wave), `logs/prove-main/` (master at `d04c01621`), `logs/policyguards-wt-head.log` (negative legs), `logs/prove-ini-20261210b/` (rendered ini) | 2026-12-10 20:45 to 22:40 |
| Obsolete worktrees | `~/.cache/helium-passkeys/wt-gates` (base `1832f4735`) and `~/.cache/helium-passkeys/wt-head` | still on disk, no longer needed; not removed |
| Live system | `/run/current-system` → `/nix/store/brsqjbad8016a1jpyfwvnvwpkgfhr3zl-nixos-system-evo-x2-27.05.20261206.f13cc22`, switched 2026-12-11 15:22:08, not by this session | carries the wave's files (read 15:56 to 16:25): KeePassXC runs since 08:14:43, the ini has both vault keys, the policy file is in the actions directory but polkit does not list the action; NOT anchored in the profile at 16:02; another session's `deploy` is in flight (PID 1596579, log `2026-12-11_15-46-04.log`) |

## Scope line

### Verified since the 19:31 report

| Claim | Command or artifact | When |
| --- | --- | --- |
| The 19:31 report was committed and listed | `81867a6d6`; README addendum added at the top of `docs/status/README.md` | 12-10 19:54 |
| The Linux ini now renders both vault keys and the browser unlock flag; the darwin text renders the screen lock only | `prove-ini-20261210b.sh`: `nix-store --realise` of `/nix/store/wsm81dsfw4a190qf8y37sfrgaw5fy3ww-keepassxc-settings`, `cat`, then `configparser` on both files: six OK lines | 12-10 21:19 |
| The guard check builds green with its new ini leg | `nix build .#checks.x86_64-linux.browser-policy-guards` rc=0 (14 s) | 12-10 21:19 |
| The Quick Unlock policy package is the package's own file | `nix-store --realise` of `/nix/store/rwsi2gp0jzkzmzi7jl49mkxcxpbd1ax3-keepassxc-quick-unlock-policy`, `diff` against `keepassxc-2.8.0`: identical; action `org.keepassxc.KeePassXC.unlockDatabase`, `allow_active` `auth_self`, `allow_inactive` `no` | 12-10 20:53 |
| The wave on top of master `8ce1ec674`, in a detached worktree: evo-x2 toplevel rc=0 (166 s), darwin rc=0 (31 s), rpi3-dns rc=0 (16 s), renders rc=0, statix and deadnix built, nix-import-lint red with two foreign findings only, guard check rc=0, `vm-test-run-niri-session` rc=0 | `logs/prove-head/summary.txt` | 12-10 21:31 |
| Seven negative legs for the guard check: six mutations fail with their marker, the comment control stays green | `CASES=policyguards bash scripts/negative-test-lints.sh` in the worktree, rc=0, seven PASS lines | 12-10 21:53 |
| The port: nine files byte-identical to the proven worktree, eight parse clean, harness syntax clean | `cmp` per file against `wt-head`, `nix-instantiate --parse`, `bash -n` | 12-10 21:58 |
| The wave is committed: new module blob 2396 bytes in HEAD, `git diff HEAD` empty | `git cat-file -s`, `git ls-files --error-unmatch` | 12-10 22:46 |
| The wave on master `d04c01621`: evo-x2 toplevel rc=0 (613 s, drv `5wwg06dii33v2byiy9nplan0wa8pcdrh`), darwin rc=0 (drv `yidnkphpn728ccccjfnh9vlb1bf7v0qv`, the same as in the worktree), rpi3-dns rc=0, guard check rc=0, niri-session check rc=0, lints rc=1 with only the two foreign findings (`platforms/nixos/rpi3/default.nix:351,356` reference `secrets/netbird-rpi3.yaml`, which is not in the tree), ini parse six OK | `logs/prove-main/summary.txt` | 12-10 22:40 |
| Rows and docs edited and committed by the daemon | `docs/todo/desktop.md` rows 59, 66, 210, 211; `docs/todo/upstream.md:497`; `docs/agents/nix-flakes.md`; `CHANGELOG.md`; `docs/agents/desktop.md:117`; `FEATURES.md`; `modules/nixos/services/gatus-config.nix` comment; plan lines 4 and 5: `d3f9901e0`, `8f9fbdf3f`, `25069ae7b`, `a2b88e310` | 12-10 22:43 to 12-11 07:01 |
| Live reads: the home directory already carries the wave: `~/.config/keepassxc/keepassxc.ini` → `/nix/store/lnb6cbnan58vx8x6s2ammr906h9k5934-home-manager-files/…` with `UnlockDatabase=true`, `LockDatabaseIdle=false`, `LockDatabaseScreenLock=true`; `~/.config/systemd/user/keepassxc.service` is a store link dated 2026-12-11 08:14; `/run/current-system/sw/share/polkit-1/actions/org.keepassxc.KeePassXC.policy` → the policy package | `readlink`, `grep`, `ls` | 12-11 15:56 |
| The user unit reads `active`, `running`, active since 2026-12-11 08:14:43; its cgroup holds PID 2187054, comm `.keepassxc-wrap` (the package's Qt wrapper); a native-messaging proxy runs as PID 1476269, comm `.keepassxc-prox` | `busctl --user get-property … ActiveState`, `SubState`, `ActiveEnterTimestamp` (`t 1796973283824857`, decoded with `date -d @1796973283`), `/sys/fs/cgroup/user.slice/user-1000.slice/user@1000.service/app.slice/keepassxc.service/cgroup.procs`, `/proc/<pid>/comm` | 12-11 16:02 to 16:25 |
| The textfile collector reports `system_keepassxc_running 0` and `system_keepassxc_proxy_alive 0` while both processes run (file written 16:16:59) | `grep` of `/var/lib/prometheus-node-exporter/textfile_collectors/system_health.prom` | 12-11 16:18 |
| `pkaction --action-id org.keepassxc.KeePassXC.unlockDatabase` answers "No action with action id", although the policy file is linked into `/run/current-system/sw/share/polkit-1/actions/` | typed command, `ls` | 12-11 15:56 |
| polkitd has run since the boot: PID 1594, started 2026-12-02 14:41:50; no start or stop line of the unit was found in the journal since 2026-12-07 (a 45 s read under the storm) | `pgrep -x polkitd`, `ps -o lstart=`, `journalctl -u polkit --since 2026-12-07` | 12-11 16:07 to 16:18 |
| nixpkgs declares `restartTriggers = [ config.system.path ]` on the polkit unit; the repo's deploy scripts and `lib/` carry no polkit handling | `sed -n '100,132p' nixos/modules/security/polkit.nix` in the locked nixpkgs, `rg -n -i polkit scripts/deploy.sh scripts/lib/*.sh lib/` | 12-11 16:21 |
| Box: load 285 / 247 / 190, io PSI some avg10 94 %, memory guard tripped at 15:50:43 | `/proc/loadavg`, `/proc/pressure/io`, `/var/lib/memory-emergency-guard/last-trip` | 12-11 15:50 |

### NOT verified here

- **Why no switch has restarted polkit since the boot on 2026-12-02, although its unit declares `restartTriggers = [ config.system.path ]`.** Open; d, D3. The system bus answered "Connection timed out" for the polkit unit's state and for the pending job list, and `/boot/loader/loader.conf` is not readable for `lars`.
- **How a complete switch behaves for T11.** The 15:22 switch and the in-flight deploy belong to other sessions; none of their activation logs was read.
- **Which commit the 15:22 switch deployed, and who switched.** Not this session; no deploy log of mine exists.
- **The anchor.** `/run/current-system` (`brsqjbad8…`) is not the newest numbered profile link (still `system-1043` → `67h6lzd4…`) at 16:02. A deploy is in flight, so this may be the mid-flight picture; it was not re-read.
- **The negative legs were run in the worktree only**, not again on master (the harness file and the wave are byte-identical there).
- `scripts/check-todo-system.sh` was not run after the row edits.
- The macOS side, the owner ceremony T04, O3: unchanged, open.

## a) FULLY DONE

| # | Item | Evidence |
| --- | --- | --- |
| A1 | The 19:31 status report and its README addendum | `81867a6d6` |
| A2 | The ini defect is fixed at the root: nothing is joined with `//`; "no idle lock" is a second definition of `programs.keepassxc.settings` beside the autostart unit (`platforms/nixos/desktop/niri-wrapped.nix`), so every host without the unit, the MacBook included, keeps KeePassXC's 15-minute default; `LockDatabaseScreenLock` and `UnlockDatabase` are pinned for both platforms in `platforms/common/programs/keepassxc.nix` | rendered files read and parsed, six OK lines; `aa5f9a926` |
| A3 | Content pin: `checks.x86_64-linux.browser-policy-guards` now compares the Linux artefact with `lib.generators.toINI` of its option value and asserts the keys per platform | build green; `593bac484` |
| A4 | Seven negative legs for that check (domain drift, value drift, the old `policy` wrapper on the MacBook, a lost and a flipped Linux key, the MacBook's idle lock turned off, comment control) | `CASES=policyguards`, seven PASS; `7752a9489` |
| A5 | The policy package was read: identical to the file KeePassXC ships | 12-10 20:53 |
| A6 | The wave is in master and proven on master: three toplevels, two checks, no new lint finding | `d04c01621`, `logs/prove-main/` |
| A7 | Rows and docs: the three decisions are recorded in `docs/todo/desktop.md` (66 → `[blocked:user]`, 210 and 211 → `[blocked:deploy]`), the ceremony row 59 learned that no database exists, the O3 row points at the drafts file and the post command, the `//` lesson is in `docs/agents/nix-flakes.md`, CHANGELOG, `docs/agents/desktop.md`, FEATURES, the Gatus comment, the plan marker and its status line | commits in the scope table |
| A8 | The plan's status line no longer says "PLANNED. Not executing." | plan line 5 |

## b) PARTIALLY DONE

| Item | What is there | What is open | Blocker | Effort |
| --- | --- | --- | --- | --- |
| **Live effect of the wave** | T10 runs: KeePassXC has been up since 2026-12-11 08:14:43 (PID 2187054). T09's ini is in place with both vault keys. T11's policy file is in the actions directory | T11: polkit does not list the action; the system is not anchored; a login was not observed | the storm, another session's in-flight deploy, the open polkit question | S, once calm |
| **T12's two vault gauges** | the policy line works | `system_keepassxc_running` and `system_keepassxc_proxy_alive` read 0 while both processes run: their `pgrep -x` names do not exist on this package \| fix the two patterns | none | S |
| **T04, the ceremony itself** | everything around it is in place | has never run; no KeePassXC database exists on evo-x2 | owner | owner |
| **T19, the MacBook** | plist, parity leg, three negative legs | no Mac proof, no Mac deploy; `org.chromium.Chromium` domain unconfirmed | owner | owner |
| **O3** | draft file and post command | decision | owner | owner |
| **Docs tail** | CHANGELOG says "deploy pending" (true) | `modules/nixos/services/system-health.nix` still says "the vault is closed most of the day by choice" (another session had the file uncommitted at 12-10 23:18); the 2026-12-08 11:16 report is not annotated | none | S |
| **Negative legs on master** | green in the worktree on the same bytes | not re-run on master | none | S |

## c) NOT STARTED

| Item | Why not | Priority |
| --- | --- | --- |
| A deploy of my own, with its live proofs | the guard tripped at 20:52 and 23:11 on 12-10; the turn was cut while I read the lane's usage | critical |
| The three live proofs (`pkaction`, one KeePassXC process, ini text) after an anchored switch | same | critical |
| `system-health.nix` HELP text, the 11:16 report annotation, the TODO gate re-run | cut before; foreign edit in the file | medium |
| Removing `wt-gates`, `wt-head` and the scratch directory | deferred until the wave is live and proven | low |
| HARVEST of section (f) | no rows minted: the plan's intake cap was spent on 2026-12-06 | medium |
| AGENTS.md lessons (announce unported waves, never block on the question form, report first, end the turn) | not written | high |
| `ExecStart = keepassxc <database>` | no database path known (question 3) | owner |

## d) TOTALLY FUCKED UP

### Mine

**D1. Thirty-seven hours between the request and this answer, and two turns that ended without a message.** The request came at 03:06 on 2026-12-10. The first turn (03:27 to 04:22) and the second (19:27 to 23:18) were both cut by a context limit before they ended, so nothing I wrote reached the owner; the 19:31 report went to disk but no chat message pointed at it. Severity: the highest in this report. Root cause: I work inside one turn and do not end it at milestones. Mitigation from now on: end the turn with a short message after every landed step.

**D2. I did not deploy, and the wave went live without my proofs.** After the port at 21:58 the guard tripped twice; at 23:18 the turn was cut. Some other switch then put the wave's files on the box (home-manager files dated 08:14, system switched 15:22). Nobody has read the live effect the way the task demanded.

**D3. Quick Unlock's file is live, but the running polkit does not know the action.** At 15:56 `pkaction` answers "No action" while the policy file sits in `/run/current-system/sw/share/polkit-1/actions/`. polkitd has run since the boot (PID 1594, started 2026-12-02 14:41:50): no switch since has restarted it, although nixpkgs declares `restartTriggers = [ config.system.path ]` on the unit and the repo has no polkit handling of its own. So the daemon still watches the actions directory it resolved at boot, and the file of the running generation is invisible to it. Why the switches did not restart polkit is open. Severity: medium; the feature is the point of T11, and it is only Quick Unlock. Fix direction: find what suppresses the restart, and make the module own it (`systemd.services.polkit.restartTriggers` plus the policy package).

**D3b. Two gauges of this plan are hollow since 2026-12-07.** `system_keepassxc_running` and `system_keepassxc_proxy_alive` come from `pgrep -x keepassxc` and `pgrep -x keepassxc-proxy` (`modules/nixos/services/system-health.nix`, written on 2026-12-07). The package's binaries are Qt wrappers whose process names are `.keepassxc-wrap` and `.keepassxc-proxy-wrap` (comm `.keepassxc-prox`), so neither pattern can ever match: both gauges read 0 while both processes run (textfile 16:16:59). Nothing alerts on them, so nothing failed; they only say nothing. Fix: match the wrapper names, with a positive and a negative check.

**D4. The running system is not anchored in the profile** (16:02: `/run/current-system` `brsqjbad8…`, newest `system-N-link` still `system-1043` → `67h6lzd4…`). Not my switch. A reboot would return to the 2026-12-08 generation. Another session's deploy is in flight (PID 1596579).

**D5. The 19:31 report is stale.** It says eight files (now nine), places the idle-lock line in the common file with `lib.optionalAttrs` (now beside the unit), and says "NOT in master" (now in master).

**D6. The pin could not build at first.** Its first version took the macOS ini store path as a build input, an `aarch64-darwin` artefact: "platform mismatch". The harness legs' first run had a missing argument (seven "harness bug" lines). Both were caught by running them.

**D7. Three shapes of one setting in an evening** (dotted keys with `//`, nested with `//`, then moved beside the unit). The port landed two and a half hours after the go.

**D8. Small self-inflicted errors:** an unset variable in a log path, a typo in a script name, a `sed` with a bad delimiter, an edit aimed at the wrong file.

**D9. I nearly edited over another session's uncommitted change** in `modules/nixos/services/system-health.nix`; `git status` showed it first.

**D10. Not done although known since yesterday:** the 11:16 report annotation, the TODO gate re-run, the HELP text, the worktree cleanup.

### Noticed, not mine

**N1. The box is in a storm:** load 285, io PSI 94 % at 15:50, guard trips at 20:52 and 23:11 on 12-10 and 15:50 today. Two deploy attempts by other sessions failed today (05:06, exit 1 after 1620 s; 06:18, exit 1 after 2196 s).

**N2. `nix-import-lint` is red on master** on `platforms/nixos/rpi3/default.nix:351,356` (reference to `secrets/netbird-rpi3.yaml`, not in the tree).

**N3. Sixty-three worktrees under `~/.cache`** (64 on 12-10), two of them mine.

## e) WHAT WE SHOULD IMPROVE

The twelve improvements of the 19:31 report stand. New:

| # | Improvement | Impact | Concrete fix |
| --- | --- | --- | --- |
| E13 | End the turn at milestones | two silent turns, 37 hours (D1) | after the report, after a port, after a proof: a five-line message, then the turn ends |
| E14 | A check takes text, never a foreign-platform artefact, as a build input | an unbuildable check (D6) | `lib.generators.toINI {}` at eval, the generator proven against the local artefact (now in `docs/agents/nix-flakes.md`) |
| E15 | Read a harness signature and one existing call before writing cases | seven dead cases (D6) | `grep -n '^run_case()' -A3` and one real call, then a first run |
| E16 | Read the anchor with every live read | an unanchored switch can sit unnoticed (D4) | `readlink /run/current-system` against the newest `system-N-link`, every time |
| E17 | A live-effect step belongs to the task | T11 is in the tree and unproven (D3) | `pkaction`, unit state, process: read right after the switch that carries the change |

## f) Next tasks (33, ranked)

Impact: Critical, High, Medium, Low. Effort: S under 30 min, M 30 min to 2 h, L over 2 h.

| # | Task | Impact | Effort | Category | Who |
| --- | --- | --- | --- | --- | --- |
| 1 | Settle the live state once the in-flight deploy has ended: the anchor, the boot entry, and why no switch has restarted polkit since the boot | Critical | S | Quality | agent |
| 2 | Make the running polkit load the action: fix what suppresses its restart (the module gets its own `restartTriggers` on `systemd.services.polkit`), switch, then `pkaction --action-id org.keepassxc.KeePassXC.unlockDatabase` must list it | Critical | S | Bug | agent |
| 3 | If the running system stays unanchored: repair the profile and the boot entry (`nix run .#pre-reboot-check` first) | Critical | S | Bug | agent, with the owning session |
| 4 | Live proofs of T09 and T10: the ini text, exactly one KeePassXC after a login, the vault gauges reading 1 during a session | Critical | S | Quality | agent, owner for the login |
| 5 | T04: create a KeePassXC database and run one passkey ceremony in Helium | Critical | S | Feature | owner |
| 6 | O3: post, change or drop the comment (`docs/drafts/2026-12-07_keepassxc-10471-trigger-unlock-comment.md`) | High | S | Decision | owner |
| 7 | MacBook: darwin deploy, `sudo chrome-apply-policies`, `chrome://policy`; confirm the `org.chromium.Chromium` domain | High | M | Feature | owner |
| 8 | Re-run `CASES=policyguards bash scripts/negative-test-lints.sh` on master | High | S | Quality | agent |
| 9 | Flip `docs/todo/desktop.md` rows 210 and 211 to done with the generation; row 66 after the Mac proof | High | S | Documentation | agent |
| 10 | CHANGELOG, `docs/agents/desktop.md`, FEATURES: "deploy pending" → the generation | Medium | S | Documentation | agent |
| 11 | `modules/nixos/services/system-health.nix`: the HELP text of `system_keepassxc_running` | Medium | S | Documentation | agent, when the file is free |
| 12 | Annotate the 2026-12-08 11:16 report | Medium | S | Documentation | agent |
| 13 | Run `bash scripts/check-todo-system.sh` and read the WARN counts | Medium | S | Quality | agent |
| 14 | Remove `wt-gates` and `wt-head`; trash the scratch directory | Low | S | Cleanup | agent |
| 15 | AGENTS.md: end the turn at milestones; announce unported waves; never block on the question form; report first | High | S | Documentation | agent |
| 16 | Worktree and scratch location (question 2), AGENTS.md in the same commit | High | S | Documentation | owner, then agent |
| 17 | `ExecStart = keepassxc <database>` once the path is known (question 3) | High | S | Feature | owner, then agent |
| 18 | Quick Unlock after a screen lock: the DMS polkit prompt appears | Medium | S | Quality | owner |
| 19 | Alert on `system_keepassxc_running 0` during a graphical session (needs session state in the metric) | Medium | M | Feature | row |
| 20 | A writable ini so KeePassXC remembers the last database | Medium | M | Feature | row |
| 21 | N2: the foreign `netbird-rpi3.yaml` finding | High | S | Bug | other session |
| 22 | Tokenless Gatus callers (`scripts/verify-deployment.sh`, DMS widget) | Medium | M | Bug | row |
| 23 | macOS JSON policy channel: verify on the Mac, then move the policies or document the gap | High | M | Bug | owner, row |
| 24 | macOS autostart for KeePassXC | Low | M | Feature | decision |
| 25 | O4: second Pocket ID authenticator and passkey import (`docs/todo/desktop.md:64,65`) | High | S | Feature | owner |
| 26 | Pre-commit guard for shallow merges on settings attrsets | Medium | M | Quality | row |
| 27 | Render-proof helper for every wave proof | Medium | S | Quality | row |
| 28 | `wave/<topic>` branches instead of uncommitted worktree diffs | Medium | S | Process | owner's word |
| 29 | Sweep finished worktrees under `~/.cache` (63 listed) | Low | S | Cleanup | row |
| 30 | Verify the Chromium `de3302be` claim or drop it | Low | S | Documentation | row |
| 31 | Subagent limits and the resume recipe into AGENTS.md | Low | S | Documentation | row |
| 32 | HARVEST this list under the intake rules | High | S | Documentation | next session with intake |
| 33 | Fix the two hollow vault gauges (`pgrep -x` names that do not exist on this package); ranked beside 2 | High | S | Bug | agent |

## g) Questions I cannot answer myself

**Question 1 (O3). Post the upstream comment?** The draft is `docs/drafts/2026-12-07_keepassxc-10471-trigger-unlock-comment.md`: a comment on keepassxreboot/keepassxc#10471 that quotes the maintainer's line, starts with an `@varjolintu` mention, shows the code path at named commits and proposes a three-step change in the extension. It goes out under your GitHub identity and pings a maintainer, so the choice is yours: post as it stands (`gh issue comment 10471 --repo keepassxreboot/keepassxc --body-file docs/drafts/2026-12-07_keepassxc-10471-trigger-unlock-comment.md`), post without the mention, or drop it.

**Question 2. Where should unported work and scratch live, instead of `~/.cache`?** I followed AGENTS.md, and the plan's own T01.2 names `~/.cache/helium-passkeys/wt`; 63 worktrees from different sessions sit there now. My default if you say nothing: a committed local branch `wave/<topic>` for every unported wave, worktrees under `~/projects/SystemNix-worktrees/<topic>`, and the AGENTS.md rule changed in the same commit.

**Question 3. Which KeePassXC database should open at login, and where is it?** A name search of the root filesystem and of `/data` and `/mnt` on 2026-12-10 found no `.kdbx`. The autostart unit opens the start screen until a database exists; the first ceremony (task 5) needs one, and its password is yours to choose.
