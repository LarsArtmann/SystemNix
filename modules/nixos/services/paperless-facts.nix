# Runbook: docs/services/paperless-facts.md
# paperless-facts: answers the seven accounting questions for every
# document of the Paperless corpus (invoices and receipts: who the document
# is for, who issued it, the tax IDs, the dates, the amounts), and serves
# them over a loopback HTTP API behind the protected vHost
# paperless-facts.<domain>. github:LarsArtmann/paperless-facts, private.
#
# Three units, one timer:
#
#   paperless-facts.service        the API (APP_LEDGER over the ledger; a
#                                  request opens the ledger itself, so a
#                                  sweep needs no restart)
#   paperless-facts-token.service  runtime mint of a Paperless API token:
#                                  drf_create_token as the paperless user,
#                                  tmpfs-only, zero sops (the paperless-gpt
#                                  pattern), create-only within a boot
#   paperless-facts-sync.timer     hourly: snapshot (copy every document of
#                                  the instance into the corpus), then sweep
#                                  --resume (read the documents not yet read
#                                  in this mode and pipeline)
#
# The roster is the company master data, read at run time and never copied
# into a store path: the sync unit bind-mounts the checkout's data/companies
# read-only at /run/paperless-facts-roster. Without it a tax ID of the
# owner's entities is one the document lists without a role, so an empty
# roster fails the sync instead of reading blind.
#
# State (derived: one sync rebuilds it, so it is in no backup set):
#   /var/lib/paperless-facts/corpus/       the copied documents
#   /var/lib/paperless-facts/ledger.jsonl  one row per document and reading
#
# Nothing is written back to Paperless: the token only reads.
{ inputs, ... }:
{
  flake.nixosModules.paperless-facts =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.paperless-facts;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        serviceOneshotDefaults
        onFailure
        ioTier
        ports
        ;

      paperlessCfg = config.services.paperless;
      paperlessPort = paperlessCfg.port;

      stateDir = "/var/lib/paperless-facts";
      ledgerFile = "${stateDir}/ledger.jsonl";
      runtimeDir = "/run/paperless-facts";
      tokenFile = "${runtimeDir}/token";
      rosterMount = "/run/paperless-facts-roster";

      bin = lib.getExe cfg.package;

      # Root hands the minted token to the service user (the mint runs as
      # the paperless user, which cannot write into the service's state).
      tokenChownScript = pkgs.writeShellScript "paperless-facts-token-chown" ''
        chown ${cfg.user}:${cfg.group} ${tokenFile}
        chmod 0400 ${tokenFile}
      '';

      # paperless-web is Type=simple: active before Django binds, and at
      # boot dnsblockd and the pool come up late. /api/documents/ answers
      # 401 to an anonymous request once the API is up and nothing at all
      # before. (/api/ itself answers 302 to its schema page: the first
      # live sync on 2026-12-20 waited 180 s on a 302 that was never
      # accepted.)
      apiWaitScript = pkgs.writeShellApplication {
        name = "paperless-facts-wait-api";
        runtimeInputs = [ pkgs.curl ];
        text = ''
          url="http://127.0.0.1:${toString paperlessPort}/api/documents/"
          for _ in $(seq 1 90); do
            code="$(curl --silent --output /dev/null --write-out '%{http_code}' --max-time 5 "$url" || true)"
            case "$code" in
              200 | 401 | 403)
                echo "paperless-facts-sync: Paperless answers on $url"
                exit 0
                ;;
            esac
            sleep 2
          done
          echo "paperless-facts-sync: Paperless did not answer on $url within 180s" >&2
          exit 1
        '';
      };

      rosterCheckScript = pkgs.writeShellApplication {
        name = "paperless-facts-check-roster";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          dir=${rosterMount}
          if [ -z "$(ls -A "$dir" 2>/dev/null)" ]; then
            echo "paperless-facts-sync: no company master data at $dir (bound from ${cfg.roster}); the reading could not tell whose tax IDs the documents name" >&2
            exit 1
          fi
        '';
      };

      assertions = [
        {
          assertion = !cfg.enable || config.services.paperless.enable;
          message = "services.paperless-facts requires services.paperless.enable: the snapshot reads the instance and the token mint runs drf_create_token against the paperless DB";
        }
      ];
    in
    {
      # Platform-truth catalog entry (ADR-008): unconditional, describes what
      # EXISTS platform-wide.
      imports = [
        {
          services.catalog.paperless-facts = {
            subdomain = "paperless-facts";
            inherit (cfg) port;
            description = "Invoice and receipt facts read from every Paperless document";
            healthPath = "/healthz";
          };
        }
      ];

      options.services.paperless-facts = {
        enable = lib.mkEnableOption "paperless-facts, the invoice and receipt fact service over the Paperless corpus";

        package = lib.mkOption {
          type = lib.types.package;
          default = inputs.paperless-facts.packages.${pkgs.stdenv.hostPlatform.system}.paperless-facts;
          description = "The paperless-facts package (serve, snapshot, sweep in one binary).";
        };

        port = lib.mkOption {
          type = lib.types.port;
          default = ports.paperless-facts;
          description = "Loopback port of the API.";
        };

        user = lib.mkOption {
          type = lib.types.str;
          default = "paperless-facts";
          description = "System user the API and the sync run as (the only owner of the state directory).";
        };

        group = lib.mkOption {
          type = lib.types.str;
          default = "paperless-facts";
          description = "System group of the service user.";
        };

        roster = lib.mkOption {
          type = lib.types.str;
          default = "/home/${config.users.primaryUser}/projects/company-master-data/data/companies";
          description = "Host path of the company master data records, bound read-only into the sync unit.";
        };

        timerOnCalendar = lib.mkOption {
          type = lib.types.str;
          default = "*-*-* *:17:00";
          description = "When the corpus is copied and the new documents are read.";
        };
      };

      config = lib.mkMerge [
        { inherit assertions; }
        (lib.mkIf cfg.enable {
          users.users.${cfg.user} = {
            isSystemUser = true;
            group = cfg.group;
            home = stateDir;
            description = "paperless-facts service user";
          };
          users.groups.${cfg.group} = { };

          # --- API token mint (runtime, tmpfs-only, zero sops) --------------
          systemd.services.paperless-facts-token = {
            description = "paperless-facts - Paperless API token mint";
            # After the scheduler: its preStart runs the DB migrations and
            # the token table needs auth_user to exist (paperless-gpt).
            after = [
              "postgresql.service"
              "paperless-scheduler.service"
            ];
            wants = [
              "postgresql.service"
              "paperless-scheduler.service"
            ];
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            # drf_create_token runs Django checks that write a probe file
            # into the Paperless data dir: paperless identity, mount-gated.
            unitConfig.RequiresMountsFor = [ paperlessCfg.dataDir ];
            path = [
              pkgs.coreutils
              pkgs.gnugrep
            ];
            # Create-only within a boot: drf_create_token always adds a
            # token, so a mint on every deploy and every sync would grow
            # the token table without end. A revoked token is replaced by
            # unlinking the file and restarting this unit (runbook).
            script = ''
              umask 077
              if [ -s ${tokenFile} ]; then
                echo "paperless-facts-token: token present, keeping it"
                exit 0
              fi
              rm -f ${tokenFile}
              token="$(${paperlessCfg.manage}/bin/paperless-manage drf_create_token admin)"
              hex="$(printf '%s\n' "$token" | grep -oE '[0-9a-f]{40}' | head -n1)"
              if [ -z "$hex" ]; then
                echo "paperless-facts-token: token extraction failed (unexpected drf_create_token output)" >&2
                exit 1
              fi
              printf '%s\n' "$hex" > ${tokenFile}
              echo "paperless-facts-token: token minted"
            '';
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                RemainAfterExit = true;
                User = paperlessCfg.user;
                ReadWritePaths = [ paperlessCfg.dataDir ];
                RuntimeDirectory = "paperless-facts";
                # 0711: the service user traverses to its 0400 token.
                RuntimeDirectoryMode = "0711";
                # Keep the token when the unit deactivates (a deploy) and
                # while the daemon is restarted.
                RuntimeDirectoryPreserve = true;
                TimeoutStartSec = "3min";
                ExecStartPost = "+${tokenChownScript}";
              }
              (harden { ProtectSystem = "strict"; })
              (serviceOneshotDefaults { })
            ];
          };

          # --- API -----------------------------------------------------------
          systemd.services.paperless-facts = {
            description = "paperless-facts - invoice and receipt facts over the Paperless corpus";
            after = [ "network-online.target" ];
            wants = [ "network-online.target" ];
            wantedBy = [ "multi-user.target" ];
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            environment = {
              APP_ADDR = "127.0.0.1:${toString cfg.port}";
              APP_LEDGER = ledgerFile;
            };
            serviceConfig = lib.mkMerge [
              {
                # The go-appkit systemd module sends READY=1 once the
                # listener is up and WATCHDOG=1 at half this interval.
                Type = "notify";
                WatchdogSec = "30s";
                User = cfg.user;
                Group = cfg.group;
                StateDirectory = "paperless-facts";
                StateDirectoryMode = "0700";
                ExecStart = "${bin} serve";
                RestartSec = "3s";
              }
              (harden {
                MemoryMax = "512M";
                ProtectSystem = "strict";
              })
              (serviceDefaults { })
              # Boot-gated, so the IO tier audit demands a tier: a daemon
              # that answers reads of one ledger file, like browser-history.
              ioTier.background
            ];
          };

          # --- Snapshot + sweep, on the timer --------------------------------
          systemd.services.paperless-facts-sync = {
            description = "paperless-facts - copy the Paperless corpus and read the new documents into the ledger";
            after = [
              "paperless-web.service"
              "paperless-facts-token.service"
            ];
            wants = [ "paperless-web.service" ];
            requires = [ "paperless-facts-token.service" ];
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = cfg.user;
                Group = cfg.group;
                ExecStartPre = [
                  (lib.getExe apiWaitScript)
                  (lib.getExe rosterCheckScript)
                ];
                ExecStart = [
                  "${bin} snapshot ${
                    lib.escapeShellArgs [
                      "--url"
                      "http://127.0.0.1:${toString paperlessPort}"
                      "--token-file"
                      tokenFile
                      "--state"
                      stateDir
                    ]
                  }"
                  "${bin} sweep ${
                    lib.escapeShellArgs [
                      "--state"
                      stateDir
                      "--resume"
                      "--roster"
                      rosterMount
                    ]
                  }"
                ];
                StateDirectory = "paperless-facts";
                StateDirectoryMode = "0700";
                # The master data lives under the primary user's home, which
                # ProtectHome hides: the bind is resolved on the host before
                # the service user exists in the namespace.
                BindReadOnlyPaths = [ "${cfg.roster}:${rosterMount}" ];
                TimeoutStartSec = "30min";
              }
              (harden {
                MemoryMax = "1G";
                ProtectSystem = "strict";
              })
              (serviceOneshotDefaults { })
              ioTier.background
            ];
          };

          systemd.timers.paperless-facts-sync = {
            description = "paperless-facts: copy the Paperless corpus and read the new documents";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = cfg.timerOnCalendar;
              Persistent = true;
              RandomizedDelaySec = "3m";
            };
          };

          # --- Registry entry: protected vHost, Gatus checks, tile ----------
          # The API has no sign-in of its own and shows the owner's
          # invoices: forward-auth for every client outside the LAN.
          services.integration = lib.optionalAttrs (options ? services.integration) {
            paperless-facts = {
              inherit (cfg) port;
              subdomain = "paperless-facts";
              vHost.layer = "protected";
              # The service is an API: its repository lists a browser UI as a
              # non-goal and `/` answers its 404 by design (ROADMAP.md,
              # "Non-goals"; smoke scripts pin it). The dashboard tile's href
              # is the root, so from the first day every click on "Paperless
              # Facts" and every typed URL ended in "Page not found" (8
              # browser visits and 29,502 tile probes between 2026-12-20 and
              # 2026-12-31), while both checks were green: they probe the
              # loopback port and never the door. The edge sends the root to
              # the one page a person can read: the census as text.
              vHost.rootRedirect = "/api/census?format=text";
              checks = [
                {
                  name = "Paperless Facts health";
                  group = "Finance";
                  path = "/healthz";
                  interval = "30s";
                  # A switch that restarts the unit kept it down from 01:55:31
                  # to 01:58:09 on 2026-12-26 (generation 1088, switched by a
                  # raw nixos-rebuild: stopped with 22 other units, started
                  # after the activation). The default threshold of 3 paged at
                  # 01:56:42, 87 seconds before the unit served again, and the
                  # page minted an incident task for a service that was coming
                  # back. Eight failed probes at 30s tell a restart from a
                  # breakage: the switch above kept this unit down for 2 min
                  # 38s, a restart may keep it down for about 3.5 minutes
                  # before this pages, and a real breakage pages 3.5 to 4
                  # minutes after the event.
                  alertFailureThreshold = 8;
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 500"
                  ];
                  alert = "Paperless Facts down: paperless-facts.home.lan unreachable. Check: systemctl status paperless-facts, journalctl -u paperless-facts -n 50.";
                }
                {
                  name = "Paperless Facts ledger";
                  group = "Finance";
                  path = "/api/review";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 5000"
                    # A request opens the ledger itself: 200 with this body
                    # proves the file exists and parses, not that the API
                    # is merely listening. Red until the first sync read.
                    "[BODY] == pat(*\"documents\"*)"
                  ];
                  alert = "Paperless Facts cannot open its ledger: /api/review no longer answers the document list. Check: journalctl -u paperless-facts-sync -n 50 (the hourly snapshot + sweep), then ls /var/lib/paperless-facts.";
                }
                {
                  # The door a person uses, through the vHost: the root's
                  # redirect, the edge, and the census route to its text. The
                  # two checks above probe the loopback port alone, so a door
                  # that ends in a 404 (2026-12-20 to 2026-12-31) or an edge
                  # that serves an older configuration (2026-12-19, sixteen
                  # hours) read green everywhere. Gatus follows the 302, so
                  # the conditions name what the door ends in, never the
                  # redirect. No response-time bound: the census counts the
                  # whole ledger on the first read after a sweep (up to 21 s
                  # for the sibling route under IO pressure), and slowness is
                  # that check's leg, not this one's; the client timeout is
                  # the only ceiling.
                  name = "Paperless Facts page";
                  group = "Finance";
                  url = "https://paperless-facts.${config.networking.domain}/";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*Documents:*)"
                  ];
                  client = {
                    timeout = "30s";
                  };
                  alert = "Paperless Facts door closed: https://paperless-facts.home.lan/ no longer ends in the text census (its 404 again, or the edge or the census route is down). Check: the vHost root redirect in modules/nixos/services/paperless-facts.nix, journalctl -u caddy -n 50, journalctl -u paperless-facts -n 50.";
                }
              ];
              homepage = {
                name = "Paperless Facts";
                group = "Finance";
                description = "Invoice and receipt facts read from every Paperless document";
                # The Paperless mark: these are the facts OF that archive.
                icon = "paperless-ngx.png";
              };
              monitored = true;
            };
          };
        })
      ];
    };
}
