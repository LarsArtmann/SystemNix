# Caddy (reverse proxy, TLS termination, forward auth)

**Module:** `modules/nixos/services/caddy.nix` — the single web entrypoint for
every `*.home.lan` service and its split-horizon mirror zone
`*.larsartmann.cloud`. TLS-terminating reverse proxy with Layer-2 oauth2-proxy
forward auth, Layer-1 native-OIDC pass-through, and static `file_server`
vHosts.

---

## vHost map + layer doctrine

Every vHost is rendered through ONE of three helpers (single source of truth —
registry fan-out and hand-written entries share them):

| Helper                      | Shape                                                                            | Used by                                                                                                                                                                                                            |
| --------------------------- | -------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `plainVHost`                | TLS + `reverse_proxy` — no auth here (native OIDC or LAN-only)                   | registry `plain` entries: forgejo, gatus (`status`), rss, geo, cv, crm, cloud, map, history, summit-planner, immich, reports, graph (the hand-written auth, paperless and dnsblock blocks repeat the shape inline) |
| `protectedVHost`            | `@external not remote_ip <lan>` → forward-auth + proxy; LAN bypasses auth        | dash, signoz, seo (hand-rolled GSC-callback exemption), tasks, problems (the tq beacon vHost), banksync, tq, and every registry `layer = "protected"` entry                                                        |
| `renderVHost`/`staticVHost` | registry entries with `vHost.root` → `file_server` (layer semantics still apply) | architecture-catalog (`catalog`), systemd-timer-monitor (`timers`), knowledge-graph (`knowledge`, protected)                                                                                                       |

Hand-written vHosts still live in `homeLanVHosts` (caddy.nix): `:80` redirect,
catch-alls (unknown `*.home.lan` / `*.larsartmann.cloud` → branded 404 page), `auth`
(pocket-id + oauth2-proxy split), `paperless` (with the `/admin/*` 403
hard-block), `tasks`, `seo` (GSC callback exempt from forward-auth),
`problems` (the tq beacon vHost), the `dnsblock`/`dnsblockd` pair, `monitor`
(enable-gated). Everything else comes from the
`services.integration` registry via `extraVHosts`.

**Layer rules (SSO architecture):**

- Native-OIDC services MUST be `plain` — forward-auth in front of them is
  a second auth layer (forgejo, gatus, immich, reports, paperless, cv, crm,
  rss, geo, cloud, map, history, summit-planner, dnsblock, monitor).
  Eval-asserted since 2026-12-10 (`oidcBehindForwardAuth` in
  `integration.nix`).
- Apps without their own auth are `protected` (oauth2-proxy forward-auth).
- `layer = "none"` = no vHost; DNS + tile derivation only.
- Registry entries need **EXACTLY ONE** of `port` / `vHost.root`
  (eval-asserted, XOR since 2026-09-30 — both set would silently serve the
  static root).

**DNS coupling (eval-asserted):** every vHost subdomain must exist in
`platforms/common/dns-local.nix` — the assertion in caddy.nix fails eval on a
typo'd hand-written vHost, and an eval WARNING names dns-local entries that
nothing serves (`alerts` is the allowlisted legacy alias — an explicit vHost
redirects it to `dash`). Registry entries carry the same assertion in
integration.nix.

**Registry-blind vHost gate (2026-10-25):** every named vHost must ALSO map to
a `services.integration` entry (or sit on the justified
`registryBlindSubdomains` table in caddy.nix) — a hand-rolled vHost with no
registry entry is invisible to the tile/gatus/OIDC fan-outs (the pocket-id /
openseo / taskchampion / dnsblockd blind-spot class). New vHost = register the
service (preferred) or extend the table with a justification. Negative-tested
(`vhostregistry/blind-vhost`). All four original blind services registered
2026-10-25 (§g.2/§g.3 owner answers): entries carry `vHost.layer = "none"` so
the hand-written vHosts (GSC callback exemption, auth oauth2/pocket-id split,
dns redirect pair) stay canonical while tile/gatus/monitored fan out from the
registry; the blind table is down to alerts/logs/dnsblockd/paperless.

### The root redirect of an API-only service (2026-12-31)

A registry entry whose backend is an API sets `vHost.rootRedirect = "/path"`
when that backend has no page at `/`: `renderVHost` then puts a six-line
block at the top of the rendered site, ahead of everything the layer
renders —

```
# root-redirect:/api/census?format=text
@rootRedirect {
  method GET
  path /
}
redir @rootRedirect "/api/census?format=text" 302
```

— and Caddy's directive order runs `redir` before every `handle`, so the
answer is the same on the plain and the protected layer (the redirect leaks
nothing: a client outside the LAN meets forward-auth on the target). `GET`
alone is matched, `HEAD` and `POST` go to the backend; a query string is not
part of the path, so `/?x=1` redirects too. The code is a 302 on purpose: a
301 or 308 would stay in the browser's cache for the day the target moves.
The registry refuses any other shape at eval (another host would turn every
root into an open redirector; `rootRedirectMisplaced` in `integration.nix`).

Why it exists: paperless-facts answered its own "404 — Page not found" at
`/` from its first day (2026-12-20) to 2026-12-31 while the dashboard tile
linked to exactly that root and both of its Gatus checks probed the loopback
port — 29,502 tile probes (99.9 % of the vHost's access log, `Go-http-client`,
all 404, all counted as up because PapDashboard treats only 500 and above as
down) and every one of the owner's 8 browser visits ended there, and nothing
paged. Proven in a scratch Caddy on loopback with the real rendered site
(`~/.cache/paperless-facts-triage/scratch-proof.sh`): the site without the
block answers 404 at `/`, with it 302 to the census and 200 for every other
path it always answered.

A scratch Caddy of a rendered site needs `bind 127.0.0.1` inside the site
block: a site address of `http://127.0.0.1:<port>` alone listens on every
interface of the host (`*:39443` in `ss -ltn`, measured 2026-12-31).

### 421 Misdirected Request (HTTP/2 connection coalescing) — the guard is gone (2026-12-31)

A browser that has an HTTP/2 connection open to one `*.home.lan` name reuses it
for another name of the family when both share an address and the certificate
covers both — every vHost here does (one address, the dnsblockd mint's wildcard
leaf). The reused connection was opened with the SNI of the first name, and
while `strict_sni_host on` stood in the `servers` block (2026-07-03,
`a5e688cfe`) Caddy answered every such request `421 Misdirected Request` with
an empty body. Earlier on 2026-12-31 the behavior was written down as a wart
"the browser heals by itself" (and `strict_sni_host` as "on by default" — it
is opt-in, Caddy's default is off); the access logs falsified both the same
day: Chrome keeps the coalesced connection in its pool and serves background
fetches from it indefinitely — ciview alone held 95 421s, one connection
(`remote_port 61972`) answering `/api/overview` every five minutes for twelve
hours, beside 91 in dash, 37 in quotaboard, 29 each in banksync and immich;
only full navigations fall back to a fresh connection, so a polling page sat
on stale data or an error banner for as long as the tab stayed open. A/B on
the pinned 2.11.9 binary, one wildcard cert over both names, SNI `a` and
`Host: b`: with the line, 421; without it, 200 served by the Host header. The
knob's documented purpose is TLS client-auth sharing a listener, which no
vHost here uses, and with one wildcard leaf covering every served name SNI
strictness defends nothing. Removed 2026-12-31 (the `servers` block keeps the
read-body timeout), live since generation 1104 (switched 09:32, Caddy restarted 09:32:25); no
421 in any access log since. The reproduction one-liner:

```bash
printf 'GET / HTTP/1.1\r\nHost: ciview.home.lan\r\nConnection: close\r\n\r\n' \
  | openssl s_client -quiet -connect 192.168.1.150:443 -servername overview.home.lan
```

— 421 before the removal, 200 after.

## Unknown-host 404 page

Both catch-alls serve a branded 404 page instead of redirecting to `dash` (a
typo'd hostname used to masquerade as a dashboard bounce): `root *` points at
the self-contained `notFoundRoot` derivation (caddy.nix — inline CSS, one
inline JS echoing the requested host, Catppuccin Mocha, a `dash.home.lan`
link by auth-doctrine; zero external assets) and `error 404` +
`handle_errors { rewrite * /index.html; file_server }` returns a REAL 404
status with the page body on every path (sandbox-proven against the deployed
caddy 2.11.4). Live debugging: `rg 'root \*' /etc/caddy/caddy_config` names
the served store path. The legacy `alerts` alias keeps its documented dash redirect
via an explicit vHost that landed in the SAME change — no behavior gap
between deploys. Regression pins at three layers: `checks.cloud-domain`
asserts both catch-alls keep `error 404` + `handle_errors` and rejects any
dash `redir` returning to them; Gatus "Caddy Catch-All 404" probes
`catchall-probe.home.lan` expecting 404 (deliberately NOT in dns-local — no
ghost warning; the dnsblockd NXDOMAIN shape was FIXED 2026-10-12 (wildcard
record live-verified, `2026-10-12_07-00_catchall-404-dnsblockd-wildcard-fix-live.md`;
2026-11-09 re-verification: DNS resolves 5/5, TLS 404 green, valid 1y wildcard
cert — residual flap noise around cert-mint/turbulence windows tracked in
docs/todo/monitoring.md);
`post-deploy-check.sh` smokes the same URL.

### The handler's root is its own (2026-12-20)

A `handle_errors` route belongs to the whole listener, not to the site block
it is written in, and one of them answers every site that raises the status
without a handler of its own. A `file_server` inside it reads the root of
the site that raised the error: until 2026-12-20 the two catch-alls rendered
their `handle_errors 404` without a root, so a missing path on
`knowledge.home.lan`, `catalog.home.lan` and the ai-meter viewer (registry
entries with a static root behind Layer 2, which render no handler) was
answered with the site's own index page under the 404 (live 2026-12-12:
7076 and 156882 bytes, each equal to the site's index).

Since 2026-12-20 the handler is
rendered once, `notFoundRoute` in caddy.nix beside `serverErrorRoute`, with
`root *` inside the block; both catch-alls, `staticVHost` and the timers vHost
use it. Pins: `checks.cloud-domain` refuses a catch-all whose 404 block
declares no root, and the VM test `knowledge-graph-vm` requires the branded
page, and the absence of the site's index, for a missing path on the knowledge
site, on both catch-alls and on the cloud mirror. Both were shown red on the
module before the fix. It is live: the branded page answered on generation
1084 (2026-12-23).

Since 2026-12-23 (in tree, live from the next deploy) the error routes carry
their own header block. `errorRouteHeaders` in caddy.nix renders
`securityHeaderLines`, the one list that the site block (`commonConfig`) and
the error routes share, inside `notFoundRoute` and `serverErrorRoute`: the
five security headers and `-Server`. Both routes take the frame policy of
their site: a site that names the ancestors it may be framed by
(`vHost.frameAncestors`; today SigNoz, framed by ai-meter) drops
`X-Frame-Options` on its error page as on its other answers and states the
ancestors in its CSP; every other site keeps `SAMEORIGIN` there. Before the
change the live edge answered every error page with `server: Caddy` and none
of the five (read on generation 1084: the 404 of `knowledge.home.lan`, 1633
bytes, `accept-ranges`, `alt-svc`, `content-length`, `content-type`, `server`
and `vary` alone). Pins: `tests/test-knowledge-graph-vm.nix` asserts the five
headers and the absence of `server` on the wire for the knowledge 404, the
gateway-down 5xx and the three catch-all 404s, and at evaluation over the
rendered vHost texts of the evo-x2 configuration: every `handle_errors` block
carries the five, an unframed one `X-Frame-Options "SAMEORIGIN"`, and the
framed site's block neither that header nor both policies (the VM asks no
framed site, so that policy is pinned by the evaluation leg alone). A site
block's rendered text is unchanged by the refactor: `commonConfig` prints the
same lines from the shared list.

## TLS / cert flow

- `auto_https off` — no ACME, ever. Certificates are static or boot-minted.
- `dnsblockd-cert-mint.service` (every boot, `Before=caddy.service`,
  `After/wants sops-nix`): signs a 365d dual-zone leaf
  (`home.lan`, `*.home.lan`, `larsartmann.cloud`, `*.larsartmann.cloud`) from
  the sops'd dnsblockd CA into `/run/dnsblockd-certs/` (RuntimeDirectory,
  0444 cert / 0400 key, caddy:caddy). The unit SELF-ASSERTS the four SANs on
  the signed leaf before install — a broken extfile fails the MINT (OnFailure
  → Discord), not the first TLS handshake.
- `systemd.services.caddy.requires = dnsblockd-cert-mint.service` — the
  fail-closed mechanism is LITERAL: a dead mint blocks the caddy start
  (aligned 2026-09-30; before that the code only had `after`/`wants` and the
  claim in this file + AGENTS.md was false).
- Hosts without `networking.local.cloudDomain` (VM tests) fall back to the
  static sops cert (`dnsblockd_server_cert`/`_key`).
- Client trust: the dnsblockd CA (already distributed). SAN superset, so
  home.lan behavior is unchanged by the mint.

**Hardening (2026-09-30):** `harden {}` + `CAP_NET_BIND_SERVICE` ONLY (the
May-era `CAP_NET_ADMIN` came from a dead ACME-DNS-challenge rationale in
`da147df6`; `NoNewPrivileges = mkForce false` was removed — ambient caps work
under NNP by design, caddy never calls setuid/setgid). Proof gate:
`checks.caddy-mint` boots caddy and handshakes TLS on both zones.

### Listener IP map — who owns :80 and :443 (verified live 2026-10-28)

Two different processes bind these ports on this host, on DIFFERENT addresses.
Nothing binds either port on loopback, so a `127.0.0.1:443` probe returns an
EMPTY response rather than a refusal — it looks like "the vHost is down" when
the vHost was never the thing you reached (hit live 2026-10-16).

| Address                    | Ports   | Owner       | Serves                                                                            |
| -------------------------- | ------- | ----------- | --------------------------------------------------------------------------------- |
| `networking.local.lanIP`   | 80, 443 | `caddy`     | Every real vHost, the unknown-host 404 catch-all, and the `*.home.lan` wildcard   |
| `networking.local.blockIP` | 80, 443 | `dnsblockd` | Block pages + the scoped filter proxy (ADR-0018) on temp-allowed / filtered names |

Defaults live in `platforms/nixos/system/local-network.nix` (`.150` / `.200`).
Live probe: `ss -ltnp | rg ':443'` shows `192.168.1.150:443` and
`192.168.1.200:443` and no `0.0.0.0` or `127.0.0.1` row. The resolver's own
`:53` is the exception — it binds `0.0.0.0`, which is why the readiness gate
probes it there. Consequence for smoke tests: always connect to `lanIP`
explicitly —

```bash
printf 'GET / HTTP/1.1\r\nHost: <vhost>\r\nConnection: close\r\n\r\n' \
  | openssl s_client -quiet -connect <lanIP>:443 -servername <vhost>
```

`dnsblockd`'s block-page listener comes from `listen_addr` / `port` /
`tls_port` in the generated YAML; `stats_addr`/`stats_port` stay on
`127.0.0.1:9090` and are the ONLY loopback listeners on the box.

## Ops

- **No post-deploy restart, no reload** — since 2026-11-24 neither happens:
  the module pins `services.caddy.enableReload = false`, so nixpkgs wires
  `restartTriggers = configFile` and switch-to-configuration itself restarts
  caddy whenever the config changes (guarantees the running process matches
  the generation — reload cannot pick up binary/env changes; F68 doctrine,
  2026-10-25). History: the old deploy.sh restart band-aid ("reload broken
  by PrivateTmp") misattributed the 2026-08-08 exit-4 — the real cause was
  ExecReload pointing at a config path nixpkgs no longer renders; live
  reloads with PrivateTmp=true succeeded Nov 19/23 once the path matched,
  and the 26.11 bump's `enableReload` default flip to true had silently
  re-armed reload (the Nov 19/23 stc reloads were that drift). The explicit
  pin + band-aid removal (item-4 root-cause fix) make the class
  structurally unreachable. NEVER set `enableReload = true`.
- Manual: `sudo systemctl restart caddy.service` (mint re-runs at boot only;
  restart does NOT remint — the 365d leaf persists in /run until reboot).
- Validate config without restarting: `caddy validate --config
  /etc/caddy/caddy_config` (rendered Caddyfile is at `/etc/caddy/caddy_config`,
  a store-path symlink — the upstream `/etc/caddy/Caddyfile` path is NOT
  used). **Run it as the `caddy` user, never as root** (2026-12-31, 6 min 25 s
  with every vHost down): `validate` loads the configuration in its own
  process, and loading opens every access log — so a vHost whose log file
  does not exist yet gets it from the validating user. Validated as root,
  the two files of a new vHost were `root:root 640`, the next
  `systemctl restart caddy.service` died at `loading initial config: …
  setting up custom log 'log113': opening log writer … permission denied`,
  and the edge was down until `chown caddy:caddy` of those files and a
  `start`. The form that is safe:
  `sudo -u caddy env HOME=/var/lib/caddy caddy validate --config /etc/caddy/caddy_config --adapter caddyfile`
  (proven 2026-12-31 13:36: Valid configuration, nothing created as root).
  `caddy adapt` alone opens nothing and may run as any user. If a start
  failed this way: `sudo find /var/log/caddy -maxdepth 1 ! -user caddy`
  names the files, `chown caddy:caddy` of them, `systemctl start caddy`.
  The unit's own `+`-privileged pre-start (`caddy-logdir-own`, the
  hot-tier module's `healOwnership`) chowns the directory alone, not its
  files (row in `docs/todo/upstream.md`).
- **A Caddy that answers an older configuration than the rendered file
  (2026-12-19, 2026-12-31).** When a switch stops Caddy and the stop runs
  into its five-second timeout, `Restart=always` starts it again five
  seconds later — which can be BEFORE the activation reaches `setting up
  /etc`, so the new process loads the PREVIOUS generation's file (the
  journal: `Stopped Caddy` 06:53:50, `Started Caddy` 06:54:18, `setting up
  /etc...` 06:54:40 on 2026-12-31). A later switch whose Caddyfile equals the
  running generation's leaves the unit alone, so nothing corrects it: on
  2026-12-31 the process served generation 1101's sites (129 hosts, without
  the redirect and without `stargazer-log`) under generations 1102 and 1103
  for two and a half hours. Detection, ten seconds, no sudo for the first
  half: `caddy adapt --config /etc/caddy/caddy_config --adapter caddyfile | jq -S .`
  against `sudo cat /var/lib/caddy/.config/caddy/autosave.json | jq -S .`
  (the copy of what the process loaded at its start; equal key-sorted
  means the process serves the rendered file; `systemctl show caddy.service
  -p ExecMainStartTimestamp` older than the last switch is the tell).
  Repair: `sudo systemctl restart caddy.service` (about 6 s without the
  edge; every stream through it is cut) — with the restart READ BACK, in
  the same command: `systemctl is-active caddy.service` and the unit's
  journal for `"level":"error"`, because `restart` answers 0 for a unit
  that then dies on the first start (2026-12-31 09:15:53).
- Bind posture: `default_bind <lan-ip>` — caddy listens ONLY on the LAN IP
  (never 0.0.0.0), so dnsblockd's block-page server on the blockIP
  (`:80`/`:443`) and caddy coexist. NetBird VPN needs no extra bind: the
  client routes the whole LAN subnet and traffic arrives AT the LAN IP.
- HTTP/3 is live: caddy serves h3 on UDP/443 (opened in the firewall
  2026-09-30; before that VPN/external clients chased Alt-Svc QUIC into a
  blackhole — LAN was unaffected, eno1 is a trusted interface).

## encode / compression behavior (verified 2026-10-06, Caddy 2.11.4)

`commonConfig` sets `encode zstd gzip` on EVERY vHost, but Caddy's default
response matcher is a Content-Type **allowlist** (text/*, json/js/xml variants,
fonts, `image/svg+xml*`, `image/vnd.microsoft.icon*`, `image/x-icon*`,
application/x-protobuf, multipart/bag) + minimum 512 bytes. Empirically probed
on this host: html/json/svg → `Content-Encoding: zstd`; **png/jpeg/webp/mp4/
octet-stream → NOT encoded by Caddy**. Caddy also skips any response that
already has Content-Encoding (so app-compressed responses pass through
untouched) and disables encoding on 206 partial responses.

**Consequence:** if you observe `Content-Encoding: zstd/gzip` on image/* or
media responses, it came from the UPSTREAM app, not Caddy — `reverse_proxy`
forwards the client's `Accept-Encoding` unchanged, and browsers attach it to
every fetch including images, so backends with compression middleware
(Express/NestJS `compression`, Django GZipMiddleware, …) compress media
themselves. Distinguish by probing the backend port directly with
`Accept-Encoding` set; suppress app-side compression with
`header_up Accept-Encoding identity` on the relevant proxy block.

**Server-Timing:** no core support (no directive, no official plugin). Verified
recipe for a total-time metric (deferred set, milliseconds per RFC 9111 spec —
`{http.request.duration}` is a Go duration string, `duration_ms` is the ms
float):

```
header >Server-Timing "caddy;dur={http.request.duration_ms}"
```

Per-phase timings (proxy connect, app DB, …) must come from the apps — Caddy
passes backend-emitted Server-Timing headers through untouched. Total request
duration is also in every access-log line (`duration` field).

## Logs

- **Runtime** — the journal (M9, 2026-10-25): the default logger is
  `output stdout` + `format journald { wrap json }` (encoder needs 2.11.3+;
  syntax adapt-validated against 2.11.7), so caddy's own lines (reload/TLS/
  upstream-dial errors) land in the journal with priority prefixes and reach
  SigNoz through the journald receiver as service `caddy`. The global
  `/var/log/caddy/access.log` file is GONE — geometrikks no longer tails it
  (runtime lines only ever produced access_log_debug malformed rows there).
- **Per-vHost** `/var/log/caddy/access-<host>.log` — file output in every
  site block: mode 0640 (caddy rw + group r for crowdsec), roll 100MiB ×
  keep 3 / 168h, zstd-compressed on roll (M21; ~77 vHosts worst case ≈
  23 GiB uncompressed, far less compressed). A server RESTART (not reload)
  applies output-file option changes, and open(2) never re-modes existing
  files — the crowdsec re-chmod timer covers the transition.
- **Probe endpoints skip access logging** (M21): `/health /healthz /metrics
  /ping /up /api/healthz /api/server/ping /actuator/health` are `log_skip`ed <!-- format:allow -->
  in commonConfig — responses untouched, only the log row is dropped
  (gatus/post-deploy probes were ~80 req/min of noise into crowdsec +
  geometrikks).
- **No double-logging**: each request lands in exactly ONE per-vHost file;
  runtime lines land ONLY in the journal.
- crowdsec tails `/var/log/caddy/*.log` (glob; group-read re-asserted by its
  timer) — unaffected by the runtime-log switch.
- geometrikks tails the per-vHost files only (derivation matches the nixpkgs
  per-host default) — see `modules/nixos/services/geometrikks.nix`.
- **Access-log ingestion** (filelog receiver) now targets the per-vHost
  files — `docs/todo/monitoring.md`.
- **The `/var/log/caddy` mount is delegated (2026-11-12, W3b)**: the Samsung
  hot-tier mount family (subvol mount + dropLogsDirectory neutralization +
  ownership heal) lives at `modules/hot-tier/` in
  [github:LarsArtmann/nixos-modules](https://github.com/LarsArtmann/nixos-modules)
  (VM-tested there as `checks.hot-tier-caddy-vm`, incl. the Samsung-absent
  degraded node); `platforms/nixos/system/caddy-logs-hot.nix` is the fleet
  layer (device + subvol + caddy facts).

## Error pages

- **404** — branded page (notFoundRoot) served by both wildcard catch-alls
  WITH the 404 status (`error 404` + `handle_errors 404`).
- **502/503/504** — branded sibling pages (serverErrorRoot, one file per
  status) served by `handle_errors 502 503 504` in every upstream-bearing
  vHost (proxy helpers + hand-written proxy vHosts). file_server keeps the
  original error status. Static/redirect-only vHosts carry no such route
  (no upstream, no 5xx). Sandbox-proven 2026-10-25: dead backend → HTTP 502
  with the page naming 502.
- **Upstream 5xx RESPONSES** stay pass-through by decision (deep dive
  finding 2b): `handle_response` blocks that serve a page lose the upstream
  status (file_server answers 200), and replacing upstream 5xx bodies would
  break API clients. If ever needed, the opt-in pattern is a `status 5xx`
  response matcher + `handle_response` inside `proxyTo` (caddyserver/caddy
  #7283 context) — deliberately NOT wired.
- **10GB request bodies** — per-vHost `request_body { max_size 10GB }` in
  commonConfig is deliberate (Immich-class uploads); `read_body 15m` bounds
  slow-upload stalls (sized for 10GB at ~10Mbps with headroom).

## Cloud mirroring (split-horizon)

Every home.lan vHost is mirrored 1:1 under `larsartmann.cloud` by the
`mirrorCloud` filter at the end of `virtualHosts` — do NOT hand-write cloud
vHosts; new home.lan vHosts mirror automatically. The cloud catch-all serves
the same branded 404 page as home.lan (single page, `dash.home.lan` link).
Auth redirects deliberately stay on
`auth.home.lan` (VPN resolves both zones; oauth2-proxy whitelists the cloud
domain for post-login redirects only). NEVER publish cloud service names in
public DNS. Architecture: `docs/brainstorming/2026-09-30_netbird-larsartmann-cloud-selfhosted-vpn.md`.

## Post-deploy smoke coupling

`scripts/post-deploy-check.sh` reads `/etc/caddy/vhost-layers` (emitted by
caddy.nix at eval time: `layer sub port` per home.lan vHost) — the auth-gateway
block probes every rendered protected vHost (backend-down → SKIP; 5xx with a
listening backend → FAIL) and one plain vHost proves TLS + routing. The file
is derived from the RENDERED virtualHosts set, so a new vHost is smoke-covered
with zero script edits.

## Monitoring

- Gatus "Caddy" metrics check (`:2019`, the loopback metrics site; any Host
  is accepted).
- `caddy` in the integration registry (`monitored = true`, `vHost.layer =
  "none"` — Caddy OWNS the vHost/check surfaces; a self-referential vHost
  would be circular).
- SigNoz scrapes the `:2019` metrics site; `caddy_http_response_duration_seconds.sum`
  (dotted histogram suffix in SigNoz).
- **Per-host cardinality receipt (F12, live 2026-10-26 post-gen-949): 32
  distinct `host=` labels on the `caddy_http_*` families (~2.7k labelled
  series); 0 `_other` (no unmatched-Host traffic observed). Cardinality is
  bounded by the vHost set, not request paths.**
- Post-deploy: auth-gateway 500/502 detection (above) + plain-vHost probe.

### No admin API (2026-12-17)

`caddy.nix` sets `admin off` and serves `/metrics` from a loopback site
(`bind 127.0.0.1`, any Host). An eval assertion pins both halves. Nothing in a
deploy needs the API: `enableReload` is false, so a config change restarts
Caddy. `caddy reload` against this host has no endpoint to reach.

In the tree since `f95b3da94` (2026-12-17): a generation built before it
still runs the API. `GET http://127.0.0.1:2019/config/apps/` answers 200
there and 404 on the site.

Why: the API listened unauthenticated on `localhost:2019`, the address the
`caddy` CLI posts to by default. On 2026-12-15 at 15:13:23 CET a scratch
probe of another session ran `caddy reload` with a config that said
`admin off`; the CLI skipped that probe's instance (no API there) and posted
to production. Caddy 2.11.9 stops the running admin server as soon as it
reads `admin off` in the incoming config, before the new config is validated
(`replaceLocalAdminServer` in `admin.go`). The load was then rejected (HTTP
400, a cert file the service user could not read): every site kept serving,
but `/metrics` was gone until `sudo systemctl restart caddy` at 17:57:43.
The gatus check `Infrastructure/Caddy` was red for that time and its text
said all services were unreachable.

Reproduced on a scratch loopback port with the pinned binary
(`~/.cache/caddy-admin-reload/proof.sh`, 2026-12-17): the rejected load
leaves the admin route refused while the proxied site answers 200;
`SIGUSR1` brings the route back; with `admin off` and the metrics site a
reload against the port answers 404 and the site stays up. The site serves
the same registry the admin route served, minus
`caddy_admin_http_requests_total`.

If a Caddy ever runs with the API on again, the signature of this state is
`journalctl -u caddy | grep 'admin endpoint disabled'`.

### The TLS wedge after a rejected load (2026-12-15)

The 1 h 47 min of 2026-12-15 (16:10:27 to 17:57:49) in which every TLS
handshake on the LAN address hung while port 80 kept answering is a
consequence of the rejected load of 15:13:23 above. It was read from the
source of the pinned release (caddy 2.11.9, certmagic v0.25.6) and
reproduced; the journal of that day is gone.

1. `TLS.Provision` publishes its certificate-cache callback before it is
   finished. `certCache.SetOptions` installs `GetConfigForCert`, a closure
   over the half-provisioned app (`tls.go:220`); the certificate loaders run
   after it and return the load's error there (`tls.go:226-275`, that day an
   unreadable cert file); the app's automation state is created further down
   (`tls.go:295`). The load is rejected with HTTP 400 and the old config
   keeps serving, but the process-wide cache now answers "which config
   manages this certificate" with the broken app.
2. The cache's maintenance goroutine asks that question for every cached
   certificate at each OCSP tick (`maintain.go`, `updateOCSPStaples`): the
   broken app's policies are provisioned only after its loaders
   (`tls.go:295-320`), so it finds none for the name and `getConfigForName`
   dereferences the nil policy (`tls.go:899`, the frame of the reproduced
   stack). The tick of that day came at 16:10:27.
3. The panic unwinds `updateOCSPStaples` between its `RLock` and its
   `RUnlock`, which is not deferred, so the cache's read lock stays held.
   Handshakes still succeed until something takes the write lock; from that
   writer on every reader queues behind it and every handshake hangs.

Reproduced on a scratch loopback instance of the pinned binary
(`~/.cache/tq-000001a2/caddy-repro/repro3.sh`, 2026-12-23, an OCSP interval
of 2 s, admin and site on their own loopback ports): the rejected load; two
panics in `tls.cache.maintenance` with the stack
`certmagic.(*Cache).updateOCSPStaples` over `caddytls.(*TLS).getConfigForName`;
a handshake still answering 200 (186 bytes) after them; a good changed
config then hanging on its load (10 s timeout), and the next handshake
returning nothing in 5 s.

What closes the trigger on this edge: `admin off` (above) and a restart
instead of a reload (`enableReload` is false), so no in-process load runs on
production any more, rejected or not (read on generation 1084:
`/config/apps/` on `:2019` answers 404 and the unit's `ExecReload` is
empty). The upstream defect stays; the issue is drafted in
`docs/drafts/2026-12-23_caddy-tls-wedge-after-rejected-load-issue.md` and
waits for a read of master and the owner's hand.

Visible as what it is: the gatus check `Infrastructure / Caddy TLS
Handshake (the wedge)` makes one real TLS handshake through the edge every
minute under a 10 s timeout, and its alert names the cause and the remedy.
The remedy ends the wedge and nothing else does, the dead goroutine never
releases the lock: `sudo systemctl restart caddy.service`.

Not proven: which writer took the lock first on that day (a staple refresh
during a handshake or a later load; the scratch run needed a load). Not
built: a watchdog that restarts Caddy by itself; whether it is worth
building although the known trigger is closed is a `[decision]` row in
`docs/todo/services.md`.

## Edge tracing (OpenTelemetry spans, 2026-10-25)

Every vHost emits an OTel span per request via the `tracing` directive in
`commonConfig` (the single block shared by hand-written vHosts, the registry
fan-out, static roots, catch-alls and the cloud mirrors — 76 rendered site
blocks at the time of writing). Spans carry the OTel HTTP semantic attributes
(method, route, status, duration, client); the **span name is the requested
host** (`span {http.request.host}`), so SigNoz spanmetrics cardinality stays
bounded by the vHost count. Service name: `caddy` (`OTEL_SERVICE_NAME`).

- **Exporter**: OTLP over **HTTP** → the local SigNoz collector,
  `OTEL_EXPORTER_OTLP_ENDPOINT=http://localhost:4318` on the caddy unit
  (scheme REQUIRED — otel-go otlptracehttp is a URL parser; the 2026-08-14
  schemeless-endpoint hang class). Audited at eval time:
  `otel-endpoint-audit` expectation `caddy = "http-url"`.
  **PORT HISTORY (2026-10-26 battery catch):** the endpoint shipped pointed
  at the gRPC port :4317 (the audit expectation wrongly asserted
  otlptracegrpc) — the collector answered caddy's HTTP/1.1 POST with an
  h2c SETTINGS frame and EVERY export failed ("malformed HTTP response"),
  so spans were dark on gen-949. **FIX LIVE (gen-950, 2026-10-26 09:36):**
  2,685 caddy spans in the first 30 min, coverage gauge
  `signoz_traces_reporting{service="caddy"} = 1`, last-span age ~9 s,
  journal flood dead (zero malformed-export lines since the restart vs
  ~100/s before). Lesson: the endpoint-audit checked URL shape, not
  protocol-port agreement.
- **Coverage rail**: `signoz-coverage.expected.caddy` — wiring `env`,
  26h **request-driven** budget (gatus checks hit the backends directly, NOT
  through Caddy, so spans flow on human browsing + deploy smokes; an
  overnight without requests is healthy, not dark — dnsblockd doctrine).
  Still accurate post-`per_host`: that knob multiplies metric series per
  vHost, never span volume (F78 re-check 2026-10-26). The traces pipeline
  carries **no tail/probabilistic sampler** (`memory_limiter →
  signozspanmetrics/delta → batch → clickhousetraces + servicegraph`), so
  100% of edge spans are stored — the volume lever is the span-name-per-vHost
  bound, never a sampler (checked + live-proven 2026-10-26).
- **What this is NOT**: Caddy cannot continue trace context INTO the
  backends (no client-side instrumentation anywhere), and Forgejo itself has
  no OTel support (upstream #3972 was merged + reverted over licensing;
  never shipped). These are edge spans only — per-request status/duration
  per vHost, which is exactly the KFears #7216 "basic insight" need.
- **Verify spans flowing live** (post-deploy): hit any vHost, wait ~10 s,
  then
  `clickhouse-client --query "SELECT count() FROM signoz_traces.distributed_signoz_index_v3 WHERE timestamp > now() - INTERVAL 5 MINUTE AND resources_string['service.name'] = 'caddy'"`
  (same table the coverage collector sweeps; `serviceName` is NOT a column
  here — it lives in the `resources_string` map, and the legacy
  `distributed_signoz_spans` view is dead since the v3 schema). Or check
  `signoz_traces_reporting{service="caddy"}` on the next coverage scrape.
- Directive validated against the deployed caddy 2.11.7 binary; full
  rendered Caddyfile adapts cleanly (`caddy adapt`, 76 tracing blocks).

## HSTS

`Strict-Transport-Security max-age=31536000; includeSubDomains` is set on
every vHost via `commonConfig`. HSTS **preload is deliberately NOT
submitted** — home.lan is a private LAN zone (not a public TLD, unloadable
from the preload list if it ever breaks) and larsartmann.cloud serves only
LAN/VPN traffic; preloading would brick non-VPN external access patterns for
zero benefit.

## Header + privacy defaults (correct by default, M18 2026-10-26)

- **X-Forwarded-For is spoof-resistant**: `trusted_proxies` is unset, so
  Caddy IGNORES any client-supplied `X-Forwarded-For`/`X-Forwarded-Proto`
  and sets them from the immediate peer (2.5+ behavior). The LAN edge has
  no proxy in front — the value backends receive is the real client IP.
  Do not add `trusted_proxies` unless a real proxy lands in front.
- **Access-log identity**: per-vHost `access-*.log` lines carry client IPs
  (no auto-redaction — crowdsec + geometrikks need the real source); the
  8 probe paths (`log_skip @probe`) are the only suppression. Files are
  root/group-readable per the log roll defaults; journald runtime lines
  need systemd-journal membership to read.
- **Permissions-Policy** is the restrictive baseline
  `geolocation=(), microphone=(), camera=()` on every vHost (reviewed
  F70 2026-10-26: no vHost needs any of the three; add per-vHost only if a
  backend ever asks).
- **`hostOverride` users (F71 audit 2026-10-26): exactly one — bank-sync**
  (`Host: localhost`, because the daemon's DNS-rebinding guard 403s any
  non-localhost Host on its loopback bind). The integration-registry
  option defaults to `null` (no rewrite) everywhere else — audit again if
  a second user appears.
- **`enableReload` stays false** (rationale lives as a comment next to
  `services.caddy` in `caddy.nix`): restarts are the honest, cheap op on
  this edge.

## Caching

Caddy does no server-side caching. Its entire cache influence is header
policy in `commonConfig`: a **set-if-absent** `?Cache-Control "no-cache"`
default, so every vHost revalidates unless the backend sends its own
`Cache-Control` (apps owning content-addressed media, e.g. Immich's
`immutable`, are preserved; `file_server` vHosts get the default).

The hand-written `monitor` vHost additionally force-overrides
`no-cache, no-store, must-revalidate` on `/ui/index.html` + `/ui/bootstrap.js`
(`faae52ac`): a stale cached `bootstrap.js` requests old content hashes, the
SPA fallback masks the 404 as `text/html`, and the browser MIME-errors. The
monitor365 server now ships this policy itself (entry points `no-cache,
no-store, must-revalidate`, trunk-hashed assets `immutable`), so the Caddy
override is redundant once that upstream rev is locked + deployed — removal
is tracked in `docs/todo/services.md`; the global `?` default remains the
backstop for any backend that sends no cache headers.

Re-check note (F67, 2026-10-26): after the row-293 override removal lands,
re-verify WHICH surface owns the header live (`curl -sI` on
`/ui/bootstrap.js` → upstream `immutable` on assets, Caddy default only
where the backend is silent) — the `?` set-if-absent default must stay the
backstop, never fight a backend that already sets `Cache-Control`.

## Feature deep dive (2026-10-25)

Full adoption audit vs Caddy 2.11: `docs/research/2026-10-25_caddy-deep-dive.html`
— verdict **89/100 (very high)**: 24 of 27 applicable capabilities fully
leveraged, 0 anti-patterns, version-current (2.11.7 = upstream latest). Three
findings (Pareto-ranked, none urgent): (1) `metrics { per_host }` unused —
ADOPTED 2026-10-25 (globalConfig; per-vHost RED metrics live); (2) dead
backends serve plain-text 502 — ADOPTED 2026-10-25 (`handle_errors 502 503
504` + branded serverErrorRoot in every upstream-bearing vHost; upstream 5xx
responses stay pass-through by decision — see Error pages below); (3) caddy
runtime logs invisible to the journald→SigNoz pipeline — ADOPTED 2026-10-25
(`output stdout` + `format journald { wrap json }` on the default logger;
global access.log dropped, geometrikks tail removed, per-vHost files
unchanged). Refresh triggers: next caddy major bump, adoption of any remaining
finding, or a change to the helper/vHost architecture.

Post-adoption notes (2026-10-25, edge plan M22/M23): all three findings were
adopted and deployed the SAME day — the version-currency leg re-verified at
closeout (nixpkgs lock `fe13242` rev-pin, lastModified 2026-10-23, carries
caddy 2.11.7 = upstream latest; the pin audit trail lives in the flake-input
pin notice). Inventory granularity: audit rows 8 (request_body 10GB) and 9
(read_body timeout) were split — next refresh should keep them separate
(cap = size bound via commonConfig; timeout = servers.timeouts, different
surfaces, different owners).

## 2026-09-30 config review — verdict table

| #  | Finding                                         | Disposition                                                                  |
| -- | ----------------------------------------------- | ---------------------------------------------------------------------------- |
| 1  | HTTP/3 QUIC blackhole (UDP/443 dropped)         | FIXED — UDP/443 opened (`platforms/nixos/system/networking.nix`)             |
| 2  | After+Requires claim vs after+wants code        | FIXED — `requires` added; AGENTS.md anchor updated                           |
| 3  | Uncommented `NoNewPrivileges = mkForce false`   | FIXED — override REMOVED (rationale was stale lore, `da147df6`)              |
| 4  | `CAP_NET_ADMIN` with no live justification      | FIXED — dropped from bounding + ambient sets; `checks.caddy-mint` proves it  |
| 5  | `default_bind` uncommented                      | FIXED — comment documents syntax-fix origin + collision + NetBird routing    |
| 6  | port+root both set silently serves static       | FIXED — XOR assertion in integration.nix (negative-tested)                   |
| 7  | Vestigial `protectedVHost _subdomain` param     | FIXED — param removed, all call sites updated                                |
| 8  | `monitor365.enable` missing `or false` guard    | FIXED                                                                        |
| 9  | Per-vHost logs lack roll bounds                 | DOCUMENTED (Caddy defaults 100MiB×10/file; aggregate bounded by vHost count) |
| 10 | Mint installs whatever the extfile produced     | FIXED — SAN self-assert in the mint script                                   |
| 11 | Hand-written vHosts not DNS-asserted            | FIXED — eval assertion + ghost-entry warning (alerts allowlisted)            |
| 12 | No caddy runbook                                | FIXED — this document                                                        |
| 13 | Hand-maintained smoke AUTH_VHOSTS (drift class) | FIXED — derived from `/etc/caddy/vhost-layers`                               |
| 14 | Plain vHosts had zero deploy-smoke coverage     | FIXED — derived plain-vHost probe                                            |
