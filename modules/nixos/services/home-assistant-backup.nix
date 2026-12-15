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
            ];
            # One systemd key: the pool-dir unit and the backup pair merge (a dotted
            # systemd.services.* next to a bare systemd = is a duplicate attribute).
            systemd = lib.mkMerge [
              {
                services."${unit}-dir" = mkPoolDirUnit {
                  description = "Create Home Assistant DB backup directory on the HDD pool";
                  directory = backupDir;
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
                # Home Assistant's state directory is 0700 and belongs to the hass user:
                # without this capability root sees no database, exits 0 "nothing to back
                # up", and every night looks green.
                caps = "CAP_DAC_READ_SEARCH";
                extraServiceConfig = [ ioTier.background ];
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
