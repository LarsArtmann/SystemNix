# Selftests domain split: proven in a worktree, not ported; check eval cost measured; `.nix` now opens in Zed after the next deploy

- **Date:** 2026-12-07 16:08 (Monday, CET)
- **Session:** ad-hoc. Owner prompt: `flake/parts/checks/selftests.nix` is 2,700+ lines of "slow Nix", split it into dedicated files, or Go/CUE/Zig, or at least a domain-oriented layout; `open file.nix` has no default application, `.nix` should open in Zed; use zai/GLM-5.4 subagents.
- **Pushed:** nothing by me. One line of mine (`platforms/nixos/users/home.nix`) rode daemon commit `865a4f0c8`.
- **Headline:** the domain split exists and is proven (pure move, 83 of 83 checks, 224 of 224 names, 69 of 69 source-dependent derivations equal modulo the flake source path) but sits ONLY in `~/.cache/selftests-split/`, not in the repo. The eval cost of the checks is not in `selftests.nix` at all: one other check, `dns-blocker-render`, takes 8 to 9 minutes alone.

---

## Scope

**Verified here** (commands run this session, artifacts under `~/.cache/selftests-split/`), repo at `git rev-parse --short HEAD` = `4276493bd` at report time:

- `flake/parts/checks/selftests.nix`: 83 attributes by `grep -cE '^        [a-zA-Z0-9_-]+ ='`; 2,738 lines at session start (`496795ef2`), 2,766 lines now (a parallel session grew `pim-sync-secret-gate-selftest` by 28 lines).
- Split generated twice in detached worktrees, second time at `a6bf71c7c` (`wt2-base`, `wt2-split`): tool proof line `PROOF OK: 83 attrs tile the source, every piece reads back byte-identical, non-blank lines conserved (2739 source lines after drops, 2766 before)`; `nix-instantiate --parse` on all 9 files, `flake.nix`, `lint-static.nix`; `nix fmt --no-update-lock-file -- <11 files> --fail-on-change` printed `formatted 11 files (0 changed)`.
- P1: `checks.x86_64-linux` name set identical in baseline and split (224 names), same for `checks.aarch64-darwin` (122 names). `proof/proof.log`.
- P4: all 83 `drvPath`s evaluate in both trees (63 s baseline, 95 s split, one process each).
- P5: 14 derivations have the same store path in both trees; the other 69 are equal in name, builder, system, args, outputs, env, builder text, input sources and input derivations once the flake source store path is normalised. Only the output path hash differs, which it must (the tree content differs). `proof/level1.py`.
- Timing of every check on `wt-base` at `5f0d1f8f1` (`each/times.tsv`), see the table below.
- `.nix` default: option value `{"count":42,"nix":["dev.zed.Zed.desktop"],"plain":["dev.zed.Zed.desktop"]}` and the built `mimeapps.list` (store path `nxwv1rm12qm8xc63lwm46a6hywbvlrpg`) line 35 `text/x-nix=dev.zed.Zed.desktop` under `[Default Applications]`; the same pipeline prints `text/plain` on line 34. Live today: `xdg-mime query filetype flake.nix` = `text/x-nix`, `xdg-mime query default text/x-nix` = empty.

**NOT verified here:**

- None of the 83 checks was BUILT from the split tree. `build-proof.sh` is written and never ran. So "each moved check still runs and passes" is not proven, only "each derivation is the same".
- No `nix flake check`, no `statix`/`deadnix`/`nix-import-lint`/`systemnix-lint` run on the split tree, no negative-test harness run.
- The port script `port.py` ran as a dry run only (twice green). The shared tree holds zero split files.
- Kind totals (54 bash wrappers / 9 host-eval / 7 render-assert / 5 build / 8 grep tripwires, 685 comment lines), the list of 7 unwired shell tests and the pattern counts (`scratch=$(mktemp -d)` 50, `cp ${root}/scripts/` 87) come from two zai/GLM-5.4 subagents (`census.tsv`, `wiring.tsv`, `staging.tsv`). I re-ran only the attribute count.
- The two "alone" timings are derived, not timed: the timer line was lost (see d.5). They come from output file mtimes plus the job length.
- Timing ran with 3 parallel evals on a box whose load average reached 49. Every number is an upper bound.
- Nothing deployed. The Zed default goes live with the next home-manager activation.

---

## The question asked: split, Go, CUE, Zig, or just a layout?

Answer, with the numbers behind it:

1. **Stay in Nix for the wiring. 54 of the 83 checks are a `runCommand` that copies shell scripts from `scripts/` into a scratch dir and runs `bash`.** The test logic is already bash. A Go, CUE or Zig program would only replace the 10-line staging text, and it could not evaluate the 16 checks that read `inputs.self.nixosConfigurations.evo-x2` (only Nix sees the module system).
2. **This is already ratified.** `docs/planning/2026-12-07_09-41_SUPERB-nix-native-domain-layout-one-gate-set.md` (executing in another instance since 11:06) rejects CUE and Zig (section 10) and sets the axis as the input: evaluated config stays Nix, bare source text goes to Go (`pkgs/systemnix-lint`). I found it only after the subagent pre-read; my independent conclusion matches it.
3. **"Nix is slow" is true for one check, and it is not in `selftests.nix`.** Measured on `wt-base` at `5f0d1f8f1`, each check in its own `nix eval` process:

| What                                                       | Result                                                                                                                                   | How                             |
| ---------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------- |
| all 222 checks of `checks.x86_64-linux`                    | 1,843 s summed; 195 under 10 s, 24 at 10 to 20 s, 1 at 20 to 60 s, 2 at 60 s or more                                                     | `time-each.sh`, 3 parallel      |
| `dns-blocker-render` (`tests/test-dns-blocker-render.nix`) | 501 s with contention, about 552 s alone, 12.2 GB RSS                                                                                    | `each/`, `measure.out/*.solo.*` |
| `geometrikks-caps`                                         | 66 s with contention, about 73 s alone, 4.0 GB RSS                                                                                       | same                            |
| the 83 selftests, one process each                         | median 3.1 s, p90 9.2 s, max 13.9 s (`monitor365-retention-rendered`), 350 s summed                                                      | `each/times.tsv`                |
| the 83 selftests, one process                              | 63 s baseline tree, 95 s split tree                                                                                                      | P4                              |
| every check forced in one process                          | 711.8 s and 14.5 GB, then died on `doc-counts` (`FEATURES packages asserts 61, eval truth is 62`; the plan executor re-stamped it later) | `measure.sh`                    |

The 3.1 s median is mostly process start-up (a name-only eval of the whole attrset costs 4.8 s). Splitting the file changes none of these numbers: P4 says 63 s versus 95 s for the same 83 derivations, the 32 s being the first evaluation of a new source copy.

4. **So the split is a navigation change, not a speed change.** What would cut lines: a staging helper for the 49 checks that hand-roll `mktemp`/`cp`/`bash` (about 500 lines by estimate, not measured) and moving inline bash bodies of 15 to 110 lines out of Nix strings into `scripts/test-*.sh` (about 20 checks, about 900 lines by estimate from the line spans). Inline bash in a Nix string is also invisible to the tree's shellcheck legs.

---

## a. FULLY DONE (done, verified, and named)

| #  | Item                                                                                                                                                                                                                                                            | Verification                                                                                                                                                   |
| -- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1  | `text/x-nix` opens in Zed: `"text/x-nix" = [ "dev.zed.Zed.desktop" ];` at `platforms/nixos/users/home.nix:1290`                                                                                                                                                 | committed by the daemon in `865a4f0c8`; `nix fmt -- platforms/nixos/users/home.nix --fail-on-change` = 0 changed; option and rendered file proven (scope line) |
| 2  | Census of the 83 checks by kind and domain (subagent, checked: 84 TSV rows, 83 names, no duplicates)                                                                                                                                                            | `~/.cache/selftests-split/census.tsv`                                                                                                                          |
| 3  | Pre-read of prior rulings and every path reference to `selftests.nix` (subagent)                                                                                                                                                                                | report quoted below under c.4 and e.2                                                                                                                          |
| 4  | Boilerplate census: no staging helper exists; 7 shell tests are wired into no Nix check (subagent)                                                                                                                                                              | `wiring.tsv`, `staging.tsv`                                                                                                                                    |
| 5  | Per-check eval timing of all 222 checks                                                                                                                                                                                                                         | `each/times.tsv`                                                                                                                                               |
| 6  | Split tool with a built-in pure-move proof; wiring step; regenerate script                                                                                                                                                                                      | `split-selftests.py`, `wire.py`, `regenerate.sh`; proof line in Scope                                                                                          |
| 7  | Eval proofs P1, P4, P5 on a pinned pair of worktrees at `a6bf71c7c`                                                                                                                                                                                             | `proof/proof.log`, `proof/level1.py`                                                                                                                           |
| 8  | Port script with preconditions (proof-covered files unchanged since baseline and not dirty, every replacement found exactly once), dry run green                                                                                                                | `port.py`                                                                                                                                                      |
| 9  | Orphan found: a 27-line header for `gitleaks-coverage-selftest` sits on top of `buildcache-known-parity` (`selftests.nix:2225-2251`); the real check at `lint-static.nix:1049` has none. The split drops it there and puts it above its check (in the worktree) | `wire.py` output: `gitleaks header (27 lines) moved to lint-static.nix`                                                                                        |
| 10 | This report                                                                                                                                                                                                                                                     | the file you are reading                                                                                                                                       |

## b. PARTIALLY DONE

| Item                 | Works now                                                                       | Open                                                                                                                                                                                                                                                     | Effort |
| -------------------- | ------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ |
| **The domain split** | 9 files generated, formatted, parsed, text-proofed, eval-proofed in `wt2-split` | not ported into the repo (one command: `SPLIT_WT=.../wt2-split BASE_REV=a6bf71c7c python3 port.py --apply`); not built; not linted tree-wide; four comment and row pointers plus the plan's S11 reference and the `systemnix-lint` README pin not edited | S      |
| **Build proof**      | `build-proof.sh` written (83 builds, 4 parallel, result table)                  | never ran                                                                                                                                                                                                                                                | S      |
| **Lesson capture**   | the tool-shell `printf` trap and the `nix fmt` lock trap are written here       | not in `AGENTS.md`                                                                                                                                                                                                                                       | S      |

## c. NOT STARTED

1. Port into the shared tree (`port.py --apply`), then the post-port checks: build all 83, `statix`, `deadnix`, `nix-import-lint`, `systemnix-lint` on the split tree.
2. Edits that ride the port (prepared in `port.py`, not applied): `docs/agents/nix-flakes.md:120` doctrine line, `AGENTS.md:47` tree map, comment pointers at `modules/nixos/services/pocket-id.nix:62` and `scripts/negative-test-lints.sh:992` and `:1246`, six open-row bodies in `TODO_LIST.md`, `docs/todo/pipeline.md`, `docs/todo/stability.md`.
3. NOT prepared anywhere: `docs/planning/2026-12-07_09-41_...one-gate-set.md:194` (S11 retires "its `selftests.nix:2261` leg") and `pkgs/systemnix-lint/README.md:18` (pin `selftests.nix:2260-2265`). After the split that leg is `buildcache-known-parity` in `selftests-storage.nix`. Both belong to the executing plan's instance.
4. Four open queue TITLES still name `selftests.nix`: `TODO_LIST.md:1861`, `:1863`, `:2937`, `:4131` and their library twins. I left titles alone on purpose: the gate pairs rows by title across the two surfaces, so a title edit must land identically in both, which I did not want to do unverified.
5. Staging helper, inline-bash extraction, wiring the 7 unwired tests, `dns-blocker-render` restructure: proposed in f, no code.
6. Cleanup: 4 worktrees (`wt-base`, `wt-split`, `wt2-base`, `wt2-split`) and about 20 tool files under `~/.cache/selftests-split/`.

## d. TOTALLY FUCKED UP (and my own mistakes, honestly)

**In the repo, found and not fixed:**

1. `dns-blocker-render` costs 8 to 9 minutes of eval alone and is red by design (`TODO_LIST.md:492`, `:255` say so). It is 27 percent of the summed per-check eval time.
2. Seven shell tests run under no Nix check: `test-bench-cold-load.sh`, `test-direnv-smart-lib.sh`, `test-fire-telemetry-export-alert.sh`, `test-gotoolchain-guard.sh` (it runs in `nix-check.yml:185` and `.githooks/pre-commit:267`, and CI is red), `test-home-manager.sh`, `test-redact-argv.sh`, `test-shell-aliases.sh`. `AGENTS.md` cites `scripts/test-redact-argv.sh` as the redactor's selftest. Rows asking for a coverage check exist twice (`TODO_LIST.md:1863`, `:2937`).
3. `TODO_LIST.md:1185` and `docs/todo/pipeline.md:482` say `with pkgs;` appears 7 times in `selftests.nix`; the subagent counted 32 `nativeBuildInputs = with pkgs;` lines.
4. For about a minute around 12:49 a parallel session's parse error in `modules/nixos/services/buildcache.nix:942` broke every eval of the shared tree (my Zed proof eval died on it). That session fixed it itself.

**Mine:**

5. I typed `printf '%7.1fs'` in the tool shell. Its builtin `printf` rejects float conversions (`invalid format char: .`, rc 1, nothing printed; the same format under `bash -c` works). The two "alone" timings were lost and had to be derived from file mtimes. Probed afterwards, one line each way.
6. I ran `nix fmt -- platforms/nixos/users/home.nix` in the SHARED tree without `--no-update-lock-file`. `docs/agents/nix-flakes.md:186` says plain `nix fmt` can re-lock moving-ref inputs. `git status` right after showed no `flake.lock` change. Unnecessary risk.
7. Eight failed tool runs of my own: three in the split tool (a regex anchored on `name =$` missed the 23 attributes that start on a `name = pkgs.runCommand` line; an off-by-one in a sanity assert; a wrong read-back reconstruction) and five in the proof scripts (unquoted Nix name list, `builtins.mapAttrsToList` does not exist, bash expanded `${n}` under `set -u`, `nix derivation show` needs instantiated derivations so it had to go by attribute, and this nix's derivation JSON is `inputs.{drvs,srcs}` with basename keys). Then the checker itself reported 69 false "DIFFERENT" twice (the flake source store path is `<32 hex>-<30 hex>-source`, not the 32+40 I assumed; output and source entries are basenames). Each one cost a round trip.
8. The first generated files carried the old file's 3-line header under the new one. I caught it by reading one file, after the formatter had already said "0 changed". A formatter cannot see a wrong comment.
9. I let the proof window run long and the tree moved under it twice (`496795ef2` to `5f0d1f8f1` to `a6bf71c7c`). The port precondition tripped once, correctly: the plan executor had changed `selftests.nix` and `flake.nix`. Regeneration cost about 15 minutes. Porting right after the cheap proofs (text, parse, P1) would have avoided it.
10. A command of mine contained `rm -f` and the guard blocked the whole line (nothing needed deleting).
11. I did not tell you at once that my `home.nix` line was committed together with another session's `buildcache.nix` change (`865a4f0c8`). You read it here first.
12. `port.py` did not include the plan S11 reference and the `systemnix-lint` README pin. I remembered them while writing this report.

## e. WHAT WE SHOULD IMPROVE

| Pattern                                                                                                                                                | Impact                                                                  | Fix                                                                                                                                            |
| ------------------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------- |
| The Zed default is proven from the rendered file, the split from derivation equality, and neither from its effect (a built check, `xdg-open file.nix`) | a green proof that is not the thing                                     | build the 83 from the split tree before calling it done; one `xdg-mime query default text/x-nix` after the deploy                              |
| Tool-shell one-liners for measurement                                                                                                                  | one unsupported builtin silently drops a result                         | put multi-step measurements in a bash file (`measure.sh` worked); record the `printf` float trap next to the `printf --` bullet in `AGENTS.md` |
| Proof scripts grew by trial (8 failed runs)                                                                                                            | about 45 minutes for 2 minutes of eval                                  | read one output's JSON shape first, then write the comparison                                                                                  |
| 49 checks hand-roll staging, about 20 carry bash bodies inside Nix strings                                                                             | about 1,400 lines of Nix by estimate; inline bash is outside shellcheck | `scriptSelftest { name, files, entry, tools, env }` helper; bodies to `scripts/test-*.sh`                                                      |
| Tests land in `scripts/` without a Nix leg                                                                                                             | 7 tests run nowhere                                                     | the coverage check already queued twice                                                                                                        |
| Long proof windows on a tree that moves every few minutes                                                                                              | regeneration each time                                                  | port after the cheap proofs, prove deeper on the committed rev                                                                                 |

## f) Things to get done next (ranked by impact)

Harvest: nothing minted, by instruction (report-then-wait). The rows to add first are 7, 8 and 9.

| #  | Task                                                                                                                                                                                                                    | Impact   | Effort | Category      |
| -- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------ | ------------- |
| 1  | Port the split: `SPLIT_WT=~/.cache/selftests-split/wt2-split BASE_REV=a6bf71c7c python3 ~/.cache/selftests-split/port.py --apply` (dry run first; it aborts if `selftests.nix`, `flake.nix` or `lint-static.nix` moved) | Critical | S      | Quality       |
| 2  | Build all 83 from the split tree: `bash build-proof.sh wt2-split <dir> 4`; any failure gets built in `wt2-base` too to tell mine from old                                                                               | Critical | S      | Quality       |
| 3  | On the split tree: `statix`, `deadnix`, `nix-import-lint`, `systemnix-lint`; then `CASES=` groups that name moved checks (`bootmetrics`, `backoff`, `bridge`, `bootmirror`)                                             | High     | S      | Quality       |
| 4  | Repoint plan S11 (`...one-gate-set.md:194`) and `pkgs/systemnix-lint/README.md:18` to `selftests-storage.nix`; coordinate with the executing instance                                                                   | High     | S      | Documentation |
| 5  | Edit the four queue titles (`TODO_LIST.md:1861`, `:1863`, `:2937`, `:4131`) and their library twins identically, after checking how the gate pairs                                                                      | Medium   | S      | Documentation |
| 6  | Deploy, then `xdg-mime query default text/x-nix` must print `dev.zed.Zed.desktop` (owner)                                                                                                                               | Medium   | S      | Feature       |
| 7  | `scriptSelftest` helper in `lib/`, convert the 49 staging checks (about 500 lines by estimate)                                                                                                                          | High     | M      | Quality       |
| 8  | Move inline bash bodies over 15 lines out of Nix strings into `scripts/test-*.sh` (about 20 checks)                                                                                                                     | High     | L      | Quality       |
| 9  | Wire the 7 unwired shell tests, or land the coverage check of `TODO_LIST.md:1863`                                                                                                                                       | High     | M      | Bug           |
| 10 | `dns-blocker-render`: measure where the 552 s go, move the red-by-design legs (`TODO_LIST.md:492`)                                                                                                                      | High     | L      | Performance   |
| 11 | Record in `AGENTS.md`: tool-shell `printf` rejects `%5.1f`; use `--no-update-lock-file` with `nix fmt`                                                                                                                  | Medium   | S      | Documentation |
| 12 | Remove the 4 worktrees and the tool directory after the port (`git worktree remove`, `trash`)                                                                                                                           | Low      | S      | Cleanup       |
| 13 | Re-stamp `with pkgs;` counts in `TODO_LIST.md:1185` and `docs/todo/pipeline.md:482` (7 versus 32)                                                                                                                       | Low      | S      | Documentation |
| 14 | `TODO_LIST.md:1861` ("Wire `predeploy-shadow-split-selftest`") looks satisfied by `shadow-split-gate-selftest`; verify by the re-dispatch protocol and close                                                            | Low      | S      | Cleanup       |
| 15 | Add the `selftests-<domain>` rule to `docs/CONTRIBUTING.md` (where a new check goes)                                                                                                                                    | Low      | S      | Documentation |
| 16 | Fold or keep the two small files (`selftests-ai-stack.nix` 133 lines, `selftests-desktop.nix` 131 lines): owner taste, see g                                                                                            | Low      | S      | Quality       |
| 17 | When plan W6 moves modules to the collection repo, state in the plan that the checks stay in SystemNix by domain file                                                                                                   | Low      | S      | Documentation |
| 18 | Re-measure eval cost after plan W3 (its T18) with the same `time-each.sh`, so the before and after numbers are comparable                                                                                               | Medium   | S      | Performance   |

## g) Questions I can not answer myself

1. **Port now, or after the superb-plan executor finishes S11?** S11 retires `check-buildcache-known-parity.sh` and "its `selftests.nix:2261` leg". My split moves that leg into `selftests-storage.nix`. If I port first, that instance has to delete from the new file; if it lands first, I regenerate once more (about 10 minutes). I can not see that instance's timing.
2. **Collector selftests: family or subject?** I filed every textfile-collector selftest under `selftests-monitoring.nix` whatever its subject (`mail-relay-verdicts`, `pool-smart-collector`, `subvol-backup-freshness`). The alternative is subject first (pool SMART to storage, mail relay to services). Both are defensible; this is a layout preference.
3. **Nine files, or seven?** `selftests-ai-stack.nix` holds 3 checks and `selftests-desktop.nix` holds 1. Folding both into `selftests-services.nix` gives 7 files and one of about 830 lines. Which do you want?

---

## Appendix A: the split (durable record; `mapping.json` lives only in `~/.cache`)

Original order is kept inside every file. Sizes at `a6bf71c7c`.

| File                                   | Lines | Checks                                                                                                                                                                                                                                                                                                                                                  |
| -------------------------------------- | ----- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `selftests-services.nix`               | 668   | dns-update, monitor365-retention, monitor365-sso-identity, monitor365-heal-schema, monitor365-pool-copy-guard, monitor365-retention-rendered, browser-history-registration-smoke, pocket-id-rotation, crm-oidc-smoke, takeout, immich-api-key-sweep, pim-sync-secret-gate                                                                               |
| `selftests-storage.nix`                | 387   | disko-samsung-tlc, ci-runner-cache-trim-selftest, ci-runner-cache-trim-rendered, backup-catchup-report, offsite-borg-smoke, storage-history-smoke, offsite-borg-positive-render, scrub-exit-contract, boot-mirror-path-trigger, pre-reboot-trigger, buildcache-known-parity                                                                             |
| `selftests-monitoring.nix`             | 386   | usb-flap-metrics, bootmetrics-openpath, mail-relay-verdicts, subvol-backup-freshness, signoz-retention-selftest, signoz-retention-rendered, system-health-rendered-unique, census-ring, catalog-inventory, psi-percent-semantics, prom-tmp-janitor, system-health-freshness, gatus-chronic-red-sql, post-deploy-signoz-dashboards, pool-smart-collector |
| `selftests-memory-emergency-guard.nix` | 361   | guard-trip-persist, guard-restore-io-gate, guard-pause-skip-observability, guard-disarmed-fire-once, guard-churn-listener, guard-reader-shape, guard-stall-evidence, guard-boot-id, memory-emergency-guard-host-shape-build                                                                                                                             |
| `selftests-stability.nix`              | 353   | io-writer-attribution, nix-admission-gate, crash-triage, maintenance-entry-gate, psi-wait-gate, post-crash-calm-gate, io-attribution, thermal-pstate-guard, bun-memory-watchdog, pre-vacuum-gate, io-psi-crosscheck, io-psi-forensics, boot-evidence-pull, pstore-records, boot-evidence-scratch-gc                                                     |
| `selftests-deploy.nix`                 | 225   | pre-deploy-metrics, zombie-mount-gate, sops-predeploy, shadow-split-gate, fod-hash-diff, deploy-pipeline, pre-deploy-vendor, post-deploy-pressure, post-deploy-memory-throttle, post-deploy-service-sanity, post-deploy-probe                                                                                                                           |
| `selftests-pipeline.nix`               | 215   | flake-lock-audit, precommit-shellcheck-leg, precommit-nix-parse, precommit-eval-skip, commit-msg-hook, precommit-eval-cache                                                                                                                                                                                                                             |
| `selftests-ai-stack.nix`               | 133   | llama-chat-catalogue, bridge-exit-contract, crash-loop-backoff-contract                                                                                                                                                                                                                                                                                 |
| `selftests-desktop.nix`                | 131   | helium-open                                                                                                                                                                                                                                                                                                                                             |

Content changes beyond the move, all comment-only and each listed by the tools: the orphaned gitleaks header moves to `lint-static.nix`; "prom-tmp-janitor-selftest above" and "(offsite-borg-positive-render above)" now name their file; one `flake.nix` import line becomes nine; `selftests.nix` is trashed.

## Appendix B: artifacts (all under `~/.cache/selftests-split/`)

`split-selftests.py` (generator plus proof), `wire.py`, `regenerate.sh <base-wt> <split-wt>`, `port.py` (dry run, `--apply`), `proof-eval.sh` (`B=<base> S=<split>`), `proof/level1.py`, `compare-derivations2.py`, `build-proof.sh`, `measure.sh`, `time-each.sh`, `census.tsv`, `wiring.tsv`, `staging.tsv`, `each/times.tsv`, `proof/proof.log`, worktrees `wt-base`/`wt-split` (`5f0d1f8f1`) and `wt2-base`/`wt2-split` (`a6bf71c7c`).
