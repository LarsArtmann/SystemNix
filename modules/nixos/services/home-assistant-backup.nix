# Runbook: docs/services/home-assistant.md
#
# Home Assistant's database, copied onto the HDD pool every night.
#
# Home Assistant keeps all recorded history in one SQLite file under /var/lib/hass, a
# directory outside the offsite Borg set. Since 2026-12-15 that history also carries the
# body series the phone uploads, which no other system on this host holds: the copy is
# what makes a lost or corrupted database a lost day instead of a lost history.
#
# Off by default: the units need the pool (RequiresMountsFor), which is host-shaped.
# evo-x2 opts in next to services.home-assistant.enable.
_: {
  flake.nixosModules.home-assistant-backup =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (import ../../../lib/default.nix lib)
        ioTier
        mkPoolDirUnit
        mkSqliteBackupUnit
        onFailure
        ;

      cfg = config.services.home-assistant.dbBackup;
      backupDir = "/mnt/pool/backups/home-assistant";
      unit = "home-assistant-backup";
      # The account Home Assistant runs as and whose directory holds the database (the
      # database path below is hardcoded the same way). The copy runs as this account.
      dbOwner = "hass";
    in
    {
      options.services.home-assistant.dbBackup = {
        enable = lib.mkEnableOption "the nightly copy of Home Assistant's database onto the HDD pool";
      };

      config = lib.mkIf (config.services.home-assistant.enable && cfg.enable) (
        lib.mkMerge [
          {
            assertions = [
              {
                # The timer must keep a boot-settled trigger. A Persistent catch-up fires
                # at timers.target, a few seconds into the boot, and loses to a slow pool
                # device: the run fails as a dependency, its stamp is already written, and
                # nothing replays it before the next night (2026-12-01, crush-daily).
                assertion = (config.systemd.timers.${unit}.timerConfig.OnBootSec or null) == "10min";
                message = "${unit}.timer: OnBootSec must stay 10min - without it a catch-up lost to a slow pool device is never replayed (docs/agents/systemd.md)";
              }
              {
                # The copy must run as the database's owner. As root with only
                # CAP_DAC_READ_SEARCH it cannot write the database's sidecars, and a
                # write-ahead-log database that is closed at that moment needs them:
                # the first live run (2026-12-15 22:14:51, fired by the timer's start
                # while Home Assistant was still opening its database) died with
                # "attempt to write a readonly database" and raised a failure alert.
                # Root with CAP_DAC_OVERRIDE is no answer either: it leaves root-owned
                # -wal/-shm files beside the database that Home Assistant cannot write.
                assertion = config.systemd.services.${unit}.serviceConfig.User == dbOwner;
                message = "${unit}.service must run as the database's owner (${dbOwner}): a copy as root fails on a closed write-ahead-log database or leaves sidecars Home Assistant cannot write (2026-12-15)";
              }
            ];
            # One systemd key: the pool-dir unit and the backup pair merge (a dotted
            # systemd.services.* next to a bare systemd = is a duplicate attribute).
            systemd = lib.mkMerge [
              {
                services."${unit}-dir" = mkPoolDirUnit {
                  description = "Create Home Assistant DB backup directory on the HDD pool";
                  directory = backupDir;
                  owner = dbOwner;
                };
              }
              (mkSqliteBackupUnit {
                inherit pkgs;
                name = unit;
                description = "Home Assistant DB backup (online sqlite .backup)";
                dbPath = "/var/lib/hass/home-assistant_v2.db";
                inherit backupDir;
                prefix = "home-assistant-db-";
                retentionDays = 14;
                # 03:10 sits between Signoz (03:00) and CV (03:17), before restic-app-dumps
                # (05:45) reads the directory.
                startAt = {
                  OnCalendar = "*-*-* 03:10:00";
                  RandomizedDelaySec = "3min";
                  OnBootSec = "10min";
                };
                serviceDeps = [
                  "home-assistant.service"
                  "${unit}-dir.service"
                ];
                timerAfter = [ "mnt-pool.mount" ];
                onFailureDeps = onFailure;
                # As the database's owner, not as root: the owner may write the -wal/-shm
                # sidecars a closed write-ahead-log database needs on first open, and
                # whatever it leaves beside the database belongs to Home Assistant
                # (the assertion above; the failure of 2026-12-15 22:14:51). No
                # capability set: the owner needs none for its own files.
                extraServiceConfig = [
                  ioTier.background
                  { User = dbOwner; }
                ];
              })
            ];
          }
          # The freshness check (backup_healthy, the Gatus check "Backup Freshness"), on
          # hosts that carry the coordination module.
          (lib.optionalAttrs (options ? services.backup-coordination) {
            services.backup-coordination.backups.home-assistant = {
              directory = backupDir;
              filePattern = "home-assistant-db-*.sqlite";
              maxAgeHours = 25;
            };
          })
          # The nightly restic pass over the pool's dump directories.
          (lib.optionalAttrs (options ? services.restic-app-dumps) {
            services.restic-app-dumps.extraPaths = [ backupDir ];
          })
        ]
      );
    };
}
