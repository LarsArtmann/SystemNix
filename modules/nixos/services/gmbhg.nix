# Runbook: docs/services/gmbhg.md
# gmbhg: the HGB annual-statements engine (`hgb-engine`, the GmbHG
# Compliance System, github:LarsArtmann/GmbH).
#
# FIRST-PARTY MODULE: the product repository ships a package and no NixOS
# module, so this file owns the unit, the user, the state directory and the
# hardening (the stargazer-log pattern, docs/agents/
# integration-registry.md):
#   - port from the central registry
#   - the JWT signing key: sops secret → root-owned env template (the
#     reports-system pattern)
#   - onFailure alert routing, Restart defaults, ioTier, a start contract
#   - nightly SQLite backup of the one store to the HDD pool
#   - integration-registry entry (vHost, Gatus checks, tile, backup
#     freshness, system-health metrics)
#
# - Binds 127.0.0.1:${ports.gmbhg} through the binary's own HOST and PORT.
#   The unit's address filter keeps that true whatever a later edit of the
#   environment says, and costs nothing: at c512bbc the engine's non-test Go
#   sources hold no outbound call (no http.Client, net.Dial or smtp; searched
#   2027-01-01), and under the filter a scratch run answered health, the
#   companies door and a full verification (same day; the VM test pins it).
# - JWT_SECRET is mandatory. Without it the binary refuses to start unless
#   DEV_MODE is set, and DEV_MODE also unlocks built-in development users;
#   the unit carries the key and never DEV_MODE (asserted below). A missing
#   key is a failed unit, never a fallback.
# - /health is liveness only: its `database: ok` is a literal upstream (the
#   handler pings nothing). The check that touches the store is
#   /api/v1/companies.
# - Truth: one SQLite store, /var/lib/gmbhg/gmbhg.db (companies,
#   stakeholders, verification sessions, law results, scores, users). The
#   nightly unit copies it to the pool; restore is one copy back.
# - The registry vHost is Layer 2 (forward-auth for clients outside the
#   loopback range and the LAN), because the engine's own login covers only
#   part of its API: upstream registers the company and stakeholder routes,
#   the verification form and the law catalog without its JWT middleware
#   (server/app/server.go, 206-281 at c512bbc), and the Register handler
#   reads no setting and refuses nobody (auth_handler.go, 149-205). The
#   gateway is the door; every LAN device walks through it (runbook, "The
#   open register"; the owner's ruling on that door is an open row).
{
  inputs,
  ...
}:
{
  flake.nixosModules.gmbhg =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.gmbhg;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        mkPoolDirUnit
        mkSqliteBackupUnit
        onFailure
        ports
        ioTier
        ;

      unit = "gmbhg";
      serviceUnit = "${unit}.service";
      backupUnit = "${unit}-backup";
      stateDir = "/var/lib/${unit}";
      # The one store: the server writes it (DB_PATH) and the copy reads it.
      dbPath = "${stateDir}/gmbhg.db";
      backupDir = "/mnt/pool/backups/${unit}";
      secretsFile = ../../../platforms/nixos/secrets/gmbhg.yaml;
      subdomain = "gmbhg";
      publicHost = "${subdomain}.${config.networking.domain}";
      bin = lib.getExe' cfg.package "hgb-engine";
      healthUrl = "http://127.0.0.1:${toString cfg.port}/health";

      # The start contract the model servers have had since 2026-12-11: the
      # unit is started only once its own endpoint answers, so a start that
      # never comes up FAILS and the restart backoff takes over, instead of
      # reading active with nothing behind it. The engine listens within a
      # second; a wedge is cut at the 30 retries (60 s), inside the budget.
      startContract = {
        Type = "exec";
        TimeoutStartSec = "90s";
        ExecStartPost = "${lib.getExe pkgs.curl} -sf -o /dev/null --max-time 3 --retry 30 --retry-delay 2 --retry-all-errors ${healthUrl}";
      };

      svc = config.systemd.services.${unit}.serviceConfig;
    in
    {
      imports = [
        # Platform-truth catalog entry (ADR-008): unconditional. The app
        # exists platform-wide even where a host has it disabled. The
        # catalog OPTION comes from nixosModules.catalog, which every host
        # importing this module must co-import (a missing import fails
        # loudly at eval, never silently).
        {
          services.catalog.${unit} = {
            inherit subdomain;
            port = ports.${unit};
            description = "HGB annual-statements engine (GmbHG compliance)";
            healthPath = "/health";
          };
        }
      ];

      options.services.${unit} = {
        enable = lib.mkEnableOption "gmbhg, the HGB annual-statements engine";

        package = lib.mkOption {
          type = lib.types.package;
          default = inputs.GmbH.packages.${pkgs.stdenv.hostPlatform.system}.default;
          description = "The engine package (hgb-engine).";
        };

        port = lib.mkOption {
          type = lib.types.port;
          default = ports.${unit};
          description = "Loopback port of the engine (lib/ports.nix).";
        };

        backupCalendar = lib.mkOption {
          type = lib.types.str;
          default = "*-*-* 03:35:00";
          description = "State backup calendar (local time). Default: nightly 03:35, between the two 03:30 slots and the paperless-facts corpus (03:40).";
        };
      };

      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          # Service-integration registry entry: fans out to the Caddy vHost,
          # the Gatus checks, the dashboard tile and backup freshness. The
          # whole path sits in optionalAttrs (the registry's guard, the shape
          # of every sibling module): on a host without the integration
          # module nothing is defined, so no option is named.
          (lib.optionalAttrs (options ? services.integration) {
            services.integration.${unit} = {
              enable = true;
              inherit subdomain;
              # The bare unit name, the convention of the registry (`unitOf`
              # keys systemd.services, the otel shapes and system-health by it;
              # a ".service" suffix would name a unit that does not exist).
              inherit unit;
              inherit (cfg) port;
              # Layer 2: the engine's sign-in covers only part of its API
              # (the header). Clients outside the loopback range and the LAN
              # pass through Pocket ID forward-auth; a LAN device does not.
              # The unit is loopback-only; Caddy is the LAN door.
              vHost.layer = "protected";
              vHost.probePaths = [ "/health" ];
              checks = [
                {
                  name = "${unit}";
                  # The Gatus group of the money and documents services.
                  group = "Finance";
                  # Liveness only: the body's `database: ok` is a literal
                  # upstream. The next check is the one that reads the store.
                  path = "/health";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\"status\":\"ok\"*)"
                    "[BODY] == pat(*\"version\":\"*)"
                  ];
                  alert = "${unit} down: ${publicHost} no longer answers its liveness document. Check: systemctl status ${unit}, journalctl -u ${unit} -n 50.";
                }
                {
                  name = "${unit} register";
                  group = "Finance";
                  # The company register as JSON: a real read of the SQLite
                  # store through the engine's own pool. `companies` is the
                  # list the page shows, empty until the first company is
                  # entered and present from then on; an error shell (500,
                  # HTML, an empty body) carries neither it nor pagination.
                  path = "/api/v1/companies";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\"companies\":*)"
                    "[BODY] == pat(*\"pagination\":*)"
                  ];
                  alert = "${unit} cannot read its register: the company list fails while the process may still be up. Check: systemctl status ${unit}, journalctl -u ${unit} -n 50, ls -la ${stateDir}.";
                }
                {
                  name = "${unit} law catalog";
                  group = "Finance";
                  # The law catalog the checkers verify against: the engine's
                  # core data, served from its embedded catalog. Present from
                  # the first start, whatever the store holds. The bracket
                  # is escaped: gatus matches through filepath.Match, where
                  # a bare `[` opens a character class and an unterminated
                  # one matches nothing (proven against the pinned gatus's
                  # own matcher in tests/test-gmbhg.nix).
                  path = "/api/v1/verify/laws";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\"laws\":\\[{\"section\":*)"
                  ];
                  alert = "${unit} law catalog probe broken: /api/v1/verify/laws no longer lists the HGB sections. Check: systemctl status ${unit}, journalctl -u ${unit} -n 50.";
                }
              ];
              homepage = {
                name = "GmbH Compliance";
                # Beside the invoicing and banking tiles: the annual
                # statement of the holding.
                group = "Finance";
                description = "HGB annual statements: law checkers, compliance score, peer group";
                # The product's own mark, read from the locked revision's
                # source: the favicon its pages link.
                icon = "${unit}.svg";
                iconFile = "${inputs.GmbH.outPath}/server/web/static/favicon.svg";
                # The tile probes liveness, never the register.
                checkUrl = healthUrl;
              };
              backup = {
                directory = backupDir;
                filePattern = "${unit}-db-*.sqlite";
                maxAgeHours = 25;
              };
              monitored = true;
            };
          })
          {
            users.users.${unit} = {
              isSystemUser = true;
              group = unit;
            };
            users.groups.${unit} = { };

            # The JWT signing key is an agent-generated random value
            # (runbook). Root-owned ON PURPOSE: systemd reads EnvironmentFile
            # as PID 1 and injects the variables into the service process, so
            # the service user never needs file access.
            sops.secrets.gmbhg_jwt_secret = {
              sopsFile = secretsFile;
              restartUnits = [ serviceUnit ];
            };
            sops.templates."${unit}-env" = {
              owner = "root";
              group = "root";
              mode = "0400";
              restartUnits = [ serviceUnit ];
              content = ''
                JWT_SECRET=${config.sops.placeholder.gmbhg_jwt_secret}
              '';
            };

            systemd.services.${unit} = {
              description = "${unit}: the HGB annual-statements engine";
              wantedBy = [ "multi-user.target" ];
              # No ordering on a secrets unit: the pinned sops-nix installs
              # its files in the activation (`setupSecrets`), before any
              # service starts; `sops-nix.service`, which nine sibling
              # modules still name, exists on the host as `not-found`.
              startLimitBurst = 5;
              startLimitIntervalSec = 300;
              inherit onFailure;
              # A new package is a new unit: restart on the switch that
              # carries it.
              restartTriggers = [ cfg.package ];
              serviceConfig = lib.mkMerge [
                {
                  Environment = [
                    # The binary's own listen switch; nothing else narrows
                    # its listener.
                    "HOST=127.0.0.1"
                    "PORT=${toString cfg.port}"
                    "DB_PATH=${dbPath}"
                  ];
                  EnvironmentFile = config.sops.templates."${unit}-env".path;
                  ExecStart = bin;
                  User = unit;
                  Group = unit;
                  StateDirectory = unit;
                  StateDirectoryMode = "0700";
                  WorkingDirectory = stateDir;
                  # Containment, both ways: the engine calls no host (no
                  # outbound call site in its sources at c512bbc), so the
                  # filter costs nothing; it refuses the process every
                  # connect but loopback, and it drops what arrives for the
                  # unit from any other address. The bind address above keeps
                  # the listener off the LAN on its own; either would do
                  # (the VM test pins both, with a wildcard listener under
                  # this filter and one without). One limit, measured
                  # 2027-01-01: in a USER unit the same two settings let
                  # the LAN through to a wildcard listener; this is a system
                  # unit's filter.
                  IPAddressAllow = "localhost";
                  IPAddressDeny = "any";
                }
                startContract
                (harden {
                  # Measured under that filter after one 43-law verification:
                  # a peak of 10.5 MB (2027-01-01). 256M is 25x that.
                  MemoryMax = "256M";
                  ProtectSystem = "strict";
                })
                (serviceDefaults { })
                ioTier.service
              ];
            };

            assertions = [
              {
                assertion = !lib.any (e: lib.hasPrefix "DEV_MODE=" e) svc.Environment;
                message = "services.${unit}: the unit must never carry DEV_MODE — it unlocks the engine's built-in development users.";
              }
              {
                assertion = lib.elem "HOST=127.0.0.1" svc.Environment;
                message = "services.${unit}: HOST must be 127.0.0.1 — the engine is reached through its vHost, never on the LAN interface.";
              }
              {
                assertion =
                  lib.toList svc.IPAddressAllow == [ "localhost" ] && lib.toList svc.IPAddressDeny == [ "any" ];
                message = "services.${unit}: the unit must keep IPAddressAllow=localhost with IPAddressDeny=any — the engine makes no outbound call; the filter keeps a later edit from making one, and keeps the LAN out of the listener beside its bind address.";
              }
            ];
          }
          (
            {
              systemd = lib.mkMerge [
                {
                  services."${backupUnit}-dir" = mkPoolDirUnit {
                    description = "Create the ${unit} backup directory on the HDD pool";
                    directory = backupDir;
                    owner = unit;
                  };
                }
                (mkSqliteBackupUnit {
                  inherit pkgs;
                  name = backupUnit;
                  description = "${unit} DB backup (online sqlite .backup)";
                  inherit dbPath backupDir;
                  prefix = "${unit}-db-";
                  retentionDays = 14;
                  # 03:35 sits between the two 03:30 slots and the
                  # paperless-facts corpus (03:40), before restic-app-dumps
                  # (05:45) reads the directory.
                  startAt = {
                    OnCalendar = cfg.backupCalendar;
                    RandomizedDelaySec = "3min";
                    OnBootSec = "10min";
                  };
                  serviceDeps = [
                    serviceUnit
                    "${backupUnit}-dir.service"
                  ];
                  timerAfter = [ "mnt-pool.mount" ];
                  onFailureDeps = onFailure;
                  extraServiceConfig = [
                    ioTier.background
                    {
                      User = unit;
                      Group = unit;
                    }
                  ];
                })
              ];
            }
            # The nightly restic pass over the pool's dump directories; a host
            # without that module gets no option named (touchbase's guard).
            // lib.optionalAttrs (options ? services.restic-app-dumps) {
              services.restic-app-dumps.extraPaths = [ backupDir ];
            }
          )
        ]
      );
    };
}
