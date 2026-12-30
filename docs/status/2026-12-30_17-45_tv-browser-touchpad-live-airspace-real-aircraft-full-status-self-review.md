# TV browser: the dashboard opens on a touchpad, and Airspace shows real aircraft; both live since generation 1101 — full status a to g + self-review

**Report time:** 2026-12-30 17:55 CET · **HEAD at write:** `ca1cec5cd` · **Host:** evo-x2 · **Live generation:** `jwbj6nxq7lw92sy7hzqf9c572ascwwmh-nixos-system-evo-x2-27.05.20261228.c4761e9` (`system-1101`, revision `434a65009`; Home Assistant started 2026-12-30 14:11:37)

The owner's two asks of 2026-12-29: make `hass.home.lan/tv-browser/0` better (an existing plugin, if there is one), and explain why `hass.home.lan/airspace-3d/0` loaded nothing (then: "it's just DEMO BS", fixed live that night).

## Scope

**Verified at report time (commands/artifacts):**

- `readlink /run/current-system` and `/nix/var/nix/profiles/system-1101-link/sw/bin/nixos-version --json` → the running system is generation 1101, revision `434a65009`; the profile link is the newest `system-N-link`.
- The deploy log `/var/log/systemnix-deploys/2026-12-30_14-02-13.log` (another session's deploy, `deploy exited code=3 at 15:26:11 after 5038s`): lines 1360 to 1370 are §32 Home Assistant dashboards with 9 PASS (five dashboards linked, the Airspace card's link, resource and file, `sensor.flightradar24_current_in_area - 5 aircraft in the area`); the 6 FAIL of its summary are the standing ones (llama.cpp embeddings and reranker unreachable, the polkit agent, the service sanity line), none of Home Assistant; the activation ended with exit 4 on `inboxclean-sync`, `post-crash-calm-gate` and `service-health-check`, and `✓ Boot-entry anchored` stands at line 919.
- `journalctl -u home-assistant.service --since "2026-12-30 14:00"` → `Started Home Assistant.` at 14:11:37; the pre-start printed `dashboard resources applied from Nix`.
- A plain HTTP read of `http://127.0.0.1:8117/webos_pointer/webos-touchpad.js` → 200, `text/javascript`, 161,447 bytes; `/local/community/airspace-3d-card/airspace-3d-card.js` → 200, 658,394 bytes.
- `python3 ha.py get /api/states/media_player.television` → `unavailable` since 14:17 (the set in standby; `source_list` empty).
- Screenshots of the live instance through the headless Helium of this host (a throwaway profile, the token set over the DevTools socket, the browser stopped and the profile trashed after the run): `~/.cache/ha-remote/live3-tv-browser.jpg` (1440 by 900, 19 cards, 0 error cards), `live3-tv-browser-mobile.jpg` (430 by 932), `live3-airspace.jpg` (`5 AIRCRAFT · 0 WITHIN 5 KM · HOME 0 FT · LIVE · HOME ASSISTANT`, terrain drawn, one aircraft labelled 10.7 km SE).
- `shell_command.television_input_scroll` without fields → 200 in 0.54 s at 17:34:32; the instance's journal: `Error running command: … scroll …, return code: 2`.
- `nix eval --raw '.#checks.x86_64-linux.post-deploy-home-assistant-dashboards-selftest.outPath'` in the shared tree at 17:55 → rc 0 (the tree evaluates again; see d).
- In a worktree at `e39ef2a00` (the last commit before another session's flake change): `nix build --no-link -L .#checks.x86_64-linux.post-deploy-home-assistant-dashboards-selftest` → `post-deploy home-assistant-dashboards selftest: 25 checks passed`, rc 0; `.#checks.x86_64-linux.home-assistant-television-input-selftest` → rc 0.
- Earlier the same day, in the tree at `e39ef2a00` or before: the config gate (`/nix/store/5sk33przirqg5vyg5kf6kbvh4zg4rjpp-home-assistant-config-check`, `"failures": []`, the card `webos-touchpad` named from the built package), the toplevel of evo-x2 (`…-nixos-system-evo-x2-27.05.20261228.c4761e9.drv`, rc 0), the negative legs `hatv/needs-pairing`, `hatv/unknown-dashboard-entity`, `hatv/unregistered-card`, `hatv/conditional-one-object`, `hadashlink/orphan-dashboard` all PASS after both controls (`hatv-control`, `hadashlink-control`) passed (`~/.cache/ha-remote/neg/controls.log`, `neg/hatv-rerun.log`), shellcheck at warning severity on the two scripts rc 0.
- The scratch proof (a scratch instance of the deployed package with the component and the rendered dashboard, driven by `drive.py` under `~/.cache/ha-remote/scratch/`, tag `164637`): `=== touchpad scratch proof: 67 passed, 1 failed, of 68 ===`; the one FAIL is the driver's own check (`"Left"` where the page says `LEFT`), the page's text shows every arrow.

**Not verified / not done (and why):**

- **The pad on the set.** The set stood in standby the whole day (`media_player.television` `unavailable` since 14:17) and the owner's rule is not to wake it at night. Proven instead: the card's frames on the websocket of a scratch instance, and the live page drawn.
- **The two pages in the owner's own browser.** The headless browser of this host signed in with a session of the live instance stands in.
- **The deploy was not this session's.** Another session's deploy of 14:02 carried the tree with this work; no deploy was started here (the entry gates were red most of the day).

## a) FULLY DONE

1. **Airspace, the cause.** The dashboard was declared, its card linked, its resource registered and its entry made, but no step linked `airspace.yaml` into the config directory: each module linked its own dashboard and the Airspace module did not. Home Assistant answers `lovelace/config` with `config_not_found`, and the card then says the sensor is not found and draws its demo traffic.
2. **Airspace, live.** The file was linked by hand on 2026-12-30 at 00:5x (the tree's link step has made the link since generation 1101, read by §32 as `a link to the rendered file`). The Flightradar24 entry was made at 00:49 through the config-flow API with the owner's token (radius 25000 m, scan interval 20 s; source `user` in the instance's store). The sensor reads the aircraft every 20 s (4 to 6 in the day's readings); the page shows real aircraft over real terrain (`live3-airspace.jpg`). The coordinates are in no file of the repository.
3. **The tree, Airspace.** `home-assistant.nix`: `yamlDashboards` and `dashboardLinkCommands` link every dashboard in YAML mode in the unit's `preStart` (a real file at the link's path is the owner's, and a WARN in the battery); an assertion fails the eval when such a dashboard names a file nothing renders; the three per-module link lines are gone. §32 of the post-deploy battery (`scripts/lib/home-assistant-dashboards-probe.sh`, `--section-32-only`) reads every link, the card's link, resource and file and the aircraft sensor; 25 fixture checks in `scripts/test-post-deploy-home-assistant-dashboards.sh` (`post-deploy-home-assistant-dashboards-selftest`); the negative leg `hadashlink/orphan-dashboard` with its control.
4. **TV browser, the plugin.** `webos_pointer` 1.5.0 of vandalon/ha-lg-webos-remote (`pkgs/home-assistant-webos-pointer.nix`, tag and hash pinned) is built as a Home Assistant component and linked among the custom components while `services.home-assistant.television-browser.enable` is on. Its card `custom:webos-touchpad` is the view "Remote" of the dashboard: the app tiles from the module's `source_order` (Web Browser, Chromium Browser, Home Dashboard, YouTube, Netflix, HDMI 1, HDMI 2), the volume row, the pad with its pointer and arrows switch, power, back, home and play, no channel keys, no live TV, no keypad. The component's side channel (its own `wss` listener on port 8124) starts only when Home Assistant serves TLS itself, which it does not: off in the component's YAML block, and the card never looks for it. The first dashboard is the second view "Arrows". The six scripts, the helpers and the one-shot client stay (the card types nothing and scrolls by no gesture).
5. **The tree, TV browser.** `services.home-assistant.customCards` registers a `custom:` card type with the file that defines it, and the config gate fails the build on a type no file defines (checked from the built package); two assertions refuse a dashboard entity the module does not define and a conditional card that carries its conditions as one object (the shape that drew an empty notice while the set was on); the legs `hatv/unregistered-card`, `hatv/unknown-dashboard-entity`, `hatv/conditional-one-object` with their control.
6. **The third wave of the client is live**, and its refusal was read on the host (the scroll command without fields, Scope).
7. **Docs.** `docs/services/lg-tv.md` "The browser remote" (the touchpad, the dashboard, the live read, what is open, the files, two entries of "when something does not move"); `docs/services/home-assistant.md` ("One step links every dashboard in YAML mode", the Airspace lines and the probe table); `docs/DOMAIN_LANGUAGE.md` (Touchpad, Pad mode, Side channel, Dashboard link; the Airspace entry as owner state); `FEATURES.md` (the Home Assistant row); `CHANGELOG.md`; the 2026-12-22 21:12 report annotated; four rows of `docs/todo/services.md` closed (the battery section, the Flightradar24 entry, the third wave, the page seen drawn) and the pointer-step row rewritten for the pad; the queue row of the battery section closed.

## b) PARTIALLY DONE

- **The touchpad on the set.** Proven on a scratch instance (the entry imported and loaded with the side channel off; six services; the refusals in words; the page at phone and desktop sizes with the pad and its tiles; eight `webos_pointer/move` frames of 268 and 119 in sum for one drag of 72 by 32 px, one `webos_pointer/click` for one tap; no refused command) and drawn on the live page. Not read: a pointer moving on the set's screen, and the step per pixel on this set.
- **The page while the set is off.** The live page shows the notice, the two HDMI tiles, no app tile (the player's list is empty) and arrows on the pad: the card reads the player's state and shows the pointer only while the player is on. Each load of the page leaves one warning line in the instance's journal (`Referenced entities media_player.television are missing or not currently available`; two lines at the two loads of 17:20:24 and 17:20:41), most likely the card's read of the set's channels at its load: which of its calls it is was not read.

## c) NOT STARTED

- **Stage 2, on purpose:** moving Aim and Travel of the Arrows view onto `webos_pointer.move` and retiring the client's move path. The component scales a drag by its own pointer speed, and that step is not measured on the set; the client's path is proven there (the owner's 25 runs of 2026-12-22). It follows the pointer-step series.

## d) TOTALLY FUCKED UP!

- **The Airspace page was called live for seven days while it was empty.** Generation 1080 (2026-12-22) to 2026-12-29: the claim rested on the module's files and a store entry, never on a drawn page, and the close-out of 2026-12-23 kept it. A dashboard is live when its page has been seen drawn.
- **The proof drivers left browsers running.** Three runs of the scratch driver (16:27, 16:34, 16:36) each left their second headless browser alive with its profile under `/run/user/1000/`, because the driver's cleanup flag was set once per run and not once per browser; found by `systemctl --user list-units` at 16:40 after a third start failed on the unit's name, the four units stopped, the profiles trashed at 16:44, the flag reset per browser, and the next run's own read lists no unit, no process and no profile. The profiles held tokens of scratch instances that were already stopped.
- **A "not deployed" would have been wrong at the close-out.** The plan at 16:55 was a deploy of this session; the tree had been live since 14:11 through another session's deploy. The re-pin (`readlink /run/current-system`, `nixos-version --json`, the deploy log) came before any sentence about it.
- **Not this session's, and it cost an hour of gates:** between 16:06 and about 17:40 the shared tree did not evaluate its checks (`function 'outputs' called with unexpected argument 'home-manager'` at `github:LarsArtmann/emeet-pixyd/…`, an input another session added); the selftests were built in a worktree at `e39ef2a00` instead, and the tree evaluated again at 17:55.

## e) WHAT WE SHOULD IMPROVE! / What I could have done better / What I could still improve

- A page claim needs a picture of the page. The battery now reads the link, the resource and the sensor; what it cannot read is that the card drew. One screenshot per dashboard after a deploy that touched it, from the driver that exists.
- The scratch proof took a minute per run and found in its first run what no eval had said: the tiles carry their names as titles, the pointer stands only while the player is on. A new card gets a scratch run before its first deploy, not after.
- A driver that starts a browser per shot cleans up per shot, and its last line lists what it left (units, processes, profiles). That read is now part of both drivers of this work.
- Two checks of the proof driver were wrong twice before they were right (the tiles' text, the case of the arrows' names): a check is written from what the page says, read once before the check exists.

## f) Up to 50 things we should get done next

1. **[blocked:user] The pointer-step series on the set** (the pad's drag and the arrows, each read from the probe page's log): the rewritten row "Browser remote: take one clean pointer-step series on the set, and a page's log of a run made through Home Assistant" in `docs/todo/services.md` (it was in the library before; not new).
2. **[decision] Pin the television's certificate in the input client**: the row "Browser remote: pin the television's certificate in the input client" stands (not new).
3. **Stage 2 (Aim and Travel onto `webos_pointer.move`)**: deliberately not harvested as its own row, because it is the second half of row 1 and waits on the same read.
4. **[watch] The one warning line per page load while the set is off**: deliberately not harvested as its own row: it ends with the set on, and row 1 reads the call when it does.
5. **The Airspace page in the owner's own browser**: no row; the page is live and the owner looks at it.
6. **[blocked:deploy] The touchpad card's height rule** (added at 18:25, after the first writing of this report: the pad filled a third of a desktop column): one row in `docs/todo/services.md`, "TV browser: deploy the touchpad card's height rule and read the pad's size on the live page"; proven on a scratch instance at three sizes (91 checks), the config gate and the toplevel green.

## g) Questions I cannot figure out myself (up to 3)

1. **Owner:** with the set on, is the pad what you want on the first view for good, so that the Arrows view can go once the pad has moved the pointer once, or should the arrows stay beside it?
2. **Owner:** the app tiles are the seven the module names (Web Browser, Chromium Browser, Home Dashboard, YouTube, Netflix, HDMI 1, HDMI 2). The set lists more apps; which of them belong on the pad?

## Self-review

| Claim                                       | Evidence                                                                                                                                                                                                                           |
| ------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| The Airspace page shows real aircraft, live | `live3-airspace.jpg` of 17:23 (`5 AIRCRAFT · LIVE · HOME ASSISTANT`); §32 of the 14:02 deploy log: `sensor.flightradar24_current_in_area - 5 aircraft in the area`; the sensor's entry `01MB23BDKAN1AF37FE63T0AHTK`, source `user` |
| The cause was the missing link              | `lovelace/config` answered `config_not_found` before the link and the dashboard after it (read that night); §32 reads `airspace.yaml in the state directory is a link to the rendered file` since generation 1101                  |
| The touchpad is live                        | `/webos_pointer/webos-touchpad.js` 200 (161,447 bytes) on the live port; the card drawn in `live3-tv-browser.jpg` and `live3-tv-browser-mobile.jpg`, 19 cards, 0 error cards                                                       |
| The card sends the right frames             | the scratch proof's websocket log: eight `webos_pointer/move` (dx 268, dy 119 in sum) and one `webos_pointer/click`                                                                                                                |
| The third wave is live                      | the service's 200 in 0.54 s and the journal's `return code: 2` at 17:34:32                                                                                                                                                         |
| What is not proven                          | the pointer on the set's screen; the step per pixel on this set; the owner's browser; which call of the card leaves the warning line                                                                                               |

Read first, before anything else is built on this: the pad on the set, once it is on.
