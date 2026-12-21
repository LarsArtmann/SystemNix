# Airspace 3D Card: the Home Assistant dashboard card that draws the aircraft
# of the Flightradar24 integration over 3D terrain around the home
# (LarsArtmann/airspace-3d-card, a fork of Eastyuk/airspace-3d-card). The
# repository ships the built module in dist/, so this is a copy of that one
# file. The module (modules/nixos/services/home-assistant.nix,
# services.home-assistant.airspace) serves it under /local and registers it as
# a Lovelace resource.
#
# releaseSha256 is the digest GitHub published for the release asset of the
# tag, so the build proves the file the tag carries is the file the release
# published. A new version is: version, releaseSha256 and the hash (the last
# one by leaving it wrong and reading the "got:" line of the build).
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "airspace-3d-card";
  version = "0.2.4";

  src = fetchFromGitHub {
    owner = "LarsArtmann";
    repo = "airspace-3d-card";
    # The release of 2026-12-21 (v0.2.4).
    tag = "v${finalAttrs.version}";
    hash = "sha256-a4/pM5cOgmDQlQE2JKt70HpfifmGHNwY2knN3xIXXOQ=";
  };

  releaseSha256 = "29d5dd3a3b0b9ed576ab401d2da4cf21da2a134c85cbf880650ae657e28afef9";

  buildCommand = ''
    install -Dm644 dist/airspace-3d-card.js "$out/airspace-3d-card.js"
    echo "${finalAttrs.releaseSha256}  $out/airspace-3d-card.js" | sha256sum -c -
  '';

  passthru.entrypoint = "airspace-3d-card.js";

  meta = {
    description = "Home Assistant dashboard card: live aircraft over 3D terrain, for the Flightradar24 integration";
    homepage = "https://github.com/LarsArtmann/airspace-3d-card";
    license = lib.licenses.mit;
    platforms = lib.platforms.all;
  };
})
