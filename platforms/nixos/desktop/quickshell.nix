{
  config,
  lib,
  pkgs,
  osConfig,
  dankMaterialShell,
  dmsPaste,
  quotaboard,
  offlineBanner,
  ...
}:
let
  cfg = config.programs.systemnix-quickshell;
  theme = import ../../common/theme.nix;
  inherit (import ../../../lib/default.nix lib) ports;

  # Plugin pills the bar shows, in display order, between the battery and the
  # control center button.
  barPluginWidgets = [
    "systemnix-camera"
    "quotaboard"
  ];
  # Registered DMS plugins; the bar layout below looks its plugin entries up
  # here so a renamed or retired plugin fails eval instead of leaving a silent
  # hole in the bar.
  registeredPlugins = config.programs.dank-material-shell.plugins;
in
{
  imports = [
    dankMaterialShell.homeModules.niri
    dankMaterialShell.homeModules.dank-material-shell
    # PasteBot-parity paste workflow (snippets launcher plugin +
    # clipboard-parity settings) — github:LarsArtmann/dms-paste,
    # extracted from this tree 2026-10-16.
    dmsPaste.homeModules.dms-paste
    # quotaboard — AI coding-plan quota dashboard (github:LarsArtmann/
    # quotaboard, Forgejo-primary): user service (services.quotaboard) +
    # DMS bar widget via programs.dank-material-shell. The module only
    # ASSIGNS into DMS options — this file imports DMS's HM module above.
    # The inner module DIRECTLY, not upstream's homeModules.quotaboard:
    # that wrapper is module.nix plus one line assigning
    # services.quotaboard.package through the deprecated pkgs.system alias,
    # and the module system evaluates EVERY definition of a package option
    # (even the mkForce-losing one) — so the wrapper made every evo-x2 eval
    # that renders this user unit emit the "'system' has been renamed"
    # warning. Our mkForce package below replaces the wrapper's line.
    (quotaboard + "/module.nix")
  ];

  options.programs.systemnix-quickshell = {
    enable = lib.mkEnableOption "Quickshell desktop shell via DankMaterialShell (replaces Waybar, Dunst, Wlogout, polkit_gnome)";

    package = lib.mkOption {
      type = lib.types.package;
      # QML polish legs live HERE (no longer via dms-paste's lib.patchDms)
      # since 2026-10-28: DMS 2.x moved clipboard geometry onto Theme
      # density expressions (`maximumLineCount: entryType === "long_text" ?
      # 3 + Math.min(0, Theme.densityLevel) : 1`, `itemHeight:
      # Theme.listItemTwoLineHeight + Theme.densityStepM`), so patchDms's
      # literal-string seds stopped matching and its own grep guards killed
      # installPhase with NO log line (the 2026-10-23 silent-installPhase
      # class, re-hit 2026-10-28). Every leg below is a property-name
      # rewrite followed by its own POSITIVE guard, so upstream drift fails
      # loudly instead of silently skipping; perl is no longer needed.
      # LIFT: once github:LarsArtmann/dms-paste tracks DMS 2.x, drop these
      # bodies and call lib.patchDms again (pastebot-parity-audit.nix keeps
      # the settings contract either way — it never inspected these files).
      default =
        dankMaterialShell.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs
          (prev: {
            postInstall = (prev.postInstall or "") + ''
              # ── Clipboard modal (PasteBot parity) ───────────────────────
              # 1) no per-row type caption for plain "text" entries (Image /
              #    Long Text captions stay — they carry information)
              # 2) two preview lines instead of one (fits row height 68:
              #    label 18 + 2x21 text + spacing = 64 <= 68)
              # 3) wider/taller modal 650x550 -> 880x620, denser rows -> 68
              clipDir="$out/share/quickshell/dms/Modals/Clipboard"
              test -f "$clipDir/ClipboardEntry.qml"
              test -f "$clipDir/ClipboardConstants.qml"
              chmod -R u+w "$clipDir"
              entryQml="$clipDir/ClipboardEntry.qml"
              # Anchor on the caption's UNIQUE font line: the row's type
              # caption is the only StyledText with fontSizeSmall, whereas
              # `color: root.colorForRole(Theme.primary)` also styles the
              # pinned-indicator DIcon — an earlier color-anchored sed hid
              # the pin marker on text entries too (caught 2026-10-28 by
              # diffing the patched QML against upstream).
              sed -i \
                -e 's|^\( *font\.pixelSize: Theme\.fontSizeSmall\)$|\1\n                visible: entryType !== "text"|' \
                "$entryQml"
              grep -q 'visible: entryType !== "text"' "$entryQml"
              sed -i -e 's|^\( *maximumLineCount: \).*$|\12|' "$entryQml"
              grep -q '^ *maximumLineCount: 2$' "$entryQml"
              constQml="$clipDir/ClipboardConstants.qml"
              sed -i \
                -e 's|^\( *readonly property int modalWidth: \).*$|\1880|' \
                -e 's|^\( *readonly property int modalHeight: \).*$|\1620|' \
                -e 's|^\( *readonly property [a-z]* itemHeight: \).*$|\168|' \
                "$constQml"
              grep -q 'modalWidth: 880' "$constQml"
              grep -q 'modalHeight: 620' "$constQml"
              grep -q 'itemHeight: 68' "$constQml"

              # ── Weather "pop" ───────────────────────────────────────────
              # The bar weather widget inherits widgetIconColor/
              # widgetTextColor, which resolve to the muted surfaceText gray
              # in dark mode — hard to read. Recolor icon + temperature to
              # the theme's primary accent, scoped to Weather.qml only. Drop
              # when upstream ships a per-widget accent option (none exists
              # in the stable SettingsSpec as of 2026-09-30).
              #
              # Glob + LOOP, not `head -1`: DMS 2.x ships BOTH the legacy
              # Modules/DankBar and the live Modules/DBar trees, and only the
              # live one still uses the widget*Color tokens — the 2026-10-28
              # failure was `ls | head -1` picking DankBar, whose Weather.qml
              # has no such color, so the sed no-opped and the single-file
              # grep guard aborted installPhase (float-proof-20261028-214409).
              weatherPatched=0
              for weatherQml in "$out/share/quickshell/dms"/Modules/*/Widgets/Weather.qml; do
                [ -f "$weatherQml" ] || continue
                chmod u+w "$weatherQml"
                sed -i \
                  -e 's/color: Theme\.widgetIconColor/color: Theme.primary/g' \
                  -e 's/color: Theme\.widgetTextColor/color: Theme.primary/g' \
                  "$weatherQml"
                if grep -q 'color: Theme\.primary' "$weatherQml"; then
                  weatherPatched=$((weatherPatched + 1))
                fi
              done
              # At least one Weather widget must end up recolored — a module
              # rename or a dropped widget still fails loudly here.
              test "$weatherPatched" -gt 0
            '';
          });
      description = "The DankMaterialShell package";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion =
          (osConfig ? services.dms-lock-pam)
          && osConfig.services.dms-lock-pam.enable
          && (osConfig.security.pam.services ? dankshell)
          && (osConfig.security.pam.services ? dankshell-u2f);
        message = "programs.systemnix-quickshell: services.dms-lock-pam must stay enabled; the DMS lock screen expects the NixOS-declared /etc/pam.d/dankshell and /etc/pam.d/dankshell-u2f services (modules/nixos/desktop/dms-lock-pam.nix)";
      }
    ];

    # PasteBot-parity paste workflow: registers the paste-snippets launcher
    # plugin (":s" trigger) and mkDefaults the clipboard-parity settings
    # (enterToPaste/clickToPaste/maxHistory 100000/visibleEntryActions=["pin"])
    # from the dms-paste input. Pinned by pastebot-parity-audit.nix.
    programs.dms-paste.enable = true;

    # Nix-managed snippets: every .txt in ./snippets/ becomes a read-only
    # store symlink in the snippets dir (listed by the ":s" picker next to
    # the ones saved at runtime). No secrets in here: store paths are
    # world-readable. Runtime-saved snippets stay unmanaged.
    home.file =
      lib.mapAttrs'
        (
          name: _:
          lib.nameValuePair ".local/share/snippets/${name}" {
            source = ./snippets/${name};
          }
        )
        (
          lib.filterAttrs (name: type: type == "regular" && lib.hasSuffix ".txt" name) (
            builtins.readDir ./snippets
          )
        );

    # quotaboard — AI coding-plan quota dashboard (github:LarsArtmann/
    # quotaboard): user service on the registry port + DMS bar widget.
    # environmentFile re-renders the EXISTING subscription keys (crush.yaml
    # zai_api_key + crush-daily.yaml synthetic_api_key — see the
    # quotaboard-env template in modules/nixos/services/sops.nix); no
    # provider-specific secret was ever needed. Interpolated through
    # osConfig so the rendered path follows the real sops-nix default
    # instead of a hardcoded literal (textfile-tmp audit).
    services.quotaboard = {
      enable = true;
      port = ports.quotaboard;
      dmsPlugin.placeInBar = true;
      environmentFile = osConfig.sops.templates."quotaboard-env".path;
      # The 2026-11-06 vendorHash mkForce shim is DROPPED per its own
      # "drop when upstream bakes it" clause: upstream re-pinned
      # nix/vendorHash.nix (av8Nq83C, green toplevel proof at 579af78 on
      # 2026-11-07). The shim's stale ajV4Osr8 pin was the real cause of the
      # 2026-11-06 float rollback (misattributed to upstream vendoring).
      # services.quotaboard.package comes from the home module itself, which
      # closes over the flake input and ships the ldflags-stamped package.
      #
      # SHIM RE-ADDED 2026-12-07: upstream's nix/vendorHash.nix regressed to
      # lib.fakeHash (the 2026-11-19 recurrence) on the 2026-12-06/07 lock
      # wave, so the input's package cannot build as-is. got hash is
      # first-hand from the keep-going toplevel enumeration
      # (~/.cache/lc-deploy/build3.log). Drop when upstream bakes it again.
      #
      # RE-STALE at upstream df77c76 (locked 2026-12-11): the literal moved
      # on 2026-12-12 by scripts/fod-hash-diff.sh --apply from the keep-going
      # toplevel enumeration of commit 90975a0b7
      # (~/.cache/home-assistant/toplevel-build-wt3.log).
      package = lib.mkForce (
        quotaboard.packages.${pkgs.stdenv.hostPlatform.system}.quotaboard.overrideAttrs {
          vendorHash = "sha256-Xj/t1ud0kvHpyhL/0JOMGWEbxsJRIkzpqO0qEpnkgsU=";
        }
      );
    };

    # ALWAYS-ON, not session-scoped (2026-11-25): the upstream home module
    # binds the user unit to the graphical session (PartOf/After/WantedBy =
    # graphical-session.target). That is right for a bar-widget-only loopback
    # tool and wrong once the LAN vHost fronts it
    # (modules/nixos/services/quotaboard.nix; Gatus pages on it, PapDashboard
    # links it): the server must run at the SDDM greeter, in SSH-only periods
    # and after a crash reboot before login. Linger on the primary user starts the user manager at
    # boot, so default.target pulls the unit up with the box; the sops env
    # template is rendered in the initrd stage, before the user manager
    # starts. ONLY these three lifecycle keys are overridden — the unit body
    # (ExecStart, Type=notify, StateDirectory, hardening) stays the single
    # upstream definition. Runbook: docs/services/quotaboard.md.
    systemd.user.services.quotaboard = {
      Unit.PartOf = lib.mkForce [ ];
      Unit.After = lib.mkForce [ ];
      Install.WantedBy = lib.mkForce [ "default.target" ];
    };

    programs.dank-material-shell = {
      enable = true;
      systemd.enable = true;
      inherit (cfg) package;

      enableSystemMonitoring = true;
      enableDynamicTheming = false;
      enableAudioWavelength = true;
      enableCalendarEvents = false;

      settings = {
        fontFamily = theme.font.name;
        monoFontFamily = theme.font.mono;
        cornerRadius = 12;
        inherit (theme) iconTheme;

        showDock = true;
        dockAutoHide = true;
        dockSmartAutoHide = true;
        dockIconSize = 48;
        dockPosition = 2;
        dockTransparency = 0.92;

        lockScreenShowPowerActions = true;
        lockScreenShowSystemIcons = true;
        lockScreenShowTime = true;
        lockScreenShowDate = true;
        lockScreenShowMediaPlayer = true;
        lockScreenShowPasswordField = true;

        # Lock-screen authentication: NixOS owns the PAM policy. The services
        # are declared in modules/nixos/desktop/dms-lock-pam.nix and rendered
        # to /etc/pam.d/dankshell{,-u2f}; DMS's Auto source picks the
        # installed dankshell service over its user-state resolve-lock copy.
        # Factors stay off: evo-x2 has no fingerprint reader, and U2F waits
        # for an enrolled key (pamu2fcfg -> ~/.config/Yubico/u2f_keys).
        lockPamPath = "";
        lockPamExternallyManaged = false;
        lockPamInlineFprint = false;
        lockPamInlineU2f = false;
        lockU2fPamPath = "";
        enableFprint = false;
        enableU2f = false;
        u2fMode = "or";

        notificationOverlayEnabled = true;
        notificationPopupShadowEnabled = true;
        notificationPopupPrivacyMode = false;
        # Monitor-aware: popups only on the focused monitor, not both screens
        notificationFocusedMonitor = true;
        notificationShowTimeoutBar = true;
        notificationHistoryMaxAgeDays = 30;
        notificationHistoryMaxCount = 200;

        showSeconds = true;
        padHours12Hour = true;
        clockDateFormat = "ddd MMM d";

        useAutoLocation = true;

        osdAlwaysShowValue = true;
        fontScale = 1.5;

        showWorkspaceIndex = true;
        # Hide empty workspaces in the bar pill strip: named workspaces
        # always exist in niri (no hide-when-empty), so the compositor
        # still routes to them; the bar just stops showing unused slots.
        showOccupiedWorkspacesOnly = true;

        showWorkspaceApps = true;
        maxWorkspaceIcons = 5;

        # The bar layout of this host. It outranks the quotaboard home module's
        # mkDefault layout (which lists built-ins plus its own widget only), so
        # this is the one place that decides which plugin pills the bar shows:
        # an installed and enabled plugin is on the bar only when listed here.
        barConfigs = [
          {
            id = "default";
            name = "Main Bar";
            enabled = true;
            position = 0;
            screenPreferences = [ "all" ];
            showOnLastDisplay = true;
            leftWidgets = [
              "launcherButton"
              "workspaceSwitcher"
              "focusedWindow"
            ];
            centerWidgets = [
              "music"
              "clock"
              "weather"
            ];
            rightWidgets = [
              "systemTray"
              "clipboard"
              "cpuUsage"
              "memUsage"
              "notificationButton"
              "battery"
            ]
            ++ map (
              name:
              if registeredPlugins ? ${name} then name else throw "DMS bar: '${name}' is not a registered plugin"
            ) barPluginWidgets
            ++ [
              "controlCenterButton"
            ];
          }
        ];
      };

      # SystemNix DMS plugins — declaratively installed via DMS's plugin system.
      # Each plugin's src points to its directory in pkgs/dms-plugins/.
      # Port values are templated from lib/ports.nix — never hardcoded.
      # systemnix-ollama widget REMOVED 2026-10-12 with the ollama service
      # (owner directive; plugin source deleted from pkgs/dms-plugins/).
      plugins = {
        systemnix-dns-stats = {
          src = ../../../pkgs/dms-plugins/systemnix-dns-stats;
          settings = {
            statsUrl = "http://127.0.0.1:${toString ports.dns-blocker-stats}/stats";
            # Bearer token retired 2026-08-21 (OIDC SSO is the only dashboard
            # credential now). The widget shows its empty state until Pocket ID
            # grows machine credentials; re-add tokenPath when they exist.
          };
        };
        systemnix-gpu-monitor = {
          src = ../../../pkgs/dms-plugins/systemnix-gpu-monitor;
          settings.cardPath = "/sys/class/drm/card0/device";
        };
        systemnix-task-radar = {
          src = ../../../pkgs/dms-plugins/systemnix-task-radar;
          settings.apiUrl = "http://127.0.0.1:${toString ports.taskchampion}";
        };
        systemnix-service-health = {
          src = ../../../pkgs/dms-plugins/systemnix-service-health;
          settings.gatusUrl = "http://127.0.0.1:${toString ports.gatus}/api/v1/endpoints/statuses";
        };
        systemnix-btrfs = {
          src = ../../../pkgs/dms-plugins/systemnix-btrfs;
          settings = {
            timerName = "btrbk.timer";
            diskMount = "/";
          };
        };
        systemnix-camera = {
          src = ../../../pkgs/dms-plugins/systemnix-camera;
          settings.daemonUrl = "http://127.0.0.1:${toString ports.emeet-pixyd}";
        };
        systemnix-servers = {
          src = ../../../pkgs/dms-plugins/systemnix-servers;
          settings.diskMount = "/";
        };
        systemnix-crm = {
          src = ../../../pkgs/dms-plugins/systemnix-crm;
          # T42 (2026-10-08): Kith CRM loopback healthz — unauthenticated
          # by design (crm main.go), so the status pill measures the server
          # without auth/TLS noise; the vHost chain is gatus's job.
          settings.crmUrl = "http://127.0.0.1:${toString ports.crm}/healthz";
        };
        systemnix-dual-wan = {
          src = ../../../pkgs/dms-plugins/systemnix-dual-wan;
          settings = { };
        };
        systemnix-banner = {
          src = ../../../pkgs/dms-plugins/systemnix-banner;
          # The bar-level offline-banner consumer runs the UPSTREAM script
          # straight from the flake input (single-sourced logic — stale
          # tell, degraded legs, offline age; the waybar.nix surface is
          # retired, DMS is the bar, so this plugin is the live wiring of
          # the consumer the upstream repo ships for bars).
          settings = {
            consumerPath = "${offlineBanner}/contrib/offline-banner-waybar";
            maxAge = "15";
          };
        };
        systemnix-npu = {
          src = ../../../pkgs/dms-plugins/systemnix-npu;
          settings.devfreqPath = "/sys/class/devfreq";
        };
        systemnix-sops = {
          src = ../../../pkgs/dms-plugins/systemnix-sops;
          settings = {
            secretsDir = "/run/secrets";
            # S-0006: the old sopsFile="/run/secrets/sops-nix-age-key" was a
            # GHOST — that path never exists under age.sshKeyPaths mode
            # (sops-nix converts the SSH host key at activation, renders no
            # key file), so the widget's key check could never pass. The
            # farm mount point is the real liveness signal; the count rides
            # the primary user's "keys" group membership (configuration.nix).
            farmDir = "/run/secrets.d";
          };
        };
        # Snippets launcher (paste-snippets, github:LarsArtmann/dms-paste):
        # registered by the dms-paste home module via programs.dms-paste —
        # not listed here anymore.
        # Community plugins — launcher-type plugins integrated into DMS spotlight
        dms-emoji-launcher = {
          src = pkgs.fetchFromGitHub {
            owner = "devnullvoid";
            repo = "dms-emoji-launcher";
            rev = "1c0a7d337a52b48f9499060076703a35e8dd4f4f";
            hash = "sha256-NQ14YenDiNK2VqXQ3z7jAkatbSRtYJHhOhvv7AJlUD8=";
          };
          settings = { };
        };
        dms-calculator = {
          src = pkgs.fetchFromGitHub {
            owner = "rochacbruno";
            repo = "DankCalculator";
            rev = "1db5865419a40a33171a475855a59e0b8bf7187f";
            hash = "sha256-j8C62+sevr6b+akzVSAqUVysIhb6Vbr8jnWcTXeOtE8=";
          };
          settings.calcEngine = "js";
        };
      };
    };

    # DMS handles its own systemd service via the upstream HM module.
    # The upstream module binds to config.wayland.systemd.target which
    # niri-flake sets to niri.service — so the shell starts with niri.
    systemd.user.services.dms = {
      Service = {
        Environment = [
          # matugen package is removed (enableDynamicTheming = false), but DMS still
          # probes `which matugen` and logs warnings. This env var makes DMS skip the
          # probe entirely (Theme.qml:143). Catppuccin Mocha is our global theme.
          "DMS_DISABLE_MATUGEN=1"
          # DMS registers no polkit agent since 2026-12-16; polkit-gnome
          # (home-manager, services.polkit-gnome in users/home.nix) does, and
          # its unit is the one /etc/systemnix/polkit-agent-unit names for
          # the probes. How that came about, corrected 2026-12-17: the swap
          # was made on a wrong premise. The battery's "slot UNOWNED" verdict
          # looked for an owner of the session-bus name
          # org.freedesktop.PolicyKit1.AuthenticationAgent, which no
          # libpolkit-agent agent ever takes (the listener object lives on the
          # agent's system-bus connection), so that verdict had never passed;
          # DMS's own agent registered all along (no "failed to register
          # listener" line in four days of journal). polkit-gnome is
          # registered too (a pkcheck waits on it; the same request for an
          # agent-less session answers "no agent is available" at once).
          # Whether DMS's themed prompt or polkit-gnome's GTK dialog serves
          # this desktop is the owner's choice: removing this line and
          # services.polkit-gnome in users/home.nix, then naming dms.service
          # and the signature "failed to register listener" in the contract
          # file, returns to DMS.
          "DMS_DISABLE_POLKIT=1"
        ];
        # Defense-in-depth: DMS is now the launcher, clipboard, and all modals.
        # Prevent a repeat of the 2026-06-30 rofi OOM (7 GB leak → compositor killed).
        # 4G is generous for a Qt/QML shell but stops runaway leaks before global OOM.
        MemoryMax = "4G";
        MemoryLow = lib.mkIf ((osConfig.systemnix.desktopReclaimFloor or "0") != "0") "1G";
        # 2026-12-20 incident: during the memory-floor storm systemd-oomd
        # killed niri.service (53 processes) and dms.service repeatedly
        # because it selects by per-cgroup PSI, never the hog in another
        # cgroup. The desktop shell must not be the victim.
        ManagedOOMPreference = "omit";
        # Restart hardening: upstream Quickshell has an unfixed ScriptModel UAF crash
        # (issue #863) triggered by rapid Wayland toplevel churn (polkit dialogs,
        # window open/close storms). DMS WILL crash occasionally — the goal is fast
        # recovery without hammering the system. Backoff prevents the 288-restart
        # storm observed on 2026-07-11.
        Restart = lib.mkForce "always";
        RestartSec = 2;
      };
      Unit = {
        # High burst count: DMS crashes are transient (model churn). Allow many
        # restarts within 5 minutes before giving up — losing the shell is worse
        # than a few quick restarts. Clear with: systemctl --user reset-failed dms
        StartLimitIntervalSec = 300;
        StartLimitBurst = 30;
      };
    };
  };
}
