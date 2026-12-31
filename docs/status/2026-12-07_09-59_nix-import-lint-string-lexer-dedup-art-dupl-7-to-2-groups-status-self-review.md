# nix-import-lint dedup: art-dupl 7 → 2 groups + what I got wrong

**Date:** 2026-12-07 09:59 CET · **HEAD at report time:** `e2a1ef8e5` (`git rev-parse --short HEAD`, run at 09:59; that commit is another session's — `docs: record the ZFS-VM retirement and the rpi3-dns metrics status`).

> **Scope line.** VERIFIED HERE: the four edited Go files (read with `view`), `go build ./...`, `go vet ./...`, `go test ./...` (11/11 packages ok, `internal/selftest` 8.283 s), `gofmt -l .` (empty), `go test ./internal/nixlex -fuzz . -fuzztime 15s` (4,600,446 execs, PASS), `art-dupl --sort total-tokens -t 1 --suggest-generics --type-aware` (before: 7 shown groups / 46 tokens / 184 detected; after: 2 shown / 5 tokens / 182 detected), `git status --short`, `nix build .#checks.x86_64-linux.nix-import-lint --no-link` (FAILS, pre-existing, 2 NIL005), `gh run view 47779008062 --log-failed` (CI reds named below).
> **NOT VERIFIED HERE:** no `nix flake check --no-build` / toplevel eval (the only build I ran is the nix-import-lint check derivation), no `go test -race`, no golangci-lint / BuildFlow step on `pkgs/nix-import-lint` (no `.buildflow.yml` in that subtree), no deploy, no VM test run locally, and I did not read art-dupl's own suppression/filter configuration (so the "159 non-actionable + 21 filtered suppressed" figures are the tool's self-report, not inspected). Nothing was committed by me (harness rule: never commit without an explicit request); the 4 files sit modified in the shared tree for the auto-commit daemon.

---

## a) FULLY DONE

| #  | Work                                                                                                                                                                                                                                                                                                                                                                | Evidence                                                             | Scope                                                                                                            |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| a1 | Unified the two Nix string lexers into one loop. `doubleQuoted` and `indented` were four-fifths byte-identical; both now call `stringLiteral(open, unclosed, step)` which owns the literal buffer, the `${…}` interpolation hook and the token emission. Each form supplies only its step (close on `"` / `''`, decode its own escapes).                            | `internal/nixlex/strings.go`; clone groups #1, #3, #4, #6 eliminated | `pkgs/nix-import-lint/internal/nixlex/strings.go`                                                                |
| a2 | Extracted `advanceThrough(i int) string` for the identical `start := l.off; for l.off <= i { l.advance() }; l.raw(string(l.src[start:l.off]))` tail shared by `uri()` and `lookupPath()`.                                                                                                                                                                           | clone group #2 eliminated                                            | `internal/nixlex/paths.go`                                                                                       |
| a3 | Extracted `existingPath(token)` + `existing(rel)` in the refs package; `pathBase` is now `len(toks) != 1                                                                                                                                                                                                                                                            |                                                                      | !toks[0].Dotted`→`existingPath`, and`dirOperand`'s switch returns directly instead of re-deriving the stat tail. |
| a4 | Re-ran the detector: 7 → 2 groups, 46 → 5 tokens. Remaining two groups are intentional (see a5).                                                                                                                                                                                                                                                                    | `art-dupl … -t 1` output quoted in the scope line                    | repo root scan, 54 Go files                                                                                      |
| a5 | Accepted the last two groups with recorded rationale instead of forcing an abstraction: ① `start := l.pos()` at three lexer entry points — a one-statement idiom whose helper would have more parameters than the code it replaces; ② `Kind uint8` in `nixlex` and in `refs` — two independent enumerations (token kinds vs reference kinds) in different packages. | art-dupl after-run, 2 groups                                         | —                                                                                                                |
| a6 | Behaviour preserved under test: full suite green, plus 15 s of fuzzing at ~300k execs/s over the rewritten string loop.                                                                                                                                                                                                                                             | `go test ./...`, `go test -fuzz . -fuzztime 15s`                     | `internal/nixlex`                                                                                                |

Diff size: 4 files, **+64 / −53**.

---

## b) PARTIALLY DONE

1. **The refactor is uncommitted.** It is in the working tree only (see the 5 foreign dirty files in (d4)); the daemon is expected to pick it up, but nobody has verified the resulting commit message or that all four paths landed together. Effort to close: S.
2. **Evidence is behavioural-by-proxy, not by A/B.** Unit tests + fuzz prove the lexer still parses, but I never built the pre-change binary and diffed its findings against the post-change binary over the real 402-file tree. The `internal/selftest` package (fixture-based, 8.2 s) is the closest thing and it passes, so confidence is high — but "identical lint output before/after" was not demonstrated. S.
3. **No new tests were added for the extracted helpers.** `existingPath`'s three rejection paths (dynamic path, absolute path, escape above the repo root) and `pathBase`'s `Dotted` requirement are covered only by whatever pre-existing tests exercise them; I did not read those tests to confirm coverage. S/M.

---

## c) NOT STARTED

1. **Dedup gate.** The `deduplicate-code` skill's recommendation for recurring audits — a committed baseline plus an accepted-group count assertion — does not exist for `pkgs/nix-import-lint` (no `art-dupl` reference anywhere in the repo's Go/nix/CI surfaces; `reports/` holds only `coverage.out`). Not started because the repo has no such convention and I did not want to invent a gate silently. M.
2. **`go test -race`** on the submodule. Not run. S.
3. **BuildFlow / golangci-lint pass** on `pkgs/nix-import-lint`: there is no `.buildflow.yml` in that subtree, so the fleet linter config does not cover it. Not investigated further (out of this session's scope). S/M.
4. **Repo-wide eval proof** (`nix flake check --no-build`): my edits are pure Go inside a package that is only consumed by one check, so eval cannot be affected — but I did not run it. S.
5. **The other 159/21 non-shown clone groups.** I took the tool's classification at face value and never inspected what the suppressed set contains, nor whether `-t 1` (every statement) is the right bar versus the skill's default `5`. M.

---

## d) TOTALLY FUCKED UP

Honest enumeration. **Nothing was broken by this session's change** — every failure below is pre-existing and was found by the verification I ran.

1. **`checks.x86_64-linux.nix-import-lint` is RED on master, unrelated to my change.** `nix build .#checks.x86_64-linux.nix-import-lint --no-link` fails with 2 findings:
   `platforms/nixos/rpi3/default.nix:303:36` and `:308:27` `[NIL005 dangling-reference]` → `platforms/nixos/secrets/netbird-rpi3.yaml`, which does not exist (the file is listed as `3 intentional orphans`-adjacent but the secret was never created). Severity: **gate red** — the linter's own trunk check cannot pass; eval is safe because the option is guarded by `builtins.pathExists`. Root cause: a sops secret referenced by a module but never added to `platforms/nixos/secrets/`. Mitigation: none needed at runtime.
2. **The pinned CI run is red for two distinct reasons, both pre-existing.** `gh run view 47779008062 --log-failed`: the `nix-check` job dies in `Run statix linter` on `tests/test-llama-vlm-accelerator.nix:21:3` `[manual_inherit_from] Warning: Assignment instead of inherit from` (exit 1); and every `vm-tests (*)` job dies on `error: Failed to fetch git repository 'ssh://git@github.com/LarsArtmann/Code-To-CV-Agent'` — the documented private-input auth class (owner step, plan v6 T02). Severity: **CI carries no signal**; a green local tree cannot be distinguished from a broken one by CI.
3. **My own process failure, twice, in the first two edits.** I read `refs/paths.go` and `refs/sites.go` with `cat -n` in bash instead of `view`, then issued an `edit` that the tool refused ("read the file before editing"); I retried with an `old_string` I had mis-transcribed (a stray `)`) and it was refused again; and I targeted the `resolve` helper in `paths.go` when it actually lives in `sites.go`, which is how I produced a transient `x.existingPath undefined` diagnostic. Recovered inside two calls, all green afterwards — but this is exactly the "read before you write" rule I am supposed to follow, and the bash-`cat` detour is what made it invisible to the tool's safety net.
4. **The working tree contains 5 files I did not author:** `docs/agents/storage.md`, `modules/nixos/services/infra-health.nix`, `modules/nixos/services/llama-chat.nix`, `modules/nixos/services/pim-sync.nix`, `scripts/audit-textfile-tmp.sh` (plus my 4). Per the concurrent-session rule I am flagging them instead of co-verifying or touching them. My "tests green" verdict therefore covers only my files.
5. **No lie to report, but one over-claim shape I avoided:** the first `art-dupl` re-run reported "2 shown, 159 non-actionable, 21 filtered suppressed" — I did **not** verify what those filters are, so "zero harmful duplication" means "zero at `-t 1` under art-dupl v0.9.1's default filters", not "the tool agrees with me about the whole repo".

---

## e) WHAT WE SHOULD IMPROVE

1. **The dedup bar is ambiguous across sessions.** The user ran `-t 1` (every statement, which necessarily surfaces `Kind uint8`); the skill's default is `t=5`. Both are legitimate, but the report therefore mixes a "clean" claim at a threshold nobody agreed on. Fix: state the bar in the report header (done above) and, if we want a gate, pin the group count at a specific `-t`.
2. **A gate, not prose.** Two accepted groups are now recorded only in this timestamped file. The skill's own doctrine says an enforced count cannot be relitigated while a prose note can — but rule 8 forbids inline rationale comments, so the durable home has to be `pkgs/nix-import-lint/README.md` (a "Known duplication, accepted" section) or a checked-in baseline JSON. Pick one; do not leave it in a status report.
3. **NIL005 versus `builtins.pathExists`.** The linter cannot currently distinguish "this reference is broken" from "this reference is optional and guarded at eval time", so a _deliberately absent_ sops file (correct, since secrets are never in git until created on the host) reads as a dangling reference forever. That is a linter design gap, not just a missing file. The check should understand the guard (or the declaration format should carry `optional = true` + a `lift`).
4. **Closure-based lexer steps trade a switch for indirection.** `stringLiteral` is now 22 lines and both forms are 10-line closures. That is the right call for two forms; if a third string form ever appears, promote the closure argument to a small `stringForm` table (`open`, `step`, `unclosed`) so the forms become enumerable data instead of three inline closures.
5. **`existing()` is a two-line wrapper around `fs.Stat`.** It earns its name ("rel, and whether it is a directory") and removes the duplicated tail, but if a third caller appears, fold `existingPath` + `existing` into one function and let the caller pass a resolved `rel`.
6. **`advanceThrough(i)` trusts `i`.** `l.advance()` is unchecked (`l.src[l.off]` panics at EOF); both callers bound `i` with `i < len(l.src)`, so the invariant is "i is a valid index" — worth stating in the doc comment rather than leaving it implicit.
7. **The CI red set is being inherited as "known red".** AGENTS.md records the auth class as owner work, but the statix finding (`manual_inherit_from`, one line) is a _local_ defect that makes `nix-check` red independently of the auth problem and is cheap to fix. Two causes under one "red CI" label means neither gets fixed.

---

## f) Next tasks (ranked; deliberately **not** harvested yet)

> **Deliberately not harvested into `TODO_LIST.md` / `docs/todo/*`:** the user's instruction for this session was "write the report, then wait for instructions". Harvesting is a separate queue edit under the intake rules (≤3 new rows/session, close ≥ as many, library rows must not drift), so it needs the owner to pick which of the ~50 survive. Nothing here has been queued.

Repairs for what this session found (highest value first):

| #  | Task                                                                                                                                                                                                                   | Impact   | Effort | Category      |
| -- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------ | ------------- |
| 1  | Make `nix-import-lint` treat a `builtins.pathExists <sopsfile>`-guarded reference as declared-optional, so the trunk check stops failing on a secret that is intentionally absent                                      | Critical | M      | Bug           |
| 2  | Fix `tests/test-llama-vlm-accelerator.nix:21` `manual_inherit_from` (use `inherit (import …) ports`) so `nix-check`'s statix leg can pass again                                                                        | High     | S      | Bug           |
| 3  | Re-run `nix build .#checks.x86_64-linux.nix-import-lint --no-link` after #1 and record the green                                                                                                                       | High     | S      | Verification  |
| 4  | Write the netbird-rpi3 sops file (owner key material) **or** confirm #1 is the intended answer and drop the row                                                                                                        | High     | S      | Decision      |
| 5  | Verify the daemon's commit for the 4 dedup files: all four paths present, message meaningful, amend-forward if heuristic                                                                                               | Medium   | S      | Cleanup       |
| 6  | Run `nix flake check --no-build` to prove the tree evals with the refactor in place                                                                                                                                    | High     | S      | Verification  |
| 7  | `go test -race ./...` in `pkgs/nix-import-lint`                                                                                                                                                                        | Medium   | S      | Testing       |
| 8  | Add unit tests for `stringLiteral`'s two forms (double-quoted unescape, indented `''`-escapes) so the shared loop cannot regress silently                                                                              | Medium   | S      | Testing       |
| 9  | Add a table test that `dirOperand`/`pathBase` reject dynamic paths, absolute paths, above-root escapes and non-`Dotted` paths                                                                                          | Medium   | S      | Testing       |
| 10 | A/B the lint verdict: build the pre-change binary from `HEAD` in a detached worktree, run both over the tree, diff findings                                                                                            | High     | M      | Verification  |
| 11 | Decide the dedup gate: committed baseline + accepted-group count in `checks`, or ad-hoc runs (see question 3)                                                                                                          | Medium   | M      | Quality       |
| 12 | Record the two accepted groups durably in `pkgs/nix-import-lint/README.md` (or the baseline file from #11)                                                                                                             | Medium   | S      | Documentation |
| 13 | Re-run art-dupl at the skill default `-t 5` and record that number too, so both bars are on file                                                                                                                       | Low      | S      | Verification  |
| 14 | Inspect what the 159 "non-actionable" + 21 "filtered suppressed" groups actually are; confirm the filters are ones we want                                                                                             | Low      | M      | Quality       |
| 15 | Add `advanceThrough`'s index-invariant to its doc comment (or a bounds guard)                                                                                                                                          | Low      | S      | Cleanup       |
| 16 | If a third string form ever lands, promote `stringLiteral`'s closure to a `stringForm` table (see e4)                                                                                                                  | Low      | M      | Quality       |
| 17 | Fold `existing` into `existingPath` if a third caller appears (see e5)                                                                                                                                                 | Low      | S      | Cleanup       |
| 18 | Add a `.buildflow.yml` (or delegate to the root one) for `pkgs/nix-import-lint` so gofmt/golangci-lint/vulnix actually cover it                                                                                        | Medium   | M      | Tooling       |
| 19 | Report the bogus `//art-dupl:accept wrapper loops delegate to the shared cloneOccurrence component` comment the HTML template injects into every group header upstream (it names a component that does not exist here) | Low      | S      | Upstream      |
| 20 | Confirm art-dupl's 54-file discovery scope equals the repo's Go surface (are there Go files outside `pkgs/nix-import-lint`?)                                                                                           | Low      | S      | Verification  |

CI / infrastructure items noticed this session (not mine to fix, recorded so they are not re-discovered):

| #  | Task                                                                                                                                         | Impact   | Effort | Category       |
| -- | -------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------ | -------------- |
| 21 | Owner: restore CI auth for private `LarsArtmann/*` inputs (Code-To-CV-Agent and the rest) so the 10+ vm-test jobs can evaluate — plan v6 T02 | Critical | L      | Infrastructure |
| 22 | Split the single "CI is red" label into the auth class and the statix local defect, so progress is measurable per cause                      | High     | S      | Process        |
| 23 | Run one VM test suite locally to prove the suites themselves are green (auth-red vs real-red)                                                | High     | M      | Verification   |
| 24 | Add a CI leg that fails loudly when `nix-import-lint`'s own trunk check is red, so a red linter check cannot hide behind the auth red        | Medium   | M      | Tooling        |

Cleanup / discipline items this session generated:

| #  | Task                                                                                                                                                  | Impact | Effort | Category |
| -- | ----------------------------------------------------------------------------------------------------------------------------------------------------- | ------ | ------ | -------- |
| 25 | Read files with `view` before editing even when a bash `cat` already showed them (the exact slip in d3)                                               | Medium | S      | Process  |
| 26 | Flag foreign dirty files at session start, not at report time (this session flagged 5 late)                                                           | Medium | S      | Process  |
| 27 | Keep dedupe sessions scoped to one subtree and write the bar (`-t N`, tool version) into the report header up front                                   | Low    | S      | Process  |
| 28 | Add `art-dupl` to the "what changed" evidence block of future dedupe commits (group count before/after)                                               | Low    | S      | Cleanup  |
| 29 | Sanity-check fuzz runs for stray tracked corpus files afterwards (`git status`) — done here, zero added, keep doing it                                | Low    | S      | Testing  |
| 30 | Extend the fuzz target with a seed corpus of the two string forms plus `${…}` nesting so the shared loop keeps the same coverage as the two old loops | Medium | M      | Testing  |

Additional candidates, lower priority (brainstorm, ROADMAP-grade):

| #  | Task                                                                                                                                                                           | Impact | Effort | Category      |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------ | ------ | ------------- |
| 31 | Add a lexer property test: `Lex` never panics on arbitrary bytes and the emitted token ranges are non-overlapping and ordered                                                  | Medium | M      | Testing       |
| 32 | Assert `flush()` never leaves a non-empty builder after the emit in `stringLiteral` (cheap invariant test)                                                                     | Low    | S      | Testing       |
| 33 | Add a benchmark for the string-heavy path (before/after the refactor) to prove the closure costs nothing measurable                                                            | Low    | S      | Performance   |
| 34 | Document the string-form contract (`stringLiteral` step semantics) in the package doc block                                                                                    | Low    | S      | Documentation |
| 35 | Consider making `unclosed` a typed problem code (`Problem{Pos, Code, Text}`) so call sites stop passing prose                                                                  | Low    | M      | Quality       |
| 36 | Review `internal/refs` for the same "stat tail" shape in `below()` (it stats and switches on file/dir) — a shared classifier may fit                                           | Low    | S      | Quality       |
| 37 | Grep the repo for other hand-rolled `start := X.pos(); X.advance()` idiom sites — if a fourth appears, a `mark()` helper becomes justified                                     | Low    | S      | Quality       |
| 38 | Keep a running list of accepted-duplication groups for the whole repo so future dedupe sessions do not relitigate them                                                         | Medium | M      | Documentation |
| 39 | Teach `deduplicate-code`'s skill a line about the `-t 1` vs `t=5` bar and where the rationale should live (README vs report) — it currently only says "make acceptance a gate" | Low    | S      | Documentation |
| 40 | Wire the accepted-group count check into the pre-commit hook (only if #11 picks a gate)                                                                                        | Medium | M      | Tooling       |
| 41 | Verify `pkgs/nix-import-lint/reports/coverage.out` is not a stale artifact worth trashing or regenerating                                                                      | Low    | S      | Cleanup       |
| 42 | If art-dupl's HTML template bug (#19) is confirmed upstream, report it with the exact template line                                                                            | Low    | S      | Upstream      |
| 43 | Add the "nix-import-lint trunk check is red" fact to the service/README docs so the next session does not re-derive it                                                         | Low    | S      | Documentation |
| 44 | Re-check the two NIL005 findings after any rpi3 secrets work; they are the only thing standing between the check and green                                                     | Medium | S      | Verification  |
| 45 | Consider whether `three intentional orphans` in the linter summary (399 used / 3 orphans) should be printed with their paths — the summary forced a manual lookup              | Low    | S      | UX            |
| 46 | Add a `--json` finding summary assertion to the fixture tests so future refactors can diff structured output, not just exit codes                                              | Medium | M      | Testing       |
| 47 | Decide whether `internal/selftest`'s 8.2 s suite belongs in the fast `go test ./...` gate or should be tagged/shortened                                                        | Low    | S      | Testing       |
| 48 | Document in AGENTS/CONTRIBUTING that `pkgs/nix-import-lint` is a nested Go module with its own toolchain and no BuildFlow config                                               | Medium | S      | Documentation |
| 49 | Keep dedupe reports' numbers quoting the tool version (`art-dupl v0.9.1-0.20261017225421-93432fd910fb`) — the filters change between versions                                  | Low    | S      | Process       |
| 50 | Re-run this same scan (all Go trees) after the next dependency float, since detector behavior is version-coupled                                                               | Low    | M      | Verification  |

---

## g) Questions I cannot answer myself

1. **`platforms/nixos/secrets/netbird-rpi3.yaml` — create it or teach the linter it may be absent?** The reference is guarded by `builtins.pathExists`, so nothing is broken at eval time; but I have no key material and no way to know whether netbird on the Pi is live intent or a leftover plan. Answering this picks between task #4 (owner creates the sops file) and #1 (NIL005 becomes guard-aware). What I tried: `ls platforms/nixos/secrets/`, `git ls-files`, and reading the module lines 296–310 — all consistent with "referenced, never created".
2. **Do you want the 5 foreign dirty files handled by me?** `docs/agents/storage.md`, `modules/nixos/services/infra-health.nix`, `modules/nixos/services/llama-chat.nix`, `modules/nixos/services/pim-sync.nix`, `scripts/audit-textfile-tmp.sh` are modified by another session (or a background job). I left them untouched per the concurrent-edit rule, which means this session's "green" covers 4 files only. I cannot tell from the tree whether they are finished work awaiting a commit or mid-edit.
3. **Dedup gate: pin it or leave it ad hoc?** The skill prescribes a committed baseline with an accepted-group count; this repo has no such convention and rule 8 blocks inline `accept` comments, so the choice is between a checked-in baseline/README section (#11/#12) and continuing with per-session art-dupl runs whose "clean" verdict lives only in status reports.

---

## Self-review answers (asked explicitly: forgot / better / still improve)

- **Forgot:** `go test -race`; an A/B lint diff of old vs new binary over the real tree (the strongest possible proof of behaviour preservation); reading the pre-existing tests that now cover `existingPath`/`pathBase`; checking `art-dupl`'s suppression config behind the "159 non-actionable" number; flagging the 5 foreign dirty files at session start rather than at report time.
- **Could have done better:** read the two `refs` files with `view` before the first edit instead of a bash `cat` (that slip cost two refused edits, one wrong-file target and a stale diagnostic); state the `-t 1` bar and tool version in the first sentence after the run; and split the `refs` extraction in two steps (decide the helper's home — `sites.go`, where `resolve` lives — before writing it).
- **Could still improve:** build the durable record of accepted groups instead of leaving rationale in a timestamped file; turn the "lint verdict unchanged" claim into a mechanical test (`--json` finding diff in the fixture suite) so the next refactor of this lexer is provable in one command; and get the repo's own `nix-import-lint` check back to green, since a permanently red gate on the very tool we just refactored is the worst possible background for the next change.
