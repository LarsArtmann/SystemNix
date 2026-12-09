# Runbook: docs/services/summit-planner.md
# summit-planner — local single-user conference-attendance & budget
# planner (Go + go-cqrs-lite + cqrs-htmx identity bundle).
#
# Upstream: github:LarsArtmann/summit-planner (PRIVATE; git+ssh input,
# floats on ?ref=refs/heads/master — see the summit-planner.nixpkgs
# deliberate row in lib/lock-audit.nix). The upstream flake exports
# packages only (no nixosModules), so SystemNix authors the unit here and
# consumes inputs.summit-planner.packages.<system>.default.
#
# Deployment contract (originally loopback-only 2026-11-21; LAN vHost by
# owner directive 2026-12-03 — "ALL services accessible to me"):
#   - SERVED AT https://summit-planner.home.lan (Caddy plain vHost, Layer
#     0/1: the app owns auth via its WebAuthn passkeys — forward-auth
#     would double-auth). The WebAuthn posture rides the same flags: RPID
#     + origin = the vHost name, -secure true for the TLS-terminated
#     cookies. Upstream's guardLocalRequest FOLLOWS that posture (guard
#     allowlist derived from -rpid/-origin, upstream 2026-12-03) — the
#     DNS-rebinding + CSRF checks now accept the vHost name and refuse
#     everything else. The unit still binds 127.0.0.1 only; Caddy is the
#     LAN door (proxyTo, wildcard cert).
#   - RPID change invalidates the pre-2026-12-03 passkey: identity.db was
#     reset at the cutover. Store truth on 2026-12-09: its journal starts
#     2026-12-06 19:27 with ONE user created through Pocket ID and no
#     app-local passkey credential, so the login page's passkey form has
#     nothing to sign in with. Whether to hide that form is an open owner
#     decision (docs/todo/upstream.md).
#   - POCKET ID SSO (owner directive 2026-12-04 "make it work with
#     OAuth"): in-app OIDC beside the passkeys — the login page offers
#     "Sign in with PocketID"; the first successful login provisions the
#     single user (MaxUsers 1) and is promoted super_admin by the gate.
#     The client registers through services.integration.<name>.oidc; its
#     secret reaches the unit via LoadCredential (the pocket-id
#     client-secrets dir is 0750 pocket-id, unreadable for User=lars) and
#     the launcher hands the app the CREDENTIAL path — the value never
#     rides argv or an env file. No secret = passkeys only, logged.
#     Startup is OIDC-gated (mkOidcGate): the app does discovery once at
#     boot and refuses to start behind a dead auth.home.lan.
#   - STATE ADOPTED IN PLACE (crm doctrine): the unit runs as the primary
#     user against the app's own default data dir
#     ~/.config/summit-planner/ — the pre-deploy dev database is adopted
#     with zero migration. The planner journal IS the schema.
#   - identity.db (the account, its Pocket ID link, sessions; MaxUsers 1)
#     is created beside the planner DB on first login. Break-glass for a
#     damaged identity store: stop unit, move identity.db aside, restart;
#     the next Pocket ID login re-creates the single user and the gate
#     re-promotes it (planner DB never touched). A lost Pocket ID passkey
#     is recovered in Pocket ID, not here.
{ inputs, ... }:
{
  flake.nixosModules.summit-planner =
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
        serviceOneshotDefaults
        onFailure
        ioTier
        mkOidcGate
        ports
        ;
      cfg = config.services.summit-planner;
      domain = config.networking.domain;
      oidcGate = mkOidcGate {
        inherit pkgs domain;
        serviceName = subdomain;
      };
      oidcIssuer = "https://auth.${domain}";
      # Secret hand-off: ExecStart runs as the primary user, the pocket-id
      # secret only as root — systemd copies it into the unit's credentials
      # directory (LoadCredential), and this launcher forwards the PATH.
      # A missing secret (client not provisioned yet) degrades to the
      # passkey-only posture instead of crash-looping.
      launch = pkgs.writeShellScript "summit-planner-launch" ''
        set -euo pipefail
        args=(
          -addr 127.0.0.1:${toString cfg.port}
          -db ${stateDir}/summit-planner.db
          -identity-db ${stateDir}/identity.db
          -rpid ${publicHost}
          -origin ${publicOrigin}
          -secure true
        )
        secret="''${CREDENTIALS_DIRECTORY:-/dev/null}/pocket-id-secret"
        if [ -s "$secret" ]; then
          args+=(
            -oidc-issuer ${oidcIssuer}
            -oidc-client-id ${subdomain}
            -oidc-client-secret-file "$secret"
          )
          echo "summit-planner: Pocket ID sign-in enabled (${oidcIssuer})"
        else
          echo "summit-planner: Pocket ID client secret absent — passkeys only until the client is provisioned" >&2
        fi
        exec ${pkg}/bin/summit-planner "''${args[@]}"
      '';
      user = config.users.primaryUser;
      group = "users";
      subdomain = "summit-planner";
      publicHost = "${subdomain}.${config.networking.domain}";
      publicOrigin = "https://${publicHost}";
      # The LIVE data directory (home, NOT StateDirectory — the crm
      # adopt-in-place standing decision; the dev DB is the seed data).
      stateDir = "/home/${user}/.config/summit-planner";
      backupDir = "/mnt/pool/backups/summit-planner";
      # Same derivation the upstream `nix build` produces (its own lock
      # governs the vendorHash — NON-FOLLOWER class, see the input block).
      pkg = inputs.summit-planner.packages.${pkgs.stdenv.hostPlatform.system}.default;
    in
    {
      options.services.summit-planner = {
        enable = lib.mkEnableOption "summit-planner, the conference planner web app (passkey-gated, served at ${subdomain} vHost)";

        port = lib.mkOption {
          type = lib.types.port;
          default = ports.summit-planner;
          description = "Loopback listen port (lib/ports.nix registry).";
        };
      };

      imports = [
        # Platform-truth catalog entry (ADR-008): unconditional — requires
        # nixosModules.catalog (auto-discovered; VM tests must co-import).
        {
          services.catalog.summit-planner = {
            inherit subdomain;
            inherit (cfg) port;
            description = "summit-planner — conference-attendance & budget planner (Pocket ID SSO + passkeys)";
            healthPath = "/healthz";
          };
        }
      ];

      config = lib.mkIf cfg.enable {
        services.integration.summit-planner = lib.optionalAttrs (options ? services.integration) {
          enable = true;
          inherit subdomain;
          inherit (cfg) port;
          unit = "summit-planner.service";
          # Plain layer (0/1): the app's passkey login owns entry — a
          # forward-auth shell would double-auth. The unit binds loopback
          # only; Caddy is the LAN door (wildcard cert, proxyTo).
          vHost.layer = "plain";
          # Native OIDC (Layer 1): the app runs the authorization-code +
          # PKCE flow against Pocket ID itself. Callback must match the
          # app's derived redirect byte-for-byte (<origin>/auth/oauth/
          # PocketID/callback).
          oidc = {
            name = "Summit Planner";
            clientId = subdomain;
            launchURL = publicOrigin;
            callbackURLs = [ "${publicOrigin}/auth/oauth/PocketID/callback" ];
            pkceEnabled = true;
          };
          monitored = true;
          checks = [
            {
              name = "summit-planner";
              group = "Productivity";
              # /healthz is PUBLIC (200 ok / 503 when the cqrs system is
              # unhealthy) and the guard passes loopback Host headers —
              # the one probe surface that needs no session.
              path = "/healthz";
              interval = "1m";
              conditions = [
                "[STATUS] == 200"
                "[RESPONSE_TIME] < 500"
              ];
              alert = "summit-planner down — conference planner unreachable (${publicHost})";
            }
          ];
          homepage = {
            name = "Summit Planner";
            group = "Productivity";
            description = "Conference attendance & budget (Pocket ID or passkey)";
            icon = "google-calendar.png";
          };
          backup = {
            directory = backupDir;
            filePattern = "*.db";
            maxAgeHours = 25;
          };
        };

        systemd.services.summit-planner = {
          description = "summit-planner — local conference planner web app";
          inherit (oidcGate) after;
          inherit (oidcGate) wants;
          wantedBy = [ "multi-user.target" ];
          inherit onFailure;
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          serviceConfig = lib.mkMerge [
            # Home must stay reachable (adopted-in-place data dir) but
            # read-only; the ONLY writable exception is the app's own dir
            # (sqlite journal + WAL sidecars write there).
            (harden {
              ProtectHome = "read-only";
              ReadWritePaths = [ stateDir ];
            })
            (serviceDefaults { })
            # BE/4 — the standard service tier: tiny single-user sqlite
            # app, nothing that should contend with interactive tiers.
            ioTier.service
            {
              User = user;
              Group = group;
              # identity.db (+ its -wal/-shm sidecars) carry passkey/session
              # bearer material; sqlite mints them 0644 via default umask
              # (observed live 2026-11-22, chmodded once by hand) — force the
              # private mode at every (re)creation instead.
              UMask = "0077";
              # OIDC discovery at startup goes to auth.<domain> over TLS
              # signed by the internal CA: point Go at the system pool.
              SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
              # The OIDC gate's own budget is 300 s (mkOidcGate).
              TimeoutStartSec = "6min";
              # Read by systemd (root) from Pocket ID's 0750 secrets dir.
              LoadCredential = [
                "pocket-id-secret:${config.services.pocket-id.dataDir}/client-secrets/${subdomain}"
              ];
              # WebAuthn posture = the public vHost (RPID must equal the
              # browser's host; -secure for the TLS-terminated cookies).
              # The upstream guard allowlist derives from these same
              # flags, so the launcher's flag block is both the identity
              # posture and the boundary posture. It appends the OIDC
              # flags when the Pocket ID credential is present.
              ExecStart = launch;
            }
          ];
        };

        # Pool leaf creator (cv-backup-dir / crm-backup-dir pattern).
        systemd.services.summit-planner-backup-dir = {
          description = "Create summit-planner backup directory on the HDD pool";
          wantedBy = [ "multi-user.target" ];
          unitConfig.RequiresMountsFor = [ "/mnt/pool" ];
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = "root";
              RemainAfterExit = true;
            }
            # ReadWritePaths targets the MOUNT ROOT (226/NAMESPACE
            # lesson): on a fresh pool the leaf does not exist yet.
            (harden {
              MemoryMax = "128M";
              ReadWritePaths = [ "/mnt/pool" ];
              CapabilityBoundingSet = "CAP_CHOWN CAP_FOWNER CAP_DAC_OVERRIDE";
            })
            (serviceOneshotDefaults { })
          ];
          path = [ pkgs.coreutils ];
          script = ''
            mkdir -p ${backupDir}
            chown ${user}:${group} ${backupDir}
            chmod 0755 ${backupDir}
          '';
        };

        # Nightly WAL-safe snapshots of BOTH durable databases (the sqlite
        # backup API against the RUNNING server; crm-backup pattern).
        # Deviation from crm: identity.db legitimately does not exist
        # until the first passkey registration (MaxUsers 1), so an absent
        # identity DB is a SKIP-with-note, not a refusal — only a missing
        # planner DB fails the run (sqlite would mint a healthy-looking
        # empty artifact otherwise).
        systemd.services.summit-planner-backup = {
          description = "summit-planner journal + identity backup (WAL-safe sqlite snapshots)";
          after = [
            "summit-planner.service"
            "summit-planner-backup-dir.service"
          ];
          wants = [ "summit-planner-backup-dir.service" ];
          unitConfig.RequiresMountsFor = [ backupDir ];
          inherit onFailure;
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          path = [ pkgs.python3 ];
          script = ''
            set -euo pipefail
            python3 - ${stateDir} ${backupDir} <<'PY'
            import datetime, os, sqlite3, sys

            state_dir, backup_dir = sys.argv[1], sys.argv[2]
            stamp = datetime.date.today().isoformat()
            for name in ("summit-planner", "identity"):
                src_path = os.path.join(state_dir, name + ".db")
                if not os.path.exists(src_path):
                    if name == "identity":
                        print(f"summit-planner-backup: {src_path} absent — no passkey registered yet, skipping")
                        continue
                    raise SystemExit(f"summit-planner-backup: {src_path} missing — refusing empty backup")
                dst_path = os.path.join(backup_dir, f"{name}-{stamp}.db")
                src = sqlite3.connect(src_path)
                dst = sqlite3.connect(dst_path)
                src.backup(dst)
                dst.close()
                src.close()
                # identity.db carries passkey/session tables (bearer
                # material) — tighter mode than the journal snapshot.
                os.chmod(dst_path, 0o600 if name == "identity" else 0o644)
                print(f"summit-planner-backup: wrote {dst_path}")
            PY
            # 30-day retention: one snapshot per night per database,
            # oldest fall off.
            find ${backupDir} \( -name "summit-planner-*.db" -o -name "identity-*.db" \) -mtime +30 -delete
          '';
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = user;
              Group = group;
              ReadWritePaths = [ backupDir ];
            }
            (serviceOneshotDefaults { })
            ioTier.background
          ];
        };

        systemd.timers.summit-planner-backup = {
          description = "Nightly summit-planner backup (journal + identity)";
          wantedBy = [ "timers.target" ];
          after = [ "mnt-pool.mount" ];
          timerConfig = {
            # 03:55 — staggered after crm (03:40), before work hours.
            OnCalendar = "*-*-* 03:55:00";
            RandomizedDelaySec = "10min";
            Persistent = true;
          };
        };
      };
    };
}
