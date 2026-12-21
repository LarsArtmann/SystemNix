# Status report: modloc/ai-meter/journal-serve cleanup, eval green, deploy pending

**Date:** 2026-12-21 08:16 CET\
**Repo:** `/home/lars/projects/SystemNix`\
**Scope:** Current session work on the modloc split-brain cleanup wave, ai-meter/journal-serve upstream migration, pbx sync guard, audit fallout, and verification.\
**Overall verdict:** Most in-tree cleanup is complete and the full evo-x2 toplevel evaluation is now green from frozen worktrees, but nothing is deployed, the legacy bash modloc retirement is still pending, `ai-meter-vm` is not yet green, and the newest auto-commit is one commit ahead of origin.

## Repo state at report time

- Branch: `master`, ahead of `origin/master` by 1.
- Latest commits:
  - `1afe894da` `chore: auto-commit 7 changed file(s) (heuristic)` (includes the latest `test-ai-meter.nix` and `ai-meter.nix` fixes; not pushed yet)
  - `8e51337f5` `docs(status): record follow-up verification and cleanup decisions` (pushed)
  - `d1076e359` `chore: auto-commit 1 changed file(s) (heuristic)` (pushed; frozen-worktree toplevel eval green at this rev)
- Foreign changes left untouched:
  - staged `modules/nixos/services/television-hook.nix`
  - modified `docs/status/2026-12-21_04-06_r-homeassistant-...md`
  - modified `docs/status/README.md`
  - untracked `docs/planning/2026-12-21_07-14_SUPERB-homeassistant-...md`
  - untracked `docs/status/2026-12-21_07-10_gate-fix-...md`
- Host condition throughout the later verification: extreme IO storm, load 88 to 286, IO PSI `some` roughly 60 to 89 percent, `full` roughly 30 to 73 percent. Deploy held deliberately.

## a) FULLY DONE

1. **Pareto plan written and pushed:** `docs/planning/2026-12-21_00-15_SUPERB-modloc-class-split-brain-ai-meter-journal-pbx-upstream-adoption-pareto-plan.md`, with tiers, mermaid graph, and execution-status addendum.
2. **C01 ai-meter upstream wrapper landed in tree:** `modules/nixos/services/ai-meter.nix` imports `inputs.ai-meter.nixosModules.ai-meter`; host extension retains `clients.*.persistentKey`, `lanApi.enable`, `upstreamExtras`, `modelState`, sops secrets/templates, unit hardening, and registry/Gatus integration.
3. **C02 journal-serve upstream wrapper landed in tree:** `modules/nixos/services/journal-serve.nix` imports `inputs.journal.nixosModules.default`; host defaults and unit layer retained, including the deliberate `ExecStart` override without `--users-db`; targeted eval returned port `8484`.
4. **C07 modloc Go-vs-bash parity proven:** Go modloc matched the old bash modloc on five fixtures (`SystemNix`, `go-cqrs-lite`, `collector-utils -l rust`, marker-less scratch, tie scratch). Results under `/home/lars/.cache/modloc-parity-results-1797809550`.
5. **C08 modloc package eval pin and negative leg:** `tests/default.nix` `modloc-package` check compares evo-x2 package to `inputs.modloc`; legacy bash package rejection leg added; check build green at `/nix/store/i2crxiikb23sjbg265k47lk04p1msip5-modloc-package-check`.
6. **C05 pbx backup-pull sync fixed and guarded:** embedded script matches upstream `pbx-artmann/backups/evo-x2/pbx-backup-pull.sh`; `scripts/check-pbx-backup-pull-sync.sh` added (OK on current, rc 1 on mutant), wired into `.githooks/pre-commit`.
7. **C09 hermes assessment recorded:** stay on custom module; reasons documented in `docs/services/hermes.md` (unit naming, boot ordering, projects bind, helper units, sops/UID, tests).
8. **C10 domains assessment recorded:** `ci-watchdog` already retired in configuration; TODO row closed; upstream `-R` fix still open.
9. **C11 todo-list-ai assessment recorded:** package remains `null`; upstream module intentionally unused; keep backlog row.
10. **C12 unreferenced repos classified:** separate-host, adoptable (`darknet-monitor`, `bimi-lens`), dead repositories identified; decision rows added to `docs/todo/services.md` for the two adoptable repos.
11. **C13 stale locked inputs audited:** 14 safe-to-float inputs, 6 keep-pinned inputs documented; watch row added to `docs/todo/upstream.md`.
12. **Docs updated:** `CHANGELOG.md` entry and overclaim correction; `docs/services/ai-meter.md`, `docs/services/journal.md`, `docs/services/pbx-backup-pull.md`, `docs/services/hermes.md`; `docs/todo/services.md` rows closed; journal runbook row updated.
13. **C06 split-brain guard built and wired:** `scripts/check-upstream-module-split-brain.sh` added; scans 192 module files against 56 local nixosModules repos; 0 hits; shellcheck clean; wired into `.githooks/pre-commit` with synthetic negative fixture proof.
14. **Ai-meter full-eval blockers fixed:**
    - Removed duplicate `disabledDashboard` assignment that collided with upstream's read-only `services.ai-meter.dashboard`.
    - Fixed broken assertion `negativePrices == [ ]` to `negativePrices == { }` on the attrset.
    - Fixed `inherit upstreams;` to `upstreams = upstreamsWithExtras;` so `quotaProvider` and `modelState` overlays actually reach upstream.
    - Updated `tests/test-ai-meter.nix` from old `upstreams.zai.quotaProvider` to `upstreamExtras.zai.quotaProvider`.
15. **Full evo-x2 toplevel eval GREEN from frozen worktrees:**
    - At `25be3fe2f` plus ai-meter assertion fix: rc 0, `/nix/store/w9y5i3dsj39ash9a8k57b78i5v5mb3bs-nixos-system-evo-x2-27.05.20261216.23bf328.drv`.
    - At `d1076e359`: rc 0, `/nix/store/z1xd5bjya4w28n54b2r1ak0k26d3yp5r-nixos-system-evo-x2-27.05.20261216.23bf328.drv` (worktree `/home/lars/.cache/modloc-wave-wt2`).
16. **Status/plan reports updated and committed:** `docs/status/2026-12-21_04-32_modloc-class-cleanup-execution-partial-deploy-blocked-self-review.md` includes follow-up fixes and the green-eval proof; planning addendum appended; commit `8e51337f5` pushed to origin.
17. **Pushes completed:** `3fadc9809..d1076e359` and `d1076e359..8e51337f5` pushed successfully. Latest `1afe894da` remains ahead by 1.
18. **Safety boundaries respected:** no host deploy, no destructive rollback, no foreign file edits/commits, `trash`/no `rm`, no secret values written, and all verification was read-only.

## b) PARTIALLY DONE

1. **C03 deploy modloc Go binary:** In-tree consumer cutover exists (`systems/evo-x2.nix`, modloc package pinned), but nothing is installed live. Host pressure prevented deploy.
2. **C04 remove legacy bash modloc from `nixos-modules`:** Retirement steps understood and documented in `~/projects/nixos-modules/modules/modloc/README.md`, but removal has not started because live cutover is not proven yet.
3. **C14 documentation and CHANGELOG:** Updated and corrected, but the final entry still says deploy/eval state from before the green frozen eval; needs one final refresh after deploy.
4. **C15 full verification:** Targeted evals, modloc-package check, and full evo-x2 toplevel eval are green; `nix flake check --no-build --all-systems` was not run, and `ai-meter-vm` is not yet green.
5. **C16 commit and push:** Committed and pushed through `8e51337f5`; latest auto-commit `1afe894da` (ai-meter/test fixes) is not pushed yet.
6. **C17 deploy verification:** Not started because deploy is pending. Live checks for modloc symlink/version/scan, journal-serve unit and ai-meter health/metrics are outstanding.
7. **C18 TODO harvest:** Several rows closed or added (`pbx`, `domains`, adoptable repos, stale inputs), but a full §f harvest from the new status reports and audit reports is not complete.
8. **C19 modloc tag decision:** Question asked; owner decision not yet received.
9. **VM verification of ai-meter wrapper:** Evaluation and derivation construction progressed, then the 900 s run timed out at the VM-test derivation under severe host load. A retry was launched after load dropped; result was not captured before this report.
10. **C06 guard effectiveness:** Script passes and negatives are synthetic; it has not yet been exercised by a real full pre-commit commit other than the earlier hook wiring.

## c) NOT STARTED

1. Live deploy of the updated evo-x2 generation carrying Go modloc, ai-meter wrapper, journal-serve wrapper, pbx guard-related config, and docs-neutral code changes.
2. Post-deploy proof that `/run/current-system` equals the new profile generation and boot anchor state is valid.
3. Live proof of Go modloc: `/run/current-system/sw/bin/modloc` resolves to `modloc-7664fa5d...`, `modloc --version` outputs `modloc version 7664fa5`, and a real `modloc -l go ~/projects/go-cqrs-lite` scan works.
4. Live proof of ai-meter: service on port 8107, metrics port 8108, health and `/metrics` families, rendered sops config, and Gatus checks after restart.
5. Live proof of journal-serve: unit starts under new wrapper, port 8484 answers, Gatus `*Hauptbuch*` check still works, and no passkey/login regression.
6. Legacy bash modloc retirement edits in `~/projects/nixos-modules` (delete module and contract test, drop flake check/description entry, README/FEATURES rows, renames tombstone) and its three verification commands.
7. `nix flake update nixos-modules` in SystemNix after the upstream retirement commits, followed by re-eval.
8. Modloc tag/release decision in `github:LarsArtmann/modloc` (current rev-versioned `7664fa5`).
9. Safe input float wave (14 inputs) with targeted proof; no lock floats applied.
10. Full `nix flake check --no-build --all-systems` proof.
11. `ai-meter-vm` green result.
12. Journal-serve VM/unit test and any missing wrapper regression test.
13. Final status/CHANGELOG refresh after deploy and live proofs.
14. Full harvest of status-report §f follow-ups into TODO queue/domain libraries.
15. Optional README/domain-language documentation for the new guard script and wrapper decisions.

## d) TOTALLY FUCKED UP

No irreversible damage or data loss occurred, and no host was mutated. However, several important process failures happened:

1. **Overclaimed wrapper verification:** an earlier CHANGELOG sentence claimed both wrapper modules evaluate the evo-x2 toplevel when only targeted option evals had passed. That was corrected in docs, but it should never have been written.
2. **Ai-meter wrapper had multiple latent regressions hidden by targeted evals:** readOnly `dashboard` collision, broken `negativePrices == [ ]` attrset check, and `inherit upstreams` dropping `upstreamsWithExtras`. The full eval and VM test found them; targeted `port` eval did not.
3. **ai-meter test was left on old option shape:** `test-ai-meter.nix` still used `upstreams.zai.quotaProvider`; only the VM test exposed it.
4. **Subagent output-token exhaustion twice:** the ai-meter readOnly fix subagent stopped mid-response twice and did not finish verification; the edit landed, but I had to take over verification.
5. **Subagent stall:** the stale-inputs watch-row subagent stalled for 13 minutes on a one-row edit and was stopped; I appended the row manually.
6. **Late push:** the latest auto-commit `1afe894da` is still ahead of origin at report time.
7. **VM test not completed:** `ai-meter-vm` timed out under host load before producing a green verdict, so wrapper runtime behavior remains unproven.
8. **Deploy never attempted:** correct for safety under IO pressure, but it means the host is still on the old modloc and old wrappers despite in-tree work.

## e) WHAT WE SHOULD IMPROVE

### What I forgot

- Forgot to update **all callers/tests** when renaming ai-meter's host-side `upstreams` extension to `upstreamExtras`.
- Forgot to verify that `upstreamsWithExtras` was actually assigned into `services.ai-meter.upstreams`; the let-binding was dead.
- Forgot to run `checks.x86_64-linux.ai-meter-vm` immediately after the wrapper migration instead of stopping at a targeted `port` eval.
- Forgot that an attrset comparison against a list (`negativePrices == [ ]`) is always false and would fail only when the full assertion set is forced.
- Forgot to push the newest auto-commit after the final ai-meter/test fixes.
- Forgot to update the report to say "VM test attempted and timed out under host load" rather than leaving the test state vague.

### What could have been done better

- Treat "targeted option eval green" as insufficient evidence for a wrapper migration; require full toplevel eval plus the relevant VM test before any CHANGELOG wording.
- Inspect every reference to renamed or removed option names with `rg` immediately after each wrapper edit.
- Run full eval from a frozen worktree from the start when the shared tree is busy; shared-tree `contents have changed` errors wasted time.
- Verify subagent claims from their tool output rather than trusting their summary, and stop/restart a stalled subagent earlier.
- Keep the deploy boundary explicit: pressure-gated deploy was correctly skipped, but the status report must always separate "in tree" from "live".

### What we can still improve

- Build and test the full system before writing any completion claim.
- Make wrapper regressions impossible to merge by adding targeted test legs for: readOnly option collision, negative price rejection, `upstreamExtras.quotaProvider` render, and `modelState` render.
- Add a pre-commit or flake check that catches dead top-level let-bindings used by option assignment (or at least a test that asserts the rendered config includes those fields).
- Ensure every session ends with a push or an explicit "ahead by N" line in the status report.
- Prefer frozen worktree results in reports and include the exact rev and drv path, which this report now does.

## f) Up to 50 things we should get done next

1. Push `1afe894da` to `origin/master`.
2. Re-run `checks.x86_64-linux.ai-meter-vm` from the frozen worktree and record the result.
3. If `ai-meter-vm` fails, fix the first failing leg and rerun until green.
4. Run targeted journal-serve tests or unit eval after wrapper migration.
5. Run `nix flake check --no-build --all-systems` at a calm moment.
6. Wait for host IO pressure to clear before any deploy.
7. Build the evo-x2 toplevel from current HEAD in a frozen worktree.
8. Compare the current HEAD drv path with the evaluated drv path before deploy.
9. Run `nix run .#deploy` only when pressure gates permit.
10. Verify `readlink /run/current-system` equals the newest `system-N-link`.
11. Verify `/boot/loader/loader.conf` preferred entry points at the new generation.
12. Verify `/run/current-system/sw/bin/modloc` is the Go store path.
13. Run `modloc --version` and confirm `modloc version 7664fa5`.
14. Run `modloc -l go ~/projects/go-cqrs-lite` and compare with parity baseline.
15. Verify `ai-meter` unit is active on port 8107 and metrics on 8108.
16. Verify `ai-meter` `/health` and `/metrics` families respond.
17. Verify ai-meter rendered config contains `quota_provider` and `model_state`.
18. Verify ai-meter Gatus checks after restart.
19. Verify `journal-serve` unit is active on port 8484.
20. Verify journal Gatus check still matches `*Hauptbuch*`.
21. Verify journal-serve login/passkey behavior after wrapper start.
22. Verify no unexpected unit failures after deploy.
23. Update `CHANGELOG.md` with live proof results.
24. Update the status report with deploy outcome and live evidence.
25. Update plan addendum with live completion state.
26. In `~/projects/nixos-modules`, remove `modules/modloc/`.
27. Remove `tests/modloc-contract.nix`.
28. Drop `modloc-contract` from `flake.nix` check list and description.
29. Drop modloc negative group from `tests/negative/run.sh`.
30. Remove README and FEATURES rows for legacy modloc.
31. Reword readme-drift comment.
32. Add modloc removed-option tombstone to `_renames.nix`.
33. Run `nix flake check` in `nixos-modules`.
34. Run `bash tests/negative/run.sh` in `nixos-modules`.
35. Run `nix flake check --all-systems --no-build` in `nixos-modules`.
36. Push `nixos-modules` to Forgejo origin first, then mirror.
37. Run `nix flake update nixos-modules` in SystemNix.
38. Re-evaluate evo-x2 after updating `nixos-modules`.
39. Decide `darknet-monitor` adoption or decline.
40. Decide `bimi-lens` adoption or decline.
41. Decide modloc tag/release policy.
42. Apply safe input floats one input at a time with targeted checks if owner approves.
43. Keep `templ`, `hermes-agent`, `go-taskqueue` pinned until clean.
44. Harvest every new §f follow-up into TODO queue/domain libraries.
45. Refresh `docs/todo/upstream.md` stale-input row after any float.
46. Refresh `docs/todo/services.md` adoptable rows after owner decision.
47. Run the pbx guard through one real commit to prove hook integration.
48. Run the split-brain guard through one real commit or targeted hook test.
49. Check `docs/status/README.md` index for the new report.
50. Re-check foreign dirty/untracked files before any final commit or push.

## g) Questions for the owner (up to 3, cannot figure out alone)

1. **Deploy under pressure:** If pressure gates still refuse when the next calm window arrives, should I wait indefinitely, or do you authorize a `DEPLOY_FORCE_PRESSURE` deploy once the toplevel is built and evaluated?
2. **Adoptable repositories:** Should `darknet-monitor` and/or `bimi-lens` become evo-x2 services now, or stay external with decision rows?
3. **Modloc release policy:** Should `github:LarsArtmann/modloc` be tagged/released as a version now, or remain rev-versioned at `7664fa5`?

## Evidence index

- Frozen eval at `25be3fe2f` + assertion fix: `/home/lars/.cache/toplevel.wt.drv` and `/home/lars/.cache/toplevel.wt.err`; drv `/nix/store/w9y5i3dsj39ash9a8k57b78i5v5mb3bs-nixos-system-evo-x2-27.05.20261216.23bf328.drv`.
- Frozen eval at `d1076e359`: `/home/lars/.cache/toplevel.wt2.drv` and `/home/lars/.cache/toplevel.wt2.err`; drv `/nix/store/z1xd5bjya4w28n54b2r1ak0k26d3yp5r-nixos-system-evo-x2-27.05.20261216.23bf328.drv`.
- VM test attempts: `/home/lars/.cache/aimeter-vm.err`, `/home/lars/.cache/aimeter-vm2.err`, `/home/lars/.cache/aimeter-vm3.err`, `/home/lars/.cache/aimeter-vm4.*`.
- Worktrees: `/home/lars/.cache/modloc-wave-wt`, `/home/lars/.cache/modloc-wave-wt2`.
- Guard test: `bash scripts/check-upstream-module-split-brain.sh` returned 0 with `192 module files; 116 own option paths; 56 local nixosModules repos compared; 0 hits`.
- TODO system check: `bash scripts/check-todo-system.sh` returned 0 with `OK: TODO queue/library structure clean`.
