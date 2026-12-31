## What

`modules/nixos/services/dashboards/` holds 11 dashboards. Eight are host/infra and stay here: `overview`, `gpu`, `caddy`, `gcp`, `pool-storage`, `rpi3-dns`, `telemetry-coverage`, `traces`. Three monitor LarsArtmann project code and should come from the project that emits the metrics:

| File here                         | Project                       | State                                                                                                                                                                                                               |
| --------------------------------- | ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `ai-meter.json` (55 panels)       | `LarsArtmann/ai-meter`        | the project already ships `nix/signoz/ai-meter.json` (58 panels) behind `lib.signoz.dashboard { costs }` and `lib.signoz.dashboardTemplate`; this tree still renders its own copy through `_ai-meter-dashboard.nix` |
| `browser-history.json` (7 panels) | `LarsArtmann/browser-history` | only here; filed as LarsArtmann/browser-history#30                                                                                                                                                                  |
| `dns.json` (10 panels)            | `LarsArtmann/dnsblockd`       | only here; filed as LarsArtmann/dnsblockd#59                                                                                                                                                                        |

## Why

The ai-meter pair is the live proof of the failure. The project's copy gained the "Window (24h)" section (Window Calls, Window Tokens) and this tree's copy, last changed 2026-11-28, did not, so the provisioned dashboard is three panels behind the code it describes. `_ai-meter-dashboard.nix` (198 lines) and the project's `render-dashboard.nix` are also two implementations of the same `BreakdownCost` formula, kept in step by hand.

A dashboard encodes what the emitting code means; it drifts exactly when it lives away from the families it reads.

## Steps

- [ ] ai-meter: set `services.ai-meter.dashboard = inputs.ai-meter.lib.signoz.dashboard { costs = cfg.costs; }`, delete `_ai-meter-dashboard.nix` and `dashboards/ai-meter.json`, and drop the local-template fallback in `_signoz-alerts.nix`. Keep the UUID pin, the viewer page and the provisioner.
- [ ] browser-history and dns: once their flakes export `lib.signoz.dashboardTemplate`, wire the same way and delete the two local JSONs.
- [ ] Keep `lib/signoz-dashboard-lint.nix` and the post-deploy drift check (`scripts/lib/signoz-dashboards-drift.sh`) over whatever set is rendered.

## To verify

`nix flake check`; the `signoz` provisioner converges; `scripts/post-deploy-check.sh` prints "N of N live dashboards equal their files"; and the ai-meter Window (24h) panels render live, which they cannot today.

💘 Generated with Crush
