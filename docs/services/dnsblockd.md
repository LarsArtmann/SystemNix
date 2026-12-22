# dnsblockd (DNS) — Agent Notes

> Module: `modules/nixos/services/dns-blocker.nix`. Body migrated verbatim from AGENTS.md on 2026-10-01 (restructure) — treat the section below as authoritative agent notes for this service.

**DataDir on the Samsung hot tier since 2026-10-14** (`services.hot-db.entries.dnsblockd` — wave 2; runbook `docs/services/hot-db.md`; the QLC original sits shadowed under the mountpoint as soak-end rollback insurance).

**Integration verdict (2026-10-28 architecture review, 3.57/5 "Good" — NOT superb):** operator-grade depth (runbook, measured readiness budget, OOM immunity, 5-layer monitoring, 22 negative-tested assertions, 0 phantom options) capped by one structural decision — `dns-blocker.nix` re-implements the config schema of a service that ships its own NixOS module (`nixosModules.dnsblockd`, 2,224 lines + 2 VM tests) at the rev already locked, so the live config carries **57 of ~110 upstream keys**. Two concrete defects came out of that review: the `dnsblockd-wait-listener` gate polls the **block-page port (:80, TCP)** rather than the DNS contract (:53 UDP+TCP) — FIXED the same day, 2026-10-28: the gate now polls `:53` on UDP+TCP, see the readiness-gate section (the sentence here records the review's finding, not today's code) — and the binary's own `sdnotify.Ready()` (the true readiness signal) is unused because the wrapper forces `Type = "simple"`. Full evidence, scores, and roadmap: `docs/architecture-understanding/2026-10-28_10-18_dnsblockd-integration.html`; queue rows in `docs/todo/services.md`.

## DNS (dnsblockd)

- **dnsblockd is the SOLE DNS resolver on :53** — Replaces unbound entirely. Embedded sdns handles DNSSEC, DoT/DoH, local zones, blocklists. "Sole" is per-host: rpi3-dns runs the same module and serves as the VRRP failover peer — see the second-host coverage section below for what that does and does not page.
- **dnsblockd is oomd-exempt + kernel-OOM-last (2026-09-06)** — `ManagedOOMPreference = "omit"` + `OOMScoreAdjust = -1000` on the unit (nix-daemon critical-infrastructure doctrine; the long-standing P0 closed). It was oomd-killed 730×/day at the old 50%/20s threshold; the 60%/30s threshold + MemoryMax=4G + GOMEMLIMIT=3GiB tamed it, but oomd still ranked it by memory.current under /system.slice PSI >60%/30s. A kill costs ~2min of DNS while the 3.9M-entry blocklist reloads, a kill loop hits StartLimitBurst → dead sole resolver, and DNS death cascades (local zones, deploy-blocking `cache.home.lan` resolution 2026-09-02 class, sev1/Discord alerting blind).
- **Stats API (:9090) wedge under IO starvation — mechanism CONFIRMED 2026-09-06, fix PUSHED and DEPLOYED (corrected 2026-09-13: the earlier "implemented upstream (unpushed)" claim was stale — the cached-response healthHandler is on dnsblockd origin AND is an ancestor of SystemNix lock rev `94c9cb93`, the deployed `dnsblockd-94c9cb9` binary; verified via `internal/server/health.go:97` calling `CachedResponse()` + merge-base ancestry)** — `/health` called `healthProbe.Evaluate(r.Context())` INLINE: go-health's Evaluate runs the tracking-DB `PingContext` synchronously on the request path, and under extreme IO PSI the 4-conn sqlite pool is starved by stalled batch-writer flushes → the handler wedges mid-request (CLOSE_WAIT) for as long as the pool stays starved. Wedged twice (2026-08-27, 2026-09-06); DNS itself kept resolving both times. **2026-09-06 forensics:** SIGTERM 09:15:09 progressed ("stopped data retention cleanup loop" 09:15:19) then hung 80s in batch-writer flush/DB close → `stop-sigterm` timeout → SIGKILL 09:16:39 (unit stats: 1.1G mem peak, 1.5G read/669M written over 2h). NO goroutine dump captured (runbook not used — evidence lost; ALWAYS run `scripts/dnsblockd-goroutine-dump.sh` before restarting a wedged instance). /metrics analysis: its collectors are all in-memory (promhttp over Go/Process/OTel — no DB); the tracking middleware dispatches post-response; the stats server's 30s WriteTimeout kills wedged CONNECTIONS but the handler GOROUTINES leak until the DB unsticks — CLOSE_WAIT pileup is clients closing before the server's 30s. **Upstream fix (dnsblockd, 2026-09-06, in the deployed lock rev):** healthHandler serves go-health's background cache (`CachedResponse()`, refreshed every 1s by the probe loop, each batch bounded by the 5s go-health timeout) instead of inline Evaluate; a staleness guard (>15s = background loop itself wedged) flips the response to 503 + failed database check so monitors see RED instead of a hanging endpoint; no-cache fallback (pre-Start) is one timeout-bounded live eval. Regression tests: burst-requests-serve-from-cache (eval counter must not advance per-request), stale-cache-serves-503-fast, pure degradeStaleHealth table. go-health's own ReadinessHandler already had this cache-first design — only dnsblockd's rich /health bypassed it. No dedicated release tag carries it yet (tag-pinning consumers would miss both this and the OTLP scheme fix; cutting one is tracked in docs/todo/upstream.md). **SUPERSEDED 2026-09-30: upstream v0.9.3 (released 2026-09-30) carries everything — the queued tag-cutting TODO is satisfiable and the tag-pin vs follow-master decision is unblocked; the lock moved past it to `f625cfee` (v0.9.3-73, the 2026-09-30 max-adoption wave; M11 deploy system-810 anchored), a descendant of `94c9cb93`, so both fixes remain deployed (live unit ExecStart = `dnsblockd-f625cfe`, live /health `version = f625cfe`, verified 2026-09-30).** Post-deploy live behavior confirmation (cache-served responses, fast 503 on staleness) still pending — docs/todo/services.md dnsblockd live-probe items. Detection layers that worked 2026-09-06: SigNoz "DNS Blocker Stats API Wedged" rule + `system_dnsblockd_metrics_fresh` gauge + Gatus check. The 2026-08-27 residual (deploy.sh dnsblockd-restart block not firing despite active bridge — unexplained) still stands; do not rely on it. Root driver: the ONE-USB-LINK IO storm class (2026-09-06: uncoordinated parallel agent sessions building/testing through `/mnt/buildcache` + pool sends on one link — IO PSI some avg10 hit 98.9%, load 722, 704 D-threads); heavy jobs must ride the `heavy-job` wrapper (workload-admission.nix), never raw `go test`/`cargo nextest` storms.
- **Max-adoption wave DEPLOYED LIVE 2026-09-30 (lock rev `f625cfee` = v0.9.3-73, plan `docs/planning/archived/2026-09-30_12-13_DNSBLOCKD-MAX-ADOPTION.md`; system-810 anchored)** — six config surfaces shipped at once, all verified in the deployed YAML + guarded by post-deploy smoke probes (config-path greps extracted from the RUNNING unit's ExecStart + a behavioral csrf probe; negative-proven against the pre-wave config `p6s93ln6`): (1) **allowlist persistence** — `allowlist_path = /var/lib/dnsblockd/allowlist` closes the silent data-loss window where every restart dropped manual unblocks; (2) **`csrf_enabled = true`** — block-page forms + unsafe API methods (POST/PUT/PATCH/DELETE) require the double-submit csrf_token; the middleware chain wraps csrf OUTSIDE requireAuth, so a bare `POST /api/allow` answers 403 when armed and 401 when not — do NOT probe the block page for csrf form fields (the template emits csrf_token fields even with csrf disabled); (3) **device/user registry** — `services.dns-blocker.devices` (id/name/ips/group) + `.users` (name/devices) options with eval assertions (caps 256 devices / 16 ips per device, dup ids/IPs, dangling user refs, single-ownership); evo-x2 runs evo-x2/rpi3-dns/lan-router/macbook + user Lars (evo-x2 + macbook) — both original `owner-confirm` markers resolved by the owner: pixel6 (.29, MAC 2e:fd:a5) DECOMMISSIONED 2026-10-01 (entry removed), and the lg-tv guess (.62, Realtek 00:e0:4c) FALSIFIED 2026-10-04: .62 is Lars's MacBook Air via its USB ethernet adapter (the actual LG TV SSCR2 is evo-x2's DP-2 monitor, not a network client) — entry renamed `macbook` + added to user Lars (DEPLOYED — verified live in the running generation's YAML 2026-10-06; Wi-Fi IPs are NOT covered — add them if the Mac roams); historical rows under the old id were re-attributed manually 2026-10-06 (tracking.db: 7,294 `request_tracks` + 1 `device_weekly_snapshots` row `lg-tv`→`macbook`, transactional, residual scan 0; rollback artifact `~/dnsblockd-lg-tv-rename-rollback.json`); (4) **DNS rate limits 50 q/s burst 100** (evo-x2 only — DoS belt; rpi3 stays unlimited as failover); (5) **log sampling 500/100**; (6) **`extraDomains` wiring** — `platforms/common/dns-blocklists.nix` `extraDomains` renders a synthetic `systemnix-extra` hosts-format blocklist appended LAST (consumed by evo-x2 AND rpi3; zero-delta today — all 5 listed domains already blocked — but it is the declarative lever for future one-off blocks). Render contract pinned by `checks.x86_64-linux.dns-blocker-render` (`tests/test-dns-blocker-render.nix`, incl. an anti-phantom `mkForce [ ]` variant asserting the greps actually read rendered output). **tracking_mode stays METADATA_ONLY** — the flip to METADATA_AND_DNS (unlocks Top Domains/Query Log/Likely-Broken/device×domain views; no headers/payloads stored; retention 30d tracks) is owner-gated: decision memo `docs/services/dnsblockd-tracking-dial.md`; flipping requires owner sanction AND a same-commit update of the render test's tracking_mode assertion. Root recursion WORKS without forwarders since upstream `8e598c01` (T299) — the DoT forwarders (Cloudflare + Quad9) are a deliberate owner choice, not a workaround.
- **Operator WAL (journal) enabled in-tree 2026-10-07** — owner decision (the "evo-x2 enablement" open question from dnsblockd's 2026-10-06 WAL landing, its TODO T354/W24 precondition): `journal_enabled: true` + `journal_dsn: /var/lib/dnsblockd/journal.db` in the dns-blocker.nix generated YAML (engine sqlite / durability normal / query-log off / retention 30d ride upstream defaults — the validated sentinels; tracking gate satisfied by METADATA_ONLY > NO_TRACK). The WAL rides BESIDE the tracking tables: `audit_entries` stays the evidence doctrine, NOTHING serves analytics reads from the WAL (the W24 read-model cutover remains owner-gated upstream). Pinned by the render test's python asserts (`tests/test-dns-blocker-render.nix` — journal_enabled/journal_dsn greps on the REAL rendered YAML, the anti-phantom contract) and watched by the SigNoz rule `DNS Blocker Journal Dropping` (`_signoz-alerts.nix`, mirrors upstream `DnsblockdJournalDropping`: `increase(dnsblockd_journal_drops_total[15m]) > 10`; absence-safe — no series until the first drop). Applies to BOTH dns-blocker hosts (evo-x2 + rpi3-dns share the module YAML; rpi3 activates on its next deploy). Inspect: extract the config path from the live unit's ExecStart, then `<dnsblockd> journal status|replay --last N|verify -c <config>` (read-only open, safe on the live DB; `verify` folds WAL↔`audit_entries` parity). `/health` carries a `journal` block; metrics `dnsblockd_journal_appends_total{kind}` / `dnsblockd_journal_drops_total`. Deploy was weather-blocked 2026-10-07 (IO PSI 40-98%, freeze-precursor gate — parallel-session build churn, not this change) — activates on the first successful deploy after the storm; post-deploy live probes (journal.db created, journal status CLI, /health block, appends counter) still pending.
- **Tracking rung = `FULL` since 2026-11-29 (owner decision "full tracking enabled mode"; in tree, deploy pending)** — the rung is the enum option `services.dns-blocker.trackingMode` (module default `METADATA_ONLY`; `NO_TRACK` is not selectable because the WAL is pinned on), set to `FULL` for evo-x2 in `dns-blocker-config.nix`; rpi3-dns keeps the default. What it changes: every per-domain dashboard surface lights up (Top Domains, Query Log, client-page history, Likely-Broken Sites, device × domain), and HTTP flows through the dnsblockd listeners also store redacted request headers plus request and response bodies up to 1 MiB per side. **Finding from the live row probe (read-only `tracking.db`, 2026-11-29):** at the old `METADATA_ONLY` rung DNS rows ALREADY carried every queried domain (newest 200,000 rows: 130,669 DNS rows all with a domain, 69,331 HTTP rows without) — upstream's DNS observer never consulted the rung, only the HTTP middleware and the read APIs did, so the client-page notice "stores no domain names" was false for DNS rows (upstream row in `docs/todo/upstream.md`). Body-volume profile and projection (~0.5 GB/day of bodies, dominated by `/dashboard` and `/metrics` responses): `docs/services/dnsblockd-tracking-dial.md`. Guard: `tests/test-dns-blocker-render.nix`.
- **`dnsIPv6Enabled = false`** — evo-x2 has no global IPv6. Omits IPv6 root servers, avoids 5-15s timeouts.
- **Scoped filter proxy (ADR-0018) wired 2026-10-08, OFF on the host** — `dns-blocker.nix` now exposes `proxyFilterDomains` / `proxyInjectScriptURL` / `proxyInjectStripCSP` / `proxyTLSPassthrough` (upstream contract: ADR-0018 in the dnsblockd repo). Enabling = set `proxyFilterDomains` to registrable-domain suffixes (DNS answers them with the block IP — the "scoped lie"; precedence allowlist > filter > block) + `proxyInjectScriptURL` to the classifier's `/inject/filter.js`. The URL rides the `DNSBLOCKD_PROXY_INJECT_SCRIPT_URL` systemd env var, NEVER the YAML (store is world-readable — same rule as upstream's auth_token); render test pins both halves (`tests/test-dns-blocker-render.nix` item 7). Constraints: requires `dnsBlockResponse = "zero_ip"` (eval assertion mirrors upstream `ErrFilterNeedsAddressResponse` — a lie needs an address); filter domains NEVER TLS-splice (termination on the dnsblockd CA — devices must trust it, already true on evo-x2 via `security.pki.certificates`); the filter set is read at startup, changes restart the service; classifier down fails OPEN (pages render unfiltered, the lie still lands on the working proxy). Feature stays owner opt-in — picking domains + classifier is an owner decision.

**`/etc/hosts` deliberately shadows TWO zone names — not drift, not a second
truth source (pointer added 2026-10-28, plan T19).**
`platforms/nixos/system/networking.nix:37-40` pins `forgejo.home.lan` +
`catalog.home.lan` to `networking.local.lanIP` in `/etc/hosts`. `nsswitch`
resolves `files` BEFORE `dns`, so those two names keep resolving while a
switch restarts or stalls
this resolver — the failure it closes is real and dated: on 2026-10-14
catalog-sync CI runs 84/85 died at 19:07 right after a switch restarted
dnsblockd, then 94/96 died mid-job at 20:15 during the same switch-time
stall. The list is intentionally tiny (names consumed by UNATTENDED jobs);
interactive browsing still resolves through the full dnsblockd zone, so a
name you just added to `dns_local_records` may resolve in a browser while
`getent hosts` on the box still answers from `/etc/hosts`. Diagnose
"resolver says X but the box says Y" by reading `networking.nix` FIRST —
the two host names are the ONLY legitimate case.

**Failover asymmetry (pinned 2026-10-28, plan T13):** `rpi3-dns` imports the
same module but is NOT a clone of evo-x2 — the render test now pins both the
parity and the differences: same `:53` port, same `zero_ip` blocked-answer,
same 82-entry permanent whitelist; DIFFERENT block IP (`.151` vs `.200`, so a
client can tell which resolver answered), filter proxy OFF on rpi3, and
`dnsRateLimitPerSec = 0` (unlimited) so a failover never throttles every
client during an evo-x2 outage. Consequence to remember before enabling
`proxyFilterDomains`: filtered names resolve to the block IP, and on the
failover host there is no proxy behind it — the "scoped lie" becomes a
connection failure instead of a block page. Enable filtering on both hosts or
accept that a failover degrades it. Asserted at EVAL level only: rpi3 is
aarch64, which this x86_64 host cannot build a rendered config for.

**Block-page listener vs dashboard (2026-12-05, issues #148/#149):** `zero_ip` is upstream's historical name for the
ADDRESS answer. A blocked name resolves to `dns_block_ip` (`.200` on evo-x2, `.151` on the Pi), never to 0.0.0.0, and
that address serves the block page on `blockPort`/`blockTLSPort`. The module opens both TCP ports itself
(`openFirewall`, default on): rpi3-dns had bound `.151:80/443` and dropped both from 2026-12-04 to
2026-12-06. The block listener serves the block page and its four visitor form endpoints only
(`/api/allow|revoke|report|csp-report`). The dashboard, `/stats` and the admin API live on the stats listener, which the
module pins to `127.0.0.1` (`stats_addr`). A status code read on the block listener proves nothing: it answers 200 with
the block-page HTML for every path, `/dashboard` and `/api/dashboard-data` included (live on rpi3-dns 2026-12-05).

**Exporter + freshness observer (2026-10-28, plan T05/T14):**
`dnsblockd-otel-observer` (oneshot + 60s timer) samples the stats API and
writes `dnsblockd-freshness.prom` into the node_exporter textfile dir, so two
things SigNoz structurally cannot report become visible out-of-band:

- `dnsblockd_otel_export_broken` — set when
  `dnsblockd_otel_errors_total` (the real metric name; the `/health` JSON
  field is `otelInternalErrors`, and the queue's earlier
  `dnsblockd_otel_internal_errors` spelling matches nothing on `/metrics`)
  moved since the last sample. This is the dead-collector signature: during
  the 2026-10-27→28 collector outage the counter climbed ~1/min while SigNoz
  saw nothing, because the exporter reporting it was the thing that was dead.
- `dnsblockd_otel_observer_ok` — 0 when the stats API could not be sampled.
  Fail-closed: a blind sample also sets `export_broken 1`, so the Gatus check
  cannot silently pass on stale gauges.
- `dnsblockd_blocklist_age_seconds` / `..._refresh_stale` — seconds since the
  LOADED blocklist SET last changed (the observer hashes the list and keeps
  the first-seen epoch under `/var/lib/dnsblockd-otel/`; Nix store mtimes are
  always 1, so file age is meaningless). Stale means "nobody has run
  `scripts/dns-update.sh` in 30 days", which is the only refresh mechanism —
  deliberately manual, because it edits SRI hashes that need a commit and a
  deploy, so the metric is the alarm rather than a timer that auto-commits.

Both ride `services.integration.dnsblockd.checks` (Gatus "DNS Blocker OTel
Export" 60s, "DNS Blocker Blocklist Freshness" 5m) and read
`http://127.0.0.1:9400/metrics`. Verified by running the SHIPPED script text
against the live stats API: healthy → `observer_ok 1` with age tracking from
0; set backdated 40 days → `refresh_stale 1`; dead stats port →
`observer_ok 0` + `export_broken 1`. First live sample (pre-deploy, 2026-10-28)
already reported `export_broken 1` — the collector is down, see
`docs/todo/monitoring.md` SEV1.

**CA rotation (the two-places-one-CA rule; guard added 2026-10-28):** the
dnsblockd CA exists twice by necessity — a PEM inlined into
`security.pki.certificates` (`platforms/nixos/system/dns-blocker-config.nix:244`,
so this host trusts it) and the sops secret
`dnsblockd_ca_cert` that the block-page/filter proxy terminates TLS with.
Parity was verified byte-identical 2026-10-28 (SHA-256
`EE:A9:E1:…:49:88`, CN `dnsblockd-CA`, valid to 2036-04-12) and until then
was enforced by NOTHING: a one-sided edit silently breaks browser trust,
and with it the ADR-0018 scoped lie that only works while devices trust that
CA. `post-deploy-check.sh §22` now compares them every deploy
(`scripts/lib/ca-parity-smoke.sh`): missing CA in the bundle → FAIL (the
trust side lost the rotation), a DIFFERENT `dnsblockd-CA`
also trusted → FAIL (a retired key keeps trust, so a leaked old key still
MITMs), identical as one plain + one p11-kit TRUSTED block → PASS (the
documented buildcatrust steady state below), ANY other copy shape (two
plain, two TRUSTED, three or more) → WARN (a REAL second writer — hunt it),
inside 90 days of expiry → WARN. The verdict classifies the SHAPE, not the
copy count: 2 copies is both the steady state and a second writer, so a
count-only verdict is blind to exactly the case it was built for (since
2026-12-15; a documented steady state is not a warning, and a WARN that
fires on every deploy teaches the operator to skip the line).

Rotating therefore means ONE commit touching BOTH sides plus the sops
re-encrypt, then a deploy, then `nix run .#post-deploy-check` — the §22
verdict is the proof, not the deploy exit code. Verify by hand with:

```console
openssl x509 -in /run/secrets/dnsblockd_ca_cert -noout -fingerprint -sha256
openssl crl2pkcs7 -nocrl -certfile /etc/ssl/certs/ca-certificates.crt \
  | openssl pkcs7 -print_certs -noout | grep -A1 'CN=dnsblockd-CA'
# duplicate-counter (buildcatrust double-emission, resolved 2026-10-30):
# the total body count is 2 in the steady state, but 2 is also what a second
# writer produces — count the SHAPES, which is what the §22 verdict does:
grep -c 'MIIFSzCCAzOgAwIBAgIUDqspDh2XW' /etc/ssl/certs/ca-certificates.crt
# ...and that the CA's own copy is one PLAIN + one TRUSTED block (the awk in
# scripts/lib/ca-parity-smoke.sh does exactly this, keyed on the CA's DER):
awk '/-----BEGIN TRUSTED CERTIFICATE-----/{k="t";next}
     /-----BEGIN CERTIFICATE-----/{k="p";next}
     /-----END (TRUSTED )?CERTIFICATE-----/{k="";next}
     k&&/^MIIFSzCCAzOgAwIBAgIUDqspDh2XW/{n[k]++}
     END{printf "plain=%d trusted=%d\n", n["p"], n["t"]}' \
  /etc/ssl/certs/ca-certificates.crt
```

Fixture harness: `bash scripts/test-ca-parity-smoke.sh` (10 legs, real
certs), also a flake check (`checks.dnsblockd-ca-parity-selftest`).
Live state 2026-10-28: WARN — trusted and identical, but the bundle carries
the same CA **twice**. **Second writer IDENTIFIED 2026-10-30: it is nixpkgs
itself, not a second repo source.** `nixos/modules/security/ca.nix`
implements `security.pki.certificates` as
`pkgs.cacert.override { extraCertificateStrings = <the inline PEM>; }`, and
the resulting nss-cacert build (buildcatrust) emits each extra input cert
TWICE into its `ca-bundle.crt`: once as a plain `BEGIN CERTIFICATE` block
(preceded by the p11-kit name line `cn=dnsblockd-CA:eea9e1be`) and once as a
`BEGIN TRUSTED CERTIFICATE` block carrying p11-kit trust rules
(serverAuth/clientAuth/codeSigning). Both copies live in ONE store file
(`/etc/ssl/certs/ca-certificates.crt` → the
`mzg0gm78…-nss-cacert-3.126` output; `grep -c` on the CA base64 prefix → 2,
DER fingerprints identical `EE:A9:E1:…:49:88`); the
`ca-no-trust-rules-bundle.crt` sibling carries it exactly once, confirming
the duplication is the trust-rules bundle's emission, not app-side. Repo
consequence: rotation still touches exactly ONE inline entry — the duplicate
regenerates identically on every rebuild, needs no action, and the §22
shape verdict remains the durable tripwire if a future nixpkgs change ever
makes the copies diverge or adds a third. Re-verified live 2026-11-03 (grep
count 2, fingerprints identical `EE:A9:E1:…:49:88`, `cn=dnsblockd-CA:eea9e1be`
name line present) and again 2026-12-15, when the §22 verdict moved from WARN
to PASS on the pair shape: 1 plain block (bundle line 7892) + 1 p11-kit
TRUSTED block (line 7928), both the same DER, one `cn=dnsblockd-CA:eea9e1be`
name line, so the deploy report's line reads `PASS dnsblockd CA parity - trust
anchor == serving CA (…): one plain + one p11-kit TRUSTED copy, the documented
buildcatrust steady state`.

- **Block-page PHANTOM-200: a "blocked" domain answers HTTP 200 with the block-page HTML — API clients fail with JSON-parse errors, never network errors (found live 2026-09-29 on `monitoring.googleapis.com`)** — blocklists classify parts of `googleapis.com` as telemetry; the SigNoz GCP integration's scrapes hit the block page until the domain was whitelisted in `platforms/common/dns-blocklists.nix`. When an HTTPS API integration mysteriously returns HTML: `dig +short <host> @127.0.0.1` — the block IP (192.168.1.200) vs a real answer is the whole diagnosis. **Second instance found live 2026-10-14:** GeoMetrikks's default public-IP echo `api64.ipify.org` (HaGeZi telemetry category) returned the block page, breaking the app's JSON parse → its `map-home-undetected` advisory; `ipify.org` is now whitelisted in `dns-blocklists.nix`.
- **Wildcard `*.home.lan` RESOLVES since 2026-10-12** (dnsblockd `d5a22a4b` fixed RFC 4592 lookup + owner-name synthesis; configured-but-dead 2026-10-07→10-12 while LocalZoneStore was exact-match only) — unknown zone names answer with the server IP so Caddy's `https://*.home.lan` catch-all serves the branded 404; exact records and the apex still win. Consequence (2026-10-17, live-diagnosed): any client with search-domain completion resolves FAILED public names (offline, or typo'd/NXDOMAIN while online) onto this host through the wildcard — evo-x2 + rpi3-dns therefore dropped the `search` line from their managed resolv.conf (`dns-resolver.nix`, 2026-10-17; bare-label typing like `ping forge` no longer resolves there, measured usage zero; TLS bare-label SNI never worked anyway). Other LAN clients (MacBook) own their resolver config — owner decision tracked in `docs/todo/services.md`. Diagnosis: dnsblockd repo `docs/research/2026-10-17_search-domain-wildcard-offline-resolution-diagnosis.md`
- **`restartTriggers` on dnsblockd** — Without it, config changes may not restart the process → stale config → DNS outage.
- **`ProtectSystem=strict` + SQLite** — Needs `WorkingDirectory` alongside `StateDirectory` or CANTOPEN errors.
- **Manual `/etc/resolv.conf` edits break local DNS** — Nix config writes static resolv.conf with `127.0.0.1` first and `9.9.9.9` as fallback, and NO `search` line (dropped 2026-10-17 — see the wildcard bullet above). Every deploy restores it. Do NOT reorder: `127.0.0.1` MUST be first so `*.home.lan` resolves via dnsblockd; `9.9.9.9` provides resilience when dnsblockd is down or slow
  - **2026-09-02 incident (the class, proven live):** during a NIC-vanish DNS outage the user `sudo nano`'d resolv.conf to `1.1.1.1` as a workaround; after the NIC self-recovered (03:24, no reboot) the leftover edit killed `*.home.lan` for ~10h while dnsblockd was HEALTHY on :53 — gatus stayed green because its "DNS Resolver" check probes `127.0.0.1` directly, never the system-resolver path (blind spot). Cascade: attic substituter `cache.home.lan` unresolvable → `nix flake check --no-build` prints `error: unable to download ... .narinfo` → pre-deploy gate step 1 greps ANY `error:` → **deploy blocked by the very deploy that would fix DNS (chicken-and-egg)**. Fixes shipped: (1) gate filter excludes narinfo-unreachability errors (infra noise, never syntax); (2) `system_local_dns_resolves` textfile metric (getent `auth.home.lan` through the SYSTEM resolver) + anchored gatus check "Local DNS System Resolver" closes the blind spot. Recovery runbook for the class: verify dnsblockd health first (`dig cache.home.lan @127.0.0.1 +short` must answer), then `nix run .#deploy` (activation rewrites resolv.conf) — never hand-edit it back under pressure without confirming dnsblockd actually resolves
- **RETIRED 2026-08-21: dashboard auth token via sops env.** No host declares a Bearer token any more (`modules/nixos/services/sops.nix`: the `DNSBLOCKD_AUTH_TOKEN` block is empty, "OIDC SSO as the only dashboard credential"); evo-x2's dashboard is gated by `services.dns-blocker.oidcIssuerURL` and the `dnsblockd-oidc-secret` oneshot that writes the client-secret env file. rpi3-dns has no dashboard credential at all: its stats listener is loopback-only, so the question is which local processes may use it, not which LAN clients (see "Block-page listener vs dashboard" above). The retired design, kept for the record: `auth_token` passed via `DNSBLOCKD_AUTH_TOKEN` EnvironmentFile (koanf env override), never the nix-store config YAML; sops secret `dnsblockd_auth_token` owned by `primaryUser:users` for the DMS DnsStatsWidget's `Authorization: Bearer` header; sops template `dnsblockd-auth-env` (root-owned) feeding the systemd EnvironmentFile; two renderings of one key, different owners. Its list of protected routes is obsolete: upstream has since split the block-page listener from the stats listener.
- **CORRECTED 2026-11-25: HaGeZi blocklists are PINNED-COMMIT GitHub raw URLs since 2026-11-24** (`hagezi` helper in `platforms/common/dns-blocklists.nix`, commit `4efe3657`), immutable per pin. The GitLab-mirror model described below is HISTORY: it ended with 429/404 rate-limit storms and removed output formats. Consequences: (1) list hashes cannot drift, so a HaGeZi FOD hash mismatch means the FILE was wrong, never that upstream moved; (2) `scripts/dns-update.sh` reads the pinned base FROM the file and never hashes another URL. The 2026-11-25 deploy bomb: the nightly `dns-blocklist-drift` workflow still hashed the moving GitLab main branch and wrote those hashes under the pinned URLs (`c7fb34007`, 04:36 UTC); six lists mismatched their immutable bytes and every deploy died at the HaGeZi FODs until the hashes were restored and the script fixed the same evening. Moving to a newer upstream release = bump the helper's commit + every hash in ONE change. Historical claim (pre-2026-11-24): HaGeZi blocklists came from the GitLab mirror (`gitlab.com/hagezi/mirror`), NOT GitHub — GitHub's automated fraud detection repeatedly locks `hagezi/dns-blocklists` (404s all 22 fetch derivations, blocking every deploy). Lists track the mirror's mutable `main` branch with SRI-hash pinning: content drift fails the build loudly; fresh blocklists require periodic hash refreshes

**Comment-claim sweep (2026-10-28, plan T20).** Config COMMENTS are claims
with no compiler behind them, so this repo has twice shipped a FALSE premise
that a later session acted on. The sweep re-read every comment in
`platforms/nixos/system/dns-blocker-config.nix` and
`modules/nixos/services/dns-blocker.nix` against adjacent config and live
state:

- Pre-T299 "recursion is broken without forwarders" claims: **already
  corrected** (`dns-blocker-config.nix:16` and `:111`) — no stale copy
  survives anywhere in `modules/`, `platforms/`, or `lib/`.
- **CORRECTED**: the device-registry header promised "owner-confirm markers
  to verify at the next deploy window" — both markers were resolved in
  October, so it now says no unverified entry remains and that a NEW unknown
  needs its own marker.
- **CORRECTED**: the wildcard bullet's `search home.lan` consequence was
  contradicted by `platforms/common/dns-resolver.nix:35-41` (the `search`
  line was dropped 2026-10-17); it now names that removal and the residual
  out-of-repo clients the warning still applies to.
- Verified CLEAN: the `listenerWaitBudgetSec` journal-measured rationale
  (255.5s observed worst, 300s budget), the `proxy` option descriptions, the
  `trustedProxies` spoof-safety argument, and the blocklist-mirror rationale.

Rule for future passes: when a comment states a NEGATIVE capability ("X does
not work", "Y is unsupported"), it is the highest-risk claim class in this
file set — verify it against the locked upstream rev or delete it.

**Block-page TLS + h2 (probed live 2026-10-28, plan T21).** Three facts that
together make every block-page smoke test easier to get wrong than right:

1. **The cert is minted per SNI, on demand, from the dnsblockd CA.** A
   request with `-servername doubleclick.net` is answered with
   `subject=O=dnsblockd, CN=doubleclick.net` (issuer `O=DNS Blocker,
   CN=dnsblockd-CA`, SAN `doubleclick.net` + `*.doubleclick.net`, 365 days).
   Minted certs are cached (same serial across repeated probes), so this is
   cheap — but it means "the block page's certificate" does not exist as a
   single object, and a probe MUST pass `-servername` or it gets the
   wildcard/default leaf instead.
2. **h2 is negotiated and serves the FULL page** — `ALPN protocol: h2` on
   `192.168.1.200:443`, status 200, 92,567 bytes, same title/markers/byte
   count as `http/1.1`. The 2026-08-22 note that "the block page differs on
   h2 vs h1.1" is **FALSIFIED at the current lock rev (`f9bb6477`)**; the
   earlier observation predates the 2026-09 rewrite of the page templates.
   Consequence: no Gatus h2-variant endpoint and no `--http2` smoke leg is
   worth adding — one h1.1 probe covers the page, and h2 is proven manual
   only. Re-open if a page-template change lands.
3. **The mint depends on the host clock.** `notBefore` equals the mint
   instant, so a host whose clock is behind NTP-correct clients hands out
   `CERT_NOT_YET_VALID` and every blocked domain becomes a browser error page
   instead of a block page — indistinguishable from "the blocker is down"
   because DNS keeps resolving. Check `timedatectl` FIRST when a block page
   fails to render but `dig` still answers `.200`.

Reproduce all three:

```bash
dig +short doubleclick.net @127.0.0.1                 # -> 192.168.1.200
printf '' | openssl s_client -connect 192.168.1.200:443 \
  -servername doubleclick.net 2>/dev/null | openssl x509 -noout -subject -dates
printf '' | openssl s_client -alpn h2 -connect 192.168.1.200:443 \
  -servername doubleclick.net 2>&1 | rg 'ALPN protocol'
```

### Blocked-domain triage ("why is X blocked?")

**First probe is the daemon's own decision log, not `dig`:** `journalctl -u dnsblockd --since '<window>' | grep 'domain blocked' | grep <name>` prints `domain=… source=<blocklist> client=<ip>` for every blocked query. `dig` misleads in both directions: a temp allow answers real addresses while the name is still on a list (the block page's "Continue to site" grants minutes, not a removal: on 2026-11-25 `www.baidu.com` resolved for exactly the 5-minute grant and read as "not blocked"), and the block IP answers for a parent-label hit (the matcher walks up the dot hierarchy, so a `baidu.com` row blocks `www.baidu.com`). For a name nobody queried yet, read the deployed mapping: `blocklist_mapping_file` in the running unit's YAML points at `<store>/mapping.json` (`domain -> list`). Count by suffix (`key == "baidu.com" or key.endswith(".baidu.com")`), never by substring: `"baidu" in key` returned 845 rows, of which 181 were under `baidu.com` and 664 were unrelated domain names. Durable fix: `whitelist` in `platforms/common/dns-blocklists.nix` strips the row and every subdomain row from all lists at build time and needs a deploy (bump the entry-count pin in `tests/test-dns-blocker-render.nix` and the count in this runbook). Immediate fix: the block page's temp allow or the dashboard's permanent allowlist.

**A `www.<label>` row blocks the whole TLD (found 2026-12-19, behind "all youtu.be in DNS").** dnsblockd normalizes every list entry with `validation.NewDomainName(...).Normalized()`, which strips one leading `www.` (`internal/validation/domain.go:78` at the deployed rev `ab8e8b7`), and the matcher then walks up the labels (`internal/dns/domaintree.go:486`). So the single row `www.be` (HaGeZi-ultimate) was stored as `be` and answered the block IP for `youtu.be`, `google.be` and every other `.be` name, although no list carries `youtu.be`; the decision log still names the source (`domain=youtu.be source=HaGeZi-ultimate`). The same mechanism held `.cl`, `.gd` and `.office` (HaGeZi-tif rows `www.cl`, `www.gd`, `www.office`) and still holds `.sex` and `.xxx` (StevenBlack rows `www.sex`, `www.xxx`, left in place: an adult TLD blocked whole is what the porn list is for). The whitelist entries `www.be`, `www.cl`, `www.gd`, `www.office` exist for that reason alone: the build-time filter strips exactly those four rows (deployed mapping 2,168,804 keys, 4 fewer after), and the 1,545 `.be` rows the lists really carry stay blocked. A whitelist entry for the victim (`youtu.be`) strips nothing here. The tell is a block IP for a bare apex: `dig +short be`, `dig +short google.cl`. To enumerate the class, list every row or mapping key that normalizes to a single label (no dot) under the deployed config; the root fix is upstream (keep the `www.` when one label is left), and until it is deployed these four rows are what keeps the four TLDs reachable.

**The build of the mapping fails on the next such row (2026-12-22).** `scripts/lib/dns-blocker-single-label-gate.sh` runs at the end of the build of the processed mapping (`dns-blocker-processed`, the derivation behind `blocklist_mapping_file`) and lists every mapping key without a dot: one that is not on `services.dns-blocker.singleLabelKeys` fails that build, naming the key and its list, so the deploy build of either resolver fails the day a refresh brings the next row. The allowlist carries a reason per key; the four keys the live lists hold are `local`, `sex`, `xxx` and `broadcasthost` (all StevenBlack-everything rows; the report of 2026-12-20 counted three). To read the state of the tree: `nix build --no-link -L .#nixosConfigurations.evo-x2.config.system.build.dnsBlockerMapping` fails with the row named when a refresh brought one. The gate sits in the build and not in the evaluation: an evaluation reads a build output only by building it during evaluation, which the read-only `nix flake check` walk cannot do. `checks.x86_64-linux.dnsblockd-single-label-gate` drives the gate with the real processor over tiny fixtures; its negative legs are the `dnssinglelabel` group of `scripts/negative-test-lints.sh`.

## Startup hang — 5-phase discriminator + playbook (2026-10-12 13:06 incident)

dnsblockd init logs `startup phase complete` after each of FIVE phases. A
wedged init stops silently mid-sequence: the process stays up, the unit reads
"active" (Type=simple marks active immediately after fork, so TimeoutStartSec
NEVER fires), retention/tracking keep running, and `:53` is dead host-wide —
with ZERO error lines. Silence is the symptom. Live instance: PID 4478 logged
phases 1-3 at 13:06:10 and nothing more until the manual restart 8 min later.

**Discriminator** — count phases of the CURRENT start (anchored on the unit's
own ActiveEnterTimestamp so restart-retries can't interleave phase lines —
a bare `| tail -5` over the boot reads FALSE-HEALTHY when the
wait-listener gate produces 3-phase failed starts next to retries):

```console
journalctl -u dnsblockd \
  --since "$(systemctl show -p ActiveEnterTimestamp --value dnsblockd)" \
  --no-pager | grep -c 'startup phase complete'
```

- **5 phases = healthy.** Reference timings (recovery start 13:14:05, PID
  101150): `config_load` 0-1ms → `otel_setup` 1ms → `extras_and_validation`
  ~1.6s → `server_init` ~10.5s → `listeners_start` ~3.9s; all listeners (`:53`
  UDP+TCP, block page `:80`/`:443`, stats `:9090`) up ~16s after ExecStart.
- **0-3 phases = THIS start is wedged or still climbing** (`config_load`,
  `otel_setup`, `extras_and_validation` only, plus the "started data
  retention cleanup loop" line, then silence past ~300s — the wait-listener
  budget kills the start job there): `:53` dead,
  `ss -lun | grep :53` empty, no error logged. Working hypothesis (unproven,
  deliberately unreproduced — each attempt risks another host-wide DNS
  window): retention-cleanup sqlite contention during init.

**Playbook:**

1. Confirm: discriminator count = 3 + no `:53` listener. Host-wide symptom
   check: `getent hosts auth.home.lan` empty; OIDC consumers degrade (crm
   passkey-only), gatus crash-loops on its OIDC gate (see below).
2. Forensics BEFORE restarting (the 13:06 instance left zero clues):
   `scripts/dnsblockd-goroutine-dump.sh` — same doctrine as the stats-wedge
   wedge (2026-09-06: runbook not used, evidence lost).
3. `sudo systemctl restart dnsblockd` — manual restart verified clean
   (13:14:05 → 5/5 phases, listeners up in ~16s).
4. Heal the collateral: one-shot OIDC discoverers (crm-server, dnsblockd's
   own `oidc_issuer`) need their OWN restart to re-run discovery; gatus
   un-freezes when `auth.home.lan` resolves again.

**Structural gate (2026-10-20, closes the silent-window class; budget re-sized
same day twice — 60s → 150s → 300s, each re-size journal-forced; PORT
CORRECTED 2026-10-28):**
`dnsblockd-wait-listener` ExecStartPost (dns-blocker.nix) polls
`ss -ltnu` for **the DNS port (`ports.dns-blocker`, 53) over UDP and TCP** —
the same value the render writes into `dns_port`, so gate and binary cannot
drift. Until 2026-10-28 it polled `cfg.blockPort` (:80, TCP only), i.e. the
block-page/proxy port: the gate proved a _neighbouring_ listener and left the
sole-resolver contract unwatched (2026-10-28 review issue #2). Verdict rules
now: no `:53` on either transport → FAIL the start job; ONE transport →
WARNING only (a resolver that answers UDP-only is degraded, not dead, and a
failed start would restart-churn the sole resolver — the outage class this
gate exists to prevent). Enumeration is a
suffix match on `":<port>"`, so `:5355` never satisfies `:53`.
`checks.dnsblockd-readiness-gate` executes the deployed script against five
fixture listener maps (a `:80`-only map and a `:5355`-only map must both
FAIL; `:53` both transports passes silently; UDP-only and a broken probe
must pass with a warning) — the gate can no longer regress to a proxy port
without a red check. 600s bounded (inside
`TimeoutStartSec=660s`; an eval assertion pins budget < envelope), fail-OPEN
if the probe tooling cannot run in the sandbox — a monitoring blind spot must
never kill the sole resolver. The budget is JOURNAL-MEASURED, not a guess:
the healthy start→listeners tail spans 61.5s to **255.5s** (2026-10-18
01:42:40 boot, `server_init` 246.4s blocklist load; second-worst 115.5s,
2026-10-19 04:05:12, `server_init` 109.8s; plus a 61-79s cluster on
10-18/10-19) — both the original 60s AND a first 150s re-size sat INSIDE that
distribution and would have killed the resolver mid-load → restart churn →
StartLimitBurst. A wedged init now FAILS
the start job → `Restart=always` (3s) retries + `notify-failure@` desktop
toast + `notify-failure-p0@` Discord page + the SigNoz `DNS Blocker Down`
rule (unit-state based) fires — wedge paging stays on the gatus/SigNoz legs
(~1-2 min), so the longer gate budget costs no paging latency. The
discriminator stays as the tripwire for recurrence-despite-gate.

**The 300s budget itself became the outage (2026-11-11 00:45-01:12+).** The
23:34 deploy switched at 00:45:40 and started `fstrim.service` as a NEW unit
(first full-pool trim); fstrim + the deploy's converge wave pinned disk PSI
at ~50% for 40+ min. dnsblockd's `server_init` — which READS the 9.7G
journal.db + 3.3G tracking.db on the hot tier — ran at ~1.6MB/s effective
and the starts (final count: TEN, restart counter 1-10 through 03:31; the
initial report froze the number at 4) died at the 300s gate with
init still incomplete: a start needing >300s under load can NEVER complete
while `Restart=always` + the gate recycle it (clean restarts at 00:45,
00:51, 00:56, 01:01, 01:07; the 19:01:54 start the same day needed 220.2s
in `server_init` under MODERATE load — only 80s of budget headroom even
then). Budget re-sized 300→600s (envelope 330→660s, same 30s margin) so a
storm-slowed init can finish; the cost of a TRUE wedge grows 5→10min per
cycle. Residual watch: init cost scales with journal.db size — if it keeps
growing, quiet-IO starts approach 600s next and the LAZY-init/upstream
question opens.

**RESOLUTION (2026-11-11, appended by the 13-05 review):** self-healed
03:34:33 — the 03:31:18 start completed all 5 phases at `server_init`
192.7s, still under the OLD 300s gate, while fstrim was still running (it
ended 04:02:11 after 3h32m; the loop broke on fstrim's varying intensity,
not its end). The 600s budget deployed with gen-998 (07:33) and is verified
LIVE on the rendered unit (`TimeoutStartSec=660s`) AND the deployed
wait-listener script (`:-600` default; the `DNSBLOCKD_LISTENER_WAIT_BUDGET`
env is a test seam, never rendered). Three clean starts since (07:49
162.2s / 08:50 129.9s / 10:32 105.7s, NRestarts=0). Page fatigue: contained
by design — the notify-failure-p0 1/h rate limit held the whole outage to 3
Discord sends (00:51/01:55/02:59) across ~35 OnFailure fires. VRRP failover:
probed live 2026-11-11 ~13:00, `dig @192.168.1.53 auth.home.lan` answers
(the .53 VIP was serving through the outage window). Storm collateral of the
same day: the box-wide IO storm ALSO killed the UPSTREAM DoT forwarder path
for ~4.5h (08:23→~12:50, 5177 `forwarder query failed … :853 i/o timeout`
lines) while cached names kept answering — invisible to every existing
check; the "DNS Forwarder Cold" gatus probe (in-tree 2026-11-11,
deploy-gated) closes that blind spot.

**Monitoring coverage (what catches this):** gatus probes the resolver three
ways — "DNS Resolver" (DNS query via `127.0.0.1`), "DNS Resolver TCP"
(`tcp://127.0.0.1:53`), and the anchored "Local DNS System Resolver" check on
the `system_local_dns_resolves` textfile metric (system-health collector;
catches resolv.conf drift the direct probes cannot) — plus the SigNoz
`DNS Blocker Stats API Wedged` rule (fires when the `:9090` scrape dies) and
`DNS Blocker Down` (unit failed), the SigNoz `Local DNS Resolution Dead`
rule (2026-10-20: fires when `system_local_dns_resolves` drops — the
evaluator-surviving watch over the RESOLUTION PATH itself, added after this
incident). CAVEAT proven live 2026-10-12: gatus gates
its own start on OIDC (`auth.home.lan`) resolution, so a sole-resolver hang
kills the watcher with the watched — gatus ran ZERO checks during the 8-min
window (start attempt 13:06:08 → OIDC wait 300s → exit 13:11:09 → ready only
13:14:26, after the manual dnsblockd restart), and the SigNoz rule evaluator
went silent 13:03→13:17 (restart riding the same deploy). Only
`notify-failure@gatus.service` fired (one desktop toast, 13:11:10).
`Local DNS Resolution Dead` provisioned LIVE 2026-10-20 09:32:20 (HTTP 200,
signoz-provision, rode the 09:26 deploy); its metric rides the
system_health textfile — DARK while the recurring invalid-escape rejection
class (line-763 `\x2d` cgroup label, 4th incident 2026-10-20) is unfixed,
so the rule is provisioned-but-vacuous until then.

**Second-host coverage (rpi3-dns) — enumerated 2026-10-21, no second host needed today:** rpi3-dns runs the same dns-blocker module but has NO own gatus (gatus-config.nix is not imported there), NO own textfile collector (`system-health.nix` is not imported; SigNoz scrapes evo-x2 loopback only, so `system_local_dns_resolves` exists ONLY for evo-x2). What DOES watch rpi3's resolution path is `dns-failover.nix`'s keepalived `chk_dns` VRRP script — `host google.com 127.0.0.1` every 5s (fall 3 / rise 2) — but its only consumer is VRRP priority: rpi3 resolution death DEMOTES it and the VIP fails over to evo-x2, silently, with no page. The two-host contract this yields: (a) rpi3-only failure self-heals via failover and is deliberately unpaged; (b) sole-resolver death (both hosts, or evo-x2 alone as primary) IS paged by the `Local DNS Resolution Dead` rule on evo-x2's metric. Residual gap: `chk_dns` probes `google.com @127.0.0.1` directly, so a resolv.conf DRIFT on rpi3 (the 2026-09-02 class) trips nothing — no VRRP demotion, no telemetry, and rpi3's own processes lose `*.home.lan` while failover clients stay fine. Owner decision tracked as the [decision] row in docs/todo/monitoring.md (rpi3-local drift watch vs accepted gap). **UPDATE 2026-12-07: the "SigNoz scrapes evo-x2 loopback only" constraint is gone.** evo-x2's collector now pulls the Pi's node-exporter over the LAN (receiver `prometheus/rpi3`, `192.168.1.151:9400`, LAN-scoped firewall accept; every series renamed `node_*` → `rpi3_node_*`), so a textfile metric on the Pi would ride that scrape instead of needing a new transport — see `docs/services/rpi3-dns.md` "Metrics into SigNoz". The other facts stand: rpi3 runs no gatus and no collector of its own, and no resolv.conf-drift metric exists yet.

> Section authored by the 2026-10-20 task-queue dispatch
> (Task-Queue-ID: 000001a156f950c763a19396d72200000000); the section body
> itself landed via daemon sweep `44b8339bb` mid-flight — re-associated here.
> Evidence transcripts: docs/status/ (batch report).

**NetBird tunnel-IP :53 hijack — queries addressed to the VPN IP never reach
dnsblockd (proven live 2026-10-23):** the netbird client (v0.77.1) runs its own
DNS-management layer that intercepts every `:53` packet DESTINED to the tunnel
address (`100.112.252.86`) — its embedded resolver serves only the
dashboard-configured matched domains and REFUSES everything else. Proof
matrix: `src=192.168.1.150 → dst=100.112.252.86 example.com` = REFUSED
(source-independent — even an allowlisted LAN source is refused), while
`src=100.112.252.86 → dst=192.168.1.200 example.com` = NOERROR with recursion
(dnsblockd happily serves 100.x sources). Consequences: (a) NetBird dashboard
nameserver groups must point at the LAN dnsblockd address (`192.168.1.53` VRRP
or `.150`) — the ratified split-horizon plan D5 was right — never at the
tunnel IP; (b) `dns_allowed_networks` gained `100.64.0.0/10`
(dns-blocker-config.nix, deployed 2026-10-23) so VPN queries routed WITHOUT
masquerade (phone's 100.x source preserved) pass the recursion ACL — with
masquerade they arrive as `.150` regardless; (c) netbird's host-manager leg
logs a harmless ERRO on every DNS update (`server.go:779`, cannot back up the
read-only NixOS `/etc/resolv.conf`) — the interception itself still works via
the firewall path; the errors are noise, not breakage (fired all day
2026-10-23 while the dashboard DNS config was being edited).

## Size profile (2026-10-27 storage audit S17; corrected 2026-10-28)

`/var/lib/dnsblockd` (Samsung `hot/dnsblockd` subvol, btrfs `compress=zstd:3` — CORRECT tier): journal.db 9.7G (operator WAL, 30d retention, enabled 2026-10-07; the ~2× steady state the 2026-10-27 audit predicted ARRIVED by 2026-11-11 — and `server_init`'s read cost scales with it, see the gate section's 2026-11-11 storm case), tracking.db 3.3G + 74M WAL, `trust-anchor.db` + `trust-anchor-tombstones.db` (0600 root, small), temp-allowlist* legacy stubs. Growth does not threaten the QLC root.

**Retention is NOT all 30d** — the wrapper renders no `retention_*` keys, so upstream defaults apply: request tracks **30d**, aggregated metrics **90d**, block-rate trend **365d**, journal **30d**. Same table, with the decision context, in `docs/services/dnsblockd-tracking-dial.md`.

**State-directory ownership (2026-12-21):** `dnsblockd` runs as root with `CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ]` only, so it cannot bypass file DAC: `tracking.db`, `journal.db` and their `-wal`/`-shm` siblings must be `root:root` and owner-writable (`0644`). The `dnsblockd-init` `ExecStartPre` (`+-`, full privileges) now re-applies `chown root:root` and `chmod 0644` to those files before every start; `checks.dns-blocker-render` pins the heal. A first start after a long write outage can spend minutes in the journal's typed-WAL backfill (measured 427 s on the 19.7 GB journal, within the 600 s listener budget); do not lower that budget without re-measuring.

## Permanent-allowlist backup (2026-10-28)

The allowlist (`/var/lib/dnsblockd/allowlist` — the only irreversible artifact, on the UNSNAPSHOTTED `hot/dnsblockd` subvol) is copied daily to `/mnt/pool/backups/dnsblockd/allowlist` by `dnsblockd-allowlist-backup.service` (02:55, `Persistent`, empty-source-safe, atomic replace; `dnsblockd-allowlist-backup-dir.service` creates the mount-gated pool dir and is a `deploy.sh` converger). The path is in `services.restic-app-dumps.paths`, so the copy rides the restic dedup repo + offsite chain. Pool-less hosts (rpi3) skip it (`services.dns-blocker.allowlistBackup.enable`, off by default). tracking/journal are deliberately NOT copied (acceptable analytics loss).

**Resolved anomaly (was open 2026-10-27):** the second tracking DB (`dnsblockd_tracking.db`, 724M) is GONE — a live probe 2026-10-28 10:14 shows exactly one `tracking.db`. The remainder of that reclaim (the `/data/tmp-crush-test` copy) was trashed 2026-10-26 (TODO_LIST close-out). Do not re-open the class without a fresh `ls`: the earlier "two DBs coexist" note outlived its subject by one day. **Source:** docs/status/2026-10-27_10-38_var-storage-tier-audit-status.md §F + live probe 2026-10-27 15:1x, re-probed 2026-10-28 10:14.

## Gateway mode (ADR-0011 DNS-lie capture — ENABLED 2026-11-06, owner directive)

`gatewayEnabled = true` in `dns-blocker-config.nix` (wired 2026-11-06; wrapper options + assertions + render in `dns-blocker.nix`; render-pinned by `checks.dns-blocker-render` item 9). While armed, every non-blocked, non-allowlisted A/AAAA answer points at **`gatewayIpv4 = blockIP` (192.168.1.200)** — the address the block-page/splice TLS listener already answers on — and the widened SNI splice + L7 proxy carry the resulting traffic content-blind (one flow row per connection into SQLite; Live Traffic: `/dashboard/gateway`).

**Config map:** `gatewayIpv4 = blockIP` (asserted equal — the splice rides the existing listener, no new port), `gatewayLanRanges = [ subnet ]` (SSRF-floor widening for split-horizon/hairpin dials), `gatewayBlockExternalDoh = true` (well-known external DoT/DoH endpoints answer BLOCKED; a policy allow never reopens them — only the operator allowlist outranks the preset), `gatewayTtl = 60`, `gatewayMaxConnections = 2048` (unit `LimitNOFILE` scales as `max 65536, 2×conns+4096`). The decrypt overlay (ADR-0021, `gateway_decrypt_*`) is deliberately NOT wired yet — separate owner opt-in.

**Consequences accepted by the owner (read before triaging "site X broke"):**

- **Capture authority is DNS trust, not network position.** Hardcoded-IP apps, device-level DoH/DoT (Android Private DNS, Firefox), QUIC/UDP flows, mDNS, and cellular bypass by construction — full residual-bypass matrix: dnsblockd ADR-0011 / README.
- **By-name non-TLS protocols refuse loudly** (SSH, games, SMTP dialed by name → gateway `no_handler` counter; this is by design — the local-zone record is the escape hatch). This is why the **host itself resolves through rpi3 first** (`dns-resolver.nix`: gateway-armed hosts get `nameserver 192.168.1.151` before `127.0.0.1`), so operator git-over-SSH (`git@github.com` remotes) keeps truthful answers. rpi3 serves the same zones/blocklists/DNSSEC/forwarders (parity pinned by the render test). If rpi3 is down, glibc falls back to the local lie — DNS keeps working, only public-host SSH degrades.
- **rpi3 keeps the gateway OFF** (render-test pin): the VRRP failover peer answers TRUTH, so a failover window = capture gap (same asymmetry doctrine as the scoped filter proxy). Other SSH-by-name clients (e.g. the MacBook) should point their resolver at `.151` too, or accept loud failures.
- **SPOF while armed:** public HTTP(S) for lied clients flows through dnsblockd's splice; a dnsblockd outage degrades household browsing until DNS TTL (60s) + cache expiry. evo-x2's own resolver path is exempt via rpi3-first (above).
- Memory posture unchanged (MemoryMax 4G / GOMEMLIMIT 3GiB — connection overflow is rejected with a counter upstream, never silently evicted; sole-resolver OOM immunity doctrine wins over gateway headroom).

### Decrypt overlay (ADR-0021 — ENABLED 2026-11-07, owner directive "MITM myself")

`gatewayDecrypt*` keys in the wrapper (options + render + assertions landed 2026-11-07; render-pinned by `checks.dns-blocker-render` item 10). **Posture:** `gatewayDecryptDevices = ["evo-x2" "macbook"]` — the two CA-ENROLLED devices only (the list is deliberately non-empty: empty = every lied client terminates, which would break TLS on the unenrolled Pixel6 — Android Chrome ignores user-installed CA certs for browsing; the phone stays flow-spliced). `gatewayDecryptDomains` = broad single-label TLD suffixes (com/net/org/io/dev/de/app/co/uk/eu/se/nl/fr/it/es/gg/tv/me/sh/to/xyz/info/biz — filterdomain walks parent labels, so "com" matches every `*.com` host = decrypt ALL general browsing for the two devices). `gatewayDecryptExcludeDomains = []` — the pinning/bot-wall escape hatch, documented and empty by choice (SearXNG engines take the queued DNS-allowlist row, NOT this list).

**Runtime semantics (upstream `gateway_decrypt.go`):** ONE predicate (`gatewayDecryptOpted`) with precedence control-tier (pause/policy) > excludes > decrypt list > device scope; opted flows terminate on the operator CA (`dnsblockd_ca_cert`/`_ca_key` sops secrets), ride the L7 proxy, and tracking records them at the host's `services.dns-blocker.trackingMode` rung (`FULL` since 2026-11-29: URL, redacted request headers and bodies up to 1 MiB per side; `METADATA_ONLY` before, URLs only). While rpi3-first resolver order stands, evo-x2 only falls into capture during rpi3-down windows — the overlay then decrypts those flows instead of leaving them PNA-broken.

**Browser enrollment (the half the CA alone does not cover):** `dnsblockd-cert-trust` (enabled) imports the CA for Firefox (policy) and Chromium-class browsers (NSS `certutil` import per graphical session), and since 2026-11-07 also emits the **LNA policy** (`LocalNetworkAccessIpAddressSpaceOverrides = ["192.168.1.200=public"]`) to `/etc/chromium/policies/managed/` + `/etc/helium/policies/managed/` — WITHOUT it, Chromium (Helium) blocks every lied subresource ("Permission was denied for this request to access the `local` address space", the 2026-11-07 github-assets class) under splice AND decrypt postures. Firefox needs nothing (no LNA enforcement). Re-IP'ing blockIP to CGNAT 100.64.0.0/10 does NOT dodge this — Chromium classifies that range LOCAL by unit test. macOS side: Safari needs only the CA (keychain-imported 2026-08-22); a Chrome-on-macOS LNA plist is a `[blocked:user]` row.

**Expected failure classes while armed:** bot-walled origins (re-originated Go TLS fingerprint — Cloudflare-class 202/403s) and cert-pinned apps → add the suffix to `gatewayDecryptExcludeDomains` (always splices with real certs); an unenrolled device showing TLS errors means it was added to `gatewayDecryptDevices` by mistake. Loud beats silent: pinned apps fail loudly by design (ADR-0021 D2).

**Deploy-gated verification battery (first generation carrying this):** (1) `/etc/chromium/policies/managed/dnsblockd-lna.json` + the helium twin exist and carry `=public`; (2) from the MacBook, an https page under a decrypted TLD shows the dnsblockd-CA leaf (padlock → cert path) and renders fully (LNA override live); (3) dashboard Live Traffic shows `tls-decrypt`-labeled flows for evo-x2/macbook while the phone's flows stay `tls` (spliced); (4) `journalctl -u dnsblockd` carries no `gateway_decrypt_*` validation error at start; (5) one exclude-hatch probe: add a test suffix, confirm it splices with a real cert, remove it.

**Off-switch drill (the documented disarm path — run before relying on it):** `POST /api/gateway/off` (Bearer token, same as dashboard API) stops the lie WITHOUT a restart — live connections drain, new lies stop, clients re-resolve truthfully within `gateway_ttl` (60s). `POST /api/gateway/on` re-arms from config; `POST /api/gateway/hard-off` kills live connections instead of draining. The config file is the restart truth: a service restart re-arms while `gateway_enabled: true`. Verify after drilling: `dig <public-domain> @<dnsblockd>` returns the real IP (not 192.168.1.200) while off, and the lie again while on. NOTE: with the current host resolver order, evo-x2 itself resolves via rpi3 and will NOT show the lie — probe from another device or query evo-x2 directly (`dig example.com @192.168.1.200`... use the VRRP IP `.53` for the real client path).

**Deploy verification battery (run on the first generation carrying this):** (1) post-deploy §23 gateway legs PASS (armed + lie==blockIP + DoH preset + unit active); (2) `dig example.com @192.168.1.200` answers 192.168.1.200 (the lie live) while `dig example.com @192.168.1.151` answers truth (failover peer clean); (3) `/health` carries a `gateway` block (stats API, loopback); (4) `journalctl -u dnsblockd | grep -i gateway` shows the armed/entry lines without error spam; (5) dashboard Live Traffic shows flows from LAN devices after a few minutes; (6) SSH from a LAN client to a public host FAILS LOUDLY (expected) while SSH to `*.home.lan` names still works (local zones never lied). The external-DoH preset legs: `dig dns.google @192.168.1.200` answers BLOCKED.
