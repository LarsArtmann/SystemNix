{
  pkgs,
  lib,
  config,
  wallpapers,
  colorScheme,
  dankMaterialShell,
  ...
}:
let
  theme = import ../../common/theme.nix;
  colors = colorScheme.palette;
  wallpaperDir = "%h/.local/share/wallpapers";
  spring = {
    damping-ratio = 0.8;
    stiffness = 1000;
    epsilon = 0.0001;
  };
  sd = import ../../../lib/default.nix lib;

  fireCloseShader = builtins.readFile ../../../assets/shaders/fire-close.glsl;
  circleOpenShader = builtins.readFile ../../../assets/shaders/circle-open.glsl;

  # The vault keepassxc.service opens at login (owner decision 2026-12-12:
  # the KeePassXC database copied from the MacBook, 1 MiB). The file is user
  # data: Nix names it, nothing here creates or copies it.
  keepassxcVault = "${config.home.homeDirectory}/Documents/KeePassXC/MyAllKey's.kdbx";
  keepassxcUnit = config.systemd.user.services.keepassxc;
  # One ExecStart argument as systemd reads it (systemd.unit(5)): the quoting
  # of NixOS' escapeSystemdExecArg, which nixos/lib does not export through lib.
  systemdExecArg = arg: lib.replaceStrings [ "%" "$" ] [ "%%" "$$" ] (builtins.toJSON arg);
  # keepassxc.service's start command, the gate, KeePassXC and the vault, as
  # ONE line. home-manager turns a bare string into a one-element list and
  # renders one ExecStart= line per element (its modules/systemd.nix,
  # listsAsDuplicateKeys); a Type=simple unit takes the last line as its
  # command. Written as a three-element list this shipped on 2026-12-15 with
  # the vault as the executable: systemd refused the unit (bad-setting) and
  # KeePassXC was down from 22:14 to 04:26.
  keepassxcExecStart = "${lib.getExe pkgs.wayland-wait-gate} ${lib.getExe pkgs.keepassxc} ${systemdExecArg keepassxcVault}";
  # The ExecStart= lines a unit renders: one per element of its list, empty
  # elements dropped (the [ "" "one line" ] idiom resets the list).
  execStartLines =
    unit:
    builtins.filter (line: line != "") (
      if builtins.isList unit.Service.ExecStart then
        unit.Service.ExecStart
      else
        [ unit.Service.ExecStart ]
    );
  keepassxcLines = execStartLines keepassxcUnit;
  keepassxcLine = if keepassxcLines == [ ] then "" else lib.head keepassxcLines;

  ssh-suspend-guard = pkgs.writeShellApplication {
    name = "ssh-suspend-guard";
    runtimeInputs = [
      pkgs.systemd
      pkgs.procps
    ];
    text = ''
      POLL_INTERVAL=30
      inhibit_pid=""

      cleanup() {
        [ -n "$inhibit_pid" ] && kill "$inhibit_pid" 2>/dev/null || true
      }
      trap cleanup EXIT

      has_ssh() {
        pgrep -a sshd 2>/dev/null | grep -q '@'
      }

      while true; do
        if has_ssh; then
          if [ -z "$inhibit_pid" ] || ! kill -0 "$inhibit_pid" 2>/dev/null; then
            systemd-inhibit --what=sleep --mode=block \
              --who="ssh-suspend-guard" \
              --why="Active SSH session prevents suspend" \
              sleep infinity &
            inhibit_pid=$!
            echo "SSH session active — holding sleep inhibitor (pid=$inhibit_pid)"
          fi
        else
          if [ -n "$inhibit_pid" ]; then
            kill "$inhibit_pid" 2>/dev/null || true
            wait "$inhibit_pid" 2>/dev/null || true
            inhibit_pid=""
            echo "No SSH sessions — released sleep inhibitor"
          fi
        fi
        sleep "$POLL_INTERVAL"
      done
    '';
  };

  helium-launch = pkgs.writeShellApplication {
    name = "helium-launch";
    runtimeInputs = [ pkgs.procps ];
    text = ''
      # Guard against the "opening in existing browser session" empty-window loop.
      # When a helium MAIN-profile process is already alive (e.g. it survived a
      # graphical-session restart on deploy), a fresh invocation just opens an
      # empty window and exits 0 — with Restart=always that becomes a loop
      # of empty windows every RestartSec.
      # Instead: wait for the existing main instance to die, then launch fresh.
      # No timeout: if the instance is alive, we block here indefinitely.
      # This makes helium-launch a monitor — systemd sees the service as
      # "running" while waiting, and only execs helium when the old one dies.
      # If helium is truly stuck (zombie), kill it manually and this will
      # detect the death within 5s and launch fresh.
      # Scope the guard to the MAIN profile ONLY (2026-10-03): the
      # per-monitor dp1/dp2 instances are separate --user-data-dir
      # singletons, so a fresh main-profile launch can never merge into
      # them — but a bare pgrep for the binary matched them too and wedged
      # this service for whole sessions (main profile never auto-launched
      # since the 2026-09-29 per-monitor instance change).
      main_alive() {
        local pid
        while IFS= read -r pid; do
          if ! grep -aq user-data-dir "/proc/$pid/cmdline" 2>/dev/null; then
            return 0
          fi
        done < <(pgrep -f "helium --ozone-platform-hint")
        return 1
      }
      while main_alive; do
        sleep 5
      done
      exec env -u QT_STYLE_OVERRIDE helium
    '';
  };

  # Single-writer browser client (2026-11-08 four-instance incident).
  # The ONLY path allowed to start a main-profile helium is helium.service
  # — systemd serializes unit starts, so the boot-time spawn race that
  # birthed two same-second instances is structurally impossible through
  # this chokepoint. Everything user-facing (desktop entry, xdg-open, dock,
  # `open`) execs THIS, never the browser. It delegates via Chromium's
  # singleton when healthy, and when the singleton is wedged or stale it
  # converges (kill-and-replace via systemd) — a duplicate instance on the
  # shared profile can never result, because the old one is dead before
  # the new one starts.
  helium-open = pkgs.callPackage ../../../pkgs/helium-open.nix { };

  dms-wallpaper-init = pkgs.writeShellApplication {
    name = "dms-wallpaper-init";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
      dankMaterialShell.packages.${pkgs.stdenv.hostPlatform.system}.default
    ];
    text = ''
      wallpaper_dir="''${1:-$HOME/.local/share/wallpapers}"

      # Wait for DankMaterialShell IPC to become reachable. DMS can lag well
      # past its "Started" journal line during startup/restart churn
      # (2026-08-22 boot: quickshell not serving IPC until +35s).
      wait_for_dms() {
        for _ in $(seq 1 60); do
          out=$(dms ipc call wallpaper get 2>&1)
          case "$out" in
            "No running instances"*) ;;
            *) return 0 ;;
          esac
          sleep 1
        done
        return 1
      }

      # DMS never came up: skip CLEANLY. Attempting the set anyway FATALs
      # ("Error running IPC command: exit status 255") and fails the unit.
      # The wallpaper stays at DMS default; next login retries the seed.
      if ! wait_for_dms; then
        echo "dms-wallpaper-init: DMS IPC not available after 60s — skipping wallpaper seed" >&2
        exit 0
      fi

      # Respect user choice: exit only when the CURRENT wallpaper file exists.
      # DMS stores a bare file path — if that file is deleted from disk
      # (2026-09-14: a deletion in ~/projects/wallpapers left DMS pointing
      # at a ghost path, blank screen), `get` still exits 0 with the dead
      # path. Dangling pointer = no user choice: re-seed from the collection.
      current=$(dms ipc call wallpaper get 2>/dev/null || true)
      if [ -n "$current" ] && [ -f "$current" ]; then
        exit 0
      fi
      echo "dms-wallpaper-init: current wallpaper unusable (got: ''${current:-<empty>}) — seeding from $wallpaper_dir" >&2

      img=$(find -L "$wallpaper_dir" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) | shuf -n1) || true || true
      if [ -z "$img" ]; then
        echo "WARNING: no wallpaper images found in $wallpaper_dir" >&2
        exit 0
      fi

      dms ipc call wallpaper set "$img" || {
        echo "WARNING: DMS IPC rejected wallpaper set — skipping" >&2
        exit 0
      }
    '';
  };

  dms-lock = pkgs.callPackage ../../../pkgs/dms-lock.nix { inherit colors; };

  # niri-flake's typed settings (programs.niri.settings) have NO options for
  # niri 26.04's `background-effect` nodes yet (verified against upstream
  # niri-flake main), so blur is appended to the RENDERED KDL as a raw
  # window-rule and re-validated with `niri validate` — the same gate
  # niri-flake itself applies. The rendered config arrives via
  # programs.niri.finalConfig (readonly reflection of the typed settings).
  # xray defaults ON whenever blur is active: niri blurs the wallpaper once
  # per output and reuses it for every window, so this is the cheap path and
  # the experimental non-xray caveats (no blur during open/close animations)
  # do not apply. A rule with no match list matches every window; its unset
  # fields inherit from earlier rules, so the existing opacity/corner-radius
  # rules are untouched.
  niriConfigWithBlur =
    let
      kdlWithBlur = config.programs.niri.finalConfig + ''

        // Blur behind semitransparent windows (terminals 0.88, floating
        // panels 0.9, tiled 0.95) — the readability half of transparency.
        // Global blur parameters (passes/offset/noise/saturation) keep
        // niri's defaults; tune them in a top-level `blur {}` node here if
        // the look needs adjusting.
        window-rule {
            background-effect {
                blur true
            }
        }

        // Keep the pink ribbon bow out of screencasts and recordings. The
        // overlay is a layer-shell surface with the namespace
        // pink-ribbon:cursor (pink-ribbon-cursor/shell.qml), so a window-rule
        // cannot match it and a layer-rule can. "screencast" only,
        // deliberately: screenshots (grim, niri's screenshot action) still
        // capture the bow, which is what its verification recipes crop.
        layer-rule {
            match namespace="pink-ribbon:cursor"
            block-out-from "screencast"
        }
      '';
    in
    pkgs.runCommand "niri-config.kdl"
      {
        config = kdlWithBlur;
        passAsFile = [ "config" ];
        buildInputs = [ config.programs.niri.package ];
      }
      ''
        niri validate -c "$configPath"
        cp "$configPath" "$out"
      '';
in
{
  config = {
    home.file.".local/share/wallpapers".source = wallpapers;

    # Replace niri-flake's installed config (source = its own
    # validate-derivation) with the blur-appended, re-validated text.
    xdg.configFile.niri-config.source = lib.mkForce niriConfigWithBlur;

    programs.niri.settings = {
      prefer-no-csd = true;

      outputs = {
        "DP-1" = {
          mode = {
            width = 3840;
            height = 2160;
            refresh = 59.997;
          };
          scale = 1.25;
          position = {
            x = 0;
            y = 0;
          };
        };
        "DP-2" = {
          mode = {
            width = 3840;
            height = 2160;
            refresh = 30.0;
          };
          scale = 2.0;
          position = {
            x = 3072;
            y = 0;
          };
        };
      };

      spawn-at-startup = [
        {
          # Plain btop, NOT `sudo btop`: sudo prompts for a password inside the
          # window and sits there unanswered at every login. --title pins the
          # title at window-open time — open-on-* rules only apply at open,
          # and ghostty sets the app title asynchronously.
          command = [
            "ghostty"
            "--title=btop"
            "-e"
            "btop"
          ];
        }
        {
          command = [
            "ghostty"
            "--title=nvtop"
            "-e"
            "nvtop"
          ];
        }
        {
          # iotop-c resolves to the cap_net_admin wrapper (security-hardening)
          # so it can read taskstats without a sudo prompt. -aoP = accumulated
          # I/O, IO-active processes only, processes not threads.
          command = [
            "ghostty"
            "--title=iotop"
            "-e"
            "iotop-c"
            "-aoP"
          ];
        }
      ];

      screenshot-path = "~/Pictures/screenshots/%Y-%m-%d %H-%M-%S.png";

      xwayland-satellite.path = lib.getExe pkgs.xwayland-satellite;

      input = {
        keyboard = {
          xkb = {
            layout = "us";
            variant = "";
          };
          repeat-delay = 300;
          repeat-rate = 50;
          track-layout = "window";
        };

        touchpad = {
          tap = true;
          dwt = true;
          dwtp = true;
          natural-scroll = true;
          tap-button-map = "left-middle-right";
          click-method = "clickfinger";
          drag = true;
          disabled-on-external-mouse = true;
        };

        mouse = {
          natural-scroll = false;
          accel-profile = "flat";
        };

        trackball = {
          accel-profile = "flat";
          scroll-method = "on-button-down";
          scroll-button = 273;
        };

        tablet = {
          map-to-output = "eDP-1";
        };

        warp-mouse-to-focus.enable = true;
        # niri-flake renders this node only when enable is true; without it
        # the setting is dropped silently and focus never followed the mouse
        # (that was the case until 2026-12-03).
        focus-follows-mouse = {
          enable = true;
          max-scroll-amount = "10%";
        };
        workspace-auto-back-and-forth = true;
      };

      cursor = {
        theme = theme.cursorTheme;
        size = theme.cursorSize;
      };

      layout = {
        gaps = 8;
        center-focused-column = "on-overflow";
        always-center-single-column = true;
        background-color = "#${colors.base00}";

        preset-column-widths = [
          { proportion = 0.33333; }
          { proportion = 0.5; }
          { proportion = 0.66667; }
        ];

        default-column-width = {
          proportion = 0.5;
        };

        focus-ring = {
          width = 3;
          active = {
            color = "#${colors.base0E}";
          };
          inactive = {
            color = "#${colors.base03}";
          };
          urgent = {
            color = "#${colors.base08}";
          };
        };

        border = {
          width = 0;
        };

        shadow = {
          enable = true;
          softness = 40;
          spread = 10;
          offset = {
            x = 0;
            y = 3;
          };
          draw-behind-window = true;
          color = "#${colors.base00}80";
        };

        struts = {
          left = 0;
          right = 0;
          top = 0;
          bottom = 0;
        };
      };

      binds =
        let
          sh = cmd: [
            "sh"
            "-c"
            cmd
          ];
          screenshot =
            grimArgs:
            "mkdir -p ~/Pictures/screenshots && grim ${grimArgs} /tmp/screenshot.png && wl-copy < /tmp/screenshot.png && swappy -f /tmp/screenshot.png";
        in
        {
          "Mod+Return".action.spawn = [ "ghostty" ];
          "Mod+Shift+Return".action.spawn = [ "kitty" ];

          "Mod+Q".action.close-window = { };
          "Mod+Shift+Q".action.quit = { };
          "F11".action.fullscreen-window = { };
          "Mod+Shift+Space".action.toggle-window-floating = { };
          "Mod+Shift+M".action.maximize-column = { };
          "Mod+T".action.toggle-column-tabbed-display = { };

          "Mod+Left".action.focus-column-left = { };
          "Mod+Right".action.focus-column-right = { };
          "Mod+Up".action.focus-window-up = { };
          "Mod+Down".action.focus-window-down = { };

          "Mod+H".action.focus-column-left = { };
          "Mod+L".action.focus-column-right = { };
          "Mod+K".action.focus-window-up = { };
          "Mod+J".action.focus-window-down = { };

          "Mod+Shift+Left".action.move-column-left = { };
          "Mod+Shift+Right".action.move-column-right = { };
          "Mod+Shift+Up".action.move-window-up = { };
          "Mod+Shift+Down".action.move-window-down = { };

          "Mod+Shift+H".action.move-column-left = { };
          "Mod+Shift+L".action.move-column-right = { };
          "Mod+Shift+K".action.move-window-up = { };
          "Mod+Shift+J".action.move-window-down = { };

          # Monitor-aware: Ctrl jumps between monitors (DP-1 <-> DP-2),
          # Ctrl+Shift carries the focused column/window across
          "Mod+Ctrl+Left".action.focus-monitor-left = { };
          "Mod+Ctrl+Right".action.focus-monitor-right = { };
          "Mod+Ctrl+Up".action.focus-monitor-up = { };
          "Mod+Ctrl+Down".action.focus-monitor-down = { };

          "Mod+Ctrl+H".action.focus-monitor-left = { };
          "Mod+Ctrl+L".action.focus-monitor-right = { };
          "Mod+Ctrl+K".action.focus-monitor-up = { };
          "Mod+Ctrl+J".action.focus-monitor-down = { };

          "Mod+Ctrl+Shift+Left".action.move-column-to-monitor-left = { };
          "Mod+Ctrl+Shift+Right".action.move-column-to-monitor-right = { };
          "Mod+Ctrl+Shift+Up".action.move-window-to-monitor-up = { };
          "Mod+Ctrl+Shift+Down".action.move-window-to-monitor-down = { };

          "Mod+Ctrl+Shift+H".action.move-column-to-monitor-left = { };
          "Mod+Ctrl+Shift+L".action.move-column-to-monitor-right = { };
          "Mod+Ctrl+Shift+K".action.move-window-to-monitor-up = { };
          "Mod+Ctrl+Shift+J".action.move-window-to-monitor-down = { };

          # Multiscreen "Now" batch (TV-not-adjacent plan, agreed 2026-08-16):
          # Tab cycles monitors without needing edge-crossing rebinds (Mod+H/L).
          # When a 2nd identical LG arrives: clone DP-1 output entry + rebind Mod+H/L.
          "Mod+Tab".action.focus-monitor-next = { };
          "Mod+Shift+Tab".action.move-column-to-monitor-next = { };
          "Mod+Ctrl+Tab".action.move-workspace-to-monitor-next = { };

          "Mod+BracketLeft".action.consume-window-into-column = { };
          "Mod+BracketRight".action.expel-window-from-column = { };
          "Mod+R".action.switch-preset-column-width = { };
          "Mod+Shift+R".action.reset-window-height = { };
          "Mod+Minus".action.set-column-width = "-10%";
          "Mod+Equal".action.set-column-width = "+10%";

          "Mod+1".action.focus-workspace = 1;
          "Mod+2".action.focus-workspace = 2;
          "Mod+3".action.focus-workspace = 3;
          "Mod+4".action.focus-workspace = 4;
          "Mod+5".action.focus-workspace = 5;
          "Mod+6".action.focus-workspace = 6;
          "Mod+7".action.focus-workspace = 7;
          "Mod+8".action.focus-workspace = 8;
          "Mod+9".action.focus-workspace = 9;

          "Mod+Shift+1".action.move-column-to-workspace = 1;
          "Mod+Shift+2".action.move-column-to-workspace = 2;
          "Mod+Shift+3".action.move-column-to-workspace = 3;
          "Mod+Shift+4".action.move-column-to-workspace = 4;
          "Mod+Shift+5".action.move-column-to-workspace = 5;
          "Mod+Shift+6".action.move-column-to-workspace = 6;
          "Mod+Shift+7".action.move-column-to-workspace = 7;
          "Mod+Shift+8".action.move-column-to-workspace = 8;
          "Mod+Shift+9".action.move-column-to-workspace = 9;

          "Mod+Page_Up".action.focus-workspace-up = { };
          "Mod+Page_Down".action.focus-workspace-down = { };
          "Mod+Shift+Page_Up".action.move-column-to-workspace-up = { };
          "Mod+Shift+Page_Down".action.move-column-to-workspace-down = { };

          # Named-workspace jumps — direct access to the 5 routed workspaces
          # (main/browser/dev on DP-1, chat/media on DP-2)
          "Mod+M".action.focus-workspace = "main";
          "Mod+B".action.focus-workspace = "browser";
          "Mod+E".action.focus-workspace = "dev";
          "Mod+C".action.focus-workspace = "chat";
          "Mod+V".action.focus-workspace = "media";

          # App launcher — DMS spotlight (replaces rofi drun, which OOM-killed niri)
          "Mod+D".action.spawn = [
            "dms"
            "ipc"
            "call"
            "spotlight"
            "toggle"
          ];
          "Mod+Space".action.spawn = [
            "dms"
            "ipc"
            "call"
            "spotlight"
            "toggle"
          ];
          # Keybinds cheatsheet — DMS keybinds modal (replaces niri msg binds | rofi -dmenu)
          "Mod+Shift+Slash".action.spawn = [
            "dms"
            "ipc"
            "call"
            "keybinds"
            "toggle"
            "niri"
          ];
          # Clipboard history — DMS clipboard modal (PasteBot ⌘⇧V equivalent;
          # replaces cliphist | rofi -dmenu). Enter/click pastes directly
          # (clipboardEnterToPaste/clipboardClickToPaste in quickshell.nix).
          "Mod+Shift+V".action.spawn = [
            "dms"
            "ipc"
            "call"
            "clipboard"
            "toggle"
          ];
          "Alt+C".action.spawn = [
            "dms"
            "ipc"
            "call"
            "clipboard"
            "toggle"
          ];
          # Emoji picker — DMS spotlight via emoji plugin trigger :e (replaces rofi-emoji)
          "Mod+period".action.spawn = [
            "dms"
            "ipc"
            "call"
            "spotlight"
            "toggleQuery"
            ":e"
          ];
          # Calculator — DMS spotlight via calculator plugin trigger = (moved
          # off Mod+Shift+C, which is now the snippets picker)
          "Mod+Ctrl+C".action.spawn = [
            "dms"
            "ipc"
            "call"
            "spotlight"
            "toggleQuery"
            "="
          ];
          # Snippets picker — PasteBot ⌘⇧C equivalent. systemnix-snippets
          # launcher plugin (":s > name" inside it saves the current
          # clipboard as a new snippet; files live in ~/.local/share/snippets)
          "Mod+Shift+C".action.spawn = [
            "dms"
            "ipc"
            "call"
            "spotlight"
            "toggleQuery"
            ":s"
          ];
          # dunstctl keybind removed — DankMaterialShell provides notification center
          "Mod+Shift+E".action.spawn = [ "emacs" ];
          "Mod+Shift+B".action.spawn = [ "firefox" ];
          "Mod+Z".action.spawn = [ "zed" ];
          "Mod+Shift+F".action.spawn = sh "ghostty --class floating -e yazi";
          "Mod+Shift+D".action.spawn = sh "zellij --layout dev";

          "Mod+Shift+Escape".action.spawn = sh "${lib.getExe dms-lock}";
          "Mod+Shift+P".action.power-off-monitors = { };
          "Mod+Shift+S".action.suspend = { };

          "Mod+W".action.spawn = sh "dms ipc call wallpaper next";

          "Mod+Shift+F11".action.spawn = sh (screenshot ''-g "$(slurp)"'');
          "Mod+F11".action.spawn = sh (screenshot "");
          "Mod+Ctrl+F11".action.spawn = sh (screenshot "-o $(niri msg focused-output | head -1)");

          "XF86AudioRaiseVolume" = {
            action.spawn = sh "wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.1+ -l 1.5";
            allow-when-locked = true;
          };
          "XF86AudioLowerVolume" = {
            action.spawn = sh "wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.1-";
            allow-when-locked = true;
          };
          "XF86AudioMute" = {
            action.spawn = sh "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
            allow-when-locked = true;
          };
          "XF86AudioMicMute" = {
            action.spawn = sh "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle";
            allow-when-locked = true;
          };

          "XF86AudioPlay" = {
            action.spawn = sh "playerctl play-pause";
            allow-when-locked = true;
          };
          "XF86AudioNext" = {
            action.spawn = sh "playerctl next";
            allow-when-locked = true;
          };
          "XF86AudioPrev" = {
            action.spawn = sh "playerctl previous";
            allow-when-locked = true;
          };

          "XF86MonBrightnessUp" = {
            action.spawn = sh "ddcutil setvcp 10 + 10 2>/dev/null || brightnessctl set +5%";
            allow-when-locked = true;
          };
          "XF86MonBrightnessDown" = {
            action.spawn = sh "ddcutil setvcp 10 - 10 2>/dev/null || brightnessctl set 5%-";
            allow-when-locked = true;
          };
        };

      window-rules = [
        {
          matches = [ { app-id = "^org.prismlauncher.PrismLauncher$"; } ];
          opacity = 1.0;
        }
        {
          matches = [
            { app-id = "^com.mitchellh.ghostty$"; }
            { app-id = "^kitty$"; }
            { app-id = "^foot$"; }
          ];
          opacity = 0.88;
          geometry-corner-radius = {
            top-left = 12.0;
            top-right = 12.0;
            bottom-left = 12.0;
            bottom-right = 12.0;
          };
          clip-to-geometry = true;
          draw-border-with-background = false;
        }
        {
          matches = [
            { app-id = "^floating$"; }
            { app-id = "^pavucontrol$"; }
            { app-id = "^com.saivert.pwvucontrol$"; }
            { app-id = "^xdg-desktop-portal-gtk$"; }
          ];
          opacity = 0.9;
          draw-border-with-background = false;
        }
        {
          matches = [ { is-floating = false; } ];
          opacity = 0.95;
          geometry-corner-radius = {
            top-left = 8.0;
            top-right = 8.0;
            bottom-left = 8.0;
            bottom-right = 8.0;
          };
          clip-to-geometry = true;
          draw-border-with-background = false;
        }
        {
          matches = [ { title = "^Picture-in-Picture$"; } ];
          open-floating = true;
        }
        {
          matches = [
            { app-id = "^pavucontrol$"; }
            { app-id = "^com.saivert.pwvucontrol$"; }
          ];
          open-floating = true;
        }
        {
          matches = [ { app-id = "^floating$"; } ];
          open-floating = true;
          default-floating-position = {
            x = 0.25;
            y = 0.15;
            relative-to = "top-left";
          };
          default-column-width = {
            proportion = 0.5;
          };
          default-window-height = {
            proportion = 0.7;
          };
        }
        {
          matches = [
            { app-id = "^steam_app_.*"; }
          ];
          open-fullscreen = true;
          opacity = 1.0;
        }
        {
          matches = [
            { app-id = "^steam_app_.*"; }
            { app-id = "^steam$"; }
            { title = "^Counter-Strike"; }
          ];
          open-fullscreen = true;
          opacity = 1.0;
        }
        {
          matches = [ { app-id = "^xdg-desktop-portal-gtk$"; } ];
          open-floating = true;
        }
        {
          matches = [
            {
              app-id = "^org.keepassxc.KeePassXC$";
              title = "Generate Password";
            }
          ];
          open-floating = true;
        }
        {
          matches = [
            { app-id = "^firefox$"; }
            { app-id = "^Firefox$"; }
          ];
          open-on-workspace = "browser";
          default-column-width = {
            proportion = 0.75;
          };
        }
        {
          matches = [
            { app-id = "^com.mitchellh.ghostty$"; }
            { app-id = "^kitty$"; }
            { app-id = "^foot$"; }
            { app-id = "^helium$"; }
          ];
          open-on-workspace = "main";
          default-column-width = {
            proportion = 0.75;
          };
        }
        {
          matches = [ { app-id = "^emacs$"; } ];
          open-on-workspace = "dev";
          default-column-width = {
            proportion = 0.66667;
          };
        }
        {
          matches = [
            { app-id = "^Slack$"; }
            { app-id = "^discord$"; }
            { app-id = "^vesktop$"; }
            { app-id = "^telegramdesktop$"; }
            { app-id = "^signal$"; }
          ];
          open-on-workspace = "chat";
        }
        {
          matches = [
            { app-id = "^Spotify$"; }
            { app-id = "^spotify$"; }
          ];
          open-on-workspace = "media";
        }
        {
          # Monitoring terminals -> DP-1 slot 1. --title in the spawn pins
          # the title pre-map; open-on-* is open-time-only, so a title that
          # only appears later would never route the window.
          matches = [
            { title = "^btop$"; }
            { title = "^nvtop$"; }
            { title = "^iotop"; }
          ];
          open-on-workspace = "1-monitor";
        }
      ];

      workspaces = {
        # Monitor-aware routing: work apps on DP-1 (primary, 60Hz),
        # chat/media on DP-2 (secondary, right). Falls back to the
        # primary output when DP-2 is disconnected.
        #
        # Strip position = alphabetical key order (the niri module renders
        # the attrset sorted), and Mod+N walks that order per output:
        #   DP-1: 1-monitor, browser, dev, main
        #   DP-2: chat, media
        # "2-web-dp1"/"dp2-web" REMOVED 2026-10-16 (user request): leftover
        # landing spots from the per-monitor helium instances removed
        # 2026-10-06, sitting empty ~always. Named workspaces render even
        # with zero windows and niri has no hide-when-empty (upstream
        # declined it, discussion #1700), so unused declarations are pure
        # strip clutter. ALL helium windows share the main profile and open
        # on "main"; bar-side empties are hidden instead via DMS
        # showOccupiedWorkspacesOnly (quickshell.nix). Numeric slots after
        # removal: Mod+2 = browser, Mod+3 = dev, Mod+4 = main.
        "1-monitor".open-on-output = "DP-1";
        browser.open-on-output = "DP-1";
        dev.open-on-output = "DP-1";
        main.open-on-output = "DP-1";
        chat.open-on-output = "DP-2";
        media.open-on-output = "DP-2";
      };

      animations = {
        horizontal-view-movement.kind.spring = spring;
        window-open.custom-shader = circleOpenShader;
        window-close.custom-shader = fireCloseShader;
        window-movement.kind.spring = spring;
        window-resize.kind.spring = spring;
        workspace-switch.kind.spring = spring;
      };
    };

    home.packages = [ helium-open ];

    systemd.user.services = {
      dms-wallpaper-init = {
        Unit = {
          Description = "Seed or self-heal DMS wallpaper from collection at session start";
          After = [ "graphical-session.target" ];
          PartOf = [ "graphical-session.target" ];
        };
        Service = sd.hardenUser { } // {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${lib.getExe dms-wallpaper-init} ${wallpaperDir}";
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };

      swayidle = {
        Unit = {
          Description = "Idle management daemon";
          After = [ "graphical-session.target" ];
          PartOf = [ "graphical-session.target" ];
          StartLimitBurst = 3;
          StartLimitIntervalSec = 120;
        };
        Service = sd.serviceDefaultsUser { } // {
          ExecStart =
            let
              swayidleSuspend = pkgs.writeShellApplication {
                name = "swayidle-suspend";
                runtimeInputs = [ pkgs.systemd ];
                text = ''
                  systemctl suspend
                '';
              };
              swayidleDpmsOff = pkgs.writeShellApplication {
                name = "swayidle-dpms-off";
                runtimeInputs = [ pkgs.niri-unstable ];
                text = ''
                  niri msg action power-off-monitors
                '';
              };
            in
            "${lib.getExe' pkgs.swayidle "swayidle"} -w timeout 14400 ${lib.getExe swayidleDpmsOff} timeout 43200 ${lib.getExe swayidleSuspend} before-sleep ${lib.getExe dms-lock}";
          TimeoutStartSec = "10s";
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };

      ssh-suspend-guard = {
        Unit = {
          Description = "Prevents suspend while SSH sessions are active";
          After = [ "graphical-session.target" ];
          PartOf = [ "graphical-session.target" ];
          StartLimitBurst = 3;
          StartLimitIntervalSec = 120;
        };
        Service =
          sd.hardenUser { }
          // sd.serviceDefaultsUser { }
          // {
            ExecStart = lib.getExe ssh-suspend-guard;
            TimeoutStartSec = "10s";
          };
        Install.WantedBy = [ "graphical-session.target" ];
      };

      sway-audio-idle-inhibit = {
        Unit = {
          Description = "Inhibit idle/suspend during audio playback";
          After = [ "graphical-session.target" ];
          PartOf = [ "graphical-session.target" ];
        };
        Service =
          sd.hardenUser { }
          // sd.serviceDefaultsUser { }
          // {
            ExecStart = "${lib.getExe pkgs.sway-audio-idle-inhibit}";
          };
        Install.WantedBy = [ "graphical-session.target" ];
      };

      helium = {
        Unit = {
          Description = "Helium browser";
          After = [ "graphical-session.target" ];
          PartOf = [ "graphical-session.target" ];
          StartLimitBurst = 10;
          StartLimitIntervalSec = 300;
        };
        Service = {
          Type = "simple";
          ExecStart = lib.getExe helium-launch;
          Restart = "always";
          RestartSec = 5;
          # Watermark doctrine (memory-watermark-audit class): High >= 50%
          # of Max. The browser ran uncapped through every OOM/wedge
          # incident — the wedge class is what makes Chromium's singleton
          # delegation time out and take over (2026-11-08).
          MemoryHigh = "16G";
          MemoryMax = "24G";
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };

      # The vault behind Helium's passkeys, started at login (owner ruling
      # O1 = a, 2026-12-08). This unit is the ONLY thing that starts it: the
      # session manager lists its app-id under skipApps (the helium
      # single-writer carve-out of 2026-11-08), so a restore can never spawn a
      # second instance next to this one. No hardenUser here on purpose: its
      # 512M MemoryMax default can kill an Argon2 key derivation at unlock,
      # and the app talks to the browser through keepassxc-proxy's socket.
      keepassxc = {
        Unit = {
          Description = "KeePassXC password manager (the passkey vault behind Helium)";
          After = [ "graphical-session.target" ];
          PartOf = [ "graphical-session.target" ];
          # The same window as helium.service above. Between 23:50 and 23:59 on
          # 2026-12-11 the compositor was restarted four times: helium came
          # back (restart counter 8 of 10) and this unit, then at 3 per 120 s,
          # stayed dead for the rest of the session. The gate in ExecStart
          # makes each attempt a wait of up to 60 s, so this limit only
          # counts crashes of KeePassXC itself.
          StartLimitBurst = 10;
          StartLimitIntervalSec = 300;
        };
        Service = {
          Type = "simple";
          # Through the Wayland gate (pkgs/wayland-wait-gate.nix): it holds the
          # start until a compositor listens, then runs KeePassXC with the
          # vault. Without it Qt aborts whenever the compositor is down at
          # start, a core dump per attempt, and that is exactly the moment
          # systemd restarts this unit. One string, never a list: see
          # keepassxcExecStart above.
          ExecStart = keepassxcExecStart;
          # on-failure, not serviceDefaultsUser's always: quitting the vault
          # is a deliberate act and must not be undone 5 s later.
          Restart = "on-failure";
          RestartSec = 5;
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };
    };

    # keepassxc.service must open the named vault through the Wayland gate
    # (2026-12-12). A bare start crashed its way into the start limit on
    # 2026-12-11, and a start without the path shows the welcome screen
    # instead of the vault. The assertions read the ExecStart= LINES the unit
    # renders (execStartLines), never the Nix value as written: one line, the
    # gate first, KeePassXC in the middle, the vault last. See
    # keepassxcExecStart for the list that rendered three.
    assertions = [
      {
        assertion =
          keepassxcLines != [ ] && lib.hasPrefix "${lib.getExe pkgs.wayland-wait-gate} " keepassxcLine;
        message = "systemd.user.services.keepassxc: ExecStart must start through wayland-wait-gate (pkgs/wayland-wait-gate.nix). A bare start aborts with a core dump whenever the compositor is down, which is when systemd restarts the unit; on 2026-12-11 that exhausted the start limit and the vault stayed down for the rest of the session.";
      }
      {
        # Prefix tests, not lib.hasInfix: a store path in a match pattern is
        # refused in pure evaluation.
        assertion = lib.hasPrefix "${lib.getExe pkgs.keepassxc} " (
          lib.removePrefix "${lib.getExe pkgs.wayland-wait-gate} " keepassxcLine
        );
        message = "systemd.user.services.keepassxc: ExecStart must run ${lib.getExe pkgs.keepassxc} between the gate and the vault.";
      }
      {
        assertion = lib.hasSuffix " ${systemdExecArg keepassxcVault}" keepassxcLine;
        message = "systemd.user.services.keepassxc: ExecStart must name the vault (${keepassxcVault}) as its last argument, so that database opens at login (owner decision 2026-12-12).";
      }
      {
        assertion = builtins.length keepassxcLines == 1;
        message = "systemd.user.services.keepassxc: ExecStart must render as ONE ExecStart= line. home-manager renders one line per element of its list and a Type=simple unit takes the last one as its command: as a three-element list on 2026-12-15 the vault became the executable, systemd refused the unit and KeePassXC was down from 22:14 to 04:26. Give one string, or [ \"\" \"one line\" ].";
      }
    ];

    # No idle lock where the unit above starts the vault (owner ruling O1 = a,
    # 2026-12-08). KeePassXC locks after 15 idle minutes by default
    # (src/core/Config.cpp, Security/LockDatabaseIdle); with the vault always
    # running, a passkey ceremony would meet a locked database after every
    # break. It now stays unlocked until the session locks
    # (Security.LockDatabaseScreenLock, pinned in
    # platforms/common/programs/keepassxc.nix) or the app quits. This is a
    # second definition of that option, merged per key by the module system;
    # every host without the unit, the MacBook included, keeps the default.
    programs.keepassxc.settings.Security.LockDatabaseIdle = false;
  };
}
