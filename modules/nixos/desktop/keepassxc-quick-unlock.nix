# KeePassXC's Quick Unlock polkit action (owner ruling O2 = yes, 2026-12-08).
#
# Quick Unlock lets KeePassXC re-open a database it already opened in this
# process lifetime after the desktop password was given through polkit
# (upstream src/quickunlock/Polkit.cpp: CheckAuthorization on
# "org.keepassxc.KeePassXC.unlockDatabase"). KeePassXC ships the policy in its
# package (share/polkit-1/actions/org.keepassxc.KeePassXC.policy,
# allow_active = auth_self), but NixOS collects actions only from
# environment.systemPackages, and KeePassXC is installed through home-manager.
# Until this module the action was not registered ("No action with action id
# org.keepassxc.KeePassXC.unlockDatabase", pkaction, 2026-12-08), so every
# Quick Unlock attempt ended in "Polkit returned an error".
#
# Only the policy file is installed; the application stays home-manager's.
# Live proof: pkaction --action-id org.keepassxc.KeePassXC.unlockDatabase
_: {
  flake.nixosModules.keepassxc-quick-unlock =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.keepassxc-quick-unlock;
      policyFile = "org.keepassxc.KeePassXC.policy";
      policyPackage =
        pkgs.runCommand "keepassxc-quick-unlock-policy"
          {
            meta = {
              description = "Polkit action for KeePassXC's Quick Unlock (policy file only)";
              longDescription = ''
                Registers org.keepassxc.KeePassXC.unlockDatabase from the
                KeePassXC package without installing the application itself.
              '';
              platforms = lib.platforms.linux;
            };
          }
          ''
            install -Dm444 "${pkgs.keepassxc}/share/polkit-1/actions/${policyFile}" \
              "$out/share/polkit-1/actions/${policyFile}"
          '';
    in
    {
      options.services.keepassxc-quick-unlock = {
        enable = lib.mkEnableOption "KeePassXC's Quick Unlock polkit action (the desktop password can re-open a database KeePassXC opened earlier in the same process)";
      };

      config = lib.mkIf cfg.enable {
        assertions = lib.singleton {
          assertion = config.security.polkit.enable;
          message = "services.keepassxc-quick-unlock: security.polkit.enable must be true, or no action directory is read";
        };
        environment.systemPackages = [ policyPackage ];
      };
    };
}
