# overview (project discovery dashboard)

**Service:** `services.overview` — `modules/nixos/services/overview.nix` wrapping `inputs.overview.nixosModules.default` (upstream owns every option). Port 8083 (`lib/ports.nix`), loopback. URL: `overview.<domain>` (**Layer 2 protected** via the registry — no native auth). DNS `overview`.

Web dashboard over the project fleet (repos, stats, activity), fed by the **project-discovery daemon** — the standalone `project-discovery-daemon.service` owns the unix socket at `/run/project-discovery/daemon.sock` (2026-09-07 flip out of PMA; the flip's leftovers — overview's deps still pointing at PMA, PMA still co-declaring the socket's RuntimeDirectory — were completed 2026-10-08).

## What it serves

| Route             | Auth                    | What                                                                 |
| ----------------- | ----------------------- | -------------------------------------------------------------------- |
| `/`               | forward-auth / open LAN | Project dashboard                                                    |
| `/compliance`     | forward-auth / open LAN | BuildFlow compliance heatmap (repo × gate class)                     |
| `/risk`           | forward-auth / open LAN | Code-risk hotspots — **OFF since 2026-12-10** (renders unconfigured) |
| `/api/compliance` | forward-auth / open LAN | JSON compliance snapshot (ETag, SSE-live)                            |
| `/api/hotspot`    | forward-auth / open LAN | JSON hotspot snapshot — **OFF since 2026-12-10**                     |

## Compliance (enabled 2026-11-26) / code risk (OFF 2026-12-10)

The compliance integration is opt-in and was off on this host; it is now
wired in `configuration.nix` (`complianceSource`) with the support machinery
in the wrapper module. The code-risk hotspot leg was turned OFF on 2026-12-10
(owner ruling: precomputed go-hotspot data is not needed) — see the history
note at the end of this section. The remaining leg has this shape because the
overview service user (`overview`) cannot read the primary user's 0700 home:

- **Compliance — `file:` source (producer/consumer split).** The upstream
  `auto` source execs `buildflow compliance --json`, but BuildFlow's state DB
  lives in `~lars/.local/state/buildflow` — unreachable for `overview`, and a
  root-run producer would leave root-owned SQLite `-wal`/`-shm` files in the
  user's state dir. So `overview-compliance-evidence.service` (oneshot,
  `User=lars`, timer 15min after boot then every 6h) writes
  `/var/lib/overview-evidence/compliance.json`; overview reads it through
  `OVERVIEW_COMPLIANCE_SOURCE=file:/var/lib/overview-evidence/compliance.json`.
  The write is atomic (mktemp + `mv`): a partial file would flip the whole
  heatmap to Unknown. Evidence dir is (re)created by a `+`-privileged
  `install -d` on every run — NOT a tmpfiles rule (tmpfiles application has
  proven unreliable across switches, 2026-11-04). Window: `--since 14d`,
  `--stale-after 336h` matching the consumer's staleness threshold.
- **Code risk — OFF since 2026-12-10 (`hotspotSource = ""`).** The routes
  `/risk` and `/api/hotspot` still exist upstream but render unconfigured/
  empty. Why off: upstream fired one ~16.5 GiB go-hotspot fleet pass per
  5-minute discovery commit (`discovery_cache.go` calls `asyncEnrich()` on
  every commit, ignoring the 6h refresh interval) — 1,976 passes in 7.3 days
  instead of ~29, 29.42 TiB read, 40 % of ALL disk reads on this host
  (2026-12-09 census) — while nobody requested `/risk` since 2026-12-03.
  Owner ruling 2026-12-10: "I do not need overview to pre compute go-hotspot
  data - basically at all". The wrapper's sandbox/PATH/env legs were removed
  with it (tmpfs home, projects bind, git safe-config, io tier, `path =
  [ git ]`); the unit is back to the upstream default sandbox
  (`ProtectHome = read-only`, no binds). Re-enabling means setting
  `hotspotSource = "auto"` in `configuration.nix` AND restoring the sandbox
  legs from git history (commit before 2026-12-10). Evidence + plan:
  `docs/planning/2026-12-10_02-42_SUPERB-io-performance-*.md`.
- **Verify** — `journalctl -u overview-compliance-evidence` shows the pass;
  `stat /var/lib/overview-evidence/compliance.json` must be fresh and
  lars-owned. `nix eval .#nixosConfigurations.evo-x2.config.systemd.services.overview.environment`
  must show NO `OVERVIEW_HOTSPOT_*` keys (the off state renders none).

## Ops

- **Daemon coupling (rewired 2026-10-08)** — `after`/`wants`/`partOf` `project-discovery-daemon.service` (the socket OWNER): daemon restarts bounce Overview and it re-discovers on start; PMA restarts no longer touch it (previously `partOf` PMA — an incomplete-2026-09-07-flip leftover that bounced overview on every PMA deploy/restart). The daemon socket mode is 0666 via `socketMode` in configuration.nix (a locked rev once ignored it — the readiness-gate lesson below).
- **Ghost-socket incident (2026-10-07 16:28 → 2026-10-08 ~19:40, ~26h crash-loop)** — PMA's upstream module still declared `RuntimeDirectory=project-discovery` (pre-flip leftover); PMA's deploy-stop flushed `/run/project-discovery/`, unlinking the LIVE daemon's socket, and PMA's restart recreated the dir empty. The daemon stayed `active` but unreachable → the (correct) 60s daemon-gate exit-1'd → restart loop to start-limit. Fix triple: PMA `RuntimeDirectory = lib.mkForce []` (exactly one dir owner), daemon `ExecStartPost` socket-existence start-contract, and systemd-shape-audit class 6 (eval-fails any RuntimeDirectory declared by more than one unit).
- **`overview-discovery-watchdog`** — periodic guard: Overview 503 + daemon `/v1/health` HEALTHY ⇒ restart overview (stale 503 discovery failure class). Both-unhealthy = wait (restart wouldn't help).
- **Readiness gates must probe AS THE SERVICE USER** — the `+`-privileged gate once passed green as root while the overview process got EACCES dialing the 0600 socket (the 2026-09-09 start-limit incident; now 0666 + daemon honors `PROJECT_DISCOVERY_SOCKET_MODE`).
- **OTel** — `OTEL_EXPORTER_OTLP_ENDPOINT=localhost:4318` (mkDefault; upstream initializes the tracer from it — historically with zero span sites, so it sits in signoz-coverage as a known upstream gap).
- **Monitoring** — two Gatus checks via the registry entry: `Overview` (backend `http://localhost:8083`, liveness+HTML) and `Overview vHost` (`https://overview.<domain>/`, full chain — dnsblockd TLS + Caddy + LAN-bypass forward-auth + backend, title-anchored body; added 2026-11-23 after the 2026-10-07 outage showed the auth-gateway 502 class had no standing probe). The :8083 backend check itself PREDATES the outage (alert attached since the 2026-09-15 registry migration) — the outage's non-page is a DELIVERY question, not a coverage gap; evidence vacuumed, unadjudicable. Plus Homepage tile; partOf-chain restarts are expected churn, not incidents. **Reading an `Overview vHost` page (2026-12-17):** the probe needs the shared front of every vHost (dnsblockd answers the name, Caddy serves it), so it pages beside other vHost checks whenever that front fails or the host storms while `Overview` stays green and the backend answers 200 in milliseconds: 2026-12-15 16:39 (memory and IO storm; `systemd-graph` and `systemd-timer-monitor` paged in the same minute) and 2026-12-16 20:58 (dnsblockd restarted by hand at 20:50:03, back at 21:14:02 after two failed starts; about 20 sibling checks paged). The alert text of 2026-12-17 named these causes (live by 2026-12-21: that page carried it). Backend green plus this red means the front, not Overview. Evidence: `docs/status/tasks/2026-12-17_08-50_task-000001a280739ccd3746e9f5cd0500000000.md`. **The name is pinned since 2026-12-22 (in tree, live from the next deploy):** that alert text named the cause and removed nothing; the third page (2026-12-21 11:20:20, inside the resolver outage of 11:07:05 to 11:26:23, while the backend answered 200 on all 33 page requests of 11:05 to 11:35) came with that text on it and the queue sent it as a regression. So `modules/nixos/services/overview.nix` pins `overview.<domain>` in `networking.hosts` at `networking.local.lanIP` (nsswitch reads `files` before `dns`): the pin that kept `Architecture Catalog` green through both resolver outages and that `knowledge-graph.nix` carries since the same day. The check keeps its URL, its three conditions and its thresholds, and the DNS family still pages for the resolver itself. What pages now: Caddy or the LAN-bypass forward-auth in front of the page (the auth-gateway 502 class), a host storm slower than 2 s, Overview itself (then the backend check is red too), or a stale pin if the LAN address moves. Evidence: `docs/status/tasks/2026-12-22_00-50_task-000001a2981f1f66e3d6b87839ea00000000.md`.

## Related

- [projects-management-automation.md](./projects-management-automation.md) — the discovery daemon + its watchdog/memory shape
- [papdashboard.md](./papdashboard.md) — the alerting hub (not the project view)
