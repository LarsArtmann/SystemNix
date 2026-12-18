# Runbook: docs/services/journal.md
# journal-serve — the Hauptbuch web dashboard over the accounting kernel.
#
# Upstream tier-0 security posture (journal cmd/journal/serve.go): the
# dashboard carries NO authentication until T16 passkey login ships, so
# `journal serve` refuses any non-loopback bind — refusing loudly beats
# silently exposing a whole accounting kernel. This unit keeps that
# contract: it binds 127.0.0.1 ONLY and is fronted by the registry vHost
# (journal.home.lan, vHost.layer = "protected") — oauth2-proxy forward-auth
# for external clients, LAN bypass — the owner's g-2 answer (2026-10-26):
# "behind the same reverse proxy/domain that serves bank-sync's dashboard",
# which also fixes the T16 WebAuthn RP ID (journal.home.lan).
#
# Same books-home contract as journal-backup.nix (the sibling module):
#   - books live in ~/books, USER data outside /var/lib; the unit runs as
#     the primary user with a single ReadWritePaths hole for the books dir
#     (the dashboard MUTATES: waive + reconcile write to the kernel)
#   - WorkingDirectory = books dir: config's `database: journal.db` is
#     CWD-relative (config.AbsoluteDatabase → filepath.Abs)
#   - a missing books dir is a clean condition-skip, never a failure
#   - the serve CLI handles graceful drain itself (10s, SIGTERM → context
#     cancel), so no TimeoutStopSec override is needed
#
# Paperless token (D10): the served process needs it for ONE action, stamping
# a document on confirm. It reads the SAME env file the documents pipeline
# uses (journal-documents.nix): one mint, one file,
# /run/journal-paperless/env (primary user, 0400, tmpfs), written by
# journal-paperless-token.service. The dashboard must never be taken down
# or blocked by the archive: this unit only WANTS the mint (after= for
# ordering) and reads the file with the "-" prefix (optional). A failed
# mint or an absent pool still starts the dashboard; only the
# stamp-on-confirm action then lacks its token, and the mint's own
# onFailure toast is the alert. The whole block exists only while
# services.journal-documents.enable is true (the mint unit exists only
# then); otherwise this unit is exactly what it was.
{ inputs, ... }: {
  flake.nixosModules.journal-serve =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      cfg = config.services.journal-serve;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailure
        ports
        ioTier
        ;
      primaryUser = config.users.primaryUser;
      # The documents module is optional at eval scope (hosts and test
      # fixtures that import only this file): nothing below touches its
      # options unless it is declared, and the token block stays off unless
      # it is enabled.
      documentsPresent = options ? services.journal-documents;
      documentsEnabled = documentsPresent && config.services.journal-documents.enable;
    in
    {
      options.services.journal-serve = {
        enable = lib.mkEnableOption "the Hauptbuch web dashboard (journal serve, loopback-only) with an authenticated registry vHost in front";

        booksDir = lib.mkOption {
          type = lib.types.str;
          default = "/home/${primaryUser}/books";
          description = ''
            The journal books home (journal.yaml + journal.db + charts),
            shared with journal-backup. Owned by the primary user and
            managed with the journal CLI; this unit serves the dashboard
            over it and may mutate it (waive, reconcile).
          '';
        };

        port = lib.mkOption {
          type = lib.types.port;
          default = ports.journalServe;
          description = "Loopback port for `journal serve`. Upstream CLI default (8484); also fronts the registry vHost.";
        };

        package = lib.mkOption {
          type = lib.types.package;
          # Single-site default: _journal-package.nix owns the vendorHash
          # shim class + history — the next re-stale edits THAT file only.
          default = import ./_journal-package.nix {
            inherit inputs;
            system = pkgs.stdenv.hostPlatform.system;
          };
          defaultText = lib.literalExpression "inputs.journal.packages.\${pkgs.stdenv.hostPlatform.system}.default";
          description = "journal package to serve the dashboard with.";
        };
      };

      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          {
            systemd.services.journal-serve = {
              description = "Hauptbuch web dashboard over the journal kernel (loopback, registry vHost in front)";
              inherit onFailure;
              after = [ "network.target" ];
              wantedBy = [ "multi-user.target" ];

              # Clean skip on hosts without books — never a failed unit.
              unitConfig.ConditionPathExists = [ "${cfg.booksDir}/journal.yaml" ];

              # Flapping the dashboard restart-hammers the SQLite WAL for no
              # gain; generous start-limit window.
              startLimitBurst = 5;
              startLimitIntervalSec = 300;

              serviceConfig = lib.mkMerge [
                (harden {
                  MemoryMax = "1G";
                  # Books live under /home: read-only home, one RW hole for the
                  # books dir (the dashboard's mutations — waive, reconcile —
                  # write the DB + WAL siblings).
                  ProtectHome = "read-only";
                  ReadWritePaths = [ cfg.booksDir ];
                })
                (serviceDefaults { })
                # Interactive dashboard, but the kernel rides SQLite on the QLC
                # root — never compete with the desktop for I/O.
                ioTier.background
                {
                  User = primaryUser;
                  Group = "users";
                  WorkingDirectory = cfg.booksDir;
                  Environment = [ "HOME=/home/${primaryUser}" ];
                  ExecStart = "${lib.getExe' cfg.package "journal"} --config journal.yaml serve --addr 127.0.0.1:${toString cfg.port}";
                }
              ];
            };
          }

          # Paperless token for stamp-on-confirm (header): same mint, same
          # env file as the documents pipeline. wants + after, never
          # requires: a failed mint, a detached pool or a stopped postgres
          # must not block or take down the dashboard. The "-" prefix keeps
          # a missing file non-fatal: the dashboard starts and only the
          # stamp action lacks its token. A dashboard (re)start orders after
          # the mint and pulls it in; whether that re-runs the Django shell
          # is the mint's own RemainAfterExit decision in
          # journal-documents.nix, not this unit's.
          (lib.mkIf documentsEnabled {
            systemd.services.journal-serve = {
              after = [ "journal-paperless-token.service" ];
              wants = [ "journal-paperless-token.service" ];
              serviceConfig.EnvironmentFile = [ "-/run/journal-paperless/env" ];
            };
          })

          # Service-integration registry entry: fans out to the Caddy vHost
          # (Layer 2 protected — money data minimum exposure, bank-sync's
          # posture), the Gatus check, and the dashboard tile.
          (lib.optionalAttrs (options ? services.integration) {
            services.integration = lib.mkIf cfg.enable {
              journal-serve = {
                inherit (cfg)
                  enable
                  port
                  ;
                subdomain = "journal";
                vHost.layer = "protected";
                checks = [
                  {
                    name = "Journal Hauptbuch";
                    group = "Finance";
                    url = "http://127.0.0.1:${toString cfg.port}/";
                    interval = "60s";
                    conditions = [
                      "[STATUS] == 200"
                      "[RESPONSE_TIME] < 1000"
                      # Functional, not just liveness: every dashboard page
                      # title carries "· Hauptbuch" (views.go pageProps) —
                      # an error shell would not.
                      "[BODY] == pat(*Hauptbuch*)"
                    ];
                    alert = "Hauptbuch dashboard down — the journal accounting kernel's web UI at journal.home.lan is unreachable. Check: systemctl status journal-serve, journalctl -u journal-serve -n 50.";
                  }
                ];
                homepage = {
                  name = "Hauptbuch";
                  group = "Finance";
                  description = "Journal accounting kernel — status, exceptions, reconcile";
                  # The pack has no ledger/journal glyph; firefly-iii is the
                  # closest double-entry bookkeeping icon (bank-sync uses
                  # google-finance.png the same way).
                  icon = "firefly-iii.png";
                };
              };
            };
          })
        ]
      );
    };
}
