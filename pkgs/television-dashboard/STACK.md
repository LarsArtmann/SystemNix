# STACK — television-dashboard

> The deliberate foundation of the owner's television screen: every significant
> dependency was chosen, not accumulated. Written 2026-12-19 by hand along the
> stack-selection skill (profile: one-page HTTP service inside the Nix flake).
> This is a LIVING document: update the row when the reason changes, delete the
> row when the dependency goes. `stack-selection/scripts/stack-drift-check.sh`
> reads this file: every direct `github.com/larsartmann/*` requirement needs a
> row (there is none today).

## Profile

| Axis         | Answer                                                                                                              |
| ------------ | ------------------------------------------------------------------------------------------------------------------- |
| Shape        | HTTP service (one page, one event stream, four button routes) with two clients (Home Assistant REST, Open-Meteo)     |
| Domain       | The screen of the television in the living room: time, weather, a ledger of readings, a handful of buttons          |
| Persistence  | None: the screen is rebuilt from Home Assistant every two seconds                                                   |
| Interfaces   | HTTP page plus server-sent events; JSON for four button routes; Prometheus text for `/metrics`; flags from Nix       |
| Scale target | One browser (the television), a second at most from a laptop on the LAN                                             |
| Constraints  | Built inside the SystemNix flake: no private module, no network at build time beyond the module proxy, Go 1.27      |

## Chosen foundation

| Category           | Choice (first-party = ★)                     | Why this, not that                                                                                                                                                        | Owning skill / docs                         | Revisit when                                                |
| ------------------ | -------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------- | ----------------------------------------------------------- |
| Service base       | Standard library only (`net/http.ServeMux`)  | See "Deliberately excluded": the fleet default (★ go-appkit) is declined for this one service with a written reason below                                                               | how-to-golang "Choosing an HTTP router"     | A second screen, or the service needs tracing or a config file |
| JSON               | `encoding/json/v2`                           | In the standard library since Go 1.25; every third-party JSON library is superseded by it (how-to-golang policy)                                                          | how-to-golang                               | Never, short of a standard-library regression                 |
| Logging            | `log/slog`                                   | Journal-friendly text or JSON, read by journald and SigNoz; logrus and zerolog are banned                                                                                                 | how-to-golang                               | Never                                                       |
| Time zones         | `time/tzdata` (embedded)                     | Home's zone by name wherever the binary runs, also in a build sandbox without zone files                                                                                                 | Go standard library                         | Never                                                       |
| Tests              | `testing`, table-driven, `httptest`          | Pure functions want tables, the routes want a real server in-process; testify is banned; Ginkgo adds a framework to a package of nine files                              | how-to-golang "Choosing a testing approach" | The package grows a behaviour specification worth a suite    |
| Page               | One HTML file, one stylesheet, one script    | No build step: the three files are embedded and served as they are written (see "Deliberately excluded": templ, Tailwind)                                                 | modern-web-guidance skill                   | The page needs components or a second view                  |
| Font               | Inter (nixpkgs), embedded by the Nix package | The typeface of the owner's desktop; served from the binary so the page needs no font service                                                                                          | `pkgs/television-dashboard.nix`             | Never                                                       |
| Metrics            | Prometheus text format, written by hand      | Three gauges and one counter in the text format node_exporter and Prometheus read; the client library would be the package's first dependency                             | how-to-golang                               | A fifth metric, or labels beyond the outcome                |
| Reverse proxy, TLS | Caddy in front (SystemNix module)            | The service listens on loopback; Caddy owns the certificate, HTTP/2 and the outer security headers at `tv.<domain>`                                                       | `docs/agents/sso-dns.md`                    | Never                                                       |

## Deliberately excluded

| Candidate                              | Reason                                                                                                                                                                                                                                                                 |
| -------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ★ go-appkit (`preset` spine)           | Fleet default for a new Go HTTP service (owner ruling 2026-11-21), declined for this service: it is built into the SystemNix flake, where every Go module dependency becomes a fixed-output derivation the deploy gate has to realise (the stale `vendorHash` domino of October and November 2026). The spine's answers map to needs this service does not have: configuration is the Nix module's command line, wiring is nine files, health and readiness are two routes of eight lines. Revisit when it grows a second screen, a config file or tracing. |
| ★ httputil                             | The policy for HTTP middleware. This service has one middleware, a ten-line panic recovery; Caddy in front owns the security headers, rate limits and request ids. The import would be the module's first dependency (see above).                                               |
| OpenTelemetry SDK                      | "Observability from day one" is met with `slog` to the journal and the Prometheus text of `/metrics` (ready, snapshot version, open streams, buttons by outcome); a trace of a two-second poll has no reader. Depended on, the SDK would bring the build problem above.             |
| templ, Tailwind                        | The page must load in the browser of a television, which is older than the owner's desktop: features of Chromium 79 and later only, no module script, no build step. Three embedded files with a stylesheet budgeted in `vh` are the whole page.                            |
| cmdguard                               | Five flags, written once by the Nix module and never typed by a person; the standard `flag` package names what is missing.                                                                                                                                          |
| koanf (or any config library)          | There is no config file: the layout is one JSON file rendered by Nix, read with `encoding/json/v2` and validated at start.                                                                                                                                            |
| ★ go-branded-id, business types        | Entity ids come from Home Assistant and are checked by one regular expression at the boundary; the service has no ids of its own.                                                                                                                                     |
| Prometheus client library, go-kit      | Four metrics in the text format; the exposition is forty lines.                                                                                                                                                                                                       |
| WebSocket (Home Assistant's live API)  | A picture every two seconds from the REST API is enough for a screen nobody touches, and it keeps the service free of a reconnecting state machine.                                                                                                                      |
| Ginkgo/Gomega                          | Table-driven tests fit the pure functions, `httptest` fits the routes; no behaviour specification exists to write in Given/When/Then.                                                                                                                                 |
| testify                                | Banned by how-to-golang.                                                                                                                                                                                                                                               |

## Wiring order

1. `go.mod` with Go 1.27 and no requirements: nothing to fetch, so the Nix package builds with `vendorHash = null`.
2. `pkgs/television-dashboard.nix` (`buildGoModule`, tests in `checkPhase` with `checkFlags = [ "./..." ]`, the font file beside the binary).
3. `modules/nixos/services/television-dashboard.nix`: options, the layout file, the token file, the unit, Caddy's vHost, the registry entry.
4. `buildflow` for lint and format of the Go files (the package has no `.buildflow.yml` of its own; it runs from the repository's).

## Decision log

- 2026-12-20 — `encoding/json/v2` needs Go 1.27 in Nix: nixpkgs' `go_1_26` (1.26.12) keeps the package behind its build tag, so the module floor is 1.27 and the package builds with `buildGo127Module` (the sibling packages in the tree are on 1.26 and json/v1).
- 2026-12-19 — Foundation written down after the code: the service was built standard-library-only from its first line (the hermetic-build reason above), the tests with `testing` and `httptest`. The fleet default (go-appkit) is declined here, in writing, for the first time in this repository; the owner has not ruled on this decline.
