# Runbook: docs/services/reports-system.md
# reports-system: report management web app (`server`,
# github:LarsArtmann/testing, product reports-system).
#
# DELEGATED to the upstream module (inputs.reports-system.nixosModules
# .reports-system, repo nix/module.nix, VM-tested upstream by its
# checks.module-vm): options, the unit, the system user, the state
# directory and portable hardening all live upstream. This file layers
# ONLY the SystemNix concerns, per the DiscordSync/Monitor365 pattern
# (docs/agents/integration-registry.md):
#   - port from the central registry
#   - the sops env template (legacy session/JWT keys; identity needs none)
#   - publicOrigin, which binds passkeys to the real origin
#   - the Pocket ID OIDC provider: registry `oidc` entry (the client Pocket
#     ID provisions) + the provider YAML the app reads via --config, both
#     rendered from ONE binding so they cannot desync
#   - onFailure alert routing, Restart defaults, ioTier
#   - nightly backup of ALL state stores to the HDD pool
#   - integration-registry entry (vHost, Gatus checks, tile, backup
#     freshness, system-health metrics)
#
# - Binds 127.0.0.1:${ports.reports-system}. The registry vHost stays Layer 2
#   protected (oauth2-proxy for external clients, LAN bypass). The layer was
#   kept because registration was open (anyone who reached the app could
#   claim the bootstrap administrator); that account exists since 2026-12-06
#   (first Pocket ID login, registration closed), so the reason has lapsed
#   and the flip to vHost.layer = "plain" is an open owner decision until it
#   is taken (docs/todo/services.md). The app ALSO speaks native OIDC: Pocket
#   ID is a sign-in button on its login page, wired below as a public PKCE
#   client. External clients therefore authenticate twice (gateway, then
#   Pocket ID or the app's own passkey); that is twice, not a loop. The
#   passkey form has no upstream off switch (WebAuthn is the app's mandatory
#   primary method).
#   (Supersedes "has its own login and no OIDC": OIDC sign-in buttons
#   arrived with the cqrs-htmx identity migration, deployed 2026-11-29.)
# - publicOrigin MUST be the real origin: it is the WebAuthn rpid and the
#   only origin allowed to assert a passkey. The upstream default
#   (https://reports.example.com) makes every passkey ceremony fail the
#   origin check on reports.home.lan.
# - Registration is `bootstrap` outside development (upstream default
#   `auto`): the FIRST account created becomes the administrator and
#   registration closes. Until that account exists anyone who reaches the
#   app can take it, so do the first-run registration right after a deploy.
# - Truth for reports AND accounts: three SQLite stores in
#   /var/lib/reports-system — reports.db, cqrs.db and identity.db (accounts,
#   passkeys, sessions). Back up all three; the nightly unit does.
# - No OTLP: the binary ships no OTLP exporter (tracing.endpoint is a dead
#   config key upstream), so no OTEL_EXPORTER_OTLP_ENDPOINT here.
{
  inputs,
  ...
}:
{
  flake.nixosModules.reports-system =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.reports-system;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        serviceOneshotDefaults
        mkPoolDirUnit
        onFailure
        ports
        ioTier
        ;
      stateDir = "/var/lib/reports-system";
      backupDir = "/mnt/pool/backups/reports-system";
      serviceUnit = "reports-system.service";
      secretsFile = ../../../platforms/nixos/secrets/reports-system.yaml;

      # ── Native Pocket ID sign-in ──────────────────────────────────────
      # ONE binding feeds both halves of the OAuth2 client: the registry
      # `oidc` entry Pocket ID provisions, and the provider block the app
      # reads from its config file. The `{provider}` path segment, the app's
      # providers map key and the registered callback cannot drift.
      pocketIdOn = config.services.pocket-id-config.enable or false;
      oidcProviderKey = "pocket-id";
      oidcClientId = "reports-system";
      oidcCallbackUrl = "https://reports.${config.networking.domain}/auth/oauth/${oidcProviderKey}/callback";

      # A PUBLIC client (PKCE S256, RFC 7636 / OAuth 2.1): Pocket ID stores
      # no secret for it and this service holds none, so there is no
      # credential to bridge through LoadCredential and nothing for the
      # rotation timer to desync (the fleet's browser-history/forgejo bridge
      # units exist only because those clients are confidential). The app
      # sends the S256 challenge on every flow regardless of client type, so
      # the code exchange stays injection-safe without a secret.
      reportsConfigFile = (pkgs.formats.yaml { }).generate "reports-system-config.yaml" {
        identity.oauth2.providers = lib.optionalAttrs pocketIdOn {
          ${oidcProviderKey} = {
            client_id = oidcClientId;
            client_type = "public";
            redirect_url = oidcCallbackUrl;
            scopes = [
              "openid"
              "email"
              "profile"
            ];
            issuer_url = "https://auth.${config.networking.domain}";
          };
        };
      };
      configPath = "/etc/reports-system/config.yaml";
    in
    {
      imports = [
        inputs.reports-system.nixosModules.reports-system
        # Platform-truth catalog entry (ADR-008): unconditional. The app
        # exists platform-wide even where a host has it disabled. The
        # catalog OPTION comes from nixosModules.catalog, which every host
        # importing this module must co-import (a missing import fails
        # loudly at eval, never silently).
        {
          services.catalog.reports-system = {
            subdomain = "reports";
            port = ports.reports-system;
            description = "Report management web app";
            healthPath = "/ready";
          };
        }
      ];

      options.services.reports-system.backupCalendar = lib.mkOption {
        type = lib.types.str;
        default = "*-*-* 03:25:00";
        description = "State backup calendar (local time). Default: nightly 03:25, between timesheets (03:20) and journal (03:30).";
      };

      config = lib.mkIf cfg.enable {
        services.reports-system = {
          port = ports.reports-system;
          environmentFile = config.sops.templates."reports-system-env".path;
          # Passkeys are bound to this origin (rpid + the only origin allowed
          # to assert); the upstream default names reports.example.com.
          publicOrigin = "https://reports.${config.networking.domain}";
          # The provider map is the ONE thing that cannot ride the
          # environment: Viper resolves env only for keys it already knows
          # (a default, a config-file entry, or an explicit BindEnv), and
          # identity.oauth2.providers has no default. Hence a config FILE;
          # every REPORTS_* env var still wins over anything in it.
          extraArgs = [
            "--config"
            configPath
          ];
        };

        # Mode 0444: the file carries no secret (the client is public), and
        # the service reads /etc through ProtectSystem=strict anyway.
        environment.etc."reports-system/config.yaml" = {
          mode = "0444";
          source = reportsConfigFile;
        };

        # Both secrets are agent-generated random values (runbook). Root-
        # owned ON PURPOSE: systemd reads EnvironmentFile as PID 1 and
        # injects the variables into the service process, so the service
        # user never needs file access.
        sops.secrets = {
          reports_system_session_secret = {
            sopsFile = secretsFile;
            restartUnits = [ serviceUnit ];
          };
          reports_system_jwt_secret = {
            sopsFile = secretsFile;
            restartUnits = [ serviceUnit ];
          };
        };

        sops.templates."reports-system-env" = {
          owner = "root";
          group = "root";
          mode = "0400";
          restartUnits = [ serviceUnit ];
          content = ''
            REPORTS_SECURITY_SESSION_SECRET=${config.sops.placeholder.reports_system_session_secret}
            REPORTS_SECURITY_JWT_SECRET=${config.sops.placeholder.reports_system_jwt_secret}
          '';
        };

        systemd.services.reports-system = {
          inherit onFailure;
          # The provider file is not env-driven, so a change to it must
          # restart the unit (systemd does not watch /etc for us).
          restartTriggers = [ reportsConfigFile ];
          serviceConfig = lib.mkMerge [
            # ProtectSystem must equal the upstream value ("strict"): both
            # sides are mkDefault, and two different values at one priority
            # conflict at eval.
            (harden {
              MemoryMax = "1G";
              ProtectSystem = "strict";
            })
            (serviceDefaults { })
            ioTier.background
          ];
        };

        # Pool dir creator: the ONLY sanctioned creator of a directory
        # under the removable /mnt/pool mount (mkPoolDirUnit invariants).
        # Owned by the service user so the backup unit needs no root
        # capability: it reads the stores as their own owner.
        systemd.services.reports-system-backup-dir = mkPoolDirUnit {
          description = "Create reports-system backup directory on the HDD pool";
          directory = backupDir;
          owner = "reports-system";
          mode = "0750";
        };

        systemd.services.reports-system-backup = {
          description = "reports-system state backup (online sqlite .backup of every store, gzipped)";
          after = [
            serviceUnit
            "reports-system-backup-dir.service"
          ];
          wants = [
            serviceUnit
            "reports-system-backup-dir.service"
          ];
          # Detached DAS fails the run as a clean dependency error, never
          # 226/NAMESPACE (btrbk doctrine).
          unitConfig.RequiresMountsFor = [ backupDir ];
          inherit onFailure;
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              TimeoutStartSec = "10min";
              ExecStart = pkgs.writeShellScript "reports-system-backup" ''
                set -euo pipefail
                stamp=$(date +%Y-%m-%d)
                for name in reports cqrs identity; do
                  db="${stateDir}/$name.db"
                  dst="${backupDir}/$name-db-$stamp.db.gz"
                  if [ ! -f "$db" ]; then
                    echo "reports-system-backup: no store at $db, nothing to back up"
                    continue
                  fi
                  if [ -s "$dst" ]; then
                    echo "reports-system-backup: $dst already exists, nothing to do"
                    continue
                  fi
                  raw="${backupDir}/.$name-db-$stamp.raw"
                  # -readonly: a read-write open of the live WAL store can
                  # create or replace its -shm/-wal sidecars. .timeout rides
                  # through short write locks held by the server's own
                  # connections.
                  attempt=0
                  until err=$(${lib.getExe pkgs.sqlite} -readonly -cmd ".timeout 30000" "$db" ".backup '$raw'" 2>&1); do
                    attempt=$((attempt + 1))
                    if [ "$attempt" -ge 3 ]; then
                      echo "reports-system-backup: $name .backup failed after 3 attempts: $err" >&2
                      rm -f "$raw"
                      exit 1
                    fi
                    echo "reports-system-backup: $name .backup attempt $attempt failed, retrying: $err" >&2
                    sleep 15
                  done
                  check=$(${lib.getExe pkgs.sqlite} -readonly "$raw" "PRAGMA quick_check;" 2>&1) || true
                  if [ "$check" != "ok" ]; then
                    echo "reports-system-backup: quick_check failed on the $name copy: $check" >&2
                    rm -f "$raw"
                    exit 1
                  fi
                  ${lib.getExe pkgs.gzip} -1 -c "$raw" > "$dst.part"
                  mv "$dst.part" "$dst"
                  rm -f "$raw"
                  echo "reports-system-backup: wrote $dst ($(du -h "$dst" | cut -f1))"
                done
                find ${backupDir} -name "*-db-*.db.gz" -mtime +14 -delete
                find ${backupDir} -name ".*-db-*.raw" -mtime +2 -delete
              '';
              ReadWritePaths = [ backupDir ];
            }
            (harden {
              MemoryMax = "512M";
              ProtectSystem = "strict";
            })
            (serviceOneshotDefaults { })
            ioTier.background
            {
              User = "reports-system";
              Group = "reports-system";
            }
          ];
        };

        systemd.timers.reports-system-backup = {
          description = "Nightly reports-system state backup";
          wantedBy = [ "timers.target" ];
          after = [ "mnt-pool.mount" ];
          timerConfig = {
            OnCalendar = cfg.backupCalendar;
            RandomizedDelaySec = "5min";
            Persistent = true;
          };
        };

        # Service-integration registry entry: fans out to the Caddy vHost
        # (protected), the Gatus checks, the dashboard tile, backup
        # freshness, system-health metrics, and the Pocket ID client.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          reports-system = {
            enable = true;
            inherit (cfg) port;
            subdomain = "reports";
            vHost.layer = "protected";
            # The public PKCE client the app's own login page uses. Pocket ID
            # only provisions it when its own module is enabled; the provider
            # YAML above is what gates the button, so a host without an IdP
            # gets neither.
            oidc = {
              name = "Reports";
              clientId = oidcClientId;
              launchURL = "https://reports.${config.networking.domain}";
              callbackURLs = [ oidcCallbackUrl ];
              pkceEnabled = true;
              isPublic = true;
            };
            checks = [
              {
                name = "Reports live";
                group = "Productivity";
                path = "/live";
                interval = "30s";
                conditions = [ "[STATUS] == 200" ];
                alert = "Reports app down, reports.home.lan unreachable. Check: systemctl status reports-system, journalctl -u reports-system -n 50.";
              }
              {
                name = "Reports ready";
                group = "Productivity";
                path = "/ready";
                interval = "60s";
                conditions = [
                  "[STATUS] == 200"
                  # Functional, not just liveness: readiness answers 503
                  # when the database check fails, and the body names the
                  # service; an error shell would carry neither.
                  "[BODY] == pat(*\"service\":\"reports-system\"*)"
                  "[RESPONSE_TIME] < 1500"
                ];
                alert = "Reports app not ready, its database check fails. Check: systemctl status reports-system, journalctl -u reports-system -n 50.";
              }
              {
                name = "Reports version";
                group = "Productivity";
                path = "/version";
                interval = "5m";
                # JSON body: gatus sends no Accept header, so /version
                # negotiates application/json (the "<service> <version>"
                # text form needs a browser Accept header). git_commit is
                # omitempty upstream, so only an unstamped build lacks it.
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*\"service\":\"reports-system\"*)"
                  "[BODY] == pat(*\"git_commit\":\"*)"
                ];
                alert = "Reports app version probe broken, /version no longer names reports-system or its build metadata is unstamped. Check: systemctl status reports-system, journalctl -u reports-system -n 50.";
              }
            ];
            homepage = {
              name = "Reports";
              group = "Productivity";
              description = "Report management (drafts, review, analytics)";
              # Generic pack glyph (dashboard-icons text-document): the
              # project ships no brand mark.
              icon = "text-document.png";
            };
            backup = {
              directory = backupDir;
              filePattern = "*-db-*.db.gz";
              maxAgeHours = 25;
            };
            monitored = true;
          };
        };
      };
    };
}
