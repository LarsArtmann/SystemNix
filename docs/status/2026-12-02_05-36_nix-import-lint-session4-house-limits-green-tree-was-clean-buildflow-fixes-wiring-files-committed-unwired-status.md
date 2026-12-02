# nix-import-lint, session 4 (2026-12-02 04:45-05:37 CET): house limits green, tree was clean, BuildFlow findings fixed, wiring files committed UNWIRED

**Scope line.** This report covers ONE task of this session: the `nix-import-lint` module under `pkgs/nix-import-lint/` and its wiring into SystemNix. Verified in this session, each with the command named beside the claim: Go module state (`gofmt -l .`, `go vet ./...`, `go test -count=1 ./...`, `go test -short -cover ./...`, `go test ./internal/nixlex -run '^$' -fuzz FuzzLex -fuzztime 45s`), test-name parity (`git show cb863db80:<file>` vs working tree, grep over `func Test` and `t.Run("...`), the tree sweep (`~/.cache/nix-import-lint/nix-import-lint -root .`, binary built from `./cmd/nix-import-lint` at 04:5x, BEFORE the four BuildFlow fixes of 05:28), Nix syntax of every touched `.nix` file (`nix-instantiate --parse`) and formatter canonicality (`nix fmt -- <6 files> --fail-on-change`: 0 changed), BuildFlow per-tool runs scoped to the module (`buildflow -s "<tool> [pkgs/nix-import-lint]" --format finding`). NOT verified, and why: no Nix eval and no Nix build at all (neither derivation's drvPath was evaluated, the package and the check have never been built, the `doCheck` sandbox run is untested: step 6 stopped at "files written"); `lib/default.nix` was parse-checked but `lib` was not evaluated (the deleted attribute had no consumer by grep); the pre-commit hook, the negative-test group, the README and every doc are unwritten (steps 5, 7, 8 not started); the staged scope was run once at 05:0x with nothing of the change staged, never with a real staged set; wall time of the tree sweep was not measured (the "3x timing" item stays open); whether the daemon's commits of this session reached origin was not checked (`git status -sb` said `ahead 4` at 04:4x, origin moves on its own); the subagents' "subtest names byte-identical" claim was confirmed by my own name diff (83 `func Test` before and after, 13 moved names present), not by a full `go test -v` output diff; five `branching-flow` FLAG_PARAM findings and one COMPOSITION_mixin finding were counted, not examined. Describes HEAD `5050a36f5`.

Carried context: session 3 report `docs/status/2026-12-01_19-59_nix-import-lint-session3-cmd-move-selftests-house-rules-still-unwired-status.md`; session 2 `..._16-20_...session2...`; session 1 `..._14-15_...status.md`.

## Headline

The module is now green on every gate it sets itself, the tree's four real findings are fixed and documented, and BuildFlow reports zero error-level and zero golangci-lint findings for the module. **The linter is still wired to nothing after four sessions**, and the session's own last step made HEAD fail the linter: the two new wiring files were committed by the daemon before anything references them, so `nix-import-lint -root .` answers `FAIL: 2 finding(s) in 396 .nix files (391 used, 3 intentional orphans, 2 orphans)` at HEAD `5050a36f5`. Both orphans are the wiring itself (`pkgs/nix-import-lint.nix`, `flake/parts/checks/nix-import-lint.nix`); three edits (packages.nix, devshells.nix, one `imports` line in flake.nix) turn the sweep back to 0.

Owner instruction in force: status report, then WAIT. Implementation is paused after step 4 of 10.

## Timeline of this session

| Time | Event |
| ---- | ----- |
| 04:45 | Crush had restarted mid-session: the three test-split subagents started at the end of session 3 reported `Interrupted: Crush exited while this subagent was running`, with zero progress (module unchanged, no logs). `agent_send` could not resume them (`no subagent "lint-tests-split"; running: none`). Re-dispatched three fresh subagents on `zai` / `glm-5.3-flash`, reasoning high, write access, disjoint file scopes: `alexander-lint-tests-split`, `tiago-misc-tests-split-a`, `maria-misc-tests-split-b`. |
| 04:53 | Step 2: `lib/default.nix:557` (`images = import ./images.nix;`) deleted in one bash command with `nix-instantiate --parse lib/default.nix` and a restore-on-failure branch (parse OK). Declarations added to the template and the two orphan tests (parse OK x3). |
| 04:53-05:11 | Step 1 (subagents): lint_test.go split, 18 long functions brought under 30 lines; daemon commits `f2c42e461`, `53740e74d`, `a335caf8d`, `7328ad985`, `1c1e47d8b`. |
| 05:0x | Tree sweep after step 2: `nix-import-lint OK: 0 finding(s) in 394 .nix files (391 used, 3 intentional orphans, 0 orphans)`; `-staged` rc 0. |
| 05:04 | BuildFlow dry-run: BuildFlow treats the REPO ROOT as the project (SystemNix is not a Go project at root: 8 go-structure-linter errors such as "go.mod: Missing go.mod file", gate rc 69) and fans the two in-tree Go modules out as `[pkgs/nix-import-lint]` and `[pkgs/gatus-alert-relay]`. |
| 05:07 | Step 6a: `pkgs/nix-import-lint.nix` and `flake/parts/checks/nix-import-lint.nix` written, `nix fmt -- ... --fail-on-change` (first run reformatted the check file, second run `formatted 6 files (0 changed)`), parse OK. |
| 05:08 | Daemon commit `59988bd66` sweeps both files into HEAD, unreferenced. From here HEAD fails its own linter. |
| 05:1x | Step 3 measurements (coverage, mutants, fuzz, timing). |
| 05:18 | Step 4: per-tool BuildFlow runs on the module. |
| 05:28 | Four fixes applied (two QF1012, two cmp.Compare). Daemon commit `e7facfedc` captures a NON-COMPILING `cmd/nix-import-lint/main.go` (see d). |
| 05:33 | Daemon commit `5050a36f5`: the compiling fix. Full `go test -count=1 ./...` green (selftest 53.7 s under load 165). golangci-lint re-run: 0 findings. |
| 05:37 | This report. |

## a) FULLY DONE

| # | Item | Evidence |
| - | ---- | -------- |
| 1 | **Tests under the house limits.** `internal/lint/lint_test.go` (875 lines) is seven themed files after one `git mv`: `fixture_test.go` 158, `orphans_test.go` 100, `declarations_test.go` 121, `use_test.go` 157, `discovery_test.go` 162, `failclosed_test.go` 141, `staged_test.go` 115. `cmd/nix-import-lint/main_test.go`, `internal/refs/refs_test.go`, `internal/selftest/house_test.go` and the seven other packages' test files were brought under the limits. Largest file now 260 lines (`internal/nixlex/lexer_test.go`); no function over 30 lines. | `go test ./internal/selftest -run TestHouseRules` passes as part of the full run; `wc -l` over all 42 `.go` files |
| 2 | **Nothing tested was lost or renamed.** 83 `func Test` before and after; 13 `t.Run("...")` literals became table `name` fields (`TestRunFailsClosed`, `TestStagedScope`) and each name is still present. | name diff of `git show cb863db80:...` against the working tree; `missing=0` |
| 3 | **Module green.** gofmt lists nothing, `go vet ./...` rc 0, `go test -count=1 ./...` all 11 packages `ok` (twice: after step 1 and after the BuildFlow fixes). | `~/.cache/nix-import-lint/step1-full.txt` |
| 4 | **Measured.** Coverage per package 90.5-100 % (cmd 94.9, config 90.5, declaration 100, finding 97.8, glob 97.0, inventory 94.8, lint 97.3, nixlex 95.7, reach 100, refs 91.4). Mutation proof: control passes, 17/17 mutants killed, 9.3 s at load 23 (53.7 s for the same package at load 165). Short suite 0.52 / 0.60 / 0.52 s. `FuzzLex` 45 s: 5,325,064 execs, 632 interesting inputs, no failing corpus. | `~/.cache/nix-import-lint/step3.txt`, `fuzz.txt` |
| 5 | **The tree's four real findings are fixed.** (i) `lib/default.nix` no longer imports the deleted `lib/images.nix` (NIL005, the Docker removal of 2026-10-08 left it behind a lazy attribute nobody forced; this is the first real missing-import bug the linter found). No consumer of `.images` exists outside docs (`rg '\.images\b'` over `*.nix`/`*.sh`: 0 hits). (ii) `templates/go-flake-parts/flake.nix` declared (scaffold, since 2026-06-08). (iii) `tests/test-oauth2-proxy.nix` declared (disabled VM test, since 2026-08-02). (iv) `tests/exec-start-paths.nix` declared with `until: 2027-01-02` (since 2026-06-17, the justfile removal `4077b1f`). | sweep at 05:0x: 0 findings, 3 intentional; `-list-intentional` prints the three registers; parse OK x4 |
| 6 | **BuildFlow findings fixed where cheap and clear.** staticcheck QF1012 x2 (`register`/`census` in main.go now build line slices and `strings.Join`; empty census still returns `""`); `cmp.Compare` replaces two subtraction comparators (`internal/nixlex/nixlex.go` sort, `internal/finding/finding.go` Sort). golangci-lint re-run: 0 findings; cmpcompare: 0. | `buildflow -s "golangci-lint [pkgs/nix-import-lint]" --format finding` -> 0 ids; `bf2-go-auto-upgrade.txt` -> 0 cmpcompare ids |
| 7 | **Eight INDEX_OUT_OF_RANGE sites read, all guarded** (scan.go `peek`, config.go `followedBy`/`block`, declaration.go `fields`, glob.go `split`, staged.go `newRecord`, paths.go `uri`, plus `dottedPath`/`advance`): no panic path found; the fuzz target asserts "no input panics the lexer". | source read; `FuzzLex` |
| 8 | **Wiring files exist, formatted, parse.** `pkgs/nix-import-lint.nix` (`buildGo126Module`, `subPackages = [ "cmd/nix-import-lint" ]`, `vendorHash = null`, `doCheck = true`, `nativeCheckInputs = [ git ]`, `meta.mainProgram`); `flake/parts/checks/nix-import-lint.nix` (`runCommandNoCC`, `nativeBuildInputs = [ self'.packages.nix-import-lint ]`, builder `nix-import-lint -root ${root}`). | `nix fmt -- ... --fail-on-change` clean; parse OK |
| 9 | Hook design and negative-test cases designed in this session (not written): see f. | this report |

## b) PARTIALLY DONE

| # | Item | What is missing |
| - | ---- | --------------- |
| 1 | **Step 4, BuildFlow on the module.** 4 findings fixed; 52 remain, all at warning or info: branching-flow 20, erraudit 14 ("Function X returns bare error interface"), go-auto-upgrade 17 (13 `stdlib2lo` suggestions to use `samber/lo`, 4 `jsonv1tov2` "module go directive is go1.26"), io-surface 1 (`os.Stat` inside `findRoot`'s upward walk). BuildFlow's findings gate trips at `error`, so the module is not gated. | a written disposition per accepted finding (README section "accepted findings"): stdlib-only by decision (no `samber/lo`), `encoding/json` v1 on go 1.26 (recorded rule break), bare `error` returns (only consumer is `main`), bool fields are CLI flags, the 16-field `analysis` struct, branded-type suggestions |
| 2 | **Step 6, Nix wiring.** Two of five parts exist. | `packages.nix` entry (`nix-import-lint = pkgs.callPackage (root + "/pkgs/nix-import-lint.nix") { src = lib.sources.cleanSource (root + "/pkgs/nix-import-lint"); }`), `devshells.nix` entry (`self'.packages.nix-import-lint` in the default shell so the hook finds the binary), one `imports` line in `flake.nix` (sed + `nix-instantiate --parse flake.nix` in the same command), drvPath evals for `x86_64-linux` and `aarch64-darwin`, `nix build .#checks.x86_64-linux.nix-import-lint`, then read `nix log` for the test run and the lint line |
| 3 | **`tests/exec-start-paths.nix` decision.** The declaration exists (default applied). | the `[decision]` row in `docs/todo/pipeline.md` that makes the 2027-01-02 expiry visible before it fires |
| 4 | **Step 3, timing.** Suite timings measured under load 23. | wall time of the binary's tree sweep, 3x, on a calm box |

## c) NOT STARTED

| Step | Item |
| ---- | ---- |
| 5 | `pkgs/nix-import-lint/README.md`: seven rules, declaration grammar and limits (reason >= 20 chars, lift >= 10, `since` not in the future, optional `until`, expired the day after), config schema (`entrypoints`, `discovery{dir,exclude,declaredIn}`, `scriptGlobs`, `exclude`, `rootAliases`, `fixHints`; comments allowed; unknown keys are errors), the two scopes and the three staged conditions, the known staged limit, exit codes 0/1/2 and the fail-closed inputs, `-explain`/`-census`/`-list-intentional`, layout, `internal/selftest`, accepted BuildFlow findings, rule breaks, model limits |
| 7a | Pre-commit leg: run `nix-import-lint -staged` unless every staged path is docs-type; bypass `NIX_IMPORT_LINT_SKIP=1`; missing binary = refuse with the exact build command (default for open question 2); `all_passed=false` on rc 1 and rc 2 |
| 7b | `niximportlint` group in `scripts/negative-test-lints.sh` (8 cases designed: orphan by dropped import line, declaration-stale, declaration-invalid, declaration-expired, dangling-reference in the never-evaluated oauth2 test, discovery-stale, two pass controls); NIL006 cannot be exercised there (the harness copy has no `.git`), covered by the Go tests `TestUntrackedFile`/`TestStagedScope` |
| 7c | shellcheck on the hook, `nix fmt -- --fail-on-change` on new `.nix`, statix/deadnix on the wiring files |
| 8 | AGENTS.md (prevention-layer row, critical-rule bullet, "wire a new .nix file in the same batch" lesson), `docs/agents/nix-flakes.md`, `FEATURES.md`, `CHANGELOG.md`, TODO harvest (<= 3 new queue rows) + `docs/todo/pipeline.md`, `[decision]` row (exec-start-paths), `[watch]` row (re-sweep after lock waves and `git mv` of `.nix` files) |
| 9 | Rebuild the binary after the four fixes, re-run tree/staged/census sweeps with a REAL staged set, 3x timing |
| 10 | Final self-review |

## d) TOTALLY FUCKED UP

1. **HEAD fails the linter it ships.** `pkgs/nix-import-lint.nix` and `flake/parts/checks/nix-import-lint.nix` were written at 05:07 and swept into HEAD by the daemon at 05:08 (`59988bd66`) before any file referenced them. Sweep at HEAD `5050a36f5`: `FAIL: 2 finding(s) in 396 .nix files (391 used, 3 intentional orphans, 2 orphans)`, both NIL001 on the wiring. The tool works well enough to catch its author; the author wired in the wrong order. Window open since 05:08. Repair is three edits (b.2) and is the first thing to do next.
2. **A non-compiling commit, again.** `e7facfedc` (05:28) carries `cmd/nix-import-lint/main.go` with `lines = append(lines, ...)` in `register` and no declaration (checked: `append=2 decl=1` in that blob); `5050a36f5` (05:33) fixes it. Cause: my multiedit contained a typo in `old_string` (`Intentional) {` for `Intentional {`), 2 of 4 edits failed, and I did not compile between the partial application and the repair. Same class as session 2's `35773ad55`. Whether it reached origin was not checked.
3. **The first subagent fan-out was lost completely** (three agents, zero progress, not resumable after the Crush restart). Cost about ten minutes; nothing else was affected because the agents write and compile in the same step and had not written yet.
4. **Still no enforcement after four sessions.** No package in `packages.<system>`, no `checks.<system>.nix-import-lint`, no hook. `.nix-import-lint.json`'s own header names all three as fact ("Enforced by checks.x86_64-linux.nix-import-lint and the pre-commit hook", "Run: nix run .#nix-import-lint"); two of the three do not exist yet. Until steps 6 and 7 land, that header over-claims.
5. **My quick function-length check was wrong.** The awk one-liner I used to brief the subagents (and that the briefs carried) missed `TestLoad` in `internal/config/config_test.go` at 35 lines (a raw string ending in `}` at column 0 ends the awk "function" early). The AST-based `TestHouseRules` caught it; subagent B fixed it. Lesson: `TestHouseRules` is the only authority, the awk is a hint.

## e) WHAT WE SHOULD IMPROVE (what I forgot, what I could have done better, what to improve)

**Forgot**

- To wire in the same batch as I created the files. Every `*.nix` file added to this tree is a finding until something references it, and the daemon commits within minutes. Rule for the next step and for the AGENTS.md lesson: create the file, add the reference, parse-check both, in ONE tool batch.
- To compile after a PARTIALLY failed edit. "Compile in the same step as the edit" was written down in session 3 for exactly this; a multiedit that reports `Applied 3 of 4` is a failed edit, and the very next call must be `view` + `go build`, not another guess.
- The `[decision]` row and the README before touching the hook design. The README item says "staged scope documented before any hook"; the hook design started first. No harm done (nothing is written), but the order was wrong.
- To state the harvest. This report's direct follow-ups are the unfinished steps 6-10 of the SAME task; they are deliberately NOT harvested into `TODO_LIST.md` at authoring because the task is mid-flight and the owner ordered WAIT. If the task is not resumed, items f.1-f.14 must be harvested (they are the enforcement chain).

**Could have done better**

- Order of the session: steps 6 and 7 (wiring, hook) should have run BEFORE the test split and the BuildFlow polish. "Enforcement before polish" was the lesson written at the end of session 3; this session again spent its first 50 minutes on the module and reached the wiring last.
- Typed `old_string` from memory instead of copying the `view` output (the `Intentional)` typo, twice).
- Briefed the subagents with an awk known to be a heuristic; should have told them "TestHouseRules filtered to your files is the authority" (subagent B found that by itself).
- Ran BuildFlow from the module directory expecting a module-scoped run; it ran the whole repo root and buried the module's 56 findings under root-level noise (94 duplicate lock groups, "Missing go.mod" at root). The scoped form `buildflow -s "<tool> [pkgs/nix-import-lint]" --format finding` is the one to use and to write into the README.

**Could still improve (ranked)**

1. Finish the enforcement chain (f.1-f.14): wiring, hook, negative tests, README, docs. Without it the module is a well-tested tool that guards nothing.
2. Decide the 52 remaining BuildFlow warnings in writing. Two are real design questions worth an owner answer or a deliberate break: bare `error` returns (14 functions; typed error structs would satisfy erraudit and "errors as values", at the cost of a type per failure class with `main` as the only consumer) and `go 1.26` + `encoding/json` v1 (4 files; `buildGo127Module` exists in this repo, `pkgs/govalid.nix` uses it).
3. Make the hook self-proving: a fixture leg for "missing binary refuses" and "bypass warns" next to the negative-test group, the way `scripts/test-gotoolchain-guard.sh` pins its predicate.
4. Consider `templates/` as a discovery rule instead of a per-file declaration if more templates follow; today one declaration is more precise.
5. The Nix `checkPhase` will run the mutation proof inside the sandbox; under load 165 that was 53 s. Acceptable, but if the sandbox breaks it for environment reasons, fall back to `checkFlags = [ "-short" ]` and say so in the README (the proof then runs only in `go test ./...` on a developer machine).
6. `internal/selftest` anchors are exact strings and rot with every refactor of the anchored lines; the proof then fails loudly (good), but each such failure looks like a broken build. A one-line "anchor moved" message would save the next reader a minute.

## f) Up to 50 things to get done next (ordered; 1-14 are the enforcement chain)

1. Wire the package: add `nix-import-lint = pkgs.callPackage (root + "/pkgs/nix-import-lint.nix") { src = lib.sources.cleanSource (root + "/pkgs/nix-import-lint"); }` to the unconditional block of `flake/parts/packages.nix` (next to `gatusAlertRelay`).
2. Wire the check: insert `./flake/parts/checks/nix-import-lint.nix` into the `imports` list in `flake.nix` (before `./flake/parts/checks/vm-tests.nix`) with sed plus `nix-instantiate --parse flake.nix` in the SAME command and a restore-on-failure branch.
3. Add `self'.packages.nix-import-lint` to the default devShell in `flake/parts/devshells.nix` so `use flake` puts the binary on PATH for the hook.
4. Re-run the tree sweep: expect `OK: 0 finding(s) ... 3 intentional orphans, 0 orphans` (this closes d.1).
5. Read the pressure files, then eval `nix eval --raw .#packages.x86_64-linux.nix-import-lint.drvPath`, `.#checks.x86_64-linux.nix-import-lint.drvPath` and both `aarch64-darwin` twins; capture once to a file under `~/.cache/nix-import-lint/`.
6. `nix build .#checks.x86_64-linux.nix-import-lint --no-link`; then `nix log <drv>` and confirm three things in the log: the Go tests ran (`ok` lines for 11 packages), the mutation proof ran in the sandbox (or fell back), and the lint line `nix-import-lint OK: 0 finding(s)`.
7. Negative-prove the check by hand once (the eval-cache trap): in a throwaway copy, drop one `imports` line and confirm the check build FAILS with the `NIL001` marker in its log.
8. Write the pre-commit leg (`-staged`; docs-type-only staged sets skip; missing binary refuses with the exact build command; bypass `NIX_IMPORT_LINT_SKIP=1`), then shellcheck it and run it once by hand on a staged `.nix` change.
9. Add the `niximportlint` group to `scripts/negative-test-lints.sh` (8 cases, `CASES=niximportlint`), run it in the background, expect 8 PASS lines; `git add` new files first (the harness copies `git ls-files`).
10. `nix fmt -- <new .nix files> --fail-on-change`, statix and deadnix on `pkgs/nix-import-lint.nix` and `flake/parts/checks/nix-import-lint.nix`.
11. Write `pkgs/nix-import-lint/README.md` (contents listed under c.5), including the staged-scope limit and the accepted-findings table.
12. Rebuild `~/.cache/nix-import-lint/nix-import-lint` from `./cmd/nix-import-lint` after the four fixes; re-run `-root .`, `-staged` with a real staged set, `-census`; time the tree sweep 3x.
13. Docs: AGENTS.md (prevention-layer row for the eval-time check and a pre-commit row; the lesson "a new .nix file is a finding until referenced: wire it in the same batch"; the BuildFlow scoped form), `docs/agents/nix-flakes.md`, `FEATURES.md`, `CHANGELOG.md`.
14. TODO harvest: at most 3 new queue rows + library rows in `docs/todo/pipeline.md`; the `[decision]` row for `tests/exec-start-paths.nix` (declaration expires 2027-01-02); a `[watch]` row "re-sweep after lock waves and after `git mv` of .nix files".
15. Decide the 14 erraudit "bare error" findings: typed error structs, or a recorded deliberate non-fix in the README.
16. Decide go 1.27 + `encoding/json/v2` (4 files) versus keeping the recorded rule break.
17. Record the `stdlib2lo` suggestions as a deliberate non-fix (stdlib-only module) in the README.
18. `branching-flow` FLAG_PARAM x5 (bool parameters in `declaration.date`, `inventory`, `nixlex`): split into named functions or accept in writing.
19. `branching-flow` COMPOSITION_mixin: `declaration.Declaration` and `finding.IntentionalOrphan` share four fields; one type could serve both, or accept.
20. `branching-flow` large-struct: `lint.analysis` has 16 fields (threshold 15); group the script-mention and dynamic-reference maps, or accept.
21. `io-surface`: `findRoot` stats upward until it finds the config; accept (inherent to the walk) in the README.
22. Soften or make true the `.nix-import-lint.json` header's "Enforced by ..." sentence as soon as steps 6-7 land (make true), never leave it over-claiming.
23. History: `e7facfedc` (non-compiling `main.go`), and session 2's `35773ad55` on origin: leave, unless the owner names commits to rewrite (question 3).
24. Run `scripts/session-start-probe.sh` once the wiring is in, to see whether `nix-check.yml` CI picks up the new check (CI is red for unrelated auth reasons; do not cite it as a gate).
25. Write the "anchor moved" message improvement for `internal/selftest` (e.6), optional.
26. Add a `-format json` consumer test for the new `register`/`census` line building if any consumer ever parses them (none today).
27. After the hook exists: a one-line note in `docs/CONTRIBUTING.md`'s guard inventory (the "Eval-Time Guards" runbook) so the next guard author finds the pattern.
28. Optional: a `templates/` discovery rule if a second template lands.
29. Optional: `checkFlags = [ "-short" ]` fallback if the sandbox cannot run the mutation proof (only after observing that it cannot).
30. Optional: update `FEATURES.md` counts through the doc-counts gate if the new package changes the package count the README asserts (`doc-counts` compares README/FEATURES numbers with eval truth; a new package may trip it: check after step 6).

## g) Questions I cannot answer myself (defaults applied or planned; answer to override)

1. **`tests/exec-start-paths.nix`** (carried, unanswered since session 2): wire it back as a flake check, delete it, or keep it declared? Default applied today: declaration with `until: 2027-01-02`; the linter will report NIL004 the day after and block from then on. Wiring it back needs a design for the host-side check it used to feed (store-path existence inside a sandbox), which I believe is not hermetic but did not prove.
2. **Pre-commit hook when `nix-import-lint` is not on PATH** (carried): refuse the commit with the exact build command and the bypass `NIX_IMPORT_LINT_SKIP=1` (my default, what I will build), or warn and skip? This matters only for hand-made commits: the daemon commits with `--no-verify`. Refusing blocks every hand-made commit that stages a non-docs file outside the devshell until the binary is built once.
3. **History** (carried): `e7facfedc` (this session) and `35773ad55` (session 2) are non-compiling snapshots in history, the latter on origin. Leave history as is (my default), or name the commits to rewrite (needs a force-push of shared history)?

## Rule breaks and decisions taken by default (carried and new)

- `encoding/json` v1 on `go 1.26` (recorded session 1; BuildFlow's `jsonv1tov2` agrees it is a break, 4 files).
- No `go-finding` (recorded session 1); stdlib-only module, so `samber/lo` suggestions (13) are declined by the same decision (new).
- Names chosen without owner confirmation (recorded).
- `tests/exec-start-paths.nix`: declared until 2027-01-02 (default).
- Template and disabled VM test: declared rather than given a discovery rule (my call).
- Hook: `-staged` scope, docs-type-only skip, refuse on missing binary (planned default).

## Environment

Load average 23 at 05:1x, 165 at 05:33; CPU pressure `some` 76 % at 05:0x; io PSI `some` 3-7 %; MemAvailable ~69 GB, SwapFree ~41 GB. The mutation proof is the only load-sensitive test (9 s quiet, 54 s in the storm). `nix fmt` took 6 s; no other Nix command ran.

## Artifacts of this session

- Sources: `pkgs/nix-import-lint/**` (11 packages, 42 `.go` files, 5,950 lines), `pkgs/nix-import-lint.nix`, `flake/parts/checks/nix-import-lint.nix`, `lib/default.nix` (-2 lines), three declared files.
- Logs and outputs under `~/.cache/nix-import-lint/`: `step1-full.txt`, `step3.txt`, `fuzz.txt`, `sweep-now.txt` (clean sweep), `sweep-head.txt` (2 orphans at HEAD), `buildflow-dry-plain.txt`, `bf-<tool>.txt` and `bf2-<tool>.txt`, `fmt1.txt`, `fmt2.txt`, `names-before.txt`, `names-after.txt`, `subagent-*.log`.
- All committed by the auto-commit daemon: `f2c42e461`, `7eec60065`, `53740e74d`, `a335caf8d`, `7328ad985`, `59988bd66`, `1c1e47d8b`, `e7facfedc`, `5050a36f5`.
