# Clears a stale /.bin.tmp directory ahead of NixOS' binsh activation
# snippet. That snippet links /bin to usr/bin through a temporary name
# (`ln -sfn usr/bin /.bin.tmp`, then `mv --no-target-directory`); while a
# DIRECTORY sits at that name, the link lands inside it and the mv fails at
# every switch ("cannot overwrite non-directory '/bin' with directory
# '/.bin.tmp'"; evo-x2 from 2026-12-19 01:37 to 2026-12-20, /bin itself
# stayed correct). The directory came from the kdump capture boot of
# 2026-11-29. What goes and what stays is the rule of
# scripts/lib/binsh-stale-tmp.sh (fixture test:
# scripts/test-binsh-stale-tmp.sh).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cleanup = pkgs.writeShellApplication {
    name = "binsh-stale-tmp";
    runtimeInputs = [
      pkgs.bash
      pkgs.coreutils
      pkgs.findutils
    ];
    text = builtins.readFile ../../../scripts/lib/binsh-stale-tmp.sh;
  };
in
{
  # Everything under one explicit `config`: a module that mixes a top-level
  # `config` attribute with bare attribute paths fails the module system's
  # shape check ("unsupported attribute `system`").
  config = {
    system.activationScripts.binshStaleTmp = lib.stringAfter [ "stdio" ] ''
      ${lib.getExe cleanup} /
    '';
    system.activationScripts.binsh.deps = [ "binshStaleTmp" ];

    # `system.activationScripts` is a free attrset: were upstream to rename its
    # snippet, the deps line above would silently mint an orphan named binsh
    # and order nothing. The pin is the mechanism this cleanup serves: the
    # snippet still goes through /.bin.tmp.
    assertions = lib.optional config.environment.createBinSh {
      assertion = lib.hasInfix "/.bin.tmp" config.system.activationScripts.binsh.text;
      message = ''
        binsh-stale-tmp: NixOS' binsh activation snippet no longer uses /.bin.tmp, so the cleanup in
        platforms/nixos/system/binsh-stale-tmp.nix targets a name that moved (and its deps line
        may be ordering an orphan). Read nixos/modules/config/shells-environment.nix, then update
        or remove that module and scripts/lib/binsh-stale-tmp.sh.'';
    };
  };
}
