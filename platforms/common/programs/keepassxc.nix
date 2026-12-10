{
  pkgs,
  lib,
  ...
}:
let
  inherit ((import ../../../lib/default.nix lib)) extensionIds;
  keepassxcPkg = pkgs.keepassxc;

  # Native messaging manifest for Helium browser extension.
  # Helium uses net.imput.helium (from imputnet/helium change-chromium-branding.patch).
  #   macOS: ~/Library/Application Support/net.imput.helium/
  #   Linux: $XDG_CONFIG_HOME/net.imput.helium/
  # nixpkgs keepassxc already ships Chromium + Firefox manifests at the standard
  # paths — no symlinkJoin wrapper needed. Helium uses a non-standard config dir.
  heliumManifest = builtins.toJSON {
    name = "org.keepassxc.keepassxc_browser";
    description = "KeePassXC integration with native messaging support";
    path = "${keepassxcPkg}/bin/keepassxc-proxy";
    type = "stdio";
    allowed_origins = [ "chrome-extension://${extensionIds.keePassXcBrowser}/" ];
  };
in
{
  programs.keepassxc = {
    enable = true;
    package = keepassxcPkg;
    settings = {
      Browser = {
        Enabled = true;
        UpdateBinaryPath = false;
        # A passkey request from Helium may raise the unlock prompt (KeePassXC's
        # own default, pinned because the passkey path depends on it).
        UnlockDatabase = true;
      };
      GUI = {
        ApplicationTheme = "dark";
        CompactMode = true;
      };
      # The vault locks with the session (KeePassXC's own default, pinned).
      # KeePassXC's 15-minute idle lock (Security/LockDatabaseIdle) stays on
      # for every host that reads this file: a desktop that starts the vault
      # at login turns it off beside that unit
      # (platforms/nixos/desktop/niri-wrapped.nix), so the MacBook and every
      # other host without the autostart keep the default. That second
      # definition is merged per key by the module system. Nothing here is
      # joined with `//`: written as dotted keys and merged that way on
      # 2026-12-09, the Linux side replaced the whole Security section and the
      # rendered ini lost LockDatabaseScreenLock.
      Security = {
        LockDatabaseScreenLock = true;
      };
    };
  };

  # Helium browser native messaging host (non-standard config path)
  home.file = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    "Library/Application Support/net.imput.helium/NativeMessagingHosts/org.keepassxc.keepassxc_browser.json" =
      {
        text = heliumManifest;
        force = true;
      };
  };

  xdg.configFile = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    "net.imput.helium/NativeMessagingHosts/org.keepassxc.keepassxc_browser.json" = {
      text = heliumManifest;
      force = true;
    };
  };
}
