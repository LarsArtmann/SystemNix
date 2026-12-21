# DMS lock-screen authentication — declarative PAM integration status

**Report date:** 2026-12-21 07:26 CET
**Pinned HEAD:** `0aae5c2c1` (`0aae5c2c1b89695c6f835f6b78c5a10eebc602d0`, 07:24 CET)
**Work commit:** `2a4f7f183` (auto-commit, 03:55 CET; mixed our 10 files with 6 files from other sessions)

## Scope line

**Verified in this session:**

- `nix-instantiate --parse` rc 0 on all six modified/created Nix files.
- `nix eval --option eval-cache false --raw .#nixosConfigurations.evo-x2.config.security.pam.services.dankshell.text` rc 0 — rendered text contains `pam_unix.so`, `pam_deny.so`, `pam_permit.so` and no `pam_u2f`/`pam_fprintd`/`pam_systemd`/`pam_gnome_keyring`/`pam_loginuid`.
- `nix eval --option eval-cache false --raw .#nixosConfigurations.evo-x2.config.security.pam.services."dankshell-u2f".text` rc 0 — rendered text contains `pam_u2f.so` and no `pam_unix`.
- `nix eval ... home-manager.users.lars.programs.dank-material-shell.settings` rc 0 — all eight auth keys equal the intended values (`lockPamPath=""`, `lockPamExternallyManaged=false`, `lockPamInlineFprint=false`, `lockPamInlineU2f=false`, `lockU2fPamPath=""`, `enableFprint=false`, `enableU2f=false`, `u2fMode="or"`).
- `nix eval ... home-manager.users.lars.assertions` rc 0 — 282 assertions, all true, including our message `programs.systemnix-quickshell: services.dms-lock-pam must stay enabled...`.
- `nix eval ... home-manager.users.lars.home.packages --apply ...` rc 0 — `pam_u2f` is present (`true`).
- `nix eval ... config --apply ...` rc 0 — `services.dms-lock-pam.enable = true`, both `security.pam.services` entries exist, both `environment.etc."pam.d/..."` entries exist.
- Pinned DMS `2.2-beta+date=2026-12-17_d23ea4f` CLI: `dms auth validate --path ...` rc 0 for our primary stack and `dms auth validate --purpose u2f --path ...` rc 0 for our U2F stack; output `Valid: true`, inline U2F false/true respectively.
- `bash scripts/check-doc-links.sh` rc 0; `dprint check` rc 0 on `docs/services/dms.md`, `docs/agents/desktop.md`, `docs/DOMAIN_LANGUAGE.md`; `git diff --check` rc 0.
- `git show --stat 2a4f7f183` confirms all our files and content landed in HEAD history.

**NOT verified in this session:**

- `nix build --option eval-cache false --no-link .#checks.x86_64-linux.dms-lock-pam-guards` and its `drvPath` evaluation **did not complete**: timeout rc 124 after repeated `warning: SQLite database '/nix/var/nix/db/db.sqlite' is busy` under concurrent sessions. The builder contract was simulated locally against the evaluated files and passed, but the real check derivation is unbuilt.
- No `nix flake check`, no full evo-x2 toplevel evaluation, no `nix fmt`/alejandra run, no pre-commit hook run, no negative-test-lints run.
- No deploy (`nix run .#deploy`) and no live lock-screen test. `/etc/pam.d/dankshell` is not live yet; DMS still has its 2026-12-19 `~/.local/state/dms/pam/dankshell` fallback in place.
- No live `dms auth validate --service dankshell`, no live `dms auth list-services --json` showing the new services.
- No real PAM authentication transaction test (pamtester or lock/unlock), no test of DMS `scheduleAuthApply` / `dms auth sync` under NixOS immutable `/etc/pam.d`.
- `pam_u2f` default authfile path was assumed (`~/.config/Yubico/u2f_keys`); not verified against the packaged module's manpage/source in documentation.
- Absence of a fingerprint reader was probed only via USB device list; no fprintd/hardware-class probe.

---

## a) FULLY DONE

- **Declarative PAM module created and wrapped correctly.** `modules/nixos/desktop/dms-lock-pam.nix` defines `services.dms-lock-pam.enable` and renders minimal password-only `/etc/pam.d/dankshell` and key-only `/etc/pam.d/dankshell-u2f`; wrapped as `flake.nixosModules.dms-lock-pam` after the initial eval error. Evidence: rendered text evals rc 0 above; commit `2a4f7f183`.
- **Module enabled on evo-x2.** `platforms/nixos/system/configuration.nix:1439` sets `dms-lock-pam.enable = true`. Evidence: eval probe returned `en:true`.
- **DMS settings are explicit and declarative.** `platforms/nixos/desktop/quickshell.nix` pins Auto PAM source, DMS-managed owner, no inline suppression, factors off, U2F OR mode. Evidence: settings JSON eval above.
- **Home Manager assertion couples settings to NixOS services.** `quickshell.nix:141` fails eval if `services.dms-lock-pam`, `dankshell`, or `dankshell-u2f` is missing. Evidence: assertion list evaluated true (282/282).
- **Security-key enrollment tool installed.** `pkgs.pam_u2f` added to `home.packages` in `platforms/nixos/users/home.nix:1081`; eval probe returned `true`.
- **Render pin check authored and imported.** `flake/parts/checks/dms-lock-pam-guards.nix` added and imported from `flake.nix:2161`; it checks module flag, settings values, `pam_u2f` presence and both rendered PAM file contracts. Logic simulated and passed; derivation build not completed (see b).
- **Documentation updated.** `docs/services/dms.md` has a full "Lock-screen authentication (declarative PAM)" section; `docs/agents/desktop.md` has the routing bullet; `docs/DOMAIN_LANGUAGE.md` defines "Lock-screen PAM service". Link/format checks pass.
- **DMS-side validation proved for both stacks.** Both temp stacks accepted by the pinned DMS CLI (`Valid: true`).

## b) PARTIALLY DONE

- **Guard check `checks.x86_64-linux.dms-lock-pam-guards`:** written, imported, Nix parse clean, and its contract facts individually verified; **the derivation was not built/evaluated** because of shared-machine SQLite store contention (`rc 124` on three attempts, including `eval-cache false`). Remaining: retry `nix build`/`nix eval drvPath` when the store is quiet, then confirm `dms-lock-pam-guards ok`. Effort: S (once contention clears).
- **Deployment and live proof:** all changes are in tree only. Remaining: deploy, check `/etc/pam.d/dankshell`, confirm DMS selects it over the user-state fallback, and unlock/lock test. Effort: S deploy + S owner test.
- **Security-key support:** PAM service, `pam_u2f` package and validation are wired; factor is deliberately off and no key is enrolled. Remaining: owner enrolls a key (`pamu2fcfg`) and flips `enableU2f = true` in Nix; then deploy and test OR/AND. Effort: S owner + S deploy/test.
- **Documentation of system-PAM escape hatch:** written, but not exercised on the live host; `/etc/pam.d/login` was read from live config (contains NixOS unix/gnome-keyring stack) but no mode switch was tested.

## c) NOT STARTED

- Live post-deploy verification (`dms auth list-services --json`, `dms auth validate --service dankshell`, `cat /etc/pam.d/dankshell`, DMS journal/selection, lock-screen lock/unlock).
- Cleaning the stale `~/.local/state/dms/pam/dankshell` fallback (and `other`) generated 2026-12-19; it contains the older full login-derived stack and will be ignored once `/etc/pam.d/dankshell` is live, but it is still on disk now.
- Verifying DMS `scheduleAuthApply` / `dms auth sync` behavior on NixOS when settings load or UI toggles change auth factors; whether it prompts for sudo or tries to write Nix-managed `/etc/pam.d` is unproven.
- Negative-test-lint group for `dms-lock-pam` (mutations for mixed PAM stacks, wrong settings, missing services).
- `nix fmt -- <files> --fail-on-change`, pre-commit/lint runs, and `docs-health` HARVEST of this report's next tasks.
- Optional admin policy (`/etc/dms/cli-policy.json` `lock_settings`) to lock `enableFprint`, `enableU2f`, `u2fMode` against UI edits; upstream clipolicy only allows those lock-setting keys, not `lockPamPath`.
- Live test of `lockPamExternallyManaged = true` escape hatch and of fingerprint hardware path (no reader).
- Explicit `pam_u2f` `authfile=` decision after verifying module defaults.

## d) TOTALLY FUCKED UP!

- **Initial module shape was wrong (caught and fixed before commit).** I wrote `modules/nixos/desktop/dms-lock-pam.nix` as a bare NixOS module, but every file in that directory is a flake-parts module registering `flake.nixosModules.<name>`. First `nix eval` failed with `error: attribute 'security' missing` at line 36. Fixed by wrapping in `{ flake.nixosModules.dms-lock-pam = { config, lib, pkgs, ... }: ...; }`; no broken code reached HEAD. Root cause: did not read the directory convention before writing. Mitigation: wrapper now evaluated clean.
- **Unproven guard derivation under live contention.** `checks.dms-lock-pam-guards` has never built. Three eval/build attempts timed out with Nix store DB `busy` messages while many other sessions ran builds/evals; the local contract simulation passed, but the real derivation build remains an unverified risk.
- **Unverified live PAM behavior.** The claim "NixOS owns PAM" is proven in rendered config, not on the running host; deployment is pending and no PAM unlock has been exercised.
- **Unverified DMS runtime side effect risk.** DMS's settings spec marks `enableU2f` with `onChange: "scheduleAuthApply"`; if enabled through the UI or some load path, DMS may try to apply shared PAM changes with sudo. With `/etc/pam.d` Nix-managed this could fail or prompt. This is an open hazard, not established as broken, but it must be tested before calling the integration safe.
- **Stale fallback PAM file still present.** `~/.local/state/dms/pam/dankshell` (2026-12-19) still carries a full login-derived stack including `pam_systemd`, `pam_loginuid`, `lastlog` and `pam_gnome_keyring`; it is not used after the new `/etc/pam.d/dankshell` exists, but before deploy it is the active fallback and should be cleaned after live verification.
- **Auto-commit batching.** The daemon committed our files together with 6 unrelated files from other sessions (`2a4f7f183`: status reports, AGENTS.md, CHANGELOG.md, etc.); our changes are intact but attribution is mixed. This is expected in the shared tree but makes bisecting harder.

## e) WHAT WE SHOULD IMPROVE!

- **Read module-directory conventions before creating files.** The flake-parts wrapper miss cost one failed eval; a 5-second check of a sibling module would have prevented it.
- **Keep verification under contention cheap.** Avoid forcing full HM/store derivation evaluation while the store DB is saturated; use targeted option evals first, `--option eval-cache false`, and retry the real build in a quiet window. The check logic is split into cheap facts and one build; verify the cheap facts first.
- **Prove the live path, not only rendered config.** The repository's own rule is "prove the delivering layer": after deploy run `dms auth list-services`, read `/etc/pam.d/dankshell`, and do a real lock/unlock with a terminal open. Do not call the integration complete from Nix eval alone.
- **Treat DMS's runtime PAM sync as a hazard to test.** Before recommending any UI auth toggle, trace `scheduleAuthApply` and prove it cannot mutate Nix-managed PAM or hang on sudo.
- **Prefer explicit over Auto where policy matters.** `lockPamPath = ""` is upstream's Auto mode; if a future DMS changes Auto precedence, our eval check only pins the setting value, not selection. Either pin `lockPamPath = "/etc/pam.d/dankshell"` explicitly or add a live check.
- **Add negative legs from the start.** Positive pins prove the current shape; the repo's prevention style wants mutated cases to fail (mixed PAM stack, missing service, wrong factor flags).
- **Verify `pam_u2f`'s default authfile** against the packaged module and document the exact enrollment path; do not assume `~/.config/Yubico/u2f_keys`.
- **Clean fallback state deliberately.** Add a verified post-deploy cleanup step for `~/.local/state/dms/pam/{dankshell,other}` using exact `trash`/`trash-rm` paths, not broad patterns.

## f) Up to 50 things we should get done next

> **Deliberately not harvested in this session:** the owner instructed "write a full status report ... THEN WAIT FOR INSTRUCTIONS"; `TODO_LIST.md` and the domain libraries were left untouched pending that instruction. Harvest the items below into `docs/todo/desktop.md` / `docs/todo/services.md` and `TODO_LIST.md` in the next docs-health HARVEST pass.

1. Retry `nix build --option eval-cache false --no-link .#checks.x86_64-linux.dms-lock-pam-guards` in a quiet window and record rc/output. Impact: Critical; Effort: S; Category: Quality.
2. Deploy with `nix run .#deploy` from a clean worktree when deploy gates are green. Impact: Critical; Effort: M; Category: Feature.
3. On live host run `dms auth list-services --json` and verify `dankshell` and `dankshell-u2f` are listed. Impact: Critical; Effort: S; Category: Verification.
4. Verify `/etc/pam.d/dankshell` is the NixOS-rendered file and DMS selects it (not the user-state copy) via `readlink`/`cat` and DMS journal. Impact: Critical; Effort: S; Category: Verification.
5. Perform a live lock-screen test: lock, wrong password fails, correct password unlocks; keep a terminal open. Impact: Critical; Effort: S; Category: Verification.
6. Run `dms auth validate --service dankshell` live after deploy. Impact: High; Effort: S; Category: Verification.
7. Run `dms auth validate --purpose u2f --path /etc/pam.d/dankshell-u2f` live. Impact: High; Effort: S; Category: Verification.
8. Investigate `scheduleAuthApply` / `dms auth sync` path on NixOS; prove UI toggles cannot hang or mutate `/etc/pam.d`; document result. Impact: High; Effort: M; Category: Bug.
9. Decide Auto vs explicit `lockPamPath = "/etc/pam.d/dankshell"`; if explicit, update settings and guard. Impact: High; Effort: S; Category: Quality.
10. Verify `pam_u2f` default authfile path (`~/.config/Yubico/u2f_keys` vs `/etc/u2f_mappings`); add explicit `authfile=` if needed. Impact: High; Effort: S; Category: Security.
11. Clean `~/.local/state/dms/pam/dankshell` and `other` after confirming `/etc/pam.d/dankshell` is live; use exact `trash` paths and re-list. Impact: Medium; Effort: S; Category: Cleanup.
12. Add a post-deploy check/battery leg that asserts the two PAM files exist, contain the expected modules, and DMS sees `dankshell`. Impact: Medium; Effort: M; Category: Feature.
13. Add negative-test-lints cases for mixed `dankshell` stacks, missing `dankshell-u2f`, and wrong DMS factor flags. Impact: Medium; Effort: M; Category: Quality.
14. Run `nix fmt -- <changed files> --fail-on-change` and fix any Nix formatting drift. Impact: Medium; Effort: S; Category: Quality.
15. Run the pre-commit hook / `nix-import-lint -root .` on the changed tree. Impact: Medium; Effort: S; Category: Quality.
16. Evaluate whether `enableFprint=false` with no fprintd presents cleanly in DMS Settings/lock screen. Impact: Medium; Effort: S; Category: Verification.
17. If the owner has a security key, enroll with `pamu2fcfg`, verify file permissions, set `enableU2f = true`, deploy, test OR unlock. Impact: High; Effort: S; Category: Feature.
18. Only after OR works, test `u2fMode = "and"` and document recovery from a lost key. Impact: High; Effort: S; Category: Security.
19. Document whether `lockScreenSecurityKeyShortcutEnabled` should be turned on for OR mode and what shortcut is safe. Impact: Low; Effort: S; Category: Documentation.
20. Add a runbook warning that UI auth toggles are not authoritative while PAM is Nix-declared; point to `quickshell.nix`. Impact: High; Effort: S; Category: Documentation.
21. Consider `/etc/dms/cli-policy.json` `lock_settings` for `enableFprint`, `enableU2f`, `u2fMode` (supported keys only) so UI cannot flip factors. Impact: Medium; Effort: M; Category: Security.
22. Verify whether DMS `resolve-lock` still runs on startup and writes user-state files despite `/etc/pam.d/dankshell`; if so, document/disable or clean. Impact: Medium; Effort: M; Category: Bug.
23. Check `/etc/pam.d/dankshell` ownership/mode and PAM readability after deploy. Impact: Medium; Effort: S; Category: Verification.
24. Test the `lockPamExternallyManaged = true` escape hatch in a throwaway module/eval and document its exact effect, without enabling in production. Impact: Low; Effort: S; Category: Documentation.
25. Confirm no other host imports `modules/nixos/desktop/dms-lock-pam.nix` or the HM assertion path unexpectedly (discovery only evo-x2). Impact: Medium; Effort: S; Category: Quality.
26. Add `docs/services/dms.md` link/notes for the new check and deployment verification commands. Impact: Low; Effort: S; Category: Documentation.
27. Harvest this status report's next tasks into `TODO_LIST.md` / `docs/todo/*.md` per docs-health after owner direction. Impact: Medium; Effort: M; Category: Documentation.
28. Add a `[blocked:deploy]` or `[ready]` row for live DMS lock-screen verification if not harvested otherwise. Impact: Medium; Effort: S; Category: Documentation.
29. Verify the account/session stack implications of `pam_unix`/`pam_permit` in `dankshell` with `pamtester` or a VM test once available. Impact: Medium; Effort: M; Category: Testing.
30. Add a VM test that renders `/etc/pam.d/dankshell` and asserts DMS's expected service contracts. Impact: Low; Effort: M; Category: Testing.
31. Check whether `pam_unix` `nullok` is acceptable policy for the lock screen (DMS bundled asset has it; confirm owner intent). Impact: Medium; Effort: S; Category: Security.
32. Inspect `pam_u2f` package closure impact of adding `pkgs.pam_u2f` to home packages; remove if DMS's bundled module suffices and enrollment tool should be separate. Impact: Low; Effort: S; Category: Cleanup.
33. Verify `pamu2fcfg` is actually on lars's PATH after activation, not just in the evaluated package list. Impact: Medium; Effort: S; Category: Verification.
34. Check that `pamu2fcfg` enrollment writes with appropriate permissions and document backup of `u2f_keys`. Impact: Medium; Effort: S; Category: Security.
35. Re-read `docs/services/dms.md` "Settings split-brain" in light of the new declaratively owned keys; add a line if runtime settings can override them. Impact: Low; Effort: S; Category: Documentation.
36. Re-run `bash scripts/check-doc-links.sh` and `dprint check` after any docs edits. Impact: Low; Effort: S; Category: Quality.
37. Run `nix eval` full evo-x2 toplevel or `nix flake check` in a quiet window; record result. Impact: High; Effort: L; Category: Quality.
38. Run `scripts/negative-test-lints.sh` or the relevant group after adding negatives; record result. Impact: Medium; Effort: M; Category: Quality.
39. Verify no DMS `dms auth sync` prompt can appear from the Nix-declared settings at session start. Impact: High; Effort: M; Category: Bug.
40. Test DMS lock screen after a fresh DMS restart, not only after deploy, to prove settings load and PAM selection are stable. Impact: High; Effort: S; Category: Verification.
41. Check DMS journal for `resolve-lock`/`dankshell` warnings after deploy and clear any stale warnings. Impact: Medium; Effort: S; Category: Verification.
42. Decide whether to remove `~/.local/state/dms/pam/other` too, or leave it as DMS's fail-closed fallback; document decision. Impact: Low; Effort: S; Category: Cleanup.
43. Verify no root-owned/odd-mode PAM file is introduced by the `pamd` derivation; compare live `/etc/pam.d` symlink target. Impact: Medium; Effort: S; Category: Verification.
44. Consider adding a DMS auth smoke command to `scripts/post-deploy-check.sh` only if it is safe and non-interactive. Impact: Low; Effort: M; Category: Feature.
45. Ensure status report follow-ups are routed to the owning domain (`docs/todo/desktop.md` / `services.md`) rather than living only in this report. Impact: Medium; Effort: S; Category: Documentation.
46. Check whether `dms-lock-pam.nix` should guard on `config.services.display-manager-config.enable` or DMS presence rather than unconditional option enable. Impact: Low; Effort: S; Category: Design.
47. Review whether the HM assertion should include the rendered file mode / path, not just service presence; decide if worthwhile. Impact: Low; Effort: S; Category: Quality.
48. Record the flake-parts module-wrapper lesson in project memory/desktop docs if not already covered. Impact: Low; Effort: S; Category: Documentation.
49. Keep the proof files under `~/.cache/dms-lock-pam/` until deploy verification; then trash or retain as evidence per session policy. Impact: Low; Effort: S; Category: Cleanup.
50. Re-check `git log --oneline -- <files>` after deploy to pin the exact commit deployed, and update this report's "deployed" status if a later report supersedes it. Impact: Medium; Effort: S; Category: Documentation.

## g) Top questions I cannot answer myself

1. **Deploy now or wait for the IO/store storm to clear?** The tree is ready in source, but `nix run .#deploy` is blocked/unsafe while the shared store DB is saturating and deploy gates may refuse; do you want me to wait for a quiet window and deploy, or leave it in-tree for you/another session?
2. **Do you have a security key to enroll now?** If yes, I can guide/execute the `pamu2fcfg` enrollment and flip `enableU2f` after deploy; if not, should `enableU2f` stay off and the enrollment docs stand as the handoff?
3. **Is DMS's UI allowed to remain able to edit auth factors, or should I lock `enableFprint`/`enableU2f`/`u2fMode` via `/etc/dms/cli-policy.json`?** I could not determine your desired policy ownership from the repository alone; locking makes Nix the sole authority but requires editing the policy for every factor change.
