# Restic deduplicating repository on the HDD pool for the app-dump
# backups (T17 backlog item): the per-service dump units (forgejo zips,
# pocket-id/miniflux/paperless/cv/... dumps) share ~0 extents — each
# nightly archive is a fresh full copy. This module mirrors those dump
# dirs into ONE chunk-dedup restic repo with bounded retention, layered
# ON TOP of the per-service dumps (freshness of the SOURCES stays owned
# by their own backup-coordination rows).
#
# Repo password is a machine-local random value (searxng-secret-key
# pattern) — the repo is pool-local until the offsite Borg leg exists,
# so no sops secret is needed; losing the host loses the repo, which is
# already true for everything on the pool.
_: {
  flake.nixosModules.restic-app-dumps =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (import ../../../lib/default.nix lib) onFailure harden ioTier;
      cfg = config.services.restic-app-dumps;

      repoPath = "/mnt/pool/backups/restic-app-dumps";
      passwordFile = "/var/lib/restic-app-dumps/password";
      markerFile = "${repoPath}/.last_success";

      passwordSetup = pkgs.writeShellApplication {
        name = "restic-app-dumps-password-setup";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          # 44-char base64 password, 0600 (umask 077) — created once; the
          # repo at ${repoPath} is only readable with it.
          if [ ! -s "${passwordFile}" ]; then
            head -c 32 /dev/urandom | base64 > "${passwordFile}"
          fi
        '';
      };
    in
    {
      options.services.restic-app-dumps = {
        enable = lib.mkEnableOption "restic dedup repo on the pool for the app-dump backups";

        paths = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          description = "App-dump directories (under /mnt/pool/backups) to mirror into the restic repo.";
          default = [
            "/mnt/pool/backups/browser-history"
            "/mnt/pool/backups/clickhouse"
            # crush-daily: the event store is the only durable artifact of the
            # whole service (38 MB; every report + LLM text is derived from
            # it). Registered here because the daily .backup rewrite shares
            # ~0 extents between nights — the plain dump alone would multiply
            # on the pool.
            "/mnt/pool/backups/crush-daily"
            "/mnt/pool/backups/cv"
            "/mnt/pool/backups/discordsync"
            # dnsblockd permanent allowlist — the only irreversible
            # dnsblockd artifact; hot/dnsblockd is unsnapshotted (doctrine C).
            "/mnt/pool/backups/dnsblockd"
            "/mnt/pool/backups/forgejo"
            "/mnt/pool/backups/geometrikks"
            "/mnt/pool/backups/inboxclean"
            "/mnt/pool/backups/miniflux"
            "/mnt/pool/backups/paperless"
            "/mnt/pool/backups/pocket-id"
            "/mnt/pool/backups/signal-backups"
            "/mnt/pool/backups/twenty"
          ];
        };

        # extraPaths: how a service module registers its OWN dump dir
        # (media-atlas pattern) without redefining the fleet default list —
        # defining `paths` directly would REPLACE the default (NixOS list
        # semantics: the default applies only when no module defines the
        # option), silently dropping every other service's dir.
        extraPaths = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Service-owned dump dirs appended to paths (modules register their own /mnt/pool/backups leaves here).";
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion =
              lib.hasInfix "--group-by host,tags"
                config.systemd.units."restic-backups-app-dumps.service".text;
            message = "restic-backups-app-dumps.service: its backup command must carry --group-by host,tags - with restic's default (host,paths) a dump dir that joins or leaves finds no parent snapshot and the run reads every dump again (2026-12-27: 501.6 GiB in 3 h 41 min, the freshness row red)";
          }
        ];

        # nixpkgs restic module owns the backup unit + timer (incl. the
        # `restic init` preStart when the repo is missing — a lost pool
        # re-initializes on the first run after the dir is recreated).
        services.restic.backups.app-dumps = {
          inherit passwordFile;
          repository = repoPath;
          initialize = true;
          paths = cfg.paths ++ cfg.extraPaths;
          extraBackupArgs = [
            "--tag"
            "app-dumps"
            # restic looks for the parent snapshot in the group `--group-by`
            # names, and its default (host,paths) makes every path set its
            # own group: the run after a service registers its dump dir
            # (extraPaths) finds no parent and reads every file again
            # (2026-12-27: 391,938 files, 501.6 GiB in 3 h 41 min, the
            # freshness row red for 2 h 23 min). host,tags keeps the
            # newest snapshot of this job as the parent whatever paths join
            # or leave; restic matches a file against it by path, so only
            # the joined dir is read.
            "--group-by"
            "host,tags"
          ];
          # Bounded growth: the pool carries root receives forever, the
          # restic repo must not grow unbounded on top of them.
          pruneOpts = [
            "--keep-daily"
            "14"
            "--keep-weekly"
            "8"
          ];
          # After the 05:15 geometrikks dump; 12h ceiling covers the one-time
          # first seed of ~tens of GB onto the HDD pool.
          timerConfig = {
            OnCalendar = "*-*-* 05:45:00";
            Persistent = true;
            RandomizedDelaySec = "10m";
          };
        };

        # One-time repo password bootstrap — re-run by deploy.sh's
        # provisioner loop (idempotent).
        systemd.services.restic-app-dumps-setup = {
          description = "Ensure the restic app-dumps repo password exists";
          wantedBy = [ "multi-user.target" ];
          inherit onFailure;
          serviceConfig = lib.mkMerge [
            (harden { })
            {
              Type = "oneshot";
              RemainAfterExit = true;
              StateDirectory = "restic-app-dumps";
              UMask = "0077";
              ExecStart = lib.getExe passwordSetup;
            }
          ];
        };

        systemd.services."restic-backups-app-dumps" = {
          description = "restic dedup backup of the app dumps to the HDD pool";
          inherit onFailure;
          after = [ "restic-app-dumps-setup.service" ];
          wants = [ "restic-app-dumps-setup.service" ];
          unitConfig.RequiresMountsFor = [ "/mnt/pool" ];
          serviceConfig = lib.mkMerge [
            ioTier.background
            {
              MemoryMax = "4G";
              TimeoutStartSec = "12h";
              # Pre-start stale-lock sweep: upstream's restic module only
              # runs `restic unlock` AFTER a successful backup (pruneCmd),
              # so a lock left by a killed run deadlocks every later window
              # before the unlock line is ever reached — the 2026-11-06..08
              # three-night blackout (holder killed mid-run by a memory-guard
              # Zone-6 storm stop; Nov 7 + Nov 8 windows insta-failed on it).
              # Plain unlock removes dead-holder locks only, is a no-op when
              # the repo is clean, and still lets a LIVE concurrent holder
              # correctly fail this run. Env (repo + password) is inherited
              # from the unit's upstream environment block.
              ExecStartPre = "${lib.getExe pkgs.restic} unlock";
              # Freshness marker for backup-coordination — runs only when
              # backup + forget + prune all succeeded.
              ExecStartPost = "${pkgs.coreutils}/bin/touch ${markerFile}";
            }
          ];
        };

        # Registry fan-out: freshness row (backup-coordination metric + the
        # aggregate "All Backups Healthy" Gatus check). No vHost/port — this
        # is pool-side backup infra, layer "none".
        services.integration = lib.optionalAttrs (options ? services.integration) {
          restic-app-dumps = {
            vHost.layer = "none";
            backup = {
              directory = repoPath;
              filePattern = ".last_success";
              maxAgeHours = 25;
            };
          };
        };
      };
    };
}
