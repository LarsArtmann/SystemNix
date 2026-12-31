# SUPERB Grimmory home.lan: Kanyu's offline ebook library

- **Created:** 2026-12-29 00:19 CET
- **EXECUTED (instance grimmory-v1, 2026-12-29 18:37 CET, HEAD `40b0b5fd3`):** execution finished
- **HEAD at authoring:** `70a73c71c`
- **Status:** EXECUTED (code, eval checks, deploy and live service verified; owner first-run/iPad steps remain in section 12)
- **Owner request:** Make a plan to setup `grimmory.home.lan` so Kanyu can read her ebooks on her iPad when the ISP drops internet.
- **Target host:** `evo-x2` (primary NixOS workstation/server, LAN `192.168.1.150`, domain `home.lan`)
- **Repo:** `~/projects/SystemNix` (`github:LarsArtmann/SystemNix`, branch `master`)
- **Execution tombstone:** Before running ANY task below, write the marker first: `scripts/plan-marker.sh docs/planning/2026-12-29_00-19_SUPERB-grimmory-home-lan-offline-ebook-library-pareto-plan.md start "<instance>"`, then commit the marker immediately. Flip it to `done` with the same script when the plan is finished.

---

## 0. Scope and non-goals

**Goal:** Kanyu opens `https://grimmory.home.lan` on her iPad on the home Wi-Fi, signs into her own local Grimmory account, opens a DRM-free ebook in the browser reader or downloads it into Apple Books, and keeps reading while the ISP WAN is down (LAN, router, `evo-x2` and dnsblockd still up).

**In scope:** Grimmory service on `evo-x2`, local MariaDB, sops DB password, pool storage for books and BookDrop, nightly DB dump, offsite Borg path coverage, Caddy vhost, DNS record, ports, Gatus checks, dashboard tile, eval test, runbook, first-run setup, iPad DNS/TLS trust, offline proof, restore drill, rollback.

**Explicitly out of scope (do not expand this plan into these):**

- **No Docker/Podman/OCI container.** nixpkgs already packages `grimmory` 3.7.0 with a NixOS module (`services.grimmory`); SystemNix runs native systemd units.
- **No Apple FairPlay DRM circumvention.** Apple Books purchases cannot be imported into Grimmory. Existing Apple Books purchases must be downloaded inside the Apple Books app for offline reading; Grimmory serves DRM-free EPUB/PDF/MOBI/AZW/FB2/CBZ/CBR/M4B/M4A/MP3/OPUS files.
- **No oauth2-proxy in v1** (superseded 2026-12-29: Pocket ID OIDC is now the primary auth; see addendum at the end). Grimmory OIDC is stored in `app_settings`, not env/config file, and forward-auth would double-authenticate browser users and break OPDS/native readers. The local admin stays as the sops break-glass the upstream local-only setup bootstrap needs; Pocket ID SSO was originally deferred as optional T17.
- **No router DHCP/DNS edit.** The Compal gateway's LAN DNS fields are firmware-inert (`docs/services/router.md` trap 3). The iPad gets manual DNS on the home SSID only.
- **No WAN exposure, port forwarding, public DNS, or firewall opening.** LAN/VPN access plus Grimmory's own login is enough.
- **No KanyuNix changes.** This is a SystemNix server service; Kanyu's MacBook config is untouched.
- **No `rm`, no plain `mv`, no raw `nixos-rebuild`/`darwin-rebuild`, no ad-hoc formatter.** Use `trash`, `git mv`, `nix run .#deploy`, and the pinned `nix fmt`.

---

## 1. Read, understand, research, reflect: what is true today

All facts below were checked on 2026-12-28/29 against the locked tree, the live host, the locked nixpkgs source, and the upstream repository.

| Fact                                                                                                                                                                                                                                                                                                            | Evidence                                                                                                                                                                                                                                                             | Consequence for the plan                                                                                                                                   |
| --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| nixpkgs already has `grimmory` 3.7.0 and a NixOS module                                                                                                                                                                                                                                                         | `nix eval --raw nixpkgs#grimmory.version` = `3.7.0`; package at `/nix/store/g0d5ssnzkmilzbgshczxfd94vfh7cpza-source/pkgs/by-name/gr/grimmory/package.nix:105`; module at `nixos/modules/services/web-apps/grimmory.nix`; upstream test at `nixos/tests/grimmory.nix` | Use the nixpkgs module; no custom package, no container                                                                                                    |
| `services.grimmory` runs the app as system user `grimmory`, listens on `host`/`port`, writes `stateDir` (`/var/lib/grimmory` by default), watches `bookdropDir`, and sets `APP_PATH_CONFIG`/`APP_BOOKDROP_FOLDER`                                                                                               | Module source; test asserts `mysql.service`, `grimmory.service`, `http://localhost:6060/login`, `/api/v1/healthcheck`, `POST /api/v1/setup`                                                                                                                          | Wrapper module sets paths, port, DB passwordFile, hardening; first-run setup endpoint is real                                                              |
| `services.grimmory` defaults `database.createLocally = true` and enables `services.mysql` (MariaDB), and requires `database.passwordFile` (or `DATABASE_PASSWORD` in env) when creating locally                                                                                                                 | Module source lines ~200-320; test sets `database.passwordFile = builtins.toFile ...`                                                                                                                                                                                | Enabling Grimmory adds a new MariaDB daemon on `evo-x2`; DB password must come from sops, never the repo or store                                          |
| The nixpkgs MySQL module binds `127.0.0.1` by default (`services.mysql.settings.mysqld.bind-address = 127.0.0.1` default in locked nixpkgs)                                                                                                                                                                     | `nixos/modules/services/databases/mysql.nix` lines 142-150                                                                                                                                                                                                           | MariaDB is loopback-only by default; still verify live and keep 3306 unexposed                                                                             |
| SystemNix currently has **no** MySQL/MariaDB service and no Grimmory code                                                                                                                                                                                                                                       | `grep -rn 'services\.mysql\|services\.mariadb' modules platforms lib tests --include='*.nix'` returned nothing; `grep` for grimmory in modules/platforms returned nothing                                                                                            | MariaDB is new to this host; add it as part of the Grimmory module, not as a hidden assumption                                                             |
| Port `6060` is TAKEN live by an unidentified Go pprof listener on `*:6060`; `6061` is `crowdsec-metrics`                                                                                                                                                                                                        | Live `ss -ltn` shows `*:6060`; `lib/ports.nix:306` comment says "default 6060 is TAKEN ... do NOT reuse it"; `crowdsec-metrics = 6061`                                                                                                                               | Choose a registered free port. `8130` is next after the latest `81xx` entries (`ciview=8128`, `business-networking=8129`), verify with `ss` before writing |
| Port `3306` is not in `lib/ports.nix` and nothing listens on it today                                                                                                                                                                                                                                           | `grep -n '3306\|mysql' lib/ports.nix` empty; `ss -ltn` has no `3306`                                                                                                                                                                                                 | Register `mysql = 3306` in `lib/ports.nix`; the port audit scans unit text and will flag the literal otherwise                                             |
| SystemNix service pattern is auto-discovered `modules/nixos/services/<name>.nix`, enabled in `platforms/nixos/system/configuration.nix`, port in `lib/ports.nix`, DNS name in `platforms/common/dns-local.nix`, catalog entry unconditional in inline `imports`, integration entry inside `lib.mkIf cfg.enable` | `modules/nixos/services/README.md`; `docs/agents/integration-registry.md`; `storbi.nix`, `ciview.nix`, `miniflux.nix`                                                                                                                                                | Follow the established pattern; do not hand-add rows in caddy/gatus/dashboard configs                                                                      |
| The integration entry fans out Caddy vHost, Gatus checks, PapDashboard tile, backup freshness, system-health monitoring, OIDC; tile coverage is enforced at eval                                                                                                                                                | `modules/nixos/services/integration.nix`; tile without subdomain tile fails eval; icon-less tile warns, pre-deploy section 16 blocks monogram                                                                                                                        | Give Grimmory a tile with a real icon (`assets/grimmory.svg` via `iconFile`)                                                                               |
| The pinned `homarr-labs/dashboard-icons` pack has no Grimmory icon; upstream has `assets/logo.svg`, `assets/logo-with-text.svg`, `assets/logo-with-text-light.svg`                                                                                                                                              | Searched all `/nix/store/*-papdashboard-icons` for `grimm`; upstream tree listing from `gh api repos/grimmory-tools/grimmory/git/trees/main?recursive=1`                                                                                                             | Add `assets/grimmory.svg` from upstream `assets/logo.svg`, use `homepage.iconFile` like `ciview`                                                           |
| Caddy at `evo-x2` mints one dual-zone TLS leaf from the dnsblockd CA with SANs `home.lan`, `*.home.lan`, `larsartmann.cloud`, `*.larsartmann.cloud`                                                                                                                                                             | `modules/nixos/services/caddy.nix` `dnsblockd-cert-mint` script lines 1420-1460; `activeCert = /run/dnsblockd-certs/server.crt`                                                                                                                                      | `grimmory.home.lan` gets a valid cert automatically once DNS/subdomain exist; iPad must trust the dnsblockd CA and enable full trust                       |
| dnsblockd listens on DNS `0.0.0.0:53` on `evo-x2` (`192.168.1.150`) and answers the `*.home.lan` local zone; `rpi3-dns` is `.151`; VRRP virtual IP is `.53`; router DHCP DNS is ISP-managed and **firmware-inert**                                                                                              | `modules/nixos/services/dns-blocker.nix:407` (`dns_listen_addr = "0.0.0.0"`); `platforms/nixos/system/local-network.nix`; `platforms/common/dns-blocker-devices.nix`; `docs/services/router.md` traps 1-3                                                            | The iPad needs manual DNS `192.168.1.150` + `192.168.1.151` on the home SSID; local-zone answers do not need WAN upstream                                  |
| `grimmory` response for `/api/v1/healthcheck` is `SuccessResponse` JSON containing `data.status = "UP"` and message `Pong`; `/api/v1/setup/status` reports whether first user exists; `/api/v1/setup` creates the first admin                                                                                   | Upstream `HealthcheckController.java`, `SetupController.java`, `SuccessResponse.java`; nixpkgs test                                                                                                                                                                  | Gatus condition can assert `[STATUS] == 200` and body pattern `pat(*\"status\":\"UP\"*)`; verify condition on real body before trusting it                 |
| Grimmory supports built-in browser reader, OPDS, KOReader sync, Kobo sync, BookDrop watcher, multi-user local accounts; OIDC is configured only in the UI settings                                                                                                                                              | README features table; `docs/OIDC-Setup-With-PocketID.md`; `frontend/package.json` Angular app with service worker; `application.yaml` has `FORCE_DISABLE_OIDC` but no OIDC provider env keys                                                                        | v1 uses local accounts; browser reader + EPUB download into Apple Books is the offline reading flow; OPDS app optional                                     |
| Storage layout: books are large user data and belong on the mirrored HDD pool `/mnt/pool/services/...`; app state can stay `/var/lib/grimmory`; backups go to `/mnt/pool/backups/...`; `mkPoolDirUnit` creates pool leaf dirs with `RequiresMountsFor`; pool snapshots cover `/mnt/pool/services`               | `lib/default.nix` `mkPoolDirUnit`; `miniflux.nix` backup dir + timer pattern; `audiblesync.nix` poolDir; `docs/agents/storage.md`                                                                                                                                    | Books: `/mnt/pool/services/grimmory/books`; BookDrop: `/mnt/pool/services/grimmory/bookdrop`; backups: `/mnt/pool/backups/grimmory`; no library on root fs |
| Offsite Borg is enabled (`services.offsite-borg.enable = true`) and its default paths include `/mnt/pool/backups`, `/mnt/pool/services/immich`, `/mnt/pool/services/paperless`; excludes keep the 1 TB StorageBox budget                                                                                        | `platforms/nixos/system/configuration.nix:3246`; `platforms/nixos/system/backup.nix` `paths` default and excludes                                                                                                                                                    | Add `/mnt/pool/services/grimmory` and `/mnt/pool/backups/grimmory` to the Borg paths so Kanyu's books get the 3-2-1 copy                                   |
| Recent services use pre-deploy checks, post-deploy checks, registry matrix drift check, and `nix run .#deploy`; `registry-matrix` renders `docs/agents/integration-registry.md` and `checks.registry-matrix-drift` fails on drift                                                                               | `docs/agents/integration-registry.md` step 13; `lib/registry-matrix.nix`; `docs/CONTRIBUTING.md`; `AGENTS.md` Critical Rules                                                                                                                                         | Plan includes matrix regeneration and `nix run .#deploy`, not manual switch                                                                                |
| Formatting is pinned: `nix fmt -- <paths>` is the scoped canonical form; `nix fmt` plain can re-lock inputs and walk the whole tree                                                                                                                                                                             | `AGENTS.md:331-340`; `docs/CONTRIBUTING.md:268`                                                                                                                                                                                                                      | Use `nix fmt --no-update-lock-file -- <changed files>` and check `git status`                                                                              |
| MariaDB default root auth works over unix socket as root; the nixpkgs module's `ExecStartPre` runs `mysql` as root to set the app user's password from `LoadCredential`                                                                                                                                         | `services.grimmory` module source; nixpkgs `tests/grimmory.nix`                                                                                                                                                                                                      | Nightly backup runs as root using `mariadb-dump` over socket; no DB password in unit text or store                                                         |
| First-run bootstrap: `POST /api/v1/setup` is open only while no user exists; `GET /api/v1/setup/status` says whether setup is complete                                                                                                                                                                          | `SetupController.java`                                                                                                                                                                                                                                               | Complete first-run immediately after deploy; verify status is complete before leaving the service open                                                     |

**Reflection:** The highest-risk parts are not the Nix wiring (nixpkgs gives a tested module) but the operational edges: port 6060 is occupied, MariaDB is a new daemon on `evo-x2`, the iPad needs manual DNS plus CA trust because the router DHCP DNS is inert, and first-run setup is an open bootstrap endpoint until the admin exists. The plan puts those first and gives each a proof.

---

## 2. Decisions (locked recommendations)

| ID | Decision                                                                                                                                                                                                      | Rationale                                                                                                                                                                   | Reversible?                                     |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------- |
| D1 | Auth: `vHost.layer = "plain"` plus Grimmory local accounts (admin + Kanyu user). No Pocket ID OIDC, no oauth2-proxy in v1.                                                                                    | Works offline on LAN, works with browser reader and OPDS/native clients, no passkey dependency on iPad, no double-auth. OIDC is UI-only upstream and stays an optional T17. | Yes, flip UI OIDC later; keep local break-glass |
| D2 | Database: local MariaDB via `services.grimmory.database.createLocally = true`; password from sops `grimmory_db_password`; bind loopback only.                                                                 | Upstream module path with VM test; no external DB dependency; sops is the repo's only secret mechanism.                                                                     | Yes, can point at external MariaDB later        |
| D3 | Storage: app state `/var/lib/grimmory` (StateDirectory), books `/mnt/pool/services/grimmory/books`, BookDrop `/mnt/pool/services/grimmory/bookdrop`, DB dumps `/mnt/pool/backups/grimmory`.                   | Pool is mirrored and snapshotted; root fs is small; mirrors existing services.                                                                                              | Yes, library path is a UI setting               |
| D4 | Ports: `grimmory = 8130`, `mysql = 3306` in `lib/ports.nix`; Grimmory listens on `127.0.0.1:8130`.                                                                                                            | 6060/6061 are occupied; 8130 is next free in the loopback service band; 3306 needs registry membership for the port audit.                                                  | Yes, re-register and redeploy                   |
| D5 | iPad access: manual DNS `192.168.1.150` + `192.168.1.151` on the home SSID only, plus install dnsblockd CA profile and enable full trust.                                                                     | Router DHCP DNS is firmware-inert; dnsblockd local zone answers without WAN; cert is minted from dnsblockd CA with `*.home.lan` SAN.                                        | Yes, remove manual DNS at any time              |
| D6 | Reading flow: Safari browser reader over LAN, and download EPUB from Grimmory -> Share -> Open in Books for offline reading anywhere; OPDS app optional.                                                      | Apple Books app does not speak OPDS; downloaded EPUBs live inside Books and work with Wi-Fi off. DRM-free files only.                                                       | N/A (user flow)                                 |
| D7 | Monitoring/backups: two Gatus checks (loopback healthcheck + vhost healthcheck), dashboard tile with brand icon, `monitored = true`, nightly MariaDB dump, backup-coordination freshness, offsite Borg paths. | Matches SystemNix service contract; silent failures are unacceptable; books are user data.                                                                                  | Yes                                             |
| D8 | Safety: use `nix run .#deploy`, `nix fmt --no-update-lock-file -- <paths>`, `trash` not `rm`, no secret in repo/store, no raw `nixos-rebuild`, no router DHCP edit, no container.                             | AGENTS.md hard rules; avoids irreversible damage and drift.                                                                                                                 | N/A                                             |

---

## 3. The Pareto breakdown

**Result in one sentence:** Kanyu reads a DRM-free ebook on her iPad at home with the ISP WAN down, and the library, DB, and backups survive reboots and failures.

### 3.1 The 1% that delivers 51%

The LAN read loop itself. Without every item here the outcome is zero:

- **T02** ports + DNS entry: `grimmory` resolves on the LAN and 8130 is free (6060 is occupied).
- **T03** sops DB password: MariaDB will not start Grimmory without it.
- **T04** core wrapper module: `services.grimmory`, MariaDB, pool dirs, plain Caddy vhost, integration/catalog entries.
- **T10** deploy: code live on `evo-x2`.
- **T12** first-run admin + library + Kanyu account + test EPUB: the library is actually usable by her.
- **T13** iPad manual DNS + CA trust + reading/download flow: the client can reach and trust the server while WAN is down.

### 3.2 The 4% that delivers 64% (adds on top of the 1%)

The proofs and guards that make the result trustworthy instead of accidental:

- **T01** premise probes: verify ports, locked module surface, DNS/CA state before editing.
- **T05** brand icon asset: tile passes the PapDashboard icon gate and pre-deploy section 16.
- **T07** eval test: pins integration entry, catalog, DNS, vhost layer, checks, backup, pool dirs, sops password.
- **T08** validation gates: `nix flake check --no-build`, targeted tests, formatter, registry matrix.
- **T11** live verification battery: systemd, healthcheck, DNS, TLS, Gatus, backup.
- **T15** security/ops review: no secret leak, loopback DB, hardening, memory/IO bounds, truthful conditions.

### 3.3 The 20% that delivers 80% (adds on top)

Durability and maintainability:

- **T06** nightly MariaDB dump + backup-coordination + offsite Borg paths.
- **T09** runbook `docs/services/grimmory.md` and registry matrix update.
- **T14** offline/local-DNS proof, DB restore drill, snapshot/offsite confirmation.

### 3.4 The other 20% needed for 100%

- **T16** closeout: verified values in docs, plan marker `done`, final commit/push.
- **T17** optional Pocket ID OIDC stretch (after v1 works).
- **T18** optional iPad device registration in dns-blocker devices for attribution/pause.
- Polish inside the tasks: alert wording that names causes, icon provenance note, runbook links, README/index counts if the service table lists them.

---

## 4. Execution graph

```mermaid
flowchart TD
  T01[T01 Premise probes] --> T02[T02 Ports + DNS]
  T01 --> T03[T03 Sops DB secret]
  T02 --> T04[T04 Core wrapper module]
  T03 --> T04
  T04 --> T05[T05 Brand icon asset + tile]
  T04 --> T06[T06 Backups + offsite paths]
  T04 --> T07[T07 Eval test]
  T05 --> T08[T08 Validation gates]
  T06 --> T08
  T07 --> T08
  T08 --> T09[T09 Runbook + registry matrix]
  T09 --> T10[T10 Deploy (owner/root)]
  T10 --> T11[T11 Live verification]
  T11 --> T12[T12 First-run + library (owner)]
  T12 --> T13[T13 iPad DNS + CA + read flow (owner)]
  T13 --> T14[T14 Offline + restore drill]
  T14 --> T15[T15 Security/ops review]
  T15 --> T16[T16 Closeout + commit/push]
  T15 -. optional .-> T17[T17 Pocket ID OIDC stretch]
  T15 -. optional .-> T18[T18 iPad device registry]
```

---

## 5. Comprehensive plan: 18 tasks, 30-100 minutes each

Priority score = `(Impact x 2 + CustomerValue) / (Effort / 30)`. Higher = do sooner. **Seq** is execution order honoring dependencies and owner gates; priority is not sequence when a gate holds a task. Impact and CustomerValue are 1-5; Effort is minutes; Risk is 1-5.

| Prio | Seq | ID      | Task                                                  | Why it matters (evidence)                                                                                                                         | Imp | CV | Eff | Risk | Gate                          |
| ---- | --- | ------- | ----------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- | --- | -- | --- | ---- | ----------------------------- |
| 10.0 | 2   | **T02** | Port registry + DNS name                              | 6060 occupied live; 8130 next free; 3306 unregistered; DNS subdomain must be in `dns-local.nix` for catalog/integration assertions and local zone | 4   | 2  | 30  | 1    | none                          |
| 9.0  | 1   | **T01** | Premise probes + file touch-list                      | Prevents guessing ports/paths/options; confirms locked nixpkgs module surface and live state                                                      | 4   | 1  | 30  | 1    | none                          |
| 7.5  | 10  | **T10** | Deploy with `nix run .#deploy`                        | Code only matters when live; deploy gates enforce pre-deploy checks and boot-entry anchoring                                                      | 5   | 5  | 60  | 3    | root/owner, T08/T09           |
| 7.5  | 12  | **T12** | First-run admin, library, Kanyu user, test EPUB       | Without admin/library/user there is no reading; setup endpoint is bootstrap-only                                                                  | 5   | 5  | 60  | 2    | owner, T10                    |
| 7.5  | 13  | **T13** | iPad manual DNS, CA trust, reading flow               | Router DNS is firmware-inert; iPad must trust dnsblockd CA; without client flow no result                                                         | 5   | 5  | 60  | 3    | owner, T12                    |
| 6.5  | 11  | **T11** | Live verification battery                             | Systemd/health/DNS/TLS/Gatus/backup proofs catch silent misconfig                                                                                 | 5   | 3  | 60  | 2    | T10                           |
| 6.0  | 3   | **T03** | Sops DB password secret                               | `services.grimmory` refuses to start without passwordFile; secret must not live in repo/store                                                     | 4   | 1  | 45  | 1    | owner sops key if unavailable |
| 6.0  | 15  | **T15** | Security and ops review                               | No secret leak, loopback DB, hardening, memory/IO bounds, truthful Gatus conditions                                                               | 4   | 1  | 45  | 1    | T14                           |
| 4.5  | 4   | **T04** | Core wrapper module + integration/catalog entries     | The main code change: service, MariaDB, pool dirs, plain vhost, Gatus, tile, backup hook                                                          | 5   | 5  | 100 | 4    | T01-T03                       |
| 4.5  | 8   | **T08** | Validation gates + registry matrix                    | Eval/test/formatter failures found now, not during deploy                                                                                         | 4   | 1  | 60  | 2    | T05-T07                       |
| 4.4  | 14  | **T14** | Offline proof + restore drill                         | Proves local-zone reading without WAN and DB restore; confirms snapshot/offsite coverage                                                          | 4   | 3  | 75  | 2    | owner, T13                    |
| 4.0  | 5   | **T05** | Brand icon asset + tile wiring                        | Pinned icon pack has no Grimmory icon; icon-less tiles warn and pre-deploy section 16 blocks monograms                                            | 1   | 2  | 30  | 1    | none                          |
| 4.0  | 6   | **T06** | Nightly DB dump + backup coordination + offsite paths | Books/DB are user data; pool snapshot alone is not offsite                                                                                        | 4   | 2  | 75  | 2    | T04                           |
| 4.0  | 9   | **T09** | Runbook + service matrix docs                         | Future sessions need surface, storage, auth, iPad, backup, traps; matrix drift check fails otherwise                                              | 3   | 2  | 60  | 1    | T08                           |
| 3.5  | 7   | **T07** | Eval test `tests/test-grimmory.nix`                   | Pins wrapper behavior; regression guard for future edits                                                                                          | 3   | 1  | 60  | 2    | T04-T06                       |
| 3.0  | 16  | **T16** | Closeout, marker done, commit/push                    | Leaves verified truth in docs and a clean tree; no dangling plan                                                                                  | 1   | 1  | 30  | 1    | T15                           |
| 3.0  | 17  | **T17** | Optional: Pocket ID OIDC stretch                      | Nice SSO later, but not needed and not declarative today                                                                                          | 1   | 1  | 30  | 2    | owner, T16                    |
| 3.0  | 18  | **T18** | Optional: iPad device registry entry                  | Attribution/pause for the iPad in dnsblockd; needs MAC/lease from live client                                                                     | 1   | 1  | 30  | 1    | owner info                    |

### 5.1 Task details and acceptance criteria

**T01 Premise probes (30 min).** Run `ss -ltn` and grep `lib/ports.nix` for 8130/3306/6060; run `nix eval --raw nixpkgs#grimmory.version`, `nix eval --raw nixpkgs#grimmory.meta.position`; inspect `services.grimmory` options in the locked nixpkgs source; confirm `services.mysql` is absent in SystemNix; confirm `dns-local.nix`, `integration.nix`, `catalog.nix`, `sops.nix`, `backup.nix`, `tests/default.nix` locations; record iPad current DNS/CA state expectation. Acceptance: probe notes pasted into task notes, no edit until values match.

**T02 Ports + DNS (30 min).** Edit `lib/ports.nix` add `grimmory = 8130;` and `mysql = 3306;` with comments naming the 6060 conflict and the nixpkgs MySQL default; edit `platforms/common/dns-local.nix` `localSubdomains` add `"grimmory"`. Acceptance: `nix eval` port uniqueness and DNS consistency assertions pass; `grep` shows both entries.

**T03 Sops DB secret (45 min).** Create `platforms/nixos/secrets/grimmory.yaml` with a random 32+ char `grimmory_db_password` using the repo sops workflow (never commit plaintext); declare in `modules/nixos/services/sops.nix` under enabled-service gating:

```nix
sops.secrets.grimmory_db_password = {
  sopsFile = ../../../platforms/nixos/secrets/grimmory.yaml;
  restartUnits = [ "grimmory.service" ];
};
```

Verify decrypt path and permissions (root 0400 default); run sops recipient audit/eval. Acceptance: `sops -d` smoke (in a window where key is available) shows the key; no value appears in git diff; `services.grimmory` reads it via `LoadCredential`/`passwordFile`.

**T04 Core wrapper module (100 min).** Create `modules/nixos/services/grimmory.nix` following `ciview.nix`/`storbi.nix`/`miniflux.nix`:

```nix
flake.nixosModules.grimmory = { config, options, pkgs, lib, ... }:
let
  cfg = config.services.grimmory;
  inherit (import ../../../lib/default.nix lib) harden serviceDefaults serviceOneshotDefaults onFailure ioTier ports mkPoolDirUnit;
  poolRoot = "/mnt/pool/services/grimmory";
  backupDir = "/mnt/pool/backups/grimmory";
in {
  imports = [ { services.catalog.grimmory = {
    subdomain = "grimmory";
    port = ports.grimmory;
    description = "Self-hosted ebook, comic and audiobook library for Kanyu";
    healthPath = "/api/v1/healthcheck";
  }; } ];

  # nixpkgs owns options.services.grimmory (including enable); this wrapper
  # only adds SystemNix wiring. Do not redeclare the option.
  config = lib.mkIf cfg.enable { ... };
}
```

Use the nixpkgs module `services.grimmory` (enable true via `services.grimmory.enable = true` in configuration.nix), `host = "127.0.0.1"`, `port = ports.grimmory`, `database.passwordFile = config.sops.secrets.grimmory_db_password.path`, `database.createLocally = true`, `database.name = "grimmory"`, `database.user = "grimmory"`, `database.host = "127.0.0.1"`, `database.port = ports.mysql`, `stateDir = "/var/lib/grimmory"`, `booksDir = "${poolRoot}/books"`, `bookdropDir = "${poolRoot}/bookdrop"`, `environment = { TZ = config.time.timeZone; API_DOCS_ENABLED = "false"; FORCE_DISABLE_OIDC = "true"; }` (verify exact env names against `application.yaml`; `API_DOCS_ENABLED`/`FORCE_DISABLE_OIDC` are documented in `application.yaml`). Add `mkPoolDirUnit` for `poolRoot/books` and `poolRoot/bookdrop` owned `grimmory:grimmory` mode 0750; add `RequiresMountsFor = [ "/mnt/pool" ]` and `after/wants` pool dir units on `grimmory.service`. Merge `systemd.services.grimmory` with `onFailure`, `startLimitBurst = 5`, `startLimitIntervalSec = 300`, `harden {}`, `serviceDefaults {}`, `ioTier.background`, `MemoryMax = "2G"` (size against JVM heap; measure RSS). Add integration entry inside `mkIf` with `enable = true`, `subdomain = "grimmory"`, `port = ports.grimmory`, `vHost.layer = "plain"`, `checks`:

- loopback `path = "/api/v1/healthcheck"`, group `"Media"`, interval `"30s"`, conditions `[STATUS] == 200`, `[RESPONSE_TIME] < 1000`, `[BODY] == pat(*\"status\":\"UP\"*)`, alert naming systemctl/journal causes.
- vhost `url = "https://grimmory.${domain}/api/v1/healthcheck"`, interval `"5m"`, `[STATUS] == 200`, `[RESPONSE_TIME] < 2000`, body pattern, alert naming Caddy/oauth/app chain.

`homepage = { name = "Grimmory"; group = "Media"; description = "Ebook library (Kanyu)"; icon = "grimmory.svg"; iconFile = ../../../assets/grimmory.svg; }`, `backup = { directory = backupDir; filePattern = "grimmory-*.sql.gz"; maxAgeHours = 25; }`, `monitored = true`. Do not hand-edit caddy/gatus/dashboard/pocket-id/configuration lists; enable `grimmory.enable = true;` in `platforms/nixos/system/configuration.nix` services block with runbook comment. Acceptance: eval of `services.integration.grimmory`, `services.catalog.grimmory`, `services.caddy.virtualHosts."grimmory.home.lan"`, Gatus endpoints, systemd unit properties, and port audit all succeed; no port literal not in registry; unit text contains no DB password.

**T05 Brand icon asset (30 min).** Save upstream `assets/logo.svg` (from `grimmory-tools/grimmory` main at the locked package version / source) as `assets/grimmory.svg`; add a provenance note in the runbook/module comment; wire `homepage.icon = "grimmory.svg"` + `iconFile`. Acceptance: eval `papdashboard` icon gate accepts the tile and file exists in tree; pre-deploy section 16 would not report a monogram.

**T06 Backup + offsite paths (75 min).** Add `backup-dir` oneshot `mkPoolDirUnit` for `/mnt/pool/backups/grimmory`; add `grimmory-backup` oneshot after `mysql.service` + `grimmory.service` + backup dir with `RequiresMountsFor = [ backupDir ]`, `User = "root"`, `Type = "oneshot"`, `ReadWritePaths = [ backupDir ]`, `ioTier.background`, `serviceOneshotDefaults`, `onFailure`, script:

```sh
set -euo pipefail
dst="${backupDir}/grimmory-$(date +%Y-%m-%d).sql.gz"
tmp="$dst.tmp"
mariadb-dump --single-transaction --routines --events --databases grimmory | gzip -c > "$tmp"
mv -f "$tmp" "$dst"
chmod 0644 "$dst"
find "${backupDir}" -name 'grimmory-*.sql.gz' -mtime +14 -delete
```

(verify the MariaDB dump binary path from `config.services.mysql.package`; use `${config.services.mysql.package}/bin/mariadb-dump` not ambient PATH). Add timer `grimmory-backup` `OnCalendar = "*-*-* 03:30:00"`, `RandomizedDelaySec = "10min"`, `Persistent = true`, `OnBootSec = "10min"`; add eval assertion pinning `OnBootSec` (miniflux 2026-12-01 lesson). Add `/mnt/pool/services/grimmory` and `/mnt/pool/backups/grimmory` to `services.offsite-borg.paths` in `platforms/nixos/system/backup.nix` (verify 1 TB budget; books small compared to media). Acceptance: eval passes; manual start writes a valid gzip; backup freshness metric appears.

**T07 Eval test (60 min).** Add `tests/test-grimmory.nix` modeled on `test-knowledge-graph.nix`/`test-integration.nix`, loading caddy/catalog/gatus/papdashboard/pocket-id/integration/grimmory modules with shared stubs; assert enabled host has one integration entry with subdomain `grimmory`, port `ports.grimmory`, `vHost.layer = "plain"`, two checks, tile with icon file, backup block, `monitored = true`, catalog row, DNS list contains `grimmory`, Caddy vhost text has `reverse_proxy 127.0.0.1:8130` and `tls`, Gatus endpoints exist, pool dir units + `RequiresMountsFor`, `sops.secrets.grimmory_db_password`, backup unit/timer `OnBootSec = "10min"`; assert disabled host has no entry/units; register in `tests/default.nix`. Acceptance: test evaluates/runs green; a deliberate mutation (wrong layer/port/missing subdomain) fails.

**T08 Validation gates (60 min).** Format only changed paths with `nix fmt --no-update-lock-file -- <paths>`; run `nix flake check --no-build` (or targeted eval if sandbox full check is heavy); `nix build .#registry-matrix --print-out-paths` and patch the generated table into `docs/agents/integration-registry.md` between sentinels; run relevant checks (`port-uniqueness`, `integration-registry`, `registry-matrix-drift`, `sops-key-audit`/`sops-recipient-audit`, new `grimmory` check); run `scripts/pre-deploy-check.sh` before deploy if root/agent allowed. Acceptance: all exit 0; `git status` contains only intended files.

**T09 Runbook + docs (60 min).** Write `docs/services/grimmory.md` with: service/port/vhost/DNS table, files changed, storage paths, auth decision and how local accounts are managed, backup/restore commands, Gatus/tile/backup entries, iPad access steps (manual DNS 192.168.1.150/151 on home SSID, CA profile export/install/full trust, Safari reader, EPUB download -> Open in Books, OPDS optional), offline behavior and DRM boundary, traps (6060 occupied, router DHCP DNS inert, first-run window, PrivateUsers/pool permissions, MariaDB dump auth, no OIDC env), future OIDC note. Update generated matrix in `docs/agents/integration-registry.md`; check any service index/counts (`docs/services/README.md`, `FEATURES.md`) and keep truthful. Acceptance: every path/unit/command in runbook matches eval/live truth.

**T10 Deploy (60 min, owner/root gate).** Ensure quiescence/pre-deploy gates; run `nix run .#deploy`; verify exit 0, `readlink /nix/var/nix/profiles/system` vs `/run/current-system` anchored, boot-entry anchor logged, post-deploy smoke runs; if activation fails, read the log, fix, redeploy (do not use raw nixos-rebuild). Acceptance: deployed generation includes `grimmory.service`, `mysql.service`, vhost and DNS; deploy logs clean.

**T11 Live verification battery (60 min).** Commands: `systemctl status mysql grimmory`, `journalctl -u grimmory -n 100 --no-pager`, `curl -fsS http://127.0.0.1:8130/api/v1/healthcheck`; `dig @192.168.1.150 grimmory.home.lan +short` -> `192.168.1.150`; `curl -fsS https://grimmory.home.lan/api/v1/healthcheck` and `/login` status 200; `openssl s_client -connect 192.168.1.150:443 -servername grimmory.home.lan </dev/null 2>/dev/null | openssl x509 -noout -ext subjectAltName` contains `DNS:*.home.lan`; check Gatus endpoint state and PapDashboard tile; `systemctl start grimmory-backup.service`, `ls -l /mnt/pool/backups/grimmory`, `gzip -t`, backup metric; `ss -ltn | grep -E ':(8130|3306)'` shows loopback; `systemctl cat grimmory` shows hardening/MemoryMax/IO class and no secret. Acceptance: every line matches expected; journal has no errors.

**T12 First-run setup + library (60 min, owner gate).** Open `https://grimmory.home.lan`, complete initial setup wizard (admin username + strong password in password manager; never in repo/log); verify `GET /api/v1/setup/status` says completed and setup endpoint now 403s; create library path `/mnt/pool/services/grimmory/books` (verify path picker sees it and service can write); confirm BookDrop folder `/mnt/pool/services/grimmory/bookdrop`; create Kanyu user with access to the library; verify in separate incognito session; copy a DRM-free test EPUB into BookDrop or upload, wait for detection/import, open in web reader; copy a few real DRM-free books. Separately download her existing Apple Books purchases in the Books app (document DRM boundary). Acceptance: Kanyu can log in, see books, open one; setup status completed.

**T13 iPad onboarding (60 min, owner hands).** Export CA cert: from host using sops extract to a local cert file (e.g. `sops -d --extract '["dnsblockd_ca_cert"]' platforms/nixos/secrets/dnsblockd-certs.yaml > /tmp/dnsblockd-ca.crt`), transfer to iPad via AirDrop or a one-time local file; install profile in Settings -> Profile Downloaded; enable full trust in Settings -> General -> About -> Certificate Trust Settings. On home Wi-Fi: Configure DNS -> Manual -> `192.168.1.150`, `192.168.1.151` (per-SSID; other Wi-Fi stays Automatic). Open `https://grimmory.home.lan`, confirm padlock/cert path, login as Kanyu, read a book in browser reader, use download -> Share -> Open in Books, verify downloaded book opens with Wi-Fi off. Optionally test an OPDS reader app; record server URL and login flow. Acceptance: iPad loads over TLS, Kanyu reads, downloaded copy reads offline, notes recorded in runbook.

**T14 Offline proof + restore drill (75 min, owner gate).** Prove local-zone resolution does not depend on upstream (`dig @192.168.1.150 grimmory.home.lan` while inspecting dnsblockd behavior; optional owner WAN disconnect for 2-5 min if acceptable, then verify `https://grimmory.home.lan` and reading work with WAN down; if WAN disconnect is not approved, label the evidence as local-zone proof plus the known design behavior); run DB restore drill: create scratch DB, `zcat /mnt/pool/backups/grimmory/grimmory-YYYY-MM-DD.sql.gz | mariadb grimmory_restore`, verify table count/rows, drop scratch DB; confirm pool snapshot includes `/mnt/pool/services/grimmory` and offsite Borg includes new paths (check next-run/dry-run or config). Acceptance: evidence recorded; no data lost; restore works.

**T15 Security and ops review (45 min).** Audit unit text/store for secret leaks (`systemctl cat grimmory`, nix store path check, sops file perms); verify MySQL loopback-only and firewall blocks 3306 externally; verify `grimmory` user is non-root, hardening attributes present, JVM heap fits `MemoryMax`, `ioTier.background`; review Gatus conditions against real body (no phantom-green), alert text names causes, backup `maxAgeHours` aligns with timer schedule; review that first-run admin exists. Acceptance: checklist signed off in runbook/status; no issues left unowned.

**T16 Closeout (30 min).** Update runbook with verified values and any owner residuals; run `scripts/plan-marker.sh <this plan> done`; final `git status`, detailed commit message, push; record any remaining owner-only follow-ups (reboot test, OIDC, device registry). Acceptance: marker committed, clean tree, origin updated.

**T17 Optional Pocket ID OIDC (30 min, owner gate).** Create Pocket ID OIDC client (callback `https://grimmory.home.lan/oauth2-callback` per upstream doc; verify exact callback in code/UI before saving), configure Grimmory UI provider name/client ID/issuer URI/JWKS; test SSO on iPad; keep local admin break-glass; document. Acceptance: SSO works or is explicitly abandoned with rationale; local login remains.

**T18 Optional iPad device registry (30 min).** From live lease/ARP, get Kanyu's iPad MAC/IP; add device entry to `platforms/common/dns-blocker-devices.nix`; run DNS blocker render test/eval. Acceptance: eval renders; attribution works or row is dropped if identity unconfirmed.

---

## 6. Micro-task plan: every task <= 12 minutes

Priority score = `(Impact x 2 + CustomerValue) / (Min / 12)`. Sorted descending. Every subtask maps to a parent task above and covers the full plan.

| Prio | Sub   | Parent | Subtask (max 12 min)                                                                                           | Min | Imp | CV | Gate / verify                 |
| ---- | ----- | ------ | -------------------------------------------------------------------------------------------------------------- | --- | --- | -- | ----------------------------- |
| 22.5 | S04.6 | T04    | Enable `services.grimmory.enable = true` in `platforms/nixos/system/configuration.nix` with runbook comment    | 8   | 5   | 5  | eval + review                 |
| 22.5 | S13.2 | T13    | iPad Wi-Fi: Manual DNS `192.168.1.150` + `192.168.1.151` on home SSID; load `https://grimmory.home.lan`        | 8   | 5   | 5  | owner; Safari load            |
| 18.0 | S12.1 | T12    | Complete first-run admin wizard at `https://grimmory.home.lan`; store credentials in password manager          | 10  | 5   | 5  | owner; `/api/v1/setup/status` |
| 18.0 | S12.2 | T12    | Create library at `/mnt/pool/services/grimmory/books`; verify BookDrop path                                    | 10  | 5   | 5  | UI + journal                  |
| 15.0 | S04.1 | T04    | Scaffold module, options, unconditional `services.catalog.grimmory` entry                                      | 12  | 5   | 5  | eval                          |
| 15.0 | S04.2 | T04    | Wire `services.grimmory` core options (port 8130, loopback host, MariaDB, state/books/bookdrop paths)          | 12  | 5   | 5  | eval                          |
| 15.0 | S04.4 | T04    | Add integration entry: subdomain/port, plain vHost, two Gatus checks                                           | 12  | 5   | 5  | eval                          |
| 15.0 | S02.2 | T02    | Add `"grimmory"` to `platforms/common/dns-local.nix` `localSubdomains`                                         | 8   | 4   | 2  | eval DNS assertion            |
| 15.0 | S10.1 | T10    | Run pre-deploy checks + quiescence gate (owner/root)                                                           | 12  | 5   | 5  | deploy gate                   |
| 15.0 | S10.2 | T10    | Run `nix run .#deploy`; verify exit 0, profile == running system, boot entry anchored                          | 12  | 5   | 5  | deploy log                    |
| 15.0 | S12.3 | T12    | Create Kanyu user; verify access in separate browser session; import test EPUB; open reader                    | 12  | 5   | 5  | owner; UI                     |
| 15.0 | S13.1 | T13    | Export dnsblockd CA cert, AirDrop to iPad, install profile, enable Certificate Trust; verify padlock           | 12  | 5   | 5  | owner; Safari cert            |
| 15.0 | S13.3 | T13    | Login as Kanyu; read book in web reader; download EPUB -> Open in Books; read with Wi-Fi off                   | 12  | 5   | 5  | owner                         |
| 15.0 | S13.5 | T13    | WAN-down offline test (owner disconnect/simulate); verify LAN read; record evidence                            | 12  | 5   | 5  | owner; evidence               |
| 14.4 | S12.4 | T12    | Document DRM boundary; separately download Apple Books purchases in Books app; seed DRM-free books             | 10  | 4   | 4  | owner/UI                      |
| 13.0 | S11.2 | T11    | Live DNS/TLS probe: `dig @192.168.1.150`, `curl https` healthcheck, check SAN                                  | 12  | 5   | 3  | command output                |
| 12.0 | S02.1 | T02    | Add `grimmory = 8130` and `mysql = 3306` to `lib/ports.nix` with comments                                      | 10  | 4   | 2  | eval port uniqueness          |
| 12.0 | S11.1 | T11    | `systemctl status mysql grimmory`; journal tail; loopback healthcheck curl                                     | 10  | 4   | 2  | command output                |
| 12.0 | S11.4 | T11    | Run backup unit manually; `gzip -t`; verify backup freshness metric                                            | 10  | 4   | 2  | file + metric                 |
| 12.0 | S14.1 | T14    | Verify local-zone answer independent of upstream; record dnsblockd behavior                                    | 10  | 4   | 2  | dig + config                  |
| 11.0 | S04.3 | T04    | Merge systemd hardening/limits/mount ordering + pool dir oneshots                                              | 12  | 4   | 3  | eval + unit text              |
| 11.0 | S10.3 | T10    | Inspect activation logs; fix any failure; redeploy if needed                                                   | 12  | 4   | 3  | deploy log                    |
| 10.8 | S01.1 | T01    | Probe live ports: `ss -ltn`, grep `lib/ports.nix` for 8130/3306/6060                                           | 10  | 4   | 1  | probe log                     |
| 10.8 | S01.2 | T01    | Inspect locked nixpkgs `services.grimmory` options/version and module test                                     | 10  | 4   | 1  | nix eval                      |
| 10.8 | S03.2 | T03    | Declare `sops.secrets.grimmory_db_password` in `modules/nixos/services/sops.nix`                               | 10  | 4   | 1  | eval                          |
| 10.8 | S04.8 | T04    | Verify unit text: port audit, `LoadCredential` path, no secret in unit                                         | 10  | 4   | 1  | systemctl cat/eval            |
| 10.8 | S06.3 | T06    | Add `grimmory-backup` timer (03:30, Persistent, RandomizedDelaySec, OnBootSec=10min) + eval assertion          | 10  | 4   | 2  | eval                          |
| 10.8 | S11.5 | T11    | Confirm MySQL loopback-only, hardening/MemoryMax/IO tier on unit                                               | 10  | 4   | 1  | ss + systemctl cat            |
| 10.8 | S13.4 | T13    | Test OPDS reader app; confirm server URL/login; document supported flow                                        | 10  | 3   | 3  | owner/app                     |
| 10.5 | S06.4 | T06    | Add backup block to integration entry matching directory/filePattern/maxAgeHours                               | 8   | 3   | 1  | eval                          |
| 10.0 | S04.7 | T04    | Eval `services.grimmory` + integration/catalog/caddy/gatus outputs                                             | 12  | 4   | 2  | nix eval                      |
| 10.0 | S06.2 | T06    | Write `grimmory-backup` oneshot (`mariadb-dump` gzip, 14d retention, `RequiresMountsFor`)                      | 12  | 4   | 2  | eval/manual                   |
| 10.0 | S14.2 | T14    | DB restore drill into scratch database; verify tables; drop scratch DB                                         | 12  | 4   | 2  | owner/root                    |
| 9.6  | S08.3 | T08    | Regenerate registry-matrix and patch `docs/agents/integration-registry.md`                                     | 10  | 3   | 2  | build + diff                  |
| 9.6  | S11.3 | T11    | Confirm Gatus green, dashboard tile/icon, monitored units                                                      | 10  | 3   | 2  | gatus/dashboard               |
| 9.0  | S03.1 | T03    | Create sops secret `platforms/nixos/secrets/grimmory.yaml` with random `grimmory_db_password`                  | 12  | 4   | 1  | owner sops key                |
| 9.0  | S05.2 | T05    | Wire `homepage.icon` + `iconFile = ../../../assets/grimmory.svg`                                               | 8   | 2   | 2  | eval                          |
| 9.0  | S08.2 | T08    | Run `nix flake check --no-build` and targeted eval                                                             | 12  | 4   | 1  | exit 0                        |
| 9.0  | S08.4 | T08    | Run relevant flake checks (port-uniqueness, integration-registry, registry-matrix-drift, sops audit, grimmory) | 12  | 4   | 1  | exit 0                        |
| 9.0  | S15.1 | T15    | Secret-leak audit: unit text, store paths, sops permissions                                                    | 12  | 4   | 1  | commands                      |
| 9.0  | S15.2 | T15    | Security posture check: DB loopback, firewall, non-root user, memory/IO caps                                   | 12  | 4   | 1  | commands                      |
| 8.4  | S01.3 | T01    | Record DNS/CA/iPad premises and complete file touch-list                                                       | 10  | 3   | 1  | notes                         |
| 8.4  | S06.1 | T06    | Add backup-dir unit `/mnt/pool/backups/grimmory`                                                               | 10  | 3   | 1  | eval                          |
| 8.4  | S09.2 | T09    | Add docs links/counts; verify catalog/integration doc claims match eval                                        | 10  | 3   | 1  | review                        |
| 8.4  | S14.3 | T14    | Confirm pool snapshot + offsite-borg include new paths (dry-run/next run)                                      | 10  | 3   | 1  | config/dry-run                |
| 8.0  | S06.5 | T06    | Add grimmory paths to `services.offsite-borg.paths`; verify excludes/budget                                    | 12  | 3   | 2  | eval                          |
| 8.0  | S07.4 | T07    | Run grimmory eval test and fix failures                                                                        | 12  | 3   | 2  | test exit 0                   |
| 8.0  | S09.1 | T09    | Write `docs/services/grimmory.md` runbook (surface/storage/auth/backup/iPad/traps)                             | 12  | 3   | 2  | review                        |
| 7.5  | S05.3 | T05    | Eval PapDashboard icon gate; verify tile icon resolves                                                         | 8   | 2   | 1  | eval                          |
| 7.5  | S08.1 | T08    | Format changed files with repo formatter (`nix fmt -- <paths>`)                                                | 8   | 2   | 1  | clean diff                    |
| 7.5  | S14.4 | T14    | Record resilience evidence; schedule reboot check for next maintenance window                                  | 8   | 2   | 1  | status note                   |
| 7.2  | S04.5 | T04    | Add homepage tile + iconFile + `monitored = true` + backup reference                                           | 10  | 2   | 2  | eval                          |
| 7.2  | S05.1 | T05    | Add `assets/grimmory.svg` from upstream `assets/logo.svg` with provenance note                                 | 10  | 2   | 2  | file present                  |
| 7.0  | S02.3 | T02    | Evaluate port uniqueness + DNS assertion                                                                       | 12  | 3   | 1  | eval                          |
| 7.0  | S03.3 | T03    | Decrypt smoke + sops recipient audit eval                                                                      | 12  | 3   | 1  | eval                          |
| 7.0  | S07.1 | T07    | Scaffold `tests/test-grimmory.nix` with evalConfig pattern                                                     | 12  | 3   | 1  | eval                          |
| 7.0  | S07.2 | T07    | Add enabled-state assertions (integration/catalog/DNS/caddy/gatus/units/backup/sops)                           | 12  | 3   | 1  | eval                          |
| 6.0  | S07.3 | T07    | Add disabled-state negative leg; register in `tests/default.nix`                                               | 10  | 2   | 1  | eval                          |
| 6.0  | S09.3 | T09    | Review runbook commands against live paths/units                                                               | 10  | 2   | 1  | review                        |
| 6.0  | S15.3 | T15    | Review Gatus condition truth, alert text, backup maxAge/timer alignment                                        | 10  | 2   | 1  | eval/check                    |
| 5.0  | S16.1 | T16    | Update runbook with verified values; list owner residuals                                                      | 12  | 2   | 1  | review                        |
| 4.5  | S18.2 | T18    | Eval dns-blocker render check                                                                                  | 8   | 1   | 1  | eval                          |
| 3.6  | S16.2 | T16    | Plan marker `done`; final commit/push; `git status` clean                                                      | 10  | 1   | 1  | git                           |
| 3.6  | S18.1 | T18    | Get iPad lease/MAC; add device to `dns-blocker-devices.nix`                                                    | 10  | 1   | 1  | eval                          |
| 3.0  | S17.1 | T17    | Create Pocket ID OIDC client for grimmory (optional)                                                           | 12  | 1   | 1  | owner                         |
| 3.0  | S17.2 | T17    | Configure grimmory UI OIDC; test SSO on iPad; keep local break-glass                                           | 12  | 1   | 1  | owner                         |

**Coverage check:** subtasks exist for every parent: T01(3), T02(3), T03(3), T04(8), T05(3), T06(5), T07(4), T08(4), T09(3), T10(3), T11(5), T12(4), T13(5), T14(4), T15(3), T16(2), T17(2), T18(2) = 66 subtasks, each <= 12 minutes.

---

## 7. File-by-file change map (future implementation, not this commit)

| File                                                                                           | Change                                                                                                                                                                                           |
| ---------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `lib/ports.nix`                                                                                | Add `grimmory = 8130;` (comment: 6060 taken, 6061 crowdsec) and `mysql = 3306;` (comment: nixpkgs MySQL default; loopback)                                                                       |
| `platforms/common/dns-local.nix`                                                               | Add `"grimmory"` to `localSubdomains`                                                                                                                                                            |
| `platforms/nixos/secrets/grimmory.yaml`                                                        | New sops-encrypted secret `grimmory_db_password`; never plaintext in git                                                                                                                         |
| `modules/nixos/services/sops.nix`                                                              | Declare `sops.secrets.grimmory_db_password` with `sopsFile` and `restartUnits = [ "grimmory.service" ]`                                                                                          |
| `modules/nixos/services/grimmory.nix`                                                          | New wrapper module: options, nixpkgs `services.grimmory` wiring, MariaDB settings, pool dirs, hardening, integration + catalog entries, backup unit/timer + assertion, onFailure, memory/IO tier |
| `assets/grimmory.svg`                                                                          | New brand mark from upstream `assets/logo.svg` for the dashboard tile                                                                                                                            |
| `platforms/nixos/system/configuration.nix`                                                     | Enable the wrapper by setting `grimmory.enable = true;` in the `services = { ... }` block with `# Runbook: docs/services/grimmory.md` comment                                                    |
| `platforms/nixos/system/backup.nix`                                                            | Add `/mnt/pool/services/grimmory` and `/mnt/pool/backups/grimmory` to `services.offsite-borg.paths`                                                                                              |
| `tests/test-grimmory.nix`                                                                      | New eval test with enabled/disabled assertions                                                                                                                                                   |
| `tests/default.nix`                                                                            | Register the new grimmory check/test                                                                                                                                                             |
| `docs/services/grimmory.md`                                                                    | New runbook (surface, storage, auth, backup/restore, iPad offline steps, traps, ODRM/OIDC notes)                                                                                                 |
| `docs/agents/integration-registry.md`                                                          | Regenerated service matrix table after registry changes                                                                                                                                          |
| `docs/services/README.md` / `FEATURES.md`                                                      | Update only if they enumerate services/counts; verify against eval truth                                                                                                                         |
| `docs/planning/2026-12-29_00-19_SUPERB-grimmory-home-lan-offline-ebook-library-pareto-plan.md` | This plan                                                                                                                                                                                        |

No changes to `KanyuNix`.

---

## 8. Live verification matrix

| Check                       | Command                                                                                                                                       | Expected                                                 | Stage   |
| --------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------- | ------- |
| Eval passes                 | `nix eval .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` / `nix flake check --no-build`                                   | exit 0                                                   | T08     |
| New test passes             | targeted `nix build .#checks.x86_64-linux.grimmory` (or test attr from `tests/default.nix`)                                                   | exit 0                                                   | T08     |
| Registry/matrix drift clean | `nix build .#registry-matrix --print-out-paths` + `checks.registry-matrix-drift`                                                              | byte-identical                                           | T08     |
| Services active             | `systemctl is-active mysql.service grimmory.service`                                                                                          | `active` / `active`                                      | T11     |
| Loopback health             | `curl -fsS http://127.0.0.1:8130/api/v1/healthcheck`                                                                                          | 200, body has `"status":"UP"`                            | T11     |
| Vhost health                | `curl -fsS https://grimmory.home.lan/api/v1/healthcheck`                                                                                      | 200, same body                                           | T11     |
| Login page                  | `curl -sS -o /dev/null -w '%{http_code}\n' https://grimmory.home.lan/login`                                                                   | 200                                                      | T11     |
| DNS local                   | `dig @192.168.1.150 grimmory.home.lan +short`                                                                                                 | `192.168.1.150`                                          | T11     |
| Cert SAN                    | `openssl s_client -connect 192.168.1.150:443 -servername grimmory.home.lan </dev/null 2>/dev/null \| openssl x509 -noout -ext subjectAltName` | includes `DNS:*.home.lan`                                | T11     |
| Gatus                       | Gatus endpoint page / rendered config                                                                                                         | `Grimmory` check green                                   | T11     |
| Dashboard tile              | PapDashboard Services tab / rendered tiles                                                                                                    | tile renders Grimmory logo, not monogram                 | T11     |
| Backup runs                 | `systemctl start grimmory-backup.service`; `ls -l /mnt/pool/backups/grimmory`; `gzip -t <file>`                                               | file present, valid gzip, freshness metric fresh         | T11     |
| DB exposure                 | `ss -ltn \| grep 3306`; firewall query                                                                                                        | `127.0.0.1:3306` only; no WAN allow                      | T11/T15 |
| No secret leak              | `systemctl cat grimmory` / store path scan                                                                                                    | no `DATABASE_PASSWORD` literal; LoadCredential path only | T15     |
| First-run complete          | `curl -fsS https://grimmory.home.lan/api/v1/setup/status`                                                                                     | setup completed                                          | T12     |
| iPad TLS                    | Safari padlock / profile trust                                                                                                                | trusted, no warning                                      | T13     |
| iPad DNS                    | Safari loads `https://grimmory.home.lan` after manual DNS                                                                                     | page loads with LAN only                                 | T13     |
| Offline read                | WAN down (owner test) or local-zone proof; download EPUB -> Books, Wi-Fi off                                                                  | book reads                                               | T13/T14 |
| Restore drill               | scratch DB restore from latest dump                                                                                                           | tables/data queryable; scratch dropped                   | T14     |
| Pool/offsite                | pool snapshot listing; Borg config/dry-run                                                                                                    | paths included                                           | T14     |

---

## 9. Risks, failure modes, and rollback

| Risk                                    | Mitigation / detection                                                                                                                                                                                                                                      |
| --------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Port 6060 collision                     | Never use 6060; register 8130; probe `ss` in T01/T11                                                                                                                                                                                                        |
| MariaDB new daemon memory/disk surprise | Loopback bind, small library, MemoryMax on Grimmory; monitor with system-health/Gatus; MariaDB state on root fs is small (backup dumps on pool)                                                                                                             |
| Missing pool mount                      | `mkPoolDirUnit` and `grimmory.service` carry `RequiresMountsFor = ["/mnt/pool"]`; fails cleanly instead of writing root-fs shadow                                                                                                                           |
| Missing/undecryptable sops secret       | `passwordFile` triggers `LoadCredential`/module `ExecStartPre` failure; loud journal; T03 verifies key before deploy                                                                                                                                        |
| First-run setup open on LAN             | Complete T12 immediately after deploy; verify `/api/v1/setup/status` complete; do not leave service unprovisioned                                                                                                                                           |
| iPad DNS not resolving                  | Router DHCP DNS is firmware-inert; manual DNS on home SSID; test `dig` from host and Safari from iPad; rpi3 `.151` is secondary                                                                                                                             |
| iPad TLS warning                        | Install dnsblockd CA profile and enable full trust; verify SAN and padlock; if PEM `.crt` does not install, wrap CA in a `.mobileconfig` root payload via AirDrop                                                                                           |
| Offline metadata/cover fetch failures   | Grimmory metadata providers need internet only for enrichment; existing library/covers/reader remain LAN-local; document that metadata lookups fail gracefully while WAN is down                                                                            |
| DRM books fail to import                | Document FairPlay boundary; keep Apple Books purchases downloaded in Books app; only DRM-free files go to Grimmory                                                                                                                                          |
| JVM heap vs container/system memory     | Start with `MemoryMax = "2G"` and measure RSS; tune `-Xmx` only with evidence; monitor OOM/restart count                                                                                                                                                    |
| Dashboard icon gate fails               | `assets/grimmory.svg` exists and `iconFile` points to real file; eval checks tile icon                                                                                                                                                                      |
| Backup timer misses boot window         | `Persistent = true` + `OnBootSec = "10min"` (miniflux lesson) pinned by eval assertion; freshness metric catches stale                                                                                                                                      |
| Offsite budget                          | Ebooks are small relative to 1 TB; verify after first run; exclude nothing inside grimmory unless needed                                                                                                                                                    |
| Rollback                                | Set wrapper enable false in `configuration.nix`, `nix run .#deploy` (leaves `/var/lib/grimmory`, `/var/lib/mysql`, and `/mnt/pool/services/grimmory` intact); optional remove DNS port entries next deploy. Never delete books or DB state during rollback. |

---

## 10. Owner gates and decisions to collect during execution

- **Owner sops key access** for creating `platforms/nixos/secrets/grimmory.yaml` (agent may edit encrypted file only via sops workflow; if key unavailable, owner creates it).
- **Owner/root deploy window** for `nix run .#deploy` and post-deploy checks.
- **Owner/gf first-run session** for admin password (stored in password manager), Kanyu account, and library/DRM-free book seeding.
- **Owner iPad hands** for CA profile install + full trust, manual DNS on home SSID, Safari/Books/OPDS flow, optional WAN-disconnect offline test.
- **Owner content decision**: which DRM-free books to import; keep Apple Books purchases downloaded separately in Books.

No blocking open questions beyond these gates; defaults in section 2 are deliberately chosen to keep the system simple and offline-safe.

---

## 11. Appendix: evidence commands and pointers

- nixpkgs package/module: `/nix/store/g0d5ssnzkmilzbgshczxfd94vfh7cpza-source/pkgs/by-name/gr/grimmory/package.nix:105`; `nixos/modules/services/web-apps/grimmory.nix`; `nixos/tests/grimmory.nix`.
- Upstream health/setup: `backend/src/main/java/org/booklore/controller/HealthcheckController.java`, `SetupController.java`, `model/dto/response/SuccessResponse.java`; `application.yaml` env keys; `docs/OIDC-Setup-With-PocketID.md`, `docs/forward-auth-with-proxy.md`.
- Port conflict: live `ss -ltn` (`*:6060`); `lib/ports.nix:306`; `crowdsec-metrics = 6061`; latest 81xx `ciview = 8128`, `business-networking = 8129`.
- DNS/TLS: `platforms/nixos/system/local-network.nix` (`lanIP 192.168.1.150`, `piIP 192.168.1.151`, `virtualIP 192.168.1.53`); `platforms/common/dns-local.nix`; `platforms/common/dns-blocker-devices.nix`; `modules/nixos/services/dns-blocker.nix:407`; `modules/nixos/services/caddy.nix` mint script (SANs) and `docs/services/router.md` trap 3 (DHCP DNS firmware-inert).
- Service conventions: `modules/nixos/services/README.md`; `docs/agents/integration-registry.md`; `modules/nixos/services/miniflux.nix` (backup dir/timer/OnBootSec pattern); `modules/nixos/services/storbi.nix` (upstream module wrapper); `modules/nixos/services/ciview.nix` (iconFile + integration entry); `modules/nixos/services/sops.nix` secret declaration pattern.
- Storage/backups: `lib/default.nix` `mkPoolDirUnit`; `platforms/nixos/system/backup.nix` `services.offsite-borg.paths`; `docs/agents/storage.md`; pool mount `/mnt/pool`.
- Tests/checks: `tests/test-knowledge-graph.nix` (eval test shape); `tests/default.nix` registration; `lib/registry-matrix.nix`; `docs/CONTRIBUTING.md` formatting/gates.
- Deploy discipline: `AGENTS.md` Critical Rules and `docs/agents/systemd.md` generation anchoring; use `nix run .#deploy`.

---

_Plan author: Crush session, 2026-12-29. No runtime change in this commit._

---

## 12. Execution closeout

- **Code and checks:** All flake checks passed (`nix flake check --no-build`), `checks.x86_64-linux.grimmory` passed all 27 eval cases, `registry-matrix-drift` and `doc-counts` passed, and the service matrix was regenerated with the `grimmory | grimmory | 8130 | plain | grimmory | 2 | /mnt/pool/backups/grimmory` row.
- **Deployed generation:** `kl5zcz9gds1y2slzyc68w98wybhfmflx-nixos-system-evo-x2-27.05.20261216.23bf328`, anchored to `/run/current-system` and `/nix/var/nix/profiles/system`. The locked nixpkgs ships **grimmory 3.6.0** (not the registry nixpkgs 3.7.0 the plan first probed); the runbook and FEATURES row state 3.6.0. The upstream logo is byte-identical at v3.6.0 and v3.7.0.
- **Live verification:** `mysql.service` and `grimmory.service` active; loopback and `https://grimmory.home.lan/api/v1/healthcheck` return 200 with `"status":"UP"` and version `v3.6.0`; `grimmory.home.lan` resolves to `192.168.1.150`; TLS SAN covers `home.lan`, `*.home.lan`, `larsartmann.cloud`, `*.larsartmann.cloud`; listeners are loopback-only (`127.0.0.1:8130` and `127.0.0.1:3306`); the sops secret is rendered root-only at `/run/secrets/grimmory_db_password`; the backup timer is active (next 03:30).
- **Backup fix:** The first activation exposed `gzip: command not found` because the systemd PATH omits gzip. The backup script now calls `${pkgs.gzip}/bin/gzip` and cleans temp files with coreutils `unlink`; after redeploy, manual `grimmory-backup.service` succeeded and wrote `/mnt/pool/backups/grimmory/grimmory-2026-12-29.sql.gz` (gzip -t OK). The restore drill into a scratch database restored 73 tables and dropped the scratch database. The Gatus backup-freshness alert fired before the first dump and should clear on the next probe.
- **Deploy smoke noise:** The deploy helper exited non-zero on activation because pre-existing `llama-embeddings`/`llama-reranker` standing failures and a transient `Pocket ID - SQLITE_BUSY` smoke failure were present; the configuration activated and the profile/boot anchor was repaired. Grimmory was not among the failed units.
- **Owner gates still open:** Complete the first-run wizard at `https://grimmory.home.lan` (`/api/v1/setup/status` currently reports setup pending), create Kanyu's account, seed DRM-free books, and install the dnsblockd CA + manual DNS `192.168.1.150`/`192.168.1.151` on the iPad; optional Pocket ID OIDC (T17) and iPad device registry (T18) remain optional.

## Addendum 2026-12-29: Pocket ID OIDC enabled

Owner request: leverage Pocket ID for Grimmory's login instead of the local
first-run wizard. D1/T17 are updated by this addendum; the historical sections
above remain the dated plan text.

- Pocket ID client registered through `services.integration.grimmory.oidc`:
  public, PKCE, client ID `grimmory`, callback
  `https://grimmory.home.lan/oauth2-callback`, launch URL
  `https://grimmory.home.lan`.
- Upstream constraints: `POST /api/v1/setup` only creates a LOCAL admin and
  OIDC settings are DB rows writable only by an authenticated admin. The
  setup page still exists upstream; it redirects to `/login` once the
  provisioner creates the admin.
- `grimmory-provision.service` (deploy-time explicit start + 2-min boot timer)
  bootstraps the local admin (`lars`, sops `grimmory_admin_password`), creates
  `Kanyu Library` on `/mnt/pool/services/grimmory/books`, and converges
  `OIDC_PROVIDER_DETAILS`, `OIDC_ENABLED`, `OIDC_AUTO_PROVISION_DETAILS`
  (download/OPDS/stats + that library) and `OIDC_FORCE_ONLY_MODE` via the
  admin API. `OIDC_ALLOW_UNSAFE_HOSTS=true` is required because
  `auth.home.lan` resolves into a private range; `FORCE_DISABLE_OIDC` is
  removed. Because the JRE does not trust the dnsblockd CA from the NixOS
  system bundle, a `dnsblockd-ca` `LoadCredential` delivers the sops CA to
  the service user, an `ExecStartPre` rebuilds
  `/var/lib/grimmory/truststore/cacerts` (JRE defaults + CA), and
  `JAVA_TOOL_OPTIONS` points the JVM at it.
- Break-glass: `/login?local=true` with the sops admin password. Kanyu must
  have a Pocket ID user/passkey; her first Grimmory sign-in auto-provisions a
  read/download account.
