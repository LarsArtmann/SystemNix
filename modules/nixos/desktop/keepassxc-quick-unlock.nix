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
#
# A switch makes polkit read the action only if polkit reloads then: polkit
# keeps watching its action directory by the inode it had at start, and the
# running daemon is never restarted on a switch. The reload is pinned by the
# assertions below and set in platforms/nixos/system/networking.nix
# (switch-to-configuration-ng reloads a changed unit only with
# X-ReloadIfChanged; a change to this module's policy file changes the unit
# through polkit's restartTriggers). 2026-12-11: the action shipped and
# stayed unknown for a day; one manual reload made it live.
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
        assertions = [
          {
            assertion = config.security.polkit.enable;
            message = "services.keepassxc-quick-unlock: security.polkit.enable must be true, or no action directory is read";
          }
          {
            assertion = config.systemd.services.polkit.reloadIfChanged;
            message = "services.keepassxc-quick-unlock: polkit must reload when its unit changes (systemd.services.polkit.reloadIfChanged = true). polkit watches its action directory by the inode it had at start, so after a switch this module's action is read only by a reload, and polkit is never restarted on a switch";
          }
          {
            assertion = lib.elem "${policyPackage}" config.systemd.services.polkit.restartTriggers;
            message = "services.keepassxc-quick-unlock: the policy's store path must be one of polkit's restartTriggers entries (systemd.services.polkit.restartTriggers). switch-to-configuration-ng reloads only a unit whose file changed, and only a trigger changes it when the policy does";
          }
          {
            assertion = config.systemd.services.polkit.reloadTriggers == [ ];
            message = "services.keepassxc-quick-unlock: polkit must not carry reloadTriggers beside reloadIfChanged (systemd.services.polkit.reloadTriggers = [ ]). nixpkgs warns on the pair, and a reload trigger does not fire anyway in a switch that also changed the system path";
          }
        ];
        environment.systemPackages = [ policyPackage ];
        systemd.services.polkit.restartTriggers = [ "${policyPackage}" ];
      };
    };
}
