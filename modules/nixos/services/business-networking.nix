# Runbook: docs/services/business-networking.md
#
# business-networking (`bn`, github:LarsArtmann/business-networking): a CLI
# that turns birthdays into a ranked networking plan, and `bn web`, its
# read-only dashboard over the two CSV files the CLI writes (contacts and
# prospects). The dashboard has no sign-in of its own and shows names,
# employers and wealth of third parties, so it stays on loopback behind the
# protected registry vHost bn.<domain> (oauth2-proxy forward-auth for
# external clients, LAN bypass): the invoices-dashboard posture.
#
# USER DATA, deliberately (the journal books and invoices precedents): the
# CSVs are the owner's working files in the checkout
# ~/projects/business-networking, read and written by the CLI in a terminal
# (bn ingest, bn touch, bn merge). The unit therefore runs as the primary
# user with its working directory there, under a read-only /home and a
# read-only system: `bn web` writes nothing.
#
# FRESHNESS: bn web reads both files once, at its start (upstream has no
# reload). A dashboard that silently showed the state of last week would be
# a lie, so a path unit watches the two files and a small root oneshot
# restarts the service when either changes. It restarts only a service that
# runs (systemctl try-restart): one the owner stopped by hand stays off. The
# restart takes a moment, far less than one Gatus interval. The durable fix,
# a reload inside bn, is queued against the repository.
{
  inputs,
  ...
}:
{
  flake.nixosModules.business-networking =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      cfg = config.services.business-networking;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        serviceOneshotDefaults
        onFailure
        ports
        ioTier
        ;

      primaryUser = config.users.primaryUser;
      unit = "business-networking";
      contactsFile = "${cfg.dataDir}/contacts.csv";
      prospectsFile = "${cfg.dataDir}/prospects.csv";

      listen = "127.0.0.1:${toString cfg.port}";
    in
    {
      # Platform-truth catalog entry (ADR-008): unconditional, describes what
      # EXISTS platform-wide.
      imports = [
        {
          services.catalog.business-networking = {
            subdomain = "bn";
            inherit (cfg) port;
            description = "Birthday-driven networking: ranked contacts and prospects";
            healthPath = "/";
          };
        }
      ];

      options.services.business-networking = {
        enable = lib.mkEnableOption "the bn web dashboard";

        package = lib.mkOption {
          type = lib.types.package;
          default = inputs.business-networking.packages.${pkgs.stdenv.hostPlatform.system}.default;
          description = "The bn package to run.";
        };

        port = lib.mkOption {
          type = lib.types.port;
          default = ports.business-networking;
          description = "Loopback port of the dashboard (the registry port).";
        };

        dataDir = lib.mkOption {
          type = lib.types.str;
          default = "/home/${primaryUser}/projects/${unit}";
          description = "The checkout whose contacts.csv and prospects.csv the dashboard reads.";
        };

        refreshOnChange = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Restart the dashboard when one of its two CSV files changes.";
        };
      };

      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          {
            systemd = lib.mkMerge [
              {
                services.${unit} = {
                  description = "bn web: the read-only dashboard of the birthday-driven networking CLI";
                  wantedBy = [ "multi-user.target" ];
                  after = [ "network.target" ];
                  startLimitBurst = 5;
                  startLimitIntervalSec = 300;
                  inherit onFailure;
                  serviceConfig = lib.mkMerge [
                    {
                      Type = "simple";
                      User = primaryUser;
                      Group = "users";
                      WorkingDirectory = cfg.dataDir;
                      # bn's two defaults are bare names (contacts.csv,
                      # prospects.csv) beside its working directory. A
                      # default that is missing is an empty table and a
                      # line in the journal (a first run: contacts.csv is
                      # made by the first `bn ingest`); a file passed by
                      # path that is missing is a hard error (upstream: a
                      # flag typo must never read as "no data", found by
                      # checks.business-networking-cli on 2026-12-24). So
                      # the unit names the directory and no file. No
                      # --token either: the proxy in front signs users in,
                      # and a token on the loopback listener would be one
                      # more secret to keep.
                      ExecStart = lib.escapeShellArgs [
                        (lib.getExe cfg.package)
                        "web"
                        "--addr"
                        listen
                      ];
                    }
                    (harden {
                      MemoryMax = "256M";
                      ProtectHome = "read-only";
                      ProtectSystem = "strict";
                    })
                    (serviceDefaults { })
                    ioTier.service
                  ];
                };
              }
              (lib.mkIf cfg.refreshOnChange {
                paths."${unit}-refresh" = {
                  description = "Restart the bn dashboard when one of its CSV files changes";
                  wantedBy = [ "multi-user.target" ];
                  # A watched path that does not exist yet (contacts.csv is
                  # made by the first `bn ingest`) is no failure: the path
                  # unit watches the directory until the file appears.
                  pathConfig = {
                    PathModified = [
                      contactsFile
                      prospectsFile
                    ];
                    Unit = "${unit}-refresh.service";
                  };
                };
                services."${unit}-refresh" = {
                  description = "Restart the bn dashboard while it runs (try-restart)";
                  inherit onFailure;
                  serviceConfig = lib.mkMerge [
                    {
                      Type = "oneshot";
                      # try-restart: restarts an active unit, does nothing
                      # for an inactive one. Root, because only root may
                      # restart a system unit.
                      ExecStart = "${lib.getExe' pkgs.systemd "systemctl"} try-restart ${unit}.service";
                    }
                    (harden { MemoryMax = "64M"; })
                    (serviceOneshotDefaults { })
                    ioTier.background
                  ];
                };
              })
            ];
          }
          # Service-integration registry entry: fans out to the Caddy vHost
          # (protected: third-party data, no app auth), the Gatus checks,
          # the dashboard tile and the system-health metric. The checks read
          # the page titles, which bn renders as "<page> - bn" with an em
          # dash; the patterns stop before it.
          (lib.optionalAttrs (options ? services.integration) {
            services.integration.${unit} = {
              enable = true;
              subdomain = "bn";
              inherit (cfg) port;
              vHost.layer = "protected";
              checks = [
                {
                  name = "bn dashboard";
                  group = "Career & CRM";
                  path = "/";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*<title>Dashboard *)"
                    "[BODY] == pat(*bn</title>*)"
                  ];
                  alert = "bn dashboard down: bn.${config.networking.domain} no longer renders its dashboard page. Check: systemctl status ${unit}, journalctl -u ${unit} -n 50.";
                }
                {
                  name = "bn prospects";
                  group = "Career & CRM";
                  path = "/prospects";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*<title>Prospects *)"
                  ];
                  alert = "bn prospects page broken: /prospects no longer renders the prospects page. Check: systemctl status ${unit}, journalctl -u ${unit} -n 50.";
                }
              ];
              homepage = {
                name = "bn";
                group = "Career & CRM";
                description = "Birthday-driven networking: ranked contacts and prospects";
                icon = "linkedin.png";
              };
              monitored = true;
            };
          })
        ]
      );
    };
}
