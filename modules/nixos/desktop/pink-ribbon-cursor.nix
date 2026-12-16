# Pink ribbon cursor, a fluffy pink bow that follows the pointer. SystemNix
# wrapper around github:LarsArtmann/pink-ribbon.
#
# The upstream module (inputs.pink-ribbon.nixosModules.pink-ribbon-cursor)
# owns every option under services.pink-ribbon-cursor, the artwork, the Go
# libinput tracker and the user unit pink-ribbon-cursor.service (wanted by
# graphical-session.target and shipped hardened there: NoNewPrivileges,
# PrivateTmp, kernel and cgroup protection, two address families,
# MemoryMax 256M), plus the assertion that a user is in the `input` group.
# Nothing here narrows that. This file only publishes the module as
# flake.nixosModules.pink-ribbon-cursor so the auto-discovery in flake.nix
# (discoveredModules, imported wholesale at systems/evo-x2.nix) reaches it,
# and platforms/nixos/system/configuration.nix turns it on.
#
# The bow is a wlr layer-shell surface on the overlay layer with the
# namespace pink-ribbon:cursor. The niri config carries a layer-rule that
# keeps it out of screencasts, so calls and recordings do not show it
# (platforms/nixos/desktop/niri-wrapped.nix). Screenshots still capture it.
#
# A switch does not start a newly added user unit on a live session: after
# the first deploy run `systemctl --user start pink-ribbon-cursor.service`
# or log in again. Runbook: docs/services/pink-ribbon-cursor.md.
{ inputs, ... }:
{
  flake.nixosModules.pink-ribbon-cursor = {
    imports = [ inputs.pink-ribbon.nixosModules.pink-ribbon-cursor ];
  };
}
