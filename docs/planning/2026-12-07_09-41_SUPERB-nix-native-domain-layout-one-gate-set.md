# SUPERB — Nix-Native, Domain-Layered, One Gate Set

- **Date:** 2026-12-07 09:41
- **Created:** 2026-12-07 09:41
- **EXECUTING (instance crush-manager-2026-12-07, 2026-12-07 11:06 CET, HEAD `048606129`):** executing (see AGENTS.md plan-execution tombstone)
- **Status:** `EXECUTING` — W1: **T01 done** (dead gate deleted); **T03 DISPROVED** (both shell gates are the sole implementations, folded into W2); **T02 DISPROVED AS WRITTEN**, re-shaped onto the manifest bridge (§3.1 + §8.11). W2: **T04/T05/T07 done**, T08 and T10 in flight, **T11 partly done** — `checks.systemnix-lint` is now realized by the pre-commit hook and named in CI's build list, because evaluation alone enforces nothing.
- **Scope:** `SystemNix` (fleet side) + `nixos-modules` collection repo (the domain-layout half).
- **Authority:** owner directives this session: "be more Nix-native", "be more domain-oriented including file layout", "should we extract tests into Go / CUE / Zig".
- **Consumes (does not re-plan) open rows:** `docs/todo/services.md:476` (system-health collector seam), `docs/todo/services.md:478` (directory-per-module discovery), `ROADMAP.md:69` (split large modules), `ROADMAP.md:71` (typed module options).
- **Prior decisions honored:** `2026-11-08_06-31_SUPERB-nix-native-modernization-pareto-plan.md` (executed: generate-don't-check, manifest bridge, eval gates, hermeticity), `2026-11-10_05-07_SUPERB-nixos-module-collection-extraction.md` (executing: one collection repo, not per-module repos), `2026-09-23_18-15_dynamic-service-mesh-registry.md` (planned: derive everything from `services.integration`), `2026-10-14_22-08_systemnix-zero-python-pareto-plan.md` (executed: fewer languages, not more).
- **Supersedes:** nothing. **Rejects:** CUE and Zig as test/audit tooling (reasons in §10).

---

## 0. Verdict in four lines

1. **Nix-native:** the two ladders that make a Nix repo native — _derive instead of verify_ and _hermetic derivations instead of eval-time reads_ — are already ratified and mostly shipped. What is left is **typed options** (25 of 135 modules declare an `options` block, so 220 assertions and a dozen audit modules must regex rendered text instead of reading types) and **one findings pass** instead of N audit modules in a 20 GB / 6-7 min fixpoint.
2. **Domain-oriented:** the docs are already domain-shaped (`docs/agents/{storage,stability,monitoring,sso-dns,desktop,secrets,go-ecosystem,integration-registry}.md`); the code is filename-shaped (135 flat service modules). Fix the layout **where the code is heading** — the ratified `nixos-modules` collection repo — and keep `services.*` option names unchanged so the migration is mechanical.
3. **Go / CUE / Zig:** the axis is the **input**, not the language. Eval'd config → stays Nix (milliseconds, and only Nix can see the module system). Bare source text → **Go**, which this repo has already proven with `pkgs/nix-import-lint` (lexer, fixtures, mutation selftests, staged mode, three entry points). CUE buys nothing the submodule types do not already give; Zig buys nothing Go has not already proven here.
4. **The actual prize is not a language swap.** It is that today **one rule is implemented twice and has already drifted** — and that the repo's gate set differs between `nix flake check`, `.githooks/pre-commit` and CI. One gate set with three identical entry points is the 1% move.

---

## 1. Evidence base (measured this session, never estimated)

| Metric                           | Value                                                                                  | How it was measured                                               |
| -------------------------------- | -------------------------------------------------------------------------------------- | ----------------------------------------------------------------- |
| `.nix` files / lines             | 403 / 132,464                                                                          | `wc -l $(git ls-files '*.nix')`                                   |
| Shell in `scripts/`              | 255 files, 60,214 lines                                                                | `git ls-files 'scripts/*'`, `wc -l scripts/*.sh scripts/lib/*.sh` |
| Embedded shell blocks in modules | 204 (`writeShellScript*`)                                                              | `rg -c 'writeShellScript\|writeShellApplication' modules/`        |
| Modules declaring `options`      | **25** of 135 `mkIf` users; 99 `mkEnableOption`                                        | `rg -l '\boptions = '`, `rg -c mkIf/mkEnableOption`               |
| Assertion sites                  | 220                                                                                    | `rg -c assertions` summed                                         |
| `nix flake check` cost           | ~20 GB RSS, 6-7 min                                                                    | `docs/agents/nix-flakes.md:142` (measured 2026-10-12)             |
| Checks tree                      | 8,763 lines across 17 files                                                            | `wc -l flake/parts/checks/*.nix`                                  |
| Shell gate scripts (bucket A)    | **16**, of which only **3** reachable from Nix                                         | subagent census, `flake/parts/checks/*.nix` grep                  |
| Parser-like gates                | 8 (569, 323, 281, 277, 178, 146, 143, 123 lines …)                                     | subagent census                                                   |
| Sources regexed by scripts       | 78 scripts mention `.nix`; 193 mention `.sh`                                           | `rg -l` counts                                                    |
| Registry consumers               | 20+ modules read `services.integration`                                                | `rg -l 'services\.integration'`                                   |
| Registry fan-out surfaces        | 7 (caddy, gatus, tiles, backups, health, signoz-coverage, otel-audit)                  | plan §1 of the mesh-registry doc                                  |
| Biggest modules                  | system-health 3503, `_forgejo-scripts` 2926, configuration 2806, cv 2390, forgejo 2214 | `wc -l`                                                           |

---

## 2. Decisions this plan must not contradict

| Decision                                                                                     | Where                                                    | Status                                                                                |
| -------------------------------------------------------------------------------------------- | -------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| Flat filename auto-discovery, filenames unique across `services/` + `desktop/`, `_` = helper | `AGENTS.md:66`, `docs/agents/integration-registry.md:16` | RATIFIED — superseded only by T25 (directory support), which is an OPEN `[ready]` row |
| `flake/parts/` imported explicitly, never auto-discovered                                    | `docs/agents/nix-flakes.md:113`                          | RATIFIED                                                                              |
| Generate data instead of hardcoding; scripts read `/etc/systemnix/integration-manifest.json` | `2026-11-08` plan, `integration-manifest.nix`            | EXECUTED — extend, never undo                                                         |
| No runtime `nix eval` in scripts                                                             | same plan, gate D1                                       | RATIFIED                                                                              |
| One `nixos-modules` collection repo (not per-module repos), paths not import-applied         | `2026-11-10_05-07` plan                                  | EXECUTING (A1a/A1b landed)                                                            |
| Fewer tooling languages (Python removed)                                                     | `2026-10-14_22-08` plan                                  | EXECUTED — this plan adds Go only where Go already exists                             |
| Registry is the domain model; DNS/dashboard/vHost hand-lists are the known gaps              | `2026-09-23_18-15` mesh-registry plan                    | PLANNED (T22-T24 execute its gap table)                                               |

---

## 3. The Pareto ladder

### 3.1 The 1% that delivers 51%

> Stop maintaining the same rule in two languages, in two places, where one copy is already wrong.

| Slice  | Work                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   | Why it is 51%                                                                                                                                                                                                         |
| ------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **P1** | T01 delete the dead, diverged `scripts/doc-freshness-check.sh`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         | It has **no caller** (verified: only an archived plan names it) and contradicts `doc-counts.nix` (counts `grep -c 'name ='` vs `builtins.length …endpoints`). A dead gate is worse than no gate: it reads as coverage |
| **P1** | ~~T03 retire the shell twins of `lint-static` rules~~ **DISPROVED 2026-12-07** — `audit-textfile-tmp.sh` ↔ `textfile-emission-lint` (`lint-static.nix:466`) and `audit-shell-nullglob.sh` ↔ `module-shape-lint` (`lint-static.nix:221`) are **not** the same rule. The shell gates cover four classes each (tmp: A/A2/B/C; nullglob: A/B FAIL + C/D WARN) and **no Nix check implements any of them**; both are blocking pre-commit legs (`.githooks/pre-commit:90`, `:77`) and CI steps (`nix-check.yml:162`, `:155`). Deleting them would remove real gates. Folded into T04-T12 (W2) as the _reason_ W2 matters                                                                                                                                                                                                                                                                     | The original premise was a grep-level guess. The corrected finding is stronger: two gates enforcing real rules run nowhere under `nix flake check`, which is exactly the W2 case                                      |
| **P1** | ~~T02 single-source the buildcache name list by importing the reap list~~ **DISPROVED AS WRITTEN 2026-12-07** — the two lists are **different concepts**, not duplicates: `buildcacheDirs` (`buildcache.nix:61`, 12 mount-side dirs that `buildcache-init` mkdir/chown/chmod) vs `BUILDCACHE_REAP_CACHE_DIRS` / `_HOME_DIRS` (`reap-names.sh`, a **home-path** inventory). Measured: 5 names overlap, 7 are mount-only, 4 are reap-only — no import direction preserves behaviour. **Corrected shape:** bake `buildcacheDirs` into the existing manifest bridge, derive `KNOWN_CACHE_ENTRIES` (`das-link-recovery-check.sh:56`, the same 12 + 7 benign residents) from the manifest with the documented WARN-skip, prove parity, then retire `check-buildcache-known-parity.sh` — which compares only those two lists, one-directionally, and whose selftest never actually runs in CI | The parity script exists only because the two lists are hand-kept. Remove the hand-keeping, not the concept boundary                                                                                                  |

Effort: ~3 h (unchanged). Outcome after the corrections: **one** dead gate deleted (T01), **one** hand-kept duplicate list retired behind the manifest bridge (T02), and **zero** real gates lost (T03 disproved — its two gates join W2's inventory with their four rule classes each). The original "~250-400 shell lines deleted" assumed T03's deletion; the corrected accounting is ~220 lines (T01 75 + parity script 143) plus two shell gates queued for the Go port.

### 3.2 The 4% that delivers 64%

> One gate set, three identical entry points, written once in a language with unit tests.

| Slice  | Work                                                                                                                                                                                                                                                                                                                                                         | Why it compounds                                                                                                                                                                                                                                                                                                                   |
| ------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **P4** | T04-T12: `pkgs/systemnix-lint` absorbs the 10 remaining parser gates (`check-todo-system` 569 L, `audit-go-deps` 323, `check-doc-links` 281, `audit-serviceconfig-merge` 277, `scan-history-secrets` 178, `check-todo-bulk` 146, `check-buildcache-known-parity` 143, `audit-textfile-tmp` 123, `audit-pin-row-replacement` 114, `audit-shell-nullglob` 108) | Today **13 of 16 gates never run under `nix flake check`** — they live only in pre-commit + CI, and CI is red, so most of them are currently unenforced. One binary wired to all three layers is the only structural fix. It also inherits the proven `nix-import-lint` shape: lexer, fixtures, mutation selftest, `--staged` mode |

Effort: ~10 h. Outcome: ~1,800 lines of grep/awk/sed → one tested binary; the entire `producer | grep -q` / SIGPIPE / mvdan-sh-builtin bug class exits the gate surface; `nix flake check`, pre-commit and CI finally agree.

### 3.3 The 20% that delivers 80%

> Turn text-greps into types, and hand-lists into derivations.

| Slice    | Work                                                                                                                                                                                                                                                                                                                            | Why                                                                                                                                                                       |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **P20a** | T13-T18: eval instead of grep for the three harnesses that slice bash out of `.nix` bodies (`test-psi-percent-semantics.sh:70-82`, `test-prom-tmp-janitor.sh:51`, `test-system-health-freshness.sh:105`), plus **one findings pass** consolidating the source-scanning audit modules, plus a before/after eval-cost measurement | A test that greps source is a test that drifts. The `getContext` → `nix derivation show` trick (`docs/agents/nix-flakes.md:154`) asserts _rendered_ text without building |
| **P20b** | T19-T21: extend `lib/types.nix` `serviceTypes` (port, paths, timeouts, `dependsOn`, `oidcLayer`, `backup`, `healthCheck`), pilot on 3 modules                                                                                                                                                                                   | Typed options are what lets an audit be an assertion instead of a regex over `ExecStart`. `ROADMAP.md:71` asks for exactly this                                           |
| **P20c** | T22-T24: derive DNS subdomains, health-dashboard `remotes`, and the ~8 hand-written vHosts from `services.integration`, then delete the assertions that only compared the two                                                                                                                                                   | Executes the mesh-registry plan's gap table. Each derived list deletes an audit                                                                                           |

Effort: ~15 h. Outcome: the eval surface stops growing per service; new services get their vhost/probe/tile/DNS/backup with zero audit edits.

### 3.4 The other 20%, to reach 100%

| Slice     | Work                                                                                                                        | Note                                                                                                                                               |
| --------- | --------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| Long tail | T25 directory-per-module discovery · T26-T28 god-module splits · T29-T30 `post-deploy-check` → `infra-health` · T31 harvest | Fewer gates per hour, but this is what makes the system maintainable after the waves. Executes existing `[ready]` rows instead of minting new ones |

### 3.5 Rollup

| Workstream                | Tasks        | Effort                              | Cumulative outcome                       |
| ------------------------- | ------------ | ----------------------------------- | ---------------------------------------- |
| W0 Delivery (owner-gated) | T00          | 90 min                              | unblocks verification of everything else |
| W1 Split brains           | T01-T03      | 180 min                             | 51%                                      |
| W2 One gate binary        | T04-T12      | 590 min                             | 64%                                      |
| W3 Eval over grep         | T13-T18      | 340 min                             | 74%                                      |
| W4 Typed options          | T19-T21      | 250 min                             | 79%                                      |
| W5 Derived hand-lists     | T22-T24      | 250 min                             | 80%                                      |
| W6 Layout + god modules   | T25-T28      | 390 min                             | 95%                                      |
| W7 Runtime probes         | T29-T30      | 200 min                             | 98%                                      |
| W8 Bookkeeping            | T31          | 30 min                              | 100%                                     |
| **Total**                 | **32 tasks** | **2,320 min ≈ 38.7 h ≈ 5 sessions** |                                          |

---

## 4. Workstreams

**W0 — Delivery.** CI is red (`nix-check.yml` run 47779008062 failed; last green 2026-07-29). A gate behind a red pipeline is not a gate. Both blockers are owner steps (private-input read-only PAT + deploy keys; the two live keys in history). Nothing else in this plan is _verifiable in CI_ until this lands, so it is ranked first even though no agent can finish it.

**W1 — Split brains.** Three deletions/normalisations, no new code. This is the anti-`Verschlimmbesserung` down payment: after it, adding the Go tool cannot make drift worse, because there is only one implementation to port per rule.

**W2 — One gate binary.** `pkgs/systemnix-lint` (new, sibling to `pkgs/nix-import-lint`) with six rule packages: `todo` (system + bulk), `docs` (links + counts parity), `nixsrc` (serviceconfig-merge, shell-nullglob, textfile-tmp, pin-row), `secrets` (push-protection literals, history scan), `golang` (go-deps), `buildcache` (parity). Reuse `pkgs/nix-import-lint/internal/nixlex` rather than writing a second Nix lexer. Wire with a `--staged` mode (as `nix-import-lint -staged` already does) so pre-commit, flake check and CI share one rule set.

**W3 — Eval over grep.** Two halves: (a) three test harnesses stop slicing bash bodies out of `.nix` and assert on rendered text instead; (b) the source-scanning audit modules collapse into one `services.audit-report` findings attrset with a single gating assertion, keeping the modules that need rendered config (`systemd-shape`, `port-registry`, `mount-gating`, `deploy-restart`) as consumers of that report. Measure before/after with the documented targeted eval.

**W4 — Typed options.** Grow `lib/types.nix` `serviceTypes` into a real per-service contract and pilot it. Do **not** rename the `services.*` namespace (that would be the classic massive refactor with no gate win).

**W5 — Derived hand-lists.** Executes `2026-09-23_18-15_dynamic-service-mesh-registry.md` §gaps: DNS subdomains, dashboard `remotes`, the hand-written vHosts. Each one is "add a field to the registry, delete a list, delete its assertion".

**W6 — Layout + god modules.** T25 makes discovery accept `services/<name>/default.nix` (OPEN `[ready]` row `docs/todo/services.md:478`) by extending the `builtins.readDir` at `flake.nix:1774`; then the biggest files get split **behind seams** (system-health's `extraCollectors`, forgejo's phases, signoz's family directory), never by line count alone. Domain directories land in the `nixos-modules` collection repo, since that is where the modules are moving; SystemNix keeps registry, ports, hosts, deploy gates.

**W7 — Runtime probes.** `scripts/post-deploy-check.sh` is 19 sections of shell probing a live host. `pkgs/infra-health` already exists as a Go probe server. Migrate the five highest-value sections first, keep the shell script as a thin wrapper so the deploy path never loses a check mid-migration.

**W8 — Bookkeeping.** Plan marker, status report, and at most **3** queue rows (the gate's bulk guard fails a staged diff adding more than 50 open rows, and the header rule is "close at least as many rows as you mint").

---

## 5. Table A — coarse tasks (30-100 min), sorted by impact/effort/value

`Impact` = share of the §3 outcome it unlocks. `Value` = owner-facing 1-5. `Effort` in minutes.

| ID  | WS    | Task                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               | Impact     | Effort | Value | Depends on | Done when                                                                                                                    |
| --- | ----- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ---------- | ------ | ----- | ---------- | ---------------------------------------------------------------------------------------------------------------------------- |
| T00 | W0    | Unblock CI: private-input read-only PAT + deploy keys (owner), history-secret purge (owner)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        | blocks all | 90     | 5     | —          | `nix-check.yml` green on master                                                                                              |
| T01 | W1    | **DONE 2026-12-07** — dead `scripts/doc-freshness-check.sh` deleted (`79ede8d09`)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  | 51%        | 30     | 3     | —          | ✅ `rg -n doc-freshness-check` finds docs only; `doc-counts.nix` still wired at `flake.nix:1903`                             |
| T02 | W1    | Single-source the buildcache lists: expose `buildcacheDirs` in the manifest bridge; derive `KNOWN_CACHE_ENTRIES` in `das-link-recovery-check.sh` from it + the 7 benign residents (WARN-skip when absent); prove parity; retire the parity script, its pre-commit leg and its selftest leg                                                                                                                                                                                                                                                                                                                         | 51%        | 90     | 4     | —          | manifest carries `buildcacheDirs`; parity script gone; `bash scripts/das-link-recovery-check.sh --selftest` green without it |
| T03 | W1→W2 | ~~Retire two shell twins~~ **DISPROVED**: they are sole implementations, wired to pre-commit + CI, with no Nix equivalent. Absorbed into T04-T12 as an input, not a deletion                                                                                                                                                                                                                                                                                                                                                                                                                                       | —          | 0      | 5     | T05        | nothing deleted; the two gates appear in T04's inventory with their four rule classes each                                   |
| T04 | W2    | **DONE 2026-12-07** — rule inventory, 10 rows with file:line callers and the negative fixture each rule needs                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      | 64%        | 30     | 3     | —          | ✅ `pkgs/systemnix-lint/README.md` (175 lines)                                                                               |
| T05 | W2    | **DONE 2026-12-07** — module, exit contract (0/1/2), rule registry, staged scoping, `-selftest` harness                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            | 64%        | 60     | 3     | T04        | ✅ `nix build .#systemnix-lint` → `l7zfiaibi50vj7dr89gdvq1man2jmzjd-systemnix-lint-0.1.0`                                    |
| T06 | W2    | Port `check-todo-system.sh` (569 L): title present, real library target, ratchet (`BACKLOG_MAX_OPEN`), `strict`/`--ratchet-down`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   | 64%        | 100    | 5     | T05        | golden-file parity vs the shell on master; `--staged` mode byte-identical verdicts on 3 real commits                         |
| T07 | W2    | **DONE 2026-12-07** — rule `todo-bulk`, 13 test legs, parity proven against the shell on 7 real repositories                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       | 64%        | 30     | 4     | T05        | ✅ shell and binary agree on 0/50/51/override/two×30/ticked/no-git                                                           |
| T08 | W2    | Port `check-doc-links.sh` (relative links + GitHub slugs, fence/inline-code immunity). **Split 2026-12-07:** the `doc-counts` half is NOT a shell gate — it is already an eval check (`flake/parts/checks/doc-counts.nix`); only the link half ports                                                                                                                                                                                                                                                                                                                                                               | 64%        | 60     | 3     | T05        | `--selftest` cases ported; living-docs run matches shell output                                                              |
| T09 | W2    | Port `audit-serviceconfig-merge.sh` using `nix-import-lint/internal/nixlex` (no second lexer)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      | 64%        | 90     | 4     | T05        | finds both witnesses on the 2026-11-29 fix commit; zero false positives on master                                            |
| T10 | W2    | Port the four small source rules (nullglob, textfile-tmp, pin-row pickaxe, push-protection literals) + `scan-history-secrets` + `audit-go-deps`                                                                                                                                                                                                                                                                                                                                                                                                                                                                    | 64%        | 100    | 4     | T09        | each rule has a mutation leg that fails the suite while a comment-only control passes                                        |
| T11 | W2    | Wire one binary to three layers. **Partly DONE 2026-12-07:** `checks.systemnix-lint` exists AND is realized (the hook builds it on eval-relevant commits, CI's build list names it) — evaluation alone enforces nothing. Outstanding: the pre-commit `-staged` replacement and deleting each shell leg only after its rule passes parity                                                                                                                                                                                                                                                                           | 64%        | 60     | 5     | T06-T10    | remaining: a known-bad fixture gives the same verdict from `nix build .#checks…` and from a real pre-commit run              |
| T12 | W2    | Negative-test group `systemnixlint` in `scripts/negative-test-lints.sh` + selftest wiring                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          | 64%        | 60     | 3     | T11        | group green; a deliberately neutered rule fails it                                                                           |
| T13 | W3    | Build the rendered-text assertion helper (`builtins.getContext` → `nix derivation show` → `.structuredAttrs.text`), documented as the house idiom                                                                                                                                                                                                                                                                                                                                                                                                                                                                  | 74%        | 60     | 4     | —          | helper asserts one known `ExecStart` text without building                                                                   |
| T14 | W3    | Convert `test-psi-percent-semantics.sh` to the helper                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              | 74%        | 45     | 3     | T13        | test passes; no `grep`/`awk` over `.nix` remains in it                                                                       |
| T15 | W3    | Convert `test-prom-tmp-janitor.sh`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 | 74%        | 45     | 3     | T13        | as above                                                                                                                     |
| T16 | W3    | Convert `test-system-health-freshness.sh`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          | 74%        | 60     | 3     | T13        | as above; metric names byte-stable                                                                                           |
| T17 | W3    | One findings pass: `services.audit-report` attrset + single gating assertion; the four render-dependent audits become consumers                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    | 74%        | 100    | 5     | T11        | every existing violation still fails; eval cost measured non-increasing                                                      |
| T18 | W3    | Measure eval cost before/after (targeted `drvPath` timing + peak RSS under `systemd-run --scope`)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  | 74%        | 30     | 3     | T17        | a before/after row in the status report, not a claim                                                                         |
| T19 | W4    | Extend `lib/types.nix` `serviceTypes` with the 7 submodules; no consumer changes yet                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               | 79%        | 90     | 5     | T17        | `nix eval .#nixosConfigurations.evo-x2…drvPath` green; types documented                                                      |
| T20 | W4    | Pilot the typed surface on 3 modules (miniflux, ai-meter, geometrikks)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             | 79%        | 100    | 4     | T19        | the 3 modules declare typed options; rendered config unchanged (diff the built unit texts)                                   |
| T21 | W4    | Retire the text-scan exemption for the pilot modules; document the pattern in `docs/agents/integration-registry.md`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                | 79%        | 60     | 4     | T20        | `port-registry-audit` allowlist shrinks by the pilot's rows                                                                  |
| T22 | W5    | Derive DNS subdomains from the registry. **Narrowed 2026-12-07 by measurement:** the file-level single source ALREADY exists — all four consumers (`dns-blocker-config.nix:34`, `rpi3/default.nix:13`, `caddy.nix:536`, `integration.nix:46`) `import ../../../platforms/common/dns-local.nix`. The real gap is that the 52-name list is hand-kept: `integration.nix:582` asserts only registry ⊆ list, so an entry that is NOT registry-backed (an exempt subdomain) is undeclared and invisible. Ask: derive the list from `services.integration` subdomains plus an explicit, justified `exemptSubdomains` list | 80%        | 100    | 5     | T19        | zone render byte-identical on both hosts; list size == registry + exempts, asserted                                          |
| T23 | W5    | Derive health-dashboard `remotes` from the registry                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                | 80%        | 60     | 4     | T22        | dashboard config diff is empty                                                                                               |
| T24 | W5    | Move the ~8 hand-written vHosts in `caddy.nix` into registry entries                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               | 80%        | 90     | 4     | T19        | Caddyfile diff empty; `integration.nix` tile-coverage assertion still green                                                  |
| T25 | W6    | Directory-per-module discovery on `flake.nix:1774` + `nix-import-lint` discovery rule                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              | 95%        | 100    | 4     | T11        | `services/<name>/default.nix` resolves; filename-uniqueness constraint lifted; NIL rules updated in the same commit          |
| T26 | W6    | Split `system-health.nix` (3503 L) behind `extraCollectors`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        | 95%        | 100    | 4     | T25        | metric names byte-stable; `test-system-health-freshness` green                                                               |
| T27 | W6    | Split `_forgejo-scripts.nix` (30 embedded scripts) by phase                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        | 95%        | 90     | 3     | T25        | fixtures-forgejo green                                                                                                       |
| T28 | W6    | Split the signoz family (~3,900 L) into a domain directory                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         | 95%        | 100    | 4     | T25        | dashboards drift check green; no behavioural diff                                                                            |
| T29 | W7    | Map `post-deploy-check.sh` 19 sections → `infra-health` subcommands (design only)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  | 98%        | 100    | 4     | —          | a section→subcommand table                                                                                                   |
| T30 | W7    | Implement the top 5 sections in Go with JSON output; shell keeps the wrapper and the other 14                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      | 98%        | 100    | 4     | T29        | a real deploy prints JSON verdicts from Go for those 5                                                                       |
| T31 | W8    | Harvest ≤3 queue rows, status report, plan marker `done`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           | 100%       | 30     | 3     | all        | `scripts/check-todo-system.sh` green; report filed                                                                           |

---

## 6. Table B — 12-minute steps (every coarse task decomposed)

| Step | Parent | Action (≤ 12 min)                                                                                                           | Done when                                                        |
| ---- | ------ | --------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------- |
| S01  | T00    | List every failing CI job and its first error line                                                                          | 3-line cause list per red workflow                               |
| S02  | T00    | Draft the token/keys checklist for the owner (no values, placeholders only)                                                 | checklist posted in the report                                   |
| S03  | T00    | Re-run one red workflow after the secret lands                                                                              | run green or a new concrete error                                |
| S04  | T01    | **DONE** — `rg -n doc-freshness-check` re-confirmed: docs/history only                                                      | docs-only hits remain                                            |
| S05  | T01    | **DONE** — `trash scripts/doc-freshness-check.sh`                                                                           | file gone                                                        |
| S06  | T01    | **DONE** — nothing referenced it in `check-doc-links` or the pre-commit legs                                                | commit clean                                                     |
| S07  | T02    | **DONE** — 3-way diff of the keepers (mount-side / home-side / KNOWN)                                                       | measured: 5 shared, 7 mount-only, 4 reap-only                    |
| S08  | T02    | Add `buildcacheDirs` to `lib/integration-manifest.nix` + its shape selftest                                                 | manifest fixture green                                           |
| S09  | T02    | Derive `KNOWN_CACHE_ENTRIES` in `das-link-recovery-check.sh` from the manifest, WARN-skip when absent                       | script runs with and without the manifest                        |
| S10  | T02    | Prove parity: identical set with and without the manifest, on the live host                                                 | set diff empty                                                   |
| S11  | T02    | Retire `check-buildcache-known-parity.sh` + its `pre-commit:490` leg + its `selftests.nix:2261` leg in one batch            | pre-commit green, parity script absent, harness green            |
| S12  | T03    | ~~Read both rule pairs and confirm equivalence~~ **DONE 2026-12-07: equivalence refuted.** Recorded in §8.11                | disproof recorded                                                |
| S13  | T03    | Fold both gates into the T04 inventory as rule packages (`nixsrc/textfile-tmp`, `nixsrc/nullglob`) instead of deleting them | 2 inventory rows added                                           |
| S14  | T03    | Confirm the pre-commit + CI legs survive untouched until the Go port reaches parity (guardrail 2)                           | legs still present in `.githooks/pre-commit`                     |
| S15  | T04    | Inventory rows 1-5 (input, severity, exit, fixture)                                                                         | table half-filled                                                |
| S16  | T04    | Inventory rows 6-10                                                                                                         | table complete in `pkgs/systemnix-lint/README.md`                |
| S17  | T05    | `go mod init` + `cmd/` skeleton + `finding` package copied from `nix-import-lint`                                           | builds locally                                                   |
| S18  | T05    | `pkgs/systemnix-lint/default.nix` + `pkgs/default.nix` wiring                                                               | `nix build` green                                                |
| S19  | T06    | Port the row parser (title + library target)                                                                                | parity on 20 fixture rows                                        |
| S20  | T06    | Port the ratchet (`BACKLOG_MAX_OPEN`, `strict`, `--ratchet-down`)                                                           | strict mode fails a fixture                                      |
| S21  | T06    | Port `--staged` mode (`git diff --cached`)                                                                                  | staged verdict == full-tree verdict on 3 commits                 |
| S22  | T06    | Golden-file parity run against `master`                                                                                     | zero diff in verdicts                                            |
| S23  | T07    | Port the >50-open-row rule                                                                                                  | fixture fails as expected                                        |
| S24  | T07    | Port the `TODO_BULK_HARVEST_OK` override                                                                                    | override test passes                                             |
| S25  | T08    | Port relative-link resolution                                                                                               | living-docs run matches shell                                    |
| S26  | T08    | Port GitHub slug + fence/inline-code immunity                                                                               | `--selftest` cases green                                         |
| S27  | T09    | Reuse `nixlex` to extract `serviceConfig` literals                                                                          | witnesses found on the fix commit                                |
| S28  | T09    | Add `//`-on-shared-key detection + `mkMerge` suggestion                                                                     | master run: 0 findings                                           |
| S29  | T10    | Port nullglob rule                                                                                                          | mutation leg red                                                 |
| S30  | T10    | Port textfile-tmp rule                                                                                                      | mutation leg red                                                 |
| S31  | T10    | Port pin-row `git log -G` rule                                                                                              | mutation leg red                                                 |
| S32  | T10    | Port push-protection literal + `scan-history-secrets` rules                                                                 | fixture token template red, real tree green                      |
| S33  | T10    | Port `audit-go-deps` rule                                                                                                   | nightly parity fixture                                           |
| S34  | T11    | Add `checks.systemnix-lint` (`runCommand`)                                                                                  | `nix flake check` runs it                                        |
| S35  | T11    | Replace pre-commit shell legs with `-staged` calls                                                                          | pre-commit on a known-bad fixture fails once, same message class |
| S36  | T11    | Replace CI shell steps                                                                                                      | one workflow re-run                                              |
| S37  | T11    | Delete the superseded shell scripts (pathspec commits)                                                                      | `rg` finds no callers                                            |
| S38  | T12    | Add `CASES=systemnixlint` group                                                                                             | group green                                                      |
| S39  | T12    | Add one mutation leg per rule                                                                                               | neutered rule fails the group                                    |
| S40  | T13    | Write the `getContext` → `derivation show` helper                                                                           | one known text asserted                                          |
| S41  | T13    | Document it in `docs/agents/nix-flakes.md` (already has the trick; add the helper name)                                     | doc edit staged                                                  |
| S42  | T14    | Replace the grep block in `test-psi-percent-semantics.sh`                                                                   | test green, no grep over `.nix`                                  |
| S43  | T15    | Same for `test-prom-tmp-janitor.sh`                                                                                         | test green                                                       |
| S44  | T16    | Same for `test-system-health-freshness.sh`                                                                                  | test green + metric names unchanged                              |
| S45  | T17    | List the audit modules and classify source-scan vs render-dependent                                                         | 2-column table                                                   |
| S46  | T17    | Build `services.audit-report` findings attrset for the source-scan half                                                     | findings render in eval                                          |
| S47  | T17    | Gate via one assertion; delete the redundant modules                                                                        | all injected violations still fail                               |
| S48  | T17    | Fold the four render-dependent audits as consumers of the report                                                            | `nix eval` green both hosts                                      |
| S49  | T18    | Baseline timing + peak RSS                                                                                                  | numbers recorded                                                 |
| S50  | T18    | After numbers + delta row in the status report                                                                              | before/after table                                               |
| S51  | T19    | Draft the 7 submodule types with `apply`/`check` invariants                                                                 | `nix eval` green                                                 |
| S52  | T19    | Add assertion examples in the type descriptions                                                                             | docs rendered                                                    |
| S53  | T20    | Pilot miniflux                                                                                                              | unit text diff empty                                             |
| S54  | T20    | Pilot ai-meter                                                                                                              | unit text diff empty                                             |
| S55  | T20    | Pilot geometrikks                                                                                                           | unit text diff empty                                             |
| S56  | T21    | Shrink `port-registry-audit` allowlist by pilot rows                                                                        | allowlist diff                                                   |
| S57  | T21    | Document the pattern                                                                                                        | `docs/agents/integration-registry.md` section                    |
| S58  | T22    | **DONE** — all four consumers import one file; measured the hand-list vs registry asymmetry instead of a 3-way diff         | finding recorded in the T22 row                                  |
| S59  | T22    | Generate subdomains from the registry in `dns-blocker-config.nix`                                                           | rendered zone byte-identical                                     |
| S60  | T22    | Point `rpi3/default.nix` at the same derivation                                                                             | render identical                                                 |
| S61  | T22    | Delete `dns-local.nix` hand list + its assertion                                                                            | host evals green                                                 |
| S62  | T23    | Derive `remotes`                                                                                                            | dashboard config diff empty                                      |
| S63  | T24    | Convert vHost 1-4                                                                                                           | Caddyfile diff empty                                             |
| S64  | T24    | Convert vHost 5-8                                                                                                           | Caddyfile diff empty                                             |
| S65  | T25    | Extend `readDir` discovery to accept a directory with `default.nix`                                                         | a stub dir resolves as a module                                  |
| S66  | T25    | Update `nix-import-lint` discovery rule + fixtures                                                                          | NIL green                                                        |
| S67  | T25    | Update `AGENTS.md:66` doctrine text                                                                                         | doc staged                                                       |
| S68  | T26    | Extract the collector body behind `extraCollectors` (no metric rename)                                                      | freshness test green                                             |
| S69  | T27    | Split forgejo scripts by phase (sync/oidc/runner/deliver)                                                                   | fixtures-forgejo green                                           |
| S70  | T28    | Create the signoz directory, move files, fix imports                                                                        | eval green                                                       |
| S71  | T28    | Delete the now-empty monolith                                                                                               | dashboards drift check green                                     |
| S72  | T29    | Section→subcommand table (19 rows)                                                                                          | table in the plan's follow-up                                    |
| S73  | T30    | Implement 5 sections as `infra-health` subcommands                                                                          | JSON output verified on a live deploy                            |
| S74  | T30    | Shell wrapper delegates, keeps 14 sections                                                                                  | one deploy green                                                 |
| S75  | T31    | Harvest ≤3 rows (one ask each + `**Source:**`)                                                                              | gate green                                                       |
| S76  | T31    | Status report + marker `done`                                                                                               | report filed, marker flipped                                     |

---

## 7. Execution graph

```mermaid
flowchart TD
  subgraph W0["W0 Delivery — owner gated"]
    T00["T00 CI green<br/>PAT + keys + history purge"]
  end

  subgraph W1["W1 Split brains — 3h, 51%"]
    T01["T01 delete dead<br/>doc-freshness-check"]
    T03["T03 retire shell twins<br/>of lint-static rules"]
    T02["T02 one buildcache<br/>name list"]
  end

  subgraph W2["W2 One gate binary — 10h, 64%"]
    T04["T04 rule inventory"]
    T05["T05 scaffold<br/>systemnix-lint"]
    T06["T06 todo-system"]
    T07["T07 todo-bulk"]
    T08["T08 doc links + counts"]
    T09["T09 serviceconfig-merge"]
    T10["T10 four small rules"]
    T11["T11 wire 3 layers"]
    T12["T12 negative group"]
  end

  subgraph W3["W3 Eval over grep — 5.7h, 74%"]
    T13["T13 rendered-text helper"]
    T14["T14 psi harness"]
    T15["T15 tmp-janitor harness"]
    T16["T16 freshness harness"]
    T17["T17 one findings pass"]
    T18["T18 measure cost"]
  end

  subgraph W4["W4 Typed options — 4.2h, 79%"]
    T19["T19 serviceTypes submodules"]
    T20["T20 pilot 3 modules"]
    T21["T21 retire text scan"]
  end

  subgraph W5["W5 Derived hand lists — 4.2h, 80%"]
    T22["T22 DNS from registry"]
    T23["T23 dashboard remotes"]
    T24["T24 vHosts from registry"]
  end

  subgraph W6["W6 Layout + god modules — 6.5h, 95%"]
    T25["T25 dir-per-module discovery"]
    T26["T26 system-health seam"]
    T27["T27 forgejo split"]
    T28["T28 signoz split"]
  end

  subgraph W7["W7 Runtime probes — 3.3h, 98%"]
    T29["T29 section map"]
    T30["T30 top 5 in Go"]
  end

  T31["T31 harvest + report + marker"]

  T00 -.-> T11
  T01 --> T02
  T01 --> T03
  T04 --> T05
  T05 --> T06
  T05 --> T08
  T05 --> T09
  T09 --> T10
  T06 --> T07
  T06 --> T11
  T07 --> T11
  T08 --> T11
  T10 --> T11
  T03 --> T12
  T11 --> T12
  T11 --> T17
  T11 --> T25
  T13 --> T14
  T13 --> T15
  T13 --> T16
  T17 --> T18
  T17 --> T19
  T19 --> T20
  T20 --> T21
  T19 --> T22
  T19 --> T24
  T22 --> T23
  T25 --> T26
  T25 --> T27
  T25 --> T28
  T29 --> T30
  T12 --> T31
  T18 --> T31
  T21 --> T31
  T23 --> T31
  T24 --> T31
  T26 --> T31
  T27 --> T31
  T28 --> T31
  T30 --> T31

  classDef critical fill:#2b2b2b,stroke:#e0b000,stroke-width:2px,color:#fff
  class T01,T03,T05,T11,T19,T22,T25,T31 critical
```

Critical path: `T01 → T03 → T05 → T06 → T11 → T17 → T19 → T22 → T25 → T28 → T31`.

---

## 8. Anti-`Verschlimmbesserung` guardrails

These are not optional; each one exists because breaking it already cost this repo real downtime.

1. **Frozen worktree for anything eval-forced.** `flake.nix`, `lib/*-audit.nix` and any parse-critical file is edited in `git worktree add --detach ~/.cache/<topic>/wt HEAD`, with `nix-instantiate --parse` in the SAME tool batch as the edit, and the batch must restore from a pre-edit copy and exit non-zero on failure. A parse error there is a fleet-wide eval outage.
2. **Never delete before the replacement is proven.** ADR-style sequencing: land the new source → verify parity (`diff` the rendered artifact) → only then remove the old one. Applies to every "retire" step in W1/W2 (shell leg ↔ Go rule) and W5.
3. **Parity or nothing.** A rule ported from shell to Go must produce byte-identical verdicts on the same input before the shell copy is deleted (S22). "Looks right" is not parity.
4. **Mutation legs, not happy paths.** Every new rule needs one leg that fails when the rule is neutered, plus a comment-only control that passes. `nix-import-lint` already sets this standard.
5. **One batch per neuter/restore cycle.** Keep negative-test mutations atomic in a single shell command; a half-restored rule in the shared tree breaks every parallel session's pre-commit.
6. **Pathspec commits only.** `git commit -m … -- <paths>` when the index is shared with the auto-commit daemon. Never `git add .`.
7. **`trash`, never `rm`.** Deletions in W1 are the only destructive edits in the plan; `trash` keeps them recoverable for a day.
8. **No TODO minting.** At most 3 rows per session; close at least as many as you mint; the >50-row bulk guard fails the commit. Harvest at T31, not per task.
9. **Measure, do not estimate.** Every "faster" claim (T18, T11) needs the command and the numbers in the report.
10. **Prove the delivering layer.** For W2/W3: prove the gate by its _effect_ (a known-bad fixture refused), not by "the file exists" — the 2026-11 lesson was that a gate can be inert for weeks while reading as green.
11. **A premise is a claim and must be proved before it is executed (live lesson, 2026-12-07).** The first execution pass proved T03's founding premise false before any deletion: `audit-textfile-tmp.sh` and `audit-shell-nullglob.sh` are **not** twins of `textfile-emission-lint` / `module-shape-lint`. They enforce disjoint rule sets, nothing in Nix covers those rules, and both are blocking pre-commit legs plus CI steps. "Retire the duplicate" was in fact "delete the only implementation of two real gates". Rule: every task whose title contains _retire/delete/consolidate_ must first print the two implementations side by side, and a task whose premise fails is **closed as disproved with the evidence**, never executed leniently to keep the schedule. Second instance, same pass: T02 assumed `buildcacheDirs` and the reap list were duplicates of one concept; they are a mount-side provisioning list and a home-path inventory whose membership differs on 11 of 16 names, so the import direction the plan prescribed would have silently changed behaviour.

---

## 9. Owner-gated blockers

| Blocker                                                                              | Why it cannot be done by an agent                                                             | Unblocks                  |
| ------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------- | ------------------------- |
| Read-only PAT + deploy keys for private inputs (`~/.config/systemnix/*`, CI secrets) | Credentials live with the owner; no agent-held value may be written to a command line or repo | All CI verification (T00) |
| Purge of the two live keys in history                                                | Rewriting public history is an owner act with downstream consequences                         | `secret-history-scan.yml` |
| Final call on retiring any gate                                                      | Removing a gate is a policy decision even when the rule is duplicated                         | T03, T11's deletions      |

---

## 10. Non-goals (explicitly rejected)

| Rejected                                       | Why                                                                                                                                                                                                                                                                                                                                                                                          |
| ---------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **CUE for tests or the domain model**          | The model already lives in Nix submodules + 220 assertions; CUE cannot read `nix eval`, so it would be a second source of truth (split brain). It is defensible only if CUE _generates_ the registry JSON — that inverts the ratified model for no gate that does not already exist. Revisit only if `integration-manifest.json` becomes a cross-repo contract for `nixos-modules` consumers |
| **Zig for any gate**                           | Zero ecosystem gain (needs JSON/YAML/TOML/glob/regex), a new toolchain in a repo that just finished deleting Python, while `buildGoModule` + `vendorHash` + `nix-import-lint` are already proven in-tree. The speed premise is false: these gates scan a few MB; Go finishes in under a second. The slowness is the fixpoint, which no language swap fixes                                   |
| **Moving eval tests to Go**                    | They run in milliseconds and catch option-system bugs Go cannot see. Translating them would be pure loss                                                                                                                                                                                                                                                                                     |
| **Renaming the `services.*` option namespace** | Massive churn, zero gate win. Directories and flake-parts grouping give the layout benefit with a mechanical, reversible migration                                                                                                                                                                                                                                                           |
| **A per-module repo split**                    | Already ruled out by the ratification; one collection repo                                                                                                                                                                                                                                                                                                                                   |
| **A third build system** (Makefile/justfile)   | Standing rule: flakes own build and task automation                                                                                                                                                                                                                                                                                                                                          |

---

## 11. Bookkeeping

- **Plan marker:** before the first edit of T01, run `scripts/plan-marker.sh docs/planning/2026-12-07_09-41_SUPERB-nix-native-domain-layout-one-gate-set.md start "<session note>"` and commit the marker immediately (the twin-executor lesson).
- **Queue:** this plan deliberately mints **no** `TODO_LIST.md` rows now. At T31 harvest at most 3, one ask each, each with a `**Source:**` pointer to this file, and mirror every one into its domain library under `docs/todo/`.
- **Status report:** at T31, file `docs/status/<ts>_…-status.md` with the measured deltas (gate count, lines deleted, eval cost before/after) and self-harvest its own follow-ups.

---

## 12. Definition of done

- [ ] `nix flake check --no-build` green; targeted evo-x2 **and** rpi3 evals green for anything touching `platforms/common/`
- [ ] `nix run .#pre-deploy-check` green including §11 FOD realisation and §19 sops gate
- [ ] one gate set: the same known-bad fixture is refused by `nix flake check`, a real pre-commit run, and CI
- [ ] shell gate lines deleted > shell gate lines added; zero rule implemented twice
- [ ] every retired audit has an equivalent assertion or finding, proven by a mutation leg
- [ ] `docs/todo/services.md:476,478` and `ROADMAP.md:69,71` rows closed with evidence
- [ ] domains exist as directories in the collection repo; `services.*` option names unchanged
- [ ] before/after eval cost recorded; not worse
- [ ] CI green (T00) — otherwise the plan is "executed, unverified"
