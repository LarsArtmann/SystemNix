# Runbook: docs/services/hydra.md
# Hydra — the Nix CI server (NixOS/hydra) of this host. It builds every
# repository declared in `services.hydra-ci.jobsets` from its Forgejo
# mirror, reports each build as a commit status back to Forgejo and shows
# the state of all of them on hydra.<domain>. This file is the SystemNix
# layer over nixpkgs `services.hydra` and `services.hydra-builder`: every
# option those modules declare is set here, never re-declared.
#
# The load-bearing choice (proven live 2026-12-15): each jobset is a plain
# jobset whose `src` input is the repository and whose expression
# (`_hydra-scripts.nix` jobExpression) reads the flake from that store
# path. Hydra's default `restrict-eval` refuses every flake that has an
# input, so the evaluator runs with `allow_unrestricted_eval`; flake
# jobsets (type 1) cannot post commit statuses at all.
_: {
  flake.nixosModules.hydra =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.hydra-ci;
      inherit (import ../../../lib/default.nix lib)
        harden
        mkPoolDirUnit
        mkStateDir
        serviceOneshotDefaults
        onFailure
        ioTier
        ports
        mkOidcGate
        ;
      domain = config.networking.domain;
      hydraLocalUrl = "http://127.0.0.1:${toString ports.hydra}";
      forgejoLocalUrl = cfg.forgejoLocalUrl;
      forgejoPublicUrl = cfg.forgejoUrl;
      forgejoStateDir = config.services.forgejo.stateDir;
      stateDir = "/var/lib/hydra";
      secretsDir = "${stateDir}/secrets";
      evaluatorDir = "${stateDir}/evaluator";
      gitCredentialsFile = "${evaluatorDir}/git-credentials";
      builderTokenFile = "${secretsDir}/builder.token";
      pocketIdSecret = "${
        config.services.pocket-id.dataDir or "/var/lib/pocket-id"
      }/client-secrets/${cfg.oidc.clientId}";
      enableOidc = cfg.oidc.enable && config.services.pocket-id-config.provision.enable;
      oidcGate = mkOidcGate {
        inherit pkgs domain;
        serviceName = "hydra-server";
      };
      grpcPort = ports.hydra-queue-runner-grpc;
      forgejoRewrites = lib.mapAttrsToList (github: forgejo: "${github} ${forgejo}") cfg.forgejoMirrors;
      scripts = import ./_hydra-scripts.nix {
        inherit lib pkgs;
        inherit (cfg) forgejoUser;
        forgejoScheme = lib.head (lib.splitString "://" cfg.forgejoUrl);
        inherit
          forgejoRewrites
          forgejoPublicUrl
          forgejoLocalUrl
          forgejoStateDir
          secretsDir
          evaluatorDir
          gitCredentialsFile
          ;
        forgejoPackage = config.services.forgejo.package;
      };
      ops = import ./_hydra-ops.nix {
        inherit lib pkgs;
        inherit forgejoLocalUrl hydraLocalUrl secretsDir;
        pocketIdDataDir = config.services.pocket-id.dataDir or "/var/lib/pocket-id";
        backupDir = cfg.backup.dir;
        # Read as upstream's hydra-check-space reads it: there is no option
        # for the store's directory.
        storeDir = "/nix/store";
        postgresqlPackage = config.services.postgresql.package;
        hydraCreateUser = "${pkgs.hydra}/bin/hydra-create-user";
      };
      # The fetch worker reads Hydra's config, and Config::General dies on an
      # include it cannot see (the evaluator's namespace hides the secrets
      # directory: "exited while fetching", no other message, VM test
      # 2026-12-16). The evaluator verifies no webhooks and posts no
      # statuses, so it gets a copy of the config without the two includes.
      evaluatorConf = pkgs.writeText "hydra-evaluator.conf" (
        lib.concatStringsSep "\n" (
          lib.filter (line: !lib.hasInfix "Include ${secretsDir}/" line) (
            lib.splitString "\n" config.services.hydra.extraConfig
          )
        )
      );
      # An input of every jobset that names the evaluator's own program and
      # settings. The evaluator reuses the newest evaluation while the input
      # hash is the same, whether or not that evaluation errored
      # (`previous.hash == hash`, evaluate.rs of the pinned Hydra), so an
      # error whose cause sits in the evaluator (its nix settings, its
      # version) outlives the repair until a source input moves. On 2026-12-19
      # the evaluation jobset stayed red for six hours after its cause was
      # repaired, because nothing of the flake had changed. Three store
      # paths: each changes when its file changes, and none is a secret.
      evaluatorFingerprint = lib.concatStringsSep " " [
        (toString config.services.hydra.evaluatorPackage)
        (toString config.environment.etc."hydra/evaluator.toml".source)
        evaluatorConf
      ];
      jobsetById = lib.genAttrs (map (js: js.name) cfg.jobsets) (
        name: lib.findFirst (js: js.name == name) (throw "hydra: no jobset ${name}") cfg.jobsets
      );
      jobsetSpec = js: {
        description = "${js.repo} ${js.branch}: flake ${js.kind} (${js.system}) from the Forgejo mirror";
        checkinterval = toString js.checkinterval;
        enabled = "1";
        visible = "1";
        keepnr = toString js.keepnr;
        type = 0;
        nixexprinput = "hydraExprs";
        nixexprpath = "jobs.nix";
        inputs = {
          hydraExprs = {
            type = "path";
            value = toString scripts.jobExpression;
          };
          src = {
            type = "git";
            value = "${forgejoPublicUrl}/${js.repo}.git ${js.branch}";
          };
          system = {
            type = "string";
            value = js.system;
          };
          kind = {
            type = "string";
            value = js.kind;
          };
          only = {
            type = "string";
            value = lib.concatStringsSep " " js.only;
          };
          gitea_repo_name = {
            type = "string";
            value = lib.last (lib.splitString "/" js.repo);
          };
          gitea_repo_owner = {
            type = "string";
            value = lib.head (lib.splitString "/" js.repo);
          };
          gitea_status_repo = {
            type = "string";
            value = "src";
          };
          gitea_http_url = {
            type = "string";
            value = forgejoLocalUrl;
          };
          evaluatorFingerprint = {
            type = "string";
            value = evaluatorFingerprint;
          };
        };
      };
      jobsetSpecs = lib.mapAttrs (
        name: js: toString (pkgs.writeText "hydra-jobset-${name}.json" (builtins.toJSON (jobsetSpec js)))
      ) jobsetById;
      jobsetEnv = lib.concatStringsSep " " (
        lib.mapAttrsToList (name: file: "${name}=${file}") jobsetSpecs
      );
      giteaOwners = lib.unique (map (js: lib.head (lib.splitString "/" js.repo)) cfg.jobsets);
      webhookRepos = lib.concatStringsSep " " (map (js: js.repo) cfg.jobsets);
      textfileDir = "/var/lib/prometheus-node-exporter/textfile_collectors";
      hydraEnv = {
        HYDRA_DATABASE_URL = lib.replaceStrings [ "%" ] [ "%%" ] config.services.hydra.dbUrl;
        HYDRA_CONFIG = "${stateDir}/hydra.conf";
        HYDRA_DATA = stateDir;
      };
      longRunningLimits = {
        startLimitBurst = 5;
        startLimitIntervalSec = 300;
      };
    in
    {
      # Platform-truth catalog entry (ADR-008, miniflux idiom): requires
      # nixosModules.catalog, which every host imports; a missing import
      # fails loudly at eval, which is the point.
      imports = [
        (lib.mkIf cfg.enable {
          services.catalog.hydra = {
            subdomain = "hydra";
            port = ports.hydra;
            description = "Nix CI (Hydra): builds every declared repository from its Forgejo mirror and reports each build as a commit status";
            healthPath = "/";
          };
        })
      ];

      options.services.hydra-ci = {
        enable = lib.mkEnableOption "Hydra CI (server, evaluator, queue runner and a local builder) wired to Forgejo";

        forgejoUser = lib.mkOption {
          type = lib.types.str;
          default = config.users.primaryUser;
          description = "The Forgejo user whose access tokens Hydra uses.";
        };

        forgejoUrl = lib.mkOption {
          type = lib.types.strMatching "https?://.+";
          default = "https://forgejo.${domain}";
          description = "The URL git clones from (also the credential host and the webhook match key).";
        };

        forgejoLocalUrl = lib.mkOption {
          type = lib.types.strMatching "https?://.+";
          default = "http://127.0.0.1:${toString ports.forgejo}";
          description = "The Forgejo API as reached from this host, without DNS or TLS.";
        };

        forgejoMirrors = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          default = { };
          example = {
            LarsArtmann = "lars";
          };
          description = "GitHub owner to Forgejo owner: git-type flake inputs of these GitHub owners are fetched from their Forgejo mirrors instead of GitHub.";
        };

        jobsets = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                name = lib.mkOption { type = lib.types.strMatching "[A-Za-z][-A-Za-z0-9_]*"; };
                repo = lib.mkOption {
                  type = lib.types.strMatching "[-A-Za-z0-9_.]+/[-A-Za-z0-9_.]+";
                  description = "owner/repo on Forgejo";
                };
                branch = lib.mkOption {
                  type = lib.types.str;
                  default = "master";
                };
                kind = lib.mkOption {
                  type = lib.types.enum [
                    "auto"
                    "checks"
                    "hydraJobs"
                    "hosts"
                    "hostEvaluations"
                  ];
                  default = "auto";
                  description = "`auto` builds hydraJobs or checks of the flake; `hosts` builds the system toplevel of every nixosConfiguration; `hostEvaluations` only instantiates that toplevel of every nixosConfiguration and darwinConfiguration (one job per host, named <host>-evaluates, whose output is the path of the system derivation it proved) and builds none of it.";
                };
                only = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [ ];
                  description = "Restrict the jobset to these attribute names (empty: all).";
                };
                system = lib.mkOption {
                  type = lib.types.str;
                  default = "x86_64-linux";
                };
                checkinterval = lib.mkOption {
                  type = lib.types.ints.positive;
                  default = 300;
                };
                keepnr = lib.mkOption {
                  type = lib.types.ints.positive;
                  default = 3;
                };
              };
            }
          );
          default = [ ];
          description = "Repositories Hydra builds, one jobset each.";
        };

        project = lib.mkOption {
          type = lib.types.strMatching "[A-Za-z][-A-Za-z0-9_]*";
          default = "flakes";
          description = "The Hydra project that holds every declared jobset.";
        };

        oidc = {
          enable = lib.mkEnableOption "sign-in through Pocket ID (Hydra's native OIDC)" // {
            default = true;
          };
          clientId = lib.mkOption {
            type = lib.types.str;
            default = "hydra";
          };
          adminUsername = lib.mkOption {
            type = lib.types.str;
            default = config.users.primaryUser;
            description = "The Pocket ID user that becomes Hydra's administrator at its first sign-in.";
          };
        };

        builder = {
          maxJobs = lib.mkOption {
            type = lib.types.ints.positive;
            default = 2;
          };
          ioPsiThreshold = lib.mkOption {
            type = lib.types.nullOr lib.types.float;
            default = 60.0;
            description = "IO pressure (the `full` line of /proc/pressure/io, 10 second average) above which the builder schedules no new job; null disables the gate.";
          };
          storeFreePercentFloor = lib.mkOption {
            type = lib.types.numbers.nonnegative;
            default = 3.0;
            description = ''
              Free space of the nix store, in percent of its size, below
              which the builder schedules no build. The builder compares
              the blocks a non-root user can still get against this floor
              and logs nothing when it refuses, so every build waits
              forever. Upstream's 10 suits a small store; this host's
              store had 93 of 928 GB free on 2026-12-19, and Hydra built
              nothing from 2026-12-17 to that day. Three percent of it is
              28 GB; §30 of the deploy battery prints both numbers.
            '';
          };
        };

        nixKeepBuildClosure = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Whether the nix daemon's garbage collector keeps the build-time
            closure of every live path (`nix.settings.keep-outputs`, with
            `keep-derivations`, which is on by default). Upstream's Hydra
            module turns it on for the WHOLE host: every path that was only
            needed to build something live stays, so a nightly
            `nix-collect-garbage --delete-older-than` run reclaims less
            (this repository removed the setting for that reason,
            docs/archive/NIX-REVIEW.md; the 2026-09-29 GC-eviction row lists
            it as one candidate fix, and no decision was taken). Hydra keeps
            what it must through its own roots (`hydra-update-gc-roots`),
            so this layer leaves the host's semantics as they were unless
            this is set.
          '';
        };

        backup = {
          enable = lib.mkEnableOption "the nightly Hydra database dump" // {
            default = true;
          };
          dir = lib.mkOption {
            type = lib.types.path;
            default = "/mnt/pool/backups/hydra";
          };
        };
      };
      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          {
            assertions = [
              {
                assertion = lib.length (lib.unique (map (js: js.name) cfg.jobsets)) == lib.length cfg.jobsets;
                message = "services.hydra-ci.jobsets: names must be unique";
              }
              {
                assertion = cfg.jobsets != [ ] -> config.services.forgejo.enable;
                message = "services.hydra-ci.jobsets needs services.forgejo (every jobset is fetched from, and reports to, Forgejo)";
              }
              {
                assertion = builtins.elem "flakes" config.nix.settings.experimental-features;
                message = "services.hydra-ci needs the flakes feature on the nix daemon (nix.settings.experimental-features): every jobset evaluates a flake";
              }
            ];
            # Upstream's module sets this to true for the whole host; the
            # option says what that costs and leaves the host's semantics
            # alone by default.
            nix.settings.keep-outputs = lib.mkForce cfg.nixKeepBuildClosure;
            services.hydra = {
              enable = true;
              package = pkgs.hydra;
              hydraURL = "https://hydra.${domain}";
              notificationSender = "hydra@${domain}";
              listenHost = "127.0.0.1";
              port = ports.hydra;
              useSubstitutes = true;
              ws.enable = false;
              queueRunner = {
                rest.address = "127.0.0.1";
                rest.port = ports.hydra-queue-runner;
                grpc.address = "127.0.0.1";
                grpc.port = grpcPort;
                settings.tokenPaths = [ builderTokenFile ];
              };
              evaluatorSettings = {
                allow_unrestricted_eval = true;
                # The 2026-12-19 hydra jump (patchedHydra removed: the pinned
                # nixpkgs source carried verify_nbf upstream) flipped the
                # evaluator's default for import-from-derivation from allowed
                # to disabled. monitor365 needs it structurally: crane reads
                # Cargo.lock out of its assembled prepared-source at eval,
                # which cannot be restructured in-tree. geometrikks' own IFD
                # was eliminated instead (uv2nix workspace metadata vendored
                # under pkgs/geometrikks-metadata/). Without the allowance
                # every systemnix-evaluates eval dies with "cannot build
                # ...-prepared-source.drv^out during evaluation" and the
                # jobset's builds and commit statuses stop.
                allow_import_from_derivation = true;
                evaluator_max_memory_size = 24576;
                max_concurrent_evals = 1;
                eval_timeout = 7200;
              };
              extraConfig = ''
                <webhooks>
                  Include ${secretsDir}/webhooks.conf
                </webhooks>
                <gitea_authorization>
                  Include ${secretsDir}/gitea_authorization.conf
                </gitea_authorization>
                ${lib.optionalString enableOidc ''
                  <oidc>
                    <provider pocket-id>
                      display_name = "Pocket ID"
                      discovery_url = "https://auth.${domain}/.well-known/openid-configuration"
                      client_id = "${cfg.oidc.clientId}"
                      client_secret_file = "/run/credentials/hydra-server.service/hydra-oidc-secret"
                      require_nbf = 0
                      ca_file = "/etc/ssl/certs/ca-certificates.crt"
                    </provider>
                  </oidc>
                ''}
              '';
            };
            services.hydra-builder = {
              enable = true;
              queueRunnerAddr = "http://127.0.0.1:${toString grpcPort}";
              authorizationFile = builderTokenFile;
              settings = {
                inherit (cfg.builder) maxJobs ioPsiThreshold;
                # The floor of the `storeFreePercentFloor` option.
                storeAvailThreshold = cfg.builder.storeFreePercentFloor;
                buildCores = config.nix.settings.cores;
                # This host idles at a load average of 100 to 250 under its
                # agent sessions; upstream's default of 8 would never schedule.
                load1Threshold = 100000.0;
                useSubstitutes = true;
                systems = [ "x86_64-linux" ];
              };
            };
            # Three host secrets, generated once by root and never rewritten.
            systemd.services.hydra-secrets = {
              description = "Generate the host secrets of Hydra";
              before = [
                "hydra-server.service"
                "hydra-notify.service"
                "hydra-evaluator.service"
                "hydra-queue-runner.service"
                "hydra-builder.service"
                "hydra-provision.service"
              ];
              wantedBy = [ "late-applications.target" ];
              serviceConfig = lib.mkMerge [
                {
                  Type = "oneshot";
                  RemainAfterExit = true;
                  ExecStart = lib.getExe scripts.secrets;
                }
                (harden {
                  MemoryMax = "128M";
                  CapabilityBoundingSet = "CAP_CHOWN CAP_FOWNER CAP_DAC_OVERRIDE";
                })
                (serviceOneshotDefaults { })
                ioTier.background
              ];
            };

            # The two Forgejo tokens (read-only for fetching, repository write for
            # statuses and webhooks), minted by the Forgejo CLI like the
            # forgejo-hermes-token precedent; the root half installs them.
            systemd.services.hydra-forgejo-token = lib.mkIf config.services.forgejo.enable {
              description = "Mint the Forgejo access tokens of Hydra";
              after = [
                "forgejo.service"
                "hydra-init.service"
              ];
              wants = [ "forgejo.service" ];
              wantedBy = [ "forgejo.service" ];
              restartTriggers = [ (lib.getExe scripts.forgejoToken) ];
              serviceConfig = lib.mkMerge [
                {
                  Type = "oneshot";
                  User = "forgejo";
                  Group = "forgejo";
                  RemainAfterExit = true;
                  ExecStart = lib.getExe scripts.forgejoToken;
                  TimeoutStartSec = "2min";
                  ExecStartPost = "+" + lib.getExe (scripts.forgejoTokenDeliver giteaOwners);
                  Environment = [ "FORGEJO_WORK_DIR=${forgejoStateDir}" ];
                }
                (harden { MemoryMax = "256M"; })
              ];
            };

            # Converger: admin account, project, jobsets, webhooks, admin role.
            systemd.services.hydra-provision = lib.mkIf (cfg.jobsets != [ ]) {
              description = "Declare Hydra's project, jobsets, Forgejo webhooks and the owner's admin role";
              after = [
                "hydra-server.service"
                "hydra-secrets.service"
                "hydra-forgejo-token.service"
                "forgejo.service"
              ];
              wants = [
                "hydra-secrets.service"
                "hydra-forgejo-token.service"
                "forgejo.service"
              ];
              wantedBy = [ "late-applications.target" ];
              restartTriggers = [ (lib.getExe ops.provision) ] ++ lib.attrValues jobsetSpecs;
              environment = hydraEnv // {
                HYDRA_PROJECT = cfg.project;
                HYDRA_JOBSET_SPECS = jobsetEnv;
                WEBHOOK_REPOS = webhookRepos;
                PROVISION_USER = "hydra-provision";
                PROVISION_EMAIL = "hydra-provision@${domain}";
              };
              serviceConfig = lib.mkMerge [
                {
                  Type = "oneshot";
                  User = "hydra";
                  Group = "hydra";
                  RuntimeDirectory = "hydra-provision";
                  RuntimeDirectoryMode = "0750";
                  ExecStartPre = [
                    "${lib.getExe ops.waitServer} ${hydraLocalUrl}/"
                    "+${lib.getExe ops.resolvePocketIdSub} ${cfg.oidc.adminUsername}"
                  ];
                  ExecStart = lib.getExe ops.provision;
                }
                (harden { MemoryMax = "512M"; })
                (serviceOneshotDefaults { })
                ioTier.background
              ];
            };
            systemd.timers.hydra-provision = lib.mkIf (cfg.jobsets != [ ]) {
              description = "Re-run the Hydra provisioner (webhooks and the admin grant land late)";
              wantedBy = [ "timers.target" ];
              timerConfig = {
                OnBootSec = "20min";
                OnUnitActiveSec = "15min";
              };
            };
            # The upstream units: everything that waits on Forgejo, Pocket ID or
            # the generated secrets starts from late-applications (never after
            # multi-user, the ordering-cycle rule), under an io tier and a
            # ceiling. Sandboxing stays what upstream ships: these units chown,
            # run git and talk to the nix daemon.
            systemd.services.hydra-server = {
              wantedBy = lib.mkForce [ "late-applications.target" ];
              after = [
                "hydra-secrets.service"
                "hydra-forgejo-token.service"
              ]
              ++ oidcGate.after;
              inherit (oidcGate) wants;
              inherit onFailure;
              serviceConfig = lib.mkMerge [
                { MemoryMax = "2G"; }
                ioTier.service
                (lib.optionalAttrs enableOidc {
                  LoadCredential = [ "hydra-oidc-secret:${pocketIdSecret}" ];
                })
              ];
              inherit (longRunningLimits) startLimitBurst startLimitIntervalSec;
            };
            systemd.services.hydra-evaluator = {
              wantedBy = lib.mkForce [ "late-applications.target" ];
              after = [
                "hydra-secrets.service"
                "hydra-forgejo-token.service"
              ];
              wants = [ "hydra-forgejo-token.service" ];
              inherit onFailure;
              environment.GIT_CONFIG_GLOBAL = toString scripts.gitConfig;
              environment.HYDRA_CONFIG = lib.mkForce (toString evaluatorConf);
              serviceConfig = lib.mkMerge [
                {
                  MemoryMax = "32G";
                  CPUQuota = "400%";
                  # Evaluations run without restrict-eval: hide the write token
                  # and the provisioner password from every evaluated flake.
                  InaccessiblePaths = [ secretsDir ];
                  # The evaluator ends with status 1 when it is stopped (its
                  # "received SIGTERM, exiting"), so every deploy's restart
                  # fired the failure toast. An evaluator that keeps dying
                  # still trips the start limit and alerts through it.
                  SuccessExitStatus = [ 1 ];
                }
                ioTier.build
              ];
              inherit (longRunningLimits) startLimitBurst startLimitIntervalSec;
            };
            systemd.services.hydra-queue-runner = {
              wantedBy = lib.mkForce [ "late-applications.target" ];
              after = [ "hydra-secrets.service" ];
              wants = [ "hydra-secrets.service" ];
              inherit onFailure;
              serviceConfig = lib.mkMerge [
                { MemoryMax = "8G"; }
                ioTier.build
              ];
              inherit (longRunningLimits) startLimitBurst startLimitIntervalSec;
            };
            systemd.services.hydra-notify = {
              wantedBy = lib.mkForce [ "late-applications.target" ];
              after = [
                "hydra-secrets.service"
                "hydra-forgejo-token.service"
              ];
              wants = [
                "hydra-secrets.service"
                "hydra-forgejo-token.service"
              ];
              inherit onFailure;
              serviceConfig = lib.mkMerge [
                { MemoryMax = "1G"; }
                ioTier.background
              ];
              inherit (longRunningLimits) startLimitBurst startLimitIntervalSec;
            };
            systemd.services.hydra-builder = {
              wantedBy = lib.mkForce [ "late-applications.target" ];
              after = [ "hydra-secrets.service" ];
              wants = [ "hydra-secrets.service" ];
              inherit onFailure;
              serviceConfig = lib.mkMerge [
                ioTier.build
              ];
              inherit (longRunningLimits) startLimitBurst startLimitIntervalSec;
            };
            # Outbound statistics of the public NixOS instance: not ours to feed.
            systemd.services.hydra-send-stats.wantedBy = lib.mkForce [ ];
            # Hydra's own units carry their environment; no user shell needs it.
            environment.variables = {
              HYDRA_DATABASE_URL = lib.mkForce null;
              HYDRA_CONFIG = lib.mkForce null;
              HYDRA_DATA = lib.mkForce null;
            };

            # Forgejo refuses webhook targets on loopback by default.
            services.forgejo.settings.webhook.ALLOWED_HOST_LIST = lib.mkIf (
              cfg.jobsets != [ ]
            ) "external,loopback";

            systemd.services.hydra-init = {
              inherit onFailure;
              inherit (longRunningLimits) startLimitBurst startLimitIntervalSec;
              serviceConfig = lib.mkMerge [
                { TimeoutStartSec = "5min"; }
                ioTier.background
              ];
            };

            # Database gauges and the queue runner's liveness as a textfile
            # collector (parca-metrics pattern).
            systemd.tmpfiles.rules = [ (mkStateDir textfileDir "1777" "nobody" "nogroup") ];
            systemd.services.hydra-metrics = {
              description = "Hydra evaluation, build and queue gauges";
              after = [ "hydra-server.service" ];
              inherit onFailure;
              serviceConfig = lib.mkMerge [
                (harden { MemoryMax = "256M"; })
                (serviceOneshotDefaults { })
                {
                  # A run-once collector: without the type the unit is `simple`,
                  # `systemctl start` returns before the file exists and five hand
                  # starts in ten seconds hit the start limit.
                  Type = "oneshot";
                  User = "hydra";
                  Group = "hydra";
                  ExecStart = lib.getExe ops.metrics;
                  Environment = [
                    "METRICS_DIR=${textfileDir}"
                    "QUEUE_RUNNER_REST_PORT=${toString ports.hydra-queue-runner}"
                  ];
                  ReadWritePaths = [ textfileDir ];
                }
                ioTier.background
              ];
            };
            systemd.timers.hydra-metrics = {
              description = "Run the Hydra metrics collector";
              wantedBy = [ "timers.target" ];
              timerConfig = {
                OnActiveSec = "5min";
                OnUnitActiveSec = "5min";
              };
            };

            systemd.services.hydra-backup-dir = lib.mkIf cfg.backup.enable (mkPoolDirUnit {
              description = "Create Hydra backup directory on the HDD pool";
              directory = cfg.backup.dir;
              owner = "postgres";
            });
            # Nightly dump of the database onto the pool (miniflux pattern).
            systemd.services.hydra-backup = lib.mkIf cfg.backup.enable {
              description = "Dump the Hydra database";
              after = [
                "postgresql.target"
                "hydra-backup-dir.service"
              ];
              wants = [
                "hydra-backup-dir.service"
                "postgresql.target"
              ];
              unitConfig.RequiresMountsFor = [ cfg.backup.dir ];
              inherit onFailure;
              serviceConfig = lib.mkMerge [
                (serviceOneshotDefaults { })
                {
                  Type = "oneshot";
                  User = "postgres";
                  Group = "postgres";
                  ExecStart = ops.backup;
                  ReadWritePaths = [ cfg.backup.dir ];
                }
                ioTier.background
              ];
            };
            systemd.timers.hydra-backup = lib.mkIf cfg.backup.enable {
              description = "Nightly Hydra database dump";
              wantedBy = [ "timers.target" ];
              after = [ "mnt-pool.mount" ];
              timerConfig = {
                # 02:50: after miniflux (02:45), before cv (03:17).
                OnCalendar = "*-*-* 02:50:00";
                RandomizedDelaySec = "10min";
                Persistent = true;
                OnBootSec = "10min";
              };
            };

            # Dashboard tile, vHost (plain: Hydra signs users in itself through
            # Pocket ID), DNS name, Gatus checks, OIDC client, backup freshness.
            services.integration.hydra = lib.optionalAttrs (options ? services.integration) {
              subdomain = "hydra";
              port = ports.hydra;
              unit = "hydra-server";
              vHost.layer = "plain";
              checks = [
                {
                  name = "Hydra";
                  path = "/";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 3000"
                  ];
                }
                {
                  name = "Hydra Webhook Endpoint Rejects Unsigned Pushes";
                  path = "/api/push-gitea";
                  method = "POST";
                  # Each probe is a refused request in Hydra's own log: rarely.
                  interval = "5m";
                  conditions = [ "[STATUS] == 401" ];
                }
              ];
              homepage = {
                name = "Hydra";
                group = "Development";
                description = "Nix CI (builds every push, reports to Forgejo)";
                icon = "hydra.png";
              };
              backup = lib.mkIf cfg.backup.enable {
                directory = cfg.backup.dir;
                filePattern = "hydra-*.dump";
                maxAgeHours = 30;
              };
              oidc = lib.optionalAttrs enableOidc {
                name = "Hydra";
                clientId = cfg.oidc.clientId;
                launchURL = "https://hydra.${domain}";
                callbackURLs = [ "https://hydra.${domain}/oidc-callback/pocket-id" ];
                pkceEnabled = true;
              };
            };
          }
          # hydra-backup-dir comes from mkPoolDirUnit (one mkdir at boot, no tier
          # by design). The gRPC listener is a token-authenticated loopback socket
          # between two local units and follows the builder's health.
          (lib.optionalAttrs (options ? services.gatus-coverage-audit) {
            services.gatus-coverage-audit.allowPorts = [ ports.hydra-queue-runner-grpc ];
          })
        ]
      );
    };
}
