# Stale headless niri bounced every login; `display-manager` restart could not help because the healer was blind to the user manager — live desktop restored, healer fixed in tree, `/run` drop-in live, durable deploy blocked by an unrelated Home Assistant assertion

**Status report, 2026-12-17 21:30 CET** | session window 18:50–21:30 CET | my commits: `225236b79`, `3ac6e8c73`, `e966d1f6b` (my last at 19:01:01) | live at writing: `session 14040` (lars, seat0, tty2) with `niri.service` and `dms.service` active; `display-manager` active with an `ExecStartPre` drop-in; greeting session `c8` still in `closing` on tty1

**Verdict:** the owner could not log in; `sudo systemctl restart display-manager.service` cycled SDDM but could not fix it. The real blocker was a stale headless `niri.service` in `user@1000` carrying a dead `XDG_SESSION_ID=287`, which made every `niri-session` exit 1 with "A niri session is already running." The intended self-healer said "no stale session units — nothing to heal" because, as root in the `ExecStartPre`/PAM context, `XDG_RUNTIME_DIR=/run/user/1000 systemctl --user is-active` fails with "Operation not permitted" — a root/user-bus blind spot whose fix was already an open TODO row. I stopped the stale units and scrubbed the env live; the owner logged in at 18:57:36 and the desktop is working. I fixed the healer in tree to use `systemctl --user --machine=<user>@.host`, added reachability detection, env/socket cleanup and target stop, proved it by build/shellcheck and a stubbed fixture, and installed a `/run` drop-in so the next `display-manager` restart uses the fixed healer now. A durable deploy did not land: the pre-existing in-flight deploy (started 18:54:07) failed at 19:02:54 on an unrelated shared-tree Home Assistant assertion (`sensor.weight_change_in_7_days`) plus the memory-emergency-guard window; the `/run` drop-in is lost at reboot, and the live PAM line still points at the old healer until a successful deploy.

## Short answers

**What did you forget?**

1. Check whether another deploy was in flight before touching the shared tree. Another session's deploy started at 18:54:07; my edits landed at 18:55–19:01 while its battery ran, moving the tree under §11 (the deploy's own `[tree 3ac6e8c]` stamp showed it). The tree already had the unrelated Home Assistant assertion failure, but my timing made the race worse than necessary.
2. The healer false-negative was already a known row (`docs/todo/desktop.md` row 1320: root `systemctl --user` over `/run/user/$uid` fails with "Operation not permitted"). I found that by reading the runbook after reproducing the failure instead of pre-checking it before trusting the healer's "nothing to heal" line.
3. A durable test/pin and docs follow-up: I did not commit a fixture or negative leg for the healer, did not update `docs/agents/desktop.md`, the TODO rows, or a `docs/services/display-manager.md` runbook, and did not verify the PAM login path got the new healer (it is still the old store path until deploy).
4. The greeter session `c8` was already in `State=closing` after the owner's login (at 18:59 and still listed at 21:30). I noticed it but deliberately did not reap it under a live desktop; I did not leave a durable guard/plan beyond the new `--reap-greeters` pre-start path.
5. My first 30 seconds of cleanup did not notice `graphical-session.target` stop was canceled by `monitor365-graphical-helper-revive.path` and needed a second stop; the healer's stop list still lacks that path/service.

**What could you have done better?**

1. Prove the reachability of the user manager before interpreting "inactive" — one `systemctl --user --machine=lars@.host show-environment` as root in the first minute would have shown the healer was blind; the fix now has `user_bus_reachable` so a failed probe is a WARN, not "nothing to heal."
2. Check `pgrep -af 'bin/deploy|nh os switch'` and the newest `/var/log/systemnix-deploys/*.log` holder before any edit or deploy; I discovered the holder only after editing.
3. Write the healer fixture into the tree immediately instead of an ad-hoc `~/.cache/heal-fixture`; the first stub also had a bug (it checked the wrong state string and printed "could not stop") and I had to rerun it.
4. Avoid running `systemctl --user stop graphical-session.target` without checking its `Wants`/triggering path first; note that `monitor365-graphical-helper-revive.path` can cancel the stop.
5. Update the owning TODO rows and runbook in the same pass (the `--machine` fix is in tree, not deployed; the rows still read as open/unfixed with the old command form).
6. Verify a real fresh login/reset path end-to-end (we proved the owner's login succeeded at 18:57:36 and niri/dms active; we still have not simulated a stale-service restart with the fixed healer in the live PAM/preStart window).
7. Keep the ephemeral override clearly separate from durable config: the `/run` drop-in works now but is not a substitute for the failed deploy; a reboot reverts `display-manager` to the old deployed script and PAM stays old.

**What could you still improve?**

1. Land a successful deploy so `/etc/systemd` and `/etc/pam.d/sddm` carry the rebuilt healer (`/nix/store/72mxl…` pre-start; new PAM path) and remove the `/run` override after verification.
2. Add committed fixtures and negative legs for `display-manager-heal`: active greeter skipped, `closing` greeter reaped, stale niri/dms stopped, unreachable user bus WARNs, `graphical-session.target` stop, env scrub.
3. Decide what to do with the stuck `closing` greeter `c8` (do not kill it out from under the live desktop; reap via a restart later or let the next `display-manager` restart handle it).
4. Expand the healer's stop list/ordering to also cover `monitor365-graphical-helper-revive.path`/`monitor365-graphical-helper.service` (or prove target stop cannot be canceled) and log what it saw per user/session so an empty finding is distinguishable from a blind one.
5. Update `docs/agents/desktop.md` ("Display-manager session teardown") with the `--machine` bus fix, reachability WARN, env scrub and socket cleanup, and tick/annotate `docs/todo/desktop.md` rows 1320/1321 and 219/220 accordingly.
6. Add a runbook `docs/services/display-manager.md` with the recovery ladder: check seat/session state and `systemctl --user is-active niri.service`, stop stale units, `/run` drop-in semantics, restart-don't-kill, never kill a greeter under a live desktop.
7. Add a `pre-reboot`/eval guard or startup log that would surface a blind healer (e.g., user-manager bus unreachable) and a health/Gatus check for multiple DRM masters / `closing` greeter age.
8. Keep `nix flake check --no-build` / full-tree verification to be run once the shared-tree Home Assistant assertion is resolved; do not confuse that foreign assertion with this fix.

## a) FULLY DONE

1. **Diagnosed the live login failure from journal + `/proc`/systemd state.** `loginctl` had no valid lars session for `XDG_SESSION_ID=287`; stale `niri.service` PID `3994703` was active in `user@1000` with `XDG_SESSION_ID=287`, `XDG_VTNR=2`, `WAYLAND_DISPLAY=wayland-1`, `DISPLAY=:1`; `graphical-session.target` had been active since 2026-12-13. Two SDDM login attempts at 18:51:25 and 18:51:54 ended with `sddm-helper exited with 1` after `niri-session` starts, because `niri-session` refuses when `systemctl --user -q is-active niri.service` succeeds ("A niri session is already running" — confirmed from the deployed `/run/current-system/sw/bin/niri-session` lines).
2. **Identified why restarting `display-manager.service` did nothing for this class.** `display-manager` is SDDM only (`/etc/systemd/system/display-manager.service`); it does not own `user@1000.service`/`niri.service`. Its `ExecStartPre` runs `display-manager-heal`, but the deployed healer's `unit_active()`/`unit_stop()` run `XDG_RUNTIME_DIR=/run/user/1000 systemctl --user …` as root, which fails with `Operation not permitted`; `unit_active` returning non-zero was read as "inactive" and the healer logged `no stale session units — nothing to heal` (`journalctl -u display-manager` at 18:51:48 and 18:52:05).
3. **Restored the live desktop.** As the user-owning shell: unset `XDG_SESSION_ID`, `XDG_VTNR`, reset failed state; stopped `graphical-session.target` (needed a second stop after `monitor365-graphical-helper-revive.path` canceled the first job) and stopped `niri.service`, `dms.service`, `niri-session-manager.service`, `swayidle.service`, `helium.service`, `smart-audio.service`, `focus-new-windows.service`, `monitor365-graphical-helper.service`; trashed the leftover `niri.wayland-1.1199571.sock` and both `dms-migrate-1000-*.lock` files; verified no `niri --session` processes, `niri.service` inactive and user-manager env clean of stale session/display vars.
4. **Restored SDDM and verified the owner's login.** Restarted `display-manager.service` at 18:57:03 with the fixed pre-start (below); the owner logged in at 18:57:36: `session 14040` (lars, seat0, tty2), `niri.service` active (PID `4122997`), `dms.service` active. This is live proof the login blocker was removed.
5. **Fixed the healer in tree (`225236b79`, `3ac6e8c73`, `e966d1f6b`).** `scripts/display-manager-heal.sh` now: calls `systemctl --user --machine="${user}@.host"` in `unit_active`, `unit_stop`, `reset-failed`, `unset-environment`; has `user_bus_reachable()` and emits a WARN instead of silently claiming "no stale session units" when the user manager cannot be reached; passes `user` instead of `uid` to the unit helpers; unsets `XDG_SESSION_ID`, `XDG_VTNR`, `WAYLAND_DISPLAY`, `DISPLAY`, `XDG_SESSION_TYPE`, `XDG_CURRENT_DESKTOP`, `NIRI_SOCKET`; stops `graphical-session.target` before stopping listed stale units; cleans stale `/run/user/$uid/wayland-*`, `niri.wayland-*.sock`, `dms-migrate-$uid-*.lock` files; updated the survivor warning's manual fix command to `--machine=$user@.host`.
6. **Validated the healer.** `bash -n` and `shellcheck` on `scripts/display-manager-heal.sh` pass. Built `nix build --no-link --print-out-paths '.#nixosConfigurations.evo-x2.config.systemd.units."display-manager.service".unit'` twice; final build succeeded with healer `/nix/store/imkvl…` (then `/nix/store/…`) and pre-start `/nix/store/72mxlpric1f0h6cibinn6742afpqyhqn-unit-script-display-manager-pre-start/bin/display-manager-pre-start`; the Nix build's shellcheck also passed. Root reachability was proved with `sudo -n systemctl --user --machine=lars@.host is-active niri.service` (rc 3, inactive), and the built healer binary ran green as root.
7. **Proved the stale path with a stubbed fixture (ad hoc, not committed).** In `~/.cache/heal-fixture` with stubbed `systemctl`/`loginctl`/`wall`, the script printed `stale headless session unit(s): niri.service dms.service`, called `unset-environment`, stopped `graphical-session.target`, `niri.service`, `dms.service`, `reset-failed`, and printed `Healed: stopped niri.service dms.service for 'lars' — logins will work again` with rc 0.
8. **Made the next `sudo systemctl restart display-manager.service` use the fixed healer immediately.** Installed `/run/systemd/system/display-manager.service.d/override.conf` with `ExecStartPre=` and the new pre-start path; `systemctl daemon-reload`; `systemctl show display-manager.service -p ExecStartPre` confirms the drop-in path; restarted `display-manager` and verified `ExecStartPre` exited 0 and a new greeter session `c8` started. (This drop-in lives in tmpfs and dies at reboot; it is an interim bridge to the durable deploy.)
9. **Committed the fix sequence** in three daemon-swept commits (`225236b79`, `3ac6e8c73`, `e966d1f6b`), tree clean at 21:30 with my last commit at 19:01:01.

## b) PARTIALLY DONE

1. **Durable system configuration is NOT deployed.** The commit is in tree, and a pre-deploy battery ran but failed before switch: `2026-12-17_18-54-30.log` ended `=== Summary: 152 passed, 373 warnings, 2 failed ===`, `❌ DEPLOY BLOCKED`, `deploy exited code=1 at 2026-12-17 19:02:54 after 504s`. Failures: the memory-emergency-guard entry gate (`tripped inside the last 60 min`, 1334s ago) and `nixosConfigurations.evo-x2 evaluation failed` on `services.home-assistant` overview/label assertion `sensor.weight_change_in_7_days` (the same assertion also failed §11's toplevel dry-run at tree `3ac6e8c`). Neither is part of this fix; the Home Assistant assertion belongs to another session's in-flight edit. So the new healer is not yet the deployed `/etc/systemd` or `/etc/pam.d/sddm` path, and a reboot reverts the `/run` drop-in.
2. **PAM login path still points at the old healer.** `/etc/pam.d/sddm` line 6 is `pam_exec.so stdout /nix/store/aifrjy8…-display-manager-heal/bin/display-manager-heal …` — the fixed arg order from earlier commit `e6c634980` is live, but this is the old store path without the `--machine`/reachability/socket cleanup. Only the `display-manager` `ExecStartPre` drop-in was updated live. A login-time heal cannot stop a stale unit until the deploy lands.
3. **`closing` greeter `c8` remains on tty1.** After login `loginctl show-session c8 -p State -p Class -p Active` is `Class=greeter Active=no State=closing`; the live desktop works, so I deliberately did not kill it (README/runbook rule: a greeter kill under a live desktop can cycle SDDM's display and log the live session out). The fixed pre-start has `--reap-greeters` and would handle it on the next `display-manager` restart, but that reaping was not exercised live.
4. **Testing is partial:** targeted Nix unit build, `bash -n`, `shellcheck`, root `--machine` probe and a stubbed fixture passed; no `nix flake check` run (shared tree has the unrelated Home Assistant assertion), no committed fixture/negative-test leg, no test of the built healer against a live stale unit before stopping it manually, no PAM login test with the new script.
5. **Live state after fix is verified only on the current session** (niri/dms active, session 14040, env scrubbed, no `niri --session` leftovers before login); not proven across a logout/login cycle or reboot.

## c) NOT STARTED

1. Run the durable deploy after the Home Assistant `sensor.weight_change_in_7_days` assertion (and the guard window) clears; then verify `/etc/pam.d/sddm` and `display-manager` `ExecStartPre` point at the new healer and remove/confirm redundancy of the `/run` drop-in.
2. Commit a fixture script + `CASES=` negative legs for `display-manager-heal` (root bus reachable/unreachable, stale unit stop order, env scrub, socket cleanup, closing-greeter reap) and wire it into the repo test harness.
3. Update `docs/agents/desktop.md` (the `--machine` bus fix, false-negative WARN, env/socket cleanup, drop-in semantics, closing-greeter rule), `docs/todo/desktop.md` rows 219/220/1320/1321, and add a `docs/services/display-manager.md` runbook.
4. Eval-time pins for the healer rendered text/args (the TODO row 220 PAM order + `focus-new-windows` wants pins; plus a test that the healer calls `--machine`, or a fixture that exercises it).
5. Reap/verify `c8` through a future display-manager restart or reboot window; confirm no stale closing greeter after a fresh login.
6. Expand the healer stop list to cover `monitor365-graphical-helper-revive.path` / `monitor365-graphical-helper.service` (or prove the target stop cannot be canceled by them); my live cleanup needed a second `systemctl --user stop graphical-session.target` because `Stopping 'monitor365-graphical-helper.service', but its triggering units are still active: monitor365-graphical-helper-revive.path`.
7. Verify the new healer's reachability probe is actually executed as root under the real PAM auth phase, not only by direct `sudo` invocation.

## d) TOTALLY FUCKED UP (own mistakes, with what each cost)

1. **Edited the shared tree while another session's deploy was already running.** The deploy process (`pid 4059584`, log `2026-12-17_18-54-30.log`) started 18:54:07; my healer changes were committed at 18:55:07, 18:57:16 and 19:01:01. Its §11 evaluation later printed `[tree 3ac6e8c]` and failed on the eval assertion, so my edits were not the cause of its block, but I moved the tree under its battery and violated the pre-check discipline (`pgrep -af 'bin/deploy'`/newest log holder). Cost: a deploy battery ran against a moving tree and its §11 result could not have been trusted even without the foreign assertion.
2. **Relied on a healer that was silently blind.** The healer's `no stale session units — nothing to heal` was a false negative: root's `systemctl --user` over `/run/user/1000` failed and `unit_active`'s non-zero was treated as "inactive". I found the known row after the fact; the root-bus failure was reproducible earlier. Cost: extra diagnosis cycle and the owner's login remained broken until the manual cleanup.
3. **First ad-hoc fixture was wrong** (the stub tested the wrong state string and reported `Could not stop … survivors`), so the first "fixture" run did not prove the healed branch; I improved the stub and reran it. Cost: one extra loop, and the fixture was never written to the repo.
4. **My first live `graphical-session.target` stop failed/canceled** because `monitor365-graphical-helper-revive.path` kept a triggering unit active; I stopped it again and only later noticed the exact message. Cost: one extra command and an incomplete mental model of the graphical-unit pulls.
5. **No user session was killed by me this session** (the owner had no working desktop before; the live session `14040` succeeded after cleanup). The `c8` closing greeter was left untouched intentionally, which is correct under the runbook but leaves a known stale object on tty1.
6. **Did not update the TODO/docs files that already described this exact bug**, so the repository still says the root/user-bus fix is open and still recommends the broken manual form in one warning until a later pass.

## e) WHAT WE SHOULD IMPROVE

1. **Pre-flight deploy check first:** read `pgrep -af 'bin/deploy|nh os switch'`, newest `/var/log/systemnix-deploys/*.log` tail, and run `scripts/deploy-when-quiescent.sh --probe` before any edit with eval-relevant files; never edit during another battery.
2. **Fail closed, not "inactive", on a bus probe:** the new `user_bus_reachable` WARN is right; extend the same pattern to any helper that treats a failed `systemctl --user` query as a negative state.
3. **Keep a real fixture in the repo, not `~/.cache`:** commit the stub `PATH` fixture and run it in the same pass as the script edit; add negative legs for PAM arg order and healer reachability.
4. **Update the owning docs and TODO rows in the same pass** (desktop runbook, `docs/agents/desktop.md`, `docs/todo/desktop.md`, and the TODO queue) so the next session does not re-derive the root-bus failure or trust the old warning command.
5. **Handle the `closing` greeter as a first-class state:** either add a safe post-login/reap path that does not cycle a live session, or add a health check/runbook step that names `State=closing` and `Active=no`; never reap while a live desktop is up without owner approval.
6. **Make the stop list match the actual unit graph:** include/ignore `monitor365-graphical-helper-revive.path` deliberately; stop order should be target → trigger paths/services → compositor → followers, with a post-stop check that the target is inactive.
7. **Separate interim `/run` repair from durable change in the report/queue:** record the drop-in path and expiry (reboot), and track the pending deploy as a closure condition; do not call the fix durable until the store path in `/etc/systemd` and `/etc/pam.d/sddm` matches the new build.
8. **Test the real login path:** after the next deploy, one real login must log a `display-manager-heal` line with no `pam_exec … exit code 2`/silent no-op, stop no live session, and leave no `closing` greeter; then test a deliberate stale headless `niri.service` with `systemctl restart display-manager` in a controlled window.
9. **Write the runbook** `docs/services/display-manager.md` because `AGENTS.md` routes every service to one and this is the second display-manager outage narrative without a service runbook.

## f) Up to 50 things we should get done next

**Deploy and live proof (1–12)**

1. Wait for the shared-tree Home Assistant assertion (`sensor.weight_change_in_7_days`) and memory-emergency-guard window to clear, then run `nix run .#deploy` from a quiescent worktree.
2. Read back `/etc/systemd/system/display-manager.service` + `systemctl show display-manager -p ExecStartPre` for the new `/nix/store/72mxl…-unit-script-display-manager-pre-start` path (or the deploy's equivalent).
3. Read back `/etc/pam.d/sddm` for the new display-manager-heal store path and `stdout` before the module path.
4. Remove the temporary `/run/systemd/system/display-manager.service.d/override.conf` after confirming the deployed unit has the same pre-start, or keep it documented as a no-op if harmless.
5. Restart `display-manager` in a window with no live graphical session and verify `ExecStartPre` exit 0 and one greeter session.
6. Verify a fresh login produces a `display-manager-heal` journal line (not `exit code 2`, not a silent no-op) and no stale `closing` greeter remains.
7. Verify `systemctl --user show-environment` after login has the new session's `XDG_SESSION_ID`/`XDG_VTNR` and no leaked values from a previous session.
8. Prove the new healer from root under the real PAM/pre-start context by temporarily starting a non-graphical stale unit or with a controlled fixture in the real sandbox.
9. Confirm `/run/user/1000` has exactly the live `wayland-1`/`niri.wayland-*` socket set after login and no orphan `dms-migrate-*` locks.
10. Check `journalctl -u display-manager` for `Process crashed` after login; determine whether `c8`'s `closing` state recurs on every login.
11. Reboot in a planned window and verify the new login works from cold boot and the `/run` drop-in is not required (durable path only).
12. Run `nix flake check --no-build --all-systems` or the repo gate on a clean tree after the foreign assertion clears.

**Healer correctness and unit graph (13–27)**
13. Tick/update `docs/todo/desktop.md` row 1320 (root/user-bus stop path now fixed in tree) with commit hashes and deploy state.
14. Update row 1321 (fixture/negative legs) with the new fixture once committed; keep it open until the fixture lands.
15. Update row 219/220 rows with the new `--machine` form and the socket cleanup.
16. Add `monitor365-graphical-helper-revive.path` and `monitor365-graphical-helper.service` behavior to the healer design: either stop them in the stale branch or explicitly document why not.
17. Test whether stopping `graphical-session.target` with a live `monitor365-graphical-helper-revive.path` is canceled in a fresh session; make the healer stop the path first if needed.
18. Add a per-user "seen" log line (number of sessions, units checked, bus reachable) so `nothing to heal` is distinguishable from blind.
19. Add a dry-run/verbose flag or test-only output to `display-manager-heal.sh` so fixtures can assert every planned stop without touching real units.
20. Add a check that after stop, `graphical-session.target` is inactive and no `niri --session` process remains; warn if survivors remain.
21. Add `--machine` fallback strategy (`sudo -u`/`runuser`) documentation for hosts where `machine@.host` is unavailable.
22. Prove the healer handles a user with no home/session manager (`/run/user/<uid>` absent) without a new warning.
23. Prove the healer does not reap/modify a live graphical session (active session early-return already exists; add a fixture leg).
24. Prove the healer ignores non-listed user units and does not touch another user's processes.
25. Re-check `--reap-greeters` on a healthy active greeter (must skip `State=active`) in a fixture and on the next safe restart.
26. Re-check `--reap-greeters` on a synthetic `closing` greeter fixture (loginctl stub) and confirm it terminates/stops scope and warns on survivor.
27. Check the healer script's `rm -f` cleanup glob cannot match a live socket directory or another user; add a guard (`uid`/runtime dir) if needed.

**Tests and pins (28–37)**
28. Commit the stubbed `PATH` fixture for `display-manager-heal` (currently `~/.cache/heal-fixture` is disposable).
29. Add a `CASES=` negative-test group entry for the healer script shell behavior.
30. Add an eval assertion that the rendered PAM line has `stdout` before `${healBin}` (TODO row 220).
31. Add an eval assertion that `focus-new-windows` has no `niri.service` `wants` (TODO row 220) if not already present.
32. Add a fixture for `user_bus_reachable` false path asserting the WARN text and rc 0.
33. Add a fixture for the env-scrub command containing all seven variables.
34. Add a fixture asserting `unit_stop graphical-session.target` precedes `unit_stop niri.service` in the call log.
35. Add a fixture asserting stale socket/lock cleanup uses the user's `/run/user/<uid>` only.
36. Add a fixture for the `survivors` WARN path and updated `--machine=$user@.host` manual command.
37. Add a unit-level check that `display-manager-heal` survives a missing `jq`/`loginctl` (or ensure runtimeInputs covers every invoked binary).

**Docs and backlog (38–50)**
38. Write `docs/services/display-manager.md` runbook (diagnosis, recovery ladder, do-not-kill rule, drop-in semantics, healer hook sites).
39. Update `docs/agents/desktop.md` "Display-manager session teardown" with the root/user-bus false negative and new `--machine` fix.
40. Update `docs/agents/desktop.md`/`docs/agents/systemd.md` with the "`inactive` from a failed user-bus probe is not state" rule.
41. Record the `/run` drop-in and its expiry in the status/todo surface until the deploy lands.
42. Add a note about `c8` (`State=closing`, `Active=no`) and how the next restart/reap should clear it.
43. Update the TODO queue one-liner for this work only if intake control allows; otherwise keep the report as the source and annotate existing rows.
44. Add a CHANGELOG/FEATURES note only if house rules require it for a healer fix (likely no feature row, but mention in the desktop doc).
45. Consider a health metric for `closing` greeter sessions older than N seconds and for >1 DRM master on `card1`.
46. Add a Gatus check/alert for a `closing` greeter session when a user session is active (read-only probe, no kill).
47. Add a `pre-reboot-check` advisory for a `closing` greeter session before planned reboot.
48. Investigate why `sddm-greeter-qt6` enters `closing` right after login on this generation (does it always happen with this theme/version? compare journal from healthy logins).
49. Decide whether `niri-session`'s stale-session check should also look at seatless sessions (can't patch upstream; document the wrapper behavior).
50. Review the in-flight deploy failure and track the Home Assistant assertion as its own owner/session item; confirm it is not related to this display-manager fix.

## g) Questions for the owner (things I cannot figure out myself)

1. **Should I reap the stuck `closing` greeter `c8` now?** It is holding tty1 while your desktop is live on tty2; reaping it requires a `display-manager` restart or reboot (a direct greeter kill is the class that logged a live session out before). Do you want a planned restart/reboot window now, or leave it until the next natural restart/deploy?
2. **When should the durable deploy land?** The shared tree currently fails eval on the unrelated Home Assistant `sensor.weight_change_in_7_days` assertion (and the memory-emergency-guard gate), so my healer fix cannot be deployed yet. Should I wait for that owner/session to clear it and then deploy this branch, or do you want me to coordinate/hold until a specific deploy window?
3. **Scope of the follow-up work:** do you want me to commit the healer fixture/negative-test pins, update `docs/agents/desktop.md` + `docs/todo/desktop.md` + write `docs/services/display-manager.md` in the next turn, or keep this session's change surface to the live fix and leave documentation/tests for a dedicated pass?

## h) Harvest log (§f, updated 2026-12-18 06:40 CET)

**HARVESTED:** the direct follow-ups were carried into the existing rows instead of minting new queue rows (intake control): `TODO_LIST.md` + `docs/todo/desktop.md` row 1320/219 (the `--machine` healer fix, now in tree with the proof commands), row 1321/220 (the eval pins, the 30-check fixture `scripts/test-display-manager-heal.sh`, `checks.x86_64-linux.display-manager-heal-selftest`, and the `displaymanager` negative legs), and row 1332/205 (the desktop runbook and agent reference now carry the recovery ladder; the Gatus half stays open). `docs/services/display-manager.md` is the new runbook. Still not harvested because they are not owner-actionable yet: the durable deploy (blocked by the shared tree's stale vendorHashes and the unrelated Home Assistant assertion), the `c8` closing-greeter decision, and the Gatus/closing-greeter observability rows; they remain in §f above.
