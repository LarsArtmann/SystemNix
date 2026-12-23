# The browser remote of the television: live on the set and run by the owner 25 times; second wave live, third wave in the tree; the dashboard served but never seen drawn. What was forgotten, what went wrong, what is next (2026-12-23 06:51)

Report: [this file](./2026-12-23_06-51_tv-browser-remote-live-on-the-set-owner-ran-25-runs-second-wave-live-third-wave-in-tree-dashboard-never-seen-drawn-self-review-full-status.md)

The state at 2026-12-23 06:51 CET on `ef4551cf3` (the tree's tip; one other session's `flake.lock` edit was pending and is not this session's). The live generation is 1082, switched by another session's deploy of 01:03; Home Assistant has run since 22:17:56 on 2026-12-22 and was not restarted by that deploy. This is the self-review of the session that built the remote: what is whole, what is half, what was never started, what went wrong, and what should follow. It was written from the session's own records and three read-only probes; nothing was researched beyond them.

## The one paragraph

The owner can open a page on the television's own browser from Home Assistant and move its pointer, click, scroll, go back, enter and type, from the dashboard `hass.home.lan/tv-browser` and from scripts. That is live since generation 1080 (this session's deploy of 17:24 to 18:08 on 2026-12-22) and the owner ran every one of the six scripts on the set that evening: 25 runs are stored in Home Assistant's traces, all `finished`, and the client returned 0 on each of its 14 runs inside Home Assistant. A call without its field stopped with an internal error on 1080 and stops with a message since generation 1081 (`f040f38ce`), proven in the running instance. The third wave (`cec23be90`, the client refuses a scroll of nothing) is written, proven in a frozen worktree and not deployed. Two things are not proven: nobody of this session has seen the dashboard drawn in a browser, and the pointer's step width is not measured on this set. One mistake of the session reached the set: a single click frame at 01:37:28 on 2026-12-23, sent while a refusal was being proven.

## a) Fully done

| What                                                                                                                                                                                                                                                                                                                   | State                                 | Where it is proven                                                                                                                                                                                                                                                                 |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Module `home-assistant-television-browser`: six scripts (`television_browser_open`, `_move`, `_scroll`, `_click`, `_key`, `_type`), three helpers, three `shell_command` services, the one-shot input client, the dashboard "TV browser" (YAML, administrator only, in the sidebar)                                    | live since generation 1080            | the 25 stored traces of the owner's runs, 20:50:42 to 21:14:07 CET on 2026-12-22                                                                                                                                                                                                   |
| Second wave: the fields default in the command templates (`{{ dx \| default(0) \| int }}` and the two others) and a call of `move` or `scroll` without `direction`, or of `key` without `key`, stops with a message (`f040f38ce`)                                                                                      | live since generation 1081            | read in the running instance at 01:43 on 2026-12-23: the three traces stop at `sequence/1`; `shell_command.television_input_move` without fields answers 200 with return code 2 in 0.3 s (on 1080 it answered 500)                                                                 |
| Third wave: the client refuses `scroll 0 0` with exit 2 (`cec23be90`, 02:25:57); the selftest gained its 40th check                                                                                                                                                                                                    | in the tree, not deployed             | frozen worktree at `b61ce510c`: selftest output `vs53aid1aqizhrhca4hhncqw2bmcnvn9` (its build log shows the new `PASS` line), config gate `a6klhfv3jmw098wvx245q0bbiwdsc7g3`, doc-counts `plf5mwpxkiakwwjalldnd9l9ry9dg1dg`, check-mode rebuild rc 0, `hatv-control` PASS in 202 s |
| Negative legs `hatv` (`needs-pairing`, `unknown-dashboard-entity`)                                                                                                                                                                                                                                                     | both PASS on the second wave (1592 s) | receipts under `~/.cache/television-browser/verify4/`; the control of the third wave under `verify5/`                                                                                                                                                                              |
| Lint and format of what the session touched                                                                                                                                                                                                                                                                            | clean                                 | shellcheck `-S error` on the harness rc 0; the tree's formatter on the module, the harness, `home-assistant-television.nix`, `platforms/nixos/system/configuration.nix` and `flake/parts/checks/selftests.nix`: 0 changed                                                          |
| README stamp of the Gatus count                                                                                                                                                                                                                                                                                        | 366                                   | `README.md` line 83                                                                                                                                                                                                                                                                |
| Runbook `docs/services/lg-tv.md`, "The browser remote": the live state of 1080 and 1081, the section "What is proven, and what is not", the trace paragraph, the missing-field rule (with "`click` without `times` is one click at the pointer"), the trap that `sensor.tv_state` reads `absent` while the set answers | in HEAD, dprint-clean                 | `docs/services/lg-tv.md` from line 128                                                                                                                                                                                                                                             |
| `FEATURES.md` row, `CHANGELOG.md` entry, `AGENTS.md` lesson on a unit's PATH and `sudo`                                                                                                                                                                                                                                | in HEAD                               | `CHANGELOG.md` line 15                                                                                                                                                                                                                                                             |
| Reports: the 21:12 report of 2026-12-22 with its two addenda (21:50, 02:10); the 09:56 report of 2026-12-21 with a "Superseded in part" banner; both in the index                                                                                                                                                      | in HEAD                               | `docs/status/README.md`                                                                                                                                                                                                                                                            |
| Queue and library: two `[ready]` rows (the Sleep tile's two option names; Hydra's three SystemNix jobsets), one `[blocked:user]` row (the pointer series and a page's log), one `[decision]` row (the certificate pin)                                                                                                 | in HEAD                               | `TODO_LIST.md` lines 4249 and 4250; `docs/todo/services.md` lines 1498 to 1501                                                                                                                                                                                                     |
| Cleanup: five worktrees removed, no `tvb-*` user unit, debugging port 9333 closed, the throwaway browser profile trashed and purged (0 entries left), the downloaded traces (they held typed text) purged, no token in any output file                                                                                 | verified at 02:40 and again at 06:40  | 0 worktrees, 0 units, 0 listeners                                                                                                                                                                                                                                                  |
| This pass: the glossary row "Browser remote" still said "in the tree, live with the next deploy"; corrected to live                                                                                                                                                                                                    | this pass                             | `docs/DOMAIN_LANGUAGE.md` line 133                                                                                                                                                                                                                                                 |

## b) Partially done

1. **The dashboard.** The instance serves its configuration: over the websocket `lovelace/config` with `url_path` `tv-browser` returns one view "Remote", six sections and every button of the design. No one of this session has seen the page drawn. Five attempts with a throwaway headless browser, under another session's deploy at load 30 to 80, all failed at the same place (the browser harness refused its second DevTools connection with 403); the JPEGs under `~/.cache/television-browser/` show no dashboard. "The dashboard renders" is a claim about a file, not a seen page.
2. **A live proof of this session's own on the set.** There is none: every run on the set is the owner's. The one frame this session sent was the accidental click of 01:37:28.
3. **The remote against a set that is off.** Proven for `open` alone (the owner's first run, 20:50:42: the guard stopped it in 1 ms with "The television is off or not reachable, so its browser cannot open a page."). What `move`, `click` or `type` do against a set that is asleep or absent was not run.
4. **Verification of the change as a whole.** This session ran targeted checks (the module's eval, its selftest, its gate, its two negative legs, the formatter). The full walk `nix flake check --no-build --all-systems` was never run by this session for this change. What stands in its place: the evo-x2 system was built from trees that carry the module by three deploys (1080 by this session, 1081 and 1082 by other sessions), so the host's closure builds.
5. **The step width of the pointer.** The labels of the dashboard (Fine, Aim, Travel) rest on the integration's own numbers and one earlier measurement, not on a series taken on this set with this remote. The row for it is `[blocked:user]`.
6. **The 21:12 report.** Its body and addenda are corrected; its file name still carries the wrong premise ("set-without-power").

## c) Not started

1. The third wave live: it needs a deploy, and no deploy has carried it since 02:25 (live is 1082, switched about 01:30).
2. A page's own log of a run made through Home Assistant: the probe page (`~/.cache/television-browser/probe_server.py`, port 47123, log `live-probe.log`) was written and no run reached it.
3. The pointer-step series on the set (needs the set on and its screen free).
4. The certificate pin of the input client (a `[decision]` row: the websocket is TLS without verification and the register frame carries the pairing key).
5. The five failures of the 17:24 deploy's smoke test (below, d 10): not investigated.
6. A failure made visible on the dashboard: a script stopped by its guard writes a trace and nothing on the page.
7. `home-assistant.nix` lines 2528 and 2529 read `services.home-assistant-sleep`, an option no module declares (`1cfd5fdae`, another session's lines). Found, queued, not touched.

## d) What went wrong, and what was forgotten

1. **"The set is without power."** From `sensor.tv_state` reading `absent` this session concluded the set was off, put it into a report title, the runbook and the CHANGELOG, and asked the owner twice for a deploy to "prove it without the set". The set was on. The lesson stood in `docs/services/display-telemetry.md` line 238 since 2026-12-19 ("`absent` does not mean the set is off") and this session had not read it. Corrected the same night in all three files and in an addendum to the 21:12 report.
2. **The traces were there all along.** The owner had run all six scripts between 20:50 and 21:14. This session planned its own proof on the set's screen (two requests for a deploy, a headless browser against the dashboard, a wake-up script) and read `trace/list` for the first time at 21:23, after a summary said the owner had run them. One read of the traces at the start of the evening would have replaced the whole plan.
3. **One real click reached the set** at 01:37:28 on 2026-12-23, while the second wave's refusals were proven by hand: `shell_command.television_input_click` was called without fields, and without `times` that is one click at the pointer. The session's own rule for that proof was `move` only (the client refuses it before it connects). Where the pointer stood and what it hit were not read. Disclosed in the runbook and in the 21:12 report.
4. **Queue intake.** Two queue rows were minted and none closed (the queue read 3630 open rows at 06:40 against a cap of 3555; two of those are this session's).
5. **A dozen fumbled commands** under load: two wrong store hash prefixes, a heredoc that overwrote the `hapy` launcher (rebuilt), a broken in-place edit of `shot.py` (rewritten as `shot2.py`), a mis-quoted `printf`. About ten tool calls for nothing.
6. **A screenshot harness was written three times** (`shot.py`, `shot2.py`, `ev-debug.py`) instead of finding the one the r/homeassistant session had used on 2026-12-20; it was not found.
7. **The glossary row** stayed at "in the tree" for a day after the module went live; found and corrected in this pass.
8. **A near miss in this pass:** an error count for Home Assistant "since 22:17" came back as 0 for every pattern because a bare `--since 22:17` after midnight reads the new day. The empty read was caught by counting the lines (5820 with the date), the trap AGENTS.md has recorded since 2026-11-04.
9. **The earlier report's title** keeps the wrong premise of d 1 in its file name.
10. **Not investigated, only noticed:** the smoke test of this session's deploy ended with five failures (`llama.cpp Embeddings` 503 and unreachable; `Hermes - workspace doc` without a journal line; `Service Sanity CPU` with llama-chat at 200 % and projects-management-automation at 116 %; `Hydra jobsets`, three SystemNix jobsets failing every evaluation, now a `[ready]` row; and the smoke test's "disk busy" at 97 and 101 % while every device read 19 % or less).

## What could have been done better, and what can still be improved

**Better, with the same knowledge:**

- Read the traces first. For anything that ran through Home Assistant, `trace/list` is the record; a plan that takes the owner's screen comes after it.
- Read the runbook of the neighbouring module before quoting a sensor: `tv_state` is defined in `docs/DOMAIN_LANGUAGE.md` and its limits in the display telemetry runbook.
- Prove refusals offline only: the command that the client refuses before it connects (`move` without fields) and nothing else. A click without fields is a click.
- Close queue rows before minting; and one owner question per decision, asked once.

**Still to improve (e):**

1. **A stopped script should say so on the page.** Today a guard stop lands in a trace only. A short-lived notification (`persistent_notification.create`, which the config gate would have to allow) or one sensor `sensor.tv_browser_last` with the message would make the dashboard honest when the set is off.
2. **A config gate leg that renders every script template with no variables.** The `UndefinedError` that went live in 1080 (`{{ dx | int(0) }}` with `dx` undefined) is a class a build can find: render each command template through Home Assistant's own engine with an empty variable set.
3. **A line for the remote in the post-deploy battery:** six scripts, three services and the client path present and runnable, so that a deploy without them is seen by the battery and not by the owner.
4. **`scripts/deploy-when-quiescent.sh` does not wait on the memory guard.** Five attempts of other sessions between 18:37 and 20:53 on 2026-12-22 ended in exit 12 at the same gate; a loop that waits for the guard's trip window to pass would turn them into one.
5. **The smoke test reads "failed" on every deploy** while its five unowned failures stand (exit 3). Fix them, or give the test a baseline that names them.
6. **Text entry:** no way to clear a field (select all, then replace), and no run with characters outside ASCII.
7. **Press and hold:** a held button should repeat; today a dashboard button sends a fixed count and a long move is several calls.
8. **The step labels** should follow a measured series, not the integration's numbers.
9. **Home Assistant's error log since 22:17:56:** 177 `ERROR` lines in 5820. Ninety of them are five integrations whose packages are not in the build (`apple_tv` 59, `ibeacon` 25, `homekit_controller` 4, `husqvarna_automower_ble` 1, `dlna_dmr` 1, each "No module named"), 84 are `Task exception was never retrieved`, 2 are this session's refused command of 01:37, 1 is an aiohttp request error. The first class has a `[decision]` row (`docs/todo/services.md` line 1434); the 84 task exceptions have none that this session knows of.

## f) What should be done next

**The remote**

1. See the dashboard drawn: one screenshot of `hass.home.lan/tv-browser` when the box is calm, with a harness whose second DevTools connection works (or one connection held by one process). Until then the dashboard is a served file.
2. Deploy the third wave (any session's deploy carries it) and read `shell_command.television_input_scroll` without fields: 200, return code 2, a third of a second. Then turn the runbook's "in the tree, live with the next deploy", the FEATURES row and the 21:12 report into the live state.
3. Take the pointer-step series on the set (needs the set on and its screen free): ten moves of 1, 5 and 10 against a ruler on the page, then set the labels.
4. Make one run through Home Assistant to the probe page on 47123 and keep its log (`open`, `type` into its field, `click` its button): the first log of a run that is the page's own.
5. Decide the certificate pin (question 3), then build it: a place in the tree for the set's certificate and something that keeps it true after a reset of the set.
6. Show a guard's message on the dashboard (e 1).
7. Add the template leg to the config gate (e 2).
8. Add the remote to the post-deploy battery (e 3).
9. Run the remote's scripts once against a set that is asleep and once against one that is off, and write what each does into the runbook.
10. Text entry: a clear-field helper, and one run with Polish characters.
11. Press and hold for `move` and `scroll`.
12. Narrow what the paired client may do: which permission the input socket needs, and no more.
13. Run the full `nix flake check --no-build --all-systems` once for the change as it stands.
14. Re-run the two `hatv` fail legs on the third wave (only the control was run on it).
15. Write the harness facts of the night into AGENTS.md when the 403 is understood: today they are one observation against a recorded one.
16. Rename nothing: leave the 21:12 report's file name as it is (its body carries the correction), and say so where it is cited.

**Found on the way, queued already**

17. Hydra's three SystemNix jobsets fail every evaluation within a second (queue, `[ready]`).
18. The Sleep tile's two lines read an option no module declares (queue, `[ready]`).

**Found on the way, not this session's**

19. The smoke test's "disk busy" of 97 and 101 % beside devices at 19 % or less: which number does that line read?
20. `llama.cpp Embeddings` 503 after the 17:24 switch.
21. `Hermes - workspace doc`: an `ExecStartPre` that left no journal line.
22. `Service Sanity CPU`: llama-chat at 200 %.
23. Home Assistant's 84 `Task exception was never retrieved` since 22:17:56.
24. The five integrations above whose packages are not in the build (`[decision]`, line 1434).

**The queue itself**

25. Close rows before minting: the queue is 75 rows over its cap at 06:51.
26. Give `deploy-when-quiescent.sh` a wait on the guard's trip window (e 4).
27. Baseline or fix the smoke test's five standing failures (e 5).
28. Trash the rest of `~/.cache/television-browser/` (30 MB, no secrets in it: a public certificate, receipts and scripts that read the token from its file) when the remote is closed.

## g) Three questions this session cannot answer itself

1. **Did the page render for you?** After Home Assistant's restart at 22:17:56 on 2026-12-22 (generation 1081), did `hass.home.lan/tv-browser` show the six sections and their buttons? This session served the page's configuration and never saw it drawn.
2. **The set at night, and the click.** At 01:37 the set was on with Web Browser in front of it. Did the one click of 01:37:28 change anything on its screen? And is the set meant to stay on at night, or should the remote leave it as it finds it?
3. **Two decisions that are the owner's.** (a) The websocket to the set is TLS without certificate verification, and the frame that registers the client carries the pairing key: pin the set's certificate in the client (a fingerprint in the tree, re-pinned by hand after a reset of the set), or leave it as it is? (b) The Sleep tile's two lines in `home-assistant.nix` (2528 and 2529) are another session's: may this session correct them, or do they?

## What this report does not prove

- That the dashboard draws. Its configuration is served; the page was not seen.
- That a move of the dashboard's buttons moves the pointer by the width its label says. The owner's five `move` runs finished; where the pointer stood was not read.
- That the scripts behave against a set that is off, beyond `open`.
- That anything of the third wave runs on the host. It is proven in a worktree only.
- Why the browser harness got a 403 on its second DevTools connection. Three observations, no cause.

## Reads of this pass (2026-12-23, all read-only)

| Read                                                      | Result                                                        |
| --------------------------------------------------------- | ------------------------------------------------------------- |
| `date`, `git rev-parse HEAD`, `git status --short`        | 06:51 CET, `ef4551cf3`, one other session's `flake.lock`      |
| `readlink /run/current-system`, newest `system-N-link`    | generation 1082, `914c491jgnmm15hy4d6v3ymzh436wwni`, anchored |
| `pgrep -fc 'bin/deploy'`                                  | 0, no deploy in flight                                        |
| `systemctl show home-assistant -p ExecMainStartTimestamp` | 22:17:56 on 2026-12-22                                        |
| `journalctl -u home-assistant --since '2026-12-22 22:17'` | 5820 lines, 177 `ERROR`                                       |
| `systemctl --user list-units --all 'tvb-*'`               | none                                                          |
| `git worktree list`                                       | no worktree of this session                                   |
| `du -sh ~/.cache/television-browser`                      | 30 MB                                                         |

## Harvest record

| Follow-up                                               | Where it went                                                                                                                                                                                                                |
| ------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| §f1 (see the dashboard drawn)                           | new library row `[watch]`, `docs/todo/services.md`                                                                                                                                                                           |
| §f2 (deploy the third wave and read the scroll refusal) | new library row `[blocked:deploy]`, `docs/todo/services.md`                                                                                                                                                                  |
| §f3, §f4 (pointer series, page log)                     | the existing `[blocked:user]` row, `docs/todo/services.md` line 1500                                                                                                                                                         |
| §f5 (certificate pin)                                   | the existing `[decision]` row, line 1501                                                                                                                                                                                     |
| §f17, §f18                                              | the two `[ready]` rows in queue and library                                                                                                                                                                                  |
| §f6 to §f16                                             | deliberately not harvested: each is an improvement of a feature that works, written here for the owner to choose from; the queue is over its cap                                                                             |
| §f19 to §f24                                            | deliberately not harvested by this session: they belong to other domains and their owners' rows were not searched for (the owner asked for no research beyond this session's work); f 24 has a row (`[decision]`, line 1434) |
| §f25 to §f27                                            | deliberately not harvested: pipeline work, named here for the pipeline library's owner                                                                                                                                       |
