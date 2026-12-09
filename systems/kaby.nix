# kaby — minimal server host (Intel i7-7700K, 32 GB DDR4, GeForce GTX 1080)
# plus the bootable install image built from the SAME module.
#
#   profile = "system"  installed machine; imports the disk geometry.
#   profile = "iso"     installation-cd-minimal + this host's configuration.
#                       The flake is copied to /etc/kaby-flake on the medium,
#                       so installing is one command and does not need a clone
#                       of this (private) repo on a fresh box.
#
# Deliberately thin: no service-module auto-discovery, no Home Manager, no
# overlays beyond the ones the NixOS defaults need. A host that has to be
# debugged at a desk three rooms away should not carry evo-x2's catalogue.
{
  inputs,
  profile ? "system",
}:
let
  inherit (inputs) nixpkgs;
  inherit (nixpkgs) lib;

  hardware = ../platforms/nixos/kaby/hardware.nix;
  isIso = profile == "iso";
in
nixpkgs.lib.nixosSystem {
  specialArgs = {
    inherit (inputs) nix-ssh-config;
  };
  modules = [
    {
      nixpkgs = {
        hostPlatform = "x86_64-linux";
        config.allowUnfree = true;
      };
      system.configurationRevision = inputs.self.rev or inputs.self.dirtyRev or null;
    }
    ../platforms/nixos/kaby/default.nix
  ]
  # The installed configuration is the only profile that may mount labelled
  # partitions; `builtins.pathExists` keeps a missing file from turning every
  # kaby eval red before the first install exists.
  ++ lib.optional (builtins.pathExists hardware) hardware
  ++ lib.optionals isIso [
    "${nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
    {
      image.baseName = lib.mkForce "nixos-kaby";

      #   nixos-install --flake /etc/kaby-flake#kaby
      # The store paths still come from the network (the flake's inputs are
      # not on the medium); what the copy saves is a clone of this repo on a
      # machine that has no key for it yet.
      isoImage.contents = [
        {
          source = inputs.self.outPath;
          target = "/etc/kaby-flake";
        }
      ];

      # A live medium with no way in is useless: the platform module locks
      # every account behind an SSH key (mutableUsers = false), which is right
      # for the installed box and wrong for the installer. The NixOS installer
      # itself ships a passwordless root and an autologin by default; this
      # keeps that shape after the platform module overrode it.
      users.mutableUsers = lib.mkForce true;
      users.users.root.hashedPassword = lib.mkForce "";
      # The installer profile sets initialHashedPassword = ""; two non-null
      # password options on one account is the "surprising precedence"
      # warning, and this is the one place it is pure noise.
      users.users.root.initialHashedPassword = lib.mkForce null;
      services.getty.autologinUser = lib.mkForce "root";
    }
  ];
}
