# SUPERB Pareto plan: close the modloc-class split brains and adopt canonical upstream modules

**Date:** 2026-12-21 00:15 CET (`date` CLI)
**Tree baseline:** SystemNix `master` at `89bb23a19`, `origin/master` behind by 111 commits; working tree has two foreign dirty files (`CHANGELOG.md`, `flake/parts/checks/selftests.nix`) that this plan must not sweep into its own commit.
**Prior plans/reports read for Step 0:** `docs/planning/2026-12-16_19-32_SUPERB-ai-meter-local-ai-tracking-trust-and-host-observability.md` (T09 already calls SystemNix's ai-meter module a "copied module"); `docs/status/2026-12-20_23-47_modloc-go-repo-wired-to-evo-x2-legacy-bash-module-remains-full-status-self-review.md`; `docs/status/2026-11-26_06-05_modloc-extraction-decision-go-repo-scaffold-self-review.md`; `docs/todo/services.md:560` (pbx-backup-pull verbatim-sync row still open).

## Request

The owner asked: "Any other cases that could be like that?" after the modloc wiring fix, then issued the planning prompt: read/understand/research/reflect; identify the Pareto 1%, 4%, 20% and the remaining 20%; build a comprehensive 30-100-minute task plan covering ALL TODOs; then a <=12-minute breakdown covering ALL TODOs, sorted by importance/impact/effort/customer-value; write the plan with context and a mermaid execution graph to `docs/planning/`; git status, commit with a detailed message, push.

## Evidence (verified 2026-12-21 00:15 CET)

| Case                              | Evidence                                                                                                                                                                                                                                                                                                                                                                                            | Risk                                     |
| --------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------- |
| modloc Go repo not live           | `flake.nix` has `modloc` input (`github:LarsArtmann/modloc`, lock `7664fa5d`), `systems/evo-x2.nix:120` imports `inputs.modloc.nixosModules.modloc`; live `/run/current-system/sw/bin/modloc` still symlinks `/nix/store/ff4xxw…-modloc/bin/modloc` (bash `writeShellApplication` from `nixos-modules`). Fixed tree only, deploy pending.                                                           | PATH still old implementation            |
| Legacy bash modloc module remains | `~/projects/nixos-modules/modules/modloc/{default.nix,modloc.sh,README.md}` + `tests/modloc-contract.nix` still exported as `nixosModules.modloc`; grep found no remaining SystemNix reference after the switch.                                                                                                                                                                                    | Two implementations, future drift        |
| ai-meter duplicate module         | SystemNix `modules/nixos/services/ai-meter.nix:59,660` defines `flake.nixosModules.ai-meter` and `options.services.ai-meter`, never imports upstream; upstream `~/projects/ai-meter/nix/nixos-module.nix:43,506` exports `nixosModules.ai-meter`/`default` with the same `options.services.ai-meter`. Upstream module existed 2026-11-29; prior plan T09 says SystemNix's copied module catches up. | Live service config split brain          |
| journal-serve duplicate module    | SystemNix `modules/nixos/services/journal-serve.nix:63` defines `options.services.journal-serve`, never imports upstream; upstream `~/projects/journal/nix/nixos-module.nix:37,114` exports `nixosModules.default` with the same `options.services.journal-serve` (added 2026-11-08). SystemNix also owns `journal-backup/import/documents/mesh` and `_journal-package.nix` vendorHash shim.        | Live service config split brain          |
| pbx-backup-pull embedded copy     | `modules/nixos/services/pbx-backup-pull.nix:4-64` embeds `pbx-artmann/backups/evo-x2/pbx-backup-pull.sh` verbatim; comments record a prior drift that caused 31 failed pulls, and `docs/todo/services.md:560` still has the open tripwire row.                                                                                                                                                      | Historical outage class repeats          |
| hermes-agent custom module        | SystemNix `modules/nixos/services/hermes.nix:650` defines `services.hermes`; upstream `~/projects/hermes-agent/nix/nixosModules.nix:245` defines `services.hermes-agent`; no import in SystemNix.                                                                                                                                                                                                   | Possible duplicate / wrapper opportunity |
| domains module unused             | Upstream `~/projects/domains` exports `nixosModules.domains-runner`; SystemNix uses only `apps.ci-watchdog.program` at `platforms/nixos/system/configuration.nix:2334`; `docs/todo/services.md` has a `-R "$repo"` upstream row.                                                                                                                                                                    | Unused upstream module / possible drift  |
| todo-list-ai module unused        | input used in `lib/lars-packages.nix`; upstream `~/projects/todo-list-ai/nix/module.nix` exports `nixosModules.default`; no service module wiring found.                                                                                                                                                                                                                                            | Unclear service intent                   |
| Unreferenced local module repos   | `auto-deduplicate`, `bimi-lens`, `darknet-monitor`, `go-cqrs-lite-issues`, `nix-international-telephony`, `pbx-artmann`, `sperrmuell-direct`, `standard-bug-tracking-schema`, `touchbase`, `webphone` all export `nixosModules`; none imported/referenced in SystemNix except incidental docs/Forgejo/canonical-repo mentions. Some belong to separate hosts.                                       | Dead/duplicated repos unknown            |
| Stale locked inputs vs local HEAD | `flake.lock` rev differs from local `~/projects` HEAD for 20 inputs (`art-dupl-src`, `cmdguard`, `dms-paste`, `docs-gates`, `emeet-pixyd`, `go-cqrs-lite`, `go-finding`, `go-output`, `go-paperless`, `go-taskqueue`, `golangci-lint-auto-configure`, `helium`, `hermes-agent`, `niri-session-manager`, `nix-email`, `nixpkgs`, `nixpkgs-hermes`, `offline-banner`, `pink-ribbon`, `templ`).        | Local fixes may not be locked/deployed   |

## Pareto breakdown

### 1% that delivers 51% of the result

- **C01 — Migrate ai-meter to a wrapper around upstream `inputs.ai-meter.nixosModules.ai-meter`** (or upstream-extend any missing host option), preserving every current SystemNix option and render; this removes the largest live option-path collision.
- **C02 — Migrate journal-serve to a wrapper around upstream `inputs.journal.nixosModules.default`**, preserving books-home, paperless token, pool/backup, ports and the `_journal-package.nix` shim.
- **C03 — Make the modloc Go binary live on evo-x2** (`nix run .#deploy`), verify anchor and `/run/current-system/sw/bin/modloc`, so the just-landed source-of-truth switch is actually real.

These three stop active drift and close the loop on the original modloc complaint.

### 4% that delivers 64% of the result

- **C04 — Remove the legacy bash modloc module from `~/projects/nixos-modules`** and re-float SystemNix's input, so `modloc` has exactly one implementation.
- **C05 — Eliminate pbx-backup-pull drift** by consuming the pbx-artmann script from the repo or adding an equality tripwire with a negative test.
- **C06 — Add a mechanical drift guard** that fails when SystemNix declares an option path already owned by an imported local repo module, or when an embedded "verbatim" script differs from its source repo.

### 20% that delivers 80% of the result

- **C07 — Parity-proof the Go modloc binary against the old bash modloc** on 5 fixtures before deleting the legacy module.
- **C08 — Add an eval assertion pinning evo-x2's modloc package to the Go flake**, not the legacy module.
- **C09 — Assess hermes-agent** custom `services.hermes` vs upstream `services.hermes-agent`; migrate if safe, otherwise document why custom.
- **C10 — Assess domains `domains-runner` and the ci-watchdog `-R "$repo"` row**; adopt or close with a decision.
- **C11 — Assess todo-list-ai module** (package-only vs service) and record the decision.
- **C12 — Audit the 10 unreferenced `nixosModules` repos** and classify dead/separate-host/adoptable.
- **C13 — Audit stale locked inputs vs local HEADs** and only float safe ones with proof; record the rest as watch items.

### Remaining 20% to reach 100%

- **C14 — Docs + CHANGELOG**: update `docs/services/*`, `docs/agents/*`, `CHANGELOG.md` and service runbooks for every adopted/changed path.
- **C15 — Full verification gate**: targeted checks, `nix flake check --no-build`, evo-x2 toplevel eval, package builds, negative tests.
- **C16 — Commit/push hygiene**: isolate own files, use the daemon-pause lease when hooks run, detailed messages, push.
- **C17 — Post-deploy verification** of migrated ai-meter/journal-serve/modloc/pbx paths after the next deploy window.
- **C18 — Harvest** the plan's new tasks into `TODO_LIST.md` + domain libraries and run `check-todo-system.sh`.
- **C19 — Decide/tag modloc release** (optional owner call; currently rev-versioned `7664fa5`).

## Comprehensive plan (30-100 minutes per task, ALL TODOs)

Sorted by importance/impact/effort/customer-value (P0 first). `Imp` = importance 1-5, `Impact` = 1-5, `Effort` = 1-5 (lower = cheaper), `CV` = customer/owner value 1-5.

| ID  | Tier | Task                                                                                                                      | Depends             | Imp | Impact | Effort | CV | Est min |
| --- | ---- | ------------------------------------------------------------------------------------------------------------------------- | ------------------- | --: | -----: | -----: | -: | ------: |
| C01 | 1%   | Migrate ai-meter to wrapper around upstream module, preserving all SystemNix options/renders/secrets/registry/tests       | —                   |   5 |      5 |      4 |  5 |     100 |
| C02 | 1%   | Migrate journal-serve to wrapper around upstream module, preserving books-home/paperless/ports/pool/_journal-package shim | —                   |   5 |      5 |      4 |  5 |     100 |
| C03 | 1%   | Deploy evo-x2 for modloc Go switch; verify anchor + live `modloc --version`                                               | C08                 |   5 |      5 |      2 |  5 |      60 |
| C04 | 4%   | Remove legacy modloc bash module/tests from nixos-modules, push, float input, eval evo-x2                                 | C07,C08             |   4 |      5 |      3 |  4 |      90 |
| C05 | 4%   | Eliminate pbx-backup-pull verbatim drift (consume upstream script or equality tripwire) + negative leg                    | —                   |   4 |      5 |      3 |  4 |      60 |
| C06 | 4%   | Add mechanical split-brain drift guard (duplicate option paths + verbatim embedded script check)                          | C01,C02,C05         |   5 |      5 |      4 |  5 |      90 |
| C07 | 20%  | Parity-test Go modloc vs old bash modloc on 5 fixtures; record before legacy deletion                                     | —                   |   4 |      4 |      2 |  4 |      60 |
| C08 | 20%  | Add eval assertion pinning evo-x2 `programs.modloc.package` to the Go flake package; negative check                       | —                   |   4 |      4 |      2 |  4 |      45 |
| C09 | 20%  | Assess/migrate hermes custom `services.hermes` vs upstream `services.hermes-agent`; document if custom stays              | —                   |   3 |      4 |      4 |  3 |      90 |
| C10 | 20%  | Assess domains `domains-runner` and ci-watchdog `-R "$repo"` upstream row                                                 | —                   |   3 |      3 |      2 |  3 |      45 |
| C11 | 20%  | Assess todo-list-ai upstream module vs package-only usage; record decision                                                | —                   |   3 |      3 |      2 |  3 |      45 |
| C12 | 20%  | Audit 10 unreferenced local repos with `nixosModules`; classify dead/separate-host/adoptable                              | —                   |   3 |      4 |      3 |  4 |      90 |
| C13 | 20%  | Audit 20 locked inputs behind local HEAD; classify intentional/unpushed/safe float; float only proven-safe                | —                   |   4 |      4 |      4 |  4 |      90 |
| C14 | 20%  | Docs + CHANGELOG for all adopted/changed modules and scripts; dprint-clean                                                | C01,C02,C04,C05     |   3 |      3 |      2 |  4 |      60 |
| C15 | 20%  | Full verification gate: targeted checks, flake check --no-build, evo-x2 toplevel eval, builds, negative tests             | C01,C02,C04,C05,C08 |   5 |      5 |      4 |  5 |      90 |
| C16 | 20%  | Commit/push hygiene: isolate own files, daemon-pause lease, detailed messages, push, verify status                        | C15                 |   4 |      4 |      2 |  4 |      45 |
| C17 | 20%  | Post-deploy verification of ai-meter, journal-serve, modloc, pbx paths in live system                                     | C01,C02,C03,C16     |   4 |      5 |      3 |  5 |      60 |
| C18 | 20%  | Harvest plan tasks into TODO_LIST + domain libraries; run check-todo-system                                               | C13,C14             |   3 |      3 |      2 |  3 |      45 |
| C19 | 20%  | Decide/tag modloc release or keep rev-versioning; document version policy                                                 | C04                 |   2 |      2 |      1 |  2 |      30 |

## Fine breakdown (<=12 minutes per task, ALL TODOs)

Each row belongs to a comprehensive task above; estimates are active minutes and every task is at most 12.

| ID  | Parent | Task                                                                                              | Imp | Impact | Effort | CV | Est min |
| --- | ------ | ------------------------------------------------------------------------------------------------- | --: | -----: | -----: | -: | ------: |
| D01 | C01    | Diff upstream ai-meter option list vs SystemNix local option list                                 |   5 |      5 |      4 |  5 |      12 |
| D02 | C01    | Diff config/render logic and list SystemNix-only layers (sops, registry, dashboards, ports)       |   5 |      5 |      4 |  5 |      12 |
| D03 | C01    | Decide wrapper import vs upstream extension; write decision note                                  |   5 |      5 |      2 |  5 |      10 |
| D04 | C01    | Scaffold wrapper importing `inputs.ai-meter.nixosModules.ai-meter`                                |   5 |      5 |      4 |  5 |      12 |
| D05 | C01    | Port host-specific options/layers onto wrapper                                                    |   5 |      5 |      4 |  5 |      12 |
| D06 | C01    | Verify existing option names/renders unchanged (diff config output)                               |   5 |      5 |      3 |  5 |      12 |
| D07 | C01    | Run targeted ai-meter eval/checks/VM tests                                                        |   5 |      5 |      4 |  5 |      12 |
| D08 | C01    | Run full evo-x2 eval; confirm no option collision                                                 |   5 |      5 |      4 |  5 |      12 |
| D09 | C02    | Diff upstream journal module options/config vs SystemNix `journal-serve.nix`                      |   5 |      5 |      4 |  5 |      12 |
| D10 | C02    | List SystemNix custom layers (books-home, paperless token, pool, ports, shim)                     |   5 |      5 |      3 |  5 |      12 |
| D11 | C02    | Decide wrapper import upstream vs keep copy; record rationale                                     |   5 |      5 |      2 |  5 |      10 |
| D12 | C02    | Scaffold wrapper importing `inputs.journal.nixosModules.default`                                  |   5 |      5 |      4 |  5 |      12 |
| D13 | C02    | Port host layers + preserve `_journal-package.nix` vendorHash shim                                |   5 |      5 |      4 |  5 |      12 |
| D14 | C02    | Eval package path equality and shim application                                                   |   4 |      4 |      2 |  4 |      10 |
| D15 | C02    | Run targeted journal-serve checks/tests/eval                                                      |   5 |      5 |      4 |  5 |      12 |
| D16 | C02    | Update journal-serve comments/runbook references                                                  |   3 |      3 |      2 |  4 |      10 |
| D17 | C03    | Preflight modloc eval + package build validity                                                    |   5 |      5 |      2 |  5 |      12 |
| D18 | C03    | Check deploy gates, no live deploy/flock holder, quiescence                                       |   5 |      5 |      2 |  5 |      10 |
| D19 | C03    | Fire `nix run .#deploy` and capture log path (wait may exceed active time)                        |   5 |      5 |      3 |  5 |      12 |
| D20 | C03    | Verify anchor: `readlink /run/current-system` vs newest `system-N-link`; live binary `--version`  |   5 |      5 |      2 |  5 |      10 |
| D21 | C03    | Record live evidence in report/CHANGELOG                                                          |   3 |      3 |      2 |  4 |      10 |
| D22 | C04    | Grep SystemNix for remaining `nixos-modules.nixosModules.modloc` references                       |   4 |      4 |      1 |  4 |       5 |
| D23 | C04    | Grep nixos-modules tests/docs for `modules/modloc` references                                     |   4 |      4 |      2 |  4 |      10 |
| D24 | C04    | Trash `modules/modloc` and update/delete `tests/modloc-contract.nix` + drift comment              |   4 |      5 |      3 |  4 |      12 |
| D25 | C04    | Run nixos-modules targeted eval/checks                                                            |   4 |      4 |      3 |  4 |      12 |
| D26 | C04    | Commit + push nixos-modules removal                                                               |   4 |      4 |      2 |  4 |      12 |
| D27 | C04    | Float SystemNix `nixos-modules` input and eval evo-x2                                             |   4 |      4 |      3 |  4 |      12 |
| D28 | C04    | Commit SystemNix lock float                                                                       |   3 |      3 |      2 |  3 |      10 |
| D29 | C05    | Extract/normalize embedded pbx script and diff vs upstream repo file                              |   4 |      5 |      3 |  4 |      12 |
| D30 | C05    | Confirm current drift status and existing tripwire gap                                            |   4 |      4 |      2 |  4 |      10 |
| D31 | C05    | Choose consume-from-repo vs eval equality check; record decision                                  |   4 |      4 |      2 |  4 |      10 |
| D32 | C05    | Implement chosen mechanism with actionable failure message                                        |   4 |      5 |      4 |  4 |      12 |
| D33 | C05    | Add negative-test leg proving drift fails                                                         |   4 |      5 |      3 |  4 |      12 |
| D34 | C05    | Update `docs/todo/services.md:560` row + `docs/services/pbx-backup-pull.md`                       |   3 |      3 |      2 |  4 |      10 |
| D35 | C05    | Run targeted eval/check + commit                                                                  |   4 |      4 |      2 |  4 |      10 |
| D36 | C06    | Write inventory script for duplicate `options.services.*`/`options.programs.*` across local repos |   5 |      5 |      4 |  5 |      12 |
| D37 | C06    | Design check placement/format (eval assertion or pre-commit/script)                               |   5 |      5 |      3 |  5 |      12 |
| D38 | C06    | Implement option-collision check in repo                                                          |   5 |      5 |      4 |  5 |      12 |
| D39 | C06    | Implement verbatim-script equality check (pbx and future copies)                                  |   5 |      5 |      4 |  5 |      12 |
| D40 | C06    | Add negative tests for both drift checks                                                          |   5 |      5 |      4 |  5 |      12 |
| D41 | C06    | Run check selftests + targeted eval                                                               |   5 |      5 |      3 |  5 |      12 |
| D42 | C07    | Locate old bash modloc store path/binary for comparison                                           |   4 |      4 |      2 |  4 |      10 |
| D43 | C07    | Run 5-fixture TSV parity diff (Go vs bash, go/rust/markerless/ties)                               |   4 |      4 |      3 |  4 |      12 |
| D44 | C07    | Record parity outcome in report/addendum                                                          |   3 |      3 |      2 |  4 |      10 |
| D45 | C07    | Add CHANGELOG entry for modloc Go switch                                                          |   3 |      3 |      2 |  4 |      12 |
| D46 | C07    | Check heuristic commits vs push state; plan message/amend per policy                              |   3 |      3 |      3 |  3 |      10 |
| D47 | C08    | Add eval assertion pinning evo-x2 modloc package origin/name                                      |   4 |      4 |      3 |  4 |      12 |
| D48 | C08    | Add negative case proving legacy bash module fails assertion                                      |   4 |      4 |      3 |  4 |      12 |
| D49 | C08    | Run targeted eval for the assertion                                                               |   4 |      4 |      2 |  4 |      10 |
| D50 | C09    | Compare upstream hermes-agent options/config vs SystemNix `services.hermes`                       |   3 |      4 |      4 |  3 |      12 |
| D51 | C09    | List custom requirements (uid, sandbox, container, sops, ports/registry)                          |   3 |      4 |      3 |  3 |      12 |
| D52 | C09    | Decide migrate/wrapper/document custom; record decision                                           |   3 |      4 |      2 |  3 |      10 |
| D53 | C09    | Write decision row/doc/comment                                                                    |   3 |      3 |      2 |  3 |      10 |
| D54 | C10    | Inspect upstream `domains-runner` module and SystemNix ci-watchdog usage                          |   3 |      3 |      3 |  3 |      12 |
| D55 | C10    | Check ci-watchdog `-R "$repo"` upstream row status                                                |   3 |      3 |      2 |  3 |      10 |
| D56 | C10    | Decide adopt/close/file row; write result                                                         |   3 |      3 |      2 |  3 |      10 |
| D57 | C11    | Inspect todo-list-ai upstream module vs current lars-packages usage                               |   3 |      3 |      3 |  3 |      12 |
| D58 | C11    | Decide service vs package-only; record decision                                                   |   3 |      3 |      2 |  3 |      10 |
| D59 | C12    | Enumerate 10 unreferenced repos with README purpose/remote/owner                                  |   3 |      4 |      3 |  4 |      12 |
| D60 | C12    | Classify each as dead/separate-host/adoptable                                                     |   3 |      4 |      3 |  4 |      12 |
| D61 | C12    | Write audit note and TODO rows                                                                    |   3 |      3 |      3 |  4 |      12 |
| D62 | C12    | Commit audit doc                                                                                  |   3 |      3 |      1 |  3 |      10 |
| D63 | C13    | Generate lock-vs-local HEAD table with ahead/behind/push status                                   |   4 |      4 |      3 |  4 |      12 |
| D64 | C13    | Inspect top 5 diverged inputs (taskqueue/cmdguard/output/hermes/templ)                            |   4 |      4 |      4 |  4 |      12 |
| D65 | C13    | Classify intentional pins/unpushed work vs safe floats                                            |   4 |      4 |      3 |  4 |      12 |
| D66 | C13    | Float selected safe inputs and prove with targeted eval                                           |   4 |      4 |      4 |  4 |      12 |
| D67 | C13    | Record watchlist and avoid blanket float                                                          |   3 |      3 |      2 |  4 |      10 |
| D68 | C14    | Draft CHANGELOG entries for modloc + any migrated modules/scripts                                 |   3 |      3 |      2 |  4 |      12 |
| D69 | C14    | Update docs/services and docs/agents runbooks with new module ownership                           |   3 |      3 |      3 |  4 |      12 |
| D70 | C14    | dprint touched markdown files                                                                     |   3 |      3 |      2 |  4 |      10 |
| D71 | C14    | Check docs links/citations and README index if adding research/plan doc                           |   3 |      3 |      2 |  4 |      10 |
| D72 | C15    | Run targeted checks for all changed modules/scripts                                               |   5 |      5 |      3 |  5 |      12 |
| D73 | C15    | Run full `nix flake check --no-build` capturing log (may run long)                                |   5 |      5 |      4 |  5 |      12 |
| D74 | C15    | Run full evo-x2 toplevel eval                                                                     |   5 |      5 |      4 |  5 |      12 |
| D75 | C15    | Build changed packages + run negative tests                                                       |   5 |      5 |      4 |  5 |      12 |
| D76 | C15    | Read failures and fix regressions before commit                                                   |   5 |      5 |      4 |  5 |      12 |
| D77 | C16    | `git status` and isolate only own files (leave foreign CHANGELOG/selftests edits alone)           |   4 |      4 |      1 |  4 |      10 |
| D78 | C16    | If pre-commit hook needs it, take daemon-pause lease with deadman                                 |   4 |      4 |      3 |  4 |      10 |
| D79 | C16    | Write detailed commit message(s) for plan/implementation                                          |   4 |      4 |      2 |  4 |      12 |
| D80 | C16    | Push and verify `git status -sb` / remote refs                                                    |   4 |      4 |      1 |  4 |      10 |
| D81 | C17    | After deploy verify ai-meter unit/logs/metrics/endpoints                                          |   4 |      5 |      3 |  5 |      12 |
| D82 | C17    | After deploy verify journal-serve endpoint/books/token path                                       |   4 |      5 |      3 |  5 |      12 |
| D83 | C17    | After deploy verify modloc PATH + pbx tripwire result                                             |   4 |      4 |      2 |  5 |      10 |
| D84 | C18    | Add harvested TODO rows to TODO_LIST and domain libraries                                         |   3 |      3 |      3 |  3 |      12 |
| D85 | C18    | Run `bash scripts/check-todo-system.sh` and commit                                                |   3 |      3 |      2 |  3 |      10 |
| D86 | C19    | Inspect modloc version/tag/README release state                                                   |   2 |      2 |      1 |  2 |      10 |
| D87 | C19    | Owner decision on tag; if yes tag/push and update README                                          |   2 |      2 |      2 |  2 |      10 |

## Mermaid execution graph

```mermaid
flowchart TD
  P0["1% / 51%: live split brains"]
  C01["C01 ai-meter wrapper migration (100m)"]
  C02["C02 journal-serve wrapper migration (100m)"]
  C08["C08 modloc package eval pin (45m)"]
  C03["C03 deploy modloc Go binary (60m)"]

  C04["C04 remove legacy bash modloc (90m)"]
  C05["C05 pbx-backup-pull drift fix (60m)"]
  C06["C06 mechanical split-brain guard (90m)"]
  C07["C07 modloc Go-vs-bash parity (60m)"]

  C09["C09 hermes-agent upstream assessment (90m)"]
  C10["C10 domains/ci-watchdog assessment (45m)"]
  C11["C11 todo-list-ai assessment (45m)"]
  C12["C12 unreferenced repo-module audit (90m)"]
  C13["C13 stale locked input audit (90m)"]

  C14["C14 docs + CHANGELOG (60m)"]
  C15["C15 full verification gate (90m)"]
  C16["C16 commit + push (45m)"]
  C17["C17 post-deploy verification (60m)"]
  C18["C18 harvest TODO rows (45m)"]
  C19["C19 modloc tag/release decision (30m)"]

  P0 --> C01
  P0 --> C02
  P0 --> C03
  C08 --> C03
  C07 --> C04
  C08 --> C04
  C01 --> C06
  C02 --> C06
  C05 --> C06
  C01 --> C14
  C02 --> C14
  C04 --> C14
  C05 --> C14
  C01 --> C15
  C02 --> C15
  C04 --> C15
  C05 --> C15
  C08 --> C15
  C15 --> C16
  C16 --> C17
  C03 --> C17
  C09 --> C14
  C10 --> C14
  C11 --> C14
  C12 --> C14
  C13 --> C18
  C14 --> C18
  C04 --> C19
```

## Guardrails (do not verschlimmbessern)

- Do not migrate ai-meter or journal-serve by deleting SystemNix customizations first; diff options/config, preserve every live host behavior, and prove with targeted eval/tests before removing the old module.
- Do not touch the foreign dirty files `CHANGELOG.md` and `flake/parts/checks/selftests.nix` in this session's commit; they belong to another session.
- Do not blindly float all 20 stale inputs; only float with a targeted proof and keep a watch row for the rest.
- Do not remove legacy modloc from nixos-modules before the Go binary is live and parity-proven.
- Do not push unrelated work manually; only commit/push the plan and this session's changes as requested, while respecting the repo's shared-history rules.

## Next action

Plan is ready for owner review. Full execution starts with C01/C02/C08/C03 once approved.

## Execution status (2026-12-21)

Landed:

- ai-meter and journal-serve upstream-module wrappers in place.
- modloc-package check implemented; negative test leg green.
- Go-vs-bash parity suite: 5 fixtures passing.
- pbx script sync plus guard script; split-brain guard script wired into pre-commit.
- Audits/decisions recorded: hermes stays custom; legacy domains retired; todo-list-ai package-only; adoptable/dead/separate-host classifications set; stale inputs classified.
- docs, CHANGELOG, and status files updated; CHANGELOG overclaim corrected.

Pending:

- Full evo-x2 toplevel eval/deploy.
- Removal of legacy bash modloc from nixos-modules.
- Post-deploy verification.
- TODO harvest; modloc tag decision; optional safe input floats.
