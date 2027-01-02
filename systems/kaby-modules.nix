# The modules of kaby, per profile, and the module arguments they need.
#
# systems/kaby.nix evaluates them as a NixOS system. The VM test
# (tests/test-kaby-network.nix) imports the SAME list into a test node, so
# the machine the test boots and the machine the flake installs cannot drift
# apart.
#
#   profile = "system"  installed machine; imports the disk geometry.
#   profile = "iso"     installation-cd-minimal + this host's configuration.
#                       The flake is copied to /etc/kaby-flake on the medium, and
#                       the installed system is on it too, named in
#                       /etc/kaby-system: installing is one command and needs
#                       neither a clone of this (private) repo, nor a network,
#                       nor a key.
#   profile = "vm"      the installed machine's configuration WITHOUT the
#                       disk geometry, for the VM test: the test supplies the
#                       disks and the boot loader.
#
# Deliberately thin: no service-module auto-discovery. A host that has to be
# debugged at a desk three rooms away should not carry evo-x2's catalogue.
# The installed system differs from the image in one more thing since
# 2026-12-11: it carries the crush parity set (Home Manager, sops-nix, NUR).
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
{
  specialArgs = {
    inherit (inputs) nix-ssh-config;
    # The flake inputs for the modules that read one (the failure toast
    # masks the journal line it quotes with crush-config's redaction
    # program; the module fails the eval without it, 2026-12-23).
    inherit (inputs.self) inputs;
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
    # The LAN time server's client half (docs/services/time-server.md).
    inputs.self.nixosModules.time-server
    # Fleet minimum package set (github:LarsArtmann/nix-base); GUI only when
    # the optional desktop is on.
    inputs.nix-base.nixosModules.default
    # The `hwid` CLI is on every host (owner, 2026-12-19). evo-x2 and darwin
    # take it from lib/lars-packages.nix; this list does not read that set, so
    # the package is named here for the platform above.
    {
      environment.systemPackages = [ inputs.hardware-identity.packages.x86_64-linux.hwid ];
    }
    # The image stays on DHCP and without crush: the installer must come up
    # on any network, and it has no host key, so it could not read a secret.
    # For the same reason only the installed machine lists the LAN time
    # server first. The client half follows systemd-timesyncd, because the
    # module refuses a client without it and a VM test node runs none
    # (nixpkgs vm-base.nix turns timesyncd off in every test node).
    (
      { config, ... }:
      {
        kaby.staticAddress.enable = !isIso;
        kaby.crush.enable = !isIso;
        nix-base.enable = true;
        nix-base.gui.enable = config.kaby.desktop.enable;
        services.time-server.client.enable = !isIso && config.services.timesyncd.enable;
      }
    )
  ]
  # The installed configuration is the only profile that may mount labelled
  # partitions; `builtins.pathExists` keeps a missing file from turning every
  # kaby eval red before the first install exists.
  ++ lib.optional (profile == "system" && builtins.pathExists hardware) hardware
  # The crush parity set of the installed machine (and of the VM that boots
  # it): NUR for the crush build evo-x2 and rpi3-dns run, Home Manager for
  # the primary user's home, sops-nix and its two eval-time guards. NOT the
  # repo's shared secret module (modules/nixos/services/sops.nix): its
  # dnsblockd CA block is unguarded, so enabling it here would hand this host
  # the CA private key and make it decrypt a file it is no recipient of.
  ++ lib.optionals (!isIso) [
    inputs.nur.modules.nixos.default
    inputs.home-manager.nixosModules.home-manager
    {
      home-manager = {
        # The four settings every host shares (sharedHomeManagerConfig in
        # flake.nix; repeated here because the VM test imports this file
        # outside the flake's let).
        useGlobalPkgs = true;
        useUserPackages = true;
        backupFileExtension = "backup";
        overwriteBackup = true;
        extraSpecialArgs = {
          inherit (inputs) nix-ssh-config crush-config;
        };
      };
    }
    inputs.sops-nix.nixosModules.sops
    inputs.self.nixosModules.sops-key-audit
    inputs.self.nixosModules.sops-recipient-audit
  ]
  ++ lib.optionals isIso [
    "${nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
    (
      { pkgs, ... }:
      {
        image.baseName = lib.mkForce "nixos-kaby";

        #   nixos-install --system "$(cat /etc/kaby-system)" --no-root-password
        # The INSTALLED system is on the medium with its whole closure, and
        # /etc/kaby-system names its store path, so the install needs neither
        # a network, nor a key, nor a compiler. `--flake /etc/kaby-flake#kaby`
        # cannot work on a fresh box: evaluating this flake there reads dozens
        # of inputs of its lock, among them more than a dozen owner repos
        # locked over SSH (read from a clean-store evaluation on 2026-12-11),
        # and the owner packages are on no binary cache. The flake is still on
        # the medium: it is what the owner reads at the desk, and the deploy
        # wrapper evaluates on evo-x2.
        isoImage.storeContents = [
          inputs.self.nixosConfigurations.kaby.config.system.build.toplevel
        ];
        isoImage.contents = [
          {
            source = inputs.self.outPath;
            target = "/etc/kaby-flake";
          }
          {
            source = pkgs.writeText "kaby-system" ''
              ${inputs.self.nixosConfigurations.kaby.config.system.build.toplevel}
            '';
            target = "/etc/kaby-system";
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
    )
  ];
}
