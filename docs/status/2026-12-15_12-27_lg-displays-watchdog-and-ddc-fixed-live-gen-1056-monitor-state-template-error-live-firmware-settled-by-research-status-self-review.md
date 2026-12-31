# LG displays, second report: the watchdog loop and the blind DDC/CI are fixed and live in generation 1056; one template error of mine makes Monitor state read `unknown`; the firmware question is settled by research; status and self-review

> **Superseded on 2026-12-16 05:10 (dated amendment, the text below is left as shipped):** the template error named in the title is fixed (`f78259005`, one line in `home-assistant.nix`) and live since generation 1061, switched 2026-12-15 23:16; `sensor.monitor_state` reads `showing`. The firmware answer is rewritten with its sources and their labels in [docs/research/2026-12-15_lg-displays-firmware-and-telemetry.md](../research/2026-12-15_lg-displays-firmware-and-telemetry.md): one URL below was written from memory before it was opened (it was confirmed afterwards), and the hotel-mode statements were lore without a citable source. The HTML version of this report describes the state of 12:27. Current state: [the third report](./2026-12-16_05-10_lg-displays-monitor-state-live-template-proven-post-deploy-battery-repaired-section-29-firmware-with-sources-status-self-review.md).

**Date:** 2026-12-15 12:27 CET
**Session:** the LG display task, continuation after the 03:12 report (the "hacking mode" turn: fix the two live defects first, then read more from the displays). The first report is [2026-12-15_03-12_…](./2026-12-15_03-12_lg-display-telemetry-live-since-gen-1055-crash-looping-on-watchdog-ddc-blind-i2c-nodes-unlabelled-firmware-no-agent-path-status-self-review.md); two of its statements are wrong and corrected in d) below.
**HEAD at report time:** `dfa3157a9`
**Live system:** generation 1056, switched 2026-12-15 08:57:5x by a deploy this session did not start (log `2026-12-15_08-45-54.log`). A second deploy started 11:59:25 (log `2026-12-15_11-59-25.log`); the profile still named 1056 at 12:20.

## Scope line: what this report verified, and what it did not

**Verified here (command and output, read at 12:20 unless a time is given):**

| Claim                                                           | How it was read                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| --------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| The watchdog loop is over                                       | `systemctl show display-telemetry.service`: `ActiveState=active`, `NRestarts=0`, `ExecMainStartTimestamp=2026-12-15 08:57:59`; the unit's journal since 04:45: `grep -c 'Watchdog timeout'` = 0 (it was 48 at 03:41)                                                                                                                                                                                                                                                                              |
| The fix is in the delivered unit, not only in my runtime repair | `systemctl cat display-telemetry.service`: the unit file carries `NotifyAccess=all` (line 27) and both `ExecStartPre` lines (`udevadm control --reload`, `udevadm trigger --action=change --subsystem-match=i2c-dev`)                                                                                                                                                                                                                                                                             |
| Which notify setting a shell loop needs                         | five transient units at 04:33 (15 s watchdog, 52 s each): `systemd-notify WATCHDOG=1` from a forked child is killed under `NotifyAccess=exec` (1 timeout, 2447 pings sent), survives under `all` (0 timeouts, 7344 pings); a child-sent `WATCHDOG_PID` changes nothing (1 timeout each). Three more at 04:37 under `all`: a 5 s cadence survives; a 14 s gap survives; a 16 s gap is killed 15 s after the last ping, so the limit is the configured one and does not shrink to the ping interval |
| The sampler works in the unit's shape                           | transient unit `display-telemetry-probe` 05:37:40 to 05:39:20 (DynamicUser, `SupplementaryGroups=i2c`, `ProtectSystem=strict`, `ProtectHome`, `NoNewPrivileges`, `WatchdogSec=30`, `NotifyAccess=all`): "DDC/CI answers" within 3 s, `NRestarts=0`, no watchdog line, ended only by `RuntimeMaxSec` (that build had eight features)                                                                                                                                                               |
| Why a DDC read fails is reported                                | the built sampler run once as `nobody` (05:35): journal "DDC/CI unreadable: the i2c device is not open to the i2c group", file `ddc_error: "permission"`, `ddc_error_detail: "Device /dev/i2c-10 is not readable and writable. Error = EACCES(13): Permission denied"`; as root: `ddc_error: null`                                                                                                                                                                                                |
| The LG-specific reads decode                                    | one sample 08:23 (14 features, 2 s): `picture_mode: custom`, `response_time: fast`, `adaptive_sync: xff`, `black_stabilizer: 50`, `gamma_mode: mode-2`, `energy_saving_code: x00`; the raw scan of every advertised code at 05:4x is kept under `~/.cache/lg-monitor/vcp-standard.txt` and `vcp-lg.txt`                                                                                                                                                                                           |
| The host eval is green on the final tree                        | `nix eval` of `config.assertions` and the rendered template sensor list at 08:5x: rc 0, `failed: []`, 14 template sensors incl. `monitor_picture_mode`                                                                                                                                                                                                                                                                                                                                            |
| The config gate passed the `unreadable` change                  | `nix build .#…home-assistant.configCheck` at 07:4x: `failures: []`, `log_warnings: []`, rc 0                                                                                                                                                                                                                                                                                                                                                                                                      |
| Live Home Assistant at 12:20                                    | `/api/states`: `sensor.monitor_brightness` 30, `sensor.monitor_picture_mode` custom, `sensor.tv_state` absent, `sensor.monitor_hours_showing_today` 0.0, **`sensor.monitor_state` unknown**                                                                                                                                                                                                                                                                                                       |
| The cause of that `unknown`                                     | `journalctl -u home-assistant` since 04:45: 7 lines `TemplateError('TemplateRuntimeError: No test named 'startswith' found.')`, at 05:26, 06:05, 07:38, 07:54, 08:58, 10:03, 10:15; the template has `(reading['input']                                                                                                                                                                                                                                                                           |
| The TV is off the network                                       | `/proc/net/arp`: 192.168.1.10 flags `0x0`, mac `00:00:00:00:00:00`; ports 3000, 3001 closed at 03:41 and at 05:4x                                                                                                                                                                                                                                                                                                                                                                                 |

**NOT verified here:**

- **The scratch Home Assistant proof never ran.** The harness exists (`~/.cache/lg-monitor/scratch-harness.py`, eight prepared variants), but its first two starts failed on the scratch config itself (07:47 `latitude` null: recovery mode on the default port; 07:58 `use_x_forwarded_for: []`: invalid). The third version has a `check_config` precheck and was not started.
- **The final sampler (14 features) was not run in the transient unit shape.** Its proof is one run as root at 08:23 and, since 08:57, the live unit (which reports `DDC/CI answers`).
- **The config gate was not re-run by me after the picture-mode sensor and the new assertion** (my last run was 07:4x). The 08:57 deploy built that tree.
- **The negative tests were not run** (`CASES=homeassistant`).
- **The names of the LG-specific codes are not confirmed against this monitor's OSD.** They follow the DDC map of another Realtek-era LG (cweiske.de, 49U950A-W, found by a research subagent); the values match that map's defaults.
- **The firmware findings come from two research subagents**, not re-read first hand: lg.com pages fetched through a reader proxy.
- Not checked: whether the 11:59 deploy completed; what the 08:45 deploy's battery said about `display-telemetry` (its log does not mention the unit); whether the `OnFailure` toast fired during the night's 60 watchdog kills.

## Summary

1. **Both live defects of the first report are fixed, in the tree and on the host.** The unit has run since 08:57:59 without one restart or watchdog kill (it was killed every 2 min 6 s before). The i2c device nodes carry `root i2c`, and lars reads the monitor without sudo.
2. **The first report named the wrong cause for the watchdog loop and a no-op remedy for the nodes.** Both were corrected by probes, not by reading. Details in d).
3. **A new defect of mine is live since DDC/CI first answered:** Home Assistant's "Monitor state" reads `unknown` whenever the monitor shows a picture, because the template uses a Jinja test that does not exist. One line fixes it. It is not applied: the owner asked for a report and a stop.
4. **Firmware, monitor: there is nothing to update and no way to do it.** LG's only documented path needs a USB cable; the two candidate models (32UL500, 32UR500) have no USB port, and LG lists no firmware for them. **Firmware, TV:** the update menu or an `.epk` on USB; the version list sits behind a session-tokened API; the TV was off the network all session, so its current version is still unread.
5. **More data, delivered:** picture mode, response time, adaptive sync, Black Stabilizer and gamma mode are sampled and live (`sensor.monitor_picture_mode` with attributes). Decoded after another model's map, to be confirmed at the OSD.
6. **Not delivered:** the scratch proof, the negative tests, and eight of the nine documentation surfaces.

## What "hacking mode" found (reads only, nothing was written to a display)

**The monitor, read over DDC/CI** (every advertised code, 05:4x, as lars through the seat ACL):

| Code                     | Meaning on LG (source)                                                                                                                                                                      | This monitor                                                                | Confidence                                             |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------- | ------------------------------------------------------ |
| `0x15`                   | picture mode: 1 Reader, 6 Color Weakness, 0x0B Custom, 0x20 Photo, 0x30 Cinema, 0x31 Vivid, game modes in between (cweiske.de map, ddcutil issue 276 confirms 1 and 0x30 on an "LG HDR 4K") | `0x0B` = Custom, which fits the colour preset "user" and RGB gains 50/50/50 | medium: two sources, consistent with the colour preset |
| `0xF7`                   | response time: 0 Off, 1 Faster, 2 Fast, 3 Normal                                                                                                                                            | 2 = Fast                                                                    | medium (a typical LG default)                          |
| `0xF9`                   | Black Stabilizer, 0 to 100                                                                                                                                                                  | 50                                                                          | medium                                                 |
| `0xFE`                   | gamma mode: 2, 3, 4, 19 = Mode 1 to 4                                                                                                                                                       | 3 = Mode 2                                                                  | medium (the typical LG default)                        |
| `0xF8`                   | Adaptive-Sync: 0 Off, 2 Basic, 3 Extended                                                                                                                                                   | `0xFF`: no valid value, and the EDID says no VRR                            | high that the panel has none                           |
| `0xF6`                   | SMART ENERGY SAVING, 0 to 2                                                                                                                                                                 | 0                                                                           | code only, no name                                     |
| `0xE4` to `0xEB`, `0xEF` | unknown; readable                                                                                                                                                                           | `0x23`, `0xB2`, `0xC024`, `0x8023`, `0x420C`, `0x1A02`                      | none                                                   |
| `0xFD`, `0xFF`, `0xB2`   | not readable                                                                                                                                                                                | `ERR`                                                                       |                                                        |

**What must never be written to this monitor** (research, ddcutil issue 419 and the cited pages): `0xE4 00` is a factory reset on LGs; a write to `0xF6` reboots the display; a write to `0x60` flashes the screen; and the bricking path of issue 419 was the input switch through the service side-channel at I2C source address `0x50`, not an ordinary feature write. No report exists of a monitor harmed by read-only polling.

**Firmware, monitor** (research subagent, pages fetched 2026-12-15 through a reader proxy): 32UL500-W: "HDMI 2, DisplayPort 1, Headphone Out", no USB; 32UR500-B and 32UR500K-B: the same, no USB. LG's support pages for these models list a manual and a Windows display driver, no firmware ("Software upgrades include device drivers and firmware updates only for specific models"). LG's help article on monitor firmware: "connect your monitor using a USB cable (USB A to C, USB A to B, USB C to C, Thunderbolt)". Community paths that exist: reflashing the SPI chip with a programmer after opening the case, and `rtdflash` over a USB-to-DDC bridge for some Realtek scalers (not documented for this LG class). The EDID code `0x7824` is in the linux-hardware EDID database (Goldstar GSM7824, "LG HDR 4K") and names no model.

**Firmware and data, TV** (research subagent): the software-version read is `ssap://com.webos.service.update/getCurrentSWInformation` (the client libraries call it; the answer carries `major_ver` and `minor_ver`); `ssap://system/getSystemInfo`, `ssap://com.webos.applicationManager/getForegroundAppInfo`, `ssap://audio/getVolume` and `ssap://com.webos.service.tvpower/power/getPowerState` (subscribable) work with a paired key. The firmware list of lg.com is filled by `POST https://www.lg.com/ncms/eu/api/v1/support/proxy/retrieveManualSoftwareList?locale=UK` with `{"csSalesCode":"65UP75003LF.AEKQ"}`, which answers empty lists without session tokens: a browser session is needed to read the versions. Root: the `faultmanager` exploit is documented for webOS 4.0 to 9 with no patched firmware as of January 2025; it gives SSH and privileged luna calls, and "reckless changes to the system can brick your TV". Hotel mode effects on the update menu: community lore only, unverified. Home Assistant's `webostv` integration needs "LG Connect Apps" and a pairing prompt accepted on the TV; no hotel-mode incompatibility is documented.

## a) FULLY DONE

| Item                                                                                                            | Evidence                                                                                                                                                    |
| --------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Watchdog loop: cause found by probe and fixed                                                                   | five probe units (04:33), three cadence units (04:37); unit file line 27 `NotifyAccess=all`; live `NRestarts=0` since 08:57:59                              |
| i2c device nodes: relabelled live (04:1x) and durably                                                           | `ls -l /dev/i2c-10` = `crw-rw----+ root i2c`; both `ExecStartPre` lines in the delivered unit; `sudo -u lars ddcutil --bus 10 getvcp 10 D6 --brief` answers |
| Sampler reports why a DDC read gave nothing                                                                     | `ddc_error` and `ddc_error_detail`, proven as `nobody` at 05:35; the journal names the cause per change                                                     |
| Home Assistant state `unreadable` apart from `silent`                                                           | config gate rc 0 (07:4x); live in 1056; not yet exercised (no permission failure since)                                                                     |
| LG-specific reads: picture mode, response time, adaptive sync, Black Stabilizer, gamma mode, energy-saving code | sample 08:23; live `sensor.monitor_picture_mode` = custom                                                                                                   |
| Assertion: the rendered template list must hold the module's own sensors                                        | eval 08:5x `failed: []`; it fails with the missing ids when the list is replaced                                                                            |
| Read-only scan of every advertised VCP code                                                                     | `~/.cache/lg-monitor/vcp-standard.txt`, `vcp-lg.txt`                                                                                                        |
| Research: monitor model and firmware, LG code map, webOS reads, hotel mode, firmware list API, root status      | three subagent reports, quoted in the section above                                                                                                         |
| First report and its index entry                                                                                | `docs/status/2026-12-15_03-12_…`, `docs/status/README.md`                                                                                                   |

## b) PARTIALLY DONE

| Item                                  | Works                                                        | Open                                                                                                                                                          | Effort       |
| ------------------------------------- | ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------ |
| Home Assistant "Monitor state"        | `absent`, `blank`, `asleep` and `unreadable` branches render | `unknown` whenever the monitor shows a picture: `is startswith` is not a Jinja test (line 379). Fix: `.startswith("DisplayPort")`; then eval, gate, deploy    | S            |
| Hours sensors                         | plug hours live                                              | "Monitor hours showing" is 0.0 because of the line above                                                                                                      | with the fix |
| Scratch Home Assistant proof          | harness with eight variants and a `check_config` precheck    | never ran; needs one start and a read of its trace                                                                                                            | M            |
| Documentation                         | first report, this report                                    | runbook (its watchdog sentence is wrong), HA runbook, desktop guide, domain language, changelog, research note, Service Matrix                                | M            |
| Negative tests                        | three legs written on 2026-12-14                             | never run                                                                                                                                                     | M            |
| The final sampler in the unit's shape | one run as root, and live since 08:57 with "DDC/CI answers"  | a transient-unit run of the 14-feature build under a watchdog                                                                                                 | S            |
| Cleanup                               | evidence under `~/.cache/lg-monitor/`                        | `/run/systemd/system/display-telemetry.service.d/90-notify-access.conf` (redundant now), `/run/lg-monitor-test` (root), the worktree `~/.cache/lg-monitor/wt` | S            |

## c) NOT STARTED

| Item                                                                                 | Why not                                                                       | Still wanted       |
| ------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------- | ------------------ |
| TV: firmware version and state over SSAP                                             | the TV was off the network at every probe (192.168.1.10 has no ARP entry)     | yes, when it is on |
| TV: the firmware list (browser session for LG's API)                                 | needs a browser with a session; no scratch attempt made                       | yes                |
| TV: Home Assistant `webostv` integration                                             | needs a pairing prompt accepted on the TV                                     | owner's call       |
| Control of the monitor (brightness, standby through DDC/CI) and a standby automation | writes need the owner's go-ahead; nothing was written                         | owner's call       |
| Post-deploy leg for `display-telemetry` in `scripts/post-deploy-check.sh`            | not reached                                                                   | yes                |
| Contract test for the unit's shape (`tests/test-display-telemetry.nix`)              | not reached                                                                   | yes                |
| Correction of the first report (annotations for the two wrong statements)            | this report records them; the old file is untouched                           | yes                |
| Harvest of the follow-ups into `TODO_LIST.md` and `docs/todo/services.md`            | report, then stop                                                             | when allowed       |
| Deploy from this session                                                             | two other deploys carried the tree; the one-line template fix is not deployed | after the fix      |

## d) TOTALLY FUCKED UP

**d1. Live: Home Assistant "Monitor state" reads `unknown` whenever the monitor shows a picture.**

- What: the state template tests `(reading['input'] | default("")) is startswith("DisplayPort")`. `startswith` is a filter and a string method in Jinja, not a test; the render fails with `No test named 'startswith' found` and the sensor falls back to `unknown`. Seven such errors since 05:26, the first moment the sampler delivered DDC/CI.
- Effect: the one sensor the dashboard leads with says nothing while the monitor is on; "Monitor hours showing" stays 0.
- Why nothing caught it: the config check validates structure and never renders a template; the scratch-instance proof that renders them never got an instance running.
- Fix (not applied): `(reading['input'] | default("")).startswith("DisplayPort")`, then eval, config gate, scratch proof, deploy.

**d2. The first report's cause for the watchdog loop was wrong.** It said `NotifyAccess=main` refuses the forked ping and `NotifyAccess=exec` cures it. Applied at 04:10: the loop went on (6 more kills). The probes at 04:33 show that only `all` accepts a child's `WATCHDOG=1`. Between 04:10 and 04:45 I had "fixed" the unit on an inference I had labelled as one.

**d3. The first report's remedy for the device nodes was a no-op.** It said `udevadm trigger --action=add --subsystem-match=i2c`. Run at 04:0x: rc 0, nodes unchanged. The nodes belong to `i2c-dev`; `i2c` names the adapters. And the activation script of generation 1055 (`/run/current-system/activate`, snippet `udevd`) reloads neither the rules nor the devices, so `control --reload` belongs in the remedy too.

**d4. I broke every evaluation of every session for about three minutes (05:05 to 05:08).** A multiedit of mine carried a no-op second edit that joined the header comment and `_: {` of `display-telemetry.nix` into one line; the parse check ran in a later call, not in the same batch. The rule for that exists in AGENTS.md; I did not follow it.

**d5. Two attempts at the scratch instance failed on the scratch config, 22 minutes apart (07:47, 07:58), before I added a config precheck.** The failures were both trivial (a `homeassistant` block copied from a config whose coordinates are filled in at run time; two optional `http` keys of the wrong type).

**d6. I read the TV as "on the network" for one step.** `tv.home.lan` resolves to 192.168.1.150, which answers on 3000, 3001 and 8080. It is this host (its 8080 serves SigNoz's page and it has no ARP entry of its own): `tv.home.lan` is a vHost's name, not the television's address. Caught before anything was sent to it; nothing was written to the TV.

**d7. The first report and its index entry are stale and partly wrong** (d2, d3, "crash-looping", "34 kills", "not deployed"): they need the annotation pass, not a rewrite.

**d8. Two of three research subagents died on the provider's five-hour usage limit at about 07:35** ("reset at 14:07:58"). On the owner's order both were resumed at about 07:50 and delivered. No provider switch was made.

## Self-review: what I forgot, what I could have done better, what I can still improve

**Forgot**

1. That a template has to be rendered to be tested. I added `unreadable` and a new sensor to a template whose `showing` branch had never once rendered anywhere, on a day when the sampler had just started to deliver DDC/CI.
2. To annotate the first report when its two claims were overturned (04:33 and 04:0x). The corrections live in commit history and in this file; a reader of the 03:12 file still gets the wrong cause and the no-op remedy.
3. To remove the runtime drop-in after the deploy made it redundant, and to remove `/run/lg-monitor-test` and the worktree.
4. To re-run the config gate after the last two edits (picture-mode sensor, new assertion).
5. To parse-check in the same batch as the edit (d4).

**Could have done better**

1. Probe before repairing. The five watchdog probes took two minutes; had I run them first, the loop would have ended at 04:12 instead of 04:45 and the first report would have carried the right cause.
2. Write the scratch harness as "validate the config, then start", from the first version. The precheck is one call.
3. Read the Jinja line I wrote: `is startswith` reads wrong to anyone who writes Jinja weekly; I never ran the template in a renderer.
4. Keep the tree's parse check in the same command as the edit, every time, not as the next call.
5. Finish the documentation before adding features. The runbook still explains the watchdog in the words that were wrong.

**Can still improve**

1. Make the scratch proof a repository script with one command and a pass/fail exit, and run it for every template change before the change is left in the shared tree.
2. Add a cheap grep guard for Jinja tests that do not exist (`is startswith`, `is endswith`, `is contains`) to the pre-commit hook for files holding templates.
3. Say in the runbook what the config gate does and does not do: it validates every component named and never renders a template.
4. Pin the unit's shape in a contract test: `NotifyAccess = "all"` when `WatchdogSec` is set and the main process is a shell script.
5. Rename or document the `tv.home.lan` vHost: a name that reads like the television's address cost a false "the TV is on".

## e) WHAT WE SHOULD IMPROVE

| Problem                                                            | Impact                                                        | Fix                                                                               |
| ------------------------------------------------------------------ | ------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| A template change can reach production without ever being rendered | live sensor `unknown` since 05:26                             | the scratch proof as a gate before the tree; the Jinja grep guard in pre-commit   |
| The config gate's `failures: []` reads as a full check             | it hides every runtime error class                            | name its scope in the runbook and in the gate's own output line                   |
| Shell services with a watchdog have no shape check                 | 60+ watchdog kills in one night                               | contract test: shell main process plus `WatchdogSec` means `NotifyAccess = "all"` |
| A new udev rule does not reach existing nodes                      | the feature's main data path was dead after its first deploy  | keep the root `ExecStartPre` pattern; record the trap in the desktop guide        |
| Runtime repairs outlive their purpose                              | a drop-in in `/run` now duplicates the unit file              | remove the drop-in right after the deploy that carries the fix                    |
| The monitor's idle draw is known and unused                        | 24.7 W for hours while nobody looks (measured 2026-12-14)     | a standby automation through DDC/CI `0xD6`, behind the owner's go-ahead           |
| The TV's data path stops at the kernel's connector                 | power, volume and app of the TV are unknown to Home Assistant | the `webostv` integration, or four SSAP reads from the sampler, once the TV is on |

## f) Next

| #  | Task                                                                                                                                                                              | Impact   | Effort | Category      |
| -- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------ | ------------- |
| 1  | Fix line 379: `.startswith("DisplayPort")` instead of `is startswith`; parse in the same batch                                                                                    | Critical | S      | Bug           |
| 2  | Run the scratch proof (third harness, with its `check_config` precheck) on the fixed tree; every variant must PASS                                                                | Critical | M      | Quality       |
| 3  | Eval, config gate, transient-unit run of the 14-feature sampler, then deploy; verify `sensor.monitor_state` = `showing` and `NRestarts=0`                                         | Critical | M      | Bug           |
| 4  | Remove `/run/systemd/system/display-telemetry.service.d/90-notify-access.conf`, reload; verify the unit still shows `all` from its own file                                       | Medium   | S      | Cleanup       |
| 5  | Remove `/run/lg-monitor-test` (root) and the worktree `~/.cache/lg-monitor/wt`                                                                                                    | Low      | S      | Cleanup       |
| 6  | Annotate the first report (two wrong statements, a pointer to this one) and its README entry                                                                                      | High     | S      | Documentation |
| 7  | Rewrite `docs/services/display-telemetry.md`: the file table (`ddc_error`, the LG codes), the watchdog section, the relabel, the firmware section, the code table, four new traps | High     | M      | Documentation |
| 8  | `docs/services/home-assistant.md`: the display sensors, their seven states, the picture-mode sensor, what the config gate does not check                                          | High     | M      | Documentation |
| 9  | `docs/agents/desktop.md`: the `i2c` finding, `i2c-dev`, the relabel, that `ddcutil` now works for lars                                                                            | Medium   | S      | Documentation |
| 10 | `docs/DOMAIN_LANGUAGE.md`: Display telemetry, Monitor state and its states, the metered plug's load threshold                                                                     | Medium   | S      | Documentation |
| 11 | Research note `docs/research/2026-12-15_lg-displays-firmware-and-telemetry.md` with the three reports' sources                                                                    | Medium   | M      | Documentation |
| 12 | `CHANGELOG.md` entry: display telemetry, Home Assistant display sensors, the `i2c` group, the two fixes                                                                           | Medium   | S      | Documentation |
| 13 | AGENTS.md lesson: a shell loop's watchdog ping needs `NotifyAccess=all`; a new udev rule does not relabel existing nodes; `tv.home.lan` is not the television                     | Medium   | S      | Documentation |
| 14 | Run `CASES=homeassistant,homeassistant-control`; repair the three new legs if they do not fire; add a leg for the new assertion                                                   | High     | M      | Quality       |
| 15 | Contract test `tests/test-display-telemetry.nix` (notify access with a watchdog, the relabel lines, the group)                                                                    | High     | S      | Quality       |
| 16 | Pre-commit grep guard for Jinja tests that do not exist                                                                                                                           | High     | S      | Quality       |
| 17 | Turn the scratch harness into `scripts/ha-display-scratch-proof.sh` (or a flake check) with a pass/fail exit                                                                      | High     | M      | Quality       |
| 18 | Post-deploy leg for `display-telemetry`: unit steady, file under 60 s old, DDC not null when the monitor is driven, `monitor_state` not `unknown`                                 | High     | S      | Quality       |
| 19 | Regenerate the Service Matrix                                                                                                                                                     | Low      | S      | Documentation |
| 20 | Harvest this list into `TODO_LIST.md` and `docs/todo/services.md` (at most three queue rows)                                                                                      | Medium   | S      | Cleanup       |
| 21 | TV on: read `getCurrentSWInformation` and `getSystemInfo` over SSAP with the registered key; record the firmware version                                                          | Medium   | S      | Feature       |
| 22 | TV on: read volume, foreground app and power state over SSAP; decide which four reads the sampler should take                                                                     | Medium   | S      | Feature       |
| 23 | Owner, in a browser: open the 65UP75003LF support page, read the software versions (or copy the session tokens for the API)                                                       | Medium   | S      | Feature       |
| 24 | Owner, at the TV: Settings, General, About this TV, Check for updates: present or hidden                                                                                          | Medium   | S      | Feature       |
| 25 | Decide on Home Assistant `webostv` for the TV (pairing prompt on the TV)                                                                                                          | Low      | M      | Feature       |
| 26 | Owner's go-ahead, then: control the monitor (brightness through `0x10`, standby through `0xD6`), standard codes only, each write proven once                                      | Medium   | M      | Feature       |
| 27 | Standby automation: monitor to standby when the seat is idle for N minutes; measure the saved kWh against 2026-12-14                                                              | Medium   | M      | Feature       |
| 28 | Confirm the LG code names at the OSD: change response time, Black Stabilizer and gamma once by hand and compare with the sample                                                   | Medium   | S      | Feature       |
| 29 | After a day: compare "Monitor hours showing" with the plug's hours under load; record what the usage counter counts (2666 at 23:19, 2669 at 04:11, 2671 at 05:35, 2673 at 08:15)  | Low      | S      | Feature       |
| 30 | Read `0xC1`, `0x69`, `0x87`, `0xCC` (not advertised, readable on the 49U950A-W): auto-brightness flag, colour temperature in K, sharpness, OSD language                           | Low      | S      | Feature       |
| 31 | Rename or document the `tv.home.lan` vHost so the name stops reading as the television's address                                                                                  | Low      | S      | Cleanup       |

## g) Questions I cannot answer myself

1. **May I write to the monitor?** Everything so far is read-only. The two things worth writing are standard codes: brightness (`0x10`) and standby (`0xD6`, which would let an automation put the monitor to sleep when the desk is idle; it drew 24.7 W for about ten idle hours on 2026-12-14). I would write standard codes only, never `0xE2` to `0xFF`, and prove each write once while you are at the desk. Yes or no?
2. **When may the next deploy run?** The one-line template fix needs one to reach Home Assistant (the box was at io PSI 84 % and load 126 at 12:20). Until then "Monitor state" reads `unknown` while the monitor is on. Now, at a calmer hour, or with the next deploy another session starts anyway?
3. **For the TV: will you accept a pairing prompt on its screen, and is the Settings, General, About this TV, Check for updates entry visible?** The Home Assistant `webostv` integration and every firmware question need the TV on and one look at its menu; I found no citable source for what hotel mode hides, and the TV has been off the network all session.

## Evidence and leftovers

- Under `~/.cache/lg-monitor/`: `vcp-standard.txt`, `vcp-lg.txt`, `vcp-combined.txt` (the scans), `wdtest.sh`, `wdtest2.sh` (the probes; their units `wdtest-*` and `wdtest2-*` are collected), `eval-unit.json`, `eval-ha.json`, `gate2.log`, `sampler-build.log`, `ha-raw-config.json`, `ha-env.txt`, `scratch-harness.py` with `scratch/` (the two failed runs' `hass.log`).
- The auto-commit daemon carried every change into HEAD: `f69072c0f` (05:55), `0d55e4f86` (08:44), `1b701c613` (11:37), `202b52cbc` (11:39), all "chore: auto-commit".
- Blocked by tool guards this session, for the record: `rm -f` (rm-recursive-guard; nothing needed it) and `ip neigh` (dangerous-command list; `/proc/net/arp` answered instead).

**Harvest:** the follow-ups in f) are deliberately not harvested into `TODO_LIST.md` or `docs/todo/services.md`, because the owner asked for this report and then a stop. Items 1 to 3 are the ones that should not wait.
