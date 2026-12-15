# Home Assistant Bluetooth page audited: healthy, nothing to repair; the runbook holds the measured state and a repaired page-check recipe; the Visualization is read (teal needs a device with a Bluetooth address), no live change made (2026-12-15 07:29: status and self-review)

**Scope line.** This report describes the session of 2026-12-15 02:30 to 07:29 CET. **Verified here:** the Bluetooth page of the live Home Assistant (2026.12.1, generation 1055) through five JPEG captures made with a headless Helium driven over the DevTools protocol (`~/.cache/home-assistant/bt/page-{dashboard,adapter-info,connection-monitor,advertisement-monitor,visualization}.jpg`, 04:18 to 04:26; four of them read, the connection monitor was captured and not read); the scanner state over the websocket (`bt/ws-info.py`: `bluetooth/subscribe_scanner_details`, `subscribe_scanner_state`, `subscribe_connection_allocations`, `repairs/list_issues`, a 30 s `subscribe_advertisements` sample); the adapter with `bluetoothctl show`, `bluetoothctl list`, `btmgmt info` and `/sys/class/bluetooth/hci0/device/uevent`; the journal of the unit from its start (`journalctl -u home-assistant --since "2026-12-15 01:59:00"`, 793 lines to 04:01, saved as `bt/journal-since-start.txt`); the deployed sources read in the nix store (`components/bluetooth/websocket_api.py` and `config_flow.py`, `components/shelly/manifest.json`, `__init__.py`, `coordinator.py`, `utils.py`, the manifests of `apple_tv`, `cast`, `husqvarna_automower_ble`, `samsungtv`, `webostv`, `bluetooth_le_tracker`, `habluetooth/manager.py`) and the frontend chunks of `hass_frontend` 20261125.5 (`18609`, `62629`, `65350`, `83857`, `86875`); the runbook edit through its commit `7c8c95f74` (pre-commit hook green in 2 min 37 s). **NOT verified here:** the cause of the three advertisement rows that carry no signal strength; why the plug's own advertisement was last seen two hours before the capture; whether a device made by `bluetooth_le_tracker` counts as a known device in the Visualization (the grep of its platform files found no Bluetooth connection, which suggests it does not); whether the Shelly integration keeps reading the plug with the Bluetooth entry switched off (read from its source only, and moot since the owner keeps Bluetooth); whether the plug can act as a Bluetooth proxy (`is_rpc_ble_scanner_supported` reads two runtime flags I did not query on the plug); the content of the connection monitor capture; everything about the display telemetry sensor except the journal lines quoted below (its owning session reports in [2026-12-15_03-12](./2026-12-15_03-12_lg-display-telemetry-live-since-gen-1055-crash-looping-on-watchdog-ddc-blind-i2c-nodes-unlabelled-firmware-no-agent-path-status-self-review.md), which I did not read). No setting of the live instance was changed, no Nix file was touched, nothing was deployed. **HEAD at report time: `edfa93660`.**

**Follow-ups of section (f) are deliberately not harvested** into `TODO_LIST.md` and `docs/todo/services.md` in this session: the owner ordered a report and then a wait (2026-12-15 07:2x). Every row of (f) is written to be lifted as it stands.

## What was asked

1. 02:3x, with the link `https://hass.home.lan/config/bluetooth/dashboard`: "What can we improve?"
2. After the first answer: "Home Assistant does need Bluetooth. I just want to improve the detected devices in the Visualization."

## The measured state (the facts behind every claim below)

| Fact | Reading | Where it comes from |
| ---- | ------- | ------------------- |
| Home Assistant | 2026.12.1, nixpkgs package `piyvz4anv7kgqdc618l5jyd3xqa1f8j6-homeassistant-2026.12.1`; running generation `system-1055-link`; unit started 01:59:08, `NRestarts` 0 | websocket `auth_required`, `readlink /nix/var/nix/profiles/system`, `systemctl show home-assistant.service` |
| Page, 04:18 | `Online`, `0/5 connections active`, `1 adapter`, `0 connections`, `24 advertisements` | `bt/page-dashboard.jpg` |
| Advertisements table, 04:24 | 19 rows, all under the source `hci0`, column `Device` empty on every row; 7 rows carry a name (three televisions, the plug at -51 dBm, three other devices), 12 show only an address | `bt/page-advertisement-monitor.jpg` |
| Visualization, 04:26 | every device grey (legend: `Unknown devices`), no teal node (legend: `Known devices`) | `bt/page-visualization.jpg` |
| Adapter row, 04:20 | `Auto (passive)`, `0/5 connections` | `bt/page-adapter-info.jpg` |
| Scanner over the websocket | `hci0 (DC:56:7B:FB:1E:5E)`, scanner type `usb`, `connectable: false`; requested mode `auto`, current mode `passive`; 5 connection slots, 5 free, none allocated | `bt/ws-info.py`, run twice |
| Config entries | `bluetooth`: title `MediaTek Inc. Wireless_Device (DC:56:7B:FB:1E:5E)`, source `integration_discovery`, loaded; `shelly`: loaded | `config_entries/get` |
| Repairs | one issue, the orjson alert of 2026.12.1, `ignored: true` | `repairs/list_issues` |
| Adapter hardware | MediaTek (manufacturer 70), USB `e8d:0717`, driver `btusb`, HCI version 13; powered, BR/EDR and LE, neither discoverable nor connectable; 16 advertising instances of up to 251 bytes; advertisement monitors of type `or_patterns`; `Discovering: no` at 02:4x while Home Assistant reported mode `passive` | `bluetoothctl show`, `btmgmt info`, `uevent` |
| 30 s passive advertisement sample (about 02:45) | 43 add events, 0 remove events, 17 distinct addresses: the plug, three Samsung televisions, one LG television, unnamed devices carrying manufacturer data of Apple (76), Google (224) and others | `bt/ws-info.py` |
| Journal since the unit's start | 793 lines, none about Bluetooth, BlueZ, the adapter or `habluetooth` | `bt/journal-since-start.txt` |
| Host | I/O storm for the whole session: load 221.78 and io PSI `some avg10` 97.09 % at 02:40:39; load 169.77 and 79.32 % at 06:27:35 | `uptime`, `/proc/pressure/io` |

Three rows of the table read an RSSI of -127. That is `NO_RSSI_VALUE` in `habluetooth/manager.py` (`service_info.rssi or NO_RSSI_VALUE`): the value Home Assistant prints when a report carried no signal strength, not a measurement. The same three rows, and the plug's row, read `Updated: 2 hours ago` at 04:18 while other rows read seconds or minutes.

## How the Visualization decides what it draws (read from the frontend, not guessed)

The page is the chunk `83857.88ca7f900e5c1d48.js` of the deployed frontend:

- **Known device (teal):** a device registry entry whose `connections` contain `("bluetooth", <address>)` for an address that is advertising. Its label is the device's `name_by_user` or `name`, its tooltip carries its area, and a click opens the device page.
- **Unknown device (grey):** any other advertising address. The label is the name from the advertisement, or else the bare address.
- **Scanner (cyan):** each adapter or proxy, one quarter of the radius out from the `Home Assistant` node.
- **Links:** one line per scanner that hears the device. Its width follows the RSSI (3 above -33, 2 above -66, else 1); for a known device its colour follows the RSSI too, for an unknown device it is always the disabled colour.
- **Position:** the radius grows as the signal weakens; the angle is spread around the scanner. One scanner gives a ring, not a direction.

Which integrations create a Bluetooth connection in this build: `shelly` only for its BLU devices (`shelly/utils.py:922`); the plug's own device carries its network address only (`shelly/coordinator.py:218`). `samsungtv` and `webostv` have neither Bluetooth discovery nor a Bluetooth connection. So today nothing can turn a device teal, which is why the map is all grey.

## a) FULLY DONE

| What | Evidence | Scope |
| ---- | -------- | ----- |
| The Bluetooth page and the adapter were audited against the live instance; the verdict is "healthy, nothing to repair" | the table above; captures and scripts under `~/.cache/home-assistant/bt/` | Home Assistant only |
| `docs/services/home-assistant.md` gained a `## Bluetooth` section: why Home Assistant scans, the adapter's identity and capabilities, the state read on 2026-12-15, the three websocket commands, and the decision the owner has since taken (keep) | commit `7c8c95f74`, 16 insertions and 1 deletion, hook green; the commit is on `origin/master` | `docs/services/home-assistant.md` lines 58 to 71 |
| The runbook's recipe for reading a signed-in page without a person was repaired: since the Pocket ID sign-in the token has to be written from a path that does not redirect, after the browser has reached the instance | the same commit; the working run is `bt/shot-bt.py` (five pages, 10 min 37 s) | runbook, Traps |
| The headless browser units were stopped, the three browser profiles (they held the token in local storage) were trashed, the daemon-pause marker was removed and its deadman timer stopped | `ss -ltn` shows no listener on the debug port; `ls -d profile*` empty; `ls .tq` empty | this session's scratch |

## b) PARTIALLY DONE

| Item | What works now | What remains open | Blocker | Effort |
| ---- | -------------- | ----------------- | ------- | ------ |
| "Improve the detected devices in the Visualization" (request 2) | The rule behind the picture is known (teal needs a device registry entry with a Bluetooth address; names come from the advertisement; one scanner gives a ring) | No change was made to the instance or the tree; no before/after exists | The owner's answers to section (g): which devices are theirs, what "improve" means first, and whether a script may change the entry options | S to M |
| Runbook: the decision paragraph | Written as "an open decision for the owner" | The owner has decided (Home Assistant does need Bluetooth); the paragraph must say so and the "switch it off" branch can shrink to one sentence | None; one line, not yet edited because the owner ordered a wait | S |
| Runbook: the Visualization rules | The Bluetooth section lists the page's numbers | The rules above (teal, grey, line width, ring) are only in this report | None | S |
| Connection monitor capture | `bt/page-connection-monitor.jpg` exists (33,455 bytes) | Not viewed | None | S |

## c) NOT STARTED

| Item | Why not | Still wanted? |
| ---- | ------- | ------------- |
| Scanning mode `active` with a measured before/after (named rows, update cadence, stale rows) | Stopped by the owner's order to report and wait; I had just finished reading the frontend and sources | Yes, it is the cheapest lever for request 2 |
| Making the household's devices teal (an integration per device, or `bluetooth_le_tracker` after proving on a scratch instance that its devices count as known) | Needs the list of the owner's devices and a Nix change plus a deploy | Yes, it is the core of request 2 |
| A Bluetooth proxy away from the host for range and for a second direction in the picture | Hardware placement is the owner's | Open |
| A post-deploy leg that reads the scanner state over the websocket (at least one scanner, current mode not `none`) | Only worth it now that Bluetooth stays | Yes |
| Harvest of section (f) into `TODO_LIST.md` and `docs/todo/services.md` | The owner ordered a wait | Yes, after the instructions |
| Investigation of the three no-signal-strength rows and of the plug's two-hour-old advertisement | Not attempted | Low |

## d) TOTALLY FUCKED UP!

Nothing destructive happened: no deploy, no live setting changed, no secret in the tree or in the output (the token was read by the scripts from its off-repo file and never printed; the profiles that held it are trashed). What went wrong is process:

1. **The first answer took 2 h 40 min, and most of that was a detour.** The websocket had the decisive facts by about 02:45 (one adapter, mode `auto` and `passive`, 0 of 5 connections, every device unknown, no Bluetooth line in the journal). The screenshot proof took until 04:26 because I reused the cached `~/.cache/home-assistant/shot.py` without checking that its first step still held after the Pocket ID sign-in: without a token `/` now ends on Pocket ID's login page, and a token write that runs before the browser has left `about:blank` (normal under this storm) lands nowhere. One run of five pages came back as five copies of the login page; that browser unit then ended at its seven-minute limit before the next driver could connect. Severity: 90 lost minutes of an agent session on a box that needs none. Root cause: a remembered recipe used as if it were fresh. Fixed in the runbook (`7c8c95f74`), not yet in the owner's answer.
2. **A false zero, caught before it was written down.** The first websocket script did not read the socket during its collection window and reported "0 advertisements in 25 s". A leftover-events line exposed it; the corrected script read 43 add events in 30 s. Severity: none this time; the same slip in a gate would be the `producer | grep -q` class of 2026-11-27.
3. **Output lost to buffering and timeouts.** A 6 min 40 s background run printed only its first line because the driver's stdout was block-buffered and the 400 s timeout killed it. Fixed by unbuffered output into a file and a 1700 s timeout.
4. **A recommendation that answered the wrong question.** The first answer's pick was "leave Bluetooth until a device exists". The owner's reply says Home Assistant does need Bluetooth. I never asked what Bluetooth is for in this instance before ranking the options.
5. **Two names of devices whose owner I do not know are now in a public runbook, and the commit is on origin** (`7c8c95f74` names the two kinds of device that read -127; the section also prints the adapter's address and the plug's Bluetooth name, which are the household's own). If those two are neighbours' devices the names should go. Severity: low (a device name, no credential), but it is the owner's call, and it is on origin's history either way. Question (g) 1.
6. **The runbook is still red under `dprint check`** (`rc=20`, 07:0x) on its three pre-existing tables. My edit added no table and the pre-commit hook does not run dprint, so the commit passed. This is the tree-wide class of 2026-12-14 (446 unformatted files); formatting the whole file would realign the tables under another session's edits.
7. **I added three headless browser launches and two websocket runs to a box at io PSI 79 to 97 %.** Small, and none of them tripped the memory guard as far as I read (I did not check the guard's journal), but the first browser run could have been skipped: the owner was looking at the page and could have confirmed it in one line.

## e) WHAT WE SHOULD IMPROVE!

| What is suboptimal | Impact | Suggested fix |
| ------------------ | ------ | ------------- |
| The page-check recipe lives as a scratch script under `~/.cache`, rebuilt by every session | Two sessions have now rebuilt it; the second lost 90 minutes to a stale copy | Keep the recipe in the runbook (done) and make the scratch driver read its steps from nothing it remembers: token page first, then wait for the origin |
| `document.body.innerText` came back empty on all five Home Assistant pages while the screenshots rendered them | Text extraction, the cheap half of a page check, is unusable until the cause is known | One probe with a deep shadow-DOM walk (`composedPath` or a recursive `shadowRoot` read); if it works, the recipe gains a text check next to the JPEG |
| The Visualization can only show teal devices that an integration registered with a Bluetooth address, and nothing in this build registers the household's devices | The map stays all grey whatever the scanning mode | Prove on a scratch instance which route makes a device known (`bluetooth_le_tracker`, or the device's own integration), then declare that route in the module for the owner's addresses |
| Scanning mode `auto` falls back to passive when no integration asks for active scanning, which is this instance | Advertisements arrive without their scan response, so fewer rows carry a name | Set `active` for a measured hour and compare the named rows and the stale rows with the 04:24 table; keep it if it helps |
| One scanner gives a ring | The picture says how far, never where | A proxy in another room when Bluetooth devices exist that the host's adapter cannot hear; the plug can be one only if `rpc_supports_scripts` is true on it (unverified) |
| No monitoring of the scanner | A dead adapter shows on this page and nowhere else | One post-deploy leg over the websocket: at least one scanner, `current_mode` not `none` |
| The decision paragraph in the runbook is already stale | The next reader is offered a decision that is taken | One line after the owner's instructions |
| Follow-ups of a session are written only when a report is written | This session wrote none for five hours | Nothing to change in the rules; this report is the harvest |

## What I forgot, what I could have done better, what I can still improve

**Forgot**

- To check the cached recipe against the deployed sign-in (the Pocket ID deploy changed the first step).
- That a fresh browser starts on `about:blank` and that nothing guarantees the first navigation has finished.
- To read the socket during a collection window; and to flush output.
- To size the browser unit's runtime limit for the storm.
- To ask what Bluetooth is for before recommending to leave it.
- To view the connection monitor capture.
- That two device names of unknown owner would land in a public file.
- To harvest follow-ups (deliberate since the owner's order; listed in (f) ready to lift).

**Could have done better**

- Answer at about 02:50 with the websocket facts, say that the screenshot proof was still running, and ask the one question that mattered (what is Bluetooth for here).
- Batch the store and frontend reads: eight separate calls read five chunks under a storm where each call costs minutes.
- Name the unknown-owner devices in the runbook only by kind, never by name, until the owner says whose they are.

**Can still improve** (in the order I would take them after the owner's instructions): the runbook's decision paragraph and the Visualization rules; the active-scanning A/B; the known-device route; the scanner leg in the post-deploy check; the two investigations; the harvest.

## f) Next tasks (16, ranked by impact; ready to lift into the queue)

| # | Task | Impact | Effort | Category |
| - | ---- | ------ | ------ | -------- |
| 1 | Home Assistant, Visualization: switch the adapter to scanning mode `active` for one measured hour and compare named rows, update cadence and stale rows against the 04:24 table of 2026-12-15; keep it only if it helps | High | S | Feature |
| 2 | Home Assistant, Visualization: with the owner's list of devices, prove on a scratch instance which route registers a device with a Bluetooth address (`bluetooth_le_tracker`, or the device's own integration), then declare it in `services.home-assistant.config` for those addresses and deploy | High | M | Feature |
| 3 | Home Assistant: correct the decision paragraph of `docs/services/home-assistant.md` (Bluetooth stays) and add the Visualization rules (teal, grey, line width, ring) | Medium | S | Documentation |
| 4 | Home Assistant: runbook hygiene, remove the two device names of unknown owner from `docs/services/home-assistant.md` if the owner says they are not his (they are on origin's history) | Medium | S | Documentation |
| 5 | Home Assistant: post-deploy leg that reads `bluetooth/subscribe_scanner_details` and `subscribe_scanner_state` over the websocket and fails on no scanner or mode `none` | Medium | S | Quality |
| 6 | Home Assistant 2026.12.2 or later: the nixpkgs lock move that replaces orjson (existing row `docs/todo/services.md:1398`) | High | S | Bug |
| 7 | Home Assistant, Bluetooth: find why three advertisement rows carry no signal strength (`NO_RSSI_VALUE`) and were last updated two hours before the capture | Low | S | Investigation |
| 8 | Home Assistant, Bluetooth: find why the plug's own advertisement goes stale for hours (its Bluetooth keep-alive setting, read over RPC with `Blu.GetConfig` and `Blu.GetStatus`) | Medium | M | Investigation |
| 9 | Home Assistant, Bluetooth: read on the plug whether it can be a Bluetooth proxy (`Shelly.GetDeviceInfo` or the entry's `rpc_supports_scripts`), and write the result in the runbook | Medium | S | Investigation |
| 10 | Home Assistant, Bluetooth: decide with the owner whether a proxy goes where Bluetooth devices are that the host cannot hear | Medium | M | Feature |
| 11 | Home Assistant: make `document.body.innerText` extraction work on its pages from a headless browser (deep shadow-DOM read), so a page check has text beside the JPEG | Low | S | Quality |
| 12 | Home Assistant: bring the connection monitor capture of 2026-12-15 04:22 into the record, or state that the page needs no section | Low | S | Documentation |
| 13 | Home Assistant: run `dprint fmt` on `docs/services/home-assistant.md` at a quiet moment (three tables), proving it on a copy first | Low | S | Cleanup |
| 14 | Harvest rows 1 to 12 of this table into `TODO_LIST.md` and `docs/todo/services.md` after the owner's instructions | High | S | Documentation |
| 15 | `sensor.display_telemetry`: the live journal logs `Error rendering availability template ... 'dict object' has no attribute 'measured_at'` about every 5 to 20 minutes since 01:59:15 (count in `~/.cache/home-assistant/bt/journal-since-start.txt`); for the owning session of the 03:12 report, not checked here whether it is known | Medium | S | Bug |
| 16 | `docs/services/home-assistant.md`, Measured table: record the active-versus-auto numbers once task 1 has run | Low | S | Documentation |

## g) Questions I cannot answer myself

1. **Which of the detected devices are yours?** On the list are the plug, three Samsung televisions, one LG television, two devices of one kind with a short name, one device named after a place, and twelve unnamed addresses. I cannot tell yours from the neighbours' (the two kinds named in the runbook are the ones at stake in (f) 4). This decides which devices can become teal and which names may stay in the public tree.
2. **What should "improve the detected devices" mean first?** More names on the rows, your devices teal and clickable, fewer stale rows, longer range through a proxy, or several of these. I can do all four, but not in one step, and the first two need different work.
3. **May a script change the two entry options of the live instance from now on** (the adapter's scanning mode, and the Shelly entry's Bluetooth scanner mode) over the websocket with the off-repo token, and switch them back if the measurement says so, or do you want to make those clicks yourself?

## Session timeline (CET)

| Time | Event |
| ---- | ----- |
| 02:30 | request 1; runbook, hardware config and module read |
| 02:40 | host at load 221.78, io PSI 97.09 % |
| 02:42 to 02:45 | websocket: first run reported a false zero (socket not read during the window), second run 43 add events, 17 addresses |
| 02:50 | first capture: five pages, all Pocket ID's login page |
| 03:00 to 03:50 | store and frontend reads; each tool call minutes long |
| 03:55 | probe: token write landed on `about:blank`; target page ended on Pocket ID |
| 04:10 | third browser unit (one hour limit), driver with origin wait |
| 04:04 | journal read: 793 lines, no Bluetooth line |
| 04:18 to 04:26 | five captures; job 10 min 37 s |
| 05:03 | runbook edited (Bluetooth section, recipe) |
| 05:05 to 05:08 | commit `7c8c95f74` under the daemon-pause lease, hook green |
| 05:10 | first answer |
| 05:10 to 06:27 | request 2: visualization chunk, tracker platform, TV and Shelly integrations read; no change |
| 07:29 | this report at HEAD `edfa93660`; the runbook commit is on origin |
