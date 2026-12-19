# storbi (inventory web app: items, stock, orders, packages)

**Deployed as the storbi unit + protected vHost (2026-12-15).** `storbi` is the inventory management web app (`github:LarsArtmann/storbi`): a Go HTTP API + server-rendered Templ/HTMX UI over an embedded SQLite database — items, stock operations (add/remove/reserve/release/commit), orders, packages (shipments) and a shipping-mail intake. **The module is owned by the storbi repo** (`nixosModules.default`: options, the unit, the system user, the state directory, the portable hardening, and the readiness gate — `ExecStartPost` holds the start job until `/readyz` answers, so a start reports success only once the service serves; proven by a VM boot in storbi's `nix flake check`), and `modules/nixos/services/storbi.nix` is SystemNix's thin layer over it (port registry, alert routing, memory ceiling, I/O tier, the registry entry). Binds **127.0.0.1:8494** (`ports.storbi`), fronted by the registry vHost **storbi.home.lan** (`vHost.layer = "protected"` — oauth2-proxy forward-auth for external clients, LAN bypass). **The pages have NO authentication of their own** — the journal-serve posture: everything behind the protecting layer, nothing exposed past it. Upstream: `github:LarsArtmann/storbi` (**PRIVATE** — CI deploy key pending, the owner's credential ceremony across five repos; local evals resolve through the SSH rewrite).

## Boot contract

- First boot **creates the SQLite schema from nothing** (inline auto-DDL, `CREATE TABLE IF NOT EXISTS` — storbi has no migration files) in `/var/lib/storbi/storbi.db` (`StateDirectory` by name; the VM test caught the absolute-path class, storbi gotcha 41). One start-up repair runs once per database (`schema_repairs` marker table): the legacy `Category:`-prefix rows from before 2026-11-26 are stripped.
- **Readiness gate**: `ExecStartPost` polls `/readyz` (a real database ping) up to the start timeout; `systemctl start storbi` returns success only when the service can serve. A taken port or a dead DB fails the START, not the post-start state.
- **Build stamp**: every log line names the git revision the binary was made from (`-X main.version`), so `journalctl -u storbi | head` identifies the deployed rev.
- No secret: `STORBI_INTAKE_TOKEN` unset means the machine intake routes (`/api/intake/*`) DO NOT EXIST; the pages and the pasted-mail flow work without one. The `ALLOWED_ORIGINS` default admits local origins only (loopback + proxy origin).

## Integration surfaces

| Surface | Where | Notes |
| ---------------------------- | ---------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| flake input | `flake.nix` (`storbi`, `git+ssh://git@github.com/LarsArtmann/storbi?ref=refs/heads/master`) | master-tracking float; non-follower class (own nixpkgs lock: the vendored private deps reproduce under storbi's pins) |
| lock follows | inline in the input: `flake-parts` follows root (eval-only) | `nixpkgs` deliberately NOT followed — `lib/lock-audit.nix` `deliberate` entry "storbi.nixpkgs"; go-nix-helpers/treefmt stay on storbi's own lock |
| unit | `modules/nixos/services/storbi.nix` (thin layer over upstream `nixosModules.default`, enabled in configuration.nix) | own system user, `StateDirectory=storbi`, upstream hardening (ProtectSystem=strict, ProtectHome, SystemCallFilter, empty CapabilityBoundingSet), readiness gate; the layer adds `harden { MemoryMax = "1G" }`, `serviceDefaults`, `ioTier.background`, `onFailure` toast |
| data | `/var/lib/storbi/storbi.db` (SQLite, WAL) | the TRUTH for items/stock/orders/packages; **NO backup unit yet** — storbi TODO_LIST #61 (SQLite backup + restore drill) is the open work; the registry entry carries no `backup` block until it lands |
| registry entry | `services.integration.storbi` (in the module) | subdomain `storbi`, **protected vHost**, 2 Gatus checks (`/readyz`, `/`), Finance tile, `monitored`           |
| CI auth | pending | read-only deploy key on the storbi repo appended to `NIX_DEPLOY_KEYS_BUNDLE_2` (`storbi_key` in `platforms/nixos/secrets/ci-deploy-keys-bundle2.yaml`) — owner ceremony |

## Ops

- **Serving**: `http://127.0.0.1:8494` (loopback); from LAN/VPN **https://storbi.home.lan** (oauth2-proxy protected). Endpoints: `/readyz` (real DB ping, the readiness gate's target), `/health` (alias family used by checks and smoke), `/` (the stock pages; the layout title is `… - Storbi Inventory` — the Gatus page check asserts it), `/ui/items`, `/ui/orders`, `/ui/packages`, the JSON API under `/api/*` (OpenAPI: `docs/openapi.yaml` in the storbi repo). The paste-a-mail intake lives on the packages page; the machine routes need a token and do not exist without one.
- **vendorHash drift class**: NON-FOLLOWER — root nixpkgs bumps cannot re-hash its FOD. Storbi's own dependency daemon bumps `go.mod` without touching SystemNix's lock, and a floating private input (go-cqrs-lite, go-branded-id, go-error-family) changes the vendor hash too. Protocol before a deliberate re-lock: build storbi's flake at the target rev under ITS lock first (its own `nix build`), then `nix flake update storbi --refresh` (never the no-op `--update-input` alias), then let the pre-deploy §11 batch realise the go-modules FODs of the toplevel closure. Lock waves from storbi's auto-commit daemon arrive only when its push daemon lands commits on master.
- **Triage**: unit red at start = readiness gate refusing (check `journalctl -u storbi` for the DB or port cause); 502 at the vHost = unit down or not serving — `systemctl status storbi`, then the log's build stamp tells you which rev serves.

## Related

- [invoices-dashboard.md](./invoices-dashboard.md) — the sibling private-Go-service posture (protected vHost, non-follower lock, SQLite data)
- [reports-system.md](./reports-system.md) — the newest upstream-first wave's layering reference
- storbi repo: `docs/DOMAIN_LANGUAGE.md` (Item/Stock/Order/Package vocabulary), `AGENTS.md` gotchas 41-43 (the NixOS side), `nix/nixos-module.nix` (the owned module)
