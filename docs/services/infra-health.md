# Infra Health Bridge (PostgreSQL and Redis over loopback HTTP)

**Module:** `modules/nixos/services/infra-health.nix` (`services.infra-health`, enabled in `platforms/nixos/system/configuration.nix`)
**Package:** `pkgs/infra-health/` (stdlib-only Go, built by `pkgs/infra-health.nix`, exported as `.#infra-health`)
**Listen:** `127.0.0.1:8114` (`lib/ports.nix` `infra-health`, option `services.infra-health.port`)
**Probe budget:** `services.infra-health.probeTimeoutSeconds` (default 3, one budget shared by every probe behind one request)

## What it is and why

Gatus reads HTTP only, and PapDashboard tile probes are HTTP too. PostgreSQL and Redis speak neither: a bare TCP connect proves only that something accepts connections on a port, not that a server still answers its protocol. This bridge is a small stateless Go daemon on loopback that speaks the two protocols itself and exposes the verdict as plain HTTP, so Gatus checks and dashboard dots are live for infrastructure that cannot serve a health endpoint.

It replaces the two stopgaps that existed before it: Gatus's fallback `tcp://127.0.0.1:6379` connect against the Immich Redis instance (a socket-open test, no protocol, no Paperless cache), and the complete absence of any PostgreSQL check. It also gives the PapDashboard PostgreSQL and Redis tiles a URL to probe (see [papdashboard.md](./papdashboard.md)); without it those tiles render without a dot.

## Routes

| Route           | Probes                        | Healthy answer | Unhealthy answer                 |
| --------------- | ----------------------------- | -------------- | -------------------------------- |
| `GET /postgres` | every PostgreSQL target       | 200, body `ok` | 503, one line per failing target |
| `GET /redis`    | every Redis target            | 200, body `ok` | 503, one line per failing target |
| `GET /`         | all targets of both protocols | 200, body `ok` | 503, one line per failing target |
| `GET /healthz`  | none (bridge liveness)        | 200, body `ok` | never probes a target            |

Every route answers `Content-Type: text/plain; charset=utf-8` with `Cache-Control: no-store` (the next request must reflect the targets as they are now). Failure lines look like `postgres://127.0.0.1:5432: <error>` or `redis:///run/redis-paperless/redis.sock: <error>`, one per failing target in target order, newline-terminated; Gatus prints the body in the check result, which is how an alert names the exact instance that is down. A route with no targets configured answers 200: there is nothing behind it to fail.

Each probe opens one connection, sends one request and reads the smallest reply that proves the protocol, then closes. PostgreSQL gets the 8-byte SSLRequest packet (length 8, code 80877103) and accepts `N` (no TLS) or `S` (TLS offered) as the answer; Redis gets the RESP-encoded `PING` and requires `+PONG`. Neither probe authenticates and neither issues a query, so a healthy probe leaves no trace in the target's journal. All probes behind one request run concurrently under the shared `-timeout` budget.

## Target discovery and the flags the unit passes

- PostgreSQL: one target `127.0.0.1:<services.postgresql.settings.port>` when `services.postgresql.enable` (the repo keeps the nixpkgs default 5432, registered as `postgresql` in `lib/ports.nix`).
- Redis: every enabled `services.redis.servers.<name>`. A server with `port != 0` is probed over TCP at `<bind or 127.0.0.1>:<port>`; a server with `port = 0` is probed over its `unixSocket` path (the binary treats any `-redis` value starting with `/` as a unix socket). A server listening on both transports is probed over TCP only.
- Options: `-listen` (required), `-timeout <n>s`, repeatable `-postgres` and `-redis` targets. The binary also knows `-log-format text|json`; the unit does not set it.

Measured on evo-x2 (`nix eval`, command below):

```
/nix/store/...-infra-health-0.1.0/bin/infra-health -listen 127.0.0.1:8114 -timeout 3s \
  -postgres 127.0.0.1:5432 \
  -redis 127.0.0.1:6379 \
  -redis /run/redis-paperless/redis.sock
```

On this host the two Redis instances are: `redis-immich` (TCP 127.0.0.1:6379; `modules/nixos/services/immich.nix` forces the TCP listener on top of the socket so health checks can reach it, bind 127.0.0.1) and `redis-paperless` (created by the nixpkgs `services.paperless` module, port 0, socket `/run/redis-paperless/redis.sock`). These ports appear in the ExecStart as outbound probe targets only; the bridge never listens on them and nothing else should probe them directly (see the coverage exemption below).

## Unix socket access

The unit runs as `DynamicUser` (a fresh ephemeral user per start) plus `SupplementaryGroups` naming every enabled Redis server's group (here `redis-immich` and `redis-paperless`). That membership is the only way in: the nixpkgs Redis module creates the socket 0660 inside a 0750 runtime directory, both owned by the server's group. Without the supplementary group the socket dial fails with `connect: permission denied`, `/redis` answers 503 permanently and the Redis check plus the tile dot read red while both caches are perfectly healthy. Querying the route needs no privilege: `/redis` is plain unauthenticated HTTP on loopback and the bridge dials the socket under its own unit identity. Only a binary run by hand from an operator shell fails with `connect: permission denied` on the paperless socket (`lars` is in no redis group); that is the access design, not a bridge bug. `RestrictAddressFamilies` carries `AF_UNIX` for this dial and `AF_INET`/`AF_INET6` for the loopback listener and TCP targets.

## Unit shape

- `wantedBy = multi-user.target`; loopback-only listener, so nothing to wait for at boot.
- `before = gatus.service`, so Gatus's first checks find the bridge listening.
- `startLimitBurst = 5`, `startLimitIntervalSec = 300` (the fleet rule for every service).
- `onFailure` = `notify-failure@%n.service` (desktop toast on crash).
- `harden { MemoryMax = "64M" }`: MemoryMax 64M with the derived MemoryHigh throttle at 80% (53,687,091 bytes), CPUQuota 200%, ProtectSystem full, ProtectHome true, NoNewPrivileges, empty capability set.
- `serviceDefaults { }`: Restart always, RestartSec 5s.
- `ioTier.service`: best-effort I/O priority 4.
- Stateless: no StateDirectory, no secrets, no configuration file.
- Measured 2026-12-07 on evo-x2: resident set about 3.2 MB against the 64M ceiling.

## Gatus checks

The `services.integration.infra-health` registry entry (`vHost.layer = "none"`: loopback only, no subdomain, no DNS record) declares three checks in Gatus's default "Infrastructure" group, interval 60s, conditions `[STATUS] == 200` and `[BODY] == pat(*ok*)`, each with a Discord alert description:

1. **Infra Health Bridge** on `/healthz`: the bridge itself. When this one fails together with the two target checks, the bridge is the fault and the databases may be fine. Alert directs to `systemctl status infra-health` and `journalctl -u infra-health -n 50`.
2. **PostgreSQL** on `/postgres`: PostgreSQL not accepting connections on loopback, which means every database-backed service (Immich, Paperless, Forgejo, Pocket ID) is failing or stalling. The 503 body names the failing target. Alert directs to `journalctl -u postgresql -n 50`.
3. **Redis** on `/redis`: a Redis instance is down (Immich's breaks the ML pipeline and caching; Paperless's stalls the document task queue). The 503 body names the instance. Alert directs to `journalctl -u redis-immich -u redis-paperless -n 50`.

Diagnosis rule: target check red while the bridge check is green means the target is down; both target checks and the bridge check red together means suspect the bridge first. The entry also sets `monitored = true`, so system-health watches the unit itself (state, restart, crash-loop metrics) with no tile, vHost or backup of its own.

**TCP fallback (bridge disabled only):** `modules/nixos/services/gatus-config.nix` keeps a bare `Redis` check on `tcp://127.0.0.1:6379` with `[CONNECTED] == true`, 60s interval and a Discord alert about Immich's ML pipeline and caching, but only while `services.infra-health.enable` is false. It proves a socket accepts connections, covers the Immich instance only, and never covers PostgreSQL (no check at all without the bridge). Enabling the bridge removes it; the registry checks take over.

## Port registry and gatus-coverage exemption

`lib/ports.nix` carries `infra-health = 8114` (the loopback listener) and `postgresql = 5432` (the nixpkgs default the registry owns, present because the bridge dials it as an outbound target); `redis = 6379` covers the Immich instance. The module declares `services.gatus-coverage-audit.allowPorts` for the PostgreSQL port and every TCP Redis port: those ports appear in this unit's ExecStart only as outbound probe targets, Gatus reaches them through the bridge's own routes, and a direct Gatus probe would be a weaker duplicate. Without the exemption the audit would demand direct Gatus coverage for them.

## PapDashboard tiles

The default "Infrastructure" group in `modules/nixos/services/papdashboard.nix` carries two tiles that use the bridge as their probe URL: PostgreSQL ("Database Server", `postgres.png`, `checkUrl` `/postgres`) and Redis ("Cache (Immich, Paperless)", `redis.png`, `checkUrl` `/redis`), both resolving to `http://127.0.0.1:8114/...` when the bridge is enabled and to null when it is not. Both are monitored-only tiles: `checkUrl` set, no `href`, so the card is not a link (it carries the MANUAL chip) but it is probed server-side every 30s like any linked tile and reports a real dot (up = the route answered below 500; a bridge 503 is a red dot). Without the bridge the tiles have no URL at all: never probed, rendered without a dot. Gatus owns alerting on the same routes.

## Post-deploy check (section 27)

`scripts/post-deploy-check.sh` section 27 ("Infra health bridge") runs only when the unit is enabled, and takes the port from this generation's integration manifest under the name `infra-health`. It then:

- checks the unit: PASS `Infra health bridge unit - active`, or FAIL `Infra health bridge unit - not active` (pointing at `journalctl -u infra-health -n 50`);
- curls `/healthz`, `/postgres` and `/redis` with a 10s budget each: PASS `Infra health bridge <route> - answers 200 (every target behind it answered)`, or FAIL `Infra health bridge <route> - answers <status>: <body>` with the failing-target line printed into the deploy log; the FAIL text notes that a 000 or an empty 503 means the bridge itself is down;
- skips with `Infra health bridge - port name 'infra-health' not in this generation's manifest` when the manifest predates the port, and with `Infra health bridge - not deployed (enable services.infra-health)` when the unit is disabled.

## Verify by hand

From the repo root (flake eval, rendered truth):

```
nix eval --raw .#nixosConfigurations.evo-x2.config.systemd.services.infra-health.serviceConfig.ExecStart
nix eval --json .#nixosConfigurations.evo-x2.config.services.gatus.settings.endpoints \
  --apply 'endpoints: builtins.filter (endpoint: builtins.elem endpoint.name ["Infra Health Bridge" "PostgreSQL" "Redis"]) endpoints'
```

The first prints the ExecStart shown above; if it disagrees with the flags documented here, the runbook is stale. The second lists the three registry checks with their group, interval and conditions.

From the host (routes are loopback-only, no auth, no TLS):

```
curl -sS http://127.0.0.1:8114/healthz
curl -sS http://127.0.0.1:8114/postgres
curl -sS http://127.0.0.1:8114/redis
```

`ok` means every target behind the route answered. A 503 body names the failing target. The three curls work for any local user: the route is plain unauthenticated HTTP and the running unit does the dialing under its own identity. A `connect: permission denied` on the paperless socket happens only when the binary is started by hand from an operator shell, which is in no redis group; trust the deployed unit's verdict instead.

Build and test the Go package:

```
nix build .#infra-health   # runs go test ./... in the check phase (measured 28 s)
cd pkgs/infra-health && go test ./...   # quick iteration without the Nix build
```

`pkgs/infra-health.nix` sets `checkFlags = [ "./..." ]` because the default check phase would only test `cmd/`; the flag pulls in the probe and server tests too.

## Rollback

Set `services.infra-health.enable = false` in `platforms/nixos/system/configuration.nix` and redeploy. The unit, the three registry checks, the coverage exemption and the tile probe URLs all disappear with it; Gatus falls back to the bare TCP Redis check (Immich instance only), PostgreSQL loses its only health check, the PapDashboard tiles render without dots, and post-deploy section 27 reports the skip line. There is no state to clean up.
