# Cross-service backup health monitoring.
#
# Generates Prometheus textfile metrics for all configured backup directories,
# so Gatus can alert when any backup is stale (>maxAgeHours). Staggered backup
# schedules avoid IO spikes: Immich 01:00, Twenty 02:00,
# Monitor365 03:00 (set in each service's timer config).
#
# Replaces the former monitor365-backup-health service — the generic module
# covers monitor365 via the "monitor365" backup entry in configuration.nix.
_: {
  flake.nixosModules.backup-coordination =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (import ../../../lib/default.nix lib)
        mkHttpCheck
        discordAlert
        harden
        serviceOneshotDefaults
        onFailure
        ;
      cfg = config.services.backup-coordination;

      textfileDir = "/var/lib/prometheus-node-exporter/textfile_collectors";

      metricsScript = pkgs.writeShellApplication {
        name = "backup-health-metrics";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.findutils
          pkgs.gnugrep
        ];
        text = ''
          OUT="${textfileDir}/backups.prom"
          NOW="$(date +%s)"
          # Unique tmp per run (mktemp): a fixed .tmp name collides with stale
          # foreign-owned leftovers in the sticky 1777 textfile dir, and
          # rename-over-foreign needs CAP_FOWNER (mail-relay 2026-09-02..06
          # outage class — harden{} strips every capability, even for root).
          mkdir -p "${textfileDir}"
          TEMP="$(mktemp "${textfileDir}/backups.prom.XXXXXX")"
          chmod 644 "$TEMP"
          trap 'rm -f "$TEMP"' EXIT
          ANY_UNHEALTHY=0

          ${lib.concatStringsSep "\n" (
            lib.mapAttrsToList (
              name: backup:
              let
                pattern = if backup.filePattern != null then backup.filePattern else "*";
                scanDirs = if backup.scanSubdirectories then "1" else "0";
              in
              ''
                # Backup: ${name}
                BACKUP_DIR="${backup.directory}"
                PATTERN="${pattern}"
                MAX_AGE="${toString backup.maxAgeHours}"
                SCAN_DIRS="${scanDirs}"
                # || true handles: find exit non-zero (dir missing), head SIGPIPE
                MTIME=0
                if [ "$SCAN_DIRS" = "1" ]; then
                  # Snapshot-tree leg (btrbk receives + snapshot dirs): the
                  # entries are SUBVOLUME DIRECTORIES, not files. btrbk names
                  # every one of them "<subvolume>.<YYYYMMDDTHHMM>" when it
                  # is created, and that name time is the freshness signal: a
                  # btrfs snapshot inherits mtime, ctime and birth time of
                  # its source root directory, so the newest-entry mtime only
                  # says when a source's top-level listing last changed (the
                  # pool row read 24 h old the morning after a clean 23:45
                  # run, 2026-12-02). Entries without a btrbk timestamp keep
                  # the newest-entry mtime.
                  NAME_TIME="$(find "$BACKUP_DIR" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null | grep -oE '[0-9]{8}T[0-9]{4}$' | sort -r | head -1 || true)"
                  if [ -n "$NAME_TIME" ]; then
                    MTIME="$(date -d "''${NAME_TIME:0:4}-''${NAME_TIME:4:2}-''${NAME_TIME:6:2} ''${NAME_TIME:9:2}:''${NAME_TIME:11:2}:00" +%s 2>/dev/null || echo 0)"
                  fi
                fi
                if [ "$MTIME" -eq 0 ]; then
                  # No btrbk-named entry (or a file leg): newest-entry mtime.
                  if [ "$SCAN_DIRS" = "1" ]; then
                    LATEST="$(find "$BACKUP_DIR" -mindepth 1 -maxdepth 1 -type d -printf '%T@\t%p\n' 2>/dev/null | sort -rn | head -1 | cut -f2 || true)"
                  else
                    LATEST="$(find "$BACKUP_DIR" -maxdepth 1 -type f -name "$PATTERN" -printf '%T@\t%p\n' 2>/dev/null | sort -rn | head -1 | cut -f2 || true)"
                  fi
                  if [ -n "$LATEST" ] && [ -e "$LATEST" ]; then
                    MTIME="$(stat -c %Y "$LATEST" 2>/dev/null || echo 0)"
                  fi
                fi
                if [ "$MTIME" -ne 0 ]; then
                  AGE_HOURS=$(( (NOW - MTIME) / 3600 ))
                  HEALTHY=1
                  [ "$AGE_HOURS" -gt "$MAX_AGE" ] && HEALTHY=0
                else
                  AGE_HOURS=999
                  HEALTHY=0
                fi
                [ "$HEALTHY" -eq 0 ] && ANY_UNHEALTHY=1
                {
                  echo "backup_healthy{backup=\"${name}\"} $HEALTHY"
                  echo "backup_age_hours{backup=\"${name}\"} $AGE_HOURS"
                  echo "backup_last_success_timestamp{backup=\"${name}\"} $MTIME"
                  # MTIME≠0 gate: distinguishes a backup that NEVER produced a
                  # marker (0 — broken since birth, cv-backup silent-no-op
                  # class) from one that succeeded before and went stale
                  # (1 with backup_healthy 0). Freshness alone cannot tell
                  # them apart.
                  echo "backup_ever_succeeded{backup=\"${name}\"} $([ "$MTIME" -ne 0 ] && echo 1 || echo 0)"
                } >> "$TEMP"
              ''
            ) cfg.backups
          )}

          echo "backup_all_healthy $([ "$ANY_UNHEALTHY" -eq 0 ] && echo 1 || echo 0)" >> "$TEMP"
          mv "$TEMP" "$OUT"
        '';
      };
    in
    {
      options.services.backup-coordination = {
        enable = lib.mkEnableOption "Cross-service backup health monitoring via Prometheus textfile metrics";

        backups = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                directory = lib.mkOption {
                  type = lib.types.str;
                  description = "Directory containing backup files";
                };
                filePattern = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = "Glob pattern for backup files (default: *)";
                };
                scanSubdirectories = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                  description = ''
                    Scan first-level SUBDIRECTORIES instead of files (btrbk
                    received-snapshot and snapshot-dir legs: the btrbk
                    timestamp in the newest entry name is the freshness
                    signal; entries without one fall back to the newest-entry
                    mtime).
                  '';
                };
                maxAgeHours = lib.mkOption {
                  type = lib.types.int;
                  default = 25;
                  description = "Maximum age in hours before backup is considered stale";
                };
              };
            }
          );
          default = { };
          description = "Backup definitions to monitor for freshness";
        };
      };

      config = lib.mkMerge [
        (lib.mkIf cfg.enable {
          # Legacy-file sweep (2026-10-21 phantom-red, health review §5): the
          # retired monitor365-backup-health unit wrote its own
          # monitor365-backup.prom; that unit is gone (replaced by this
          # module's backups.prom + per-backup freshness rows) but
          # node_exporter reads EVERY *.prom in the dir, so the frozen
          # Aug-2026 file kept exporting monitor365_backup_healthy 0 /
          # age 999 — a permanently red feed with no writer and zero journal
          # entries. Idempotent `r` rule: removes the stale file on
          # activation, silent no-op once gone.
          systemd.tmpfiles.rules = [ "r ${textfileDir}/monitor365-backup.prom" ];

          systemd.services.backup-health-metrics = {
            description = "Cross-service backup health metrics for Prometheus textfile";
            inherit onFailure;
            serviceConfig = lib.mkMerge [
              (harden {
                MemoryMax = "128M";
                # Runs as root, but harden {} strips ALL capabilities from the
                # bounding set — including CAP_DAC_OVERRIDE — so "root" obeys
                # file permission bits. Backup dirs owned by service users with
                # 0700/0750 modes (immich, monitor365-server) were therefore
                # INVISIBLE to find: backup_healthy stayed 0 forever while
                # backups actually landed fine. CAP_DAC_READ_SEARCH grants
                # read-only traversal of those dirs without a write bypass.
                CapabilityBoundingSet = "CAP_DAC_READ_SEARCH CAP_FOWNER";
                ReadWritePaths = [ textfileDir ];
              })
              (serviceOneshotDefaults { })
              {
                Type = "oneshot";
              }
            ];
            path = [ metricsScript ];
            script = ''
              backup-health-metrics
            '';
          };

          systemd.timers.backup-health-metrics = {
            description = "Collect backup health metrics";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "5m";
              OnUnitActiveSec = "5m";
            };
          };

          # Service-integration registry entry: the aggregate backup-health
          # check (backup_all_healthy metric; per-service freshness rows live
          # in the OWNING modules' services.integration.<name>.backup).
          # Replaces the row in gatus-config.nix.
          services.integration = lib.optionalAttrs (options ? services.integration) {
            backup-coordination = {
              inherit (cfg) enable;
              vHost.layer = "none";
              checks = [
                {
                  name = "All Backups Healthy";
                  group = "Infrastructure";
                  url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                  interval = "5m";
                  client.timeout = "10s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] != pat(*backup_all_healthy 0\n*)"
                    "[BODY] == pat(*\nbackup_all_healthy *)"
                  ];
                  alert = "One or more service backups are stale (>25h)";
                }
              ];
            };
          };
        })

        # Per-backup freshness checks. The aggregate "All Backups Healthy"
        # endpoint alerts on state TRANSITIONS, so a chronically-red
        # aggregate (a deliberate btrbk tripwire, a pending go-live, a
        # no-content row) ends its alert episode once and then MASKS every
        # new stale backup — the 2026-11-04 media-atlas gap: its nightly
        # joined the red aggregate and never paged. One endpoint per
        # registered backup, each on its own alert episode, reading the
        # same node-exporter row the aggregate reads. Anchored pat() with
        # a REAL newline (lint-static gatus-pattern-lint) so the condition
        # can only match the value line, never a HELP/prefix escape; a
        # vanished row (collector dead) fails the pat and stays red —
        # fail-closed like the metric itself.
        (lib.optionalAttrs (options ? services.gatus-config) {
          services.gatus-config.extraEndpoints = lib.mkIf cfg.enable (
            lib.mapAttrsToList (
              name: _:
              mkHttpCheck {
                name = "Backup Freshness: ${name}";
                group = "Infrastructure";
                url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                interval = "5m";
                client.timeout = "10s";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*\nbackup_healthy{backup=\"${name}\"} 1*)"
                ];
                alerts = discordAlert "Backup ${name} is stale or never produced a dump (>maxAge or no matching file). Check: journalctl for its backup unit this morning, then the owning runbook (docs/services/).";
              }
            ) cfg.backups
          );
        })
      ];
    };
}
