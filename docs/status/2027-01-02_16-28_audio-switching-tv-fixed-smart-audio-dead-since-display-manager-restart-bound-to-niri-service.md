# Audio switching to the TV fixed: smart-audio dead since the 2026-12-31 display-manager restart, now bound to niri.service

**Date:** 2027-01-02 16:28 CET
**Host:** evo-x2
**Scope:** audio routing (`modules/nixos/desktop/smart-audio.nix`, live user systemd unit, docs/agents/desktop.md). Nothing else researched.
**Outcome headline:** Audio is back on the TV (HDMI 3 / `output:hdmi-stereo-extra2`, node 65, vol 0.98); root cause was `smart-audio.service` stopped with the old graphical session at 2026-12-31 07:23 and never restarted when niri came back at 07:24:42, because `graphical-session.target` stayed active while its `PartOf=graphical-session.target` units were stopped. Unit lifecycle now binds to `niri.service` (in tree, not yet deployed; carried live by a user drop-in + wants symlink until the next deploy).

## 1. Evidence and timeline

| Time | Event | Evidence |
| --- | --- | --- |
| 2026-12-31 07:23:36 | Another session (PWD `/home/lars/projects/bank-sync`) ran `sudo systemctl restart display-manager.service` | `journalctl _COMM=sudo` |
| 2026-12-31 07:23:43 | All `WantedBy=/PartOf=graphical-session.target` units stopped (smart-audio, focus-new-windows, offline-banner, sev1-overlay, shutdown-overlay, dms, helium, keepassxc, …) | `journalctl --user` |
| 2026-12-31 07:23:43 | `smart-audio.service` `Stopping`/`Stopped`; `InactiveEnterTimestamp=Thu 2026-12-31 07:23:43 CET` | `systemctl --user show smart-audio.service` |
| 2026-12-31 07:24:42 | New `niri.service` started | `journalctl --user -u niri.service` |
| 2026-12-31 07:24:42 | `graphical-session-pre.target` reached again; `graphical-session.target` did NOT transition (`ActiveEnterTimestamp` stayed `Wed 2026-12-30 19:52:20 CET`, `InactiveEnterTimestamp` stayed `2026-12-30 16:30:19`) | `systemctl --user show graphical-session.target` |
| 2026-12-31 07:24:44 | New niri active; smart-audio never started (not failed: cleanly `inactive`, so the failed-unit monitor stayed silent) | unit state |
| 2027-01-02 16:0x | Live probe: focused Helium (YouTube) on workspace `chat`, output DP-2 (TV); default sink was node 37 `alsa_output.pci-0000_c6_00.1.hdmi-stereo-extra1` (HDMI 2, DP-1 monitor); `smart-audio.service` inactive | `wpctl status`, `niri msg --json focused-window/workspaces` |
| 2027-01-02 16:04:45 | Removed stale interim drop-in + script, started `smart-audio.service`; log: `Switching to DP-2 (device=67 profile=output:hdmi-stereo-extra2)`, `Audio routed to DP-2 (node 65)` | `journalctl --user -u smart-audio.service` |
| 2027-01-02 16:04:45+ | Sink 65 (HDMI 3 / TV) is default, vol 0.98; Helium streams 43/94 followed to the new sink; default configured sink `…hdmi-stereo-extra2` | `wpctl status`, `pw-dump` |

Secondary findings from the same state:
- The stale 2026-12-04 interim drop-in `~/.config/systemd/user/smart-audio.service.d/90-interim-settle.conf` was STILL present and overriding `ExecStart` to `~/.local/share/systemnix/smart-audio-interim/smart-audio-daemon`. Content differed from the deployed store script (`/nix/store/6wznyyibh64ycmcny8gm5bhi5fnz4xm8-smart-audio-daemon/bin/smart-audio-daemon`) only in the shebang (`/run/current-system/sw/bin/python3` vs the pinned store python) — functionally identical, but stale state that had been left for a month.
- `focus-follows-mouse` IS rendered live (`~/.config/niri/hm.kdl:31`, plus `warp-mouse-to-focus` line 30).
- Same teardown left four other session units inactive (not audio): `focus-new-windows.service`, `offline-banner.service`, `sev1-overlay.service`, `shutdown-overlay.service`.

## a) FULLY DONE

1. Live diagnosis of why audio did not follow focus to the TV (inactive service, sink on DP-1, focus on DP-2) and the 2026-12-31 07:23 display-manager restart chain.
2. Removed stale interim drop-in `~/.config/systemd/user/smart-audio.service.d/90-interim-settle.conf` and `~/.local/share/systemnix/smart-audio-interim/` (trash), `daemon-reload`; live unit now runs the deployed store script (`/nix/store/6wznyy…-smart-audio-daemon`).
3. Started `smart-audio.service` live; audio routed to TV (`output:hdmi-stereo-extra2`, node 65, vol 0.98); Helium stream followed; service active with clean journal.
4. Edited `modules/nixos/desktop/smart-audio.nix`:
   - unit `after`/`partOf`/`wantedBy` changed from `graphical-session.target` to `niri.service` (with comment explaining the 2026-12-31 incident);
   - `find_niri_socket()` now validates candidates (newest first) with `niri msg --json workspaces` and skips stale `niri.*.sock` paths;
   - `main()` waits up to `DEVICE_WAIT_SEC` (120 s) for an answering niri IPC socket instead of exiting on the first miss.
5. Verified the module change: `nix-instantiate --parse` OK; extracted Python `py_compile` OK; live `find_niri_socket` test OK; dead/stale socket stub test returns `None`; daemon derivation built (`/nix/store/7k97…-smart-audio-daemon`); evo-x2 toplevel eval green (`/nix/store/fakk2wh1ab…-nixos-system-evo-x2-27.05.20261231.11059ad.drv`), unit options render `{"after":["niri.service","pipewire.service","wireplumber.service"],"partOf":["niri.service"],"wantedBy":["niri.service"]}`.
6. Added runtime interim binding so the fix survives the next session restart before a deploy: `~/.config/systemd/user/smart-audio.service.d/10-niri-binding.conf` (`PartOf=niri.service`, `After=niri.service`) + `~/.config/systemd/user/niri.service.wants/smart-audio.service` symlink; `daemon-reload`; verified `niri.service` Wants includes `smart-audio.service` and `PartOf`/`After` include `niri.service`.
7. Restored the other four session units left dead by that teardown (manual `systemctl --user start`): `focus-new-windows`, `offline-banner`, `sev1-overlay`, `shutdown-overlay` — all active.
8. Updated `docs/agents/desktop.md`: removed the stale interim-drop-in note and added the 2027-01-02 lifecycle-incident/fix bullet.
9. Auto-commit daemon swept the edits: `0bb1cead5` (smart-audio.nix) and `165b30716` (docs/agents/desktop.md); working tree clean at report time.

## b) PARTIALLY DONE

1. **Durable unit binding is not deployed.** Live `/etc/systemd/user/smart-audio.service` still carries `WantedBy=/PartOf=graphical-session.target`; only the user drop-in + wants symlink carry the `niri.service` binding right now. Needs a normal deploy (`nix run .#deploy`) to make it generation-owned.
2. **Other session units** (`focus-new-windows`, overlays) are only restored by hand; still `PartOf=/WantedBy=graphical-session.target` in tree and will die again on the same session teardown class.
3. **No in-tree regression test** for smart-audio socket selection / settle logic (ad-hoc Python test only; old stub harness remains in `~/.cache/systemnix-smart-audio/` from 2026-12-04).
4. **Live DP-1↔DP-2 switch not exercised** (would tear the ALSA sink and interrupt the playing video); only the startup switch `extra1 → extra2` and current state were verified.
5. **Audibility not confirmed by tone**: routing, default sink, stream attach and volume 0.98 verified; no test sound played.

## c) NOT STARTED

1. Deploy the tree changes (last deploy log `2027-01-02_09-06-15.log`: 256 PASS / 7 FAIL / exit 3 on a NEW post-deploy smoke failure `stargazer-log.home.lan → auth gateway broken`, so a deploy did switch today but the battery was red at the end).
2. Remove the interim user drop-in + `niri.service.wants` symlink after the deploy and prove `DropInPaths` is empty and `systemctl --user show smart-audio.service -p WantedBy` lists only `niri.service`.
3. Add a flake check/selftest for the daemon (settle window, cooldown, profile-already skip, stale-socket rejection, socket wait).
4. Bind the other four session units to `niri.service` (or establish a shared session-binding rule).
5. Root-cause the `graphical-session.target` “active but wants stopped” state: exact systemd transaction that stopped its wants without updating its state was not proven (no debug-level capture was running). Leading hypothesis: `niri-shutdown.target` conflict stop + a still-wanting unit (portals were restarted during teardown) left the target active.
6. Monitoring blind spot: `system_user_units_failed` alerts on FAILED units, not on a session-wanted unit that is cleanly `inactive`; no check caught smart-audio dead for two days.
7. No `TODO_LIST.md` / domain-library row or `docs/DOMAIN_LANGUAGE.md` addition for the niri-bound session unit rule.
8. Daemon still exits on event-stream EOF and waits `RestartSec=30s`; a reconnect loop would close the gap on niri restart without `PartOf` propagation.
9. Cleanup of my scratch files `/tmp/sa-extracted.py`, `/tmp/sa-tree.py` (tmpfs, will vanish).
10. No metrics for audio routing (`smart_audio_switches_total`, current output) as proposed in the 2026-12-04 report §f.25.

## d) TOTALLY FUCKED UP

1. Nothing destructive or user-visible went wrong; no data lost, no unit disabled.
2. Honest process misses:
   - The exact mechanism that kept `graphical-session.target` active through the teardown remains unproven; I did not capture systemd transaction debug, and my first read of a combined `systemctl show` output for three units briefly conflated timestamps before re-reading per unit.
   - I did not run the repo's full `nix flake check` or the committed selftests, only targeted parses/eval/build (blocked scope: minimal change, shared tree).
   - Two wasted tool rounds: `nix eval` with multiple installables (nix takes one) and `nix build` of a bare store output path before using the runCommand reference trick.
   - Added a temporary user drop-in again after removing the old one; it is labelled and must be removed after the deploy or it will repeat the stale-drop-in residue class.
   - Did not verify that `PartOf=niri.service` actually restarts the daemon on a real niri restart (only dependency graph inspection and prior `Restart=always` behavior).

## e) WHAT WE SHOULD IMPROVE

1. Deploy in a calm window, then remove the interim drop-in/symlink and prove the unit file itself carries `niri.service` binding.
2. Add a selftest in `flake/parts/checks/selftests.nix` (or a dedicated check) around the daemon's settle/cooldown/socket logic so this cannot silently regress.
3. Fix the session-unit class rather than one service: bind session daemons to `niri.service` (the compositor lifecycle) instead of `graphical-session.target`; keep `graphical-session.target` only for XDG-autostart-style units.
4. Add a health signal for “wanted session unit is inactive” (or a Gatus/textfile check for smart-audio active + default sink matches focused output) — the failed-unit monitor cannot see a cleanly stopped unit.
5. Make the daemon reconnect to the niri event stream in-process instead of exit + 30 s restart.
6. Reproduce the `graphical-session.target` state bug in a scratch user manager or capture `systemctl --user` transaction logs next display-manager restart, then write the rule into `docs/agents/desktop.md`.
7. Keep interim runtime overrides in a checklist row that gets closed in the same deploy that makes them redundant.

## f) UP TO 50 THINGS NEXT

1. Deploy (`nix run .#deploy` via the normal quiescence path) and verify generation contains the new smart-audio unit wiring.
2. After deploy: trash `~/.config/systemd/user/smart-audio.service.d/10-niri-binding.conf` and `~/.config/systemd/user/niri.service.wants/smart-audio.service`; `daemon-reload`.
3. After deploy: `systemctl --user show smart-audio.service -p DropInPaths -p WantedBy -p PartOf -p After` must show only `niri.service`/pipewire/wireplumber.
4. After deploy: restart niri.service once in a calm moment (or wait for healthcheck) and confirm smart-audio restarts and re-routes to focused output.
5. Add repo selftest: stale socket ignored; socket wait succeeds when socket appears late.
6. Add repo selftest: 0.2 s focus blip rejected; 0.5 s dwell inside cooldown rejected; switches ≥ 2 s apart (port the 2026-12-04 `~/.cache/systemnix-smart-audio` harness).
7. Add repo selftest: profile-already skip logs and does not call `wpctl set-profile`.
8. Bind `focus-new-windows.service` to `niri.service` (`wantedBy`/`partOf`/`after`) like smart-audio.
9. Bind `offline-banner.service` to `niri.service`.
10. Bind `sev1-overlay.service` to `niri.service`.
11. Bind `shutdown-overlay.service` to `niri.service`.
12. Audit every `PartOf=/WantedBy=graphical-session.target` unit and classify: niri-bound daemon vs XDG autostart unit.
13. Add an eval assertion or doc note for the chosen session-binding classification.
14. Prove the classification with a VM/stub test if one exists for niri-config.
15. Add a monitoring metric/Gatus check for smart-audio active.
16. Add a metric `smart_audio_current_output` / `smart_audio_switches_total` textfile collector if worth it.
17. Check whether `system_user_units_failed` should include cleanly-inactive-but-wanted units (probably a new metric, not a change to the existing one).
18. Change daemon to loop/reconnect on event-stream EOF instead of exiting `rc=1`.
19. Reduce `RestartSec` from 30 s to e.g. 5 s once socket wait exists (re-check start-limit budget).
20. Validate `SMART_AUDIO_*` env values with clear FATAL messages (negative test invalid JSON / non-numeric).
21. Test a real focus switch DP-1→DP-2→DP-1 once the user is not watching a video, confirm one switch per settle and no flapping.
22. Confirm audible output on TV with a short test tone when the user permits.
23. Confirm the TV sink volume/mute state persists across profile switches or document WirePlumber restore behavior.
24. Check `niri-drm-healthcheck` restart of niri.service under the new `PartOf` binding (no duplicate/rapid restarts).
25. Capture systemd user manager transaction logs (debug) during the next display-manager restart to prove the `graphical-session.target` state bug.
26. Check whether a `niri-shutdown.target` conflict + portal restart is the exact race; document once proven.
27. Review whether the session teardown should stop `graphical-session.target` explicitly (niri-session upstream vs our wrapper).
28. Add a `docs/todo/desktop.md` row for the session-binding class fix and monitoring blind spot (with Source pointing here).
29. Add a `docs/todo/desktop.md` row for smart-audio metrics/selftest if not done directly.
30. Add a `docs/DOMAIN_LANGUAGE.md` entry for “session binding” / “niri-bound unit” if adopted as a house term.
31. Add a comment/assertion in `session-boot-audit.nix` explaining `WantedBy=niri.service` is allowed.
32. Confirm `session-boot-audit` eval still passes after sibling units move to niri.service.
33. Check `FEATURES.md` smart-audio row (still mentions “JSON IPC over unix socket for DMS integration. Gatus socket health probe” — verify that claim; the current module has neither obvious JSON IPC nor Gatus socket check).
34. Fix the stale `FEATURES.md` smart-audio row if the claim is false.
35. Check `FEATURES.md` PipeWire audio row (mentions WirePlumber profile priority rules that were removed 2026-09-19) and correct it.
36. Remove leftover `/tmp/sa-extracted.py`, `/tmp/sa-tree.py`.
37. Clean `~/.cache/systemnix-smart-audio/` leftovers or move harness into repo.
38. Verify the deployed store daemon matches current tree after the next deploy (`nix log`/store path diff).
39. Check whether `niri.service` `X-RestartIfChanged=false` interacts with `PartOf=niri.service` on a deploy (does a switch restart smart-audio? probably not if niri unchanged; verify).
40. Confirm `niri-session` at a real logout/login starts smart-audio with no manual step (next real re-login).
41. Confirm at next real logout/login the four sibling units start again.
42. Check user drop-in directory cleanup doesn't leave empty `smart-audio.service.d` dirs (cosmetic).
43. Review whether `smart-audio` should keep `After=graphical-session.target` (currently removed; only niri/pipewire/wireplumber).
44. Check no ordering cycle with `niri.service Before=graphical-session.target` (eval `systemd-analyze verify` if cheap).
45. Review the 2026-12-04 report §f items still open (metrics, game mode, TV-only router question).
46. Decide whether monitor DP-1 audio is wanted at all (owner question).
47. Add a short recovery recipe to `docs/agents/desktop.md`: `systemctl --user start smart-audio` + verify with `wpctl status`.
48. Consider auto-healing wanted-but-inactive session units at deploy/healthcheck.
49. Verify no other session unit died silently in the same window (review `list-units` inactive with WantedBy graphical-session.target).
50. Record in the next status report whether the deploy removed the graphical-session.target.wants symlink.

## g) QUESTIONS I CANNOT ANSWER MYSELF

1. **Deploy now?** The tree fix and the runtime drop-in are both in place and audio works; a full deploy takes 35+ min and today's last deploy ended exit 3 on an unrelated NEW smoke failure, while I/O pressure is elevated (io PSI some avg10 ~34%). Fire the deploy now, or leave the durable binding for the next scheduled deploy?
2. **Scope of the sibling fix:** should I bind `focus-new-windows` and the three Quickshell overlays to `niri.service` too (same class; they were dead until I started them by hand), or was this session meant to stay audio-only?
3. **Monitor audio:** do you ever want sound from the DP-1 monitor, or is the TV the only output you care about? (If TV-only, the router could be a one-line pin instead of focus-following.)
