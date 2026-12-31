# Eval Warnings (nvtop / jetbrains.idea / system) — All Pasted Warnings Fixed, Three Alias Sources Found and Bypassed

**Scope line — what this report VERIFIED and how:** every "fixed" claim below is backed by a command run in this session: full toplevel evals of evo-x2, broadwell and kaby from a detached worktree at base rev + fixes (`nix eval --raw .#nixosConfigurations.<h>.config.system.build.toplevel.drvPath`, rc=0 for all three), a warning census grepping the captured stderr for all three pasted patterns (0/0/0 on all three hosts), a throwing-nixpkgs probe (`--override-input nixpkgs` onto a copy with `aliases.nix`'s alias patched to `builtins.throw`) proving the full evo-x2 eval performs ZERO `pkgs.system` alias reads, and unit-identity asserts (health-dashboard still serves `health-hub-2da114a`, quotaboard user unit still serves our stamped `quotaboard-0.1.3` — zero behavior change). Evidence logs are kept under `~/.cache/nix-warnings-fix/`. **NOT verified:** the darwin config (aarch64) was never evaluated this session; no main-tree evo-x2 eval was run (the shared tree carried another session's mid-edit churn through most of the session; `modules/nixos/desktop/niri-config.nix` — their file, not mine — was committed parse-broken at several transient HEADs and parses-ok at report-time HEAD); nothing was deployed and no reboot checks ran; the red CI workflows named in AGENTS.md were not re-probed. **Report pinned to `git rev-parse --short HEAD` = `96d18f325` (2026-12-16 19:50 CET).**

---

## Session narrative (short)

User pasted six evaluation-warning lines (four distinct: `'system' has been renamed…` ×1, `nvtopPackages.amd` ×2, `jetbrains.idea` ×2). Grep found the in-tree sites; replacements verified against the pinned nixpkgs rev (`c5553051…`: `intellij-idea-2026.3.0.1`, `nvtop-3.4.0`) before editing. The easy two vanished immediately; the `system` alias turned out to have **three** sources, two of them in upstream wrapper modules, and locating them took the bulk of the session (bisect over 669 rendered unit texts + a throwing-nixpkgs trace). Two fixes collided with a parallel session's live churn (their `niri-config.nix` refactor, parse-broken at transient HEADs); the final proof therefore ran in a detached worktree per the clean-worktree doctrine.

---

## a) FULLY DONE

1. **`nvtopPackages.amd` → `pkgs.nvtop`** — `platforms/nixos/hardware/amd-gpu.nix:59`. Verified on pinned nixpkgs first (`nvtop-3.4.0` supports all GPU families). Committed by the daemon.
2. **`jetbrains.idea` → `pkgs.intellij-idea`** — `platforms/common/packages/base.nix:334`. Verified alias-identical (`intellij-idea-2026.3.0.1` both sides) before editing. Committed.
3. **`knowledge-graph.nix:45`: `${pkgs.system}` → `${pkgs.stdenv.hostPlatform.system}`** — the one live in-tree alias read. Committed.
4. **`health-dashboard.nix`: upstream wrapper bypassed** — `inputs.go-health-dashboard.nixosModules.default` (inner module + one line reading `self.packages.${pkgs.system}.default`) replaced by a direct import of `(inputs.go-health-dashboard + "/nix/nixos-module.nix")`; our package assignment restored to plain `lib.mkDefault` (now the only definition). Committed.
5. **`quickshell.nix`: quotaboard HM wrapper bypassed** — `quotaboard.homeModules.quotaboard` (inner `module.nix` + one line reading `self.packages.${pkgs.system}.quotaboard`) replaced by `(quotaboard + "/module.nix")`. Committed.
6. **All three hosts eval clean** — evo-x2, broadwell, kaby: rc=0, zero occurrences of any pasted warning pattern in captured stderr (`final-*.log`).
7. **Zero-alias-read proof** — throwing-nixpkgs full-toplevel probe exits 0 (`throw-final.log`): the deprecated alias is never read anywhere in the evo-x2 eval any more.
8. **Zero-behavior-change asserted, not assumed** — health-dashboard ExecStart = `health-hub-2da114a` (same store path as before the fix; upstream's `default` aliases the same drv), quotaboard user unit = our stamped `quotaboard-0.1.3` (mkForce was already the winner; only the alias read was removed).
9. **Defensive pin in `amd-npu.nix:103`** — `hardware.amd-npu.firmwarePackage` pinned to `nix-amd-npu.packages.${hostPlatform.system}.amdxdna-firmware` (same drv the upstream `or`-fallback resolves; on kernel ≥ 7.0 the firmware never enters the closure, so this is warning-prevention for a future out-of-tree-kernel path, not a behavior change).
10. **Lesson recorded** — docs/agents/nix-flakes.md "Hunting eval warnings to their source": the module system evaluates EVERY definition of a package option (priority losers included); wrapper modules carrying `pkgs.system` lines must be bypassed via inner-module imports; the throwing-nixpkgs trace method; per-unit text bisection; drvPath diffs are not zero-change proofs (`etc.drv` embeds the flake source path).
11. **Cleanup** — scratch worktree removed, patched nixpkgs copy trashed, evidence logs kept under `~/.cache/nix-warnings-fix/`.

## b) PARTIALLY DONE

1. **The amd-npu pin's first version carried a FALSE comment** ("emits the renamed warning on every evo-x2 eval") — disproven minutes later (the firmware default is never forced on kernel 7.0+); corrected in place, but for its lifetime the tree contained an unverified claim written as evidence. Own-goal against the commit-message evidence rule.
2. **The real cure for both wrapper modules is upstream, not local** — go-health-dashboard and quotaboard are LarsArtmann repos; the one-line fixes (`stdenv.hostPlatform.system`) upstream would let every consumer drop the bypass. Done locally, not upstreamed.
3. **The wrapper-pattern sweep is incomplete** — the 648-input grep found four MORE upstream reads that are currently harmless only because their surface is never forced (cv's `nix/packages.nix:388` typst via `legacyPackages.${pkgs.system}`; crm's devShell lines 327–328; vision-review-agent overlay lines 335–336; an unverified projects-management-automation prefetch). They are latent fires, not fixed.
4. **Main-tree evo-x2 eval** — all proofs ran in the worktree; the main tree is parse-clean at HEAD but a settle-state eval on the shared tree was not re-run.
5. **§f harvest** — deliberately NOT harvested into TODO_LIST.md / domain libraries (see §f preamble): intake control allows ≤ 3 new rows and "close as many as you mint" (minted 0), and the list below is a brainstorm, not dispatch-ready rows.

## c) NOT STARTED

1. Upstream one-line fixes in `go-health-dashboard` and `quotaboard` (the sanctioned owner-repo cure), then float + simplify the local imports back if desired.
2. A fleet sweep of ALL LarsArtmann input flake sources for `pkgs.system`/`stdenv.system` reads in shipped modules (the two found today guarantee more exist — cv, crm, vision-review-agent candidates already identified).
3. Darwin config eval (aarch64) — never run this session; base.nix's linuxUtilities path is `optionals isLinux`-guarded so it should not fire there, but that is reasoning, not proof.
4. Any deploy — none attempted; the fixes ride the next regular deploy.
5. The pre-existing non-pasted warnings still on every evo-x2 eval: `services.pipewire.jack.enable` deprecation; catalog ghost-entries list; stray-unit-audit; llama-vlm soak reminder. Not mine to guess at scope; untouched.
6. TODO_LIST.md / domain-library rows for the wrapper-pattern findings (see b.5).

## d) TOTALLY FUCKED UP (brutal self-review — what I got wrong)

1. **Missed the house instrument for the entire hunt.** `NIX_ABORT_ON_WARN=1 nix eval --show-trace` — documented in the very section (docs/agents/nix-flakes.md "Hunting eval warnings to their source", 2026-10-04) I later appended to — would have named the read site in ONE eval. Instead I spent: a convoluted all-inputs sweep (with two bugs), a 9-eval/6-minute unit binary search, and only then reinvented the same trace via a patched nixpkgs copy. The throw-patch ended up strictly stronger for this case (it surfaces reads that a warn-abort also would have), but it was reached the slow way.
2. **Two wrong root-cause theories, each shipped as an edit before being disproven.** Theory 1: knowledge-graph (fixed correctly, but the warning persisted — I had not verified WHICH source fired). Theory 2: nix-amd-npu's `firmwarePackage` default — I pinned it, the warning persisted, and the first pin comment asserted the false causal claim. I wrote edits ahead of proof; the correct order (trace first, edit last) was only adopted after the second miss.
3. **False alarm on the drv change.** When the toplevel drvPath moved after the firmware pin I read it as semantic breakage; it was `etc.drv` embedding the flake source store path — ANY tree edit shifts it. Cost a reference-diff detour and produced a wrong intermediate conclusion ("the pin changed the closure") that never made it into any file but cost real time.
4. **Eval-raced a foreign session twice.** My first evo-x2 evals ran in the shared tree while the other session was mid-refactor on `niri-config.nix`; I consumed two of their transient parse-broken states (one even committed parse-broken by the daemon) as MY eval failures before switching to the detached-worktree doctrine. The clean-worktree discipline should have been invoked at the FIRST foreign-state collision, not the third.
5. **First input sweep was silently truncated and noisy.** The store-path list was cut by `head -200` of ~648 inputs (I attributed 26 hits as "all" from less than a third of the corpus), and the first grep pattern lacked word boundaries (`pkgs\.system` matching `pkgs.systemd` noise). Both bugs manufactured false confidence; the redo found the real candidate set.
6. **Small fumbles, honestly listed:** one shell command with an unbalanced quote (parse error, wasted call); one command line that shipped a broken Python snippet inside a pipeline; a `git restore` on my own worktree scratch that tripped the destructive-git hook (edit-based sync instead); one edit rejected for skipping read-first; the scoped `nix eval` on `config.systemd.services` with `deepSeq` over whole derivations stack-overflowed and had to be redone per-unit-text.
7. **Did I lie?** No deliberate falsehood; but the amd-npu comment (d.2) was an unverified claim published into the tree for minutes, and my interim narration to the user said "the warning still fires even with the fix" when at that moment the fix was upstream-mooted (bypass pending) — corrected within the same session, but the interim state of the tree was misleading for a stretch.

## e) WHAT WE SHOULD IMPROVE

1. **Default to the trace, not the hunt:** first move for any eval warning is `NIX_ABORT_ON_WARN=1 nix eval --show-trace`; only fall back to bisects when the warn fires too early to isolate.
2. **Clean-worktree FIRST on this shared tree:** any multi-eval proof starts at `git worktree add --detach <dir> <rev>` the moment foreign churn is visible (this session proved the churn is the norm, not the exception).
3. **Sweeps must print their corpus size and never truncate silently** — `head -N` on a candidate list is the same trap as `head -N` on journal output (2026-11-14 rule); a sweep report that doesn't state "scanned N of N" is unusable.
4. **Proof before pin, comment after proof:** a defensive pin is fine, but its comment must cite the run that showed the failure mode (and the condition under which it fires), or it becomes a future session's false premise.
5. **drvPath equality is a derivations-identity proof only between IDENTICAL trees** — source-embedding (`etc.drv`) makes it useless as a before/after semantic check across edits; compare rendered artifacts (unit text, ExecStart) instead.
6. **Upstream-first for owner-repo defects:** the local bypass fixes OUR eval but leaves the trap armed for every other consumer of those wrappers; the fix belongs upstream, with the float.

## f) NEXT (up to 50 — brainstorm, ordered by impact; deliberately NOT harvested into the queue per intake control: ≤ 3 new rows per session, close-as-many-as-minted, and most of these are advisory, not dispatch-ready)

**From this session, highest impact:**

1. Fix `pkgs.system` → `pkgs.stdenv.hostPlatform.system` upstream in `go-health-dashboard` (`flake.nixosModules.default` line), push, float; then optionally drop the inner-module bypass in health-dashboard.nix.
2. Same for `quotaboard` (`homeModules.quotaboard` wrapper line), push, float; drop `(quotaboard + "/module.nix")` bypass if the wrapper becomes clean.
3. Fleet sweep: grep every LarsArtmann input's shipped modules for `pkgs.system`/`stdenv.system` reads and fix upstream — known candidates from today's sweep: cv (`nix/packages.nix:388`, fires when cv's package is ever forced), crm (`flake.nix:327-328`, devShell), vision-review-agent (`flake.nix:335-336`, overlay), projects-management-automation (unprefetched, unverified).
4. Consider an eval-time or CI guard that fails on `pkgs.system` alias reads in any imported upstream module source (the module-system-forces-all-defs behavior makes any wrapper line a fleet-wide warning source).
5. Verify the parallel session's `niri-config.nix` landed green at a settle state (parses-ok at `96d18f325`; a full main-tree eval after their session ends is the real check) — their polkit user-unit flip still needs its first post-deploy battery.
6. `services.pipewire.jack.enable` deprecation warning (every evo-x2 eval) — migrate to the `pw-jack` wrapper or drop, per nixpkgs guidance.
7. Catalog ghost-entries warning (29 subdomains, every evo-x2 eval) — either register them or `noDashboardTile`/opt them out; the list is printed in every eval log today.
8. Stray-unit-audit warning (`systemd.services entries nothing ever starts`) — name the units and wire or remove them.
9. llama-vlm soak reminder (in every evo-x2 eval) — run `scripts/llama-rag-soak.sh` for the current llama-vlm flip if not already soaked post-deploy.
10. Add a negative test / check for wrapper-import bypasses: if someone re-imports `nixosModules.default`/`homeModules.quotaboard` wrappers, the alias warning returns silently — a grep-guard on our module imports would pin the pattern.

**Docs / knowledge:**
11. Record the "module system evaluates every definition of a package option" mechanism in docs/DOMAIN_LANGUAGE.md if a domain term is coined for wrapper-bypass imports.
12. Cross-check other repos that import the same wrappers (KeyHolderAI, CV, browser-history — per go-aichat/consumer lists) for the identical warning class.
13. Update the CHANGELOG entry for the eval-warning fixes once they deploy (deploy is the record, per repo convention).
14. Annotate the two older comments in `systems/evo-x2.nix:84-87` and `configuration.nix:2742` that describe the bank-sync/index `pkgs.system` pin pattern with a pointer to the new "wrapper bypass" lesson (same class, different remedy: option pin works only when the upstream read is an OPTION DEFAULT, not a sibling DEFINITION).
15. Fold the throwing-nixpkgs one-eval trace method into `scripts/` as a tiny helper (patch + override + eval) so the next hunt is one command.

**Verification debt from this session:**
16. Main-tree evo-x2 toplevel eval at a quiescent moment (worktree proof covers the derivations; the shared tree adds the other session's concurrent state).
17. Darwin (aarch64) eval of the darwinConfigurations output — base.nix touched; `optionals isLinux` guards it in reasoning only.
18. rpi3-dns eval — never run this session (aarch64; niri-config/health-dashboard/quotaboard/amd-npu are not in its config, but unproven).
19. `nix flake check --no-build` full walk after the next settle (last full walks were 17–25 min; pre-commit will run the scoped leg on next commit).
20. Confirm kaby/broadwell HM sets do not import the quotaboard/go-health-dashboard wrappers (they eval clean today; the import sites are evo-x2 desktop files — one grep would make it a fact instead of an inference).

**Known-state items surfaced while reading this session (not researched, just noted):**
21. The other session's `niri-config.nix` polkit user-unit flip: verify the unit actually starts on the next deploy (a drop-in/user-unit class error was their transient state; final form untested on hardware).
22. Their transient parse-broken HEADs were daemon-committed — consider whether the auto-commit daemon should refuse commits of files that fail `nix-instantiate --parse` (today it shipped a broken tree twice within minutes).
23. `nixpkgs` rev in flake.lock is `c5553051…`/nixos-unstable `a349d4b` per evals — the next lock wave re-prices the three replaced aliases; `pkgs.intellij-idea`/`pkgs.nvtop` are current attrs, low risk.
24. AGENTS.md still carries ~300 `qlc` lines naming the Lexar root disk (mislabel corrected 2026-12-10 in main docs only).
25. Five CI workflows still red per AGENTS.md (auth/fetch of private inputs = owner PAT step; two live keys in history = T01) — re-probe with `scripts/session-start-probe.sh` before quoting any of them as gates.
26. `hermes-bump.yml` fix-in-tree still deploy-pending per AGENTS.md state note.
27. TODO gate's open-row ratchet and bulk-guard state — run `scripts/backlog-flow.sh` before the next queue mint.
28. The `docs/todo/pipeline.md` row on `producer | grep -q` pipefail races (106 pipes) — this session's bisect driver used `grep -c` on captured files, but repo scripts may still carry the pattern.
29. `scripts/negative-test-lints.sh` groups for the two new bypasses would harden the pattern (see #10) — the `niximportlint`/`authlayer` group shape is the template.
30. Pre-deploy §11 will re-enumerate the FOD set at next deploy — the knowledge-graph dotgen attr path change does not touch FODs, but the routine gate runs anyway.

**Smaller polish from today's session:**
31. `platforms/nixos/hardware/amd-gpu.nix` comment could name that `pkgs.nvtop` covers all GPU families (why the rename happened) — one line.
32. `platforms/common/packages/base.nix` — check whether `intellij-idea-ultimate` was ever intended (the old alias `jetbrains.idea` was Community; the loss of `.idea-ultimate` naming is cosmetic but worth one look).
33. The `larsartmann-inputs.txt`/`paths.txt` generation snippets under `~/.cache/nix-warnings-fix/` could become a `scripts/list-input-sources.sh` if the fleet sweep (#3) happens.
34. `docs/status/README.md` — this report joins the live set; count moves up one (archive cadence per docs-gates: 15 reports / 21 days).
35. `knowledge-graph` dotgen default still says "locked knowledge-graph input" in defaultText — unchanged by my edit, fine, but the `defaultText` and the real default drifted in FORM (callPackage vs literal) — cosmetic literalExpression mismatch, zero effect.
36. Consider `lib.literalExpression` for the health-dashboard/quotaboard package `defaultText`s so `nix flake show` doesn't render raw input paths (cosmetic).
37. The two host-module args (`nix-amd-npu`, `quotaboard`) are now used in module bodies (`firmwarePackage`, `+ "/module.nix"`) — confirm `specialArgs` wiring for kaby/broadwell won't miss them if those hosts ever import these files (they don't today).
38. `overlays/linux.nix:227` uses `prev.stdenv.hostPlatform.system` — already correct; a repo-wide grep confirms no `stdenv.system` left in-tree (re-run after next lock wave).
39. The unused `csvagent`-adjacent inputs (cv's typst line) — if cv's package grows a typst dependency later, the warning returns; the upstream fix (#3) is the durable cure.
40. `README`/`docs/research` — no changes needed from this session; the report is the record.

## g) Questions I cannot answer myself (max 3)

1. **Upstream cure, yes or no?** The two wrapper modules (go-health-dashboard `nixosModules.default`, quotaboard `homeModules.quotaboard`) are one-line fixes upstream (`stdenv.hostPlatform.system`). Do you want me to fix both upstream + push + float in a follow-up session (and optionally revert the local inner-module imports back to the wrappers), or keep the local bypasses as the permanent shape and leave upstream as-is?
2. **Guard or goodwill?** The wrapper-pattern hazard (any upstream package-option definition reading `pkgs.system` fires fleet-wide warnings regardless of our priorities) will recur with the next consumer. Should I build a standing guard — an eval-time check that scans imported LarsArtmann input sources for the alias read and fails `nix flake check` — or is fix-upstream-only acceptable, accepting the odd silent warning until a consumer notices?
3. **Scope of the remaining eval warnings:** the evo-x2 eval still carries four pre-existing warnings I deliberately left (pipewire-jack deprecation, catalog ghost-entries ×29 subdomains, stray-unit-audit, llama-vlm soak reminder). Are the catalog ghost entries and stray-unit-audit known/deliberate (queued elsewhere), or should they be swept in a follow-up session — and if so, which one first?

---

_Report ends. Waiting for instructions._
