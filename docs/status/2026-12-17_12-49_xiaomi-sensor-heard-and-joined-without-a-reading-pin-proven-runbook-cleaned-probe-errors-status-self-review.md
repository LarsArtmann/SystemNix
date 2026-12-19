# The Xiaomi sensor is heard and joined, without a reading yet; the regression pin is proven; the runbook is cleaned; two of my own probes misled me first (2026-12-17 12:49)

**Scope line.** This report covers one session on the Home Assistant Bluetooth sensor work, the follow-up section f of the report of 2026-12-16 18:35, from 11:10 to 12:49 on 2026-12-17, cut once for length at about 12:05 and resumed at 12:07. It pins HEAD `81c72f501` (`git rev-parse --short HEAD`, 12:43; the auto-commit daemon committed this session's edits in batches between 11:28 and 12:27, and this report lands after it).

**Verified here, each by a command run in this session:**

- Running system equals the newest profile generation: `readlink /run/current-system` and `readlink /nix/var/nix/profiles/system-1068-link` both give `75j6kv85nfsj…` (read 12:26 and 12:43); `pgrep -f 'bin/deploy'` printed nothing at 12:07, 12:26 and 12:43.
- The component is on the live unit: `rg -c 'python3.14-xiaomi-ble-1.25.0' /etc/systemd/system/home-assistant.service` gives 1 (11:37, and again for generation 1068 at 12:49); `journalctl -u home-assistant --since '2026-12-16 22:30'` holds 0 lines matching `Setup failed` (12:49).
- Home Assistant's API at 12:20: `/api/config/config_entries/entry` lists one `xiaomi_ble` entry, `Temperature/Humidity Sensor 874C (LYWSD03MMC)`, state `loaded`; `/api/states` holds no enabled entity of the sensor.
- The box hears the sensor: five fresh websocket subscriptions to `bluetooth/subscribe_advertisements` between 11:41:17 and 11:42:53 each found its advertisement 1.0 to 2.1 seconds old, rssi −68.
- From before the cut, kept from the session's own notes and not run again: the Discovered flow sat at its slow-discovery confirmation and the confirmation was taken through the API at 11:12 (`config_entries/flow/progress` over the websocket, the step by `POST /api/config/config_entries/flow/<flow id>`).
- The parser's own words, with its debug log on and the entry reloaded at 11:44:07: `[xiaomi_ble.parser] Parsing Xiaomi BLE advertisement data: … name=LYWSD03MMC … rssi=-69` and `Advertisement doesn't contain payload, adv: 30585b05014c874838c1a4280100` (saved in `~/.cache/xiaomi-monitor2/xiaomi-debug.log`).
- The library's source in the store (`xiaomi_ble/parser.py` of `python3.14-xiaomi-ble-1.25.0`): `self.decryption_failed = True` is the constructor's starting value (line 2148) and the frame's address is compared with the broadcasting address at lines 2270 to 2286.
- The pin: `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` on the tree with the new assertion gave rc 0 after 96 seconds; the same eval in a detached worktree with the component's line deleted gave rc 1 after 78 seconds with the assertion's message (`~/.cache/xiaomi-monitor2/mutant-eval.err`, line 29); `CASES=homeassistant bash scripts/negative-test-lints.sh`, run as the transient unit `negtest-homeassistant-20261217`, ended at 12:46 with `36 passed, 0 failed`, rc 0 (`~/.cache/xiaomi-monitor2/negtest.log`).
- `bash -n` and `shellcheck -S warning` on `scripts/negative-test-lints.sh` gave no finding; `nix-instantiate --parse` accepts the module.
- `bash scripts/check-todo-system.sh` at 12:20: `OK: TODO queue/library structure clean`, with `WARN: open queue rows 3605 exceed the ratchet cap 3555 (+50)`.
- The formatter: `dprint check` passes on the runbook, the services library, `FEATURES.md` and this session's report line of the CHANGELOG; the word list of `FEATURES.md` against HEAD differs in three tokens (`High` once less, `refresh` became `refresh.`).
- No cache file holds the API token: 67 files under `~/.cache/xiaomi-monitor2/`, 0 contain it (12:20).

**Not verified here:**

- Whether the sensor's data frames are encrypted: no data frame was seen in any window (the 150 seconds of debug log from 11:46 to 11:48 and the four-minute capture from 11:50 to 11:54 held the one capability frame only).
- That Home Assistant offers a re-authentication after the sensor's button is pressed: read from the integration's source, never observed.
- The boot entry of generation 1068 (the second leg of the anchor discipline): not read.
- The three new smoke failures behind the exit 3 of the 11:25:55 deploy (another session's): noticed in the log's last line, not read.
- No `nix flake check` for the pin: the proof is the evo-x2 toplevel evaluation and the one group of the harness.
- The pressure and memory guard readings after 11:37, and the formatter debt in the lines of other sessions in `AGENTS.md` and `CHANGELOG.md` (the hunks were listed, nothing changed).

**Close-out of the area, 2026-12-17 17:10 (the owner's request of 16:50, "Add Temperature/Humidity Sensor 874C to kitchen"):** the device carries the area `Kitchen` (`kitchen`) since 16:59:13, set through the device registry's update over the websocket (`config/device_registry/update` with `device_id` and `area_id`; the area existed, one of the instance's three, so nothing was created) and proven four ways: read back on a fresh connection at 17:00, `area_devices('kitchen')` through `/api/template` at 17:03 lists the device as the area's only one, `/var/lib/hass/.storage/core.device_registry` (read as root) was written at 16:59:23 and holds the area, and the device page reads "In Kitchen" in a screenshot of 17:10. **Correction of 17:20, same day:** this paragraph first read that the browser's profile was trashed afterwards. That was the driver's own claim (launch unit inactive, profile directory gone) and it was wrong: the browser had left the launch unit for its own scope (`app-org.chromium.Chromium-4184257.scope`) and re-created the profile after the trash. It was stopped through that scope at 17:17, and the profile was trashed and purged from the trash (three entries) at 17:18, with no process naming it and the debug port closed afterwards. Whether the re-created profile held the token was not read (the output hook redacted that count line); the token was not rotated. Corrected surfaces: this paragraph, the trap bullet on reading a page of the runbook, the library row on the probe script, and one new bullet in `AGENTS.md`. Question 3 is answered for the area; the readings are still missing (no data frame, no flow in progress at 16:58), so questions 1 and 2 stand. Two things of this afternoon differ from the morning's notes: the instance already had the three areas `Living Room`, `Kitchen` and `Bedroom`, and in 2026.12 the area and device registries answer websocket commands only.

**Close-out of the readings, 2026-12-19 22:05:** the question this report left open is answered, with two patches and one defect found on the way. (1) The library patch (`pkgs/xiaomi-ble-lywsd03mmc-poll.patch`, commit `857141282`) went live with generation 1072 (09:14 that day): the entry has three entities in the kitchen, `sensor.kitchen_temperature_humidity_sensor_874c_{temperature,humidity,battery}`, and the area page shows them (screenshot of 21:44: 25.8 °C, 38.17 %, 100 %). (2) Defect: the values did not refresh. At 11:17 all three carried 08:14:18 UTC; by the evening they had moved twice (12:04:42 and 18:40:26). Cause, read from the sources of 2026.12.2 and habluetooth 7.2.2 and matched against four debug windows and the manager's cache (the sensor was received every 2 to 6 s at −67 dBm while the integration logged nothing): the coordinator's handler, the only place that asks `poll_needed`, is a change-driven callback, and a sensor that repeats one frame is dispatched once per start of Home Assistant. My first proof (the library alone, outside Home Assistant) could not see that. (3) Fix: `pkgs/home-assistant-xiaomi-ble-poll-on-every-advertisement.patch` (a per-address subscription that runs the coordinator's handler for device id `0x055B` while the device is pending or polled for values) and the library with its own minute timer (the coordinator's second argument is an age on 2026.12.2); commit `279713723`; pinned by `checks.x86_64-linux.home-assistant-xiaomi-ble-poll-trigger-selftest` (the entry setup of the built package with a fake host; the reversed patch must fail) and the rewritten library selftest; the real sensor read again at 18:08 (25.828 °C, 38.17 %); the system built from a clean worktree names the patched package and the library in the unit. (4) Not done at this close-out: the deploy of the second patch. Three attempts were refused by the entry gates (19:02 and 21:33: a memory guard trip inside the last 60 minutes; 21:22: an IO storm with the build cache disk at 102 % busy), all from other sessions' work, and forcing is the owner's token. HEAD does not build the host at this hour either (another session's `paperless-facts.nix` names `cfg.user` without declaring it), so the deploy tree is the revision generation 1072 was built from (`e8d652a84`) plus the four files. Harvested: the library row "join the Xiaomi sensor" carries the new state, the decision row and the watch row say what is still open, and the upstream row asks for both patches.

## What I forgot, what I could have done better, what can still improve

**Forgotten or left out**

1. The boot entry of the running generation was never compared with its profile after the four deploys of the morning; I read the profile half only.
2. The `[ready]` rows of this work were never in the queue (`git log -S` on their titles in `TODO_LIST.md` finds no commit): they sat in the library with "queue twin owed", so the task pool never saw them. I found this at 12:10 while looking for rows to tick.
3. The index of the status reports (`docs/status/README.md`) was not updated for the close-out written into the report of 2026-12-16; this report adds its own entry.
4. A stale state word of another session in the runbook (the home location, "in tree, deploy pending at authoring") was seen at 12:05 and left standing.
5. The scratch directory `~/.cache/xiaomi-monitor2/` (67 files: probe scripts, logs, two formatter proofs) was kept as evidence and is not listed anywhere a later session would look.

**Could have done better**

1. I decoded the websocket's advertisement data as base64, read a 21-byte frame that does not exist, and built a theory of an unusual frame format on it; the websocket delivers hex strings. Printing the raw value first would have saved three probes and about fifteen minutes.
2. My first debug window (75 seconds) produced no line because I set one logger and the integration's callback did not fire; the second attempt set both loggers and reloaded the entry, and answered in 25 seconds.
3. I wrote "its data frames are encrypted" into the CHANGELOG and `FEATURES.md` on the strength of a diagnostics flag that is true from construction; I read the library's source two minutes later and corrected both before the daemon committed them (`git log -S"the entry's diagnostics say"` finds no commit).
4. The scoped formatter run rewrote another session's lines in the module; I rebuilt the file from HEAD plus my four lines.
5. The session was cut for length at 12:05: the context went into long lines and into waiting loops, not into work.
6. A two-line harness leg was proven by a 34-leg group run of 47 minutes, because the harness has no filter for one leg.

**Can still improve:** the items of section e).

## a) Fully done

1. **Section f1 of the earlier report: the deploy question.** The component went live with generation 1064 (the 22:10:05 deploy of 2026-12-16, another session's) and stayed through 1065 to 1068. The runbook, `CHANGELOG.md` and `FEATURES.md` name that generation instead of "deploy pending" (`71d7f2b5e`, `20b24953c`); the library row is ticked (`20b24953c`). Evidence: the two `rg` and `journalctl` reads of the scope line.
2. **Section f2, the part an agent can do: the discovery.** The Discovered flow stood at its slow-discovery confirmation; the confirmation was taken through the API at 11:12 (before the cut; see the scope line); the entry is loaded. What keeps the reading out is named with the parser's own log line and recorded in the runbook (`71d7f2b5e`).
3. **Section f3: the regression pin.** A `config.assertions` entry in `modules/nixos/services/home-assistant.nix` refuses a build whose component list lacks `xiaomi_ble`, and `scripts/negative-test-lints.sh` carries the leg `homeassistant/xiaomi-ble-dropped` (`20b24953c`). Evidence: the pristine evaluation, the mutated evaluation and the group run of the scope line. The library row is ticked (`81c72f501`).
4. **Section f6: the runbook.** Nine duplicated lines removed (the header line and eight Traps bullets; each still present once) and the documented option path `config.services.home-assistant.configCheck.drvPath` evaluates to a derivation, so it stays (`71d7f2b5e`).
5. **Section f7: the lessons.** One bullet under Session Discipline in `AGENTS.md` (`f959a9502`): the deploy question at the start, long output to a file first, a path from a summary listed before it is quoted, the stdin form of the formatter proof, the websocket command for the flows in progress.
6. **`FEATURES.md`.** Two table rows had one cell more than their table (a DNS failover row and a Raspberry Pi 3 row), the shape in which `dprint fmt` drops the overflow; both given their table's column count, the file realigned with the pipe-count and word proof, and now clean (`9a79abbe8`).
7. **Bookkeeping.** A close-out paragraph at the head of section f of the report of 2026-12-16 (`81c72f501`); the four finished rows of `docs/todo/services.md` ticked with their evidence.

## b) Partially done

1. **The sensor's first reading.** Works: the entry, the device, the signal-strength entity (off by default). Open: temperature, humidity and battery. Blocker: the sensor's button, which only the owner can press, then the bind key if a form asks for it. Effort: the owner's minute, then ten minutes of mine to read the result.
2. **The pin is in tree, not deployed.** The next deploy of any session carries it; a generation built from `20b24953c` or later has it. Effort: none of its own.
3. **The runbook's joining steps.** Step 2 states what the integration is expected to do after a button press; that sentence rests on its source, not on an observation. Effort: S, once the owner has pressed the button.
4. **The harvest of this report.** The new rows are in the domain libraries only: the queue is 50 rows over its ratchet cap (3605 against 3555, the gate's line of 12:20) and this session closed no queue row, so minting queue rows would break the queue's own rule of closing as many as are minted. Deliberately not harvested into `TODO_LIST.md` for that reason; each row carries "queue twin owed".

## c) Not started

1. **The owner's steps:** press the sensor's button; type the bind key into the form if one appears (the row `Home Assistant: join the Xiaomi sensor and report what the dialog asked`, `[blocked:user]`).
2. **The ruling:** where the readings show and what raises an alert (the row `Home Assistant: where the Xiaomi sensor's readings show, and what raises an alert`, `[decision]`).
3. **A silence alert for the sensor** once it reports: the integration has no check of its own.
4. **A probe script in `scripts/`** for what this session did with five ad-hoc scripts under the cache directory.
5. **A filter for one leg in the negative-test harness.**
6. **The stale state word of the home location** in the runbook (another session's line).
7. **The formatter debt** in other sessions' lines of `AGENTS.md` and `CHANGELOG.md`.

## d) What went wrong (this session only)

1. **A wrong frame, believed for a quarter of an hour.** Severity: no damage outside the session, no wrong line committed. Root cause: I decoded a hex string as base64 and reasoned on before printing the raw value. Mitigation: the runbook's new trap bullet names the hex form; the lesson "raw value first" is not written anywhere yet.
2. **A claim that rested on a default.** `decryption_failed: true` in the entry's diagnostics was read as proof of encrypted data frames; the flag is true from construction. Severity: it sat in two edited files for about two minutes; the daemon's commit of 12:16 carries the corrected text. Root cause: a diagnostics field read without its source. Mitigation: the runbook now says the flag is the parser's starting value.
3. **The session was cut for length once** (about 12:05). Severity: one lost loop over the pin edit and a fresh re-pin of every fact. Root cause: output volume across a long session.
4. **Five small slips, each caught in its own minute:** a scoped formatter run that reformatted another session's lines (rebuilt from HEAD plus my block); a search command that would have walked the whole Nix store (`/run/current-system/..` is the store's root; the job was stopped at once); an anchor check that printed "NOT anchored" because it compared a link's name with a store path; two close-out times written five to thirteen minutes ahead of the clock (corrected before the commit); a Python line with a stray character (rerun).
5. **Outside this session, noticed and not read:** the 11:25:55 deploy of another session ended with `deploy exited code=3` on `NEW smoke failures vs the previous run's baseline` at 11:53:36; generation 1068 is what it switched to and it is anchored. Severity: unknown until someone reads the failures.

## e) What we should improve

1. **Print the raw value before decoding it.** Every probe of a serialization I do not know (websocket fields, log lines) should print the untouched value once. Impact: fifteen minutes and a wrong theory today. Fix: one line in the runbook's trap list (done for this API) and the same habit in the next probe script.
2. **One probe script instead of five ad-hoc ones.** The flows in progress, a step's confirmation, an advertisement sample, a logger window and the entry's diagnostics were five scripts under `~/.cache/xiaomi-monitor2/`. Impact: the next sensor costs the same hour again. Fix: `scripts/hass-ble-probe.sh` (or a Python entry under `scripts/`) with those five modes, reading the token at runtime, and the port-audit form the scripts obey (`lib/ports.nix`, `script-port-audit.nix`).
3. **A filter for one leg in the negative-test harness.** `CASES=<group>` runs a whole group; a two-line leg cost 47 minutes of evaluations on a loaded box. Fix: accept `CASES=<group>/<leg>` next to the group form.
4. **A freshness check for the sensor** as soon as it has a reading, the same rule as every scheduled producer (`pimsync`, the mic monitor): a stamp it advances, and an alert when the stamp is old. The row exists in the library.
5. **The queue's cap keeps agent-actionable rows away from the pool.** This work's rows carried "queue twin owed" for a day; the pool could not harvest them, and they were done only because this session returned. Fix: lower the cap after today's shrinks (`scripts/check-todo-system.sh --ratchet-down` after a committed shrink) or close queue rows in the same session that mints them.
6. **The formatter's silent cell loss needs a guard.** `FEATURES.md` held two rows that `dprint fmt` would have cut; the proof used here (pipe count per line and word list before and after) is a script away from being a pre-commit leg for markdown tables.
7. **Report writing before the context runs out.** The cut of 12:05 fell between the pin's proof and its bookkeeping; a report written at the first sign of a long session would have kept the facts.
8. **Read a diagnostics flag's source before quoting it.** One `rg` in the store path answers whether a field is evidence or a starting value.

## f) Next

| #  | Task                                                                                                                                                                                    | Impact   | Effort | Category      |
| -- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------ | ------------- |
| 1  | Owner: press the sensor's button and type the bind key if a form asks for it; say what the dialog asked (library row exists, `[blocked:user]`)                                          | Critical | S      | Feature       |
| 2  | Owner: rule where the readings show and what raises an alert (library row exists, `[decision]`)                                                                                         | High     | S      | Feature       |
| 3  | After the first reading: read the entry's diagnostics again and write the time of the first reading and whether the frames were encrypted into the runbook's Measured table             | High     | S      | Documentation |
| 4  | Add a silence alert for the sensor (a stamp it advances, a notification when it is old) and name it in the runbook's Monitoring bullet                                                  | Medium   | M      | Feature       |
| 5  | Write the probe script in `scripts/` (flows, confirm, advertisement sample, logger window, diagnostics) and point the runbook at it                                                     | Medium   | M      | Quality       |
| 6  | Give the negative-test harness a one-leg filter (`CASES=group/leg`)                                                                                                                     | Medium   | S      | Quality       |
| 7  | Verify the home location on the live instance and correct the runbook's "deploy pending at authoring" for it                                                                            | Low      | S      | Documentation |
| 8  | One guarded formatter pass over `AGENTS.md` and `CHANGELOG.md` (pipe count and word list proof per file), other sessions' lines included                                                | Low      | M      | Cleanup       |
| 9  | Read the boot entry of generation 1068 against its profile (the second leg of the anchor discipline)                                                                                    | Medium   | S      | Verification  |
| 10 | The next deploy: confirm that its generation was built from `20b24953c` or later, so the pin is live, and turn the "in tree, deploy pending" words in the CHANGELOG and the library row | Low      | S      | Documentation |
| 11 | Whoever owns the 11:25:55 deploy: read its three new smoke failures (exit 3)                                                                                                            | High     | M      | Bug           |
| 12 | Prune the four `[x]` rows of this work from `docs/todo/services.md` in the next prune pass (the CHANGELOG carries them)                                                                 | Low      | S      | Cleanup       |

**Harvest of this list:** rows 4, 5, 6, 7 and 8 are new rows in the domain libraries as of this report (`docs/todo/services.md` for 4, 5 and 7; `docs/todo/pipeline.md` for 6 and 8), each tagged `[ready]` or `[watch]` and citing this report. Rows 1 and 2 were rows already. Rows 3, 9, 10 and 12 are parts of rows that exist or of the next ordinary pass and were deliberately not given rows. Row 11 is not a row: I do not know which session owns that deploy, and a second row for a failure someone may be reading would be noise; it is recorded here for the owner. No row went into `TODO_LIST.md`, for the reason in section b.

## g) Questions I cannot answer myself

1. **Is the sensor's broadcast encrypted, and which way do you want to go if it is: the bind key of the stock firmware, or the pvvx firmware, which broadcasts in the clear?** I tried: four minutes of listening and a debug window saw one capability frame only, so the data frames' form is unknown to me; whether the sensor sits in a Mi Home account is yours to know. If the form appears after the button press, the key path needs the Mi account (or the extractor tool); pvvx needs a browser with Bluetooth on a machine near the sensor.
2. **Where should the readings show, and what should raise an alert?** The Health dashboard has Body, Activity and Phone tabs and names only entities of its modules; a room climate card would be a new tab or a new dashboard. Thresholds (a room below 16 or above 28 degrees, a battery under 10 percent) are yours to set.
3. **In which room does the sensor stand, and what should it be called?** Home Assistant names the device `Temperature/Humidity Sensor 874C` and gives it no area; the entity names and any room-based automation should carry the room's name.

Evidence of this session is under `~/.cache/xiaomi-monitor2/` (probe scripts, the two debug logs, the harness log, the evaluation outputs).
