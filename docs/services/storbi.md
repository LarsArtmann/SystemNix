# storbi (inventory web app: items, stock, orders, packages)

**Deployed as the storbi unit + protected vHost (2026-12-15).** `storbi` is the inventory management web app (`github:LarsArtmann/storbi`): a Go HTTP API + server-rendered Templ/HTMX UI over an embedded SQLite database — items, stock operations (add/remove/reserve/release/commit), orders, packages (shipments) and a shipping-mail intake. **The module is owned by the storbi repo** (`nixosModules.default`: options, the unit, the system user, the state directory, the portable hardening, and the readiness gate — `ExecStartPost` holds the start job until `/readyz` answers, so a start reports success only once the service serves; proven by a VM boot in storbi's `nix flake check`), and `modules/nixos/services/storbi.nix` is SystemNix's thin layer over it (port registry, alert routing, memory ceiling, I/O tier, the registry entry, and the optional Grimmory physical-books integration described below). Binds **127.0.0.1:8494** (`ports.storbi`), fronted by the registry vHost **storbi.home.lan** (`vHost.layer = "protected"` — oauth2-proxy forward-auth for external clients, LAN bypass). **The pages have NO authentication of their own** — the journal-serve posture: everything behind the protecting layer, nothing exposed past it. Upstream: `github:LarsArtmann/storbi` (**PRIVATE** — CI deploy key pending, the owner's credential ceremony across five repos; local evals resolve through the SSH rewrite).

## Boot contract

- First boot **creates the SQLite schema from nothing** (inline auto-DDL, `CREATE TABLE IF NOT EXISTS` — storbi has no migration files) in `/var/lib/storbi/storbi.db` (`StateDirectory` by name; the VM test caught the absolute-path class, storbi gotcha 41). One start-up repair runs once per database (`schema_repairs` marker table): the legacy `Category:`-prefix rows from before 2026-11-26 are stripped.
- **Readiness gate**: `ExecStartPost` polls `/readyz` (a real database ping) up to the start timeout; `systemctl start storbi` returns success only when the service can serve. A taken port or a dead DB fails the START, not the post-start state.
- **Build stamp**: every log line names the git revision the binary was made from (`-X main.version`), so `journalctl -u storbi | head` identifies the deployed rev.
- No intake secret: `STORBI_INTAKE_TOKEN` unset means the machine intake routes (`/api/intake/*`) DO NOT EXIST; the pages and the pasted-mail flow work without one. The `ALLOWED_ORIGINS` default admits local origins only (loopback + proxy origin). When Grimmory is enabled, the one secret is the Grimmory service-account password rendered through `storbi-env` (below).

## Integration surfaces

| Surface        | Where                                                                                                               | Notes                                                                                                                                                                                                                                                                    |
| -------------- | ------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| flake input    | `flake.nix` (`storbi`, `git+ssh://git@github.com/LarsArtmann/storbi?ref=refs/heads/master`)                         | master-tracking float; non-follower class (own nixpkgs lock: the vendored private deps reproduce under storbi's pins)                                                                                                                                                    |
| lock follows   | inline in the input: `flake-parts` follows root (eval-only)                                                         | `nixpkgs` deliberately NOT followed — `lib/lock-audit.nix` `deliberate` entry "storbi.nixpkgs"; go-nix-helpers/treefmt stay on storbi's own lock                                                                                                                         |
| unit           | `modules/nixos/services/storbi.nix` (thin layer over upstream `nixosModules.default`, enabled in configuration.nix) | own system user, `StateDirectory=storbi`, upstream hardening (ProtectSystem=strict, ProtectHome, SystemCallFilter, empty CapabilityBoundingSet), readiness gate; the layer adds `harden { MemoryMax = "1G" }`, `serviceDefaults`, `ioTier.background`, `onFailure` toast |
| data           | `/var/lib/storbi/storbi.db` (SQLite, WAL)                                                                           | the TRUTH for items/stock/orders/packages; **NO backup unit yet** — storbi TODO_LIST #61 (SQLite backup + restore drill) is the open work; the registry entry carries no `backup` block until it lands                                                                   |
| registry entry | `services.integration.storbi` (in the module)                                                                       | subdomain `storbi`, **protected vHost**, 2 Gatus checks (`/readyz`, `/`), Finance tile, `monitored`                                                                                                                                                                      |
| Grimmory link  | `modules/nixos/services/storbi.nix`, `grimmory.nix`, `sops.nix`                                                     | optional, armed only when both services are enabled (evo-x2): loopback URL, dedicated Grimmory account, sops-rendered password file; imports physical books into inventory                                                                                                |
| CI auth        | pending                                                                                                             | read-only deploy key on the storbi repo appended to `NIX_DEPLOY_KEYS_BUNDLE_2` (`storbi_key` in `platforms/nixos/secrets/ci-deploy-keys-bundle2.yaml`) — owner ceremony                                                                                                  |

## Ops

- **Serving**: `http://127.0.0.1:8494` (loopback); from LAN/VPN **https://storbi.home.lan** (oauth2-proxy protected). Endpoints: `/readyz` (real DB ping, the readiness gate's target), `/health` (alias family used by checks and smoke), `/` (the stock pages; the layout title is `… - Storbi Inventory` — the Gatus page check asserts it), `/ui/items`, `/ui/orders`, `/ui/packages`, the JSON API under `/api/*` (OpenAPI: `docs/openapi.yaml` in the storbi repo). The paste-a-mail intake lives on the packages page; the machine routes need a token and do not exist without one.
- **vendorHash drift class**: NON-FOLLOWER — root nixpkgs bumps cannot re-hash its FOD. Storbi's own dependency daemon bumps `go.mod` without touching SystemNix's lock, and a floating private input (go-cqrs-lite, go-branded-id, go-error-family) changes the vendor hash too. Protocol before a deliberate re-lock: build storbi's flake at the target rev under ITS lock first (its own `nix build`), then `nix flake update storbi --refresh` (never the no-op `--update-input` alias), then let the pre-deploy §11 batch realise the go-modules FODs of the toplevel closure. Lock waves from storbi's auto-commit daemon arrive only when its push daemon lands commits on master.
- **Triage**: unit red at start = readiness gate refusing (check `journalctl -u storbi` for the DB or port cause); 502 at the vHost = unit down or not serving — `systemctl status storbi`, then the log's build stamp tells you which rev serves.

## Grimmory physical-books integration

The optional integration reads the books Grimmory marks `isPhysical` and creates the
missing ones as Storbi inventory items. It is armed only when **both**
`services.storbi.enable` and `services.grimmory.enable` are true (the evo-x2
configuration); without Grimmory no sops file, template or env variable is
declared, and the integration routes do not exist.

| Piece           | Where / value                                                                                                                                                                                                                                                                                                       |
| --------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| non-secret env  | `services.storbi.environment`: `STORBI_GRIMMORY_URL=http://127.0.0.1:8130` (loopback `ports.grimmory`, no Caddy/DNS dependency), `STORBI_GRIMMORY_USERNAME=storbi`, `STORBI_GRIMMORY_CURRENCY=EUR`                                                                                                                    |
| password secret | `platforms/nixos/secrets/storbi.yaml` key `storbi_grimmory_password`, declared in `modules/nixos/services/sops.nix` under the both-enabled guard, rendered as `STORBI_GRIMMORY_PASSWORD` into `/run/secrets/rendered/storbi-env` (root:root 0400) and read by systemd through `EnvironmentFile` (`services.storbi.environmentFile`) |
| Grimmory user   | `grimmory-provision` creates/converges the local user `storbi` (`Storbi inventory service`, `storbi@larsartmann.cloud`) with `admin: true`, every other permission false, assigned `Kanyu Library` and `Audible Library`. The admin flag is required because Grimmory's OIDC force-only mode rejects local login for non-admin accounts (`AuthenticationService.loginUser`); the account is never used in a browser. If `POST /api/v1/auth/login` fails, the provisioner resets its password from sops via the admin API. |
| UI              | Inventory page action **Import physical books from Grimmory** (htmx with no-JS fallback), shown only when the integration is configured.                                                                                                                                                                            |
| JSON API        | `GET /api/integrations/grimmory/physical-books` (list physical books) and `POST /api/integrations/grimmory/physical-books/import`. Create-only and idempotent by SKU; upstream failures answer `503` with code `GRIMMORY_UNAVAILABLE` and log the detail.                                                       |

Verify the wiring and trigger an import:

```bash
systemctl show storbi -p Environment -p EnvironmentFile
journalctl -u grimmory-provision -n 50 | grep 'storbi service account'
curl -fsS http://127.0.0.1:8494/api/integrations/grimmory/physical-books | jq .
curl -fsS -X POST http://127.0.0.1:8494/api/integrations/grimmory/physical-books/import | jq .
```

`Environment` must carry the URL, username and currency and never the password. Rotate the account by updating `storbi_grimmory_password` in `platforms/nixos/secrets/storbi.yaml`; `sops.secrets` and the template both restart `storbi.service`, and `scripts/deploy.sh` restarts `grimmory-provision.service`. If the UI action disappears, check the deployed build stamp (`journalctl -u storbi | head`): a binary predating the integration ignores the env vars.

## Related

- [invoices-dashboard.md](./invoices-dashboard.md) — the sibling private-Go-service posture (protected vHost, non-follower lock, SQLite data)
- [reports-system.md](./reports-system.md) — the newest upstream-first wave's layering reference
- [grimmory.md](./grimmory.md) — the Grimmory library, its OIDC setup and the dedicated `storbi` service account
- storbi repo: `docs/DOMAIN_LANGUAGE.md` (Item/Stock/Order/Package vocabulary), `docs/GRIMMORY_INTEGRATION.md` (the integration contract), `AGENTS.md` gotchas 41-43 (the NixOS side), `nix/nixos-module.nix` (the owned module)
