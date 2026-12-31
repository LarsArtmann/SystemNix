# dnsblockd Tracking Dial — decision record (owner: Lars)

**Status:** DECIDED 2026-11-29 — owner: "I want dnsblockd in full tracking enabled mode" → evo-x2 runs `FULL`.
**Live state (2026-11-29):** in tree (`1d55d8fe`), NOT LIVE — gen-1035 still runs `METADATA_ONLY`. The evo-x2 toplevel evals green with it (frozen worktree at `f6437ce9`, 1m42s), but the build plan carries `dnsblockd-1bdb26e`, whose build fails (`templ redeclared in this block`; fix row in `docs/todo/upstream.md` → "drop the explicit `github.com/a-h/templ` import"), so no deploy can carry the rung until that lands and the lock re-floats.
**The dial:** `services.dns-blocker.trackingMode` — enum option in `modules/nixos/services/dns-blocker.nix` (module default `METADATA_ONLY`), set per host in `platforms/nixos/system/dns-blocker-config.nix`. Until 2026-11-29 it was a hardcoded `METADATA_ONLY` literal in the render block.
**Guard:** `tests/test-dns-blocker-render.nix` (check `dns-blocker-render`) pins the rendered rung on both hosts, the enum rejections (`NO_TRACK`, unknown rungs), the anti-phantom variant and the decrypt rung warning. That check is red on purpose since the 2026-11-07 gateway disable (decision row "Reconcile the dns-blocker render fixture with the gateway-disable decision"), so these legs are correct but not enforced until it is green again.

## Decision history

| Date          | evo-x2 rung     | Why                                                                                                                          |
| ------------- | --------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| to 2026-11-28 | `METADATA_ONLY` | wrapper pin since the 2026-09-30 max-adoption wave (M09): a privacy stance that kept every per-domain dashboard surface dark |
| 2026-11-29    | `FULL`          | owner decision, taken from the client-page notice "Domains are not recorded in this tracking mode"                           |

rpi3-dns keeps the module default: the failover peer was not part of the decision (an SD-card host with its own write budget — raise it only on its own owner decision).

## What each mode stores (source: `internal/tracking/mode.go`, lock rev `1bdb26e9`)

| Mode                            | Metadata (method, path, IP, user agent) | DNS domain + category | HTTP headers | Payloads |
| ------------------------------- | --------------------------------------- | --------------------- | ------------ | -------- |
| `METADATA_ONLY` (to 2026-11-28) | ✅                                      | ❌                    | ❌           | ❌       |
| `METADATA_AND_DNS`              | ✅                                      | ✅                    | ❌           | ❌       |
| `METADATA_AND_DNS_AND_HEADERS`  | ✅                                      | ✅                    | ✅           | ❌       |
| `FULL` (since 2026-11-29)       | ✅                                      | ✅                    | ✅           | ✅       |

Each rung adds to the one above it; `BLOCKS_ONLY` (blocked events only) sits beside the ladder. `NO_TRACK` is not selectable in this wrapper: the journal WAL is pinned on and upstream rejects that pair at startup (`journal_needs_tracking`).

## Where the rung is actually enforced

- **DNS rows are NOT gated.** `internal/server/dns_observer.go` (`dispatchTrackCommand`) sets `cmd.Domain` on every query and `internal/tracking/service.go` (`toCreateRequestTrackParams`) persists it; `IncludesDNS()` is consulted only by the HTTP middleware (`populateDNSInfo`) and by the dashboard read APIs. **Live 2026-11-29, read-only on `tracking.db`** (`mode=ro`): of the newest 200,000 rows, all written at the persisted rung `2` = `METADATA_ONLY`, all 130,669 DNS rows carry a domain and none of the 69,331 HTTP rows do. The notice "stores no domain names" was therefore never true for DNS rows, and `METADATA_ONLY` → `METADATA_AND_DNS` changes what the dashboard shows, not what lands on disk. Upstream fix: `docs/todo/upstream.md` → "dnsblockd: gate DNS-row domains on the tracking rung, or correct the client-page notice".
- **HTTP rows are gated** — the block page, the temp-allow proxy, decrypted overlay flows, and the dashboard and stats listener's own traffic. `METADATA_AND_DNS_AND_HEADERS` adds request headers with auth, cookie, CSRF and client-IP values replaced by `[REDACTED]` (`internal/validation/headers.go`); `FULL` adds request and response bodies, each truncated at `max_payload_bytes` (upstream default 1 MiB — the wrapper renders no cap).

## Cost of `FULL` on this host

HTTP row profile of the same 200,000-row window (15.3 h, 2026-11-29 01:31 → 16:52), bodies from `response_size_bytes`:

| Path            | Rows   | Avg body | Payload per day |
| --------------- | ------ | -------- | --------------- |
| `/readyz`       | 58,641 | 450 B    | ~40 MB          |
| `/metrics`      | 3,168  | 37 KB    | ~190 MB         |
| `/dashboard`    | 1,817  | 87 KB    | ~250 MB         |
| `/health`       | 1,798  | 9 KB     | ~25 MB          |
| everything else | 3,907  | —        | ~20 MB          |

About 0.5 GB of bodies per day, dominated by the dashboard's own page and by Prometheus scrape bodies. Projection, not a measurement: the journal sidecar mirrors every committed batch, so budget ~1 GB/day raw and ~30 GB at 30-day steady state across both DBs, before zstd (the subvol is `compress=zstd:3`; 332 GB free on 2026-11-29). Re-measure with `df -h /var/lib/dnsblockd` a day after the deploy.

## Verify after the deploy that carries it

1. The running config carries the rung: `rg -o '"tracking_mode":"[A-Z_]+"' "$(tr '\0' ' ' < /proc/"$(pgrep -x dnsblockd)"/cmdline | sed 's/.* -c //' | sed 's/ *$//')"` prints `"tracking_mode":"FULL"` (checked against the live process while it still answered `METADATA_ONLY`).
2. DNS answers again after the restart (the restart pays the known `server_init` cost — gate section in `dnsblockd.md`).
3. New rows land at the persisted rung `5`: `sqlite3 'file:/var/lib/dnsblockd/tracking.db?mode=ro' "select tracking_mode, http_method = 'DNS', domain != '', count(*) from request_tracks where rowid > (select max(rowid) from request_tracks) - 2000 group by 1, 2, 3"` → DNS rows appear as `5|1|1|…` and no `2|…` rung remains among new rows (while live still ran `METADATA_ONLY` the same query answered `2|1|1|…` and `2|0||…`).
4. The client page shows per-domain history instead of the "Domains are not recorded" notice.

## Dialling back

One owner decision, three coupled edits in one change: `trackingMode` in `platforms/nixos/system/dns-blocker-config.nix`, the eval-level `FULL` leg and the YAML assert in `tests/test-dns-blocker-render.nix`. `METADATA_AND_DNS` keeps every per-domain surface lit and drops headers and bodies.
