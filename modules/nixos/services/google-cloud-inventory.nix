# Runbook: docs/services/google-cloud-inventory.md
# google-cloud-inventory — metadata-only Google Cloud inventory scanner and
# web dashboard (github:LarsArtmann/Google-Cloud-Inventory).
#
# THIN LAYER over inputs.google-cloud-inventory.nixosModules.google-cloud-inventory
# (options, both units, the scan timer and portable hardening live upstream):
# this file adds the host facts — port registry, primary-user account (the
# scan needs its gcloud credentials), alert routing, memory ceilings, the
# background I/O tier, the catalog entry and the registry entry (protected
# vHost inventory.<domain>, Gatus checks, dashboard tile).
#
# POSTURE: the reports contain project ids, bucket names and IAM principals,
# so the dashboard has no sign-in of its own and sits on loopback behind the
# protected registry vHost (oauth2-proxy forward-auth outside the LAN, LAN
# bypass) — the invoices-dashboard posture.
{ inputs, ... }:
{
  flake.nixosModules.google-cloud-inventory =
    {
      config,
      lib,
      options,
      ...
    }:
    let
      cfg = config.services.google-cloud-inventory;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        serviceOneshotDefaults
        onFailure
        ports
        ioTier
        ;
      primaryUser = config.users.primaryUser;
      stateDir = "/var/lib/google-cloud-inventory";
    in
    {
      imports = [
        inputs.google-cloud-inventory.nixosModules.google-cloud-inventory
        # Platform-truth catalog entry (ADR-008): unconditional, describes what
        # EXISTS platform-wide.
        {
          services.catalog.google-cloud-inventory = {
            subdomain = "inventory";
            port = ports.google-cloud-inventory;
            description = "Metadata-only Google Cloud inventory: running resources, stored data, IAM";
            healthPath = "/healthz";
          };
        }
      ];

      config = lib.mkIf cfg.enable {
        services.google-cloud-inventory = {
          port = ports.google-cloud-inventory;
          # The scan authenticates with gcloud user credentials / ADC that
          # live in the primary user's ~/.config/gcloud, so both units run as
          # that existing account.
          user = primaryUser;
          group = "users";
          createUser = false;
          inherit stateDir;
        };

        systemd.services.google-cloud-inventory = {
          onFailure = onFailure;
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          serviceConfig = lib.mkMerge [
            (harden { MemoryMax = "256M"; })
            (serviceDefaults { })
            ioTier.background
          ];
        };

        systemd.services.google-cloud-inventory-scan = {
          onFailure = onFailure;
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          serviceConfig = lib.mkMerge [
            (harden {
              MemoryMax = "2G";
              # gcloud writes its configuration/token cache under
              # ~/.config/gcloud; the upstream module already adds that path
              # to ReadWritePaths (a /home read-only hole).
              ProtectHome = "read-only";
              ReadWritePaths = [
                stateDir
                "/home/${primaryUser}/.config/gcloud"
              ];
            })
            (serviceOneshotDefaults { })
            ioTier.background
          ];
        };

        # Service-integration registry entry: fans out to the Caddy vHost
        # (protected — inventory data, no app auth), the Gatus checks, the
        # dashboard tile and system-health metrics.
        services.integration.google-cloud-inventory = lib.optionalAttrs (options ? services.integration) {
          enable = true;
          subdomain = "inventory";
          unit = "google-cloud-inventory";
          inherit (cfg) port;
          vHost.layer = "protected";
          checks = [
            {
              name = "Google Cloud Inventory health";
              group = "Infrastructure";
              path = "/healthz";
              interval = "60s";
              conditions = [
                "[STATUS] == 200"
                "[BODY] == pat(*\"status\":\"pass\"*)"
              ];
              alert = "Google Cloud Inventory down — inventory.home.lan unreachable or its /healthz fails. Check: systemctl status google-cloud-inventory, journalctl -u google-cloud-inventory -n 50.";
            }
            {
              name = "Google Cloud Inventory dashboard";
              group = "Infrastructure";
              path = "/";
              interval = "120s";
              conditions = [
                "[STATUS] == 200"
                "[RESPONSE_TIME] < 1500"
                "[BODY] == pat(*<title>Google Cloud Inventory*)"
              ];
              alert = "Google Cloud Inventory dashboard broken — / no longer renders the dashboard page (or shows the empty state). Check: systemctl status google-cloud-inventory, journalctl -u google-cloud-inventory -n 50; run google-cloud-inventory-scan if no run exists.";
            }
          ];
          homepage = {
            name = "Google Cloud Inventory";
            group = "Infrastructure";
            description = "Metadata-only Google Cloud inventory — running resources, stored data, IAM";
            icon = "google-cloud.png";
          };
          monitored = true;
        };
      };
    };
}
