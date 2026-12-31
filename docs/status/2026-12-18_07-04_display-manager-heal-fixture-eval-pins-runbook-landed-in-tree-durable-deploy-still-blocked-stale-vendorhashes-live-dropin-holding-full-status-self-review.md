# Display-manager heal follow-up: the fixture, eval pins and runbook are in tree and proven; the durable deploy is still blocked by another session's stale vendorHashes, the live PAM path is still the old healer, and greeter c8 remains closing

**Status report, 2026-12-18 07:04 CET** | follow-up to the 2026-12-17 21:30 report | session window 05:47–07:04 CET | my code is in `1cfd5fdae` (a parallel session's batch commit; later HEAD is `025b80f72`) | live: session `14040` (lars, seat0, tty2), `niri.service` and `dms.service` active, greeter `c8` `State=closing` on tty1, `display-manager` active with a `/run` drop-in

**Verdict:** the healer fix is now tested, pinned and documented in tree: a 30-check stubbed-`PATH` fixture, a flake check, two eval assertions and two negative-test legs all pass, and the new runbook plus TODO rows are updated. The live desktop is healthy, but the fix is not durable: the latest deploy attempt (`2026-12-18_05-25-19.log`) was blocked by nine stale vendorHash FODs from another session's lock float, not by this change; `/etc/pam.d/sddm` still points at the old healer, and the `/run/systemd/system/display-manager.service.d/override.conf` covers only the restart path until reboot. Greeter `c8` is still `closing` and was deliberately not reaped under the live desktop.

## Short answers

**What did you forget?**

1. I did not check the in-flight deploy before starting the follow-up; a deploy was already running at 05:25 and another at 06:27. My edits did not cause their failures, but I worked around them instead of pausing.
2. I left the live PAM path old. The drop-in updates `display-manager` `ExecStartPre` only; the sddm PAM line still points at `/nix/store/aifrjy8…-display-manager-heal` until a durable deploy.
3. I did not finish the durable deploy or remove the temporary `/run` drop-in after proving it.
4. I did not reap `c8`; that is correct under a live desktop, but I did not schedule or record a safe reap window beyond this report.
5. I did not run a full `nix flake check`; my direct toplevel eval was guard-frozen and I killed it. The negative harness toplevel evals passed, which proves the two assertions, but the whole tree walk is still not green-proven.
6. I did not update the Gatus runbook half of TODO row 1332; only the desktop.md and service-runbook halves landed.
7. I did not add a CHANGELOG/FEATURES row for the healer; the batch commit touched those files for other work, but not for this change.
8. I repeated the known `${PIPESTATUS[0]}` trap in a final verification command; it printed an empty rc and was harmless, but it is the exact shell trap this repository documents.

**What could you have done better?**

1. Write the fixture against two separate streams from the start: notes on stdout, calls in the stub log. My first version asserted notes in the call log and produced 21 false failures before I added `tee`.
2. Reset all scenario environment between fixture legs. The live-session line leaked into the next scenario and made the stale path look like a live session.
3. Run the healer script through `bash` in the fixture, because the repo file is mode 0644 and the store wrapper is the executable surface.
4. Avoid a full toplevel eval while another deploy is running; use the targeted unit build and the negative harness, which already evaluate the assertions.
5. Commit new files under a daemon-pause lease or a pathspec commit so the work does not ride a foreign `feat:` batch; content is safe, attribution is not.
6. Treat the stale vendorHash deploy blocker as its own item immediately, instead of discovering it at the end of the deploy attempt.
7. Keep the live `c8` closing greeter in the foreground: it is the next fault in this class and the new `--reap-greeters` path has not been exercised on it.

**What could you still improve?**

1. Land a durable deploy after the nine stale vendorHashes are repaired; then verify `/etc/pam.d/sddm` and `display-manager` `ExecStartPre`, and remove the `/run` drop-in.
2. Add a safe post-login reap for a `closing` greeter that does not cycle a live desktop, or a planned restart/reboot procedure with a pre-check.
3. Extend the healer to handle `monitor365-graphical-helper-revive.path` (it canceled my first `graphical-session.target` stop live) or prove the target stop cannot be canceled.
4. Add observability for `closing` greeters and multiple DRM masters (Gatus/SigNoz), and a `pre-reboot-check` advisory.
5. Add the missing Gatus runbook update and a CHANGELOG/FEATURES row for the healer fix.
6. Run the full tree check once the shared tree is quiescent, and keep a clean-worktree proof for the deploy.
7. Make the fixture assert the PAM line itself, not only the module args list, so the rendered `/etc/pam.d/sddm` text is covered end to end.

## a) FULLY DONE

1. **Committed fixture:** `scripts/test-display-manager-heal.sh` runs the healer with stubbed `systemctl`, `loginctl`, `wall`, `jq`, `getent` and `id`; 30 checks pass. Legs: live graphical session left untouched; stale niri/dms stopped with `graphical-session.target` first; all seven env vars scrubbed; `reset-failed`; stale `wayland-*`, `niri.wayland-*.sock` and `dms-migrate-*.lock` removed; unreachable user bus WARN with no stop; no stale units clean verdict; no lingering manager no `systemctl`; `closing` greeter reaped with `--reap-greeters`; active greeter skipped; survivor WARN names the `--machine` fix; every user-manager call carries `--machine=lars@.host`.
2. **Wired the check:** `checks.x86_64-linux.display-manager-heal-selftest` copies the test and healer into a sandbox and runs it; built successfully.
3. **Eval pins:** `modules/nixos/desktop/display-manager-heal.nix` asserts the sddm PAM args put `stdout` before `healBin`; `modules/nixos/desktop/focus-new-windows.nix` asserts `focus-new-windows.service` carries no `wants = niri.service`.
4. **Negative legs:** `CASES=displaymanager bash scripts/negative-test-lints.sh` passed 2/2 (`pam-stdout-after-healer`, `focus-new-windows-wants-niri`), each failing with its own assertion marker.
5. **Targeted build:** `nix build --no-link --print-out-paths '.#nixosConfigurations.evo-x2.config.systemd.units."display-manager.service".unit'` built the healer and pre-start with the new assertion; the rendered PAM text eval showed `pam_exec.so stdout <healBin> …`, and the focus unit's `wants` evaluated to `null`.
6. **Test seam:** `scripts/display-manager-heal.sh` now reads `HEAL_RUNTIME_ROOT` (default `/run/user`) for `user_manager_running` and socket cleanup, so the fixture can run in the nix sandbox without touching `/run/user/1000`.
7. **Docs:** `docs/agents/desktop.md` gained the root/user-bus false-negative bullet and the corrected deploy state; `docs/services/display-manager.md` is a new runbook with the diagnosis, recovery ladder, traps and test command; TODO rows 1320/219, 1321/220 and 1332/205 were updated in both `TODO_LIST.md` and `docs/todo/desktop.md`.
8. **Live verification:** session `14040` is active on seat0/tty2; `niri.service` PID `4122997` and `dms.service` are active; the live `ExecStartPre` is the drop-in path `/nix/store/72mxl…-unit-script-display-manager-pre-start/bin/display-manager-pre-start`; `c8` remains `Class=greeter Active=no State=closing`.
9. **Commit:** the code/test/doc changes are in `1cfd5fdae` (`feat: add HA sleep tracking, fix display-manager heal and refresh docs`, a parallel session's batch that included my files). Later doc-only edits are in the working tree and daemon-swept.

## b) PARTIALLY DONE

1. **Durable deploy not landed.** `2026-12-18_05-25-19.log` reached `=== Summary: 154 passed, 188 warnings, 9 failed ===` and `deploy exited code=1 at 2026-12-18 06:06:22 after 2463s`; the failures are nine stale vendorHash FODs (buildflow, cv, journal, papdashboard, project-dependency-graph, signoz, browser-history, quotaboard, tracking-papers), all from another session's lock float. A new deploy `2026-12-18_06-27-49.log` was in flight at 07:04. The healer fix did not cause either failure.
2. **Live PAM path is still the old healer.** `/etc/pam.d/sddm` line 6 points at `/nix/store/aifrjy8…-display-manager-heal/bin/display-manager-heal`; only `display-manager` `ExecStartPre` uses the rebuilt pre-start through the `/run` drop-in. A login-time heal therefore still has the old blind `XDG_RUNTIME_DIR` path until a deploy.
3. **The `/run` drop-in is temporary.** It covers `sudo systemctl restart display-manager.service` now, but `/run` is tmpfs; a reboot reverts to the deployed old pre-start and old PAM line.
4. **Greeter `c8` is still `closing`.** It holds tty1; the live desktop is on tty2. The fixed `--reap-greeters` path was proven by fixture, not on `c8`, because reaping under a live desktop is the known logout risk.
5. **Full-tree check not run.** The targeted unit build and negative harness evals passed; my direct toplevel eval was guard-frozen after ~14 minutes and I killed it. No clean-worktree `nix flake check` was completed.
6. **Documentation is partly uncommitted.** The code/test/pins are in `1cfd5fdae`; the latest `docs/agents/desktop.md`, `docs/services/display-manager.md`, report harvest marker and `docs/todo/desktop.md` edits were still in the working tree at 07:04, with other sessions' files modified around them.
7. **Gatus runbook half of row 1332 is untouched.** The desktop and service runbook halves landed; the alert runbook still needs the recovery recipe.

## c) NOT STARTED

1. Repair the nine stale vendorHashes or wait for their owner, then deploy and verify `/etc/pam.d/sddm` + `ExecStartPre`.
2. Remove `/run/systemd/system/display-manager.service.d/override.conf` after the deployed unit matches the rebuilt pre-start.
3. Reap `c8` through a planned restart/reboot, or prove the next login leaves no `closing` greeter.
4. Handle `monitor365-graphical-helper-revive.path` in the healer stop ordering.
5. Add `closing`-greeter and multiple-DRM-master observability (Gatus/SigNoz) and a `pre-reboot-check` advisory.
6. Update the Gatus "Niri Zombie Session" runbook with the recovery ladder.
7. Add a CHANGELOG/FEATURES row for the healer fix.
8. Run the full `nix flake check --no-build --all-systems` on a clean worktree once the shared tree is quiescent.
9. Prove the PAM login path end to end after deploy: one real login logs a `display-manager-heal` line, no `exit code 2`, and no stale `closing` greeter.
10. Reboot in a planned window and verify cold-boot login with the durable path only.

## d) TOTALLY FUCKED UP (own mistakes, with what each cost)

1. **First fixture asserted the wrong stream.** The healer's notes go to stdout, but I grepped the stub call log for them; 21 checks failed falsely until `run_healer` piped stdout through `tee -a "$LOG"`. Cost: one debug loop and a misleading first result.
2. **Scenario state leaked.** `reset` did not clear `HEAL_SESSIONS`, so the live-session line from scenario 1 made scenario 2 return early. Cost: another debug loop; fixed by resetting all scenario variables.
3. **Invoked a non-executable repo file directly.** `scripts/display-manager-heal.sh` is mode 0644; the first fixture run would have failed with permission denied. Fixed by running `bash "$HEALER"`.
4. **Ran a full toplevel eval while another deploy was active.** It guard-froze for ~14 minutes and I killed it. Cost: time and load; the targeted build and negative harness were sufficient.
5. **Let a parallel session's batch carry my commit.** `1cfd5fdae` includes my files under a `feat:` message about HA sleep tracking. Content is intact, but attribution and revert granularity are worse.
6. **Repeated the `${PIPESTATUS[0]}` trap** in a final verification command; the rc printed empty. Cost: one wasted check, no wrong verdict because the test output itself showed `PASS: 30 checks`.
7. **Did not finish the durable deploy or the `c8` reap.** The first is blocked by foreign stale vendorHashes; the second is blocked by the live desktop. Cost: the live system still has the old PAM healer and a temporary drop-in.
8. **No full-tree check.** The targeted proof is strong but not the repo gate. Cost: the next session still has to run the full walk.

## e) WHAT WE SHOULD IMPROVE

1. **Separate note and call assertions in fixtures.** Capture stdout for human messages and the stub log for calls; never grep one for the other.
2. **Reset every scenario variable in `reset`.** A leaked session line can silently turn a stale test into a live-session test.
3. **Run scripts through `bash` in fixtures** unless the file is intentionally executable; the store wrapper is the executable surface.
4. **Do not run a full toplevel eval during another session's deploy.** Use the targeted unit build and the negative harness; save the full walk for a clean window.
5. **Commit new files under a lease or pathspec** so a foreign batch cannot absorb them; keep a semantic commit message for the healer.
6. **Track the stale-vendorHash deploy blocker as its own row** with the nine FOD names and the repair command, instead of rediscovering it in the deploy log.
7. **Make the PAM assertion cover the rendered text too**, not only the args list, so the line that actually reaches `/etc/pam.d/sddm` is pinned.
8. **Add a safe `closing`-greeter reap path** that checks for a live user session on the seat and refuses to cycle the display under it.
9. **Add observability before the next incident:** a `closing` greeter older than N seconds and more than one DRM master on `card1` should be metrics/Gatus checks, not forensics.
10. **Keep the live repair and durable change visibly separate** in the report and TODO until `/etc/systemd` and `/etc/pam.d/sddm` match the rebuilt store paths.

## f) Up to 50 things we should get done next

**Deploy and live proof (1–12)**

1. Wait for the 06:27 deploy to finish or fail; read its tail for `deploy exited`.
2. If it fails on the same nine stale FODs, repair them with `scripts/fod-hash-diff.sh <log> --apply` or hand the row to the lock-float owner.
3. Deploy from a clean worktree after the FOD repair.
4. Verify `/etc/systemd/system/display-manager.service` `ExecStartPre` names the new pre-start.
5. Verify `/etc/pam.d/sddm` names the new healer with `stdout` before the path.
6. Remove `/run/systemd/system/display-manager.service.d/override.conf` after the deployed unit matches.
7. Restart `display-manager` in a window with no live graphical session and confirm `ExecStartPre` exit 0.
8. Log in once and verify a `display-manager-heal` line, no `exit code 2`, no `Process crashed`.
9. Verify the new session's `XDG_SESSION_ID` is the only one in the user-manager env.
10. Verify no stale `wayland-*`/`dms-migrate-*` files remain after login.
11. Reboot in a planned window and verify cold-boot login through the durable path.
12. Run `nix flake check --no-build --all-systems` on a clean worktree.

**Healer correctness (13–27)**
13. Add `monitor365-graphical-helper-revive.path` and `monitor365-graphical-helper.service` to the healer's stop ordering or document why they are excluded.
14. Test the target stop when the revive path is active; stop the path first if it cancels the target job.
15. Add a per-user "seen" log line (bus reachable, units checked, sessions seen) so "nothing to heal" is distinguishable from blind.
16. Add a dry-run/verbose mode for fixtures and manual diagnosis.
17. Add a post-stop assertion: `graphical-session.target` inactive and no `niri --session` process.
18. Document the fallback when `--machine=<user>@.host` is unavailable.
19. Test the healer with `/run/user/<uid>` absent and with a user that has no home.
20. Test the healer leaves a live graphical session untouched (already covered, keep it pinned).
21. Test the healer ignores unlisted units and other users.
22. Test `--reap-greeters` skips an active greeter (covered, keep it pinned).
23. Test `--reap-greeters` reaps a `closing` greeter and warns on a survivor.
24. Guard the cleanup globs against live sockets and other users.
25. Consider a seat-session truth check instead of env-var checks for the stale decision.
26. Re-check the `systemctl stop` rc-is-not-state rule in the survivor path.
27. Keep the healer's exit 0 contract for every heal failure.

**Tests and pins (28–37)**
28. Add a fixture leg asserting the rendered PAM text, not only the args list.
29. Add a fixture leg for `HEAL_RUNTIME_ROOT` default behavior (no override).
30. Add a negative leg for a missing `stdout` in the PAM rule (already covered, keep it).
31. Add a negative leg for `focus-new-windows.wants` (already covered, keep it).
32. Add a check that `display-manager-heal-selftest` runs in the nix sandbox (already built, keep it).
33. Add a check that the fixture fails if `--machine` is removed from any user-manager call.
34. Add a check that the fixture fails if the target stop is moved after the unit stops.
35. Add a check that the fixture fails if the env scrub drops a variable.
36. Add a check that the fixture fails if socket cleanup is removed.
37. Add a check that the fixture fails if the closing-greeter reap is removed.

**Docs and backlog (38–50)**
38. Update the Gatus "Niri Zombie Session" runbook with the recovery ladder.
39. Add a CHANGELOG row for the healer fix.
40. Add a FEATURES row if the healer counts as a feature surface.
41. Add a `pre-reboot-check` advisory for a `closing` greeter.
42. Add a Gatus check for a `closing` greeter while a user session is active (read-only).
43. Add a metric for `closing` greeter age.
44. Add a metric for multiple DRM masters on `card1`.
45. Document the `HEAL_RUNTIME_ROOT` test seam in the runbook (already partly done).
46. Record the `/run` drop-in and its expiry in the TODO/status surface until deploy.
47. Decide whether `niri-session` should also check seatless sessions; document the wrapper behavior.
48. Review the in-flight deploy failures and attribute the nine stale FODs to their owner.
49. Keep the healer's fixture and negative legs in the same commit as future script changes.
50. Ask the owner before any live greeter reap or display-manager restart under a live desktop.

## g) Questions for the owner (things I cannot figure out myself)

1. **Should I repair the nine stale vendorHashes from the other session's lock float and deploy, or leave that to the lock-float owner?** The 05:25 deploy is blocked on buildflow, cv, journal, papdashboard, project-dependency-graph, signoz, browser-history, quotaboard and tracking-papers FODs; I did not touch them.
2. **Should I reap `c8` now via a planned display-manager restart/reboot, or leave it until the next natural restart/deploy?** It is `State=closing` on tty1 while your desktop is live on tty2; a direct kill under a live desktop is the known logout risk.
3. **Should the healer also stop or explicitly ignore `monitor365-graphical-helper-revive.path`?** It canceled my first `graphical-session.target` stop during the live cleanup; adding it changes the unit-graph contract, so I want your call.

## h) Harvest log (§f, at authoring time)

**HARVESTED:** the actionable follow-ups were recorded on the existing rows rather than minting new queue rows (intake control): `TODO_LIST.md` + `docs/todo/desktop.md` row 1320/219 (the `--machine` healer fix, now with fixture and proof), row 1321/220 (eval pins, 30-check fixture, `display-manager-heal-selftest`, `displaymanager` negative legs), and row 1332/205 (desktop runbook and agent reference updated; Gatus half open). `docs/services/display-manager.md` is the new runbook. Not harvested because they are blocked or owner-gated: the durable deploy (nine stale foreign FODs), the `c8` reap, the Gatus/closing-greeter observability rows, and the `monitor365-graphical-helper-revive.path` design decision; they remain in §f above.
