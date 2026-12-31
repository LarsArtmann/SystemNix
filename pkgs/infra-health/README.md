# infra-health

A loopback HTTP health bridge for infrastructure that speaks no HTTP. Gatus and the dashboard tiles read plain HTTP, while PostgreSQL and Redis answer only their own protocols, and a bare TCP connect proves nothing beyond an open port. This daemon speaks one protocol sentence per target itself and turns the verdict into HTTP: 200 with the body `ok` when every probed target answered, 503 with one line per failing target when one did not. It is a stateless single binary, standard library only, with no dependencies to vendor (`vendorHash = null` in `pkgs/infra-health.nix`). How the host wires the unit into systemd, Gatus and the dashboard is the runbook's subject: [docs/services/infra-health.md](../../docs/services/infra-health.md). This file documents only the binary.

## Flags

| Flag          | Default        | Meaning                                                                                                                                                        |
| ------------- | -------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `-listen`     | none, required | `host:port` for the HTTP listener. Starting without it prints `-listen is required` and exits 1                                                                |
| `-postgres`   | none           | one PostgreSQL `host:port` to probe. Repeatable: one flag per target                                                                                           |
| `-redis`      | none           | one Redis `host:port` to probe. Repeatable: one flag per target. A value starting with `/` is a unix socket path and is dialed as a unix socket instead of TCP |
| `-timeout`    | `3s`           | Go duration. The probe budget shared by every probe behind one request                                                                                         |
| `-log-format` | `text`         | `text` or `json`. Any other value is rejected at startup                                                                                                       |

An empty or blank target value is rejected, and an unknown flag aborts with the standard `flag` package error.

## Routes

| Route           | Probes                        | Healthy answer | Unhealthy answer                 |
| --------------- | ----------------------------- | -------------- | -------------------------------- |
| `GET /postgres` | every `-postgres` target      | 200, body `ok` | 503, one line per failing target |
| `GET /redis`    | every `-redis` target         | 200, body `ok` | 503, one line per failing target |
| `GET /`         | all targets of both kinds     | 200, body `ok` | 503, one line per failing target |
| `GET /healthz`  | nothing, bridge liveness only | 200, body `ok` | never probes a target            |

Every answer on every route carries the headers `Content-Type: text/plain; charset=utf-8` and `Cache-Control: no-store`, so no cache may keep an older verdict. A failing answer names each failing target on its own line, in the order the targets were given, newline terminated, for example `postgres://127.0.0.1:5432: dial tcp 127.0.0.1:5432: connect: connection refused` or `redis:///run/redis.sock: read PING reply: ...`. A route with no targets configured answers 200: nothing behind it can fail. Unknown paths get Go's default 404 and non-GET methods get 405.

## The probes

Each probe opens one connection, sends one request and reads the smallest reply that proves the protocol, then closes the connection. Neither probe authenticates and neither issues a query.

PostgreSQL receives the 8-byte SSLRequest packet (length 8, code 80877103). A server that accepts connections answers a single byte, `N` (no TLS) or `S` (TLS offered); any other reply, including a Redis `+PONG` from the wrong port, is a failure.

Redis receives the RESP-encoded `PING`. A server reachable without a password answers the simple string `+PONG`; an error reply such as `-NOAUTH Authentication required.` is a failure, so a password-protected Redis reads as down.

All probes behind one request run concurrently under one shared budget, the `-timeout` value: the budget belongs to the request, not to each probe. A probe that runs without a context deadline falls back to a 3-second budget of its own, so that no probe can ever hang.

## Logging

The binary logs to stderr with `log/slog` at Info level: one `listening` line at startup naming the listen address and the configured PostgreSQL and Redis targets, and one `shutting down` line when a signal arrives. `-log-format text` (the default) prints one key-value line per record, `msg=listening addr=127.0.0.1:8114`; `-log-format json` prints one JSON object per line, `{"msg":"listening","addr":"127.0.0.1:8114"}`. A startup error goes to stderr as `infra-health: <reason>` and ends the process with exit code 1.

## Shutdown

SIGTERM and SIGINT stop the listener: the process stops accepting connections and gives in-flight requests a 5-second budget to finish, then exits. A second signal after the first falls through to Go's default handling and ends the process at once instead of waiting for that budget.

## Tests

- `cmd/infra-health`: `TestParseConfig`, `TestRunRejectsBadInput`, `TestNewLoggerEncodings`, `TestServeStopsWhenItsContextIsCancelled`.
- `internal/probe`: `TestPostgreSQL`, `TestRedis`, `TestTargetStringAndUnknownKind`, `TestRunAllKeepsOrderAndCounts`.
- `internal/server`: `TestRoutes`, `TestRoutesReportFailures`, `TestNoTargetsIsHealthy`, `TestPostOnly`.

The Nix build runs the Go tests of every package because `pkgs/infra-health.nix` sets `checkFlags = [ "./..." ]`; the default check phase would test only `cmd/` and miss the probe and server tests. The package has no dependencies (`vendorHash = null`), so there is nothing to vendor.

## Build, test, lint

`nix build` and `buildflow` run from the repository root, `go test ./...` from the package directory `pkgs/infra-health`:

```sh
nix build .#infra-health --no-link
go test ./...
buildflow -s 'golangci-lint@pkgs/infra-health' --format finding
```
