# Runbook: docs/services/lead-engine.md
# lead-engine: the owner's sales-lead engine (github:LarsArtmann/
# lead-engine, a PRIVATE git+ssh input named `lead-engine`), an
# event-sourced Go CLI over the SQLite journal at
# ~/.local/share/lead-engine/leads.db (the engine's own default
# `--store`). This module runs its subcommand `serve`: a READ-ONLY web
# UI over that journal (the funnel, the sync queue, the lead pool, one
# lead's evidence and history, the ingested detector runs). Nothing is
# mutated from the browser; there is no outbound network traffic, no
# secret and no OTel. The upstream flake exports packages only (its
# nixosModules is empty at the locked rev), so the unit is authored here
# (summit-planner pattern) and consumes
# inputs.lead-engine.packages.<system>.default.
#
# Deployment contract: a loopback unit (127.0.0.1:<port>); Caddy is the
# LAN door. The app has NO login of its own and shows sales data, so the
# registry vHost is the protected layer (Pocket ID forward-auth for
# clients outside the loopback range and the LAN subnet; a LAN device
# passes without a login, as at every protected vHost).
#
# STATE ADOPTED IN PLACE (crm doctrine): the unit runs as the primary
# user against the journal the engine already keeps there. The journal
# is the source of truth and is never rewritten (one lead per
# registrable domain). NO backup unit and no registry `backup` block:
# the journal sits under /home/lars, which the offsite Borg job already
# covers (borgbackup-job-hetzner backs up /home/lars).
#
# TWO FACTS OF THE READER (both verified live on 2026-12-25):
#   1. A reader of a WAL-mode SQLite journal still writes beside it.
#      `serve` opens the journal strictly read-only (mode=ro, VACUUM
#      INTO), but SQLite keeps the -wal and -shm sidecars in the
#      journal's DIRECTORY, so that directory must stay writable for the
#      unit: under a read-only directory the first copy fails with
#      "attempt to write a readonly database (1544)". Hence
#      ProtectHome = "read-only" with ReadWritePaths = [ journalDir ]:
#      the ONLY writable place in the home, and the code never opens the
#      journal file itself for writing.
#   2. The journal's own lock (leads.db.lock, taken by every CLI run) is
#      never taken by `serve`: it copies, so the CLI keeps working while
#      the UI is open.
#
# The journal copies (two SQLite files of about 25 MB; a regenerable
# cache) go to the systemd-managed /var/cache/lead-engine
# (CacheDirectory creates it for the unit's user), NOT under ~/.cache:
# that is an autofs on this host.
{ inputs, ... }:
{
  flake.nixosModules.lead-engine =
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
      cfg = config.services.lead-engine;
      user = config.users.primaryUser;
      group = "users";
      subdomain = "lead-engine";
      publicHost = "${subdomain}.${config.networking.domain}";
      # The LIVE journal directory (home, NOT StateDirectory): the
      # engine's own default `--store`, adopted in place (crm doctrine).
      journalDir = "/home/${user}/.local/share/lead-engine";
      pkg = inputs.lead-engine.packages.${pkgs.stdenv.hostPlatform.system}.default;
    in
    {
      options.services.lead-engine = {
        enable = lib.mkEnableOption "lead-engine, the read-only web UI over the sales-lead journal (loopback, served at the ${subdomain} vHost)";

        port = lib.mkOption {
          type = lib.types.port;
          default = ports.lead-engine-web;
          description = "Loopback listen port (lib/ports.nix registry).";
        };
      };

      imports = [
        # Platform-truth catalog entry (ADR-008): unconditional. The app
        # exists platform-wide even where a host has it disabled. The
        # catalog OPTION comes from nixosModules.catalog (auto-discovered
        # alongside this module; VM tests must co-import).
        {
          services.catalog.lead-engine = {
            inherit subdomain;
            inherit (cfg) port;
            description = "lead-engine: read-only dashboard over the sales-lead journal (funnel, sync queue, pool, history)";
            healthPath = "/readyz";
          };
        }
      ];

      config = lib.mkIf cfg.enable {
        # Service-integration registry entry: fans out to the Caddy vHost,
        # the Gatus check and the dashboard tile. No `backup` block: the
        # journal sits under /home/lars, which the offsite Borg job
        # already covers (see the header).
        services.integration.lead-engine = lib.optionalAttrs (options ? services.integration) {
          enable = true;
          inherit subdomain;
          inherit (cfg) port;
          unit = "lead-engine.service";
          # Protected layer: the app has NO login of its own and shows
          # sales data. Clients outside the loopback range and the LAN
          # pass through Pocket ID forward-auth; a LAN device does not.
          # The unit binds loopback only; Caddy is the LAN door.
          vHost.layer = "protected";
          monitored = true;
          checks = [
            {
              name = "lead-engine";
              # The Gatus group of the crm and summit-planner checks.
              group = "Productivity";
              # /readyz answers 200 only while the UI's journal copy is
              # current (503 otherwise): the probe proves the copy, not
              # just the process.
              path = "/readyz";
              interval = "1m";
              conditions = [
                "[STATUS] == 200"
                "[RESPONSE_TIME] < 500"
              ];
              alert = "lead-engine down: the read-only lead dashboard at ${publicHost} is unreachable or its journal copy is stale. Check: systemctl status lead-engine, journalctl -u lead-engine -n 50";
            }
          ];
          homepage = {
            name = "Lead engine";
            # Beside the Kith CRM tile (crm.nix): the leads this engine
            # qualifies sync into that CRM.
            group = "Career & CRM";
            description = "Sales-lead pool, funnel, and sync queue (read-only)";
            # Generic pack glyph (dashboard-icons analytics chart): the
            # package ships no brand mark (no passthru.brandAssets), and
            # the UI is a read-only dashboard over the journal.
            icon = "google-analytics.png";
          };
        };

        systemd.services.lead-engine = {
          description = "lead-engine: read-only web UI over the sales-lead journal";
          wantedBy = [ "multi-user.target" ];
          inherit onFailure;
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          serviceConfig = lib.mkMerge [
            # Home must stay readable (journal adopted in place) but
            # read-only; the ONLY writable exception is the journal's
            # directory, where SQLite keeps the -wal and -shm sidecars of
            # a read-only open (header fact 1). The code itself never
            # writes the journal.
            (harden {
              ProtectHome = "read-only";
              ReadWritePaths = [ journalDir ];
            })
            (serviceDefaults { })
            # BE/4, the standard service tier: a small read-only sqlite
            # reader, nothing that should contend with interactive tiers.
            ioTier.service
            {
              User = user;
              Group = group;
              # The journal copies live here (regenerable cache): made by
              # systemd for the unit's user, no automount involved.
              CacheDirectory = "lead-engine";
              CacheDirectoryMode = "0700";
              ExecStart = "${pkg}/bin/lead-engine serve --store ${journalDir}/leads.db --work-dir /var/cache/lead-engine --addr 127.0.0.1:${toString cfg.port} --refresh 30s";
            }
          ];
        };
      };
    };
}
