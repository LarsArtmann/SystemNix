# VM test: kaby's installed system boots from a disk that no firmware boot
# entry names (the path of the 2026-12-16 install).
#
# That disk was installed from evo-x2 with
# `boot.loader.efi.canTouchEfiVariables = false`: the builder hands bootctl
# `--variables=no`, so kaby's firmware holds no "Linux Boot Manager" entry and
# has to find the loader on its own, through the removable media path
# (ESP/EFI/BOOT/BOOTX64.EFI). Nothing had ever booted that path for this host
# when the machine sat on the desk with no display and no answer on the LAN
# (2026-12-16 15:00), which left "the disk does not boot" and "the box does not
# start" as one undivided suspect.
#
# The node is the installed profile (systems/kaby-modules.nix, profile = "vm")
# with kaby's initrd module list, turned into a disk image by the harness:
# make-disk-image installs the loader with the call nixos-install also makes
# (`nixos-enter --root … -- switch-to-configuration boot`). The image boots
# through OVMF from factory EFI variables (`keepVariables = false`: the
# template is copied anew at every start), so the firmware reaches the loader
# the way a board without an entry does.
#
# What it does NOT prove: the disk of that morning itself (its table was
# written by a scratch script, with the labels `kaby-esp` and `nixos-kaby`
# where the image carries `ESP` and `nixos`); the NVMe device class (the image
# is a virtio disk here; `nvme` is in this initrd because kaby's list is
# imported, and the installed host's own initrd is pinned by the
# `kaby-initrd-modules` check); and any real firmware: OVMF is the reference
# UEFI implementation, a 2017 board may behave otherwise.
{
  pkgs,
  inputs,
  ...
}:
let
  kaby = import ../systems/kaby-modules.nix {
    inherit inputs;
    profile = "vm";
  };
in
{
  name = "kaby-fallback-boot";

  # The harness hands every node a read-only package set (node.pkgs); the
  # installed profile's list carries its own, the NUR overlay and allowUnfree
  # (the reason is tests/test-kaby-network.nix's).
  node.pkgs = pkgs.lib.mkForce null;

  nodes.kaby = {
    _module.args = kaby.specialArgs;
    imports = kaby.modules;
    services.openssh.settings.PermitRootLogin = pkgs.lib.mkForce "prohibit-password";
    users.users.root.hashedPasswordFile = pkgs.lib.mkForce null;
    virtualisation.memorySize = 2048;
    virtualisation.cores = 2;

    # kaby's disk geometry file names the modules its initrd carries. Its
    # filesystems are not imported: they name the labels of the real disk, and
    # the image the harness makes carries its own.
    boot.initrd.availableKernelModules =
      (import ../platforms/nixos/kaby/hardware.nix).boot.initrd.availableKernelModules;

    # Boot from the installed image, through a boot loader, on a firmware whose
    # variables no installer has touched: the disk of 2026-12-16 as kaby's
    # board sees it.
    virtualisation.useBootLoader = true;
    virtualisation.useEFIBoot = true;
    virtualisation.efi.keepVariables = false;
    boot.loader.systemd-boot.enable = true;
    boot.loader.efi.canTouchEfiVariables = pkgs.lib.mkForce false;
  };

  testScript = ''
    kaby.start()
    kaby.wait_for_unit("multi-user.target")

    # The ESP carries the loader where a firmware without an entry looks, and
    # the one an entry would name.
    kaby.succeed("test -s /boot/EFI/BOOT/BOOTX64.EFI")
    kaby.succeed("test -s /boot/EFI/systemd/systemd-bootx64.efi")

    # Nothing wrote a boot entry for it: the image was installed with
    # --variables=no and the firmware started from its factory variables.
    status = kaby.succeed("bootctl status")
    assert "no boot loaders listed in efi variables" in status.lower(), f"the firmware lists boot loaders:\n{status}"

    # The loader that ran is the one of the removable media path. bootctl names
    # the running image under "Loader:", and the loader records the same path
    # as an EFI variable in UTF-16 (the NUL bytes go first).
    loader = [line.strip() for line in status.splitlines() if line.strip().startswith("Loader:")]
    assert loader and loader[0].endswith("EFI/BOOT/BOOTX64.EFI"), f"the running loader is {loader!r}:\n{status}"
    kaby.succeed("tr -d '\\0' < /sys/firmware/efi/efivars/LoaderImageName-* | grep -q -i 'EFI.BOOT.BOOTX64.EFI'")

    # The running system is the image's own installation: both filesystems by
    # the labels make-disk-image writes, on one disk, ESP first.
    root = kaby.succeed("readlink -f /dev/disk/by-label/nixos").strip()
    esp = kaby.succeed("readlink -f /dev/disk/by-label/ESP").strip()
    assert root.endswith("2") and esp == root[:-1] + "1", f"root is {root!r} and the ESP is {esp!r}"

    # The profile came up from that disk without a failed unit. The rest of
    # what it proves across a reboot is tests/test-kaby-network.nix's.
    failed = kaby.succeed("systemctl --failed --no-legend --plain").strip()
    assert failed == "", f"failed units:\n{failed}"
    kaby.succeed("systemctl is-active NetworkManager.service")
  '';
}
