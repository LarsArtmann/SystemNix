# kaby — minimal server host (Intel i7-7700K, 32 GB DDR4, GeForce GTX 1080)
# plus the bootable install image built from the SAME module list.
#
# The list and the profiles live in systems/kaby-modules.nix; this file is
# the one line that turns it into a NixOS system. The VM test imports the
# list directly.
#
#   nixosConfigurations.kaby       profile = "system"  the installed machine
#   nixosConfigurations.kaby-iso   profile = "iso"     the install image
{
  inputs,
  profile ? "system",
}:
inputs.nixpkgs.lib.nixosSystem (import ./kaby-modules.nix { inherit inputs profile; })
