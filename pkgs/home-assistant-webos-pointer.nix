# LG webOS Remote for Home Assistant (github:vandalon/ha-lg-webos-remote):
# the custom component webos_pointer with its Lovelace card
# `custom:webos-touchpad`.
#
# The component adds what the stock webostv integration leaves out: the
# Magic Remote pointer over the set's pointer input socket (move, click,
# scroll), with one socket kept open per television. It asks the stock
# integration's own `webostv.command` for the socket's address, so it pairs
# nothing and holds no key of its own. The card is a touchpad that drags the
# pointer, taps to click, and sends the remote's buttons; the integration
# also reads Live TV channel lists and input tiles, which the dashboard of
# this repository switches off.
#
# The component declares no Python requirement (aiohttp is Home Assistant's
# own). Its card is served by the component itself and loaded as an extra
# frontend module, so configuration.yaml declares no Lovelace resource for
# it.
#
# The source is pinned to a release tag. Upstream is young (its first
# release is of 2026-11, one maintainer): bump deliberately, read the diff
# of custom_components/ between the two tags, and prove the card on a
# scratch instance before a deploy (docs/services/lg-tv.md).
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "home-assistant-webos-pointer";
  version = "1.5.0";

  src = fetchFromGitHub {
    owner = "vandalon";
    repo = "ha-lg-webos-remote";
    rev = "v${finalAttrs.version}";
    hash = "sha256-fTyGAmBJmkMEvIrNfGu1tqcaT/ymOlVY0UlxBHuwOTw=";
  };

  installPhase = ''
    runHook preInstall
    mkdir -p $out/custom_components
    cp -r custom_components/webos_pointer $out/custom_components/
    runHook postInstall
  '';

  passthru = {
    # The directory the unit links into custom_components/.
    component = "webos_pointer";
    # The card the dashboard names, and the file of the component that
    # defines it (the config gate reads the type from it).
    card = "webos-touchpad";
    cardFile = "custom_components/webos_pointer/frontend/webos-touchpad.js";
  };

  meta = {
    description = "LG webOS pointer services and touchpad card for Home Assistant";
    license = lib.licenses.mit;
    platforms = lib.platforms.all;
  };
})
