# rpi3-dns — Raspberry Pi 3 DNS cluster backup node (aarch64-linux)
#
# Minimal NixOS image: DNS failover + sops only. Imports the rpi3 platform
# config and the nixos-hardware Raspberry Pi 3 profile + SD-card image builder.
{
  inputs,
  linuxOnlyOverlays,
  sharedHomeManagerConfig,
  sharedHomeManagerSpecialArgs,
}:
let
  inherit (inputs) nixpkgs home-manager nixos-hardware;
in
nixpkgs.lib.nixosSystem {
  specialArgs = {
    inherit (inputs.self) inputs;
    inherit (inputs) nix-ssh-config nixos-hardware;
  };
  modules = [
    {
      nixpkgs = {
        hostPlatform = "aarch64-linux";
        config.allowUnfree = true;
        overlays = [ inputs.nur.overlays.default ] ++ linuxOnlyOverlays;
      };
    }
    home-manager.nixosModules.home-manager
    inputs.nur.modules.nixos.default
    {
      home-manager = sharedHomeManagerConfig // {
        users.root = _: {
          programs.home-manager.enable = true;
          home = {
            enableNixpkgsReleaseCheck = false;
            stateVersion = "25.11";
            file.".config/crush".source = inputs.crush-config;
          };
        };
        extraSpecialArgs = sharedHomeManagerSpecialArgs;
      };
    }
    inputs.self.nixosModules.dns-blocker
    # dns-blocker declares a services.integration registry entry (mkIf-wrapped
    # options?-guard caveat, 2026-09-15): the guard does NOT survive an
    # enclosing mkIf cfg.enable with enable=true, so the option must exist.
    # integration.nix guards its own fan-out per consumer (optionalAttrs on
    # options ?), so importing it on a host without caddy/gatus/pocket-id is inert.
    inputs.self.nixosModules.integration
    # Platform service catalog (ADR-008): rpi3 serves the SAME home.lan
    # records as evo-x2, so it needs the catalog option + the platform
    # entries now; the full service-module sweep lands with the DNS
    # derivation (plan T05).
    inputs.self.nixosModules.catalog
    inputs.self.nixosModules.catalog-platform
    # Integration manifest bridge (plan T2, 2026-11-08 nix-native plan):
    # /etc/systemnix/integration-manifest.json rides this host's generation
    # too — the module guards both source options, so the catalog-only
    # subset here renders a valid manifest (integration entries absent).
    inputs.self.nixosModules.integration-manifest
    inputs.self.nixosModules.dns-failover
    # The LAN time server (docs/services/time-server.md): chrony answers NTP
    # on UDP 123 for the LAN, over the three public addresses the platform
    # names. The Pi has no RTC, so the upstream module's RTC tracking is off.
    inputs.self.nixosModules.time-server
    {
      services.time-server.enable = true;
      services.chrony.enableRTCTrimming = false;
    }
    # The `hwid` CLI is on every host (owner, 2026-12-19). evo-x2 and darwin
    # take it from lib/lars-packages.nix; this list does not read that set, so
    # the package is named here for the platform above.
    {
      environment.systemPackages = [ inputs.hardware-identity.packages.aarch64-linux.hwid ];
    }
    # NetBird mesh client (2026-12-07): the Pi joins the same self-hosted
    # control plane as evo-x2, so VPN clients reach the failover resolver and
    # the owner can SSH to it off-LAN. Multi-host ready by construction
    # (services.netbird-client.name + its own setup-key sops file); on this
    # host it stays INERT until the encrypted key file exists — the enable
    # expression lives in platforms/nixos/rpi3/default.nix.
    inputs.self.nixosModules.netbird
    inputs.sops-nix.nixosModules.sops
    inputs.self.nixosModules.sops
    # The sops eval-time guards. rpi3-dns lists modules explicitly (no
    # auto-discovery like evo-x2), and until 2026-09-16 evaluated its sops
    # config WITHOUT them — exactly the host where recipient coverage is
    # actually broken (dns-failover.yaml carries only evo-x2 while this
    # host consumes it; no TODO item tracks the rpi3 recipient gap yet —
    # the sops-recipient-audit guard IS the tracker until one is filed).
    inputs.self.nixosModules.sops-key-audit
    inputs.self.nixosModules.sops-recipient-audit
    nixos-hardware.nixosModules.raspberry-pi-3
    "${nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64.nix"
    ../platforms/nixos/rpi3/default.nix
  ];
}
