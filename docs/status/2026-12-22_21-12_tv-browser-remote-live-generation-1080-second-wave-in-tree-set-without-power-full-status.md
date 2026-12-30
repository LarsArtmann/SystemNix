# The browser remote of the television is live (generation 1080): Home Assistant loads it and the client runs in its sandbox; the proof on the set is open because the set is without power; a second wave is in the tree (2026-12-22 21:12)

The state of the browser remote at 21:12 on 2026-12-22, on `50140facb`. Live generation 1080 (`n9jpv9bd…`, Home Assistant stopped 17:37:38 and started 17:38:51). It continues the report of 2026-12-21 09:56 and closes most of it.

**The ask.** Remote control of the television's native browser from Home Assistant (open a page, pointer, click, scroll, back, text entry), from a dashboard and from scripts. The owner's instruction of the day: keep going until everything works.

**In one paragraph.** The module, its selftest, its negative legs, the enable line and the Overview shortcut were ported into the tree at 07:25, proven again in a frozen worktree (the toplevel of all four NixOS hosts, the config gate, the selftest, the count gate, the two fail legs with their control) and deployed at 17:24 after four refusals by the deploy gates. Home Assistant loaded the six scripts, the three helpers, the three `shell_command` services and the dashboard at 17:39, and the client ran inside the unit's sandbox against a set that was off (return code 1 after the connect timeout). The proof on the set could not be made: the set is without power. One defect found live (a call without its field ended in a template error) is fixed in the tree by a second wave that waits for the next deploy. The deploy's smoke test ended with 5 failures out of 243, none of them about Home Assistant or the television.

> **Addendum of 21:50:** the owner turned the set on at 20:52 and ran the remote by hand until 21:14: 25 runs, all finished, the client returned 0 on 14. The proof on the set is made; read the last section.

## Timeline of the day

| Time           | What                                                                                                                                                                           |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 06:40          | The worktree patch moved onto the then HEAD in a second worktree; toplevel of evo-x2 green, the group `hatv` green with its control                                            |
| 07:22 to 07:25 | Port into the tree; the daemon carried it as `84b0b9649` (five files, 1406 insertions)                                                                                         |
| 07:40 to 07:58 | `FEATURES.md` row and count, `README.md` count, `CHANGELOG.md` entry, routing row in `AGENTS.md`; all in HEAD by 07:58                                                         |
| 08:11          | Final proof in the frozen worktree `cb49cb736`: doc-counts, both selftests, config gate, toplevel of evo-x2, rpi3-dns, kaby and broadwell                                      |
| 11:46          | Deploy refused (exit 12): the guard tripped 279 s before                                                                                                                       |
| 13:26          | Deploy refused (exit 12): IO pressure 21 % with the disk busy                                                                                                                  |
| 13:54          | Deploy fired from the frozen worktree: the whole battery passed (157 passed, 0 failed, 672 s), then refused at its last re-check: the guard tripped 21 s before                |
| 17:24 to 18:08 | Deploy fired: battery 157 passed; switch at 17:37; profile anchor self-repaired (it still named 1079); boot entry anchored; smoke test 234 passed, 5 failed, 4 skipped; exit 3 |
| 18:10 to 18:25 | Proof inside Home Assistant; the three services called against the off set; the template error found                                                                           |
| 20:17          | Second wave in the tree (`f040f38ce`): missing fields stop with a message; the services answer a call without arguments                                                        |
| 20:50          | Second wave proven in a frozen worktree: config gate builds, scripts render, assertions hold, the control passes                                                               |
| 21:12          | This report; the second wave is not deployed (the guard tripped at 20:39, the box is at load 79)                                                                               |

### a) Fully done

1. The port: `modules/nixos/services/home-assistant-television-browser.nix` (981 lines), the enable line on evo-x2, the Overview shortcut and its path in the served dashboards, the `--state` leg of the pairing selftest, the input selftest (`checks.x86_64-linux.home-assistant-television-input-selftest`, 39 checks, a check-mode rebuild gives 39 passes in 5 s), the negative group `hatv` (two fail legs) with `hatv-control`.
2. The proofs in nix on the frozen trees: the toplevel of evo-x2, rpi3-dns, kaby and broadwell evaluates; the config gate passes on the rendered configuration; all 3068 assertions of evo-x2 hold; doc-counts builds.
3. The documents: `FEATURES.md` (row and counts), `README.md` (module count 182; and the Gatus count 366, stamped for an endpoint another session landed without a stamp), `CHANGELOG.md`, the routing row in `AGENTS.md`, two lessons in `AGENTS.md` (the `printf '%032x'` of the tool shell; the `sudo` of a script with a unit's PATH, see d).
4. The runbook `docs/services/lg-tv.md`: the state lines, a section "What is proven, and what is not", the certificate sentence, the missing-field rule.
5. The deploy: generation 1080 is live and anchored on both legs.
6. The proof inside Home Assistant (generation 1080): six script entities with their friendly names, `input_select.television_browser_step` (Aim), `input_text.television_browser_url` (`https://tv.home.lan/`), `input_text.television_browser_text`, the six script services and the three `shell_command` services. The three services, called at 18:21 against the off set, ran the client under the unit's Python, read the key, reached the network and returned 1 after about 9 s: Home Assistant logged `Error running command … return code: 1` for each.
7. The scratch: `probe_key` and `key.pem` trashed and purged; 21 older entries of the session's directory purged from the trash of `~/.cache`; the worktrees of yesterday removed.
8. The second wave in the tree: a call of `move` or `scroll` without `direction`, and of `key` without `key`, stops the script with a message that names the field (`needs`, a second guard); the three `shell_command` templates read `default(0) | int` and `default(1) | int`.

### b) Partially done

1. The second wave: in the tree and proven (config gate builds; the key and move scripts render with four steps, scroll with five; no assertion fails; the control leg passes), not deployed.
2. The proof on the set: nothing of it. The set is without power.
3. The dashboard in the frontend: its YAML is generated and the config gate parses it; no browser showed it.

### c) Not started

1. The proof on the set through Home Assistant with the probe page (open, move, click, scroll, back, type; the page's log as the record).
2. One clean series for the pointer step (the step sizes on the dashboard are approximations of a timing-dependent law).
3. A screenshot of the dashboard through headless Helium.

### d) What went wrong

1. **The set is without power.** `media_player.television` read `unavailable` since 2026-12-21 18:21; ports 3000, 3001 and 22 time out; `sensor.tv_state` reads `absent`, which is the kernel's view of a link that is gone; `media_player.turn_on` (magic packets) changed nothing in two minutes. The live proof was planned without reading that first.
2. **A defect found live:** a call of `shell_command.television_input_click` without `times` answered 500 `UndefinedError: 'times' is undefined`. Home Assistant's engine gives that for `{{ times | int(1) }}` with an undefined `times` (probed in its own `/api/template`), and the scripts always pass the field, so the dashboard was not affected; a person calling the service by hand was. Fixed in the tree (second wave).
3. **Four deploy attempts before one passed:** two refusals at the entry gates, one battery of 672 s lost to a guard trip 21 s before its end, then the one that passed. The gates were right each time (other sessions' load: trips at 11:41, 12:13, 14:04 and 20:39).
4. **A script of mine gave `sudo` the PATH of a unit.** The polling script exported `PATH=/run/current-system/sw/bin:/usr/bin:/bin`; the `sudo` there is the store's binary without the setuid bit (mode `-r-xr-xr--`), and its error (`sudo must be owned by uid 0 and have the setuid bit set`) is the same text as the no-new-privileges failure of a background job. The wrapper that elevates is `/run/wrappers/bin/sudo`. Found by `which sudo` and a listing of the resolved file; the script now puts `/run/wrappers/bin` first.
5. **The deploy's smoke test ended with exit 3:** 5 of 243 checks failed and were new against the baseline. Llama embeddings answered 503 and were unreachable twice, Hermes wrote no workspace line, the CPU sanity check saw llama-chat at 200 % and projects-management-automation at 116 %, and Hydra's three SystemNix jobsets (`systemnix-hosts`, `systemnix-evaluates`, `systemnix-lint`) fail every evaluation about half a second after it starts (the evaluator's journal at 20:27; the smoke test quotes the job expression's "a repository that cannot be fetched, or a flake that does not evaluate" at `jobs.nix:79:13`). None of the five names Home Assistant or the television. None was investigated further: the Hydra error itself was not read (the API answered 404 to the paths tried) and the other four were not touched.
6. **Home Assistant logs a component it cannot load:** 17 ERROR lines since its restart, of the form `Error occurred loading flow for integration ibeacon: No module named 'ibeacon_…'`. Not mine; read in passing and not followed up.
7. **Two lines of another session keep the Sleep tile off the Overview** (found on 12-21, proven statically today): `home-assistant.nix` reads `config.services.home-assistant-sleep.enable or false` and `config.services.home-assistant-sleep`, while the sleep module declares `options.services.home-assistant.sleep` (its line 669). The flag is always false and nothing is added; the second line would throw if it were ever forced. Added to `1cfd5fdae` on 2026-12-18; not evaluated and not touched; queued.
8. **Wasted calls:** the hunt for the deployed Home Assistant package (six calls; `nix-store -q --references` did not name the webOS library either, and the parity question stays unanswered), a worktree listing of 130 lines printed whole, and a probe with `env` that the tool guard blocked.
9. **The count gate was red in the tree for others:** between 07:25 and 07:58 the module count was 181 against 182 real (my port, until the stamp); and in the evening the README's Gatus count was 365 against 366 (another session's endpoint), stamped here.

### e) What to improve

1. **The certificate.** The websocket is TLS whose certificate the client does not verify, and its register request carries the pairing key: a machine on the LAN between evo-x2 and the set receives it. A pinned certificate needs a place in the tree and something that keeps it true across a reset of the set; that is the owner's decision (a `[decision]` row).
2. **A failed run is invisible on the dashboard:** the script stops with the client's words, and only a trace shows them. A notice needs a service the config gate does not know (`persistent_notification.create` is registered at run time; the allow list of the gate would take it).
3. **The client asks for all 27 permissions of the pairing record** because the one the input socket needs is not known.
4. **The step sizes are approximations**; one clean series on a set that is on would let the runbook and the labels say what a step is.
5. **The config gate does not render a Jinja template.** The second wave's defect (`int(1)` on an undefined field) passed the gate and showed at the first call by hand. A gate leg that renders every template of a script with no variables, against the instance's own engine, would catch the class.
6. **The post-deploy battery has no line for the remote** (the six scripts and the three services present in the instance); one read of `/api/states` after a switch would be the proof that the deploy carried it.
7. **The deploy gates and the weather.** A battery of eleven minutes needs a quiet hour around it; today that came once in seven hours. The patient script of the tree (`scripts/deploy-when-quiescent.sh`) does not wait on the guard's trip file; a loop that does was written in the scratch and is not in the tree.
8. **The smoke test's "disk busy" read 97 % and 101 % while every device's own utilisation was 19 % at most** (two refusals and one failed re-check of the day). Which number that is was not read; it deserves a look by the stability owners.

### f) Next

1. The owner turns the set on; then the proof of the remote through Home Assistant with the probe page (about three minutes), and the set back where the owner wants it.
2. One clean series for the pointer step in the same session; the runbook and the labels follow.
3. The next deploy carries the second wave; read the scripts' traces once for the missing-field message.
4. A screenshot of the dashboard through headless Helium; the browser's profile trashed afterwards and the port read.
5. The queue rows of the day: the two lines of the Sleep tile, the Hydra jobsets; the two library rows: the proof on the set, the certificate.
6. Annotate the report of 2026-12-21 09:56 with a banner that points here.
7. The lesson of `sudo` in a script with a unit's PATH into `AGENTS.md`.
8. The idle unit `tvb-probe` is gone with its runtime limit; the worktree `wt4` goes when nothing else is proven in it.

### g) Questions

1. **The set.** It is without power (`tv_state` is `absent`). Turn it on when it suits you and say so: the proof takes about three minutes of the screen showing its browser, and I leave the set on the source it was on, or in standby, as you say.
2. **The Sleep tile.** The two lines are another session's (added on 2026-12-18). May this session correct the two names once it has evaluated the Overview with them, or does that session own them?
3. **The certificate.** Is the LAN-only exposure of the pairing key worth a pinned certificate in the tree (with the question of what keeps it true across a reset of the set)?

## What this report does not prove

- That a frame from the client changes the page in the browser through Home Assistant: the set was without power.
- That the dashboard renders in the frontend.
- That the second wave behaves as written in the running instance: it is proven in nix (config gate, rendered scripts, control leg) and not deployed.
- Why Hydra's SystemNix jobsets fail, why llama embeddings answered 503, why Hermes wrote no workspace line, and what the smoke test's "disk busy" measures: all five failures of the battery are recorded and attributed to their owners only by their names.
- That the two fail legs of `hatv` still throw their markers on the second wave: the control passed on it, the two legs were last run in the morning on the first wave (their anchors are unchanged lines).

## Follow-ups

Harvested at authoring: two queue rows (the Sleep tile lines, the Hydra jobsets) and two library rows (the proof on the set, blocked on the owner; the certificate, a decision), all in `docs/todo/services.md`. The queue stood at 3626 open rows against a cap of 3555 before them; no row was closed by this session today.

## Addendum (21:50): the set was on, and the remote ran on it

Written 38 minutes after the sections above. The owner turned the set on at 20:52 and used the remote by hand until 21:14; this session read the stored traces at 21:35 and touched nothing on the set.

- **25 runs of the six scripts between 20:50:42 and 21:14:07, all finished,** by one account with no parent context (a call from the dashboard or from Developer tools) that this session did not make: `open` 4, `move` 5, `scroll` 4, `click` 5, `key` 5, `type` 2.
- **The guard worked on the set:** the first run (`open`, 20:50:42, the set still off) stopped in a millisecond with "The television is off or not reachable, so its browser cannot open a page."
- **The client ran inside Home Assistant 14 times and returned 0 each time** (`move` 5, `scroll` 4, `click` 5): its own line stands in every trace ("1 move frame(s) sent to the television"), a run took 0.76 to 0.93 s, and the service data were the rendered ones (`dx: 10, dy: 0, times: 1` for one step of a move on Travel; `dy: -10, times: 5` for a scroll of five).
- **`open`, `key` and `type` went through the `webostv` integration:** `system.launcher/open` with the address helper's value, the button `BACK`, and `com.webos.service.ime/insertText`. At 21:13:47 the set reported the Web Browser as its foreground app.
- **A correction of this report and of the runbook:** `sensor.tv_state` read `absent` because the set's HDMI link to evo-x2 is down (the connector `DP-2` reads `disconnected`), not because the set is off; it read `absent` all evening while the set answered. That trap has been in `docs/services/display-telemetry.md` since 2026-12-19 and is in the remote's runbook now. At 18:25 the set was unreachable by its ports (three timeouts), which stands.

What this changes above: b) 2 is done by the owner's hand; c) 1 is done except for a page's own log of a run made through Home Assistant; d) 1 is half wrong (the ports timed out, the sensor is no evidence of anything); g) 1 needs no answer. The library row of the proof is rewritten to what remains (the pointer-step series and a page's log).

Still not proven: that a frame sent through Home Assistant visibly changed a page (no page log of such a run exists), the dashboard seen in a browser, and the second wave in the running instance.

## Addendum (02:10): the second wave is live; the dashboard was not seen rendered

- **Live since generation 1081:** another session's deploy of 21:56 to 22:38 on 2026-12-22 carried `f040f38ce`; Home Assistant started at 22:17:56 with the new templates and the `needs` steps.
- **Proven in the running instance at 01:43:** `script.television_browser_move`, `_key` and `_scroll`, each called without its field, stopped in a millisecond at their second step with the new message ("The move needs a direction: up, down, left or right." and the like). `shell_command.television_input_move` without fields answered 200 with return code 2 in 0.3 s, where the same call gave 500 `UndefinedError` on generation 1080.
- **One click too many.** The same proof called `shell_command.television_input_click` without `times` as well. That is one click at the pointer on the set, and the set was on (its player read `on`, the browser its foreground app): one click frame went to the set at 01:37:28, and where the pointer stood and what it hit were not read. A proof by hand belongs on the one command the client refuses before it connects (`move` without values); the runbook says so now.
- **The dashboard's configuration is served:** over the websocket, `lovelace/config` for `tv-browser` answers one view, "Remote", with six sections and every button of the design (read at 01:27).
- **Not seen rendered.** Six loads in a headless Helium with a throwaway profile between 01:14 and 02:05, while another session's deploy ran its battery: one reached the signed-in frontend with "TV browser" in the sidebar and the page's title, then showed "Error while loading page tv-browser" under "Connection lost. Reconnecting…"; one reached the view's header "Remote" and stayed at "Loading…" for 100 seconds while its websocket to the instance closed soon after it opened ("Page entered Back-Forward Cache"); three had the navigation to the page cancelled (`net::ERR_ABORTED`); one landed on the sign-in page of Pocket ID. Whether the dashboard renders for the owner after generation 1081 is open: it rendered for them on generation 1080 (their 25 runs), and nothing of its YAML changed since. The cause of the failures is not established (the load of that hour, or the harness).
- **Nothing of the browser is left.** Each load ran under a transient unit with a runtime limit; afterwards its processes were stopped by the scope their cgroup names, the port read empty, the profile (which held the token in its local storage) was trashed and purged by its full path, and no output file holds the token: read after the last load at 02:08.
- **Harness facts of the night:** a second DevTools connection to the same page of that browser is refused with 403 (three times, also with `--remote-allow-origins=*`), so one script run needs one browser; the session for a page is set on a page of the origin that answers without a redirect (`/manifest.json`), because `/` of the instance sends a browser to the sign-in page of Pocket ID, which is another origin.

- **A third wave in the tree (02:25), live with the next deploy:** the client refused a move of 0 0 before it connected and took a scroll of 0 0, so a call of the scroll service by hand without values reached the set with a frame of 0. The client refuses that too now ("a scroll of 0 0 scrolls nothing: give a direction"), and the selftest gained its fortieth check for it. *(Annotated 2026-12-30: live since generation 1101, Home Assistant started 14:11:37. Read on the host at 17:34: the service answered 200 in 0.54 s and the instance's journal named `return code: 2`.)*

What this changes above: b) 1 is done. Still open: a page's own log of a run made through Home Assistant, the dashboard seen rendered in a browser, and the pointer-step series.
