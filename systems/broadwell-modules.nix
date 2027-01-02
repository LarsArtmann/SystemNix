# The modules of broadwell, per profile, and the module arguments they need.
#
# systems/broadwell.nix evaluates them as a NixOS system. The VM test
# (tests/test-broadwell-boot.nix) imports the SAME list into a test node, so
# the machine the test boots and the machine the flake installs cannot drift
# apart.
#
#   profile = "system"  installed machine; imports the disk geometry.
#   profile = "vm"      the installed machine's configuration WITHOUT the
#                       disk geometry, for the VM test: the test supplies the
#                       disks and the boot loader. The desktop is off there:
#                       the test VM has no GPU.
#
# The Forgejo runner (platforms/nixos/broadwell/forgejo-runner.nix) is on for
# the installed machine and off for a VM by default: the boot test has no
# Forgejo to reach. tests/test-broadwell-runner.nix turns it on and brings its
# own. The NetBird client (platforms/nixos/broadwell/netbird.nix) the same
# way: on for the installed machine, off for a VM, and
# tests/test-broadwell-netbird.nix turns it on with a key of its own. The
# off-box watchdog (platforms/nixos/broadwell/watchdog.nix) probes evo-x2, which
# a VM has none of: on for the installed machine, off for a VM.
#
# No install image profile: this host was installed from the stock NixOS
# installer with `nixos-install --system` (docs/services/broadwell.md); a
# dedicated live image is tracked in LarsArtmann/SystemNix#152.
# Deliberately thin: no service-module auto-discovery. A laptop that has to be
# debugged over SSH from another desk should not carry evo-x2's catalogue.
# The installed system carries the crush parity set (Home Manager, sops-nix,
# NUR).
{
  inputs,
  profile ? "system",
  forgejoRunner ? profile == "system",
  netbird ? profile == "system",
  watchdog ? profile == "system",
}:
let
  inherit (inputs) nixpkgs;
  inherit (nixpkgs) lib;

  hardware = ../platforms/nixos/broadwell/hardware.nix;
in
{
  specialArgs = {
    inherit (inputs) nix-ssh-config;
    # The desktop reads packages.<system>.default from it.
    inherit (inputs) helium;
    # The flake inputs for the modules that read one (the failure toast
    # masks the journal line it quotes with crush-config's redaction
    # program; the module fails the eval without it, 2026-12-23).
    inherit (inputs.self) inputs;
  };

  modules = [
    {
      nixpkgs = {
        hostPlatform = "x86_64-linux";
        # crush (the NUR build) carries the fsl11Mit license. The predicate lets
        # exactly that package through; everything else on this host is free.
        config.allowUnfreePredicate = pkg: lib.getName pkg == "crush";
      };
      system.configurationRevision = inputs.self.rev or inputs.self.dirtyRev or null;
    }
    ../platforms/nixos/broadwell/default.nix
    # The LAN time server's client half (docs/services/time-server.md).
    inputs.self.nixosModules.time-server
    # Fleet minimum package set (github:LarsArtmann/nix-base). GUI bundle on
    # the installed desktop profile; helium stays with the desktop module's
    # own build.
    inputs.nix-base.nixosModules.default
    # The `hwid` CLI is on every host (owner, 2026-12-19). evo-x2 and darwin
    # take it from lib/lars-packages.nix; this list does not read that set, so
    # the package is named here for the platform above.
    {
      environment.systemPackages = [ inputs.hardware-identity.packages.x86_64-linux.hwid ];
    }
    (
      { config, ... }:
      {
        broadwell.desktop.enable = profile == "system";
        nix-base.enable = true;
        nix-base.gui.enable = profile == "system";
        nix-base.gui.helium = false;
        # The client half follows systemd-timesyncd, because the module refuses
        # a client without it and a VM test node runs none (nixpkgs vm-base.nix
        # turns timesyncd off in every test node).
        services.time-server.client.enable = config.services.timesyncd.enable;
        # Both profiles, so the VM test boots the address configuration the
        # installed machine runs (tests/test-broadwell-boot.nix).
        broadwell.staticAddress.enable = true;
        broadwell.crush.enable = true;
        broadwell.forgejoRunner.enable = forgejoRunner;
        broadwell.forgejoRunner.extraJobTools = lib.optional forgejoRunner inputs.self.packages.x86_64-linux.buildflow;
        broadwell.netbird.enable = netbird;
        broadwell.watchdog.enable = watchdog;
      }
    )
  ]
  # The installed configuration is the only profile that may mount labelled
  # partitions; `builtins.pathExists` keeps a missing file from turning every
  # broadwell eval red before the first install exists.
  ++ lib.optional (profile == "system" && builtins.pathExists hardware) hardware
  # The crush parity set (NUR for the crush build evo-x2 and rpi3-dns run, Home
  # Manager for the primary user's home, sops-nix and its two eval-time guards).
  # NOT the repo's shared secret module (modules/nixos/services/sops.nix): its
  # dnsblockd CA block is unguarded, so enabling it here would hand this host
  # the CA private key and make it decrypt a file it is no recipient of.
  ++ [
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
  ];
}
