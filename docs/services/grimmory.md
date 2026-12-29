# Grimmory (ebook library for Kanyu)

`grimmory.home.lan` — self-hosted ebook, comic and audiobook library on
evo-x2, so Kanyu can read her DRM-free books on her iPad over the home LAN
while the ISP WAN is down. Wraps the nixpkgs-locked `grimmory` 3.6.0 package and its
`services.grimmory` NixOS module (`modules/nixos/services/grimmory.nix`):
native systemd units, no container, no WAN exposure. Auth is Grimmory's own
local accounts; the Caddy vHost is plain (no oauth2-proxy, no Pocket ID OIDC
in v1) so the browser reader, OPDS and native clients work offline without
double authentication.

## Surface

| Surface        | Value                                                                                              | Notes                                                                                                                                             |
| -------------- | -------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| Subdomain      | `grimmory.home.lan`                                                                                 | `platforms/common/dns-local.nix` (`grimmory`); answered by dnsblockd on `192.168.1.150`, failover `192.168.1.151`                                 |
| Port           | `8130`                                                                                              | `lib/ports.nix` `grimmory`; app listens on `127.0.0.1:8130` loopback only                                                                          |
| Units          | `grimmory.service` + `mysql.service`, oneshots `grimmory-books-dir` / `grimmory-bookdrop-dir` / `grimmory-backup-dir`, `grimmory-backup.service` + `grimmory-backup.timer` | the Java app plus its local MariaDB (first DB daemon on this host); three mount-gated pool-dir creators and the nightly dump                    |
| Database       | local MariaDB `grimmory`                                                                            | `services.grimmory.database.createLocally = true`; `127.0.0.1:3306` (`lib/ports.nix` `mysql`), bind-address pinned to 127.0.0.1 in the module     |
| Secret         | `grimmory_db_password`                                                                              | sops file `platforms/nixos/secrets/grimmory.yaml`, declared in `modules/nixos/services/sops.nix` with `restartUnits = [ "grimmory.service" ]`     |
| VHost layer    | `plain`                                                                                             | Caddy `reverse_proxy 127.0.0.1:8130`; never protectedVHost, local app accounts are the auth                                                        |
| Gatus          | `Grimmory` (loopback, 30s) + `Grimmory vHost` (5m)                                                  | both hit `/api/v1/healthcheck`, assert 200 and body `pat(*"status":"UP"*)`; the pair says whether the app or the serving chain is at fault. The healthcheck does not query MariaDB: a dead DB shows as a broken library in the UI, not as a red check |
| Dashboard tile | `Grimmory`                                                                                          | group Media, icon `assets/grimmory.svg` (upstream `assets/logo.svg`; the pinned homarr icon pack has no Grimmory mark)                             |
| Monitoring     | `monitored = true`                                                                                  | system-health watched units                                                                                                                        |
| Backup         | `/mnt/pool/backups/grimmory` (root-owned 0755)                                                      | dump pattern `grimmory-*.sql.gz`, `maxAgeHours = 25`; offsite Borg covers `/mnt/pool/services/grimmory` and `/mnt/pool/backups/grimmory` (`platforms/nixos/system/backup.nix`) |
| Storage        | `/var/lib/grimmory`, `/mnt/pool/services/grimmory/books`, `/mnt/pool/services/grimmory/bookdrop`    | app state on root fs; books and BookDrop are pool leaves (`mkPoolDirUnit`, owner `grimmory:grimmory` mode 0750, `RequiresMountsFor` `/mnt/pool`)   |

## Storage and database

- Books are user data and live on the mirrored HDD pool, never on the root fs:
  `/mnt/pool/services/grimmory/books` (library) and
  `/mnt/pool/services/grimmory/bookdrop` (drop folder, watched by the app).
  App state (`/var/lib/grimmory`) is small and stays on the root fs. If the
  pool is not mounted the service fails cleanly instead of writing a root-fs
  shadow (`RequiresMountsFor`).
- MariaDB binds `127.0.0.1:3306` (nixpkgs default). Verify after deploy:
  `ss -ltn | grep 3306` must show loopback only. Keep 3306 out of the firewall
  and off `lib/ports.nix` WAN assumptions; it is registered there for the
  port audit alone.
- The DB password is `grimmory_db_password` in
  `platforms/nixos/secrets/grimmory.yaml` (sops). The unit reads it via
  `passwordFile`/`LoadCredential`; it never appears in unit text, store paths
  or this repo. Never print decrypted values. Key-presence smoke without
  printing:

  ```bash
  sops -d --extract '["grimmory_db_password"]' platforms/nixos/secrets/grimmory.yaml > /dev/null && echo key-present
  ```

- **Backup** (`grimmory-backup.service` + `grimmory-backup.timer`, implemented
  in `modules/nixos/services/grimmory.nix`): a root oneshot ordered after
  `mysql.service`, `grimmory.service` and `grimmory-backup-dir.service`, with
  `RequiresMountsFor` on the backup dir. It runs
  `mariadb-dump --single-transaction --routines --events --databases grimmory`
  (binary from `config.services.mysql.package`, never ambient PATH) through
  gzip to `grimmory-YYYY-MM-DD.sql.gz`: atomic tmp rename, mode 0644, 14 day
  retention. The backup dir leaf is root-owned 0755: the dump needs no
  service-user write access. Timer: nightly 03:30 (staggered after the ~02:45
  miniflux dump), `RandomizedDelaySec = 10min`, `Persistent = true`,
  `OnBootSec = 10min` (the miniflux 2026-12-01 lesson, pinned by an eval
  assertion on the rendered timer). `scripts/deploy.sh` restarts
  `grimmory-backup-dir` in its provisioner loop, and the integration
  backup-freshness check alerts past 25h stale.
- Dump auth is MariaDB root over the unix socket; the unit needs no password.
  `mariadb-dump` resolves from `config.services.mysql.package`, not ambient
  PATH.
- Manual run + validity:

  ```bash
  sudo systemctl start grimmory-backup.service
  ls -l /mnt/pool/backups/grimmory
  gzip -t /mnt/pool/backups/grimmory/grimmory-$(date +%Y-%m-%d).sql.gz
  ```

- **Restore drill** (into a scratch database, never touching the live DB):

  ```bash
  sudo mariadb -e 'CREATE DATABASE IF NOT EXISTS grimmory_restore'
  zcat /mnt/pool/backups/grimmory/grimmory-YYYY-MM-DD.sql.gz \
    | sed 's/`grimmory`/`grimmory_restore`/g' | sudo mariadb
  sudo mariadb -e 'SHOW TABLES IN grimmory_restore'
  sudo mariadb -e 'DROP DATABASE grimmory_restore'
  ```

## Auth and iPad access

- **Accounts:** local Grimmory accounts only (one admin, one user for Kanyu).
  No Pocket ID OIDC and no oauth2-proxy in v1.
- **First run:** the setup wizard at `/api/v1/setup` is open only until the
  first user exists; `GET /api/v1/setup/status` reports whether setup is
  complete. Complete the wizard immediately after deploy (admin password into
  the password manager, never the repo or a log), create the Kanyu user, then
  verify the setup endpoint is closed:

  ```bash
  curl -fsS https://grimmory.home.lan/api/v1/setup/status   # setup completed
  ```

- **iPad DNS:** router DHCP DNS is firmware-inert (trap 3 in
  [router.md](./router.md)), so the iPad needs manual DNS on the home SSID
  only: Settings > Wi-Fi > (home network) > Configure DNS > Manual >
  `192.168.1.150` and `192.168.1.151`. Other Wi-Fi networks stay Automatic.
  dnsblockd answers the `*.home.lan` zone without WAN.
- **TLS trust:** export the dnsblockd CA from sops, AirDrop it to the iPad,
  install the profile, then enable full trust (Settings > General > About >
  Certificate Trust Settings). The vHost cert carries a `*.home.lan` SAN from
  the dnsblockd CA.

  ```bash
  sops -d --extract '["dnsblockd_ca_cert"]' platforms/nixos/secrets/dnsblockd-certs.yaml > /tmp/dnsblockd-ca.crt
  ```

  (Decrypting needs the host age key, see the go-live command in
  [miniflux.md](./miniflux.md). If the plain `.crt` does not install, wrap the
  CA in a `.mobileconfig` root payload via AirDrop.)
- **Reading flow:** Safari web reader at `https://grimmory.home.lan` on the
  LAN. For offline reading anywhere: download the EPUB in Grimmory > Share >
  Open in Books; the copy lives in Apple Books and opens with Wi-Fi off. An
  OPDS reader app is optional (Apple Books does not speak OPDS).
- **DRM boundary:** Apple Books FairPlay purchases cannot be imported into
  Grimmory and must not be stripped. Download them inside the Apple Books app
  for offline reading separately. Grimmory serves DRM-free EPUB, PDF, MOBI,
  AZW, FB2, CBZ, CBR, M4B, M4A, MP3 and OPUS files only.
- **Metadata:** cover and metadata lookups need WAN; they fail gracefully
  offline while the existing library, covers and reader stay LAN-local.

## Traps

- **Port 6060 is occupied live** by a Go pprof listener and `6061` is
  crowdsec-metrics. Grimmory uses `8130`; never move it to 6060 to "fix" a
  conflict.
- **First-run setup stays open on the LAN** until the first admin exists.
  Provision immediately after deploy and verify `/api/v1/setup/status` says
  completed before leaving the host.
- **`PrivateUsers`/pool permissions:** the unit runs hardened and the pool
  dirs are `grimmory:grimmory` 0750. If imports or BookDrop fail with
  permission denied, check dir ownership and the unit's `ReadWritePaths`
  before loosening any hardening.
- **MariaDB dump auth is socket-based:** the backup runs as root over the
  unix socket and needs no password. Do not add one to the backup unit.
- **No OIDC env:** upstream configures OIDC in its UI only (provider name,
  client ID, issuer URI, JWKS URL); there are no provider env keys. v1 pins
  `FORCE_DISABLE_OIDC = true` and `API_DOCS_ENABLED = false`; flipping OIDC on
  later is the stretch task and keeps the local admin as break-glass.
- **Gatus `pat()` is a GLOB, not a regex:** `[BODY] == pat(*"status":"UP"*)`
  is shell-glob syntax; regex quantifiers silently never match.
- **No secret in the repo:** the DB password lives only in the sops file.
  `systemctl cat grimmory` shows a credential path, never a value.
- **`MemoryMax = 2G` is a plan value, not a measurement:** the JVM derives its
  default heap from the cgroup limit (a quarter of it). Read the unit's RSS
  after a few library sessions before changing it; a larger heap needs
  `JAVA_TOOL_OPTIONS` in `services.grimmory.environment`.

## Verification

```bash
systemctl is-active mysql.service grimmory.service                 # active / active
curl -fsS http://127.0.0.1:8130/api/v1/healthcheck                 # 200, "status":"UP"
curl -fsS https://grimmory.home.lan/api/v1/healthcheck             # 200, same body
curl -sS -o /dev/null -w '%{http_code}\n' https://grimmory.home.lan/login   # 200
curl -fsS https://grimmory.home.lan/api/v1/setup/status            # setup completed
dig @192.168.1.150 grimmory.home.lan +short                        # 192.168.1.150
openssl s_client -connect 192.168.1.150:443 -servername grimmory.home.lan </dev/null 2>/dev/null \
  | openssl x509 -noout -ext subjectAltName                        # includes DNS:*.home.lan
ss -ltn | grep -E ':(8130|3306)'                                   # loopback only
systemctl cat grimmory | grep -i password                          # credential path only, no value
nix eval .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath   # eval passes
nix build .#checks.x86_64-linux.grimmory                           # eval test green
```

Plus the backup and restore commands above, the Gatus endpoint state, and the
dashboard tile showing the Grimmory logo (not a monogram).

## Rollback

Set `grimmory.enable = false;` in `platforms/nixos/system/configuration.nix`
and `nix run .#deploy` (never a raw `nixos-rebuild`). The deploy preserves
`/var/lib/grimmory`, `/var/lib/mysql`, `/mnt/pool/services/grimmory` and
`/mnt/pool/backups/grimmory`. Never delete the books or DB state during a
rollback; re-enabling brings the library back as it was.

## Future (optional)

- **Pocket ID OIDC stretch:** create the client (callback
  `https://grimmory.home.lan/oauth2-callback`, verify the exact path in the
  upstream code/UI), configure the provider in Grimmory's UI, flip
  `FORCE_DISABLE_OIDC`, keep the local admin as break-glass.
- **iPad device registry:** add the iPad (MAC from the live lease/ARP) to
  `platforms/common/dns-blocker-devices.nix` for attribution and pause.
