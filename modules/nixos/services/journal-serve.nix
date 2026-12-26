# Runbook: docs/services/journal.md
# journal-serve — the Hauptbuch web dashboard over the accounting kernel.
#
# THIN LAYER (2026-12-21) over inputs.journal.nixosModules.default (the
# journal repo's nix/nixos-module.nix, at the locked rev). Upstream owns
# the option set (services.journal-serve.{enable,package,user,group,
# booksDir,port}) and the unit skeleton — description, network.target
# ordering, wantedBy, the ConditionPathExists books skip, the start-limit
# window, Type=notify/NotifyAccess, User/Group/WorkingDirectory and the
# portable hardening (ProtectSystem=strict, ProtectHome=read-only, the
# books ReadWritePaths hole, CapabilityBoundingSet="",
# RestrictAddressFamilies). This file declares NONE of that any more:
# until 2026-12-21 both sides declared options.services.journal-serve and
# each rendered its own unit — the split brain this layering closes. What
# stays here is the host layer only:
#
#   - host defaults over upstream's portable ones (books under
#     /home/<primaryUser>, the port registry entry, the
#     _journal-package.nix vendorHash shim, the primary user instead of
#     upstream's "journal" system user) — mkDefault, so a host's plain
#     assignment still wins exactly as it did over the old option defaults
#   - harden (memory ceiling + CPUQuota), serviceDefaults, ioTier.background,
#     the onFailure toast route, HOME=
#   - the paperless-token ordering/EnvironmentFile block (header below)
#   - the registry entry (vHost, Gatus check, dashboard tile)
#
# Upstream tier-0 security posture (journal cmd/journal/serve.go): `journal
# serve` refuses any non-loopback bind, full stop — refusing loudly beats
# silently exposing a whole accounting kernel. This unit keeps that
# contract: it binds 127.0.0.1 ONLY and is fronted by the registry vHost
# (journal.home.lan, vHost.layer = "protected") — oauth2-proxy forward-auth
# for external clients, LAN bypass — the owner's g-2 answer (2026-10-26):
# "behind the same reverse proxy/domain that serves bank-sync's dashboard",
# which also fixes the T16 WebAuthn RP ID (journal.home.lan).
#
# PASSKEYS STAY OFF — the ONE ExecStart override. Upstream's module bakes
# `--users-db <booksDir>/users.db` into ExecStart (the T16 passkey stack)
# with no option to switch it off or parameterise it. Taken verbatim it
# would (a) answer 401 on every route outside upstream's authPublicPrefixes
# (/auth/*, the static assets, /-/healthz, /-/readyz) — `/` included — so
# the registry's functional Gatus check (200 + pat(*Hauptbuch*)) would page
# forever and the LAN-bypass dashboard would stay locked until an enroll
# happened; and (b) run the WebAuthn ceremonies with the CLI's default RP
# ID "localhost", which can never match journal.home.lan (the module
# exposes no --auth-rpid/--auth-origin). External auth is the protected
# vHost's job, so the no-auth loopback ExecStart is pinned with mkForce —
# byte-identical to the line this file rendered before the delegation.
# Drop the pin once upstream's module exposes the auth stack as options.
#
# Same books-home contract as journal-backup.nix (the sibling module):
#   - books live in ~/books, USER data outside /var/lib; the unit runs as
#     the primary user with a single ReadWritePaths hole for the books dir
#     (upstream renders both from booksDir; the dashboard MUTATES: waive +
#     reconcile write to the kernel)
#   - WorkingDirectory = books dir (upstream): config's `database:
#     journal.db` is CWD-relative (config.AbsoluteDatabase → filepath.Abs)
#   - a missing books dir is a clean condition-skip, never a failure
#   - the serve CLI sends READY=1 once the listener is bound (upstream's
#     Type=notify) and handles graceful drain itself (10s, SIGTERM →
#     context cancel), so no TimeoutStopSec override is needed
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
# then); otherwise this unit is exactly what upstream renders plus the
# fleet posture above.
{ inputs, ... }:
{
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
      imports = [ inputs.journal.nixosModules.default ];

      config = lib.mkMerge [
        # Host defaults over upstream's portable ones. Unconditional — NOT
        # under mkIf enable — like the option defaults they replace:
        # journal-mesh.nix and journal-import.nix default their own package
        # to config.services.journal-serve.package while journal-serve may
        # be disabled on the host.
        {
          services.journal-serve = {
            # Books home shared with journal-backup; owned by the primary
            # user and managed with the journal CLI. Upstream's default is
            # /var/lib/journal for its own system user.
            booksDir = lib.mkDefault "/home/${primaryUser}/books";

            # Loopback port for `journal serve`. Upstream CLI default
            # (8484); also fronts the registry vHost.
            port = lib.mkDefault ports.journalServe;

            # The primary user instead of upstream's "journal" system user:
            # the books are USER data under a 0700 /home. Upstream creates
            # its system user/group only under those default names, so
            # neither exists on this host.
            user = lib.mkDefault primaryUser;
            group = lib.mkDefault "users";

            # Single-site default: _journal-package.nix owns the vendorHash
            # shim class + history — the next re-stale edits THAT file only.
            package = lib.mkDefault (
              import ./_journal-package.nix {
                inherit inputs;
                system = pkgs.stdenv.hostPlatform.system;
              }
            );
          };
        }

        (lib.mkIf cfg.enable (
          lib.mkMerge [
            {
              systemd.services.journal-serve = {
                inherit onFailure;

                # Upstream owns the unit skeleton (description, ordering,
                # wantedBy, the books condition-skip, the start-limit
                # window, User/Group/WorkingDirectory, Type=notify). This
                # layer adds the fleet posture only.
                serviceConfig = lib.mkMerge [
                  # Upstream ships ProtectSystem=strict, ProtectHome=
                  # read-only and the ReadWritePaths books hole as plain
                  # values (they win over harden's mkDefault bounds); the
                  # books dir stays the unit's one writable hole under /home
                  # because the dashboard mutates it (waive, reconcile —
                  # the DB + WAL siblings). MemoryMax must be passed IN:
                  # harden derives MemoryHigh from its argument.
                  (harden { MemoryMax = "1G"; })

                  # mkForce: beats upstream's plain Restart=on-failure —
                  # the fleet's Restart=always contract stays.
                  (serviceDefaults { })

                  # Interactive dashboard, but the kernel rides SQLite on
                  # the QLC root — never compete with the desktop for I/O.
                  ioTier.background

                  {
                    Environment = [ "HOME=/home/${primaryUser}" ];
                    # See PASSKEYS STAY OFF (header): the no-auth loopback
                    # line, pinned over upstream's --users-db one.
                    ExecStart = lib.mkForce "${lib.getExe' cfg.package "journal"} --config journal.yaml serve --addr 127.0.0.1:${toString cfg.port}";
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
            #
            # The dashboard links into the archive (a receipt's
            # "open in Paperless"): journal.yaml's paperless.url is the
            # loopback the CLIs talk to, no address for a browser, so the
            # public vHost rides in as paperless.public.url. Pinned by the
            # journal's config test: its loader maps JOURNAL_A_B_C onto
            # a.b.c, which is why that key is one word per level.
            (lib.mkIf documentsEnabled {
              systemd.services.journal-serve = {
                after = [ "journal-paperless-token.service" ];
                wants = [ "journal-paperless-token.service" ];
                serviceConfig = {
                  Environment = [
                    "JOURNAL_PAPERLESS_PUBLIC_URL=${config.services.journal-documents.archivePublicUrl}"
                  ];
                  EnvironmentFile = [ "-/run/journal-paperless/env" ];
                };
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
                        # an error shell would not. Depends on the no-auth
                        # ExecStart above: with --users-db `/` answers 401.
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
        ))
      ];
    };
}
