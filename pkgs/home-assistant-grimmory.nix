# Grimmory for Home Assistant (github:Martreides/ha-grimmory): the custom
# component grimmory with library statistics, per-book child devices, the
# cover image, a refresh button, the bookdrop rescan button and an update
# entity for the installed and latest Grimmory versions.
#
# It talks to the Grimmory API (loopback 127.0.0.1:8130) with the local
# admin credentials of the deployment: the config entry carries the access
# and refresh tokens the module seeds before every start of Home Assistant
# (modules/nixos/services/home-assistant.nix), so no interactive OIDC flow
# is needed. The manifest declares no Python requirement (aiohttp and
# probatio are Home Assistant's own dependencies of the locked package),
# so the package needs no dependency and no version exception.
#
# The source is pinned to a release tag. Upstream is young (v1.1.0, one
# maintainer): bump deliberately, read the diff of custom_components/
# between the two tags, and prove the integration on a scratch instance
# before a deploy (docs/services/grimmory.md).
{
  lib,
  buildHomeAssistantComponent,
  fetchFromGitHub,
}:
buildHomeAssistantComponent (finalAttrs: {
  owner = "Martreides";
  domain = "grimmory";
  version = "1.1.0";

  src = fetchFromGitHub {
    owner = "Martreides";
    repo = "ha-grimmory";
    tag = "v${finalAttrs.version}";
    hash = "sha256-ZDAgiSU3BtmUFtjr0Jry34pm5NjfFUY4j0F9biHiqbo=";
  };

  meta = {
    description = "Grimmory integration for Home Assistant: library statistics and per-book sensors";
    homepage = "https://github.com/Martreides/ha-grimmory";
    changelog = "https://github.com/Martreides/ha-grimmory/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.gpl3Only;
  };
})
