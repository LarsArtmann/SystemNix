# Stage 1 of a minimal niri desktop on the Raspberry Pi 3 (aarch64, 885 MiB RAM).
#
# Scope: one user, a Wayland compositor started by greetd, a terminal, audio,
# portals and fonts. Deliberately absent: DankMaterialShell, Quickshell,
# Helium, steam and every AI tool (their footprint or their x86-only builds
# do not fit a box whose first job is DNS failover). evo-x2's desktop monolith
# (platforms/nixos/system/configuration.nix) is never imported; the pieces
# reused here are copied on purpose and kept small.
{
  config,
  lib,
  pkgs,
  nix-ssh-config,
  ...
}:
let
  primaryUser = config.users.primaryUser;
  niriPackage = config.programs.niri.package;
  commonAliases = (import ../../common/programs/shell-aliases.nix { }).commonShellAliases;
  # keepassxc is not installed on the Pi, so its shortcut would only error.
  shellAliases = removeAttrs commonAliases [ "kop" ];

  # greetd re-runs this whenever the session ends. The sleep keeps a compositor
  # that dies at startup from turning into a tight CPU loop on a 1 GB box.
  niriLogin = pkgs.writeShellScript "niri-autologin" ''
    export PATH=/run/current-system/sw/bin:${
      lib.makeBinPath [
        niriPackage
        pkgs.dbus
        pkgs.systemd
        pkgs.procps
        pkgs.coreutils
      ]
    }
    exec 2> >(tee /dev/stderr | systemd-cat --identifier=niri-session)
    status=0
    ${lib.getExe' niriPackage "niri-session"} || status=$?
    echo "niri session ended with status $status, restarting in 30s" >&2
    sleep 30
    exit $status
  '';

  niriConfig = ''
    input {
        keyboard {
            xkb { layout "us"; }
        }
    }

    // No mode is forced: niri picks the monitor's preferred one.
    output "HDMI-A-1" {
        scale 1
    }

    spawn-at-startup "foot"

    // VideoCore IV is GLES 2.1 class: every frame it can skip matters.
    animations {
        off
    }

    // Blur is opt-in per window in niri and no window declares it here.
    layout {
        gaps 4
        focus-ring {
            off
        }
        border {
            off
        }
    }

    binds {
        Mod+T hotkey-overlay-title="Open a Terminal: foot" { spawn "foot"; }
        Mod+Shift+E { quit; }
        Mod+Shift+Slash { show-hotkey-overlay; }
    }
  '';
in
{
  # Mesa with the vc4 driver; nothing enables it for this host so far.
  hardware.graphics.enable = true;

  users.users.${primaryUser} = {
    isNormalUser = true;
    description = "Lars";
    # No password hash: login is by SSH key or the greetd autologin below.
    hashedPassword = "!";
    shell = pkgs.bashInteractive;
    extraGroups = [
      "wheel"
      "video"
      "audio"
    ];
    openssh.authorizedKeys.keys = [
      nix-ssh-config.sshKeys.lars
      nix-ssh-config.sshKeys.lars-evo-x2
    ];
  };

  environment.shells = [ pkgs.bashInteractive ];

  # Bash over fish: an interactive fish costs noticeably more RAM per window,
  # which matters with ~285 MiB free. Aliases land in /etc/bashrc only.
  programs.bash.shellAliases = shellAliases;

  # greetd without a greeter: it starts the niri session for the primary user
  # directly, so no greeter process (SDDM, tuigreet) ever holds RAM, and it
  # comes back by itself when the compositor exits.
  services.greetd = {
    enable = true;
    settings.default_session = {
      user = primaryUser;
      command = niriLogin;
    };
  };
  # greetd is wanted by graphical.target, which nothing reaches on this host
  # (no display-manager service, default target stays multi-user), so the
  # compositor never started after the first deploy. Anchor it lower instead.
  systemd.services.greetd.wantedBy = [ "multi-user.target" ];

  programs = {
    niri = {
      enable = true;
      # Nautilus is the gnome portal's file chooser; the gtk portal does that
      # job with far less weight.
      useNautilus = false;
    };
  };

  # The keyring only serves the Secret portal, which nothing uses in stage 1.
  services.gnome.gnome-keyring.enable = lib.mkForce false;

  # PipeWire plus WirePlumber (on by default with it). ALSA is kept for the
  # HDMI sink; the Pulse and JACK compat layers are not: nothing needs them
  # (the display-manager defaults would switch Pulse on).
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = lib.mkForce false;
  };
  security.rtkit.enable = true;

  # Speech dispatcher has no user on this box; the display-manager defaults
  # would start it.
  services.speechd.enable = lib.mkForce false;

  xdg.portal = {
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    # Same ordering fix as evo-x2: the portal backends must not come up before
    # the compositor exists, or live activation races them.
  };
  systemd.user.units."xdg-desktop-portal-gtk.service.d/after-niri.conf".text = ''
    [Unit]
    After=niri.service
  '';
  systemd.user.units."xdg-desktop-portal-gnome.service.d/after-niri.conf".text = ''
    [Unit]
    After=niri.service
  '';

  fonts = {
    # The display-manager defaults add Noto CJK and emoji (hundreds of MiB on
    # an SD card) that nothing here renders.
    enableDefaultPackages = false;
    packages = [ pkgs.dejavu_fonts ];
    fontconfig.defaultFonts = {
      sansSerif = [ "DejaVu Sans" ];
      monospace = [ "DejaVu Sans Mono" ];
      serif = [ "DejaVu Serif" ];
      # No emoji font: CJK-sized downloads and RAM for zero use here.
      emoji = [ ];
    };
  };

  home-manager.users.${primaryUser} = {
    home = {
      enableNixpkgsReleaseCheck = false;
      stateVersion = "25.11";
      packages = [ pkgs.git ];
    };

    xdg.configFile."niri/config.kdl".text = niriConfig;

    programs.foot = {
      enable = true;
      settings.main = {
        font = "DejaVu Sans Mono:size=11";
        shell = "bash";
        pad = "6x6";
      };
    };

    # A polkit agent is needed for the graphical session's privileged prompts.
    services.polkit-gnome.enable = true;
  };
}
