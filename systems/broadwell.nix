# broadwell — the Latitude E5450 laptop at the desk (Intel i5-5300U, 8 GB,
# HD Graphics 5500).
#
# The list and the profiles live in systems/broadwell-modules.nix; this file is
# the one line that turns it into a NixOS system. The VM test imports the
# list directly.
#
#   nixosConfigurations.broadwell   profile = "system"  the installed machine
#
# No install image: the host is installed from the generic live image
# (LarsArtmann/SystemNix#152).
{
  inputs,
  profile ? "system",
}:
inputs.nixpkgs.lib.nixosSystem (import ./broadwell-modules.nix { inherit inputs profile; })
