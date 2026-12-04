# Build fix, continuation 2: PMA build gate fixed, five upstream inputs pushed, the proof eval is red on media-atlas's new auth assertion, CV is the lone unmoved input — status

**Scope:** continuation of `2026-12-04_03-08_build-fix-continuation-…-status-self-review.md` (owner: "READ, UNDERSTAND, RESEARCH, REFLECT … Keep going until everything works"). Worked 2026-12-04 05:09 → 11:45 CET. **Standing instruction after this report: WAIT FOR INSTRUCTIONS.**

**Verified here** (every line from a command or artifact of this session, files under `~/.cache/build-fix-20261203/`):
- `date` at report time: `Fri Dec  4 11:44:42 AM CET 2026`. SystemNix HEAD `d799223` (09:46:22), 6 ahead of `origin/master` (`9d68b30`, 06:18:50), tree clean. Lock at HEAD for the six inputs: cv `84b4b6d`, mr-sync `d934902`, crm `8668f37`, media-atlas `2f98d56`, go-cqrs-lite `901f4f6`, tracking-papers `ec5e6b0` (read with `git show HEAD:flake.lock | jq`).
- Upstream tips at 11:44 (`git ls-remote`): CV `84b4b6d`, crm `d7d3c73`, media-atlas `768ccae`, mr-sync `a39881d`, go-cqrs-lite `67bbecb`, tracking-papers `24b8ce0`. Local heads and dirty counts come from the 08:5x poll (`poll-upstream.sh`).
- The PMA build-gate fix: red before, green after, two mutants, lint, vendorHash, daemon commit (section a.1).
- The proof eval at the floated lock: `proof-1.log` lines 43-54, `rc=1 rev=ea75262 at 09:41:46`.
- The daemon's queue and gate census: `journalctl -u projects-management-automation --since …` (section d.1.3).
- Pressure and load at four points: `/proc/pressure/io`, `/proc/loadavg` (section d.1.2).

**NOT verified here:**
- No derivation was built at the floated lock: the proof died in the eval. Whether media-atlas's serve tests, crm's binary, cqrs-bench, mr-sync or tracking-papers build at the new tips is unknown.
- Why the daemon's gate runs lasted 455 to 696 minutes is a hypothesis (section d.1.3); I did not read Go's `os/exec` source or reproduce it.
- How the two foreign deploy watchers ended (no process alive at 11:44; last attempt 08:52:45).
- The exact send times of my own tool calls: the box stalled them for long stretches, and I only have the timestamps inside the logs.
- crm's committed relative replace (`go.mod:299`) and how the prepared source treats it at `d7d3c73`.
- SystemNix's own `nix flake check`, the TODO gate result of this report's harvest (added below once run).

## Verdict

**The build is still not green, and the blocking set changed shape.** At the lock, the open roots are the same two: CV (templ parse errors at `84b4b6d`) and media-atlas (red tests at `2f98d56`). Upstream moved overnight for four of the six inputs, so I floated the five pushed inputs in a frozen worktree: that lock does not even evaluate, because media-atlas's NixOS module at `768ccae` now requires `services.media-atlas.hub.auth.publicUrl` and SystemNix's consumer never sets it. That is a new SystemNix-side root and the next thing to fix. CV has not moved since 00:12: its two-line templ rewording has been sitting uncommitted in the CV tree for eleven and a half hours, and the auto-commit daemon cannot pick it up because its batch queue has been starved fleet-wide since 2026-12-03 15:00.

On the side finding of the 03:08 report: the daemon's build-gate defect for library-only root modules is fixed, tested and committed in the PMA tree (`8e19606`, daemon commit); it is not pushed and not live.

## Root map (v3, 11:45)

| # | Root | State at 11:45 | Evidence |
| - | ---- | -------------- | -------- |
| 1 | tracking-papers stale go-modules bake | CLOSED at lock `ec5e6b0` (03:08 proof). Tip is now `24b8ce0`, unproven | 03:08 report; `ls-remote` |
| 2 | cqrs-bench go-modules bake gap | CLOSED at lock `901f4f6`. Tip is now `67bbecb`, unproven | 03:08 report; `ls-remote` |
| 3 | CV prepared source, then templ | OPEN. `cv-84b4b6d-go-modules` exits 1 on two committed `.templ` files; the rewording is uncommitted (25 dirty files, no commit since 00:12:23) | 03:08 report; `poll-upstream.sh` 05:13 and 08:5x |
| 4 | mr-sync prepared-source validation | CLOSED at lock `d934902`. Tip is now `a39881d`, unproven | 03:08 report |
| 5 | crm `DeriveDeployment` | 5a: consumer shim re-baked at `8668f37`, FOD rc=0. **The binary was never built**: `nix path-info /nix/store/58w9jrs0…-kith-crm-8668f376…` answers `is not valid`. 5b is not a failure at the tips: pin `d0a91eda` and require `systemcatalog/v4 v4.0.1` agree at `8668f37`, `f89a813` and `d7d3c73`. The shim will be stale at `d7d3c73` (expected, unmeasured) | `probe-crm-fod.log`; `nix path-info` at 05:27; `git show origin/master:{flake.nix,go.mod}` in crm |
| 6 | media-atlas | At lock `2f98d56`: red (docs-drift test). At the pushed tip `768ccae`: the SystemNix **eval** fails on the new assertion `services.media-atlas.hub.auth.publicUrl must be set when the hub is enabled`. Serve tests at `768ccae`: not built | `proof-1.log:43-54`; media-atlas `nix/nixos-module.nix:373-376` at `origin/master` |
| 7 | NEW, daemon | (a) library-only gate: fixed locally, `8e19606`. (b) batch queue starved fleet-wide, 65 projects. (c) four gate runs of 455 to 696 minutes against a 10-minute timeout | a.1, d.1.3 |

## a) Fully done

| # | Item | Evidence |
| - | ---- | -------- |
| 1 | **PMA build gate passes library-only root modules.** `pma-daemon/buildgate.go` `runStep`: the `-o <tmpdir>` form runs first; when go refuses it with `no main packages to build` the bare `go build ./...` runs instead (it has nothing to write, since go only writes a binary for a single matched main package). Three tests in `pma-daemon/buildgate_test.go`: a module without any main package passes with the real toolchain; a library-only module that does not compile still holds; a green main package leaves no binary in the repo | red before the fix: `pma-gate-red.log` (`TestGateBlocksCommit_LibraryOnlyModulePassesWithRealToolchain` FAIL, got `true`), rc=1. Green after, with `-race`: `pma-gate-green.log`, `ok … 8.169s`, 11 `--- PASS`, rc=0. Mutants, each in a detached worktree (`pma-mutation.out`): control `ok`; A (bare form first) fails `…GreenMainPackageLeavesNoBinaryInRepo`; B (fallback always passes) fails `…BrokenLibraryStillHolds`; the real tree was untouched. `gofumpt -l`, `goimports -l`: no file; `golangci-lint run ./...` in the module: `0 issues.` (`pma-lint.log`). PMA's own `vendorHash` re-baked at `flake.nix:121`, `sha256-X0q2Dlin…` to `sha256-BGV3Vlt…`: build 1 rc=1 (hash mismatch) at 09:44:36, build 2 rc=0 at 09:45:05 (`pma-vendorhash.log`). Daemon commit `8e19606` (09:46:56, the three files) |
| 2 | **Re-pinned twice** (05:09 and 11:44) and `scripts/session-start-probe.sh` run at last (rc=0) | `session-probe-0509.log`: 5 of 9 workflows green (`hermes-bump.yml` green 2026-11-30, 1 run); open queue rows 3585 (ready 2459), +34 in 7 days, the 2026-11-07 block is 1492 open rows (41.6 %); pool tasks in 7 days 94 (cancelled 79, completed 10, dead 4, pending 1); 15 failed units (among them `borgbackup-job-hetzner`, `crm-alarm-memory-budget`, `crowdsec-setup`, `crush-hot-db-migrate`, `cv-scan`, `cvagent-scan`, `forgejo-backup`, `inboxclean-backup`; my `cut` truncated the list) |
| 3 | **Upstream pushes found**: media-atlas 16 commits and more (`2f98d56` → `768ccae`, 06:13:27), mr-sync (`d934902` → `a39881d`, 07:40:59), tracking-papers (`ec5e6b0` → `24b8ce0`), crm (`8668f37` → `f89a813` → `d7d3c73`, 06:57:20). CV unchanged | `poll-upstream.sh` 05:13 and 08:5x, `watch-a.log`, `ls-remote` 11:44 |
| 4 | **Frozen proof worktree with the five inputs floated, in its own lock only.** `~/.cache/build-fix-20261203/proof` at `ea75262`: crm `d7d3c73`, go-cqrs-lite `67bbecb`, media-atlas `768ccae`, mr-sync `a39881d`, tracking-papers `24b8ce0`, cv `84b4b6d`. The old `probe` worktree (dirty `git+file://` overrides) is removed | `proof-float.log` (`float rc=0 at 09:14:10`, lock diff 21+/21-), `git worktree list` |
| 5 | **New SystemNix-side root found in under three minutes** by the proof's eval: media-atlas's `no-open-hub` assertion (upstream `19141c5`, 03:45:43 "feat(nix): auth options and the no-open-hub assertion") | `proof-1.log:43-54` |
| 6 | **Daemon census**: queue starvation per hour and per project; gate runs beyond the timeout | d.1.3 |
| 7 | **Host facts**: `trash` removes a symlink without following it (scratch test under `trash-test/`); a PMA worktree needs a `go-output` sibling link because `pma-daemon/go.mod:74,76` and `pkg/domain/go.mod:62` replace into `../../go-output`; `heavy-job` is a 3-slot `flock` queue with no pressure admission (`/run/current-system/sw/bin/heavy-job`) | scratch test rc=0, target survived; `pma-mut-control.log` first run (`replacement directory ../../go-output does not exist`); script read |

Deviation from the queue row's wording: the row proposed a `go list` pre-check. I used the refusal message as the switch, so the green path runs no extra process; if go ever rewords that message the gate falls back to today's behaviour (a hold), and the real-toolchain test is the canary.

## b) Partially done

| # | Item | Works now | Open | Blocker | Effort |
| - | ---- | --------- | ---- | ------- | ------ |
| 1 | **Float of the five pushed inputs** | relocked in the proof worktree, lock revs read back | not ported to the main tree; the evo-x2 eval fails at that lock | media-atlas consumer wiring (c.1) | S once (c.1) is in |
| 2 | **media-atlas root** | docs-drift test green since `f8fab3c` (03:08) | consumer must set `hub.auth.publicUrl`; serve tests at `768ccae` unbuilt | c.1, then proof-2 | S / M |
| 3 | **crm root** | shim proven at `8668f37` (FOD) | binary unbuilt; shim stale at `d7d3c73` | the proof build | S |
| 4 | **CV root** | nothing changed since 03:08 | rewording uncommitted for 11.5 h; the dirty tree's `go.mod`/`go.sum` were out of sync at 02:02; no candidate probe done | a commit and a push in CV (g.1) | S once pushed |
| 5 | **PMA gate fix** | fixed, tested, lint-clean, vendorHash re-baked, committed `8e19606` | not pushed; not live (needs PMA push, SystemNix input float, deploy) | owner push, deploy | S |
| 6 | **go-cqrs-lite float** | cqrs-bench proven at `901f4f6` | `67bbecb` unproven in SystemNix's graph | proof-2 | S |
| 7 | **tracking-papers, mr-sync at their new tips** | closed at the old lock | unproven at `24b8ce0` and `a39881d` | proof-2 | S |
| 8 | **Harvest of this report** | rows listed in the harvest record | gate result pending | none | S |

## c) Not started

1. Set `services.media-atlas.hub.auth.publicUrl` in `modules/nixos/services/media-atlas.nix` (upstream option at `nix/nixos-module.nix:119`, flag `--auth-public-url` at `:232`, assertion at `:373-376`); whether the hub's auth needs more wiring (provider, client) in SystemNix is not read yet.
2. The eval-first probe and the keep-going build at the floated lock (proof-2).
3. Re-bake `modules/nixos/services/crm.nix:92` at `d7d3c73` with a first-hand `got` value and a lineage comment.
4. Build the crm binary at the locked rev and read its validity from the store.
5. CV candidate probe: a snapshot of `84b4b6d` plus the two rewordings, built through SystemNix's graph.
6. Re-measure or drop the cv consumer shim (`modules/nixos/services/cv.nix:268`).
7. Port the proven lock and shims to the main tree; verify the six lock revs.
8. A clean-HEAD frozen-worktree keep-going proof, rc=0 at a named rev; then the deploy decision.
9. The daemon's worker-occupancy fix (d.1.3): not started, mechanism unverified.
10. The SystemNix float of the PMA input after PMA is pushed.
11. `docs/agents/shell-devtools.md`: the queued tool-shell facts row, plus two met today (a subshell `( … )` inside a `&&` chain does not parse in the tool shell; PMA worktrees need the `go-output` sibling link).
12. Queue twins for the library-only rows minted at 03:08 and today (queue cap reached).
13. Removing the proof worktree when the work ends.
14. Annotating the 03:08 report: its root 5a "CLOSED" rested on the FOD alone.

## d) TOTALLY FUCKED UP

### d.1 The system

| # | What is broken | Severity | Root cause | Mitigation |
| - | -------------- | -------- | --------- | ---------- |
| 1 | The evo-x2 toplevel at HEAD `d799223` does not build: CV's go-modules FOD (two committed templ files) and media-atlas (red tests); at the floated lock it does not even evaluate | Critical: no deploy since 2026-11-29 (live is gen-1039, `e713fda`; running = profile = booted) | upstream defects at the tips plus a consumer contract change | c.1, then the proof chain |
| 2 | The box was in an IO storm for most of the session: io PSI some avg10 98.79 % and load 298 at 05:11; 66.66 % at 05:30; 93.48 % at 05:40; 58.63 % at 09:46 with load 79; guard trip #14411 (zone 6) at 08:51:53 and "MEMORY EMERGENCY still active (I/O PSI some avg60=45.34 % sustained (max disk busy 98.9 %, MemAvailable=29.0 %" at 08:52:19; calm only at 11:44 (avg10 2.52, avg60 3.36, load 2.6, last trip 6968 s earlier). My own calls stalled: the watcher's log opens at 06:49:45, the proof script's at 09:39:00 although the float it depends on had finished at 09:14:10. Foreign load at 05:11: `nix flake check --no-build --all-systems`, `nix build .#checks.x86_64-linux.check-perf --keep-going`, two `deploy-when-quiescent.sh --fire`, seven or more `go test -race` fleets | High: hours of wall time, no proof possible; freeze history for this PSI band | not attributed by me; the guard's IO-TOP at trip #14411 names `system.slice` @31 MB/s, `user.slice` @17 MB/s and pgids 1133475 and 790235 in `session-3230.scope` | none taken (not my processes); f.22 |
| 3 | **The auto-commit daemon is starved fleet-wide.** "batch queue full, will retry on next stale sweep" for 65 distinct projects since 00:00, CV every minute from 05:12 on. Per hour: 2026-12-03 15h 259, 16h 622, 17h 1293, 18h 1330, 19h 528, 22h 856, 23h 656; 2026-12-04 00h 361, 02h 4, 03h 506, 04h 670, 05h 1099, 06h 1443, 07h 1078, 08h 56. **Gate runs far beyond the 10-minute `buildGateTimeout`**: webphone 695.9, 681.9, 511.1 and 454.8 minutes; clean timeouts of 10m0.00x s: webphone twice, summit-planner; Zlota44 6.2 and 5.2 min, quotaboard 8.1 and 6.0 min | High: uncommitted work in any repo waits behind pinned workers; CV's fix cannot be auto-committed | the queue is `batchCh` of capacity `workers*2` (`pma-daemon/service.go:256`) fed by 8 workers; each worker holds a slot through its gate run. **Hypothesis, unverified:** `exec.CommandContext` kills `go` at the timeout but `CombinedOutput` keeps waiting on pipes held by go's child processes, or on a process stuck in uninterruptible IO; Go's `Cmd.WaitDelay` and a process-group kill are the candidate fix | none; f.17, f.18 |
| 4 | Deploy attempts: 9 since 05:00, fired every 20 minutes by two foreign watchers; the two I read in full were refused by the pressure gate (rc 12: 08:31:59 after 1 s, 08:52:49 after 4 s). No watcher process is alive at 11:44 and no attempt since 08:52:45 | Medium: each attempt that passes the gate would spend 30 minutes on a build that fails on CV | the watchers fire on quiescence, not on a green proof | gone for now; g.3 |
| 5 | 15 failed units on the host at 05:17 (a.2); pool: 79 of 94 SystemNix tasks in 7 days cancelled | not triaged by me | other sessions' scope | f.32 |

### d.2 My own mistakes

| # | What went wrong | Cost | Fix |
| - | --------------- | ---- | --- |
| 1 | Three and a half hours without a clock check (last `date` 05:19, next 08:49). I did not notice that each call stalled and kept no bookkeeping; the 03:08 report admitted the same class ("100 minutes without bookkeeping") | I reported nothing while the world moved | `date` in every batch; a time stamp in every log's first line (the scripts have them) |
| 2 | The critical path waited behind side work. The tips had moved before 06:49 (the watcher's first line) and the watcher exited at 07:40; I read that at 08:49 because I blocked on the PMA mutation job with `job_output wait=true`. The relock and the eval probe are cheap and calm-independent: the eval alone found the new root in three minutes | about 100 minutes; the new SystemNix root (c.1) could have been known at 07:45 | never block on an off-critical job while a watcher can exit; eval first |
| 3 | I launched the proof as a full keep-going build. It cost nothing extra this time because the build evaluates first, but the order was luck, not plan | none measured | eval-first is now step 1 of every float (e.2) |
| 4 | The 03:08 report closed root 5a on the strength of the FOD. The binary output is not valid in the store; I found that at 05:27 and should have said so in a row or annotation at once | a wrong "closed" stood for six more hours | root map v3 above; f.25 |
| 5 | The PMA fix is a sentinel match on a go message, a deliberate deviation from the queue row's `go list` wording; recorded here, not yet on the row | small | the row's close-out text names it (harvest) |
| 6 | Between 09:46 and the report request at 11:44 I ran no command: the media-atlas consumer fix (c.1), a small edit, was not made in those two hours | two hours of a calm box | none to add; stated for the record |

## e) WHAT WE SHOULD IMPROVE

| # | Practice | Impact | Fix |
| - | -------- | ------ | --- |
| 1 | Clock blindness under load | hours pass unbooked | `date` in every tool batch; compare with the previous batch's stamp before starting a long job |
| 2 | Float waves without an eval probe | a contract change upstream (a new required module option) surfaces only in a full build or in a deploy | after every relock in the frozen worktree: `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` first; it is the cheapest leg of the prove-before-float gate (`[decision]` row stands) |
| 3 | "FOD rc=0" read as "root closed" | a root stays open unnoticed | a root is closed when its end output is valid (binary, unit, toplevel), read with two agreeing probes |
| 4 | Blocking on background jobs | late reactions to watcher exits | `job_output wait` only for the job the next step depends on |
| 5 | Upstream fixes that unblock SystemNix stay uncommitted for hours (CV: 11.5 h) while the daemon queue is starved | the build stays red with a two-line fix already written | a hand-off rule: the session that writes a fix for a SystemNix-blocking defect commits and pushes that fix alone, at once (f.10) |
| 6 | The daemon's gate timeout bounds the process, not the worker | 8 workers, 4 of them pinned for hours | `WaitDelay` plus a process-group kill, and gate work off the batch workers (f.17, f.18) |
| 7 | `heavy-job` admits by slot count only | three heavy jobs can enter a storm | a pressure-aware admission for agent builds (f.23) |
| 8 | Worktree-based proofs of repos with relative replaces | a first run fails in setup | link the sibling repos next to the worktree (PMA: `go-output`); a line in PMA's AGENTS.md |
| 9 | Long one-liners in the tool shell | `( … )` in a `&&` chain does not parse; `PIPESTATUS` is empty; `env` and `xargs` are blocked | a script file per non-trivial step, `bash -n` first, self-test the helpers (done today: `watch.sh`, `poll-upstream.sh`, `pma-mutation.sh`) |

## f) Things to get done next (ranked by impact)

| # | Task | Impact | Effort | Category |
| - | ---- | ------ | ------ | -------- |
| 1 | Wire `services.media-atlas.hub.auth.publicUrl` in `modules/nixos/services/media-atlas.nix`; read the rest of the new `hub.auth` options first (provider, client) and what the hub now needs | Critical | S | Bug |
| 2 | Eval-first probe at the floated lock in the proof worktree (`nix eval … toplevel.drvPath`) | Critical | S | Bug |
| 3 | keep-going at the floated lock (proof-2), roots extracted exhaustively | Critical | M | Bug |
| 4 | Re-bake `crm.nix:92` at `d7d3c73` with the first-hand `got` value, lineage comment, `nix-instantiate --parse` | Critical | S | Bug |
| 5 | Build the crm binary at the locked rev; `nix path-info` on the output | Critical | S | Bug |
| 6 | media-atlas at `768ccae`: read the serve tests from proof-2; red → upstream row | Critical | S | Bug |
| 7 | CV: commit the two templ rewordings with a tidy module pair and push (g.1); candidate probe first if I own it | Critical | S | Bug |
| 8 | Float cv; re-measure or drop `cv.nix:268` (drop only if CV's own bake equals the got value) | Critical | S | Bug |
| 9 | cqrs-bench at go-cqrs-lite `67bbecb`: FOD validity; upstream re-measure or a consumer shim | High | S | Bug |
| 10 | tracking-papers at `24b8ce0`, mr-sync at `a39881d`: outputs valid | High | S | Bug |
| 11 | Port the proven lock and shims to the main tree in one batch; read back the six lock revs | Critical | S | Bug |
| 12 | Clean-HEAD frozen-worktree keep-going rc=0 at a named rev | Critical | L | Bug |
| 13 | Deploy (owner's word); then profile AND boot-entry anchor check | Critical | M | Bug |
| 14 | After the deploy: `scripts/pre-deploy-check.sh --section-11-only`; tick the tracking-papers row | High | S | Bug |
| 15 | PMA: push `8e19606`; float the SystemNix input; consumer shim check; deploy; prove from the journal that go-cqrs-lite, go-htmx, go-legalparty, go-google-oauth, SwettySwipperWeb and project-discovery-sdk commit again | High | S | Feature |
| 16 | PMA: verify the worker-pin mechanism (read `os/exec` in go1.27.4; a fake-go test whose grandchild holds the pipe) | High | S | Bug |
| 17 | PMA: bound gate occupancy (`Cmd.WaitDelay`, `Setpgid` plus a group kill) with that test | High | M | Bug |
| 18 | PMA: decide whether gate runs belong on the batch workers at all | High | M | Decision |
| 19 | `docs/agents/nix-flakes.md`: a float wave needs the eval probe (the media-atlas assertion case) | Medium | S | Documentation |
| 20 | `docs/agents/shell-devtools.md`: the queued facts plus the subshell parse failure and the PMA sibling link | Medium | S | Documentation |
| 21 | Queue twins for the library-only rows of 03:08 and of this report | Medium | S | Cleanup |
| 22 | Attribute the 05:00 to 09:00 IO storm (session-3230.scope pgids 1133475 and 790235, `system.slice` 31 MB/s) | High | M | Bug |
| 23 | Pressure-aware admission for agent builds (heavy-job plus a PSI gate) | Medium | M | Decision |
| 24 | Remove `~/.cache/build-fix-20261203/proof` when the work ends | Low | S | Cleanup |
| 25 | Annotate the 03:08 report: root 5a was the FOD only | Medium | S | Documentation |
| 26 | crm `go.mod:299` relative sibling replace: confirm the prepared source handles it at `d7d3c73` | Medium | S | Bug |
| 27 | crm's re-pin onto `systemcatalog/v4.1.0` (tag commit `825434f`): the crm session's; nothing for SystemNix until it lands | Low | S | Bug |
| 28 | Prove-before-float gate: add the eval leg as its first leg to the `[decision]` row | Medium | S | Decision |
| 29 | SystemNix is 6 ahead of `origin/master`: push is the owner's | Low | S | Cleanup |
| 30 | `scripts/toplevel-roots.sh` (row of 03:08): independent roots plus end-output validity from one log | Medium | S | Feature |
| 31 | templ repos: a `templ generate` check before push (row of 03:08) | High | S | Feature |
| 32 | The 15 failed units of the 05:17 probe: triage by the owning sessions | High | M | Bug |

Items 15 to 18 and 22 to 23 are brainstorm for the libraries, not commitments of this task.

## g) Questions I cannot answer myself

1. **CV.** The two-line templ rewording that unblocks the SystemNix build has sat uncommitted in `~/projects/CV` since before 03:08 (25 dirty files, no commit since 00:12:23, the CV session looks gone; the daemon cannot pick it up: queue starved, and the tree's `go.mod`/`go.sum` were out of sync at 02:02). I did not touch that tree. May I commit only those two files on CV master after proving the candidate builds (push stays yours), or do you or the CV session own the commit?
2. **media-atlas's new contract.** Its module now refuses to evaluate without `services.media-atlas.hub.auth.publicUrl`, and the tip adds a login page ("feat(css): style the login page in the atlas theme"). Is wiring SystemNix's consumer to the new auth (public URL, provider, client secret through Pocket ID) mine to do, or is the media-atlas session landing that change in SystemNix too? If it is mine: LAN bypass like the other Layer 2 services, or auth for everyone?
3. **Deploy authority.** Once a clean-HEAD proof is rc=0 at a named rev: do I run `nix run .#deploy` (no watcher is armed now), or do you?

## Harvest record

Applied right after this file was written (library-only where the queue cap of three new rows per session is reached; the queue row for the PMA fix is ticked on both surfaces):

- Tick on both surfaces: "PMA: make the build gate pass library-only root modules" (`TODO_LIST.md`, `docs/todo/pipeline.md`), close-out text names the sentinel deviation, `8e19606`, and that it is not pushed or live.
- `docs/todo/pipeline.md`, new rows: media-atlas consumer `hub.auth.publicUrl` (`[ready]`, queue twin owed); PMA roll-out of the gate fix (`[blocked:push]`); PMA gate worker occupancy (`[decision]`); PMA queue starvation census (`[watch]`); eval probe before a float wave (`[ready]`, docs, queue twin owed); crm binary never built at the locked rev (`[ready]`, queue twin owed).
- `docs/todo/pipeline.md`, UPDATE on "Prove and deploy once the four unbuildable upstream tips build (CV, mr-sync, crm, media-atlas)".
- Deliberately not queued: f.22 and f.23 (storm attribution and admission belong to the stability library and need an owner decision), f.32 (other sessions' units).

TODO gate result: `bash scripts/check-todo-system.sh` rc=0 at 11:49:14, `OK: TODO queue/library structure clean` (`gate-1145.log`); the WARN lines are the standing ones (124 unharvested §f-bearing reports, none of them this file). Applied by `harvest-1145.sh` in one batch: `TODO_LIST.md` 1 line changed, `docs/todo/pipeline.md` 8 lines added and 2 changed. No hand commit; the daemon sweeps the three files.
