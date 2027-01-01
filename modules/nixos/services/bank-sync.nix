# Runbook: docs/services/bank-sync.md
# bank-sync — SystemNix deployment overlay for the bank-sync service
#
# Upstream module (inputs.bank-sync.nixosModules.default, imported in
# systems/evo-x2.nix like the crush-daily wiring) declares services.bank-sync
# options + the systemd unit. SystemNix adds the house wiring:
#
#   - Dashboard binds 127.0.0.1:<ports.bank-sync> — Caddy vHost
#     banksync.<domain> (protectedVHost: LAN bypass + external forward-auth)
#     is the sole external entry point
#   - SQLite database on the mirrored HDD pool (/mnt/pool/services/bank-sync,
#     btrbk-pool snapshotted) instead of the QLC NVMe — same placement
#     decision as atticd (2026-08-18)
#   - Wise API key + Mercury API key (an empty key = provider not configured)
#     + AES-256 event encryption key from the sops template
#     "bank-sync-env" (see sops.nix). provider = "all" so the sync daemon
#     covers every provider whose key is present, not just Wise.
#   - Optional Wise SCA one-time-token drop-in (EnvironmentFile "-"-prefixed,
#     absent by default — see docs/services/bank-sync-sca.md for the 90-day
#     renewal runbook)
#   - Pool-gated storage-dir oneshot + house hardening (harden {},
#     serviceDefaults, onFailure, start limits, background I/O tier)
{ inputs, ... }: {
  flake.nixosModules.bank-sync =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.bank-sync;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        serviceOneshotDefaults
        onFailure
        ports
        ioTier
        mkSecretCheck
        ;
      envTemplate = config.sops.templates."bank-sync-env";
      # The paperless module is optional at eval scope (only evo-x2 + the
      # eval test carry it). nixpkgs assigns services.paperless.manage
      # (readOnly) ONLY when the service is enabled, so everything touching
      # it — the mint unit and the archival units it feeds — gates on the
      # same condition; the assertion below keeps the misconfig loud.
      paperlessPresent = options ? services.paperless;
      paperlessEnabled = paperlessPresent && config.services.paperless.enable;
      # The dashboard reads the archive for the documents an owner linked
      # to a transaction (bank-sync ADR-032: the archive answers the keys of
      # the transaction's bank_sync_receipt field). Upstream wires that read
      # only while its archive is configured, so the dashboard unit needs the
      # address and the token too; without them the row lists the ledger's
      # documents and none of the archive's (read 2027-01-01).
      archiveWired = cfg.paperlessArchive.enable && paperlessEnabled;
      # The archive's address for a browser: the vHost paperless.nix serves
      # (the page's anchors, bank-sync ADR-032 D9). Empty where the host names
      # no domain, and the anchors then keep the API address.
      paperlessPublicUrl = lib.optionalString (
        config.networking.domain != null
      ) "https://paperless.${config.networking.domain}";
      # Idempotent DRF token mint for the archival oneshot. drf_create_token
      # is get_or_create (rest_framework/authtoken management command): the
      # SAME admin token comes back on every run, so the unit is convergent
      # and safe to re-run before every archival start. The token exists
      # only in tmpfs (/run — RAM-backed, gone at reboot, never on disk);
      # this replaces the old paste-the-token-into-sops go-live, which is
      # why paperless archival can now be enabled with zero manual steps.
      # Inline `script` (not writeShellScript) so the eval regression test
      # can assert on the command content without IFD.
      # The mint runs as the paperless user (drf_create_token needs the
      # peer-auth PostgreSQL socket identity); the consumer unit runs as
      # bank-sync, so a root ExecStartPost ("+" prefix) hands the file over.
      mintChownScript = pkgs.writeShellScript "bank-sync-paperless-token-chown" ''
        chown bank-sync:bank-sync /run/bank-sync-paperless/env
        chmod 0400 /run/bank-sync-paperless/env
      '';
      # House policy: this deployment always encrypts events at rest. An
      # empty/missing sops key would silently downgrade bank-sync to
      # UNENCRYPTED (it treats an empty env var as "no key") — fail the unit
      # instead. A missing YAML key leaves the {{ marker unreplaced, which
      # bank-sync then rejects loudly at base64 decode; this check catches
      # the remaining silent case (key present but empty).
      checkEncryptionKey = mkSecretCheck pkgs {
        name = "bank-sync-encryption-key";
        secretPath = envTemplate.path;
        message = ''
          bank-sync: BANK_SYNC_SECURITY_ENCRYPTION_KEY is missing or empty in ${envTemplate.path}
            Re-create platforms/nixos/secrets/bank-sync-encryption.yaml (sops-encrypt a 32-byte base64 key to the host age public key in .sops.yaml), then redeploy.'';
        extraCheck = ''
          ${pkgs.gnugrep}/bin/grep -qE '^BANK_SYNC_SECURITY_ENCRYPTION_KEY=..' "$secret_path"
        '';
      };
      # Frozen Qonto CSV statement exports (pre-Wise era, 2022-12 →
      # 2023-05) in the bank-sync repo checkout on this host. The checkout
      # lives under DAC-private /home/lars, so service users can never read
      # it directly (the 2026-10-19 first-deploy lesson: ProtectHome=false
      # lifts only the sandbox layer, not file permissions) — the root
      # bank-sync-qonto-stage oneshot COPIES them into the dataDir below
      # and every consumer reads the staged copies. ConditionPathExists on
      # the SOURCES turns an absent checkout into a silent skip, never a
      # boot failure.
      qontoCsvTech = "/home/lars/projects/bank-sync/data/historical/qonto/transactions/technologies_gmbh.csv";
      qontoCsvHolding = "/home/lars/projects/bank-sync/data/historical/qonto/transactions/holding_gmbh.csv";
      # Full-history corpus (owner's Drive exports, 2025-02-24): OFX-converted
      # Qonto CSVs (Tech 2023-01-04→2025-02-24 x963, Holding
      # 2022-12-07→2025-02-05 x117; the 132 fragment rows above are bridged
      # onto their original UUIDs inside these files, so the idempotent
      # import skips them) + the 40 monthly statement PDFs the archival unit
      # uploads to Paperless (source of truth: repo commit 0ccc3a9b).
      qontoCsvTechFull = "/home/lars/projects/bank-sync/data/historical/qonto/transactions/technologies_gmbh_full_2025-02-24.csv";
      qontoCsvHoldingFull = "/home/lars/projects/bank-sync/data/historical/qonto/transactions/holding_gmbh_full_2025-02-24.csv";
      qontoStatementsSrc = "/home/lars/projects/bank-sync/data/historical/qonto/statements";
      # Staged copies (bank-sync-readable, btrbk-pool snapshotted with the
      # DB). The stage unit converges them on every activation/boot.
      qontoStageTech = "${cfg.dataDir}/qonto-import/technologies_gmbh.csv";
      qontoStageHolding = "${cfg.dataDir}/qonto-import/holding_gmbh.csv";
      qontoStageTechFull = "${cfg.dataDir}/qonto-import/technologies_gmbh_full_2025-02-24.csv";
      qontoStageHoldingFull = "${cfg.dataDir}/qonto-import/holding_gmbh_full_2025-02-24.csv";
      qontoStageStatements = "${cfg.dataDir}/qonto-import/statements";
      # Durable full-corpus staging (statements + transaction attachments +
      # Qonto fee invoices) for the convergent Paperless reconciliation.
      # Seeded once from the owner's Drive export and snapshotted with the
      # dataDir; the archiver is idempotent (checksum lookups, INSERT OR
      # IGNORE ledgers), so boot + weekly runs only heal gaps.
      qontoCorpusRoot = "${cfg.dataDir}/qonto-corpus";
      qontoCorpusArchiver = pkgs.writeShellApplication {
        name = "archive-qonto-corpus";
        runtimeInputs = [
          pkgs.bash
          pkgs.coreutils
          pkgs.curl
          pkgs.findutils
          pkgs.gawk
          pkgs.gnugrep
          pkgs.gnused
          pkgs.jq
          pkgs.poppler-utils # renamed from poppler_utils in pinned nixpkgs f9a75f41 (eval fix, residue session 2026-11-11)
          pkgs.rsync
          pkgs.sqlite
        ];
        text = builtins.readFile ../../../scripts/archive-qonto-corpus.sh; # path fix (residue session 2026-11-11): ../../ resolved to modules/scripts/
      };
      # The gate and stamp of the Qonto import (bank-sync-qonto-import): its
      # ExecCondition skips the unit while the staged CSVs are byte-identical
      # to the last complete import and otherwise waits for bank-sync.service;
      # its ExecStartPost writes the stamp after every file was imported.
      # Fixture-tested by scripts/test-bank-sync-qonto-import-gate.sh.
      qontoImportGate = pkgs.writeShellApplication {
        name = "bank-sync-qonto-import-gate";
        runtimeInputs = [
          pkgs.bash
          pkgs.coreutils
          pkgs.systemd
        ];
        text = builtins.readFile ../../../scripts/lib/bank-sync-qonto-import-gate.sh;
      };
      # How long the gate waits for bank-sync.service to be `active` (a
      # daemon in a restart loop under an IO storm never gets there); well
      # inside the import unit's TimeoutStartSec.
      qontoImportWaitSeconds = 300;
      qontoStageNames = lib.concatStringsSep " " (
        map baseNameOf [
          qontoStageTech
          qontoStageHolding
          qontoStageTechFull
          qontoStageHoldingFull
        ]
      );
    in
    {
      options.services.bank-sync.paperlessArchive = {
        enable = lib.mkEnableOption "weekly Paperless-ngx archival (statements + receipts)";

        timerCalendar = lib.mkOption {
          type = lib.types.str;
          default = "Sun *-*-* 03:00:00";
          description = ''
            systemd calendar for the archival timer. Default lands after the
            canary's Sunday 00:00 + 1h jitter window so the tripwire runs
            first and archival never alerts for an outage the canary already
            caught.
          '';
        };

        proofs = lib.mkEnableOption ''
          archiving each Wise transfer's SWIFT MT103 proof of payment as a
          plain text document beside the weekly receipts (appends --mt103
          to the archival run)
        '';
      };

      config = lib.mkMerge [
        (lib.mkIf cfg.enable {
          services.bank-sync = {
            # Caddy is the sole external entry point (defense-in-depth: the raw
            # HTTP server stays unreachable even if a firewall rule appears).
            addr = "127.0.0.1:${toString ports.bank-sync}";

            # Upstream defaults provider to "wise" (its Go default), which
            # leaves a configured Mercury token exercised only by the weekly
            # canary and absent from /banks. "all" builds one adapter per
            # configured provider and skips the unconfigured ones.
            provider = "all";

            # SQLite on the mirrored HDD pool, snapshotted nightly by btrbk-pool.
            dataDir = lib.mkDefault "/mnt/pool/services/bank-sync";

            # sops template renders BANK_SYNC_WISE_API_KEY=...,
            # BANK_SYNC_MERCURY_API_KEY=... (a read-only token since
            # 2026-11-29; an empty env var means "not configured" and
            # resolveAllProviders + the weekly canary skip it cleanly) and
            # BANK_SYNC_SECURITY_ENCRYPTION_KEY=... (KEY=VALUE env file).
            wiseApiKeyFile = config.sops.templates."bank-sync-env".path;
            mercuryApiKeyFile = config.sops.templates."bank-sync-env".path;
            encryptionKeyFile = config.sops.templates."bank-sync-env".path;

            # The `entities:` block (ADR-024 upstream) is config-file-only,
            # so it is declared here: the upstream module renders the list
            # into a store file and the unit starts with `--config <file>`
            # (upstream 37b5feca, 2026-12-30; until then the block reached no
            # NixOS deployment, and `bank-sync run` dropped the registry even
            # with a file). An id is the slug the dashboard puts in its
            # links; the two names are the entities this tree already names
            # (the Qonto import below). A provider's profile name is not one
            # of them (owner, 2026-12-14): its accounts stay under
            # Unassigned, so that row is expected to remain. A balance id is
            # the `id` column of the `balances` table in the data directory.
            # Read-only `configFile` is the rendered file (for
            # `bank-sync config validate`); `checks.bank-sync-legal-entities`
            # validates it on every evaluation of this tree.
            legalEntities = [
              {
                id = "artmann-holding-gmbh";
                name = "Artmann Holding GmbH";
                kind = "holding";
                balanceIds = [
                  108989341
                  108989445
                  108989474
                  8342493570783497676
                ];
              }
              {
                id = "artmann-technologies-gmbh";
                name = "Artmann Technologies GmbH";
                kind = "operating";
                balanceIds = [
                  50739256
                  50739434
                  57978904
                  118084224
                  54255095370649615
                ];
              }
            ];

            # Explicit package pin: SystemNix's nixpkgs carries no bank-sync
            # attr, so the module's mkPackageOption default cannot resolve.
            # vendorHash shim DROPPED 2026-10-07: upstream 4890be63's
            # flake.nix:424 declared exactly the got-hash (ax8CYIwS…) our
            # nixpkgs-followed graph computes — upstream ran the dance
            # themselves. SAME-DAY RECURRENCE: 728e719a bumped go.mod/go.sum
            # without redoing it and broke the deploy again; the fresh got
            # rd4R+EG5… was pasted UPSTREAM (ab2c9dcd, DiscordSync protocol).
            # The upstream-owned hash re-stales on every upstream source
            # touch — re-probe first, never re-pin blindly. Re-add a shim
            # only with a fresh first-hand got-hash (never invented) and
            # mirror it at the HM surface (systems/evo-x2.nix
            # programs.bank-sync) or the two surfaces build different drvs.
            # RE-ADDED 2026-11-06 (float wave), re-stalened 2026-11-10 and
            # 2026-11-11 — three waves of consumer-side treadmill.
            # DROPPED 2026-11-12: the daemon lock float to c21b018b re-staled
            # f080YRMG (got vqgbVyKF, 16:33 nh deploy log), and upstream's
            # own flake at c21b018b ALREADY BAKES exactly vqgbVyKF (their
            # nix-hash-fix flow) — context-aligned (same nixpkgs lock node
            # d4f25a3e; go-nix-helpers is eval-only for bank-sync, absent
            # from go.mod replaces). The upstream-owned hash re-stales on
            # upstream source touches: re-probe first, never re-pin blindly.
            # RE-ADDED 2026-12-31: locked rev e51d76a's upstream flake still
            # carries the stale vendorHash (specified LL7sCKGW, got E9UkmprP
            # from the first-hand deploy enumeration,
            # ~/.cache/grimmory-deploy-console.log). Mirror at
            # systems/evo-x2.nix programs.bank-sync or HM and the daemon build
            # different package drvs.
            # DROPPED again 2026-12-31, with the lock float to 37b5feca: that
            # rev's upstream flake carries the hash of its own module tree
            # (lV9kIzR5, flake.nix:372 there), so the e51d76a shim no longer
            # matched the source and the package builds un-shimmed
            # (checks.x86_64-linux.bank-sync-legal-entities builds it). The
            # mirror in systems/evo-x2.nix went in the same change: one drv.
            package = lib.mkDefault inputs.bank-sync.packages.${pkgs.stdenv.hostPlatform.system}.default;
          };

          # The pool mounts nofail — systemd-tmpfiles could create the dir on the
          # ROOT filesystem under the /mnt/pool mountpoint before the pool is up
          # (contaminating the NVMe). This oneshot runs only while the pool is
          # actually mounted (RequiresMountsFor fails loudly on a detached DAS) and
          # creates the directory with the service-user ownership the upstream
          # module expects (createHome is deliberately false upstream).
          systemd.services.bank-sync-storage-dir = {
            description = "Create bank-sync data directory on the HDD pool";
            wantedBy = [ "multi-user.target" ];
            unitConfig.RequiresMountsFor = [ cfg.dataDir ];
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = "root";
                RemainAfterExit = true;
              }
              (harden {
                # subvolume create needs CAP_SYS_ADMIN, chown CAP_CHOWN; chmod
                # AFTER chown (and on every re-run) targets a dir owned by
                # bank-sync, which requires CAP_FOWNER; harden{} defaults to an
                # empty bounding set which would EPERM all of them. Write access
                # to the PARENT is required to create the subvolume
                # (mkdir/chown/chmod on the dir itself is covered).
                CapabilityBoundingSet = "CAP_SYS_ADMIN CAP_CHOWN CAP_FOWNER CAP_DAC_OVERRIDE";
                ReadWritePaths = [ (dirOf cfg.dataDir) ];
              })
              (serviceOneshotDefaults { })
            ];
            script = ''
              dir=${toString cfg.dataDir}
              if [ ! -e "$dir" ]; then
                # Subvolume (not plain dir) so btrbk-pool can snapshot it —
                # mirrors the atticd pool placement. Falls back to a plain dir
                # only on non-btrfs filesystems.
                if ! ${pkgs.btrfs-progs}/bin/btrfs subvolume create "$dir"; then
                  mkdir -p "$dir"
                fi
              else
                mkdir -p "$dir"
              fi
              # chmod while root still owns a freshly created subvolume, chown
              # last — re-runs (dir already bank-sync-owned) rely on CAP_FOWNER
              # for the chmod, see the bounding set above.
              chmod 0750 "$dir"
              chown bank-sync:bank-sync "$dir"
            '';
          };

          # ONE-TIME fresh-start migration (2026-10-16, owner-ratified). The
          # 2026-10-14 hard pin (bank-sync 67dd64526) existed because any
          # post-re-pin binary crash-loops against the prod journal: the
          # go-cqrs-lite d15e0a48 key rendering addresses the existing
          # journal/snapshots under keys matching zero rows → exit-65
          # journal_snapshot_divergence (docs/services/bank-sync.md RE-FLOAT
          # gotcha). Instead of waiting on upstream key compatibility, the
          # cutover moves the prod dataDir aside ONCE so the floated binary
          # boots on an empty journal under the new key basis — all history is
          # Wise-derived and re-fetches via the full-history backfill after
          # the SCA re-approval. The archive dir IS the marker: re-runs and
          # every later boot no-op. Nothing is deleted (the archive keeps its
          # pre-move btrbk snapshots; the frozen subvolume drops out of
          # snapshots.nix, see docs/services/bank-sync.md). Same-FS rename is
          # atomic; the switch stops bank-sync before the start phase, and
          # Before= orders this ahead of both the daemon and storage-dir, so
          # the fresh subvolume is created only after the old one is moved.
          systemd.services.bank-sync-fresh-start = {
            description = "One-time bank-sync dataDir fresh-start migration (2026-10-16 key-basis cutover)";
            wantedBy = [ "multi-user.target" ];
            before = [
              "bank-sync.service"
              "bank-sync-storage-dir.service"
            ];
            # Skip cleanly (result=condition) while the pool is detached —
            # atticd-bootstrap treatment (attic.nix; sweep 2026-11-24). The
            # old RequiresMountsFor made the one-time migration
            # result=dependency at every boot while the DAS was away even
            # though the script's own guards make every post-migration run
            # a no-op. Condition = dataDir IS a directory: pool present ->
            # runs (archive guard no-ops); pool absent -> skip; a fresh
            # host (no dataDir ever) skips too, which is correct — the
            # pre-pool layout this migration fixed no longer exists to
            # migrate. after mnt-pool.mount (ordering-only) avoids the
            # slow-DAS wrong-skip. The ConditionPathIsMountPoint leg is the
            # mount-gating-audit-accepted form — dir-existence alone would pass
            # on a root-fs shadow dir (the audit's silent-write-absorption class).
            after = [ "mnt-pool.mount" ];
            unitConfig.ConditionPathIsMountPoint = [ "/mnt/pool" ];
            unitConfig.ConditionPathIsDirectory = [ cfg.dataDir ];
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = "root";
                RemainAfterExit = true;
              }
              (harden {
                # Rename on the pool needs write access to the parent; root
                # bypasses DAC only with the override capability (storage-dir
                # precedent). No chown/chmod here — rename preserves the
                # subvolume and its ownership untouched.
                CapabilityBoundingSet = "CAP_DAC_OVERRIDE";
                ReadWritePaths = [ (dirOf cfg.dataDir) ];
              })
              (serviceOneshotDefaults { })
            ];
            script = ''
              data="${toString cfg.dataDir}"
              archive="''${data}-pre-keybump-20261016"
              if [ -e "$archive" ]; then
                echo "bank-sync-fresh-start: $archive already present — migration already done, no-op"
                exit 0
              fi
              if [ ! -e "$data" ]; then
                echo "bank-sync-fresh-start: no $data (fresh host) — nothing to move"
                exit 0
              fi
              ${pkgs.coreutils}/bin/mv "$data" "$archive"
              echo "bank-sync-fresh-start: moved $data -> $archive (old journal preserved; history re-fetches from Wise via full-history backfill after SCA re-approval)"
            '';
          };

          systemd.services.bank-sync = {
            after = [
              "bank-sync-storage-dir.service"
              "nats.service"
            ]
            ++ lib.optionals archiveWired [ "bank-sync-paperless-token.service" ];
            wants = [
              "bank-sync-storage-dir.service"
              "nats.service"
            ]
            ++ lib.optionals archiveWired [ "bank-sync-paperless-token.service" ];
            # docs/agents/integration-registry.md step 5: every service sets start-limit bounds + onFailure.
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            inherit onFailure;
            # OTel traces → local SigNoz collector (Go otlptracehttp: bare
            # host:port, no scheme). Upstream gained OTLP exporter support
            # 2026-08-31 (cmd/bank-sync/tracing.go, DiscordSync pattern); with
            # older pinned revs this is a harmless noop until the flake bump.
            # Enforced by services.signoz-coverage (wiring "upstream" → "env"
            # after the input bump lands spans).
            environment.OTEL_EXPORTER_OTLP_ENDPOINT = "localhost:${toString ports.signoz-otlp-http}";
            # ADR-0009 mesh producer: every completed sync cycle publishes
            # its transactions.v1 envelopes to the local JetStream broker,
            # so the journal kernel ingests in real time instead of polling
            # export files. Broker loss degrades latency only (publishes are
            # logged and skipped); bank-sync's sync + dashboard never fail.
            environment.BANK_SYNC_MESH_ENABLED = "true";
            environment.BANK_SYNC_MESH_NATS_URL = "nats://127.0.0.1:${toString ports.nats}";
            serviceConfig = lib.mkMerge [
              {
                ExecStartPre = [ (lib.getExe checkEncryptionKey) ];
                # SCA break-glass OTT drop-in REMOVED (2026-11-11, the
                # stale-token poison law): presenting a stale token makes Wise
                # answer 403 REJECTED with NO fresh OTT — byte-identical to a
                # "tokenless" challenge — which cost ~6,300 unapprovable
                # challenges from 2026-09-14 to 2026-11-10 while a 2-month-old
                # token.env sat here. Break-glass tokens are single-session:
                # the file was renamed away on the host, the unit no longer
                # loads it, and approvals happen in the Wise app / dashboard
                # panel. If a future break-glass window ever needs an env
                # token again, it MUST be removed in the same session.
              }
              # The archive's address and token for the dashboard (see
              # archiveWired). The leading dash keeps a missing file from
              # stopping the dashboard: a failed mint at boot leaves the link
              # forms hidden and nothing else. The API address stays on the
              # loopback (what the dashboard calls); the page's anchors take
              # the public vHost (bank-sync ADR-032 D9: an anchor built from
              # the API address sends a browser to its own machine).
              (lib.optionalAttrs archiveWired {
                Environment = [
                  "BANK_SYNC_PAPERLESS_URL=http://127.0.0.1:${toString ports.paperless}"
                ]
                ++ lib.optional (paperlessPublicUrl != "") "BANK_SYNC_PAPERLESS_PUBLIC_URL=${paperlessPublicUrl}";
                EnvironmentFile = [ "-/run/bank-sync-paperless/env" ];
              })
              (harden {
                MemoryMax = "512M";
              })
              (serviceDefaults { })
              # SQLite on spinning rust, synced every 15m — never compete with
              # the desktop for I/O.
              ioTier.background
            ];
          };

          # Weekly live-API canary (landed 2026-09-12, bank-sync master-plan
          # T8): read-only smoke of every configured non-demo provider against
          # the real Wise API. The 12-week SCA silence (2026-06→09) was
          # invisible precisely because no independent tripwire ran; this timer
          # is that tripwire. Fails closed — OnFailure routes to the house
          # notifier; the JSON report lands next to the DB for post-mortems.
          systemd.services.bank-sync-canary = {
            description = "Bank-Sync weekly provider canary";
            after = [
              "network-online.target"
              "bank-sync-storage-dir.service"
            ];
            wants = [
              "network-online.target"
              "bank-sync-storage-dir.service"
            ];
            # StandardOutput appends into the pool dataDir — gate on the mount
            # (mount-gating-audit class; a detached DAS must FAIL loudly, not
            # append the report onto a root-fs shadow dir).
            unitConfig.RequiresMountsFor = [ cfg.dataDir ];
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = "bank-sync";
                Group = "bank-sync";
                # lib.getExe already yields <pkg>/bin/bank-sync — no /bin
                # concatenation (the 2026-08-29 draft's ExecStart bug).
                ExecStart = "${lib.getExe cfg.package} canary --provider all --json";
                # Same secret env as the daemon (Wise key; the encryption key
                # rides along harmlessly). The SCA OTT drop-in was removed with
                # the daemon's (stale-token poison law, 2026-11-11) — a canary
                # carrying a stale token reports tokenless challenges exactly
                # like the daemon did, masking real approvals.
                EnvironmentFile = [ envTemplate.path ];
                # Post-mortem report next to the DB (bank-sync-owned dataDir;
                # weekly JSON lines, btrbk-pool snapshots it with the DB).
                StandardOutput = "append:${cfg.dataDir}/canary-last.json";
              }
              (harden {
                # Read-only against the system except the report's directory.
                ReadWritePaths = [ cfg.dataDir ];
              })
              (serviceOneshotDefaults { })
            ];
          };

          systemd.timers.bank-sync-canary = {
            description = "Bank-Sync weekly provider canary timer";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = "weekly";
              # Catch up when the box was off; jitter avoids a fixed weekly
              # thunder minute.
              Persistent = true;
              RandomizedDelaySec = "1h";
            };
          };

          # Rev-drift tripwire: the RUNNING bank-sync binary must be the one
          # this generation declares. A unit that survives a switch without a
          # restart (failed restart, manual start from an old generation,
          # GC'd store path surfacing as '(deleted)') keeps serving stale
          # code while every config surface claims the new rev. ExecStart
          # embeds the store path, so a package bump normally restarts the
          # unit — this hourly /proc/<MainPID>/exe comparison is the
          # belt-and-suspenders that catches every path around that.
          # Runs as root: reading another unit's /proc/PID/exe needs it
          # (harden{} deliberately sets no Proc* keys, see lib/systemd docs).
          # Ordering only (never `wants`): a tripwire must not start the
          # service it monitors.
          systemd.services.bank-sync-rev-drift = {
            description = "Bank-Sync running-binary rev-drift tripwire";
            after = [ "bank-sync.service" ];
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = "root";
              }
              # CAP_SYS_PTRACE (2026-10-08): reading /proc/<pid>/exe of a
              # foreign-uid process (bank-sync runs as its own user) needs it;
              # the empty default CapabilityBoundingSet strips it from root,
              # readlink dies EACCES, and NixOS's implicit `set -e` in the
              # script wrapper then killed the unit BEFORE any diagnostic echo
              # — 40/40 silent false-positive failures since go-live (the
              # nix-build-cleanup CAP_DAC_OVERRIDE class).
              (harden { CapabilityBoundingSet = "CAP_SYS_PTRACE"; })
              (serviceOneshotDefaults { })
            ];
            script = ''
              expected="${lib.getExe cfg.package}"
              main_pid="$(${pkgs.systemd}/bin/systemctl show -p MainPID --value bank-sync.service)"
              if [ -z "$main_pid" ] || [ "$main_pid" = "0" ]; then
                echo "bank-sync-rev-drift: bank-sync.service has no MainPID (daemon down — the liveness check owns that alarm, failing here too so the state is never silent)" >&2
                exit 1
              fi
              # `|| true`: NixOS script wrappers run under `set -e` — a failed
              # readlink (EACCES/EPERM) must surface as the loud mismatch
              # report below, never a silent pre-echo death.
              running="$(${pkgs.coreutils}/bin/readlink "/proc/$main_pid/exe" || true)"
              if [ "$running" != "$expected" ]; then
                echo "bank-sync-rev-drift: running binary does not match the deployed generation." >&2
                echo "  running : $running" >&2
                echo "  expected: $expected" >&2
                echo "  The unit survived a generation switch without restarting onto the new binary. Re-run 'nix run .#deploy' and confirm bank-sync.service restarts; if it already did, find why the old binary is still live." >&2
                exit 1
              fi
              echo "bank-sync-rev-drift: OK ($running)"
            '';
          };

          systemd.timers.bank-sync-rev-drift = {
            description = "Bank-Sync rev-drift tripwire timer";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = "hourly";
              # Catch up when the box was off; jitter avoids a fixed thunder
              # minute shared with other hourly units.
              Persistent = true;
              RandomizedDelaySec = "5m";
            };
          };

          assertions = lib.optionals paperlessPresent [
            {
              assertion = !cfg.paperlessArchive.enable || config.services.paperless.enable;
              message = "bank-sync paperlessArchive.enable requires services.paperless.enable: the archival token mint (bank-sync-paperless-token) runs drf_create_token against the paperless DB";
            }
          ];

          # Weekly Paperless-ngx archival (statements + transfer receipts).
          # Zero-secret go-live: the API token is minted at archival time by
          # the bank-sync-paperless-token oneshot (idempotent drf_create_token,
          # tmpfs-only storage), the URL derives from lib/ports.nix — nothing
          # is pasted into sops, so enabling the flag is the ONLY step. The
          # oneshot shares the daemon's DB and Wise key but NEVER restarts
          # the daemon: idempotent ledgers make concurrent runs safe, and a
          # failed archival run must not perturb continuous sync.
          systemd.services.bank-sync-paperless-token =
            lib.mkIf (cfg.paperlessArchive.enable && paperlessEnabled)
              {
                description = "Bank-Sync Paperless archival - API token mint";
                after = [
                  "network-online.target"
                  "postgresql.service"
                ];
                wants = [
                  "network-online.target"
                  "postgresql.service"
                ];
                inherit onFailure;
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                unitConfig.RequiresMountsFor = [ config.services.paperless.dataDir ];
                path = [
                  pkgs.coreutils
                  pkgs.gnugrep
                ];
                script = ''
                  MINT_OUT=/run/bank-sync-paperless/env
                  umask 077
                  # Unlink the previous run's env file FIRST: the root
                  # ExecStartPost hands it to bank-sync (0400 bank-sync),
                  # and opening a foreign-owned 0400 file for truncation
                  # EPERMs as the paperless user — the 2026-10-19 02:50
                  # second-run failure (the Oct 18 first run minted clean,
                  # every later run died). Unlink needs only directory
                  # write, and paperless owns the 0711 RuntimeDirectory.
                  rm -f "$MINT_OUT"
                  token="$(${config.services.paperless.manage}/bin/paperless-manage drf_create_token admin)"
                  hex="$(printf '%s\n' "$token" | grep -oE '[0-9a-f]{40}' | head -n1)"
                  if [ -z "$hex" ]; then
                    echo "bank-sync-paperless-token: token extraction failed (unexpected drf_create_token output)" >&2
                    exit 1
                  fi
                  printf 'BANK_SYNC_PAPERLESS_TOKEN=%s\n' "$hex" > "$MINT_OUT"
                '';
                serviceConfig = lib.mkMerge [
                  {
                    Type = "oneshot";
                    # Django system checks write a probe file into the dataDir
                    # (paperless checks.py, 2026-09-16 EROFS lesson in
                    # paperless.nix) — paperless-user identity + write access.
                    User = config.services.paperless.user;
                    ReadWritePaths = [ config.services.paperless.dataDir ];
                    RuntimeDirectory = "bank-sync-paperless";
                    # 0711: bank-sync must traverse to its 0400 env file.
                    RuntimeDirectoryMode = "0711";
                    # Default (no) would DELETE the dir when this oneshot
                    # deactivates — before the archival unit ever reads its
                    # EnvironmentFile. tmpfs semantics are untouched: /run is
                    # RAM-backed and cleared at reboot.
                    RuntimeDirectoryPreserve = true;
                    TimeoutStartSec = "3min";
                    ExecStartPost = "+${mintChownScript}";
                  }
                  (harden { ProtectSystem = "strict"; })
                  (serviceOneshotDefaults { })
                ];
              };

          systemd.services.bank-sync-paperless =
            lib.mkIf (config.services.bank-sync.paperlessArchive.enable && paperlessEnabled)
              {
                description = "Bank-Sync weekly Paperless-ngx archival";
                after = [
                  "network-online.target"
                  "bank-sync-storage-dir.service"
                  "bank-sync-paperless-token.service"
                ];
                wants = [
                  "network-online.target"
                  "bank-sync-storage-dir.service"
                ];
                requires = [ "bank-sync-paperless-token.service" ];
                # The run opens and WRITES the SQLite DB (ledger rows) — fail
                # loudly on a detached pool instead of touching the root fs.
                unitConfig.RequiresMountsFor = [ cfg.dataDir ];
                inherit onFailure;
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                serviceConfig = lib.mkMerge [
                  {
                    Type = "oneshot";
                    User = "bank-sync";
                    Group = "bank-sync";
                    ExecStart =
                      "${lib.getExe cfg.package} paperless --receipts"
                      + lib.optionalString cfg.paperlessArchive.proofs " --mt103";
                    Environment = [
                      "BANK_SYNC_DATABASE_PATH=${cfg.dataDir}/data.db"
                      "BANK_SYNC_PAPERLESS_URL=http://127.0.0.1:${toString ports.paperless}"
                    ];
                    # Wise key + encryption key from the daemon env, the archive
                    # token from the runtime-minted tmpfs env file. The SCA OTT
                    # drop-in was removed with the daemon's (poison law, 2026-11-11).
                    EnvironmentFile = [
                      envTemplate.path
                      "/run/bank-sync-paperless/env"
                    ];
                    # A healthy run waits for the archive to consume every
                    # document (about 16 s each, measured 2026-12-18: 18
                    # statements in 5 minutes), and the first run after a
                    # broken period archives the whole gap. The oneshot
                    # default of 5 minutes cut such a run off before the
                    # receipts even started.
                    TimeoutStartSec = "6h";
                  }
                  (harden {
                    # Ledger writes land next to the DB.
                    ReadWritePaths = [ cfg.dataDir ];
                  })
                  (serviceOneshotDefaults { })
                ];
              };

          systemd.timers.bank-sync-paperless =
            lib.mkIf (config.services.bank-sync.paperlessArchive.enable && paperlessEnabled)
              {
                description = "Bank-Sync weekly Paperless-ngx archival timer";
                wantedBy = [ "timers.target" ];
                timerConfig = {
                  OnCalendar = cfg.paperlessArchive.timerCalendar;
                  # Catch up when the box was off.
                  Persistent = true;
                  RandomizedDelaySec = "30m";
                };
              };

          # Mercury transaction attachments ride the same weekly timer
          # (2026-12-30): `paperless --provider` takes ONE provider per run,
          # so the provider that files its documents as attachments on its
          # transaction rows gets a unit of its own beside the Wise run. It
          # is ordered AFTER that run so two archive runs never pile their
          # consumption tasks on Paperless at once, and it requires nothing
          # of it: a failed Wise run must not skip Mercury. The Mercury API
          # key comes from the daemon env file (BANK_SYNC_MERCURY_API_KEY, a
          # read-only token is enough); the provider serves no statements,
          # so the unit passes --receipts only. First live count
          # (2026-12-29): 23 attachments on 22 of 620 transactions, 21 of
          # them on one ARCHIVED account.
          systemd.services.bank-sync-paperless-mercury =
            lib.mkIf (config.services.bank-sync.paperlessArchive.enable && paperlessEnabled)
              {
                description = "Bank-Sync weekly Paperless-ngx archival of Mercury transaction attachments";
                after = [
                  "network-online.target"
                  "bank-sync-storage-dir.service"
                  "bank-sync-paperless-token.service"
                  "bank-sync-paperless.service"
                ];
                wants = [
                  "network-online.target"
                  "bank-sync-storage-dir.service"
                ];
                requires = [ "bank-sync-paperless-token.service" ];
                unitConfig.RequiresMountsFor = [ cfg.dataDir ];
                inherit onFailure;
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                # Started by the weekly archival timer alone, never a job of
                # the switch transaction (the qonto-import lesson of
                # 2026-12-19).
                wantedBy = [ "bank-sync-paperless.timer" ];
                serviceConfig = lib.mkMerge [
                  {
                    Type = "oneshot";
                    User = "bank-sync";
                    Group = "bank-sync";
                    ExecStart = "${lib.getExe cfg.package} paperless --provider mercury --receipts";
                    Environment = [
                      "BANK_SYNC_DATABASE_PATH=${cfg.dataDir}/data.db"
                      "BANK_SYNC_PAPERLESS_URL=http://127.0.0.1:${toString ports.paperless}"
                    ];
                    EnvironmentFile = [
                      envTemplate.path
                      "/run/bank-sync-paperless/env"
                    ];
                    TimeoutStartSec = "6h";
                  }
                  (harden {
                    ReadWritePaths = [ cfg.dataDir ];
                  })
                  (serviceOneshotDefaults { })
                ];
              };

          # ── Qonto historical statements: import + Paperless archival ──
          #
          # The pre-Wise era lives as Qonto CSV exports in the bank-sync
          # repo checkout (data/historical/qonto/transactions/, frozen
          # 2022-12 → 2023-05 exports). Two convergent oneshots make the
          # live deployment serve them:
          #
          #   1. bank-sync-qonto-import: `bank-sync import` (idempotent —
          #      deterministic FNV-1a transaction IDs, stable derived
          #      profile/balance IDs; re-runs skip already-known rows) into
          #      the daemon's real data.db. EXPLICIT BANK_SYNC_DATABASE_PATH
          #      — the 2026-10-17 side-DB trap (a bare CLI run minted a
          #      bank-sync.db twin next to data.db). Safe while the daemon
          #      runs: SQLite WAL serializes writers, the import process's
          #      own projection host applies the read tables the daemon
          #      queries, and qonto streams are never touched by the Wise
          #      sync (no aggregate conflicts). NOT safe while the daemon
          #      STARTS: its preflight holds the database and the import dies
          #      on SQLITE_BUSY (2026-12-19 23:43), which is why the unit is
          #      timer-driven and gated since 2026-12-20. The trailing junk
          #      row in the technologies export (line 106, date-only, no
          #      amount) is skipped with errors=1 in the log — the source
          #      file is a frozen export and stays untouched.
          #   2. bank-sync-qonto-paperless: uploads BOTH statement CSVs to
          #      Paperless-ngx with canonical metadata (correspondent
          #      Qonto, type Bank Statement, tags bank-sync+qonto, created
          #      = period end). Marker-gated in the dataDir; Paperless's
          #      checksum dedup absorbs any re-upload after a partial
          #      failure. Reuses the archival pair's runtime-minted token.
          #
          # Qonto ATTACHMENT receipts (paperless --provider qonto
          # --receipts) need Qonto Business API credentials that do not
          # exist yet — see docs/services/bank-sync.md §Qonto.
          #
          # The CSV paths reference the owner's repo checkout on this
          # host (see the let bindings above): ConditionPathExists turns a
          # moved/absent checkout into a silent skip (fresh hosts,
          # relocated repos), never a boot failure.
          # Root stage-copy: /home/lars is DAC-private, so the bank-sync
          # user cannot traverse to the repo checkout regardless of the
          # unit sandbox (live lesson 2026-10-19 02:51, first deploy:
          # import.open_file permission denied). Root reads the sources and
          # converges bank-sync-owned 0640 copies into the dataDir; every
          # consumer below reads the staged paths. Convergent on re-run;
          # never deletes; sources stay untouched.
          systemd.services.bank-sync-qonto-stage = {
            description = "Bank-Sync Qonto CSV stage-copy into the dataDir (root, convergent)";
            wantedBy = [ "multi-user.target" ];
            before = [
              "bank-sync-qonto-import.service"
              "bank-sync-qonto-paperless.service"
            ];
            after = [ "bank-sync-storage-dir.service" ];
            wants = [ "bank-sync-storage-dir.service" ];
            unitConfig = {
              RequiresMountsFor = [
                cfg.dataDir
              ]
              # ~/projects READER (2026-10-28 projects-subvol plan D6): the
              # historical Qonto sources live under ~/projects — without this
              # gate, a detached Samsung makes the stage unit read the STALE
              # @ shadow copies (ConditionPathExists still passes on the
              # shadow dir) and silently stage old CSVs. Conditional on the
              # mount being declared (VM/test hosts unaffected).
              ++ lib.optionals (builtins.hasAttr "/home/lars/projects" config.fileSystems) [
                "/home/lars/projects"
              ];
              ConditionPathExists = [
                qontoCsvTech
                qontoCsvHolding
                qontoCsvTechFull
                qontoCsvHoldingFull
                "${qontoStatementsSrc}/artmann-holding-gmbh"
                "${qontoStatementsSrc}/artmann-technologies-gmbh"
              ];
            };
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            path = [
              pkgs.coreutils
              pkgs.findutils
            ];
            script = ''
              install -D -m 0640 -o bank-sync -g bank-sync "${qontoCsvTech}" "${qontoStageTech}"
              install -D -m 0640 -o bank-sync -g bank-sync "${qontoCsvHolding}" "${qontoStageHolding}"
              install -D -m 0640 -o bank-sync -g bank-sync "${qontoCsvTechFull}" "${qontoStageTechFull}"
              install -D -m 0640 -o bank-sync -g bank-sync "${qontoCsvHoldingFull}" "${qontoStageHoldingFull}"
              # The stage directory belongs to the import's user: the
              # import's ExecStartPost writes its stamp (.import.sha256)
              # there. install -D creates a missing directory as root, and
              # the first timer run on 2026-12-20 failed on exactly that
              # ("Permission denied" on the stamp, unit failed after a
              # complete import).
              chown bank-sync:bank-sync "${cfg.dataDir}/qonto-import"
              chmod 0750 "${cfg.dataDir}/qonto-import"
              # Statement PDFs: preserve the <org>/<year>/ tree — the
              # archival unit derives org + statement month from the path
              # and the YYYY-MM filename prefix.
              # NUL-delimited find -print0 loop: the usual -d with an empty
              # argument cannot be spelled inside a Nix indented string (the
              # empty-string delimiter syntax is two single quotes, which is
              # the Nix escape prefix), so use the ANSI-C NUL form instead.
              while IFS= read -r -d $'\0' src; do
                rel="${qontoStatementsSrc}/"
                install -D -m 0640 -o bank-sync -g bank-sync "$src" "${qontoStageStatements}/''${src#$rel}"
              done < <(find "${qontoStatementsSrc}" -type f -name '*.pdf' -print0)
              staged=$(find "${qontoStageStatements}" -type f | wc -l)
              echo "bank-sync-qonto-stage: staged 4 Qonto CSVs + $staged statement PDFs into ${cfg.dataDir}/qonto-import/"
            '';
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = "root";
                TimeoutStartSec = "2min";
              }
              (harden {
                # Root must traverse the private /home/lars to read the
                # sources and needs chown/chmod on the staged files
                # (storage-dir capability precedent).
                ProtectHome = false;
                CapabilityBoundingSet = "CAP_CHOWN CAP_FOWNER CAP_DAC_OVERRIDE";
                ReadWritePaths = [ cfg.dataDir ];
              })
              (serviceOneshotDefaults { })
              ioTier.maintenance
            ];
          };

          systemd.services.bank-sync-qonto-import = {
            description = "Bank-Sync Qonto historical CSV import (idempotent, convergent)";
            # Timer-driven since 2026-12-20, never a job of the switch
            # transaction (the qonto-corpus change of 2026-11-25). With
            # `wantedBy = [ "multi-user.target" ]` every switch started the
            # import beside the restarting daemon, and the two met in the
            # daemon's startup preflight on the same database: SQLITE_BUSY
            # on the second file (2026-12-19 23:43, exit 69), and an IO
            # storm held the 03:06 run of 2026-12-20 for 16 min until
            # TimeoutStartSec killed it while the activation waited. The
            # timer's OnBootSec keeps the every-boot run.
            wantedBy = [ "bank-sync-qonto-import.timer" ];
            # Ordered after the daemon, never pulling it in: the
            # ExecCondition waits for bank-sync.service to be `active` (its
            # ExecStartPost readiness gate done, so its journal catch-up is
            # over and its startup preflight no longer holds the database)
            # before the import opens it.
            after = [
              "bank-sync-storage-dir.service"
              "bank-sync.service"
              "bank-sync-qonto-stage.service"
            ];
            wants = [
              "bank-sync-storage-dir.service"
              "bank-sync-qonto-stage.service"
            ];
            unitConfig = {
              RequiresMountsFor = [ cfg.dataDir ];
              # Staged copies, not the repo checkout (see the stage unit).
              ConditionPathExists = [
                qontoStageTech
                qontoStageHolding
                qontoStageTechFull
                qontoStageHoldingFull
              ];
            };
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = "bank-sync";
                Group = "bank-sync";
                # One ExecStart per org: profile names are permanent (they
                # derive stable IDs), so they are the legal entity names.
                # Fragments first, then the full-history exports: the
                # importer skips the 132 UUID-bridged overlap idempotently.
                ExecStart = [
                  "${lib.getExe cfg.package} import --file ${qontoStageTech} --profile \"Artmann Technologies GmbH\" --account \"Hauptkonto\" --currency EUR"
                  "${lib.getExe cfg.package} import --file ${qontoStageHolding} --profile \"Artmann Holding GmbH\" --account \"Hauptkonto\" --currency EUR"
                  "${lib.getExe cfg.package} import --file ${qontoStageTechFull} --profile \"Artmann Technologies GmbH\" --account \"Hauptkonto\" --currency EUR"
                  "${lib.getExe cfg.package} import --file ${qontoStageHoldingFull} --profile \"Artmann Holding GmbH\" --account \"Hauptkonto\" --currency EUR"
                ];
                Environment = [ "BANK_SYNC_DATABASE_PATH=${cfg.dataDir}/data.db" ];
                # Encryption key (events are encrypted at rest; the Wise
                # key rides along harmlessly and keeps the unit honest if
                # the import ever grows an API leg).
                EnvironmentFile = [ envTemplate.path ];
                # scripts/lib/bank-sync-qonto-import-gate.sh. The condition
                # skips the unit while the staged CSVs are byte-identical to
                # the last complete import (the stamp the ExecStartPost
                # writes after all four files): nothing opens the database.
                # Otherwise it waits for bank-sync.service; exit 1 is the
                # skip, 255 a failure systemd reports.
                ExecCondition = "${lib.getExe qontoImportGate} check ${cfg.dataDir}/qonto-import ${toString qontoImportWaitSeconds} ${qontoStageNames}";
                ExecStartPost = "${lib.getExe qontoImportGate} stamp ${cfg.dataDir}/qonto-import ${qontoStageNames}";
                # 15min (was 5min): the startup preflight alone measured 57s
                # on a calm box (doctor 2026-11-02) and the deploy battery's
                # daemon-restart contention pushed the whole unit past 300s —
                # the 2026-11-02 01:09 kill surfaced as a mislabeled
                # journal_snapshot_divergence (context canceled inside the
                # preflight), not a real divergence. The bound covers the
                # gate's wait too, which is why that wait is 5 min.
                TimeoutStartSec = "15min";
              }
              (harden {
                # Staged CSVs live inside the dataDir — no /home access
                # needed anymore. Journal + read tables land next to the DB.
                ReadWritePaths = [ cfg.dataDir ];
              })
              (serviceOneshotDefaults { })
              # One-time historical load on the HDD pool: never compete
              # with the daemon or the desktop for I/O.
              ioTier.maintenance
            ];
          };

          # The import's timer: 15 min after every boot and once a day. No
          # Persistent: OnBootSec already covers every boot, and a timer
          # whose OnBootSec lies in the past elapses at once when it starts,
          # so a switch that (re)creates the timer runs the import once
          # after it, outside the switch transaction; Persistent would add
          # a second start at the same boot.
          systemd.timers.bank-sync-qonto-import = {
            description = "Bank-Sync Qonto historical CSV import: 15 min after boot + daily";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "15min";
              OnCalendar = "*-*-* 07:00:00";
              RandomizedDelaySec = "30m";
            };
          };

          systemd.services.bank-sync-qonto-paperless =
            lib.mkIf (config.services.bank-sync.paperlessArchive.enable && paperlessEnabled)
              {
                description = "Bank-Sync Qonto statement PDFs -> Paperless-ngx archival (one-time, marker-gated)";
                wantedBy = [ "multi-user.target" ];
                after = [
                  "network-online.target"
                  "bank-sync-storage-dir.service"
                  "bank-sync-paperless-token.service"
                  "bank-sync-qonto-stage.service"
                ];
                wants = [
                  "network-online.target"
                  "bank-sync-storage-dir.service"
                  "bank-sync-qonto-stage.service"
                ];
                requires = [ "bank-sync-paperless-token.service" ];
                unitConfig = {
                  RequiresMountsFor = [ cfg.dataDir ];
                  # Staged statements tree (see the stage unit).
                  ConditionPathExists = [ "${qontoStageStatements}" ];
                };
                inherit onFailure;
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                path = [
                  pkgs.curl
                  pkgs.jq
                  pkgs.coreutils
                ];
                # Metadata is canonical at upload: correspondent/type/tags
                # are ensured find-or-create (the bank-sync SDK's own
                # ensure calls find the same objects later — same names).
                # Per-statement metadata derives from the staged tree shape
                # <org-dir>/<year>/YYYY-MM-*.pdf: title "Qonto Statement -
                # <legal entity> - YYYY-MM", created = first day of the
                # statement month. The org directory names are validated —
                # an unexpected tree is a loud failure, not a misfiled
                # archive document.
                script = ''
                  set -euo pipefail

                  # Per-set marker: the ORIGINAL unit uploaded the two span
                  # CSV extracts under qonto-paperless-import.done (2026-10-19
                  # 08:59, after the owner's manual DB restore) — this
                  # statements-only set carries its own marker so the 40
                  # monthly PDFs are not skipped by the old set's completion.
                  marker="${cfg.dataDir}/qonto-statements-paperless.done"
                  if [ -e "$marker" ]; then
                    echo "bank-sync-qonto-paperless: statements marker present - already archived, no-op"
                    exit 0
                  fi

                  base="$BANK_SYNC_PAPERLESS_URL"
                  token="$BANK_SYNC_PAPERLESS_TOKEN"

                  # --fail-with-body: a rejected upload must print the API's
                  # own error body to the journal (curl -f alone discards
                  # it — the 04:03 400 was opaque until this lesson).
                  api() {
                    curl -fsS --fail-with-body --retry 3 --retry-delay 2 -H "Authorization: Token $token" "$@"
                  }

                  # ensure_named <endpoint> <name> -> id (find-or-create by
                  # exact case-insensitive name). DRF name__iexact needs
                  # URL encoding for names with spaces (-G --data-urlencode).
                  # Diagnostics go to STDERR ONLY: this helper's stdout is
                  # consumed by $() capture — a create-echo on stdout
                  # pollutes the id with a multiline diagnostic and the
                  # upload then sends garbage form values (the 04:03
                  # HTTP-400 root cause: "correspondent=<created ...>"
                  # instead of a numeric id). The numeric guard makes any
                  # future pollution a loud unit failure, not a bad upload.
                  ensure_named() {
                    endpoint="$1"
                    name="$2"
                    id=$(api -G --data-urlencode "name__iexact=$name" "$base/api/$endpoint/" | jq -r '.results[0].id // empty' || true)
                    if [ -z "$id" ]; then
                      id=$(api -X POST -H 'Content-Type: application/json' -d "{\"name\":\"$name\"}" "$base/api/$endpoint/" | jq -r '.id')
                      echo "bank-sync-qonto-paperless: created $endpoint '$name' (id $id)" >&2
                    fi
                    case "$id" in
                      ""|*[!0-9]*)
                        echo "bank-sync-qonto-paperless: ensure_named($endpoint, '$name') produced a non-numeric id '$id' — refusing to upload with it" >&2
                        exit 1
                        ;;
                    esac
                    printf '%s' "$id"
                  }

                  correspondent_id=$(ensure_named correspondents Qonto)
                  doctype_id=$(ensure_named document_types "Bank Statement")
                  tag_banksync=$(ensure_named tags bank-sync)
                  tag_qonto=$(ensure_named tags qonto)
                  echo "bank-sync-qonto-paperless: correspondent=$correspondent_id doctype=$doctype_id tags=$tag_banksync,$tag_qonto"

                  # upload <file> <title> <created YYYY-MM-DD>
                  upload() {
                    echo "bank-sync-qonto-paperless: uploading $1 (created $3)"
                    api -X POST \
                      -F "document=@$1" \
                      -F "title=$2" \
                      -F "created=$3" \
                      -F "correspondent=$correspondent_id" \
                      -F "document_type=$doctype_id" \
                      -F "tags=$tag_banksync" \
                      -F "tags=$tag_qonto" \
                      "$base/api/documents/post_document/"
                  }

                  # Statement set: every staged PDF, sorted for a
                  # deterministic journal. Process substitution (not a pipe)
                  # keeps the counter in the main shell and exit fatal.
                  uploaded=0
                  while IFS= read -r -d $'\0' f; do
                    rel="''${f#"${qontoStageStatements}/"}"
                    org_dir="''${rel%%/*}"
                    # NB: NOT named `base` — that is the paperless API
                    # base URL used by upload()/api() (the 2026-10-20 09:52
                    # shadowing bug made curl resolve the filename as a
                    # host after the first iteration).
                    fname="''${rel##*/}"
                    # First 7 chars: YYYY-MM. (A ''${base%%-*} expansion
                    # strips from the FIRST hyphen and yields only the year
                    # - the 2026-10-20 09:13 activation failure.)
                    month=$(printf '%s' "$fname" | cut -c1-7)
                    case "$org_dir" in
                      artmann-holding-gmbh) org="Artmann Holding GmbH" ;;
                      artmann-technologies-gmbh) org="Artmann Technologies GmbH" ;;
                      *)
                        echo "bank-sync-qonto-paperless: unknown org directory '$org_dir' in staged tree ($rel) - refusing" >&2
                        exit 1
                        ;;
                    esac
                    case "$month" in
                      [0-9][0-9][0-9][0-9]-[0-9][0-9]) ;;
                      *)
                        echo "bank-sync-qonto-paperless: cannot derive YYYY-MM statement month from '$fname' - refusing" >&2
                        exit 1
                        ;;
                    esac
                    upload "$f" "Qonto Statement - $org - $month" "''${month}-01"
                    uploaded=$((uploaded + 1))
                  done < <(find "${qontoStageStatements}" -type f -name '*.pdf' -print0 | sort -z)

                  if [ "$uploaded" -lt 1 ]; then
                    echo "bank-sync-qonto-paperless: no statement PDFs found under ${qontoStageStatements} - not writing the marker" >&2
                    exit 1
                  fi

                  # Consumption is asynchronous (OCR + task queue, 2
                  # workers): poll until every uploaded statement is
                  # queryable by title + correspondent (paperless's own
                  # dedup/delete would leave a re-run's duplicates out of
                  # the count — the marker makes re-runs impossible anyway).
                  count=0
                  for _ in $(seq 1 60); do
                    count=$(api -G \
                      --data-urlencode "title__icontains=Qonto Statement" \
                      --data-urlencode "correspondent=$correspondent_id" \
                      "$base/api/documents/" | jq -r '.count')
                    if [ "$count" -ge "$uploaded" ]; then
                      break
                    fi
                    sleep 3
                  done

                  if [ "$count" -lt "$uploaded" ]; then
                    echo "bank-sync-qonto-paperless: only $count/$uploaded Qonto statements visible after the poll window - not writing the marker" >&2
                    exit 1
                  fi

                  echo "bank-sync-qonto-paperless: verified $count Qonto statement documents in the archive"
                  touch "$marker"
                  echo "bank-sync-qonto-paperless: marker written ($marker)"
                '';
                serviceConfig = lib.mkMerge [
                  {
                    Type = "oneshot";
                    User = "bank-sync";
                    Group = "bank-sync";
                    Environment = [ "BANK_SYNC_PAPERLESS_URL=http://127.0.0.1:${toString ports.paperless}" ];
                    # Runtime-minted DRF token from the archival pair.
                    EnvironmentFile = [ "/run/bank-sync-paperless/env" ];
                    TimeoutStartSec = "10min";
                  }
                  (harden {
                    # Staged CSVs live inside the dataDir — no /home access
                    # needed anymore. The completion marker lands in the dataDir.
                    ReadWritePaths = [ cfg.dataDir ];
                  })
                  (serviceOneshotDefaults { })
                  ioTier.service
                ];
              };

          # Convergent full-corpus reconciliation for the pre-Wise Qonto era:
          # every statement/attachment/fee-invoice document into Paperless
          # with canonical metadata, document -> transaction provenance in
          # the bank_sync_receipt / bank_sync_statement custom fields, and
          # transaction -> document rows in the bank-sync ledgers. The old
          # marker-gated qonto-paperless unit above uploads statements once
          # and can never heal a lost archive; this one re-derives the
          # archive state from checksums on every run.
          systemd.services.bank-sync-qonto-corpus =
            lib.mkIf (cfg.paperlessArchive.enable && paperlessEnabled)
              {
                description = "Bank-Sync Qonto full corpus -> Paperless-ngx reconciliation (convergent)";
                # Boot convergence WITHOUT boot gating (2026-11-25; the
                # btrfs-rescue-snapshot pattern). With `wantedBy =
                # [ "multi-user.target" ]` this oneshot is inactive after
                # every run (no RemainAfterExit), so EVERY switch
                # transaction started it again and the activation waited for
                # it (2026-11-25: 2m08s at 05:09, 28 min at 19:05 behind a
                # paperless storm, stopped by hand). The timer's OnBootSec
                # keeps the every-boot run.
                after = [
                  "network-online.target"
                  "bank-sync-storage-dir.service"
                  "bank-sync-paperless-token.service"
                  "paperless-web.service"
                ];
                wants = [
                  "network-online.target"
                  "bank-sync-storage-dir.service"
                  "paperless-web.service"
                ];
                requires = [ "bank-sync-paperless-token.service" ];
                inherit onFailure;
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                unitConfig = {
                  RequiresMountsFor = [ cfg.dataDir ];
                  ConditionPathExists = [ "${qontoCorpusRoot}/statements" ];
                };
                serviceConfig = lib.mkMerge [
                  {
                    Type = "oneshot";
                    User = "root";
                    ExecStart = "${qontoCorpusArchiver}/bin/archive-qonto-corpus --staging ${qontoCorpusRoot} --db ${cfg.dataDir}/data.db --url http://127.0.0.1:${toString ports.paperless} --token-file /run/bank-sync-paperless/env";
                    TimeoutStartSec = "2h";
                  }
                  (harden {
                    # Root reads the bank-sync-owned dataDir (0750) and
                    # writes the SQLite ledgers next to the DB.
                    CapabilityBoundingSet = "CAP_DAC_OVERRIDE";
                    ReadWritePaths = [ cfg.dataDir ];
                    MemoryMax = "1G";
                  })
                  (serviceOneshotDefaults { })
                  ioTier.maintenance
                ];
              };

          systemd.timers.bank-sync-qonto-corpus = lib.mkIf (cfg.paperlessArchive.enable && paperlessEnabled) {
            description = "Bank-Sync Qonto corpus reconciliation: every boot (10 min settle) + weekly";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "10min";
              OnCalendar = "Sun *-*-* 05:00:00";
              Persistent = true;
              RandomizedDelaySec = "15m";
            };
          };
        })
        # Service-integration registry entry: fans out to the Caddy vHost
        # (Layer 2 — money data minimum exposure), the Gatus checks
        # (dashboard, sync health, SCA sentinels, legal entities), and the
        # homepage tile. Replaces rows in caddy.nix / gatus-config.nix /
        # homepage.nix.
        (lib.optionalAttrs (options ? services.integration) {
          services.integration = lib.mkIf cfg.enable {
            bank-sync = {
              inherit (cfg) enable;
              subdomain = "banksync";
              port = ports.bank-sync;
              vHost.layer = "protected";
              # The daemon's DNS-rebinding guard 403s any non-localhost Host
              # on its loopback bind — rewrite the upstream Host to localhost.
              vHost.hostOverride = "localhost";
              checks = [
                {
                  name = "Bank-Sync";
                  group = "Finance";
                  url = "http://localhost:${toString ports.bank-sync}/";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 1000"
                    # Functional, not just liveness: the real dashboard (not
                    # an error shell) carries the page title.
                    "[BODY] == pat(*Bank-Sync Dashboard*)"
                  ];
                  alert = "Bank-Sync down — Wise transaction sync halted, dashboard at banksync.home.lan unreachable. Check: systemctl status bank-sync, journalctl -u bank-sync.";
                }
                # Sync-health probe: the dashboard check above stays GREEN
                # while every sync cycle fails (the 2026-08 invisible-outage
                # class). This endpoint pattern-matches /metrics instead: the
                # latest cycle must not have failed AND at least one successful
                # sync must have ever happened (the last-sync timestamp metric
                # only renders after a success). The failing leg reads the
                # per-provider failure STREAK, never bank_sync_sync_errors_total:
                # that counter only grows within a process, so "errors_total 0"
                # meant "no cycle has failed since the daemon started" and one
                # transient failure latched this alert red until the next
                # restart (2026-11-28: one failed cycle in the gen-1034 DNS
                # outage, recovered 16:41, still firing 11 h later with the
                # streak at 0). The streak drops back to 0 on the next good
                # cycle and is re-seeded from the event history when the daemon
                # restarts mid-outage. Anchored value-line form: a HELP/TYPE
                # comment can never satisfy it. One condition per configured
                # provider. Gatus cannot compute timestamp AGE — a stale-sync
                # (synced once, then scheduler died silently) needs PromQL;
                # covered by the sync_total delta in post-deploy checks until
                # Prometheus alerting lands here.
                {
                  name = "Bank-Sync Sync Health";
                  group = "Finance";
                  url = "http://localhost:${toString ports.bank-sync}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nbank_sync_sync_consecutive_failures{provider=\"wise\"} 0\n*)"
                    "[BODY] == pat(*bank_sync_last_sync_timestamp_seconds*)"
                  ];
                  alert = "Bank-Sync syncs are failing (or never succeeded) while the dashboard stays green — the August invisible-outage class. Check: journalctl -u bank-sync -n 100, then curl localhost:8097/metrics and read bank_sync_sync_consecutive_failures + bank_sync_last_sync_timestamp_seconds.";
                }
                # SCA approval-pending sentinel: bank_sync_sca_approval_pending
                # flips to 1 while any balance waits on a Wise SCA approval —
                # statements paused, degraded transfers fallback active,
                # dashboard GREEN. That combination stayed silent for 12
                # weeks in 2026-06..09; this is the push that ends the
                # silence. Anchored value-line pattern (\n<metric> <val>\n):
                # HELP/TYPE comment lines can never satisfy it, so a help
                # rewording can't turn the check phantom-green
                # (docs/agents/monitoring.md pat() trap classes).
                {
                  name = "Bank-Sync SCA Approval";
                  group = "Finance";
                  url = "http://localhost:${toString ports.bank-sync}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nbank_sync_sca_approval_pending 0\n*)"
                  ];
                  alert = "Bank-Sync: a Wise SCA approval is pending — statements paused while the dashboard stays green. Approve via the dashboard approval flow or the Wise app (~90-day cadence, runbook docs/services/bank-sync-sca.md); the one-time token is never surfaced here.";
                }
                # Tokenless-streak sentinel (M11.3/M4): the gauge counts
                # consecutive cycles whose SCA challenges carried NO one-time
                # token — the stale-break-glass signature (a presented token
                # Wise keeps rejecting without issuing a fresh one). Any
                # non-zero value breaks the anchored zero-line pattern, so the
                # alert fires on the FIRST poisoned cycle, not a threshold
                # later. The remediation text names the audit order the law
                # requires (environ + EnvironmentFiles before blaming Wise).
                {
                  name = "Bank-Sync SCA Tokenless Streak";
                  group = "Finance";
                  url = "http://localhost:${toString ports.bank-sync}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nbank_sync_sca_tokenless_streak_cycles 0\n*)"
                  ];
                  alert = "Bank-Sync: an SCA challenge cycle carried NO one-time token — the stale-break-glass signature (a presented token Wise rejects without issuing a fresh OTT; the 2026-09..11 incident class). Audit /proc/<pid>/environ and every EnvironmentFile for a stale wise.sca_approval_token BEFORE blaming Wise; runbook docs/services/bank-sync-sca.md.";
                }
                # Sustained-outage sentinel: bank_sync_sync_sustained_failure
                # flips to 1 once any provider fails >= 4 consecutive sync
                # cycles (~1h at the 15m default). The daemon owns the
                # windowing (single blips reset on recovery, streaks re-seed
                # after restart) so gatus only pattern-matches the text —
                # no PromQL for a ratio-over-time condition.
                # The check has a SECOND failure mode: the /metrics scrape
                # itself failing (timeout / non-200), which says nothing
                # about syncs. 2026-12-04 06:43 it fired three probes in a
                # row during the IO/thermal storm with every cycle green
                # and the streak at 0, and a one-cause text ("sustained
                # provider outage") sent the responder after an outage that
                # did not exist. The alert names both causes and how to
                # tell them apart (docs/services/bank-sync.md).
                {
                  name = "Bank-Sync Sync Sustained";
                  group = "Finance";
                  url = "http://localhost:${toString ports.bank-sync}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nbank_sync_sync_sustained_failure 0\n*)"
                  ];
                  alert = "Bank-Sync sustained-failure sentinel is red; two possible causes, tell them apart before acting. (1) GAUGE: bank_sync_sync_sustained_failure is 1, syncs failing >= 4 consecutive cycles (~1h), a sustained provider outage behind a green dashboard; check journalctl -u bank-sync -n 100 and read bank_sync_sync_consecutive_failures per provider on /metrics. (2) SCRAPE: the /metrics request itself failed (timeout or non-200); the exporter was starved (IO/thermal-storm class) and no sync failed; its cgroup also sits pinned at the 410M MemoryHigh throttle under load. SCRAPE is the verdict when the streak reads 0 once the endpoint answers and the sibling /metrics checks (Sync Health, SCA Tokenless Streak) went red in the same minutes; the 2026-12-04 06:43 case: all three fired together with every cycle green. Procedure: docs/services/bank-sync.md.";
                }
                # Legal-entities tripwire (2026-12-30). The `entities:` block
                # reached production twice late (no NixOS option for a
                # file-only block, then `bank-sync run` dropping the
                # registry even with the file), and both times the dashboard
                # stayed green with every account under one Unassigned row.
                # The entities fragment is the observable that needs no
                # account: with a loaded registry it lists every configured
                # entity, without one it is the "No entity data yet" empty
                # state. One condition per configured entity, so an entity
                # that loses its row pages on its own.
                {
                  name = "Bank-Sync Legal Entities";
                  group = "Finance";
                  url = "http://localhost:${toString ports.bank-sync}/partials/entities";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*data-entity-name=\"Artmann Holding GmbH\"*)"
                    "[BODY] == pat(*data-entity-name=\"Artmann Technologies GmbH\"*)"
                  ];
                  alert = "Bank-Sync lists a configured legal entity no more: the entities file is not loaded or the registry is not wired, while the dashboard stays green with every account under Unassigned. Check: systemctl show -p ExecStart bank-sync.service names --config; nix eval --raw .#nixosConfigurations.evo-x2.config.services.bank-sync.configFile, then bank-sync config validate --config <that path>; runbook docs/services/bank-sync.md.";
                }
              ];
              homepage = {
                name = "Bank Sync";
                group = "Finance";
                description = "Wise Transactions → SQLite (Event-Sourced)";
                # The bundled icon pack has no bank.png — google-finance is the
                # closest available finance glyph.
                icon = "google-finance.png";
              };
            };
          };
        })
      ];
    };
}
