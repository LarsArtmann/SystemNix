# Runbook: docs/services/journal.md
# journal-documents — daily Paperless-ngx evidence pipeline for the books.
#
# Runs the journal CLI's documents pipeline once a day, in order:
#   1. `journal documents pull`   — snapshot the archive into a documents.v1
#      export (metas + checksums + OCR content, names resolved)
#   2. `journal documents ingest` — import that export into the kernel's
#      documents read model (identical re-imports are provable no-ops; a
#      partial import exits non-zero and stops the chain right there)
#   3. `journal documents stamp`  — write journal_entry_id back onto the
#      archive documents (the stamp-back mirror of bank-sync's statement
#      stamp)
#
# Books-home contract (journal-backup.nix, the sibling unit): ~/books is
# USER data, deliberately outside /var/lib. The unit runs as the primary
# user with a single ReadWritePaths hole for the books dir, its CWD is the
# books dir (config's `database: journal.db` is CWD-relative:
# config.AbsoluteDatabase → filepath.Abs), and a missing books dir is a
# clean condition-skip, never a failure. The pipeline WRITES the books
# (ingest) — the same SQLite-WAL concurrency story as journal-import,
# bounded by the kernel's own idempotency contracts.
#
# The pulled export is deployment state, not books: it lands in the
# StateDirectory (stateDir, /var/lib/journal-documents) and is overwritten
# every run. The CLI's --out is temp+fsync+rename atomic, so a killed run
# never leaves a half-written export for the ingest.
#
# Secrets — the Paperless API token never touches the tree or sops. The CLI
# reads `paperless.url` / `paperless.token` from journal.yaml, and its
# koanf loader maps the env overrides JOURNAL_PAPERLESS_URL /
# JOURNAL_PAPERLESS_TOKEN onto those two keys (journal
# internal/config/config.go Load: defaults → file → JOURNAL_* env; an
# empty URL or token is rejected at client construction, so a missing
# token fails the pull loudly, never silently). This module supplies the
# URL as a plain Environment entry (loopback, port from lib/ports.nix) and
# the token through a tmpfs env file — the bank-sync-paperless-token
# pattern: journal-paperless-token (oneshot, no wantedBy — pulled by the
# pipeline unit's Requires) mints it with drf_create_token as the
# paperless user, and a root ExecStartPost hands it to the primary user
# (0400) under /run/journal-paperless/env. /run is RAM-backed: gone at
# reboot, never on disk. drf_create_token is get_or_create, so the mint is
# convergent and safe to re-run before every pipeline start.
#
# Timer: daily 04:30 + 10m jitter — after the books backup (03:30) and off
# the 01:00-03:00 btrbk peak. Persistent: downtime catches up.
#
# Freshness — a failing timer unit goes quiet after its first toast
# (notify-failure@%n allows ONE toast per unit per hour), so the job is
# watched by a stamp it advances, never by unit state: a run that completed
# all three legs touches <stateDir>/last_success, and the house check module
# (backup-coordination — the drive-paperless / google-sync "freshness
# sentinel" pattern: its backup-health-metrics collector + one Gatus check
# per row, "Backup Freshness: journal-documents", Discord alert) pages when
# the stamp grows older than maxAgeHours. A dead timer, a failed run and a
# never-run job all read as one stale row.
#
# Boot trigger — a Persistent catch-up fires at timers.target (boot+7 s) and
# can lose to a slow device: the pool's device job has a 90 s timeout, the
# mint dies `dependency` behind its RequiresMountsFor, and the catch-up's
# stamp is already written, so nothing replays it before the next calendar
# slot (2026-12-01 crush-daily-backup lesson, docs/agents/systemd.md). The
# timer therefore carries a boot-settled second trigger (OnBootSec=10min,
# the kdump-retention / bank-sync-qonto-corpus / miniflux-backup shape) and
# is ordered after the pool mount (miniflux-backup): the boot leg runs once
# the DAS has enumerated and paperless-web is up. That extra run per boot
# is an idempotent no-op (every journal command is). The 10 min value is
# self-pinned by an eval assertion (miniflux / immich precedent) so a later
# edit cannot silently drop it.
#
# Nothing is enabled here: configuration.nix imports the module and sets
# services.journal-documents.enable.
{ inputs, ... }: {
  flake.nixosModules.journal-documents =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      cfg = config.services.journal-documents;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceOneshotDefaults
        onFailure
        ports
        ;
      primaryUser = config.users.primaryUser;
      # tmpfs env file: written by the token oneshot, read by the pipeline
      # unit through EnvironmentFile.
      tokenEnvFile = "/run/journal-paperless/env";
      # StateDirectory owns the export dir (created + handed to the unit's
      # user BEFORE the sandbox is built — no first-run 226/NAMESPACE, the
      # journal-import gen-997 lesson), so its name derives from stateDir.
      stateDirectoryName = lib.removePrefix "/var/lib/" cfg.stateDir;
      # The paperless module is optional at eval scope (only evo-x2 + the
      # eval test carry it). nixpkgs assigns services.paperless.manage
      # (readOnly) ONLY when the service is enabled, so everything touching
      # it — the mint unit and the pipeline unit it feeds — gates on the
      # same condition; the assertion below keeps the misconfig loud.
      paperlessPresent = options ? services.paperless;
      paperlessEnabled = paperlessPresent && config.services.paperless.enable;
      # The mint runs as the paperless user (drf_create_token needs the
      # peer-auth PostgreSQL socket identity); the pipeline unit runs as the
      # primary user, so a root ExecStartPost ("+" prefix) hands the file
      # over.
      mintChownScript = pkgs.writeShellScript "journal-paperless-token-chown" ''
        chown ${primaryUser}:users ${tokenEnvFile}
        chmod 0400 ${tokenEnvFile}
      '';
    in
    {
      options.services.journal-documents = {
        enable = lib.mkEnableOption "the daily journal documents pipeline (journal documents pull → ingest → stamp against the Paperless-ngx evidence archive)";

        booksDir = lib.mkOption {
          type = lib.types.str;
          default = "/home/${primaryUser}/books";
          description = ''
            The journal books home (journal.yaml + journal.db + charts),
            shared with journal-backup / journal-serve / journal-mesh. The
            pipeline mutates it (ingest writes the kernel's documents read
            model); it runs with CWD = books dir because the config's
            `database:` path is CWD-relative.
          '';
        };

        stateDir = lib.mkOption {
          type = lib.types.str;
          default = "/var/lib/journal-documents";
          description = ''
            State directory for the pulled documents.v1 export — deployment
            state, not books. Created and owned by the unit through
            StateDirectory, so it must live under /var/lib. The export is
            overwritten on every run; the freshness stamp (last_success)
            lives here too.
          '';
        };

        archiveUrl = lib.mkOption {
          type = lib.types.str;
          default = "http://127.0.0.1:${toString ports.paperless}";
          description = ''
            Paperless-ngx base URL the pull and the stamp-back talk to.
            Loopback by default (the raw port is unreachable from outside;
            Caddy is the sole external entry point). Exported to the CLI as
            JOURNAL_PAPERLESS_URL, which overrides journal.yaml's
            `paperless.url`.
          '';
        };

        archivePublicUrl = lib.mkOption {
          type = lib.types.str;
          default = "https://paperless.${config.networking.domain}";
          description = ''
            '
                        The address a person's BROWSER opens the archive at (the
                        Caddy vHost), where archiveUrl is the loopback the CLIs
                        talk to. Handed to journal-serve as
                        JOURNAL_PAPERLESS_PUBLIC_URL, which overrides journal.yaml's
                        `paperless.public.url`: the dashboard's archive links must
                        never hand a browser the loopback.
          '';
        };

        calendar = lib.mkOption {
          type = lib.types.str;
          default = "*-*-* 04:30:00";
          description = "Pipeline calendar (local time). Default: daily 04:30, after the journal books backup (03:30) and off the 01:00-03:00 btrbk peak.";
        };

        maxAgeHours = lib.mkOption {
          type = lib.types.ints.positive;
          default = 25;
          description = ''
            Freshness budget of the backup-coordination row watching this
            job: the row (and its own Gatus check) goes red when
            <stateDir>/last_success is older than this. 25 fits the daily
            default calendar — one missed run before the alert; raise it
            together with the calendar.
          '';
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
          description = "journal package to run the pipeline with.";
        };
      };

      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          {
            # Loud misconfig even where the units below stay off (no
            # paperless module in scope).
            assertions = [
              {
                assertion = paperlessPresent && config.services.paperless.enable;
                message = "services.journal-documents.enable requires services.paperless.enable: the token mint (journal-paperless-token) runs drf_create_token against the paperless DB";
              }
              {
                assertion = lib.hasPrefix "/var/lib/" cfg.stateDir;
                message = "services.journal-documents.stateDir must live under /var/lib — StateDirectory creates and owns it: ${cfg.stateDir}";
              }
              {
                # Self-pin (the 2026-12-01 consumed-catch-up class): read the
                # RENDERED timer config, so a later edit dropping the
                # boot-settled trigger fails eval instead of silently eating
                # the next post-outage catch-up (miniflux-backup /
                # immich-db-backup precedent).
                assertion =
                  !paperlessEnabled
                  || (config.systemd.timers.journal-documents.timerConfig.OnBootSec or null) == "10min";
                message = "journal-documents.timer: OnBootSec must stay 10min — without it the Persistent catch-up fires at timers.target before the DAS enumerates, the token mint dies behind the pool mount's device timeout, and the lost run is never replayed (2026-12-01 crush-daily-backup lesson)";
              }
            ];
          }

          (lib.mkIf paperlessEnabled {
            # Idempotent DRF token mint. Inline `script` (not
            # writeShellScript) so the eval regression test can assert on
            # the command content without IFD (bank-sync precedent).
            systemd.services.journal-paperless-token = {
              description = "journal documents pipeline - Paperless API token mint";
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
                MINT_OUT=${tokenEnvFile}
                umask 077
                # Unlink the previous run's env file FIRST: the root
                # ExecStartPost hands it to the primary user (0400), and
                # opening a foreign-owned 0400 file for truncation EPERMs
                # as the paperless user — the 2026-10-19 02:50 bank-sync
                # second-run failure (the first run minted clean, every
                # later run died). Unlink needs only directory write, and
                # paperless owns the 0711 RuntimeDirectory.
                rm -f "$MINT_OUT"
                token="$(${config.services.paperless.manage}/bin/paperless-manage drf_create_token admin)"
                hex="$(printf '%s\n' "$token" | grep -oE '[0-9a-f]{40}' | head -n1)"
                if [ -z "$hex" ]; then
                  echo "journal-paperless-token: token extraction failed (unexpected drf_create_token output)" >&2
                  exit 1
                fi
                printf 'JOURNAL_PAPERLESS_TOKEN=%s\n' "$hex" > "$MINT_OUT"
              '';
              serviceConfig = lib.mkMerge [
                {
                  Type = "oneshot";
                  # Django system checks write a probe file into the dataDir
                  # (paperless checks.py, 2026-09-16 EROFS lesson in
                  # paperless.nix) — paperless-user identity + write access.
                  User = config.services.paperless.user;
                  ReadWritePaths = [ config.services.paperless.dataDir ];
                  RuntimeDirectory = "journal-paperless";
                  # 0711: the primary user must traverse to its 0400 env file.
                  RuntimeDirectoryMode = "0711";
                  # Default (no) would DELETE the dir when this oneshot
                  # deactivates — before the pipeline unit ever reads its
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

            systemd.services.journal-documents = {
              description = "journal documents pipeline: Paperless-ngx archive → documents.v1 → kernel ingest → journal_entry_id stamp-back";
              after = [
                "network-online.target"
                # Ordering only (no wants): the web stack is pulled by
                # multi-user.target already, and a stopped paperless must
                # fail this run loudly, not be resurrected by it.
                "paperless-web.service"
                "journal-paperless-token.service"
              ];
              wants = [ "network-online.target" ];
              # Token must exist before every run (convergent mint).
              requires = [ "journal-paperless-token.service" ];
              inherit onFailure;
              startLimitBurst = 5;
              startLimitIntervalSec = 300;

              # Clean skip on hosts without books — never a failed unit.
              unitConfig.ConditionPathExists = [ "${cfg.booksDir}/journal.yaml" ];

              serviceConfig = lib.mkMerge [
                (harden {
                  # The ingest of 7199 documents (52 MB export) peaked at
                  # 824 MB in the 2026-12-20 rehearsals on a copy of the
                  # books: 1G left 20% headroom, a kill mid-ingest would
                  # only cost an idempotent re-run, but the margin is
                  # cheap. Raise it deliberately after measuring again.
                  MemoryMax = "1536M";
                  # Books live under /home: read-only home, one RW hole for
                  # the books dir (ingest writes the kernel DB + WAL
                  # siblings); the export dir rides StateDirectory.
                  ProtectHome = "read-only";
                  ReadWritePaths = [
                    cfg.booksDir
                    cfg.stateDir
                  ];
                })
                (serviceOneshotDefaults { })
                {
                  Type = "oneshot";
                  User = primaryUser;
                  Group = "users";
                  WorkingDirectory = cfg.booksDir;
                  StateDirectory = stateDirectoryName;
                  Environment = [
                    "HOME=/home/${primaryUser}"
                    "JOURNAL_PAPERLESS_URL=${cfg.archiveUrl}"
                  ];
                  # The token rides the tmpfs env file the mint wrote —
                  # never a value in the store. Without the "-" prefix: a
                  # missing file fails the start loudly.
                  EnvironmentFile = [ tokenEnvFile ];
                  Nice = 10;
                  IOSchedulingClass = "idle";
                  TimeoutStartSec = "15min";
                }
              ];

              # Explicit: the freshness stamp is written with touch.
              path = [ pkgs.coreutils ];

              script = ''
                set -eu
                JOURNAL=${lib.getExe' cfg.package "journal"}
                EXPORT="${cfg.stateDir}/documents.v1.json"

                # 1/3 pull: snapshot the archive. --out is temp+fsync+rename
                # inside the CLI, so a killed run never leaves a half-written
                # export for the ingest.
                "$JOURNAL" documents pull --config journal.yaml --out "$EXPORT"

                # 2/3 ingest: idempotent (an identical re-import is a provable
                # no-op). A partial import exits non-zero and set -e stops the
                # chain here — the stamp-back never runs against a
                # half-ingested archive.
                "$JOURNAL" documents ingest --config journal.yaml --file "$EXPORT"

                # 3/3 stamp: write journal_entry_id back onto the archive
                # documents.
                "$JOURNAL" documents stamp --config journal.yaml

                # Freshness sentinel (drive-paperless / google-sync pattern):
                # only a run that completed all three legs advances it. The
                # backup-coordination row below reads its mtime — a stale or
                # missing stamp pages, so a dead timer or a failed run can
                # never pass as green.
                touch "${cfg.stateDir}/last_success"
              '';
            };

            systemd.timers.journal-documents = {
              description = "Daily journal documents pipeline (Paperless-ngx archive → kernel → stamp-back) + one boot-settled run";
              wantedBy = [ "timers.target" ];
              # Boot-settled ordering (the miniflux-backup 2026-12-01 shape):
              # the boot leg is evaluated only once the pool mount's job has
              # settled — the pipeline's pool dependency rides the mint's
              # RequiresMountsFor and paperless-web's own mount gating.
              after = [ "mnt-pool.mount" ];
              timerConfig = {
                OnCalendar = cfg.calendar;
                RandomizedDelaySec = "10min";
                Persistent = true;
                # Boot-settled second trigger: a Persistent catch-up fires
                # at timers.target (boot+7 s) and can lose to a slow device
                # (the pool's 90 s device timeout eats the mint behind its
                # RequiresMountsFor, and the catch-up's stamp is already
                # written — the 2026-12-01 crush-daily-backup lesson,
                # docs/agents/systemd.md). Ten minutes in the DAS has
                # enumerated; the extra run per boot is an idempotent no-op.
                # Pinned by the assertion above.
                OnBootSec = "10min";
              };
            };

            # Freshness sentinel (drive-paperless / google-sync pattern) on
            # the house check module: the unit touches <stateDir>/last_success
            # only after all three legs succeeded, and backup-coordination's
            # collector (backup-health-metrics, every 5 min) turns its mtime
            # into backup_healthy{backup="journal-documents"} — one Gatus
            # endpoint per row ("Backup Freshness: journal-documents",
            # Discord alert) pages when it grows older than maxAgeHours. A
            # dead timer, a failed run and a never-run job all read as one
            # stale row. UNGUARDED like drive-paperless's row: eval scopes
            # that enable this module MUST co-import backup-coordination.nix
            # — an options?-guard does not survive the mkIf push-down
            # (integration.nix trap, 2026-09-15).
            services.backup-coordination.backups.journal-documents = {
              directory = cfg.stateDir;
              filePattern = "last_success";
              maxAgeHours = cfg.maxAgeHours;
            };
          })
        ]
      );
    };
}
