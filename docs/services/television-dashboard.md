# Television Dashboard (the screen of the owner's television)

**Module:** `modules/nixos/services/television-dashboard.nix` (`services.television-dashboard`, enabled in `platforms/nixos/system/configuration.nix`)
**Package:** `pkgs/television-dashboard/` (Go, standard library only, built by `pkgs/television-dashboard.nix`, exported as `.#television-dashboard`)
**Listen:** `127.0.0.1:8125` (`lib/ports.nix` `television-dashboard`, option `services.television-dashboard.port`)
**Site:** `https://tv.<domain>`, a plain Caddy site that answers the LAN only (registry entry `television-dashboard`)
**Test:** `tests/test-television-dashboard.nix` (`checks.x86_64-linux.television-dashboard`)
**Agents:** the last of the ledger is the block about the AI agents (`services.television-dashboard.ai`): the live table of the AI meter (`127.0.0.1:8108`, the [ai-meter.md](ai-meter.md) runbook) counts the agents in flight, the quota board (`127.0.0.1:8791`, the [quotaboard.md](quotaboard.md) runbook) answers the quota windows

## What it is and why

The television on the desk is to show one screen while it is not playing anything: the time, the weather at home, what Home Assistant knows about the desk, the displays and the owner, and a few buttons (the monitor's power, sleep and wake-up, a text that is spoken on the speaker, the volume of the television). A remote cannot scroll and nobody signs in on a television, so the screen is one page that never scrolls, with no login: it is served by evo-x2 and allowed from the LAN only.

The owner ruled on 2026-12-19 that the screen is own software in this tree ("it's my TV, so it should be my software"), not a Home Assistant dashboard: Home Assistant's dashboards are built for a signed-in browser, and the page here has three jobs Home Assistant does not do for a television (a layout rendered from Nix, a screen that holds its last picture with a line saying so when Home Assistant is silent, and buttons that reach only what the layout lists).

The decision on the gateway: the dashboard language is English (the owner answered the three open questions of the 12:10 report only with "go"; the decisions were taken as delegated).

## How it works

- **The service decides nothing.** Every reading and every button is one line of the layout, `services.television-dashboard.layout`, rendered to JSON and checked by the service's own `-check-config` in the build (a layout the screen cannot show fails the build of the host, not the unit at start).
- **It asks, it is not asked.** Every `pollSeconds` (2) it asks Home Assistant for the states of the layout's entities and every `weatherEveryMinutes` (15) the forecast service (Open-Meteo) for the weather at home; it makes one picture of that and sends it to every open page over one server-sent event stream (`GET /events`).
- **The last good picture stays.** A reading Home Assistant does not have is shown as a dash (`—`); when Home Assistant itself stops answering the screen keeps its last picture and the status line says so (`/readyz` answers 503 then).
- **The token never reaches the page.** The unit gets Home Assistant's long-lived token of the owner (`~/.config/home-assistant/api-token`, the Home Assistant runbook) through `LoadCredential`, reads it for every request from `%d/token`, and sends nothing of it to the browser.
- **The block about the AI agents reads two planes more.** At every poll it asks the live table of the AI meter (`ai.meter`, `http://127.0.0.1:8108/live.json`) and every `ai.quotasEverySeconds` (30) the quota board (`ai.board`, `http://127.0.0.1:8791/api/quotas`), each in a request of its own beside the round: one that hangs holds no figure of home back (each has the `timeoutSeconds` budget). A call counts as an agent when its client is one of `ai.agents`. A plane that does not answer costs the block a line under the screen and nothing else: the last figures stay, and `/readyz` answers `ok` as before (readiness is Home Assistant's).

## Routes

| Route                | Who calls it                 | What it does                                                                                                                 |
| -------------------- | ---------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| `GET /`              | the page                     | The page (HTML; its stylesheet and its script are served under `/static/`).                                                  |
| `GET /page-version`  | the page                     | The version of the page's files: an open page asks for it when its stream comes back, and loads itself again after a deploy. |
| `GET /api/snapshot`  | scripts, checks              | The current picture as JSON: time, weather, readings, problems.                                                              |
| `GET /events`        | the page                     | The picture, then every new one (server-sent events, event name `snapshot`).                                                 |
| `POST /api/toggle`   | the page's buttons           | `{"entity": "…"}` for a toggle of the layout.                                                                                |
| `POST /api/script`   | the page's buttons           | `{"entity": "…"}` for a script of the layout.                                                                                |
| `POST /api/announce` | the page's text field        | `{"message": "…"}` (1 to 500 characters) through the layout's `announce.script`.                                             |
| `POST /api/media`    | the page's media buttons     | `{"action": "volume_up"}` and the like, for the layout's `mediaPlayer`.                                                      |
| `GET /healthz`       | checks                       | Always `ok`.                                                                                                                 |
| `GET /readyz`        | Gatus "Television Dashboard" | `ok` while Home Assistant answered the last request, else 503 with the reason.                                               |
| `GET /metrics`       | nobody yet                   | `television_dashboard_ready`, `_snapshot_version`, `_clients`, `_actions_total` (Prometheus text; no scrape job reads it).   |

Every `POST` route answers 403 to a request whose `Origin` is not the site (`-origin`) or that names an entity the layout does not list, and 400 to a body it does not understand. The page sets no cookie and signs nobody in: the LAN-only site of Caddy is the whole gate.

## The command line the unit runs

Measured on evo-x2 (`nix eval --raw .#nixosConfigurations.evo-x2.config.systemd.services.television-dashboard.serviceConfig.ExecStart`, 2026-12-20):

```
/nix/store/…-television-dashboard-0.1.0/bin/television-dashboard \
  -listen 127.0.0.1:8125 \
  -home-assistant http://127.0.0.1:8117 \
  -token-file %d/token \
  -layout /nix/store/…-television-dashboard-layout-checked.json \
  -origin https://tv.home.lan \
  -font-file /nix/store/…-television-dashboard-0.1.0/share/television-dashboard/font.ttf \
  -poll 2s -weather-every 15m -timeout 5s \
  -ai-meter http://127.0.0.1:8108 -quotaboard http://127.0.0.1:8791 -quotas-every 30s
```

The last line is the block about the AI agents, in the tree since 2026-12-25; it is on the unit from the first deploy that carries it (re-measure the line then). The two addresses need no key: both planes answer the loopback of this host (the proxy of the AI meter on 8107 needs one and is not the one read here).

The unit is a dynamic user under the tree's `harden` and `serviceDefaults` (`MemoryMax` 128M, restart always, `OnFailure` the failure toast). It keeps no state: no `StateDirectory`, nothing under `/var/lib`.

## What the screen shows today

The default layout of the module: three groups of readings (The desk: the metered plug's power and what it costs; Screens: the monitor's state, brightness and hours, the television's hours; You: weight, its change in seven days, steps, active calories, sleep state, time in bed, wake-up time), the weather at home, one toggle (the monitor's power), two script buttons (sleep now, wake up now), the text field for announcements and the media buttons for `media_player.television`.

The entity `media_player.television` exists since 2026-12-20 15:59 CET, when the pairing step wrote the television's device id into the config entry (before that the media player was `media_player.unnamed_device`, the row the `webostv` integration makes for an entry without a unique ID). The id of every entity is pinned by `tests/test-television-dashboard.nix` (three groups of 4, 4 and 7 readings). Under the three groups, the last of the ledger, stands the block about the AI agents (the next section).

## The block about the AI agents

The owner asked on 2026-12-24 that the screen shows whether AI agents are running, how many at each provider, and something of their quotas. The block is the last group of the ledger (`services.television-dashboard.ai`, on by default):

| Line of the screen                     | What it says                                                                                                                                                                                   | Where it comes from                                                                                                                              |
| -------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| `AI agents` with `Busy now 7` beside   | How many calls of agents are in flight, lavender while any is. Every call of a client in `ai.agents` (`crush`, `crush-broadwell`) counts, at whichever upstream and routed or not.             | The live table of the AI meter.                                                                                                                  |
| `Z.ai  6 running · 19 waiting`         | One line per provider of `ai.providers`: the agent calls the upstream is answering and the ones still before their slot; `idle` when there are none, lavender while any is.                    | The same table, by upstream.                                                                                                                     |
| `5-hour burst  40 %  resets 14:28`     | One line per quota window the provider names: the percent spent, a thin bar under the line, and what comes first (`runs dry 18:30` while the board projects that, else `resets` or `refills`). | The plan at the quota board that the provider's `quota` names. The colour of figure and bar is the board's judgement (success, warning, danger). |
| `Local brain  quota spent until 18:58` | Instead of the counts, while the meter's gate for the upstream is closed for a spent quota: whatever an agent sends there waits until then.                                                    | The gate of the upstream in the meter's table.                                                                                                   |

**The room of the block.** The ledger holds two columns, and beside the groups of Home Assistant the second has the room of about five lines (measured on 2026-12-25 with a headless browser: at 1920 x 1080 the block takes 237 px next to 403 px for the group "You" and a 32 px gap, in a main row of 687 px; at 1280 x 720 it is 158, 269 and 22 of 456). That is why nothing in the block takes a second line: the count sits beside its name, a provider that spent its quota says so instead of its counts, a window names one moment, and the name of a line never breaks (a figure too long for its line is cut with an ellipsis; the longest, `quota spent until Sun 12:58`, still fits). One window per provider keeps the default on the screen. A fourth provider, a second window or one row more in the group above pushes the block into a third column the screen does not show, and the page then says under the screen: `This screen has more to show than fits on it: its end is cut off.` (the first trap).

**What a window may say.** A window the layout names is found by the quota board's own label. On 2026-12-25 the board reports for Z.ai `5-hour burst` and `MCP tools (monthly)`, for Synthetic.new `Weekly credits` and `Search (hourly)`; a window the board renames is a dash without a bar until the layout follows, and the screen says so (`The plan of Z.ai reports no window "5-hour burst" to the quota board.`). The figure is the board's `usedPercent` with one decimal, cut to 100; the bar is the same number as a line under the row.

**The lines under the screen** (`problems` of `/api/snapshot`), each of the two planes: `The AI meter is not answering; the agents are unknown.`, `The AI meter has not answered since HH:MM; the agents are from HH:MM.`, `Waiting for the first answer of the AI meter.`, `The AI meter lists no upstream "kimi".`; `The quota board is not answering; the quotas are missing.`, `The quota board has not answered since HH:MM; the quotas are from HH:MM.`, `Waiting for the first answer of the quota board.`, `The quota of Z.ai is from HH:MM; the plan did not answer the quota board.`, `The plan of Z.ai reports no window "…" to the quota board.` A plane that is not answered keeps what it had; one that never answered shows dashes.

**Change it.** `ai.agents` names the clients that are agents: `crush` is every crush of the owner on evo-x2 (sessions, their subagents and the pool, which all run with his configuration), `crush-broadwell` the laptop; a service with its own key that runs agents is added there, or its calls are not counted. `ai.providers` is the order of the lines. `ai.enable = false` takes the block, the three flags and the need for the two planes off the unit. A host that shows the block without the AI meter, or names windows without the quota board, fails its build (two assertions of the module; the quota board is read through `home-manager.users.<primaryUser>`, the way [quotaboard.md](quotaboard.md) does).

**Read it.** The last of `groups` of `/api/snapshot` is the block: `{ "name": "AI agents", "headline": { "label": "Busy now", "value": "7", "tone": "accent" }, "readings": [...] }`; a reading of a window carries `used` (the bar) and `note`. The two planes answer the same figures: `http://127.0.0.1:8108/live.json` (calls with client, upstream and stage) and `http://127.0.0.1:8791/api/quotas` (the plans with their windows).

## Verify

Read-only, from an agent shell (the service listens on loopback):

```sh
printf 'GET /readyz HTTP/1.0\r\n\r\n' | timeout 5 bash -c 'exec 3<>/dev/tcp/127.0.0.1/8125; cat >&3; cat <&3' | tail -1        # ok
printf 'GET /api/snapshot HTTP/1.0\r\n\r\n' | timeout 5 bash -c 'exec 3<>/dev/tcp/127.0.0.1/8125; cat >&3; cat <&3' | tail -1  # the picture as JSON
printf 'GET /api/snapshot HTTP/1.0\r\n\r\n' | timeout 5 bash -c 'exec 3<>/dev/tcp/127.0.0.1/8125; cat >&3; cat <&3' | tail -1 | jq -c '.groups[-1], .problems'  # the block about the agents, and what the screen says under it
journalctl -u television-dashboard -n 50 --no-pager
systemctl show television-dashboard -p ActiveState -p MemoryCurrent -p NRestarts
```

From the LAN: `https://tv.<domain>` answers the page (its first bytes name `<main class="screen"`); read from the Pi on 2026-12-21 with 200 over the LAN address of evo-x2, a host whose store lacks the authority of dnsblockd must skip the verification for that (the certificate is minted from that authority, the issuer of Home Assistant's certificate as well; the browser of the television trusts it since 2026-12-23, [lg-tv.md](lg-tv.md), "The certificate of the dashboard"). Gatus shows "Television Dashboard" (readiness, every 60 s) and "Television Dashboard Page" (the page, every 5 min); the dashboard of this host has the tile "tv" with the service's own mark.

A button pressed from the page changes what it names in Home Assistant (the journal of the service logs every action by route and entity, never a body): read `media_player.television` or the switch after pressing, not before.

## Show it on the set

Run once, on 2026-12-21 at 01:23, for 25 seconds: the launch of `com.webos.app.browser` with `https://tv.home.lan` answered, the set's browser fetched the page and its four files over the LAN address and kept the event stream open, and the input was put back. How the page came through that night was never shown: the authority of its certificate stood in neither database of the set then. On 2026-12-22 at 21:13 the browser refused the page, from 2026-12-23 at 01:56 it loads it again ([lg-tv.md](lg-tv.md), "The certificate of the dashboard"). Not seen: how the page looks on the screen of the set (nothing was watched there; the engine is Chrome 87) and whether the pointer of the remote reaches every button. To look again, with the set on, over the SSH of `docs/services/lg-tv.md` (on a terminal, since `luna-send` prints only there):

```sh
/usr/bin/luna-send -i -n 1 luna://com.webos.applicationManager/getForegroundAppInfo '{}'   # the input it shows now
/usr/bin/luna-send -i -n 1 luna://com.webos.applicationManager/launch '{"id":"com.webos.app.browser","params":{"target":"https://tv.home.lan"}}'
```

Then read from evo-x2 that the page was asked for: Caddy's access log holds requests of 192.168.1.10 for `tv.home.lan` (the page, then `/events`), and `television_dashboard_clients` of `/metrics` counts the open page. Put the input back afterwards with the same launch call and the app the first command named (`com.webos.app.hdmi2` on 2026-12-20). The site's certificate is minted from the authority of dnsblockd, which the boot hook puts into the database of the set's browser (the browser reads nothing of `/etc/ssl/certs`; [lg-tv.md](lg-tv.md), "The certificate of the dashboard"). A browser that was open when the entry arrived is closed and opened again: `closeByAppId` with the app's id, then the launch above.

## Monitoring

| Signal                      | Where                                | Meaning                                                             |
| --------------------------- | ------------------------------------ | ------------------------------------------------------------------- |
| `Television Dashboard`      | Gatus, `/readyz`, 60 s               | The service answers and Home Assistant answered it (503 otherwise). |
| `Television Dashboard Page` | Gatus, `/`, 5 min                    | The page is served.                                                 |
| unit failed                 | `onFailure` toast (Discord)          | The service died five times in 300 s.                               |
| tile "tv"                   | PapDashboard, probed like every tile | The page answers from a browser's point of view.                    |

`/metrics` is served and read by no scrape job (a row for the day the metrics are wanted; the service has no other telemetry by design: standard library only, see `pkgs/television-dashboard/STACK.md`).

## Change the screen

1. Edit the layout in the module's default (or set `services.television-dashboard.layout` in the host file): a reading, a toggle, a script, the announce field or the media player. Every entity must exist in Home Assistant: an id it does not know is shown as a dash and reads `"available": false` in `/api/snapshot` (the `problems` of the snapshot name the services that do not answer, not single readings).
2. `nix build --no-link -L .#checks.x86_64-linux.television-dashboard` runs the eval test and the service's check on the rendered layout.
3. `nix run .#deploy`: the layout file is a store path in the command line, so the unit restarts with it.

To try a layout before it is in the tree: render a JSON file in the shape of `pkgs/television-dashboard/README.md` ("The layout"), check it with `television-dashboard -layout <file> -check-config`, and read the page at the sizes of the television with a headless browser (the measure scripts of the 2026-12-19 report and of 2026-12-25, `~/.cache/lg-monitor/tv/dash/measure.py` and `~/.cache/tv-agents/measure.py`, are scratch, not in the tree). Give the browser the device metrics of the size (`Emulation.setDeviceMetricsOverride`): a window of 1920 x 1080 is a viewport of 1912 x 1010, and the block is placed by heights that follow the viewport.

## Traps

- **Port 8124 is `paperless-facts`.** The trial of 2026-12-19 ran on 8124 before that service registered it and kept `paperless-facts` from its port from 23:39 to 03:06 that night (its activation failed against the listener of the trial); the registered port of the dashboard is 8125 (`lib/ports.nix`). The trial unit `tv-dashboard-trial.service` (a transient user unit, scratch) was stopped on 2026-12-20 at 18:55, before the service went live.
- **`encoding/json/v2` needs Go 1.27 in Nix.** nixpkgs' `go_1_26` (1.26.12) keeps the package behind its build tag; the module floor is `go 1.27` and the package builds with `buildGo127Module` (the sibling packages in the tree are on 1.26 and the first JSON package).
- **A failed test in `buildGoModule` can pass.** The builder's own test phase reads a failed `go test` as "no test files here" whenever the failure text says "build constraints exclude all Go files" (`buildGoDir` in nixpkgs' `go/module.nix`): on 2026-12-20 seven failed packages made a green build. The package carries its own `checkPhase` that fails on any failure and counts the `ok` lines (eight packages with tests); a new package with tests updates that number.
- **The media player's id follows the entry's unique ID.** Without the device id in the config entry the `webostv` integration names the media player `media_player.unnamed_device` and its entity row has `unique_id` `None`; the pairing step (`modules/nixos/services/home-assistant-television.nix`, runbook `docs/services/lg-tv.md`) writes the id and restarts Home Assistant once.
- **A stale row from the time without the id stays in the registry:** `switch.television_screen` (`unique_id` `None_screen`, disabled by the integration) is harmless; it is removed by deleting the device in Home Assistant's interface, not by the tree.
- **The page never caches, and it follows a deploy (since 2026-12-25; in tree, live from the next deploy).** The files under `/static/` are sent with `no-cache`: a television browser keeps a page open for days. An open page also loads itself again after a deploy: it carries the version of its files (`<meta name="page-version">`, filled in by the service) and asks `/page-version` each time its stream comes back, which a restart makes it do. Until then a deploy reached the set only at its next load (a boot of the set, a browser opened again), and an open page kept the files of the build before: the block about the AI agents would have stood on the set as a cut group without its count and its bars, because nothing reloaded the page. Measured on a loopback trial with the real binary: with a marker set in the open page and one kept in its session storage, the page loaded itself again 47.7 s after a restart with other files began (most of it the stop and the start of the unit and the browser's own reconnect delay) and showed the other version; a restart with the same files left it as it was for the 40 s watched.
- **A stop ends the open streams, and a stop is never a failure.** The page holds `/events` for as long as it is shown, and `http.Server.Shutdown` waits for an active connection instead of interrupting it. Until 2026-12-23 the stream returned only when its client went away, so the stop of the switch on 2026-12-22 (22:16:08) waited out the deadline of five seconds, the service exited with 1 (`shutting down: context deadline exceeded`) and fired the failure route; the unit starts again with the switch, so every deploy read as a death of the service. Since `3719950f2` (in the tree from 2026-12-23 07:14; live since generation 1083, switched 2026-12-23 13:16) the stream ends on the stop of the service (`server.Options.Stop`), a connection still open at the deadline is closed, and the stop ends with exit 0: 0.02 s with a stream held, against 5.02 s and exit 1 for the binary of generation 1082 (a transient unit with the stop settings of the real one; `~/.cache/lg-monitor/tv/dashboard-stop/prove.sh`, scratch). Pinned by `TestAStreamEndsWhenTheServiceIsToldToStop` and `TestRunStopsCleanlyWhileAPageHoldsTheStream`; the second fails on the code of 2026-12-22 with the line the journal held that night. Proven on the live unit at 14:04:15 the same day: a restart with a stream held took 0.10 s, the journal read `shutting down` and `Deactivated successfully`, and the failure route started nothing. Rule: a test of a stop needs a stream open, and a clean stop is proven in a unit, where the exit code is what the failure route reads.
- **The layout is checked in the build, the entities are not.** The check proves the shape of the layout (an entity is `domain.object`, a script is `script.…`); whether Home Assistant knows the entity is seen on the screen (a dash) and in the `available` field of `/api/snapshot`.
- **The browser of the set is Chrome 87, and until 2026-12-24 no other engine loaded the page.** The second browser of the set (WebOS Chromium, Chrome 151; [lg-tv.md](lg-tv.md), "WebOS Chromium") loads it too since that day, and the guard stays for LG's browser. Nothing on evo-x2 shows that a line of the page is too new for it: every browser of this host is years younger. `TestThePageNeedsNothingNewerThanTheSet` (`internal/page/page_test.go`) refuses what came after that engine. In the script and the inline script of the page: `Array.prototype.at`, `Object.hasOwn`, `structuredClone`, `findLast`, `crypto.randomUUID`, `AbortSignal.timeout`, `AbortSignal.any`, `toSorted`, `groupBy`, `Promise.withResolvers`, `Promise.try`, `Array.fromAsync`, `URL.canParse`, `RegExp.escape`, the popover of an element, the `scrollend` event and an element that is inert. In the stylesheet: `:has()`, `:is()`, `:where()`, `aspect-ratio`, container queries, `@layer`, the units `dvh`, `svh` and `lvh`, `color-mix()`, `oklch()`, `oklab()`, `@scope`, `text-wrap`, `subgrid`, `scrollbar-gutter`, `scrollbar-width`, `scrollbar-color`, `accent-color`, the `rotate`, `scale` and `translate` properties, `light-dark()`, `@starting-style`, `field-sizing`, anchor positioning, `shape()` and `text-box-trim`. The lists are a floor, not a proof: whether the page works on the set is seen on its screen.

- **The ledger holds two columns, and what does not fit into them lands in a third that no screen shows (2026-12-25).** The first shape of the block about the agents (a line of its own for the count, a bar and a note under every window) was 579 px tall against 234 px of room; the browser balances the columns of a multi-column box by its own rule and put the whole block beside the two visible columns (from x 1882 to 2337 on a screen of 1920), the snapshot was right and every test was green, and nothing on the page said so. Seen in a headless browser only because the group was looked for and not found. Since then the block takes five lines and the page reads its ledger after placing it (`scrollWidth` against `clientWidth`), once its font is there, and says under the screen: `This screen has more to show than fits on it: its end is cut off.` Proven with a layout of four windows (1480 against 968 at 1920 x 1080, the line shown; 987 against 645 at 1280 x 720) and with the default one (968 against 968, no line). Rule: a new group of the page is looked at on the screen at 1920 x 1080 and at 1280 x 720, and the reading is where its box lies (left and right beside top and bottom), not only that it exists in the snapshot.
- **A layout that names a window says so under the screen until the board knows the label.** The window labels of the layout are the quota board's own; the board is read at run time, so no build checks them. The line is `The plan of <provider> reports no window "<label>" to the quota board.` and the window is a dash.
- **`hidden` on an element the stylesheet shows as a flex row does nothing (fixed 2026-12-25).** The page hid the media buttons of a player that is gone with `hidden`, and `.media { display: flex }` outranks the browser's own rule for a hidden element: measured in the headless browser, hidden and still 79 px tall. The stylesheet carries `.media[hidden] { display: none; }` since then (`TestAPlayerThatIsGoneTakesItsButtonsOffTheScreen`).
- **The AI meter's admin plane is `ports.ai-meter-metrics` (8108), not its proxy (8107).** The live table hangs under the admin plane (`/live.json`), which answers the loopback without a key; the proxy on 8107 wants the per-client key of a caller and serves no table.
- **An edit tool that reports a re-indented edit left a Go struct indented by a tab (2026-12-25).** The `edit` tool applied a block to whitespace-equivalent text and returned the fields of `view.Group` one tab too deep: `gofmt -l` named the file, `gofmt -w` fixed it, and the brackets were whole. Rule for every such note: read the region back and run the formatter of the language in the same command.

- **The formatter of the repository shapes the page's three files too (2026-12-25).** `dprint.json` claims every file but its excludes, so a format run over the tree lays `app.js`, `index.html` and `app.css` out its own way (one argument a line, double quotes, a trailing comma in a wrapped call): the page is the same, and from that day the page tests read the three files in a normal form (`squeezed` and `flat` in `internal/page/page_test.go`, proven on a scratch copy with three planted defects). The format run of that evening turned five tests red by their spelling alone, and every build of the package with them for as long as nobody read them. A test that greps a file for how a line is spelled fails at the next format run: read the file in a normal form, or name what cannot change.

## Related

- `docs/services/lg-tv.md`: the television itself (root access, the boot hook, the pairing step).
- `docs/services/home-assistant.md`: the token, the scripts and the helper entities the layout names.
- `docs/services/ai-meter.md` and `docs/services/quotaboard.md`: the two planes the block about the agents reads.
- `pkgs/television-dashboard/README.md` and `STACK.md`: the service for its own sake (flags, layout shape, tests, what was left out and why).
