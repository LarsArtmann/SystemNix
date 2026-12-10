# Runbook: docs/services/immich.md
# Immich photo/video management: OAuth, PostgreSQL, automated backups
_: {
  flake.nixosModules.immich =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        serviceOneshotDefaults
        ioTier
        mkImmichApiKeyProvision
        onFailure
        ports
        ;
      cfg = config.services.immich;
      keyDir = "/var/lib/immich-api-keys";
      provisionEnabled = config.services.pocket-id-config.provision.enable or false;
      clientSecretPath =
        if provisionEnabled then
          "${config.services.pocket-id.dataDir}/client-secrets/immich"
        else
          config.sops.secrets.immich_oauth_client_secret.path;
    in
    {
      options.services.immich.apiKeys = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule (
            { name, ... }:
            {
              options = {
                permissions = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [
                    "asset.read"
                    "asset.upload"
                  ];
                  description = ''
                    Immich Permission enum values inserted verbatim into the
                    generated key's api_key.permissions. Scope each consumer as
                    tightly as its job allows; "all" is accepted by Immich but
                    stays exceptional.
                  '';
                };
                keyFile = lib.mkOption {
                  type = lib.types.str;
                  default = "${keyDir}/${name}.env";
                  defaultText = lib.literalExpression ''"${keyDir}/<name>.env"'';
                  description = ''
                    Rendered secret, 0400. Carries IMMICH_URL + IMMICH_API_KEY
                    when `url` is set (env-file format), otherwise the bare
                    token — which fits tools that take the key as an argument.
                  '';
                };
                owner = lib.mkOption {
                  type = lib.types.str;
                  default = "root";
                  description = "Owner of the rendered key file.";
                };
                group = lib.mkOption {
                  type = lib.types.str;
                  default = "root";
                  description = "Group of the rendered key file.";
                };
                url = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = ''
                    Immich base URL baked into env-file format keys. null =
                    plain token file.
                  '';
                };
                restartUnits = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [ ];
                  description = ''
                    Units try-restarted after a FRESH mint only (a converged
                    key never restarts consumers).
                  '';
                };
              };
            }
          )
        );
        default = { };
        description = ''
          Immich API keys managed by the root converger
          (`immich-api-key-provision`): minted directly into Immich's api_key
          table via peer-auth postgres (Immich is OIDC-only, so no API-level
          bootstrap exists) and rendered to a 0400 file. Key material never
          lives in a sops file, a data directory, or a command line.
          Rotation: rm the key file + restart immich-api-key-provision.
        '';
      };

      config = lib.mkIf config.services.immich.enable {
        assertions = [
          {
            assertion = lib.hasInfix "OnBootSec=10min" config.systemd.units."immich-db-backup.timer".text;
            message = "immich-db-backup.timer: OnBootSec must stay 10min - without it the Persistent catch-up fires at timers.target before the DAS enumerates, and a run lost behind the pool mount's device timeout is never replayed (2026-12-01: 29 h stale dump)";
          }
        ];

        services = {
          immich = {
            port = ports.immich;
            host = "127.0.0.1";
            openFirewall = false;
            mediaLocation = "/mnt/pool/services/immich";

            accelerationDevices = [ "/dev/dri/renderD128" ];

            database.enable = true;
            redis.enable = true;
            machine-learning.enable = true;

            environment = {
              NODE_EXTRA_CA_CERTS = "/etc/ssl/certs/ca-certificates.crt";
              LIBVA_DRIVER_NAME = "radeonsi";
            };

            settings = {
              ffmpeg = {
                accel = "vaapi";
                accelDecode = true;
              };
              # Progressive JPEG for Preview Images. The pre-3.x
              # image.progressiveJpeg key no longer exists in 3.3.6 and was
              # logging an unknown-key warning on every config load.
              image.preview.progressive = true;
              metadata.faces.import = true;
              passwordLogin.enabled = false;
              # IMMICH_CONFIG_FILE REPLACES the DB config entirely (admin-UI
              # config saves throw "Cannot update configuration while
              # IMMICH_CONFIG_FILE is in use"), so every admin surface this
              # host wants must be declared here — defaults fill the rest.
              user.deleteDelay = 3650;
              trash.days = 365;
              notifications = lib.optionalAttrs config.services.mail-relay.enable {
                smtp = {
                  enabled = true;
                  from = "immich@larsartmann.cloud";
                  transport = {
                    host = "127.0.0.1";
                    port = ports.mail-relay;
                    secure = false;
                    # username/password unset → immich (nodemailer) submits
                    # UNAUTHENTICATED — the postfix null-client contract
                    # (docs/services/mail-relay.md); TLS happens relay→Resend.
                  };
                };
              };
              oauth = {
                enabled = true;
                issuerUrl = "https://auth.${config.networking.domain}";
                clientId = "immich";
                clientSecret._secret = clientSecretPath;
                scope = "openid profile email";
                autoLaunch = true;
                autoRegister = true;
                buttonText = "Login with Pocket ID";
              };
            };
          };

          # Immich's redis defaults to a unix socket only (port 0), which the
          # Gatus tcp://127.0.0.1:<port> health check cannot reach. Enable a
          # localhost-only TCP listener IN ADDITION to the socket: immich still
          # connects over the (faster) unix socket via REDIS_SOCKET, while Gatus
          # can verify the cache is actually accepting connections. Redis listens
          # on both transports natively when both are configured.
          immich.redis.port = ports.redis;
          redis.servers.immich.bind = lib.mkForce "127.0.0.1";

          # PostgreSQL tuning for Immich workload
          postgresql.settings = {
            shared_buffers = "512MB";
            effective_cache_size = "2GB";
            work_mem = "16MB";
            maintenance_work_mem = "256MB";
            max_connections = 100;
            checkpoint_completion_target = "0.9";
            random_page_cost = "1.1";
          };
        };

        users.users.immich.extraGroups = [
          "video"
          "render"
        ];

        systemd = {
          services = {
            immich-server.serviceConfig = lib.mkMerge [
              (harden {
                MemoryMax = "2G";
                ProtectHome = lib.mkForce false;
                ProtectSystem = lib.mkForce false;
              })
              (serviceDefaults { })
            ];
            immich-machine-learning.serviceConfig = lib.mkMerge [
              (harden {
                MemoryMax = "4G";
                CPUQuota = "300%"; # ML inference (face detection, CLIP) can spike multi-core
                ProtectHome = lib.mkForce false;
                ProtectSystem = lib.mkForce false;
              })
              (serviceDefaults { RestartSec = "10s"; })
              # BE/5 heavyDB: bulk ONNX model loads at boot (the llama-chat
              # page-in class) then latency-sensitive inference serving.
              ioTier.heavyDB
              {
                Environment = lib.mkForce [ "HOME=/var/lib/immich" ];
              }
            ];
            immich-server = {
              after = lib.optional provisionEnabled "pocket-id-provision.service";
              wants = lib.optional provisionEnabled "pocket-id-provision.service";
              unitConfig.RequiresMountsFor = "/mnt/pool/services/immich";
              inherit onFailure;
              startLimitBurst = 5;
              startLimitIntervalSec = 300;
            };
            immich-machine-learning = {
              unitConfig.RequiresMountsFor = "/mnt/pool/services/immich";
              inherit onFailure;
              startLimitBurst = 5;
              startLimitIntervalSec = 300;
            };
            immich-db-backup = {
              description = "Immich PostgreSQL database backup";
              inherit onFailure;
              # ReadWritePaths targets the pool mediaLocation — gate on the
              # mount (mount-gating-audit class): a detached DAS must fail
              # loudly (226/NAMESPACE otherwise — the script's own mkdir runs
              # only AFTER namespace setup, too late to create the path).
              unitConfig.RequiresMountsFor = "/mnt/pool/services/immich";
              path = [ config.services.postgresql.package ];
              after = [
                "postgresql.service"
                "immich-server.service"
              ];
              requires = [ "postgresql.service" ];
              serviceConfig = lib.mkMerge [
                (harden {
                  MemoryMax = "256M";
                  ProtectHome = false;
                  ReadWritePaths = [ "${config.services.immich.mediaLocation}/database-backup" ];
                })
                (serviceOneshotDefaults { })
                {
                  Type = "oneshot";
                  User = "immich";
                  Group = "immich";
                }
              ];
              script = ''
                set -euo pipefail
                backupDir="${config.services.immich.mediaLocation}/database-backup"
                mkdir -p "$backupDir"
                stamp="$(date +%Y%m%d-%H%M%S)"
                pg_dump --host=/run/postgresql --clean --if-exists --dbname=${config.services.immich.database.name} \
                  > "$backupDir/immich-$stamp.sql"
                find "$backupDir" -name "immich-*.sql" -mtime +7 -delete
                echo "immich-db-backup: completed -> immich-$stamp.sql"
              '';
            };

            # Root converger for every declared `services.immich.apiKeys.<name>`
            # (lib/immich-api-key-provision.nix): Immich is OIDC-only, so the
            # key is inserted straight into api_key via peer-auth postgres and
            # rendered to a 0400 file — key material never lands in a sops
            # file, a data directory, or a command line. One unit converges all
            # keys so a new consumer needs no unit/timer/deploy.sh churn.
            # Boot + daily timer cover DB-restore healing; the deploy.sh
            # provisioner loop re-converges on every deploy.
            immich-api-key-provision = lib.mkIf (cfg.apiKeys != { }) {
              description = "Immich API-key converger (direct api_key table insert via peer-auth postgres)";
              after = [ "postgresql.service" ];
              wants = [ "postgresql.service" ];
              wantedBy = [ "multi-user.target" ];
              inherit onFailure;
              serviceConfig = lib.mkMerge [
                # setpriv (peer-auth postgres as postgres — the script's
                # setpriv note) + key-file writes for other owners need
                # setuid/setgid; harden's empty default died "runuser:
                # cannot set groups" (live 2026-11-14, the StateDirectory
                # fix's next layer), then "cannot open session" (PAM under
                # ProtectSystem=strict, gen-1009). CAP_CHOWN + CAP_FOWNER
                # cover the key-file handoff leg (chown to the consumer's
                # uid, then chmod 0400 on the now-foreign-owned file —
                # live 02:21 gen-1010 after INSERT already succeeded).
                # CAP_DAC_OVERRIDE is leg 5 (live 2026-11-19 gen-1016, the
                # discordsync/media-atlas consolidation's first deploy):
                # without it root can neither READ a consumer's existing
                # 0400 env file (sed EACCES, silently swallowed by `|| true`
                # → fresh-mint path) nor mktemp inside the foreign-owned
                # 0750/2770 consumer dirs — EACCES despite ReadWritePaths
                # listing them (the exact "file writes across owners"
                # leg-5 risk the 2026-11-15 review named). Bounded by the
                # sandbox: ProtectSystem=strict leaves only the declared
                # keyFile dirs writable, so the DAC bypass reaches nothing
                # else.
                # CAP_SYS_RESOURCE was runuser's pam_limits memlock leg —
                # inert spare under setpriv, kept until a cleanup pass.
                (harden {
                  MemoryMax = "128M";
                  CapabilityBoundingSet = "CAP_SETUID CAP_SETGID CAP_SYS_RESOURCE CAP_CHOWN CAP_FOWNER CAP_DAC_OVERRIDE";
                })
                (serviceOneshotDefaults { })
                {
                  Type = "oneshot";
                  RemainAfterExit = true;
                  # StateDirectory creates /var/lib/immich-api-keys BEFORE the
                  # mount namespace is assembled — without it ReadWritePaths
                  # references a nonexistent path and every start dies
                  # 226/NAMESPACE (the google-sync class; the script's own
                  # mkdir runs only AFTER namespace setup, too late). Custom
                  # keyFile paths outside keyDir still require their dir to
                  # pre-exist.
                  StateDirectory = "immich-api-keys";
                  ExecStart = lib.getExe (mkImmichApiKeyProvision {
                    inherit pkgs config;
                    keys = cfg.apiKeys;
                  });
                  TimeoutStartSec = "2min";
                  # Root BY DESIGN: peer-auth postgres via runuser (no secret
                  # exists to authenticate with), key-file writes for other
                  # owners, and try-restart of the declared consumer units.
                  # NoNewPrivileges stays OFF — runuser is setuid.
                  NoNewPrivileges = false;
                  ProtectSystem = "strict";
                  ReadWritePaths = lib.unique (
                    [ keyDir ] ++ lib.mapAttrsToList (_: spec: builtins.dirOf spec.keyFile) cfg.apiKeys
                  );
                  PrivateTmp = true;
                }
                ioTier.background
              ];
            };
          };
          timers.immich-db-backup = {
            description = "Daily Immich database backup";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = "*-*-* 01:00:00";
              Persistent = true;
              RandomizedDelaySec = "10m";
              OnBootSec = "10min";
            };
          };
          timers.immich-api-key-provision = lib.mkIf (cfg.apiKeys != { }) {
            description = "Daily Immich API-key convergence (DB-restore self-heal)";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = "daily";
              Persistent = true;
              RandomizedDelaySec = "6h";
            };
          };
        };
        services.integration = lib.optionalAttrs (options ? services.integration) {
          immich = {
            enable = config.services.immich.enable;
            subdomain = "immich";
            port = config.services.immich.port;
            # Layer 1: the app signs users in itself (Pocket ID OIDC below,
            # password login disabled), so no oauth2-proxy in front of it.
            # `protected` until 2026-12-10 (owner ruling since): two auth
            # layers on one subdomain, and a client that cannot carry the
            # forward-auth cookie (the mobile app off the LAN) never reached
            # the server. The registry asserts the pair apart.
            vHost.layer = "plain";
            # Caught by the tile-coverage assertion 2026-10-25: web-facing
            # since the registry entry exists but never carried a tile.
            homepage = {
              name = "Immich";
              group = "Media";
              description = "Photo & Video Library (Pocket ID sign-in)";
              icon = "immich.png";
            };
            backup = {
              # mediaLocation moved to the mirrored pool 2026-08-16; the DB
              # backup timer writes next to the media it protects.
              directory = "/mnt/pool/services/immich/database-backup";
              maxAgeHours = 25;
            };
            oidc = {
              name = "Immich";
              clientId = "immich";
              launchURL = "https://immich.${config.networking.domain}";
              callbackURLs = [
                "https://immich.${config.networking.domain}/auth/login"
                "https://immich.${config.networking.domain}/user-settings"
                "app.immich:///oauth-callback"
              ];
              logoutCallbackURLs = [ "https://immich.${config.networking.domain}" ];
              pkceEnabled = true;
              logoFile = ../../../assets/immich-logo.svg;
            };
          };
        };
      };
    };
}
