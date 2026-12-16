# SystemNix Domain Language

Ubiquitous language for the SystemNix infrastructure domain. Terms used consistently across code, docs, and conversations.

---

## Infrastructure Core

| Term                 | Definition                                                                                                  |
| -------------------- | ----------------------------------------------------------------------------------------------------------- |
| **SystemNix**        | Cross-platform Nix flake managing macOS (nix-darwin) + NixOS configurations declaratively                   |
| **evo-x2**           | NixOS host — AMD Ryzen AI Max+ 395 (Strix Halo), 128 GB RAM, x86_64-linux                                   |
| **rpi3-dns**         | Raspberry Pi 3, aarch64-linux, 192.168.1.151, 886 MiB usable RAM, 30 G SD card; DNS failover peer of evo-x2 |
| **kaby**             | Retired gaming PC as a home server — Intel i7-7700K (Kaby Lake), 32 GB DDR4, GeForce GTX 1080; sshd first, Niri desktop and CPU llama.cpp as options; no `home.lan` record, reachable as `kaby.local` |
| **Lars-MacBook-Air** | macOS host — Apple Silicon, aarch64-darwin                                                                  |
| **primaryUser**      | The main user account: `lars` on NixOS, `larsartmann` on macOS. Referenced via `config.users.primaryUser`   |
| **domain**           | The local DNS domain: `home.lan`. All services are subdomains (`immich.home.lan`, `forgejo.home.lan`, etc.) |
| **LAN**              | The local network (`192.168.1.0/24`). Trusted by the firewall — all services accessible from LAN            |
| **WAN**              | External network. Firewall denies by default — only ports 22/53/80/443 open                                 |

## DNS

| Term                | Definition                                                                                                                                          |
| ------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| **dnsblockd**       | Custom Go DNS resolver replacing Unbound. Embeds sdns: DNSSEC, DoT, DoH, caching, local zones, blocklists                                           |
| **sdns**            | Stubby-derived DNS stub resolver library. dnsblockd wraps it with Go bindings                                                                       |
| **Blocklist**       | A curated list of domains to block (ads, trackers, malware). ~4M+ entries across 23 lists (realized mapping 4,296,867 domains, verified 2026-10-01) |
| **Local zone**      | DNS entries for `*.home.lan` — resolved locally by dnsblockd, not forwarded upstream                                                                |
| **Local subdomain** | An explicitly listed hostname in `dnsLocal.localSubdomains`. Required because dnsblockd's sdns resolver does NOT support wildcard records           |
| **DNS failover peer** | Second dnsblockd instance on rpi3-dns that clients fall back to: same blocklists and zones, but not a second evo-x2 (no gateway lie, no journal)  |
| **keepalived**      | VRRP that moves the virtual DNS address 192.168.1.53 between evo-x2 (priority 100, MASTER, eno1) and rpi3-dns (50, BACKUP, noPreempt, eth0)         |
| **Gateway asymmetry** | The DNS lie / decrypt overlay (`gatewayEnabled`) is evo-x2-only, so a lying failover peer would flip-flop the household between capture and truth |
| **SD card discipline** | No write-heavy state on the Pi's SD card: the dnsblockd journal is off there (`services.dns-blocker.journal.enable = false`)                     |
| **Block-IP mode**    | `dnsBlockResponse = "zero_ip"`: upstream's historical name for the ADDRESS answer. A blocked name resolves to the host's block IP (`.200` on evo-x2, `.151` on rpi3-dns), never to 0.0.0.0, and that answer sends the browser to the block page |
| **Block-page listener** | dnsblockd's HTTP/HTTPS listener on the block IP (`blockPort`/`blockTLSPort`, 80/443). Serves the block page and its visitor forms only; the module opens both ports in the firewall (`openFirewall`) |
| **Stats listener**   | dnsblockd's second listener, pinned to `127.0.0.1`: dashboard, `/stats` and the admin API. The operator panel is `dnsblock.home.lan` on evo-x2; rpi3-dns has none |

## WiFi Failover

| Term | Definition |
| --- | --- |
| **WiFi failover** | Standby failover of evo-x2's default route from the wired primary (`eno1`, static, metric 0) to the phone hotspot on `wlan0` (NetworkManager, metric 100), run by the `wifi-failover-watch` daemon. Standby, never ECMP: the hotspot is metered. Two triggers move traffic to the fallback: the cable's carrier and the uplink reachability trigger |
| **Uplink reachability trigger** | The second trigger (`services.wifi-failover.reachabilityCheck`, on for evo-x2): a dead ISP leaves the cable linked, so the carrier trigger never fires. Every 5 s the daemon pings `1.1.1.1` and `9.9.9.9` through the primary; any answer counts as reachable. When every target is silent for `failoverAfterSeconds` (30 s) and the fallback path answers in the same round, the primary's default route is demoted. One silent round never fails over; a daemon that starts during an outage needs three rounds (about 10 s) instead of a whole window |
| **Demoted route** | The primary's default route after the uplink reachability trigger fired: kept in the table at `demoteMetric` (10000) instead of deleted. It loses against the fallback's route, so ordinary traffic takes `wlan0`, and it serves only sockets bound to the primary, which is how the failback probe keeps testing the ISP. Carrier loss deletes the pinned route instead; nothing is demoted there |
| **Failback window** | `failbackAfterSeconds` (120 s): how long the demoted primary must answer in every consecutive round before it is promoted again (demoted copy removed, the metric-0 route back). One silent round restarts the window. A cable flap during an outage, or a daemon start that finds a demoted route, resumes demoted and never re-pins a dead uplink |
| **HOLD** | The verdict when neither path works: the uplink is unreachable and the fallback is off or itself internet-less. Nothing is rerouted: a `HOLD:` journal line at most every 5 min, a critical `outage` notice on entry and then every 30 min, and `outage-over` once the uplink answers. An ISP outage with the hotspot out of range is a HOLD by design, because the standby exists only while the hotspot is on |

## SSO / Authentication

| Term                                      | Definition                                                                                                                   |
| ----------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| **Pocket ID**                             | Passkey-only OIDC Identity Provider at `auth.home.lan`. Sole IdP for the system                                              |
| **Layer 1 (Native OIDC)**                 | App integrates directly with Pocket ID via OIDC. Caddy uses plain `reverse_proxy` (no forward-auth)                          |
| **Layer 2 (Forward Auth)**                | App has no native auth. Caddy `protectedVHost` gates external access behind oauth2-proxy. LAN bypass open                    |
| **Layer 2+ (Unconditional Forward Auth)** | App internal auth disabled (impersonation mode). Caddy applies forward-auth to ALL requests — no LAN bypass                  |
| **oauth2-proxy**                          | OAuth2 proxy that mediates between Caddy and Pocket ID for Layer 2/Layer 2+ services                                         |
| **OIDC client**                           | An application registered in Pocket ID with a `clientId` and client secret                                                   |
| **Client secret provisioning**            | The process of creating an OIDC client in Pocket ID and writing its secret to `/var/lib/pocket-id/client-secrets/<clientId>` |
| **Double-auth conflict**                  | When a Layer 1 service (native OIDC) is placed behind `protectedVHost` (Layer 2), causing an infinite redirect loop          |

## Caddy

| Term               | Definition                                                                                                                               |
| ------------------ | ---------------------------------------------------------------------------------------------------------------------------------------- |
| **protectedVHost** | Caddy vHost helper that applies oauth2-proxy forward-auth for external clients with LAN bypass                                           |
| **proxyTo**        | Canonical reverse_proxy wrapper that adds `header_up X-Real-IP {remote_host}`. ALL reverse_proxy directives must use this                |
| **commonConfig**   | Caddy snippet providing security headers (HSTS, nosniff), compression (zstd/gzip), and `-Server` suppression. All vHosts MUST include it |

## Storage

| Term          | Definition                                                                                                                         |
| ------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| **BTRFS**     | Copy-on-Write filesystem used on evo-x2. Root (`@`) and data (`/data`) are separate partitions                                     |
| **btrbk**     | Automated BTRFS snapshot tool. Daily snapshots at 23:00, 14-day + 4-week retention                                                 |
| **Subvolume** | BTRFS named subdivision. `@` is root, `/data` is toplevel (subvolid=5)                                                             |
| **Scrub**     | BTRFS integrity check that verifies checksums across all data/metadata. Monthly via `autoScrub`                                    |
| **ZRAM swap** | Compressed swap in RAM (62 GiB, `/dev/zram0`; live `/proc/swaps` 2026-11-14 — was ~16 GiB in early docs). Replaces disk-based swap |
| **GPUActive** | TTM buffer objects consuming system RAM. The #1 memory consumer on Strix Halo (51+ GiB). Only visible in `/proc/meminfo`           |
| **Offsite Borg** | The third copy: `borgbackup-job-hetzner` on evo-x2 writes the irreplaceable set to a Hetzner StorageBox over SSH port 23 (runbook `docs/services/offsite-borg.md`) |
| **Seed** | The first archive of the offsite Borg repository. It uploads the whole irreplaceable set over WAN, in hours to days; every later archive sends only what changed |
| **Crossed mount** | A mount point under a path the offsite Borg job backs up whose data belongs in the archive. Borg crosses filesystem boundaries, so every other mount under a backed-up path must be excluded; the module's mount audit fails the evaluation until each one is one of the two (`services.offsite-borg.crossedMounts`) |

## Desktop

| Term                         | Definition                                                                                    |
| ---------------------------- | --------------------------------------------------------------------------------------------- |
| **DankMaterialShell (DMS)**  | Quickshell-based desktop shell. Replaces Waybar, Dunst, wlogout, swaylock, and rofi           |
| **Quickshell**               | QtQuick desktop shell framework. DMS is built on it                                           |
| **niri**                     | Scrollable-tiling Wayland compositor. Primary WM on evo-x2                                    |
| **Helium**                   | Ungoogled Chromium fork (Chromium 158). Primary browser. NOT Electron — a full Chromium build |
| **Managed extension policy** | A Chromium policy for one extension, written under "3rdparty".extensions."<id>" in /etc/chromium/policies/managed. Helium reads that directory only, and the entries there are the policies themselves: a nested "policy" wrapper is dropped and the extension sees nothing. |

## Display Telemetry

| Term | Definition |
| --- | --- |
| **Display telemetry** | The sampler (`display-telemetry` service, `modules/nixos/services/display-telemetry.nix`) that reads the monitor on `DP-1` over DDC/CI every few seconds and writes one JSON sample file, and the Home Assistant sensors made from it. Read only: the sampler never writes a VCP feature |
| **Monitor state** | What the monitor does with this host's picture: `showing`, `asleep`, `other-input`, `unreadable`, `silent`, `blank` or `absent`. `sensor.monitor_state` in Home Assistant; the hours showing are counted from it |
| **LG code** | A VCP feature code of LG's own that the MCCS standard does not name (`0x15` picture mode, `0xF6` energy saving, `0xF7` response time, `0xF8` Adaptive-Sync, `0xF9` black stabilizer, `0xFE` gamma). Read, never written |
| **DDC verdict** | Why a DDC/CI read gave nothing: `permission`, `no-bus`, `timeout`, `partial` or `silent`. `sensor.display_telemetry` carries it as `ddc_error`; the post-deploy battery's §29 prints it |

## Observability

| Term                  | Definition                                                                          |
| --------------------- | ----------------------------------------------------------------------------------- |
| **SigNoz**            | OpenTelemetry-native observability platform. Traces, metrics, logs                  |
| **Gatus**             | Automated health check monitor. 354 endpoints (2026-12-15, counted on the evo-x2 configuration; the five Home Assistant checks and the two BTRFS pool checks are among them), Discord alerts on failure |
| **system-health**     | Prometheus textfile collector for systemd state, memory, GPUActive, DuckDB pressure |
| **Post-deploy check** | Functional smoke test that verifies services work (not just that they're alive)     |
| **Infra health bridge** | Loopback HTTP daemon of `services.infra-health` (`127.0.0.1:8114`, Go package `pkgs/infra-health`) that probes PostgreSQL and every enabled Redis server in their own protocol (SSLRequest, PING) and answers 200 `ok`, or 503 with one line per failing target; the Gatus checks "Infra Health Bridge", "PostgreSQL" and "Redis" and the PostgreSQL and Redis tiles of PapDashboard read its routes `/healthz`, `/postgres` and `/redis`. It replaces bare TCP-connect checks for infrastructure that speaks no HTTP |
| **Monitored-only tile** | A PapDashboard tile that has a `checkUrl` and no `href`: it is probed server-side like any linked tile and shows a real status dot, but the card is not a link (used for infrastructure with no page of its own, such as PostgreSQL and Redis behind the infra health bridge) |
| **Incident pipeline** | go-taskqueue ADR-0021 flow: error reports (`POST /api/v1/errors`, token-gated) become `error.observed` facts on `incident:<fingerprint>` streams; the pool's sweeper mints prio-120 (first) / prio-150 (regression) agent fix tasks |
| **Error beacon**      | `problems.home.lan/beacon.js` — embeddable script capturing web client errors (`onerror` + `unhandledrejection`), POSTing to `/report` where Caddy injects the tq-api Bearer token server-side (the token never reaches the browser) |
| **ai-meter** | Loopback metering proxy every OpenAI-compatible AI call routes through. Records token counts (facts) in a JSONL ledger and derives reference cost at the current price table |
| **Wait budget** | The longest one call may queue and retry at the gate before ai-meter answers it with a 429 of its own (`max_wait_seconds`; 270 s on this host). A retry enters with a whole new budget |
| **Kept place** | A call sent back at the end of its budget keeps its position in the queue as long as the client keeps sending it: the memory lasts five minutes from the latest arrival and ends with an answer no client retries |
| **Reference price** | The pay-as-you-go list price configured for a model in `services.ai-meter.costs`: what routed traffic WOULD cost, not what the coding plan bills (credits). Invented prices are banned; an unpriced model meters tokens exactly at $0 |
| **Restatement** | Re-pricing of every recorded call when a reference price lands, is corrected or is withdrawn. Automatic: the cost counter replays the ledger at each ai-meter start and the spend-rate panels derive cost from the token counters at query time. Never a manual backfill |
| **In flight** | A call inside ai-meter that is waiting on its provider, counted per client, provider and model by `ai_meter_active_requests`. It says that a client is waiting, not whether the provider is throttling |
| **Priced query** | A dashboard query the renderer derives from the token counters and the price table (`_ai-meter-dashboard.nix`): the spend rate in total, per model and per client, and the spend of the last 24 hours. Never read off the cost counter, whose steps are restatements |
| **Request outcome** | How a request through ai-meter ends: **served** (the provider answered 2xx), **not admitted** (ai-meter itself answered 429 because the call waited out its budget without a provider slot, or a usage window is spent) or **failed** (everything else). Success and failure figures count not-admitted requests as neither; they have their own panels. A call the client sends again after a retry answer is a new request |
| **Not admitted** | The proxy's own 429 answer to a client (`ai_meter_admission_outcomes_total` with outcome `timeout` or `circuit`). A delay, not a failure: the answer carries `Retry-After` and the call keeps its place in the queue. `gave_up` is not part of it: there the provider's own 429 is passed on, which is a failure |
| **Compliance evidence** | The frozen v1 JSON payload `buildflow compliance --json` emits (per-repo state, runs, step rows, failures, gate findings). Overview's `/compliance` heatmap consumes it as-is; absent evidence renders Unknown, never green. Produced by a timer, not in-service, because BuildFlow's state DB lives in the primary user's 0700 home |
| **Code risk hotspot** | A file ranked by `go-hotspot`'s churn × complexity score over a git window (machine-cadence commits filtered at the source). Overview's `/risk` matrix ran the CLI per discovered repo until 2026-12-10, when the owner ruled the precomputation unneeded (it read 29.42 TiB, 40 % of all disk reads in 7.3 days); `hotspotSource` is off |
| **Parca**            | Continuous-profiling server on loopback (`127.0.0.1:8115`, UI at `parca.<domain>`): stores whole-host CPU profiles sampled by parca-agent and serves flamegraphs over any time window. It replaces nothing: SigNoz has no profiling at its locked revision |
| **parca-agent**      | The root eBPF sampler behind Parca: 19 samples per second per CPU, every process, kernel and user stacks, nothing instrumented. While it is dead no samples are collected, although the server keeps serving what it stored |
| **Profile freshness** | `parca_profile_fresh{window="10m"}`: 1 while the Parca server holds process labels for the last 10 minutes. The gauge that separates an idle host from a blind one |

## Pointer Decoration

| Term | Definition |
| --- | --- |
| **Pink ribbon cursor** | The pink bow that follows the pointer on evo-x2 (19:00-21:00 and 01:00-03:00 always, plus any fast motion). Quickshell overlay plus a Go libinput tracker, upstream `github:LarsArtmann/pink-ribbon`, one NixOS line to enable. |
| **Clock window** | A local-time span `HH:MM-HH:MM` in which the bow shows without motion; the defaults are 19:00-21:00 and 01:00-03:00, and a window may wrap midnight. |
| **Hole probe** | The click-through overlay window minus a small hole at the estimated pointer: while the pointer is inside, a `MouseArea` reports the real position, which becomes the tracker's next fix. |

## Home Energy Metering

| Term | Definition |
| --- | --- |
| **Home Assistant** | nixpkgs `services.home-assistant` on `127.0.0.1:8117`, fronted as `hass.home.lan`. It has three jobs, reading the metered plug and pricing its energy, speaking announcements on the speaker, and showing the body and activity series the owner's phone uploads; no other automation runs through it. Users sign in through Pocket ID: the `auth_oidc` custom component takes over Home Assistant's login page and links the Pocket ID user `lars` to the owner account at the first sign-in; every other Pocket ID identity is denied. The owner's password is the break-glass login, and the vHost is plain, because the sign-in is Home Assistant's own |
| **Metered plug** | The Shelly Plug M Gen3 behind an LG display, at `192.168.1.153` on the LAN, read by Home Assistant's `shelly` integration. The metered sensors take every `shelly` sensor by device: power is summed per device, energy is the largest reading per device (one Shelly switch exposes three entities with the energy class). A second plug joins without a config change. Until a plug reports a number the sensors are `unknown`, never 0 |
| **Electricity price** | The `input_number.electricity_price` helper in PLN per kWh: what the owner pays, all-in. It starts at `services.home-assistant.energyPrice` (1.10) and is edited in the UI |
| **HTTP settings store** | `/var/lib/hass/.storage/http`, where Home Assistant keeps bind address, port and trusted proxies from 2026.12 on. The module renders it at build time and the unit seeds it at the first start; a YAML `http:` block is only a five-minute trial there, and the module refuses one |

## Health Series

| Term | Definition |
| --- | --- |
| **Phone series** | The sensors the companion app on the owner's phone uploads from Health Connect (openScale writes its weigh-ins there), about 146 entities `sensor.motorola_edge_60_<name>`. The body ones arrive in base units without a state class, so the health module derives readable sensors from them (`sensor.body_weight` in kg, `sensor.body_mass_index`, `sensor.body_fat`, the masses, the kcal calories) with long-term statistics; a derived sensor is `unknown`, never 0, without a source |
| **Health dashboard** | The YAML dashboard "Health" at `hass.home.lan/health-overview` (the path needs a hyphen), tabs Body, Activity and Phone, rendered from the health module the way the energy dashboard is. It names only entities of its module and of the phone; the phone's location, network and notification sensors stay off it |
| **Body height** | The helper `input_number.body_height` in centimetres: the height the body mass index is computed with when the phone has none. Set once in its tile, kept across restarts |
| **Database copy** | `home-assistant-backup`: the nightly online SQLite copy of `/var/lib/hass/home-assistant_v2.db` to `/mnt/pool/backups/home-assistant/home-assistant-db-<date>.sqlite` (03:10, 14 days, freshness-checked), in the restic and offsite Borg sets. The recorder keeps 365 days |

## Speaker Announcements

| Term | Definition |
| --- | --- |
| **Announcement** | One spoken message on the speaker, played by calling `script.announce` with a `message`, otherwise with the text of the `input_text.announcement` helper; the script is queued, so announcements play one after another |
| **Speech server** | Wyoming Piper 2.5.4 on this host, unit `wyoming-piper-home-assistant.service`, listening on loopback only: it turns announcement text into speech, and Home Assistant exposes it as the entity `tts.piper` |
| **Clip** | The audio file Home Assistant makes from a speech request and serves under `/api/tts_proxy/` |
| **Clip address** | `services.home-assistant.announcements.clipAddress`, the plain HTTP address the speaker fetches a clip from; it is Home Assistant's `internal_url` |
| **Clip listener** | The Caddy site at the clip address: it proxies the clip path to Home Assistant and answers 404 everywhere else |
| **Speaker** | The Google Nest Audio as a Cast device, the media player `media_player.nestaudio6203` |
| **Wyoming entry** | The one config entry made by hand (Settings, Devices and services, Add integration, Wyoming); the Cast entry appeared by itself through mDNS discovery on a fresh instance, but not on the live instance after its restart of 2026-12-15, where both entries were made through the config-flow API |

## Local AI

| Term | Definition |
| --- | --- |
| **llama-chat** | The local chat brain: one llama.cpp child behind a weightless router, loaded on demand. Consumers reach it through ai-meter (`/v1/llama-chat`); the server default is thinking off |
| **Plain lens** | The crush model entry `llama-chat/<alias>`: the brain with thinking off. Budget-bound turns (the commit daemon) run on it, and it carries no thinking field |
| **Thinking lens** | The crush model entry `llama-chat-thinking/<alias>`: the same brain, reasoning on every turn. crush wires thinking through the model record, so the lens is a second entry over one served model, never a second load |
| **Effort level** | One of the brain's reasoning levels (`services.llama-chat.reasoningEfforts`: low, high and xhigh on the Qwen4 template). A request names it as `reasoning_effort` together with the provider's `enable_thinking` extra body; alone, that field is refused |

## Service Patterns

| Term                       | Definition                                                                                                                    |
| -------------------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| **harden**                 | Systemd serviceConfig helper that applies security hardening (NoNewPrivileges, ProtectSystem, etc.)                           |
| **hardenUser**             | User-service variant of `harden` — omits ProtectHome/ProtectSystem (user namespace)                                           |
| **serviceDefaults**        | Systemd defaults for always-running services (Restart=always, start-limit hardening)                                          |
| **serviceOneshotDefaults** | Systemd defaults for one-shot services (Restart=no)                                                                           |
| **Provisioner**            | A `Type=oneshot` + `RemainAfterExit=true` service that bootstraps resources (OIDC clients, alert rules, DB schemas)           |
| **restartTriggers**        | List of store paths that, when changed, trigger a service restart. Critical for provisioners and static-file-serving services |
| **onFailure**              | Alert routing helper that sends a Discord notification when a service fails                                                   |
| **waitDnsReady**           | DNS-gate dependency that blocks service start until dnsblockd is resolving                                                    |
