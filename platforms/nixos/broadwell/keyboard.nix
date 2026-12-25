# The built-in keyboard of the Latitude (broadwell) is German: QWERTZ, with
# the umlauts where a US map keeps its brackets.
#
# One fact, two readers. The fact is `broadwell.keyboardLayout`, declared here
# and read-only. The readers:
#
#   the console            console.keyMap is made from it: /etc/vconsole.conf,
#                          which systemd-vconsole-setup loads on every console
#                          (tty1 to tty6, and the initrd's emergency shell).
#   the labwc session      desktop.nix writes the layout into labwc's
#                          environment file, which labwc reads before it builds
#                          its keymap. Without it xkbcommon's defaults are a US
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
{ lib, ... }:
let
  layout = "de";
  # The maps kbd ships for the layouts this machine may carry. de-latin1 is
  # the standard German map (de.map.gz is a link to it).
  consoleMaps = {
    de = "de-latin1";
  };
in
{
  options.broadwell.keyboardLayout = lib.mkOption {
    type = lib.types.str;
    readOnly = true;
    default = layout;
    description = "The layout the built-in keyboard is printed with; the console map and labwc's are made from it.";
  };

  config.console.keyMap =
    consoleMaps.${layout} or (throw "broadwell: no console map for the layout '${layout}'");
}
