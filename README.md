<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/brand/logo-dark.svg">
  <img src="docs/brand/logo-light.svg" alt="SystemNix" width="320">
</picture>

**Declarative cross-platform system configuration using Nix.**

SystemNix manages both macOS (nix-darwin) and NixOS systems through a single, reproducible Nix flake. All system settings, packages, services, and user configurations are defined in code and applied consistently across machines.

## What You Get

| Category                 | Tools & Services                                                                                                                                                                                                                                                                                                |
| ------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Languages**            | Go 1.26, Node.js, Bun, Python 3.13, Rust                                                                                                                                                                                                                                                                        |
| **Cloud & Infra**        | AWS CLI, GCP SDK, kubectl, Helm, Terraform                                                                                                                                                                                                                                                                      |
| **Development**          | Git, GitHub CLI, Git Town, JetBrains Toolbox, Zed, Sublime Text 4, Fish shell, tmux, Zellij                                                                                                                                                                                                                     |
| **Desktop (NixOS)**      | Niri (Wayland tiling), DankMaterialShell (Quickshell) status bar / notifications / launcher / lock, SDDM, Ghostty, Kitty, Helium (Chromium browser), Sway (backup WM), Rofi (Sway fallback only)                                                                                                                |
| **Self-Hosted Services** | Immich (photos), Forgejo (Git), Paperless-ngx (documents + AI), SigNoz (observability), SearXNG (privacy search), Pocket ID (SSO), Hermes AI, Gatus, PapDashboard (alert hub + services dashboard), Browser History, InboxClean (Gmail assistant), CV server, Crush Daily, Attic (binary cache), Miniflux (RSS) |
| **AI/ML**                | FastFlowLM (Qwen MoE on AMD NPU), llama-rag (embeddings + reranking on GPU), llama.cpp, AMD XDNA NPU driver                                                                                                                                                                                                     |
| **Security**             | Gitleaks, sops-nix, AppArmor, Fail2ban, ClamAV, Touch ID for sudo (macOS)                                                                                                                                                                                                                                       |
| **Monitoring**           | SigNoz (76 alert rules, 11 dashboards), Gatus (363 health checks, Discord alerting), system-health textfile collectors, sev1 desktop escalation                                                                                                                                                                 |
| **Networking**           | Caddy reverse proxy (TLS), dnsblockd embedded resolver (sdns: DNSSEC, DoT, DoH), SearXNG metasearch, ~4M+ blocked domains                                                                                                                                                                                       |
| **Storage**              | BTRFS with btrbk snapshots (daily, sent to a 2×16TB RAID1 HDD pool), ZRAM swap (~62 GiB at 50% of visible RAM), weekly scrub, daily fstrim                                                                                                                                                                      |

## Quick Start

### Prerequisites

- macOS (Apple Silicon) or Linux (x86_64) with Nix installed
- Administrative access

### Installation

```bash
# Install Nix (Determinate Systems installer)
curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install

# Clone and apply configuration
git clone https://github.com/LarsArtmann/SystemNix.git ~/projects/SystemNix
cd ~/projects/SystemNix
nix run .#deploy         # Build and deploy to current system
nix flake check --no-build  # Validate configuration syntax
```

### Target Systems

| System                   | Hardware                           | Configuration                | Command            |
| ------------------------ | ---------------------------------- | ---------------------------- | ------------------ |
| macOS (Lars-MacBook-Air) | Apple Silicon, 24GB RAM, 256GB SSD | `flake.nix#Lars-MacBook-Air` | `nix run .#deploy` |
| NixOS (evo-x2)           | AMD Ryzen AI Max+ 395, 128GB RAM   | `flake.nix#evo-x2`           | `nix run .#deploy` |

## Architecture

```
SystemNix/
├── flake.nix                    # Main entry point with flake-parts
├── modules/nixos/services/     # 118 NixOS service modules (auto-discovered by filename)
├── modules/nixos/desktop/      # 13 desktop modules (auto-discovered)
├── pkgs/                        # Custom packages (fastflowlm, systemd-graph, nix-import-lint, dms-plugins/ with 12 widgets + 2 community)
├── overlays/                    # Shared + Linux-only overlays (callPackage + flake-input overlays)
├── lib/                         # 15 files exporting 13+ helpers (harden, ports, mkDockerServiceFactory, ...)
├── platforms/
│   ├── common/                  # Shared across platforms (~80% of config)
│   │   ├── home-base.nix        # Home Manager base (20 program modules)
│   │   ├── programs/            # Fish, Zsh, Bash, Starship, Git, tmux, ...
│   │   ├── packages/            # Cross-platform packages & fonts
│   │   └── environment/         # Nix daemon settings
│   ├── darwin/                  # macOS-specific (nix-darwin)
│   │   ├── default.nix          # System config
│   │   ├── home.nix             # User config
│   │   ├── services/            # LaunchAgents (ActivityWatch, Crush updates)
│   │   └── programs/            # Chrome policies, shell aliases
│   └── nixos/                   # NixOS-specific
│       ├── system/              # Boot, networking, BTRFS snapshots, DNS blocker
│       ├── desktop/             # Niri, DankMaterialShell (Quickshell), ssh-suspend-guard
│       ├── hardware/            # AMD GPU/NPU, Bluetooth, hardware config
│       ├── programs/            # Rofi (Sway backup), Yazi, Zellij, Chromium
│       └── users/               # Home Manager user config
├── scripts/                     # 72 operational scripts (shell + Python)
├── bench/                       # CPU benchmark suite: the runner, its pinned toolchain, the recorded runs (`bench/README.md`)
└── docs/                        # Architecture decisions (ADRs), status reports, troubleshooting
```

## NixOS Services (evo-x2)

All services are defined as flake-parts modules, reverse-proxied through Caddy with TLS, and monitored by Gatus (387 health checks) + SigNoz (76 alert rules, 11 dashboards). Re-derived 2026-12-31 for +1 stargazer-log module and its 2 Gatus checks, landed unstamped by a parallel session; 385→386 re-stamped 2026-12-31 by the done-prompt pass, three checks having landed after the 03:19 stamp without one (`doc-counts` was red at `c1f2b84f6`). gatus 386→387 re-stamped 2026-12-31 (Bank-Sync Legal Entities, the tripwire of the bank-sync legal-entities block). Counts re-derived 2026-10-24, gatus 356→357 re-stamped 2026-12-16 (one check added by a parallel session between stamps; the 356 stamp was already stale), gatus 352→354 re-stamped 2026-12-15 (Home Assistant Speech + Home Assistant Speaker Path, the speaker announcements of the home-assistant module), gatus 351→352 re-stamped 2026-12-14 (Home Assistant sign-in door check, counted on the evo-x2 configuration), gatus 228→229 re-stamped 2026-10-25 (alert-relay health endpoint, e22397e03), 229→230 same day (node-exporter textfile self-health check, F25/F26), 230→231 same day (unit crash-loop/churn consumption check — the 2026-10-20..25 nsfw 239-restart invisible-loop class), 231→232 same day (Memory Guard Load-Bearing per-boot trip escalation), SigNoz 47→49 same day (unit crash-loop + restart-churn rules), 49→51 same day (/data usage warn>85% + critical>90% — SUPERB T19/F67), counts 131→132 + mkRule 51→52 re-stamped 2026-10-25 (caddy-perhost-drift-audit module + caddy per-host 5xx rule), 132→133 + gatus 232→234 same day (opencloud pilot module + its 2 checks), 133→134 + gatus 234→235 same day (journal-serve module + its Hauptbuch check — owner g-2 vHost answer), 236 re-derived 2026-10-27 (working-tree count vs the 235 stamp — the re-arm wave landed an endpoint without a re-stamp), 134→135 2026-10-26 (media-atlas groundwork module — RO PG role + Immich archive read access, no port/vHost yet; media-atlas v0.1 plan L11), 135→137 2026-10-26 (late-applications + ordering-cycle-audit modules — the gitea-runner/geometrikks/crowdsec deleted-start-job ordering-cycle class fix), 137→138 + gatus 236→237 2026-10-27 (signoz-migrator-guard module + its SigNoz Migrator Guard check — the 1010 squash-gap detector), 138→139 + gatus 237→239 2026-10-27 (btrfs-balance-watch module + its Btrfs Balance Failure Watch check, and the storage-collector freshness check — storage-crisis plan S24/S25), gatus 239→241 2026-10-27 (CV CRM mirror dead-letter alarm + crm-status endpoint liveness — the 2026-10-27 CRM-mirror incident bundle, cv.nix), gatus 241→243 2026-10-28 (paperless-triage module's two document-triage checks, daemon sweep 2bd54ef — endpoint-list diff-verified 2026-11-08: the earlier "browser-history AI-endpoint rewire checks" attribution was inferred from the sibling status-report FILENAME and is false — that strand rewired the LLM API endpoint and added zero gatus checks), 243→247 2026-10-28 (sibling endpoint waves + this session's 2 dnsblockd freshness checks; doc-counts caught every missing re-stamp), 139→141 2026-10-28 (paperless-triage module — the document-triage gate; re-stamped alongside the queue batch's lint close-out), 140→141 2026-10-28 (dns-caddy-wildcard-audit — the DNS-wildcard ↔ Caddy-catch-all pairing guard), gatus 247→250 2026-10-29 (paperless-triage gate pair — the 2026-10-28 stamp bumped only the module count and missed gatus, doc-counts caught it; + the media-atlas endpoint wave), gatus 250→251 2026-10-29 (nsfw-classifier-provider endpoint — the nsfw GPU-fallback wave, doc-counts catch), 141→142 + gatus 251→252 + mkRule 52→53 2026-10-29 (crush-events module — StopFailure/permission telemetry collector + freshness canary + provider-errors-sustained rule; crush-0990 plan T16), gatus 252→253 + mkRule 53→54 + SigNoz 51→52 same day (NetBird Mesh Connection client local-metrics check + netbird management-stream rule — the leverage pass), gatus 253→255 2026-10-29 (a sibling session's endpoint wave landed committed without a re-stamp; re-derived during the paperless metadata audit), gatus 255 2026-10-30 (media-atlas nightlies-fresh check — the C10 last-success stamps surfaced via /health/timers; doc-counts catch), 142→143 2026-11-01 (cvagent module — the daily scan+mesh timer into the CV checkout; doc-counts catch), 143→144 2026-11-01 (audible-sync module — the audible-sync pipeline service; doc-counts catch), gatus 255 re-derived 2026-11-02 (the F3.5 'Browser History' /health addition was a DUPLICATE of the integration-registry check in browser-history.nix — gatus panics on non-unique name+group and restart-looped 131× before the dedup; doc-counts counts endpoints, not collisions, so a NEW eval-time name+group uniqueness gate in gatus-config.nix now guards the class), gatus 255→253 2026-11-03 (llama-chat + paperless-gpt config-disabled — the freeze #41-#44 containment; their endpoint pairs went with them; doc-counts catch), gatus 253→254 same day (offsite-borg go-live — the enable flip activated the Offsite Borg Job Service endpoint; doc-counts catch), gatus 254→280 2026-11-04 (backup-coordination per-backup freshness wave — one `Backup Freshness: <name>` endpoint per registered backup, 26 on evo-x2, each on its own alert episode so a chronically-red aggregate stops masking new stale backups; doc-counts catch), 144→145 2026-11-04 (pim-sync module — the wave's services.pim-sync host half; doc-counts catch), 145→146 2026-11-05 (post-crash-calm-gate module — landed uncounted by its session; doc-counts catch during the standalone flake check), 146→147 2026-11-06 (trash-metrics module — the parked-trash observability leg; doc-counts catch), 147→148 2026-11-07 (vm-top-metrics module — the top-N VmSize reservation-cascade early-warning collector, b0d70d73 postmortem row; landed by its session's daemon sweep, doc-counts catch), 148→149 2026-11-08 (integration-manifest module — the manifest bridge: eval truth baked into the system build; doc-counts catch), 149→150 same day (script-port-audit module — the scripts-surface port-literal eval gate, nix-native plan T5), 150→153 2026-11-10 (journal-import — landed unstamped after the script-port-audit stamp; + timesheets + invoices-dashboard — the 2026-11-10 billing-service wave; doc-counts catch), row-depth verified 2026-10-24 (7 stale rows corrected: SigNoz dashboards 6→10 + cAdvisor removed, Overview/DNS-Blocker/indexer URLs added, bank-sync + indexer-web deploy-state fixed, Dual-WAN marked disabled) — enforced by `checks.doc-counts` (`nix eval .#nixosModules` → 193 2027-01-01 (+4 — `gmbhg.nix`, `contract-automation.nix`, `legal-graph.nix`, `ksef-sandbox.nix`, the data-mesh intake; prior → 189 2026-12-31 (+1 — `grimmory.nix`, the Grimmory ebook library module for Kanyu, a parallel session's wave; its pool-recovery restartUnits row added by the CI-triage session completing that wave's audit rows); 187 2026-12-26 (+1 — `lead-engine.nix`, the read-only web UI of the owner's sales-lead engine; module + file census agree at 200 files / 13 helpers / 187 modules); 186 2026-12-26 (+2 — `touchbase.nix`, the outbound touchpoint daemon behind its arming gate, and `business-networking.nix`, the `bn web` dashboard over the owner's checkout; module + file census agree at 199 files / 13 helpers / 186 modules); 184 2026-12-26 (+1 — `pocket-id-mail-failures.nix`, Pocket ID's mail send failures as a textfile collector, docs/services/pocket-id.md); 183 2026-12-26 (+1 — `ciview.nix`, the Forgejo Actions overview of every repository of the owner at ciview.home.lan, docs/services/ciview.md); 182 2026-12-22 (+1 — `home-assistant-television-browser.nix`, the browser of the television as a remote in Home Assistant); 2026-12-21 (181, +1 — `television-hook.nix`: the television's boot hook compared with the generation on a timer and re-applied from evo-x2, with the proof that it ran since the kernel of the set started; +1 — `dms-lock-pam.nix`, a parallel session's, counted honestly at re-derive); 179 2026-12-20 (+1 — `television-dashboard.nix` (landed 12-20 16:39 without a stamp)); 2026-12-20 (+1 — `paperless-facts.nix` (landed 12-19 13:44 without a stamp)); 2026-12-19 (+2 — time-server: the LAN time server, chrony on rpi3-dns answering NTP for the LAN, every other NixOS host lists it first; home-assistant-television, which landed the same morning without a stamp; 2026-12-17 — +1 home-assistant-sleep: the bedtime and the wake-up read from the phone, `services.home-assistant.sleep`); 2026-12-16 (+1 — hydra: the Nix CI module (`services.hydra-ci`, hydra.home.lan, plain vHost); before it +1 — storbi: the inventory web-app module, upstream github:LarsArtmann/storbi nixosModules.default + the SystemNix layering module (subdomain storbi.home.lan, protected vHost), runbook docs/services/storbi.md; prior 168 2026-12-14 (+1 — display-telemetry: the display sampler that publishes what the displays of a host are doing for Home Assistant, landed unstamped via its 2026-12-14 12:32 daemon commit; doc-counts catch at the pre-commit hook; prior 167 2026-12-13 (+1 — tracking-papers-web: the print-log history and gallery web server module, landed unstamped via its 2026-12-12 18:08 daemon commit; doc-counts catch at a status recheck; prior 166 2026-12-11 (+1 — home-assistant: the Home Assistant module, landed unstamped via its 2026-12-11 daemon commit; doc-counts catch in the plan-A10 triage; prior 165 2026-12-10 (+1 — keepassxc-quick-unlock: the KeePassXC quick-unlock desktop module, landed unstamped via its 2026-12-10 daemon commit; doc-counts catch at the deploy battery; prior 164 2026-12-09 (+2 — +1 nextd: the dispatch-queue integration surfaces module (textfile collector + registry entry + tile + vHost), docs/services/nextd.md; +1 sibling-session module unstamped, counted honestly at re-derive (the 2026-11-09 precedent); doc-counts catch; prior 162 2026-12-07 (+1 infra-health — the PostgreSQL/Redis probe exporter module, landed with its `pkgs/infra-health` package via the 2026-12-07 daemon commits unstamped; doc-counts catch; prior 161 2026-12-03: +1 knowledge-graph — the static knowledge.<domain> Layer 2 vHost module over the site store path, runbook docs/services/knowledge-graph.md; doc-counts catch; prior 160 2026-12-01: +1 mount-boot-safety-audit — the eval gate that every non-boot-critical mount point carries `nofail` (the nine emergency boots of 2026-11-30..12-01 class); doc-counts catch; prior 159 2026-11-28: +1 reports-system — the report-management web app integration module (upstream github:LarsArtmann/testing nixosModules.reports-system + the SystemNix layering module, the 04:33 upstream-first wave's SystemNix half); prior 2026-11-25: +1 kdump-capture-path, the kdump capture-path contract (docs/services/kdump-capture-path.md); +1 quotaboard — the quotaboard.home.lan exposure module (vHost + 2 Gatus checks + dashboard tile); prior 2026-11-24: −1 attic decommission — cache.home.lan module deleted, the empty binary cache removed, owner directive; prior 2026-11-24: +1 supplements-weekly-print — the weekly supplements-print module rode its 06:22 daemon commit unstamped; doc-counts catch; prior 2026-11-21: +1 summit-planner — the local conference-planner loopback service module; doc-counts catch; prior 2026-11-15: −1 audible-sync retired — its content moved upstream into github:LarsArtmann/audiblesync nixosModules.default, the extraction wave; wrapper re-locked 0b55ba9; ONE dashboard tile; prior 2026-11-14: +1 audiblesync — the AudibleSync WebUI module, locked upstream e8ef419; doc-counts catch; prior 2026-11-13: +1 journal-mesh — the ADR-0009 real-time mesh module rode its 11:29 wave unstamped — doc-counts catch during the nats io-tier/gatus fix battery; prior 2026-11-12: +1 rode the mail-relay-verdicts module wave unstamped — doc-counts catch during the GCP-panel repair commit) `nix eval .#nixosConfigurations.evo-x2.config.services.gatus.settings.endpoints --apply 'x: builtins.length x'` → 398 2027-01-01 (+10 of the data-mesh intake — gmbhg 3, contract-automation 2, legal-graph 3, ksef-sandbox 2 — beside one endpoint of another session that the 387 stamp had left out, re-derived with them; prior → 387 2026-12-31 (+1 check: Bank-Sync Legal Entities, the tripwire of the bank-sync legal-entities block); prior 386 2026-12-31 (+1 check landed after the 385 stamp of 03:19 without a stamp, not named — the diff since `6a5a74f67` adds "Paperless Facts page" beside the stargazer-log pair; the `doc-counts` catch at the done-prompt pass); prior 385 2026-12-31 (+4 checks: +2 Grimmory registry checks (Grimmory, Grimmory vHost), +1 Backup Freshness: grimmory, +1 unattributed parallel-session endpoint); prior 379 2026-12-27 (+3 checks: llama.cpp Reranker Down, llama.cpp Reranker Inference and llama.cpp Rogue Servers, added by other sessions' commits without a stamp); 376 2026-12-26 (+1 check: lead-engine, the `/readyz` registry check of the lead-engine module, enabled on evo-x2); 375 2026-12-26 (+3 checks: bn dashboard and bn prospects, the two pages of the `bn web` dashboard, and Backup Freshness: touchbase); 372 2026-12-26 (+1 check: Monitoring / Pocket ID Mail, the collector of Pocket ID's mail send failures); 371 2026-12-26 (+1 check: Infrastructure / Mail Relay Canary, the weekly canary's staleness gauge; +1 check that the stamp of 2026-12-26 did not count, not named); 369 2026-12-26 (+2 checks: CI View ready + CI View vHost, the ciview module's registry checks); 367 2026-12-23 (+1 check: Infrastructure / Caddy TLS Handshake (the wedge), a real TLS handshake through the edge under a 10 s timeout; +1 check that a parallel session landed without a stamp: Infrastructure / Backup Freshness: journal-documents, named on 2026-12-22 by comparing the endpoint names evaluated at 961f66f5a and at 50140facb); 2026-12-20 (365, +3 checks that other sessions landed on 2026-12-20 without a stamp: Journald Stale and two more not named); 362 2026-12-20 (+2 Paperless Facts health + Paperless Facts ledger, the paperless-facts module's registry checks, which landed 2026-12-19 without a stamp); 2026-12-16 (+2 Hydra ready + Hydra Webhook Endpoint Rejects Unsigned Pushes, the hydra module's registry checks, and +1 from a module another session landed since the last stamp; before that +2 Storbi ready + Storbi page, the storbi.home.lan module's registry checks; +2 Home Assistant Speech + Home Assistant Speaker Path, the home-assistant module's speaker-announcement checks (the sibling session's same-day wave, counted honestly at re-derive — the 2026-11-09 precedent); prior 352 2026-12-14 (+1 Home Assistant Sign-in, the login page's hand-over to Pocket ID; 351 on 2026-12-13: +2 BTRFS Pool Metadata Fill and BTRFS Pool Headroom, the storage-collector per-fsid checks with VM-test legs; 349→351; prior +3: Tracking-papers web and Tracking-papers API, the tracking-papers-web module's two checks, landed unstamped via its 2026-12-12 18:08 daemon commit, and one more endpoint that the recheck did not attribute; prior 346 2026-12-11 (+2 Home Assistant and Home Assistant Backend, the home-assistant module's two checks, landed unstamped via its 2026-12-11 daemon commit; doc-counts catch in the plan-A10 triage; prior 344 2026-12-10 (+1 Parca Agent, the sampler's own /metrics probe; before that +7 2026-12-09 — +3 nextd: nextd UI / nextd Service Health / nextd Queue Freshness (the dispatch-queue wave, docs/services/nextd.md); +4 sibling endpoints riding unstamped waves, counted honestly at re-derive (the 2026-11-09 precedent); doc-counts catch; prior → 336 2026-12-08 (+1 SEV1 Bridge Fresh, the sev1-bridge textfile freshness check that closes the phantom-green presence check, task 000001a24b5a; prior → 335 2026-12-07 (re-derived, not bumped: measured 334 at 672a9d2bb before this wave, 335 with its one addition, the "Helium Passkey Policy" check; the 333 stamp below was already one behind; prior → 333 2026-12-07 (re-derived, not bumped: the count crossed 333, then 332, then 333 inside one hour while parallel sessions worked the infra-health wave, so it is re-derived against eval truth each time rather than adjusted by hand; doc-counts catch; prior 330 2026-12-03: +1 Knowledge Graph — the knowledge.<domain> registry check, absolute URL over the static root; +1 foreign endpoint that landed unstamped before this wave, counted honestly at re-derive — the 2026-11-09 precedent; doc-counts catch; prior → 328 2026-11-30 (+1 CI Runner Cache Cap — the forgejo runner cache over-cap signal check in buildcache.nix, landed via the 06:xx daemon commits unstamped; doc-counts catch at the 07:24 deploy battery; prior → 327 2026-11-28 (+4 reports-system — the integration wave's registry checks: Reports live / Reports ready / Reports version + the Backup Freshness reports-system endpoint; prior → 323 2026-11-26 (+1 foreign unstamped endpoint — the integration-registry wave rode the day's daemon commits (2026-11-09 precedent), doc-counts catch during the overview compliance/code-risk deploy; prior → 322 2026-11-25 (+2 Quotaboard ready + Quotaboard quotas API — the quotaboard.home.lan exposure module's registry checks; prior → 320 2026-11-25 (+1 Forgejo Mirror Re-interval, the N-strike quarantine metric's endpoint; prior → 319 2026-11-24 (−2 attic decommission — the Attic Binary Cache + Attic Storage Size registry checks went with the removed module; prior → 321 2026-11-24 (+1 Rust Cache Critical — the foreign rust-cache wave's endpoint, rode its 21:02 daemon commit unstamped (the 2026-11-09 precedent); doc-counts catch during the GLM-5.4 deploy battery; prior → 320 2026-11-24 (+2 ai-meter viewer + ai-meter dashboard — the ai-meter.home.lan viewer wave's registry checks; +2 further foreign endpoints counted honestly at re-derive, committed unstamped via today's daemon waves (the 2026-11-09 precedent); prior → 316 2026-11-24 (+1 Polkit Agent Slot — the polkit-agent-metrics slot-ownership check in gatus-config.nix, the 2026-10-04 polkit report §f.11 monitoring leg; doc-counts catch; prior → 315 2026-11-23 (+1 Overview vHost — the full-serving-chain registry check in overview.nix, the 2026-10-07 outage-invisibility batch's gap: the auth-gateway 502 class had no standing probe while :8083 was green; doc-counts catch; prior → 314 2026-11-21 (+2 summit-planner: the /healthz registry check + its Backup Freshness endpoint from the new backup registry entry — the per-backup wave class; doc-counts catch; prior → 312 2026-11-19 (311→312 re-derived during the continuation-IV deploy battery: llama-chat's gatus check REMOVED −1 by the on-demand socket-activation return [7ae2a7c84 — an active probe is a cold-load treadmill] while +2 landed unstamped with the 11-18/19 pbx-follow-ups + health/canary wave; doc-counts catch; prior → 311 2026-11-18 (309→311: project-discovery dashboard + project-discovery daemon — the admin-WebUI bridge wiring wave's registry checks (gatus's first HTTP window into the unix-socket daemon); doc-counts catch; prior 307→309 2026-11-17: PapDashboard Federation Lag + PapDashboard Replica (pbx) — the papdashboard federation/replica monitoring wave landed unstamped via daemon sweeps; doc-counts catch during the cv-server port-gate commit; prior 302→307 2026-11-16: outbound email channel wave — CV Outbound Bounce + CV Reply Loop Telemetry registry checks (cv.nix) + Resend DKIM Record / send CNAME / rsend CNAME DNS value-match checks (gatus-config.nix), the CV funnel-reactivation batch's deployment leg, docs/operations/health-alerting.md §"Outbound email channel" recipes; prior 299→301: AudibleSync health + AudibleSync dashboard — the audiblesync integration wave's registry checks; prior 301→302: +1 foreign unstamped endpoint counted honestly at re-derive, doc-counts catch; prior 298→299 2026-11-13: NATS JetStream — the journal-mesh broker's loopback TCP probe, the nats io-tier/gatus fix wave's monitoring leg; doc-counts catch; prior 298 2026-11-11 (297→298: DNS Forwarder Cold — dnsblockd forward-path cold-probe sentinel, the dnsblockd loop-review session's wave landed unstamped via daemon sweep 513084277; doc-counts catch during the audible-sync seed-start deploy attempts; prior 296→297: CV Server Health /health check — the centralized-email endgame wave's cvChecks, landed unstamped via daemon sweep; doc-counts catch during the residue-session deploy battery; prior 295→296: Bank-Sync SCA Tokenless Streak sentinel — the stale-break-glass gauge alarm landed 2026-11-11 unstamped on the anchor; doc-counts catch; prior: 286→295 2026-11-10: timesheets + invoices-dashboard integration wave — per-service registry readiness/health pairs + Backup Freshness endpoints for the two new pool backups; the parallel 06:25 session's integration; doc-counts catch), 286 2026-11-09 (re-derived — the nsfw rework's 280→279 stamp under-counted its own tree, a +1 endpoint rode the 00:1x window unstamped; doc-counts catch during the restic stale-lock fix), 280→282 2026-11-08 (mr-sync Dashboard endpoint — the SUPERB own-project delegation wave enabled mr-sync-dashboard's registry check; +1 sibling-session endpoint rode unstamped; doc-counts catch during the D1 deploy battery), 282→283 2026-11-08 (Enabled But Inactive Units — the enabled-but-inactive detection net's consumer check, this session; the sweep metric shipped 2026-10-06), 283→284 2026-11-09 (Nix Store Usage — the /nix GC-retention growth threshold check, task 000001a1bdadc729), 284→285 2026-11-09 (Gatus Chronic Red — the mr-sync 15-days-unacted escalation signal, same task), 285→286 2026-11-09 (PapDashboard Ingest — the ingest-freshness check riding the system-health reachable/last-ok gauges, task 000001a1bf60aa5348fa309ba6f300000000), gatus 295→296 2026-11-11 (Bank-Sync SCA Tokenless Streak sentinel — the stale-break-glass gauge alarm, AGENTS/07 poison-law alert; doc-counts catch); gatus 323→327 2026-11-29 (re-derived from the live generation-1034 `gatus.yaml`, three independent counts; the four additions since the 323 stamp were not attributed one by one — window closeout `2026-11-29_02-13_*`); 78 `mkRule` sites (re-derived 2026-12-09: +2 nextd — Service Down + Queue Stale, docs/services/nextd.md) + 11 dashboard JSONs in `modules/nixos/services/_signoz-alerts.nix` (re-derived 2026-12-07: +7 `rpi3-*` rules and +1 `rpi3-dns.json` dashboard from the Pi metrics wave; the 2026-11-11 stamp said 61 while the file already carried 76 sites, so the stamp was re-derived rather than bumped — the reconcile-and-gate ask stays open in docs/todo/monitoring.md; prior note: +1 memory-throttle-chronic, the between-deploy MemoryHigh tripwire)):

| Service             | Port             | URL                      | Description                                                                                                                                                                 |
| ------------------- | ---------------- | ------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Caddy**           | 443              | `*.home.lan`             | Reverse proxy with sops-managed TLS certs                                                                                                                                   |
| **Immich**          | 2283             | `immich.home.lan`        | Self-hosted Google Photos alternative (PostgreSQL + Redis + ML)                                                                                                             |
| **OpenCloud**       | 9200             | `cloud.home.lan`         | File sync & share pilot (posix driver, Pocket ID OIDC, LAN/VPN-only)                                                                                                        |
| **Forgejo**         | 3000             | `forgejo.home.lan`       | Self-hosted Git forge with GitHub mirror sync & Actions                                                                                                                     |
| **SigNoz**          | 4317, 4318, 8080 | `signoz.home.lan`        | Observability: traces, metrics, logs + node_exporter, 11 dashboards                                                                                                         |
| **Pocket ID**       | 1411             | `auth.home.lan`          | Passkey-based SSO/IDP + oauth2-proxy forward auth                                                                                                                           |
| **Hermes**          | —                | —                        | AI agent gateway (Discord bot, cron scheduler, multi-provider LLM)                                                                                                          |
| **Paperless-ngx**   | 2892             | `paperless.home.lan`     | Document management + OCR + AI tagging (PG backend, Tika/Gotenberg, NPU LLM)                                                                                                |
| **PapDashboard**    | 8088             | `dash.home.lan`          | Alert lifecycle hub + NPU insight enricher + services dashboard (ingests Gatus; old `alerts.home.lan` redirects)                                                            |
| **Browser History** | 8087             | `history.home.lan`       | Cross-device browser history (WebAuthn + Pocket ID OIDC)                                                                                                                    |
| **InboxClean**      | 8099             | `inbox.home.lan`         | Gmail AI assistant (event-sourced, multi-account, HTMX dashboard)                                                                                                           |
| **CV server**       | 8098             | `cv.home.lan`            | Resume/CV generator (typst PDF, pipeline scanner + LLM evaluation)                                                                                                          |
| **CV Agent**        | 8787 (loopback)  | `cvagent.home.lan`       | Code-derived CV evidence: daily scan+mesh export into the CV checkout, read-only dashboard (Layer 2 protected)                                                              |
| **TaskChampion**    | 10222            | `tasks.home.lan`         | Taskwarrior sync server (cross-platform + Android)                                                                                                                          |
| **Overview**        | 8083             | `overview.home.lan`      | Local project dashboard (git repo discovery, stats, activity)                                                                                                               |
| **Logs**            | —                | `logs.home.lan`          | Redirect to the SigNoz logs explorer (Dozzle retired with the Docker removal, 2026-10-08)                                                                                   |
| **Mail Relay**      | 25               | —                        | Central outbound SMTP null client (loopback-only, relays via Resend; Paperless/Forgejo/system mail)                                                                         |
| **Miniflux**        | 8101             | `rss.home.lan`           | Minimalist RSS reader (Go + local PostgreSQL, native OIDC via Pocket ID)                                                                                                    |
| **Hydra**           | 8121             | `hydra.home.lan`         | Nix CI server: builds repositories from their Forgejo mirrors and reports each build as a commit status                                                                     |
| **Kith CRM**        | 8091             | `crm.home.lan`*          | Event-sourced CRM (Go + go-cqrs-lite) — Twenty replacement, rebranded **Ledger → Kith** 2026-10-08; Pocket ID OIDC is the only sign-in since 2026-10-17 (`-passkeys=false`) |
| **indexer-web**     | 8105             | `index.home.lan`         | Event-sourced docs index WebUI (deployed)                                                                                                                                   |
| **NetBird VPN**     | 51820            | —                        | Self-hosted WireGuard mesh (pbx control plane) — CONNECTED 2026-10-15 (evo-x2 enrolled; runbook `docs/services/net-vpn.md`)                                                 |
| **NSFW Filter**     | 8104             | `nsfw.home.lan`          | Go/ONNX NSFW image server — browser-extension backend (auto-discovery + pairing token)                                                                                      |
| **bank-sync**       | 8097             | `banksync.home.lan`      | Wise bank-sync dashboard (Layer 2 protected; canary + Paperless/Qonto sync units deployed)                                                                                  |
| **journal-serve**   | 8484 (loopback)  | `journal.home.lan`       | Hauptbuch dashboard over the journal accounting kernel (Layer 2 protected; unit binds loopback only until upstream T16 auth)                                                |
| **File Renamer**    | 8086             | `renamer.home.lan`       | AI file-and-image renamer service                                                                                                                                           |
| **Monitor365**      | 3001             | `monitor.home.lan`       | Device monitoring agent + server dashboard (re-enabled 2026-10-18 after the upstream preparedSrc restructure unblocked the build)                                           |
| **OpenSEO**         | 3002             | `seo.home.lan`           | Self-hosted SEO suite (rank tracking, keyword research)                                                                                                                     |
| **Crush Daily**     | 8081             | `daily.home.lan`         | AI-powered development insights from Crush databases                                                                                                                        |
| **Quotaboard**      | 8791 (loopback)  | `quotaboard.home.lan`    | AI coding-plan quota dashboard (Z.ai GLM + Synthetic; always-on user service, Layer 2 protected)                                                                            |
| **PMA**             | —                | —                        | Projects Management Automation (AI commit messages, repo discovery)                                                                                                         |
| **Dual-WAN**        | —                | —                        | MPTCP dual-WAN with route health monitoring (module in-tree, currently disabled)                                                                                            |
| **Gatus**           | 9410             | `status.home.lan`        | Health check monitoring with Discord alerts                                                                                                                                 |
| **DNS Blocker**     | 53, 8050         | `dnsblock.home.lan`      | dnsblockd (embedded sdns resolver: DNSSEC, DoT, DoH, caching), 23 blocklists, ~4M+ domains blocked                                                                          |
| **Mullvad VPN**     | —                | —                        | WireGuard VPN — currently disabled (talpid_dns corrupted resolv.conf)                                                                                                       |
| **DiscordSync**     | —                | —                        | Continuous Discord channel backup bot                                                                                                                                       |
| **SearXNG**         | 8889             | `search.home.lan`        | Privacy metasearch engine (70+ engines, no tracking, JSON API for agents, DuckDuckGo icons)                                                                                 |
| **FastFlowLM**      | 52625            | —                        | NPU LLM server (Qwen3.6 MoE, socket-activated, OpenAI-compatible)                                                                                                           |
| **llama-rag**       | 8848, 8849       | —                        | GPU embeddings (bge-m3) + reranking (bge-reranker-v2-m3) for RAG                                                                                                            |
| **llama-vlm**       | 8127             | —                        | iGPU socket-activated vision server (Gemma-4-E4B, the visionreviewd model; idle-stop)                                                                                       |
| **systemd-graph**   | 8847             | `graph.home.lan`         | Live systemd dependency graph (LAN-only)                                                                                                                                    |
| **timer-monitor**   | —                | `timers.home.lan`        | Read-only systemd services+timers audit (LAN-only)                                                                                                                          |
| **Storbi**          | 8494 (loopback)  | `storbi.home.lan`        | Inventory web app (items, stock, orders, packages; Templ/HTMX, no app auth — protected layer)                                                                               |
| **Lead engine**     | 8126 (loopback)  | `lead-engine.home.lan`   | Read-only sales-lead dashboard (funnel, sync queue, lead pool; Go, no app auth, protected layer)                                                                            |
| **Stars log**       | 8131 (loopback)  | `stargazer-log.home.lan` | GitHub stars of the fleet's public repositories (who starred what, and when; Go, no app auth, protected layer)                                                              |

### DNS Blocking

- dnsblockd with embedded sdns recursive resolver (DNSSEC, DoT, DoH, caching, local zones, LAN ACLs)
- ~4M+ blocked domains across 23 blocklists (ads, trackers, malware, telemetry, gambling, native device trackers)
- Blocklist hot-reload with automatic cache flush
- Local `.home.lan` DNS zone — explicit per-service records (dnsblockd has NO wildcard local resolution; new subdomains must be listed)
- IPv6 disabled at DNS level (no global IPv6 on evo-x2)
- **DNS failover**: Raspberry Pi 3 secondary resolver behind the `.53` VRRP VIP (live two-node since 2026-12-05; the DNS health probe works on both nodes: evo-x2 since 2026-12-13, the Pi since its deploy of 2026-12-14)

## NixOS Desktop

- **DankMaterialShell (DMS / Quickshell)**: Desktop shell replacing Waybar, Dunst, wlogout, swaylock, and rofi — status bar, notifications, launcher, lock screen, power menu, clipboard, wallpaper
- **Ghostty**: Primary terminal (GPU-accelerated, native Wayland)
- **Kitty**: Backup terminal (GPU-accelerated, image display)
- **SDDM**: Login manager with Catppuccin Mocha theme
- **Theme**: Catppuccin Mocha across all applications (GTK, Qt, terminal, browser)
- **Helium**: Ungoogled Chromium fork (Chromium 151) with Widevine DRM, VA-API hardware video decode, Catppuccin Mocha theme
- **Backup WM**: Sway configured as fallback (uses Rofi, not DMS)

## NixOS Hardware (evo-x2)

| Component   | Configuration                                                                                                                                                                        |
| ----------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **CPU**     | AMD Ryzen AI Max+ 395 (Strix Halo), amd_pstate=guided                                                                                                                                |
| **GPU**     | AMD integrated (amdgpu), Mesa latest, ROCm compute stack                                                                                                                             |
| **NPU**     | AMD XDNA via nix-amd-npu, XRT runtime                                                                                                                                                |
| **Memory**  | 128GB physical (~124 GiB visible after the 1 GiB BIOS-floor GPU carveout), ZRAM swap (~62 GiB at 50%, zram-only), tuned for AI/ML workloads                                          |
| **Storage** | BTRFS root (zstd, QLC-tuned: commit=300, daily fstrim) + `/data` (zstd:3) + ClickHouse XFS partition + 2×16TB BTRFS RAID1 HDD pool; btrbk snapshots (daily) sent to the pool nightly |
| **Boot**    | systemd-boot (50 generations), latest Linux kernel                                                                                                                                   |
| **Network** | Realtek 2.5G Ethernet, MediaTek WiFi                                                                                                                                                 |

## Essential Commands

```bash
# Core workflow
nix flake check --no-build  # Validate configuration syntax (fast)
nix eval .#nixosConfigurations.evo-x2.config.system.build.toplevel  # Quick eval
nix run .#deploy            # Build and deploy via nh
nix run .#pre-deploy-check  # Catch boot-breaking issues before switch
nix run .#post-deploy-check # Verify services are functional after deploy
nix fmt                     # Format code with treefmt + alejandra
nix flake update            # Update flake inputs

# Maintenance
nix-collect-garbage -d      # Clean old generations
scripts/health-check.sh     # System health check
scripts/verify-deployment.sh # Deployment readiness validator

# DNS diagnostics
nix run .#dns-diagnostics   # Full DNS diagnostics (Linux)
scripts/dns-diagnostics.sh   # Direct DNS diagnostics script

# Service status checks
scripts/status-report.sh     # Comprehensive system status
```

## Cross-Platform Programs

Shared across macOS and NixOS via `platforms/common/programs/`:

| Program       | Configuration                                                     |
| ------------- | ----------------------------------------------------------------- |
| **Fish**      | Primary shell, shared aliases, carapace completions, 5000 history |
| **Zsh**       | Secondary shell with autosuggestions, syntax highlighting         |
| **Starship**  | Prompt with Catppuccin Mocha, performance-optimized               |
| **Git**       | GPG signing, SSH remotes, git-town integration                    |
| **tmux**      | Catppuccin theme, resurrect plugin, SystemNix dev session         |
| **FZF**       | Ripgrep integration, reverse layout                               |
| **KeePassXC** | Browser integration (Chromium + Helium)                           |
| **Chromium**  | Enterprise policies, YouTube Shorts Blocker, HTTPS-only           |

## Flake Inputs

56→68 inputs — key ones below:

| Input                  | Purpose                                         |
| ---------------------- | ----------------------------------------------- |
| `nixpkgs`              | Package collection (unstable)                   |
| `nix-darwin`           | macOS system management                         |
| `home-manager`         | Cross-platform user configuration               |
| `flake-parts`          | Modular flake architecture                      |
| `niri`                 | Scrollable-tiling Wayland compositor            |
| `nix-homebrew`         | Declarative Homebrew management (macOS)         |
| `sops-nix`             | Secrets management with age encryption          |
| `nix-amd-npu`          | AMD NPU (XDNA) driver                           |
| `nix-ssh-config`       | Shared SSH configuration                        |
| `crush-config`         | AI assistant configuration                      |
| `hermes-agent`         | AI agent gateway (Discord bot)                  |
| `silent-sddm`          | SDDM theme with Catppuccin support              |
| `signoz-src`           | SigNoz observability source (built from source) |
| `signoz-collector-src` | SigNoz OTel collector source                    |
| `dnsblockd`            | Custom DNS blocker (Go)                         |
| `treefmt-full-flake`   | Code formatting (alejandra + more)              |
| `nixos-hardware`       | Hardware-specific NixOS modules                 |
| `helium`               | Helium browser (macOS)                          |
| `nur`                  | Nix User Repository                             |
| `wallpapers-src`       | Wallpaper collection                            |

Color schemes are defined locally in `platforms/common/theme.nix` (not via a flake input).

## CI/CD

Six GitHub Actions workflows (`.github/workflows/`), running on push/PR to master (Ubuntu runner):

- **nix-check.yml** — `nix flake check --no-build`, statix/deadnix lints, formatting arbiter (`nix fmt -- --ci` over the locked treefmt), package builds, VM tests (private inputs via SSH deploy keys; private `github:` lock nodes via the `NIX_GITHUB_RO_TOKEN` fallback)
- **nixpkgs-compat.yml** — daily nixpkgs compatibility eval
- **secret-history-scan.yml** — full-history secret scan (gzip-aware python scanner; CI counterpart to gitleaks)
- **go-deps-audit.yml** — nightly go.mod-vs-flake.lock dependency audit (`scripts/audit-go-deps.sh`)
- **image-updates.yml** — daily Docker image digest/semver drift check against Docker Hub
- **flake-update.yml** — scheduled input bump attempts

### Pre-commit

The repo uses `.githooks/pre-commit` (via `core.hooksPath`), linting STAGED files only — not the entire codebase:

- gitleaks (secrets), deadnix + statix + the locked formatter (Nix), shellcheck
- `nix flake check --no-build` (eval + all assertions incl. the 7 audit modules)
- Guard scripts: tarball-type nixpkgs rejection, Gatus `pat()` glob-trap lint, `*_templ.go` committed check, nullglob command-indirection audit, Unknown-Author identity guard

## Documentation

| Guide                                                       | Description                                         |
| ----------------------------------------------------------- | --------------------------------------------------- |
| [AGENTS.md](./AGENTS.md)                                    | AI assistant guide and project conventions          |
| [docs/CONTRIBUTING.md](./docs/CONTRIBUTING.md)              | Contributor setup, style, and verification commands |
| [Architecture Decisions](./docs/architecture/)              | ADRs for key design choices                         |
| [Project Status](./docs/status/)                            | Development status reports                          |
| [Troubleshooting](./docs/troubleshooting/)                  | Common issues and solutions                         |
| [Architecture Diagrams](./docs/architecture-understanding/) | Mermaid diagram collection                          |

## Troubleshooting

### Build Errors

```bash
nix flake check --no-build  # Quick syntax validation
nix-collect-garbage -d      # Clean and rebuild
nix run .#deploy            # Rebuild and deploy
```

### GPG Not Working

```bash
nix profile add nixpkgs#gnupg
# Path: ~/.nix-profile/bin/gpg
```

### Package Not Found

```bash
nix search nixpkgs <package-name>
```

### DNS Issues (NixOS)

```bash
scripts/dns-diagnostics.sh  # Full DNS diagnostics
```

## Contributing

See [docs/CONTRIBUTING.md](./docs/CONTRIBUTING.md) for the full contributor guide, style rules, and verification commands.

Quick checklist:

1. Make changes in `platforms/common/` for cross-platform config
2. Use platform-specific directories for platform differences
3. Run `nix flake check --no-build` before committing
4. Follow existing code style (2-space indentation for Nix)
5. Install pre-commit hooks: `pre-commit install`

## License

Personal configuration. Adapt for your own use.
