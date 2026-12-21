# The desktop is back: the healer meant to clear a seatless session failed on a systemctl option that does not exist; fixed in tree, not deployed (2026-12-21 11:01)

The state at 11:01 on 2026-12-21, on `adf9106cc`. Live generation `system-1078-link` (`/nix/store/9iyrv4f8d7qlvalkamn29f72ckdca3ic-nixos-system-evo-x2-27.05.20261216.23bf328`). The owner logged in at 10:33:41 (niri active on `tty2`, `seat0`, session 2199); the desktop is working again.

**The ask.** "fix my desktop!" after `systemctl restart display-manager.service` printed `display-manager-heal: could not fix a stale graphical session for 'lars' (niri, dms, swayidle, helium)` twice. Then: why could the restart not fix it? Then this status report.

**In one paragraph.** A deploy whose log is `2026-12-21_09-36-52.log` reexecuted the user manager at 09:51:30 and stopped `niri` while `graphical-session.target` stayed active; `niri` came straight back headless (`ConditionEnvironment=XDG_SESSION_ID` passed because the user manager still carried the old, sticky `XDG_SESSION_ID`), and `dms`, `swayidle`, `helium`, `focus-new-windows` and the monitor365 helper came back with it. At 10:10 the owner restarted the display manager; the pre-start healer correctly found four stale units, but its stop call passed `--job-timeout=8s` to `systemctl`, which does not have that option (systemd 262 answers `unrecognized option '--job-timeout'`, exit 1). The error went to `/dev/null` and the stop never reached the user manager. I stopped the stale units by hand from the user bus, scrubbed the leftover session variables, stopped the monitor365 helper whose path unit kept reviving it, restarted the display manager (greeter up 10:13:59), and the owner logged in at 10:33:41. The script and its fixture test are fixed in the tree (`adf9106cc`); the live healer still carries the old flag until a deploy replaces it.

## Timeline (all times CET, 2026-12-21)

| Time        | Event                                                                                                                                                                                                                                                                                                                                               |
| ----------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 09:36:52    | Deploy log `2026-12-21_09-36-52.log` starts (another session's work).                                                                                                                                                                                                                                                                              |
| 09:51:30    | `niri-session-manager` and `niri` are stopped by a `switch-to-configuration` reexecution of `user@1000`; `niri` is started again at 09:51:32 with no seat and logs `error doing early import: Error::DeviceMissing` every second. `graphical-session.target` stays active since 2026-12-20 20:12:00.                                                  |
| 09:51:31-36 | `dms`, `swayidle`, `helium`, `focus-new-windows`, `monitor365-graphical-helper`, `keepassxc`, `polkit-gnome`, `xdg-desktop-portal*` restart under the still-active target.                                                                                                                                                                         |
| 10:05:00    | That deploy ends `code=3` (10 FAIL lines, including `cvagent.home.lan → auth gateway broken`); not investigated here.                                                                                                                                                                                                                               |
| 10:10:00    | Owner runs `systemctl restart display-manager.service`. Greeter starts.                                                                                                                                                                                                                                                                             |
| 10:10:13    | Healer logs the four stale units, tries to stop `graphical-session.target` and each unit, then reports `Could not stop niri.service dms.service swayidle.service helium.service`. Owner's login at 10:10:12 bounces (`sddm-helper exited with 1`); greeter crashes at 10:10:24.                                                                     |
| ~10:12-10:13| I stop `graphical-session.target` (first try with `timeout 20 systemctl --user stop …` was canceled when `timeout` killed the client; the second try returned rc=0), stop `niri.service` (rc=0), then stop the monitor365 helper and its revive path, unset the session env vars, run `reset-failed`. |
| 10:13:59    | `display-manager.service` restarted cleanly as root; the SDDM greeter is up on `tty1`/X `:0`.                                                                                                                                                                                                                                                     |
| 10:33:41    | Owner logs in; `niri.service` active with a real session (`2199`, `lars`, `seat0`, `tty2`). `graphical-session.target`, `dms`, `swayidle`, `helium` are active again as the live session.                                                                                                                                                            |

## Where everything is

| Piece                                             | Where                                 | State                                                                                                       |
| ------------------------------------------------- | ------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| Live desktop                                      | evo-x2, session 2199, tty2, seat0     | working; owner logged in 10:33:41                                                                           |
| `scripts/display-manager-heal.sh`                 | tree, `unit_stop` + wait loop         | fixed; `--no-block stop` and an 8s is-active poll (was `--job-timeout=8s`)                                 |
| `scripts/test-display-manager-heal.sh`            | tree                                  | stub rejects `--job-timeout`, matches `--no-block stop`; 30 checks pass                                     |
| Commit                                            | `adf9106cc` (auto-commit, 2 files)    | daemon swept the two edits 10:36:48                                                                         |
| Deployed healer                                   | `/run/current-system` generation 1078 | still the old script with the invalid flag until a deploy                                                   |
| `--job-timeout` origin                            | `1cfd5fdae` (2026-12-18 06:27)        | the commit that called itself "fix display-manager heal" introduced the flag                                |
| Deploy log of the switch that broke the session   | `/var/log/systemnix-deploys/2026-12-21_09-36-52.log` | exit code 3, 1688 s; smoke failures observed, not triaged here                              |

### Evidence

- `journalctl -u display-manager.service --since "2026-12-21 10:05:00"` — the healer's messages, login bounce, greeter crash.
- `journalctl --user --since "2026-12-21 09:50:30" --until "2026-12-21 09:52:30"` — the reexecution and the headless restart.
- `journalctl --since "2026-12-21 10:10:12" --until "2026-12-21 10:10:20"` — one `systemd-stdio-bridge --user` run per `--machine=lars@.host` call, 13 calls, no stop.
- `sudo systemctl --user --machine=lars@.host --job-timeout=8s stop healtest` → `systemctl: unrecognized option '--job-timeout'`, rc=1, unit still active; the same stop without the flag works (rc=0).
- `systemctl --help | grep -i timeout` → nothing; `systemd-run --help | grep job-timeout` → the option belongs to `systemd-run`.
- `scripts/test-display-manager-heal.sh` → `PASS: 30 checks`; `bash -n` on both scripts passes.

### a) Fully done

1. Live repair: stopped the stale `graphical-session.target` and `niri.service`, stopped `dms`, `swayidle`, `helium`, `focus-new-windows`, `keepassxc`, `polkit-gnome` and the monitor365 helper + revive path, unset the session env (`XDG_SESSION_ID`, `XDG_VTNR`, `WAYLAND_DISPLAY`, `DISPLAY`, `XDG_SESSION_TYPE`, `XDG_CURRENT_DESKTOP`, `NIRI_SOCKET`, `XDG_SESSION_CLASS`, `XDG_SESSION_DESKTOP`, `XDG_SESSION_PATH`), removed `reset-failed` entries, restarted `display-manager`, confirmed the greeter came up and the owner could log in.
2. Root cause of the failed heal, proven with the real systemd 262: `systemctl` has no `--job-timeout` option; the script's `unit_stop()` sent it, `systemctl` rejected it before contacting the user manager, and `>/dev/null 2>&1 || true` hid it.
3. Explained why `is-active` still found the units: it uses no invalid option and `--machine=lars@.host` is reachable as root (0.16 s); only the stop path was broken.
4. Fixed `scripts/display-manager-heal.sh`: `unit_stop` now sends `--no-block stop`; after stopping, the healer polls `is-active` every 0.25 s for up to 8 s before the survivor verdict.
5. Fixed `scripts/test-display-manager-heal.sh`: the stub `systemctl` now rejects `--job-timeout` the way the real one does and accepts `--no-block stop`; assertions and the `--machine` guard were updated. 30 checks pass; `bash -n` passes for both scripts.
6. Confirmed the owner is back in a real session (niri active since 10:33:41, session 2199, `seat0`, `tty2`) and the stale session is gone.

### b) Partially done

1. The healer fix is in the tree (`adf9106cc`) but not deployed; the live generation still runs the old script, so another display-manager restart before a deploy would fail the same way.
2. The fixture test proves the script's call shapes against a stub, not the real `systemctl` option parser; it was not run through the Nix check derivation (`checks.x86_64-linux.display-manager-heal-selftest`) nor `nix flake check`.
3. The report's follow-ups are not harvested into `TODO_LIST.md` or a `docs/todo/*.md` library (deliberately, because the owner asked for a report and then instructions).
4. The exact reason the first `stop graphical-session.target` hung past 20 s is not established; the second attempt completed in under 2 s.

### c) Not started

1. Deploy the fixed healer; prove the live generation carries `--no-block stop` and run the heal for real on a stale unit.
2. Run `nix build .#checks.x86_64-linux.display-manager-heal-selftest` (and a targeted eval) on the tree at or after `adf9106cc`.
3. Update `docs/services/display-manager.md` and `docs/agents/desktop.md` with this failure mode (a `systemctl` option that does not exist, hidden by redirects, and the `--no-block` + poll replacement).
4. Decide whether the deploy-switch headless restart (switch reexecuting the user manager and restarting niri while `graphical-session.target` stays active) needs a prevention (for example not restarting `niri` from the switch, or scrubbing the env before the restart).
5. Triage the deploy `2026-12-21_09-36-52.log` that ended code=3 with 10 smoke failures (the `cvagent.home.lan` auth gateway failure is one named line).
6. `CHANGELOG.md` / `FEATURES.md` rows for the healer fix, and a `TODO_LIST.md` row.

### d) What went wrong / what I forgot

1. **The deployed healer had been unusable for stops since `1cfd5fdae` (2026-12-18) and nothing caught it.** The fixture stub's default branch answered 0 to every command, including an invalid flag; the test's assertions only matched the invented flag. The same commit shipped this with a name saying it fixed the healer.
2. **I trusted `unit_stop`'s option when reading the script the first time.** I read `--job-timeout=8s stop` and assumed it was valid; I did not run `systemctl --help` or a stop as root until the second question. Running the exact manual command early would have shown the error in one call.
3. **The healer hides its own errors.** Its stop calls send stderr to `/dev/null`, so the journal only showed the generic "could not stop" warning; the actual message `systemctl: unrecognized option '--job-timeout'` was invisible for the whole incident.
4. **My first stop used `timeout 20 systemctl --user stop graphical-session.target`.** Killing the client canceled the job (`Job for graphical-session.target canceled.`) and left the target active; the retry without the outer timeout succeeded. I wasted one round learning what systemd does when the client dies.
5. **The stale session was created by a deploy's switch, not by the display-manager restart.** I only connected that at report time: `switch-to-configuration` at 09:51:30 reexecuted the user manager and stopped `niri`, the target stayed active, and the sticky `XDG_SESSION_ID` satisfied `ConditionEnvironment=XDG_SESSION_ID`, so the compositor came back without a seat. The existing scrub unit only runs on target teardown, which never happened.
6. **The heal script unsets only six variables.** `XDG_SESSION_CLASS`, `XDG_SESSION_DESKTOP` and `XDG_SESSION_PATH` were still in the user manager environment when I looked; I removed them by hand, the script does not.
7. **The healer's survivor check only inspects the configured unit list.** It reported only the four units; it does not check that `graphical-session.target` itself went inactive, nor any other `PartOf` unit.
8. **I called the desktop fixed before explaining the heal failure**, and the owner had to ask why the restart failed me — the diagnosis should have come with the repair.
9. **I did not verify `display-manager-heal` as root end to end** (the path PAM uses), because the stale units were already gone; the fix is proven by the stub and by the manual flag check, not by a live heal run.
10. **The deploy that carried the new generation ended code=3** (10 FAIL lines; `cvagent.home.lan → auth gateway broken` among them). Not investigated; it is another session's deploy, but it is also the switch that took the desktop down.

### e) What we should improve

1. Make the fixture `systemctl` stub reject any unknown option instead of `*) exit 0`, and add one leg that runs the script's call forms against the real binary's option parser (`systemctl --help` or a throwaway `systemd-run` unit) so a flag invented in a test cannot pass again.
2. Stop swallowing stderr in the healer: capture the output of each `stop` and print it in the WARN when a unit survives, so the next failure diagnoses itself in the journal line.
3. Scrub the whole session variable set (`XDG_SESSION_ID`, `VTNR`, `TYPE`, `CLASS`, `DESKTOP`, `PATH`, `WAYLAND_DISPLAY`, `DISPLAY`, `NIRI_SOCKET`), not a hand-picked six.
4. Check `graphical-session.target` itself is inactive in the survivor verdict, not only the four listed units.
5. Treat "a user-unit restart during `switch-to-configuration` leaving `graphical-session.target` active" as its own preventive problem: the sticky `XDG_SESSION_ID` defeated the unit's defense-in-depth condition. The scrub unit belongs on the target's teardown, but the switch does not tear the target down.
6. Use `--no-block` plus a bounded wait everywhere a heal hook must not block a PAM conversation; avoid client-side `timeout` on `systemctl` jobs.
7. Run the new selftest through its Nix derivation and a scoped eval before claiming the change is proven; the direct `bash` run is a fixture check only.
8. Land the runbook note in `docs/services/display-manager.md` while the evidence is fresh.
9. Harvest the open items below into the TODO system once the owner decides; the report alone is not the queue.

### f) Up to 50 things to get done next

1. Run `nix build --no-link .#checks.x86_64-linux.display-manager-heal-selftest` on `adf9106cc` (or newer).
2. Run `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` to confirm the tree still evaluates with the script change.
3. Deploy the healer fix when the deploy gates allow, and confirm the new `/run/current-system` carries the `--no-block` script.
4. After deploy, exercise `display-manager-heal --user lars --unit …` from the system path and read the journal.
5. Prove the live heal on a deliberately started user unit during a logout window (or a test unit with a copied list) before trusting the next lockout.
6. Add `XDG_SESSION_CLASS`, `XDG_SESSION_DESKTOP`, `XDG_SESSION_PATH` (and any other session vars) to the healer's `unset-environment` line.
7. Make the healer report the stderr of a failed stop in its WARN line.
8. Change the fixture stub's `*)` branch to reject unknown subcommands/options.
9. Add a fixture leg that a real `systemctl --help`-checked option list is used (or a `systemctl` invocation against a fake user bus that validates flags).
10. Have the healer check `graphical-session.target` is inactive, not only the stale units.
11. Consider adding `monitor365-graphical-helper.service` and `monitor365-graphical-helper-revive.path` to the healer's session unit handling; the revive path restarted the helper during my stop attempt.
12. Investigate why `stop graphical-session.target` took over 20 s the first time; capture `systemctl list-jobs` during a stop on a populated session.
13. Reproduce the 09:51 headless restart in a VM or scratch user manager: `switch-to-configuration` reexecution + active `graphical-session.target` + sticky `XDG_SESSION_ID`.
14. Decide whether `niri.service` should not restart during a switch, or whether the scrub must run before a reexecution.
15. Check the `niri-zombie` Gatus check and the `niri_zombie` metric for the 09:51-10:13 window; why did the lockout sit 20 minutes without a page?
16. Triage `/var/log/systemnix-deploys/2026-12-21_09-36-52.log` (exit code 3, 10 FAIL lines, `cvagent.home.lan` auth gateway broken) or hand it to the owning session.
17. Confirm the current live session is fully healthy (dms, swayidle, helium, keepassxc, monitor365-helper, portals, xdg-desktop-portal).
18. Check `~/.local/share/niri-session-manager/session.json` window count after the login; the healer's 50-window storm warning did not fire at 10:10.
19. Review `docs/services/display-manager.md` (added 2026-12-18) and correct any "healer works" statements that the deployed flag contradicted.
20. Add the `--job-timeout` incident to `docs/agents/desktop.md`'s display-manager teardown section.
21. Decide on a `CHANGELOG.md` row for the healer fix.
22. Harvest at least the deploy-gate and headless-restart items into `docs/todo/desktop.md` and `TODO_LIST.md` when instructed.
23. Check whether any other repo script passes an option to `systemctl` that does not exist (a grep for `systemctl .*--` in `scripts/` and `modules/`).
24. Consider an eval-time or CI check that every `systemctl` flag used in scripts appears in `systemctl --help`.
25. Verify the healer's PAM hook ordering (`stdout` before the path) still passes its assertion after the file edit.
26. Run `shellcheck` in the Nix `writeShellApplication` shape on the changed script (the build does this with optional checks on).
27. Format the two changed shell files if `nix fmt` is the norm for this repo (check `git status` after).
28. Verify the daemon's auto-commit `adf9106cc` contains only the two intended files (it does: 2 files, 28 insertions, 11 deletions) and no other session's work.
29. Run `nix flake check --no-build` when the box is quiet, or a targeted check of the modules that import the healer.
30. Add a post-deploy smoke line that greps the deployed healer for `--job-timeout` and fails if present.
31. Add a regression leg that the healer's script text contains no `--job-timeout` and contains `--no-block`.
32. Document in the runbook the manual recovery I used: `systemctl --user stop graphical-session.target`, `stop niri.service`, unset env, stop the monitor365 helper/path, `reset-failed`, `systemctl restart display-manager.service`.
33. Check whether the healer's `graphical_session_of` awk sees session 2199 correctly (owner logged in) — it reads `list-sessions` columns; the live run before login saw none.
34. Check why `sddm-helper` at 10:10:12 logged `[PAM] Preparing to converse...` three times and exited 1 — capture the `niri-session` stderr on a failed login for the runbook.
35. Decide whether the healer should also remove `/run/user/1000/dms-*.sock`/`dms-*.pid` files for dead DMS pids; the DMS lock files remained from the stale run.
36. Review the sleep-unit/helper start in the 09:51 log: `systemd[1918]` "We couldn't coldplug niri.service, proceeding anyway: No such device or address" — decide if that line is expected at reexecution.
37. Confirm the deploy at 09:36 was the only deploy running; `pgrep` shows none now, generation is 1078.
38. Check whether the live generation's `/etc/pam.d/sddm` has the healer pre-start wired to the new script path (it should, same binary path, script changed in store only on deploy).
39. Ask the owner whether to hold the deploy until the smoke-failure deploy is fixed or deploy only the healer fix.
40. Record the timeline in the incident log/status README index if the docs gate requires a row.
41. Verify a display-manager restart while the owner is in a live session does not kill the session (the healer leaves live sessions untouched; `graphical_session_of` should return 2199).
42. Check `loginctl show-session 2199 -p Type -p Seat -p State` after login for the report's "live session" proof.
43. If deploying, measure whether the healer's `--no-block` + poll keeps PAM auth under its previous latency.
44. Review whether `unit_stop` returning nonzero for `--no-block` is meaningful; with `--no-block` a failed enqueue is the only error, so also verify the job exists.
45. Add a test leg for the 8 s wait loop timing (mock active then becomes inactive) so the poll logic is pinned.
46. Check the freeze guard/PSI state before firing any deploy (the box was under Hydra/eval load earlier today).
47. Keep the failed deploy log and this report's evidence paths; do not delete.
48. Mark the daily/weekly todo if these items get numbers.
49. Recheck the live system after the next deploy: `systemctl --user show-environment` must have no `XDG_SESSION_ID` when no seat exists.
50. Update this report or add an addendum after deploy with the deployed generation and live heal result.

### g) Questions for the owner

1. **Deploy the healer fix now or wait?** The change is in the tree and the fixture passes; deploying runs the full battery and may restart user units (the 09:51 switch is what started this incident), and the previous deploy ended code=3 with 10 smoke failures. Wait for a calm window / the other session's fix, or fire when gates clear?
2. **Should I triage the 09:36 deploy's exit-code-3 smoke failures** (`cvagent.home.lan → auth gateway broken` and the other 9 FAIL lines), or is that another session's job?
3. **Should the follow-ups be harvested now** into `TODO_LIST.md` and `docs/todo/desktop.md` (I left them only in this report because you asked for a report and then instructions), and does the headless-restart-from-switch prevention deserve its own investigation before the next deploy?
