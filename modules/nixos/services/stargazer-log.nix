# Runbook: docs/services/stargazer-log.md
#
# stargazer-log (github:LarsArtmann/stargazer-log): the GitHub stars log of
# the fleet's public repositories. One Go binary, `stargazer-log serve`: a
# dashboard of every stargazer of the owner's public repositories and the
# JSON census behind it (`/api/stars`), swept from the GitHub API behind a
# ten-minute TTL and kept in memory. The upstream flake exports packages
# only, so the unit is authored here (lead-engine pattern) and consumes
# inputs.stargazer-log.packages.<system>.default.
#
# NO STATE: the census is a regenerable copy of what the GitHub API answers
# (a sweep rebuilds it whole), so the unit has no directory, runs under a
# dynamic user and keeps nothing. No backup unit and no registry `backup`
# block.
#
# DEPLOYMENT CONTRACT: a loopback unit (127.0.0.1:<port>); Caddy is the LAN
# door. The dashboard has no sign-in of its own and POST /api/sweeps spends
# the token's rate limit, so the registry vHost is the protected layer
# (Pocket ID forward-auth for clients outside the loopback range and the LAN
# subnet; a LAN device passes without a login, as at every protected vHost).
#
# THE TOKEN (the one secret): listing stargazers answers 401 to an
# anonymous client, so without a token every sweep fails. The token is the
# sops secret `stargazer_log_github_token` (platforms/nixos/secrets/
# stargazer-log.yaml, key github_token), handed to the unit as a credential
# (LoadCredential: PID 1 reads the root-owned file before the sandbox
# starts). The launcher below exports it as GITHUB_TOKEN only when the file
# holds a real token: the secret ships as a PLACEHOLDER until the owner mints
# a fine-grained PAT, and go-github-kit sends whatever non-empty variable it
# finds as a bearer token (a placeholder would be a 401 on every request).
#
# THE SWEEP IS ON THE REQUEST PATH: `GET /` and `GET /api/stars` sweep when
# the census is older than its TTL and hold their caller until the sweep
# ends (a failed one is bounded at three minutes; the app's server answers
# a timeout after thirty). /healthz, /readyz and /health never touch the
# sweep. So the liveness check and the dashboard tile probe read /healthz,
# and only the census check pays for a sweep (runbook: "How it works").
#
# NOTIFICATIONS: Type=notify with WatchdogSec=30s, the contract the
# upstream template unit states and scripts/systemd-smoke.sh proves
# (READY=1 after the listener, WATCHDOG=1 at half the interval,
# STOPPING=1 at the drain).
{
  inputs,
  ...
}:
{
  flake.nixosModules.stargazer-log =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailure
        ioTier
        ports
        ;
      cfg = config.services.stargazer-log;

      unit = "stargazer-log";
      subdomain = "stargazer-log";
      publicHost = "${subdomain}.${config.networking.domain}";
      # Consumer-side vendorHash shim (toolchain-drift class): upstream's
      # own vendorHash.nix was keyed to an older nixpkgs go toolchain, so
      # the go-modules FOD went stale at the SAME source rev (fe0158ef) —
      # the hash tracks the toolchain, not the sources. Drop this override
      # once upstream's vendorHash.nix carries the current value (the
      # upstream edit + our lock float heal it for every consumer).
      pkg =
        inputs.stargazer-log.packages.${pkgs.stdenv.hostPlatform.system}.default.override
          {
            vendorHash = "sha256-prYyQfQHBLX7rSlZfLBDcQiJsuKEJpoS1uXONJrGJ2k=";
          };
      listen = "127.0.0.1:${toString cfg.port}";

      # Exports the token only when the credential file holds one, then
      # becomes the service (exec: one process, so READY=1 and the watchdog
      # pings come from the main PID).
      launcher = pkgs.writeShellApplication {
        name = "stargazer-log-launcher";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          token_file="''${CREDENTIALS_DIRECTORY:-}/github_token"
          if [ -r "$token_file" ]; then
            # The file is read trimmed: a credential file carries its bytes,
            # and a token with a line feed is a 401 nobody can see.
            token="$(tr -d '[:space:]' <"$token_file")"
            case "$token" in
              github_pat_* | ghp_* | gho_*)
                export GITHUB_TOKEN="$token"
                ;;
              *)
                echo "stargazer-log: the token file holds no GitHub token (the sops key github_token is a placeholder until the owner sets it); every sweep will fail with 401 until then" >&2
                ;;
            esac
          fi
          exec "$@"
        '';
      };
    in
    {
      # Platform-truth catalog entry (ADR-008): unconditional, describes what
      # EXISTS platform-wide.
      imports = [
        {
          services.catalog.${unit} = {
            inherit subdomain;
            inherit (cfg) port;
            description = "GitHub stars across the fleet's public repositories";
            healthPath = "/healthz";
          };
        }
      ];

      options.services.${unit} = {
        enable = lib.mkEnableOption "stargazer-log, the GitHub stars log of the fleet's public repositories (loopback, served at the ${subdomain} vHost)";

        package = lib.mkOption {
          type = lib.types.package;
          default = pkg;
          description = "The stargazer-log package to run.";
        };

        port = lib.mkOption {
          type = lib.types.port;
          default = ports.${unit};
          description = "Loopback port of the dashboard (the registry port).";
        };

        tokenFile = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = config.sops.secrets.stargazer_log_github_token.path;
          description = ''
            The file holding the GitHub token (its bytes alone, a line feed
            is tolerated). It is loaded as a credential at the unit's start;
            null loads none, and then every sweep fails (the census API
            answers 503 until a token is set).
          '';
        };

        starsTtl = lib.mkOption {
          type = lib.types.str;
          default = "10m";
          description = "How long a swept census is served before a request sweeps again (APP_STARS_TTL, a Go duration).";
        };
      };

      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          # Service-integration registry entry: fans out to the Caddy vHost,
          # the Gatus checks and the dashboard tile. No `backup` block: the
          # census is rebuilt by every sweep (see the header). The whole path
          # sits in optionalAttrs (the registry's guard, the shape of every
          # sibling module): on a host without the integration module nothing
          # is defined, so no option is named.
          (lib.optionalAttrs (options ? services.integration) {
            services.integration.${unit} = {
              enable = true;
              inherit subdomain;
              # The bare unit name, the convention of the registry (`unitOf`
              # keys systemd.services, the otel shapes and system-health by it;
              # a ".service" suffix would name a unit that does not exist).
              inherit unit;
              inherit (cfg) port;
              # Protected layer: the dashboard has no sign-in of its own, and
              # POST /api/sweeps spends the token's rate limit. Clients outside
              # the loopback range and the LAN pass through Pocket ID
              # forward-auth; a LAN device does not. The unit binds loopback
              # only; Caddy is the LAN door.
              vHost.layer = "protected";
              checks = [
                {
                  name = "stargazer-log";
                  # The Gatus group of the forge and forgejo checks.
                  group = "Development";
                  # The liveness document of the preset spine: answered in
                  # microseconds, never behind a sweep.
                  path = "/healthz";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\"status\":\"pass\"*)"
                  ];
                  alert = "stargazer-log down: ${publicHost} no longer answers its liveness document. Check: systemctl status ${unit}, journalctl -u ${unit} -n 50.";
                }
                {
                  name = "stargazer-log census";
                  group = "Development";
                  # The census as JSON: 200 only when the sweep behind its TTL
                  # succeeded (the token was accepted, GitHub answered); a failed
                  # sweep is a 503 whatever the dashboard page shows. The first
                  # request after the TTL pays for the sweep, so the client
                  # outwaits the server's own thirty-second answer.
                  path = "/api/stars";
                  interval = "5m";
                  client.timeout = "45s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\"owner\":\"LarsArtmann\"*)"
                  ];
                  # KNOWN-RED until the owner sets the token: the secret ships
                  # as a placeholder, every sweep answers 401 until then, and
                  # a check that fails on purpose must not page. The day this
                  # check first reads green the reason is stale: drop this
                  # line and give the check its alert back (runbook: "The
                  # token").
                  knownRed = "the GitHub token is a placeholder until the owner mints a fine-grained PAT";
                }
              ];
              homepage = {
                name = "stargazer-log";
                # Beside the GitHub and Forgejo tiles: what the fleet's public
                # repositories are worth on GitHub.
                group = "Development";
                description = "GitHub stars across the fleet's public repositories";
                # The package's own mark: the brandAssets passthru rides the
                # same rev as the binary (the timesheets pattern).
                icon = "stargazer-log.svg";
                iconFile = cfg.package.brandAssets + "/mark.svg";
                # The tile probes liveness, never the page: a probe of the href
                # would sweep GitHub every ten minutes and wait out a failed
                # sweep (the llama-chat tile precedent: a 30 s probe that does
                # the backend's work).
                checkUrl = "http://127.0.0.1:${toString cfg.port}/healthz";
              };
              monitored = true;
            };
          })
          {
            systemd.services.${unit} = {
              description = "stargazer-log: the GitHub stars log of the fleet's public repositories";
              wantedBy = [ "multi-user.target" ];
              # Outbound HTTPS to api.github.com: the first request sweeps.
              after = [ "network-online.target" ];
              wants = [ "network-online.target" ];
              startLimitBurst = 5;
              startLimitIntervalSec = 300;
              inherit onFailure;
              serviceConfig = lib.mkMerge [
                {
                  # The app sends READY=1, WATCHDOG=1 (at half the interval)
                  # and STOPPING=1.
                  Type = "notify";
                  WatchdogSec = "30s";
                  # No state to own: a dynamic user, and the token as a
                  # credential (PID 1 reads the root-owned sops file).
                  DynamicUser = true;
                  LoadCredential = lib.optional (cfg.tokenFile != null) "github_token:${cfg.tokenFile}";
                  Environment = [
                    "APP_ADDR=${listen}"
                    # The production posture of the upstream template unit:
                    # the production header set and the 1 MiB body limit.
                    "APPKIT_SECURITY=standard"
                    "APP_STARS_TTL=${cfg.starsTtl}"
                  ];
                  ExecStart = "${lib.getExe launcher} ${lib.getExe cfg.package} serve";
                }
                (harden {
                  MemoryMax = "256M";
                  ProtectSystem = "strict";
                })
                (serviceDefaults { })
                ioTier.service
              ];
            };
          }
        ]
      );
    };
}
