# The television's browser remote in Home Assistant: the input client speaks to the set with Home Assistant's own pairing key; nothing is deployed and the tree work has begun (2026-12-21 03:41)

The state of the browser remote at 03:41 on 2026-12-21, on `544f05a8e`. Live generation `27.05.20261216.23bf328`.

**The ask.** Remote control of the television's native browser from Home Assistant: open a
page, pointer, click, scroll, back, text entry, from a dashboard and from scripts. The
session was told to read, understand, research, reflect, break the work into steps,
execute and verify one at a time, and keep going until everything works. It was then
interrupted twice (length, and this report) and has not deployed anything.

**In one paragraph.** Every part the stock `webostv` integration lacks was measured on the
set with a probe page of this session (`open`, pointer moves, click, scroll, back, text
entry), the design was settled (a one-shot input client run by `shell_command`, sharing the
integration's pairing key, over `wss`), the client was written and proven twice: against
a fake TLS television in 16 local legs, and against the real set with Home Assistant's own
key (three sessions, exit 0, 558 to 755 ms, the integration undisturbed). In the tree only
the key path is shared so far (the pairing step takes `--state`); the client, the scripts,
the dashboard, the selftest, the negative legs and the documents are not written.

## What is proven, and how

| Claim                                                                            | How it was proven                                                                                                                                                                                                        | Not proven                                                                              |
| -------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------- |
| `system.launcher/open` opens the browser at a page, also from the background     | the probe page's own log on the set's screen, 00:23 to 01:02                                                                                                                                                             | the page shown to a person (no screenshot of this)                                      |
| pointer, click, scroll, back, text entry work from Home Assistant's side         | the same log                                                                                                                                                                                                             | that the dashboard cards trigger them (no dashboard exists)                             |
| two sessions of one pairing key at once do not disturb each other                | probe key: both answered after the other's frames and close. Home Assistant's key: three bridge sessions while the integration was connected, `media_player.television` stayed `on` / `HDMI 2`, `last_updated` unchanged | a long session beside the integration; frames from both at once                         |
| the client registers with Home Assistant's key and is given an input socket      | three runs as root with `/var/lib/hass/television/client_key`, exit 0                                                                                                                                                    | as the `hass` user inside Home Assistant's sandbox (same file, owner `hass`, mode 0600) |
| a frame from the client reaches the page                                         | not proven: the three runs on the set each sent one `scroll` frame while the set showed HDMI 2 (nothing was watched)                                                                                                     | visible effect of client-sent `move`, `click`, `scroll` in the browser                  |
| the client's protocol: hello, register, input socket, masked frames, pong, close | 16 legs against the fake in `~/.cache/television-browser/local-test.sh`, all pass                                                                                                                                        | under the build sandbox (the selftest is not written)                                   |
| the register must ask for the permissions the record holds                       | one run with a wrong list: register accepted, `getPointerInputSocket` answered `401 insufficient permissions`                                                                                                            | which single permission the socket needs (the client asks for all of them)              |

## What the set does with input (webOS 6.5.3, read 2026-12-21)

- **Transport.** `wss://<set>:3001` and plain `ws://<set>:3000` both register. Over TLS
  `getPointerInputSocket` answers a full address
  (`wss://television.home.lan:3001/resources/<hex>/netinput.pointer.sock`), over plain ws a
  bare path. A session connects and registers in 0.13 to 0.23 s, the input socket opens in
  0.09 to 0.11 s.
- **One run of the client against the set:** 558 to 755 ms, of which 250 ms are a wait
  after the last frame.
- **Frames of the input socket get no acknowledgement:**
  `type:move\ndx:<n>\ndy:<n>\ndown:0\n\n`, `type:click\n\n`, `type:scroll\ndx:<n>\ndy:<n>\n\n`.
- **A move frame is one pointer step:** 12 device px for a value of 1, 31 for 5, 58 for 10 to
  49 (9.6, 24.8 and 46.4 CSS px at a device pixel ratio of 1.25), read with about 2 s between
  frames. The magnitude inside a band is ignored. Values of 50 and more are not reliable: 50
  moved nothing in one batch and a whole step in another; 1000 moved nothing; -100 stepped.
  A burst of N frames sent back to back is N steps. Frames 0.4 s apart with a value of 10
  gave 31 px steps, not 58: the step depends on timing too. Treat it as open-loop nudges.
- **Diagonals** (20,20), (-100,100), (10,-10), (-60,-60) step both axes; (1,1) produced no
  event once. Not read: (5,5), (10,10) as isolated steps.
- **Pointer at page load:** (768,424) CSS px.
- **Arrow buttons** (`LEFT`, `RIGHT`, `UP`, `DOWN` through `webostv.button`) nudge the pointer
  by 4 device px (3.2 CSS) per press; no keydown reaches the page in pointer mode.
- **`type:click`** is a click of the left button at the pointer; the `ENTER` button is a
  click at the pointer too.
- **Scroll:** one step of `deltaY` 53 CSS px (about 66 device px) per frame whatever the
  magnitude (50, 200 and 1000 gave the same); **a negative dy scrolls down**; a positive dy
  at the top of the page does nothing.
- **`BACK`** is the browser's history back. `HOME` was not tried.
- **Text entry** goes over the integration's own socket (`webostv.command`):
  `com.webos.service.ime/insertText` with `text` and `replace` lands in the focused web
  input (the page sees `keydown` 229), `com.webos.service.ime/sendEnterKey` is Enter (13).
  Autofocus alone was not enough in one batch; a pointer click into the field came before
  the working insert.
- **Browser:** opened by `system.launcher/open` with `target`; the foreground id becomes
  `com.webos.app.browser` (the installed id is `com.webos.app.enactbrowser`). Chrome 87,
  viewport 1536 by 856 CSS px.

## What Home Assistant does (the deployed package, 2026.12.2, frontend 20261125.5; read from its code)

- A templated `shell_command` is split with `shlex` and run with `create_subprocess_exec`:
  no shell, the first word is the program.
- **A failed `shell_command` only logs** ("Error running command") unless the caller asks for
  a response; with `response_variable` set it returns `stdout`, `stderr` and `returncode`,
  and still raises nothing. A script of the remote must read the return code itself and stop.
- `webostv.button`: the `button` field is free text, no list constrains it at call time.
  `webostv.command`: `command` and `payload`.
- The frontend registers the tile feature `select-options` (chunk
  `14452.ce85eb1b81273de0.js`), `numeric-input` and `button`; no `text-input`.
- The config gate collects script actions through `sequence`, `then`, `else`, `default`,
  `choose`, `repeat`, `parallel`; it resolves feature types of the main dashboard only.

## The design (decided)

- **One-shot client** (`television-input.py`, standard library only, in the tree as
  `pkgs.writeText` like the pairing script): one run is one session over `wss`, it sends its
  frames, answers a ping, waits 250 ms and closes. Commands: `move <dx> <dy> [<times>]`,
  `scroll <dx> <dy> [<times>]`, `click [<times>]`. Exit 0, 1 (set unreachable, key missing or
  refused), 2 (an argument it does not take). It never prints the key.
- **Rejected:** a custom component on `entry.runtime_data.client` (Home Assistant internals, a
  break would be silent at call time); a patch of the deployed `webostv` component (a second
  source of truth inside a third-party package); a persistent daemon with a loopback port
  (a whole service for two commands; 0.6 s per command is acceptable); plain `ws` (sends the
  pairing key in clear on the LAN).
- **Home Assistant side, to write:** three `shell_command` services (`television_input_move`,
  `_scroll`, `_click`), helpers (`input_text.television_browser_url`,
  `input_text.television_browser_text`, `input_select.television_browser_step`), six scripts
  (`television_browser_open`, `_move`, `_scroll`, `_click`, `_key`, `_type`) and a dashboard
  of its own ("TV browser"): a 3 by 3 pad, tap one step and hold five, a step selector, open,
  back, home, scroll, click, type.
- **Step sizes:** Fine is the arrow buttons (4 px, the integration's own service, always
  orthogonal); Aim is a move of 5 (about 31 px); Travel a move of 10 (about 58 px).
- **Guards in every script:** nothing is sent while the media player reads `off` or has no
  value; a failed client run stops the script with the client's own words.
- **Its own module:** `modules/nixos/services/home-assistant-television-browser.nix`
  (`services.home-assistant.television-browser`), beside the pairing module. The pairing
  module exposes the directory of the key as a read-only option.

## The tree

| File                                                              | State                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| ----------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `modules/nixos/services/home-assistant-television.nix`            | **Changed, and in HEAD by two auto-commit daemon commits** (`3351c474a` 02:23, beside another session's `pbx-backup-pull.nix`; `173ded7c5` 02:26): the pairing script takes `--state <dir>` (default stays `<config dir>/television`), `pairStep` passes the new binding, a read-only option `services.home-assistant.television.stateDirectory`, two header lines. Verified: `nix-instantiate --parse` passes and the embedded script compiles. **Not verified:** any eval, the pairing selftest, a `--state` leg. The change is live with the next deploy. |
| `~/.cache/television-browser/television-input.py`                 | the client, final draft of this session (not in the tree)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| `~/.cache/television-browser/fake-television.py`, `local-test.sh` | the fake TLS television and its 16 legs, to become `checks.home-assistant-television-input-selftest`                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| `~/.cache/television-browser/`                                    | the probe tooling of the earlier part of the session, and leftovers: 13 `ssh.*` directories and `ssh-dbg` (temp dirs of the probe's SSH helper), 5 `run.*` directories, a throwaway self-signed `key.pem`, the probe's pairing key                                                                                                                                                                                                                                                                                                                           |

Nothing of the remote is in the tree and nothing is deployed.

### a) Fully done

1. The measurements above (probe page on the set, 00:23 to 01:02, and three harmless bridge
   runs later).
2. The design, with its rejected alternatives.
3. The client, written and proven against the fake (16 legs: three moves, two scrolls, one
   and three clicks, a diagonal, a value of 50 refused, `0 0` refused, a text refused, 41
   times refused, one value refused, no key file, a foreign key, a closed port, a bare socket
   path, the pong answered in every session, the key in no output) and against the set.
4. The shared key path in the pairing module (parse and compile only).

### b) Partially done

1. The pairing module change: written, committed by the daemon, not evaluated, its selftest
   has no `--state` leg yet.
2. The report of the step sizes: the numbers are read, their timing dependence is not
   characterised (one clean series on the set is missing).

### c) Not started

1. The module `home-assistant-television-browser.nix` (client, services, helpers, scripts,
   dashboard, assertions).
2. The Overview shortcut and the extension of the feature gate in `home-assistant.nix`.
3. `television-browser.enable = true` in `platforms/nixos/system/configuration.nix`.
4. The selftest in `flake/parts/checks/selftests.nix` and the `--state` leg of the pairing
   selftest.
5. The negative legs (`scripts/negative-test-lints.sh`, group `hatv`, with a control).
6. Every document: runbook section (`docs/services/lg-tv.md`, `home-assistant.md`),
   `docs/DOMAIN_LANGUAGE.md`, `FEATURES.md`, `CHANGELOG.md`, the routing table of `AGENTS.md`.
7. The evals, the config gate, the deploy, the live end-to-end proof with a screenshot.

### d) What went wrong

1. **An unverified change to a proven script is in HEAD.** The daemon committed the `--state`
   change two and four minutes after the edits. By reading it changes nothing when `--state`
   is absent and passes the same path when present; the pairing selftest has not run on it.
2. **The step law was noted cleaner than it is.** "50 or more moves nothing" was written down
   from one batch before a second batch contradicted it (50 gave a whole step there). The
   client keeps the limit at 49; the dashboard labels are approximations.
3. **A test leg passed for the wrong reason.** The tool shell's builtin `printf '%032x'` prints
   zeros for a hexadecimal argument with letters, so the "foreign key" of the local test
   equalled the right key until the files were written as literals.
4. **The first run against the set carried a wrong permission list** (`nix eval --raw` on a
   list is not a list), which is how the `401` was found; the client's error text was
   improved afterwards.
5. **Context was spent on large reads** (whole files re-read before compaction, a 158-line
   option block, frontend bundles grepped with wrong paths three times); the session was cut
   for length once and interrupted once.
6. **Patch scripts missed their anchors twice** (`def input_socket(connection, session)` had
   another name than the pattern); one `rm -f` was refused by the hook. No damage.
7. **Scratch was not cleaned** although it was on the list twice: the `ssh.*` directories
   and the five `run.*` directories are still under `~/.cache/television-browser/`.
8. From the earlier part: the probe's SSH helper leaves a temp directory per call (a known
   cosmetic defect of `tvprobe.py`); several one-off Python one-liners failed on syntax.

### e) What to improve

1. **Characterise the pointer step once, cleanly** (one session, known start, isolated moves
   at fixed spacing, then bursts), and let the dashboard say what a step is.
2. **Latency.** 0.6 s per command is fine for taps and slow for travel. If it bothers: N
   steps in one run (already there through `times` and the hold action), or the daemon.
3. **The config gate covers the main dashboard only.** Feature types of the other modules'
   dashboards (health, sleep, the browser's) are not resolved against the frontend. The
   planned extension takes the browser's list; the other two would follow the same way.
4. **A paired key is a standing key on the set.** The client asks for all 27 permissions
   because the one the input socket needs is not known; finding it would shrink the ask.
5. **The edit guard's false positives** cost rewording on shared files (arrows, the verb
   form `has`); they are Crush's redactor, not this repo's.
6. **Record the `printf` lesson** in `AGENTS.md` beside the `printf --` one.
7. **A UI claim needs its screenshot:** the dashboard should be proven as the Overview was
   (headless Helium), and the set's own screen should be looked at once.

### f) Next

1. Evaluate the pairing module as it sits in HEAD: `nix eval --raw .#nixosConfigurations.evo-x2.config.services.home-assistant.television.stateDirectory` must print `/var/lib/hass/television`.
2. Add a `--state` leg to `home-assistant-television-selftest` and build it.
3. Write `modules/nixos/services/home-assistant-television-browser.nix`: the client as `pkgs.writeText`, an internal read-only option for the selftest.
4. In it: the three `shell_command` templates with `| int` filters so only integers reach the client.
5. The helpers (`url`, `text`, `step`) and the six scripts with the two guards.
6. `configCheckAllowActions` for the three runtime services.
7. The dashboard ("TV browser") as YAML under `/etc/home-assistant/`, linked in `preStart`, `lovelace.dashboards.<id>`, with its unknown-entity assertion.
8. The main module: Overview shortcut, `overviewDashboards`, the browser's feature types in the gate.
9. `television-browser.enable = true` on evo-x2.
10. The selftest with the fake TLS television in `flake/parts/checks/selftests.nix` (port beside the pairing selftest's).
11. The negative legs `hatv` and `hatv-control`; read the control first.
12. `nix fmt -- <the touched files> --fail-on-change`.
13. Build the config gate: `nix build --no-link -L .#nixosConfigurations.evo-x2.config.services.home-assistant.configCheck`.
14. Evaluate the toplevel of evo-x2 (frozen worktree if the tree churns).
15. Run the script selftests and the docs gates.
16. Trash the leftovers under `~/.cache/television-browser/` (`ssh.*`, `run.*`, `key.pem`, the probe key).
17. Runbook section in `docs/services/lg-tv.md` and a pointer in `home-assistant.md`.
18. `docs/DOMAIN_LANGUAGE.md`: browser remote, pointer step, input client.
19. `FEATURES.md`, `CHANGELOG.md`, the routing table of `AGENTS.md`.
20. Read the pressure and the deploy gates; ask wait-or-force.
21. Deploy; read the log to `deploy exited`, the anchors, the battery summary.
22. Prove it live through Home Assistant's API (the scripts against the probe page), with the set's screen looked at.
23. One clean series for the pointer step; adjust the step labels.
24. Screenshot of the dashboard through headless Helium; trash the browser profile.
25. Return the set to HDMI 2 and to the state it was found in.
26. Verify the sleep reference in `home-assistant.nix` (see below), then decide with the owner.
27. Queue what remains into `TODO_LIST.md` and the library rows when the work stops.

### g) Questions

1. **The set's screen.** The end-to-end proof opens the browser on the television and moves its pointer for about three minutes. The set is on and shows HDMI 2 (evo-x2's desktop) since 01:19. When may the session take the screen, and should the set go back to HDMI 2 and stay on, or to standby?
2. **The deploy.** The remote is live only after `nix run .#deploy`, which restarts Home Assistant and carries whatever else the tree holds (other sessions are committing; the load is 101 with IO pressure at 64 percent). Should this session deploy when everything is green, or leave the remote staged for a deploy you run?
3. **A line of another session.** `modules/nixos/services/home-assistant.nix:2227` and `:2228` read `config.services.home-assistant-sleep`, while the sleep module declares `services.home-assistant.sleep` (`home-assistant-sleep.nix:539`). By reading, the Overview never gains its Sleep tile and shortcut; this was not evaluated and not touched. If that is confirmed, may this session correct the two lines, or does its session own them?

## Noticed on the way, not touched

- The sleep reference above.
- `tvprobe-server` (the probe page's transient user unit) has expired and is `inactive`.
- The set is on (since 01:19, `HDMI 2`); this session turned it off once at 01:02 after the
  first probes and did not turn it on again.

## What this report does not prove

- That a frame from the client changes the page in the browser (only that the set accepted
  the session and the frame).
- That any of it runs as the `hass` user inside Home Assistant's sandbox.
- Anything of the Home Assistant side: no script, helper or dashboard exists.
- That the pairing step still works with `--state`.

## Follow-ups

Nothing of section f is queued in `TODO_LIST.md` or a domain library: deliberately not
harvested, because the work is in flight in this session and a queued row would be claimed
by the pool beside it. When the session stops, items 23, 26 and 27 become rows.
