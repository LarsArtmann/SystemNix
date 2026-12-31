# Grimmory (ebook library for Kanyu)

`grimmory.home.lan` — self-hosted ebook, comic and audiobook library on
evo-x2, so Kanyu can read her DRM-free books on her iPad over the home LAN
while the ISP WAN is down. Wraps the nixpkgs-locked `grimmory` package (3.7.0 at the 2026-12-29 deploy) and its
`services.grimmory` NixOS module (`modules/nixos/services/grimmory.nix`):
native systemd units, no container, no WAN exposure. Auth is native Pocket
ID OIDC (a public PKCE client registered through the integration registry)
plus a sops-backed local break-glass admin; the Caddy vHost is plain (no
oauth2-proxy), so the browser reader, OPDS and native clients avoid double
authentication. Pocket ID runs on the same LAN, so SSO still works while the
ISP WAN is down.

## Surface

| Surface        | Value                                                                                                                                                                                                                                 | Notes                                                                                                                                                                                                                                                 |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Subdomain      | `grimmory.home.lan`                                                                                                                                                                                                                   | `platforms/common/dns-local.nix` (`grimmory`); answered by dnsblockd on `192.168.1.150`, failover `192.168.1.151`                                                                                                                                     |
| Port           | `8130`                                                                                                                                                                                                                                | `lib/ports.nix` `grimmory`; app listens on `127.0.0.1:8130` loopback only                                                                                                                                                                             |
| Units          | `grimmory.service` + `mysql.service`, oneshots `grimmory-books-dir` / `grimmory-bookdrop-dir` / `grimmory-backup-dir`, `grimmory-provision.service` + `grimmory-provision.timer`, `grimmory-backup.service` + `grimmory-backup.timer` | the Java app plus its local MariaDB (first DB daemon on this host); pool-dir creators, the idempotent local-admin + Pocket ID provisioner, and the nightly dump                                                                                       |
| Database       | local MariaDB `grimmory`                                                                                                                                                                                                              | `services.grimmory.database.createLocally = true`; `127.0.0.1:3306` (`lib/ports.nix` `mysql`), bind-address pinned to 127.0.0.1 in the module                                                                                                         |
| Secrets        | `grimmory_db_password`, `grimmory_admin_password`                                                                                                                                                                                     | sops file `platforms/nixos/secrets/grimmory.yaml`, declared in `modules/nixos/services/sops.nix`; DB secret restarts `grimmory.service`, admin secret restarts `grimmory-provision.service`                                                           |
| VHost layer    | `plain`                                                                                                                                                                                                                               | Caddy `reverse_proxy 127.0.0.1:8130`; native Pocket ID OIDC on the app login, never protectedVHost (no double-auth)                                                                                                                                   |
| OIDC           | Pocket ID client `grimmory` (public, PKCE)                                                                                                                                                                                            | registry entry `services.integration.grimmory.oidc`; callback `https://grimmory.home.lan/oauth2-callback`; issuer `https://auth.home.lan`; provisioned into Pocket ID by `pocket-id-provision.service`                                                |
| Gatus          | `Grimmory` (loopback, 30s) + `Grimmory vHost` (5m)                                                                                                                                                                                    | both hit `/api/v1/healthcheck`, assert 200 and body `pat(*"status":"UP"*)`; the pair says whether the app or the serving chain is at fault. The healthcheck does not query MariaDB: a dead DB shows as a broken library in the UI, not as a red check |
| Dashboard tile | `Grimmory`                                                                                                                                                                                                                            | group Media, icon `assets/grimmory.svg` (upstream `assets/logo.svg`; the pinned homarr icon pack has no Grimmory mark)                                                                                                                                |
| Monitoring     | `monitored = true`                                                                                                                                                                                                                    | system-health watched units                                                                                                                                                                                                                           |
| Backup         | `/mnt/pool/backups/grimmory` (root-owned 0755)                                                                                                                                                                                        | dump pattern `grimmory-*.sql.gz`, `maxAgeHours = 25`; offsite Borg covers `/mnt/pool/services/grimmory` and `/mnt/pool/backups/grimmory` (`platforms/nixos/system/backup.nix`)                                                                        |
| Storage        | `/var/lib/grimmory`, `/mnt/pool/services/grimmory/books`, `/mnt/pool/services/grimmory/bookdrop`                                                                                                                                      | app state on root fs; books and BookDrop are pool leaves (`mkPoolDirUnit`, owner `grimmory:grimmory` mode 0750, `RequiresMountsFor` `/mnt/pool`)                                                                                                      |

## Storage and database

- Books are user data and live on the mirrored HDD pool, never on the root fs:
  `/mnt/pool/services/grimmory/books` (library) and
  `/mnt/pool/services/grimmory/bookdrop` (drop folder, watched by the app).
  App state (`/var/lib/grimmory`) is small and stays on the root fs. If the
  pool is not mounted the service fails cleanly instead of writing a root-fs
  shadow (`RequiresMountsFor`).
- **Audiblesync archive (`Audible Library`):** `/mnt/pool/services/audible/books`
  (the 72 `.m4b` files, 33G, owned `audible-sync`, world-readable) is
  registered directly as an `AUDIOBOOK`-only, `BOOK_PER_FILE`, `watch=true`
  library. Nothing is copied or moved; the provisioner creates the library if
  missing and maps the local admin (and Kanyu's `defaultLibraryIds`) to both
  `Kanyu Library` and `Audible Library`. The first scan indexed all 72 files
  (2026-12-30). Metadata was then backfilled from
  `/mnt/pool/services/audible/library/library.json`: title, subtitle, authors,
  narrator, categories/genres, publish date, Audible rating/review count,
  ASIN/audibleId, and series where present (4 books), plus the 72 covers from
  `/mnt/pool/services/audible/downloads/<ASIN>_*.jpg` uploaded through the
  audiobook-cover API. All 72 books have at least one author, a narrator and
  a cover/thumbnail (verified 200 `image/jpeg`); the archive files stay
  `audible-sync`-owned and untouched. `Propaganda`'s duplicate file shares
  ASIN `B0741DTNNT`; the three split `The Laws of Human Nature` files use the
  shared Audible entry (`1782835571`) with subtitles `Teil 1/2/3`.
- MariaDB binds `127.0.0.1:3306` (nixpkgs default). Verify after deploy:
  `ss -ltn | grep 3306` must show loopback only. Keep 3306 out of the firewall
  and off `lib/ports.nix` WAN assumptions; it is registered there for the
  port audit alone.
- The DB password is `grimmory_db_password` in
  `platforms/nixos/secrets/grimmory.yaml` (sops). The unit reads it via
  `passwordFile`/`LoadCredential`; it never appears in unit text, store paths
  or this repo. The second key, `grimmory_admin_password`, is the local admin
  break-glass password read only by `grimmory-provision` via
  `LoadCredential`. Never print decrypted values. Key-presence smoke without
  printing:

  ```bash
  sops -d --extract '["grimmory_db_password"]' platforms/nixos/secrets/grimmory.yaml > /dev/null && echo db-key-present
  sops -d --extract '["grimmory_admin_password"]' platforms/nixos/secrets/grimmory.yaml > /dev/null && echo admin-key-present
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

- **Pocket ID SSO (primary):** the module registers the public PKCE client
  `grimmory` through `services.integration.grimmory.oidc`; Pocket ID's
  provisioner creates/updates it with callback
  `https://grimmory.home.lan/oauth2-callback` and launch URL
  `https://grimmory.home.lan`. Grimmory's OIDC provider, enabled flag,
  auto-provisioning details and force-only mode are stored in its
  `app_settings` table (upstream has no provider env keys) and converged by
  `grimmory-provision`. The app's OIDC client needs
  `OIDC_ALLOW_UNSAFE_HOSTS=true` because `auth.home.lan` resolves to the
  private address `192.168.1.150`; the rest of the app's outbound HTTP keeps
  its SSRF filter. Java does not read the NixOS system CA bundle, so the
  unprivileged `ExecStartPre` `grimmory-oidc-truststore` rebuilds
  `/var/lib/grimmory/truststore/cacerts` from the JRE's bundled truststore
  plus the sops `dnsblockd_ca_cert`, which nixpkgs-nix delivers as the
  `dnsblockd-ca` `LoadCredential`; `JAVA_TOOL_OPTIONS` points the JVM at
  it. The keystore holds public certs only; `changeit` is the public default
  truststore password, not a secret. Without this, discovery/JWKS against
  Caddy's dnsblockd-CA-signed certificate fail PKIX.
- **Why a local admin exists:** upstream's setup wizard is local-only
  (`POST /api/v1/setup` creates a LOCAL admin) and OIDC settings can only be
  written by an authenticated admin. `grimmory-provision` closes that gap:
  on first run it creates the local admin `lars`
  (`lars@larsartmann.cloud`) with the sops `grimmory_admin_password`, creates
  the library `Kanyu Library` at `/mnt/pool/services/grimmory/books`, then
  enables Pocket ID OIDC with auto-provisioning and force-only mode. The
  local admin username matches the Pocket ID user `lars`, so the first
  Pocket ID sign-in links to and keeps the admin permissions.
- **Storbi service account:** when `services.storbi.enable` (evo-x2),
  `grimmory-provision` also creates/converges the local library account
  `storbi` (`Storbi inventory service`, `storbi@larsartmann.cloud`) for
  Storbi's optional physical-books import. Grimmory's OIDC force-only mode
  rejects local login for every non-admin account
  (`AuthenticationService.loginUser`), so the account carries `admin: true`
  and every other permission stays false; it is called only over loopback by
  Storbi and is never a browser login. The password lives in
  `platforms/nixos/secrets/storbi.yaml` key `storbi_grimmory_password`
  (declared only when both services are enabled) and reaches the provisioner
  as the `storbi-password` LoadCredential. The provisioner resets the
  password through the admin API when a local login with the sops value
  fails, and converges the account onto `Kanyu Library` and `Audible Library`.
  Verify with `journalctl -u grimmory-provision -n 50 | grep 'storbi service account'`;
  the Storbi side lives in [storbi.md](./storbi.md#grimmory-physical-books-integration).
- **Kanyu's account:** Pocket ID must contain a user for Kanyu (with her
  passkey/iPad registered in Pocket ID). Her first Grimmory sign-in
  auto-provisions the user with download, OPDS and stats permissions on
  `Kanyu Library` and `Audible Library`. Until that Pocket ID user exists,
  Kanyu gets the Pocket ID "user not found" path; add her in Pocket ID, then
  sign in.
- **OPDS and native readers:** Grimmory's OPDS/Komga basic-auth chain
  (`/api/v1/opds/**`, `/api/v2/opds/**`, `/komga/api/**`) uses separate
  `opds_user_v2` credentials, not the OIDC account, and
  `OPDS_SERVER_ENABLED` defaults to `false`. Force-only OIDC does not block
  OPDS; to use an OPDS reader, enable the OPDS server in admin settings and
  create an OPDS user (Settings > OPDS). Kanyu's Pocket ID account alone is
  not an OPDS login; `permissionAccessOpds` on her OIDC user only allows
  OPDS management, not Basic authentication.
- **Setup endpoint is closed:** `/setup` redirects to `/login` once the
  provisioner has created the admin; `/api/v1/setup/status` reports
  `data: true`. Verify both the closed setup and the public OIDC config:

  ```bash
  curl -fsS https://grimmory.home.lan/api/v1/setup/status
  curl -fsS https://grimmory.home.lan/api/v1/public-settings \
    | jq '{oidcEnabled, oidcForceOnlyMode, provider: .oidcProviderDetails.providerName, issuer: .oidcProviderDetails.issuerUri, clientId: .oidcProviderDetails.clientId}'
  curl -fsS https://grimmory.home.lan/api/v1/auth/oidc/state
  ```

- **Break-glass local login:** force-only mode auto-redirects `/login` to
  Pocket ID. If Pocket ID is unavailable or you need the local admin, open
  `https://grimmory.home.lan/login?local=true`, sign in as `lars` with
  `grimmory_admin_password` from sops, then fix Pocket ID. Never put this
  password in a unit, log, repo or chat.
- **No oauth2-proxy:** the vHost stays `plain`; Pocket ID OIDC is native to
  Grimmory. Forward-auth would double-authenticate browser users and break
  OPDS/native clients.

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
- **First-run setup:** `/api/v1/setup` is open on the LAN only until the
  first user exists. `grimmory-provision` bootstraps that admin automatically
  (deploy-time explicit run plus a 2-minute boot timer); verify
  `/api/v1/setup/status` reports `data: true` and
  `systemctl is-active grimmory-provision.service` is `active` after deploy.
  If it failed, read `journalctl -u grimmory-provision` before touching the
  setup endpoint manually.
- **`PrivateUsers`/pool permissions:** the unit runs hardened and the pool
  dirs are `grimmory:grimmory` 0750. If imports or BookDrop fail with
  permission denied, check dir ownership and the unit's `ReadWritePaths`
  before loosening any hardening.
- **MariaDB dump auth is socket-based:** the backup runs as root over the
  unix socket and needs no password. Do not add one to the backup unit.
- **A system unit's PATH carries no `gzip` (2026-12-29, the 18:17 Backup
  Freshness page):** the first deployed backup script piped into a bare
  `gzip`, the timer's catch-up run at 18:02 exited 127 (`gzip: command not
  found`, `journalctl -u grimmory-backup`), no dump existed, and the Gatus
  check `Infrastructure/Backup Freshness: grimmory` failed three times at
  its 5-minute interval and paged at 18:17. The script names every command
  by its store path (`gzip` and `unlink` since `aba1ce77a`, the rest with
  the pin), and an eval assertion of the module (`bareCommands`) fails
  every evo-x2 build on a bare one: read its message for the word to
  replace, never add the tool to a PATH. A new backup unit is started once
  by hand after its first deploy before its freshness check is trusted.
- **Java 25 virtual threads deadlocked the whole app (2026-12-30):**
  `application.yaml` enables `spring.threads.virtual.enabled` and caps Tomcat
  at 10 platform threads. Concurrent post-OIDC-login requests triggered a
  class-loading deadlock behind Spring Boot's nested-JAR
  `UrlNestedJarFile` monitor; the JVM kept listening on 8130 but every
  request hung, so the browser stayed on the endless loading skeleton
  (a pre-restart `SIGQUIT` thread dump showed all carriers waiting on the
  JAR lock). The module now sets `SPRING_THREADS_VIRTUAL_ENABLED=false` and
  `SERVER_TOMCAT_THREADS_MAX=200`; verify with
  `sudo cat /proc/$(systemctl show -p MainPID --value grimmory)/environ | tr '\0' '\n' | grep -E 'SPRING_THREADS|SERVER_TOMCAT'`.
- **Pocket ID profile picture is stored but never rendered:** the OIDC claim
  `picture` reaches `grimmory.users.avatar_url` (row for `lars` holds the
  public `https://auth.home.lan/api/users/.../profile-picture.png`, HTTP 200
  `image/png`), but Grimmory 3.7.0's `BookLoreUser` DTO has no avatar field
  and the frontend renders only letter monograms (`user.username.charAt(0)`).
  This is an upstream UI gap, not a claim, scope or token problem. Tracked in
  the existing feature-request Discussion
  [grimmory-tools#2508](https://github.com/orgs/grimmory-tools/discussions/2508)
  (LarsArtmann commented 2026-12-30; no Issue or PR exists, upstream routes
  feature requests to Discussions).
- **OIDC is DB-configured, not env-configured:** upstream has only
  `FORCE_DISABLE_OIDC` and `OIDC_ALLOW_UNSAFE_HOSTS` in the environment;
  provider name, client ID, issuer URI and claim mapping live in
  `app_settings` and are written by `grimmory-provision` through the admin
  API. `FORCE_DISABLE_OIDC` is not set (default false) and
  `API_DOCS_ENABLED = false`; `OIDC_ALLOW_UNSAFE_HOSTS = true` is required
  for the private-LAN Pocket ID issuer. Editing OIDC in the UI is overwritten
  on the next provisioner run; change the module/provisioner instead.
- **Pocket ID client is public PKCE:** `isPublic = true` and
  `pkceEnabled = true`; there is no Grimmory client secret to rotate, and
  `OIDC_PROVIDER_CLIENT_SECRET` stays empty. The callback path is exactly
  `/oauth2-callback` (upstream origin checks reject any other path).
- **Gatus `pat()` is a GLOB, not a regex:** `[BODY] == pat(*"status":"UP"*)`
  is shell-glob syntax; regex quantifiers silently never match.
- **No secret in the repo:** the DB and admin passwords live only in the
  sops file. `systemctl cat grimmory` and `systemctl cat grimmory-provision`
  show credential paths, never values. The JVM's `JAVA_TOOL_OPTIONS` carries
  the public `-Djavax.net.ssl.trustStorePassword=changeit` property, not a
  credential.
- **`MemoryMax = 2G` is a plan value, not a measurement:** the JVM derives its
  default heap from the cgroup limit (a quarter of it). Read the unit's RSS
  after a few library sessions before changing it; a larger heap needs
  `JAVA_TOOL_OPTIONS` in `services.grimmory.environment`.
- **The backup timer fires at once when a deploy restarts it:** `OnBootSec`
  is long past on a running box, so every deploy that changes the unit runs
  one extra dump (18:02 and 18:35 on 2026-12-29). One run per start, the
  same file name for the day, nothing to clean up.

## Home Assistant

Home Assistant reads the library through the custom component `grimmory`
(github:Martreides/ha-grimmory, pinned in `pkgs/home-assistant-grimmory.nix`
at v1.1.0, GPL-3.0-only). `modules/nixos/services/home-assistant.nix`
installs it into `customComponents` while `services.grimmory.enable` is on and
an eval assertion fails if the package drops out; the config gate loads its
config flow (`grimmory` in `configCheck/result.json`).

The integration has no YAML configuration. Its config flow sends an OIDC user
through Pocket ID; the deployment's Home Assistant uses the local admin
account of `grimmory_admin_password` directly, so a root `ExecStartPre` step
(`home-assistant-grimmory-entry.py`, option
`services.home-assistant.grimmoryEntryScript`) seeds the config entry into
`.storage/core.config_entries` before Home Assistant starts. It logs in at
`http://127.0.0.1:8130/api/v1/auth/login` (the local admin may log in even
with OIDC force-only) and adds a version 2 entry titled `Grimmory`: host
loopback, username `lars`, the access and refresh tokens, `library_id: null`
(All libraries), `progress_source: grimmory`, `unique_id` the host. An entry
that exists is left untouched (Home Assistant rotates its refresh token); an
unreachable or refusing Grimmory, a missing or placeholder secret leaves the
store unchanged and Home Assistant starts without the entry; a config-entry
store Home Assistant cannot read fails the step. Nothing prints the password
or a token. The integration's own OIDC callback is not used (and `get_url`
would hand it the clip listener's `http://192.168.1.150:8120` address while
`announcements` is on).

Entities on the `Grimmory` device: `sensor.grimmory_book_count` (all
libraries), `_read_book_count`, `_reading_book_count`,
`_bookdrop_files_pending_review`, `_last_read_book`, binary sensor
`_kobo_sync_enabled`, buttons `_refresh_libraries` and
`_rescan_bookdrop_folder`, an update entity, the `Last read book` child
device (read status, progress, last read, cover) and one child device per
tracked book added under Configure > Add a book. The integration's own
config flow is also in the UI; the live entry is seeded by Nix, not clicked.

```bash
nix build .#checks.x86_64-linux.home-assistant-grimmory-selftest
systemctl show -p ExecStartPre --value home-assistant | grep home-assistant-grimmory-entry.py
sudo python3 - <<'PY'
import json
entries = json.load(open('/var/lib/hass/.storage/core.config_entries'))['data']['entries']
print([(e['domain'], e['title'], e['version'], e['data'].get('progress_source'), e['data'].get('library_id')) for e in entries if e['domain'] == 'grimmory'])
PY
# after Home Assistant is up: Developer Tools > States, filter `grimmory`
```

## Verification

```bash
systemctl is-active mysql.service grimmory.service                 # active / active
systemctl is-active grimmory-provision.service grimmory-provision.timer  # active / active
curl -fsS http://127.0.0.1:8130/api/v1/healthcheck                 # 200, "status":"UP"
curl -fsS https://grimmory.home.lan/api/v1/healthcheck             # 200, same body
curl -sS -o /dev/null -w '%{http_code}\n' https://grimmory.home.lan/login   # 200
curl -fsS https://grimmory.home.lan/api/v1/setup/status            # data:true
curl -fsS https://grimmory.home.lan/api/v1/public-settings | jq '{oidcEnabled, oidcForceOnlyMode, provider: .oidcProviderDetails.providerName}'
curl -fsS https://grimmory.home.lan/api/v1/auth/oidc/state          # {"state":"..."}
systemctl cat grimmory | grep -E 'db-password|admin-password'        # credential paths only
sudo mysql --batch --skip-column-names -e 'SELECT COUNT(*) FROM grimmory.book WHERE library_id=2'  # 72 audiobooks
sudo mysql --batch --skip-column-names -e 'SELECT user_id,library_id FROM grimmory.user_library_mapping ORDER BY library_id'  # admin mapped to 1 and 2
systemctl cat grimmory-provision | grep -E 'admin-password'          # credential path only
ls -l /var/lib/grimmory/truststore/cacerts                           # JRE truststore + dnsblockd CA
grep -c 'OIDC_ALLOW_UNSAFE_HOSTS' <(systemctl cat grimmory)          # 1
dig @192.168.1.150 grimmory.home.lan +short                        # 192.168.1.150
openssl s_client -connect 192.168.1.150:443 -servername grimmory.home.lan </dev/null 2>/dev/null \
  | openssl x509 -noout -ext subjectAltName                        # includes DNS:*.home.lan
ss -ltn | grep -E ':(8130|3306)'                                   # loopback only
systemctl cat grimmory | grep -i password                          # credential path only, no value
nix eval .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath   # eval passes
nix build .#checks.x86_64-linux.grimmory                           # eval test green
grep 'backup="grimmory"' /var/lib/prometheus-node-exporter/textfile_collectors/backups.prom   # backup_healthy{backup="grimmory"} 1
```

Plus the backup and restore commands above, the Gatus endpoint state, and the
dashboard tile showing the Grimmory logo (not a monogram). The `grep` line is
the row the Gatus check `Infrastructure/Backup Freshness: grimmory` is
evaluated on (every 5 min, an alert after three failures), read without a
token: the Gatus API itself answers 401.

## Rollback

Set `grimmory.enable = false;` in `platforms/nixos/system/configuration.nix`
and `nix run .#deploy` (never a raw `nixos-rebuild`). The deploy preserves
`/var/lib/grimmory`, `/var/lib/mysql`, `/mnt/pool/services/grimmory` and
`/mnt/pool/backups/grimmory`. Never delete the books or DB state during a
rollback; re-enabling brings the library back as it was.

## Future (optional)

- **Kanyu's Pocket ID user and passkey:** create Kanyu's Pocket ID user and
  register her passkey on the iPad, then confirm her first Grimmory sign-in
  auto-provisions the account into `Kanyu Library`.
- **Seed books:** drop DRM-free EPUB/PDF/CBZ files into
  `/mnt/pool/services/grimmory/books` or
  `/mnt/pool/services/grimmory/bookdrop`, then rescan or let BookDrop import.
  Audiblesync books are already indexed and metadata-enriched in
  `Audible Library`; new Audiblesync files scanned later need a metadata rerun
  against `library.json` and the download covers.
- **iPad device registry:** add the iPad (MAC from the live lease/ARP) to
  `platforms/common/dns-blocker-devices.nix` for attribution and pause.
