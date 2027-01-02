# google-cloud-inventory (metadata-only Google Cloud inventory + web dashboard)

**In tree 2027-01-02; deploy pending.** `github:LarsArtmann/Google-Cloud-Inventory`
is a metadata-only, cost-safe scanner over both personal Google Cloud accounts
(`lars@helpless.ai`, `lartyhd@gmail.com`): **what is stopped/billing, what is
running, what is stored, and where** — buckets (class/size/staleness/public),
BigQuery datasets, disks, snapshots, images, reserved IPs, Cloud Run, IAM
roles — rendered to `reports/<date>/INDEX.md`, `inventory.json` and a
self-contained `INDEX.html` dashboard. The scan never reads object contents,
never runs BigQuery query jobs, and caps object listings
(`GCI_MAX_OBJECTS_PER_BUCKET`, default 10 000).

**The module is owned by the product repo** (`nixosModules.google-cloud-inventory`
of the `google-cloud-inventory` flake: options, the dashboard unit, the daily
scan oneshot + timer, the `gci-serve`/`gci-scan` packaging and portable
hardening). `modules/nixos/services/google-cloud-inventory.nix` is SystemNix's
thin layer (port registry, primary-user account, alert routing, memory
ceilings, I/O tier, catalog + registry entries).

## Integration surfaces

| Surface        | Where                                                                                                                       | Notes                                                                                                  |
| -------------- | --------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| flake input    | `flake.nix` (`google-cloud-inventory`, `git+ssh://git@github.com/LarsArtmann/Google-Cloud-Inventory?ref=refs/heads/master`) | master-tracking float; `nixpkgs` follows root                                                          |
| package        | `inputs.google-cloud-inventory.packages.<system>.google-cloud-inventory`                                                    | `bin/gci-serve` (dashboard), `bin/gci-scan` (runs `./run.sh` with gcloud + python + coreutils on PATH) |
| module         | `modules/nixos/services/google-cloud-inventory.nix` (enabled in `configuration.nix`)                                        | imports upstream `nixosModules.google-cloud-inventory`; adds the host layer                            |
| port           | `lib/ports.nix` (`google-cloud-inventory` = 8136)                                                                           | loopback only                                                                                          |
| vHost          | registry entry, `subdomain = "inventory"`, `vHost.layer = "protected"`                                                      | `inventory.home.lan`; oauth2-proxy forward-auth outside the LAN (inventory data has no app auth)       |
| DNS            | `platforms/common/dns-local.nix` (`inventory`)                                                                              | resolves on evo-x2 and its failover peer                                                               |
| dashboard tile | "Google Cloud Inventory", group "Infrastructure", `google-cloud.png`                                                        | dashboard-icons pack glyph                                                                             |
| Gatus          | "Google Cloud Inventory health" (`/healthz`, 60 s) and "Google Cloud Inventory dashboard" (`/`, 120 s)                      | liveness JSON `"status":"pass"`; page title `<title>Google Cloud Inventory`                            |
| catalog        | `services.catalog.google-cloud-inventory`                                                                                   | platform truth (ADR-008), `healthPath = "/healthz"`                                                    |
| state          | `/var/lib/google-cloud-inventory/reports`                                                                                   | `StateDirectory = google-cloud-inventory`; reports are gitignored/derived, not backed up               |
| scan timer     | `google-cloud-inventory-scan.timer` (04:30 daily + 30 m jitter, `Persistent`)                                               | runs as the primary user (needs its gcloud credentials); `TimeoutStartSec = 2h`                        |

## Ops

- **Serving**: `http://127.0.0.1:8136` (loopback); from LAN/VPN
  **https://inventory.home.lan** (protected vHost). Endpoints:
  `/` (latest run's `INDEX.html`, or an empty-state page before the first
  run), `/runs/` (run index), `/runs/<id>/` and allowlisted artifacts
  (`INDEX.html`, `INDEX.md`, `inventory.json`, `manifest.json`,
  `reconcile.json`, `terraform-import.json`), `/api/runs.json`,
  `/api/inventory.json`, `/healthz`. Raw per-project dumps and
  `terraform-state.json` are NEVER served. Read-only, stdlib Python.
- **Scanning**: `systemctl start google-cloud-inventory-scan.service` runs
  one scan now (`journalctl -u google-cloud-inventory-scan -n 100`). It needs
  the primary user's `gcloud` login for both accounts (`gcloud auth list`
  must show both; the scanner falls back to ADC when the user credential is
  stale and ADC owns the account). Metadata-only preflight
  (`scripts/verify_safety.sh`) and the ADC quota-project check
  (`scripts/check_adc_quota.py`) run before any API call.
- **Seed existing reports**: the dev checkout keeps its reports under
  `~/projects/Google-Cloud-Inventory/reports` (gitignored, sensitive). Copy
  them once if you want the dashboard populated before the first timer run:
  `rsync -a --delete ~/projects/Google-Cloud-Inventory/reports/
  /var/lib/google-cloud-inventory/reports/` (owned by `lars`).
- **Hardening**: both units run as `lars` (`users` group) with
  `ProtectSystem=strict`, `ProtectHome=read-only`, an empty
  `CapabilityBoundingSet`, `NoNewPrivileges`, `RestrictNamespaces`; the scan
  unit's only `/home` write hole is `~/.config/gcloud` via `ReadWritePaths`
  (gcloud writes its configuration/token cache there; both units share the
  `google-cloud-inventory` StateDirectory for reports). `MemoryMax` 256M
  (dashboard) / 2G (scan), `CPUQuota` 200%, `IOSchedulingClass=best-effort`
  priority 6 (background tier).
- **Cost safety**: the repo's hard rules are enforced in code by
  `scripts/verify_safety.sh` (bans content copy/read operations, the `bq`
  CLI, destructive terraform); a full run is ~$0, worst case a few dollars
  when many Archive buckets hit the object-listing cap.
- **Lock**: the input is locked at upstream master `2f392bd` (2027-01-02).
  Upstream floats on `refs/heads/master`; after any upstream change run
  `nix flake lock --update-input google-cloud-inventory` and verify the
  hidden package build before switching generation.

## Related

- [invoices-dashboard.md](./invoices-dashboard.md) — the same loopback +
  protected-vHost posture for an unauthenticated data dashboard
- [google-sync.md](./google-sync.md) — the other Google-account service on
  evo-x2 (rclone Drive mirror, sops OAuth)
