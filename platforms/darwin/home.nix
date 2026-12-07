{
  nix-ssh-config,
  config,
  ...
}:
let
  theme = import ../common/theme.nix;
in
{
  imports = [
    ../common/home-base.nix
    ./programs/shells.nix
    nix-ssh-config.homeManagerModules.ssh
    ../common/programs/zellij.nix
    ../common/programs/yazi.nix
    ../common/programs/zed.nix
  ];

  home = {
    # macOS-specific session variables
    sessionVariables = {
      # Dark mode preference — respected by many apps and browsers
      GTK_THEME = "${theme.gtkThemeName}:dark";

      # Cursor theme
      XCURSOR_THEME = theme.cursorTheme;
      XCURSOR_SIZE = toString theme.cursorSize;

      # gcloud quota-billing project for the work account. Migrated from the
      # retired legacy/.zshrc.modular (2026-12-07) so the export is not lost.
      GOOGLE_CLOUD_QUOTA_PROJECT = "helpcenter-rrps-iac";
    };

    # iTerm2 profile. Dynamic profiles are read-only inputs (iTerm2 only writes
    # a profile file that carries "Rewritable": true), so a store symlink is
    # safe here. Migrated from legacy/Iterm2-Lars-Default-Profile v1.3.json
    # (2026-12-07); the Guid is preserved so the profile stays one entry across
    # restores.
    file."Library/Application Support/iTerm2/DynamicProfiles/lars-default.json".source =
      ./assets/iterm2/lars-default-profile.json;
  };

  # XDG configuration (macOS with limited support)
  xdg = {
    enable = true;
    userDirs = {
      enable = true;
      createDirectories = true;
      extraConfig = {
        PROJECTS = "${config.home.homeDirectory}/projects";
      };
      setSessionVariables = false;
    };
  };
}
