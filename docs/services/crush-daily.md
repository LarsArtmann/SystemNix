# crush-daily (AI development insights)

**Service:** `services.crush-daily` — `modules/nixos/services/crush-daily.nix` is the SystemNix hardening overlay over the upstream flake module (the input owns `enable`, timers, `dataDir`, `runAsUser`). Port 8081 (`lib/ports.nix`), loopback. URL: `daily.<domain>` (**Layer 2 protected** via the registry — the UI has no native auth). DNS `daily`. Part of the crush ecosystem — parent runbook: [crush.md](./crush.md).

Daily collector over the user's crush session DBs (`~/.local/share/crush/.crush`) + repo checkouts, producing AI-summarized development insight reports served as a web dashboard.

## What it serves

| Route          | Auth                    | What                                                                                                              |
| -------------- | ----------------------- | ----------------------------------------------------------------------------------------------------------------- |
| `/`            | forward-auth / open LAN | Report dashboard                                                                                                  |
| `/chat`        | forward-auth / open LAN | Conversational assistant grounded in the collected days (needs the LLM key; 404 when chat is disabled or unkeyed) |
| `/api/health`  | none (loopback)         | Gatus "Crush Daily" (5m, 200 + <1s)                                                                               |
| `/api/reports` | forward-auth / open LAN | JSON report list (deploy smoke probes it — pass `--compressed`, the API answers gzip)                             |

## Ops

- **Runs as the primary user** (`runAsUser` in configuration.nix) — the default upstream system user cannot traverse `/home/<user>` (mode 0700), so the collector saw `projects=0` forever. With `runAsUser` set, a `+`-privileged ExecStartPre chowns the dataDir to that user — the migration MUST stay `+`-prefixed (unprivileged it SIGSYS'd at every boot on `fchownat`, then EPERM'd even unfiltered).
- **System-user mode** (runAsUser null — other hosts) — tmpfiles open the traversal path (0750) and the unit gets `SupplementaryGroups = users` + `ReadOnlyPaths` on the session DB dir.
- **LLM key** — sops `crush-daily.yaml` `synthetic_api_key` → `crush-daily-env` template (`CRUSH_DAILY_LLM_API_KEY`, owner `primaryUser:users` 0400; rotation restarts the unit). The upstream binary hits the Synthetic provider.
- **OTel** — `OTEL_EXPORTER_OTLP_ENDPOINT=localhost:4318` (OTLP/HTTP); registered in signoz-coverage with the standard 26h budget (26h rides in the shared expectations block — see signoz-coverage.nix).
- **Resource shape** — MemoryMax 1G / GOMEMLIMIT 768MiB, TimeoutStartSec 3min, StartLimit deliberately 3/60s (upstream cadence self-heals).
- **DB backup** — `crush-daily-backup.timer` (upstream: `OnCalendar=daily`, `Persistent=true`) dumps `/var/lib/crush-daily/crush-daily.db` to `/mnt/pool/backups/crush-daily` (`crush-daily-YYYYMMDD_HHMMSS.db`, 7-day retention, `RequiresMountsFor=/mnt/pool`); Gatus "Backup Freshness: crush-daily" alerts when the newest dump is older than 25 h. **Consumed-catch-up race (2026-12-01):** the box was off across midnight (2026-11-30 14:40 → 2026-12-01 03:07), so on the next boot `Persistent` replayed the missed run the moment `timers.target` was reached (boot+7 s), before the DAS enumerated; the mount job died on the device unit's 90 s timeout (the pool appeared at boot+104 s), the backup failed with `result 'dependency'`, and the stamp was already written, so nothing replayed it before the NEXT midnight (`pool-usb-recovery` mounted the pool at boot+1m45s but converges daemons only). The dump sat 28 h stale. Fix: the overlay adds `OnBootSec=10min` to the pool-resident timer, a boot-settled second trigger (pinned by `tests/test-crush-daily.nix`). To clear a stale row before a boot: `systemctl start crush-daily-backup.service` (root), or run the unit's `ExecStart` script (see `systemctl cat crush-daily-backup.service`) as the primary user; the freshness row flips on the next 5-min `backup-health-metrics` run.
- **Monitoring** — Gatus "Crush Daily" (registry check) + Homepage tile `daily` (AI group) + onFailure.
- **Chat** — mounted since the chat leg (`chat.enable = true`, `groundingDays = 7` in configuration.nix): every prompt spends tokens on the SAME Synthetic key as the insights, so the vHost's forward-auth is the only gate. Transcripts live in `/var/lib/crush-daily/chat.db` — a separate SQLite file beside the event store, and the backup unit dumps it in the SAME pass (`crush-daily-chat-<ts>.db` artifacts share the `crush-daily-` prefix on purpose: one glob feeds retention, the freshness row and restic-app-dumps). Known sharp edge: the Gatus freshness row follows the NEWEST `crush-daily-*.db` artifact, so a chat leg that silently stopped while the event store kept working would not alert. `/api/health` gains a fourth probe (`chat`: provider wiring + hub + store) once mounted, so a 200 keeps meaning "everything is fine". Stream routes are SSE: `/api/chat/stream` heartbeats every 15s — the global `encode zstd gzip` already excludes `text/event-stream`.

## Related

- [crush.md](./crush.md) — the parent crush runbook: session DBs on the Samsung hot tier, the auth store doctrine, crush-debug
- [signoz.md](./signoz.md) — where its spans land
