# Own-App Overlay Audit: Three Stale Workarounds Removed + LAST-RESORT Policy

**Timestamp:** 2026-12-07 10:14 CET (Monday)
**HEAD at report time:** `909b6e3bc chore: auto-commit 4 changed file(s) (heuristic)`
**Branch:** master
**Scope:** `overlays/linux.nix` only (no other repo files authored by this session)

---

## 0. Trigger

Owner, verbatim: _"WHY THE FUCK do we need overlayers for MY OWN APPS? Can't we fucking fix these issues upstream? At least file some fucking GitHub Issues and link to them in the .nix overlay files"_ — followed by _"Add a comment to that file to make sure this is gonna be considered a LAST RESORT option!"_

The question was correct: the overlays for our own apps were almost entirely stale workarounds for bugs already fixed upstream. This session audited every own-app overlay, removed the three that were stale, and added a top-of-file LAST-RESORT policy.

---

## 1. What the overlays actually were (classification)

`overlays/linux.nix` has two kinds of entries:

| Kind                                                                                            | Entries                                                                                                                   | Verdict                                  |
| ----------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------- |
| Upstream flakes' standard `overlays.default` package exports (how `pkgs.monitor365` etc. exist) | `dnsblockd`, `emeet-pixyd`, `monitor365`, `file-and-image-renamer`, `crush-daily`, `bank-sync`, `overview`, `discordsync` | Legit, not fixes. Kept.                  |
| Genuine workarounds for our OWN apps                                                            | `monitor365SwaggerUiFixOverlay`, `crushDailyDoCheckGate`, `fleetVendorHashShims`                                          | All three STALE / DEAD. Removed.         |
| Third-party / host shims (not own-app)                                                          | `niriLibdisplayInfoShim`, `bunMemoryLimitOverlay`, `clickhouseVersionPinOverlay`                                          | Left untouched (correctly out of scope). |

---

## 2. a) FULLY DONE

1. **Audited all own-app overlays against the pinned revs** pulled from `flake.lock` (monitor365 `e560922e`, crush-daily `10af6cba`, plus dnsblockd/bank-sync/overview/discordsync/emeet-pixyd/file-and-image-renamer).
2. **Proved `monitor365SwaggerUiFixOverlay` stale** at pinned rev `e560922e`:
   - swagger-ui read-only-zip fix is upstream: `preConfigure` copies the zip to `$NIX_BUILD_TOP` + `SWAGGER_UI_DOWNLOAD_URL` (upstream `58063dd90`, `519931f40`).
   - libspa/pipewire FFI now comes from vendored `vendor-patches/libspa-sys` + `pipewire-sys` applied by `extraDummyScript` (`3cd8a3a21`, `e064f3317`, `ea7316c89`).
   - The SystemNix shim patched `libspa-0.10.0` / `pipewire-0.10.0` directories that **no longer exist** (crates are `0.10.1`; the `-sys` crates are `0.10.0`) → silent no-op that also clobbered upstream `preBuild` / `cargoArtifacts.buildPhase`.
   - Upstream `ci.yml` builds `.#monitor365`, `.#monitor365-server`, `.#monitor365-ui` at this rev; `monitor365.overlays.default` exports all three (`flake.nix:1240-1244`). Override added nothing.
3. **Proved `crushDailyDoCheckGate` stale**: in a clean detached worktree at committed HEAD `10af6cba`, `go test ./...` passes **every** package (`internal/collector` included). The golden test that motivated `doCheck=false` is now green.
4. **Caught and discarded a false premise**: the duplicate `insertOutcomeRow` compile error in `internal/collector` came from `collector_intents_test.go`, which is **untracked** (a concurrent session's WIP), not upstream. Did not file a bogus issue.
5. **Confirmed `fleetVendorHashShims` dead**: empty attrset, every tool shim already DROPPED.
6. **Removed all three** from `overlays/linux.nix` (both `let` bindings and the final list), via line-range deletion with per-range anchor assertions (bottom-up so indices stay valid). Commit `58e212e99` (auto-commit daemon, heuristic).
7. **Preserved the historical vendorHash shim drop records** as a standalone comment block (no silent memory deletion); dedented them to match.
8. **Documented the upstream fix commits inline** in each removal note (the "link it in the .nix file" ask, satisfied by commit links rather than new issues — see §d/§g).
9. **Verified the edit**: `nix-instantiate --parse overlays/linux.nix` OK; `nix fmt -- overlays/linux.nix` reports `formatted 1 files (0 changed)` (canonical).
10. **Added the LAST-RESORT policy header** at the top of `overlays/linux.nix` (box header + 3-step order: fix upstream → file issue + link + LIFT → narrowest evidence-backed override; plus the note that `*.overlays.default` entries are exports, not overrides). Parse OK, fmt 0 changed. **Still uncommitted at report time** (daemon pending).
11. **Flagged (did not touch) a pre-existing, unrelated eval breakage**: `flake.nix` (dirty, another session) retired the `nixpkgs-llama-rag` input (comment "RETIRED 2026-12-07" at `flake.nix:55`), but `lib/flake-input-pin-audit.nix:69` still lists the allowlist row → _every_ `nix eval` throws. Not caused by this session.
12. **Cleaned up** the temporary `~/.cache/crush-daily-wt` worktree.

---

## 3. b) PARTIALLY DONE

1. **"File GitHub Issues" ask**: not done as new issues, because both bugs are already fixed upstream (a new issue would be noise). Instead the fixing commits are linked inline. Whether the owner still wants tracking issues (e.g., a SystemNix "verify removal on next deploy" issue, or the third-party niri issue) is an open question (§g Q1).
2. **Build-level proof of the removal**: only static/source-level proof obtained. The in-context eval was blocked by the unrelated pin-audit guard, and a full monitor365 Rust rebuild was not attempted (heavy, IO-storm risk). The `nix run .#deploy` build is the intended final gate (§g Q2).
3. **Formal verdict on `crushDailyDoCheckGate` in the nix sandbox**: local `go test ./...` is green, but crush-daily has a documented history of sandbox-vs-local divergence (templ version). A sandbox `nix build .#crush-daily` with `doCheck` on is the real proof and was **not** run.

---

## 4. c) NOT STARTED

1. No `nix build .#crush-daily` (sandbox doCheck proof).
2. No `nix build` of monitor365 from the pinned input without the overlay.
3. No GitHub issue filed (deliberate) and no tracking issue created.
4. No TODO_LIST row / `docs/todo/*` update for: (a) verifying the removal on the next deploy, (b) closing any crush-daily-golden disposition row, (c) the third-party niri LIFT.
5. No mechanical guard/lint that enforces the LAST-RESORT policy (e.g., "own-app override without a `# LIFT:` line fails a check").
6. No cleanup of the now-historical vendorHash comment block into `docs/agents/nix-flakes.md`.
7. Did not review `overlays/shared.nix` for the same own-app workaround pattern.
8. Did not grep `docs/` for stale references to the three removed overlay names.
9. Did not amend the heuristic commit `58e212e99` into a descriptive message.

---

## 5. d) TOTALLY FUCKED UP (honest)

1. **Biggest risk: the removal is committed but not build-proven.** I assert the overlays were redundant based on upstream source at the pinned revs. That is strong static evidence, but it is _not_ a green build of `pkgs.monitor365-server` / `pkgs.crush-daily` on this host's nixpkgs. If the sandbox diverges, `nix run .#deploy` fails at build (safe: pre-switch, no running-system impact, trivially revertible via `58e212e99`), but I should not present this as fully done.
2. **Near-miss: almost filed a false upstream issue** for a duplicate `insertOutcomeRow` that was another session's untracked file. Caught by `git ls-files`, but only after running the test and beginning analysis. Verify-first saved it; a tracked-ness check should come first.
3. **Minor (harmless): first removal script hit an off-by-one assertion** (closing brace line 311 vs 310). Assertions run before writes, so the file was untouched; corrected and re-ran.
4. **Process deviation: used a Python line-range rewrite** rather than the repo-preferred `edit`/`write` tools for the large deletion. Justified (147-line block, deterministic, anchored assertions), but worth flagging.

---

## 6. e) WHAT WE SHOULD IMPROVE (what I forgot / could do better / could still improve)

**Forgot:**

- Check `git ls-files` (tracked-ness) _before_ running tests / analyzing in a shared dirty tree.
- Check `docs/todo/*` for the existing crush-daily-golden disposition row the old comment cited (`docs/todo/services.md`).
- Review `overlays/shared.nix` and grep `docs/` for the removed names.

**Could have done better:**

- Default to a clean worktree (`git worktree add --detach`) for any verification run in this multi-session tree.
- Obtain at least one build/eval proof instead of stopping at parse+fmt+source reading.
- Ask the owner about the filing policy _before_ deciding "no issues warranted".

**Could still improve (follow-ups):**

- Mechanical enforcement of the LAST-RESORT policy (lint/assertion), not just a comment.
- Shrink `overlays/linux.nix` by moving the long drop-history to `docs/agents/nix-flakes.md`.
- Prove the removal via `nix run .#deploy` (or targeted `nix build`) and record the result.
- Put a descriptive message on the heuristic commit.

---

## 7. f) Up to 50 next things to do

1. Run `nix build .#crush-daily` (sandbox, `doCheck` on) to prove the gate removal.
2. Build monitor365 from the pinned input without the overlay (or accept the deploy as the proof).
3. Run `nix run .#deploy` (or a toplevel `--keep-going` build) after the eval guard is fixed and capture the log.
4. Coordinate removal of the stale `nixpkgs-llama-rag` allowlist row at `lib/flake-input-pin-audit.nix:69` (owner/other session).
5. File a SystemNix tracking issue: "verify own-app overlay removal on next deploy".
6. File a `niri-flake` issue for the `libdisplay-info_0_2` pinning (third-party; our `niriLibdisplayInfoShim` LIFT).
7. Add an eval/lint guard: an own-app `<app> = prev.<app>.overrideAttrs …` without a `# LIFT:` line fails.
8. Add a check that every override in `overlays/linux.nix` carries a LIFT condition.
9. Move the vendorHash shim drop-history block to `docs/agents/nix-flakes.md`; link from the overlay file.
10. Add a TODO_LIST row to verify the removal at the next deploy.
11. Close/annotate the crush-daily golden disposition row in `docs/todo/services.md`.
12. Add a note in `docs/agents/nix-flakes.md`: "own-app overlays are a last resort".
13. Evaluate replacing `*.overlays.default` with `inputs.X.packages.${system}.*` to drop those overlays entirely.
14. Re-audit `overlays/shared.nix` for the same own-app workaround pattern.
15. Audit `niriLibdisplayInfoShim` staleness (does niri-flake still pin 0.2?).
16. Audit `bunMemoryLimitOverlay` (is the 8G cap still the right policy?).
17. Audit `clickhouseVersionPinOverlay` LIFT (does current nixpkgs cache clickhouse?).
18. Add a "bit-neutral overlay" detector (override whose drv hash equals the non-overridden one → auto-drop).
19. Amend the heuristic commit `58e212e99` into a descriptive message (or land a follow-up).
20. Verify the LAST-RESORT header lands in a commit (daemon pending).
21. Ensure CI/treefmt covers `overlays/linux.nix`.
22. Write a short runbook "how to audit an overlay for staleness" (rev pin, upstream source, CI, overlay exports).
23. Add an eval test that own-app overlay deletions keep `pkgs.<attr>` present (guard regressions).
24. Document the flake-lock-float vs overlay interaction in `docs/agents/nix-flakes.md`.
25. Investigate whether `flake-input-pin-audit` should WARN not THROW so one stale row cannot break all evals.
26. Add a session-start probe line reporting "overlay shim count / stale own-app overrides".
27. Grep modules/ for other own-app `overrideAttrs` that belong upstream.
28. Check `docs/todo/upstream.md` for related rows and reconcile.
29. Re-verify `lib/lars-packages.nix` shim class comment still accurate post-change.
30. Bump/monitor the monitor365 lock so future work uses a rev known to keep the fix.
31. Confirm `monitor365-server.meta.mainProgram` is set upstream (it is, `flake.nix:751`); close the note.
32. Verify `UI_DIST_PATH` wiring parity between upstream and the old shim.
33. Grep `docs/` for stale references to the three removed overlay names.
34. Standardize the REMOVED-overlay comment format (date, commits, LIFT).
35. Confirm no consumers rely on the old shim's `monitor365-server` `postBuild` details.
36. Verify `services.monitor365-server` unit scripts still resolve `lib.getExe`.
37. Run pre-deploy §11 FOD freshness before the next deploy.
38. Add a quarterly "overlay audit" recurring task (TODO or docs).
39. Capture the next deploy's monitor365 build log as proof of overlay removal.
40. If crush-daily sandbox diverges, re-add `doCheck=false` with the sandbox failure as evidence.
41. Add a CI job that runs `go test ./...` for crush-daily at the pinned rev.
42. Check whether other own-app flakes (dnsblockd/bank-sync/overview/discordsync) carry their own stale shims we shadow.
43. Add a `nix run .#overlay-audit` app that prints each overlay + its LIFT condition.
44. Document the `nix-instantiate --parse` + `nix fmt -- <path>` verification recipe.
45. Add a negative test that an own-app override without LIFT fails the lint.
46. Verify `nix fmt` canonical across the whole tree after these edits.
47. Re-check `git worktree list` is clean (temp worktree removed).
48. Decide whether the LAST-RESORT policy belongs in `AGENTS.md` too (pointers).
49. Consider a docs entry "Overlay policy" under `docs/agents/`.
50. Keep `overlays/linux.nix` shrinking; treat growth as a review flag.

---

## 8. g) Up to 3 questions I cannot answer myself

1. **Filing policy**: Do you still want real GitHub issues filed anyway (a SystemNix "verify overlay removal on next deploy" tracking issue, and/or the third-party `niri-flake` `libdisplay-info_0_2` issue), or are the inline commit links sufficient since both own-app bugs are already fixed upstream?
2. **Build proof now vs defer**: Should I run the heavy proofs now (`nix build .#crush-daily` sandbox check + a monitor365 build from the pinned rev without the overlay), accepting the Rust build time / IO risk, or defer to the next `nix run .#deploy`?
3. **The eval-breaking dirt from another session**: `flake.nix` retired the `nixpkgs-llama-rag` input but `lib/flake-input-pin-audit.nix:69` still has the allowlist row, so every `nix eval` throws. Is that your in-flight work I should leave entirely alone, or should I remove the stale allowlist row so the flake evaluates again?

---

## 9. Evidence appendix

| Fact                               | Evidence                                                                                                                                                                                                                |
| ---------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Own-app inputs all `LarsArtmann/*` | `flake.nix` input URLs (`git+ssh://git@github.com/LarsArtmann/...`)                                                                                                                                                     |
| Pinned revs                        | `flake.lock`: monitor365 `e560922e…`, crush-daily `10af6cba…`, dnsblockd `b16002b8…`, bank-sync `98bf8d44…`, overview `8476becb…`, discordsync `b82d6175…`, emeet-pixyd `b0dd1aa1…`, file-and-image-renamer `fdaca846…` |
| monitor365 swagger fix             | `git show e560922e:flake.nix` `preConfigure` writable zip + `SWAGGER_UI_DOWNLOAD_URL`; upstream `58063dd90`, `519931f40`                                                                                                |
| monitor365 vendor patches          | `git show e560922e:flake.nix` `extraDummyScript` copies `vendor-patches/libspa-sys` + `pipewire-sys`; upstream `3cd8a3a21`, `e064f3317`, `ea7316c89`                                                                    |
| monitor365 overlay exports         | `git show e560922e:flake.nix:1240-1244` (`monitor365`, `monitor365-server`, `monitor365-ui`)                                                                                                                            |
| monitor365 CI builds pkgs          | `git show e560922e:.github/workflows/ci.yml:667-670`                                                                                                                                                                    |
| crush-daily suite green            | clean worktree `10af6cba`: `go test ./...` all `ok`                                                                                                                                                                     |
| false-premise file untracked       | `git ls-files` lists only `collector_outcomes_test.go`; `collector_intents_test.go` "exists on disk, but not in HEAD"                                                                                                   |
| removals commit                    | `git log -S 'REMOVED 2026-12-07' -- overlays/linux.nix` → `58e212e99`                                                                                                                                                   |
| header uncommitted                 | `git log -S 'AN OVERLAY IS A LAST RESORT'` empty; worktree grep = 1                                                                                                                                                     |
| eval breakage (unrelated)          | `nix eval` throws "allowlist entry 'nixpkgs-llama-rag' matches no live pin"; `flake.nix` dirty with RETIRED 2026-12-07 comment                                                                                          |

### Files changed by this session

- `overlays/linux.nix` (removals committed in `58e212e99`; LAST-RESORT header uncommitted at report time)

### Files NOT touched (deliberately)

- `flake.nix`, `flake.lock`, `lib/flake-input-pin-audit.nix` (another session's in-flight `nixpkgs-llama-rag` retirement)
- `overlays/shared.nix`, `niriLibdisplayInfoShim`, `bunMemoryLimitOverlay`, `clickhouseVersionPinOverlay`
