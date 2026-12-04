# Build fix, continuation: 3 of 6 roots closed, crm consumer shim re-baked, CV / crm / media-atlas tips still mid-flight, PMA build gate holds library-root repos (status + self-review, 2026-12-04 03:08)

**Scope:** the continuation of the `fiy build properly` session, 2026-12-03 23:24 to 2026-12-04 03:08 CET (the first part is
[the 22:51 report](./2026-12-03_22-51_build-fix-six-roots-two-stale-fods-four-broken-upstream-tips-nothing-landed-in-systemnix-status-self-review.md)).
Owner asks, in order: "fix build properly" (standing), then "READ, UNDERSTAND, RESEARCH, REFLECT ... Execute and Verify them
one step at a time. Repeat until done", then this report. The self-review ("what did you forget / better / improve") is
answered in sections (d) and (e).

**Verified here (command and artifact named):**

- Enumeration 2 of the first part, now finished: `keepgoing-2.log` (348 lines), `rc=1 rev=7080cbee7 at 2026-12-03 23:06:07`,
  "these 57 derivations will be built", 5 independent roots.
- Lock reads at four HEADs (`git show HEAD:flake.lock | jq`, nodes resolved through `.nodes.root.inputs`): `b725c6712` 23:24,
  `04f61a8db` 23:33 (the lock wave, 112 changed lines), `9a1d2db3f` 00:58, `42a7e8165` 03:04.
- Probe 2, the load-bearing run: worktree `~/.cache/build-fix-20261203/probe` at `3bfbbf765` (lock identical to HEAD's for the
  six inputs), relocked with `nix flake lock --override-input cv github:LarsArtmann/CV/master --override-input media-atlas
  git+file:///home/lars/.cache/build-fix-20261203/atlas-fix` (a detached snapshot of media-atlas `f8fab3c`), then `nix build
  --impure --no-link --keep-going --expr '(builtins.getFlake "<probe>").nixosConfigurations.evo-x2.config.system.build.toplevel'`,
  00:38:39 to 01:00:03, rc=1, "these 47 derivations will be built", 36 `error: Cannot build` lines, 3 independent roots
  (`~/.cache/build-fix-20261203/probe-2.log`).
- The crm go-modules FOD with the re-baked shim: `nix build --impure --no-link --expr '... inputs.crm.packages.x86_64-linux.default.
  overrideAttrs { vendorHash = "sha256-xM7dLiQ5..."; }.goModules'` in the same worktree, rc=0 at 01:37:18
  (`probe-crm-fod.log`).
- Store validity of the closed roots, read with `nix path-info <output>` on the outputs of each input's own package drv:
  `mr-sync-d934902e...` binary and go-modules VALID, `cqrs-bench-901f4f60...` binary and go-modules VALID,
  `tracking-papers` `print-supplements-weekly` binary VALID (01:55 and 02:3x).
- `nix log /nix/store/6a1v558ydak1x2l4wivzxi4faj46clq2-atlas-f8fab3c.drv` (263 lines, `atlas-f8fab3c.nixlog`), failing tests at
  lines 110 to 150.
- Probe 3, both upstream working trees through the same graph (`nix flake lock --allow-dirty-locks --override-input cv
  git+file:///home/lars/projects/CV --override-input media-atlas git+file:///home/lars/projects/media-atlas`, then one build per
  input's default package), 02:02:45 to 02:06:24 (`probe-3-trees.log`).
- PMA build gate: `journalctl -u projects-management-automation` since 2026-12-03 00:00 (17 gate holds for go-cqrs-lite, first
  16:00:18, last 23:27:58 streak 18 cooldown 4h); `pma-daemon/buildgate.go:123-220` in `~/projects/projects-management-automation`
  (`319450c8`); `/etc/projects-management-automation/service.yaml` (`"auto_push":false`); the reproduction in
  `~/projects/go-cqrs-lite` (three commands, results in (d).1).
- Upstream tips and local heads read four times (`gh api repos/LarsArtmann/<repo>/commits/<branch>`, `git rev-parse`,
  `git status --short`), last read 03:08: table below.

**NOT verified here:**

- A green toplevel: never reached. HEAD `42a7e8165` does not build at report time (3 roots, all in upstream tips).
- A clean-HEAD enumeration: no keep-going run without input overrides was made in this continuation. The root map rests on
  probe 2, whose base `3bfbbf765` carries the same lock as HEAD for the six inputs but none of HEAD's later commits
  (kdump capture units, audio, selftests, knowledge-graph integration): nothing has built those.
- media-atlas after `f8fab3c`: its local head moved to `ec6b92a` (clean, unpushed) and was not probed; the serve-test
  verdict is for `f8fab3c` only.
- crm after its re-pin: `go.mod` in the working tree says `systemcatalog/v4 v4.1.0`, the commit does not exist yet.
- go-cqrs-lite at its new tip `67bbecb4` (the systemcatalog release) in SystemNix's graph: the lock still holds `901f4f60`.
- Whether the crm session also bumps its flake pin (`flake.nix:31`, still `d0a91eda` at 02:47).
- The NOW-block bullet "root disk pinned by a runaway database copy of another session (pid 1717451)": read, not looked at.
- `nix flake check`, `scripts/session-start-probe.sh` (not run, again), any deploy, any push, any commit by hand.
- Who ran the 23:33 lock wave: no timer exists for it (`systemctl list-timers` has no flake or lock entry); a session did.

SystemNix HEAD at report time: `42a7e8165` (02:28:34), 40 commits ahead of `origin/master` (last push 19:44).

**Headline:** the build is NOT fixed, but the picture halved. Of the 6 roots behind the 60 failed builds, 3 are closed
(tracking-papers, cqrs-bench, mr-sync), 2 had their first failure fixed upstream and now fail one layer later (CV, media-atlas),
and crm is half closed (the SystemNix consumer shim is re-baked; the binary still needs crm's re-pin onto the systemcatalog
release that was tagged at 02:2x). Every open half lives in a repo with a live owner session. One SystemNix file was edited
(`modules/nixos/services/crm.nix`, the shim, committed by the daemon as `dee2faed2` and `b9353529b`). Nothing was pushed.

## Root map (v2)

Read from `probe-2.log` at `3bfbbf765` + CV remote tip + media-atlas local `f8fab3c`; the lock column is HEAD's at 03:04.

| # | Root (enumeration 1) | State at report time | Evidence |
| - | -------------------- | -------------------- | -------- |
| 1 | tracking-papers stale go-modules bake | **CLOSED** | lock `ec5e6b04`; `print-supplements-weekly` output valid (`nix path-info`) |
| 2 | cqrs-bench go-modules bake gap | **CLOSED** | go-cqrs-lite `901f4f60` "Re-measure the cqrs-bench go-modules vendorHash" (23:14, on origin); lock `901f4f60`; go-modules and binary outputs valid |
| 3 | CV prepared-source validation (`cqrs-htmx/v4`) | **First half CLOSED, second half OPEN** | CV `84b4b6da5` "Wire the cqrs-htmx flake input behind the existing v4.17.0 require" (00:12, pushed); lock `84b4b6da`; `cv-prepared-source-84b4b6d` builds. Behind it: `cv-84b4b6d-go-modules` exits 1, templ parse errors in two committed files (`probe-2.log:104-117`) |
| 4 | mr-sync prepared-source validation (templ-components) | **CLOSED** | mr-sync `d934902e` wires templ-components as a rev-pinned input in `deps` (`flake.nix:66-72`, `:204`, `:231`); lock `d934902e`; go-modules and binary outputs valid |
| 5 | crm `DeriveDeployment` | **Half CLOSED (SystemNix side), half OPEN (upstream)** | 5a: the consumer shim in `crm.nix` was stale at `8668f376` (`probe-2.log:88-90`), re-baked, FOD rc=0. 5b: go-cqrs-lite tagged `systemcatalog/v4.1.0` (tip `67bbecb4`, 02:23); crm still pins `d0a91eda` at its tip |
| 6 | media-atlas docs-drift test | **First half fixed locally, second half OPEN** | at local `f8fab3c` (23:22, unpushed) `TestCLIDocsMatchGeneratedTree` passes; 5 serve tests fail instead (`atlas-f8fab3c.nixlog:110-150`); remote tip is still `2f98d566`, where the docs test fails |

Probe 2's three independent roots, verbatim class: `kith-crm-8668f376...-go-modules.drv` (hash mismatch, specified
`pcWcJixv...`, got `xM7dLiQ5...`), `cv-84b4b6d-go-modules.drv` (builder exit 1), `atlas-f8fab3c.drv` (builder exit 1). The
other 33 `Cannot build` lines all carry `Reason: N dependencies failed`.

Upstream at 03:08 (remote tip / local head / dirty files): CV `84b4b6da` / `84b4b6da5` / 25. mr-sync `d934902e` / `422cc09` /
0. crm `8668f376` / `f89a813` / 13. media-atlas `2f98d566` / `ec6b92a` / 0. go-cqrs-lite `67bbecb4` / `67bbecb4f` / 1.
tracking-papers `ec5e6b04` (lock equal).

## a) Fully done

| # | Item | Evidence |
| - | ---- | -------- |
| 1 | Enumeration 2 read in full: 5 roots at `7080cbee7`, root 1 gone | `keepgoing-2.log`, `rc=1` at 23:06:07; extraction by `grep -A1 "error: Cannot build"` with the cascade filter |
| 2 | Root 1 closed and proven from the store | `print-supplements-weekly` output valid at lock `ec5e6b04` |
| 3 | Root 2 closed and proven from the store, with NO SystemNix shim (the planned `flakePkgShim` would now be the stale surface) | go-cqrs-lite `901f4f60` on origin; lock `901f4f60`; `cqrs-bench-901f4f60...` go-modules and binary valid |
| 4 | Root 4 closed and proven from the store | mr-sync `d934902e` on origin; lock `d934902e`; go-modules and binary valid |
| 5 | Root 3, first half: the validation gap is gone upstream and floated | CV `84b4b6da5` (my `publicDeps` line of the first part plus a rev-pinned `cqrs-htmx` input in `deps`), pushed 00:12; `cv-prepared-source-84b4b6d` builds (it is in probe 2's build list with no error) |
| 6 | Root 5a: SystemNix's crm consumer shim re-baked at the locked rev | `scripts/fod-hash-diff.sh probe-2.log --apply` (1 site), lineage comment added at `modules/nixos/services/crm.nix:88-91`, hash at `:92`; daemon commits `dee2faed2` (01:25:44, the hash) and `b9353529b` (01:34:05, the comment); `nix-instantiate --parse` ok; the FOD builds rc=0 (`probe-crm-fod.log`) |
| 7 | Root 6, first half: the docs drift is fixed at media-atlas `f8fab3c` | `docs/cli.md` regenerated (42575 to 28885 bytes); the failing-test list at `f8fab3c` no longer contains `TestCLIDocsMatchGeneratedTree` |
| 8 | First part's throwaway worktrees removed | `git worktree remove` of `wt` and `wt-probe` at 23:5x; the two snapshot worktrees of this part (`atlas-fix`, `cv-fix`) removed at 03:08; one probe worktree remains (see (c).9) |
| 9 | PMA build-gate defect found, reproduced first-hand, sized | (d).1 |
| 10 | Correction of a working assumption of the first part: nothing auto-pushes | `service.yaml` `"auto_push":false`; SystemNix 40 ahead of `origin/master` |

## b) Partially done

| # | Item | Works now | Open | Blocker | Effort |
| - | ---- | --------- | ---- | ------- | ------ |
| 1 | **Root 3, CV second half** | prepared source builds at `84b4b6da` | `cv-84b4b6d-go-modules` exits 1: `admin_brain.templ:27:241` and `console_lessons.templ:79:36`, "for: unterminated" (prose `</a> for the full state.` parsed as a Go `for`); the CV working tree rewords both ("to see the full state.") but had 25 uncommitted files at 03:08; behind that the tree's `go.mod`/`go.sum` are out of sync (the FOD's tidy assertion, `probe-3-trees.log:22-58`) | CV session: commit the rewording with a tidy module pair and a re-baked vendorHash, push; then SystemNix re-floats and re-measures or drops `cv.nix:268` | S once pushed; M if the tidy drift is real |
| 2 | **Root 5b, crm re-pin** | go-cqrs-lite `systemcatalog/v4.1.0` is tagged and on origin (tip `67bbecb4`, 02:23); crm's working tree requires `v4.1.0` (`go.mod:122`, uncommitted) | crm's tip `8668f376` still pins go-cqrs-lite `d0a91eda` (`flake.nix:31`) and requires `v4.0.1`; whether the session bumps the flake pin too is not visible; after the float the crm shim goes stale once more (the module set changes) | crm session: commit `go.mod`/`go.sum` and the flake pin, push; SystemNix: float, re-bake `crm.nix:92` with first-hand evidence | S per step |
| 3 | **Root 6, media-atlas second half** | docs test green at `f8fab3c` | 5 serve tests red at `f8fab3c` (`TestServeMapPageCarriesPlateAndDeepLink`, `TestHomeRendersLaneChipsFromReadModel`, `TestServeRegisteredRoutesUnaffectedBy404Mount` with `GET /` answering 404, `TestServePlateServesStaleCountersUnderScanDelay`, `TestServeBehavioralSpecs/the_index_page_should_not_return_404`), the in-flight cqrs-htmx migration; 8 or more local commits unpushed since 20:52 (remote tip still `2f98d566`); local head `ec6b92a` unprobed | media-atlas session: green tests, push; SystemNix: float | S once pushed |
| 4 | **Harvest of this report** | rows listed in the harvest record | applied right after this file was written; the TODO gate result is in the harvest record | none | S |
| 5 | **go-cqrs-lite float** | cqrs-bench proven at `901f4f60` | the tip moved to `67bbecb4` (release records, a pin sweep touching `systemcatalog/v4/go.mod` and two example modules); unproven in SystemNix's graph | the next float | S |

## c) Not started

1. A clean-HEAD frozen-worktree keep-going proof (blocked: the 3 open halves).
2. The cv consumer shim (`modules/nixos/services/cv.nix:268`, `vcdFrB8j...`): re-measure or drop once a CV locked rev's FOD
   builds (blocked: (b).1).
3. A deploy (blocked: no green proof).
4. The PMA build-gate fix in `~/projects/projects-management-automation` (queued, (f).1).
5. A line in `docs/agents/shell-devtools.md` for three tool-shell facts met tonight: awk imports no environment variables
   (use `ENVIRON["X"]`, not `-v`-less `X=1 awk`), `close` is an awk builtin name, `env` and `xargs` are blocked in yolo mode.
6. The re-bake of `crm.nix:92` after crm's re-pin (blocked: (b).2).
7. The prove-before-float gate (the `[decision]` row of the first part stands; tonight added one more instance, (d).2).
8. `scripts/session-start-probe.sh` (skipped again, for time).
9. Removing the probe worktree `~/.cache/build-fix-20261203/probe` (detached at `3bfbbf765`, holds a dirty throwaway
   `flake.lock` with two local overrides that must never be ported); kept on purpose while the work can continue.

## d) TOTALLY FUCKED UP

### d.1 The system

| # | What is broken | Severity | Root cause | Mitigation |
| - | -------------- | -------- | ---------- | ---------- |
| 1 | **PMA's build gate can never pass a Go repo whose ROOT module has no main package**, so their auto-commits are held in escalating cooldowns (up to 4 h) and every commit needs a hand. **Blocks the fleet's convergence.** | High (fleet) | `pma-daemon/buildgate.go:220` runs `go build -o <tmpdir> ./...`; that form exits 1 with `go: no main packages to build` when `./...` matches no main package. Reproduced in `~/projects/go-cqrs-lite` at 00:5x: daemon form rc=1 with that message; plain `go build ./...` rc=0 in 5.9 s (go1.27.4, the same binary the daemon's PATH holds); `go list` shows 0 main of 1 root package. Journal since 2026-12-03 00:00: 17 holds for go-cqrs-lite (streak 18, cooldown 4h; the staged pin sweep of 23:25 waited for a hand commit until 01:29), same output tail for go-htmx (45), go-legalparty (44), go-google-oauth (22), SwettySwipperWeb (18), project-discovery-sdk (6) | none running; fix is small ((e).1) |
| 2 | **Lock waves float onto tips nobody has built.** The 23:33 wave moved CV onto `84b4b6da`, whose two committed templ files do not parse; the same wave did good (cqrs-bench, mr-sync). | High (recurs daily) | no gate since the float gate was retired 2026-11-11; no timer, a session decides | keep-going proof after every wave (what this session did by hand, 22 minutes per pass under load) |
| 3 | **HEAD does not build**: 3 upstream tips mid-flight (CV templ, crm re-pin, media-atlas serve tests). | Blocks every deploy | each repo's session is live and mid-change | none; wait for pushes |
| 4 | **Nothing pushes.** `auto_push:false`; media-atlas has 8+ commits unpushed since 20:52 (its docs fix among them), mr-sync's local head `422cc09` is ahead of `d934902e`, SystemNix is 40 ahead (last push 19:44). | Slows every cross-repo fix | by design (pushes are the owner's) | owner push window |
| 5 | **Consumer vendorHash shims churn with every float.** The crm shim was re-baked tonight and goes stale again with crm's re-pin; the cv shim waits for its turn. | Medium | the FOD re-resolves module content from the proxy (the rev-independent class in the shim lineage comments) | paste upstream and drop when upstream's bake equals the got value (the 2026-11-20 drop-safety test) |
| 6 | **The daemon's `go build` gate cannot see templ errors**: generated `_templ.go` files exist and stay stale, so `go build ./...` passes on a tree whose `.templ` sources do not parse. | Medium | gate scope | `templ generate` in the gate or in a pre-push hook ((e).4) |

### d.2 Mine (the self-review, answered honestly)

| # | What I got wrong | Cost | What I do differently |
| - | ---------------- | ---- | --------------------- |
| 1 | **Two swallowed-error reads in one night, each nearly shipped.** (a) I read probe 2's error list through `grep ... \| head -20` and took the atlas build as passed; the output path was absent and the full list had its failure at line 199. (b) I ran `nix path-info --store /nix/store <out>` (not a store URL) and read mr-sync and cqrs-bench as NOT-VALID; the plain form and `ls /nix/store` showed both valid. Both were caught by a second, different probe, not by the first one | ~20 minutes; one wrong table avoided | root lists only from the exhaustive extraction; validity only from `nix path-info <out>` and a store listing that agree |
| 2 | **Nothing was written down for 100 minutes** (23:24 to 01:04) and the TODO rows 4127 and 4128 stayed open and harvestable for about 4 hours after they were resolved. The batch that closes them had an unterminated quote on four lines and aborted without touching the files | risk of a wasted dispatch; the first part's report said the same thing | apply queue ticks the moment a row closes, one row per call, not in one clever batch |
| 3 | **40 minutes of state discovery before the first probe** (23:24 to 00:04). The tree had moved, so most of it was needed; the probe could have started 15 minutes earlier in parallel | 15 minutes | launch the frozen-worktree creation first, discover while it evaluates |
| 4 | **`${PIPESTATUS[0]}` used once** (the documented trap; it printed empty) | none | redirect, then `$?` |
| 5 | **The row-edit helper shipped two bugs before its self-test caught them** (`close` is an awk builtin; awk imports no environment variables) | ~10 minutes | keep the self-test, it paid for itself |
| 6 | **Unasked activity in repos with live sessions**: a worktree created in CV and one in media-atlas (both removed), `go build ./...` twice and `go list` once in go-cqrs-lite (build cache writes only) | none measured | say it in the report (this line), keep such probes in detached worktrees |
| 7 | **Foreign dirty files were not flagged when seen**: at 23:24 `flake.lock` (a float in flight, committed 23:33) and `docs/agents/desktop.md` were modified and `docs/status/2026-12-03_23-18_knowledge-graph-...md` was untracked; I read them and attributed them later instead of saying so at once | none | flag in the next message, not in the report |
| 8 | **The probe base is 9 commits behind HEAD**; the root map is exact for the lock and unproven for HEAD's later modules | one more full pass owed | name the base in every claim (done above) |
| 9 | `scripts/session-start-probe.sh` skipped again | unknown | run it first, it is one call |

## e) WHAT WE SHOULD IMPROVE

| # | Suboptimal pattern | Impact | Suggested fix |
| - | ------------------ | ------ | ------------- |
| 1 | PMA gates on `go build -o <dir> ./...` only | 6 repos held today, hours of commit delay fleet-wide, and it hid a real symptom of this build (go-cqrs-lite's sweep uncommitted) | in `runStep` "build": when `go list -f '{{if eq .Name "main"}}{{.ImportPath}}{{end}}' ./...` is empty, run the plain `go build ./...` (no artifact for non-main packages); BDD test with a library-only fixture module. Queued as (f).1 |
| 2 | A lock float has no proof attached | every wave is a lottery; today 1 of 6 inputs landed on a broken tip | re-introduce a bounded prove-before-float (keep-going toplevel in a throwaway worktree at the candidate lock) or at least a post-wave enumeration whose log lands next to the wave commit; the open `[decision]` row |
| 3 | Root extraction by hand per session | truncation bugs ((d).2.1) | one script, `scripts/toplevel-roots.sh <keep-going log>`, that prints the independent roots and validates each output path with `nix path-info`; the §11 gate already does the FOD half |
| 4 | templ syntax errors pass every gate until the Nix sandbox | CV's tip broke on prose containing `for` | `templ generate` as a pre-push or gate step in templ repos (BuildFlow owns generation; a check mode would catch it) |
| 5 | Consumer shims as the default answer | churn on every float ((d).5) | keep the paste-upstream-then-drop discipline; a shim without a LIFT condition should fail review |
| 6 | Tool-shell facts are learned by trial every session | minutes per session | three lines in `docs/agents/shell-devtools.md` ((c).5) |
| 7 | Reports come last | (d).2.2 | write the scope block and the root map right after the first enumeration of a session, append as it goes |

## f) Next (ranked; up to 50 asked, 20 found)

| # | Task | Impact | Effort | Category | Harvest |
| - | ---- | ------ | ------ | -------- | ------- |
| 1 | PMA: make the build gate pass library-only root modules (fall back to plain `go build ./...` when the root module has no main package), with a test | Critical | S | Bug | queue + pipeline |
| 2 | CV session: commit the two templ rewordings with a tidy `go.mod`/`go.sum` and a re-baked vendorHash, push | Critical | S | Bug | upstream `[blocked:push]` |
| 3 | crm session: commit the `systemcatalog/v4 v4.1.0` bump and the flake pin (`flake.nix:31`), push | Critical | S | Bug | upstream row UPDATE |
| 4 | media-atlas session: get the 5 serve tests green, push (8+ commits waiting) | Critical | S | Bug | upstream row UPDATE |
| 5 | Owner: push window for CV, crm, media-atlas, mr-sync and SystemNix (40 ahead) | Critical | S | Ops | upstream rows |
| 6 | After the pushes: float `cv`, `crm`, `media-atlas`, `go-cqrs-lite` (`nix flake update <input>`, verify each lock rev), then one clean-HEAD frozen-worktree keep-going run must be rc=0 | Critical | M | Ops | pipeline row 1294 UPDATE |
| 7 | Re-bake `crm.nix:92` at the re-pinned locked rev (first-hand got), then the binary compile | High | S | Bug | pipeline row 1294 |
| 8 | Re-measure or drop the cv consumer shim at the new CV locked rev (drop-safety test: upstream bake equals got) | High | S | Cleanup | pipeline row 1294 |
| 9 | Deploy only after (f).6, with the anchor checks | High | M | Ops | pipeline row 1294 |
| 10 | Owner decision: prove-before-float gate for lock waves | High | M | Decision | existing `[decision]` row |
| 11 | `scripts/toplevel-roots.sh`: independent roots + output validity from one keep-going log | Medium | S | Tooling | pipeline, new (library-only: the session's mint cap of 3 queue rows was reached) |
| 12 | templ check before push in templ repos (`templ generate` check mode in the gate or hook) | Medium | S | Quality | pipeline, new (library-only, mint cap reached) |
| 13 | `docs/agents/shell-devtools.md`: awk `ENVIRON`, awk `close`, `env`/`xargs` blocked in yolo, `nix-store --valid-path` does not exist, `nix path-info --store /nix/store` is not a store URL | Medium | S | Documentation | pipeline, new (library-only, mint cap reached) |
| 14 | Remove the probe worktree `~/.cache/build-fix-20261203/probe` when this work ends (dirty throwaway lock) | Low | S | Cleanup | pipeline row UPDATE |
| 15 | Re-run §11 (`bash scripts/pre-deploy-check.sh --section-11-only`) once the three FODs build, then tick the tracking-papers row | Medium | S | Ops | pipeline row 1289 UPDATE |
| 16 | PMA: the templ gap (go build passes on stale generated code) is the same gate; decide together with (f).1 | Medium | S | Bug | folded into (f).1 |
| 17 | CV: `nix run .#refresh-vendor-hash` exists upstream; SystemNix's `cv.nix` shim should get a LIFT test that compares upstream's bake with the got value at each float | Medium | S | Quality | upstream, new |
| 18 | media-atlas: probe `ec6b92a` once its tree stops moving (the NAR mismatch of probe 3 was the tree changing under the lock) | Medium | S | Bug | folded into (f).4 |
| 19 | Add the "flag foreign dirty files at once" habit to this session's next continuation (d.2.7) | Low | S | Process | not harvested: a habit, not a task |
| 20 | `scripts/session-start-probe.sh` at the start of the next continuation | Low | S | Process | not harvested: session discipline, AGENTS.md already rules it |

## g) Questions I cannot answer myself

1. **crm's flake pin.** crm's working tree bumps `go.mod` to `systemcatalog/v4 v4.1.0` but `flake.nix:31` still pins
   go-cqrs-lite `d0a91eda`, and a session is committing in that repo every few minutes. I cannot see who owns that line or
   whether the bump is coming: may I raise the pin to the `systemcatalog/v4.1.0` commit myself (one line, then re-bake the
   SystemNix shim), or is the crm session doing it?
2. **Push and deploy authority.** Nothing auto-pushes (`auto_push:false`); media-atlas, mr-sync, crm and SystemNix (40
   commits) wait for a push window, and the build cannot go green before those pushes. Do you push, or do you grant this
   session push rights for `SystemNix` plus the four repos, and the deploy once a clean-HEAD proof is rc=0?
3. **Scope of the PMA fix.** The build-gate defect is reproduced and the fix is small ((e).1), but it is a change to the
   daemon's gate semantics in another repo: implement it now in `~/projects/projects-management-automation` as an uncommitted
   edit with a test (you push and float), or leave it queued for the PMA session?

## Harvest record

Applied in the same pass as this report (rows are single physical lines; edits by exact title with
`~/.cache/build-fix-20261203/todo-line.sh`, a self-tested helper):

- Queue `TODO_LIST.md`, ticked: "Add the cqrs-bench consumer vendorHash shim in lib/lars-packages.nix" (closed, no shim
  needed), "Read the second build-fix enumeration, then remove its two throwaway worktrees" (done).
- Queue, minted (the session's third and last new row): (f).1 "PMA: make the build gate pass library-only root modules".
- `docs/todo/pipeline.md`: both ticked rows' library twins; UPDATE on "Prove and deploy once the four unbuildable upstream
  tips build (CV, mr-sync, crm, media-atlas)" (now three tips, (f).6 to (f).9, (f).14); UPDATE on the tracking-papers row
  ((f).15); new `[ready]` twin of (f).1; four new `[ready]` library-only rows, each marked "queue twin owed, mint cap
  reached 2026-12-04": (f).11, (f).12, (f).13 and (f).17.
- `docs/todo/upstream.md`: ticked "go-cqrs-lite: re-bake the cqrs-bench vendorHash ..." (done upstream), "mr-sync: add the
  four templ-components module paths to publicDeps ..." (closed, fixed differently), "CV: land the publicDeps entry ..." (done
  upstream); UPDATE on the media-atlas row ((f).4, (f).18) and on the crm row ((f).3); new `[blocked:push]` row (f).2.
- Deliberately not harvested: (f).5 and (f).10 are already rows; (f).16 folds into (f).1; (f).19 and (f).20 are habits.
- Net queue effect of the whole session: 2 rows minted by the first part, 2 closed here, 1 minted here.
- TODO gate after the batch: `bash scripts/check-todo-system.sh` rc=0, "OK: TODO queue/library structure clean" (03:2x); its
  three WARNs are the pre-existing classes and do not name this report (open queue rows 3585 over cap 3555, 133 entry
  drifts, 124 unharvested §f reports; this report is cited by its rows).
- The daemon committed the batch and the first version of this file as `65b04159a` (03:28:02). Foreign uncommitted files
  seen at 03:30, not mine: `TODO_LIST.md` (1 line changed after that commit) and `docs/todo/services.md`.
