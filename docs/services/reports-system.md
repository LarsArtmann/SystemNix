# reports-system (report management web app)

**Owning module:** `modules/nixos/services/reports-system.nix` (the SystemNix layer) over the upstream portable module `nixosModules.reports-system` (flake input `reports-system`, repo `github:LarsArtmann/testing`, **PRIVATE**; `nix/module.nix`). The upstream module owns the options, the unit, the system user, the state directory and the portable hardening; the SystemNix layer adds port, secrets, backup, and the registry entry.

## What it is

`reports-system` is a report management web app (Go, templ/HTMX) whose own identity is **passkey-first** (cqrs-htmx usermgmt: WebAuthn), with TOTP and OAuth2/OIDC as optional upstream add-ons. Its login page offers two sign-in methods: the app's own passkey form and a native **Sign in with Pocket-id** button (a public PKCE client, live since generation 1040 on 2026-12-06; see "Native Pocket ID sign-in" below). The passkey form has no off switch: upstream refuses to start without a WebAuthn relying party (`internal/config/config.go`: `identity.webauthn.rpid is required: passkeys are the sign-in method`) and always mounts the provider (`internal/identity/identity.go`). Binary `server`, unit `reports-system.service`, system user `reports-system`, state under `/var/lib/reports-system`.

## Architecture

| Piece       | Value                                                                                                                                                                                                                                                                                                                                                         |
| ----------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Listen      | `127.0.0.1:8113` (`lib/ports.nix` `reports-system`; the upstream module default is 8080, overridden here)                                                                                                                                                                                                                                                     |
| vHost       | `https://reports.home.lan`, registry layer **plain** (in tree 2026-12-10; the live vHost still carries the Layer 2 gateway until the next deploy): the app's own login page is the only gate — Pocket ID or the app's passkey. Nothing from outside the LAN passes oauth2-proxy any more. Deploy check: `/etc/caddy/vhost-layers` reads `plain reports 8113`. |
| Origin      | `services.reports-system.publicOrigin = https://reports.<domain>` — the WebAuthn rpid and the only origin allowed to assert a passkey. Leaving the upstream default (`https://reports.example.com`) makes every passkey ceremony fail the origin check.                                                                                                       |
| Config file | `/etc/reports-system/config.yaml` (mode 0444, carries no secret: the client is public), rendered by `modules/nixos/services/reports-system.nix` and read through `extraArgs = [ "--config" … ]`; a change restarts the unit (`restartTriggers`)                                                                                                               |
| Runs as     | system user `reports-system` (`StateDirectory = reports-system`); SystemNix hardening on top (`harden`, `MemoryMax = 1G`, `ProtectSystem = "strict"`, `ioTier.background`, `onFailure` alert routing)                                                                                                                                                         |
| Truth       | three SQLite stores in `/var/lib/reports-system`: `reports.db` (reports), `cqrs.db` (report event journal) and `identity.db` (accounts, passkeys, sessions)                                                                                                                                                                                                   |
| Backup      | `reports-system-backup.timer`, nightly 03:25 local + up to 5 min random delay, `Persistent`                                                                                                                                                                                                                                                                   |
| Monitoring  | three Gatus checks (see below); NOT in signoz-coverage: the binary ships no OTLP exporter (upstream `tracing.endpoint` is a dead config key)                                                                                                                                                                                                                  |

## Secrets

The cqrs-htmx identity stack needs **no schema secret**: sessions are cookie-backed (`REPORTS_IDENTITY_SESSION_SECURE=true`, issued behind the TLS proxy) and passkeys carry their own key material.

`sops` file `platforms/nixos/secrets/reports-system.yaml` still carries two LEGACY keys, `reports_system_session_secret` and `reports_system_jwt_secret`, rendered by the template `reports-system-env` (owner root, mode 0400) into `services.reports-system.environmentFile` as `REPORTS_SECURITY_SESSION_SECRET` / `REPORTS_SECURITY_JWT_SECRET`. The 0.26 identity migration removed both config keys upstream, so the server ignores them: they are dead weight (candidates for removal together with the template entries), and their absence no longer stops startup.

API tokens for scripts stay DISABLED until `REPORTS_IDENTITY_TOKEN_PEPPER` (32+ chars) is delivered through the same environment file — the pepper has no shipped default, so it reaches the config only through that binding.

Rotation (only meaningful while those two legacy keys stay in the file — nothing reads them): the values are never typed on a command line. Follow `.crush/skills/sops-secret-management/SKILL.md` for the recipe; the safe pattern is:

```bash
VALUE=$(openssl rand -hex 32)  # runtime variable, never an inline literal
SOPS_AGE_KEY=$(sudo cat /etc/ssh/ssh_host_ed25519_key | ssh-to-age -private-key) \
  sops --set '["reports_system_session_secret"] "'"${VALUE}"'"' platforms/nixos/secrets/reports-system.yaml
```

Rotation restarts `reports-system.service` automatically (`restartUnits` on both secrets and the template).

## Native Pocket ID sign-in (live since generation 1040)

The login page at `https://reports.home.lan/` offers **Sign in with Pocket-id** beside the passkey form (`identity.oauth2.providers` upstream, lazy OIDC discovery, `/auth/oauth/<provider>/begin` + `/callback`). Wired 2026-12-02, live since generation `system-1040` (2026-12-06 13:35). Re-probed 2026-12-09: `GET /` carries the button and `GET /auth/oauth/pocket-id/begin` answers 302 to `https://auth.home.lan/authorize?...code_challenge_method=S256`.

The app reads the provider from `/etc/reports-system/config.yaml`, rendered by `modules/nixos/services/reports-system.nix` (mode 0444; `restartTriggers` restarts the unit when it changes):

```yaml
identity:
  oauth2:
    providers:
      pocket-id:
        client_id: reports-system
        client_type: public
        issuer_url: https://auth.home.lan
        redirect_url: https://reports.home.lan/auth/oauth/pocket-id/callback
        scopes:
          - openid
          - email
          - profile
```

- **Public client, no secret.** Client `reports-system` is a public PKCE client (`client_type: public`, S256 on every flow): Pocket ID stores no secret for it and this service holds none, so there is no `LoadCredential` bridge and nothing to rotate. It is registered through the registry entry (`services.integration.reports-system.oidc`: `pkceEnabled`, `isPublic`, the callback above).
- **The provider cannot come from env.** Viper only reads `REPORTS_*` for keys it already knows, and a provider map has no default, hence the YAML file behind `extraArgs = [ "--config" configPath ]`; `REPORTS_*` env still wins for every key both sides define. The provider key, the client id and the callback are one `let` binding in the module, so the URL segment, the providers-map key and the registered callback cannot drift.
- **Both buttons are passkey logins.** Pocket ID is passkey-only: its button moves the ceremony to `auth.home.lan` (one credential for every SSO service). The passkey form uses a separate credential bound to `reports.home.lan`, stored in this app's `identity.db`. That form has no off switch: upstream refuses to start without a WebAuthn relying party (`internal/config/config.go`: `identity.webauthn.rpid is required: passkeys are the sign-in method`) and always mounts the provider (`internal/identity/identity.go`). Adding one is an open owner decision (`docs/todo/upstream.md`).
- **One gate: the app.** `vHost.layer = "plain"` since 2026-12-10 (owner ruling: no native-OIDC app keeps the oauth2-proxy gateway). Until then the `protected` layer made clients outside the LAN authenticate twice, gateway first and then Pocket ID or the app's own passkey; `integration.nix` now fails the eval on that pairing, see [../agents/forward-auth.md](../agents/forward-auth.md).

## First run after deploy

Registration is the upstream default `auto`, which resolves to `bootstrap` outside development (`services.reports-system.registration`, upstream options `auto|open|bootstrap|closed`): exactly ONE account can register, it becomes the administrator, and registration then closes (a register POST answers 403 `REGISTRATION_CLOSED`; a GET of `/auth/register` just serves the login page).

Until that account exists, anyone who can reach the app can take the admin account. So the first-run step after a deploy is: open https://reports.home.lan immediately and claim the owner account, with Pocket ID or a PASSKEY (the first account becomes the administrator through either method). A passkey can only be created from `https://reports.home.lan` itself: the rpid comes from `publicOrigin`, so a visit through another hostname (or a plain-http port-forward) fails the WebAuthn origin check.

On this host the step is done: the bootstrap account was created by the first Pocket ID login on 2026-12-06 19:26 (journal `oauth_login_begin` at 19:26:29; the account id is a ULID stamped 19:26:31), the login page hides the registration section and registration is closed. The step returns only after a restore of an `identity.db` that predates that account, which reopens the slot: claim it right after the restore.

## State and backups

Truth: `reports.db`, `cqrs.db` and `identity.db` in `/var/lib/reports-system`. Reports live in `reports.db`; the report event journal in `cqrs.db`; accounts, passkeys and sessions in `identity.db`. They are one truth: restore them together (a reports restore without `identity.db` loses every login, a `cqrs.db` without `reports.db` splits the read model from its journal).

Backup: `reports-system-backup.timer` fires nightly at 03:25 local time plus up to 5 minutes random delay, `Persistent`. The `reports-system-backup` oneshot runs as the service user, takes an online sqlite `.backup` of each store (3 attempts, `.timeout 30000`), gates on `PRAGMA quick_check`, gzips, and writes:

- `/mnt/pool/backups/reports-system/reports-db-<YYYY-MM-DD>.db.gz`
- `/mnt/pool/backups/reports-system/cqrs-db-<YYYY-MM-DD>.db.gz`
- `/mnt/pool/backups/reports-system/identity-db-<YYYY-MM-DD>.db.gz`

Retention 14 days. The registry entry declares backup freshness (pattern `*-db-*.db.gz`, max age 25 h). The directory is created by `reports-system-backup-dir` (owned by `reports-system`, mode 0750) and the backup unit requires the pool mount (`RequiresMountsFor`).

Restore procedure (as root):

1. `systemctl stop reports-system`
2. Remove leftover sidecars of the old stores (`/var/lib/reports-system/*.db-wal`, `*.db-shm`) if present, so none of them is applied to the restored files
3. `gunzip -c /mnt/pool/backups/reports-system/reports-db-<date>.db.gz > /var/lib/reports-system/reports.db`, likewise `cqrs-db-<date>.db.gz` into `cqrs.db` and `identity-db-<date>.db.gz` into `identity.db` (same backup date for all three)
4. `chown reports-system:reports-system` the three files, `chmod 0600`
5. `systemctl start reports-system`, then confirm `/ready` answers 200

## Monitoring

| Check           | Path       | Interval | Proves                                                                                                                                                    |
| --------------- | ---------- | -------- | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Reports live    | `/live`    | 30s      | process up, vHost reachable                                                                                                                               |
| Reports ready   | `/ready`   | 60s      | the database check passes: readiness answers 503 when it fails, and the body must name the service (`"service":"reports-system"`)                         |
| Reports version | `/version` | 5m       | build metadata is stamped and the serving binary is reports-system (JSON body names the service and carries `git_commit`, which an unstamped build omits) |

## Troubleshooting

- `journalctl -u reports-system -n 50` is the first look.
- A missing or unreadable environment file no longer stops the server (the identity stack needs no secret); it only disables API tokens. A non-empty `REPORTS_IDENTITY_TOKEN_PEPPER` of fewer than 32 characters does fail startup.
- Passkey ceremonies failing with an origin/rp-id error: `publicOrigin` does not name the hostname the browser shows. Fix the option, deploy, then re-enroll (passkeys bound to the old rpid are useless).
- No **Sign in with Pocket-id** button on the login page: the provider map is empty because Pocket ID is not enabled on the host (`pocketIdOn` is false in `modules/nixos/services/reports-system.nix`), or the server is not started with `--config /etc/reports-system/config.yaml`; read the live unit to tell the two apart.
- `journalctl -u reports-system` naming an empty `identity.oauth2.providers.<name>.client_secret_env`: a provider was configured without its secret in the environment file.
- 403 `REGISTRATION_CLOSED` on a register POST is NOT an error: registration is closed because the administrator account already exists (a GET of `/auth/register` just serves the login page). To admit further accounts set the upstream option `services.reports-system.registration` to `open` (new accounts are viewers) and deploy; `closed` admits nobody.
- For application bugs: fix UPSTREAM in `/home/lars/projects/testing` with tests, never patched in SystemNix (see `docs/agents/integration-registry.md`, section "Consuming LarsArtmann Flakes").

## Ownership and doctrine

- The code lives upstream in the private flake input `reports-system` (`github:LarsArtmann/testing`, `git+ssh`). The `lib/lock-audit.nix` `deliberate` entry `"reports-system.nixpkgs"` records that the input deliberately does NOT follow root nixpkgs (its vendorHash is baked upstream; following would re-tool the go-modules FOD on every root-nixpkgs bump).
- Dashboard tile: "Reports" (Productivity group, generic `text-document.png` glyph, the project ships no brand mark).

## Open items

- CI deploy key: the flake input is a private git+ssh repo, so GitHub Actions needs a read-only deploy key appended to the bundle (bundle 2 recipe in `docs/agents/go-ecosystem.md`, "Bundle recipe for CI-private flake inputs"). This is an OPEN owner step; row in `docs/todo/services.md`.

## Related

- [timesheets.md](./timesheets.md) and [invoices-dashboard.md](./invoices-dashboard.md): sibling loopback services with the same nightly sqlite dump shape (both have no login of their own and stay behind the Layer 2 gateway)
- [../agents/integration-registry.md](../agents/integration-registry.md): how the vHost/checks/tile/backup fan-out works
- [../agents/data-ownership.md](../agents/data-ownership.md) — the store truth classification (`reports.db` + `cqrs.db` + `identity.db`, one truth)
