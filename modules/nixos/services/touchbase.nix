# Runbook: docs/services/touchbase.md
#
# touchbase: the outbound touchpoint daemon (github:LarsArtmann/touchbase).
# It keeps people, their occasions and every letter as one event-sourced
# store under /var/lib/touchbase, plans a touchpoint per occasion, passes
# each through a gate (budget, cadence), researches the person and drafts
# the letter with the local brain, renders a PDF and uploads it to Pingen
# as a DRAFT. It never sends: a letter leaves Pingen only by a hand there.
#
# THIN LAYER over inputs.touchbase.nixosModules.default (the pattern of
# invoices-dashboard.nix): upstream owns the options, the unit and its
# hardening. This file adds the host facts:
#   - the package and the pingen-spike binary as store paths (a unit's PATH
#     is not the system's),
#   - the arming gate (ExecCondition): the daemon starts in a dry run and
#     leaves it only when the secret file is filled and the metered AI key
#     exists,
#   - the sender block and the Pingen credentials from a sops template and
#     never from Nix: this repository is public and a unit file is
#     world-readable (upstream's unit environment is replaced, so nothing
#     typed into the sender options can reach the daemon),
#   - the AI route through ai-meter, the local brain, metered per client,
#   - the nightly copy of the database onto the pool,
#   - alert routing, start limits, the background I/O tier, and the
#     registry entry (liveness metric, backup freshness).
#
# THE LADDER (read from cmd/touchbase/daemon.go and internal/app/advance.go
# at 27771045):
#   1. Dry run (services.touchbase.dryRun = true): no researcher, drafter
#      or upload is built. The daemon plans, gates and holds at
#      gate_passed: nothing reads the sender, a credential or the network.
#   2. Armed (dryRun = false): the gate lets the unit start only with the
#      five values of the secret file and the AI key in place; one missing
#      SKIPS the unit (ExecCondition: inactive, Result=exec-condition, no
#      restart loop, no failure toast).
#   3. Armed without the local brain would hold at the gate exactly like
#      the dry run (upstream: "no LLM configured - research and drafting
#      are disabled"), which is why the AI key is part of the gate.
{
  inputs,
  ...
}:
{
  flake.nixosModules.touchbase =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      cfg = config.services.touchbase;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        mkPoolDirUnit
        mkSqliteBackupUnit
        onFailure
        ports
        ioTier
        ;

      stateDir = "/var/lib/touchbase";
      # The database the daemon writes (TOUCHBASE_DB) and the copy reads:
      # one path for both, where upstream's default is a name relative to
      # the working directory.
      dbPath = "${stateDir}/touchbase.db";
      backupDir = "/mnt/pool/backups/touchbase";
      backupUnit = "touchbase-backup";

      # Upstream requires the two sender options and prints them into the
      # unit's environment. This layer replaces that environment (below),
      # so the values are never read: they satisfy the type, the sender
      # itself comes from the secret file.
      senderPlaceholder = "from-the-secret-file";

      # The AI route exists on a host that runs the proxy (evo-x2). On any
      # other host the daemon stays a dry run: armed there is refused by the
      # gate for the missing key.
      aiMeterEnabled = (options ? services.ai-meter.clients) && config.services.ai-meter.enable;
      aiEnvFile = "/run/ai-meter-keys/touchbase.env";
      aiModel = config.services.llama-chat.alias or "qwen4-35b-a3b-uncensored";

      # ExecCondition of the daemon. Exit 0 starts the unit, exit 1 makes
      # systemd skip it (not fail it). Paths are arguments, so the tests run
      # the built script against fixtures (tests/test-touchbase.nix).
      armingGate = pkgs.writeShellApplication {
        name = "touchbase-arming-gate";
        text = ''
          # usage: touchbase-arming-gate <dry run: 0 | 1> <secret file or -> <AI key file or ->
          dry_run="$1"
          secret_file="$2"
          ai_file="$3"

          if [ "$dry_run" = "1" ]; then
            echo "touchbase: dry run, the daemon plans and gates only: no research, no draft, no upload"
            exit 0
          fi

          value_of() {
            # The value of the first KEY= line of an environment file, read
            # the way systemd reads it (surrounding double quotes dropped).
            local file="$1" key="$2" line
            while IFS= read -r line || [ -n "$line" ]; do
              case "$line" in
                "$key="*)
                  line="''${line#*=}"
                  case "$line" in
                    \"*\")
                      line="''${line#\"}"
                      line="''${line%\"}"
                      ;;
                  esac
                  printf '%s\n' "$line"
                  return 0
                  ;;
              esac
            done < "$file"
          }

          check() {
            # check <file> <what it is> <key>...: fails when the file is
            # missing or unreadable, or when one value is empty or still a
            # placeholder.
            local file="$1" what="$2"
            shift 2
            if [ "$file" = "-" ]; then
              echo "touchbase: armed, but no $what is rendered on this host: the unit was given none" >&2
              return 1
            fi
            if [ ! -r "$file" ]; then
              echo "touchbase: armed, but the $what is unreadable: \"''${file}\" (the unit runs as its service account)" >&2
              return 1
            fi
            local key value bad=0
            for key in "$@"; do
              value="$(value_of "$file" "$key")"
              case "$value" in
                "" | *PLACEHOLDER*)
                  echo "touchbase: armed, but '$key' in $file is empty or still a PLACEHOLDER" >&2
                  bad=1
                  ;;
              esac
            done
            return "$bad"
          }

          missing=0
          check "$secret_file" "secret file" TOUCHBASE_SENDER_NAME TOUCHBASE_SENDER_LINES PINGEN2_CLIENT_ID PINGEN2_CLIENT_SECRET PINGEN2_ORGANISATION_ID || missing=1
          check "$ai_file" "AI key file" TOUCHBASE_AI_API_KEY || missing=1

          if [ "$missing" -ne 0 ]; then
            {
              echo "touchbase: not starting: armed without its credentials. To arm it:"
              echo "  1. fill the five keys of platforms/nixos/secrets/touchbase.yaml"
              echo "  2. deploy, so the secret file is rendered from them"
              echo "  3. ai-meter-keys.service mints the AI key at boot and at a deploy"
              echo "The unit stays skipped until then (inactive, not failed). services.touchbase.dryRun = true runs it without a credential."
            } >&2
            exit 1
          fi

          echo "touchbase: armed, the secret file and the AI key are in place"
        '';
      };

      gateFile = value: if value == null then "-" else toString value;
    in
    {
      # Platform-truth catalog entry (ADR-008): unconditional, describes what
      # EXISTS platform-wide. No subdomain and no port: the daemon listens
      # nowhere. The upstream module rides this one's imports (the
      # invoices-dashboard pattern): a host that imports the layer has the
      # options, the account and the unit.
      imports = [
        inputs.touchbase.nixosModules.default
        {
          services.catalog.touchbase = {
            description = "Outbound touchpoints: occasions, gated letters staged as Pingen drafts";
            healthPath = null;
          };
        }
      ];

      options.services.touchbase.backup = {
        enable = lib.mkEnableOption "the nightly copy of the touchbase database onto the HDD pool";
      };

      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          {
            assertions = [
              {
                # The sender block is a postal address. This repository is
                # public and a unit file is world-readable, so the address
                # lives in the sops file alone; a host that cannot render it
                # has no business arming the daemon.
                assertion = cfg.dryRun || cfg.environmentFile != null;
                message = "services.touchbase.dryRun = false needs the secret file (services.touchbase.environmentFile): the sender block and the Pingen credentials are never typed into Nix. This host does not render it (the sops module is missing).";
              }
              {
                # The timer must keep a boot-settled trigger (the
                # home-assistant-backup contract): a Persistent catch-up
                # fires a few seconds into the boot and loses to a slow pool
                # device.
                assertion =
                  !cfg.backup.enable
                  || (config.systemd.timers.${backupUnit}.timerConfig.OnBootSec or null) == "10min";
                message = "${backupUnit}.timer: OnBootSec must stay 10min (docs/agents/systemd.md)";
              }
              {
                # The copy runs as the database's owner: as root it cannot
                # write the sidecars a closed write-ahead-log database needs
                # on first open, and with CAP_DAC_OVERRIDE it leaves
                # root-owned sidecars the daemon cannot write (the failure
                # of 2026-12-15 22:14:51, home-assistant-backup).
                assertion =
                  !cfg.backup.enable || config.systemd.services.${backupUnit}.serviceConfig.User == "touchbase";
                message = "${backupUnit}.service must run as touchbase, the database's owner (2026-12-15)";
              }
            ];

            services.touchbase = {
              package = inputs.touchbase.packages.${pkgs.stdenv.hostPlatform.system}.default;
              # A store path on the command line: upstream's default is a
              # bare name, and the PATH of a unit is not the system's. By
              # name, because the package declares no meta.mainProgram.
              pingenCli =
                lib.getExe' inputs.pingen-spike.packages.${pkgs.stdenv.hostPlatform.system}.default
                  "pingen-spike";
              # A dry run until the owner arms the daemon: the default of
              # upstream's option is false.
              dryRun = lib.mkDefault true;
              senderName = senderPlaceholder;
              senderLines = [ senderPlaceholder ];
              # The secret file: the sops template on a host that renders
              # it, nothing anywhere else. mkDefault, so a test can point
              # the unit at a fixture.
              environmentFile = lib.mkIf (options ? sops.templates) (
                lib.mkDefault config.sops.templates."touchbase-env".path
              );
            };

            systemd = lib.mkMerge [
              {
                services.touchbase = {
                  # The AI route needs the minted key: at boot the proxy is
                  # ordered after the mint, and at a switch that changes the
                  # mint (a new client) this unit starts after its rerun.
                  after = lib.optionals aiMeterEnabled [
                    "ai-meter-keys.service"
                    "ai-meter.service"
                  ];
                  wants = lib.optionals aiMeterEnabled [ "ai-meter.service" ];
                  startLimitBurst = 5;
                  startLimitIntervalSec = 300;
                  inherit onFailure;
                  # Upstream prints the sender options here. Replaced: a
                  # sender block typed into Nix would land in a public
                  # repository and in a world-readable unit file, so the
                  # daemon reads the sender from the secret file and this
                  # environment carries only what is no secret.
                  environment = lib.mkForce (
                    {
                      TOUCHBASE_DB = dbPath;
                    }
                    // lib.optionalAttrs aiMeterEnabled {
                      TOUCHBASE_AI_BASE_URL = "http://127.0.0.1:${toString ports.ai-meter}/v1/llama-chat";
                      TOUCHBASE_AI_MODEL = aiModel;
                    }
                  );
                  serviceConfig = lib.mkMerge [
                    {
                      ExecCondition = lib.escapeShellArgs [
                        (lib.getExe armingGate)
                        (if cfg.dryRun then "1" else "0")
                        (gateFile cfg.environmentFile)
                        (if aiMeterEnabled then aiEnvFile else "-")
                      ];
                      # One list for both files (mkForce replaces upstream's
                      # one-entry list): the secret file through upstream's
                      # option, the AI key minted at run time.
                      EnvironmentFile = lib.mkForce (
                        lib.optionals (cfg.environmentFile != null) [ cfg.environmentFile ]
                        ++ lib.optionals aiMeterEnabled [ aiEnvFile ]
                      );
                      # Names, addresses and letter drafts: the state
                      # directory is upstream's (StateDirectory), its mode
                      # is not, and upstream leaves it world-listable.
                      StateDirectoryMode = "0700";
                      # Upstream names the staging directory in ReadWritePaths
                      # and nothing creates it before the unit: on a first
                      # start the namespace of the first process fails, and
                      # systemd reads that as a condition not met (inactive,
                      # Result=exec-condition, forever; found by the VM test,
                      # 2026-12-25). A state directory is made first.
                      StateDirectory = lib.mkForce [
                        "touchbase"
                        "touchbase/staging"
                      ];
                    }
                    (harden { })
                    (serviceDefaults { })
                    ioTier.background
                  ];
                };
              }
              # The nightly copy of the event store onto the pool, as the
              # database's owner (the two assertions above).
              (lib.mkIf cfg.backup.enable (
                lib.mkMerge [
                  {
                    services."${backupUnit}-dir" = mkPoolDirUnit {
                      description = "Create the touchbase backup directory on the HDD pool";
                      directory = backupDir;
                      owner = "touchbase";
                    };
                  }
                  (mkSqliteBackupUnit {
                    inherit pkgs;
                    name = backupUnit;
                    description = "touchbase DB backup (online sqlite .backup)";
                    inherit dbPath backupDir;
                    prefix = "touchbase-db-";
                    retentionDays = 14;
                    # 02:20 sits between browser-history (02:15) and
                    # audiblesync (02:35), before restic-app-dumps (05:45)
                    # reads the directory.
                    startAt = {
                      OnCalendar = "*-*-* 02:20:00";
                      RandomizedDelaySec = "3min";
                      OnBootSec = "10min";
                    };
                    serviceDeps = [
                      "touchbase.service"
                      "${backupUnit}-dir.service"
                    ];
                    timerAfter = [ "mnt-pool.mount" ];
                    onFailureDeps = onFailure;
                    extraServiceConfig = [
                      ioTier.background
                      { User = "touchbase"; }
                    ];
                  })
                ]
              ))
            ];
          }
          # The metered route to the local brain: on a host that runs the
          # proxy, touchbase is one of its clients and the mint writes
          # TOUCHBASE_AI_API_KEY into aiEnvFile for the service account.
          # Its own element: the block exists only where the option does.
          (lib.optionalAttrs (options ? services.ai-meter.clients) {
            services.ai-meter.clients.touchbase = lib.mkIf config.services.ai-meter.enable {
              user = "touchbase";
              envKey = "TOUCHBASE_AI_API_KEY";
            };
          })
          # Service-integration registry entry: no page and no listener,
          # so no vHost, no tile and no Gatus check. It carries the liveness
          # metric and, on a host with the pool, the backup freshness row.
          (lib.optionalAttrs (options ? services.integration) {
            services.integration.touchbase = {
              enable = true;
              vHost.layer = "none";
              backup =
                if cfg.backup.enable then
                  {
                    directory = backupDir;
                    filePattern = "touchbase-db-*.sqlite";
                    maxAgeHours = 25;
                  }
                else
                  null;
              monitored = true;
            };
          })
          # The nightly restic pass over the pool's dump directories. The
          # module-list condition stays alone at this level and the config
          # condition goes one level down: a top-level condition that mixes
          # both recurses (2026-12-15, platforms/nixos/broadwell).
          (lib.optionalAttrs (options ? services.restic-app-dumps) {
            services.restic-app-dumps.extraPaths = lib.mkIf cfg.backup.enable [ backupDir ];
          })
        ]
      );
    };
}
