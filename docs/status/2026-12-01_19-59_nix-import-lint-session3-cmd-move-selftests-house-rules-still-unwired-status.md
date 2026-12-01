# Status: `nix-import-lint`, session 3 - structure, self-checks, and still no enforcement

- **Report time:** 2026-12-01 19:59 CET (`date`), Tuesday
- **HEAD at report time:** `eead172c3` (session started at `a07ae6472`; 7 auto-commits in between, all `chore: auto-commit ... (heuristic)`, 4 of them snapshots of this session's work: `3ac03ba97`, `e3e7b70f7`, `5dfe61ad0`, `eead172c3`)
- **Scope of this report:** only this session's work (19:20 to 19:59) and what it noticed. Nothing outside was researched.
- **State in one line:** the module is structurally where the house rules want it (entrypoint in `cmd/`, `refs` in five files, every production function under 30 lines, no `any`, the mutation proof and a house-rules check are Go tests inside the suite) and the linter packages are green under `go test -short`; but **it is still wired to nothing after three sessions**, the four real findings in the tree are still unfixed, the new house-rules test is red on the test files themselves (19 violations), and I put four defects of my own into the tree today (all caught by tests within minutes, two of them in daemon snapshots).

## 0. What was asked

> NOW GET SHIT DONE! The WHOLE TODO LIST! ... DO NOT STOP UNTIL THE ENTIRE LIST IS FINISHED and VERIFIED!

Then (19:4x): "Why is nix-import-lint in fucking .cache and not in projects" (I had staged the file split in a scratch copy under `~/.cache`; landed in the project and trashed the scratch copy).

Then (19:5x): full status report NOW, then WAIT. **The tree was verified (gofmt, vet, short suite, mutation proof) before this report so that every claim below is measured; nothing else was started.**

## a) Fully done

| # | Item | Evidence | Verified how |
| --- | --- | --- | --- |
| 1 | Session start: probe run, skills loaded (`linter-building`, `how-to-golang` incl. `rules.md` + `architecture.md`, `buildflow`, `nix-review`), baseline at `a07ae6472` | probe: 4 of 9 workflows green, 3578 open rows, 12 failed units (the go-cache automounts among them); gofmt clean, `go vet` clean, 10 packages `ok` | `scripts/session-start-probe.sh`, `go vet ./...`, `go test ./...` |
| 2 | **`internal/refs/refs.go` (461 lines) split into five files by cohesion:** `refs.go` 144 (types, `Extract`, `add`), `paths.go` 162 (path and string resolution, `rootPath`/`bareName`), `bindings.go` 113 (`bases`, `concatBases`, `bind`, `singleValue`, `alias`), `sites.go` 58 (`findSites`, `dirOperand`, `resolve`), `scripts.go` 33 (`ScriptRefs`) | every function moved byte-for-byte, only its file changed; `refs_test.go` untouched and green | `go test ./internal/refs` |
| 3 | **Entrypoint moved to `cmd/nix-import-lint/`** (`main.go`, `main_test.go`, via `git mv`): house rules 008/021 want a clean module root and entrypoints under `cmd/`; `main.go` had sat at the root since session 1 | `go vet ./...` clean | `git status` showed `R main.go -> cmd/nix-import-lint/main.go` |
| 4 | **Mutation proof is a Go test now** (`internal/selftest/mutation_test.go`), replacing `scripts/mutation-test.sh` (bash with an embedded Python heredoc; the repo is zero-Python since 2026-10-15). 17 mutants plus an unmutated-copy control; a mutant that does not compile or crashes the suite is reported as a broken mutant, never counted as killed; the child suite names its packages explicitly and excludes `internal/selftest`; recursion guard by env var; skipped under `-short` | **17 killed, 0 survived, control passed, rc 0, 21.1 s under load 150** (`/tmp/nil-mut-project.txt`) | `go test ./internal/selftest -run TestMutants -v` from the project tree |
| 5 | **House-rules check is a Go test** (`internal/selftest/house_test.go`): file at most 300 lines, function at most 30 lines (AST-based, `func` line to closing brace, tests included), no `any` identifier, ASCII-only `.go` and `.md` (the non-ASCII guard of report 2, e1) | lists 19 violations, all in test files (see b1) | `go test ./internal/selftest -run TestHouseRules` |
| 6 | **Every production violation of the house rules is gone:** `lint.Run` 40 -> 22 lines (plus `load`, `newAnalysis`, and `analysis.wire`), `inventory.parseStatus` 40 -> 20 (plus a `record` reader, `stagedChange`, `readChange`, `readRename`), `config.Validate` 32 -> 12 (plus `discoveryProblems`, `hintProblems`, `entrypointProblems`), `config.stripComments` 35 -> 22 (plus a `stripper` type), `nixlex.doubleQuoted` 31 -> 27, `finding.writer.printf(... any)` -> `write(string)` (no `any` anywhere in the module) | `TestHouseRules` output names no production file any more | `go test ./internal/selftest -run TestHouseRules` |
| 7 | Two `parseStatus` error branches that had no test now have one: empty change status, change without a path | `TestParseStatusRejects` has 5 rows | `go test ./internal/inventory` |
| 8 | Scratch copy removed: all sources live in the project; `.cache` holds only the built binary and sweep logs (outputs, never sources) | `~/.cache/nix-import-lint/` has no `split/` any more | `trash` returned 0 |
| 9 | Tree state left green: gofmt lists nothing, `go vet ./...` rc 0, the 10 linter packages `ok` under `-short`, module working tree clean (the daemon committed everything as `eead172c3`) | see the command log in section 2 | `go test -short ./cmd/... ./internal/{config,declaration,finding,glob,inventory,lint,nixlex,reach,refs}` |

## b) Partially done

| # | Item | What is there | What is missing |
| --- | --- | --- | --- |
| 1 | House rules in the tests | production code complies; the checker exists and runs with the suite | **19 violations:** `internal/lint/lint_test.go` is 875 lines (limit 300) and 18 test functions are over 30 lines (`TestStagedScope` 87, `TestFind_Invalid` 66, `TestStaleDiscoveryRules` 59, `TestRunFailsClosed` 58, `TestExitCodes` 53, `TestExtract` 50, `TestSites` 43, `TestWhatCountsAsAUse` 43, `TestMatch` 42, `TestInvalidDeclarations` 40, `TestLoad_GitCheckout...` 39, `TestWriteTextStaged` 38, `TestStagedReadsTheRealIndex` 38, `TestLoad` 35, `TestLoad_Rejects` 34, `TestHouseRules` 33, `TestFind_BlocksAndTypos` 31, `TestPaths_MustFlag` 31, `TestReachable` 31). `internal/selftest` is therefore red under `go test ./...` |
| 2 | Mutation proof against the refactored code | proven once from the project tree after all edits (a4) | not yet run inside the Nix build; anchors are strings and will rot with the next refactor (the check fails loudly when an anchor is not found exactly once) |
| 3 | Real-tree sweeps | none this session; the last numbers (4 findings, 394 files, 247/108/0/3 census) are from session 2's binary, which predates today's six refactors and the `cmd/` move | rebuild from `./cmd/nix-import-lint`, tree + staged + census, three timings |
| 4 | Go lint | `gofmt` and `go vet` clean | `buildflow` / `golangci-lint` never ran against the module |
| 5 | Fuzz | `FuzzLex` unchanged | not re-run after the `doubleQuoted` edit |
| 6 | Coverage | was 90.8-100 % per package in session 2 | not re-measured after today's refactors |

## c) Not started (the enforcement half; unchanged since session 1)

1. Nix wiring: `pkgs/nix-import-lint.nix` (now needs `subPackages = [ "cmd/nix-import-lint" ]` because of the `cmd/` move), `packages.<system>.nix-import-lint`, `flake/parts/checks/nix-import-lint.nix`, the `imports` line in `flake.nix`, the devShell entry, the drvPath evals for `x86_64-linux` and `aarch64-darwin`, the check build.
2. Pre-commit leg calling `nix-import-lint -staged`.
3. Negative-test harness group `niximportlint` in `scripts/negative-test-lints.sh`.
4. shellcheck on the hook and the harness; `nix fmt -- <new .nix> --fail-on-change`; statix and deadnix on the new `.nix` files.
5. The tree's four findings: `lib/default.nix:557` (`images = import ./images.nix;`), declarations for `templates/go-flake-parts/flake.nix` and `tests/test-oauth2-proxy.nix`, a decision on `tests/exec-start-paths.nix`.
6. `pkgs/nix-import-lint/README.md` (must document the staged scope precisely before anything calls it from a hook).
7. Docs: AGENTS.md (prevention-layer row, critical-rule bullet, rule breaks, model limits), `docs/agents/nix-flakes.md`, `FEATURES.md`, `CHANGELOG.md`.
8. Harvest of the three reports' next-step lists into `TODO_LIST.md` + `docs/todo/pipeline.md`.
9. `[decision]` row on a BuildFlow provider for a fleet-wide Nix orphan lint.

## d) What went wrong (and what I forgot)

| # | Problem | Impact | State |
| --- | --- | --- | --- |
| 1 | **I edited sources in `~/.cache/nix-import-lint/split/` for about 40 minutes** (a scratch copy, meant to keep the auto-commit daemon from snapshotting a half-split file as it did with `35773ad55`). The owner objected at 19:4x: work belongs in the project. | 40 minutes of work outside the repo; one extra copy step | fixed the same minute: everything landed in the tree, scratch copy trashed. The lesson is narrower than "never stage": the daemon risk is handled by writing whole files and compiling in the same step, not by leaving the repo |
| 2 | **Four defects of my own reached the tree today.** (a) `house_test.go` used `scanner.SkipComments`, which does not exist (vet, 1 minute). (b) `mutation_test.go` declared a const `lint` next to the imported package `lint` (vet, in the scratch copy). (c) **`parseStatus` rewrite swapped the two paths of a rename** (the old path was recorded as the new one and vice versa): caught by `TestParseStatus` and `TestStagedReadsTheRealIndex` on the first run after the stop order; it sat in the tree about 10 minutes and is in the daemon snapshots `e3e7b70f7`/`5dfe61ad0`. Had it shipped into the hook, every rename would have been judged on the wrong path. (d) After the `cmd/` move the mutation proof ran `go test` with no package list, so every mutant "failed" with `FAIL . [setup failed]`; its own control leg caught it | (c) is a real behavioural regression in the staged scope, caught only because the old tests existed | all four fixed; the linter packages are green again |
| 3 | (c) and (d) were edits I made **after my last verification and before compiling**. I knew the rule (report 2: "observe, then assert") and broke it twice in the last fifteen minutes | the tree was red twice | rule written down in e2 |
| 4 | House-rule violations from session 1 that my earlier regex/Python checker could not see: `main.go` at the module root (rule 008/021) and `writer.printf(format string, args ...any)` (rule 003, no `any`) | cosmetic to structural, none behavioural | fixed; the new AST-based check would have listed both on day one |
| 5 | **Scope creep in the wrong direction.** Three sessions in, the detector has 84 test functions, a mutation proof and a house-rules check, and nothing enforces it: no package, no check, no hook, four findings unfixed. Today's first 35 minutes went into structure and self-checks before any wiring | the goal ("preventing missing import bugs") is not one step closer in effect | the order for the next session is in e1 |
| 6 | The box was in a storm the whole session (load average 150 on 32 threads, CPU pressure `some` 70 %, io PSI `some` 18 %, 10+ concurrent crush sessions, a `nix flake check`, a `nix build --dry-run`): one `go test ./... -count=1` took 46 s wall where it takes about 1 s quiet; I ran the mutation proof three times | about 2 minutes of extra CPU on a saturated box; timings in this report are storm timings | noted; heavy Nix evals deferred until the box calms (not reached today) |
| 7 | I wrote `followed_by` (snake_case) for a Go method and a `fmt` import "to keep the linter honest" in a test file | caught before compiling | fixed |

**Forgotten:** that the house rules apply to tests too (I had measured only production code in sessions 1 and 2); that `go test` with no package arguments means "the package in the current directory", which stopped being a package when `main.go` moved; that origin moved during the session (see g2).

**Could have been better:** compile in the same step as the edit, every time; wire first, polish later; keep the report-2 plan's order (P0 was "make the module whole", but the valuable half is P1).

## e) What we should improve

**In how I work here**

1. **Enforcement before polish.** Next session starts with the four tree fixes and the Nix package + check + hook; test-file splitting and everything else come after the linter has blocked its first commit.
2. **Compile in the same step as the edit.** A Go edit is not done until `gofmt -l`, `go vet ./...` and the touched packages' tests ran in the same command (the rule the repo already has for `flake.nix`: parse in the same command, restore on failure).
3. **Refactors that move code get a before/after behavioural proof**, not just "tests pass": for `parseStatus` that is the table test, which did its job; for the others it is the mutation proof.
4. Work in the project tree. The daemon committing an intermediate state of an unreferenced module costs nothing; a second copy of the sources costs attention.

**In the tool (next session)**

5. `TestHouseRules` must go green: split `internal/lint/lint_test.go` by theme (fixture helpers, run and evidence, what counts as a use, declarations, discovery, staged scope, fail-closed) and move the 17 over-long test tables to package-level variables.
6. The mutation proof runs in every default `go test ./...` (about 12 s quiet, 21 s today) and is skipped by `-short`; once the Nix package runs the suite in `checkPhase` it runs in every `nix flake check`. Decide whether that is wanted (f25).
7. Anchors are exact strings; every refactor of an anchored line needs the mutant updated in the same edit (the proof fails loudly, so this is safe, only noisy).
8. README before the hook (report 2, "could have done better": the staged scope exists only in a status report so far).
9. Recorded rule breaks, unchanged: `encoding/json` v1, no `go-finding`, names chosen without confirmation, `go.mod` says `go 1.26` while the installed toolchain is 1.27.4.

## f) Next

**P0 - make the module whole and measured**

1. Split `internal/lint/lint_test.go` (875 lines) into themed files under 300 lines each; move the 17 over-long test tables out of their functions; shorten `TestHouseRules` to 30 lines; `go test ./...` (not `-short`) green including `internal/selftest`.
2. Re-measure: `go test -short -cover ./...` (was 90.8-100 % per package), full-suite wall time on a calm box, `FuzzLex` 45 s (the lexer changed today).
3. `buildflow --dry-run --verbose` then `buildflow` in `pkgs/nix-import-lint`; `golangci-lint` findings fixed; re-check `gofmt`, `go vet`.
4. Write `pkgs/nix-import-lint/README.md`: the seven rules, the declaration grammar (minimum lengths, case rule, `until`), the config schema, the two scopes and the three staged conditions, exit codes, `-explain`/`-census`/`-list-intentional`, the `cmd/` layout, `internal/selftest` (mutation proof and house rules, `-short`), the rule breaks, the model limits.
5. Rebuild (`go build -o ~/.cache/nix-import-lint/nix-import-lint ./cmd/nix-import-lint`); re-run the tree sweep, the staged sweep and the census on the real tree with the current code; three timings.

**P1 - make the tree pass its own linter**

6. Delete `images = import ./images.nix;` at `lib/default.nix:557` with `nix-instantiate --parse lib/default.nix` in the same command.
7. Declaration in `templates/go-flake-parts/flake.nix` (`since` = the file's first-commit date).
8. Declaration in `tests/test-oauth2-proxy.nix` (wording from its header, `since` = date of `1337ea653`).
9. `tests/exec-start-paths.nix` per the answer to question 1.
10. Re-sweep: expect 0 findings and 3 intentional orphans; `-list-intentional` shows the three.

**P1 - wire it (every step leaves the tree evaluating; `git add` new files before anything references them)**

11. `pkgs/nix-import-lint.nix`: `buildGo126Module`, `subPackages = [ "cmd/nix-import-lint" ]`, `vendorHash = null`, `doCheck = true`, `nativeCheckInputs = [ git ]` (the tests need git), `meta.mainProgram`.
12. `packages.<system>.nix-import-lint` in `flake/parts/packages.nix`.
13. `flake/parts/checks/nix-import-lint.nix`: `runCommandNoCC` running the binary in tree scope over the flake source copy; failure marker `NIL`.
14. The `./flake/parts/checks/nix-import-lint.nix` line in the `imports` list of `flake.nix`; `nix-instantiate --parse flake.nix` in the same command, restore on failure.
15. DevShell entry in `flake/parts/devshells.nix`.
16. Read `MemAvailable`/`SwapFree`/io PSI (the box was in a storm today), then `nix eval` the package drvPath for `x86_64-linux` and `aarch64-darwin`.
17. `nix build .#checks.x86_64-linux.nix-import-lint`: proves the walk without `.git` on the store copy, and runs the Go suite (mutation proof included) in the sandbox.
18. Pre-commit leg: run when the staged set has a `.nix` file, the config, or a deletion/rename; `nix-import-lint -staged`; binary on PATH, else the build path of question 3, else FAIL naming a bypass variable.
19. `niximportlint` group in `scripts/negative-test-lints.sh`: appended orphan -> `NIL001`; declared -> pass; declaration on an imported file -> `NIL002`; a path sed'ed to a missing name -> `NIL005`; discovery directory removed -> `NIL007`; comment-only control -> pass; untracked-file leg.
20. shellcheck on the hook and the harness; `nix fmt -- <new .nix files> --fail-on-change`; statix and deadnix on them.
21. Self-lint: the wiring files must show up as used; a deliberate orphan in a scratch copy of the repo must fail the check.
22. VM-free proof that the hook leg fails closed when the binary cannot be built (bypass variable named in the message).

**P2 - record it**

23. AGENTS.md: one row in Prevention Layers, one Critical Rules bullet (every `.nix` file is reachable or declares itself; `_`-prefixed files are not discovered; how to write the declaration; `-staged` in the hook), the rule breaks, the model limits, the "compile in the same step" lesson.
24. `docs/agents/nix-flakes.md`: section "nix-import-lint" (what counts as a use, the dynamic shapes, config semantics, rule IDs, scopes, `-census`).
25. `FEATURES.md` entry, DONE only once 11-21 are true.
26. `CHANGELOG.md` entry: the tool, the four findings with revs, the self-defects, the census counts.
27. Harvest the next-step lists of all three reports into `TODO_LIST.md` (at most 3 new rows a session) + `docs/todo/pipeline.md`; tick what is done.
28. `[decision]` row in `docs/todo/upstream.md` on a BuildFlow provider.
29. `[watch]` row: re-run the sweep after the next lock wave and after any `git mv` of a `.nix` file.

**P3 - later (carried from report 2)**

30. Staged scope reads `HEAD` for dropped references (closes the known limit of e1 in report 2).
31. Scope-aware bindings (let and attrset scopes).
32. An optional `dirSources` config key for directories copied whole into the store.
33. `--format github`, SARIF, `-explain` grouped by rule.
34. `--init-declaration <path>`: print a filled stub with today's date.
35. Baseline/ratchet, only if a future rule arrives with real false positives.
36. `encoding/json/v2` once the pinned toolchain ships it without `GOEXPERIMENT`.
37. Pre-deploy leg: not in version 1 (an orphan is dead code, not a deploy hazard).

## g) Questions I cannot answer myself

1. **`tests/exec-start-paths.nix`** (unchanged from report 2): its only caller was a recipe of the justfile removed in `4077b1ff1`; it emits evo-x2's ExecStart store paths as JSON and no hermetic flake check can consume that. Wire it back as a check, delete it, or declare it (my default without an answer: declaration with an `until` date one month out plus a `[decision]` row)?
2. **The heuristic commits.** During this session origin moved (`35773ad55`, the non-compiling snapshot, is on `origin/master` now; `3ac03ba97` and later are not). Repairing history would therefore mean a force-push of shared history, which I will not do unasked: my default is to leave history as it is and say so in the CHANGELOG. Confirm, or tell me which commits to rewrite.
3. **The hook when the binary is missing.** In the pre-commit leg, should a missing `nix-import-lint` binary be built on the spot (`nix build .#packages.$system.nix-import-lint`, which can add a minute or more to a commit on a box under load like today), or should the hook fail fast with the exact build command and a named bypass variable? My recommendation is fail fast: a commit hook should never start a build.

## Section 1: Decisions I made without asking (reversible, all inside the module)

- `refs` split into five files instead of the planned four: `rootPath`/`bareName` and path resolution belong together (`paths.go`), not in a "scripts" file.
- Entrypoint moved to `cmd/nix-import-lint/` (house rules 008 and 021).
- The mutation proof became a Go test in a new `internal/selftest` package and runs by default (`-short` skips it); the bash/Python script was trashed.
- `TestHouseRules` enforces the house limits on tests too, not only on production code.
- `parseStatus` errors keep their exact wording; `Validate` returns `errors.New` instead of `fmt.Errorf("%s", ...)`, same text.
- No commits, no amends by me; the daemon committed every state (the working tree of the module is clean at report time).

## Section 2: Commands used (reproduce)

```bash
cd pkgs/nix-import-lint
gofmt -l . ; go vet ./...
go test -short ./cmd/... ./internal/config ./internal/declaration ./internal/finding ./internal/glob \
  ./internal/inventory ./internal/lint ./internal/nixlex ./internal/reach ./internal/refs   # 10 x ok
go test ./internal/selftest -run TestHouseRules        # 19 violations, all in test files
go test ./internal/selftest -run TestMutants -v        # control + 17 killed, 21 s under load
go test ./...                                           # red only on TestHouseRules
```

## Not verified (so no claim rests on it)

- Coverage after today's refactors; `FuzzLex` after the `doubleQuoted` edit; wall time on a calm box.
- `buildflow` / `golangci-lint` against the module.
- Any tree sweep with a binary built from the current code (the last binary in `~/.cache` predates today's refactors).
- Any Nix evaluation or build; the module is still referenced by nothing.
- The darwin build, the store-copy walk, the hook, the harness.
- What the three daemon commits of other sessions between `a07ae6472` and `eead172c3` contain (`4a9870711`, `15307126a`, `4fd17c666`): not mine, not read.

## Harvest note

The follow-ups of this report (section f) are **deliberately not harvested** into `TODO_LIST.md` / `docs/todo/pipeline.md` because the order was "report, then wait"; the list above is complete so nothing is lost. Report 1 (35 rows) and report 2 (42 rows) are in the same state.
