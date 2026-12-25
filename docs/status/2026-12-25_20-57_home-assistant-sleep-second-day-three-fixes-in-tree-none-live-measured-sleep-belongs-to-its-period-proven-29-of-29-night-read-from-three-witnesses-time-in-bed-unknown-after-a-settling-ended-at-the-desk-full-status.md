# Home Assistant sleep detection, second day: three fixes in tree and none live; the night to the 25th read from three witnesses; Time in bed unknown after a settling ended at the desk

## Scope

**What this report covers:** the session that finished three pieces of work around the sleep detection of Home Assistant (measured sleep belongs to its period, the Overview's Sleep tile, the deploy script's rollback gate), read the night of 2026-12-24 to 25 from the state history and the three witnesses, captured the seat's input devices live, and closed out on the owner's word. It continues [the report of 2026-12-23 20:05](./2026-12-23_20-05_home-assistant-sleep-live-first-night-wake-up-spoken-stale-deploy-rolled-generation-1083-back-repaired-overview-sleep-tile-never-declared-full-status.md): its twenty follow-ups are read back one by one under b and c. Tree at report time: `git rev-parse --short HEAD` printed `c0b030c33` at 20:47:44 on 2026-12-25. All times CET.

**Verified in this session, each by a command run in it:**

- Evaluations and proofs, read from the journals of four user units (`journalctl --user -u ha-measure-gates`, `-u ha-sleep-scratch-run7`, `-u ha-sleep-scratch-run8`, `-u ha-measure-main`). On the worktree at `b7b31e63f` with the measured sleep change: the evo-x2 toplevel evaluation ended rc 0 at 16:52:21 on 2026-12-24, the config gate rc 0 at 16:52:46, the control leg of the harness rc 0, the group rc 0 at 17:03:15 (nine legs PASS in the captured log). The scratch instance of the real automations passed 28 of 29 at 17:06:19 on 2026-12-24 (the one failed leg was a defect of my stand-in) and 29 of 29 at 10:50:22 on 2026-12-25. From the main tree at `830dd927b`: the toplevel evaluation ended rc 1 at 14:59:18 with an error that names another session's file, and the config gate rc 0 at 14:59:49.
- The port: `git apply --check --reverse` of the worktree's patch against main found the patch already there (about 15:20 on 2026-12-25), so main holds exactly the patch the proofs ran on. `git log -1` per file gave the commits named below. `git status --short` on the nine paths was empty at 16:07:18.
- Home Assistant over its loopback API, with a script that reads the owner's token file and prints nothing of it: the state history of the sleep state since 2026-12-24 14:00; the phone's confidence with its light and motion readings, its screen state, its update trigger and its activity; the desk witness's age reading over the night and the day, and the desk's moments of input computed from it (88 bursts between 00:00 and 14:50); the current states at 15:30, 18:05 and 20:45.
- The seat's devices, live: `libinput debug-events` from 15:45:11 to 15:51:41 on 2026-12-25, summarized by a script: 4,762 pointer movements and 26 button events of the wireless mouse, 12 events of the keyboard (the left shift key alone).
- The host: `readlink /run/current-system` and the newest profile link (generation 1087), `nixos-version --json` (revision `54c1acfe5`), `df -h` (root subvolume 93 %, the store's own filesystem 67 %) and `/proc/pressure/io` (some avg60 35 %, load 52), all at about 18:05.
- The cleanup: `git worktree list` shows no worktree of this task, the scratch run's directory is absent, and `systemctl --user list-units` shows no unit of this task (16:07).

**Not verified, and why:**

- The toplevel evaluation of evo-x2 on the current main tree. The last one I ran (14:59) failed on another session's file, which that session changed again at 15:21. I did not run another: the box was under IO pressure (above) and the file is not mine. So "main evaluates with the measured sleep change in it" rests on the proof at `b7b31e63f` with the identical patch, and on the config gate on main.
- Anything live of the three fixes. No deploy has run since generation 1087 (2026-12-24 01:41). The Overview's tile was never seen in a browser, the measured sleep rule never ran on the live instance, and the rollback gate never printed in a real deploy's log.
- Whether the deploy gates would admit a deploy now. I read pressure, not the guard's trip log.
- Whether the owner was at the desk from 04:40 to 09:00 in the night to the 25th (question 1). The reading of that night under d depends on it.
- The condition inside the wake-up script that leaves the wake-up time unchanged when a settling ends. I read the sensor's template and the two helper states, not the script.
- The two selftests and the config gate of the Overview tile, and the refusal of the rollback gate from an old worktree: both were proven earlier in this session, before its context was cut, and are quoted from the session's notes, not re-run.
- The file `modules/nixos/services/home-assistant.nix` was changed again at 06:45 by commit `679eec320`, after my fix landed; that change was not read.
- `FEATURES.md`: not read for the three changes.
- Follow-ups 13 to 18 of the earlier report (other sessions' services and files): not looked at.

## a) FULLY DONE

Nothing of this session is live. Done means in the main tree and committed by the auto-commit daemon.

1. **Measured sleep belongs to its period** (`9586f77eb` for the logic and its module, `c07ebb712` for the scratch proof, `19ef25524` and `249128fb6` for the documents; 2026-12-25 14:54 and 14:56).
   - Why: the phone's sensor keeps its newest sleep segment for days, and the dashboard sensor showed it beside any period. On 2026-12-24 it read 72 minutes from the afternoon of the day before, next to a night of 5 h 28 and the owner's nap of 4 h 19 (the owner confirmed the nap). The wake-up message had a narrower rule of its own and left the segment out, which is why the speaker said 4 h 19.
   - What: one macro, `segment_of_period` in `home-assistant-sleep.jinja`, decides for both. A segment is the period's when it ended no earlier than the bedtime and no later than a quarter of an hour after the wake-up; the sensor is `unknown` otherwise. An assertion fails the evaluation when the sensor or the message stops reading the macro (two negative legs in the group `hasleep`).
   - Proof: the scratch instance 29 of 29 (three new legs: a segment that ended before, inside and after the period), the harness 9 of 9 with a green control, the config gate, the toplevel evaluation on the proof's base.
2. **The Overview carries the Sleep tile, its label and its shortcut** (`f86e3a6f9`, 2026-12-25 03:38). Three reads in `home-assistant.nix` named options that no module declares and sat behind a default of false for six days. They read `services.home-assistant.sleep` now, and a fourth assertion fails the evaluation when the sleep module is on and the Overview lacks the tile, the label, the known entity or the shortcut. Proof from the session's notes: toplevel evaluation rc 0, thirteen favorites with the sleep state last, the label "Sleep", the shortcut to the sleep dashboard, both selftests and the config gate rc 0, the control green, four of four legs. The queue row stays open until the tile is seen in a browser.
3. **The deploy script refuses a tree older than the running generation** (`bd683873c` and `4761d612c`, 2026-12-24 14:26 and 14:28). `scripts/lib/rollback-gate.sh` reads the running revision from the system, compares it with the tree's, and exits 12 on `older` unless `DEPLOY_ALLOW_ROLLBACK=1` is set; a verdict it cannot establish never refuses. Proven by 33 assertions on a real git repository, three assertions on the wiring in the deploy pipeline test, the flake check on the host and in the build sandbox, and live: from a worktree at `60506c8f8` the committed gate refused with exit 12 and named the 60 commits master had ahead of that tree. Two rows are ticked and one watch row added (the other hosts).
4. **The owner's nap report answered.** The spoken wake-up works: 4 h 19 was said one to two minutes after the nap, as the owner reported.
5. **The where question answered in principle.** The phone alone cannot tell the room: its location is "home" everywhere in the flat, and its light and motion readings do not name a room. Two routes were offered with one pick; nothing is built (question 2).
6. **The night to the 25th read** from the state history and the three witnesses, with one open question (under d).
7. **Cleanup:** three worktrees removed, the scratch run's directory (it holds the instance's sign-in store) trashed and purged twice, no unit left.

## b) PARTIALLY DONE

1. **The deploy.** Three finished changes have waited since 2026-12-24 14:28; the running generation is 1087 from 2026-12-24 01:41. The owner chose to force twice on 2026-12-23, and I promised not to force again without a word. The root subvolume is at 93 % and the box was under IO pressure all afternoon; another session's report of 18:03 says in its title that three deploys were refused by the guard.
2. **Three nights against what the owner says** (the watch row). Night one, to the 23rd: 5 h 28, spoken at 12:13:00. Night two, to the 25th: read today, with the question of the desk open. Night three: not yet.
3. **The final proof of the measured sleep change on main.** The config gate is green on main; the toplevel evaluation is green on the proof's base and was red on main for a foreign file; not re-run.
4. **Follow-up 7 of the earlier report** (one check for the Overview's tile list and one screenshot): the assertion exists, the screenshot waits for the deploy.
5. **Follow-up 8** (a runbook paragraph on reading a night from the state history): two lines were written today (the table row of the sensor and the known limit); the method itself is not written down.
6. **Follow-up 4** (read what the phone's segment delivers and decide what Measured sleep shows): read and decided, in tree. The live dashboard still shows the old figure, 588 minutes, beside a period that is not its own.
7. **Queue intake of the session:** one row minted (the rollback gate's queue twin, since one ticked row at line 1346 with the other session's half), two rows ticked, one library watch row added. This report mints one ready row and widens one watch row (under f).

## c) NOT STARTED

From the earlier report's list unless marked new:

1. The scratch proof as a VM test under `nix flake check` (follow-up 6; the library row has said "queue twin owed" since 2026-12-18).
2. The tick writes its verdict into an attribute of the state entity (follow-up 5).
3. Battery section 29 reports the sleep state and the wake time (follow-up 19).
4. The deploy script's "config already active" line names the tree's commit and the running revision (follow-up 9).
5. The runbook paragraph on reading a night (follow-up 8).
6. Reading the wording of the greeting once (follow-up 10).
7. The where feature (waits for the owner's choice).
8. The rollback gate for the deploys of broadwell, kaby and rpi3-dns (the watch row).
9. New: the fix for the time in bed defect (d, item 2).
10. New: the desk witness names the device that saw the input.
11. New: the lesson in the memory file, once the owner answers question 1.

## d) TOTALLY FUCKED UP

1. **From earlier in this session** (recorded in the earlier report): my deploy from a worktree frozen the day before switched the host to an older configuration for 42 minutes on 2026-12-23. The gate against it is in tree and has not been exercised by a real deploy.
2. **Found today, live, not fixed: Time in bed reads `unknown`, and Bedtime is newer than Wake-up, after a settling that ends at the desk.** At 15:41 the house began a settling with the bedtime 15:20:40 (the phone put down); at 15:46 desk input ended it. The wake-up helper stayed at 11:10:32, and `sensor.lars_time_in_bed` has read `unknown` since 15:41 (read at 18:05 and at 20:45). Cause, read from the sensor's template: once awake, the sensor takes the wake-up helper as the end and shows nothing when that lies before the bedtime. The length of the last real period (54 minutes) went with it.
3. **A sign-in store stayed on disk for about seventeen hours.** The scratch script leaves its run directory for inspection, and the purge is a step by hand. The session was paused right after the failed run (2026-12-24 17:06), and the directory, with the scratch instance's sign-in store, sat until 14:48 the next day. The instance was stopped and listens on loopback only, so the exposure is small. My own rule was broken all the same, and a pause can break it every time.
4. **My errors in this stretch.** Each was caught by a check, and none reached the tree:
   - The scratch leg's stand-in held minutes where the phone's sensor holds milliseconds, so the real scratch run failed one leg (28 of 29) and cost a second run of seventeen minutes.
   - A table row for the domain language was four characters too long for its column, which stopped the stamp script between two steps; it is idempotent, and the rest ran after a shorter wording.
   - A read opened TLS against the loopback port, which speaks plain HTTP.
   - A history query named its entities as a repeated parameter, so only the first one came back.
   - The first capture of the seat started with a binary path that does not exist (exit 127, two and a half minutes for nothing).
   - A grep printed about 4,800 lines of pointer events into my context instead of a summary, and my first count of the capture read 19 events where there were 4,800.
   - A progress line read the night as a failure of the house ("found nothing again until 10:02") before the desk witness was read; the witness then showed input every few minutes all morning.
   - The close-out gave the two morning periods as 12 and 24 minutes. The house's own figure for the second is 54 minutes (bedtime 10:16:41, wake-up 11:10:32, its sensor read 54 at 15:30), and the first began at least twenty minutes before its settling at 10:02.
   - A claim about the shared tree ("every evaluation of evo-x2 is red") was repeated half an hour after another session had repaired its file; corrected in the next message, and still not re-evaluated.
5. **Not mine, noticed.** `modules/nixos/services/television-dashboard.nix` broke every evaluation of evo-x2 from the shared tree from 10:30:16 (`7e0ef0164`) until at least my run at 14:59; the file changed again at 15:21 (`5ab1d4a82`). And the root subvolume at 93 % (97 % in the other session's report of 17:05).
6. **The phone's figure for the night may not be the night.** Its newest segment says 9 h 48. In that time the phone lay untouched and reported "asleep, 97" from 06:42 while the desk saw input every few minutes until 09:00. If the owner was at the desk then (question 1), the phone counts hours at the desk as sleep.

**The night to the 25th as the house recorded it** (state history and witnesses):

- 19:01 settling, asleep from 19:11 to 00:11: about five hours in the evening.
- Bedtime 00:05, asleep from 00:35: the first stretch of the night. At 04:38 the phone's confidence fell from 95 to 19 with motion, a real wake-up; light came on at 04:44.
- From 04:38 to about 06:20: awake with the light on (the phone read 7 to 49).
- From 06:16 to 09:00: the desk saw input 35 times, and the house stayed awake. The phone, screen off from 06:03 and untouched, read 97 from 06:42.
- From 08:39: the phone saw light of 4 (daylight) while it read 85 and more.
- Two periods began while the phone lay untouched and the seat was empty: settling at 10:02, asleep at 10:04, awake at 10:16; then settling at 10:43, asleep at 10:47, awake at 11:11. Nothing was spoken (a greeting needs three hours).
- 15:41 to 15:46: a settling that desk input ended (item 2).

So the house counts two stretches for that night, about five hours in the evening and 4 h 33 after midnight, and did not count the morning as sleep. Whether that is right is question 1.

## e) WHAT WE SHOULD IMPROVE

1. **The time in bed defect.** Let the wake-up script record the time when a settling ends too, so bedtime, wake-up and time in bed always describe the same stretch (the dashboard would then show a quiet stretch of 25 minutes as a short period, as it shows the morning ones), and add a scratch leg that reads the three entities after a settling ended by the desk. The other way, keeping the last confirmed period's pair until a new period is asleep, moves the bedtime helper later and touches the wake-up message; I would take the first.
2. **The scratch script ends by purging its own run directory**, with a flag that keeps it, so a pause cannot leave the sign-in store behind.
3. **Read a night from all three witnesses before judging the house.** The phone's sleep classification counts an untouched phone in a dark room as asleep while its owner sits at the desk.
4. **The desk witness writes which device saw the input** (an attribute with the device's name). Today a live capture was needed to learn that the mouse and the keyboard spoke. With a name in the history, a device that speaks by itself (a switch that flaps, a mouse that drifts) could be found and excluded without a capture.
5. **The light rule** ("a report that saw light of 4 or more reads awake"). It helped today: it kept the period that began without the owner at the desk from starting before 10:02. It would end the night of a sleeper past sunrise whose phone lies in daylight. Not seen yet; read the next late morning. If it bites, let light count only together with motion or a confidence under 70.
6. **Measured sleep against the house's figure.** A segment that overlaps hours with desk input is not all sleep. Once question 1 is answered, decide whether the message should trust the house's figure when the two differ by more than an hour.
7. **Stand-ins carry the real unit.** Write the real entity's state once next to the stand-in (the phone's segment sensor reads 4320000.0, milliseconds) and let a leg assert it.
8. **Measure a table's column before writing a row into it.**
9. **Tool discipline that cost time today:** capture to a file and summarize by script, never print a raw event stream; the history API takes its entities as one comma separated parameter; the loopback port of Home Assistant speaks plain HTTP.
10. **Re-verify before repeating a claim about the shared tree**, and run the last proof on main right after a port, before the documents.
11. **The period that begins when the owner leaves the desk without the phone** (two in that morning). A witness for the room is the real answer, which is the where feature.
12. **Deploy hygiene.** Three finished changes have waited two days. Queue the next deploy for a calm hour with the quiescent script instead of forcing.

## f) Up to 50 things to get done next

Ranked by impact. Routing as in the earlier report: "row" means a row exists; "minted" means this report created it; "widened" means a sentence went into an existing row; "not harvested" means deliberately left out of the queue, with the reason. Twenty-six items; the list stops where this session's knowledge stops.

| #  | Task                                                                                                                                                                          | Impact             | Effort          | Routing                                                                             |
| -- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------ | --------------- | ----------------------------------------------------------------------------------- |
| 1  | Answer question 1 (at the desk from 04:40 to 09:00), then write the reading of the night into the runbook and the lesson into the memory file                                 | High               | S               | not harvested: waits for the owner                                                  |
| 2  | Deploy from main at HEAD, in a calm hour or on the owner's word; read the rollback gate's line in the deploy log                                                              | Critical           | M plus a deploy | row exists for the next gated deploy (NOW block)                                    |
| 3  | After the deploy: look at the Overview in a browser (Sleep tile, label, shortcut, one screenshot) and tick the queue row                                                      | High               | S               | row exists (queue and library)                                                      |
| 4  | After the deploy: read the measured sleep sensor on the next period, and the house's figure in the message                                                                    | Medium             | S               | widened into the watch row                                                          |
| 5  | Fix the time in bed defect (a settling that ends records the wake-up time), with a scratch leg and a negative leg; make the scratch script purge its run directory at its end | High               | S to M          | minted (ready row)                                                                  |
| 6  | The where feature: beacon tags heard by the phone (A) or a receiver per room (B); with A a helper for the place, one tile, the place in the wake-up message                   | High for the owner | M               | not harvested: blocked on question 2                                                |
| 7  | Night three against what the owner says, and the verdict under Proven in the runbook                                                                                          | High               | S               | row exists (watch)                                                                  |
| 8  | Run the toplevel evaluation of evo-x2 on main once the box is calm                                                                                                            | Medium             | S               | not harvested: the deploy's battery runs it; nothing to do by hand if 2 comes first |
| 9  | The scratch proof as a VM test under `nix flake check`                                                                                                                        | Medium             | L               | row exists (library; queue twin owed since 2026-12-18)                              |
| 10 | The rollback gate for the deploys of broadwell, kaby and rpi3-dns                                                                                                             | Medium             | M               | row exists (watch)                                                                  |
| 11 | The light rule: read the next late morning; change it with a negative leg if it cuts a sleeper short                                                                          | Medium             | S to M          | widened into the watch row                                                          |
| 12 | Measured sleep against the house's figure when the two differ by more than an hour                                                                                            | Medium             | M               | widened into the watch row; decided after question 1                                |
| 13 | The desk witness names the device that saw the input                                                                                                                          | Medium             | M               | widened into the watch row as an idea; no row until a device speaks by itself       |
| 14 | The tick writes its verdict into an attribute of the state entity                                                                                                             | Medium             | S               | not harvested: an idea of the earlier report, decided with 12                       |
| 15 | A runbook paragraph on reading a night from the state history and the API (the method of today)                                                                               | Medium             | S               | not harvested: written with 1                                                       |
| 16 | The tool lessons of today for the memory file (stand-ins carry the real unit; read all witnesses first; capture to a file)                                                    | Low                | S               | not harvested: written with 1                                                       |
| 17 | Reading the wording of the greeting once                                                                                                                                      | Low                | S               | row exists (decision on the content)                                                |
| 18 | Battery section 29 reports the sleep state and the wake time                                                                                                                  | Low                | S               | not harvested: worth it after 7                                                     |
| 19 | A small read tool for Home Assistant states in the scripts directory (plain loopback HTTP, the token read from its file), since today's ad hoc reads went wrong twice         | Low                | S               | not harvested: an idea; my scripts live in the cache                                |
| 20 | The deploy script's "config already active" line names the tree's commit and the running revision                                                                             | Low                | S               | not harvested: a wording improvement of the earlier report, not looked at           |
| 21 | A negative leg for every guard the next change adds (the time in bed fix included)                                                                                            | Low                | S               | part of 5                                                                           |
| 22 | Read the other session's change of 06:45 to `home-assistant.nix` before the next edit to that file                                                                            | Low                | S               | not harvested: done by whoever edits it next                                        |
| 23 | `FEATURES.md`: the Home Assistant row after the deploy (the sleep tile, the measured sleep rule)                                                                              | Low                | S               | not harvested: after 3                                                              |
| 24 | Re-run the scratch proof after every change to the two macros (it is the gate)                                                                                                | Low                | 25 min each     | part of 5                                                                           |
| 25 | Keep the queue intake of the session in view: two rows minted, two closed                                                                                                     | Low                | S               | process note, not a task                                                            |
| 26 | The root subvolume at 93 %: another session's incident                                                                                                                        | High for the host  | M               | row exists in the stability library (NOW block); not mine                           |

## g) Questions I can not answer myself

1. **Were you at the desk from about 04:40 to 09:00 in the night to the 25th?** The phone lay untouched with its screen off and reported "asleep, 97" from 06:42, while the desk saw input every few minutes. If you were, the house was right all night and the phone's 9 h 48 is the wrong figure; if you were not, the desk witness saw something that was not you.
2. **Where you slept: route A or B?** A: two beacon tags (couch and bed), about 10 to 30 zł each, heard by the phone through Tasker (a one-time purchase and an Android permission, no hardware of mine). B: a small receiver per room on evo-x2's radio sticks that hears the phone's Bluetooth (no app on the phone, about 150 to 300 zł and an hour of wiring). My pick is A, the couch and the bed only.
3. **The deploy that carries the three changes: wait for a calm hour, or force?** The root subvolume is at 93 % and the guard refused three deploys today. I will not force again without your word.

## Self-review

- Every number under Scope and d was read by a command in this session; the two proofs taken from the session's notes are named as such. The count of the desk's bursts was recomputed from the captured list (35 between 06:16 and 09:00), and the lengths of the two morning periods in my close-out were wrong; the corrected figures are under d, item 4.
- The claim that main evaluates with the measured sleep change is weaker than I would like and is labelled so.
- Harvest of this report: one ready row minted in the queue and the library (f5), one watch row widened (f4, f11, f12, f13); everything else is routed to rows that exist or marked not harvested with a reason. The todo gate was run after the edit; its verdict is in the session's log.
