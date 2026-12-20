# The kitchen's Xiaomi sensor refreshes, but Home Assistant reads a stored value and not the measurement the sensor shows: the live stream is found and the fix is not written; three headless browsers stopped; five deploys refused (2026-12-20 15:45)

**Scope.** This report covers one session's work on the Xiaomi "Smart Temperature and Humidity Monitor 2" (`LYWSD03MMC`, `A4:C1:38:48:87:4C`) in Home Assistant on evo-x2, from the morning of 2026-12-19 to 15:45 on 2026-12-20, and what that work touched. It describes `d3d0431ae`.

**Verified here, at report time or with the time named:**

- Live state, read with `bash ~/.cache/xiaomi-monitor2/verify-live.sh` at 15:00 and with a state read at 15:40: profile `system-1075-link`, Home Assistant active since 2026-12-20 04:31:34, the running process finds the library `brhj6ssm2xmwfd8qksg5wcyw77wj13dz-python3.14-xiaomi-ble-1.25.0` (own-timer lines 4), the unit's package is `68g102inz9dqp5rw8g54amaizh369zv3-homeassistant-2026.12.2` (subscription lines 2), the entry diagnostics read `pending: false`, the three entities are in the kitchen area.
- The recorded changes of the two readings since 23:30 on 2026-12-19, through `/api/history/period`: 18 points; the temperature changed 16 times from 00:00:12 to 14:59:49 on 2026-12-20, 3463 to 3692 s apart over the 15 intervals read at 14:59, each within minutes 59 to 02 of the hour, 25.833 to 25.849 °C; the humidity stepped 38.22 to 38.37 % in the same ticks until 13:59:49 and then fell to 35.82 % at 14:59:49.
- Home Assistant's connections to the sensor, read from the system bus with a read-only signal subscription (`bus-watch.py`): four between 04:20:44 and 04:23:06 (18, 97, 150 and 212 s into the watch), three at 04:52:13, 04:53:24 and 04:54:25, two at 15:00:45 and 15:01:23; each about three seconds long.
- The journal of the unit holds no polling error since 09:14 on 2026-12-19 (`journalctl -u home-assistant.service`, read at 23:05 and 04:35).
- Three read-only probes of the sensor on 2026-12-20 (`ble-live-probe.py`): 15:29:35 to 15:31:54 (the table of its service, twelve reads of the value characteristic, 90 pushes), 15:55:36 (ten seconds, the link lost), 16:20:57 to 16:21:47 (133 pushes; the first 40 are printed and read).
- Both selftests built from `d1ed00765` at 05:07:18 (`nix build --no-link --keep-going` on the two checks, rc 0); the fix's own four files carry no change of mine after `279713723`, and the one later change among them (`flake/parts/checks/selftests.nix`, 44 lines of another session) does not touch the sensor checks (`git diff 279713723 HEAD -- <four files>`).
- The formatter on every document this session edited (`nix fmt -- <file> --fail-on-change`, "0 changed"): runbook, changelog, features, agent guide, domain language, both libraries, the 12-17 report. The todo gate (`scripts/check-todo-system.sh`) rc 0 after every row edit.
- Ten deploy attempts in `/var/log/systemnix-deploys/` from 12:00 on 2026-12-19 to 04:00 on 2026-12-20, each read from its last line; 79 memory guard trips since 18:00 on 2026-12-19, the last at 15:25:21.
- Three headless browsers alive at 15:07 (roots 918743, 2889691, 2970173, started 04:41:18, 21:42:28 and 21:44:03), stopped by pid; afterwards 0 processes naming the profiles, 0 listeners on port 9333, 0 profile directories.
- The kitchen page on two screenshots (21:44 on 2026-12-19 and 04:41 on 2026-12-20): the device with battery, temperature and humidity.

**Not verified here:**

- The numbers on the sensor's display were read by the owner, not by me: 23.4 °C and 42 % at about 15:55. They match the five-byte frame of the live stream to the digit (23.40 to 23.44 °C, 42 %), so that frame's three fields are checked; that the stored characteristic is not the displayed value follows.
- The meaning of the stored characteristic and of the fourteen-byte frame: its 32-bit field that rises by one per frame is not the temperature (the first version of this report took it for one); the temperature in tenths and the humidity in whole percent in that frame are read from their range alone.
- The real drain of the cell under one connection a minute; nothing was measured.
- That HEAD evaluates for evo-x2: at 15:02 and 15:04 the shared tree failed on another session's `bank-sync.nix` (`undefined variable 'qontoImportGate'`) and evaluated at 15:05; I did not evaluate the host at `d3d0431ae`.
- A full `nix flake check` was not run in this session.
- Who started the deploy of 18:24 on 2026-12-19: it fits the time of my first deploy worktree and is attributed by time only.

## What happened, in order

The owner asked to connect the sensor (done 2026-12-17), to put it in the kitchen (done 2026-12-17 16:59), and then saw that the readings stood still. On 2026-12-19 I found why: the integration asks its library for a connection only when the Bluetooth layer hands it a new or changed advertisement, and this sensor repeats one identical frame, so the question came once per start of Home Assistant (three polls in thirteen hours: 12:04:42, 18:40:26, 22:20:08). The library's first patch could read the sensor, but nothing called it. I wrote a second patch (a subscription to every advertisement of the sensor's address) and a library with its own minute timer, committed both as `279713723`, and tried to deploy five times. Every attempt was refused by a gate (memory guard trips and IO storms from other sessions' work). The deploy of another session at 23:35 that day carried the fix: Home Assistant has connected to the sensor every minute since 23:39:28.

Then the owner asked why Home Assistant and the sensor's display do not match. The answer, measured at 15:29 and again at 16:20 on 2026-12-20: the characteristic the library reads is not the measurement the sensor shows. It read 25.849 °C and 35.82 % throughout both sessions, while the sensor pushed 23.40 to 23.44 °C and 42 % to the same connection, in a five-byte frame about every ten seconds, and reported its cell as 3002 to 3004 mV. The owner read 23.4 °C and 42 % on the display at about 15:55, so the five-byte frame is the displayed measurement, to the digit. A fourth probe (16:38:46 to 16:40:54, subscribed to every notifying characteristic of the sensor) places the frames: they arrive on `ebe0ccbc` (notify only, handle 46), not on `ebe0ccbb`; three kinds came in one minute: the five-byte frame eight times (23.43 to 23.50 °C, 43 %, 2998 mV), an eight-byte frame six times that is byte for byte the stored characteristic (25.850 °C, 35.83 %), and thirty-four fourteen-byte frames, a stored block the sensor replays on every subscribe (the same first timer value and the same first counter value in three sessions an hour apart). The stored value moves once an hour by one step. So the poll works and reads the wrong source. The runbook had named this as its open check ("not compared with the sensor's display") and the reading went live anyway.

One correction inside this report: my message of 15:45 named 22.27 to 22.30 °C and 43 to 47 % as the live values. That was the first four bytes of the sensor's fourteen-byte frame, which rise by exactly one per frame and are not the temperature. The third probe and the owner's reading settled which field is which.

## a) FULLY DONE

| Item | Evidence |
| --- | --- |
| Sensor joined to Home Assistant without a button and without a key, area `kitchen` | entry `Temperature/Humidity Sensor 874C (LYWSD03MMC)` loaded; `area_entities('kitchen')` lists the three entities; device in `area_devices('kitchen')` (2026-12-17, re-read 2026-12-20 15:00) |
| Library patch with its own minute timer and the component patch that asks on every advertisement, with the overlay entry and two selftests | commit `279713723` (2026-12-19 18:16:32); both checks built 17:58 in a detached worktree and again from `d1ed00765` at 05:07; the second check drives the entry setup of the built Home Assistant package with a fake host and fails on the reversed patch |
| Fix live | generation 1074, Home Assistant restarted 2026-12-19 23:39:28 with the library `brhj6ssm…` and the package `68g102in…` (unit and process read at 15:00) |
| A connection every minute | system bus, three windows (04:20, 04:51, 15:00): 53 to 79 s between connections, each about three seconds |
| The three entities hold values and the kitchen page shows them | 25.8 °C, 38.27 %, 100 % at 04:41 (screenshot `~/.cache/xiaomi-monitor2/kitchen-area-20-0441.jpeg`) |
| Runbook: section "The poll trigger", the battery paragraph, the Measured rows, the state words | `docs/services/home-assistant.md`, last commit `2511caa3f` and the edits of 15:05 (daemon sweep pending at report time) |
| Agent guide: the lesson of the missing trigger, and the lesson of the surviving browsers | `AGENTS.md`, commits `48b63f8f4` and the edit of 15:15 (pending) |
| Domain language: term "Poll trigger" | `docs/DOMAIN_LANGUAGE.md`, commit `a7744a9cf` |
| Changelog: entry of 2026-12-19 for the second patch, state words of the entry of 2026-12-17 | `CHANGELOG.md`, commit `48b63f8f4` and the edit of 15:10 (pending) |
| Features row and four library rows for the sensor, the upstream row for both patches | `FEATURES.md` `cd4ab1ebb`; `docs/todo/services.md`; `docs/todo/upstream.md` `1c94142c1` |
| Close-out of the readings in the 12-17 report | commit `0b65649e2` |
| Cleanup: all worktrees of the session removed, three leftover browsers stopped, three token-bearing profiles trashed, the screenshot helper stops the browser by pid | `git worktree list` shows none under `~/.cache/xiaomi-monitor2`; 0 processes and 0 listeners after 15:07 |

## b) PARTIALLY DONE

- **Readings in Home Assistant.** Works: a connection every minute, values present, the area page filled. Open: the value read is the stored characteristic, which is 2.45 °C above and 6.2 percentage points below what the sensor pushes live. Blocker: none technical; the source to read is the owner's choice (library row "read the Xiaomi sensor's live stream instead of its stored values"). Effort: M (library patch v3, its selftest, the runbook, one deploy).
- **Poll interval.** The tree connects once a minute for a value that changes once an hour. Open: the owner's choice between 60, 300 and 900 seconds (library row "choose the poll interval of the Xiaomi sensor"). It is folded into question 2. Effort: S once decided.
- **Offer upstream.** Two patches are ready to describe; a third change to the library is coming with the live stream, so the offer should wait for it. Open: the owner's go, and `verify-before-filing` first. Effort: M.
- **Battery paragraph in the runbook.** Written with the mechanism (every connection wakes the sensor; upstream polls its two models once a day) and without a number. Open: one week of battery readings (watch row of 2026-12-20).
- **Silence alert for the sensor** and **where the readings show**: both rows exist and wait on the owner's answer to question 3.
- **Runbook section "The sensor's open service".** It describes the stored characteristic as the reading and says the layout was inferred. True to its date, wrong as a description of the displayed value; it needs the rewrite that comes with the live stream.

## c) NOT STARTED

- Library patch v3: connect, subscribe to `ebe0ccbb`, take one push, decode it, disconnect. Not started because the owner said "wait for instructions", and because the decode needs one look at the display first (question 1).
- The matching selftest leg (a fake connection that delivers a push).
- The upstream issue or pull request in Bluetooth-Devices/xiaomi-ble and in home-assistant/core.
- A tile or page for the readings beyond the kitchen area, and an alert on a stale reading or a low battery.
- A monitoring stamp that the readings advance (the watch row of 2026-12-17).
- Decoding the rest of the fourteen-byte frame (a 32-bit number that rises by one per frame, a millisecond timer, a temperature in tenths, one more).
- Removing the copied `ble_monitor` directory under `/var/lib/hass/custom_components` if nothing uses it: not mine, not needed for this sensor, the owner's call.
- Rebuilding the two selftests from `d3d0431ae` or later.

## d) TOTALLY FUCKED UP

- **Home Assistant shows a stored value, not the measurement the sensor shows.** Severity: the user-facing number is wrong, which is the one thing this work was for. Root cause: I inferred the layout of `ebe0ccb9` from three reads on 2026-12-17, wrote into the runbook that it was not compared with the display, and shipped it as the reading. The probes of 15:29 and 16:20 prove the gap: 25.849 °C and 35.82 % stored against 23.40 to 23.44 °C and 42 % pushed, which is what the display showed. What the stored number is (a slow filter, a record, something else) is unknown. Mitigation: none live. Fix: the live stream (row of 2026-12-20).
- **Fifteen hours of a frozen value after a "done".** From 09:14 to 23:39 on 2026-12-19 the entities showed one number while the library row said no owner step was left. The owner found it ("3 hours old"). Root cause: the first proof ran the library outside Home Assistant and could not see that nothing called it.
- **Two wrong claims of mine about the cadence.** At about 05:15 I told the owner the value "moved within fifteen minutes by day", and the runbook said the hour was "the drift of the night, not a cadence of the firmware". Both were built on two points of 2026-12-17. The record of the full day shows one change an hour, by day and by night. Corrected in the runbook and in the decision row at 15:05; the chat message is corrected by this report.
- **Three signed-in headless browsers lived for up to 18 hours.** The screenshot helper's transient units were gone from `list-units`, the browsers were not: roots reparented to the user manager, the debugging port open on loopback (127.0.0.1 and ::1 on 9333), the profiles re-created after I had trashed them. A script token for the instance was reachable from the box. Stopped 15:07 by pid. The mechanism by which they left their units is not established; the lesson is in the agent guide.
- **Fifty-nine of sixty connections an hour read the same number.** Each connection wakes the sensor; upstream polls its two models once a day for that reason. The cell's drain was not measured, and the firmware's own battery figure (100 and 99 %) agrees with the 3002 to 3004 mV of the live stream; the cell is healthy.
- **Five deploys refused, about three and a half hours spent waiting.** 18:24, 19:02, 21:22 and 21:33 on 2026-12-19 and 02:52 on 2026-12-20, all exit 12: three at the trip-recency gate, two at the pressure gate (IO PSI 27 and 87 % with a disk at 102 % busy). Four waiting loops of about 50 minutes each found no hour without a trip (79 trips in 21 hours, all from other sessions' work). The fix went live through another session's deploy from the main tree.
- **HEAD of master did not evaluate for evo-x2 at times.** 2026-12-19: `paperless-facts.nix` of another session names `cfg.user` without declaring it. 2026-12-20 15:02: `bank-sync.nix` of another session names `qontoImportGate` before its binding landed. Both times every evaluation of the shared tree failed, and the formatter's exit code reported that failure as if it were a verdict on my file.
- **I reported a wrong live temperature to the owner.** The message of 15:45 said the sensor pushes 22.27 to 22.30 °C. I had taken the first four bytes of the fourteen-byte frame for the temperature because they look like the format of the stored value, and I sent it without a reading of the display to check against. The five-byte frame holds the displayed value (23.40 to 23.44 °C, 42 %). Severity: the number was wrong, the conclusion (wrong source) was right. Corrected in this report, in the status index and in both library rows at 16:35; the chat message is corrected by the reply that follows.
- **The session outgrew itself twice.** It was compacted once and cut once as too long; the state came back from a summary, and each return cost a re-read of the live state.

## e) WHAT WE SHOULD IMPROVE

- **A reading that claims to be the displayed value is proven by the display or by the device's live stream before it ships.** I wrote the check into the runbook and skipped it. Impact: two days of wrong data and the owner's trust. Fix: the rule above, and for a battery sensor always look for a notification characteristic before trusting a readable one.
- **A cadence claim needs a full record.** Two points on one afternoon became "it moves within fifteen minutes by day". Fix: quote the number of consecutive intervals behind a cadence claim, as this report does.
- **Under storms, a committed fix rides the next deploy from the main tree.** Four waiting loops were unnecessary once `279713723` was in HEAD: any deploy by any session carried it. Fix: after committing, look for a deploy holder whose working directory is the main tree, and tell the owner "it goes live with the next deploy" instead of holding the session open.
- **The formatter's exit code is not a verdict when the tree does not evaluate.** `nix fmt -- <file> --fail-on-change` exited 1 twice for an undefined variable in another session's file and 0 three minutes later. Fix: read the output for `error:` before reading the code as a formatting result.
- **A transient unit is not the end of what it started.** Check `ss -ltnp` and `pgrep -f` after every headless browser, and stop by pid (in the agent guide since 15:15).
- **Write "live" once.** Five documents went from "in tree" to "live from the next deploy" to "live since generation 1074": each intermediate state was an edit that could go stale. Fix: leave "in tree, commit X" until the generation is known.
- **A long session keeps its state in a file.** The transcript path and a five-line state note under `~/.cache/<topic>/` would have made the two interruptions cheap.

## f) Things to get done next, ranked

"Library" means a row exists in `docs/todo/services.md` unless another file is named. Three rows were minted for this report: the live stream (decision), the battery after a week (watch), and the poll interval (decision, minted at 05:15). Everything else is either already in a row or deliberately not harvested, with the reason given.

1. Read the live stream instead of the stored characteristic: library poll v3, its selftest, the runbook, one deploy. Impact: Critical. Effort: M. Category: Bug. Library: "read the Xiaomi sensor's live stream instead of its stored values".
2. Answer question 1 with one look at the display, so the decode of the push is validated before it is coded. Impact: Critical. Effort: S. Category: Quality. Done at 15:55: 23.4 °C and 42 %, matching the five-byte frame. Not harvested: finished.
3. Choose the data path and the poll interval (questions 2). Impact: High. Effort: S. Category: Feature. Library: "choose the poll interval of the Xiaomi sensor" and the row of item 1.
4. Read the battery after a week and write the drop into the runbook and the row. Impact: Medium. Effort: S. Category: Documentation. Library: "read the Xiaomi sensor's battery after a week of minute polls".
5. Decode the rest of the fourteen-byte frame (the 32-bit field that rises by one, the millisecond timer, the tenths, the fifth field), with a longer capture and a second sensor state. Impact: Low. Effort: M. Category: Quality. Deliberately not harvested: it follows item 1 and adds nothing until then.
6. Rewrite the runbook's "The sensor's open service": the stored characteristic is not the displayed value. Impact: High. Effort: S. Category: Documentation. Part of item 1.
7. Silence alert: a stamp that the readings advance and a notification when it is old. Impact: Medium. Effort: M. Category: Feature. Library: "add a silence alert for the Xiaomi sensor".
8. Place the readings beyond the kitchen page (tile on Health or a page of their own). Impact: Medium. Effort: S. Category: Feature. Library: "where the Xiaomi sensor's readings show, and what raises an alert".
9. Alert on a low battery, through the path the owner names. Impact: Medium. Effort: S. Category: Feature. Same row.
10. Offer the two patches upstream once the library reads the live stream, after `verify-before-filing`. Impact: Medium. Effort: M. Category: Quality. Library: `docs/todo/upstream.md`, "xiaomi-ble: offer the LYWSD03MMC polling upstream".
11. Look for a broadcast route for this sensor (custom firmware, or a bound key) so the measurement arrives without a connection. Impact: High if it exists. Effort: M. Category: Research. Deliberately not harvested: it depends on hardware steps only the owner can take; it is offered in the answer to question 2.
12. Rebuild both selftests from a current HEAD once the tree evaluates. Impact: Low. Effort: S. Category: Quality. Deliberately not harvested: any session's next check run covers it.
13. Add the formatter lesson (exit 1 on an evaluation failure of a foreign file) to the agent guide's formatter bullet. Impact: Low. Effort: S. Category: Documentation. Deliberately not harvested: a one-line change, listed here so the next reader of this report can make it.
14. Add the "ride the next deploy from the main tree" lesson to the agent guide's deploy bullets. Impact: Medium. Effort: S. Category: Documentation. Deliberately not harvested: same reason.
15. Decide whether the copied `ble_monitor` directory stays under `/var/lib/hass/custom_components`. Impact: Low. Effort: S. Category: Cleanup. Deliberately not harvested: it belongs to the session or the owner who put it there.
16. The decision on the deploy gates: a token that passes the trip-recency gate. Impact: High for every session. Effort: S to decide. Category: Quality. Existing row: `docs/todo/pipeline.md`, "Split the DEPLOY_FORCE_PRESSURE ladder".
17. Why other sessions' agents trip the memory guard 79 times in 21 hours. Impact: High. Effort: M. Category: Bug. Existing rows: `docs/todo/stability.md` (not re-read in this session; the count is this report's).
18. A daemon commit that lands a file half-edited (two sessions, two days, every evaluation red for minutes). Impact: High. Effort: M. Category: Quality. Deliberately not harvested: it is the daemon's known behaviour, recorded in the agent guide's concurrency rules; the two instances are dated in section d.
19. A status-report template that forces the "not verified" list before the "verified" one. Impact: Low. Effort: S. Category: Documentation. Deliberately not harvested: the skill already asks for it; this report tries it.
20. Keep the scratch tools of this session (`bus-watch.py`, `refresh-watch.py`, `ble-live-probe.py`, `verify-live.sh`) under `~/.cache/xiaomi-monitor2/` until item 1 is done, then trash them. Impact: Low. Effort: S. Category: Cleanup. Deliberately not harvested: scratch is not queue material.

Beyond these twenty the list would be a brainstorm; nothing else from this session is owed a row.

## g) Questions for the owner

1. **Answered at 15:55: the display showed 23.4 °C and 42 %.** That is the five-byte frame of the live stream (23.40 to 23.44 °C, 42 %), so the fix reads the right fields. Left of this question: how long a cell lasts under each path (the owner asked at 16:00). Not measured on this sensor. The model: a CR2032 of 220 mAh (assumed) and two currents that pvvx measured on the original firmware of the same hardware revision B1.4 (software 106; this sensor runs 1.0.0_0109) at 3.3 V, read on https://pvvx.github.io/ATC_MiThermometer/OriginalPower.html: 31.75 µA while advertising (100 s window) and 0.546 mA while connected to a GATT client (100 s window); 0.443 mA while the Mi Home app polls. A path that is connected for a share d of the time draws 0.03175 + 0.51425 d mA. So: advertising only 9.5 months (the maker claims about a year of standby, "when not connected to the app", https://www.mi.com/au/product/mi-temperature-and-humidity-monitor-2/); the poll that runs now (3 s of every 60) 5.2 months; (a) once a minute 4.0 months at 5 s a read and 2.6 months at 10 s; (a) once every five minutes 7.5 months at 5 s and 6.2 months at 10 s; (b) a permanent connection 2.4 weeks. The current during a short connection with service discovery is not measured, and the 5-byte frame was seen 6 to 10 s apart, so a read waits up to about 12 s unless it subscribes by a cached handle. The battery voltage in every 5-byte frame is the measurement that replaces this model.
2. **Which data path do you want?** (a) One short connection a minute that subscribes and takes one push: Home Assistant shows the displayed value, at most about a minute old, for roughly five seconds of radio a minute instead of three. (b) One permanent connection: live to the second, and the heaviest drain on the cell. (c) Keep it as it is. This answer also settles the poll-interval row. If neither is good enough, the alternative is a sensor that broadcasts its measurement (custom firmware or a bound key), which needs the flashing stick or the phone app and is yours to decide.
3. **Where should the readings show beyond the kitchen page, and should anything alert you?** A stale reading or a battery under 20 %, through the speaker, the phone, or not at all.

## Harvest

Three library rows were minted for this report, all in `docs/todo/services.md`: "read the Xiaomi sensor's live stream instead of its stored values" (decision), "read the Xiaomi sensor's battery after a week of minute polls" (watch), and "choose the poll interval of the Xiaomi sensor" (decision, minted at 05:15 with the first close-out). No queue one-liner was minted: none of the three is ready without an answer from the owner. Items 16 and 17 of section f point at rows that exist. The other unharvested items carry their reason inline.
