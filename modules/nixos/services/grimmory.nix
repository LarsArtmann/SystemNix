# Runbook: docs/services/grimmory.md
# Grimmory: self-hosted ebook, comic and audiobook library (github:
# grimmory-tools/grimmory, AGPL-3.0). One JVM serves the Spring Boot
# backend and the Angular frontend; she reads DRM-free books on her iPad
# in the browser reader or downloads an EPUB into Apple Books, on the home
# LAN, also while the ISP link is down.
#
# THIN LAYER over the nixpkgs module services.grimmory (the storbi.nix
# shape): nixpkgs owns the options (including `enable`, never redeclared
# here), the unit, the system user `grimmory`, the StateDirectory
# (/var/lib/grimmory), the MariaDB wiring (database.createLocally enables
# services.mysql and sets the app user's password from the passwordFile
# credential in a root ExecStartPre), the password credential
# (LoadCredential: the value never appears in the unit text) and the
# portable hardening (PrivateUsers, empty CapabilityBoundingSet,
# ProtectSystem=full, SystemCallFilter=@system-service). This file adds
# ONLY the host facts: the port registry, loopback binding, the pool
# directories for books and BookDrop (mount-gated leaf creators), the
# memory ceiling, the background I/O tier, alert routing (onFailure), the
# catalog entry and the registry entry (plain vHost, Gatus checks,
# dashboard tile, backup freshness, system-health monitoring).
#
# AUTH: vHost.layer = "plain" plus Grimmory's own local accounts (admin +
# Kanyu). No Pocket ID OIDC and no oauth2-proxy in v1: OIDC is configured
# in the app UI only (no provider keys in the environment or a config
# file), and forward-auth would sign browser users in twice and break
# OPDS and native readers. FORCE_DISABLE_OIDC=true pins that posture.
#
# SECRET: one, the sops key grimmory_db_password (declared in
# modules/nixos/services/sops.nix, gated on this service). This module
# passes only its path to nixpkgs.
#
# BACKUP: the nightly MariaDB dump is implemented here (plan T06):
# grimmory-backup-dir creates the pool leaf, grimmory-backup (root oneshot)
# dumps via mariadb-dump over the local unix socket — MariaDB's root@localhost
# authenticates by socket peer, so no DB password appears in the unit text —
# gzip + atomic rename, 14-day retention, timer 03:30 with OnBootSec 10min
# pinned by an eval assertion. The offsite Borg paths and the
# scripts/deploy.sh entry for -backup-dir are separate changes.
{ ... }:
{
  flake.nixosModules.grimmory =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.grimmory;
      inherit (import ../../../lib/default.nix lib)
        harden
        mkPoolDirUnit
        serviceDefaults
        serviceOneshotDefaults
        onFailure
        ioTier
        ports
        ;
      domain = config.networking.domain;

      poolRoot = "/mnt/pool/services/grimmory";
      booksDir = "${poolRoot}/books";
      bookdropDir = "${poolRoot}/bookdrop";
      backupDir = "/mnt/pool/backups/grimmory";

      healthPath = "/api/v1/healthcheck";

      # The two pool leaf creators declared below. Their names end in
      # `-dir`, not in a converger suffix (-dirs, -setup, -backup-dir):
      # those must be listed in scripts/deploy.sh (deploy-restart-audit).
      booksDirUnit = "grimmory-books-dir.service";
      bookdropDirUnit = "grimmory-bookdrop-dir.service";
      poolDirUnits = [
        booksDirUnit
        bookdropDirUnit
      ];
    in
    {
      # Platform-truth catalog entry (ADR-008): unconditional. The app
      # exists platform-wide even where a host has it disabled. The
      # catalog OPTION comes from nixosModules.catalog (auto-discovered
      # alongside this module; a host that imports neither fails loudly
      # at eval, the point).
      imports = [
        {
          services.catalog.grimmory = {
            subdomain = "grimmory";
            port = ports.grimmory;
            description = "Self-hosted ebook, comic and audiobook library for Kanyu";
            inherit healthPath;
          };
        }
      ];

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            # Self-pin (miniflux 2026-12-01 stale dump): read the RENDERED
            # timer, so a later edit dropping the boot-settled trigger fails
            # eval instead of silently consuming the next post-outage
            # catch-up.
            assertion = (config.systemd.timers.grimmory-backup.timerConfig.OnBootSec or null) == "10min";
            message = "grimmory-backup.timer: OnBootSec must stay 10min - without it the Persistent catch-up fires at timers.target before the DAS enumerates, and a run lost behind the pool mount's device timeout is never replayed (miniflux 2026-12-01: 26 h stale dump)";
          }
        ];

        services.grimmory = {
          # Loopback only: Caddy proxies grimmory.<domain> to it.
          host = "127.0.0.1";
          port = ports.grimmory;
          stateDir = "/var/lib/grimmory";
          inherit booksDir bookdropDir;

          database = {
            # Local MariaDB on the loopback interface (nixpkgs: the
            # database and its user are created at start).
            createLocally = true;
            name = "grimmory";
            user = "grimmory";
            host = "127.0.0.1";
            port = ports.mysql;
            passwordFile = config.sops.secrets.grimmory_db_password.path;
          };

          # nixpkgs merges its own keys (SERVER_ADDRESS, BOOKLORE_PORT,
          # APP_PATH_CONFIG, APP_BOOKDROP_FOLDER, DATABASE_*) into this
          # attrset with mkDefault.
          environment = {
            # Upstream defaults, pinned: no OpenAPI docs, no OIDC (v1
            # auth is local accounts only; see the header).
            API_DOCS_ENABLED = "false";
            FORCE_DISABLE_OIDC = "true";
          }
          # The JVM reads its time zone from TZ when set (otherwise from
          # /etc/localtime); only a host that declares one gets the entry.
          // (lib.optionalAttrs (config.time.timeZone != null) {
            TZ = config.time.timeZone;
          });
        };

        # MariaDB is new on this host and arrives through this service:
        # the nixpkgs default already binds the loopback address; pinned
        # here so the exposure is stated where the database is enabled.
        services.mysql.settings.mysqld.bind-address = lib.mkIf cfg.database.createLocally "127.0.0.1";

        systemd.services = {
          grimmory = {
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            # The pool leaves must exist before systemd builds the unit's
            # mount namespace: nixpkgs lists booksDir and bookdropDir in
            # ReadWritePaths, and a missing entry aborts the start with
            # 226/NAMESPACE.
            after = poolDirUnits;
            wants = poolDirUnits;
            # A detached pool fails the start as a clean dependency error
            # instead of letting the service write onto the root fs (the
            # mount-gating-audit form for those ReadWritePaths entries).
            unitConfig.RequiresMountsFor = [ "/mnt/pool" ];
            serviceConfig = lib.mkMerge [
              # 2G for ONE JVM (Spring Boot backend + embedded frontend),
              # a plan value and not a measurement: read the unit's RSS
              # after a few library sessions before changing it. The JVM
              # derives its default heap from this cgroup limit (a
              # quarter), so a larger heap needs JAVA_TOOL_OPTIONS in
              # services.grimmory.environment (extraArgs lands after
              # -jar). Passed INTO harden so MemoryHigh follows (80% of
              # 2G, not of harden's 512M default).
              (harden { MemoryMax = "2G"; })
              (serviceDefaults { })
              # Boot-gated (nixpkgs: wantedBy multi-user.target), so the
              # IO tier audit demands a tier: a reader serving books on
              # request.
              ioTier.background
            ];
          };

          # Pool leaf creators: the ONLY sanctioned creators of a
          # directory under the removable /mnt/pool mount (mkPoolDirUnit
          # invariants; never a tmpfiles rule, which would land on the
          # root fs before the mount and shadow the pool copy). Owned by
          # the service user: Grimmory writes into both.
          grimmory-books-dir = lib.mkMerge [
            (mkPoolDirUnit {
              description = "Create the Grimmory books directory on the HDD pool";
              directory = booksDir;
              owner = cfg.user;
              group = cfg.group;
              mode = "0750";
            })
            # mkPoolDirUnit bakes no IO tier; the boot-transaction audit
            # requires one on every multi-user-wanted unit.
            { serviceConfig = ioTier.background; }
          ];

          grimmory-bookdrop-dir = lib.mkMerge [
            (mkPoolDirUnit {
              description = "Create the Grimmory BookDrop directory on the HDD pool";
              directory = bookdropDir;
              owner = cfg.user;
              group = cfg.group;
              mode = "0750";
            })
            { serviceConfig = ioTier.background; }
          ];

          # The nixpkgs MariaDB unit this service enables carries no IO
          # tier, and the boot-transaction audit (io-tier-coverage-audit)
          # requires one on every multi-user-wanted unit. A database reads
          # and writes continuously, so it gets the database tier, not the
          # metadata-only exemption.
          mysql = lib.mkIf cfg.database.createLocally { serviceConfig = ioTier.heavyDB; };

          # Nightly backup of the Grimmory MariaDB database (the app keeps no
          # other durable state besides the pool leaves). Root runs mariadb-dump
          # over the local unix socket — MariaDB's root@localhost authenticates
          # by socket peer, so no DB password appears in the unit text or the
          # store (miniflux pg_dump peer-auth pattern). The dump binary lives in
          # config.services.mysql.package (MariaDB ≥ 10.4 ships bin/
          # mariadb-dump), never the ambient PATH.
          grimmory-backup-dir = lib.mkMerge [
            (mkPoolDirUnit {
              description = "Create Grimmory backup directory on the HDD pool";
              directory = backupDir;
              # Owner omitted → root-owned 0755 (default mode): the dump runs
              # as root and needs no service-user write access to the leaf.
            })
            # mkPoolDirUnit bakes no IO tier; the io-tier-coverage-audit
            # requires one on every multi-user-wanted unit.
            { serviceConfig = ioTier.background; }
          ];

          grimmory-backup = {
            description = "Grimmory MariaDB backup (mariadb-dump gzip)";
            after = [
              "mysql.service"
              "grimmory.service"
              "grimmory-backup-dir.service"
            ];
            wants = [
              "grimmory-backup-dir.service"
              "mysql.service"
            ];
            # Order AFTER the pool mount: a detached DAS fails the run as a
            # clean dependency error instead of 226/NAMESPACE (btrbk doctrine).
            unitConfig.RequiresMountsFor = [ backupDir ];
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                ExecStart = pkgs.writeShellScript "grimmory-backup" ''
                  set -euo pipefail
                  # Atomic temp-then-mv: a killed run can never leave a torn
                  # file at the freshness-checked name. mktemp, not a fixed
                  # $dst.tmp: the textfile-tmp audit forbids fixed tmp names
                  # in shared dirs (a foreign-owned leftover at that exact
                  # name would EACCES every later run; textfile-tmp FAIL,
                  # fixed by the CI-triage session completing this wave).
                  dst="${backupDir}/grimmory-$(date +%Y-%m-%d).sql.gz"
                  tmp=$(mktemp "${backupDir}/.grimmory-dump.XXXXXX")
                  trap '${pkgs.coreutils}/bin/unlink "$tmp" 2>/dev/null || true' EXIT
                  ${config.services.mysql.package}/bin/mariadb-dump \
                    --single-transaction --routines --events --databases grimmory \
                    | ${pkgs.gzip}/bin/gzip -c > "$tmp"
                  chmod 0644 "$tmp"
                  mv -f "$tmp" "$dst"
                  trap - EXIT
                  # 14-day retention (miniflux/cv-backup pattern): full dump
                  # each night.
                  find ${backupDir} -name 'grimmory-*.sql.gz' -mtime +14 -delete
                  echo "grimmory-backup: wrote $dst"
                '';
                ReadWritePaths = [ backupDir ];
              }
              (serviceOneshotDefaults { })
              ioTier.background
            ];
          };
        };

        systemd.timers.grimmory-backup = {
          description = "Nightly Grimmory MariaDB backup";
          wantedBy = [ "timers.target" ];
          after = [ "mnt-pool.mount" ];
          timerConfig = {
            # 03:30 — staggered after the ~02:45 miniflux pg_dump window.
            OnCalendar = "*-*-* 03:30:00";
            RandomizedDelaySec = "10min";
            Persistent = true;
            # Without it the Persistent catch-up fires at timers.target before
            # the DAS enumerates (miniflux 2026-12-01); pinned by the
            # assertion at the top of this config block.
            OnBootSec = "10min";
          };
        };

        # Service-integration registry entry: fans out to the Caddy vHost
        # (plain: the app has its own login), the Gatus checks, the
        # dashboard tile, the backup freshness check and system-health.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          grimmory = {
            enable = true;
            subdomain = "grimmory";
            inherit (cfg) port;
            vHost.layer = "plain";
            checks = [
              {
                name = "Grimmory";
                group = "Media";
                path = healthPath;
                interval = "30s";
                conditions = [
                  "[STATUS] == 200"
                  "[RESPONSE_TIME] < 1000"
                  # The app's own liveness (upstream HealthcheckController:
                  # data.status = "UP", message "Pong", compact JSON). It
                  # does not query MariaDB: a dead database shows as a
                  # broken library in the UI, not as a red check.
                  "[BODY] == pat(*\"status\":\"UP\"*)"
                ];
                alert = "Grimmory does not answer its health probe on the loopback port: grimmory.service is down, crash-looping or still starting. Check: systemctl status grimmory, journalctl -u grimmory -n 50 (a failed start names its cause there: the sops DB password file is missing or empty, MariaDB is unreachable, the pool directories were not created). Runbook: docs/services/grimmory.md";
              }
              {
                name = "Grimmory vHost";
                group = "Media";
                url = "https://grimmory.${domain}${healthPath}";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[RESPONSE_TIME] < 2000"
                  "[BODY] == pat(*\"status\":\"UP\"*)"
                ];
                alert = "Grimmory vHost failed: grimmory.${domain} did not answer 200 with the health body within 2 s. The loopback check (Grimmory) tells whether the app or the serving chain is at fault: Caddy, the dnsblockd-CA certificate, or the DNS name. Runbook: docs/services/grimmory.md";
              }
            ];
            homepage = {
              name = "Grimmory";
              group = "Media";
              description = "Ebook library (Kanyu)";
              # The upstream brand mark (assets/grimmory.svg): the pinned
              # dashboard-icons pack has no Grimmory glyph.
              icon = "grimmory.svg";
              iconFile = ../../../assets/grimmory.svg;
            };
            backup = {
              # The nightly MariaDB dump (grimmory-backup.timer).
              directory = backupDir;
              filePattern = "grimmory-*.sql.gz";
              maxAgeHours = 25;
            };
            monitored = true;
          };
        };
      };
    };
}
