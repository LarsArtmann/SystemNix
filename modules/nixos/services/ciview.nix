# Runbook: docs/services/ciview.md
# ciview: CI View (github:danielfrg/ciview, Apache-2.0), the overview of the
# Forgejo Actions runs of every repository of the owner: one page with the
# workflows of each repository and how their last runs went. The app keeps
# nothing (no database, no cache table, no queue): it reads the forge with a
# READ-ONLY token of the owner and holds what it read in memory.
#
# Two units, one page:
#
#   forgejo-ciview-token.service   (forgejo.nix) mints, or reuses, the token
#                                  and delivers it to /run as ciview:ciview
#   ciview.service                 ExecStartPre renders the configuration (the
#                                  owner and every organization the token
#                                  lists), then serves on loopback
#
# Caddy proxies ciview.<domain> to the loopback port: forward auth for
# clients outside the LAN, the LAN through.
{ ... }:
{
  flake.nixosModules.ciview =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.ciview;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailure
        ioTier
        ports
        ;
      domain = config.networking.domain;
      primaryUser = config.users.primaryUser;

      # Rendered at every start of the service, in its runtime directory.
      configFile = "/run/ciview/ciview.toml";

      # The token unit lives in forgejo.nix and exists only where Forgejo is
      # enabled; the viewer orders itself after it.
      forgejoEnabled = options ? services.forgejo && config.services.forgejo.enable;
      tokenUnit = lib.optional forgejoEnabled "forgejo-ciview-token.service";

      # The forge is read through its canonical HTTPS name, which is Caddy on
      # this host's LAN address: the unit's address filter admits that one
      # address beside loopback. Only a host that declares its LAN address
      # has one; anywhere else the forge is reached through loopback.
      lanIP = if options ? networking.local.lanIP then config.networking.local.lanIP else null;

      historyInRange =
        cfg.historyRuns >= 1 && cfg.historyRuns <= 100 && cfg.historyPages >= 1 && cfg.historyPages <= 20;

      # The runner scopes ciview parses (src/ci/runners.rs): the instance's
      # own runners, an organization's, or a repository's. The instance scope
      # is read through the admin endpoint, which needs the read:admin token
      # category the mint asks for.
      runnerScopeValid =
        scope:
        builtins.match "global:" scope != null
        || builtins.match "org:[A-Za-z0-9_][A-Za-z0-9._-]*" scope != null
        || builtins.match "repo:[A-Za-z0-9_][A-Za-z0-9._-]*/[A-Za-z0-9_][A-Za-z0-9._-]*" scope != null;

      # Renders the configuration file from the forge itself. The
      # organizations of the owner are what the token is allowed to list, so
      # a new organization joins at the next start without an edit here. The
      # token travels in a header file, never on a command line.
      configScript = pkgs.writeShellApplication {
        name = "ciview-write-config";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.curl
          pkgs.jq
        ];
        text = ''
          set -euo pipefail
          umask 077

          out=${configFile}
          token_file=${cfg.tokenFile}
          forgejo_url=${cfg.forgejoUrl}
          if [ ! -r "$token_file" ]; then
            echo "ciview: the Forgejo token is not readable at $token_file. forgejo-ciview-token.service has not delivered it: journalctl -u forgejo-ciview-token.service" >&2
            exit 1
          fi

          header=$(mktemp)
          trap 'rm -f "$header"' EXIT
          {
            printf 'Authorization: token '
            cat "$token_file"
            printf '\n'
          } > "$header"

          # A page beyond the last one is empty; a server may cap the page
          # size below the 50 asked for, so an empty page, not a short one,
          # ends the listing.
          orgs=""
          page=1
          while :; do
            body=$(curl -fsS --connect-timeout 5 --max-time 30 -H @"$header" \
              "$forgejo_url/api/v1/user/orgs?limit=50&page=$page") || {
              echo "ciview: Forgejo refused the organizations of the owner at $forgejo_url/api/v1/user/orgs (page $page). The token is revoked or Forgejo is down: journalctl -u forgejo-ciview-token.service and forgejo.service" >&2
              exit 1
            }
            count=$(jq 'length' <<<"$body")
            [ "$count" -gt 0 ] || break
            # Forgejo names an organization in username and name; it sends
            # no login (that is the field of a user and of a repository's
            # owner). A field read that is not there is null, and null was
            # the one organization the first live start listed (2026-12-26).
            orgs+=$(jq -r '.[] | (.username // .name // empty)' <<<"$body")$'\n'
            page=$((page + 1))
            if [ "$page" -gt 50 ]; then
              echo "ciview: more than 50 pages of organizations at $forgejo_url; refusing to render a partial list" >&2
              exit 1
            fi
          done
          orgs_list=$(printf '%s' "$orgs" | jq -Rrn '[inputs | select(length > 0)] | unique | map(tojson) | join(", ")')

          rendered=$(mktemp "$out.XXXXXX")
          trap 'rm -f "$header" "$rendered"' EXIT
          {
            printf '%s\n' '# Rendered by ciview.service at every start: do not edit.'
            printf '\n%s\n' '[viewer]'
            printf 'refresh_interval = %s\n' ${lib.escapeShellArg (builtins.toJSON cfg.refreshInterval)}
            printf 'discovery_interval = %s\n' ${lib.escapeShellArg (builtins.toJSON cfg.discoveryInterval)}
            printf 'history_runs = %d\n' ${toString cfg.historyRuns}
            printf 'history_pages = %d\n' ${toString cfg.historyPages}
            printf 'branch = %s\n' ${lib.escapeShellArg (builtins.toJSON cfg.branch)}
            printf 'runner_interval = %s\n' ${lib.escapeShellArg (builtins.toJSON cfg.runnerInterval)}
            printf '\n%s\n' '[[sources]]'
            printf 'name = %s\n' '"forgejo"'
            printf 'provider = %s\n' '"forgejo"'
            printf 'base_url = "%s"\n' "$forgejo_url"
            printf 'token_file = "%s"\n' "$token_file"
            printf 'users = [ %s ]\n' ${lib.escapeShellArg (builtins.toJSON primaryUser)}
            printf 'orgs = [ %s ]\n' "$orgs_list"
            ${lib.concatMapStrings (scope: ''
              printf '\n%s\n' '[[runners]]'
              printf 'source = %s\n' '"forgejo"'
              printf 'scope = %s\n' ${lib.escapeShellArg (builtins.toJSON scope)}
            '') cfg.runnerScopes}
          } > "$rendered"
          chmod 0644 "$rendered"
          mv -f "$rendered" "$out"
          trap - EXIT
          echo "ciview: configuration written to $out (organizations of the owner: $orgs_list)"
        '';
      };

      assertions = [
        {
          assertion = !cfg.enable || forgejoEnabled;
          message = "services.ciview requires an enabled Forgejo: its read-only token is minted by forgejo-ciview-token.service (modules/nixos/services/forgejo.nix)";
        }
        {
          assertion = !cfg.enable || historyInRange;
          message = "services.ciview: historyRuns must be 1..100 and historyPages 1..20 (the ranges ciview validates before it starts)";
        }
        {
          assertion = !cfg.enable || builtins.all runnerScopeValid cfg.runnerScopes;
          message = "services.ciview: every runnerScope must be global:, org:<name> or repo:<owner>/<name> (the scopes ciview parses)";
        }
        {
          assertion = !cfg.enable || builtins.match "[0-9]+(s|m|h)" cfg.runnerInterval != null;
          message = "services.ciview: runnerInterval must be a duration of whole seconds, minutes or hours (ciview validates 5s to 24h before it starts)";
        }
      ];
    in
    {
      # Platform-truth catalog entry (ADR-008): unconditional, describes what
      # EXISTS platform-wide.
      imports = [
        {
          services.catalog.ciview = {
            subdomain = "ciview";
            inherit (cfg) port;
            description = "The Forgejo Actions runs of every repository of the owner";
            healthPath = "/healthz";
          };
        }
      ];

      options.services.ciview = {
        enable = lib.mkEnableOption "ciview, the overview of the Forgejo Actions runs of every repository of the owner";

        package = lib.mkOption {
          type = lib.types.package;
          default = pkgs.callPackage ../../../pkgs/ciview.nix { };
          description = "The ciview package (pkgs/ciview.nix).";
        };

        port = lib.mkOption {
          type = lib.types.port;
          default = ports.ciview;
          description = "Loopback port of the web UI.";
        };

        user = lib.mkOption {
          type = lib.types.str;
          default = "ciview";
          description = "System user the service runs as (the forgejo-ciview-token unit delivers the token to it).";
        };

        group = lib.mkOption {
          type = lib.types.str;
          default = "ciview";
          description = "System group of the service user.";
        };

        forgejoUrl = lib.mkOption {
          type = lib.types.str;
          default = "https://forgejo.${domain}";
          description = "The canonical root URL of the Forgejo instance, as a browser reaches it.";
        };

        tokenFile = lib.mkOption {
          type = lib.types.str;
          default = "/run/ciview-forgejo-token";
          description = "Where forgejo-ciview-token.service delivers the read-only token (0400, the service user).";
        };

        refreshInterval = lib.mkOption {
          type = lib.types.str;
          default = "10m";
          description = "How often the runs of the known repositories are read again (a duration ciview accepts: 5s to 24h).";
        };

        discoveryInterval = lib.mkOption {
          type = lib.types.str;
          default = "1h";
          description = "How often the repositories of the owner are listed again (a duration ciview accepts: 5s to 24h).";
        };

        historyRuns = lib.mkOption {
          type = lib.types.ints.between 1 100;
          default = 30;
          description = "Runs kept per workflow.";
        };

        historyPages = lib.mkOption {
          type = lib.types.ints.between 1 20;
          default = 5;
          description = "Run pages (of 50) read per workflow at most, to find the history runs.";
        };

        branch = lib.mkOption {
          type = lib.types.str;
          default = "default";
          description = "The branch whose workflows are listed: default, all, or a branch name.";
        };

        runnerInterval = lib.mkOption {
          type = lib.types.str;
          default = "1m";
          description = "How often the runner scopes are read again (a duration ciview accepts: 5s to 24h).";
        };

        runnerScopes = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ "global:" ];
          description = ''
            The runner scopes of the /runners page: global: is the instance's
            own runners (the two self-hosted runners of this fleet register
            there, read through the admin endpoint, which needs the
            read:admin category of the minted token), org:<name> and
            repo:<owner>/<name> read a scope's runners.
          '';
        };
      };

      config = lib.mkMerge [
        { inherit assertions; }
        (lib.mkIf cfg.enable {
          users.users.${cfg.user} = {
            isSystemUser = true;
            group = cfg.group;
            description = "CI View service user";
          };
          users.groups.${cfg.group} = { };

          # The vHost check asks an absolute URL. Its name is pinned here,
          # read through /etc/hosts before any resolver is asked, so a
          # dnsblockd restart no longer fails the check while the service is
          # up (the pin of overview.nix and knowledge-graph.nix). Only a host
          # that declares its LAN address gets it.
          networking.hosts = lib.optionalAttrs (lanIP != null) {
            ${lanIP} = [ "ciview.${domain}" ];
          };

          systemd.services.ciview = {
            description = "CI View - the Forgejo Actions runs of every repository of the owner";
            after = [ "network-online.target" ] ++ tokenUnit;
            wants = [ "network-online.target" ] ++ tokenUnit;
            # A late application (the single sanctioned post-boot pull
            # point): the viewer orders itself after Forgejo, whose
            # readiness waits must not sit on the boot critical chain.
            wantedBy = [ "late-applications.target" ];
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            restartTriggers = [
              cfg.package
              configScript
            ];
            environment = {
              APP_NAME = "CI View";
              APP_ENV = "production";
              APP_DEBUG = "false";
              APP_URL = "https://ciview.${domain}";
              LOG_CHANNEL = "stderr";
              LOG_LEVEL = "info";
              SERVER_HOST = "127.0.0.1";
              SERVER_PORT = toString cfg.port;
              SESSION_DRIVER = "cookie";
              CACHE_STORE = "memory";
              QUEUE_CONNECTION = "sync";
              CIVIEW_CONFIG = configFile;
              INERTIA_SSR = "false";
            };
            serviceConfig = lib.mkMerge [
              {
                User = cfg.user;
                Group = cfg.group;
                # The package resolves its views relative to this directory.
                WorkingDirectory = "${cfg.package}/opt/ciview";
                RuntimeDirectory = "ciview";
                ExecStartPre = [ (lib.getExe configScript) ];
                ExecStart = "${cfg.package}/opt/ciview/ciview";
                RestrictAddressFamilies = [
                  "AF_UNIX"
                  "AF_INET"
                  "AF_INET6"
                ];
                IPAddressAllow = [ "localhost" ] ++ lib.optional (lanIP != null) lanIP;
                IPAddressDeny = "any";
              }
              # The app keeps nothing on disk: the whole filesystem is
              # read-only to it, its runtime directory aside.
              (harden { ProtectSystem = "strict"; })
              # A failed start names its cause in the journal (the token was
              # not delivered, Forgejo refused): a slower retry than the
              # default keeps that readable.
              (serviceDefaults { RestartSec = "10s"; })
              # Boot-gated, so the IO tier audit demands a tier: a viewer
              # that reads the forge and serves one page.
              ioTier.background
            ];
          };

          # Service-integration registry entry: the tile, the vHost (forward
          # auth for clients outside the LAN) and the Gatus checks (the
          # loopback health probe and the full serving chain).
          services.integration = lib.optionalAttrs (options ? services.integration) {
            ciview = {
              inherit (cfg) enable;
              subdomain = "ciview";
              port = cfg.port;
              vHost.layer = "protected";
              checks = [
                {
                  name = "CI View";
                  group = "Development";
                  path = "/healthz";
                  interval = "30s";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 500"
                    "[BODY] == pat(*\"status\":\"ok\"*)"
                  ];
                  alert = "CI View (the Forgejo Actions overview) does not answer its health probe on the loopback port: ciview.service is down or restarting. journalctl -u ciview.service names the cause of a failed start (the token was not delivered, or Forgejo refused the organizations of the owner). Runbook: docs/services/ciview.md";
                }
                {
                  name = "CI View vHost";
                  group = "Development";
                  url = "https://ciview.${domain}/";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 2000"
                    "[BODY] == pat(*data-page*)"
                  ];
                  alert = "CI View vHost failed: ciview.${domain} did not answer 200 with the CI View page within 2 s. The loopback check says whether the app or the serving chain is at fault (Caddy, oauth2-proxy, Pocket ID for clients outside the LAN). Runbook: docs/services/ciview.md";
                }
              ];
              homepage = {
                name = "CI View";
                group = "Development";
                description = "Forgejo Actions runs of every repository";
                icon = "ciview.svg";
                iconFile = ../../../assets/ciview.svg;
              };
            };
          };
        })
      ];
    };
}
