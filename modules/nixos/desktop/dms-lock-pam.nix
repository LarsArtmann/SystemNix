# Declarative PAM services for the DMS lock screen (2026-12-21).
#
# DMS resolves lock-screen PAM at runtime (Modules/Lock/Pam.qml): in
# DMS-managed mode it prefers an installed /etc/pam.d/dankshell over its
# user-state fallback (~/.local/state/dms/pam/dankshell, written by `dms auth
# resolve-lock`), and /etc/pam.d/dankshell-u2f for the security-key check.
# Declaring both here keeps the policy in NixOS's rendered /etc/pam.d rather
# than a mutable per-user copy, with no runtime `dms auth sync` and no sudo
# prompt. The settings half lives in platforms/nixos/desktop/quickshell.nix
# (programs.dank-material-shell.settings); its assertion requires this module
# and both files.
#
# Stack contracts, mirrored by checks.dms-lock-pam-guards:
#   dankshell      password-only, minimal (no keyring, no systemd session,
#                  no loginuid/lastlog side effects)
#   dankshell-u2f  key-only (DMS's OR/AND policy sits above this service; a
#                  custom security-key stack must be key-only)
{ ... }:
{
  flake.nixosModules.dms-lock-pam =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      options.services.dms-lock-pam = {
        enable = lib.mkEnableOption "declarative /etc/pam.d/dankshell{,-u2f} services for the DMS lock screen";
      };

      config = lib.mkIf config.services.dms-lock-pam.enable {
        # Primary unlock factor: password only. Mirrors the sanitized shape of
        # DMS's bundled assets/pam/login without the env/session extras.
        security.pam.services.dankshell = {
          text = ''
            #%PAM-1.0
            # DMS lock-screen primary unlock (password only).
            auth      sufficient   ${config.security.pam.pam_unixModulePath} try_first_pass nullok
            auth      required     ${config.security.pam.package}/lib/security/pam_deny.so
            account   required     ${config.security.pam.pam_unixModulePath}
            password  required     ${config.security.pam.package}/lib/security/pam_deny.so
            session   required     ${config.security.pam.package}/lib/security/pam_permit.so
          '';
        };

        # Dedicated key-only stack for DMS's security-key unlock. The module is
        # shipped in the DMS package closure too; declaring the service here makes
        # the security-key policy NixOS-owned and visible to `dms auth validate`.
        security.pam.services."dankshell-u2f" = {
          text = ''
            #%PAM-1.0
            # DMS lock-screen security-key unlock (key only; OR/AND belongs to DMS).
            auth      required     ${pkgs.pam_u2f}/lib/security/pam_u2f.so cue nouserok timeout=10
            account   required     ${config.security.pam.package}/lib/security/pam_permit.so
            password  required     ${config.security.pam.package}/lib/security/pam_deny.so
            session   required     ${config.security.pam.package}/lib/security/pam_permit.so
          '';
        };
      };
    };
}
