# summit-planner

Single-user conference-attendance & budget planner (Go +
go-cqrs-lite + cqrs-htmx identity bundle) at
`github:LarsArtmann/summit-planner` (PRIVATE; checkout
`/home/lars/projects/summit-planner`). The planner journal
(`summit-planner.db`) IS the schema — one `Event` aggregate per slug;
projections are disposable. Identity is the cqrs-htmx satellite bundle
(Pocket ID OIDC + WebAuthn passkeys, MaxUsers 1 — the FIRST successful
login of either kind bootstraps the only user, then registration closes)
in a separate `identity.db`.

**Owning module:** `modules/nixos/services/summit-planner.nix` (SystemNix
authors the unit; upstream exports packages only, no nixosModule).
Deployed 2026-11-21.

## Surfaces

| Surface | Value                                                                                                                                                                                                                                                                                                                                                                                         |
| ------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Unit    | `summit-planner.service` (system, `User=lars`, group `users`)                                                                                                                                                                                                                                                                                                                                 |
| Port    | `ports.summit-planner` = 7612 — unit binds `127.0.0.1:7612` only; Caddy is the LAN door                                                                                                                                                                                                                                                                                                       |
| URL     | **`https://summit-planner.home.lan`** (owner directive 2026-12-03: ALL services LAN-reachable) — passkeys work there; `http://localhost:7612` stays usable from the desktop console (loopback spellings always pass the guard)                                                                                                                                                                 |
| vHost   | `summit-planner.home.lan`, layer `plain` (app's own passkey auth — forward-auth would double-auth). WebAuthn posture: RPID = vHost name, origin = the https URL, `-secure true` (TLS via Caddy wildcard cert). Upstream `guardLocalRequest` FOLLOWS that posture (allowlist derived from `-rpid`/`-origin`, upstream 2026-12-03) — DNS-rebinding + CSRF checks accept the vHost name, refuse the rest |
| Auth    | **Pocket ID SSO** (owner directive 2026-12-04) beside built-in passkeys: the login page offers "Sign in with PocketID" (authorization-code + PKCE, `usermgmt/oauth2`); the first successful login provisions the single user and the gate promotes it super_admin. Client `summit-planner` registered via `services.integration.summit-planner.oidc` (callback `https://summit-planner.home.lan/auth/oauth/PocketID/callback`, launch URL = the vHost); secret reaches the unit by `LoadCredential` (pocket-id's secrets dir is 0750, `User=lars` cannot read it) — the launcher passes `-oidc-client-secret-file %d/pocket-id-secret`, so a secret ROTATION needs only a unit restart (`pocket-id-config.provision.clientConsumers` names it). Secret absent = passkeys only (journal: `Pocket ID client secret absent`). Startup is OIDC-gated (`summit-planner-wait-oidc`, 300 s): discovery runs once at boot, `SSL_CERT_FILE` = system pool. The app-local passkey form has no usable credential on this host (see Operational notes); a lost Pocket ID passkey is recovered in Pocket ID. Break-glass for a damaged identity store: stop unit → move `identity.db` aside → restart → the next Pocket ID login re-creates the single user and the gate re-promotes it. The 2026-12-03 RPID cutover invalidated the localhost-era passkey (identity.db reset at the cutover) |
| State   | `~/.config/summit-planner/` — `summit-planner.db` (journal + projections; adopted in place from the 2026-11-19/20 dev use, NO /var/lib migration — crm doctrine) + `identity.db` (created on first registration). A legacy pre-cqrs file is renamed aside by the app itself, never deleted                                                                                                    |
| Gatus   | "summit-planner" on `/healthz` (public: 200 ok / 503 when the cqrs system is unhealthy), 1m                                                                                                                                                                                                                                                                                                   |
| Backup  | `summit-planner-backup.timer` 03:55 nightly — WAL-safe sqlite snapshots (backup API) of BOTH dbs → `/mnt/pool/backups/summit-planner/{summit-planner,identity}-YYYY-MM-DD.db` (planner 0644, identity 0600 — passkey/session bearer material), 30-day retention. An absent `identity.db` (no passkey registered yet) is a skip-with-note, not a failure; a missing planner DB refuses the run |
| Catalog | `services.catalog.summit-planner` (subdomain `summit-planner`, port 7612, healthPath `/healthz`)                                                                                                                                                                                                                                                                                              |
| Tile    | PapDashboard "Summit Planner" (Productivity group, google-calendar icon) → https://summit-planner.home.lan                                                                                                                                                                                                                                                                                    |

## Package input

`inputs.summit-planner` (`git+ssh://git@github.com/LarsArtmann/summit-planner?ref=refs/heads/master`,
floats per the owner-pin policy). NON-FOLLOWER class for nixpkgs
(invoices precedent): upstream bakes the vendorHash validated under its
own lock; see the `summit-planner.nixpkgs` deliberate row in
`lib/lock-audit.nix`. `flake-parts` + `treefmt-nix` follow the root.
First-hand probe: built green from the remote ref at `8573311`
(2026-11-21) before locking.

## Operational notes

- **Seed at boot:** every start re-runs the fact-only catalog seed
  (`internal/seed`); statuses/notes/cost lines are decisions on the event
  stream and survive BY CONSTRUCTION (`TestSeedRefreshPreservesDecisions`).
  Exclusion rules live in `internal/rules` upstream (Africa/Virtual/
  PyTorch filtered + pruned on re-seed).
- **WebAuthn origin discipline:** the browser MUST use the
  `https://summit-planner.home.lan` spelling (the RPID); every other
  origin fails every ceremony with a cryptic browser error. The guard
  refuses foreign Host/Origin headers by the same posture (403), so a
  rebinding attempt that spools another LAN name into Caddy's upstream
  never reaches the app.
- **CI auth:** the private input rides the deploy-keys bundle recipe
  (`docs/agents/go-ecosystem.md` → "Bundle recipe") — summit-planner's
  read-only deploy key must be present in `NIX_DEPLOY_KEYS_BUNDLE_2` or
  CI nix-check fails fetching the input.
- The tq/monitor surfaces do not apply (no OTel instrumentation
  upstream; system-health `monitored = true` covers unit state).
- **Passkey form is always on:** upstream mounts the WebAuthn provider
  unconditionally (`internal/identity/identity.go`, no flag for it), so the
  login page keeps its passkey form beside the Pocket ID button. The single
  user was created through Pocket ID on 2026-12-06 19:27 and its identity
  journal records no app-local passkey, so that form cannot sign this
  account in; the page's "Create one" link is shown although the slot is
  taken (the app never sets `LoginNoRegistration`). Pocket-ID-only is an
  open owner decision (`docs/todo/upstream.md`).
