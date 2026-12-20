# television-dashboard

The screen of the owner's television, served by evo-x2 at `tv.<domain>`: the
time, the weather at home, a ledger of what Home Assistant knows, and a few
buttons. One binary, one page, the standard library of Go only.

```text
Home Assistant (REST, every 2 s) ─┐
                                 ├─▶ poller ─▶ one JSON picture ─▶ server ─▶ page of the television
Open-Meteo (every 15 min) ───────┘                                  │
                                                                    └─◀ four button routes ─▶ Home Assistant services
```

## What it does

- **Shows a picture, never decides one.** Everything on the screen and every
  button comes from one file, the _layout_ (JSON, rendered by Nix from
  `services.television-dashboard`). The service adds no reading and no button
  of its own.
- **Polls and pushes.** It asks Home Assistant for every state every two
  seconds and the forecast every fifteen minutes, makes a picture, and sends
  it to every open page over one event stream. No WebSocket, no subscription.
- **Keeps the last good picture.** A service that stops answering leaves its
  last answer on the screen and a line under the figures saying so.
- **Presses only what the layout allows.** Each button route checks that the
  request comes from the page's own origin and names an entity the layout
  lists; nothing else reaches Home Assistant.
- **Fits a television.** The page is the viewport and never scrolls: a remote
  cannot scroll. Sizes follow the height of the screen (`vh`, and `rem` bound
  to it), so 720, 1080 and 2160 lines show the same screen.

## Run it

```sh
television-dashboard \
  -listen 127.0.0.1:8125 \
  -home-assistant http://127.0.0.1:8117 \
  -token-file /run/credentials/television-dashboard.service/token \
  -layout /etc/television-dashboard/layout.json \
  -origin https://tv.example \
  -font-file /nix/store/…-inter-4.1/share/fonts/truetype/InterVariable.ttf
```

| Flag              | Meaning                                                                                          |
| ----------------- | ------------------------------------------------------------------------------------------------ |
| `-listen`         | Address to serve on (required). Loopback: Caddy in front serves `tv.<domain>`.                   |
| `-home-assistant` | Address of Home Assistant (required).                                                            |
| `-token-file`     | A long-lived access token of Home Assistant (required). Read for every request, never logged.    |
| `-layout`         | The layout file (required). Checked at start; the service refuses a file it cannot show.         |
| `-origin`         | The one origin the page is served from. A button's request with another or no Origin is refused. |
| `-weather-url`    | The forecast service; empty shows no weather. Default: Open-Meteo.                               |
| `-font-file`      | A font file served as `/static/font.ttf`.                                                        |
| `-poll`           | How often Home Assistant is asked (default 2 s).                                                 |
| `-weather-every`  | How often the forecast is asked (default 15 min).                                                |
| `-timeout`        | Budget of one request to either service (default 5 s).                                           |
| `-log-format`     | `text` (default) or `json`.                                                                      |
| `-check-config`   | Check the layout file and exit.                                                                  |

## The layout

```json
{
  "title": "Home",
  "weather": true,
  "groups": [
    {
      "name": "The desk",
      "readings": [
        { "entity": "sensor.metered_plug_power", "label": "Power now" }
      ]
    }
  ],
  "toggles": [{ "entity": "switch.monitor", "label": "Monitor" }],
  "scripts": [{ "entity": "script.sleep_now", "label": "Sleep now" }],
  "announce": { "script": "script.announce", "label": "Say it" },
  "mediaPlayer": "media_player.television"
}
```

- `groups`: the ledger. A reading's `label` is the words on the screen; an
  empty label uses Home Assistant's own name for the entity.
- `toggles`: buttons that call `homeassistant.toggle`.
- `scripts`: buttons that run a script.
- `announce`: a text field that runs the script with the text as `message`.
- `mediaPlayer`: the player the media buttons drive (power, volume, mute, play
  or pause).
- `weather`: whether the forecast is shown.

A layout is refused when an entity is named twice, an id is not an entity id,
a script is not in the `script` domain, or there is nothing to show.

## What a reading looks like

The service shapes a state the way a person reads it: `22.14 W`, `1.5 kW`,
`9 h 34 min`, `08:08`, `Fri 23:30`, `showing`. A state that is `unavailable`
or `unknown` is a dash, never a zero. The time zone of the screen is the one
Home Assistant reports in its configuration.

## Routes

| Route                | What it does                                                                     |
| -------------------- | -------------------------------------------------------------------------------- |
| `GET /`              | The page.                                                                        |
| `GET /static/…`      | The stylesheet, the script and the font, never cached for long.                  |
| `GET /api/snapshot`  | The current picture as JSON.                                                     |
| `GET /events`        | The picture, then every new one (server-sent events, event name `snapshot`).     |
| `POST /api/toggle`   | `{"entity": "switch.x"}`, for a toggle of the layout.                            |
| `POST /api/script`   | `{"entity": "script.x"}`, for a script of the layout.                            |
| `POST /api/announce` | `{"message": "…"}`, 1 to 500 characters.                                         |
| `POST /api/media`    | `{"action": "volume_up"}` and the like, for the layout's media player.           |
| `GET /healthz`       | Always `ok`.                                                                     |
| `GET /readyz`        | `ok` while Home Assistant answered the last request, else 503.                   |
| `GET /metrics`       | `television_dashboard_ready`, `_snapshot_version`, `_clients`, `_actions_total`. |

## What the page needs of a browser

Features of Chromium 79 and later: CSS grid, custom properties, `min()`,
`fetch`, `EventSource`. No module script, no build step, no polyfill.

## Size budget of the screen

The main row (clock, weather, ledger) holds about 59 vh in the usual case and
65 vh when the day words and the summary wrap and the media buttons take a
second row. A layout with many more readings than fit is cut at the bottom of
the main row, never are the controls pushed off the screen. About 24 readings
per ledger column fit at 720 lines.

## Tests

```sh
go test ./...
```

92 % of the statements, with fake services over `httptest` and one end-to-end
run of `main` against a fake Home Assistant and a fake forecast service
(`cmd/television-dashboard/main_test.go`). The page package's tests read the
three files: every id the script asks for exists, every class has a rule and
every rule has a class, and nothing in the stylesheet is sized in pixels.

## Layout of the package

| Path                       | Holds                                                                |
| -------------------------- | -------------------------------------------------------------------- |
| `cmd/television-dashboard` | The command line and the wiring.                                     |
| `internal/layout`          | The layout file and what it allows.                                  |
| `internal/homeassistant`   | The REST client of Home Assistant (states, configuration, services). |
| `internal/weather`         | The client of Open-Meteo and its reading of the forecast.            |
| `internal/view`            | The picture in words: the model the browser reads.                   |
| `internal/poller`          | Asks both services and makes the snapshots.                          |
| `internal/server`          | The page, the stream, the four button routes, health and metrics.    |
| `internal/page`            | `index.html`, `app.css`, `app.js`, embedded in the binary.           |

See `STACK.md` for what was chosen and what was left out. The service is
deployed by `modules/nixos/services/television-dashboard.nix`; the runbook is
`docs/services/television-dashboard.md`.
