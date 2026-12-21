# VM test for the pool DAS replug self-heal (modules/nixos/services/pool-recovery.nix).
#
# Three scenarios, three nodes (no QEMU hotplug gymnastics needed):
#
#   healthy — 2 virtio disks as btrfs raid1 label=pool mounted at /mnt/pool.
#     1. Recovery no-ops cleanly on a healthy mount (real-IO short-circuit).
#     2. ZOMBIE SIMULATION without hotplug: stop the mount, mount a FOREIGN
#        ext4 disk (vdd) at /mnt/pool, run the unit — its devt-vs-members
#        check must reap the stale mount and remount the pool from fstab.
#        This is the exact code path a real replug exercises (the persisted
#        mount holds a devt no current member has).
#     3. Counters + prom metrics written (mounted=1, recoveries_total=1).
#     4. udev rule generated with SYSTEMD_WANTS on both member serials.
#     5. MISSING FSTAB DEVICE (2026-12-20 class): unmounted and the by-label
#        node absent. libmount answers 0 for a `nofail` line whose device
#        does not exist, so the unit must not take that exit for a mount:
#        it asserts the mount and mounts by a member device instead.
#
#   partial — 1 of 2 declared members present (vdb exists but is NOT the
#     pool fs): the unit must FAIL LOUDLY and must NOT mount anything.
#     Degraded mounting is a user decision, never automated. The by-label
#        node is absent here too (no pool fs exists on the node), so this is
#     also the leg for a false green: both mount paths fail and the unit says
#     so instead of "recovered".
#
#   6. STUBBED MOUNT (healthy node, step 6): the unit runs with a `mount` in
#     front of its PATH that answers 0 and mounts nothing — the host's own
#     libmount did that on 2026-12-20 for a `nofail` line whose device did
#     not exist, where the VM's libmount answers 32. A zero exit is not a
#     mount: the unit must fail and say so, never "recovered".
#
#   absent — 0 members present: the unit must exit CLEANLY (the DAS-link
#     Gatus check owns whole-link-down alerting; boots without the DAS must
#     not pollute systemctl --failed). Metrics still write fail-closed.
{ pkgs }:
let
  poolRecoveryModule =
    (import ../modules/nixos/services/pool-recovery.nix).flake.nixosModules.pool-recovery;

  baseNode = _: {
    imports = [
      poolRecoveryModule
      # co-import: the module declares a services.integration entry (mkIf-wrapped options?-guard caveat, 2026-09-15)
      (import ../modules/nixos/services/integration.nix { }).flake.nixosModules.integration
    ];
    boot.supportedFilesystems = [ "btrfs" ];
    system.stateVersion = "25.11";
    environment.systemPackages = [
      pkgs.e2fsprogs
      pkgs.btrfs-progs
    ];
  };

  # A runtime drop-in for the healthy node: the unit's own PATH with a stub
  # directory in front, whose `mount` answers 0 and mounts nothing. A later
  # Environment= line wins over the unit's own.
  stubMountDropIn = pkgs.writeText "pool-usb-recovery-stub-mount.conf" ''
    [Service]
    Environment=PATH=/tmp/stub-mount:${pkgs.lib.makeBinPath [
      pkgs.util-linux
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.btrfs-progs
      pkgs.systemd
    ]}
  '';
in
{
  name = "pool-recovery";

  nodes.healthy = {
    imports = [ baseNode ];
    virtualisation.emptyDiskImages = [
      512
      512
      512
    ];
    services.pool-recovery = {
      enable = true;
      members = [
        "/dev/vdb"
        "/dev/vdc"
      ];
      settleTimeoutSeconds = 10;
      # Isolated convergence fixtures — the real default list exercises the
      # same code path, but the VM must not depend on production unit names.
      restartUnits = [
        "pool-consumer-test-enabled.service"
        "pool-consumer-test-nonexistent.service"
      ];
    };

    # Boot-transaction dropout fixture (2026-09-14 class): an enabled unit
    # stopped out from under the boot (inactive, NOT failed) must be
    # converged by recovery. pool-consumer-test-nonexistent.service is
    # deliberately never defined — a listed-but-missing unit must degrade to
    # a non-fatal start failure, not break convergence for the list.
    systemd.services.pool-consumer-test-enabled = {
      description = "pool-recovery convergence fixture (enabled)";
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "simple";
        ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
        Restart = "no";
      };
    };
    # VM tests must use virtualisation.fileSystems: qemu-vm.nix replaces the
    # whole `fileSystems` option with virtualisation.fileSystems at priority
    # 900 (a plain fileSystems entry silently vanishes from the guest fstab —
    # this cost several debug rounds; test-cv has the same latent bug).
    virtualisation.fileSystems."/mnt/pool" = {
      device = "/dev/disk/by-label/pool";
      fsType = "btrfs";
      options = [ "nofail" ];
    };
    systemd.services.pool-fmt = {
      description = "Format the two virtio disks as btrfs raid1 label pool (test-only)";
      # Must complete BEFORE mnt-pool.mount starts (its by-label device unit
      # only exists once mkfs has run) — being a sibling under local-fs.target
      # with no ordering raced the mount (inactive, no pending jobs).
      wantedBy = [ "local-fs.target" ];
      before = [
        "mnt-pool.mount"
        "local-fs.target"
      ];
      serviceConfig = {
        Type = "oneshot";
        User = "root";
      };
      path = [
        pkgs.btrfs-progs
        pkgs.util-linux
        pkgs.systemd
      ];
      script = ''
        if ! blkid /dev/vdb | grep -q 'LABEL="pool"'; then
          mkfs.btrfs -f -d raid1 -m raid1 -L pool /dev/vdb /dev/vdc
        fi
        udevadm settle
      '';
    };
  };

  nodes.partial = {
    imports = [ baseNode ];
    virtualisation.emptyDiskImages = [ 512 ];
    services.pool-recovery = {
      enable = true;
      members = [
        "/dev/vdb"
        "/dev/vdc"
      ];
      settleTimeoutSeconds = 8;
    };
    virtualisation.fileSystems."/mnt/pool" = {
      device = "/dev/disk/by-label/pool";
      fsType = "btrfs";
      options = [ "nofail" ];
    };
  };

  nodes.absent = {
    imports = [ baseNode ];
    services.pool-recovery = {
      enable = true;
      members = [
        "/dev/vdb"
        "/dev/vdc"
      ];
      settleTimeoutSeconds = 8;
    };
  };

  testScript = ''
    start_all()

    # ---------- healthy ----------
    healthy.wait_for_unit("multi-user.target")
    healthy.wait_for_unit("mnt-pool.mount")
    healthy.wait_for_unit("multi-user.target")

    # NOTE: udev rule generation is intentionally NOT asserted here — VM
    # members are bare /dev/vdX (no ID_SERIAL), and memberSerials correctly
    # filters non-by-id members out. The production by-id serial rules are
    # verified at eval level (evo-x2 udev.extraRules contains both Toshiba
    # SYSTEMD_WANTS lines; checked via nix eval).

    # 1. healthy mount: recovery is a clean no-op
    healthy.succeed("systemctl start pool-usb-recovery.service")
    healthy.succeed("journalctl -u pool-usb-recovery.service | grep -q 'mount healthy'")

    # 1b. CONSUMER CONVERGENCE (boot-dropout class): an enabled-but-inactive
    #     consumer gets started by the healthy-path recovery run, and a
    #     listed unit that does not exist must not break convergence for the
    #     rest of the list (start failure is non-fatal). The disabled/masked
    #     skip branch is NOT VM-testable: the guest /etc/systemd/system is a
    #     read-only store tree, so neither disable nor mask can establish
    #     that state (a runtime mask symlink is provably ignored by PID1
    #     here — the fixture unit still started, see the converge function's
    #     option description for the production semantics).
    healthy.succeed("systemctl stop pool-consumer-test-enabled.service")
    healthy.succeed("systemctl start pool-usb-recovery.service")
    healthy.succeed("systemctl is-active --quiet pool-consumer-test-enabled.service")
    healthy.succeed(
      "journalctl -u pool-usb-recovery.service | grep -q 'starting enabled-but-inactive pool service: pool-consumer-test-enabled.service'"
    )
    healthy.succeed(
      "journalctl -u pool-usb-recovery.service | grep -q 'start pool-consumer-test-nonexistent.service failed (non-fatal)'"
    )

    # 3+2. ZOMBIE SIMULATION: foreign disk at the mountpoint → reap + remount
    healthy.succeed("systemctl stop mnt-pool.mount")
    healthy.succeed("mkfs.ext4 -F /dev/vdd")
    healthy.succeed("mount /dev/vdd /mnt/pool")
    healthy.succeed("systemctl start pool-usb-recovery.service")
    healthy.succeed("journalctl -u pool-usb-recovery.service | grep -q 'stale or foreign mount'")
    # back on the pool fs (btrfs = /dev/vdb), not the foreign ext4 disk
    fstype = healthy.succeed("findmnt -n -o FSTYPE /mnt/pool").strip()
    assert fstype == "btrfs", f"pool remounted wrong fs: {fstype}"
    healthy.succeed("test -s /var/lib/pool-recovery/recoveries")
    healthy.succeed("test \"$(cat /var/lib/pool-recovery/recoveries)\" = 1")

    # 3. metrics: real-IO mounted=1, both members, recovery counter
    healthy.succeed("systemctl start pool-recovery-metrics.service")
    healthy.succeed(
      "grep -q 'pool_usb_recovery_mounted 1' /var/lib/prometheus-node-exporter/textfile_collectors/pool-recovery.prom"
    )
    healthy.succeed(
      "grep -q 'pool_usb_recovery_members_present 2' /var/lib/prometheus-node-exporter/textfile_collectors/pool-recovery.prom"
    )
    healthy.succeed(
      "grep -q 'pool_usb_recovery_recoveries_total 1' /var/lib/prometheus-node-exporter/textfile_collectors/pool-recovery.prom"
    )

    # 5. MISSING FSTAB DEVICE: unmounted, by-label node removed and udev held
    #    so it cannot come back mid-run. The unit mounts by a member and the
    #    recovery counter advances once more.
    healthy.succeed("systemctl stop mnt-pool.mount")
    healthy.succeed("udevadm control --stop-exec-queue")
    healthy.succeed("rm -f /dev/disk/by-label/pool")
    healthy.succeed("systemctl start pool-usb-recovery.service")
    healthy.succeed("udevadm control --start-exec-queue")
    healthy.succeed(
      "journalctl -u pool-usb-recovery.service | grep -q 'mounting by member /dev/vdb'"
    )
    healthy.succeed("test \"$(findmnt -n -o FSTYPE /mnt/pool)\" = btrfs")
    healthy.succeed("test \"$(cat /var/lib/pool-recovery/recoveries)\" = 2")
    healthy.succeed("systemctl is-active --quiet mnt-pool.mount")

    # 6. STUBBED MOUNT: `mount` answers 0 and mounts nothing (the host's
    #    libmount on 2026-12-20). Unmounted, both members present: the unit
    #    tries the fstab mount and then a member, each through the stub, and
    #    must end failed with the refusal in its own words. The recovery
    #    counter is the absence proof: only the recovered path advances it.
    healthy.succeed("systemctl stop mnt-pool.mount")
    healthy.succeed("mkdir -p /tmp/stub-mount")
    healthy.succeed(
        "printf '#!/bin/sh\\necho \"stub mount: $*\" >> /tmp/stub-mount/calls\\nexit 0\\n' > /tmp/stub-mount/mount && chmod +x /tmp/stub-mount/mount"
    )
    healthy.succeed("mkdir -p /run/systemd/system/pool-usb-recovery.service.d")
    healthy.succeed(
        f"install -m644 {stubMountDropIn} /run/systemd/system/pool-usb-recovery.service.d/10-stub-mount.conf"
    )
    healthy.succeed("systemctl daemon-reload")
    healthy.fail("systemctl start pool-usb-recovery.service")
    healthy.succeed("systemctl is-failed --quiet pool-usb-recovery.service")
    healthy.fail("findmnt -n /mnt/pool")
    healthy.succeed(
        "journalctl -u pool-usb-recovery.service | grep -q 'is NOT mounted after the recovery attempt'"
    )
    healthy.succeed("grep -q 'stub mount: /mnt/pool$' /tmp/stub-mount/calls")
    healthy.succeed("grep -q 'stub mount: -t btrfs' /tmp/stub-mount/calls")
    healthy.succeed("test \"$(cat /var/lib/pool-recovery/recoveries)\" = 2")
    status = healthy.succeed("systemctl show -p ExecMainStatus --value pool-usb-recovery.service").strip()
    assert status == "1", f"a stubbed mount must end in exit 1, got {status}"

    # The stub was the only difference: without the drop-in the same unmounted
    # state recovers through the real mount, and the counter advances once.
    healthy.succeed("rm -r /run/systemd/system/pool-usb-recovery.service.d")
    healthy.succeed("systemctl daemon-reload")
    healthy.succeed("systemctl start pool-usb-recovery.service")
    healthy.succeed("test \"$(findmnt -n -o FSTYPE /mnt/pool)\" = btrfs")
    healthy.succeed("test \"$(cat /var/lib/pool-recovery/recoveries)\" = 3")

    # ---------- partial: 1 of 2 members present → FAIL LOUDLY, mount nothing ----------
    partial.wait_for_unit("multi-user.target")
    partial.fail("systemctl start pool-usb-recovery.service")
    partial.succeed("systemctl is-failed --quiet pool-usb-recovery.service")
    partial.fail("findmnt -n /mnt/pool")
    # The refusal is said in the unit's own words, never a "recovered" over
    # the shadow directory on the root filesystem.
    partial.succeed(
      "journalctl -u pool-usb-recovery.service | grep -q 'is NOT mounted after the recovery attempt'"
    )
    partial.fail("journalctl -u pool-usb-recovery.service | grep -q 'pool-usb-recovery: recovered'")

    # metrics fail-closed: file written even in the broken state
    partial.succeed("systemctl start pool-recovery-metrics.service")
    partial.succeed(
      "grep -q 'pool_usb_recovery_mounted 0' /var/lib/prometheus-node-exporter/textfile_collectors/pool-recovery.prom"
    )
    partial.succeed(
      "grep -q 'pool_usb_recovery_members_present 1' /var/lib/prometheus-node-exporter/textfile_collectors/pool-recovery.prom"
    )

    # ---------- absent: 0 members → clean exit, no failed unit ----------
    absent.wait_for_unit("multi-user.target")
    absent.succeed("systemctl start pool-usb-recovery.service")  # must NOT fail
    absent.fail("systemctl is-failed --quiet pool-usb-recovery.service")
    result = absent.succeed("systemctl show -p Result --value pool-usb-recovery.service").strip()
    assert result == "success", f"absent-node recovery should exit success, got {result}"
    absent.succeed("journalctl -u pool-usb-recovery.service | grep -q 'no pool members'")

    # metrics still fail-closed with the drive gone
    absent.succeed("systemctl start pool-recovery-metrics.service")
    absent.succeed(
      "grep -q 'pool_usb_recovery_mounted 0' /var/lib/prometheus-node-exporter/textfile_collectors/pool-recovery.prom"
    )
    absent.succeed(
      "grep -q 'pool_usb_recovery_members_present 0' /var/lib/prometheus-node-exporter/textfile_collectors/pool-recovery.prom"
    )
  '';
}
