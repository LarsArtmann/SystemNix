# VM test for the hot-user-caches module.
#
# Incident history this file guards against (full narrative in
# modules/nixos/services/hot-user-caches.nix):
#
# Regression 1 (live 2026-09-24 22:35): the v1 bootstrap wiring (edges
# against the .automount) closed ordering cycles inside the boot
# transaction — systemd DELETED systemd-tmpfiles-setup.service's job to
# break the cycle, so /run/binfmt (nix sandbox extra-sandbox-paths),
# /run/systemnix/sev1, /run/lock/* never existed for the whole boot and
# every sandboxed nix build died. Only an actual BOOT catches transaction
# cycles — eval cannot see them. The bootstrap no longer exists (removed
# 2026-09-29), but the tmpfiles tripwire stays: it catches ANY future
# wiring that resurrects the cycle class.
#
# Regression 2 (live 2026-09-27 ×2, 2026-09-29): the bootstrap child hung
# PRE-EXEC in autofs_wait (systemd's sandbox namespace builder MNT_DETACHes
# autofs mounts; the umount's lookup blocked on the pending direct autofs
# whose mount job was queued behind the same service — kernel-level
# self-deadlock, /proc/<pid>/stack: umount2 → autofs_wait). The cache mount
# NEVER completed in ANY boot since deploy; every nix invocation touching
# ~/.cache/nix parked in D-state (2026-09-29: 84 processes, load 86, boot
# transaction stuck 3+h). Fix: the bootstrap is GONE — subvolumes are
# provisioning state (disko), the automount mounts directly, nothing
# runtime sits in between. Tripwire 3 pins the deletion.
#
# Regression 3 (live 2026-11-30 14:13 .. 2026-12-01 03:34, nine boots):
# a mount WITHOUT `nofail` (or, with x-systemd.automount, its automount
# unit) is wired Requires= by systemd-fstab-generator into local-fs.target.
# Home Manager symlinks sat at the retired go-cache mount points, systemd
# refused those automounts ("Mount path ... is not canonical (contains a
# symlink)"), local-fs.target failed and every boot ended in emergency
# mode: no Desktop. Steps 8-10 pin both halves: `nofail` makes the
# automount only WANTED (the `bare` node proves the generator wires the
# same `noauto`+automount entry WITHOUT nofail as REQUIRED), and a real
# reboot with a symlink planted at a cache mount point still reaches
# multi-user.target.
#
# Asserts:
#   1. systemd-tmpfiles-setup.service is ACTIVE after boot, and a probe
#      tmpfiles rule was actually applied (rule application, not just unit
#      state).
#   2. No failed units from the automount chain.
#   3. NO bootstrap unit exists — nothing runtime between automount and
#      mount (the 2026-09-27/29 self-deadlock class).
#   4. First cache access mounts FAST (no service in the transaction) and
#      serves the btrfs subvolume; writes land on the hot disk.
#   5. Production posture: the .mount carries x-systemd.mount-timeout
#      (bounds any future pathological mount job).
#   6. The Go caches are not hot-tier mounts (2026-11-29).
#   7. `nofail` wiring: the cache automounts are Wanted, never Required,
#      by local-fs.target.
#   8. A symlink at a cache mount point costs the cache, never the boot
#      (reboot with the symlink planted must reach multi-user.target).
#   9. Control: the same automount shape without `nofail` IS Required.
{
  pkgs,
}:
let
  inherit (pkgs) lib;

  # Two-statement load form (the miniflux Nix-parsing trap: apply-then-select
  # does not parse as intended).
  hotUserCachesFile = import ../modules/nixos/services/hot-user-caches.nix;
  hotUserCachesModule = (hotUserCachesFile { }).flake.nixosModules.hot-user-caches;

  # The module's own fileSystems output, evaluated on its own. The qemu-vm
  # module REPLACES `fileSystems` with `virtualisation.fileSystems` whenever
  # the latter is non-empty (mkVMOverride), so a plain entry never reaches the
  # guest fstab: this test was red at step 4 since /mnt/hot moved to
  # virtualisation.fileSystems (2026-11-29) for exactly that reason.
  # Registering the module's entries keeps the guest on the real option list
  # instead of a hand-copied twin.
  hotUserCachesEval = lib.evalModules {
    modules = [
      hotUserCachesModule
      {
        # The NixOS options the module writes to, declared bare: an
        # undeclared option is dropped silently, and fileSystems is exactly
        # the output under test.
        options.users.primaryUser = lib.mkOption { type = lib.types.str; };
        options.assertions = lib.mkOption {
          type = lib.types.listOf lib.types.unspecified;
          default = [ ];
        };
        options.fileSystems = lib.mkOption {
          type = lib.types.attrsOf lib.types.unspecified;
          default = { };
        };
        config = {
          users.primaryUser = "lars";
          services.hot-user-caches.enable = true;
        };
      }
    ];
    specialArgs = { inherit lib; };
  };
  hotUserCachesFileSystems = hotUserCachesEval.config.fileSystems;
  hotUserCachesSubvols = lib.mapAttrsToList (
    _name: cache: cache.subvol
  ) hotUserCachesEval.config.services.hot-user-caches.caches;
  hotUserCachesMountPoints = lib.attrNames hotUserCachesFileSystems;

  common = {
    imports = [
      ./test-helpers.nix
      hotUserCachesModule
    ];

    users.primaryUser = "lars";
    users.users.lars.isNormalUser = true;

    boot.supportedFilesystems = [ "btrfs" ];
    virtualisation.emptyDiskImages = [ 512 ];

    # Mirror the production /mnt/hot Samsung-toplevel mount. MUST be
    # virtualisation.fileSystems, NOT fileSystems (qemu-vm mkVMOverride
    # replaces the whole option — plain entries vanish from the guest
    # fstab; test-cv/test-pool-recovery precedent). The module's eval-time
    # side still sees the merged config.
    virtualisation.fileSystems = {
      "/mnt/hot" = {
        device = "/dev/disk/by-label/tlc";
        fsType = "btrfs";
        options = [ "nofail" ];
      };
    }
    // hotUserCachesFileSystems;

    # Provisioning stand-in for disko/samsung-tlc.nix (which declares every
    # cache subvol in production): format the hot disk BEFORE mnt-hot.mount
    # starts, mount it transiently, create the subvolumes, unmount. Since
    # the 2026-09-29 fix, subvolume creation is provisioning-time ONLY — the
    # runtime bootstrap is deleted (it hung pre-exec in autofs_wait on 4
    # consecutive boots and wedged every nix invocation on the host).
    systemd.services.hot-fmt = {
      description = "Format the virtio disk as btrfs label tlc + provision the cache subvols (test-only disko stand-in)";
      wantedBy = [ "local-fs.target" ];
      before = [
        "mnt-hot.mount"
        "local-fs.target"
      ];
      serviceConfig = {
        Type = "oneshot";
        User = "root";
      };
      # No default deps: with them this oneshot orders After=sysinit.target,
      # which needs systemd-tmpfiles-setup, which needs local-fs.target,
      # which needs this unit. systemd breaks that cycle by DELETING the
      # tmpfiles job, so step 1's tripwire failed on every run (seen at
      # cc8f1f1db, 2026-11-29). Same rule as docs/agents/systemd.md for a
      # oneshot that must precede a mount.
      unitConfig.DefaultDependencies = false;
      path = [
        pkgs.btrfs-progs
        pkgs.util-linux
        pkgs.systemd
      ];
      script = ''
        if ! blkid /dev/vdb | grep -q 'LABEL="tlc"'; then
          mkfs.btrfs -f -L tlc /dev/vdb
        fi
        udevadm settle
        # /mnt is a tmpfiles-created dir and tmpfiles runs after
        # local-fs.target (which this unit precedes): create it here.
        mkdir -p /mnt
        mount /dev/disk/by-label/tlc /mnt
        mkdir -p /mnt/users/lars/cache
        ${lib.concatMapStrings (subvol: ''
          btrfs subvolume create /mnt/${subvol}
        '') hotUserCachesSubvols}
        umount /mnt
        # The mount-point directories. Production has them as mount points
        # already; the automounts are armed inside the local-fs.target
        # transaction, BEFORE tmpfiles could create anything.
        mkdir -p ${lib.concatStringsSep " " hotUserCachesMountPoints}
        chown -R lars:users /home/lars/.cache /home/lars/tmp
      '';
    };

    # Probe rule: proves the main tmpfiles CREATE pass actually applied
    # rules (unit state alone could be RemainAfterExit theatre).
    systemd.tmpfiles.rules = [ "d /run/huc-tmpfiles-probe 0755 root root -" ];

    services.hot-user-caches.enable = true;

    system.stateVersion = "25.11";
  };
in
{
  name = "hot-user-caches";

  nodes = {
    machine = common;

    # Control for step 9: the same machine plus one automount entry WITHOUT
    # `nofail` (the shape generations 1027-1036 carried for the Go caches).
    bare = {
      imports = [ common ];
      virtualisation.fileSystems."/home/lars/.cache/bare" = {
        device = "/dev/disk/by-label/tlc";
        fsType = "btrfs";
        options = [
          "subvol=users/lars/cache/nix"
          "noauto"
          "x-systemd.automount"
        ];
      };
      # The control's mount point must exist before its (Required) automount
      # is armed, otherwise local-fs.target fails and the node boots into
      # emergency mode before the wiring can be read.
      systemd.services.hot-fmt.preStart = "mkdir -p /home/lars/.cache/bare";
    };
  };

  testScript = ''
    import datetime
    import time

    machine.start(allow_reboot=True)
    machine.wait_for_unit("multi-user.target")

    # 1. THE 2026-09-24 TRIPWIRE — with the v1 wiring, systemd deleted the
    # tmpfiles start job to break a boot ordering cycle and BOTH of these
    # fail (sandboxed nix builds then die on /run/binfmt for the whole
    # boot). The bootstrap is gone now, but any future edge that
    # resurrects the cycle class trips this.
    machine.succeed("systemctl is-active --quiet systemd-tmpfiles-setup.service")
    machine.succeed("test -d /run/huc-tmpfiles-probe")

    # 2. No failed units from the automount chain.
    machine.fail("systemctl --failed --no-legend | grep -v '0 loaded units'")

    # 3. THE 2026-09-27/29 TRIPWIRE — no runtime bootstrap may ever sit
    # between the automount and its mount again (pre-exec autofs_wait
    # self-deadlock class, wedged every nix command on the host across 4
    # boots).
    machine.fail("systemctl cat hot-user-caches-nix-bootstrap.service")
    machine.succeed("! systemctl list-unit-files | grep -q hot-user-caches")

    # 4. First cache access: automount fires and mounts DIRECTLY (no
    # service pulled into the transaction — pre-fix, this ls parked in
    # autofs_wait forever). Tight timeout: the mount is instant when
    # nothing serializes in front of it.
    machine.succeed("timeout 30 ls /home/lars/.cache/nix/ >/dev/null")
    machine.wait_for_unit("home-lars-.cache-nix.mount", timeout=datetime.timedelta(seconds=60))
    machine.succeed("findmnt -n -o FSTYPE /home/lars/.cache/nix | grep -q btrfs")

    # 5. Production posture: the .mount carries x-systemd.mount-timeout
    # (90000000 µs = 90s) so even a pathological future mount job fails
    # fast instead of parking autofs waiters forever. systemd 262 exposes a
    # mount unit's start timeout as TimeoutUSec (there is no TimeoutStartUSec
    # property on mount units) and prints it human-readable: 1min 30s.
    machine.succeed("systemctl show home-lars-.cache-nix.mount -p TimeoutUSec --value | grep -qx '1min 30s'")

    # 6. Writes land on the hot-disk subvolume (the mount is live, not a
    # shadow of the underlying @ dir).
    machine.succeed("touch /home/lars/.cache/nix/alive && test -f /home/lars/.cache/nix/alive")
    machine.succeed("test -f /mnt/hot/users/lars/cache/nix/alive")

    # 7. The Go caches are NOT mounted here (2026-11-29: back on
    # /mnt/buildcache behind home.nix HM symlinks). A mount unit at one of
    # these paths alongside the symlink is the 2026-09-20 exit-4 class
    # (systemd canonicalizes the unit into the buildcache autofs).
    machine.succeed("! findmnt -n -o TARGET | grep -qx '/home/lars/.cache/go-build'")
    machine.succeed("! findmnt -n -o TARGET | grep -qx '/home/lars/.cache/go-mod'")
    machine.succeed("! findmnt -n -o TARGET | grep -qx '/home/lars/.cache/golangci-lint'")
    machine.succeed("! systemctl list-unit-files --no-legend | grep -q 'home-lars-.cache-go'")

    # 8. THE 2026-11-30 TRIPWIRE, wiring half: `nofail` keeps every cache
    # automount out of local-fs.target's Requires (a Required automount
    # that refuses to start fails local-fs.target = emergency mode).
    requires = machine.succeed("systemctl show local-fs.target -p Requires --value")
    wants = machine.succeed("systemctl show local-fs.target -p Wants --value")
    for unit in (
        "home-lars-.cache-nix.automount",
        "home-lars-tmp.automount",
    ):
        assert unit not in requires, (
            f"{unit} is REQUIRED by local-fs.target: "
            "one refusing automount would fail the boot (nofail lost?)"
        )
        assert unit in wants, (
            f"{unit} is not wanted by local-fs.target: the cache is never armed"
        )

    # 9. THE 2026-11-30 TRIPWIRE, boot half: a symlink planted at a cache
    # mount point (the live shape: HM symlinks at the go-cache paths) must
    # cost the cache, never the boot. Reboot and the machine must come
    # back to multi-user.target with the automount unit failed.
    machine.succeed("systemctl stop home-lars-.cache-nix.automount home-lars-.cache-nix.mount")
    machine.succeed("rmdir /home/lars/.cache/nix && ln -s /mnt/hot/users/lars/cache/nix /home/lars/.cache/nix")
    old_boot_id = machine.succeed("cat /proc/sys/kernel/random/boot_id").strip()
    machine.reboot()
    # The console survives the reset, so a reconnect can still land in the
    # dying boot: wait for a NEW boot id before trusting any unit state.
    for _ in range(120):
        time.sleep(2)
        try:
            status, new_boot_id = machine.execute("cat /proc/sys/kernel/random/boot_id")
        except Exception:
            continue
        if status == 0 and new_boot_id.strip() not in ("", old_boot_id):
            break
    else:
        raise RuntimeError("machine did not come back with a new boot id after the reboot")
    machine.wait_for_unit("multi-user.target", timeout=datetime.timedelta(seconds=180))
    machine.succeed("systemctl is-active --quiet local-fs.target")
    machine.succeed("test -L /home/lars/.cache/nix")
    machine.fail("systemctl is-active --quiet home-lars-.cache-nix.automount")

    # 10. Control for step 8: without `nofail` the generator wires the very
    # same automount shape as REQUIRED (this is why generations 1027-1036
    # could not boot once symlinks sat on their go-cache paths).
    bare.start()
    bare.wait_for_unit("multi-user.target")
    bare_requires = bare.succeed("systemctl show local-fs.target -p Requires --value")
    assert "home-lars-.cache-bare.automount" in bare_requires, (
        "a noauto+x-systemd.automount entry WITHOUT nofail is no longer "
        "Required by local-fs.target: the generator changed, re-check the "
        "nofail premise of mount-boot-safety-audit"
    )
  '';
}
