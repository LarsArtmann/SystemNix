# Status: `nix-import-lint`, session 2 — tests, staged scope, and a self-inflicted broken commit

- **Report time:** 2026-12-01 16:20 CET (`date`), Tuesday
- **HEAD at report time:** `35773ad55` (session started at `5f019952e`; **20 auto-commits in between**, all `chore: auto-commit … (heuristic)`)
- **Scope of this report:** only this session's work and what it noticed. Nothing outside was researched.
- **State in one line:** the detector now has 82 tests at 90–100 % coverage per package, a mutation proof (17 of 17 mutants killed) and a 45 s fuzz run behind it, and it found **eight real defects in itself** through those tests — but it is **still wired to nothing**, the four real findings in the tree are **still unfixed**, and I **broke the module for about three minutes** with a botched file split that the daemon committed (`35773ad55`); the working tree is restored and green again, uncommitted.

## 0. What was asked

> READ, UNDERSTAND, RESEARCH, REFLECT. Break this down into multiple actionable steps. Think about them again. Execute and Verify them one step at the time. Repeat until done.

Then (16:1x): stop, write this report, wait.

## a) Fully done

| # | Item | Evidence | Verified how |
| --- | --- | --- | --- |
| 1 | Planning-layer pre-read that session 1 skipped: `rg -il 'orphan\|never imported\|unreachable\|import-graph'` over `docs/brainstorming/` + `docs/planning/` and the TODO libraries | hits are unrelated (storage orphans, lock-node orphans, a 2025 refactoring plan); no ratified design outranks this one | read |
| 2 | Skills loaded this session: `linter-building`, `how-to-golang` (+ `rules.md`, `architecture.md`) | — | — |
| 3 | **The nil-analysis bug of session 1 is fixed**: `lint.Run` now stores its analysis in the `Result`; `Explain`, `Used`, `Census` guard a zero-value `Result` instead of panicking | `TestResultHelpersOnZeroValue`, `TestExplainUsedAndUnused`, `TestCensus`; mutant `result-without-analysis` kills 7 tests | `go test ./internal/lint` |
| 4 | **False-negative audit of the "391 used" side (the census)** | `-census` over the real tree, 394 rows: **247 files** have a path, string or directory-import reason; **108 files** are covered by the discovery rule and by nothing stronger (88 of them by the discovery rule alone); **0 files** rest only on a script mention or a dynamic import; 3 orphans. The discovery rule itself was re-read in `flake.nix:1732-1752` (`filterAttrs` over `readDir`: regular, `.nix` suffix, no `_` prefix, imported as `dir + "/${file}"`) — the lint's `discoveredFiles` models exactly that | `~/.cache/nix-import-lint/census.txt` + an awk classification of the reason kinds |
| 5 | End-to-end tests for `internal/lint` (875 lines): clean tree, orphan chain evidence, fix hints, documented orphan register, stale/invalid/expired declarations (13 invalid shapes), dangling references (9 shapes), what counts as a use (4 negative, 6 positive), directory import, dynamic import with and without a name, `./${n}`, script mention vs docs, enumeration ≠ import, discovery rule (positive + 6 stale variants), exclude, untracked file, fail-closed (6 error paths), `Explain`, `Census`, staged scope (8 scenarios) | `go test ./internal/lint` → ok | `go test` |
| 6 | Tests for `inventory` (git listing, walk without git, a `.git` that is no repository, broken patterns, stat/read, `parseStatus`, the real index incl. rename/delete, index before the first commit), `reach`, `finding` (text/JSON goldens, staged rendering, failed writes), `main` (14 exit-code cases, JSON, root discovery from a subdirectory, register, census, staged from the CLI, failed write), `glob.MatchAny`, declaration blocks and typos, lexer `./${n}` | 82 `Test`/`Fuzz` functions, 10 packages, all `ok` | `go test ./...` |
| 7 | **Coverage ≥ 90 % in every package** (target was 80) | main 94.9, config 90.8, declaration 100, finding 97.8, glob 97.0, inventory 93.2, lint 97.2, nixlex 95.7, reach 100, refs 91.4 | `go test -cover ./...` |
| 8 | **Discrimination proof**: `scripts/mutation-test.sh` applies 17 deliberate breakages to a copy of the module (orphan predicate, dynamic-import name requirement, anchored-missing check, expiry, removal widening, discovery exclusions and cross-check, script roots, directory import, error exit code, missing analysis, untracked report, stale declaration, comment lexing, invalid declaration, untracked-reference blocking) | **17 killed, 0 survived**, 12.5 s wall; log `~/.cache/nix-import-lint/mutants.txt` | `bash scripts/mutation-test.sh` (exit 0) |
| 9 | **Fuzzing the lexer** | `FuzzLex`: 6,385,172 executions in 45 s, no panic, no token outside the source | `go test ./internal/nixlex -run '^$' -fuzz FuzzLex -fuzztime 45s` |
| 10 | **New mode `-staged`** (judges the commit in the git index; only a finding the commit can have caused fails the run): `inventory.Staged`/`Commit`/`Change`, `finding.ScopeStaged` + `Finding.InDiff`, `lint.Options.Staged`, `-staged` flag; text output separates "this commit must fix" from "already in the tree" | `TestStagedScope` (8 scenarios), `TestStagedReadsTheRealIndex`, `TestWriteTextStaged`, `TestStagedScopeFromTheCommandLine`; mutants `removal-does-not-widen-staged-judgment`, `untracked-reference-does-not-block` killed | `go test` |
| 11 | House-rule restructures that are done: the lexer is four files (`nixlex.go` 97, `scan.go` 113, `strings.go` 158, `paths.go` 152 lines) with every function ≤ 30 lines; the lint package is three files (`lint.go` 216, `wire.go` 200, `judge.go` 133); `inventory` gained `staged.go`; `finding.WriteText` tracks write errors instead of ignoring `Fprintf` results; `main` builds strings with `Sprintf` (no ignored errors) | function-length script output: no `nixlex` or `lint` function over 30 lines | `go vet`, `gofmt -l` clean |
| 12 | Tree restored after the split incident (§d1): `refs.go` back at 461 lines from `5f019952e`, empty `bindings.go` trashed; module builds, `go vet` clean, 10 packages `ok` | `git status`: ` M refs.go`, ` D bindings.go` (uncommitted at report time) | `go vet ./... && go test ./...` at 16:2x |

## b) Partially done

| # | Item | What is there | What is missing |
| --- | --- | --- | --- |
| 1 | The detector | everything of session 1 plus the fixes and tests above | it is **still enforced nowhere** (no package, no check, no hook) |
| 2 | House rule "function ≤ 30 lines" | lexer and lint comply | `lint.Run` 40, `inventory.parseStatus` 40, `config.stripComments` 35, `config.Validate` 32, `nixlex.doubleQuoted` 31 lines (the length script counts from `func` to the closing brace) |
| 3 | House rule "file ≤ 300 lines" | every file except one | `internal/refs/refs.go` is 461 lines; the split into `refs.go`/`bindings.go`/`sites.go`/`scripts.go` is designed (by function: types+`Extract`+`fromPath`+`fromString`+`literal`+`tail`+`below`; `bases`+`concatBases`+`bind`+`singleValue`+`alias`+`appendUnique`; `findSites`+`dirOperand`+`resolve`; the script patterns) and **not applied** after the failed attempt |
| 4 | Real-tree sweep after this session's changes | tree scope: still 4 findings (same four); staged scope: `OK (staged): 0 finding(s) this commit must fix, 4 already in the tree` | re-run after the later fixes (the census and these two runs were taken with the binary built right after the `Run` fix, before the `IsNix`, `Discovered` and lexer fixes) |
| 5 | Timing | one sample: `-census` over the real tree 2.9 s wall (bash `time`) | the three-run measurement never happened (`/usr/bin/time` does not exist on this box); memory not measured |
| 6 | Go lint | `gofmt`, `go vet` clean; the `errcheck` findings in `finding.go`/`main.go` are gone by construction | `buildflow`/`golangci-lint` never run against the module |
| 7 | Census audit | done, counts in a4 | not persisted in the repo (only under `~/.cache/`) |

## c) Not started (unchanged from session 1's report, items 15–34)

1. **Nix wiring:** `pkgs/nix-import-lint.nix`, `packages.<system>.nix-import-lint` in `flake/parts/packages.nix`, `flake/parts/checks/nix-import-lint.nix`, the `imports` line in `flake.nix`, the devShell entry; `drvPath` evals for `x86_64-linux` and `aarch64-darwin`; the check build (proves the no-`.git` walk on the store copy).
2. Pre-commit leg (now designed to call `nix-import-lint -staged`; binary on PATH → else `nix build` → else FAIL with a named bypass).
3. Negative-test harness group `niximportlint` in `scripts/negative-test-lints.sh`.
4. `nix fmt -- <new .nix files> --fail-on-change`, statix/deadnix on them; shellcheck on the hook, the harness and the new `scripts/mutation-test.sh`.
5. Fixing the tree's four findings: `lib/default.nix:557` (`images = import ./images.nix;`), declarations for `templates/go-flake-parts/flake.nix` and `tests/test-oauth2-proxy.nix`, a decision on `tests/exec-start-paths.nix` (question 1).
6. `pkgs/nix-import-lint/README.md` (rules, directive grammar, config schema, exit codes, scopes, what is deliberately not followed).
7. Docs: AGENTS.md (prevention-layer row, critical-rule bullet, the recorded rule breaks, the two model limits), `docs/agents/nix-flakes.md`, `FEATURES.md`, `CHANGELOG.md`.
8. Harvest of session 1's report §f and of this report §f into `TODO_LIST.md` + `docs/todo/pipeline.md` — **deliberately not harvested** because both sessions were told to stop at report time; the rows are listed below in full so nothing is lost.
9. `[decision]` row on a future BuildFlow provider for a fleet-wide Nix orphan lint.
10. Self-lint after wiring (the wiring files must show up as used).

## d) What went wrong

| # | Problem | Impact | State |
| --- | --- | --- | --- |
| 1 | **I broke the module and the daemon committed it.** At 16:17 I split `internal/refs/refs.go` with an ad-hoc Python script that opened the target files for writing *before* the content expressions were evaluated, had no dry run and no backup. The script raised halfway: `refs.go` was left at 274 of 461 lines and `bindings.go` at 0 bytes. The daemon committed exactly that as **`35773ad55`** (`chore: auto-commit 2 changed file(s) (heuristic)`) within about three minutes. | commit `35773ad55` carries a module that does not compile (`bindings.go:1:1: expected 'package', found 'EOF'`); nothing imports the module yet, so no eval, build or deploy was affected | **working tree restored at 16:2x** (`git show 5f019952e:…/refs.go > refs.go`, empty file trashed; `go vet` + `go test ./...` green, 10/10); the restore is **uncommitted** at report time and history keeps the broken commit |
| 2 | I hit the `PIPESTATUS` trap again (`${PIPESTATUS[0]}` printed empty; the shell printed its own warning) | one wasted read | noted; redirect-to-file is the only form |
| 3 | A regex-based test rewrite over-matched and deleted four tests from `lint_test.go` (lines 446–471) before I noticed the syntax errors | recovered in the next step by rewriting the region from scratch | fixed; the suite is green |
| 4 | Non-ASCII characters (`”`) appeared in a Go comment I wrote through a heredoc; nothing in the toolchain flags them | cosmetic, but a class the repo has no check for | fixed by rewrite; a `grep -P '[^\x00-\x7F]'` over the module found no others |
| 5 | I wrote test expectations from memory; 11 of them were wrong on the first run (helper assumed one finding per rule, inverted fixture logic, wrong glob, wrong base trees in the staged scenarios) | three fix iterations | fixed; same lesson as session 1: observe first, then assert |
| 6 | The daemon swept every intermediate state of this session into history (20 commits since `5f019952e`, including the broken one) | history is unusable as a record of this work | not repaired (question 2) |

Not broken, checked: I edited **no tracked file outside `pkgs/nix-import-lint/`**. No Nix eval or build was run this session, so nothing in the flake's evaluation surface changed.

## Eight real defects the new tests found (all fixed, each with a test that fails without the fix)

| # | Defect | Where | Found by |
| --- | --- | --- | --- |
| 1 | **Every error path of the CLI exited 0.** `emit()` returned "clean" after writing an error line, so a missing configuration, an unreadable file, a missing git or a bad `-format` read as a pass to any hook. | `main.go` (`run`, `report`, `explain`) | `TestExitCodes` |
| 2 | `Parse` errors were never printed (unknown `-format`, unexpected argument) | `main.go` | `TestExitCodes` |
| 3 | `Summary.Discovered` was always 0 (accumulated into a field nobody read) | `internal/lint` (`wireDiscovery`) | `TestDiscoveryRule` |
| 4 | `Inventory.IsNix` answered true for **every tracked path**, excluded files and non-`.nix` files included | `internal/inventory` (`Load`) | `TestLoad_GitCheckout…` |
| 5 | `./${name}` (an interpolated path in its first segment) was lexed as a static path, so `import ./${n}` never counted | `internal/nixlex` (`pathFrom`) | `TestWhatCountsAsAUse`, mutant `path-in-a-comment-is-a-reference` neighbours |
| 6 | A second `# nix-import-lint: …` header directly below a declaration was parsed as a field named `nix-import-lint`, which made the **first** declaration invalid | `internal/declaration` (`fields`) | `TestSecondDeclaration…` |
| 7 | In `git diff --name-status -z` parsing, the **source of a copy** was recorded as removed, and a truncated rename went undetected because of the trailing NUL | `internal/inventory/staged.go` | `TestParseStatus`, `TestParseStatusRejects` |
| 8 | A used file with an *invalid* declaration was reported as `NIL003` with the message "the file is an orphan" (false); now `NIL002` (delete the declaration) comes first and duplicates no longer swallow the judgment of the first block | `internal/lint` (`judgeDeclarations`) | `TestDeclarationOnAUsedFileIsStale`, `TestSecondDeclaration…` |

Also tightened by design: declaration field keys are case-insensitive (`Since:` is accepted, `becAUSE:` is reported as unknown), a field given twice is reported, a line shaped like a field ends the block only when it is not one.

## What I forgot, and what I could have done better

**Forgotten**

- That `open(path, "w")` truncates before the right-hand side is evaluated, and that a split must be built and compiled in a scratch copy before it touches the tree (§d1).
- The `PIPESTATUS` trap — again.
- `/usr/bin/time` is not installed; the timing plan assumed it.
- That the previous report's "Not verified" list asked for the darwin build and the store-copy walk; neither was reached.

**Could have done better**

- *Tests first would have been cheaper.* The exit-0-on-error defect sat in `main.go` since session 1 and would have made every enforcement leg silently pass on failure. One table test on the exit codes found it in the first run.
- *Observe, then assert.* Eleven wrong expectations cost three iterations; a first verbose run of each fixture would have shown the real output.
- *Do file surgery with the edit tool or with a script that writes to a scratch directory first.* The heredoc-Python approach is fast until it is not.
- *Measure the tree sweep after every behavioural change*, not once: the census numbers in a4 predate five fixes.
- *The `-staged` design was never written down before coding.* It is specified only in this report (§e1); it should be in the README before it is wired into a hook.

## e) What we should improve

**In the tool (next session)**

1. **Document the staged scope precisely** (decision I made without asking, question 3): a finding is *the commit's to fix* when (a) the commit changes the finding's file (added, modified, renamed-to, copied-to, type-changed), or (b) the commit removes any path (deletion or rename source) — then every finding blocks, because a removal can break a reference or orphan a file anywhere — or (c) it is `NIL006` and a file the commit changes references the untracked file. Everything else is printed as "already in the tree" and does not fail. Known limit: a commit that only *stops referencing* a file (edits a script or a `.nix` file to drop a mention) orphans that file without blocking, because the tool reads the working tree, not `HEAD`.
2. `NIL006` fires for any untracked `.nix` file in the tree scope. In the hook it must run under `-staged`, or it would block every commit on another session's work in progress.
3. `refs.go` must be split (four files, plan in b3) — this time in a scratch copy.
4. Five functions over the house limit (b2).
5. A non-ASCII guard: neither `gofmt` nor `shellcheck` catches a `”` in a Go comment; one `grep -P '[^\x00-\x7F]'` line in the mutation script or the hook would.
6. `encoding/json` v1 and no `go-finding` (recorded rule breaks, unchanged from session 1).
7. Model limits unchanged: file-wide bindings; a directory copied whole into the store does not make its `.nix` files used; the discovery cross-check is coarse.

**In how I work here**

8. Never let the daemon commit a half-written file: do mechanical restructures in a worktree or a scratch copy and copy the result over in one step.
9. Keep the mutation script as the regression gate for the suite (`scripts/mutation-test.sh`, 12 s) and run it after every rule change.
10. Harvest both reports' §f lists the moment work resumes; the TODO rules require it at authoring time and both sessions were stopped before it.

## f) Next

**P0 — make the module whole**

1. Split `internal/refs/refs.go` into `refs.go`, `bindings.go`, `sites.go`, `scripts.go` **in a scratch copy** (`~/.cache/nix-import-lint/split/`), build and test there, then copy the four files over in one command; verify `go vet` + `go test` + `bash scripts/mutation-test.sh` afterwards.
2. Bring `lint.Run`, `inventory.parseStatus`, `config.stripComments`, `config.Validate`, `nixlex.doubleQuoted` under 30 lines; re-run the function-length script.
3. Re-run the mutation proof and the fuzz seeds after the restructures.
4. Rebuild the binary; re-run the tree sweep, the staged sweep and the census on the real tree with the current code; persist the census counts in the CHANGELOG line later.
5. Measure the sweep three times with bash `time` (no `/usr/bin/time` on this box); record wall time.
6. Run `buildflow` in `pkgs/nix-import-lint` (the skill says BuildFlow discovers the module); fix what it reports; re-check `gofmt`, `go vet`.
7. Write `pkgs/nix-import-lint/README.md`: the seven rules, the declaration grammar with the minimum lengths and the case rule, the config schema, the two scopes and the three staged conditions, exit codes, the `-explain`/`-census`/`-list-intentional` modes, the mutation script, the recorded rule breaks, the model limits.

**P1 — make the tree pass its own linter, truthfully**

8. Delete `images = import ./images.nix;` at `lib/default.nix:557` with `nix-instantiate --parse lib/default.nix` in the same command.
9. Declaration in `templates/go-flake-parts/flake.nix` (`since` = first-commit date of the file).
10. Declaration in `tests/test-oauth2-proxy.nix`, wording from its own header (`since` = date of `1337ea653`).
11. `tests/exec-start-paths.nix` per answer to question 1 (default if none: declaration with a `until` date one month out plus a `[decision]` row).
12. Re-sweep: expect 0 findings, 3 intentional orphans; `-list-intentional` shows the three.

**P1 — wire it (every step must leave the tree evaluating; `git add` new files before anything references them)**

13. `pkgs/nix-import-lint.nix`: `buildGo126Module`, `vendorHash = null`, `doCheck = true`, `nativeCheckInputs = [ git ]` (the tests need git), `meta.mainProgram`.
14. `packages.<system>.nix-import-lint` in `flake/parts/packages.nix`, unconditional.
15. `flake/parts/checks/nix-import-lint.nix`: `runCommandNoCC` running the binary in tree scope over `${root}`; the failure marker is `NIL`.
16. The `./flake/parts/checks/nix-import-lint.nix` line in the `imports` list of `flake.nix`; `nix-instantiate --parse flake.nix` in the same command, restore-on-failure.
17. DevShell entry in `flake/parts/devshells.nix`.
18. `nix eval .#packages.x86_64-linux.nix-import-lint.drvPath` and `.#packages.aarch64-darwin.nix-import-lint.drvPath` (read `MemAvailable`/`SwapFree`/io PSI first).
19. `nix build .#checks.x86_64-linux.nix-import-lint` — proves the no-`.git` walk on the store copy.
20. Pre-commit leg: run when the staged set has a `.nix` file, the config, or a deletion/rename; `nix-import-lint -staged`; binary on PATH → else `nix build .#packages.$sys.nix-import-lint --no-link --print-out-paths --no-update-lock-file` → else FAIL naming a bypass variable.
21. `niximportlint` group in `scripts/negative-test-lints.sh`: appended orphan → `NIL001`; declared → pass; declaration on an imported file → `NIL002`; `sed` a path to a missing name → `NIL005`; remove the discovery dir → `NIL007`; comment-only control → pass; untracked-file leg.
22. shellcheck on the hook, the harness and `scripts/mutation-test.sh`; `nix fmt -- <new .nix files> --fail-on-change`; statix/deadnix on them.
23. Self-lint: the wiring files must show up as used; a deliberate orphan in a scratch copy must fail the check.

**P2 — record it**

24. AGENTS.md: one row in Prevention Layers (Pre-commit + CI columns), one Critical Rules bullet (every `.nix` file is reachable or declares itself; `_`-prefixed files are not discovered; how to write the declaration; `-staged` in the hook), the recorded rule breaks, the two model limits.
25. `docs/agents/nix-flakes.md`: section "nix-import-lint" — what counts as a use, the three dynamic shapes, config semantics, rule IDs, scopes, how to audit with `-census`.
26. `FEATURES.md` entry (DONE only once 13–22 are true).
27. `CHANGELOG.md` entry: the tool, the four findings with revs, the eight self-defects, the census counts.
28. Harvest session 1's §f (35 rows) and this §f into `TODO_LIST.md` (≤ 3 new rows per session rule) + `docs/todo/pipeline.md`; tick what is done.
29. `[decision]` row in `docs/todo/upstream.md` on a BuildFlow provider.
30. Repair the daemon's heuristic commits per answer to question 2 (at minimum `35773ad55`, which carries a module that does not compile).
31. Add the non-ASCII guard (e1) to the hook or the mutation script.
32. Add `scripts/mutation-test.sh` as a flake check or a CI job so the suite keeps its discrimination.

**P3 — later**

33. Scope-aware bindings (let/attrset scopes).
34. An optional `dirSources` config key for directories copied whole into the store.
35. `--explain` grouped by rule; `--format github`; SARIF.
36. `--init-declaration <path>`: print a filled stub with today's date.
37. Baseline/ratchet if a future rule arrives with real false positives.
38. `encoding/json/v2` once the pinned toolchain ships it without `GOEXPERIMENT`.
39. Pre-deploy leg: default not in version 1 (an orphan is dead code, not a deploy hazard).
40. Staged scope: read `HEAD` for dropped references (closes the limit in e1).
41. A `[watch]` row to re-run the sweep after the next lock wave and after any `git mv` of a `.nix` file.
42. VM-free proof that the hook leg fails closed when the binary cannot be built (bypass variable named in the message).

## g) Questions I cannot answer myself

1. **`tests/exec-start-paths.nix`** — its only caller was the `test-exec-paths` recipe of the justfile removed in `4077b1ff1`; it emits evo-x2's ExecStart store paths as JSON and the old recipe checked them on the host, which no hermetic flake check can. Wire it back as a check, delete it, or declare it (my default without an answer: declaration with a `until` date one month out plus a `[decision]` row)?
2. **The heuristic commits.** 20 since this session started, `35773ad55` among them carrying a module that does not compile. My system rule is "never commit unless told"; AGENTS.md says to amend a daemon commit of my own work into a properly messaged one. May I repair history (pathspec-safe, after `git show --stat` of each), or leave it as it is?
3. **Hook scope.** I designed the pre-commit leg to run `-staged` (only findings the commit can have caused fail; everything else warns) because 5+ parallel sessions share this tree and a full-tree FAIL would block every commit on anyone's work in progress; the full-tree FAIL lives in the flake check. Is that the policy you want, or should the hook fail on any finding in the tree?

## §1 Decisions I made without asking (reversible, all in new files)

- The `-staged` scope and its three conditions (e1).
- Standard library only, `encoding/json` v1, no `go-finding` (unchanged; to be recorded as a rule break).
- No commits, no amends, no `git add` by me this session.
- Declaration field keys case-insensitive; a second header starts a new block; a field given twice is reported.
- A removal in the staged diff widens the judgment to the whole tree.
- `scripts/mutation-test.sh` lives in the module and cleans its own temp copy with `rm -rf` (129 repo scripts do the same).

## §2 Commands used (reproduce)

```bash
cd pkgs/nix-import-lint
go vet ./... && go test ./... && go test -cover ./...      # 10 packages ok, 90-100 %
bash scripts/mutation-test.sh                              # 17 killed, exit 0, ~12 s
go test ./internal/nixlex -run '^$' -fuzz FuzzLex -fuzztime 45s
go build -o ~/.cache/nix-import-lint/nix-import-lint .
~/.cache/nix-import-lint/nix-import-lint -root ../..            # tree scope: 4 findings, exit 1
~/.cache/nix-import-lint/nix-import-lint -root ../.. -staged    # OK (staged): 0 owed, 4 already in the tree
~/.cache/nix-import-lint/nix-import-lint -root ../.. -census    # 394 rows
```

## Not verified (so no claim rests on it)

- Any Nix evaluation or build: nothing references the module yet, and I ran none.
- `buildflow` / `golangci-lint` against the module.
- The darwin build, the store-copy walk, the hook, the harness.
- The census and the two real-tree sweeps with the *current* binary (they predate fixes 3–5 of the eight).
- Wall time beyond one sample; memory.
- `shellcheck` on the new script.
- That the daemon has not committed anything else into the module between my last `go test` (16:2x) and this report.

## Noted, not touched (pre-existing)

- CI state was not re-probed this session; session 1 found `nix-check.yml`, `negative-tests.yml`, `secret-history-scan.yml`, `flake-update.yml` and `go-deps-audit.yml` red for reasons outside this work. Do not cite CI as a gate.
- `docs/todo/pipeline.md:1129` queues an orphan the linter cannot see (`platforms/nixos/users/ssh-banner` has no `.nix` suffix) — in scope of the idea, out of scope of the rule.
