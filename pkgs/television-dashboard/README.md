# television-dashboard

The screen of the owner's television, served by evo-x2 at `tv.<domain>`: the
time, the weather at home, a ledger of what Home Assistant knows, and a few
buttons. One binary, one page, the standard library of Go only.

```text
Home Assistant (REST, every 2 s) ─┐
Open-Meteo (every 15 min) ────────┤
AI meter (live table, every 2 s) ─┼─▶ poller ─▶ one JSON picture ─▶ server ─▶ page of the television
Quota board (every 30 s) ─────────┘                                  │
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
- **Follows a deploy, and keeps its stream alive.** A television keeps the
  page open for days. The page carries the version of its files (one meta,
  filled in by the service) and asks for the version served each time its
  stream opens again; another version and it loads itself again. The stream
  does not depend on the browser alone: behind a proxy, a 502 while the
  service starts again closes it for good in the browser, so the page opens
  a new one three seconds later, and it replaces a stream that is not open
  for fifteen seconds or open without a snapshot for two minutes.
- **Presses only what the layout allows.** Each button route checks that the
  request comes from the page's own origin and names an entity the layout
  lists; nothing else reaches Home Assistant.
- **Fits a television.** The page is the viewport and never scrolls: a remote
  cannot scroll. Sizes follow the height of the screen (`vh`, and `rem` bound
  to it), so 720, 1080 and 2160 lines show the same screen. The ledger holds
  two columns; what does not fit into them the browser would put into a third,
  beyond the screen, so the page says so under the screen when it does.
- **Counts the AI agents.** The block of the layout about the AI agents (`ai`)
  reads the live table of the AI meter and the quotas of the quota board: how
  many calls of agents are in flight, how many at each provider and still
  waiting for a slot, and how much of each named allowance is spent. Neither
  plane is a dependency: one that does not answer costs the block a line under
  the screen, never a figure of home.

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
| `-timeout`        | Budget of one request to any of the services (default 5 s).                                      |
| `-ai-meter`       | Address of the AI meter's admin plane: required when the layout has a block about the AI agents. |
| `-quotaboard`     | Address of the quota board: required when that block names quota windows.                        |
| `-quotas-every`   | How often the quota board is asked (default 30 s); the meter is asked at every poll.             |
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
  "mediaPlayer": "media_player.television",
  "ai": {
    "name": "AI agents",
    "busy": "Busy now",
    "agents": ["crush", "crush-broadwell"],
    "providers": [
      {
        "upstream": "zai",
        "label": "Z.ai",
        "quota": "zai",
        "windows": ["5-hour burst"]
      },
      { "upstream": "llama-chat", "label": "Local brain" }
    ]
  }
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
- `ai`: the block about the AI agents, the last of the ledger, or none.
  `agents` are the clients of the AI meter whose calls count as agents; a
  call of any other client is not one. `providers` are the upstreams of the
  meter the block shows, each with the plan at the quota board (`quota`) whose
  windows (`windows`, by the board's own labels) it shows.

A layout is refused when an entity is named twice, an id is not an entity id,
a script is not in the `script` domain, there is nothing to show, or the block
about the agents could not count an agent (no agent, no provider, a name with
a space in it, a provider that names a window and no plan).

## What the block about the agents looks like

On the picture (`/api/snapshot`, the last of `groups`) the block is a group
with a _headline_:

```json
{
  "name": "AI agents",
  "headline": { "label": "Busy now", "value": "7", "tone": "accent" },
  "readings": [
    {
      "entity": "",
      "label": "Z.ai",
      "value": "2 running · 1 waiting",
      "unit": "",
      "tone": "accent"
    }
  ]
}
```

A reading of a provider is its calls (`2 running · 1 waiting`, `idle`, or
`quota spent until 18:58` when the meter's gate for it is closed for a spent
quota). A reading of a quota window is the percent spent (`"value": "98.5"`,
`"unit": "%"`), the bar (`"used": 98.5`), the judgement of the board
(`"tone": "danger"`) and what comes first (`"note": "refills 18:17"`:
`runs dry HH:MM` while the board projects that, else `resets` or `refills`).
A figure the service does not have is a dash.

The block has the room of about five lines of the ledger beside the other
groups: its count sits beside its name, a provider is one line and so is each
window it names. A layout that gives it more lines is cut off the screen, and
the page says so.

## What a reading looks like

The service shapes a state the way a person reads it: `22.14 W`, `1.5 kW`,
`9 h 34 min`, `08:08`, `Fri 23:30`, `showing`. A state that is `unavailable`
or `unknown` is a dash, never a zero. The time zone of the screen is the one
Home Assistant reports in its configuration.

## Routes

| Route                | What it does                                                                            |
| -------------------- | --------------------------------------------------------------------------------------- |
| `GET /`              | The page.                                                                               |
| `GET /static/…`      | The stylesheet, the script and the font, never cached for long.                         |
| `GET /page-version`  | The version of the page's files, for an open page that asks after its stream came back. |
| `GET /api/snapshot`  | The current picture as JSON.                                                            |
| `GET /events`        | The picture, then every new one (server-sent events, event name `snapshot`).            |
| `POST /api/toggle`   | `{"entity": "switch.x"}`, for a toggle of the layout.                                   |
| `POST /api/script`   | `{"entity": "script.x"}`, for a script of the layout.                                   |
| `POST /api/announce` | `{"message": "…"}`, 1 to 500 characters.                                                |
| `POST /api/media`    | `{"action": "volume_up"}` and the like, for the layout's media player.                  |
| `GET /healthz`       | Always `ok`.                                                                            |
| `GET /readyz`        | `ok` while Home Assistant answered the last request, else 503.                          |
| `GET /metrics`       | `television_dashboard_ready`, `_snapshot_version`, `_clients`, `_actions_total`.        |

## What the page needs of a browser

Features of Chromium 79 and later: CSS grid, custom properties, `min()`,
`fetch`, `EventSource`. No module script, no build step, no polyfill.

## Size budget of the screen

The main row (clock, weather, ledger) holds about 59 vh in the usual case and
65 vh when the day words and the summary wrap and the media buttons take a
second row. A layout with many more readings than fit is cut at the bottom of
the main row, never are the controls pushed off the screen. About 24 readings
per ledger column fit at 720 lines. Sideways the ledger holds two columns: a
column taller than the main row makes the browser balance its groups into a
third column that no screen shows, so the page measures its ledger after
placing it and says under the screen when that happened (`#cut`).

## Tests

```sh
go test ./...
```

93 % of the statements, with fake services over `httptest` and end-to-end runs
of `main` against a fake Home Assistant, a fake forecast service, a fake AI
meter and a fake quota board (`cmd/television-dashboard/main_test.go`,
`agents_test.go`). The page package's tests read the three files in a normal
form that the repository's formatter cannot change: every id the script asks
for exists, every class has a rule and every rule has a class, and nothing in
the stylesheet is sized in pixels. What the page places on a
screen is seen in a headless browser at the sizes of the television, not in a
test (the runbook names the trap).

## Layout of the package

| Path                       | Holds                                                                |
| -------------------------- | -------------------------------------------------------------------- |
| `cmd/television-dashboard` | The command line and the wiring.                                     |
| `internal/layout`          | The layout file and what it allows.                                  |
| `internal/homeassistant`   | The REST client of Home Assistant (states, configuration, services). |
| `internal/weather`         | The client of Open-Meteo and its reading of the forecast.            |
| `internal/aimeter`         | The client of the AI meter's live table: the calls in flight.        |
| `internal/quotaboard`      | The client of the quota board: the plans and their windows.          |
| `internal/view`            | The picture in words: the model the browser reads.                   |
| `internal/poller`          | Asks the services and makes the snapshots.                           |
| `internal/server`          | The page, the stream, the four button routes, health and metrics.    |
| `internal/page`            | `index.html`, `app.css`, `app.js`, embedded in the binary.           |

See `STACK.md` for what was chosen and what was left out. The service is
deployed by `modules/nixos/services/television-dashboard.nix`; the runbook is
`docs/services/television-dashboard.md`.
