# Pool (HDD RAID1 on the DAS) USB replug self-heal — the /mnt/pool analogue of
# buildcache-usb-recovery.
#
# Why: the buildcache disk self-heals after a DAS unplug/replug (automount +
# device-bound + udev SYSTEMD_WANTS + recovery unit, live-verified), but the
# pool mount is a plain fstab entry with NO device-bound and NO automount: it
# persists across an unplug holding the OLD device major:minor while replugged
# members enumerate with NEW numbers. Until someone notices, /mnt/pool is a
# silent EIO mount and every pool service fails against it.
#
# Design (mirrors buildcache, with btrfs-RAID1-specific decisions):
#   - udev rule keyed to the TWO Toshiba ID_SERIALs (never sd-letters — the
#     2026-08-27 udev letter-collision class) starts the recovery unit on
#     whole-disk add (pool members have no partitions).
#   - Zero members present = the whole USB link is down: the "DAS USB link"
#     Gatus check owns that alert. This unit exits CLEANLY so a boot without
#     the DAS never pollutes systemctl --failed.
#   - Any member present but the pool refusing to mount (partial
#     re-enumeration) FAILS LOUDLY: a degraded mount is a user decision,
#     never automated (recorded doctrine, 2026-08-22).
#   - Zombie reaper compares the mount's major:minor against the CURRENT
#     members (the `[ -b $src ]` test used for buildcache cannot see the
#     renumbered-device case: /dev/sda exists again after replug, just with
#     a new devt).
#   - Plain `mount /mnt/pool` via fstab (by-label) — full membership only.
#   - REAL I/O verification (timeout ls -A), never mount-table presence
#     (phantom-green lesson, 2026-08-16 twice).
#   - Converge pool consumers against a healthy mount: restart FAILED units
#     (died against the EIO mount) AND start enabled-but-INACTIVE units —
#     the boot-transaction dropout class (2026-09-14: a cancelled
#     mnt-pool.mount start job left enabled consumers inactive for the whole
#     boot; no failed state, so the old is-failed-only gate never touched
#     them and nothing else started them). Disabled/masked units are never
#     touched; every restartUnits entry is an always-on daemon and Gatus
#     owns stop-alerting.
#   - Deliberately NOT harden {} — PrivateTmp/ProtectSystem create a slave
#     mount namespace in which umount(2) cannot touch the HOST mount table;
#     the reaper would silently no-op (buildcache lesson). Only non-namespace
#     directives below.
#   - Every unit lists EVERY binary it execs in `path` (exit-127 class:
#     fa9e56b7 balance guards died a week on missing awk).
{
  flake.nixosModules.pool-recovery =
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
        serviceOneshotDefaults
        onFailure
        ioTier
        ;

      cfg = config.services.pool-recovery;

      textfileDir = "/var/lib/prometheus-node-exporter/textfile_collectors";
      stateDir = "/var/lib/pool-recovery";

      # systemd unit name for the mountpoint's .mount unit ("/mnt/pool" →
      # "mnt-pool"). Valid for paths without dots (same caveat as
      # buildcache.nix's mountUnitName — systemd-escape of '.' differs).
      mountUnitName = lib.concatStringsSep "-" (lib.tail (lib.splitString "/" cfg.mountPoint));

      # ID_SERIAL of each by-id member, parsed from the device path
      # ("ata-<model>_<serial>"). Whole disks — no -partN suffix. Members NOT
      # given as by-id paths (e.g. bare /dev/vdX in VM tests) simply don't
      # get a udev rule — those are only ever resolvable at runtime anyway.
      memberSerials = map (m: builtins.elemAt m 1) (
        builtins.filter (m: m != null) (
          map (m: builtins.match "(ata|scsi|usb)-(.+)" (baseNameOf m)) cfg.members
        )
      );

      # Eval-time converge-coverage guard (2026-10-04 outage): every pool-bound
      # DAEMON must be reachable by converge_consumers. Bound = any
      # unitConfig.RequiresMountsFor path on or under the mount point
      # (RequiresMountsFor gates every mount CONTAINING the path, so both the
      # exact "/mnt/pool" and "/mnt/pool/services/x" forms bind mnt-pool.mount);
      # daemon = carries Restart= (oneshots/timers self-heal on their next
      # tick — a dead daemon stays dark until a human notices). The assertion
      # in config fails the eval naming every uncovered unit, so the next
      # paperless-gpt cannot silently join the blast radius.
      poolBoundDaemons = lib.filterAttrs (
        _: svc:
        let
          rmf = (svc.unitConfig or { }).RequiresMountsFor or null;
          paths = if lib.isList rmf then map toString rmf else lib.optionals (rmf != null) [ (toString rmf) ];
          bound = lib.any (p: p == cfg.mountPoint || lib.hasPrefix "${cfg.mountPoint}/" p) paths;
          # Restart="no" is the lib oneshot default (serviceOneshotDefaults
          # sets it explicitly) — an explicitly-set no-restart is a oneshot,
          # not a daemon; only non-"no" Restart survives the filter.
          restart = (svc.serviceConfig or { }).Restart or null;
          daemon = restart != null && restart != "no";
        in
        bound && daemon
      ) config.systemd.services;

      unconvergedDaemons = lib.filter (
        unit: !lib.elem "${unit}.service" (cfg.restartUnits ++ cfg.restartUnitsExempt)
      ) (lib.attrNames poolBoundDaemons);
    in
    {
      options.services.pool-recovery = {
        enable = lib.mkEnableOption "DAS pool (/mnt/pool) USB replug self-heal: zombie reaper + remount + failed-service restart + real-IO metrics";

        mountPoint = lib.mkOption {
          type = lib.types.str;
          default = "/mnt/pool";
          description = "Mount point of the pool btrfs filesystem (must exist in /etc/fstab; this module never defines the mount itself).";
        };

        members = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "/dev/disk/by-id/ata-TOSHIBA_MG08ACA16TE_72U0A005FWTG"
            "/dev/disk/by-id/ata-TOSHIBA_MG08ACA16TE_72U0A0ZUFWTG"
          ];
          description = ''
            by-id paths of the btrfs RAID1 members. by-id (ata- serial form) is
            stable across sd-letter swaps between replugs; the kernel creates
            it via SAT passthrough even though the USB bridge hides the model
            at the plain SCSI layer.
          '';
        };

        restartUnits = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            # atticd.service and atticd-bootstrap.service left this list on
            # 2026-12-21: the attic was decommissioned on 2026-11-24, both
            # units are `not-found` on evo-x2, and every recovery run logged
            # their start as failed (non-fatal), twice on 2026-12-20 alone.
            # monitor365 agent buffers events on the pool
            # (/mnt/pool/services/monitor365, RequiresMountsFor-gated) —
            # re-enabled 2026-10-18, converged here like the immich roster.
            # NOTE: this default is NOT concat-merged — a wrapper-side
            # definition of restartUnits REPLACES this list wholesale.
            "monitor365.service"
            "immich-server.service"
            # ML is pool-bound too (RequiresMountsFor /mnt/pool/services/immich)
            # and the 2026-10-04 remount stopped it with everything else — but
            # only the server was in this list, so smart search/thumbnails
            # stayed dark until a manual start. Same class as tq below.
            "immich-machine-learning.service"
            "paperless-web.service"
            "paperless-consumer.service"
            "paperless-task-queue.service"
            "paperless-scheduler.service"
            "bank-sync.service"
            # discordsync became a pool consumer with its attachmentsDir move
            # (2026-09-22): RequiresMountsFor gates the service on the pool,
            # so a dropout leaves it failed/inactive and needs the converge.
            "discordsync.service"
            # tq's journal lives on the pool (/mnt/pool/services/tq/tq.db),
            # so the remount path's mnt-pool.mount stop PROPAGATES to
            # tq-serve/tq-agent-pool (implicit RequiresMountsFor) — the
            # 2026-10-03 16:18 deploy-run class: a storm-slowed 20s I/O
            # probe tripped a false-stale remount, the mount stop TERMed
            # both tq units mid-flight, and the converge list (without
            # them) left the queue dark until the next reboot.
            "tq-serve.service"
            "tq-agent-pool.service"
            # tq-api carries its own explicit RequiresMountsFor (no
            # pool-recovery implicit gating — vHost.layer = "none"), so the
            # remount stop cascade leaves it failed too; converge it back.
            "tq-api.service"
            # paperless-gpt is pool-bound VIA ITS TOKEN unit: the mint sets
            # RequiresMountsFor = paperless dataDir and the daemon Requires=
            # the token, so a remount's mount-stop cascade kills the daemon
            # too (2026-10-04: healthy at 07:40:18, stopped at :21, dark
            # until manual start — the converge list predated the service).
            # requires= pulls the token back up, so only the daemon is listed.
            "paperless-gpt.service"
            # OpenCloud state lives on the pool (RequiresMountsFor
            # /mnt/pool/services/opencloud) — a remount dropout leaves it
            # failed/inactive and needs the converge like the rest.
            "opencloud.service"
            # audiblesync (the AudibleSync WebUI) is pool-bound
            # (RequiresMountsFor /mnt/pool; its Sync-now child writes
            # /mnt/pool/services/audible) — same remount-dropout class.
            # NOTE: the roster lives HERE, in this default — a consumer-side
            # `services.pool-recovery.restartUnits = [...]` REPLACES the
            # list wholesale (never extend from the consumer module).
            "audiblesync.service"
            # monitor365-server writes its Parquet event/audio archives onto
            # the pool (BindPaths + RequiresMountsFor
            # /mnt/pool/services/monitor365/archives, 2026-11-21 mic-audio
            # session) — same remount-dropout class; the gate flagged it the
            # first eval after the float.
            "monitor365-server.service"
            # grimmory's state lives on the pool (/mnt/pool/services/grimmory
            # + its backups dir; gate flagged it at the first eval of the
            # 2026-12-29 grimmory wave) — same remount-dropout class; added
            # by the CI-triage session completing that wave's audit rows
            # while its authoring session was paused, so every deploy could
            # evaluate again.
            "grimmory.service"
          ];
          description = ''
            Pool consumers to converge once the pool mount is healthy: FAILED
            units are restarted (died against the EIO mount), and units that
            are enabled but merely INACTIVE are started — the boot-transaction
            dropout class (2026-09-14: a cancelled mnt-pool.mount start job
            left enabled consumers inactive for the whole boot, with no
            failed state for the old is-failed gate to catch). Only explicit
            disabled/masked states are respected (e.g. a service disabled in
            config); deliberately hand-stopped units come back on the next
            recovery run — every entry here is an always-on daemon whose stop
            Gatus alerts on anyway.
          '';
        };

        restartUnitsExempt = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = ''
            Pool-bound daemons deliberately NOT converged after a remount.
            The only escape hatch from the eval-time coverage assertion —
            every entry needs a comment justifying why the unit self-heals
            (own timer, watchdog, etc.).
          '';
        };

        settleTimeoutSeconds = lib.mkOption {
          type = lib.types.int;
          default = 90;
          description = "How long to wait for ALL members to appear after the first add event before acting (Toshibas spin up in seconds; 90s is generous).";
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = unconvergedDaemons == [ ];
            message = ''
              pool-recovery: pool-bound daemon(s) missing from services.pool-recovery.restartUnits — a stale-mount remount stops them and NOTHING converges them back (2026-10-04: paperless-gpt + immich-machine-learning went dark 20+ min after a deploy-time remount). Add to restartUnits, or restartUnitsExempt with a reason: ${lib.concatStringsSep ", " unconvergedDaemons}
            '';
          }
        ];
        # One rule per member serial, whole-disk add only (pool members are
        # unpartitioned). SYSTEMD_WANTS coalesces the two near-simultaneous
        # triggers into one unit job; the script also flocks for safety.
        services.udev.extraRules = lib.concatStringsSep "\n" (
          map (serial: ''
            ACTION=="add", SUBSYSTEM=="block", ENV{DEVTYPE}=="disk", ENV{ID_SERIAL}=="${serial}", ENV{SYSTEMD_WANTS}+="pool-usb-recovery.service"
          '') memberSerials
        );

        systemd.services.pool-usb-recovery = {
          description = "Recover pool mount after DAS replug (zombie reaper + remount + consumer convergence)";
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          inherit onFailure;
          path = [
            pkgs.util-linux
            pkgs.coreutils
            pkgs.gnugrep
            pkgs.btrfs-progs
            pkgs.systemd
          ];
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = "root";
              CapabilityBoundingSet = "CAP_SYS_ADMIN";
              NoNewPrivileges = true;
              LockPersonality = true;
              MemoryDenyWriteExecute = true;
              MemoryMax = "128M";
              RestrictRealtime = true;
              RestrictSUIDSGID = true;
              SystemCallArchitectures = "native";
            }
            # Boot-window demotion (2026-10-06): the boot+2min fire's btrfs
            # recovery IO (94s first-run measured 2026-10-06) landed right in
            # the post-login settle window on the shared DAS link. BE/6 yields
            # to foreground; recovery correctness is unaffected (idempotent,
            # re-fires every 5min).
            ioTier.background
          ];
          script =
            let
              membersStr = lib.concatStringsSep " " cfg.members;
              unitsStr = lib.concatStringsSep " " cfg.restartUnits;
            in
            ''
              set -eu
              mnt="${cfg.mountPoint}"

              # Converge pool consumers against a healthy mount: restart
              # FAILED units AND start enabled-but-inactive units. The
              # inactive class is the boot-transaction dropout (2026-09-14):
              # a cancelled mnt-pool.mount start job leaves enabled consumers
              # inactive for the whole boot — no failed state, so an
              # is-failed-only gate never touched them and nothing else
              # started them. Disabled/masked units are never touched.
              # --no-block: enqueue each start, never wait on it — a blocking
              # start serialized this whole unit behind the slowest consumer
              # (2026-10-12: the discordsync call blocked 12m44s while its
              # db-heal oneshot starved under the boot IO storm) and held the
              # flock, suppressing any concurrent run for the same window.
              converge_consumers() {
                for unit in ${unitsStr}; do
                  if systemctl is-failed --quiet "$unit" 2>/dev/null; then
                    echo "pool-usb-recovery: restarting failed pool service: $unit"
                    systemctl reset-failed "$unit" 2>/dev/null || true
                    systemctl start --no-block "$unit" 2>/dev/null || echo "pool-usb-recovery: start $unit failed (non-fatal)" >&2
                  else
                    en="$(systemctl is-enabled "$unit" 2>/dev/null || true)"
                    case "$en" in
                      disabled | masked) continue ;;
                    esac
                    if ! systemctl is-active --quiet "$unit" 2>/dev/null; then
                      echo "pool-usb-recovery: starting enabled-but-inactive pool service: $unit"
                      systemctl start --no-block "$unit" 2>/dev/null || echo "pool-usb-recovery: start $unit failed (non-fatal)" >&2
                    fi
                  fi
                done
              }

              # Two serials fire two add events — a second run must not race
              # the first (flock held fd, held-for-duration pattern).
              exec 9>/run/pool-usb-recovery.lock
              flock -n 9 || {
                echo "pool-usb-recovery: another run in flight — exiting"
                exit 0
              }

              # 1. Settle: wait for the members to appear (spin-up latency).
              members="${membersStr}"
              total=${toString (lib.length cfg.members)}
              present=0
              deadline=$(( $(date +%s) + ${toString cfg.settleTimeoutSeconds} ))
              while :; do
                present=0
                for dev in $members; do
                  if [ -b "$dev" ]; then present=$((present + 1)); fi
                done
                [ "$present" -eq "$total" ] && break
                [ "$(date +%s)" -ge "$deadline" ] && break
                sleep 2
              done
              echo "pool-usb-recovery: $present/$total member(s) present"

              # 2. Zero members = whole USB link down: the "DAS USB link"
              #    Gatus check owns that alert. Exit CLEANLY — a boot without
              #    the DAS must not fail this unit (systemctl --failed noise).
              if [ "$present" -eq 0 ]; then
                echo "pool-usb-recovery: no pool members — DAS link down (monitored by Gatus)"
                exit 0
              fi

              # 3. Register devices with the btrfs module (idempotent; udev's
              #    own btrfs rules usually did this already).
              btrfs device scan --all-devices >/dev/null 2>&1 || true

              # 4. Health gate — two signals, both cheap, both truthful:
              #    (a) REAL I/O probe: a stale mount (device gone) fails it.
              #    (b) fs UUID identity: findmnt's UUID is probed from the
              #        mounted fs; compare against the members' fs UUID. This
              #        catches a WRONG filesystem occupying the mountpoint,
              #        which the I/O probe alone cannot see. (findmnt's
              #        MAJ:MIN is the btrfs anonymous superblock devt —
              #        NEVER comparable to members; caught by the VM test.)
              if findmnt -n -- "$mnt" >/dev/null 2>&1; then
                mounted_uuid="$(findmnt -no UUID -- "$mnt" 2>/dev/null || true)"
                expected_uuid=""
                for dev in $members; do
                  if [ -z "$expected_uuid" ] && [ -b "$dev" ]; then
                    expected_uuid="$(lsblk -nrno UUID "$dev" 2>/dev/null || true)"
                  fi
                done
                io_ok=0
                if timeout 20 ls -A "$mnt" >/dev/null 2>&1; then io_ok=1; fi
                uuid_ok=1
                if [ -n "$expected_uuid" ] && [ "$mounted_uuid" != "$expected_uuid" ]; then uuid_ok=0; fi
                if [ "$io_ok" -eq 1 ] && [ "$uuid_ok" -eq 1 ]; then
                  echo "pool-usb-recovery: mount healthy ($mnt) — no action"
                  converge_consumers
                  # NO immediate metrics start here: counters are unchanged,
                  # the 5-min timer owns freshness, and a per-run start
                  # clusters with boot coldplug + timer starts into
                  # start-limit-hit (2026-09-14 VM-test catch). The recovered
                  # path below KEEPS the immediate refresh — counters changed.
                  exit 0
                fi
                echo "pool-usb-recovery: stale or foreign mount at $mnt (io_ok=$io_ok uuid_ok=$uuid_ok) — remounting" >&2
                systemctl stop ${mountUnitName}.mount 2>/dev/null || true
                umount -l "$mnt" 2>/dev/null || true
              fi

              # 5. Mount via fstab (by-label). NEVER -o degraded: with a member
              #    missing, btrfs refuses and this unit fails LOUDLY — a
              #    degraded mount is a user decision (2026-08-22 doctrine).
              #
              #    A zero exit is not a mount (2026-12-20): libmount answers 0
              #    for a `nofail` fstab line whose device node does not exist.
              #    That evening the bridge behind the DAS reported every disk
              #    as 115 PiB after the owner's hard power-off, udev could not
              #    read the filesystem label, /dev/disk/by-label/pool never
              #    appeared, and two runs of this unit (20:11:43, 23:07:30)
              #    printed "recovered" over an unmounted pool: the I/O proof
              #    below lists the shadow directory on the root filesystem.
              #    So the mount is asserted after the call, and a missing fstab
              #    device falls back to the first present member with the
              #    fstab's own options: a btrfs mount by any member finds the
              #    other members itself and still refuses a missing one.
              mount_pool_by_member() {
                local dev opts
                opts="$(
                  findmnt --fstab -n -o OPTIONS --target "$mnt" 2>/dev/null \
                    | tr ',' '\n' \
                    | grep -v -E '^(nofail|noauto|auto|_netdev|comment=.*|x-.*)$' \
                    | paste -sd, || true
                )"
                for dev in $members; do
                  [ -b "$dev" ] || continue
                  echo "pool-usb-recovery: the fstab device did not mount $mnt — mounting by member $dev"
                  if [ -n "$opts" ]; then
                    mount -t btrfs -o "$opts" "$dev" "$mnt" && return 0
                  else
                    mount -t btrfs "$dev" "$mnt" && return 0
                  fi
                done
                return 1
              }

              fstab_source="$(findmnt --fstab -n -o SOURCE --target "$mnt" 2>/dev/null || true)"
              if ! findmnt -n -- "$mnt" >/dev/null 2>&1; then
                echo "pool-usb-recovery: mounting $mnt"
                mount "$mnt" || {
                  mount_rc=$?
                  if [ -e "$fstab_source" ]; then device_state="exists"; else device_state="does not exist"; fi
                  echo "pool-usb-recovery: the fstab mount of $mnt answered $mount_rc (its device $fstab_source $device_state)" >&2
                }
              fi
              if ! findmnt -n -- "$mnt" >/dev/null 2>&1; then
                if ! mount_pool_by_member; then
                  echo "pool-usb-recovery: no present member could mount $mnt" >&2
                fi
              fi
              if ! findmnt -n -- "$mnt" >/dev/null 2>&1; then
                present_list=""
                for dev in $members; do
                  if [ -b "$dev" ]; then present_list="$present_list $dev"; fi
                done
                echo "pool-usb-recovery: $mnt is NOT mounted after the recovery attempt (fstab device $fstab_source;$present_list tried)" >&2
                exit 1
              fi

              # 6. REAL I/O proof, not mount-table presence.
              if ! timeout 20 ls -A "$mnt" >/dev/null 2>&1; then
                echo "pool-usb-recovery: pool still failing I/O after recovery attempt" >&2
                exit 1
              fi

              # 7. Record device error counters (alerts handled elsewhere; the
              #    5-min metrics collector surfaces them).
              btrfs device stats "$mnt" || true

              # 8. Converge pool consumers against the freshly recovered
              #    mount (failed restarts + enabled-but-inactive starts).
              converge_consumers

              # 9. Counters + immediate metrics refresh so Gatus flips now.
              mkdir -p "${stateDir}"
              n=$(cat "${stateDir}/recoveries" 2>/dev/null || echo 0)
              echo $((n + 1)) > "${stateDir}/recoveries"
              date +%s > "${stateDir}/last_recovery"
              systemctl start pool-recovery-metrics.service 2>/dev/null || true
              echo "pool-usb-recovery: recovered $(findmnt -n -o SOURCE -- "$mnt")"
            '';
        };

        # Always writes the .prom — including when the pool is absent — so a
        # dead/unmounted pool flips pool_usb_recovery_mounted to 0 and Gatus
        # alerts instead of serving a stale green file (buildcache lesson).
        systemd.services.pool-recovery-metrics = {
          description = "Pool DAS Prometheus metrics (real-IO mount, members, device errors)";
          startLimitBurst = 3;
          startLimitIntervalSec = 300;
          inherit onFailure;
          path = [
            pkgs.util-linux
            pkgs.coreutils
            pkgs.btrfs-progs
            pkgs.gnugrep
            pkgs.gawk
          ];
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = "root";
            }
            (harden {
              # "-" prefix: ignore-missing — the textfile dir does not exist
              # on hosts without node_exporter (VM tests); a plain entry
              # aborts the unit with 226/NAMESPACE before mkdir can run.
              ReadWritePaths = [ "-${textfileDir}" ];
              # CAP_SYS_ADMIN for btrfs ioctls; CAP_FOWNER for the sticky-dir
              # rename over a foreign-owned prom (mail-relay 2026-09-02..06 class).
              CapabilityBoundingSet = "CAP_SYS_ADMIN CAP_FOWNER";
              MemoryMax = "128M";
            })
            (serviceOneshotDefaults { })
          ];
          script = ''
            set -eu
            OUT="${textfileDir}/pool-recovery.prom"
            # Unique tmp per run (mktemp): a fixed .tmp name collides with
            # stale foreign-owned leftovers in the sticky 1777 textfile dir
            # (mail-relay 2026-09-02..06 outage class).
            mkdir -p "${textfileDir}" 2>/dev/null || true
            TMP="$(mktemp "${textfileDir}/pool-recovery.prom.XXXXXX")"
            chmod 644 "$TMP"
            trap 'rm -f "$TMP"' EXIT
            mnt="${cfg.mountPoint}"

            # Mount-table presence is not health: gate on real I/O.
            mounted=0
            if
              findmnt -n -o TARGET "$mnt" 2>/dev/null | grep -qx "$mnt" \
                && timeout 15 ls -A "$mnt" >/dev/null 2>&1
            then
              mounted=1
            fi

            members="${lib.concatStringsSep " " cfg.members}"
            members_present=0
            for dev in $members; do
              if [ -b "$dev" ]; then members_present=$((members_present + 1)); fi
            done

            # Sum all *_errs counters across devices (0 when unmounted — the
            # error state that matters is unmountable-pool, already flagged by
            # mounted=0).
            device_errors=0
            if [ "$mounted" = 1 ]; then
              device_errors="$(btrfs device stats "$mnt" 2>/dev/null | awk '{s+=$2} END{print s+0}')"
            fi

            recoveries=$(cat "${stateDir}/recoveries" 2>/dev/null || echo 0)
            last_ts=$(cat "${stateDir}/last_recovery" 2>/dev/null || echo 0)

            cat > "$TMP" <<METRICS
            # HELP pool_usb_recovery_mounted 1 if the pool is mounted AND answers real I/O
            # TYPE pool_usb_recovery_mounted gauge
            pool_usb_recovery_mounted ''${mounted}
            # HELP pool_usb_recovery_members_present Number of RAID1 member devices currently present
            # TYPE pool_usb_recovery_members_present gauge
            pool_usb_recovery_members_present ''${members_present}
            # HELP pool_usb_recovery_device_errors Sum of btrfs device stats error counters (0 when unmounted)
            # TYPE pool_usb_recovery_device_errors gauge
            pool_usb_recovery_device_errors ''${device_errors}
            # HELP pool_usb_recovery_recoveries_total Successful replug recoveries since provisioning
            # TYPE pool_usb_recovery_recoveries_total counter
            pool_usb_recovery_recoveries_total ''${recoveries}
            # HELP pool_usb_recovery_last_recovery_seconds Unix timestamp of the last successful recovery
            # TYPE pool_usb_recovery_last_recovery_seconds gauge
            pool_usb_recovery_last_recovery_seconds ''${last_ts}
            METRICS
            mv "$TMP" "$OUT"
          '';
        };

        systemd.timers.pool-recovery-metrics = {
          description = "Collect pool DAS metrics every 5 minutes";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "2min";
            OnUnitActiveSec = "5min";
            Persistent = true;
          };
        };

        # Service-integration registry entry: the RAID1-membership check
        # (pool_mounted/pool_usage above come from the snapshots.nix
        # pool-metrics collector; this covers membership). Replaces the row
        # in gatus-config.nix.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          pool-recovery = {
            inherit (cfg) enable;
            vHost.layer = "none";
            checks = [
              {
                name = "Pool RAID1 Membership";
                group = "Filesystem";
                url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  # Fires when EXACTLY ONE Toshiba member is present (a
                  # degraded raid1 that still serves, or a partial DAS
                  # re-enumeration). 0 members → DAS-link + Pool Mounted own
                  # that alert; 2 = healthy. Also fail-closed on the
                  # pool-recovery metrics collector dying (presence check).
                  "[BODY] != pat(*pool_usb_recovery_members_present 1\n*)"
                  "[BODY] == pat(*\npool_usb_recovery_members_present *)"
                  "[BODY] == pat(*\npool_usb_recovery_device_errors *)"
                ];
                alert = "Pool RAID1 degraded — exactly one Toshiba member present (or pool-recovery metrics died). The pool may be serving from a single member. Check: btrfs device stats /mnt/pool, scripts/das-link-recovery-check.sh. DAS replug procedure: unplug USB cable (VBUS) AND enclosure power 60s, replug; a degraded mount remains a manual decision (never -o degraded automatically).";
              }
            ];
          };
        };
      };
    };
}
