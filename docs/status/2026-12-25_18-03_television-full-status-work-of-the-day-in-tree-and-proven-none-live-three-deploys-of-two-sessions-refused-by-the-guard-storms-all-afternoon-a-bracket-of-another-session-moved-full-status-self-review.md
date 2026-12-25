# Television, full status at the end of the day: the work of the session is in the tree and proven (the pinned browser package, the boot ask, the open command that opens and reads, the tile, the defect of the 24th) and none of it is live, because the guard refused every deploy of the day and storms of other sessions filled the afternoon; a bracket in the file of another session was moved after four hours and fifty-one minutes; full status and self-review

Written on the owner's prompt (a full status with sections a to g, then wait) at 2026-12-25 18:03 on `0fa1920c5`, by the interactive session of the television work of 2026-12-25 (interrupted four times and resumed; its first report of the day is the one of 15:39, whose verified facts this one carries and updates).

## What this report verified, and what it did not

**Verified in this last stretch (16:32 to 18:03)**:

- The clock of evo-x2: 2026-12-25 18:03:37 at the start of this report. The tree at `0fa1920c5`; the only uncommitted files are two of other sessions (a status report on a root disk at 97 %, and `main_test.go` of the dashboard service).
- Live generation: `system-1087` (profile and running system agree). No deploy landed since 07:33: the logs of `/var/log/systemnix-deploys/` end with the attempt of another session at 15:37 (`deploy exited code=12 … after 5s`, refused by the entry gate like mine at 09:59 and 15:28).
- The guard: its last trip at 17:52:02, two minutes before this report; IO PSI some avg10 96 %, load 263 (five minutes 301). The trips of the afternoon read from its state file and its journal: 15:13:32, 15:37:08, 15:49:42, 15:52:13, 15:54:43, 16:03:48, 16:26:33 (after a load of 200), 17:52:02. No sixty minutes without a trip were in sight after 09:59.
- The disks: `/nix` 67 % (290 G free), `/` 97 % (24 G free), which another session is diagnosing in its own report of 17:05.
- The hook writes the flags of the browser into the directory of the app (`browser.flags` beside its data directory, read by the launcher at every start), so that the hook no longer writes under `/tmp` costs the browser no flag: read in `pkgs/television/50-systemnix` at 17:56.

**Carried from the report of 15:39, not re-run**: the three output paths of the green run at 09:54:22 (the package `8mx4c2b5…`, the eval check `8p7ngf5g…`, the VM test `w9gfyj1…` with legs 1 to 19), the package with the reading options (`g03jni2g…`, 10:19) and the eval check `jf2l4phf…` (10:21); on the set: `television-open` from 09:52:08 to 09:52:19 rc 0 with the dashboard on the screen at 09:53, and `--text` and `--shot` at 10:19 rc 0 (the text, a picture of 105059 bytes, no forwarding left).

**Not verified**: the whole evaluation of evo-x2 on the final tree (two attributes were read at 14:53 and 15:26; the toplevel derivation is first evaluated by a deploy); the VM test on the final tree (last green at 09:54; `open.sh`, `read-page.py` and `pkgs/television.nix` changed afterwards and no leg of it starts `open.sh`); `nix flake check` (not run: the box was under storms all day); the tile pressed for real; the first real install of 1.1.39 on the set (it has 1.1.38); the first run of the new hook after a real boot of the set; the positive case of the apply script's read of the running list on the set (the stand-in of the VM prints nothing, so only "not running" was seen); why the browser of the set was not running at 07:20 although it was started at 05:56 (it read zero processes of it then; `browser.log` and `early-exit.log` of the app were not read).

## a) FULLY DONE (in the tree at `0fa1920c5`, proven as said; live nowhere)

1. The package of the second browser (WebOS Chromium 1.1.39) is pinned by its hash in `pkgs/television.nix`; `television-apply` copies it to the set, checks its hash there and hands it to the install service of the set (`pkgs/television/install-browser.sh`); the fact `browser2 version` is `ok` or `DIFF`; a browser that the set listed as running before an update is asked for the dashboard again once the hook ran (the list read on a terminal, `on_television_with_a_terminal`). Proven: VM legs 16 and 17, the eval check `television-hook`.
2. The hook asks for the dashboard at the first run after a boot: twenty seconds after that run, again forty seconds later while the directory the launcher makes under `/tmp` (`/tmp/<app id>/tmp`) is missing, three asks at the most. Proven: VM legs 18 and 19.
3. `nix run .#television-open`: wakes the set through `wol`, proves the host key against `pkgs/television/host-key.sha256` before anything else is sent, asks the application manager of the set for the page in the second browser and reads the running list until the browser is in it (forty seconds at the most). Proven on the set at 09:52.
4. The same command reads the page: `--text`, `--shot <file.jpg>`, `--no-open` (read without opening). Proven on the set at 10:19; no test of its own in the tree.
5. The tile "Turn on TV" opens the dashboard: `modules/nixos/services/home-assistant.nix`, last step `webostv.command` with `com.webos.applicationManager/launch` and the payload of the browser's id and the page, fourteen seconds after its packets; `platforms/common/television-facts.nix` holds the hardware address and the page for the package and the house. Proven as an evaluation of evo-x2.
6. The defect of the 24th is fixed: the hook no longer writes a copy of the browser's flags under `/tmp/<app id>/` (that copy made the directory root's after a boot and stopped the launcher at its first line). The directory was given to the app by hand at 05:54; VM leg 11 reads that the hook makes nothing there.
7. The records: the runbook `docs/services/lg-tv.md` (the open command, the reading, the tile, the package, each marked in the tree and not live), the lesson in `AGENTS.md`, the entry in `CHANGELOG.md`, the rows (three ticked in `docs/todo/desktop.md`, one of them and the queue row in `TODO_LIST.md`; one new row, the Magic Remote as an input, in both files), the report of 15:39 and its row in `docs/status/README.md`. The gates of the todo system and of the links ran green (16:41).
8. A bracket in the file of another session: `modules/nixos/services/television-dashboard.nix` at `7e0ef0164` (10:30:16) joined a string to a list in the start line of the service, so every evaluation of evo-x2 failed until I moved two brackets and ran the formatter of the tree on the file at 15:21 (`5ab1d4a82`: 37 lines in, 30 out). The file is not mine.

## b) PARTIALLY DONE

- The deploy: none. The tree is ready as far as it was proven; three attempts of two sessions were refused by the entry gate (09:59 and 15:28 mine, 15:37 another session's), one of another session died in its battery at 10:38, and the afternoon had no window of sixty minutes without a guard trip.
- The whole evaluation of the final tree: two attributes read, the toplevel not.
- The browser's exit between 06:36 and 07:20: seen (zero processes at 07:20), not read.

## c) NOT STARTED

- Taking the set out of LG's hand beyond what stands (the decision row on "Life's Good Without Spying" is open; nothing was read about what the set sends and to whom).
- The Magic Remote as an input of the dashboard (row minted today).
- Channels of the dashboard, and the browser built from its source.
- Turning the set or the dashboard off by itself.

## d) TOTALLY FUCKED UP

1. The defect of the 24th is mine: a harmless-looking step of the hook stopped the browser of the set at its next boot, and four launches between 05:28 and 05:43 were answered with `returnValue: true` while nothing ran.
2. I blamed the wrong thing and wrote it down. Three VM runs failed on the second ask of the hook; at 07:23 I wrote into `AGENTS.md` and into a comment of the hook that the grep of the hook's search never returned in the VM. The test was at fault (thirty polls of about a second against forty seconds between two asks, after legs that took forty-one seconds). Retracted at 09:36; what stands is true by construction and was never seen in a log.
3. Three edits of the test by a script counted lines wrong in a row, and each time a unit had already started the VM test with the old file (`tv-check-12`, `-13`, `-14`, stopped by hand).
4. Two defects of my own in the reading: a replacement without its `then` broke `open.sh` (10:14), and the forwarding was written with a slash between address and port, so that the first reading died at once (10:17). Both repaired within minutes.
5. The screen of the set was taken over and over: between 05:28 and 06:02 (four failed launches, the dashboard from 05:35 and again from 05:56, a picture at 06:02) and at 09:52 by the proof of the command. The set is on since the wake of 05:28.
6. My VM runs and builds (07:14 to 09:46, again 10:14 to 10:21) ran on a box under the load of other sessions; whether they added to the guard's trip at 09:40:52 is not known (its drivers were not read).
7. Nothing of the day is live after twelve hours: the gate, the storms, and in between a tree that could not be evaluated for four hours and fifty-one minutes because nobody evaluated a file before leaving it.
8. I did not read the one thing the afternoon offered: why the browser of the set closed by itself between 06:36 and 07:20. The answer sits in two files on the set.

## e) WHAT WE SHOULD IMPROVE

- A VM leg that counts events waits on the clock of the guest and starts from an empty log of the stand-in; both cost a run and a wrong lesson each.
- The wait for the deploy window is one patient command of a session, run before anything else is begun, not polls between other work; and a session that needs a window does not run VM tests while the box is under load.
- A file that every evaluation forces is evaluated once before its session lets the daemon commit it (a bracket held the whole host for almost five hours).
- A reading of another process's command line is never a test's oracle when a file the process makes says the same.
- The reader of the debugging port needs a stand-in of the protocol in the tree, and the reopen step of the apply script a VM leg, so that neither rests on a live read alone.

## f) Things to do next

1. Deploy from this tree when `/var/lib/memory-emergency-guard/last-trip` is more than an hour old, or when the owner forces it; read `deploy exited` and the generation against the newest `system-N-link`.
2. After the deploy: the first run of `television-hook.service` (`journalctl -u television-hook.service`): the line of `browser2 version` (the first install of 1.1.39 on the set), and whether a browser that ran was asked for the dashboard again.
3. On the set after that run: the version the set names, and that its hook carries no copy of the flags under `/tmp`.
4. Prove the positive case of the running list on the set: the browser running, `television-apply` reading it as running (a difference in the tree, so that the reopen step runs once).
5. Press the tile "Turn on TV" once with the set in standby; read the screen with `television-open --no-wake --no-open --shot`.
6. Boot the set once on purpose; read in the luna journal how often the hook asked and that it stopped when the launcher's directory appeared.
7. Read `browser.log` and `early-exit.log` of the app on the set for the exit between 06:36 and 07:20.
8. Run the VM test and the eval check on the final tree, and `nix flake check --no-build --all-systems` once the box is calm.
9. A stand-in of the debugging protocol in the VM, and a leg that runs `read-page.py` against it (a page list, a text, a picture).
10. A VM leg for the reopen step of `television-apply` (the row on the apply path without a test of its own is open in `docs/todo/desktop.md`).
11. The port of the forwarding: chosen from four fixed candidates; make it one nothing holds by construction, and say which was taken.
12. `television-open` when the set does not wake: say after how many seconds, and what to read on the set.
13. Which of the four packets wakes the set (address and port): send each alone once and read which one the set answers.
14. The two packets to `255.255.255.255` are refused on evo-x2: drop them from the command and the tile, or keep them with the reason.
15. The guard loops that a failed launcher of the browser leaves behind (three were killed by hand at 05:54): read the launcher for what starts them, and whether the tree can end them.
16. The browser's own update channel against the pinned package: what happens when the set's store offers a newer version than the tree (the hook answers at its next run; say so in the runbook).
17. A tile or an alert for `browser2 version` reading `DIFF` after two runs of the watch (the open row on the watch's visibility).
18. A leg of the post-deploy battery that reads the set's browser version against the tree after the watch ran.
19. The set and the dashboard by themselves at night: a rule, once the owner names one (question 2).
20. What the set sends and to whom: one week of dnsblockd's journal for its address, named by destination.
21. The decision on LG's services ("Life's Good Without Spying", the open row) on that list.
22. The home screen of LG against the dashboard at every boot: the hook asks three times at the most; whether that is enough after a cold boot is read at item 6.
23. The Magic Remote as an input of the dashboard (the row of today).
24. Channels of the dashboard (what the owner switches on the screen).
25. The browser built from its source, so that the pinned file is one this tree made.
26. The root disk at 97 % (another session's report of 17:05): a deploy builds into `/nix`, but the journal and the battery write to `/`; read that report before the next deploy.
27. `TODO_LIST.md` fails `dprint check` at `0fa1920c5` (it did before my row): find the row and align it.
28. The count of reports with unharvested follow-ups (192 at 16:41): this report's items 1 to 10 are its own follow-ups and are harvested as said below.
29. The status of `docs/todo/desktop.md` row on the telnet shell of the set (a decision of the owner): unchanged today.
30. The next session on the television reads the two reports of today first, then the runbook, and takes the deploy as its first act.

Harvested at authoring time: items 1 to 12 and 15 to 18 are the verification and the completion of the change of this report; the three rows ticked today and this report keep them, and the row on the apply path (item 10) and the row on the watch's visibility (items 17 and 18) were open before today. Item 23 is the row minted today. The rest are deliberately not harvested: each is the owner's decision or a step after the deploy (questions 1 to 3).

## g) Questions I cannot answer myself

1. May the deploy be forced past the window of a guard trip (`DEPLOY_FORCE_PRESSURE=2`)? Every attempt of the day was refused, and the storms are those of other sessions; nothing was forced.
2. The set has been on since 05:28 and shows the dashboard since 09:52. Shall the set or the dashboard turn off by itself after an evening without input, and at what time?
3. The way to a set without LG: install "Life's Good Without Spying" now (the open decision row), or first the list of what the set sends and to whom (item 20)?
