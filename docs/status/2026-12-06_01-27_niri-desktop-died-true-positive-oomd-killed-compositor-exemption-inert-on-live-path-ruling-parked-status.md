# Niri Desktop Died 2026-12-06 (01:06): true positive, systemd-oomd killed the compositor; the obvious exemption is inert on the live kill path; ruling parked

**Session:** 2026-12-06 01:10 → 01:27 CET, one queue-dispatched agent run (task `000001a248af3a6522b618fdb11600000000`), prompt "A production error was observed and you are dispatched to fix it": `Gatus health check failing: Monitoring/Niri Desktop Died`
**SystemNix HEAD at report time:** `303259d67` (tree clean at 01:10; this report and one `docs/todo/stability.md` row are the session's only edits, left for the auto-commit daemon)
**Scope:** the one alert. No config was changed, nothing was deployed, nothing was committed by hand.

## Headline

The alert is TRUE. systemd-oomd killed the compositor: at 01:02:14 it marked `/user.slice/user-1000.slice/user@1000.service/session.slice/niri.service` for killing under `/user.slice` memory pressure and SIGKILLed the unit (`niri.service: systemd-oomd killed 43 process(es) in this unit`, `Main process exited, code=killed, status=9/KILL`, `Failed with result 'oom-kill'`). The alert path worked on every layer (collector, Gatus, Discord). It is the third live oomd kill of the compositor (2026-10-17, 2026-11-14, 2026-12-06).

Nothing in the repo is wrong, so nothing was edited. The live check clears itself at the next successful login (`niri_running 1` makes the collector delete `down_count`). Preventing the next kill needs an owner ruling, parked through `tq ask`: the one-line exemption that looks right does not bind on this kill path (section c).

## a) Fully done

| # | Item                                                                                                          | Evidence                                                                                                                     |
| - | ------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| a1 | Alert classified TRUE POSITIVE; no defect found in collector, Gatus check or alert text                      | timeline below; `niri.prom` read 01:12; `loginctl list-sessions` (only the sddm greeter `c2` left, no niri process)        |
| a2 | Kill chain attributed: 14 oomd kills in 4 min 13 s, all "for memory pressure for /user.slice", niri 9th      | `journalctl -u systemd-oomd --since "2026-12-05 23:30" --until "2026-12-06 01:15"`                                          |
| a3 | Exemption semantics read from the PINNED systemd, not from memory (the assumed `ManagedOOMMemoryPressure=omit` does not exist in 262) | `systemd.resource-control(5)` at `/run/current-system/sw/share/man/man5/`, systemd 262 (262.2)                               |
| a4 | Library row filed as `[decision]` (owner question, library only per the queue's routing rules)                | `docs/todo/stability.md`, title "Exempt the compositor from systemd-oomd kills (third live kill 2026-12-06)"                |

## b) Partially done

None.

## c) Not started: the fix itself, and why it was not guessed

`niri.service` already carries `OOMScoreAdjust=-1000` (`modules/nixos/desktop/niri-config.nix:131`), which covers the kernel OOM killer only. systemd-oomd kills whole cgroups by pressure and ignores that score. The oomd equivalent is `ManagedOOMPreference=omit` on `niri.service`. It does not bind here:

1. systemd 262 `systemd.resource-control(5)`: a `ManagedOOMPreference` extended attribute is honored for memory-pressure candidates only when the candidate cgroup is owned by root, or when its owner equals the owner of the MONITORED ancestor cgroup.
2. Tonight's monitored ancestor was `/user.slice` in all 14 kill lines. Live owners: `/sys/fs/cgroup/user.slice` is `0:0`; `…/user@1000.service/session.slice` is `1000:100`. Different owners, so the attribute on `niri.service` is ignored.
3. Who monitors `/user.slice`: the NixOS oomd module's `enableUserSlices` sets `ManagedOOMMemoryPressure=kill` on the system-level `user.slice` and adds a drop-in on the user-manager slices (limit 80 %). `platforms/nixos/system/boot.nix:654` lowers the system-level limit to 60 %; the user-manager slices stay at 80 % and did not fire tonight. (Module read from the first of 25 nixpkgs source trees found in the store, `234mdzbg44dpyvcb5w2rqczjcyc51wpv-source`; not matched against the `flake.lock` rev.)

An effective fix is therefore a policy change with three shapes, and it changes which of the owner's processes die in the next storm. That is an owner ruling, not a 30-minute guess on a box with 68 freezes behind it:

- (a) `ManagedOOMPreference=omit` on `niri.service` AND move user pressure monitoring to the UID-owned `app.slice`/`session.slice` at 60 % (system-level `user.slice` back to `auto`).
- (b) as (a), and also cover `dms.service` (oomd killed the shell 98 s after the compositor).
- (c) wontfix: the alert is a correct true positive; a thrashing desktop is restarted by logging in.

## d) Mistakes

- Two wrong busctl object paths for the slices (`/org/freedesktop/systemd1/user.slice`, then `/org/freedesktop/systemd1/slice/user_2eslice`) both answered `Unknown object`. The monitored set was taken from the oomd log lines and the module source instead. Live slice properties are still unread.
- `journalctl _SYSTEMD_USER_UNIT=niri.service` for 00:50–01:12 returned `-- No entries --`; a wider window returned 154 lines, so the empty read is real (a SIGKILLed compositor logs nothing). The kill evidence lives in the `systemd-oomd` and user-manager (`systemd[1612]`) journals.

## e) Not attributed

What drove `/user.slice` to 75.60–95.51 % pressure. The kill list names 4 session scopes (10050, 10811, 10809, 3601), 3 Chromium scopes, Spotify, Signal, helium, ghostty and DMS. At 01:12: 70 logind sessions, load 52.69 / 128.41 / 145.39, swap 30 G used, `user-1000.slice` 22.9 G RAM + 17.8 G swap AFTER the kills. No single hog is named by this run; the per-process census (`system_process_mem_bytes`) only shows the survivors (largest `gortex` 4.94 G).

## f) Next (ranked)

1. Owner: log in. Expect `niri_desktop_died 0` within one collector tick (30 s) and the Gatus check green after its next 60 s run.
2. Owner ruling on (a) / (b) / (c) through the parked `tq ask`.
3. Whoever implements (a) or (b): eval the rendered unit for `ManagedOOMPreference=omit` and the two slice limits, read the live properties with the correct bus paths, and prove it in a storm before calling it closed.

## Timeline (CET)

| Time       | Event                                                                                                       |
| ---------- | ----------------------------------------------------------------------------------------------------------- |
| 00:59:39   | first kill: `app.slice/helium.service`, `/user.slice` at 95.51 %                                            |
| 01:00:24   | `session-10050.scope` killed (93.84 %)                                                                       |
| 01:00:39   | Chromium scope `754760` killed (83.30 %)                                                                      |
| 01:00:55   | Chromium scope `1126590` killed (94.49 %)                                                                     |
| 01:01:11   | `app-niri-spotify-22557.scope` killed (83.75 %)                                                               |
| 01:01:27   | Chromium scope `22557` killed (79.49 %)                                                                       |
| 01:01:42   | `app-signal-4183071.scope` killed (88.41 %)                                                                    |
| 01:01:58   | `session-10811.scope` killed (82.72 %)                                                                         |
| 01:02:14   | **`session.slice/niri.service` marked (85.10 %); "systemd-oomd killed 43 process(es) in this unit"**          |
| 01:02:22   | `niri.service: Main process exited, code=killed, status=9/KILL`; `Failed with result 'oom-kill'`              |
| 01:02:24   | restart job refused (`graphical-session.target has 'stop' job queued`): no headless zombie, `niri_zombie 0`   |
| 01:02:29   | `app-niri-ghostty-22348.scope` killed (75.60 %)                                                                |
| 01:02:45   | `app-dms-signal-mx6hks0w27mu.scope` killed (91.90 %)                                                            |
| 01:02:46   | collector: first bad tick in this boot (`down_boot` written)                                                  |
| 01:03:00   | `session-10809.scope` killed (95.25 %)                                                                         |
| 01:03:16   | `session-3601.scope` killed (76.72 %)                                                                          |
| 01:03:50   | collector: `down_count` reaches 3, `niri_desktop_died 1`                                                       |
| 01:03:52   | last kill: `app.slice/dms.service` (90.27 %)                                                                   |
| 01:04:00   | `sddm-helper exited successfully`; greeter back at 01:04:26                                                    |
| 01:06      | Gatus: 3 strikes in a row, Discord alert                                                                       |
| 01:12      | read: `niri_running 0`, `niri_graphical_session 0`, `niri_desktop_died 1`, `niri_zombie 0`                    |

The collector's logged-out HOLD keeps `niri_desktop_died 1` until niri runs again (by design since the 2026-08-24 lockout, `niri-config.nix:335-350`). So the check stays red for as long as the greeter waits.

## Evidence paths

- `journalctl -u systemd-oomd --since "2026-12-05 23:30" --until "2026-12-06 01:15" -o short-precise`
- `journalctl --since "2026-12-06 01:00" --until "2026-12-06 01:05" -o short-precise | grep -iE "niri|oomd|logind"`
- `cat /var/lib/prometheus-node-exporter/textfile_collectors/niri.prom`; `ls -la --time-style=full-iso /var/lib/niri-health-metrics/`
- `stat -c '%u:%g %n' /sys/fs/cgroup/user.slice /sys/fs/cgroup/user.slice/user-1000.slice/user@1000.service/session.slice`
- `zcat /run/current-system/sw/share/man/man5/systemd.resource-control.5.gz` (sections `ManagedOOMSwap=`, `ManagedOOMPreference=`)
- `modules/nixos/desktop/niri-config.nix:131` (`OOMScoreAdjust=-1000`), `platforms/nixos/system/boot.nix:617-693` (oomd + slice limits)
- earlier kills of the same class: `docs/status/2026-11-14_16-06_freeze-54-memory-cliff-session-hog-oomd-desktop-kill-spiral.md`, `docs/status/2026-11-24_22-35_zombie-niri-black-screen-live-recovery-full-status.md`
