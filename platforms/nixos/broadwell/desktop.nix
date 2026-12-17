# Desktop of the Latitude E5450 laptop (broadwell, x86_64, 8 GB RAM): labwc
# and Helium.
#
# This is the Raspberry Pi 3's desktop (platforms/nixos/rpi3/desktop.nix)
# re-sized for 8 GB: same compositor, browser, terminal and session wiring,
# memory caps an order of magnitude higher. Scope: one user, a Wayland
# compositor started by greetd autologin, a terminal, audio, portals and a
# memory-capped Helium. Deliberately absent: DankMaterialShell, Quickshell,
# steam and every AI tool (a light desk laptop, not a workstation). The
# core module (default.nix) owns the accounts. evo-x2's desktop monolith
# (platforms/nixos/system/configuration.nix) is never imported; the pieces
# reused here are copied on purpose and kept small.
#
# The one window the desktop opens by itself (owner, 2026-12-17): btop as
# root, in a ghostty that starts fullscreen, at a 500 ms update rate. It is
# evo-x2's monitoring terminal (platforms/nixos/desktop/niri-wrapped.nix
# spawns `ghostty --title=btop -e btop`) with the two things this box can do
# and evo-x2 cannot: `sudo` asks for no password here (default.nix), and a
# window opened later comes to the front of a fullscreen one in labwc 0.20
# (a new view is raised to the top of the workspace's tree and focused), so
# btop is behind whatever is open and back when it closes.
{
  config,
  lib,
  pkgs,
  helium,
  options,
  ...
}:
let
  primaryUser = config.users.primaryUser;
  # Pinned, not allocated: the session slice below is named after it.
  uid = 1000;
  system = pkgs.stdenv.hostPlatform.system;

  # Passed in as a module argument by systems/broadwell-modules.nix.
  heliumBrowser =
    helium.packages.${system}.default
      or (throw "the helium flake has no browser for ${system}: the broadwell desktop needs packages.${system}.default");

  # The default waits fit this CPU.
  heliumOpen = pkgs.callPackage ../../../pkgs/helium-open.nix { };

  inherit (pkgs) labwc;

  profileBin = "${config.home-manager.users.${primaryUser}.home.profileDirectory}/bin";

  # greetd re-runs this whenever the session ends. The sleep keeps a compositor
  # that dies at startup from turning into a tight CPU loop. The directory of
  # the setuid wrappers leads the PATH, as in every login NixOS gives: without
  # it `sudo` in a terminal of this session finds the store binary, which is
  # not setuid and refuses (read on the laptop, 2026-12-17).
  session = pkgs.writeShellScript "labwc-autologin" ''
    export PATH="${
      lib.concatStringsSep ":" [
        config.security.wrapperDir
        profileBin
        "/run/current-system/sw/bin"
        (lib.makeBinPath [
          labwc
          pkgs.systemd
          pkgs.dbus
          pkgs.procps
          pkgs.coreutils
        ])
      ]
    }"
    export XDG_CURRENT_DESKTOP=labwc XDG_SESSION_DESKTOP=labwc XDG_SESSION_TYPE=wayland
    exec 2> >(tee /dev/stderr | systemd-cat --identifier=labwc-session)
    status=0
    ${lib.getExe labwc} || status=$?
    echo "labwc session ended with status $status, restarting in 30s" >&2
    sleep 30
    exit $status
  '';

  # --ozone-platform-hint=auto has to stay: pkgs/helium-open.nix tells the
  # live browser by exactly that argument.
  heliumFlags = [
    "--ozone-platform-hint=auto"
    "--password-store=basic"
    "--restore-last-session"
    "--disable-session-crashed-bubble"
    "--no-first-run"
    "--no-default-browser-check"
  ];

  # Everything the session starts must stay inside this slice: past its
  # MemoryMax the kernel kills a session process (Helium carries the highest
  # OOM score) instead of pushing the rest of the system out to swap.
  sessionSlice = "user-${toString uid}";

  labwcRc = ''
    <?xml version="1.0"?>
    <labwc_config>
      <core>
        <decoration>server</decoration>
        <gap>0</gap>
        <adaptiveSync>no</adaptiveSync>
        <allowTearing>no</allowTearing>
        <xwaylandPersistence>no</xwaylandPersistence>
      </core>
      <theme>
        <name>edge</name>
        <cornerRadius>0</cornerRadius>
        <dropShadows>no</dropShadows>
        <font place="ActiveWindow">
          <name>DejaVu Sans</name>
          <size>10</size>
        </font>
      </theme>
      <windowRules>
        <windowRule identifier="helium" serverDecoration="yes">
          <action name="Maximize" />
        </windowRule>
      </windowRules>
      <menu>
        <showIcons>no</showIcons>
      </menu>
      <keyboard>
        <default />
        <keybind key="W-Return">
          <action name="Execute" command="foot" />
        </keybind>
        <keybind key="W-b">
          <action name="Execute" command="systemctl --user start helium.service" />
        </keybind>
        <keybind key="XF86Audio_RaiseVolume">
          <action name="Execute" command="pamixer -u -i 5" />
        </keybind>
        <keybind key="XF86Audio_LowerVolume">
          <action name="Execute" command="pamixer -u -d 5" />
        </keybind>
        <keybind key="XF86Audio_Mute">
          <action name="Execute" command="pamixer -t" />
        </keybind>
        <keybind key="XF86MonBrightnessUp">
          <action name="Execute" command="brightnessctl set +5%" />
        </keybind>
        <keybind key="XF86MonBrightnessDown">
          <action name="Execute" command="brightnessctl set 5%-" />
        </keybind>
        <keybind key="XF86PowerOff">
          <action name="Execute" command="systemctl poweroff" />
        </keybind>
        <keybind key="Super_L" onRelease="yes">
          <action name="ShowMenu">
            <menu>root-menu</menu>
          </action>
        </keybind>
      </keyboard>
    </labwc_config>
  '';

  # The btop window, as the options below name it. `btop --update <ms>` is a
  # command line flag, which wins over whatever root's own btop.conf says: the
  # window starts at this rate every time, and a rate changed inside btop
  # lasts until the window is closed.
  btopWindow = config.broadwell.desktop.btopWindow;
  inherit (pkgs) btop ghostty;
  # The setuid wrapper, never the store binary: the latter is not root's
  # ("must be owned by uid 0 and have the setuid bit set", read on the
  # laptop), and the wrapper exists at runtime only.
  sudoWrapped = "${config.security.wrapperDir}/sudo";
  # --fullscreen=true is ghostty's own request at start (the flag takes a
  # value: bare, ghostty opens a configuration error instead); labwc makes
  # the window fullscreen as it maps. -e runs exactly this command, without a
  # shell, and ends the process when the command ends.
  # gtk-single-instance=false: this window is a process of its own, in a
  # cgroup of its own, whatever other ghostty windows are open.
  btopWindowExec = lib.concatStringsSep " " [
    (lib.getExe ghostty)
    "--gtk-single-instance=false"
    "--fullscreen=true"
    "--confirm-close-surface=false"
    "--title=btop"
    "-e"
    sudoWrapped
    (lib.getExe btop)
    "--update"
    (toString btopWindow.updateMs)
  ];
  btopWindowService = lib.removeSuffix ".service" btopWindow.unit;

  labwcMenu = ''
    <?xml version="1.0"?>
    <openbox_menu>
      <menu id="root-menu">
        <item label="Helium">
          <action name="Execute" command="systemctl --user start helium.service" />
        </item>
        <item label="Terminal">
          <action name="Execute" command="foot" />
        </item>
        <separator />
        <item label="Reconfigure">
          <action name="Reconfigure" />
        </item>
        <item label="Log out">
          <action name="Exit" />
        </item>
      </menu>
    </openbox_menu>
  '';

  # labwc runs this at every session start. The btop window is started here
  # and by no target, so a compositor that died and was restarted by greetd
  # gets its window again. reset-failed clears the start limit such a
  # compositor leaves behind (the window cannot start without a display; the
  # unit is unknown on a system from before it, hence the quiet no-op).
  labwcAutostart = pkgs.writeShellScript "labwc-autostart" ''
    systemctl --user import-environment WAYLAND_DISPLAY DISPLAY
    systemctl --user --no-block start labwc-session.target
    systemctl --user reset-failed ${btopWindow.unit} 2>/dev/null || true
    systemctl --user --no-block restart ${btopWindow.unit}
  '';

  labwcShutdown = pkgs.writeShellScript "labwc-shutdown" ''
    systemctl --user stop graphical-session.target
  '';
in
{
  options.broadwell.desktop.btopWindow = {
    unit = lib.mkOption {
      type = lib.types.strMatching "[a-zA-Z0-9@._-]+\\.service";
      readOnly = true;
      default = "btop-window.service";
      description = ''
        The user unit of the btop window (a systemd unit of the primary
        user). scripts/broadwell-verify.sh asks the machine for it.
      '';
    };

    updateMs = lib.mkOption {
      type = lib.types.ints.positive;
      default = 500;
      description = ''
        btop's update rate in milliseconds (owner, 2026-12-17: 500). Passed
        on the command line, so it is the rate of every start.
      '';
    };
  };

  config = lib.mkIf config.broadwell.desktop.enable (
    {
      # Mesa with the Intel driver: nothing else on this host enables graphics.
      hardware.graphics = {
        enable = true;
        # VA-API for Broadwell.
        extraPackages = [ pkgs.intel-media-driver ];
      };

      # greetd without a greeter: it starts the session for the primary user
      # directly, so no greeter process (SDDM, tuigreet) ever holds RAM, and it
      # comes back by itself when the compositor exits.
      services.greetd = {
        enable = true;
        settings.default_session = {
          user = primaryUser;
          command = session;
        };
      };
      # greetd is wanted by graphical.target, which nothing reaches on this host
      # (no display-manager service, default target stays multi-user). The Pi lost
      # its compositor that way (rpi3/desktop.nix), so anchor it lower.
      systemd.services.greetd.wantedBy = [ "multi-user.target" ];

      # labwc ships the user target that ties graphical-session.target to it.
      systemd.packages = [ labwc ];

      systemd.slices.${sessionSlice} = {
        unitConfig.Slice = "user.slice";
        sliceConfig = {
          MemoryHigh = "4G";
          MemoryMax = "6G";
          MemorySwapMax = 0;
        };
      };

      security.polkit.enable = true;

      # The bits and pieces every graphical session needs (xdg-utils, graphics,
      # PipeWire); the entries this box does not want are forced off below.
      services.graphical-desktop.enable = true;

      # The keyring only serves the Secret portal, which nothing uses here.
      services.gnome.gnome-keyring.enable = lib.mkForce false;

      # PipeWire plus WirePlumber (on by default with it). ALSA is kept for the
      # HDMI sink and the Pulse layer stays on: ordinary desktop programs expect
      # it.
      services.pipewire = {
        enable = true;
        alsa.enable = true;
      };
      security.rtkit.enable = true;

      # Speech dispatcher has no user on this box; the display-manager defaults
      # would start it.
      services.speechd.enable = lib.mkForce false;

      programs.dconf.enable = true;

      xdg.portal = {
        enable = true;
        extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
        # labwc's own portal config prefers the wlr backend, which is not
        # installed here; the gtk portal serves every interface this box uses.
        config.labwc.default = [ "gtk" ];
      };

      # brightnessctl sets the backlight through logind, so the logged-in session
      # user needs no udev rule for it.
      environment.systemPackages = [
        pkgs.brightnessctl
        pkgs.pamixer
      ];

      # The Intel 7265 card. No applet under labwc: bluetoothctl only.
      hardware.bluetooth.enable = true;

    }
    # An option that no imported module declares is an eval error even when its
    # value would be empty, so the home is only defined where Home Manager is
    # imported. default.nix asserts that it is whenever the desktop is on.
    #
    # default.nix sets the same key with imports = [ ./home.nix ]; NixOS merges
    # them. home.nix owns home.stateVersion.
    // lib.optionalAttrs (options ? home-manager) {
      home-manager.users.${primaryUser} = {
        home.packages = [
          pkgs.git
          pkgs.grim
          heliumBrowser
          heliumOpen
        ];

        xdg.configFile = {
          "labwc/rc.xml".text = labwcRc;
          "labwc/menu.xml".text = labwcMenu;
          "labwc/autostart".source = labwcAutostart;
          "labwc/shutdown".source = labwcShutdown;
          # The built-in keyboard's layout (platforms/nixos/broadwell/keyboard.nix):
          # labwc reads this file before it builds its keymap. 105 keys: the
          # Latitude's row has the Windows keys.
          "labwc/environment".text = ''
            XKB_DEFAULT_LAYOUT=${config.broadwell.keyboardLayout}
            XKB_DEFAULT_MODEL=pc105
          '';
        };

        # The packaged entry would run a second, uncapped browser; every launch
        # goes through helium.service instead.
        xdg.desktopEntries.helium = {
          name = "Helium";
          genericName = "Web Browser";
          exec = "helium-open %U";
          icon = "helium";
          terminal = false;
          categories = [
            "Network"
            "WebBrowser"
          ];
          mimeType = [
            "text/html"
            "text/xml"
            "application/xhtml+xml"
            "x-scheme-handler/http"
            "x-scheme-handler/https"
          ];
        };

        xdg.mimeApps = {
          enable = true;
          defaultApplications = {
            "text/html" = [ "helium.desktop" ];
            "application/xhtml+xml" = [ "helium.desktop" ];
            "x-scheme-handler/http" = [ "helium.desktop" ];
            "x-scheme-handler/https" = [ "helium.desktop" ];
          };
        };

        systemd.user.services.helium = {
          Unit = {
            Description = "Helium browser";
            After = [ "graphical-session.target" ];
            PartOf = [ "graphical-session.target" ];
            StartLimitBurst = 4;
            StartLimitIntervalSec = 600;
          };
          Service = {
            Type = "simple";
            ExecStart = "${lib.getExe heliumBrowser} ${lib.concatStringsSep " " heliumFlags}";
            Restart = "on-failure";
            RestartSec = 10;
            OOMScoreAdjust = 900;
            MemoryHigh = "2G";
            MemoryMax = "3G";
            MemorySwapMax = 0;
          };
        };

        # No shell setting: foot uses $SHELL, and lars' login shell is fish.
        programs.foot = {
          enable = true;
          settings.main = {
            font = "DejaVu Sans Mono:size=11";
            pad = "6x6";
          };
        };

        # The btop window, the desktop's one window at start (the header of
        # this file). It restarts always: closed with q or ctrl-c, it is back
        # three seconds later; after a crash, right away. Five starts in ten
        # minutes are the limit, so a ghostty that cannot start on this machine
        # gives up and leaves a failed unit instead of spinning. Part of the
        # graphical session: the session's end stops the window. It is in no
        # target: labwc's autostart starts it (above).
        systemd.user.services.${btopWindowService} = {
          Unit = {
            Description = "btop in a fullscreen ghostty";
            PartOf = [ "graphical-session.target" ];
            StartLimitBurst = 5;
            StartLimitIntervalSec = 600;
          };
          Service = {
            Type = "simple";
            ExecStart = btopWindowExec;
            Restart = "always";
            RestartSec = 3;
          };
        };

        # A polkit agent is needed for the graphical session's privileged prompts.
        services.polkit-gnome.enable = true;
      };
    }
  );
}
