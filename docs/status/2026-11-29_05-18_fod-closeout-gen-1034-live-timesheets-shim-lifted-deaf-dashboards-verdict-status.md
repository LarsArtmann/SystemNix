# FOD close-out: the five-FOD repair is live as generation 1034, the timesheets shim is lifted with an A/B and a control, and the post-deploy SigNoz dashboards verdict turns out deaf (`compgen` is missing from nixpkgs bash); HEAD is still undeployed behind the entry gate

**Scope line.** This report covers one session's work on the five-FOD repair and its close-out, from 2026-11-28 03:47 to 2026-11-29 05:40. It is pinned to `a28559de8` (`git rev-parse --short HEAD`, 2026-11-29 05:35:57 CET). Evidence logs named below live under `~/.cache/fodfix-20261128/` (perishable; the commands are stated so they can be re-run).

**Verified here (first-hand, this session):**

- **Repair and proof.** The five stale go-modules FODs of the 03:47 deploy log were repaired in tree (pdd shims dropped, pma and go-taskqueue re-pinned, a timesheets `vendorHash` line added, each on both surfaces). At `6ad1f8253`, in a frozen detached worktree: evo-x2 toplevel `drvPath` eval rc=0; `nix build .#nixosConfigurations.evo-x2.config.system.build.toplevel --keep-going --no-link --print-build-logs` rc=0 (05:19 to 05:54, 0 hash mismatches; `toplevel.log`).
- **Live system (read 2026-11-29 04:30).** `readlink /run/current-system` = `/nix/store/c25v4icr4zj94l9z0nl5hgn7y9hz67sf-nixos-system-evo-x2-26.11.20261124.58d0d3e` = `system-1034-link`, the newest generation by number (`sort -V`), its profile link created 2026-11-28 16:59:26. `loader.conf` `preferred` on `/boot` and on `/boot-mirror` is `nixos-d9af2cbe…`; the entry file carries the `+3` boot-counting suffix and its `options init=` line is the running store path on both ESPs. `diff -rq` of the two `entries/` directories: rc=0. `boot-mirror-sync.path` SubState `waiting`, last run 17:00:24, result `success`.
- **Services behind the five FODs (04:30).** `project-discovery-daemon`, `project-discovery-admin`, `projects-management-automation`, `tq-api`, `tq-serve`, `tq-agent-pool`, `timesheets`: active, running `ExecStart` path equal to the generation-1034 unit file, `NeedDaemonReload=no`. `tq-bootstrap`: oneshot, `result=success`.
- **Deploy attempts since the 06:14 report: 15, none mine.** Read from `/var/log/systemnix-deploys/` exit lines: `2026-11-28_16-01-45` exit 0 at 17:38:24 after 5799 s; exit 12 (entry gate) at 08:00:42, 09:30:16, 11:26:54, 12:30:25 and `2026-11-29_04-45-28` (05:12:57, after 1649 s); exit 1 at 08:07:40, 09:33:12, 12:22:49, 15:24:12, 17:40:32; exit 13 (lock bounce) at 12:25:43, 16:05:26, 16:10:44, 16:16:27. I read the verdict lines of the 08:00, 08:07, 09:33, 11:26, 16:01, 17:40 and 04:45 logs; for the others only the exit line.
- **Lint and eval.** `nix flake check --no-build --all-systems`: `all checks passed!` at `6ad1f8253` (410 `checking derivation` lines; `flake-check-wt.log`, 2026-11-28 12:22) and at `62d587446` plus the shim-drop files (`flake-check-ab.log`, rc=0, 2026-11-29 04:5x). `checks.x86_64-linux.statix` and `.deadnix` (there is no `lint-static` attribute): rc=0 at `6ad1f8253` and on HEAD `8af27263b` (`lint-checks-head.log`). `buildflow -s deadnix --format finding` and `-s statix`: rc=0 with `filesScanned: 0`, in a worktree and in the main tree (`bf-*.log`).
- **Timesheets lift.** `git -C ~/projects/timesheets show 46da16cf2233:flake.nix` line 127: `packages.timesheet` bakes `sha256-VD4UNBfk…`, the shim's literal. Upstream evaluated at that rev as a git flake: `goModules.drvPath` = `a5gb1vsl…-timesheet-46da16c-go-modules.drv` = the shimmed consumer's. After the drop (package and module surface): package `drvPath` `r7a99q33…` and `goModules` unchanged. Control (shim kept, only `README.md` dirtied, frozen worktree at `62d587446`): the toplevel differs from the clean baseline in exactly `activate`, `etc`, `system-path`, the same three as the drop; `system-path` differs from the clean baseline only in `nixos-version.drv`; `system-path` is identical between control and drop (`top-*.refs`, `sp-*.refs`).
- **§11 receipt for the current lock.** `2026-11-29_04-45-28.log` line 189: `✓ vendorHash valid — 134 go-modules FOD(s) of the closure verified (28 by deriver identity, 0 re-verified by check-mode rebuild, 106 by prior receipt) [tree 62d5874]`. Another session's run; read, not reproduced. `flake.lock` has one commit since the 16:01 deploy tree (`1cc243a18`, 2026-11-28 16:40).
- **`compgen`.** `/nix/store/1cyiaq51190ixf0i9zs3rk4wqrfcxsvl-bash-5.3p20/bin/bash -c 'type compgen'` prints `not found`. `ls /etc/signoz/dashboards/*.json | wc -l` = 10. `/var/log/systemnix-deploys/2026-11-28_16-01-45.log` line 1365: `…/bin/lib/signoz-dashboards-drift.sh: line 32: compgen: command not found`, next line `SKIP SigNoz dashboards - no dashboard files in /etc/signoz/dashboards`. Source: `scripts/lib/signoz-dashboards-drift.sh:32`.
- **TODO gate.** `bash scripts/check-todo-system.sh` rc=0 three times in this pass (`OK: TODO queue/library structure clean`; pre-existing WARNs: queue 3565 open rows over the 3555 ratchet cap, 133 queue/library drifts, 97 unharvested §f reports).

**NOT verified here:**

- HEAD's evo-x2 toplevel at `a28559de8`: I never evaluated it. My last tree proof is `62d587446` plus the three shim-drop files; 16 commits landed since, among them foreign edits to `modules/nixos/services/monitor365.nix` (32 lines) and `reports-system.nix` (2 lines).
- The FOD set at the current lock: not enumerated by me (the §11 line above is another session's run).
- The 12 units that sat failed at 04:26: only `systemctl --failed` plus a grep that an open TODO row mentions each unit name; no cause was read. At 05:36 two remain: `inboxclean-sync.service`, `nix-build-cleanup.service`.
- `scripts/pre-reboot-check.sh:363-365` and `modules/nixos/services/rust-cache.nix:505,561` (other `compgen` uses): read at source, not run.
- Which bash the dashboards selftest runs under: inferred from its shebang (`#!/usr/bin/env bash`, and my shell's `bash -c 'type compgen'` says `shell builtin`).
- CI: not inspected. The hook notice says 5 of the last 5 runs are red; `AGENTS.md` calls the workflow structurally red; a row exists by title (`docs/todo/pipeline.md` "Un-red the CI Nix-flake-check workflow").
- The 16:01 deploy's §11 lines and whether it used `DEPLOY_FORCE_PRESSURE`: not read.
- I fired no deploy and used no pressure override.

---

## §0 The three questions

### What did I forget

1. **I did not re-read the newest deploy log before my last summary.** At 04:45 another session started a deploy of HEAD; it was refused at 05:12:57 (exit 12, guard-trip recency unverifiable after a 27-minute battery). My summary of that hour said the deploy had landed (true for generation 1034) and left the impression that nothing was pending. The 04:45 log was on disk when I wrote that. Found while collecting facts for this report.
2. **I forgot the known shell traps three times.** I typed `eval` in a command and the yolo guard aborted the whole command. I appended `rc=…` to a file whose `nix eval --raw` output has no trailing newline, then parsed a "path" out of it. I gave a subagent a guessed attribute name (`lint-static`), which does not exist.
3. **I forgot the known-value check on two verification one-liners.** My `ExecStart` comparison printed `same=NO` for all eight units because `cut -c22-` chopped five hash characters; my first boot-entry lookup printed nothing because I grepped the plain `.conf` name instead of the `+3` suffixed file. I caught both by reading the raw paths, but a hasty reader would have reported eight stale services and a missing boot entry. `AGENTS.md` states this rule ("the number must survive one known-value check").
4. **I wrote state into a lesson and a title.** The runbook lesson said "SystemNix carries a vendorHash line…" and the CHANGELOG title said "deploy not fired"; both were stale within hours (the line was dropped, the deploy landed).
5. **I wrote "three of the five repairs are open again" before I had evidence.** Corrected to "unproven" the same hour, but the stronger sentence went out first.
6. **I created a HEAD worktree and removed it a minute later**, because I had not yet looked for a sibling session on the same path (one was running `pre-deploy-check.sh --section-11-only` at that moment).

### What could I have done better

1. **Subagent design.** I handed a 40-minute mechanical chain (buildflow, lint checks, flake check) to the cheapest model in one piece. It explored a non-existent attribute, wrote some logs to `/tmp` (wiped), ran 37 minutes, then died on the provider's five-hour usage limit with no report. Three commands run by me in the background would have cost less wall-clock and no lost verdicts.
2. **Facts given to a cheaper model must be marked verified or remembered.** My digest contained two errors ("with no float involved"; `doCheck = false` as part of the shim). The instruction to cross-check against sources caught both.
3. **The control's preconditions were not asserted.** My first control restored the files from the main tree's HEAD (which had moved past my edits) and so still contained the drop; and the path parse failed; the output was a 500-line garbage diff. A one-line assertion ("worktree status shows only `README.md`") would have refused to run.
4. **State the decision boundary before acting.** When the message was "keep going until everything works", I decided late and silently to deploy nothing without the owner's token. One sentence up front ("I will not use `DEPLOY_FORCE_PRESSURE`; I will fire `nix run .#deploy` only if the entry gate passes on its own, or not at all") would have made the choice visible.
5. **At 06:14 I asked one question too many.** The deploy-origin question was over-asked: the frozen snapshot was hours behind a tree that other sessions kept committing to (34 commits past it by 11:18), so a snapshot deploy would have been superseded within hours.
6. **Harvest the observations of a log I already paid for.** I read the 16:01 deploy log at 04:3x and noticed `compgen: command not found` in passing; I only followed it up now.

### What I can still improve (concrete)

1. **Done in this pass:** the "prove a drop" recipe (package derivations plus a control; the toplevel `drvPath` is source-coupled) is in `docs/agents/nix-flakes.md`; the flash-pool usage limit and the delegation hygiene are in `AGENTS.md`.
2. **A packaged-shell parity leg for selftests.** Selftests run under `#!/usr/bin/env bash`, which has `compgen`; packaged scripts run under nixpkgs' bash, which does not. A selftest leg under `pkgs.bash` would have caught the deaf dashboards verdict (needs the owner's go: §g question 3).
3. **A reusable post-switch check with a known-value control** instead of hand-typed one-liners (the two near-misses above).
4. **Keep state out of prose:** dates, revs and pointers instead of "carries", "exists", "not fired".
5. **First probe before any battery:** `pgrep -af 'pre-deploy-check|bin/deploy'` plus the newest deploy log. `AGENTS.md` names `bin/deploy` only; `pre-deploy-check` is how I found the sibling.

---

## §a FULLY DONE

| # | What | Evidence | Scope |
| --- | --- | --- | --- |
| a.1 | Five-FOD repair in tree on both surfaces | daemon commits 2026-11-28 05:5x to 06:2x; proof at `6ad1f8253` (eval rc=0, full keep-going build rc=0) | `lib/lars-packages.nix`, `modules/nixos/services/{project-discovery-daemon,projects-management-automation,tq-agent-pool,timesheets}.nix`, `flake.nix` comment |
| a.2 | Deployed | `2026-11-28_16-01-45.log` exit 0 at 17:38:24; generation 1034 live; anchors and seven services verified 2026-11-29 04:30 (scope line) | evo-x2 |
| a.3 | CHANGELOG entry "Five stale FODs behind the 2026-11-28 deploys" | written by a `glm-5.3-flash` subagent, every literal confirmed against the files and the log; extended with the resolution and the lift | `CHANGELOG.md` |
| a.4 | Lessons | `AGENTS.md` Session Discipline: "Prove a repaired toplevel from a FROZEN worktree first…"; `docs/agents/nix-flakes.md`: non-follower bake bullet and the prove-a-drop sentence; `AGENTS.md` Build & Deploy: BuildFlow zero-scan note; `AGENTS.md` subagent rule: flash usage limit | three docs |
| a.5 | `lib/lock-audit.nix` timesheets justification corrected (it still claimed a green-with-tests probe at a rev that went eval-dead on 2026-11-12) | `nix-instantiate --parse` rc=0; scoped `nix fmt` 0 changed; the text is in the tree that passed the all-systems flake check at `62d587446` | `lib/lock-audit.nix` |
| a.6 | Timesheets consumer shim dropped on both surfaces (lift condition met) | A/B and control in the scope line; `nix flake check --no-build --all-systems` passes with the drop; parse rc=0 and scoped `nix fmt` 0 changed on the three files | `lib/lars-packages.nix`, `modules/nixos/services/timesheets.nix`, `flake.nix` comment, `docs/services/timesheets.md`, `docs/agents/nix-flakes.md` |
| a.7 | Rows | both cluster rows ticked by the sibling session (citing the 06:14 report); the timesheets upstream row ticked by me (`docs/todo/upstream.md`); BuildFlow `[decision]` row minted | three rows |
| a.8 | Lint and eval evidence | scope line: all-systems flake check at `6ad1f8253` and at `62d587446` + drop; `statix` and `deadnix` checks rc=0 at `6ad1f8253` and HEAD `8af27263b` | repo-wide |
| a.9 | Status reports | 06:14 report: §i addendum, §j resolution, §g annotated as resolved; this report | `docs/status/` |
| a.10 | Cleanup | worktrees `wt` (6ad1f8253), `wt-ab`, and the timesheets `ts-wt` removed (`git worktree list` shows none under fodfix); `~/projects/timesheets` clean | three worktrees |

## §b PARTIALLY DONE

| # | What works | What remains open | Blocker | Effort |
| --- | --- | --- | --- | --- |
| b.1 | Generation 1034 is live and anchored | HEAD (`a28559de8`) is not live: it carries everything since the 16:01 tree (my shim drop, which changes no derivation, plus other sessions' work I have not enumerated). The 04:45 attempt was refused at the entry gate after 27 minutes. | The pre-deploy entry gate (guard-trip recency). It belongs to the session that is deploying. | S once the gate passes |
| b.2 | The repo's own Nix lint checks pass | BuildFlow's `deadnix`/`statix` scan zero files here, so "lint verdicts come from buildflow" is hollow for Nix in this repo | Owner decision: accept, or fix the provider scope upstream (`[decision]` row) | S to accept, M upstream |
| b.3 | One `compgen` site is proven deaf on the live host | Two more packaged sites are only read (`scripts/pre-reboot-check.sh:363-365`, `modules/nixos/services/rust-cache.nix:505,561`); no fix, no selftest leg under the packaged bash | Owner: fix now or dispatch (§g question 3) | S to M |
| b.4 | This report's §f is harvested (§h) except re-running the TODO gate after these edits | Gate run after the edits | none | S |

## §c NOT STARTED

| # | What | Why not | Still wanted? |
| --- | --- | --- | --- |
| c.1 | Re-prove HEAD's evo-x2 toplevel and the all-systems flake check at `a28559de8` | Foreign in-flight edits keep landing; the session deploying HEAD owns that proof | Yes, by that session, before the switch |
| c.2 | The units that sat failed at 04:26 (12; 2 at 05:36) | Not my domain; each has an open row that mentions its name (3, 3, 4, 3, 4, 5, 1, 1, 4, 2, 3, 5 files respectively); I did not read those rows | Their owners' call; the two backup verifiers among them matter |
| c.3 | CI "Nix flake check" red (hook notice) | Out of scope; documented as structurally red; a row exists by title | Yes (owner step per `AGENTS.md`) |
| c.4 | `warning: unknown flake output 'diskoConfigurations'` in every flake check | Pre-existing noise, looks benign | Low |
| c.5 | A lint that rejects `compgen` in scripts that get packaged | Doctrine addition; needs the owner's go | Proposed in §e |

## §d TOTALLY FUCKED UP

| # | What is broken | Severity | Root cause | Mitigation |
| --- | --- | --- | --- | --- |
| d.1 | **The post-deploy SigNoz dashboards verdict is deaf on the live host.** Its first live run (16:01 deploy) printed `compgen: command not found` and then `SKIP SigNoz dashboards - no dashboard files in /etc/signoz/dashboards`, although the directory holds 10 JSON files. The row that expected "10 of 10" after the next deploy failed silently as a SKIP. | High: a verification gate that reports SKIP instead of verifying; the dashboards' live state is unproven | `scripts/lib/signoz-dashboards-drift.sh:32` guards with `if ! compgen -G "…"`; the packaged script runs under `…-bash-5.3p20`, which has no `compgen` builtin, so the negated miss always takes the skip branch. The selftest is green because `#!/usr/bin/env bash` has the builtin. | None live. Fix: a nullglob existence check, a selftest leg under the packaged bash, then prove "10 of 10". Row retagged `[blocked:user]`. |
| d.2 | **`compgen` is a class, not a site.** Four more uses: `scripts/pre-reboot-check.sh:363-365` (glob fallback of the default-entry audit; under the packaged bash it ends in `fail "default entry file missing"`, so it blocks, and with this host's `+3` suffixed entry file that may be a standing false block), `modules/nixos/services/rust-cache.nix:505,561` (polarity not read), `scripts/test-migrate-user-tmp-hot.sh:335` and `scripts/paperless-decision-bench.sh:169` (manual scripts; `env bash`, fine). | Medium: pre-reboot-check is the gate before every planned reboot | nixpkgs' non-interactive bash ships without `compgen`; selftests run under a different bash than the packaged runtime | Not run. Read and fix d.1 first, then these. |
| d.3 | **HEAD is undeployed since 16:59.** The 04:45 attempt ran the battery for 27 minutes (its §11 line passed: 134 go-modules FODs verified) and was then refused because a 15 s `journalctl` read timed out (guard-trip recency unverifiable). | Medium: correct fail-closed behaviour, but the tree cannot go live in a storm window without the owner's token | Journal read timeout under IO pressure | Wait for a calm hour, or the owner's `DEPLOY_FORCE_PRESSURE=2` (not mine to use) |
| d.4 | **12 units sat failed at 04:26** (`bank-sync-paperless`, `btrbk-forgejo-clean`, `btrfs-verify-pool-backups`, `btrfs-verify-snapshots`, `disk-growth-check`, `inboxclean-sync`, `media-atlas-lane-join`, `media-atlas-poll-embeddings`, `nix-build-cleanup`, `nix-optimise`, `paperless-exporter`, `service-health-check`); 2 at 05:36 (`inboxclean-sync`, `nix-build-cleanup`). | Unknown: causes not read | Unknown | Rows exist by name; not touched. |
| d.5 | **CI is red** (5 of the last 5 runs, hook notice; not inspected). | Medium | Documented as structural (private input auth); not re-verified here | Do not cite it as a gate |
| d.6 | **BuildFlow's Nix linters are hollow in this repo** (`filesScanned: 0`), and its duplicate-lock hint recommends `nix flake lock --update-input`, the alias that silently no-ops on this nix. | Medium: any past "buildflow green" claim for Nix lint here was empty | Provider scope (not investigated); hint text | The repo's own checks are the verdict; `[decision]` row |
| d.7 | **My own errors, no damage:** an invalid first control (wrong base rev, broken path parse, 150 s eval wasted); `eval` typed into a guarded shell; two verification one-liners that printed false alarms until I read the raw paths; the earlier summary that omitted the 04:45 refusal. | Low (caught) | Sloppy preconditions; no known-value check | See §0 |

## §e WHAT WE SHOULD IMPROVE

| # | What is suboptimal | Impact | Suggested fix |
| --- | --- | --- | --- |
| e.1 | Selftests run under `env bash`, packaged scripts under nixpkgs' bash; nothing compares the two | Silent deaf gates (d.1) | A selftest leg per packaged script under `pkgs.bash`, or run the selftests with `nix shell nixpkgs#bash` |
| e.2 | A `SKIP` branch guarded by `! cmd` fires when `cmd` does not exist | A missing builtin reads as a legitimate skip | Assert `command -v` first, or never negate a command whose existence is not guaranteed; a lint that rejects `compgen` in `scripts/` and unit scripts |
| e.3 | Subagent delegation without limits or checkpoints | 37 minutes and a lost verdict | Short scopes, logs under `~/.cache/`, a report after each step, attribute names grepped before they enter the prompt (now in `AGENTS.md`) |
| e.4 | Hand-typed verification one-liners | Two false alarms in one hour | A known-value control next to every comparison; print the raw values beside the verdict |
| e.5 | No claim marker for the deploy path (plans have `scripts/plan-marker.sh`) | Two sessions can run the same battery; I avoided it only by a `pgrep` | Add `pre-deploy-check` to the first probe in `AGENTS.md`'s deploy-flock rule, or a deploy-path marker |
| e.6 | Current state inside lessons and titles | Stale within hours | Dates, revs, pointers |
| e.7 | BuildFlow reports a green detect step that matched zero files | Hollow verdicts | Flag zero-file detect steps upstream (appended to the `[decision]` row) |
| e.8 | The `statix` check ends in `… \| grep -q '.'` | A false PASS once statix output exceeds the pipe buffer | Capture to a variable or `grep -c`, plus a padded fixture (appended to the existing survey row) |
| e.9 | The owner is asked questions that events answer within hours | Owner time | Ask only what a rule or a probe cannot settle |

## §f Up to 50 things to get done next

The list stops at 18 on purpose: the instruction was to report this session's run and what I noticed, and the queue is already 10 rows over its ratchet cap. Padding to 50 would be noise.

| # | Task | Impact | Effort | Category | Where it lives |
| --- | --- | --- | --- | --- | --- |
| 1 | Fix `scripts/lib/signoz-dashboards-drift.sh:32` (nullglob existence check), add a selftest leg under the packaged bash, prove the line reads "10 of 10" and the provisioner skips `systemnix-ai-meter` | Critical | S to M | Bug | `docs/todo/monitoring.md` row (retagged `[blocked:user]`), §g question 3 |
| 2 | Sweep the other `compgen` uses for the packaged runtime: `scripts/pre-reboot-check.sh:363-365`, `modules/nixos/services/rust-cache.nix:505,561`; run `nix run .#pre-reboot-check` afterwards | High | S | Bug | same row |
| 3 | Add a guard that rejects `compgen` in scripts that get packaged (pre-commit grep or eval-time audit) | High | S | Quality | proposed (§e.1, §e.2); not harvested |
| 4 | Fix the `statix` check's `\| grep -q '.'` race in `flake/parts/checks/lint-static.nix:68-69` with a padded fixture | High | S | Bug | appended to the existing `producer \| grep -q` survey row (both surfaces) |
| 5 | Deploy HEAD once the entry gate passes on its own; re-verify profile, boot entry on both ESPs, mirror, and the seven services | High | S | Deploy | the deploying session; no row |
| 6 | After that deploy: confirm the timesheets unit still runs `r7a99q33…` (the drop is derivation-identical) and that the dashboards line is no longer a SKIP | Medium | S | Verification | with 1 and 5 |
| 7 | Decide BuildFlow in SystemNix: accept the zero-scan no-op, or fix the provider scope, the hint text, and a zero-file guard upstream | Medium | S or M | Decision | `[decision]` row in `docs/todo/upstream.md` |
| 8 | The two units still failed at 05:36 (`inboxclean-sync`, `nix-build-cleanup`), and the ten no longer failed at 05:36 (I did not reset them; who did is unknown): read their rows and journal lines | High | M | Bug | rows exist by name; owners' |
| 9 | Re-prove HEAD (toplevel eval, all-systems flake check) right before the next switch | High | S | Verification | the deploying session |
| 10 | Add `pre-deploy-check` to the first probe in `AGENTS.md`'s deploy-flock rule | Medium | S | Documentation | proposed (§e.5); not harvested |
| 11 | Add a packaged-bash leg to the selftests of every script that `apps.nix` packages | Medium | M | Quality | proposed (§e.1); not harvested |
| 12 | Un-red the CI Nix flake check workflow | Medium | M | CI | existing row in `docs/todo/pipeline.md` |
| 13 | Silence or register the `diskoConfigurations` flake output warning | Low | S | Cleanup | not harvested |
| 14 | The seven `ignored null byte` warnings in the post-deploy check (known class since 2026-08-16) | Low | S | Cleanup | not checked for a row |
| 15 | Bring the queue back under its ratchet cap (3565 against 3555) | Medium | M | Process | owner level |
| 16 | 97 §f-bearing reports are unharvested (gate WARN) | Medium | M | Process | owner level |
| 17 | Print the guard-trip recency probe at the start of the battery with its age, so a session does not arm a 27-minute run that cannot switch | Low | S | Quality | idea only |
| 18 | Retire the three questions of the 06:14 report in any dashboard that still lists them | Low | S | Documentation | annotated inline in that report |

## §g Three questions I cannot answer myself

1. **Who may use the pressure override?** When the instruction is a generic "keep going until everything works", may a session fire `nix run .#deploy` with `DEPLOY_FORCE_PRESSURE=2`, or is that token strictly yours? I looked for a written rule in `AGENTS.md` and the deploy script: both document the token's mechanics, neither says who may use it. I treated it as yours and fired nothing. The answer decides whether d.3 waits for a calm hour or for you.
2. **Two sessions on one deploy path.** I stood down from a second FOD enumeration when I saw a sibling session running `pre-deploy-check.sh --section-11-only`. Was that right, or should the session that holds the open row finish its own re-proof regardless of a sibling on the same path, or do you want a claim marker for the deploy path (as `scripts/plan-marker.sh` does for plans)? I can propose a rule; I cannot pick the doctrine.
3. **The deaf dashboards verdict (d.1): fix now or dispatch?** Your intake rule says close before minting, and I have nothing to close in the queue, so the row is `[blocked:user]` instead of `[ready]`. It is a small fix (a nullglob check plus one selftest leg). Say "fix it" and this session does it; say "dispatch" and I mint the queue line.

---

## §h Harvest record (self-harvest at authoring time)

| Follow-up | Where it landed |
| --- | --- |
| Deaf post-deploy dashboards verdict and the `compgen` class (§d.1, §d.2, §f 1–2) | `docs/todo/monitoring.md`: the row "After the next deploy: the provisioner skips systemnix-ai-meter and the post-deploy dashboards line reads 10 of 10" retagged `[blocked:deploy]` → `[blocked:user]`, retitled, evidence and this report as Source added; the original ask is kept. No queue line minted (intake: nothing closed in the queue in this pass); §g question 3 decides fix-now or dispatch. |
| `statix` check `grep -q` site (§e.8, §f 4) | appended to the existing "Fix the remaining `producer \| grep -q` pipefail races" row on both surfaces (`docs/todo/pipeline.md`, `TODO_LIST.md`), this report added as Source |
| BuildFlow zero-file guard (§e.7, §f 7) | appended to the existing `[decision]` row in `docs/todo/upstream.md` |
| Prove-a-drop recipe (§0, §e.4) | written into `docs/agents/nix-flakes.md` (drop-safety bullet): done, not a task |
| Flash-pool usage limit and delegation hygiene (§e.3) | written into `AGENTS.md` (subagent rule): done |
| The 06:14 report's three questions | annotated inline in that report's §g as resolved by events |
| HEAD deploy, re-proving HEAD, the failed units, CI (§f 5, 8, 9, 12) | deliberately not harvested: owned by the deploying session, or rows already exist by name |
| `compgen` guard lint, packaged-bash selftest leg, first-probe rule (§f 3, 10, 11) | deliberately not harvested: doctrine additions that need an owner go, and the queue is over its ratchet cap |
