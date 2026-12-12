# Runbook: docs/services/tracking-papers.md
# tracking-papers web — print-log history + gallery viewer.
#
# The SystemNix systemd unit for `tracking-papers-web`, the Go HTTP server
# that fronts the print-log ledger (default landing page `/api/history`
# rendered as the dashboard) and the gallery, plus static sheet serving.
#
# Binds 127.0.0.1:${port}. No auth of its own — plain layer. Caddy proxies
# tracking-papers.home.lan to it (Layer 1, no forward-auth). The print-log
# SQLite DB lives under `~/.local/share/print-log/`, writable by the primary
# user: the unit needs ReadWritePaths for that directory so the CLI and
# daemon share one store (print-safe hook precedent).
{ inputs, ... }: {
  flake.nixosModules.tracking-papers-web =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      cfg = config.services.tracking-papers-web;
      primaryUser = config.users.primaryUser or "lars";
      primaryHome = config.users.users.${primaryUser}.home or "/home/${primaryUser}";
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailure
        ioTier
        ports
        ;
    in
    {
      options.services.tracking-papers-web = {
        enable = lib.mkEnableOption "the tracking-papers web interface (print-log history + gallery viewer)";

        port = lib.mkOption {
          type = lib.types.port;
          default = ports.tracking-papers;
          description = "Loopback port for tracking-papers-web.";
        };

        package = lib.mkOption {
          type = lib.types.package;
          # Upstream's own vendorHash is stale at the locked rev, so the check
          # leg of the FOD audit saw a mismatch (specified b5Z2vMCdo+, got
          # +RT0zEog+u). Probed first-hand on evo-x2: the overridden FOD built
          # and validated. DROP the shim when the failing FOD's `got` equals
          # upstream's bake at the locked rev (lib/lars-packages.nix, "SHIM
          # DOCTRINE"); no second surface shims this package.
          default =
            inputs.tracking-papers.packages.${pkgs.stdenv.hostPlatform.system}.tracking-papers-web.overrideAttrs
              {
                vendorHash = "sha256-+RT0zEog+u5/eo/lHjrkPHf6N4JrDvZDgF9yRVJV7ek=";
              };
          defaultText = lib.literalExpression "inputs.tracking-papers.packages.\${pkgs.stdenv.hostPlatform.system}.tracking-papers-web";
          description = "tracking-papers-web package.";
        };

        sheetsDir = lib.mkOption {
          type = lib.types.str;
          default = "${primaryHome}/projects/tracking-papers/sheets";
          description = "Path to the sheets/ directory with generated HTML/PDF artifacts.";
        };
      };

      config = lib.mkIf cfg.enable {
        systemd.services.tracking-papers-web = {
          description = "Tracking-papers web interface (print-log history + gallery)";
          inherit onFailure;
          after = [ "network.target" ];
          wantedBy = [ "multi-user.target" ];
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          serviceConfig = lib.mkMerge [
            (harden {
              MemoryMax = "256M";
              ProtectHome = "read-only";
              ReadWritePaths = [ "${primaryHome}/.local/share/print-log" ];
            })
            (serviceDefaults { })
            ioTier.background
            {
              User = primaryUser;
              Group = "users";
              Environment = [
                "HOME=${primaryHome}"
              ];
              ExecStart = "${lib.getExe' cfg.package "tracking-papers-web"} --port ${toString cfg.port} --sheets ${cfg.sheetsDir}";
            }
          ];
        };

        services.integration = lib.optionalAttrs (options ? services.integration) {
          tracking-papers-web = {
            subdomain = "tracking-papers";
            port = cfg.port;
            vHost.layer = "plain";
            checks = [
              {
                name = "Tracking-papers web";
                group = "Utilities";
                path = "/";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*print history*)"
                ];
                alert = "tracking-papers web down — tracking-papers.home.lan unreachable. Check: systemctl status tracking-papers-web, journalctl -u tracking-papers-web -n 50.";
              }
              {
                name = "Tracking-papers API";
                group = "Utilities";
                path = "/api/history";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[CONTENT_TYPE] == application/json"
                ];
                alert = "tracking-papers API broken — /api/history no longer returns JSON. Check: systemctl status tracking-papers-web, journalctl -u tracking-papers-web -n 50.";
              }
            ];
            homepage = {
              name = "Tracking Papers";
              group = "Utilities";
              description = "Print-log history + gallery viewer";
              icon = "printer.svg";
            };
            monitored = true;
          };
        };
      };
    };
}
