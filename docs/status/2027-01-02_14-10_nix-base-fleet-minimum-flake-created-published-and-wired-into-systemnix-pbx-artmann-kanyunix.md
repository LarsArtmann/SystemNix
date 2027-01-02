# 2027-01-02 14:10 — nix-base fleet minimum flake created, published, and wired into SystemNix, pbx-artmann and KanyuNix

Session scope: build a reusable minimum-install Nix project (`nix-base`), publish it on Forgejo with a GitHub mirror, and reuse it from SystemNix, pbx-artmann and KanyuNix. No deploy was run. No research outside this work.

## Outcome at a glance

- **New repo:** `/home/lars/projects/nix-base` — public on `forgejo.home.lan/lars/nix-base`, push-mirrored to `github:LarsArtmann/nix-base` (verified: push to Forgejo reached GitHub in 8 s, `sync_on_commit` + 8 h fallback).
- **Package set:** core list on all supported systems + Linux-only diagnostics + opt-in GUI bundle (ghostty Linux-only at the pinned nixpkgs; helium on both platforms).
- **Wiring:** SystemNix (evo-x2, darwin, rpi3-dns, kaby, broadwell), pbx-artmann (`pbx` + `pbx-aarch64`), KanyuNix (Home Manager on the MacBook) all import it and evaluate.
- **Verification:** nix-base native + all-systems checks green; SystemNix five toplevel `drvPath` evals plus darwin pass in a clean worktree; pbx x86/aarch64 toplevel + package evals pass; KanyuNix `nix flake check --all-systems --no-build` passes.

---

## a) FULLY DONE

1. **Created `nix-base` flake** at `/home/lars/projects/nix-base` with `flake.nix`, `flake.lock`, `lib/packages.nix`, `modules/{shared,nixos,darwin,home-manager}`, `tests/checks.nix`, `README.md`, `AGENTS.md`, `LICENSE` (MIT), `.gitignore`, `.editorconfig`, `dprint.json`, `.envrc`, `.forgejo/workflows/check.yml`.
2. **Module surface unified** across three consumers through one option block (`modules/shared/options.nix`): `nix-base.enable`, `nix-base.gui.enable`, `nix-base.gui.helium`, `nix-base.extraPackages`; platform wrappers are thin (`environment.systemPackages` for NixOS/darwin, `home.packages` for HM).
3. **Package inventory finalized with the owner** (matrix asked via the native question tool):
   - Core: git, curl, wget, rsync, jq, ripgrep, unzip, zip, file, bat, gtar, gzip, xz, zstd, bzip2, nano, tree, yazi, btop, htop, fastfetch, smartmontools, pciutils, usbutils, bind.dnsutils (dig/nslookup/host), mtr, tcpdump, openssh, gnupg, openssl, age, sops, fish, zsh, starship, fzf, zoxide, direnv, go.
   - Linux-only (verified unavailable on aarch64-darwin at the pin): iotop-c, lm_sensors, traceroute, iputils.
   - GUI bundle: helium (Linux + macOS via `github:schembriaiden/helium-browser-nix-flake`), ghostty (Linux only — no aarch64-darwin build in nixpkgs).
4. **Platform filtering proven by evaluation** (`drvPath` probe against all three systems) instead of guessing from `meta.platforms`; noted that `yazi.meta.platforms` is empty in nixpkgs yet evaluates on darwin.
5. **`nix-base` checks all green:**
   - `nix flake check --all-systems --no-build`: all checks passed.
   - `nix flake check` (native x86_64-linux): 11 checks built/ran, all passed, including `package-bundle` verifying binaries in the built bundle and `nixos-gui-linux` proving ghostty + helium appear only with `gui.enable`.
   - `nix fmt -- --fail-on-change`: clean; `statix check`: clean.
6. **Publishing completed:**
   - Forgejo repo created native-first via SSH push-to-create (`forgejo@forgejo.home.lan:lars/nix-base.git`), then made public with `PATCH /api/v1/repos/lars/nix-base {"private":false}`; description set.
   - GitHub public twin created with `gh repo create LarsArtmann/nix-base --public --source . --remote github --push`.
   - Forgejo push mirror attached through the API (`sync_on_commit=true`, `interval=8h0m0s`) and **verified end-to-end**: a commit pushed only to Forgejo (`16ef6dc`, README publishing section) appeared on GitHub within 8 seconds.
   - CI moved to `.forgejo/workflows/check.yml` (runs-on `native`, no GitHub-only install actions) so the repo-scoped push-mirror PAT never hits the missing-`workflow`-scope freeze; `.github/` removed.
7. **SystemNix input + lock added** (`flake.nix` input `nix-base`, follows for nixpkgs, flake-parts, treefmt-nix, home-manager, helium, nix-darwin). Lock generated in a detached worktree and applied as a patch to the main tree, not by `cp` over a tracked file.
8. **SystemNix hosts wired:**
   - evo-x2 (`platforms/nixos/system/configuration.nix`): module imported, `enable = true`, `gui.enable = true`, `gui.helium = false` (SystemNix owns its wrapped helium).
   - darwin (`platforms/darwin/default.nix`): module imported, same flags.
   - rpi3-dns (`platforms/nixos/rpi3/default.nix`): module imported, core enabled, explicit `btop`/`dig`/`tree` removed from its package list.
   - kaby (`systems/kaby-modules.nix`): module imported, core enabled, GUI follows `config.kaby.desktop.enable`; overlapping packages removed from `platforms/nixos/kaby/default.nix`.
   - broadwell (`systems/broadwell-modules.nix`): module imported, core + GUI on the `system` profile (`gui.helium = false` because the desktop builds its own helium); overlapping packages removed from `platforms/nixos/broadwell/default.nix`.
9. **SystemNix dedupe pass** on `platforms/common/packages/base.nix`: removed git, fish, curl, wget, tree, ripgrep, bat, jq, gnupg, openssh, sops, age, btop, fastfetch, unzip, zip, go (go_1_27 replaced by `pkgs.go`, 1.27.5 on the root pin) — with comments naming nix-base as the source. Kept non-overlapping tools (glow, bottom, fd, eza, trash-cli, gitleaks, pre-commit, ssh-to-age, just, etc.).
10. **SystemNix canonical mirror bookkeeping:** added `"nix-base"` to `forgejo.canonicalRepos` in `platforms/nixos/system/configuration.nix` so phase 5 keeps the push mirror attached idempotently after deploys.
11. **pbx-artmann wired:** input `nix-base` added with `telephony/nixpkgs`, `telephony/flake-parts`, `telephony/treefmt-nix` follows; lock updated via detached worktree; `flake/nixos.nix` inherits it, adds `nix-base.nixosModules.default` and `nix-base.enable = true` (headless: no GUI); `hosts/pbx/default.nix`'s `environment.systemPackages = [ pkgs.tree ]` removed. Both `pbx` and `pbx-aarch64` toplevel `drvPath` evaluate.
12. **KanyuNix wired:** input `nix-base` added with follows (nixpkgs, nix-darwin, home-manager, flake-parts, treefmt-nix); lock updated via detached worktree; `hosts/kanyu.nix` imports `inputs.nix-base.homeManagerModules.default`; `modules/home/default.nix` sets `nix-base = { enable = true; gui.enable = true; }`. Evaluation shows 43 packages including helium, no ghostty/iotop-c/lm_sensors/traceroute/iputils; `nix flake check --all-systems --no-build` passes with zero duplicate package names.
13. **Docs touched:** SystemNix `AGENTS.md` architecture note, pbx-artmann `AGENTS.md` critical-constraints bullet, KanyuNix `AGENTS.md` overview line, nix-base `README.md` (usage, options, publishing, Forgejo primary/GitHub mirror) and `AGENTS.md`.
14. **Formatting verified** on all changed files: nix-base `nix fmt -- --fail-on-change`; SystemNix targeted pinned `nix fmt -- <9 files> --fail-on-change` in the eval worktree (0 changed); pbx-artmann pinned `nix fmt -- flake.nix flake/nixos.nix hosts/pbx/default.nix --fail-on-change` (0 changed); KanyuNix `nix run nixpkgs#nixfmt -- --check` clean + statix clean.
15. **Clean-eval worktree discipline used** because the shared SystemNix tree churned mid-eval: first evo-x2 eval died with `contents have changed`; re-ran all hosts from a detached worktree at HEAD with only our diff applied, and all passed (rpi3-dns, kaby, broadwell, darwin, evo-x2).

---

## b) PARTIALLY DONE

1. **Locks are on older `nix-base` revs than the repo tip:** SystemNix lock points `06bc61c` (initial flake), pbx-artmann and KanyuNix point `62a698c` (CI move); the package/module code is identical in all of them (later commits are only README and CI-file moves), but the locks were not floated to `16ef6dc`. A deliberate `nix flake update nix-base` per consumer is still pending.
2. **Consumer changes are uncommitted in SystemNix and pbx-artmann.** The auto-commit daemon committed KanyuNix's edits; SystemNix and pbx-artmann still show our files as modified. No explicit commit/push or deploy was run there (per repo rules, deploys/commits wait for instruction; SystemNix's pre-deploy battery will pick up the diff at the next deploy).
3. **Mirror attachment in SystemNix is only in tree, not deployed.** The hand-attached Forgejo push mirror works now, and `canonicalRepos` will keep it; the declarative phase-5 path is unproven until the next deploy.
4. **docs/status handoff only:** no `docs/status/README.md` live-reports table row for this report; no `TODO_LIST.md` / domain library entries created for the follow-ups; no CHANGELOG entry (SystemNix policy says frozen/absent).
5. **Forgejo canonical visibility / description:** repo public and described via API, but `README.md`'s Forgejo link is plain text, not a clickable HTTPS link; repository topic/tags and Forgejo repo description sync via SystemNix's repo metadata (if any) were not checked.
6. **`nix-base` GUI bundle build proof** covers evaluation (ghostty + helium presence asserted in module evals) but `nix build .#gui` was never built (helium is a browser build; bundle `default` was the build proof). Only the core bundle build was forced.
7. **SystemNix dedupe not exhaustive:** remaining same-derivation duplicates after integration: `nano` ×2 (NixOS default package), `openssl` ×2 (HM/user package or module), `fish` ×3 (nix-base + `environment.shells` + elsewhere), `iotop-c` ×2 (nix-base + `modules/nixos/services/security-hardening.nix`), darwin `zsh` ×2 (nix-base + `environment.shells`). All resolve to identical store paths, so there is no build conflict, but the list is not clean.
8. **Hygiene of evaluation artifacts:** two detached worktrees remain under `~/.cache/nix-base-*` (SystemNix eval worktree, KanyuNix/pbx lock worktrees) and two stale `flake.lock`-adjacent scratch directories; not removed (rm blocked by guard; trash not run).
9. **Cluster teammate docs:** AGENTS/README notes describe the pattern, but no `docs/services/nix-base.md` runbook exists in SystemNix, and pbx-artmann's `docs/agents/` topic docs were not updated (only AGENTS bullet).
10. **No cross-consumer regression check of nix-base's own tests** against older nixpkgs pins (pbx uses telephony's `08188e7` lock, KanyuNix's own lock): both evaluated their configs fine, but nix-base's `flake check` was run only on current nixpkgs.

---

## c) NOT STARTED

1. No deploy of SystemNix, pbx-artmann or KanyuNix.
2. No commits of our changes in SystemNix / pbx-artmann (daemon will sweep; not verified after session).
3. No `nix flake update nix-base` in any consumer repo.
4. No `nix build .#gui` / `nix build .#default` on aarch64-linux or aarch64-darwin.
5. No `nix flake check` in SystemNix (full check) or pbx-artmann; only host evals were run (SystemNix full check is ~20+ min and subject to shared-tree churn).
6. No SystemNix `docs/services/nix-base.md` runbook; no pbx `docs/agents/repository-map.md` entry; no KanyuNix README update (only AGENTS).
7. No `docs/status/README.md` row for this report; no TODO rows for follow-ups (e.g., dedupe remaining duplicates, float locks, add `nix-base` to `docs/status` cadence).
8. No tests for module `extraPackages` in darwin/HM (only NixOS test) and no test for `gui.helium = false`.
9. No test that `nix-base.enable = false` with `gui.enable = true` adds nothing (currently implicit; only `disabled` core assertion).
10. No CI run observed on Forgejo after workflow push (runner result not checked).
11. No lightweight tagging/release of nix-base (no v0.1.0 tag; consumers track master lock).
12. No check that `nix profile install github:LarsArtmann/nix-base` works from a clean profile (derivation build proved, not profile install).
13. No cleanup of old `nix-base` stale lock pointers in worktrees nor trash of scratch directories.
14. No update of SystemNix `docs/agents/nix-flakes.md` for the new input/follows, nor of `lib/lock-audit.nix` notes about nix-base's nix-darwin/home-manager/helium nodes in pbx lock.
15. No verification of the Forgejo mirror after the next consumer push (mirror verified on nix-base repo only).
16. No check that pbx-artmann's private-input/CI scripts know about `nix-base` (public repo, no deploy key needed — likely fine, not verified).

---

## d) TOTALLY FUCKED UP!

Nothing was destroyed and no production host changed. Missteps that happened and were corrected or left as-is:

1. **Duplicate key slip in `platforms/darwin/default.nix`:** first edit wrote `gui.enable = true;` twice inside `nix-base`; caught immediately from the edit result and fixed before any eval.
2. **Statix repeated-key warning in `tests/checks.nix`:** `home.username`/`home.homeDirectory`/`home.stateVersion` as flat keys; fixed by nesting under `home = { ... };`, then fmt + statix clean. (First edit attempt refused `modified since last read` because the formatter had touched the file; re-read and applied.)
3. **`rm -rf` blocked by rm-recursive-guard** while preparing a detached worktree (`rm -rf "$WT"`); did not route around it — switched to `mktemp -d` fresh worktrees.
4. **First evo-x2 toplevel eval in the shared tree died** (`store path ... contents have changed`, parallel session edit during 3m42s eval), and the pipeline's `PIPESTATUS` trick was useless in this shell (reported empty rc). Recovered by evaluating in a clean detached worktree with only our patch applied; all hosts passed.
5. **Initial `lib/packages.nix` draft had invalid Nix** (`(x.default or null) or ...` and a nonsense `all = optional true null`); caught before first flake lock and rewritten cleanly.
6. **`nix` parse error shape in `tests/checks.nix` avoided pre-emptively** — actual pass happened first try after rewrite; no broken commits were pushed.
7. **First `nix-base` commits landed as several daemon auto-commits** (`chore: auto-commit …`) before our initial commit; history is noisy (5+ commits for one scaffold) because the auto-commit daemon swept `~/projects/nix-base` instantly. Not repaired (no rewrite done, history is public now); initial commit `06bc61c` only changed 1 file.
8. **`nix-base` push-mirror response first showed `id: null`** — the POST response fields are partial; the mirror nonetheless exists (`GET push_mirrors` shows it, and the live sync test proved it). Not a failure, just an unverified JSON shape at first read.
9. **`kanYuNix`/pbx worktree locks used `cp flake.nix`** inside scratch worktrees (not main tree), fine; main-tree lock edits were applied via `git apply` patches, not `cp`. One `git apply` had a 1-line shift (`131 insertions, 1 deletion`) for pbx lock; evaluated clean afterwards.
10. **No commit/deploy in SystemNix and pbx-artmann:** our files are still only working-tree modifications there; daemon may or may not sweep them soon. This is the largest open loop, and it means the work is not yet durable/hand-off-ready until those changes are committed (and eventually deployed).
11. **Possible over-pruning risk considered and accepted:** removing `go_1_27` from SystemNix base.nix relies on `pkgs.go` = 1.27.5 at the root pin; verified version `1.27.5` before edit, but not re-verified at a future nixpkgs float (if root go drops below 1.27.1, the comment tells the next reader).
12. **Queued follow-up loss risk:** no TODO rows filed for dedupe leftovers (nano/openssl/fish/iotop-c/zsh), lock floats, `.#gui` build proof, runbook, and doc rows.

---

## e) WHAT WE SHOULD IMPROVE

- **Treat "done" as committed, not just evaluated.** The user asked for reusable project + wiring; three repos have dirty trees right now. Next time: take the daemon-pause lease (or make an explicit commit request) and land each repo in one command, or at minimum state that the work is uncommitted and where.
- **Float the three consumer locks to one nix-base rev** immediately after publishing; pinning a stale rev by accident is how drift starts. `nix flake update nix-base` in a detached worktree + patch is now a known 30-second move.
- **Use the daemon-pause lease for new repos too:** creating `~/projects/nix-base` before the daemon noticed made history a pile of `chore: auto-commit` commits. A lease marker + initial commit would have kept the first commit clean.
- **Don't trust `meta.platforms` for package availability** (yazi proved it empty on darwin while evaluating). The `tryEval drvPath` matrix worked and should be the default probe when adding platform-conditional packages.
- **Dedupe should be verified by package-name counter, not intuition.** The counter check found nano/openssl/fish/iotop-c/zsh duplicates that base.nix pruning couldn't remove because they come from NixOS defaults, `environment.shells`, and `security-hardening.nix`. Decide deliberately: notify those modules or accept them with a comment.
- **Build proof for the GUI bundle:** an eval assertion that helium/ghostty appear is weaker than a build. Add a `packages.gui` build check gated to Linux x86_64 (or at least `nix build --dry-run` proof in docs).
- **Docs and discoverability:** add `docs/services/nix-base.md` in SystemNix (what it owns, options, how to add a package, how the mirror works), a `docs/agents/repository-map.md` row in pbx-artmann, and a KanyuNix README package section.
- **Use the shared-tree eval discipline from the start:** the first evo-x2 eval in the shared tree died on tree churn; a fresh worktree should be step 1 for any multi-host verification, not a fallback.
- **Don't leave scratch dirs and worktrees behind:** trash them at end (use `trash`, not `rm`), and write the path into a cleanup note if kept for evidence.
- **Better status logging in the session:** record verification commands/results as a file in `~/.cache/` as they run; this report is reconstructed from terminal output.

---

## f) UP TO 50 THINGS WE SHOULD GET DONE NEXT

1. Commit SystemNix changes (or confirm daemon swept them) with a real message; include `AGENTS.md`, `flake.nix`, `flake.lock`, `base.nix`, `configuration.nix`, `darwin/default.nix`, `rpi3`, `kaby`, `broadwell`, `systems/*`.
2. Commit pbx-artmann changes (`flake.nix`, `flake.lock`, `flake/nixos.nix`, `hosts/pbx/default.nix`, `AGENTS.md`).
3. Run `nix flake update nix-base` in SystemNix (worktree + patch) to float lock to `16ef6dc` (or later).
4. Run `nix flake update nix-base` in pbx-artmann to the same rev.
5. Run `nix flake update nix-base` in KanyuNix to the same rev.
6. Deploy SystemNix (after owner go-ahead) and observe phase 5 push-mirror attach on `nix-base`.
7. Verify `git ls-remote github refs/heads/master` equals Forgejo after the next SystemNix/pbx/Kanyu push (mirror health).
8. Deploy pbx-artmann when allowed; verify `nixos-rebuild` closure includes nix-base packages and tree is present without the removed host line.
9. On the MacBook, run `darwin-rebuild switch --flake .#kanyu` (owner action) and verify `btop`, `yazi`, `nano`, `tree`, `helium` on PATH.
10. Add a `checks.x86_64-linux.nix-base-gui-build` (or `buildEnv` check) in nix-base so the GUI bundle has a build proof, not only eval.
11. Add a nix-base test for `gui.helium = false` on Linux + darwin.
12. Add a nix-base test for `enable = false` + `gui.enable = true` (no packages).
13. Add a nix-base test for `extraPackages` on darwin and Home Manager (currently NixOS only).
14. Add a nix-base test asserting `iptop-c`/`lm_sensors` etc. absent on darwin by name (module eval covers; add explicit name checks already partially there).
15. Decide whether `nano` should be dropped from nix-base on NixOS (NixOS default already has it) or left for HM/darwin; document the duplicate.
16. Decide whether SystemNix should keep `environment.shells = [ fish zsh bash ]` or point `environment.shells` at nix-base's list; remove fish/zsh duplicate if clean.
17. Dedupe `iotop-c` between nix-base and `modules/nixos/services/security-hardening.nix` (remove from security-hardening's list or make conditional).
18. Investigate `openssl` ×2 on evo-x2 (find the source; likely a user package or module) and remove or justify.
19. Investigate darwin `zsh` ×2 (base.nix removed; likely `environment.shells` in variables.nix) and resolve.
20. Add `docs/services/nix-base.md` in SystemNix documenting options, package matrix, lock/mirror lifecycle, and how to add/remove a package.
21. Add `nix-base` row to SystemNix `docs/agents/nix-flakes.md` input registry notes (follows, lock-audit nodes).
22. Add `nix-base` to pbx-artmann `docs/agents/repository-map.md` and `build-and-deploy.md` input policy section (public GitHub URL, no deploy key needed).
23. Add `nix-base` section to KanyuNix README (what packages, how to add, GUI=helium).
24. Add `docs/status/README.md` live-report row for this report.
25. File a TODO row for "prove nix-base GUI bundle build"; domain `pipeline.md` or `services.md`.
26. File a TODO row for "float all nix-base locks together after package changes" (lock coherency rule).
27. File a TODO row for "dedupe remaining same-derivation duplicates in SystemNix (nano, openssl, fish, iotop-c, zsh)".
28. Add `nix-base` version/tag (v0.1.0) after first stable use; document how consumers pin/track.
29. Check Forgejo Actions run for `.forgejo/workflows/check.yml` (native runner) and fix any workflow env gaps (checkout action availability on Forgejo, nix on PATH).
30. Add a GitHub Actions mirror workflow? (decision: primary is Forgejo; GitHub cannot run Forgejo workflow; decide whether GitHub should have a copy of check.yml or stay CI-less).
31. Add a Forgejo repo topic (`nix`, `flake`, `fleet`); ensure repo description matches README.
32. Run `nix build .#default` on aarch64-linux (via broadwell check door or cross) and on aarch64-darwin (on MacBook) to prove bundles per system.
33. Verify `nix profile install github:LarsArtmann/nix-base` from a throwaway profile on evo-x2.
34. Add `nix-base` to `platforms/common/packages/base.nix` comment header pointing to the flake; done partially, add top comment in base.nix.
35. Check SystemNix full `nix flake check --no-build --all-systems` (in a clean worktree) after our changes settle.
36. Check pbx-artmann `nix flake check --all-systems --no-build` (or targeted checks) after lock change, especially lock-audit if present.
37. Verify SystemNix `lib/lock-audit.nix` accepts the new `nix-base` node and pbx's new nix-base sub-nodes without a future lock-wave throw; add deliberate rows only if needed (avoid).
38. Trash the scratch lock/eval worktrees under `~/.cache/nix-base-*` once commits land (use `trash`, not `rm`).
39. Remove stale `result*` symlinks if any new ones appeared in nix-base (use `trash`).
40. Re-run `nix fmt -- --fail-on-change` for nix-base after docs/lock updates; keep `statix` clean.
41. Add `nix-base` options doc generation? (e.g., option inventory in README) — optional.
42. Consider adding `less`/`man`/`lsof`/`psmisc`/`tar` already included; evaluate whether `gnutar` bin `tar` works in bundle proof (it did).
43. Add `yazi` configuration note: nix-base provides the binary; SystemNix HM/yazi config remains the owner of settings.
44. Add a comment in SystemNix `platforms/common/packages/base.nix` explaining which packages are deliberately NOT in nix-base (micro, neovim, gh, fd, eza, glow, bottom, etc.).
45. Verify `dig` binary name in bundle (check passed through `bind` package providing `dig`; document `bind.dnsutils` in README row).
46. Review nix-base `lib/packages.nix` for future Go version policy: `pkgs.go` floats with nixpkgs; document that a consumer needing a floor pins nixpkgs, not nix-base.
47. Evaluate whether `helium` should stay in nix-base GUI bundle or move to a separate output/option (owner said debatable); document decision.
48. Check if SystemNix darwin should also receive `ghostty` via Homebrew cask (nixpkgs has no darwin build) now that GUI bundle includes ghostty on Linux.
49. Add a small `scripts/verify-consumers.sh` in nix-base (optional) that evals each consumer config against the local checkout to catch drift before publishing.
50. Re-read this report's section d #10 and land the SystemNix/pbx commits first — everything else is lower priority than durable commits.

---

## g) QUESTIONS FOR THE OWNER (things I cannot figure out myself)

1. **Should `nix-base` stay dependent on the helium flake input for the GUI bundle**, or should helium remain consumer-provided (SystemNix already builds its own wrapped helium; KanyuNix uses the raw upstream package)? This decides whether `nix-base gui` means "ghostty + helium" everywhere or "ghostty only".
2. **Which lock policy for the three consumers:** is "each repo floats `nix-base` deliberately with `nix flake update nix-base`" the rule (like other owner-repo inputs), and should the SystemNix `canonicalRepos` push-mirror entry be the only mirror governance, or do you want the GitHub repo to also run CI?
3. **Should I commit the SystemNix and pbx-artmann changes now** (via the daemon-pause lease + explicit commit request), or leave them for the auto-commit daemon, and is a deploy of SystemNix/pbx-artmann wanted in this session once they are committed?
