# The built-in keyboard of the Latitude (broadwell) is German: QWERTZ, with
# the umlauts where a US map keeps its brackets.
#
# One fact, two readers, both fed from here:
#
#   console.keyMap         /etc/vconsole.conf, which systemd-vconsole-setup
#                          loads on every console (tty1 to tty6, and the
#                          initrd's emergency shell): the text consoles.
#   labwc's environment    labwc reads XKB_DEFAULT_* from
#                          ~/.config/labwc/environment before it builds its
#                          keymap. Without them xkbcommon's defaults are a US
#                          map. foot, Helium and XWayland all get the
#                          compositor's keymap, so one file serves the session.
#
# `services.xserver.xkb` would be the other door to the same fact, but nothing
# on this box reads it: no X server runs here, and greetd's PAM stack does not
# import environment.sessionVariables into the session.
#
# tests/test-broadwell-config.nix pins the map and the environment file;
# tests/test-broadwell-boot.nix dumps what the second console really has
# loaded. Runbook: docs/services/broadwell.md "Desktop".
{
  config,
  lib,
  options,
  ...
}:
let
  layout = "de";
  # The map kbd ships for it (de.map.gz is a link to this file).
  consoleKeyMap = "de-latin1";
  # 105 keys: the Latitude's row has the Windows keys.
  xkbModel = "pc105";
  primaryUser = config.users.primaryUser;
in
{
  console.keyMap = consoleKeyMap;
}
# An option that no imported module declares is an eval error even when its
# value would be empty (the guard desktop.nix uses too).
// (lib.optionalAttrs (options ? home-manager) {
  # Only where there is a labwc to read it (the vm profile has no desktop).
  home-manager.users.${primaryUser}.xdg.configFile."labwc/environment" =
    if config.broadwell.desktop.enable then
      {
        text = ''
          XKB_DEFAULT_LAYOUT=${layout}
          XKB_DEFAULT_MODEL=${xkbModel}
        '';
      }
    else
      { };
})
