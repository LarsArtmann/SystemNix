# Browser policies: Chromium/Helium extensions + Firefox UI/UX policies
#
# Helium reads /etc/chromium/policies/ (compile-time constant — the path is
# determined by GOOGLE_CHROME_BRANDING, which Helium doesn't set). So policies
# written by the NixOS programs.chromium module apply to both Chromium and Helium.
#
# ExtensionSettings supersedes ExtensionInstallForcelist. We use it exclusively
# with an update_url (required for force_installed).
#
# The update_url MUST be Helium's extension proxy, NOT clients2.google.com:
# Helium's spoof-extension-downloader-platform.patch makes the downloader send
# prod=chromecrx, and the Chrome Web Store answers prod=chromecrx update checks
# with <updatecheck status="noupdate"/> — verified live 2026-09-14 (all 20
# policy extensions had NEVER installed; the profile had no Extensions/ dir at
# all). Pending policy installs whose update_url host differs from Helium's
# placeholder host fall through to a RAW fetch (proxy-extension-downloads.patch
# only rewrites the placeholder host), so pointing the policy at the proxy
# directly routes installs through Helium's Omaha-compatible endpoint
# (services.helium.imput.net/ext) — verified serving CRX metadata + sha256.
# See docs/planning/2026-09-14_18-59_helium-extension-pipeline-keepassxc-fix.md
{
  flake.nixosModules.browser-policies =
    {
      config,
      lib,
      ...
    }:
    let
      cfg = config.services.browser-policies;

      # Extension entries that wrap their policies in a "policy" key (the
      # Windows registry shape). Chromium's config-directory policy loader
      # (ConfigDirPolicyLoader::Merge3rdPartyPolicy) reads every entry under
      # "3rdparty".extensions.<id> as a policy itself, so that key is dropped
      # as a bogus policy and the extension never sees the settings.
      wrappedExtensionPolicies =
        let
          thirdParty = cfg.extraChromiumPolicies."3rdparty" or { };
          extensions = if lib.isAttrs thirdParty then thirdParty.extensions or { } else { };
          entries = if lib.isAttrs extensions then extensions else { };
        in
        lib.filterAttrs (_: entry: lib.isAttrs entry && entry ? policy) entries;
    in
    {
      options.services.browser-policies = {
        enable = lib.mkEnableOption "Browser policies (Chromium/Helium extensions, Firefox UI)";

        chromiumExtensions = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                id = lib.mkOption {
                  type = lib.types.strMatching "[a-z]{32}";
                  description = "Chrome Web Store extension ID (32 lowercase letters)";
                  example = "cjpalhdlnbpafiamejdnhcphjbkeiagm";
                };

                name = lib.mkOption {
                  type = lib.types.str;
                  description = "Human-readable name for documentation purposes (not sent to Chromium)";
                  example = "uBlock Origin";
                };

                installationMode = lib.mkOption {
                  type = lib.types.enum [
                    "force_installed"
                    "normal_installed"
                    "allowed"
                  ];
                  default = "force_installed";
                  description = ''
                    force_installed: installed automatically, cannot be removed or disabled.
                    normal_installed: installed automatically, can be disabled but not removed.
                    allowed: user may install manually.
                  '';
                };

                toolbarPin = lib.mkOption {
                  type = lib.types.enum [
                    "force_pinned"
                    "pinned"
                    "unpinned"
                  ];
                  default = "force_pinned";
                  description = "Toolbar pin state for the extension.";
                };
              };
            }
          );
          default = [ ];
          description = "Chromium/Helium extensions to manage via enterprise policy.";
          example = lib.literalExpression ''
            [
              { id = "cjpalhdlnbpafiamejdnhcphjbkeiagm"; name = "uBlock Origin"; }
              { id = "chphlpgkkbolifaimnlloiipkdnihall"; name = "OneTab"; installationMode = "normal_installed"; }
            ]
          '';
        };

        defaultInstallationMode = lib.mkOption {
          type = lib.types.enum [
            "allowed"
            "blocked"
          ];
          default = "allowed";
          description = ''
            Default policy for extensions NOT listed in chromiumExtensions.
            Set to "blocked" for allowlist-only security (prevents installing unlisted extensions).
          '';
        };

        extraChromiumPolicies = lib.mkOption {
          type = lib.types.attrsOf lib.types.anything;
          default = { };
          description = ''
            Extra Chromium/Helium policies merged verbatim into
            programs.chromium.extraOpts (rendered to
            /etc/chromium/policies/managed/). Helium reads the /etc/chromium
            policy path too (see header). Use for 3rdparty extension managed
            storage (e.g. KeePassXC-Browser passkeys) and other policies the
            extension list above does not cover. For extension managed
            storage the entries under "3rdparty".extensions."<id>" ARE the
            policies: declare them directly under the extension id, for example
            "3rdparty".extensions."<id>".settings = { ...; }, with NO "policy"
            wrapper. An entry that carries a "policy" key fails evaluation
            (Chromium's config-directory loader would drop it as a bogus
            policy, which left the KeePassXC-Browser passkey policy inert from
            2026-10-05 to 2026-12-06). A managed policy replaces ALL of the
            extension's local settings, so any customization is declared here.
          '';
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = wrappedExtensionPolicies == { };
            message = ''
              browser-policy-shape: a "policy" wrapper sits under "3rdparty".extensions for: ${toString (lib.attrNames wrappedExtensionPolicies)}
              Chromium's config-directory policy loader (ConfigDirPolicyLoader::Merge3rdPartyPolicy)
              reads every entry under "3rdparty".extensions.<id> as a policy itself, so a "policy"
              key becomes one bogus policy that fails the extension's schema and is silently dropped
              (the KeePassXC-Browser passkey policy was inert from 2026-10-05 to 2026-12-06 this way).
              Fix: move the inner keys up one level, for example
              "3rdparty".extensions."<id>".settings = { ... }; without the "policy" wrapper.'';
          }
        ];

        programs.chromium = {
          enable = true;

          extraOpts = cfg.extraChromiumPolicies // {
            ExtensionSettings = {
              "*" = {
                installation_mode = cfg.defaultInstallationMode;
              };
            }
            // (builtins.listToAttrs (
              map (ext: {
                name = ext.id;
                value = {
                  installation_mode = ext.installationMode;
                  toolbar_pin = ext.toolbarPin;
                  # Helium extension proxy — see header comment. Using
                  # clients2.google.com here silently installs NOTHING.
                  update_url = "https://services.helium.imput.net/ext";
                };
              }) cfg.chromiumExtensions
            ));

            # Chromium 150+ deprecates MV2. Some extensions may be MV2-only.
            # 2 = allow both MV2 and MV3 (matches macOS config).
            ExtensionManifestV2Availability = 2;
          };
        };

        programs.firefox.policies.Preferences = {
          "browser.shell.checkDefaultBrowser" = {
            Value = false;
            Status = "locked";
          };
          "widget.disable-swipe-tracker" = {
            Value = true;
            Status = "locked";
          };
          "browser.gesture.swipe.left" = {
            Value = "";
            Status = "locked";
          };
          "browser.gesture.swipe.right" = {
            Value = "";
            Status = "locked";
          };
          "browser.gesture.swipe.up" = {
            Value = "";
            Status = "locked";
          };
          "browser.gesture.swipe.down" = {
            Value = "";
            Status = "locked";
          };
          "browser.autofocus" = {
            Value = false;
            Status = "locked";
          };
        };
      };
    };
}
