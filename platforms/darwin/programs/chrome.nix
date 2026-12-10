# macOS Chrome/Chromium policy configuration for extension management
# This configures system-wide Chrome policies via nix-darwin
{
  pkgs,
  lib,
  ...
}:
let
  inherit (import ../../common/browser-extensions.nix) ytShortsBlocker keePassXcBrowserSettings;
  inherit (import ../../../lib/default.nix lib) extensionIds;
  chromeWebStoreUpdateUrl = ytShortsBlocker.updateUrl;

  # Helium's KeePassXC-Browser passkey policy for the Mac (owner ruling O5 =
  # yes, 2026-12-08). macOS has NO policy directory: chrome::DIR_POLICY_FILES
  # exists for POSIX non-Mac only (chrome/common/chrome_paths.cc, tag
  # 158.0.8127.107), so the JSON files the helper below copies into
  # /Library/Application Support are read by no Chromium on a Mac. Policies
  # come from CFPreferences (policy_loader_mac.mm): an extension's policies
  # live in the application's own domain plus ".extensions.<extension id>",
  # the keys ARE the policies (no "policy" wrapper), and only FORCED values
  # (managed preferences) reach chrome.storage.managed
  # (PolicyValueStore::SetCurrentPolicy keeps POLICY_LEVEL_MANDATORY only), so
  # a plist in ~/Library/Preferences would be inert. The policy is staged
  # here as a plist and chrome-apply-policies installs it as a managed
  # preference of the invoking user.
  #
  # The application id is Chromium's BaseBundleID() for non-Google branding
  # (base/apple/foundation_util.mm); Helium's tree shows no override, but this
  # is the one fact no eval can prove. Confirm it once on the Mac after the
  # helper ran: chrome://policy lists the KeePassXC-Browser settings policy as
  # mandatory and from the platform, and `defaults read "<domain>"` prints it.
  heliumPolicyBundleId = "org.chromium.Chromium";
  keepassxcPolicyDomain = "${heliumPolicyBundleId}.extensions.${extensionIds.keePassXcBrowser}";
  # Written by hand on purpose: the one string value carries no XML special
  # characters, and the guard check reads this text back at eval time.
  keepassxcPolicyPlist = ''
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
      <key>settings</key>
      <string>${builtins.toJSON keePassXcBrowserSettings}</string>
    </dict>
    </plist>
  '';
in
{
  # Note: nix-darwin has limited Chrome policy support compared to NixOS
  # For full enterprise policy management on macOS, you typically need:
  # 1. A Mobile Device Management (MDM) solution
  # 2. Manual profile installation
  # 3. Or use a Chromium-based browser with Home Manager instead

  # Alternative approach: Create a Chrome policy file
  # This requires Chrome to be launched with specific flags or via managed preferences

  # Create a helper script to install Chrome policies (manual approach)
  environment.etc."chrome/policies/managed/extensions.json".text = builtins.toJSON {
    ExtensionSettings = {
      # Default: allow all extensions (change to "blocked" for more restrictive)
      "*" = {
        installation_mode = "allowed";
      };
      # Force install YouTube Shorts Blocker
      "${ytShortsBlocker.id}" = {
        installation_mode = "force_installed";
        update_url = chromeWebStoreUpdateUrl;
        toolbar_pin = "force_pinned";
      };
    };
    # Security policies
    BrowserSignin = 0;
    SyncDisabled = true;
    PasswordManagerEnabled = false;
    SafeBrowsingEnabled = true;
    HttpsOnlyMode = "force_enabled";
    # Keep Manifest V2 extensions working
    ExtensionManifestV2Availability = 2;
  };

  # Staged source of Helium's KeePassXC-Browser passkey policy; the helper
  # below installs it where macOS reads managed preferences from.
  environment.etc."chromium-managed-preferences/${keepassxcPolicyDomain}.plist".text =
    keepassxcPolicyPlist;

  # Create a script to help users manually apply the policy
  environment.systemPackages = [
    (pkgs.writeScriptBin "chrome-apply-policies" ''
      #!${pkgs.bash}/bin/bash
      set -euo pipefail

      CHROME_POLICY_DIR="/Library/Application Support/Google/Chrome"
      MANAGED_DIR="$CHROME_POLICY_DIR/policies/managed"
      KEEPASSXC_POLICY_DOMAIN="${keepassxcPolicyDomain}"
      MANAGED_PREFS_DIR="/Library/Managed Preferences"

      echo "Applying Chrome policies for extension management..."

      if [[ $EUID -ne 0 ]]; then
        echo "Error: This script must be run as root (use sudo)"
        exit 1
      fi

      mkdir -p "$MANAGED_DIR"
      cp /etc/chrome/policies/managed/extensions.json "$MANAGED_DIR/extensions.json"

      echo "✓ Chrome policies applied successfully"
      echo "  Policy file: $MANAGED_DIR/extensions.json"

      # Helium's KeePassXC-Browser passkey policy, as a managed preference of
      # the user who ran sudo. Managed preferences are the only plist location
      # macOS reports as forced, and only forced values are mandatory policies.
      TARGET_USER="''${SUDO_USER:-$(stat -f %Su /dev/console)}"
      if [[ -z "$TARGET_USER" || "$TARGET_USER" == "root" ]]; then
        echo "Error: could not determine the desktop user; run with: sudo chrome-apply-policies"
        exit 1
      fi
      mkdir -p "$MANAGED_PREFS_DIR/$TARGET_USER"
      cp "/etc/chromium-managed-preferences/$KEEPASSXC_POLICY_DOMAIN.plist" \
        "$MANAGED_PREFS_DIR/$TARGET_USER/$KEEPASSXC_POLICY_DOMAIN.plist"
      chown root:wheel "$MANAGED_PREFS_DIR/$TARGET_USER/$KEEPASSXC_POLICY_DOMAIN.plist"
      chmod 644 "$MANAGED_PREFS_DIR/$TARGET_USER/$KEEPASSXC_POLICY_DOMAIN.plist"
      echo "✓ KeePassXC-Browser passkey policy installed as a managed preference"
      echo "  $MANAGED_PREFS_DIR/$TARGET_USER/$KEEPASSXC_POLICY_DOMAIN.plist"
      echo "  Verify in Helium: chrome://policy lists KeePassXC-Browser settings"
      echo "  as mandatory (platform). If it does not, the application id differs;"
      echo "  tell the SystemNix session instead of editing the plist."

      echo ""
      echo "Note: You need to restart Chrome for changes to take effect."
      echo "      If extensions don't appear, check chrome://policy in your browser."
    '')
  ];

  # Documentation for manual setup
  # Users can also manually copy the policy file if they prefer
}
