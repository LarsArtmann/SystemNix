# Television Dashboard (the screen of the owner's television)

**Module:** `modules/nixos/services/television-dashboard.nix` (`services.television-dashboard`, enabled in `platforms/nixos/system/configuration.nix`)
**Package:** `pkgs/television-dashboard/` (Go, standard library only, built by `pkgs/television-dashboard.nix`, exported as `.#television-dashboard`)
**Listen:** `127.0.0.1:8125` (`lib/ports.nix` `television-dashboard`, option `services.television-dashboard.port`)
**Site:** `https://tv.<domain>`, a plain Caddy site that answers the LAN only (registry entry `television-dashboard`)
**Test:** `tests/test-television-dashboard.nix` (`checks.x86_64-linux.television-dashboard`)

## What it is and why

The television on the desk is to show one screen while it is not playing anything: the time, the weather at home, what Home Assistant knows about the desk, the displays and the owner, and a few buttons (the monitor's power, sleep and wake-up, a text that is spoken on the speaker, the volume of the television). A remote cannot scroll and nobody signs in on a television, so the screen is one page that never scrolls, with no login: it is served by evo-x2 and allowed from the LAN only.

The owner ruled on 2026-12-19 that the screen is own software in this tree ("it's my TV, so it should be my software"), not a Home Assistant dashboard: Home Assistant's dashboards are built for a signed-in browser, and the page here has three jobs Home Assistant does not do for a television (a layout rendered from Nix, a screen that holds its last picture with a line saying so when Home Assistant is silent, and buttons that reach only what the layout lists).

The decision on the gateway: the dashboard language is English (the owner answered the three open questions of the 12:10 report only with "go"; the decisions were taken as delegated).

## How it works

- **The service decides nothing.** Every reading and every button is one line of the layout, `services.television-dashboard.layout`, rendered to JSON and checked by the service's own `-check-config` in the build (a layout the screen cannot show fails the build of the host, not the unit at start).
- **It asks, it is not asked.** Every `pollSeconds` (2) it asks Home Assistant for the states of the layout's entities and every `weatherEveryMinutes` (15) the forecast service (Open-Meteo) for the weather at home; it makes one picture of that and sends it to every open page over one server-sent event stream (`GET /events`).
- **The last good picture stays.** A reading Home Assistant does not have is shown as a dash (`—`); when Home Assistant itself stops answering the screen keeps its last picture and the status line says so (`/readyz` answers 503 then).
- **The token never reaches the page.** The unit gets Home Assistant's long-lived token of the owner (`~/.config/home-assistant/api-token`, the Home Assistant runbook) through `LoadCredential`, reads it for every request from `%d/token`, and sends nothing of it to the browser.

## Routes

| Route                | Who calls it                 | What it does                                                                                                               |
| -------------------- | ---------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| `GET /`              | the page                     | The page (HTML; its stylesheet and its script are served under `/static/`).                                                |
| `GET /api/snapshot`  | scripts, checks              | The current picture as JSON: time, weather, readings, problems.                                                            |
| `GET /events`        | the page                     | The picture, then every new one (server-sent events, event name `snapshot`).                                               |
| `POST /api/toggle`   | the page's buttons           | `{"entity": "…"}` for a toggle of the layout.                                                                              |
| `POST /api/script`   | the page's buttons           | `{"entity": "…"}` for a script of the layout.                                                                              |
| `POST /api/announce` | the page's text field        | `{"message": "…"}` (1 to 500 characters) through the layout's `announce.script`.                                           |
| `POST /api/media`    | the page's media buttons     | `{"action": "volume_up"}` and the like, for the layout's `mediaPlayer`.                                                    |
| `GET /healthz`       | checks                       | Always `ok`.                                                                                                               |
| `GET /readyz`        | Gatus "Television Dashboard" | `ok` while Home Assistant answered the last request, else 503 with the reason.                                             |
| `GET /metrics`       | nobody yet                   | `television_dashboard_ready`, `_snapshot_version`, `_clients`, `_actions_total` (Prometheus text; no scrape job reads it). |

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
  -poll 2s -weather-every 15m -timeout 5s
```

The unit is a dynamic user under the tree's `harden` and `serviceDefaults` (`MemoryMax` 128M, restart always, `OnFailure` the failure toast). It keeps no state: no `StateDirectory`, nothing under `/var/lib`.

## What the screen shows today

The default layout of the module: three groups of readings (The desk: the metered plug's power and what it costs; Screens: the monitor's state, brightness and hours, the television's hours; You: weight, its change in seven days, steps, active calories, sleep state, time in bed, wake-up time), the weather at home, one toggle (the monitor's power), two script buttons (sleep now, wake up now), the text field for announcements and the media buttons for `media_player.television`.

The entity `media_player.television` exists since 2026-12-20 15:59 CET, when the pairing step wrote the television's device id into the config entry (before that the media player was `media_player.unnamed_device`, the row the `webostv` integration makes for an entry without a unique ID). The id of every entity is pinned by `tests/test-television-dashboard.nix` (three groups of 4, 4 and 7 readings).

## Verify

Read-only, from an agent shell (the service listens on loopback):

```sh
printf 'GET /readyz HTTP/1.0\r\n\r\n' | timeout 5 bash -c 'exec 3<>/dev/tcp/127.0.0.1/8125; cat >&3; cat <&3' | tail -1        # ok
printf 'GET /api/snapshot HTTP/1.0\r\n\r\n' | timeout 5 bash -c 'exec 3<>/dev/tcp/127.0.0.1/8125; cat >&3; cat <&3' | tail -1  # the picture as JSON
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

To try a layout before it is in the tree: render a JSON file in the shape of `pkgs/television-dashboard/README.md` ("The layout"), check it with `television-dashboard -layout <file> -check-config`, and read the page at the sizes of the television with a headless browser (the measure script of the 2026-12-19 report, `~/.cache/lg-monitor/tv/dash/measure.py`, is scratch, not in the tree).

## Traps

- **Port 8124 is `paperless-facts`.** The trial of 2026-12-19 ran on 8124 before that service registered it and kept `paperless-facts` from its port from 23:39 to 03:06 that night (its activation failed against the listener of the trial); the registered port of the dashboard is 8125 (`lib/ports.nix`). The trial unit `tv-dashboard-trial.service` (a transient user unit, scratch) was stopped on 2026-12-20 at 18:55, before the service went live.
- **`encoding/json/v2` needs Go 1.27 in Nix.** nixpkgs' `go_1_26` (1.26.12) keeps the package behind its build tag; the module floor is `go 1.27` and the package builds with `buildGo127Module` (the sibling packages in the tree are on 1.26 and the first JSON package).
- **A failed test in `buildGoModule` can pass.** The builder's own test phase reads a failed `go test` as "no test files here" whenever the failure text says "build constraints exclude all Go files" (`buildGoDir` in nixpkgs' `go/module.nix`): on 2026-12-20 seven failed packages made a green build. The package carries its own `checkPhase` that fails on any failure and counts the `ok` lines (eight packages with tests); a new package with tests updates that number.
- **The media player's id follows the entry's unique ID.** Without the device id in the config entry the `webostv` integration names the media player `media_player.unnamed_device` and its entity row has `unique_id` `None`; the pairing step (`modules/nixos/services/home-assistant-television.nix`, runbook `docs/services/lg-tv.md`) writes the id and restarts Home Assistant once.
- **A stale row from the time without the id stays in the registry:** `switch.television_screen` (`unique_id` `None_screen`, disabled by the integration) is harmless; it is removed by deleting the device in Home Assistant's interface, not by the tree.
- **The page never caches.** The files under `/static/` are sent with `no-store`: a television browser keeps a page open for days, and a deploy must reach it at the next load.
- **A stop ends the open streams, and a stop is never a failure.** The page holds `/events` for as long as it is shown, and `http.Server.Shutdown` waits for an active connection instead of interrupting it. Until 2026-12-23 the stream returned only when its client went away, so the stop of the switch on 2026-12-22 (22:16:08) waited out the deadline of five seconds, the service exited with 1 (`shutting down: context deadline exceeded`) and fired the failure route; the unit starts again with the switch, so every deploy read as a death of the service. Since `3719950f2` (in the tree from 2026-12-23 07:14; live since generation 1083, switched 2026-12-23 13:16) the stream ends on the stop of the service (`server.Options.Stop`), a connection still open at the deadline is closed, and the stop ends with exit 0: 0.02 s with a stream held, against 5.02 s and exit 1 for the binary of generation 1082 (a transient unit with the stop settings of the real one; `~/.cache/lg-monitor/tv/dashboard-stop/prove.sh`, scratch). Pinned by `TestAStreamEndsWhenTheServiceIsToldToStop` and `TestRunStopsCleanlyWhileAPageHoldsTheStream`; the second fails on the code of 2026-12-22 with the line the journal held that night. Proven on the live unit at 14:04:15 the same day: a restart with a stream held took 0.10 s, the journal read `shutting down` and `Deactivated successfully`, and the failure route started nothing. Rule: a test of a stop needs a stream open, and a clean stop is proven in a unit, where the exit code is what the failure route reads.
- **The layout is checked in the build, the entities are not.** The check proves the shape of the layout (an entity is `domain.object`, a script is `script.…`); whether Home Assistant knows the entity is seen on the screen (a dash) and in the `available` field of `/api/snapshot`.
- **The browser of the set is Chrome 87, and until 2026-12-24 no other engine loaded the page.** The second browser of the set (WebOS Chromium, Chrome 151; [lg-tv.md](lg-tv.md), "WebOS Chromium") loads it too since that day, and the guard stays for LG's browser. Nothing on evo-x2 shows that a line of the page is too new for it: every browser of this host is years younger. `TestThePageNeedsNothingNewerThanTheSet` (`internal/page/page_test.go`) refuses what came after that engine. In the script and the inline script of the page: `Array.prototype.at`, `Object.hasOwn`, `structuredClone`, `findLast`, `crypto.randomUUID`, `AbortSignal.timeout`, `AbortSignal.any`, `toSorted`, `groupBy`, `Promise.withResolvers`, `Promise.try`, `Array.fromAsync`, `URL.canParse`, `RegExp.escape`, the popover of an element, the `scrollend` event and an element that is inert. In the stylesheet: `:has()`, `:is()`, `:where()`, `aspect-ratio`, container queries, `@layer`, the units `dvh`, `svh` and `lvh`, `color-mix()`, `oklch()`, `oklab()`, `@scope`, `text-wrap`, `subgrid`, `scrollbar-gutter`, `scrollbar-width`, `scrollbar-color`, `accent-color`, the `rotate`, `scale` and `translate` properties, `light-dark()`, `@starting-style`, `field-sizing`, anchor positioning, `shape()` and `text-box-trim`. The lists are a floor, not a proof: whether the page works on the set is seen on its screen.

## Related

- `docs/services/lg-tv.md`: the television itself (root access, the boot hook, the pairing step).
- `docs/services/home-assistant.md`: the token, the scripts and the helper entities the layout names.
- `pkgs/television-dashboard/README.md` and `STACK.md`: the service for its own sake (flags, layout shape, tests, what was left out and why).
