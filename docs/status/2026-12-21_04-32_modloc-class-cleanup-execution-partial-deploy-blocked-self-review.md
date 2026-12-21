# Modloc-class cleanup execution status and self-review

**Date:** 2026-12-21 04:32 CET (`date` CLI)
**Session scope:** execute the Pareto plan written after the modloc Go-repo cutover: close duplicate upstream modules, prove modloc parity/pin, sync the pbx script, add drift checks, audit remaining duplicate/stale cases, verify, deploy, and report honestly.
**Plan:** [2026-12-21_00-15_SUPERB-modloc-class-split-brain-ai-meter-journal-pbx-upstream-adoption-pareto-plan.md](../planning/2026-12-21_00-15_SUPERB-modloc-class-split-brain-ai-meter-journal-pbx-upstream-adoption-pareto-plan.md)
**Tree state at report time:** `master` is 5 commits ahead of `origin/master`; one foreign untracked status report (`docs/status/2026-12-21_04-06_r-homeassistant-...md`) is left untouched. Plan commit `2933c7044` and status commit `bcd7c1d34` were pushed to `origin/master`; later automatic commits are not pushed yet.

## a) FULLY DONE

- **Pareto plan written, committed, pushed.** Comprehensive 30-100 min tasks (19), <=12 min breakdown (87), evidence table, 1%/4%/20%/remaining tiers, guardrails, mermaid graph, and report tables.
- **ai-meter duplicate option path resolved in tree.** `modules/nixos/services/ai-meter.nix` imports `inputs.ai-meter.nixosModules.ai-meter` and keeps the SystemNix host half (`persistentKey`, `lanApi`, `modelState`, `upstreamExtras`, sops, registry, hardening). Targeted eval `services.ai-meter.port` returned `8107`, rc 0.
- **journal-serve duplicate option path resolved in tree.** `modules/nixos/services/journal-serve.nix` imports `inputs.journal.nixosModules.default`, keeps host defaults, `_journal-package.nix`, paperless-token ordering, registry/Gatus entry, and pins the passkey-free `ExecStart`. Targeted eval `services.journal-serve.port` returned `8484`, rc 0.
- **modloc package-source pin added and proven.** `tests/default.nix` has `modloc-package` asserting evo-x2's `programs.modloc.package` equals `inputs.modloc.packages.${system}.default`. `nix build --no-link --print-out-paths '.#checks.x86_64-linux."modloc-package"'` rc 0 → `/nix/store/nhibp2ys99v29j2qajxhi08w6sybbp6j-modloc-package-check`.
- **modloc Go-vs-bash parity proven on 5 fixtures.** `SystemNix`, `go-cqrs-lite`, `collector-utils -l rust`, marker-less scratch, and tie scratch all diff empty; results in `/home/lars/.cache/modloc-parity-results-1797809550`.
- **pbx-backup-pull script re-synced and guarded.** Embedded script now matches `pbx-artmann/backups/evo-x2/pbx-backup-pull.sh` exactly after Nix indent/escape normalization (`cut -d' '` drift fixed); `scripts/check-pbx-backup-pull-sync.sh` added and wired into `.githooks/pre-commit`; positive rc 0, mutant negative rc 1, `bash -n` and `shellcheck` clean.
- **Audits completed read-only.** Hermes -> stay custom; domains ci-watchdog -> already retired, `-R "$repo"` still open upstream but moot for adoption; todo-list-ai -> package-only, module intentionally unused; 10 unreferenced module repos classified 5 separate-host / 2 adoptable (`darknet-monitor`, `bimi-lens`) / 3 dead; stale-input audit identified 14 safe floats and 6 keep-pinned inputs.
- **Docs updated for the wave.** `CHANGELOG.md` entry added; `docs/services/ai-meter.md`, `docs/services/journal.md`, `docs/services/pbx-backup-pull.md` updated; status report `docs/status/2026-12-21_03-08_SUPERB-modloc-class-split-brain-cleanup-in-tree-verification-blocked-by-host-load-status.md` committed (`bcd7c1d34`).
- **No forbidden or foreign work swept.** The foreign untracked status report remained untouched; no provider switch was made after z.ai hit its limit.

## b) PARTIALLY DONE

- **C01/C02 migrations are code-complete but not test-proven.** Only targeted option evals ran; `checks.x86_64-linux.ai-meter-vm` (`tests/test-ai-meter.nix`), journal-serve rendered-unit/live checks, full flake check, and full evo-x2 toplevel eval after both wrappers together were not completed. The CHANGELOG sentence "both wrapper modules evaluate the evo-x2 toplevel" is stronger than the evidence gathered.
- **C05 pbx drift tripwire is implemented, but backlog is stale.** `docs/todo/services.md:560` still describes the verbatim-sync tripwire as open; no row update/harvest happened, and the host-only script deliberately SKIPs in CI/sandbox.
- **C08 modloc package pin is green but has no negative leg.** It proves the current Go package wins; it does not yet prove a legacy bash package fails the check.
- **C06 split-brain guard is only partial.** The pbx script-equality guard landed; the planned mechanical duplicate `options.services.*`/`options.programs.*` detector did not.
- **C13 stale-input audit stopped at analysis.** 14 safe-to-float inputs were not floated; 6 pinned inputs were not given persisted watch/decision rows; `templ` dirty state, `go-taskqueue` divergence, and `hermes-agent` lock divergence remain follow-ups.
- **C09-C13 decisions live only in the status report/CHANGELOG.** Hermes/domains/todo-list-ai decisions and the adoptable/dead classification were not harvested into `TODO_LIST.md` or `docs/todo/*.md`.
- **Commit narrative is weak.** Implementation edits were swept by the auto-commit daemon into heuristic `chore: auto-commit ...` commits instead of the detailed per-change messages requested; only the plan and status report got meaningful messages.

## c) NOT STARTED

- **C03 deploy of the modloc Go binary.** `nix run .#deploy` was not fired. Live `/run/current-system/sw/bin/modloc` still resolves `/nix/store/ff4xxwia3wy73jjhpzf0gqi96mczdkxg-modloc/bin/modloc` and still prints `unknown option: --version`; the original owner request is still not live.
- **C04 legacy bash modloc removal from `~/projects/nixos-modules`.** Intentionally held until C03 is live, per `modules/modloc/README.md`: remove `modules/modloc/`, `tests/modloc-contract.nix`, `flake.nix` entry/description, negative harness group, README/FEATURES rows, `_renames.nix` tombstone, re-pin counts, run checks, commit, push, float SystemNix input.
- **C15 full verification gate.** No full `nix flake check --no-build` / `--all-systems`, no full evo-x2 toplevel eval success, no toplevel build, no `test-ai-meter` VM run, no `journal-serve` live/VM verification, no `modloc-package` negative test.
- **C17 post-deploy verification.** No anchor check, no live modloc path/version proof, no live ai-meter/journal-serve unit checks, no pbx guard live proof.
- **C18 TODO harvest.** No TODO_LIST/domain library updates, no `check-todo-system.sh` run for harvested rows.
- **C19 modloc release/tag decision.** Modloc remains rev-versioned `7664fa5`; no tag/release decision was made.
- **C04/C06/C15/C17/C18/C19 side docs:** not yet reflected in the plan's execution section or a final closeout.

## d) TOTALLY FUCKED UP / ERRORS AND RISKS

- **The original modloc goal is still not live.** I treated the Go-repo cutover as done in tree and moved to wider cleanup, but never got the live proof. On evo-x2, `/run/current-system/sw/bin/modloc` is still the old bash binary. This is the biggest failure of the run.
- **CHANGELOG overclaim.** It says "both wrapper modules evaluate the evo-x2 toplevel"; the evidence I have is targeted option evals (`8107`, `8484`), not a completed toplevel drvPath evaluation after both migrations. The journal subagent reported a toplevel eval, but the combined post-ai-meter tree was not proven by me; two full attempts timed out with `SQLite database '/nix/var/nix/db/db.sqlite' is busy` and repeated flake input fetches (`crm` etc.). This sentence needs correction.
- **Verification was subagent-influenced.** I trusted subagent summaries for the ai-meter/journal migrations, then only re-checked targeted ports and the modloc check. I did not run `tests/test-ai-meter.nix` or `nix flake check` after both wrappers, so a real regression could be waiting in the VM test or rendered units.
- **No detailed commit series.** The daemon committed the actual code changes under heuristic messages; I did not take a `.tq/daemon-pause` lease or create a clean per-change commit narrative.
- **Z.ai exhaustion split the work.** Two GLM-5.4 tasks exhausted the z.ai pool; the ai-meter final report and the pbx sync report failed on `Usage limit reached for 5 hour` even though ai-meter edits landed. I had to infer state from `git diff`/`git log` rather than a clean report.
- **Full verification was deferred twice.** The first toplevel eval ran ~30 min and was killed; later retries hit SQLite busy/fetch churn. I did not switch to a clean frozen worktree earlier or finish a unit-level verification path that does not depend on the busy store.
- **Backlog and decision records drifted.** Audit results and the pbx tripwire landed in code/report but not in `TODO_LIST.md`/`docs/todo/*.md`; the open pbx row is now stale.
- **No damage observed in the tree:** `scripts/check-pbx-backup-pull-sync.sh` matches upstream, `modloc-package` is green, and targeted evals return. The problem is unverified completeness and an overclaim, not a known broken build.

## e) WHAT WE SHOULD IMPROVE

- **Verify before declaring done.** After any subagent edits a NixOS module, run the exact test/VM check for that module and a full toplevel eval from a frozen worktree before updating CHANGELOG or marking a plan task complete.
- **Fix the overclaim first.** Reword the CHANGELOG entry to say targeted evals passed and full toplevel/deploy remains pending until proven.
- **Land C03 before broad cleanups.** The modloc deploy was the smallest, highest-value live outcome; doing it earlier while the box was calmer would have closed the original owner complaint and unblocked C04.
- **Use the daemon-pause lease for changes that need meaningful commit messages.** The repo has an auto-commit daemon; path-scoped detailed commits prevent heuristic history.
- **Persist audit/decision output in the living backlog at the moment of the audit.** Status reports are snapshots; TODO_LIST/domain libraries are the live record.
- **Add negative proofs with every new guard.** `modloc-package` needs a legacy-input negative leg; the pbx sync guard already has one; the option-collision guard needs its own tests.
- **Respect provider budget as a hard constraint.** Two hard GLM-5.4 jobs plus flash audits can exhaust the shared five-hour z.ai pool; save checkpoints/logs under `~/.cache` and keep work resumable after a failed final report.
- **Prefer adaptive verification under load.** If the store DB is busy, run targeted module evals/tests or a detached worktree instead of repeatedly waiting on the full toplevel; record the blocker once, not three long timeouts.
- **Review subagent diffs before commit.** Even when a subagent reports success, inspect the diff and run the verification command yourself; a failed final report does not mean no files changed.
- **Keep live-state claims out of docs until proven.** "In tree, deploy pending" was accurate; "evaluates the toplevel" was not yet.

## f) UP TO 50 THINGS TO GET DONE NEXT

1. Correct the CHANGELOG overclaim (`both wrapper modules evaluate the evo-x2 toplevel`).
2. Re-run full evo-x2 toplevel eval when Nix DB/fetch load permits; capture rc and drvPath to `~/.cache`.
3. Run the eval from a frozen detached worktree if the shared tree keeps churning.
4. Run `checks.x86_64-linux.ai-meter-vm` (`tests/test-ai-meter.nix`) after the ai-meter wrapper migration.
5. Diff ai-meter rendered units/config against the pre-migration baseline (sops, ports, registry, dashboard, unit hardening).
6. Fix any ai-meter wrapper regression found by VM/render checks; re-run targeted eval.
7. Add/run a journal-serve rendered-unit check comparing description, Type, User/Group, ExecStart, ReadWritePaths, Restart, memory/IO limits, registry/Gatus entry.
8. Verify journal-serve package still resolves through `_journal-package.nix` and the upstream module default.
9. Run `nix flake check --no-build` and targeted checks after both wrappers.
10. Build evo-x2 toplevel `nix build --no-link` before any deploy.
11. Fire `nix run .#deploy` when pre-deploy gates/session calm permit (owner question below).
12. Verify anchor: `readlink /run/current-system` equals newest `system-N-link`.
13. Verify live `/run/current-system/sw/bin/modloc` -> Go store path and `modloc --version` prints `7664fa5`.
14. Run a live `modloc` scan on a repo and record TSV output.
15. Update status report/CHANGELOG with live deploy proof.
16. Retire legacy bash modloc from `~/projects/nixos-modules` following its README order (only after C03 is live).
17. Delete `modules/modloc/`, `tests/modloc-contract.nix`, drop `modloc-contract` from nixos-modules `flake.nix` and flake description.
18. Remove modloc group/ALL_GROUPS entries from nixos-modules `tests/negative/run.sh`; re-pin harness counts.
19. Reword `tests/readme-drift.nix` comment that cites modloc; update `FEATURES.md`, `README.md`, and `_renames.nix` tombstone as applicable.
20. Run nixos-modules checks: `nix flake check`, negative harness, `nix flake check --all-systems --no-build`; commit/push; float SystemNix `nixos-modules`; eval evo-x2.
21. Add a negative leg for `modloc-package` proving the legacy bash package fails the assertion.
22. Update `docs/todo/services.md:560` pbx-backup-pull tripwire row to record what landed and the host-only SKIP behavior.
23. Add a selftest/CI-safe note or check for `scripts/check-pbx-backup-pull-sync.sh` (or prove its pre-commit integration in a real commit).
24. Implement the missing C06 mechanical option-collision guard for `options.services.*` / `options.programs.*` across imported local/upstream modules.
25. Add negative tests for the option-collision guard.
26. Verify `scripts/check-pbx-backup-pull-sync.sh` remains green after any pbx module or upstream script edit.
27. Verify live pbx-backup-pull unit and `--check` behavior after next deploy if touched.
28. Update `docs/services/journal.md` table row to mention upstream module import and passkey-free ExecStart pin.
29. Verify whether `docs/services/ai-meter.md` line about `dashboardId` is still accurate after wrapper migration; correct if stale.
30. Update `docs/services/hermes.md` or a TODO row with the "stay custom" decision and upstream gaps.
31. Close/repurpose the `docs/todo/services.md` domains ci-watchdog row: retired module, `-R "$repo"` still upstream-open.
32. Add a `docs/todo/upstream.md` note that todo-list-ai `nixosModules.default` exists but is intentionally unused (package-only).
33. Record `darknet-monitor` and `bimi-lens` as ADOPT or REJECT decision rows.
34. Record the 3 dead and 5 separate-host repos in a fleet-inventory/decision doc to stop repeat audits.
35. Harvest the plan's new tasks into `TODO_LIST.md` and the matching `docs/todo/*.md` libraries; run `bash scripts/check-todo-system.sh`.
36. Apply the 14 safe stale-input floats only with targeted evaluation/build proof; avoid `templ`, `hermes-agent`, `nixpkgs`, `nixpkgs-hermes`, `helium`, `art-dupl-src`.
37. Investigate/record the `templ` dirty working tree and `hermes-agent` lock divergence; do not float blindly.
38. Rebase/inspect `go-taskqueue` (ahead 3/behind 2) before floating it.
39. Add watch/decision rows for the 6 keep-pinned inputs with LIFT conditions.
40. Run `nix fmt -- <touched files> --fail-on-change` and dprint on all modified docs.
41. Verify the new pbx sync script is executable, tracked, and shellcheck-clean in the repo (already checked locally).
42. Run `nix flake check --no-build` on the final tree after all docs/scripts/tests.
43. Push any later auto-commits/own changes where appropriate; keep the foreign untracked report untouched.
44. Re-run modloc Go-vs-bash parity after any modloc package/version change; preserve evidence under `~/.cache`.
45. Confirm `tests/test-ai-meter.nix` still passes after wrapper migration and update it if it assumed a local module shape.
46. Confirm journal-serve live after deploy: unit active, loopback 8484, dashboard body contains `Hauptbuch`, vHost/Gatus healthy, paperless env path inert as expected.
47. Confirm ai-meter live after deploy: proxy 8107, admin 8108, `/health`, metrics/spans, persisted client key paths, no missing sops template.
48. Decide/revisit `modloc` release tagging (C19) with owner.
49. Update the plan/status closeout after C03/C04/C15/C17 complete.
50. Re-dispatch deferred z.ai-only follow-ups when the pool returns (expected ~1h6m after owner notice), keeping max 2 concurrent.

## g) QUESTIONS ONLY THE OWNER CAN ANSWER

1. **Deploy decision under pressure:** If the pre-deploy pressure gates still refuse when the next calm window arrives, should I wait indefinitely, or do you authorize a `DEPLOY_FORCE_PRESSURE` deploy for this modloc/ai-meter/journal-serve wave once the toplevel builds?
2. **Adopt or decline the two flagged repos:** Should `darknet-monitor` and/or `bimi-lens` become evo-x2 services now, or stay external with decision rows?
3. **Modloc release policy:** Do you want `github:LarsArtmann/modloc` tagged/released as a version now, or should it remain rev-versioned (`7664fa5`)?

## Follow-up fixes (2026-12-21 later)

Work completed after the report above:

- **CHANGELOG overclaim corrected:** the entry now states targeted evals only; the full toplevel/deploy pass is still pending, not done.
- **`modloc-package` negative leg added:** the legacy bash package is now rejected by the check, and the check is green.
- **pbx and domains TODO rows closed** in the status tracking table.
- **Two adoptable-repo decision rows added** for `darknet-monitor` and `bimi-lens` (decision still pending owner input, see question g.2).
- **hermes and journal docs updated** to reflect the current state.
- **C06 `scripts/check-upstream-module-split-brain.sh` added** and wired into `.githooks/pre-commit`.
- **ai-meter full-eval fixes:** removed the duplicate `disabledDashboard` assignment (readOnly dashboard conflict) and fixed the `negativePrices == { }` assertion.
- **Full evo-x2 toplevel eval now GREEN from frozen worktrees:** at `25be3fe2f` plus the ai-meter assertion fix the eval returned rc 0 `/nix/store/w9y5i3dsj39ash9a8k57b78i5v5mb3bs-nixos-system-evo-x2-27.05.20261216.23bf328.drv`; at current HEAD `d1076e359` it returned rc 0 `/nix/store/z1xd5bjya4w28n54b2r1ak0k26d3yp5r-nixos-system-evo-x2-27.05.20261216.23bf328.drv` (worktree `/home/lars/.cache/modloc-wave-wt2`). Deploy remains pending because host load/IO pressure stayed too high to fire `nix run .#deploy` safely.
