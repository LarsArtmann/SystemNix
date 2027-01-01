# Runbook: docs/services/media-atlas.md
# MediaAtlas federation hub — DELEGATION layer (SUPERB phase-2 F2,
# 2026-11-08): the product repo owns the generic hub contract
# (nix/nixos-module.nix in LarsArtmann/media-atlas — the `atlas serve`
# unit shape, the nightly timer family with its ordering semantics, the
# hub user), imported via inputs.media-atlas.nixosModules.default.
# Milestone M11 of the media-atlas auth-migration plan (its
# docs/planning/2026-12-03_15-52_SUPERB-cqrs-htmx-setup-auth-migration-plan.md)
# was EXECUTED here: the session-login half on 2026-12-04, its Pocket ID
# half (the hub.auth.oidc values, the client registration, the secret
# credential) on 2026-12-06 once upstream had landed OIDC (media-atlas
# `4741720`, in this lock).
# SystemNix layers ONLY site specifics:
#   1. media_atlas PG role with READ-ONLY access to the immich DB
#      (smart_search embeddings for the hub's vector store) — converged by
#      a root oneshot (peer-auth postgres via runuser, the shared
#      immich-api-key-provision pattern).
#   2. Optional: Immich read-only access to the DiscordSync attachment
#      archive (DiscordSync ADR-061 external-library runbook): the immich
#      user joins the discordsync group for DAC read, and
#      BindReadOnlyPaths enforces RO at the namespace level.
#   3. Session-login site values (hub.auth.publicUrl + the owner e-mail +
#      the Pocket ID OIDC triple): the hub's own login (Pocket ID primary,
#      passkeys beside it) replaced the INBOUND hub API key and its
#      provisioner on 2026-12-04. The OUTBOUND Immich key is DECLARED via
#      services.immich.apiKeys.media-atlas-hub and minted by the shared
#      root converger immich-api-key-provision (scopes asset.read/view/
#      statistics + tag.read + library.read).
#   4. Fleet layer ON the upstream-owned units: harden bounds (serve 6G /
#      poll+lane 512M / umap 2G), ioTier.background (NOT on umap — its
#      idle-class nightly knobs come from upstream), onFailure toasts,
#      the postgresql + immich-key-provision dependency edges on the serve
#      unit.
#   5. The pool journal-DB backup family (dbBackup: atlas.db and the
#      identity store) + restic extraPaths + the integration registry
#      fan-out (map.home.lan, plain layer — the hub's own session login is
#      the single auth gate) + the Pocket ID client row (native OIDC, the
#      registry's `oidc` field: Layer 1) with its secret handed to the
#      serve unit through a systemd credential.
#   6. The write-ahead log trim (walTrim: a truncating checkpoint every 15
#      minutes while atlas.db-wal is over 256 MiB; body and policy in
#      scripts/media-atlas-wal-trim.sh).
# Upstream-option surface (services.media-atlas.hub.*): enable, package,
# user, group, port, auth.{publicUrl,adminEmail,maxUsers,oidc.*},
# immich.{url,mlUrl,mlModel,keyFile}, pollEmbeddings, umapNightly (incl.
# fitProgram), laneJoin — all declared UPSTREAM; this layer sets the site
# values and never re-declares them.
{ inputs, ... }:
{
  flake.nixosModules.media-atlas =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (import ../../../lib/default.nix lib)
        harden
        mkPoolDirUnit
        serviceDefaults
        serviceOneshotDefaults
        onFailure
        ports
        ioTier
        ;
      cfg = config.services.media-atlas;
      hubCfg = cfg.hub;
      archivePath =
        if cfg.immichExternalLibrary.importPath != null then
          cfg.immichExternalLibrary.importPath
        else if config.services.discordsync.attachmentsDir != null then
          config.services.discordsync.attachmentsDir
        else
          "${config.services.discordsync.dataDir}/attachments";

      # The hub's state (journal DB, identity.db + the outbound Immich key)
      # — systemd StateDirectory=media-atlas owns creation/permissions for
      # the serve unit; immich-api-key-provision installs the same directory
      # before the hub's FIRST boot so the key exists when serve reads it.
      stateDirName = "media-atlas";
      stateDir = "/var/lib/${stateDirName}";

      # The body of media-atlas-wal-trim.service: the committed script,
      # shellcheck'd by writeShellApplication and fixture-tested by
      # checks.<system>.media-atlas-wal-trim-selftest.
      walTrimScript = pkgs.writeShellApplication {
        name = "media-atlas-wal-trim";
        runtimeInputs = [ pkgs.sqlite ];
        text = builtins.readFile ../../../scripts/media-atlas-wal-trim.sh;
      };

      # The registry vHost and the session login's public URL share one
      # name: the hub derives its passkey RP ID from the URL, so a second
      # spelling of the subdomain would be a split brain.
      subdomain = "map";
      hubPublicUrl = "https://${subdomain}.${config.networking.domain}";

      # Pocket ID SSO (owner directive 2026-12-06). The hub speaks native
      # OIDC through its cqrs-htmx identity bundle — Layer 1: the vHost
      # stays plain, no forward-auth above it. Three things must name the
      # client identically and never drift: the Pocket ID client row, the
      # secret FILE the provisioner writes (client-secrets/<clientId>) and
      # the hub's --auth-oidc-client-id flag. One binding serves all three.
      # The provider key is the hub's own constant (identity.ProviderKey in
      # media-atlas) and is baked into its callback path: a fact about the
      # binary, not a free choice here.
      oidcClientId = "media-atlas";
      oidcProviderKey = "pocket-id";

      # The Pocket ID row the hub depends on, pinned as LITERALS on purpose
      # (the paperless precedent): an assertion that reads the same bindings
      # it checks is immune to a mutation moving both sides. It is applied
      # to the PROVISIONED client list, the registry fan-out's result.
      mediaAtlasOidcClientOk =
        client:
        client.clientId == "media-atlas"
        && client.pkceEnabled
        &&
          client.callbackURLs == [
            "https://map.${config.networking.domain}/auth/oauth/pocket-id/callback"
          ];

      # Same gate as the gatus/miniflux enableOidc: the client exists only
      # where the provisioner runs. Off would mean no oidc values, no
      # credential and no client row — the hub would run passkey-only,
      # which upstream ships with OPEN registration; the assertion at the
      # bottom of this module refuses that posture on a hub host.
      oidcEnabled =
        (config.services.pocket-id-config.enable or false)
        && (config.services.pocket-id-config.provision.enable or false);

      # Root converger: idempotent read-only grants for the hub role. Peer
      # auth on the local socket means the LOGIN role is only usable by the
      # OS user of the same name (TCP requires a password this role does not
      # have) — zero new trust surface.
      pgRoConverger = pkgs.writeShellApplication {
        name = "media-atlas-pg-ro";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.postgresql
          pkgs.util-linux
        ];
        text = ''
          set -euo pipefail
          role="${cfg.user}"
          db="${cfg.database.name}"
          psql() { runuser -u postgres -- psql -d "$db" -v ON_ERROR_STOP=1 "$@"; }

          if ! psql -tAc "SELECT 1 FROM pg_roles WHERE rolname='$role'" | grep -q 1; then
            psql -c "CREATE ROLE $role LOGIN"
            echo "media-atlas-pg-ro: created role $role"
          fi
          psql -c "GRANT CONNECT ON DATABASE $db TO $role" >/dev/null
          psql -c "GRANT USAGE ON SCHEMA public TO $role" >/dev/null
          psql -c "GRANT SELECT ON ALL TABLES IN SCHEMA public TO $role" >/dev/null
          # Keep tables created by FUTURE Immich migrations readable: Immich
          # runs its migrations as the immich role, so default privileges are
          # set FOR ROLE immich (requires the superuser this converger runs as).
          psql -c "ALTER DEFAULT PRIVILEGES FOR ROLE immich IN SCHEMA public GRANT SELECT ON TABLES TO $role" >/dev/null
          echo "media-atlas-pg-ro: converged ($role has read-only access to db $db)"

          # Schema fingerprint: Phase-0 evidence (media-atlas TODO item 1) and
          # the anchor the hub's `atlas doctor` pins against the deployed Immich
          # version (plan L16). Absent table = WARN, not FAIL — the grants above
          # are the convergence contract; smart_search presence is Immich's
          # business (ML smart-search toggle), not this converger's.
          if psql -tAc "SELECT to_regclass('smart_search')" | grep -q smart_search; then
            echo "media-atlas-pg-ro: smart_search schema fingerprint:"
            psql -c "SELECT column_name || ' ' || data_type FROM information_schema.columns WHERE table_name='smart_search' ORDER BY ordinal_position"
            echo "media-atlas-pg-ro: smart_search rows: $(psql -tAc 'SELECT count(*) FROM smart_search')"
          else
            echo "media-atlas-pg-ro: WARN smart_search table not found in $db (ML smart search disabled or schema drifted past the converger)" >&2
          fi
        '';
      };

      # `atlas` from the repo flake (floating input): committed vendor/
      # tree, so the sandbox build needs no GOPRIVATE fetch setup.
      # doCheck=false: the media-atlas input ships a stale generated
      # docs/catalog/domain.d2; its own TestCatalogArtifactsCurrent gate
      # rejects it until upstream regenerates the artifact.
      atlasPkg =
        inputs.media-atlas.packages.${pkgs.stdenv.hostPlatform.system}.atlas.overrideAttrs
          (_old: {
            doCheck = false;
          });

      # The UMAP sidecar wrapper from the SAME input (flake app: python3 +
      # umap-learn around scripts/umap_fit.py) — single provenance with
      # atlasPkg, no second lock surface to drift.
      umapFitProgram = inputs.media-atlas.apps.${pkgs.stdenv.hostPlatform.system}.umap-fit.program;

      # Root converger: make the DiscordSync attachment tree group-readable
      # so the Immich crawler can walk it (ADR-061 external-library grant:
      # the immich user IS in the discordsync group, and the archive ROOT
      # is 0770 discordsync:discordsync). The per-channel subdirs the
      # DiscordSync writer creates carry a restrictive umask though — the
      # FIRST scan EACCES'd on attachments/00 while the root listed fine
      # (2026-10-29, immich-server journal). chmod g+rX is idempotent and
      # cheap on the ~5.5k-file tree; the deploy loop re-runs it so new
      # subdirs converge. Durable writer-side fix (UMask on the DiscordSync
      # unit) stays a DiscordSync-lane follow-up — ADR-061 keeps that repo
      # change-free for MVP.
      archivePermConverger = pkgs.writeShellApplication {
        name = "media-atlas-archive-perms";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.findutils
        ];
        text = ''
          set -euo pipefail
          archive="${archivePath}"
          if [ ! -d "$archive" ]; then
            echo "media-atlas-archive-perms: $archive missing (pool unmounted?) — nothing to converge" >&2
            exit 0
          fi
          find "$archive" -depth -exec chmod g+rX -- {} +
          echo "media-atlas-archive-perms: converged group-read on the archive tree"
        '';
      };
    in
    {
      # The generic hub contract (serve unit, nightly timers, hub user)
      # lives upstream — importing it here makes inputs.media-atlas the
      # single source of that truth.
      imports = [ inputs.media-atlas.nixosModules.default ];

      options.services.media-atlas = {
        enable = lib.mkEnableOption "MediaAtlas site layer: read-only Postgres role on the immich DB (smart_search) for the hub, optional Immich external-library read access to the DiscordSync archive, the session-login site values, pool journal backups, and the fleet layer over the upstream hub units (services.media-atlas.hub.* — declared by inputs.media-atlas.nixosModules.default)";

        database.name = lib.mkOption {
          type = lib.types.str;
          default = "immich";
          defaultText = "immich";
          description = "Target database for the read-only role (the shared-cluster immich DB).";
        };

        user = lib.mkOption {
          type = lib.types.str;
          default = "media_atlas";
          description = "Hub OS user and matching PG role (peer auth on the local socket requires role name == OS user name); feeds services.media-atlas.hub.user.";
        };

        immichExternalLibrary.enable = lib.mkEnableOption "Immich read-only access to the DiscordSync attachments archive (external library, DiscordSync ADR-061 runbook: group read + namespace-level RO bind)";

        immichExternalLibrary.importPath = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          defaultText = "resolved from services.discordsync (attachmentsDir when set, else <dataDir>/attachments)";
          description = "Override for the archive path Immich reads (null = derive from the discordsync module).";
        };

        hub.dbBackup = {
          enable = lib.mkEnableOption "the nightly journal DB dump onto the HDD pool (online sqlite .backup, 14d retention, browser-history/cv pattern; the dir rides restic-app-dumps via extraPaths)";

          calendar = lib.mkOption {
            type = lib.types.str;
            default = "*-*-* 05:00";
            description = "OnCalendar for the journal dump (after the nightly refresh windows, before restic-app-dumps' 05:45 pickup).";
          };
        };

        # Write-ahead log trim (2027-01-01). atlas.db-wal reached 8.76 GiB
        # on 2026-12-24 and 8.59 GiB on 2027-01-01, four hours after a hub
        # start: a walker (lane join, embedding poll) reads for up to its
        # 40-minute timeout while the hub writes, no checkpoint finishes
        # under it, and when it ends SQLite reuses the log from its first
        # frame without shrinking the file (the hub's DSN sets no
        # journal_size_limit). Every snapshot of the root held those bytes.
        hub.walTrim = {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Write-ahead log trim of the hub's journal: at every calendar tick one truncating checkpoint of atlas.db while its -wal file is over thresholdBytes. On by default.";
          };

          thresholdBytes = lib.mkOption {
            type = lib.types.ints.positive;
            default = 268435456;
            description = "Size of atlas.db-wal in bytes above which the trim runs its checkpoint (256 MiB).";
          };

          busyTimeoutMs = lib.mkOption {
            type = lib.types.ints.positive;
            default = 5000;
            description = "How long the truncating checkpoint waits for a moment with no writer and every reader on the database file, in milliseconds. While it waits it holds no lock.";
          };

          calendar = lib.mkOption {
            type = lib.types.str;
            default = "*:0/15";
            description = "OnCalendar of the trim timer (every 15 minutes).";
          };
        };
      };

      config = lib.mkMerge [
        # Peer-auth principal for the hub-less groundwork case (PG role +
        # external library alone). When the hub is enabled the UPSTREAM
        # module owns identity creation (same media_atlas principal via
        # the hub.user/group sets below) — creating it here too would
        # collide on the description string.
        (lib.mkIf (cfg.enable && !cfg.hub.enable) {
          users.groups.${cfg.user} = { };
          users.users.${cfg.user} = {
            isSystemUser = true;
            group = cfg.user;
            description = "MediaAtlas federation hub (read-only peer-auth PG access to immich smart_search)";
          };
        })

        # Site values for the upstream-owned hub options (single source:
        # the media-atlas flake input; port from the registry; loopback
        # Immich URLs). Set under the site gate so a bare hub.enable on an
        # enable=false host stays an assertion error instead of half-site.
        (lib.mkIf cfg.enable {
          services.media-atlas.hub = lib.mkMerge [
            {
              package = atlasPkg;
              inherit (cfg) user;
              group = cfg.user;
              port = ports.media-atlas;
              immich = {
                url = "http://127.0.0.1:${toString (config.services.immich.port or 2283)}";
                mlUrl = "http://127.0.0.1:${toString ports.immich-ml}";
              };
              umapNightly.fitProgram = umapFitProgram;
            }
            # The session-login options exist upstream only from media-atlas
            # `19141c5`. Guarded, so this consumer still evaluates against a
            # lock that predates that rev: an unguarded reference would fail
            # every evo-x2 eval from the commit until the next lock wave, and
            # the float is a separate, proven step.
            (lib.optionalAttrs (options ? services.media-atlas.hub && options.services.media-atlas.hub ? auth) {
              auth = {
                # A hostname, never an IP: the hub derives its passkey RP ID
                # and its OIDC redirect URL from this value and refuses to
                # start without it on its loopback bind.
                publicUrl = hubPublicUrl;
                # The one account the admin panel opens for. It must equal
                # the e-mail of the owner's Pocket ID identity: the first
                # Pocket ID login provisions the single account with the
                # claim's e-mail, and the panel authorizer matches on it.
                adminEmail = "lars@larsartmann.cloud";
                # One account slot, upstream's default, set here so the
                # runbook's cap is a site value, not a bump-able default.
                maxUsers = 1;
              }
              // (lib.optionalAttrs (oidcEnabled && options.services.media-atlas.hub.auth ? oidc) {
                oidc = {
                  issuer = "https://auth.${config.networking.domain}";
                  clientId = oidcClientId;
                  # systemd expands ${CREDENTIALS_DIRECTORY} on the
                  # ExecStart command line (systemd.exec(5), Credentials;
                  # braces are REQUIRED: a bare $CREDENTIALS_DIRECTORY/x
                  # parses as one variable NAME and expands to nothing —
                  # probed live on systemd 262). The upstream module
                  # renders this value straight into
                  # --auth-oidc-client-secret-file, so the flag names the
                  # LoadCredential copy on the serve unit below and the
                  # secret never lands on disk a second time.
                  clientSecretFile = "\${CREDENTIALS_DIRECTORY}/pocket-id-secret";
                };
              });
            })
          ];
        })

        (lib.mkIf cfg.enable {
          systemd.services.media-atlas-pg-ro = {
            description = "MediaAtlas read-only Postgres role converger (grants on the immich DB via peer-auth postgres)";
            after = [
              "postgresql.service"
            ];
            wants = [
              "postgresql.service"
            ];
            # multi-user-wanted (crowdsec-setup pattern): the deploy.sh
            # provisioner loop's is-enabled gate admits it, so every deploy
            # re-converges the grants. Boot-time run covers DB-restore healing.
            wantedBy = [ "multi-user.target" ];
            inherit onFailure;
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                RemainAfterExit = true;
                ExecStart = lib.getExe pgRoConverger;
                TimeoutStartSec = "2min";
                # Root BY DESIGN (discordsync-immich-key-provision pattern):
                # peer-auth postgres via runuser and ALTER DEFAULT PRIVILEGES FOR
                # ROLE immich need superuser; no secret exists to authenticate
                # with. NoNewPrivileges stays OFF — runuser is setuid and the
                # script legitimately needs it.
                NoNewPrivileges = false;
                ProtectSystem = "strict";
                PrivateTmp = true;
              }
              # io-tier-coverage-audit: every boot-gated unit carries a tier.
              ioTier.background
            ];
          };

          # --- Immich external-library read access (ADR-061 runbook) ---
          users.users.immich.extraGroups = lib.mkIf cfg.immichExternalLibrary.enable [
            config.services.discordsync.group
          ];
          systemd.services.immich-server = lib.mkIf cfg.immichExternalLibrary.enable {
            # Mount-gated (226 class): a detached DAS fails the unit loudly
            # instead of scanning a root-fs shadow path.
            unitConfig.RequiresMountsFor = [ archivePath ];
            # Namespace-level RO over the group-rwx archive dir: Immich never
            # writes external-library files, and the bind makes that a kernel
            # guarantee instead of an application promise.
            serviceConfig.BindReadOnlyPaths = [ archivePath ];
          };

          systemd.services.media-atlas-archive-perms = lib.mkIf cfg.immichExternalLibrary.enable {
            description = "MediaAtlas archive permission converger (group-read on the DiscordSync attachment tree for the Immich crawler)";
            # Skip cleanly (result=condition) while the pool is detached —
            # atticd-bootstrap treatment (attic.nix; sweep 2026-11-24). The
            # old RequiresMountsFor made the unit result=dependency BEFORE
            # the converger's own "-d missing → nothing to converge" guard
            # could run: the script had the skip semantics but the hard
            # mount dep defeated them at every detached-DAS boot/switch.
            # Condition on the archive dir itself (pool absent → dir absent
            # → skip; the in-script guard stays as belt). after
            # mnt-pool.mount (ordering-only) avoids the slow-DAS wrong-skip.
            # The ConditionPathIsMountPoint leg is the
            # mount-gating-audit-accepted form — dir-existence alone would
            # pass on a root-fs shadow dir (the audit's
            # silent-write-absorption class).
            after = [ "mnt-pool.mount" ];
            unitConfig.ConditionPathIsMountPoint = [ "/mnt/pool" ];
            unitConfig.ConditionPathIsDirectory = [ archivePath ];
            wantedBy = [ "multi-user.target" ];
            # Converge BEFORE the crawler can scan.
            before = [ "immich-server.service" ];
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                RemainAfterExit = true;
                ExecStart = lib.getExe archivePermConverger;
                TimeoutStartSec = "10min";
                # chmod on a discordsync-owned tree needs root; no secret, no
                # runuser — NoNewPrivileges stays ON.
                ProtectSystem = "strict";
                PrivateTmp = true;
                ReadWritePaths = [ archivePath ];
              }
              ioTier.background
            ];
          };

          # Declare the OUTBOUND Immich key onto the shared Immich converger
          # (same key name "media-atlas-hub (nix-managed)", same plain-token
          # file path, same scopes the retired media-atlas-key-provision unit
          # minted before it moved here — existing file + row converge as a
          # no-op, so the migration is seamless).
          services.immich.apiKeys.media-atlas-hub = {
            permissions = [
              "asset.read"
              "asset.view"
              "asset.statistics"
              "tag.read"
              "library.read"
            ];
            keyFile = "${stateDir}/immich-key";
            owner = cfg.user;
            group = cfg.user;
            restartUnits = [ "media-atlas.service" ];
          };
        })

        # ── Fleet layer on the UPSTREAM-owned hub units ──────────────────
        # The upstream module provides the full unit shapes (ExecStart,
        # StateDirectory, Type=notify without WatchdogSec, start-limit
        # window, the nightly ordering semantics); this layer adds only
        # what is site policy: fleet harden bounds, ioTier.background
        # (never on umap — its idle-class nightly knobs come from
        # upstream), onFailure toasts, and the serve unit's dependency
        # edges onto the site convergers.
        (lib.mkIf (cfg.enable && hubCfg.enable) {
          systemd.services.media-atlas = {
            inherit onFailure;
            after = [
              "postgresql.service"
              "immich-api-key-provision.service"
              # The LoadCredential below reads the Pocket ID client secret
              # when the unit starts, so the provisioner that writes it must
              # have run first — at boot and inside a switch transaction.
            ]
            ++ lib.optionals oidcEnabled [ "pocket-id-provision.service" ];
            wants = [
              "postgresql.service"
            ]
            ++ lib.optionals oidcEnabled [ "pocket-id-provision.service" ];
            # immich-api-key-provision renders the outbound Immich key the
            # serve flags point at, so it must have converged before the hub
            # starts; if it failed, onFailure pages instead of the hub flapping
            # on a missing key file. Hard ordering (not just wants) so a failed
            # converger never boots a hub on a missing key.
            #
            # pocket-id-provision stays wanted and ordered, never required and
            # never PartOf: Requires=/PartOf= would propagate every restart of
            # the provisioner to the hub, and deploy.sh restarts it in its
            # provisioner loop — the hub would bounce there AND again in its
            # own batch right after (the double bounce that SIGKILLs a start
            # mid journal replay, 2026-11-24). That batch runs after the loop,
            # so its ONE bounce is also what re-binds the credential after a
            # rotated secret.
            requires = [
              "immich-api-key-provision.service"
            ];
            serviceConfig = lib.mkMerge [
              # ProtectSystem/ProtectHome passed INTO harden (not left at
              # its full/true defaults) so they match the upstream unit's
              # own mkDefault strict/read-only — equal values merge clean,
              # and strict (vs the old full) is the upstream contract:
              # StateDirectory keeps the journal + key files writable.
              # 2026-11-29: the old 1G bound (MemoryHigh 800 MiB) sat below the
              # unit's own start working set. The start replays the whole
              # journal (about 0.9 GB, more than the bound) and that read is
              # charged to this cgroup: live, the cgroup pinned at the high
              # mark (memory.peak 861 MB, memory.events high 16735, swap peak
              # 1.29 GB, 4.9 GB swapped out and 3.6 GB back in) and the
              # journal's pages evicted again (file 33 MB at rest), so every
              # restart re-read it cold from the QLC at BE/6. 2026-11-28
              # 16:23-17:31: one deploy restart took seven starts, five killed
              # at the 10-min TimeoutStartSec, hub down 68 min. Peak demand is
              # RSS + swap ≈ 2.1 GB plus the journal.
              (harden {
                MemoryMax = "6G";
                ProtectSystem = "strict";
                ProtectHome = "read-only";
              })
              (serviceDefaults { })
              (lib.optionalAttrs oidcEnabled {
                # systemd (PID 1, root) copies the client secret out of Pocket
                # ID's 0750 pocket-id:pocket-id directory at EVERY unit start
                # and hands it to this hardened unit as a read-only file
                # owned by the service user; ExecStart names it through
                # $CREDENTIALS_DIRECTORY (hub.auth.oidc.clientSecretFile
                # above). The hub user never gains entry to the client-secrets
                # directory: a compromised hub reads its own secret and no
                # other service's. A missing source FAILS the start
                # (243/CREDENTIALS, probed on systemd 262), so a hub that
                # cannot read its client secret never comes up in the
                # passkey-only posture, which upstream ships with open
                # registration.
                LoadCredential = [
                  "pocket-id-secret:${config.services.pocket-id.dataDir}/client-secrets/${oidcClientId}"
                ];
                # OIDC discovery and the token exchange go to auth.<domain>
                # over the dnsblockd-CA-signed TLS: point Go at the NixOS
                # bundle that carries it (browser-history/miniflux pattern).
                Environment = [
                  "SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt"
                ];
              })
              # The journal rides the QLC root — never compete with the
              # desktop or Immich for I/O.
              ioTier.background
            ];
          };

          systemd.services.media-atlas-poll-embeddings = {
            inherit onFailure;
            after = [ "postgresql.service" ];
            wants = [ "postgresql.service" ];
            serviceConfig = lib.mkMerge [
              (harden { MemoryMax = "512M"; })
              # BE/6 background, NOT idle: a seconds-long PG join should not
              # stall behind transcription storms the way an idle-class job may.
              ioTier.background
              (serviceOneshotDefaults { })
              # One tick walks every asset and every smart_search row with no
              # checkpoint: 3-5 min on a quiet night, and upstream's 10 min
              # ceiling killed 7 of 14 runs inside the 02:00-03:30 storm
              # window (2026-11-21..28). mkForce: upstream sets the value plain.
              {
                TimeoutStartSec = lib.mkForce "40min";
              }
            ];
          };

          systemd.services.media-atlas-umap = {
            inherit onFailure;
            serviceConfig = lib.mkMerge [
              (harden {
                MemoryMax = "2G"; # generous headroom, not a tight bound: numba JIT dominates
                ProtectSystem = "strict";
                # Root state dir included explicitly (not just the umap
                # subtree): project-coords writes the journal + WAL next
                # to atlas.db under strict — do not rely on the
                # StateDirectory exemption subtlety.
                ReadWritePaths = [
                  stateDir
                  "${stateDir}/umap"
                ];
              })
              (serviceOneshotDefaults { })
            ];
          };

          systemd.services.media-atlas-lane-join = {
            inherit onFailure;
            serviceConfig = lib.mkMerge [
              (harden { MemoryMax = "512M"; })
              # BE/6 background like the poll (NOT idle): same
              # seconds-walk-should-not-stall reasoning as the poll unit.
              ioTier.background
              (serviceOneshotDefaults { })
              # One run walks every asset's metadata (`atlas pull
              # --with-lanes`, idempotent): 3-8 min on a calm night, and
              # upstream's 10 min ceiling killed 5 of 8 runs
              # (2026-11-22..29), the last one at 14,000 assets and page 16
              # with the walk still progressing. Same class and value as
              # media-atlas-poll-embeddings. mkForce: upstream sets the
              # value plain.
              {
                TimeoutStartSec = lib.mkForce "40min";
              }
            ];
          };

          # ── Nightly journal DB backup onto the HDD pool (C10.3) ────────
          # Online `sqlite3 .backup` (safe against the live WAL writer) of
          # /var/lib/media-atlas/atlas.db onto /mnt/pool/backups, 14d
          # retention — the browser-history/cv pattern verbatim. Pool-leaf
          # creation is mount-gated (mkPoolDirUnit — no tmpfiles rule under
          # /mnt/pool). Default OFF: the units hard-depend on the pool
          # (RequiresMountsFor); evo-x2 opts in via configuration.nix.
          # The dir rides the restic app-dumps repo via that module's
          # extraPaths, and the freshness entry below (maxAge 26h) feeds
          # backup_healthy{backup="media-atlas"} — its per-backup freshness
          # gatus check pages when the nightly dump goes silent (the
          # aggregate check alone sat chronically red and masked this
          # outage; per-service checks landed 2026-11-04).
          systemd.services.media-atlas-backup-dir = lib.mkIf hubCfg.dbBackup.enable (mkPoolDirUnit {
            description = "Create MediaAtlas journal DB backup directory on the HDD pool";
            directory = "/mnt/pool/backups/media-atlas";
            # The backup unit runs as the peer-auth user (cfg.user), not
            # root — an unowned root:root 0755 leaf makes the nightly
            # `sqlite3 .backup` die on open (2026-11-03/04 failures).
            owner = cfg.user;
            mode = "0750";
          });

          systemd.services.media-atlas-backup = lib.mkIf hubCfg.dbBackup.enable {
            description = "MediaAtlas journal DB backup (online sqlite .backup)";
            after = [
              "media-atlas.service"
              "media-atlas-backup-dir.service"
            ];
            wants = [ "media-atlas-backup-dir.service" ];
            # Detached DAS fails the run as a clean dependency error, never
            # 226/NAMESPACE (btrbk doctrine).
            unitConfig.RequiresMountsFor = [ "/mnt/pool/backups/media-atlas" ];
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            path = [ pkgs.coreutils ];
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = cfg.user;
                Group = cfg.user;
                StateDirectory = stateDirName;
                TimeoutStartSec = "10min";
                ExecStart = pkgs.writeShellScript "media-atlas-backup" ''
                  set -euo pipefail
                  db="${stateDir}/atlas.db"
                  if [ ! -f "$db" ]; then
                    echo "media-atlas-backup: no atlas.db yet — nothing to back up"
                    exit 0
                  fi
                  backup_dir=/mnt/pool/backups/media-atlas
                  stamp=$(date +%Y-%m-%d)
                  dst="$backup_dir/atlas-$stamp.db"
                  # -readonly: a read-write open of the live WAL database
                  # can create/replace the -shm/-wal sidecars while the hub
                  # is down, poisoning the next hub start with
                  # SQLITE_READONLY (the 2026-09-22 uid-drift class).
                  ${lib.getExe pkgs.sqlite} -readonly "$db" ".backup '$dst'"
                  # The identity store (accounts, passkeys, sessions) is the
                  # one hub file a re-pull from Immich cannot rebuild. It
                  # appears with the hub's first start on a session-login
                  # build, so its absence is a skip, not a failure.
                  identity="${stateDir}/identity.db"
                  if [ -f "$identity" ]; then
                    identity_dst="$backup_dir/identity-$stamp.db"
                    ${lib.getExe pkgs.sqlite} -readonly "$identity" ".backup '$identity_dst'"
                    # Credential and session material: owner-only, whatever
                    # the unit's umask would have given the new file.
                    chmod 0600 "$identity_dst"
                    echo "media-atlas-backup: wrote $identity_dst"
                  fi
                  # 14-day retention (browser-history/cv pattern); the
                  # online .backup rewrites every page, nothing shared
                  # between nights. No grouped escaped-parenthesis
                  # pattern: an indented string keeps a backslash
                  # literal, so the grouped form reached bash with two
                  # backslashes and broke the syntax check at build
                  # time (2026-12-04).
                  find "$backup_dir" -name "atlas-*.db" -mtime +14 -delete
                  find "$backup_dir" -name "identity-*.db" -mtime +14 -delete
                  echo "media-atlas-backup: wrote $dst"
                '';
                ReadWritePaths = [ "/mnt/pool/backups/media-atlas" ];
              }
              (harden { MemoryMax = "512M"; })
              ioTier.background
              (serviceOneshotDefaults { })
            ];
          };

          systemd.timers.media-atlas-backup = lib.mkIf hubCfg.dbBackup.enable {
            description = "Nightly MediaAtlas journal DB backup";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = hubCfg.dbBackup.calendar;
              Persistent = true;
              RandomizedDelaySec = "10m";
            };
          };

          # ── Write-ahead log trim (2027-01-01) ───────────────────────────
          # Every 15 minutes: over thresholdBytes, one truncating
          # checkpoint as the hub's own user. The checkpoint waits at most
          # busyTimeoutMs for a quiet moment and takes no lock while it
          # waits, so the hub writes on; a run that met a walker ends 0
          # with "busy" in its line and the next run tries again. A size
          # that stays large is read in the unit's line and in the file,
          # never a failed unit every fifteen minutes. Body and policy:
          # scripts/media-atlas-wal-trim.sh.
          systemd.services.media-atlas-wal-trim = lib.mkIf (
            cfg.enable && cfg.hub.enable && hubCfg.walTrim.enable
          ) {
            description = "MediaAtlas journal DB write-ahead log trim (truncating checkpoint over a threshold)";
            after = [ "media-atlas.service" ];
            inherit onFailure;
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = cfg.user;
                Group = cfg.user;
                StateDirectory = stateDirName;
                TimeoutStartSec = "2min";
                ExecStart = lib.getExe walTrimScript;
                Environment = [
                  "MEDIA_ATLAS_WAL_DB=${stateDir}/atlas.db"
                  "MEDIA_ATLAS_WAL_THRESHOLD_BYTES=${toString hubCfg.walTrim.thresholdBytes}"
                  "MEDIA_ATLAS_WAL_BUSY_TIMEOUT_MS=${toString hubCfg.walTrim.busyTimeoutMs}"
                ];
              }
              (harden { MemoryMax = "256M"; })
              ioTier.background
              (serviceOneshotDefaults { })
            ];
          };

          systemd.timers.media-atlas-wal-trim = lib.mkIf (
            cfg.enable && cfg.hub.enable && hubCfg.walTrim.enable
          ) {
            description = "MediaAtlas journal DB write-ahead log trim";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = hubCfg.walTrim.calendar;
              Persistent = false;
              RandomizedDelaySec = "30s";
            };
          };

          # The dump dir joins the restic app-dumps repo (extraPaths —
          # extend, never redefine the fleet default list).
          services.restic-app-dumps.extraPaths = lib.mkIf hubCfg.dbBackup.enable [
            "/mnt/pool/backups/media-atlas"
          ];

          # Service-integration registry entry: fans out to the Caddy vHost
          # (map.home.lan, PLAIN layer — the hub's own session login is the
          # single auth gate; oauth2-proxy forward-auth would double-gate),
          # the Gatus checks, and the dashboard tile.
          services.integration = lib.optionalAttrs (options ? services.integration) {
            "media-atlas" = {
              enable = true;
              inherit (hubCfg) port;
              inherit subdomain;
              vHost.layer = "plain";
              # Native OIDC (Pocket ID), Layer 1: the hub runs its own OIDC
              # client, so the vHost stays plain (forward-auth above a
              # native-OIDC app is the double-auth loop). The callback is
              # byte-exact the hub's: <public URL>/auth/oauth/<provider key>/
              # callback (media-atlas identity.Derive + identity.ProviderKey).
              # The hub's OAuth library always sends PKCE S256 and Pocket ID
              # requires the client to allow it. The assertion at the bottom
              # of this module pins this row against the provisioned list.
              oidc =
                if oidcEnabled then
                  {
                    name = "MediaAtlas";
                    clientId = oidcClientId;
                    launchURL = hubPublicUrl;
                    callbackURLs = [
                      "${hubPublicUrl}/auth/oauth/${oidcProviderKey}/callback"
                    ];
                    pkceEnabled = true;
                  }
                else
                  null;
              checks = [
                {
                  name = "MediaAtlas hub ready";
                  group = "Media";
                  path = "/health/ready";
                }
                {
                  # The hub's search lane dials Immich ML (—immich-ml-url);
                  # probe the dependency so an ML outage pages here instead
                  # of surfacing as mystery 502s on the map.
                  name = "Immich ML (media-atlas search dependency)";
                  group = "Media";
                  url = "tcp://127.0.0.1:${toString ports.immich-ml}";
                  # TCP probes never produce an HTTP status: the registry's
                  # [STATUS] == 200 condition default cannot pass on tcp:// —
                  # chronic red since the check landed (0/100 results in the
                  # week to 2026-11-15). Same shape as the Mail Relay check.
                  conditions = [ "[CONNECTED] == true" ];
                }
                {
                  # Anonymous visitors land on the login page; it carries
                  # the product name and an error shell would not.
                  name = "MediaAtlas login page";
                  group = "Media";
                  path = "/";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 1000"
                    "[BODY] == pat(*MediaAtlas*)"
                  ];
                  alert = "MediaAtlas down — the federation hub at ${subdomain}.${config.networking.domain} does not serve its login page. Check: systemctl status media-atlas, journalctl -u media-atlas -n 50.";
                }
                {
                  # C10.2: the nightlies' last-success stamps (poll 02:00,
                  # umap 03:00, lane-join 04:00) as the hub reports them —
                  # "fresh" means every stamp exists and is inside the 36h
                  # budget (one missed night still passes: Persistent=true
                  # catches up). "unknown" fires pre-first-run on a fresh
                  # deploy and clears at 02:00.
                  name = "MediaAtlas nightlies fresh";
                  group = "Media";
                  path = "/health/timers";
                  interval = "15m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\"rollup\":\"fresh\"*)"
                  ];
                  alert = "MediaAtlas nightly stale — a last-success stamp is missing or >36h old (per-timer ages on /health/timers). Check: journalctl -u media-atlas-poll-embeddings -u media-atlas-umap -u media-atlas-lane-join -n 50.";
                }
              ]
              ++ lib.optionals oidcEnabled [
                {
                  # The Pocket ID sign-in door. The begin route runs OIDC
                  # discovery on first use, so a dead IdP, a lost client
                  # secret or a broken DNS/TLS path inside the hub's sandbox
                  # surfaces here within a minute instead of on the owner's
                  # next click (2026-12-06: the button answered 500 until the
                  # owner hit it). 302 = the redirect to Pocket ID's authorize
                  # endpoint; gatus does not follow it.
                  name = "MediaAtlas Pocket ID sign-in";
                  group = "Media";
                  path = "/auth/oauth/${oidcProviderKey}/begin";
                  interval = "60s";
                  conditions = [ "[STATUS] == 302" ];
                  alert = "MediaAtlas Pocket ID sign-in failing — the begin route on ${hubPublicUrl} does not redirect to Pocket ID (expected 302). Check: journalctl -u media-atlas -n 50, https://auth.${config.networking.domain}, and the hub's client secret in /var/lib/pocket-id/client-secrets/${oidcClientId}.";
                }
              ];
              homepage = {
                name = "MediaAtlas";
                group = "Media";
                description = "Federated semantic media map (Immich + DiscordSync)";
                # No atlas glyph in the homepage icon pack; photoprism is the
                # photo-map icon (the hub IS the map layer over Immich).
                icon = "photoprism.png";
              };

              # C10.3: backup-coordination freshness over the pool dump dir
              # (the nightly media-atlas-backup writes atlas-YYYY-MM-DD.db
              # there; restic-app-dumps mirrors the dir via extraPaths). The
              # registry's mtime check alerts when the nightly dump goes
              # silent — the journal is the irreplaceable artifact ( Immich
              # and DiscordSync can be re-walked; the ingested history and
              # projections cannot).
              backup = lib.mkIf hubCfg.dbBackup.enable {
                directory = "/mnt/pool/backups/media-atlas";
                filePattern = "atlas-*.db";
                maxAgeHours = 26;
              };
            };
          };
        })

        {
          assertions = [
            {
              # The upstream module gates its units on hub.enable alone; the
              # site layer (session-login site values, the Immich-key
              # provisioner the serve unit hard-requires, the PG role) hangs
              # off media-atlas.enable — keep the old coupling explicit.
              assertion = !cfg.hub.enable || cfg.enable;
              message = "services.media-atlas.hub.enable requires services.media-atlas.enable (the site layer provides the auth.publicUrl the serve unit requires and the Immich-key provisioner it hard-requires).";
            }
            {
              assertion = !hubCfg.umapNightly.enable || cfg.hub.enable;
              message = "services.media-atlas.hub.umapNightly.enable requires hub.enable (shared state dir, journal path and peer-auth user).";
            }
            {
              assertion = !hubCfg.pollEmbeddings.enable || cfg.hub.enable;
              message = "services.media-atlas.hub.pollEmbeddings.enable requires hub.enable (peer-auth media_atlas user + journal path).";
            }
            {
              assertion = !hubCfg.laneJoin.enable || cfg.hub.enable;
              message = "services.media-atlas.hub.laneJoin.enable requires hub.enable (state dir + Immich key file).";
            }
            {
              assertion = !hubCfg.dbBackup.enable || cfg.hub.enable;
              message = "services.media-atlas.hub.dbBackup.enable requires hub.enable (journal path + peer-auth user).";
            }
            {
              # A hub host must not sit in upstream's passkey-only posture:
              # that build has OPEN self-registration with one account slot,
              # reachable from the LAN and every NetBird peer.
              assertion = !cfg.hub.enable || oidcEnabled;
              message = "services.media-atlas.hub needs Pocket ID provisioning (services.pocket-id-config.enable and provision.enable): without its OIDC client the hub runs passkey-only, which upstream ships with open registration.";
            }
            {
              # The Pocket ID half and the hub half must describe ONE client.
              # This reads the PROVISIONED list (the registry fan-out's
              # result), so a broken oidc field, a dropped row or a drifted
              # callback all fail eval instead of every sign-in at runtime.
              assertion =
                !(cfg.enable && cfg.hub.enable && oidcEnabled)
                || (
                  (options.services.media-atlas.hub.auth ? oidc)
                  && hubCfg.auth.publicUrl == hubPublicUrl
                  && hubCfg.auth.oidc.issuer == "https://auth.${config.networking.domain}"
                  && hubCfg.auth.oidc.clientId == oidcClientId
                  && hubCfg.auth.oidc.clientSecretFile != ""
                  && builtins.any mediaAtlasOidcClientOk (
                    config.services.pocket-id-config.provision.oidcClients
                    ++ config.services.pocket-id-config.provision.extraOidcClients
                  )
                );
              message = "media-atlas: the hub's Pocket ID wiring is incoherent — services.media-atlas.hub.auth must carry the public URL ${hubPublicUrl}, issuer https://auth.${config.networking.domain}, client id ${oidcClientId} and a secret file, and the provisioned Pocket ID client list must contain { clientId = \"media-atlas\"; pkceEnabled = true; callbackURLs = [ \"https://map.${config.networking.domain}/auth/oauth/pocket-id/callback\" ]; }. Every Pocket ID sign-in would fail at the callback.";
            }
          ];
        }

        # Secret auto-rotation map (pocket-id-config.autoRotation.clientConsumers):
        # a rotated media-atlas secret restarts the hub, whose LoadCredential
        # is read at unit start (the miniflux/summit-planner form: a plain
        # restart reloads it). mkIf, never a top-level optionalAttrs: this
        # condition reads option VALUES, and an optionalAttrs condition is
        # forced while the module system only looks for this item's KEYS
        # under services.pocket-id-config — the infinite recursion that the
        # guard comment in integration.nix warns about (live 2026-12-07).
        (lib.mkIf (cfg.enable && hubCfg.enable && oidcEnabled) {
          services.pocket-id-config.autoRotation.clientConsumers.${oidcClientId} = [
            "media-atlas.service"
          ];
        })
      ];
    };
}
