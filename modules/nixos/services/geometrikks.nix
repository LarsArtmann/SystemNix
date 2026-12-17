# Runbook: docs/services/geometrikks.md
# GeoMetrikks — native Nix service (Docker→Nix migration, 2026-09-29).
# Access-log geo analytics (github:GilbN/geometrikks) built from source via
# pkgs/geometrikks.nix (uv2nix venv + bun frontend), served by a native
# systemd unit, DB on the host's shared PostgreSQL cluster (TimescaleDB +
# PostGIS), SSO via native Pocket ID OIDC (Layer 1 plain vHost).
# Plan + rationale: docs/planning/archived/2026-09-29_21-41_GEOMETRIKKS-NATIVE-NIX-MIGRATION.md
{ inputs, ... }: {
  flake.nixosModules.geometrikks =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      libHelpers = import ../../../lib/default.nix lib;
      inherit (libHelpers)
        harden
        ioTier
        mkPoolDirUnit
        serviceDefaults
        serviceOneshotDefaults
        onFailure
        serviceTypes
        ports
        ;

      cfg = config.services.geometrikks;
      secretsDir = ./../../../platforms/nixos/secrets;
      domain = config.networking.domain;

      pkg = import ../../../pkgs/geometrikks.nix {
        inherit pkgs lib;
        inherit (inputs) uv2nix pyproject-nix pyproject-build-systems;
      };

      stateDir = "/var/lib/geometrikks";
      oidcEnvFile = "/var/lib/geometrikks-oidc/oidc.env";
      oidcSubsFile = "/var/lib/geometrikks-oidc/allowed-subs";
      poolBackupDir = "/mnt/pool/backups/geometrikks";

      # Caddy vhost sinks (host paths now — no container mount mapping
      # anymore). The nixpkgs caddy module writes each vhost to
      # access-<host>.log (file output => Caddy's default encoder is JSON
      # per caddyserver.com/docs/caddyfile/directives/log). The GLOBAL
      # access.log was dropped 2026-10-25 (M9 of the caddy edge plan):
      # caddy runtime logs now flow to the journal (output stdout +
      # journald encoder) and reach SigNoz through the journald receiver
      # as service "caddy" — tailing them here only produced
      # access_log_debug malformed rows (2026-10-14 live: 1,113 of 1,113
      # debug rows were Caddy restart banners). Per-vHost files carry the
      # full traffic picture for every host.
      # Filenames replicate vhost-options.nix's own derivation: "/" and
      # " " -> "_". Derived from config.services.caddy.virtualHosts at
      # eval time, so new services are tracked automatically.
      caddyLogPaths = map (
        host:
        "/var/log/caddy/access-${
          lib.replaceStrings
            [
              "/"
              " "
            ]
            [
              "_"
              "_"
            ]
            host
        }.log"
      ) (builtins.attrNames config.services.caddy.virtualHosts);

      # Multi-source ingestion (upstream "shipped files" shape, verified
      # against pinned v0.19.0 + tag README 2026-10-16):
      # LOGPARSER_LOG_PATHS / _LOG_FORMATS / _HOST_NAME each accept a JSON
      # list positional to the paths; a host name per file is what keeps
      # remote sources apart in the UI hostname filter and on the map
      # (per-site home beacons). Plan:
      # docs/planning/2026-10-16_02-38_pbx-traffic-into-geometrikks.md
      logPaths = builtins.toJSON (caddyLogPaths ++ map (f: f.path) cfg.extraLogFiles);
      logFormats = builtins.toJSON (
        map (_: "caddy-json") caddyLogPaths ++ map (f: f.format) cfg.extraLogFiles
      );
      logHostNames = builtins.toJSON (
        map (_: "evo-x2") caddyLogPaths ++ map (f: f.hostName) cfg.extraLogFiles
      );

      # Stamp-gated copy of the store-shipped runtime assets into the
      # writable state dir: the app writes .litestar.json next to public/
      # and alembic resolves migrations/ relative to CWD (Dockerfile layout).
      assetsPreStart = pkgs.writeShellScript "geometrikks-assets" ''
        set -euo pipefail
        if [ "$(cat ${stateDir}/.assets-stamp 2>/dev/null || true)" != "${pkg}" ]; then
          # Heal perms BEFORE rm: cp -r from the store preserves its 444/555
          # modes, and unlinking from a 555 dir EPERMs even as the owner —
          # the 2026-10-03 15:35 activation failure. chmod needs ownership,
          # not write permission, so the owner can always reopen its own
          # tree. 2>/dev/null || true: paths may not exist on a first run;
          # a real chmod failure still surfaces via the rm below.
          chmod -R u+w ${stateDir}/public ${stateDir}/migrations ${stateDir}/alembic.ini 2>/dev/null || true
          rm -rf ${stateDir}/public ${stateDir}/migrations
          # alembic.ini must be removed too: a stale copy is mode 444 (cp
          # reuses the store file's perms) and cp's O_TRUNC on it EPERMs as
          # the service user — the 2026-10-03 activation failure.
          rm -f ${stateDir}/alembic.ini
          cp -r ${pkg}/share/geometrikks/public ${stateDir}/public
          cp -r ${pkg}/share/geometrikks/migrations ${stateDir}/migrations
          cp ${pkg}/share/geometrikks/alembic.ini ${stateDir}/alembic.ini
          chmod -R u+w ${stateDir}/public ${stateDir}/migrations ${stateDir}/alembic.ini
          echo "${pkg}" > ${stateDir}/.assets-stamp
        fi
        mkdir -p ${stateDir}/logs ${stateDir}/geoip
      '';

      # Resolve Pocket ID user ids (= OIDC `sub`) for the allow list. WHY:
      # upstream matches an allow-list entry against the subject id ALWAYS
      # but against an email ONLY when the provider marks it verified
      # (email_verified strict boolean — a string "true" does not count).
      # Pocket ID's email_verified is a PER-USER column defaulting to FALSE
      # (migration 20260109090200, set only by its SMTP verification flow or
      # an admin toggle), so an email-only allow list rejects EVERY login
      # (live 2026-09-30: reason=not_allowed with the email claim present).
      # Auto-allowing every ENABLED Pocket ID user by subject id fixes SSO
      # without touching IdP state and converges when users are
      # added/removed/renamed (next bridge run — boot + deploy.sh).
      subResolver = pkgs.writeShellScript "geometrikks-oidc-subs" ''
        set -euo pipefail
        db="''${GEOMETRIKKS_OIDC_DB:-${config.services.pocket-id.dataDir}/data/pocket-id.db}"
        subs_file="''${GEOMETRIKKS_OIDC_SUBS_FILE:-${oidcSubsFile}}"
        sqlite3="${pkgs.sqlite}/bin/sqlite3"
        mktemp="${pkgs.coreutils}/bin/mktemp"
        chmod="${pkgs.coreutils}/bin/chmod"
        mv="${pkgs.coreutils}/bin/mv"
        rm="${pkgs.coreutils}/bin/rm"
        out_tmp="$("$mktemp" "$subs_file.XXXXXX")"
        trap '"$rm" -f "$out_tmp"' EXIT

        if [ ! -f "$db" ]; then
          echo "geometrikks-oidc-subs: Pocket ID SQLite DB not found at $db — is Pocket ID initialized?" >&2
          exit 1
        fi

        subs=""
        rc=0
        for _ in 1 2 3 4 5; do
          if subs="$("$sqlite3" -readonly "$db" "SELECT id FROM users WHERE disabled = 0;")"; then
            break
          fi
          rc=$?
          subs=""
          sleep 2
        done
        if [ "$rc" -ne 0 ]; then
          echo "geometrikks-oidc-subs: Pocket ID users query failed after retries (rc=$rc) — locked DB or schema drift?" >&2
          exit 1
        fi
        if [ -z "$subs" ]; then
          echo "geometrikks-oidc-subs: no enabled Pocket ID users found — refusing to write an empty allow list" >&2
          exit 1
        fi

        bad="$(printf '%s' "$subs" | grep -cvE '^[A-Za-z0-9-]*$' || true)"
        if [ "$bad" -ne 0 ]; then
          echo "geometrikks-oidc-subs: resolved user id(s) have unexpected characters — refusing" >&2
          exit 1
        fi

        umask 077
        printf '%s\n' "$subs" > "$out_tmp"
        "$chmod" 0444 "$out_tmp"
        "$mv" "$out_tmp" "$subs_file"
        count="$(printf '%s\n' "$subs" | grep -c . || true)"
        echo "geometrikks-oidc-subs: allowed $count enabled Pocket ID user(s) by subject id -> $subs_file"
      '';

      # OIDC secret bridge: the Pocket ID provisioner owns the client
      # secret (dynamic, regenerated on client recreation — never in
      # sops). systemd reads the 0750 pocket-id-owned secret file as PID
      # 1 via LoadCredential; the bridge writes ALL OIDC vars together
      # (all-present-or-all-absent, the browser-history Validate()
      # crash-loop lesson). The allow list = configured emails + the
      # subject ids the +ExecStartPre resolver staged (see subResolver).
      oidcBridge = pkgs.writeShellScript "geometrikks-oidc-env" ''
        set -euo pipefail
        secret="$(cat "$CREDENTIALS_DIRECTORY/pocket-id-secret")"
        case "$secret" in
          *[!A-Za-z0-9+/_=-]*)
            echo "geometrikks-oidc-env: Pocket ID client secret has unexpected characters — refusing to write env file" >&2
            exit 1
            ;;
        esac
        allowed="${lib.concatStringsSep "," cfg.oidc.allowedUsers}"
        if [ -f "${oidcSubsFile}" ]; then
          while IFS= read -r sub; do
            [ -z "$sub" ] && continue
            case "$sub" in
              *[!A-Za-z0-9-]*)
                echo "geometrikks-oidc-env: staged subject id has unexpected characters — refusing: $sub" >&2
                exit 1
                ;;
            esac
            allowed="$allowed,$sub"
          done < "${oidcSubsFile}"
        else
          echo "geometrikks-oidc-env: no staged subject ids at ${oidcSubsFile} — allow list is email-only" >&2
        fi
        umask 077
        {
          echo "OIDC_ISSUER=https://auth.${domain}"
          echo "OIDC_CLIENT_ID=geometrikks"
          echo "OIDC_CLIENT_SECRET=$secret"
          echo "OIDC_REDIRECT_URI=https://geo.${domain}/api/v1/auth/oidc/callback"
          echo "OIDC_ALLOWED_USERS=$allowed"
          echo "OIDC_PROVIDER_NAME=Pocket ID"
        } > ${oidcEnvFile}.tmp
        mv ${oidcEnvFile}.tmp ${oidcEnvFile}
        echo "geometrikks-oidc-env: wrote ${oidcEnvFile}"
      '';

      # DB provisioning on the shared cluster (User=postgres, peer auth):
      # role password from the sops-rendered env (systemd injects it as
      # PID 1 — the postgres user never reads the 0400 root file), plus
      # the superuser-only extension installs and per-DB GUC tuning.
      # Charset-guarded inline literal (psql 17 does NOT interpolate :var
      # inside -c — the miniflux-oidc-setup lesson).
      dbProvision = pkgs.writeShellScript "geometrikks-db-provision" ''
        set -euo pipefail
        # Function, NOT a "psql -v ..." variable: a quoted variable expands
        # to ONE word (spaces included) and exec fails with 127 "No such file
        # or directory" (the 2026-09-29 live failure — quotes parse at
        # definition time only in functions).
        psql() {
          "${config.services.postgresql.package}/bin/psql" -v ON_ERROR_STOP=1 "$@"
        }

        # Bounded wait for the cluster + ensure-* machinery (nixpkgs runs
        # ensureDatabases/ensureUsers in postgresql.service postStart).
        for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
          if psql -d postgres -tAc "SELECT 1 FROM pg_roles WHERE rolname='geometrikks';" | grep -q 1; then
            break
          fi
          sleep 2
        done

        pw="''${DB_PASSWORD:-}"
        case "$pw" in
          *[!A-Za-z0-9+/_=-]*)
            echo "geometrikks-db-provision: DB_PASSWORD has unexpected characters — refusing" >&2
            exit 1
            ;;
        esac
        if [ -z "$pw" ]; then
          echo "geometrikks-db-provision: DB_PASSWORD empty" >&2
          exit 1
        fi

        psql -d postgres -c "ALTER ROLE geometrikks WITH LOGIN PASSWORD '$pw';"
        # All three extensions are superuser-only to create; the app's
        # startup migration runs CREATE EXTENSION IF NOT EXISTS for
        # postgis and timescaledb_toolkit itself and server/timescale.py
        # applies the TimescaleDB objects — all find the extensions
        # already present. timescaledb_toolkit is REQUIRED, not optional:
        # the app's startup migration dies on it and takes the worker
        # (and the unit) down (live 2026-09-30 04:43 — the old
        # timescaledb-ha Docker image bundled it; nixpkgs plugins do not).
        # Tolerant pre-pass: migrate an EXISTING timescaledb catalog to the
        # version the current postgresql plugin set ships. nixpkgs bumps
        # otherwise strand the catalog pointing at a $libdir that no longer
        # exists — `CREATE EXTENSION IF NOT EXISTS` then dies on
        # "could not access file \"$libdir/timescaledb-2.30.1\"" (the
        # 2026-10-03 activation failure, timescaledb 2.30.1 -> 2.30.2).
        # `|| true` covers first bootstrap, where no extension exists yet
        # and the CREATEs below are what matter. The collation refreshes
        # silence the glibc 2.42 -> 2.44 version-mismatch warnings.
        psql -d geometrikks -c "ALTER EXTENSION timescaledb UPDATE;" || true
        psql -d geometrikks -c "ALTER EXTENSION timescaledb_toolkit UPDATE;" || true
        psql -d geometrikks \
          -c "CREATE EXTENSION IF NOT EXISTS timescaledb;" \
          -c "CREATE EXTENSION IF NOT EXISTS timescaledb_toolkit;" \
          -c "CREATE EXTENSION IF NOT EXISTS postgis;" \
          -c "ALTER DATABASE geometrikks SET max_parallel_workers = '8';" \
          -c "ALTER DATABASE geometrikks REFRESH COLLATION VERSION;" \
          -c "ALTER DATABASE postgres REFRESH COLLATION VERSION;"
        echo "geometrikks-db-provision: role password set, extensions ensured, per-DB tuning applied"
      '';

      dbBackup = pkgs.writeShellScript "geometrikks-db-backup" ''
        set -euo pipefail
        ${config.services.postgresql.package}/bin/pg_dump -d geometrikks \
          > ${poolBackupDir}/$(date +%Y%m%d_%H%M%S).sql
        find ${poolBackupDir} -name "*.sql" -mtime +14 -delete
        echo "geometrikks-db-backup: dump landed in ${poolBackupDir}"
      '';

      # Offset-delta ssh pulls of remote access logs (cfg.logPulls).
      # Per-pull user (default root): auth rides THAT user's default ssh
      # identity resolution. The pbx pull runs as the primary user — the
      # pbx-backup-pull kit's live-proven pattern (the PBX authorizes
      # lars@evo-x2's key; /root/.ssh on this host carries NO private key,
      # so the original root-unit premise never authenticated — 0
      # successful runs 2026-10-16→17, journal-proven "Permission denied
      # (publickey)" every fire). ProtectHome=read-only keeps the identity's
      # ~/.ssh readable and nothing else writable.
      geometrikksLogPullUnits = lib.listToAttrs (
        map (
          pull:
          let
            feedDir = "/var/lib/geometrikks-remote-logs";
            sshBin = lib.getExe pkgs.openssh;
            pullScript = pkgs.writeShellScript "geometrikks-log-pull-${pull.name}" ''
              set -euo pipefail
              feed="${feedDir}/${pull.name}.log"
              offset_file="${feedDir}/${pull.name}.offset"
              ssh_opts=(-o BatchMode=yes -o ConnectTimeout=20)
              remote_size="$(${sshBin} "''${ssh_opts[@]}" "${pull.sshTarget}" "stat -c %s '${pull.remotePath}' 2>/dev/null || echo MISSING")"
              if [ "$remote_size" = "MISSING" ]; then
                # Remote log not deployed yet (or removed) — clean exit,
                # the timer retries every interval. Loud-fail class is
                # reserved for ssh itself failing (set -e).
                echo "geometrikks-log-pull-${pull.name}: remote '${pull.remotePath}' not present on ${pull.sshTarget} — nothing to pull"
                exit 0
              fi
              offset="$(cat "$offset_file" 2>/dev/null || echo 0)"
              if [ "$remote_size" -lt "$offset" ]; then
                # Remote rotated (logrotate shrank the file): restart
                # from its beginning. Lines written between the last
                # pull and the rotation are lost — accepted gap (plan
                # doc §4), bounded by the pull cadence.
                echo "geometrikks-log-pull-${pull.name}: remote rotated ($offset -> $remote_size bytes), resetting offset" >&2
                offset=0
              fi
              if [ "$remote_size" -eq "$offset" ]; then
                exit 0
              fi
              # Append-only: same inode on the feed path, so the
              # tailer sees pure growth (an inode flip reads as
              # rotation and would re-ingest everything).
              ${sshBin} "''${ssh_opts[@]}" "${pull.sshTarget}" "tail -c +$((offset + 1)) '${pull.remotePath}'" >> "$feed"
              printf '%s\n' "$remote_size" > "$offset_file.tmp"
              mv "$offset_file.tmp" "$offset_file"
            '';
          in
          lib.nameValuePair "geometrikks-log-pull-${pull.name}" {
            description = "GeoMetrikks remote log pull (${pull.name} -> ${pull.sshTarget})";
            wants = [ "network-online.target" ];
            after = [ "network-online.target" ];
            serviceConfig = lib.mkMerge [
              (serviceOneshotDefaults { })
              {
                Type = "oneshot";
                User = pull.user;
                ExecStart = "${pullScript}";
                StateDirectory = "geometrikks-remote-logs";
                StateDirectoryMode = "0700";
                UMask = "0077";
                ProtectHome = "read-only";
                TimeoutStartSec = "90s";
              }
              (harden {
                MemoryMax = "128M";
                ProtectHome = "read-only";
              })
            ];
            inherit onFailure;
          }
        ) cfg.logPulls
      );

      geometrikksLogPullTimers = lib.listToAttrs (
        map (
          pull:
          lib.nameValuePair "geometrikks-log-pull-${pull.name}" {
            description = "GeoMetrikks remote log pull (${pull.name} -> ${pull.sshTarget})";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "3min";
              OnUnitActiveSec = pull.interval;
              AccuracySec = "10s";
              Persistent = false;
            };
          }
        ) cfg.logPulls
      );
    in
    {
      # Platform-truth catalog entry (ADR-008): unconditional — GeoMetrikks
      # exists platform-wide even where this host has it disabled.
      imports = [
        {
          services.catalog.geometrikks = {
            subdomain = "geo";
            port = ports.geometrikks;
            description = "GeoMetrikks access-log geo analytics (native)";
            healthPath = "/health/ready";
          };
        }
      ];

      options.services.geometrikks = {
        enable = lib.mkEnableOption "GeoMetrikks access-log geo analytics (native Nix service)";

        port = serviceTypes.servicePort ports.geometrikks "Port for the GeoMetrikks UI";

        oidc.allowedUsers = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ "lars@larsartmann.cloud" ];
          description = ''
            Verified email addresses (or subject identifiers) allowed to sign
            in via Pocket ID (OIDC_ALLOWED_USERS — upstream REQUIRES a
            non-empty allow list). Upstream matches an email only when the
            provider marks it verified, and Pocket ID's per-user
            email_verified defaults to FALSE — so the bridge ALSO auto-appends
            every enabled Pocket ID user's subject id at runtime
            (geometrikks-oidc-subs); these entries are the email fallback and
            the non-empty assertion, not the sole gate. The admin password
            login stays available as break-glass while APP_ADMIN_PASSWORD is
            set.
          '';
        };

        extraLogFiles = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                path = lib.mkOption {
                  type = lib.types.str;
                  description = "Absolute path of an additional access-log file to tail (appended to the Caddy vhost sinks in LOGPARSER_LOG_PATHS).";
                };
                format = lib.mkOption {
                  type = lib.types.enum [
                    "auto"
                    "geometrikks-json"
                    "nginx"
                    "traefik-json"
                    "caddy-json"
                  ];
                  default = "auto";
                  description = "Parser format pin for this file (LOGPARSER_LOG_FORMATS, positional). 'auto' sniffs per file.";
                };
                hostName = lib.mkOption {
                  type = lib.types.str;
                  description = "Source hostname stamped on records from this file (LOGPARSER_HOST_NAME, positional) — the UI hostname filter and per-site map home beacon key on it.";
                };
              };
            }
          );
          default = [ ];
          description = ''
            Non-Caddy log files to ingest (upstream multi-source "shipped
            files" shape). Typically feeds written by services.geometrikks.logPulls.
          '';
        };

        logPulls = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                name = lib.mkOption {
                  type = lib.types.str;
                  description = "Feed name — unit suffix and feed file stem (geometrikks-log-pull-<name>, /var/lib/geometrikks-remote-logs/<name>.log).";
                };
                sshTarget = lib.mkOption {
                  type = lib.types.str;
                  description = "ssh target to pull from (e.g. root@host).";
                };
                user = lib.mkOption {
                  type = lib.types.str;
                  default = "root";
                  description = ''
                    Local user whose default ssh identity authenticates the
                    pull. Use the primary user for targets that authorize
                    this host's user key (the pbx — pbx-backup-pull pattern);
                    root only for targets that authorize a root key.
                  '';
                };
                remotePath = lib.mkOption {
                  type = lib.types.str;
                  description = "Absolute remote path of the access log to pull.";
                };
                interval = lib.mkOption {
                  type = lib.types.str;
                  default = "1min";
                  description = "Pull cadence (OnUnitActiveSec).";
                };
              };
            }
          );
          default = [ ];
          description = ''
            Offset-delta ssh pulls of remote access logs into append-only
            feed files under /var/lib/geometrikks-remote-logs/ (0700 root;
            the geometrikks tailer reads them via its CAP_DAC_READ_SEARCH
            ambient grant — the same mechanism as the Caddy 0600 files).
            PULL direction by design: the remote holds zero credentials for
            this host. The script treats a smaller remote file as rotation
            (offset reset) and an absent remote file as not-yet-deployed
            (clean exit — the timer retries). Never mirror the raw file:
            an inode flip on the feed path reads as rotation and re-ingests
            the full content (verified tailer rotation logic, plan doc §4).
          '';
        };

        mapHomeLocations = lib.mkOption {
          type = lib.types.attrsOf (lib.types.listOf lib.types.float);
          default = { };
          example = {
            pbx = [
              60.17
              24.94
            ];
          };
          description = ''
            Per-source map home pins, MAP_HOME_LOCATIONS (hostname ->
            [latitude, longitude]). Upstream auto-detects each source's
            home from THIS host's public IP — wrong for shipped logs, so
            every remote source needs an explicit pin (README "Site homes").
          '';
        };
      };

      config = lib.mkIf cfg.enable {
        # Host-key pin for the logPulls ssh targets pulled from the PBX
        # (live incident 2026-10-16 07:34: the first post-deploy runs died
        # exit-255 "Host key verification failed" — root's known_hosts never
        # held the pbx key, and BatchMode can't TOFU). Pin is TOFU via
        # ssh-keyscan at pin time (2026-10-16, from this host); rotation =
        # re-keyscan and update this pin.
        programs.ssh.knownHosts."pbx.artmann.tech" = {
          hostNames = [ "pbx.artmann.tech" ];
          publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKeSDCZ29+AJ2YIZOIZkBIpYfHQl46/hmQu1ni7f8cxe";
        };

        assertions = [
          {
            assertion = config.services.caddy.enable or false;
            message = "services.geometrikks needs services.caddy — it tails Caddy's access logs";
          }
          {
            assertion = cfg.oidc.allowedUsers != [ ];
            message = "services.geometrikks.oidc.allowedUsers must be non-empty — upstream refuses to start OIDC without an allow list";
          }
          {
            # Self-pin (2026-11-29 outage): read the RENDERED unit, so a
            # later merge or override dropping the restart policy fails eval
            # instead of leaving the daemon dead after its next OOM kill.
            assertion = (config.systemd.services.geometrikks.serviceConfig.Restart or "no") == "always";
            message = "geometrikks.service: Restart must stay always - without it an OOM kill (OOMPolicy=stop) leaves the unit dead until the next deploy (2026-11-29 22:14 to 00:00 outage)";
          }
        ];

        users.users.geometrikks = {
          isSystemUser = true;
          group = "geometrikks";
          home = stateDir;
          description = "GeoMetrikks service user";
        };
        users.groups.geometrikks = { };

        # Shared PG cluster: TimescaleDB + PostGIS plugins, preload, and
        # worker headroom (upstream tunes 40 bg workers for ~32 TimescaleDB
        # jobs + CAGG refresh policies; max_worker_processes is the only
        # POSTMASTER-level knob, so it lands globally — harmless headroom
        # for the paperless/immich/miniflux co-tenants).
        services.postgresql = {
          enable = true;
          ensureDatabases = [ "geometrikks" ];
          ensureUsers = [
            {
              name = "geometrikks";
              ensureDBOwnership = true;
            }
          ];
          extensions = ps: [
            ps.timescaledb
            ps.timescaledb_toolkit
            ps.postgis
          ];
          settings = {
            shared_preload_libraries = [ "timescaledb" ];
            max_worker_processes = 48;
            # POSTMASTER-class (same as max_worker_processes): PG17 rejects
            # `ALTER DATABASE SET` on it ("cannot be changed without restarting
            # the server" — live 2026-09-29, exit-4'd the activation), so it
            # lives HERE, not in the provision script. Quoted key: a bare
            # dotted name nests attrsets and fails the INI-flat settings type.
            "timescaledb.max_background_workers" = 32;
          };
        };

        sops = {
          secrets =
            lib.genAttrs
              [
                "geometrikks_db_password"
                "geometrikks_maxmind_user_id"
                "geometrikks_maxmind_license_key"
                "geometrikks_carto_api_key"
                "geometrikks_crowdsec_bouncer_api_key"
              ]
              (_: {
                sopsFile = lib.path.append secretsDir "geometrikks.yaml";
                owner = "root";
                group = "root";
                restartUnits = [ "geometrikks.service" ];
              });
          templates."geometrikks-env" = {
            owner = "root";
            group = "root";
            mode = "0400";
            # Template content changes (unlike secret rotations) touch no
            # secret, so restartUnits MUST live here — without it the
            # rendered env updates but the running process keeps the old
            # environment until some unrelated restart.
            restartUnits = [ "geometrikks.service" ];
            content = ''
              # OAuth-only (owner ask 2026-10-16): APP_ADMIN_PASSWORD is
              # deliberately ABSENT — upstream auth.py then logs
              # "password_login_disabled (APP_ADMIN_PASSWORD unset, OIDC
              # enabled)" and rejects the password form entirely; Pocket-ID
              # OIDC (oidc.env EnvironmentFile) is the only login path.
              # APP_AUTH_DISABLED stays FALSE — that flag kills ALL auth
              # (proxy-fronted mode), not just passwords.
              APP_SESSION_SECURE=true
              # Caddy proxies from loopback on this host (plain reverse_proxy)
              APP_TRUSTED_PROXIES=127.0.0.1
              # Traffic mix is deliberate: LAN-direct clients (no tunnel, no
              # proxy chain) always log private addresses, so the proxy-peer
              # advisory would nag forever. Upstream docs/configuration.md
              # prescribes false for deliberate mixes (this also disables the
              # 5-min CDN peer scan). Re-enable if a tunnel/proxy ever fronts
              # Caddy (2026-10-14 status-page session).
              APP_PROXY_ADVISORY=false
              # Empty = geo-degraded (UI banner, no GeoLite2 download attempt)
              # — the go-live paste is user-gated (free maxmind.com signup).
              MAXMINDDB_USER_ID=${config.sops.placeholder.geometrikks_maxmind_user_id}
              MAXMINDDB_LICENSE_KEY=${config.sops.placeholder.geometrikks_maxmind_license_key}
              MAP_CARTO_API_KEY=${config.sops.placeholder.geometrikks_carto_api_key}
              DB_PASSWORD=${config.sops.placeholder.geometrikks_db_password}
              # Infinite-ish retention (owner ask 2026-10-16): 100 years on
              # every policy tier; daily aggregates are permanent upstream.
              # TimescaleDB just stops deleting chunks — storage cost only.
              ANALYTICS_RAW_RETENTION_DAYS=36500
              ANALYTICS_DEBUG_RETENTION_DAYS=36500
              ANALYTICS_HOURLY_RETENTION_DAYS=36500
              # CrowdSec bouncer identity (read-only Security/Banned-IPs
              # views). The key is REGISTERED into the LAPI declaratively by
              # crowdsec-bouncer-register.service (crowdsec module) — this
              # env is the consumer half; the URL is loopback by design.
              CROWDSEC_LAPI_URL=http://127.0.0.1:${toString ports.crowdsec-lapi}
              CROWDSEC_BOUNCER_API_KEY=${config.sops.placeholder.geometrikks_crowdsec_bouncer_api_key}
            '';
          };
        };

        systemd = {
          services = {
            # glibc upgrades change the collation version; databases (template1
            # first among them) keep the old recorded version and PostgreSQL
            # refuses CREATE DATABASE until it is refreshed (2026-12-17:
            # hydra-init failed on template1 2.42 vs glibc 2.44, leaving role
            # hydra without a database). Refresh every mismatched database
            # before setup and Hydra touch the cluster.
            postgresql-collation-refresh = {
              description = "Refresh PostgreSQL database collation versions after a glibc change";
              wantedBy = [ "multi-user.target" ];
              after = [ "postgresql.service" ];
              requires = [ "postgresql.service" ];
              before = [
                "postgresql-setup.service"
                "hydra-init.service"
              ];
              path = [ config.services.postgresql.package ];
              serviceConfig = lib.mkMerge [
                (harden { MemoryMax = "128M"; })
                (serviceOneshotDefaults { })
                {
                  Type = "oneshot";
                  User = "postgres";
                  Group = "postgres";
                  Environment = [
                    "PGHOST=/run/postgresql"
                    "PGUSER=postgres"
                  ];
                }
                ioTier.background
              ];
              script = ''
                set -euo pipefail
                mismatched="$(psql -X -tA -d postgres -v ON_ERROR_STOP=1 -c \
                  "SELECT quote_ident(datname) FROM pg_database WHERE datcollversion IS NOT NULL AND datcollversion <> pg_database_collation_actual_version(oid) ORDER BY datname;")"
                for db in $mismatched; do
                  echo "postgresql-collation-refresh: refreshing collation version of $db"
                  psql -X -d postgres -v ON_ERROR_STOP=1 -c "ALTER DATABASE $db REFRESH COLLATION VERSION;"
                done
                if [ -z "$mismatched" ]; then
                  echo "postgresql-collation-refresh: every database collation version is current"
                fi
              '';
            };
            # The native service. Same unit name as the former Docker
            # wrapper — switch-to-configuration swaps it atomically.
            geometrikks = {
              description = "GeoMetrikks — access-log geo analytics (native)";
              documentation = [ "https://github.com/GilbN/geometrikks" ];
              # late-applications (2026-10-26 ordering-cycle class fix):
              # chains after crowdsec-bouncer-register -> crowdsec (late
              # members); a multi-user membership re-armed the cycle that
              # deleted this unit's start job at the gen-954 switch.
              wantedBy = [ "late-applications.target" ];
              after = [
                "network-online.target"
                "postgresql.service"
                "geometrikks-db-provision.service"
                "geometrikks-oidc-env.service"
              ];
              wants = [
                "network-online.target"
                "geometrikks-db-provision.service"
                "geometrikks-oidc-env.service"
              ];

              serviceConfig = lib.mkMerge [
                (harden {
                  # 3G since 2026-10-21 (task queue, §17 review): at 2G the
                  # steady-state RSS (~1.4G) sat just under the derived
                  # MemoryHigh (1.6G) with 13.9k memory.events high entries
                  # and 5 sock_throttled — continuous reclaim for a workload
                  # that legitimately needs ~1.4G. Counter is since-restart,
                  # so that understates the run-rate.
                  MemoryMax = "3G";
                  # Reads Caddy's 0750 caddy:caddy dir + 0600 access logs
                  # read-only under ProtectSystem=full. AmbientCapabilities
                  # is what GRANTS the cap to a non-root User= — the
                  # bounding set only LIMITS (2026-09-06 mail-relay lesson;
                  # the cv-backup precedent is a root process, where the
                  # bounding set alone grants). Without the ambient grant
                  # the tailer swallows EACCES per file and ingests 0
                  # events forever while /health stays 200 (live
                  # 2026-10-07: "Total processed: 0" since the 09-29 flip).
                  AmbientCapabilities = "CAP_DAC_READ_SEARCH";
                  CapabilityBoundingSet = "CAP_DAC_READ_SEARCH";
                })
                # Restart policy (2026-11-29 outage): the kernel OOM killer took
                # one worker during a system-wide memory storm, OOMPolicy=stop
                # stopped the unit, and Restart=no (the systemd default) left
                # it dead for 1h46m until the next deploy restarted it.
                # 10s + RestartSteps is the heavy-start backoff pattern
                # (llama-rag / fastflowlm): a start reads ~2.2 GB and peaks at
                # 2.4 GB, so flat 5s retries under a storm would spend the
                # 5-per-300s start limit in about a minute and wedge the unit
                # until the next deploy.
                (serviceDefaults { RestartSec = "10s"; })
                {
                  RestartSteps = 5;
                  RestartMaxDelaySec = "15min";
                }
                ioTier.background
                {
                  User = "geometrikks";
                  Group = "geometrikks";
                  StateDirectory = "geometrikks";
                  WorkingDirectory = stateDir;
                  EnvironmentFile = [
                    config.sops.templates."geometrikks-env".path
                    "-${oidcEnvFile}"
                  ];
                  ExecStartPre = [ "${assetsPreStart}" ];
                  ExecStart = "${pkg}/bin/geometrikks-server";
                  # Cold start: alembic migrations on a fresh DB + schema
                  # wait; granian teardown drains ingestion (15s kill
                  # timeout inside the wrapper).
                  TimeoutStartSec = "5min";
                  TimeoutStopSec = "45s";
                }
              ];
              environment = {
                GEOMETRIKKS_HOST = "127.0.0.1";
                GEOMETRIKKS_PORT = toString cfg.port;
                # Disable dotenv loading entirely — all config rides real
                # environment variables (upstream GEOMETRIKKS_ENV_FILE).
                GEOMETRIKKS_ENV_FILE = "";
                PYTHONUNBUFFERED = "1";
                DB_HOST = "127.0.0.1";
                DB_PORT = "5432";
                DB_USER = "geometrikks";
                DB_DATABASE = "geometrikks";
                DB_STARTUP_WAIT_SECONDS = "60";
                LOGPARSER_LOG_PATHS = logPaths;
                # Positional lists (upstream: single value OR list matching
                # LOGPARSER_LOG_PATHS by position — pinned v0.19.0). Pinning
                # caddy-json for the Caddy sinks replaces 'auto' sniffing
                # with the deterministic truth; extras carry their own pin.
                LOGPARSER_LOG_FORMATS = logFormats;
                LOGPARSER_HOST_NAME = logHostNames;
                # Per-source home pins for shipped-log sources (upstream
                # would otherwise resolve their home to THIS host's public
                # IP). Empty dict = no overrides.
                MAP_HOME_LOCATIONS = builtins.toJSON cfg.mapHomeLocations;
                LOG_DIR = "${stateDir}/logs";
                GEOIP_DB_PATH = "${stateDir}/geoip/GeoLite2-City.mmdb";
                GEOIP_ASN_DB_PATH = "${stateDir}/geoip/GeoLite2-ASN.mmdb";
                GEOIP_VALIDATE_DB_PATH = "false";
                VITE_DEV_MODE = "false";
              };
              startLimitBurst = 5;
              startLimitIntervalSec = 300;
              inherit onFailure;
            };

            # Role password + superuser extensions + per-DB tuning on the
            # shared cluster. Converger: re-runs via the deploy.sh
            # provisioner loop (matches the -provision pattern; the
            # deploy-restart-audit guard enforces the wiring).
            geometrikks-db-provision = {
              description = "GeoMetrikks DB provisioning (role, extensions, tuning)";
              wantedBy = [ "multi-user.target" ];
              after = [ "postgresql.service" ];
              wants = [ "postgresql.service" ];
              serviceConfig = lib.mkMerge [
                (serviceOneshotDefaults { })
                {
                  Type = "oneshot";
                  User = "postgres";
                  EnvironmentFile = [ config.sops.templates."geometrikks-env".path ];
                  ExecStart = "${dbProvision}";
                  RemainAfterExit = true;
                  TimeoutStartSec = "2min";
                }
              ];
            };

            # Pocket ID client secret → OIDC env file (indirect unit: the
            # provisioner loop's is-enabled gate skips it — deploy.sh carries
            # a dedicated is-active-gated block restarting bridge + daemon,
            # the dnsblockd-oidc-secret pattern).
            geometrikks-oidc-env = {
              description = "GeoMetrikks OIDC env bridge (Pocket ID client secret)";
              wantedBy = [ "geometrikks.service" ];
              after = [ "pocket-id-provision.service" ];
              wants = [ "pocket-id-provision.service" ];
              # Condition-gated like paperless-oidc-setup: on the FIRST deploy
              # carrying the OIDC client registration the Pocket ID
              # provisioner has not created the secret yet — a condition-skip
              # no-op beats a failed unit exit-4'ing the activation. deploy.sh
              # converges bridge+daemon after the provisioner loop.
              unitConfig.ConditionPathExists = [
                "${config.services.pocket-id.dataDir}/client-secrets/geometrikks"
              ];
              serviceConfig = lib.mkMerge [
                (serviceOneshotDefaults { })
                {
                  Type = "oneshot";
                  User = "geometrikks";
                  Group = "geometrikks";
                  StateDirectory = "geometrikks-oidc";
                  LoadCredential = [
                    "pocket-id-secret:${config.services.pocket-id.dataDir}/client-secrets/geometrikks"
                  ];
                  # + = full privileges for this one command (miniflux
                  # phase-1 pattern): Pocket ID's state dir is foreign-owned
                  # and the unit's bounding set must stay minimal.
                  ExecStartPre = [ "+${subResolver}" ];
                  ExecStart = "${oidcBridge}";
                  RemainAfterExit = true;
                }
              ];
              inherit onFailure;
            };

            # Mount-gated pool leaf creator (miniflux-backup-dir pattern:
            # RequiresMountsFor + ReadWritePaths on the MOUNT ROOT so a
            # fresh pool's missing leaf cannot 226 the namespace; deploy.sh
            # provisioner-restarted).
            geometrikks-backup-dir = mkPoolDirUnit {
              description = "GeoMetrikks backup directory (pool leaf)";
              directory = poolBackupDir;
              owner = "postgres";
              mode = "0750";
            };

            # Nightly pg_dump on the native cluster (peer auth as postgres).
            geometrikks-db-backup = {
              description = "GeoMetrikks nightly pg_dump to the pool";
              after = [
                "geometrikks-backup-dir.service"
                "postgresql.target"
              ];
              wants = [
                "geometrikks-backup-dir.service"
                "postgresql.target"
              ];
              serviceConfig = lib.mkMerge [
                (serviceOneshotDefaults { })
                {
                  Type = "oneshot";
                  User = "postgres";
                  ExecStart = "${dbBackup}";
                  RequiresMountsFor = [ "/mnt/pool" ];
                  TimeoutStartSec = "10min";
                }
              ];
              inherit onFailure;
            };
          }
          // geometrikksLogPullUnits;

          # Wrapper form (was a dotted timers.geometrikks-db-backup attrpath):
          # the pull timers merge in from the module-level let via //.
          timers = {
            geometrikks-db-backup = {
              description = "GeoMetrikks nightly pg_dump";
              wantedBy = [ "timers.target" ];
              timerConfig = {
                OnCalendar = "*-*-* 05:15:00";
                Persistent = true;
                RandomizedDelaySec = "10m";
              };
            };
          }
          // geometrikksLogPullTimers;
        };
        # Service-integration registry entry: the geo tile, the geo vHost —
        # LAYER 1 PLAIN now (native OIDC behind protectedVHost would
        # double-auth), pg_dump backup freshness, unit-state monitoring,
        # and the Gatus health check.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          geometrikks = {
            inherit (cfg) enable;
            subdomain = "geo";
            inherit (cfg) port;
            vHost.layer = "plain";
            monitored = true;
            oidc = {
              name = "GeoMetrikks";
              clientId = "geometrikks";
              launchURL = "https://geo.${domain}";
              callbackURLs = [ "https://geo.${domain}/api/v1/auth/oidc/callback" ];
              # Upstream uses the authorization code flow WITH PKCE.
              pkceEnabled = true;
            };
            checks = [
              {
                name = "GeoMetrikks";
                group = "Monitoring";
                url = "http://localhost:${toString cfg.port}/health/ready";
                conditions = [
                  "[STATUS] == 200"
                  "[RESPONSE_TIME] < 1000"
                ];
                alert = "GeoMetrikks down — access-log geo analytics unreachable";
              }
            ];
            homepage = {
              name = "GeoMetrikks";
              group = "Infrastructure";
              description = "Access-log geo analytics (live world map)";
              icon = "openstreetmap.png";
            };
            backup = {
              directory = poolBackupDir;
              maxAgeHours = 31;
            };
          };
        };
      };
    };
}
