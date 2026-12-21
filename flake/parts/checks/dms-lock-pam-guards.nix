# Render pin for the DMS lock-screen PAM services and their DMS settings
# (2026-12-21).
#
# DMS's lock screen chooses PAM at runtime (Modules/Lock/Pam.qml): a
# rendered /etc/pam.d/dankshell wins over the per-user fallback that
# `dms auth resolve-lock` writes under ~/.local/state/dms/pam, and
# /etc/pam.d/dankshell-u2f wins over the bundled key-only asset. The
# contract has two halves that must move together:
#
#   1. dankshell: password-only, minimal. No U2F/fingerprint module (DMS
#      launches those as separate authentications), no keyring or systemd
#      session side effects.
#   2. dankshell-u2f: key-only (pam_u2f), no pam_unix password fallback.
#   3. DMS settings: Auto PAM source (lockPamPath ""), DMS-managed owner
#      (lockPamExternallyManaged false), no inline factor suppression, no
#      fingerprint or U2F factor enabled yet, U2F mode OR.
#   4. evo-x2 has the module enabled and pamu2fcfg installed.
{ inputs, lib, ... }:
{
  perSystem =
    { pkgs, system, ... }:
    lib.mkIf (system == "x86_64-linux") (
      let
        host = inputs.self.nixosConfigurations.evo-x2.config;
        evoHome = host.home-manager.users.lars;
        dmsSettings = evoHome.programs.dank-material-shell.settings;
        expectedSettings = {
          lockPamPath = "";
          lockPamExternallyManaged = false;
          lockPamInlineFprint = false;
          lockPamInlineU2f = false;
          lockU2fPamPath = "";
          enableFprint = false;
          enableU2f = false;
          u2fMode = "or";
        };
        actualSettings = lib.genAttrs (lib.attrNames expectedSettings) (key: dmsSettings.${key} or null);
        dankshell = host.environment.etc."pam.d/dankshell".source;
        dankshellU2f = host.environment.etc."pam.d/dankshell-u2f".source;
        report = {
          enabled = host.services.dms-lock-pam.enable;
          settings = actualSettings;
          expectedSettings = expectedSettings;
          pamU2fPackaged = lib.any (p: (p.pname or p.name or "") == "pam_u2f") evoHome.home.packages;
        };
        ok =
          report.enabled
          && report.pamU2fPackaged
          && actualSettings == expectedSettings;
      in
      {
        checks.dms-lock-pam-guards =
          pkgs.runCommand "dms-lock-pam-guards"
            {
              inherit dankshell dankshellU2f;
              report = builtins.toJSON report;
              pass = builtins.toJSON ok;
            }
            ''
              if [ "$pass" != true ]; then
                echo "dms-lock-pam-guards: config or DMS lock-auth settings drifted: $report" >&2
                exit 1
              fi

              grep -qF "pam_unix.so" "$dankshell"
              grep -qF "pam_deny.so" "$dankshell"
              grep -qF "pam_permit.so" "$dankshell"
              if grep -qE 'pam_(u2f|fprintd|systemd|gnome_keyring|loginuid)' "$dankshell"; then
                echo "dms-lock-pam-guards: /etc/pam.d/dankshell must stay password-only and minimal:" >&2
                cat "$dankshell" >&2
                exit 1
              fi

              grep -qF "pam_u2f.so" "$dankshellU2f"
              grep -qF "pam_permit.so" "$dankshellU2f"
              if grep -qF "pam_unix" "$dankshellU2f"; then
                echo "dms-lock-pam-guards: /etc/pam.d/dankshell-u2f must stay key-only:" >&2
                cat "$dankshellU2f" >&2
                exit 1
              fi

              echo "dms-lock-pam-guards ok: $report" > "$out"
            '';
      }
    );
}
