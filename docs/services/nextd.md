# nextd — the dispatch queue (integration surfaces)

**Module:** `modules/nixos/services/nextd.nix` (`services.nextd-monitor`, enabled in `platforms/nixos/system/configuration.nix`)
**Daemon:** hand-placed USER units — `nextd.service` (Type=notify, watchdog 60s), `nextd-refresh.service` + `nextd-refresh.timer` (every 15 min) in `~/.config/systemd/user/`; binary `~/.local/bin/nextd` (rebuild: the nextd repo's `bash scripts/verify.sh`, then `go build -o ~/.local/bin/nextd .` + restart the daemon per the nextd repo's AGENTS.md). See `docs/hand-placed-units.md`; retiring the imperative install is the queued row "Declare nextd as a SystemNix-managed user service".
**Listens:** `~/.local/state/nextd/nextd.sock` (unix socket — lease surface: `/next`, `/done`, `/defer`, `/refresh`, `/health`, `/events` SSE) and `127.0.0.1:7673` (browser UI, spawned by `nextd serve` beside the socket; upstream landed 2026-12-09) — `lib/ports.nix` `nextd-ui`.
**vHost:** `https://nextd.home.lan` → Layer 2 `protected` (oauth2-proxy forward-auth externally, LAN bypass) over the UI port.

## Scope of this module

The nextd daemon itself is NOT SystemNix-managed yet (row above). This module owns the system-level integration only:

- a 2-min textfile collector writing `nextd.prom` into `/var/lib/prometheus-node-exporter/textfile_collectors/` (unit `nextd-metrics.service` + `.timer`; `harden { ProtectHome = "read-only" }` because the socket and CLI live under `/home/lars`);
- the integration registry entry (vHost, Gatus checks, dashboard tile — tile coverage is eval-enforced);
- the platform catalog entry.

## Metrics (`nextd.prom`, node_exporter `:9400` scrape → SigNoz)

| Metric                                                                                     | Meaning                                                                                                                                                                                                               |
| ------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `nextd_scrape_errors`                                                                      | 1 = the collector itself failed (binary missing, status doc unreadable) — fail-closed: the checked metrics are then ABSENT, which fails every pat check                                                               |
| `nextd_queue_items` / `_suppressed` / `_evicted` / `_closed_in_window` / `_ledger_records` | queue facts from `nextd status --format json` (file-direct — readable while the daemon is down)                                                                                                                       |
| `nextd_scans_failing`                                                                      | scans with `ok != true` (per-repo sweep failures)                                                                                                                                                                     |
| `nextd_queue_age_seconds`                                                                  | now − status `generated_at`                                                                                                                                                                                           |
| `nextd_daemon_up`                                                                          | `GET /health` on the unix socket answers 200 within a 2s budget (the daemon's own liveness-probe lesson: a slow listener still counts as up)                                                                          |
| `nextd_ui_up`                                                                              | `GET /healthz` on 127.0.0.1:7673 answers 200                                                                                                                                                                          |
| `nextd_queue_stale`                                                                        | 1 when `nextd_queue_age_seconds > 2700` (the refresh timer fires every 15 min, so 45 min = three missed ticks)                                                                                                        |
| `nextd_collector_success`                                                                  | always-emitted sentinel; deliberately the LAST line — every Gatus-checked line must be followed by another line (gatus TrimSpaces `[BODY]`, a checked line ending the body can never match its `\n`-anchored pattern) |

The daemon_down verdict is honest by construction: queue facts stay readable via the file-direct status doc, so a dead daemon reads `nextd_daemon_up 0` with `nextd_scrape_errors 0` (collector worked, daemon dead), while a vanished CLI reads the fail-closed two-line file (`scrape_errors 1`, everything else absent — the 2026-11-20 vanished-binary class, which kept a stale queue for 3 days).

## Gatus checks (registry entry `services.integration.nextd.checks`)

- **nextd UI** — `http://127.0.0.1:7673/healthz`, 1m, `[STATUS] == 200` + `[BODY] == pat(*"ok":true*)`.
- **nextd Service Health** — node-exporter `/metrics`, 2m: `nextd_daemon_up 1`, `nextd_ui_up 1`, `nextd_scrape_errors 0` (each as the two-leg anchored pattern: positive `== pat(*\n<name> <good>*)` + negative `!= pat(*<name> <bad>\n*)`).
- **nextd Queue Freshness** — node-exporter `/metrics`, 2m: `nextd_queue_stale 0` + `nextd_scrape_errors 0`, same two-leg shape.

## SigNoz rules (`modules/nixos/services/_signoz-alerts.nix`)

- **nextd Service Down** (critical) — `(nextd_daemon_up < 1) or absent(nextd_daemon_up)`, 10m.
- **nextd Queue Stale (>45m without refresh)** (warning) — `(nextd_queue_stale > 0) or absent(nextd_queue_stale)`, 10m.

Both use the or-absent convention: collector death must never read as healthy. The series flow in-band via the node-exporter scrape (`signoz-node-exporter` job) — no OTel env is set (the binary has no OTel instrumentation; nothing is registered in `signoz-coverage`). The daemon's journald logs flow to SigNoz under service name `nextd` like every unit's.

## Operating

- Restart the daemon: `systemctl --user restart nextd` (it is Type=notify with `WatchdogSec=60`; read `journalctl --user -u nextd`).
- Refresh now: `nextd trigger` (asks the daemon; never `nextd refresh` while the daemon serves — two ledger writers).
- The browser UI: `https://nextd.home.lan` (dashboard, filtered queue, claim/done/defer; mutations CSRF-guarded, no login inside the LAN — that is why the vHost is Layer 2, not plain).
- Move the UI port: change `--ui-addr` in the hand-placed unit AND `nextd-ui` in `lib/ports.nix` together; the vHost, Gatus probe and collector all read the registry port.
- The collector's knobs are options: `services.nextd-monitor.{nextdBin, socketPath, queueStaleSeconds}`. When the service-takeover row moves the binary into the store, update `nextdBin`.

## Verification (eval truth, 2026-12-09)

```
nix eval --raw .#nixosConfigurations.evo-x2.config.services.integration.nextd.subdomain   # nextd
nix eval --json .#nixosConfigurations.evo-x2.config.services.catalog.nextd
nix eval --raw .#nixosConfigurations.evo-x2.config.systemd.services.nextd-metrics.serviceConfig.ExecStart
```

## Follow-ups (deliberate)

- A SigNoz dashboard panel set for the queue gauges was deferred (the alert layer is the consumer of record; dashboards need the live-query authoring pass of `docs/agents/monitoring.md`). Add one only with a named consumer.
- Service takeover row: TODO_LIST "Declare nextd as a SystemNix-managed user service".
