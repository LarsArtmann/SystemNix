# Disk geometry and boot loader of kaby. Runbook: docs/services/kaby.md
#
# LABELS, NOT UUIDs, on purpose: the target disk of a machine that is not the
# author's cannot be described by /dev/disk/by-uuid before it exists, and a
# by-id path bakes a serial number into a public repo. Two labels the installer
# writes are the whole contract:
#
#   nixos-kaby   the btrfs root   (mkfs.btrfs -L nixos-kaby)
#   kaby-esp     the ESP          (mkfs.fat -F 32 -n kaby-esp)
#
# That makes the install reproducible from the ISO without ever generating a
# hardware-configuration.nix: partition, label, mount, nixos-install.
{
  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos-kaby";
    fsType = "btrfs";
    options = [
      "compress=zstd"
      "noatime"
    ];
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-label/kaby-esp";
    fsType = "vfat";
    options = [
      "fmask=0077"
      "dmask=0077"
    ];
  };

  # UEFI + systemd-boot: the 2017 board this host runs on boots UEFI. A board
  # set to legacy/CSM boot cannot load this entry and needs GRUB instead —
  # switch `boot.loader.systemd-boot` for `boot.loader.grub` in that case, not
  # the other way round.
  boot.loader = {
    systemd-boot.enable = true;
    efi.canTouchEfiVariables = true;
    efi.efiSysMountPoint = "/boot";
  };

  boot.initrd.availableKernelModules = [
    "ahci"
    "nvme"
    "sd_mod"
    "usb_storage"
    "uas"
    "ehci_pci"
    "xhci_pci"
  ];

  boot.kernelModules = [ "kvm-intel" ];

  hardware.cpu.intel.updateMicrocode = true;

  # No disk swap by design (zramSwap in default.nix is the second tier).
  swapDevices = [ ];
}
