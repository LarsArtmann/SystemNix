# Television, do it all: the package of the second browser is pinned and its install is proven against a stand-in, the hook asks for the dashboard at a boot up to three times, `television-open` wakes, opens and reads the page, the tile opens the dashboard, and the defect of the 24th is fixed; all in the tree and none of it live, because two deploys were refused by the guard; full status and self-review

Written on the owner's answer `DO it all` (2026-12-25 04:53) to the top-ten list for the television, under the standing instruction (read, understand, break down, execute and verify one step at a time), at 2026-12-25 15:39 on `89701ad1a`, by the interactive session that wrote the report of 2026-12-24 09:14 and its own report of the same day (the session was interrupted three times and resumed).

## What this report verified, and what it did not

**Verified here** (runs of this session on 2026-12-25; the times are the clock of evo-x2):

- `nix build .#television .#checks.x86_64-linux.television-hook .#checks.x86_64-linux.television-hook-vm` ended rc 0 at 09:54:22: the package `8mx4c2b5…`, the eval check `8p7ngf5g…`, the VM test `w9gfyj1…` with its legs 1 to 19 (16 and 17: the install step against a stand-in of the install service, a version that differs and one that does not; 18: at the first run after a boot the hook asks three times, forty seconds apart, and not a fourth time; 19: the directory that the launcher makes ends the asking, and a later run by hand asks for nothing).
- The package built again at 10:19 with the reading options (`g03jni2g…`, shellcheck and the install check) and the eval check at 10:21 (`jf2l4phf…`). The VM test was not run after 10:14: what changed afterwards is `open.sh`, `read-page.py` and `pkgs/television.nix`, and no leg of it starts `open.sh`.
- On the set: `television-open` from the package `8mx4c2b5…` ran from 09:52:08 to 09:52:19, rc 0 (`sent 2 of 4 magic packets to dc:03:98:77:85:f8`, `WebOS Chromium is running on 192.168.1.10 and was asked for https://tv.home.lan`), and the picture of 09:53 shows the dashboard. `television-open --no-wake --no-open --text` and `--shot` (package `g03jni2g…`) at 10:19: rc 0, the text of the dashboard, a picture of 105059 bytes, and no forwarding left on the port afterwards (`ss -ltn`, 0 lines).
- The tile as evo-x2 evaluates it at 14:53 (`.config.services.home-assistant.config.script.turn_on_television.sequence`): four packets to `255.255.255.255` and `192.168.1.255`, then fourteen seconds, then `webostv.command` on `media_player.television` with `com.webos.applicationManager/launch` and the payload `{"id": "io.github.sarahahzub.chromium", "params": {"target": "https://tv.home.lan"}}`, `continue_on_error`.
- The evaluation of evo-x2 was broken from 10:30 to 15:21 and evaluates again (15:26): section a, item 8.

**From memory, not re-read** (the first part of the session was compacted): the four launches that were answered with `returnValue: true` and started nothing (05:28 to 05:43); the wake in six seconds at 05:28; the dashboard on the screen from 05:35, again from 05:56, a picture at 06:02; `chown 6650:5000 /tmp/io.github.sarahahzub.chromium` and three guard loops of dead launchers killed by hand (05:54); the calls on the set at 06:35 that showed `system.launcher` missing and the call on the application manager working.

**Not verified here**: the whole evaluation of evo-x2 after the repair of 15:21 (two attributes of it were read, the start line of the dashboard service and the tile's script; the toplevel derivation is first evaluated by the deploy, and the `television-hook` check was last built at 10:21); the tile pressed for real; the first real install of 1.1.39 on the set (the set has 1.1.38); the first run of the new hook after a real boot of the set; any deploy: none landed today (mine at 09:59 and at 15:28 were refused by the entry gate, rc 12; those of other sessions at 10:27 ended rc 1 at 10:38).

## a) FULLY DONE (in the tree, proven as said; live nowhere until a deploy)

1. **The package of the second browser is pinned by its hash** (`pkgs/television.nix`: `browserVersion` 1.1.39, a `fetchurl` of the release's ipk) and `television-apply` copies it to the set, checks its hash there and hands it to the install service of the set (`pkgs/television/install-browser.sh`, `ipkUrl` as a plain path); the fact `browser2 version` reads `ok` or `DIFF`, and a browser that the set listed as running before the update is asked for the dashboard again once the hook ran. Proven by VM legs 16 and 17 and the `television-hook` eval check; not run on the set.
2. **The hook asks for the dashboard at the first run after a boot**: twenty seconds after that run, again forty seconds later while the directory the launcher makes under `/tmp` is missing, three asks at the most. Proven by VM legs 18 and 19; not seen on the set after a boot.
3. **`nix run .#television-open`** (`pkgs/television/open.sh`): wakes the set through `wol`, proves the host key against `pkgs/television/host-key.sha256` before anything else is sent, asks the application manager for the page in the second browser and reads the running list until the browser is in it. Proven on the set (09:52).
4. **The same command reads the page**: `--text` prints its text, `--shot <file.jpg>` writes a picture, through a forwarding of the debugging port of the set to a loopback port of evo-x2 for the run alone (`pkgs/television/read-page.py`, a Python with `websocket-client`). Proven on the set (10:19). It has no test of its own in the tree: the proof is the live read.
5. **The tile "Turn on TV" opens the dashboard** (`modules/nixos/services/home-assistant.nix`): its last step calls the application manager of the set with the id of the browser and the page; `platforms/common/television-facts.nix` holds the hardware address and the page for the package and the house. Proven as an evaluation; not pressed.
6. **The defect of the 24th is fixed**: the hook wrote a copy of the browser's flags into `/tmp/<app id>/` at every run, which made that directory root's after a boot of the set, and the launcher of the browser (the user 6650) failed at its first line. The hook writes nothing under `/tmp` that belongs to an app of the set (VM leg 11), and the directory was given to the app by hand.
7. **Records**: the runbook (`docs/services/lg-tv.md`), the lesson in `AGENTS.md`, the entry in `CHANGELOG.md`, the rows in `TODO_LIST.md` and `docs/todo/desktop.md`.
8. **A bracket in the file of another session**: `modules/nixos/services/television-dashboard.nix` at `7e0ef0164` (10:30:16) read `ExecStart = lib.escapeShellArgs [ … ] ++ lib.optionals cfg.ai.enable [ … ]`, a string joined to a list, so every evaluation of evo-x2 failed from 10:30 to 15:21 (`expected a list but found a string`). No session repaired it in four hours and no deploy could pass. I moved the two brackets (the options of the AI block are arguments of the command) and ran the formatter of the tree on the file: 37 lines in and 30 out, in the block of the start line and five lines of comment near line 79 (`5ab1d4a82`). The file is not mine; its author is named here.

## b) PARTIALLY DONE

- The deploy. Everything above is in the tree at `89701ad1a` and live nowhere: the running generation is 1087. At the end of the session the box was in a storm of other sessions (15:52: load 225 over five minutes, IO PSI some 70 %, guard trips at 15:49:42, 15:52:13 and 15:54:43; then every twenty to thirty minutes another burst, the last read at 16:26:33 after a load of 200 and IO PSI some 87 %), so the window of sixty minutes without a trip was not in sight when the session ended at 16:32. The next session deploys from this tree: `nix run .#deploy` once `cat /var/lib/memory-emergency-guard/last-trip` is more than an hour old, or the owner forces it with `DEPLOY_FORCE_PRESSURE=2`. My two attempts were refused by the entry gate (`deploy exited code=12` at 09:59:09: trip #17834 at 09:40:52; at 15:28:45: a trip at 15:13:32).

## c) NOT STARTED

- Taking the set out of LG's hand beyond what stands (the row of `docs/todo/desktop.md` on "Life's Good Without Spying" waits for the owner), the Magic Remote as an input of the dashboard (row minted), channels of the dashboard, the browser built from its source.

## d) TOTALLY FUCKED UP

1. The defect of the 24th is mine: a step of the hook that looked harmless stopped the browser of the set at its next boot, and four launches were answered with success while nothing ran.
2. I blamed the wrong thing twice. Three VM runs failed on the second ask of the hook, and at 07:23 I wrote into `AGENTS.md` and into a comment of the hook that the grep of the hook's search never returned in the VM (cause not established). The test was at fault: thirty polls of about a second against forty seconds between two asks, after legs that took forty-one seconds. Retracted at 09:36. What stands: a search over every command line finds its own grep (the pattern is one of its arguments), which is true by construction and was never seen in a log.
3. Three edits of the test by a script counted lines wrong in a row (09:36 to 09:38), and each time a unit had already started the VM test with the old file (`tv-check-12`, `-13`, `-14`, stopped by hand).
4. Two defects of my own in the reading: a replacement without its `then` broke `open.sh` at 10:14 (caught by the parse of the install check), and the forwarding was written with a slash between address and port (`127.0.0.1/<port>:…`), so that the first reading died at once (10:17). Both were repaired within minutes.
5. The screen of the set was taken over and over: between 05:28 and 06:02 (four failed launches, then the dashboard from 05:35, again from 05:56, a picture at 06:02) and again at 09:52 by the proof of the command. The set is on since the wake of 05:28 (it read "TV today 4 h 24 min" at 09:53) and shows the dashboard since 09:52.
6. Three VM runs and two builds of mine (07:14 to 09:46) ran on a box under the load of other sessions, and the guard's trip #17834 at 09:40:52 fell into the window of one: whether my runs added to it is not known (the drivers of that trip were not read).
7. Nothing is live after ten hours of work: two refusals by the gate, and in between a tree that could not be evaluated.

## e) WHAT WE SHOULD IMPROVE

- A leg of a VM test that counts events waits on the clock of the guest and starts from an empty log of the stand-in; the first form of this leg did neither and cost three runs and a wrong lesson.
- The wait for the deploy window belongs in one patient command of the session, not in polls between other work.
- A file that every evaluation forces is checked by one evaluation before the lease of a session ends (a bracket held the whole host for four hours and forty minutes).

## f) Things to do next

1. Deploy, and read the first run of the hook watch afterwards: the journal of `television-hook.service` (`ok browser2 version` after the first install of 1.1.39, and the line that asks a browser that ran for the dashboard again).
2. Press the tile "Turn on TV" once with the set in standby, then read the screen (`television-open --no-wake --no-open --shot`).
3. Boot the set once on purpose and read the hook's ask of a boot in the luna journal of the set.
4. The rows: the Magic Remote as an input of the dashboard; the decision on LG's services (`docs/todo/desktop.md`).

Harvested at authoring time: item 4's first half is the new row of `docs/todo/desktop.md` and of `TODO_LIST.md` (the Magic Remote as an input). Items 1 to 3 are deliberately not harvested: they are the verification of the deploy that carries this report's change, and the three rows ticked today keep them in view until that deploy; the decision on LG's services is the open row of `docs/todo/desktop.md`.

## g) Questions I cannot answer myself

1. May a deploy be forced past the window of a guard trip (`DEPLOY_FORCE_PRESSURE=2`) when the storms of other sessions keep the gate shut for a day? Nothing was forced.
2. The set has been on since 05:28 and shows the dashboard since 09:52. Shall the dashboard or the set turn off by itself after an evening without input, and when?
3. The step after this one on the way to a set without LG: install "Life's Good Without Spying" (the open decision row), or first read from dnsblockd's journal what the set sends and to whom?
