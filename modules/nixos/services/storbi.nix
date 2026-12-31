# Runbook: docs/services/storbi.md
# storbi — inventory web app (items, stock, orders, packages/shipments;
# github:LarsArtmann/storbi). Go HTTP API + server-rendered Templ/HTMX UI
# over an embedded SQLite database, NO authentication of its own — the
# journal-serve posture behind the protected registry vHost
# storbi.home.lan.
#
# THIN LAYER (2026-12-15) over inputs.storbi.nixosModules.default: the
# upstream repo owns the options, the unit, the system user, the state
# directory (StateDirectory=storbi → /var/lib/storbi), the portable
# hardening (ProtectSystem=strict, ProtectHome, SystemCallFilter,
# empty CapabilityBoundingSet) and the readiness gate — ExecStartPost
# polls /readyz so a start returns success only once the service serves
# (proven by a VM boot in storbi's nix flake check). This file adds ONLY
# the host facts: port registry, alert routing (onFailure), the memory
# ceiling, the background I/O tier, and the registry entry (vHost, Gatus
# checks, dashboard tile).
#
# SECRETS: STORBI_INTAKE_TOKEN is still unset (the machine intake routes
# do not exist); the pages and pasted-mail flow need no secret. When
# Grimmory is also enabled, storbi receives STORBI_GRIMMORY_PASSWORD through
# the sops-rendered storbi-env EnvironmentFile and talks to Grimmory's
# loopback API with the dedicated `storbi` account (created by
# grimmory-provision). Without Grimmory the integration stays off and no
# sops file or env template is declared.
#
# NO BACKUP UNIT YET: the SQLite store in /var/lib/storbi/storbi.db is
# the TRUTH for inventory data, and nothing copies it off-box (storbi
# TODO_LIST #61, SQLite backup + restore drill). The registry entry
# deliberately carries no `backup` block until that lands — a backup
# freshness endpoint would alert forever-red on a backup that does not
# exist.
{
  inputs,
  ...
}:
{
  flake.nixosModules.storbi =
    {
      config,
      lib,
      options,
      ...
    }:
    let
      cfg = config.services.storbi;
      grimmoryOn = (config.services.grimmory.enable or false);
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailure
        ports
        ioTier
        ;
    in
    {
      imports = [
        inputs.storbi.nixosModules.default
        # Platform-truth catalog entry (ADR-008): unconditional. The app
        # exists platform-wide even where a host has it disabled. The
        # catalog OPTION comes from nixosModules.catalog (auto-discovered
        # alongside this module; a host that imports neither fails loudly
        # at eval — the point).
        {
          services.catalog.storbi = {
            subdomain = "storbi";
            port = ports.storbi;
            description = "Inventory management web app";
            healthPath = "/readyz";
          };
        }
      ];

      config = lib.mkIf cfg.enable {
        services.storbi = {
          port = ports.storbi;
          # Explicit package pin (bank-sync pattern): the upstream module
          # default resolves `mkPackageOption pkgs "storbi"` against the
          # HOST nixpkgs, which carries no storbi attr — the input's
          # packages.default (buildGoModule with the baked vendorHash)
          # is the only buildable source.
          package = inputs.storbi.packages.x86_64-linux.default;
        }
        // lib.optionalAttrs grimmoryOn {
          # Optional Grimmory physical-books integration (storbi docs/
          # GRIMMORY_INTEGRATION.md). The loopback URL avoids Caddy/DNS on
          # the same host; the password never enters the store and is
          # supplied by the sops template declared in sops.nix.
          environmentFile = config.sops.templates."storbi-env".path;
          environment = {
            STORBI_GRIMMORY_URL = "http://127.0.0.1:${toString ports.grimmory}";
            STORBI_GRIMMORY_USERNAME = "storbi";
            STORBI_GRIMMORY_CURRENCY = "EUR";
          };
        };

        systemd.services.storbi = {
          inherit onFailure;
          serviceConfig = lib.mkMerge [
            # Upstream owns the portable hardening; this layer adds only
            # the memory ceiling the fleet gives every long-running web
            # service.
            (harden {
              MemoryMax = "1G";
            })
            (serviceDefaults { })
            ioTier.background
          ];
        };

        # Service-integration registry entry: fans out to the Caddy vHost
        # (protected — inventory data, no app auth), the Gatus checks and
        # the dashboard tile.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          storbi = {
            enable = true;
            inherit (cfg) port;
            subdomain = "storbi";
            vHost.layer = "protected";
            checks = [
              {
                name = "Storbi ready";
                group = "Productivity";
                path = "/readyz";
                interval = "30s";
                conditions = [
                  "[STATUS] == 200"
                  # Honest readiness: /readyz is a real database ping and
                  # the readiness gate's target; 200 means the store
                  # answers, not just the process.
                  "[RESPONSE_TIME] < 1500"
                ];
                alert = "Storbi not ready — storbi.home.lan unreachable or its database check fails. Check: systemctl status storbi, journalctl -u storbi -n 50.";
              }
              {
                name = "Storbi page";
                group = "Productivity";
                path = "/";
                interval = "60s";
                conditions = [
                  "[STATUS] == 200"
                  "[RESPONSE_TIME] < 1000"
                  # Functional, not just liveness: the layout title is
                  # "… - Storbi Inventory" on every real page; an error
                  # shell would not carry it.
                  "[BODY] == pat(*- Storbi Inventory</title>*)"
                ];
                alert = "Storbi page broken — / no longer renders the inventory shell. Check: systemctl status storbi, journalctl -u storbi -n 50.";
              }
            ];
            homepage = {
              name = "Storbi";
              group = "Finance";
              description = "Inventory — items, stock, orders, packages";
              # Generic pack glyph (dashboard-icons box): the project
              # ships no brand mark; a box is the stored item.
              icon = "box.png";
            };
            monitored = true;
          };
        };
      };
    };
}
