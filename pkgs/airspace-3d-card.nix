# Airspace 3D Card: the Home Assistant dashboard card that draws the aircraft
# of the Flightradar24 integration over 3D terrain around the home
# (LarsArtmann/airspace-3d-card, a fork of Eastyuk/airspace-3d-card).
#
# The package is the release asset: the one built file the project publishes
# (the same file its README has copied into config/www, and the one the
# Marketplace installs). The source tag carries no dist/; building it here
# would need the project's node toolchain for a file that is published.
# The module (modules/nixos/services/home-assistant.nix,
# services.home-assistant.airspace) serves the file under /local and
# registers it as a Lovelace resource.
#
# A new version is: version and hash (leave the hash wrong, build, and read
# the "got:" line), then compare the digest the release page prints.
{
  lib,
  stdenvNoCC,
  fetchurl,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "airspace-3d-card";
  version = "0.2.4";

  # The release of 2026-12-21 (v0.2.4). Digest the release page prints:
  # 29d5dd3a3b0b9ed576ab401d2da4cf21da2a134c85cbf880650ae657e28afef9
  src = fetchurl {
    url = "https://github.com/LarsArtmann/airspace-3d-card/releases/download/v${finalAttrs.version}/airspace-3d-card.js";
    hash = "sha256-KdXdOjsLntV2q0AdLaTPIdoqE0yFy/iAZQrmV+KK/vk=";
  };

  buildCommand = ''
    install -Dm644 "$src" "$out/airspace-3d-card.js"
  '';

  passthru.entrypoint = "airspace-3d-card.js";

  meta = {
    description = "Home Assistant dashboard card: live aircraft over 3D terrain, for the Flightradar24 integration";
    homepage = "https://github.com/LarsArtmann/airspace-3d-card";
    license = lib.licenses.mit;
    platforms = lib.platforms.all;
  };
})
