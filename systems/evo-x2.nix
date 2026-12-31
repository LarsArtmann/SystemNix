# evo-x2 — primary NixOS workstation (AMD Ryzen AI Max+ 395, 128 GB RAM)
#
# Assembles the full NixOS system: overlays, Home Manager wiring, all
# auto-discovered service modules, and the platform configuration.
{
  inputs,
  mkLarsPackages,
  sharedOverlays,
  linuxOnlyOverlays,
  pythonTest,
  discoveredModules,
  sharedHomeManagerConfig,
  sharedHomeManagerSpecialArgs,
}:
let
  inherit (inputs) nixpkgs home-manager;
in
nixpkgs.lib.nixosSystem {
  specialArgs = {
    inherit (inputs.self) inputs;
    inherit (inputs)
      helium
      herdr
      nur
      niri
      otel-tui
      nix-amd-npu
      nix-ssh-config
      ;
    larsPackages = mkLarsPackages "x86_64-linux";
  };
  modules = [
    {
      nixpkgs = {
        hostPlatform = "x86_64-linux";
        config.allowUnfree = true;
        overlays =
          sharedOverlays
          ++ [
            inputs.niri.overlays.niri
          ]
          ++ linuxOnlyOverlays
          ++ [ pythonTest ];
      };
      system.configurationRevision = inputs.self.rev or inputs.self.dirtyRev or null;
    }
    home-manager.nixosModules.home-manager
    inputs.nur.modules.nixos.default

    {
      home-manager = sharedHomeManagerConfig // {
        users.lars = { pkgs, ... }: {
          imports = [
            ../platforms/nixos/users/home.nix
            # bank-sync CLI on PATH (programs.bank-sync) — the admin surface
            # for the daemon deployed via inputs.bank-sync.nixosModules below.
            # Explicit package pin: SystemNix's nixpkgs carries no bank-sync
            # attr, so the module's mkPackageOption default cannot resolve.
            inputs.bank-sync.homeManagerModules.default
            # index docs-archive-stats: daily docs-stats --record snapshot
            # into ~/projects/index/docs-stats-history.tsv (auto-committed).
            # package defaults to the index flake's built indexer; the package
            # is pinned below to the placeholder-free consumer shim.
            inputs.index.homeManagerModules.docs-archive-stats
          ];
          programs.bank-sync = {
            enable = true;
            # Explicit package pin: SystemNix's nixpkgs carries no bank-sync
            # attr, so the upstream module default cannot resolve. The
            # vendorHash shim here was DROPPED 2026-10-07 (upstream 4890be63
            # declares the correct hash; provenance in
            # modules/nixos/services/bank-sync.nix). If a shim is ever
            # re-added, mirror it on BOTH surfaces or HM and the daemon build
            # DIFFERENT package drvs.
            # Shim DROPPED 2026-11-12 (treadmill drop-protocol — full
            # evidence in modules/nixos/services/bank-sync.nix): upstream
            # c21b018b bakes the hash our FOD computes (vqgbVyKF, first-hand
            # got-match); both surfaces un-shimmed together so HM and the
            # daemon keep building ONE drv.
            # RE-ADDED 2026-12-31: locked rev e51d76a's upstream flake still
            # carries the stale vendorHash (got E9UkmprP); mirrored with
            # modules/nixos/services/bank-sync.nix so HM and the daemon build
            # the same package drv.
            # DROPPED again the same day, with the lock float to 37b5feca (its
            # upstream flake carries the matching hash); mirrored with the
            # module again.
            package = inputs.bank-sync.packages.x86_64-linux.default;
          };
          services.docs-archive-stats = {
            enable = true;
            # Explicit package pin (bank-sync pattern above): the upstream
            # module default resolves `inputs.self.packages.${pkgs.system}`
            # — the deprecated pkgs.system alias — and emits the renamed
            # warning on every evo-x2 eval once forced.
            # Uses lib/indexer-package.nix so this and the indexer-web service
            # share one placeholder-free derivation.
            package = (import ../lib/indexer-package.nix { inherit inputs pkgs; }).default;
          };
        };
        extraSpecialArgs = sharedHomeManagerSpecialArgs // {
          wallpapers = inputs.wallpapers-src;
          inherit (inputs) dankMaterialShell;
          dmsPaste = inputs.dms-paste;
          inherit (inputs) quotaboard;
          # Bar-level offline-banner consumer runs the upstream script from
          # the flake input (systemnix-banner DMS plugin, quickshell.nix).
          offlineBanner = inputs.offline-banner;
        };
      };
    }

    inputs.niri.nixosModules.niri
    inputs.nix-amd-npu.nixosModules.default
    inputs.sops-nix.nixosModules.sops
    inputs.silent-sddm.nixosModules.default
  ]
  ++ (map (sm: inputs.self.nixosModules.${sm.module}) discoveredModules)
  ++ [
    inputs.nix-ssh-config.nixosModules.ssh
    inputs.niri-session-manager.nixosModules.niri-session-manager
    # emeet-pixyd upstream module moved into the wrapper
    # (modules/nixos/services/emeet-pixyd.nix, cv.nix pattern)
    inputs.crush-daily.nixosModules.crush-daily
    inputs.bank-sync.nixosModules.default
    inputs.go-taskqueue.nixosModules.default
    ../platforms/nixos/system/configuration.nix
    # modloc: per-module (nearest go.mod / Cargo.toml) LOC counter CLI;
    # the Go repo's own flake (github:LarsArtmann/modloc), not the
    # nixos-modules bash module it replaced.
    inputs.modloc.nixosModules.modloc
    { programs.modloc.enable = true; }
  ];
}
