# Disk geometry and boot loader of broadwell. Runbook: docs/services/broadwell.md
#
# LABELS, NOT UUIDs, on purpose: the target disk of a machine that is not the
# author's cannot be described by /dev/disk/by-uuid before it exists, and a
# by-id path bakes a serial number into a public repo. Two labels the installer
# writes are the whole contract:
#
#   nixos-broadwell   the btrfs root   (mkfs.btrfs -L nixos-broadwell)
#   broadwell         the ESP          (mkfs.fat -F 32 -n broadwell)
#
# The ESP carries the bare hostname where kaby's carries `kaby-esp`: a FAT
# volume label is 11 characters at most, and mkfs.fat refuses a longer one
# (`broadwell-esp` has 13; found on the installer's mkfs.fat 4.2 on 2026-12-11,
# before the first install). tests/test-broadwell-config.nix pins the length.
#
# That makes the install reproducible without ever generating a
# hardware-configuration.nix: partition, label, mount, nixos-install.
{
  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos-broadwell";
    fsType = "btrfs";
    options = [
      "compress=zstd"
      "noatime"
    ];
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-label/broadwell";
    fsType = "vfat";
    options = [
      "fmask=0077"
      "dmask=0077"
    ];
  };

  # UEFI + systemd-boot: the 2015 laptop boots UEFI (the installer was booted
  # in UEFI mode). A BIOS set to legacy/CSM boot cannot load this entry and
  # needs GRUB instead: switch `boot.loader.systemd-boot` for `boot.loader.grub`
  # in that case, not the other way round.
  boot.loader = {
    systemd-boot.enable = true;
    # The ESP is 1 GiB, and every generation copies its kernel and initrd onto
    # it (about 66 MB with this kernel): ten fit with room to spare, and the
    # installer writes only those and prunes the rest on every update. Without
    # the limit the fifteenth deploy would fill the ESP.
    systemd-boot.configurationLimit = 10;
    efi.canTouchEfiVariables = true;
    efi.efiSysMountPoint = "/boot";
  };

  boot.initrd.availableKernelModules = [
    "ahci"
    "sd_mod"
    "xhci_pci"
    "ehci_pci"
    "i915"
    "usb_storage"
  ];

  boot.kernelModules = [ "kvm-intel" ];

  # The GeForce 830M drives nothing (the panel hangs on the HD 5500). Without
  # this line nouveau claims the chip at every boot and the log fills with it.
  boot.blacklistedKernelModules = [ "nouveau" ];

  hardware.cpu.intel.updateMicrocode = true;

  # No disk swap by design (zramSwap in default.nix is the second tier).
  swapDevices = [ ];
}
