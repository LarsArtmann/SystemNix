# The desk witness of the Home Assistant sleep detection, as a package. Kept
# beside its module (home-assistant-sleep.nix) in the shape of the other
# `_`-prefixed script files: a function of pkgs that returns the package. One
# definition serves the module that runs it and the check that runs the built
# wrapper under the PATH a unit gives it.
#
# `text` is the script and `libinput` the package it reads the seat with: a
# check passes a changed text to prove that the test sees a defect, and a
# stand-in in place of the real package.
{
  pkgs,
  text ? builtins.readFile ./home-assistant-desk-activity.sh,
  libinput ? pkgs.libinput.bin,
}:
pkgs.writeShellApplication {
  name = "desk-activity";
  # A unit wrapper's PATH is these and nothing else: the first run of the
  # real unit died on mv (2026-12-20) while the script passed on a host,
  # where coreutils was on the PATH of the caller.
  runtimeInputs = [
    pkgs.coreutils
    libinput
  ];
  inherit text;
}
