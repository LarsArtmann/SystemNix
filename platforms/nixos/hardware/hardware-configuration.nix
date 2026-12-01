# evo-x2 hardware + filesystem layout — FLAKE-MANAGED, hand-edited.
# (The nixos-generate-config boilerplate header was replaced 2026-08-27:
# this file diverged from generated output long ago — mounts, options and
# comments here are deliberate. nixos-generate-config is never re-run on a
# flake system; edit freely, changes deploy via `nix run .#deploy`.)
{
  config,
  lib,
  modulesPath,
  ...
}:
let
  mkFilesystem = import ../../../lib/filesystems.nix lib;
in
{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  boot = {
    initrd = {
      availableKernelModules = [
        "nvme"
        "xhci_pci"
        "thunderbolt"
        "usbhid"
        "sdhci_pci"
        # USB mass storage, so the DAS enclosure's disks exist BEFORE the
        # first automount trigger (2026-12-01 boot-log audit of 19 boots):
        # the bridge answers at +0.4 s, but as an on-demand module usb-storage
        # only bound at +5.6 .. +12.5 s (once +84 s) through udev coldplug,
        # after buildcache-init, rust-cache-init and the HM activation had
        # already pulled /mnt/buildcache and /mnt/rust-cache with their 2 s
        # device timeout (boots 2026-11-30 14:21 and 2026-11-28 lost both
        # cache SSDs for the whole boot). Root never needs it: the store and
        # root are NVMe; this only moves the enumeration ahead of its users.
        "usb-storage"
        "uas"
      ];
      kernelModules = [ "amdgpu" ];
    };
    # Restore critical network drivers (Realtek 2.5G Ethernet + MediaTek WiFi)
    kernelModules = [
      "kvm-amd"
      "mt7925e"
      "r8125"
    ];
    extraModulePackages = with config.boot.kernelPackages; [ r8125 ];
  };

  # Required for WiFi/Bluetooth hardware
  hardware.enableRedistributableFirmware = true;

  fileSystems = {
    # Explicitly disable continuous async TRIM (nodiscard).
    # QLC NAND (Lexar NQ790) has 253ms discard latency → BTRFS commit stalls.
    # Periodic fstrim (configuration.nix, daily, idle priority) handles TRIM without competing with host I/O.
    # nodiscard is set explicitly for defense-in-depth: makes intent clear and guards
    # against any future kernel default that might enable continuous discard.
    # Note: BTRFS auto-adds the 'ssd' option for non-rotational devices, but does NOT
    # auto-enable discard. Verified on kernel 7.1.5 via sysfs discard counters (static
    # discardable_extents confirm worker is stopped when nodiscard is applied).
    "/" = mkFilesystem {
      device = "/dev/disk/by-uuid/0b629b65-a1b7-40df-a7dc-9ea5e0b04959";
      fsType = "btrfs";
      options = [
        "subvol=@"
        "compress=zstd"
        "noatime"
        "nodiscard"
        "space_cache=v2"
        # Commit every 5 min instead of the default 30s. Reduces metadata
        # write frequency ~10x on QLC NAND, preserving SLC cache blocks for
        # foreground I/O. Data loss window on crash: 5 min (acceptable with
        # daily btrbk snapshots + CoW journaling consistency).
        "commit=300"
      ];
      # The root filesystem: a failed mount here IS an unbootable system,
      # so it stays Required by local-fs.target (no `nofail`).
      bootCritical = true;
    };
    # /nix on the Samsung 970 EVO Plus 1TB (by-id
    # nvme-Samsung_SSD_970_EVO_Plus_1TB_S4EWNX0RA01856V — nvme1n1 on the 2026-09-05
    # boot; never pin kernel names). The exec-path disk: every store cache-miss
    # refills at 2.4GB/s / 27us instead of queueing on the QLC. Synced by
    # scripts/samsung-nix-sync.sh (delta re-runnable; --final verifies the boot
    # closure). The old @nix subvol on the QLC was DELETED 2026-09-20 (~129G freed;
    # pre-flight: all boot entries' init paths on the live Samsung store, ESP initrds
    # present, rollback ladder closure-verified).
    # commit stays DEFAULT (30s): commit=300 is a QLC/SLC-preservation measure,
    # not needed on TLC (docs/planning/archived/2026-08-31_samsung-role-assignment-first-principles.md).
    "/nix" = mkFilesystem {
      device = "/dev/disk/by-label/tlc";
      fsType = "btrfs";
      options = [
        "subvol=nix"
        "compress=zstd"
        "noatime"
        "nodiscard"
        "space_cache=v2"
      ];
      neededForBoot = true;
      bootCritical = true;
    };
    "/data" = mkFilesystem {
      device = "/dev/disk/by-uuid/046ea663-da55-48b7-b516-0dcdb87ba710";
      fsType = "btrfs";
      options = [
        "compress=zstd:3"
        "noatime"
        "ssd"
        "nodiscard"
        "space_cache=v2"
        "nofail"
        "commit=300"
      ];
    };
    # Hot-DB mount on the Samsung 970 EVO Plus (same TLC filesystem /nix
    # lives on, mounted at the TOPLEVEL via explicit subvolid=5 — same
    # pattern as /data, and no subvolume must be pre-created before the
    # first deploy). Carries the per-project crush session DBs relocated by
    # services.crush-hot-db (crush-hot-db-migrate) off the QLC `@` root —
    # the 2026-09-14 IO-storm fix (docs/todo/storage.md). nofail: a missing/failed
    # mount degrades to "symlink target missing" (crush recreates fresh
    # .crush dirs on the QLC root; the next migrate run re-converges once
    # the disk is back), never a dead boot.
    "/mnt/hot" = mkFilesystem {
      device = "/dev/disk/by-label/tlc";
      fsType = "btrfs";
      options = [
        "subvolid=5"
        "compress=zstd"
        "noatime"
        "nodiscard"
        "space_cache=v2"
        "nofail"
      ];
    };
    "/boot" = mkFilesystem {
      device = "/dev/disk/by-uuid/80A3-73A9";
      fsType = "vfat";
      options = [
        "fmask=0077"
        "dmask=0077"
      ];
      bootCritical = true;
    };
    # Mirrored BTRFS pool (data+metadata raid1) on the two recovered Toshiba
    # MG08ACA16TE 16TB HDDs (USB DAS, created 2026-08-16 from the dead
    # private-cloud box). Layout: services/<name> (per-service snapshottable
    # subvols), backups/ (btrbk receive target from NVMe @ + /data), archive/
    # (forensics + cold data). Members: ata-TOSHIBA_MG08ACA16TE_72U0A005FWTG +
    #          ata-TOSHIBA_MG08ACA16TE_72U0A0ZUFWTG (serials 72U0A005FWTG/72U0A0ZUFWTG)
    #
    # Mounted BY-LABEL (not by a single member's by-id, changed 2026-08-27):
    # any member can mount a raid1 fs, so pinning ONE member's by-id path made
    # the mount fail whenever THAT member vanished — even with the other
    # member healthy (exactly the degraded state where backups matter most).
    # by-label resolves to whichever member enumerated; btrfs device scan
    # assembles both. Same rationale as the clickhouse by-label mount below.
    # A degraded single-member mount (`mount -o degraded`) remains a manual
    # USER decision — never automated here.
    "/mnt/pool" = mkFilesystem {
      device = "/dev/disk/by-label/pool";
      fsType = "btrfs";
      options = [
        "compress=zstd"
        "noatime"
        "space_cache=v2"
        "nodiscard"
        "nofail"
        "commit=300"
      ];
    };
    # ClickHouse telemetry store on a dedicated XFS filesystem (the QLC
    # disk's ~100 GiB tail partition, mounted by-label; kernel nvme0/nvme1
    # enumeration FLIPS across boots — live 2026-09-14: nvme1n1p9; freed
    # when the old p9 /rust-cache ext4 was removed 2026-08-16/17). Created + populated by scripts/migrate-clickhouse-xfs.sh
    # (prepare phase) BEFORE the first deploy of this entry — deploy-before-
    # script is safe: the by-label device is then absent, the mount fails,
    # nofail keeps boot going, and clickhouse.service's ConditionPathIsMountPoint
    # (signoz.nix) refuses to start rather than writing telemetry into the
    # root fs underneath the mountpoint.
    #
    # Why XFS: ClickHouse is the reference merge-heavy workload (parallel
    # allocation groups, no CoW). FS-level compression is pointless — CH
    # LZ4/ZSTD-compresses every column itself. Removing CH churn from the
    # root @ subvolume stops QLC write-amplified CoW extent churn AND stops
    # btrbk root snapshots (kept FOREVER pool-side) from pinning telemetry
    # extents. XFS cannot shrink — 100 GiB is sized against the 52 GiB
    # pre-TTL-cleanup high-water mark with ample headroom.
    #
    # by-label (not by-uuid): the label is re-applied by the documented
    # mkfs command in the migration script runbook, so a reformat keeps the
    # Nix config valid; a fresh UUID would require a config edit. XFS labels
    # are capped at 12 chars — hence the short "clickhouse".
    #
    # nodiscard: same QLC doctrine as every other mount (253ms discard
    # latency → commit stalls); the daily fstrim.timer (idle priority)
    # covers TRIM for XFS too.
    "/var/lib/clickhouse" = mkFilesystem {
      device = "/dev/disk/by-label/clickhouse";
      fsType = "xfs";
      options = [
        "noatime"
        "nodiscard"
        "nofail"
      ];
    };
    # Old /rust-cache mount (p9, ext4, by-partlabel/rust-cache) removed
    # 2026-08-16: Rust targets moved off it (to /mnt/buildcache/rust + sccache;
    # since 2026-10-06 to the dedicated Rust cache SSD at /mnt/rust-cache —
    # services.rust-cache). The partition slot now carries the XFS ClickHouse
    # store above.
  };

  # xfs kernel module support for the ClickHouse data mount. Without this,
  # the module is not in the initrd/module-load set (no other XFS fs exists
  # on this box) and the first mount of the new filesystem fails: util-linux
  # mount probes /proc/filesystems, misses xfs, tries to exec /sbin/modprobe
  # itself (nonexistent on NixOS) and aborts with "wrong fs type / missing
  # helper program" before the mount(2) syscall that would have triggered
  # the kernel's request_module autoload — verified live 2026-08-22 when the
  # migration script's temp mount failed on a freshly-mkfs'd XFS.
  boot.supportedFilesystems = [ "xfs" ];

  # Disk swap dropped — zramSwap (10% of 64G = ~6.4G compressed) is sufficient.
  # Freed 10G from p2. See boot.nix for zramSwap config.

  # Enables DHCP on each ethernet and wireless interface. In case of scripted networking
  # (the default) this is the recommended approach. When using systemd-networkd it's
  # still possible to use this option, but it's recommended to use it in conjunction
  # with explicit per-interface declarations with `networking.interfaces.<interface>.useDHCP`.
  networking.useDHCP = lib.mkDefault true;
  # networking.interfaces.eno1.useDHCP = lib.mkDefault true;

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
}
