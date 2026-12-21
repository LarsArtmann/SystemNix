{
  pkgs,
  lib,
  config,
  osConfig,
  nix-ssh-config,
  crush-config,
  colorScheme,
  ...
}:
let
  theme = import ../../common/theme.nix;
  colors = colorScheme.palette;
  inherit (import ../../../lib/default.nix lib) wrapWithMemoryLimit;

  # Env-less cache reap inventories — parsed from the single source
  # scripts/lib/buildcache-reap-names.sh (shared with deploy.sh and
  # buildcache-usb-recovery step 2.5; never keep a private name copy here).
  reapNames = import ../../../lib/buildcache-cache-names.nix lib;

  # Host-local AI wiring read by programs.crush-config.extraRc below. The
  # `or {}` keeps this file evaluable on hosts that do not import the
  # modules; the optionalString helpers keep a disabled service from
  # contributing rc statements (a failing statement aborts the whole load).
  aiMeter = osConfig.services.ai-meter or { };
  llamaChat = osConfig.services.llama-chat or { };

  # The daemon binary behind the monthly fleet review: the package the
  # system unit runs (the flake input with this tree's vendorHash override).
  visionreviewd = osConfig.services.vision-review-agent or { };
  aiMeterEnabled = aiMeter.enable or false;
  llamaChatEnabled = llamaChat.enable or false;

  # The local chat brain as crush sees it: a plain lens and a thinking lens
  # (services.llama-chat's THINKING lens, 2026-12-13: crush wires thinking
  # through the model record, never through --think, so it is a second entry
  # over the same served model). Port, served model id, context window and
  # effort levels come from the module itself, so a model swap in
  # configuration.nix moves every crush entry with it instead of leaving a
  # stale id behind. Why the lines look the way they do (discover-models,
  # the two thinking fields): modules/nixos/services/_llama-chat-crush.nix.
  crushLlamaChatRc = import ../../../modules/nixos/services/_llama-chat-crush.nix lib llamaChat;

  # --discover-models false is LOAD-BEARING: llama-chat is socket-activated,
  # and crush probes /v1/models at session start whenever a custom provider
  # has no models listed or opts in (internal/config/discovery.go). That
  # probe would trigger the 23.4 GB iGPU cold load every time a session
  # opens. Declaring the model here shows the exact served id without
  # touching the socket; the load starts on the first real completion.
  crushLocalChatProvider = lib.optionalString llamaChatEnabled crushLlamaChatRc.plain;
  crushLocalChatThinkingProvider = lib.optionalString llamaChatEnabled crushLlamaChatRc.thinking;

  # Same providers, metered: later statements win, so this swaps only the base
  # URL and the auth path when the proxy is healthy (see the gate below).
  crushLocalChatMeteredProvider = lib.optionalString llamaChatEnabled (
    crushLlamaChatRc.metered "  " aiMeter.port
  );

  # The crush providers that ride the proxy, rendered inside the meter gate
  # below: one `provider add` per entry of services.ai-meter.crushRoutes
  # (crush provider id -> upstream name). The table is the proxy module's,
  # because its assertion binds it to the hosted upstreams there: a
  # provider the proxy serves that crush keeps on its direct URL is traffic
  # outside the ledger (synthetic from 2026-11-12 to 2026-12-21: the
  # upstream existed for the CV clients while every crush call to it,
  # 55,283 turns, went straight to synthetic.new). The separator carries
  # the two spaces the gate's lines keep after the rc string's own indent
  # is stripped (the first entry sits behind them in the template).
  crushMeteredRoutesRc = lib.concatStringsSep "\n  " (
    lib.mapAttrsToList (
      provider: upstream:
      ''provider add ${provider} --base-url "http://127.0.0.1:${toString aiMeter.port}/v1/${upstream}" --api-key "$(cat /run/ai-meter-keys/crush)" --disable false''
    ) (aiMeter.crushRoutes or { })
  );

  # Every home.file mkOutOfStoreSymlink into /mnt/buildcache (see home.file
  # below). The reap inventories in scripts/lib/buildcache-reap-names.sh
  # MUST cover all of them — a symlink added without a reap entry recreates
  # the 2026-09-22 drift bug (a dead-mount real-dir occupant aborts the next
  # HM activation at checkLinkTargets). Eval-asserted below.
  buildcacheSymlinkPaths = [
    ".cache/goimports"
    ".cache/go"
    ".cache/go-build"
    ".cache/go-mod"
    ".cache/golangci-lint"
    ".local/share/pnpm/store"
    ".cache/pnpm"
    ".local/state/pnpm"
    ".cargo/registry"
    ".npm"
  ];
  buildcacheReapMissing = lib.flatten (
    map (
      path:
      lib.optional (
        !(
          if lib.hasPrefix ".cache/" path then
            lib.elem (lib.removePrefix ".cache/" path) reapNames.cacheDirs
          else
            lib.elem path reapNames.homeRelDirs
        )
      ) path
    ) buildcacheSymlinkPaths
  );

  # 2026-12-01: an HM out-of-store symlink and a fileSystems mount point must
  # never share a path, and no mount may sit below such a symlink. The live
  # shape: generations 1034-1036 carried automounts AT
  # /home/lars/.cache/{go-build,go-mod,golangci-lint} while this file
  # symlinked the same paths into /mnt/buildcache. systemd refuses an
  # automount on a symlinked path ("not canonical"), and because those units
  # were Requires=local-fs.target every boot ended in the emergency shell
  # (nine boots, 2026-11-30 .. 2026-12-01). Eval-asserted below.
  buildcacheSymlinkAbsPaths = map (
    path: "${config.home.homeDirectory}/${path}"
  ) buildcacheSymlinkPaths;
  buildcacheSymlinkMountCollisions = lib.concatMap (
    mountPoint:
    map
      (
        symlinkPath:
        "fileSystems.${mountPoint} shares its path with (or sits below) the home.nix buildcache symlink "
        + "${symlinkPath}: systemd refuses an automount on a symlinked path and a mount there "
        + "lands on the symlink target inside the cache autofs (the 2026-11-30 emergency-boot class, "
        + "nine boots). Move the mount or the symlink; the two cannot coexist."
      )
      (
        builtins.filter (
          symlinkPath: mountPoint == symlinkPath || lib.hasPrefix "${symlinkPath}/" mountPoint
        ) buildcacheSymlinkAbsPaths
      )
  ) (lib.attrNames (osConfig.fileSystems or { }));

  # Niri session manager app lists + invariant checker — single source of
  # truth lives in ./niri-session-manager-apps.nix (also consumed by the
  # pure-eval CI guard test tests/test-niri-session-config.nix). The TOML
  # below is GENERATED from these lists and the storm-prevention
  # invariants are asserted at eval time (see `assertions`).
  nsmApps = import ./niri-session-manager-apps.nix;
  niriSessionManagerSingleInstanceApps = nsmApps.singleInstanceApps;
  niriSessionManagerSkipApps = nsmApps.skipApps;
  niriSessionManagerTerminalAppIds = nsmApps.terminalAppIds;
  niriSessionManagerShellNames = nsmApps.shellNames;
  niriSessionManagerAppMappings = nsmApps.appMappings;

  niriSessionManagerConfigToml =
    let
      tomlQuote = s: "\"" + lib.escape [ "\"" ] s + "\"";
      tomlArray = indent: xs: "[\n" + lib.concatMapStrings (x: indent + tomlQuote x + ",\n") xs + "  ]";
      tomlInlineArray = xs: "[" + lib.concatStringsSep ", " (map tomlQuote xs) + "]";
    in
    ''
      [single_instance_apps]
      apps = ${tomlArray "    " niriSessionManagerSingleInstanceApps}

      [skip_apps]
      apps = ${tomlArray "    " niriSessionManagerSkipApps}

      [app_mappings]
      ${lib.concatStringsSep "\n" (
        lib.mapAttrsToList (k: v: "${tomlQuote k} = ${tomlInlineArray v}") niriSessionManagerAppMappings
      )}

      [terminal_state]
      enabled = true
      terminal_app_ids = ${tomlInlineArray niriSessionManagerTerminalAppIds}
      shell_names = ${tomlInlineArray niriSessionManagerShellNames}
      helper_names = ${tomlInlineArray [ "kitten" ]}
      max_walk_depth = 20
    '';

  # `open` — macOS-style file/URL opener that works from ANY context,
  # including SSH sessions that lack the graphical environment.
  # SSH shells have no WAYLAND_DISPLAY/DBus session env, so raw xdg-open
  # either fails outright ("no method available") or would launch apps
  # detached from the niri session. This wrapper rebuilds the session env
  # from the running compositor's sockets, validates a MIME handler exists
  # (one actionable error line instead of xdg-open's browser-fallback
  # waterfall), then detaches so the app survives SSH logout.
  openCommand = pkgs.writeShellApplication {
    name = "open";
    runtimeInputs = [
      pkgs.coreutils # id, realpath, basename
      pkgs.file # xdg-mime query filetype shells out to `file`
      pkgs.util-linux # setsid
      pkgs.xdg-utils # xdg-open + xdg-mime
    ];
    text = ''
      # Rebuild the graphical-session environment when missing (SSH).
      if [ -z "''${XDG_RUNTIME_DIR:-}" ]; then
        uid="$(id -u)"
        export XDG_RUNTIME_DIR="/run/user/$uid"
      fi

      if [ -z "''${DBUS_SESSION_BUS_ADDRESS:-}" ] && [ -S "$XDG_RUNTIME_DIR/bus" ]; then
        export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
      fi

      if [ -z "''${WAYLAND_DISPLAY:-}" ]; then
        # niri's IPC socket is named niri.<wayland-display>.<pid>.sock — the
        # display name is recoverable even when no session env is inherited.
        for socket in "$XDG_RUNTIME_DIR"/niri.*.sock; do
          if [ -e "$socket" ]; then
            display="$(basename "$socket")"
            display="''${display#niri.}"
            WAYLAND_DISPLAY="''${display%%.*}"
            export WAYLAND_DISPLAY
            break
          fi
        done
      fi

      if [ -z "''${WAYLAND_DISPLAY:-}" ]; then
        # Fallback: any compositor's socket (sway backup WM, …)
        for socket in "$XDG_RUNTIME_DIR"/wayland-*; do
          case "$socket" in
            *.lock) continue ;;
          esac
          if [ -e "$socket" ]; then
            WAYLAND_DISPLAY="$(basename "$socket")"
            export WAYLAND_DISPLAY
            break
          fi
        done
      fi

      if [ -z "''${XDG_CURRENT_DESKTOP:-}" ]; then
        export XDG_CURRENT_DESKTOP=niri
      fi

      if [ -z "''${WAYLAND_DISPLAY:-}" ] || [ ! -e "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ]; then
        echo "open: no running graphical session found for user $(id -un)." >&2
        echo "  This command opens files on the niri desktop, but no Wayland" >&2
        echo "  session socket exists. Log into the niri desktop first, then retry." >&2
        echo "  Searched: \$WAYLAND_DISPLAY, $XDG_RUNTIME_DIR/niri.*.sock, $XDG_RUNTIME_DIR/wayland-*" >&2
        exit 1
      fi

      # Validate + absolutize BEFORE launching: a missing MIME association
      # should produce one actionable line, and xdg-open handles absolute
      # paths more reliably than relative ones.
      args=()
      for arg in "$@"; do
        if [ -e "$arg" ]; then
          arg="$(realpath -- "$arg")"
          mimetype="$(xdg-mime query filetype "$arg")"
          if [ -z "$(xdg-mime query default "$mimetype")" ]; then
            echo "open: no default application registered for '$mimetype' ($arg)." >&2
            echo "  Add it to xdg.mimeApps.defaultApplications in platforms/nixos/users/home.nix." >&2
            exit 1
          fi
        fi
        args+=("$arg")
      done

      # Detach (macOS `open` semantics): fire-and-forget, survives SSH logout.
      setsid --fork xdg-open "''${args[@]}" </dev/null >/dev/null 2>&1
    '';
  };
in
{
  imports = [
    ../../common/home-base.nix
    ../programs/shells.nix # NixOS shell configuration
    nix-ssh-config.homeManagerModules.ssh
    crush-config.homeManagerModules.crush # Declarative crushrc — github:LarsArtmann/crush-config (private)
    ../programs/rofi.nix # Rofi launcher — Sway backup WM only (niri uses DMS spotlight)
    # wlogout removed — DankMaterialShell provides power menu
    # swaylock module removed — DMS provides lock screen via dms ipc lock lock
    # swaylock-effects kept as package fallback in dms-lock wrapper
    ../../common/programs/zellij.nix # Zellij terminal multiplexer
    ../../common/programs/yazi.nix # Terminal file manager with Catppuccin theme
    ../../common/programs/zed.nix # Zed editor — shared cross-platform config
    ../desktop/niri-wrapped.nix # Niri scrollable-tiling compositor via niri-flake HM module
    # waybar.nix retired — DankMaterialShell replaces it entirely
    ../desktop/quickshell.nix # Quickshell desktop shell via DankMaterialShell
    ../desktop/crush-debug.nix # Error-to-agent launcher: failed units + sev1 -> headless crush fix pass (Mod+Ctrl+D)
  ];

  # Quickshell desktop shell — replaces Waybar, Dunst, Wlogout, polkit_gnome
  programs.systemnix-quickshell.enable = true;

  # Crush configuration — the crushrc itself is owned by the crush-config
  # repo (github:LarsArtmann/crush-config, private) via programs.crush-config.
  # The repo owns the renderer and the machine-independent set (provider key
  # wiring, glm-5.3-flash + glm-5.4 model declarations, gopls/oxlint
  # paths); ONLY host-coupled values live here: the host-managed golangci
  # wrapper command (exists only on this machine), the ai-meter endpoints and
  # the local llama.cpp chat entry. The qmd MCP is NOT wired
  # here anymore (2026-10-09): it is project-scoped to ~/projects/CV via
  # that repo's own .crushrc, so every other Crush session spawns without it.
  #
  # Secrets doctrine (unchanged): provider keys NEVER live in crush's auth
  # store (~/.local/share/crush/crush.json, machine-owned plaintext state
  # that agents can read; the 2026-08-18 leak class). They stay in sops
  # (secrets/crush.yaml) → /run/secrets → process memory at crushrc load
  # time (crush_key disables the provider when its key file is absent,
  # empty, or a PLACEHOLDER value — unprovisioned providers never reach the
  # picker).
  # hyper stays store-owned on purpose (OAuth refresh state,
  # self-rotating). NOTE: do not track a real "crush/crushrc" in the
  # ~/.config/crush dotfiles repo — it collides with this HM symlink.
  programs.crush-config = {
    enable = true;
    # Session reminders OFF (owner decision 2026-12-08): the PreToolUse
    # context lands in a tool RESULT, so it is re-sent in every later request
    # of the session until compaction (~40-60 tokens per turn) for a notice
    # read once — and the hook still forks once per tool call to discover it
    # has nothing to say. Removed, not shortened.
    sessionReminders = false;
    # secretsDir defaults to "/run/secrets" (the sops-nix render dir).
    golangciLintLspCommand = "$HOME/.local/bin/golangci-lint-lsp-wrapper";
    # ai-meter metering proxy (services.ai-meter on evo-x2): re-point the
    # OpenAI-compat providers at the loopback proxy so every crush call is
    # metered (attribution key = the runtime-minted client key, read per
    # session start). The providers are the proxy module's table,
    # services.ai-meter.crushRoutes (zai, gemini, synthetic), never a list
    # typed here: its assertion refuses a hosted upstream without a route.
    # Later statements WIN over the renderer's provider
    # adds, so these override base URL + key and RE-ENABLE the provider:
    # the meter key is an independent auth path, so a host may run the
    # meter without raw provider key files (crush_key disables
    # unprovisioned providers — these lines lift that). Models, prices
    # and everything else stay owned by the crush-config repo. gemini
    # rides the NATIVE genai transport through the proxy (genai.go
    # adapter, 2026-10-17 — NOT OpenAI-compat; the adapter handles the
    # protocol).
    extraRc = ''
      # Local llama.cpp chat brain (services.llama-chat): the same on-demand
      # socket InboxClean, paperless-triage and browser-history call. Declared
      # direct first so it survives a meter outage; the metered repoint below
      # overrides only when the proxy answers.
      ${crushLocalChatProvider}
      # Thinking lens over the same brain: the same served model id under a
      # second provider id, so picking llama-chat-thinking/<alias> in crush
      # returns reasoning while the plain lens above stays off (the commit
      # daemon and other budget-bound turns keep their 3-minute shape).
      ${crushLocalChatThinkingProvider}
      ${lib.optionalString aiMeterEnabled ''
        # Reachability gate: the proxy answers /health on its own port (live
        # 2026-11-27: 200 on 8107, admin plane on 8108). While the meter is
        # down the providers keep the direct URL and raw key that crush_key
        # gave them (unmetered, but alive) instead of every call failing on a
        # dead loopback port. `if` only: a failing statement aborts the WHOLE
        # config load.
        if [ -f /run/ai-meter-keys/crush ] && curl -fsS --max-time 2 -o /dev/null "http://127.0.0.1:${toString aiMeter.port}/health" 2>/dev/null; then
          ${crushMeteredRoutesRc}
          # Local chat brain through the meter too: same provider ids, so only
          # the base URL and auth path change (later statements win); both
          # lenses ride the one llama-chat upstream.
          ${crushLocalChatMeteredProvider}
          # Small slot (summarization/compaction), host-scoped and inside the
          # meter guard: an unset slot resolves from PICKER-PERSISTED store
          # state (crush load.go resolveSelectedModels — rc slot > store >
          # catalog default), which had drifted to hyper/deepseek-v4.1-flash
          # (charm-cloud OAuth, un-metered). Pinning zai's flash tier keeps
          # summarization cheap and non-thinking; it sits inside the meter
          # block so its base URL is the metered one whenever the meter is up.
          # Non-thinking is a wire fact, not a declaration: on v0.102.0 a
          # request built from the SMALL slot carries neither "thinking" nor
          # "reasoning_effort", whatever the slot line or the model
          # declaration says (captured for glm-4.7-flash with and without
          # --think; crush-config docs/testing.md "Wire capture").
          # The absence is crush's, not the model's: sent no thinking field,
          # z.ai reasons anyway (glm-4.7-flash spent reasoning tokens on all
          # five calls of 2026-12-14 whose usage was read; only an explicit
          # "thinking":{"type":"disabled"} got none), and it served that
          # model in 12 to 82 s per call where glm-5.3-flash answered in
          # about 4 s (ten and six calls, same door, same hour).
          # Large stays per-project (.crushrc slot lines; picker store elsewhere).
          model small zai/glm-4.7-flash
        else
          # Fallback observability (2026-12-16, the local-tracking wave):
          # this is the ONE unmetered path in the rc, the meter's /health
          # failed at session start and every provider keeps its direct URL
          # and raw key. One append per crush session into the user's state
          # dir; the file's tail answers "how long has traffic been
          # bypassing the meter". The `|| true` keeps a read-only or
          # missing state dir from aborting the whole rc load.
          printf '%s meter-down: providers kept direct URLs\n' "$(date -Is)" >> "$HOME/.local/state/crushrc-meter-fallback.log" 2>/dev/null || true
        fi
      ''}
    '';
  };

  # SSH hosts defined in common/programs/ssh-config.nix

  # D-Bus/GSettings dark mode — read by xdg-desktop-portal-gtk Settings interface,
  # which Chromium-based browsers (Helium) query for UI chrome theming on Wayland compositors.
  dconf.settings = {
    "org/gnome/desktop/interface" = {
      color-scheme = "prefer-dark";
    };
  };

  # Programs configuration
  programs = {
    # Ghostty terminal configuration (primary)
    ghostty = {
      enable = true;
      settings = {
        font-family = theme.font.mono;
        font-size = 16;
        theme = "Catppuccin Mocha";
        background-opacity = 0.85;
        confirm-close-surface = false;
        window-decoration = false;
        copy-on-select = false;
        mouse-hide-while-typing = true;
        clipboard-read = "allow";
        clipboard-write = "allow";
        keybind = [
          "alt+d=new_split:right"
          "shift+alt+d=new_split:down"
        ];
        # LOAD-BEARING: epoll, not ghostty's default io_uring. The kernel books a
        # thread parked in an io_uring completion wait as IO-stalled once its ring
        # has handled one request, disks idle or not, so every open terminal was a
        # full-time IO-stalled cgroup. Four monitor windows held system io PSI at
        # 40-65% for 20 h (2026-11-25 19:57 onward): the memory emergency guard kept
        # tripping Zone 6 and the deploy gate refused every deploy. Off-screen A/B
        # with ghostty 1.4.0 (2026-11-26): default backend ~60% cgroup io pressure,
        # epoll 0.00%. Needs a full ghostty restart after the deploy.
        async-backend = "epoll";
      };
    };

    # Kitty terminal configuration (backup)
    kitty = {
      enable = true;
      package = pkgs.kitty.overrideAttrs (old: {
        postInstall = (old.postInstall or "") + ''
          substituteInPlace $out/lib/kitty/kitty/constants.py \
            --replace "kitty_run_data.get('bundle_exe_dir')" "None  # Nix: use PATH lookup for GC resilience"
        '';
      });
      font = {
        name = theme.font.mono;
        size = 16;
      };
      themeFile = "Catppuccin-Mocha";
      settings = {
        bold_font = "auto";
        italic_font = "auto";
        bold_italic_font = "auto";
        background_opacity = "0.85";
        confirm_os_window_close = 0;
        update_check_interval = 0;
        enable_audio_bell = false;
        visual_bell_duration = "0.2";
        visual_bell_color = "#${colors.base0D}";
        window_alert_on_bell = true;
      };
    };

    # Foot terminal configuration (lightweight Wayland alternative)
    foot = {
      enable = true;
      settings = {
        main = {
          font = "${theme.font.mono}:size=12";
          dpi-aware = "yes";
          pad = "12x12";
          shell = "fish";
        };
        cursor = {
          style = "block";
          blink = "yes";
        };
        mouse = {
          hide-when-typing = "yes";
        };
        colors = {
          alpha = "0.95";
          background = "${colors.base00}";
          foreground = "${colors.base05}";
          # Catppuccin Mocha colors
          regular0 = "${colors.base03}"; # black
          regular1 = "${colors.base08}"; # red
          regular2 = "${colors.base0B}"; # green
          regular3 = "${colors.base0A}"; # yellow
          regular4 = "${colors.base0D}"; # blue
          regular5 = "${colors.base0F}"; # magenta
          regular6 = "${colors.base0C}"; # cyan
          regular7 = "${colors.subtext1}"; # white
          bright0 = "${colors.base04}"; # bright black
          bright1 = "${colors.base08}"; # bright red
          bright2 = "${colors.base0B}"; # bright green
          bright3 = "${colors.base0A}"; # bright yellow
          bright4 = "${colors.base0D}"; # bright blue
          bright5 = "${colors.base0F}"; # bright magenta
          bright6 = "${colors.base0C}"; # bright cyan
          bright7 = "${colors.subtext0}"; # bright white
        };
      };
    };
  };

  # Go/Rust/lint cache self-healing for a dead or absent USB cache SSD
  # (/mnt/buildcache for Go/JS/Python, /mnt/rust-cache for Rust).
  # Fish conf.d (runs BEFORE config.fish, in login AND interactive shells).
  # 2026-08-24: the original hand-written version probed writability with a
  # BARE `mkdir -p $val` — on the dead buildcache automount every probe
  # blocked for the full 10s x-systemd.device-timeout, and SDDM's login
  # chain (wayland-session -> fish --login, which inherits GOCACHE et al.
  # from /etc/profile.d/hm-session-vars.sh) spent ~40s in uninterruptible
  # sleep before niri ever started. display-watchdog restarted the display
  # manager at ~20s, bouncing every login back to SDDM (black-screen loop).
  # Probes must be SIGKILL-bounded: SIGTERM/coreutils default stays pending
  # until the kernel device-timeout releases the syscall; only SIGKILL
  # interrupts the autofs wait (TASK_KILLABLE) at the 1s bound.
  xdg.configFile."fish/conf.d/00-go-cache-guard.fish".text = ''
    # Probe each DISTINCT parent directory once, not each variable: on this
    # host eight cache vars point into /mnt/buildcache/* — per-var SIGKILL
    # probes cost ~1s each against a dead automount (9 vars ≈ 8s login, the
    # exact SDDM black-screen cost class). A dead dir is remembered and the
    # remaining vars under it redirect without re-probing.
    set -g __dead_cache_dirs
    function __cache_dir_alive -a dir
        if contains -- $dir $__dead_cache_dirs
            return 1
        end
        if timeout --signal=KILL 1 mkdir -p $dir 2>/dev/null; and timeout --signal=KILL 1 touch $dir/.cache-write-probe 2>/dev/null
            rm -f $dir/.cache-write-probe
            return 0
        end
        set -a __dead_cache_dirs $dir
        return 1
    end

    function __go_cache_redirect -a var fallback
        if not set -q $var
            return
        end
        set -l val $$var
        if __cache_dir_alive (dirname $val)
            return
        end
        echo "⚠ $var=$val is unwritable or unreachable (dead mount?) — redirecting to $fallback"
        set -gx $var $fallback
        timeout --signal=KILL 1 mkdir -p $fallback
    end

    # 2026-08-27: stale sessions carry UNEXPANDED '$HOME/...' env literals
    # (exported verbatim from nix print-dev-env attrs — Nix does not expand
    # $HOME in plain strings; the CV devshell GOPATH attr was the offender,
    # fixed at source). A literal's dirname is a RELATIVE '$HOME' path, so
    # the liveness probe above would mkdir it INTO the CWD and call it
    # alive — Go then writes './$HOME/.go/pkg/sumdb' junk next to every
    # module. Expand before probing.
    function __expand_literal_home -a var
        if set -q $var; and string match -q '*$HOME*' -- $$var
            echo "⚠ $var=$$var is an unexpanded literal — expanding"
            set -gx $var (string replace -a '$HOME' -- $HOME $$var)
        end
    end
    __expand_literal_home TMPDIR
    __expand_literal_home GOCACHE
    __expand_literal_home GOMODCACHE
    __expand_literal_home GOLANGCI_LINT_CACHE
    __expand_literal_home CARGO_HOME
    __expand_literal_home PIP_CACHE_DIR
    __expand_literal_home SCCACHE_DIR
    __expand_literal_home npm_config_cache
    __expand_literal_home PLAYWRIGHT_BROWSERS_PATH
    __expand_literal_home GOPATH

    # Fallback targets live on the /tmp tmpfs (48G cap), NEVER in $HOME:
    # the 2026-08-16 outage era silently wrote ~40G of cache trees into
    # ~/tmp (the user's general scratch dir — opaque pollution), pinned
    # them via root snapshots (cleanup didn't free df for weeks), and
    # churned the QLC NVMe whose SLC exhaustion caused the crash era.
    # tmpfs fallback keeps builds WORKING during an outage while making
    # the cost honest (RAM, capped — ENOSPC there fails builds loudly),
    # wiped on reboot, invisible to snapshots. buildcache-usb-recovery
    # additionally rm -rf's /tmp/bc-fallback after a successful remount.
    __go_cache_redirect TMPDIR /tmp
    __go_cache_redirect GOCACHE /tmp/bc-fallback/go-cache
    __go_cache_redirect GOMODCACHE /tmp/bc-fallback/go-mod
    __go_cache_redirect GOLANGCI_LINT_CACHE /tmp/bc-fallback/go-lint
    # 2026-08-24 follow-up: the login chain inherits EVERY dead-mount cache
    # var from hm-session-vars.sh, not just the Go ones — an unprobed var
    # still blocks the full device-timeout per lookup during login
    # (docs/status/2026-08-24_08-00_sddm §b.1).
    __go_cache_redirect CARGO_HOME /tmp/bc-fallback/cargo
    __go_cache_redirect PIP_CACHE_DIR /tmp/bc-fallback/pip
    __go_cache_redirect SCCACHE_DIR /tmp/bc-fallback/sccache
    __go_cache_redirect npm_config_cache /tmp/bc-fallback/npm
    __go_cache_redirect PLAYWRIGHT_BROWSERS_PATH /tmp/bc-fallback/playwright
  '';

  home = {
    enableNixpkgsReleaseCheck = false;

    # Build caches moved to the USB SSD (/mnt/buildcache) — keeps ephemeral
    # build churn off the QLC NVMe (SLC cache exhaustion) and out of tmpfs
    # (RAM pressure). Managed by modules/nixos/services/buildcache.nix.
    # GOCACHE is content-hash verified by go itself; corruption from
    # data=writeback + no PLP just triggers a rebuild.
    # Note: gopls stays on NVMe (~/.cache/gopls) — LSP is latency-sensitive;
    # ~/.cache/nix stays on NVMe — touched on every nix eval.
    file = {
      ".cache/goimports".source = config.lib.file.mkOutOfStoreSymlink "/mnt/buildcache/goimports";
      ".cache/go".source = config.lib.file.mkOutOfStoreSymlink "/mnt/buildcache/go";
      ".cache/go-build".source = config.lib.file.mkOutOfStoreSymlink "/mnt/buildcache/go-build";
      # The three Go caches are HM out-of-store symlinks into the buildcache
      # mount again (2026-11-29, owner directive: /mnt/buildcache is THE
      # standard Go cache for every project). The 2026-11-05 detour mounted
      # Samsung subvols AT these paths (hot-user-caches); it is fully
      # reversed in the same change here, in hot-user-caches.nix and in
      # disko/samsung-tlc.nix, because a symlink at a path that also has a
      # mount unit makes systemd canonicalize the unit INTO the buildcache
      # autofs (mnt-buildcache-go\x2dbuild.automount, the 2026-09-20 exit-4
      # class). Env-less processes are covered by the symlinks; the session
      # env keeps explicit GOCACHE/GOMODCACHE/GOLANGCI_LINT_CACHE values for
      # the direnv/fish guards to probe.
      ".cache/go-mod".source = config.lib.file.mkOutOfStoreSymlink "/mnt/buildcache/go-mod";
      ".cache/golangci-lint".source = config.lib.file.mkOutOfStoreSymlink "/mnt/buildcache/golangci-lint";
      # pnpm 11 ignores npm_config_* env vars AND .npmrc for store-dir, so the
      # store is redirected via symlink at its default location instead —
      # mechanism-independent, survives pnpm config-scheme changes.
      ".local/share/pnpm/store".source = config.lib.file.mkOutOfStoreSymlink "/mnt/buildcache/pnpm-store";
      # 2026-09-22 cache-fallback sweep (task queue, storage domain): env-less
      # processes fall back to the DEFAULT cache locations on the QLC NVMe —
      # same class as the go-build symlink above. pnpm's dlx/metadata cache
      # (~/.cache/pnpm — pnpm ignores npm_config_cache for everything except
      # the store), its state file (~/.local/state/pnpm), and cargo's registry
      # (~/.cargo/registry — used when CARGO_HOME is absent; converges onto
      # the SAME registry the env'd cargo already populates) are symlinked.
      # Real-dir occupants are removed by the activation block below
      # (rebuildable cache data only). 2026-10-06: cargo's registry now lives
      # on the dedicated Rust cache SSD (/mnt/rust-cache), not /mnt/buildcache.
      ".cache/pnpm".source = config.lib.file.mkOutOfStoreSymlink "/mnt/buildcache/pnpm-cache";
      ".local/state/pnpm".source = config.lib.file.mkOutOfStoreSymlink "/mnt/buildcache/pnpm-state";
      ".cargo/registry".source = config.lib.file.mkOutOfStoreSymlink "/mnt/rust-cache/cargo/registry";
      # 2026-10-10 (task queue): env-less npm falls back to its DEFAULT cache
      # location ~/.npm on the QLC NVMe (npm_config_cache only reaches
      # processes with the session env) — the last real-dir fallback from the
      # 2026-09-22 sweep (51M stale since May 30). The mount-side target is a
      # pre-existing buildcacheDirs entry the weekly gc already prunes via
      # `npm cache verify`; a dead-mount real-dir occupant is reaped via
      # scripts/lib/buildcache-reap-names.sh (.npm in BUILDCACHE_REAP_HOME_DIRS).
      ".npm".source = config.lib.file.mkOutOfStoreSymlink "/mnt/buildcache/npm";

      # golangci-lint-lsp wrapper — pins the lint cache to /mnt/buildcache but
      # falls back to /tmp/bc-fallback/go-lint when the mount is dead (the
      # same tmpfs fallback target the fish 00-go-cache-guard redirects
      # GOLANGCI_LINT_CACHE to; SIGKILL-bounded so a wedged automount can
      # never hang the LSP launch). 2026-10-10: the fallback moved off
      # ~/tmp/go-lint — QLC NVMe churn with no gc coverage — onto the tmpfs
      # fallback the recovery unit's step-6 sweep reclaims after remount;
      # buildcache-gc trims the legacy tree. Replaces the stray hand-copied wrapper
      # that pinned $HOME/tmp/golangci-lint-cache UNCONDITIONALLY and grew
      # ~900M of lint cache on the QLC NVMe even while the buildcache was
      # healthy. Referenced by the HM crushrc (golangci_lint_ls LSP).
      ".local/bin/golangci-lint-lsp-wrapper".text = ''
        #!/usr/bin/env bash
        set -euo pipefail

        pick_cache() {
          local candidate="''${GOLANGCI_LINT_CACHE:-/home/lars/.cache/golangci-lint}"
          if timeout --signal=KILL 1 mkdir -p "$candidate" 2>/dev/null \
            && timeout --signal=KILL 1 touch "$candidate/.cache-write-probe" 2>/dev/null; then
            rm -f "$candidate/.cache-write-probe"
            printf '%s' "$candidate"
            return 0
          fi
          candidate="/tmp/bc-fallback/go-lint"
          mkdir -p "$candidate"
          printf '%s' "$candidate"
        }

        CACHE_ROOT="$(pick_cache)"
        export GOLANGCI_LINT_CACHE="$CACHE_ROOT"
        # The ANALYSIS cache is per-PROCESS (2026-11-04 docs-gates root
        # cause: the shared persistent analysis dir kept stale diagnostics
        # for moved/deleted files across lsp_restart — clearing the dirs
        # was the only cure — and concurrent langservers cross-
        # contaminated each other's repos). A fresh dir per launch keeps
        # within-session speed and makes every restart cold, so the ghost
        # class cannot survive it. Crashed sessions leave their dir; the
        # launch sweep reclaims session dirs older than 48h (a long-lived
        # server is never swept out from under itself).
        ANALYSIS_PARENT="''${CACHE_ROOT}-analysis"
        mkdir -p "$ANALYSIS_PARENT"
        find "$ANALYSIS_PARENT" -maxdepth 1 -name 'session-*' -mmin +2880 -exec rm -rf {} + 2>/dev/null || true
        export GOLANGCI_LINT_ANALYSIS_CACHE="$(mktemp -d "$ANALYSIS_PARENT/session-XXXXXX")"

        exec golangci-lint-langserver "$@"
      '';
      ".local/bin/golangci-lint-lsp-wrapper".executable = true;

      # nix flake-update/lock attribution shim (nix-international-telephony#6,
      # 2026-12-02): ~/.local/bin/nix shadows the system nix via the
      # sessionPath prepend above and appends ONE line (timestamp, pid, cwd,
      # argv, six-level pid:comm:args parent chain) per `nix flake update|lock`
      # call to ~/.local/state/nix-flake-update.log — the forensics trail for
      # the unattributed lock-sweeper waves — then execs the real nix found on
      # PATH (fallback /run/current-system/sw/bin/nix). Log failures are
      # swallowed and every non-matching call passes through untouched, so the
      # wrapper can never break a nix call; unlike the REMOVED 2026-10-14
      # no-heavy-builds shim it gates nothing. Reversible by dropping
      # ~/.local/bin from PATH (remove the sessionPath entry or this block).
      ".local/bin/nix".text = ''
        #!/usr/bin/env bash
        set -u

        log_file="''${HOME:-}/.local/state/nix-flake-update.log"

        log_invocation() {
          local ts argv chain p ppid comm args i
          ts="$(date --iso-8601=seconds)" || return 0
          argv="$*"
          argv="''${argv//$'\n'/ }"
          chain=""
          p="$$"
          i=0
          while [ "$i" -lt 6 ]; do
            comm="$(cat "/proc/$p/comm" 2>/dev/null)" || break
            args="$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)" || args=""
            args="''${args% }"
            args="''${args//$'\n'/ }"
            [ "''${#args}" -gt 200 ] && args="''${args:0:200}"
            chain="$chain ''${p}:''${comm}:''${args}"
            ppid="$(awk -F':' '/^PPid/{gsub(/ |\t/, "", $2); print $2}' "/proc/$p/status" 2>/dev/null)" || break
            [ -n "$ppid" ] || break
            p="$ppid"
            i=$((i + 1))
          done
          mkdir -p "''${log_file%/*}" 2>/dev/null || true
          printf '%s pid=%s cwd=%s argv=[%s] chain=[%s ]\n' "$ts" "$$" "$PWD" "$argv" "$chain" >> "$log_file" 2>/dev/null || true
        }

        argv=("$@")
        n="''${#argv[@]}"
        i=0
        while [ "$i" -lt "$n" ]; do
          case "''${argv[$i]}" in
            -*) i=$((i + 1)) ;;
            *) break ;;
          esac
        done
        if [ "''${argv[$i]:-}" = "flake" ] && { [ "''${argv[$((i + 1))]:-}" = "update" ] || [ "''${argv[$((i + 1))]:-}" = "lock" ]; }; then
          log_invocation "$@" || true
        fi

        self="$(readlink -f "$0" 2>/dev/null)"
        real_nix="/run/current-system/sw/bin/nix"
        if [ -n "$self" ]; then
          while IFS= read -r dir; do
            [ -n "$dir" ] || continue
            [ -x "$dir/nix" ] || continue
            cand="$(readlink -f "$dir/nix" 2>/dev/null)" || continue
            if [ "$cand" != "$self" ]; then
              real_nix="$dir/nix"
              break
            fi
          done < <(printf '%s\n' "''${PATH:-}" | tr ':' '\n')
        fi
        exec "$real_nix" "$@"
      '';
      ".local/bin/nix".executable = true;
    };
    # Jan AI (v0.8.x, Tauri): data folder on /data. Jan reads `data_folder`
    # from settings.json (set to /data/ai/models/jan) and rejects model paths
    # outside the data folder — so the 92G llama.cpp model tree lives INSIDE
    # it at <data>/llamacpp/models (moved from /data/llamacpp-models on
    # 2026-09-06; a compat symlink keeps the old path working). The default
    # ~/.local/share/Jan/data path is symlinked too, so a settings reset
    # still lands on /data. The activation also migrates a fresh real-dir
    # data folder onto /data and removes the stray manually-copied
    # ~/.local/bin/jan (AppImage binary; fails on NixOS stub-ld) so the
    # nixpkgs FHS-wrapped jan wins on PATH.
    # Cache-fallback convergence (2026-09-22 sweep, storage domain): reap the
    # real dirs occupying the buildcache fallback paths BEFORE HM's
    # checkLinkTargets would abort on "Existing file ... in the way"
    # (buildcache-usb-recovery reap discipline: rebuildable cache data only,
    # rm not trash — trash would write them to the NVMe .Trash). Names come
    # from the single source scripts/lib/buildcache-reap-names.sh — the FULL
    # set (go + pnpm + cargo), so this loop cannot drift from the deploy.sh
    # and buildcache-usb-recovery reaps. Targets on the mount are pre-created
    # so the symlinks never dangle. Skipped cleanly when the buildcache SSD
    # is absent (deploy.sh's unconditional pre-switch reap converges then).
    # mountpoint MUST be the absolute store path: the HM activation PATH
    # carries no util-linux, so a bare `mountpoint` exited 127 on every
    # activation since 2026-09-22 — silently disabling the pre-creates AND
    # the reaps (any reappearing real dir would abort checkLinkTargets and
    # fail home-manager-lars → exit-4 activation class; found 2026-10-07).
    activation.migrate-buildcache-fallback-caches = lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
      # Real-filesystem gate (2026-12-01). An armed automount point IS a
      # mount point (autofs): `mountpoint -q` answered yes for an absent
      # cache SSD, and the first mkdir then died on the autofs trigger
      # ("No such device"; home-manager-lars.service failed at the 03:46 boot
      # of 2026-12-01). Read the fstype of the top-most mount from
      # /proc/self/mountinfo: a text read never walks into an autofs trigger.
      fs_type_at() {
        awk -v t="$1" '$5 == t { f = ""; for (i = 6; i < NF; i++) if ($i == "-") { f = $(i + 1); break } } END { print f }' /proc/self/mountinfo
      }
      mounted_real() {
        local t
        # dead-guard-ok: awk prints nothing (exit 0) when no mount matches,
        # and that IS the "not mounted" answer the test below handles. Every
        # caller runs this function inside an `if` condition, where errexit
        # is ignored in the whole body, so a failed read degrades the same
        # way (proven with bash 2026-12-07).
        t=$(fs_type_at "$1") # dead-guard-ok
        [ -n "$t" ] && [ "$t" != "autofs" ]
      }
      if mounted_real /mnt/buildcache; then
        mkdir -p /mnt/buildcache/pnpm-cache /mnt/buildcache/pnpm-state
      fi
      if mounted_real /mnt/rust-cache; then
        mkdir -p /mnt/rust-cache/cargo/registry
      fi
      if mounted_real /mnt/buildcache || mounted_real /mnt/rust-cache; then
        # chmod before rm (2026-10-28 boot review): go writes its toolchain
        # trees under ~/.cache/gomod with read-only dirs (0555) — `go` sets
        # them itself — and rm -rf as the OWNER cannot unlink inside a 0555
        # dir. The unguarded rm aborted the whole activation on EPERM every
        # boot (home-manager-lars 5-restart fail-loop → start-limit-hit,
        # live 2026-10-28 00:43), leaving the user environment stale.
        # chmod -R u+w on our OWN cache dirs is always safe pre-reap.
        for d in ${lib.concatStringsSep " " reapNames.cacheDirs}; do
          if [ -e "$HOME/.cache/$d" ] && [ ! -L "$HOME/.cache/$d" ]; then
            # 2026-11-07: a systemd mount (hot-user-caches go-build class) is
            # NOT a removable fallback — rm -rf would wipe the mounted cache
            # contents then EBUSY-abort, which start-limit-killed this unit
            # at every boot since the 11-05 cutover (live 01:09 2026-11-07).
            if ${pkgs.util-linux}/bin/mountpoint -q -- "$HOME/.cache/$d"; then
              echo "migrated buildcache fallback: $HOME/.cache/$d is a mountpoint — leaving it"
            else
              chmod -R u+w -- "$HOME/.cache/$d" 2>/dev/null || true
              rm -rf -- "$HOME/.cache/$d"
              echo "migrated buildcache fallback: removed real dir $HOME/.cache/$d (HM symlink replaces it)"
            fi
          fi
        done
        for d in ${lib.concatStringsSep " " reapNames.homeRelDirs}; do
          if [ -e "$HOME/$d" ] && [ ! -L "$HOME/$d" ]; then
            if ${pkgs.util-linux}/bin/mountpoint -q -- "$HOME/$d"; then
              echo "migrated buildcache fallback: $HOME/$d is a mountpoint — leaving it"
            else
              chmod -R u+w -- "$HOME/$d" 2>/dev/null || true
              rm -rf -- "$HOME/$d"
              echo "migrated buildcache fallback: removed real dir $HOME/$d (HM symlink replaces it)"
            fi
          fi
        done
      fi
    '';

    activation.jan-data-link = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      JAN_DATA="$HOME/.local/share/Jan/data"
      JAN_TARGET="/data/ai/models/jan"
      JAN_LEGACY="$HOME/.config/Jan/data"
      JAN_STRAY_BIN="$HOME/.local/bin/jan"
      if [ -d "$JAN_TARGET" ]; then
        $DRY_RUN_CMD mkdir -p "$(dirname "$JAN_DATA")"
        if [ ! -L "$JAN_DATA" ] && [ -e "$JAN_DATA" ]; then
          if [ ! -e "$JAN_TARGET" ] || [ -z "$(ls -A "$JAN_TARGET" 2>/dev/null)" ]; then
            $DRY_RUN_CMD mv "$JAN_DATA" "$JAN_TARGET"
          fi
        fi
        if [ ! -e "$JAN_DATA" ] || [ -L "$JAN_DATA" ]; then
          $DRY_RUN_CMD ln -sfn "$JAN_TARGET" "$JAN_DATA"
        fi
        if [ -L "$JAN_LEGACY" ]; then
          $DRY_RUN_CMD rm -f "$JAN_LEGACY"
        fi
      fi
      if [ -f "$JAN_STRAY_BIN" ] && [ ! -L "$JAN_STRAY_BIN" ]; then
        $DRY_RUN_CMD rm -f "$JAN_STRAY_BIN"
      fi
    '';

    # Signal Desktop theme (declarative). The renderer reads `themeSetting`
    # via IPC from the Electron main process, and the main process reads
    # `ephemeral.json` FIRST (upstream settingsChannel.main.ts
    # EPHEMERAL_NAME_MAP + main.main.ts getThemeSetting; verified against the
    # deployed 8.25.0 bundle) — so this file IS the live-authoritative theme
    # store, even though other settings live in the SQLCipher items table.
    # Signal rewrites ephemeral.json at runtime (window geometry etc.), so we
    # jq-MERGE the key instead of symlinking, and skip while Signal is running
    # (it would overwrite the file on exit). Valid values: light/dark/system.
    # Chat color is NOT declaratively configurable: the ChatColorPicker writes
    # per-conversation `conversationColor` rows into the encrypted
    # conversations store — set it once in the UI (green presets: forest,
    # wintergreen, basil, sea, lagoon).
    activation.signal-theme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      SIGNAL_THEME="dark"
      SIGNAL_EPHEMERAL="$HOME/.config/Signal/ephemeral.json"
      if [ -d "$HOME/.config/Signal" ]; then
        if ${pkgs.procps}/bin/pgrep -x signal-desktop >/dev/null 2>&1; then
          echo "signal-theme: signal-desktop is running, skipping (it would overwrite ephemeral.json on exit)"
        else
          if [ -f "$SIGNAL_EPHEMERAL" ]; then
            $DRY_RUN_CMD ${pkgs.jq}/bin/jq --arg t "$SIGNAL_THEME" '.["theme-setting"] = $t' \
              "$SIGNAL_EPHEMERAL" > "$SIGNAL_EPHEMERAL.tmp" \
              && $DRY_RUN_CMD mv "$SIGNAL_EPHEMERAL.tmp" "$SIGNAL_EPHEMERAL"
            rm -f "$SIGNAL_EPHEMERAL.tmp"
          else
            # Fresh profile: Signal creates the file on first launch; seed it.
            $DRY_RUN_CMD ${pkgs.jq}/bin/jq -n --arg t "$SIGNAL_THEME" \
              '{"theme-setting": $t}' > "$SIGNAL_EPHEMERAL"
          fi
        fi
      fi
    '';

    # NixOS-specific session variables
    # ~/.local/bin on PATH — replaces the uv-installer boilerplate
    # (~/.local/bin/env + env.fish + fish conf.d/uv.env.fish, removed
    # 2026-09-16). Prepend semantics preserved: local overrides system.
    sessionPath = [ "${config.home.homeDirectory}/.local/bin" ];
    sessionVariables = {
      # Build caches on the USB SSD — run nix run .#migrate-buildcache BEFORE
      # the first deploy so the target dirs exist and the symlinked sources
      # (~/.cache/goimports, ~/.cache/go) have been moved aside.
      # The Go caches are back on the USB buildcache (2026-11-29, owner
      # directive: /mnt/buildcache is THE standard Go cache for every
      # project; the 2026-11-05 Samsung detour is reversed). Explicit values
      # so the direnv/fish dead-mount guards keep probing the SAME vars.
      GOCACHE = "/mnt/buildcache/go-build";
      GOMODCACHE = "/mnt/buildcache/go-mod";
      GOLANGCI_LINT_CACHE = "/mnt/buildcache/golangci-lint";
      PIP_CACHE_DIR = "/mnt/buildcache/pip";
      PLAYWRIGHT_BROWSERS_PATH = "/mnt/buildcache/playwright";
      # npm reads npm_config_* env vars as .npmrc settings. pnpm 11 does NOT
      # (see the pnpm store symlink above) — its metadata cache only.
      npm_config_cache = "/mnt/buildcache/npm";

      # go-taskqueue: `tq` CLI operates on the systemd pool's journal
      # (services.tq-agent-pool) — tq stats / dlq / tail / rescue just work.
      TQ_DB = "/mnt/pool/services/tq/tq.db";

      # ── Cache-key unification (2026-08-15; docs/planning/2026-08-15_21-23_SMART-BUILDCACHE-OVERHAUL.md) ──
      # The build cache grew 2-3x because identical packages were compiled
      # under multiple cache keys. GOEXPERIMENT below collapses it to ONE key.
      #
      # GOTOOLCHAIN=local was REMOVED 2026-09-29 (user decision): shells use
      # Go's default "auto" again. The 2026-09-17 go 1.27.1 ecosystem wave
      # made "local" fail LOUDLY on every floor-ahead repo in plain shells
      # (mr-sync, clean-wizard, the CV hold class); "auto" downloads the
      # demanded toolchain instead. Watch the build cache for toolchain-key
      # forks when floors next run ahead (2026-08-15 incident class: 15k
      # duplicate entries in one day). Nix builds stay pinned regardless:
      # buildGoModule always runs with GOTOOLCHAIN=local.
      # GOEXPERIMENT=jsonv2: gates only the encoding/json/v2 package's
      # availability — v1 output is byte-identical (70 repos already compile
      # their deps under this flag; verified on go1.26.5: WITHOUT the flag,
      # importing json/v2 is a hard build error). Machine-wide setting gives
      # all 162 repos one X: flag-set → one cache branch. Repos must still
      # carry the flag THEMSELVES for other contributors (17 satellites are
      # broken — TODO_LIST sweep item). Drop this var when Go graduates the
      # experiment out of GOEXPERIMENT (unknown experiment = loud build error).
      GOEXPERIMENT = "jsonv2";

      # Rust: sccache = content-addressed GLOBAL compile cache (cross-project
      # hits — project B's serde is a HIT, rustc never runs), hard LRU cap
      # cargo lacks, ends per-project target/ duplication growth. Nix builds
      # unaffected (sandboxed, no env). Dir creation + GC: buildcache module.
      RUSTC_WRAPPER = "sccache";
      SCCACHE_DIR = "/mnt/rust-cache/sccache";
      SCCACHE_CACHE_SIZE = "32G";
      # CARGO_HOME since 2026-08-17: was the @cargo NVMe subvolume (snapshot-
      # excluded via automount). With the subvolume retired, the registry/git
      # churn moves here — same off-NVMe doctrine as GOCACHE/GOMODCACHE.
      # Seeded at migration from ~/.cargo (registry, git, advisory dbs, bin,
      # credentials.toml). Env'd cargo (session vars present) writes to
      # CARGO_HOME here; env-less cargo (CARGO_HOME absent) falls back to
      # ~/.cargo/registry, which the 2026-09-22 HM symlink sweep redirects
      # onto this same registry on the mount.
      # 2026-10-06: moved from /mnt/buildcache to the dedicated Rust cache SSD
      # (/mnt/rust-cache) - see modules/nixos/services/rust-cache.nix.
      CARGO_HOME = "/mnt/rust-cache/cargo";

      # Rust parallelism caps (2026-11-25, crashes #64 + #65). Both cuts hit
      # while agent sessions ran cargo/nextest batteries at the default job
      # count (32 logical CPUs here): 32 concurrent rustc took Tctl from 50
      # to 98 C in 30 s and pinned the USB rust-cache SSD at 100 % busy for
      # minutes; nextest then ran up to 32 test processes x 32 threads
      # (load1 1000+). Env caps reach every cargo of this user, including
      # `nix develop -c cargo ...`: the devshell puts its own cargo in front
      # of the PATH-shim cargo-gate, so that start gate never sees those
      # builds (live-verified 2026-11-25). Nix sandbox builds are not
      # affected (nix `cores` bounds them). One-off override:
      # `CARGO_BUILD_JOBS=32 cargo build ...` or `cargo build -j 32`.
      CARGO_BUILD_JOBS = "12";
      RUST_TEST_THREADS = "8";
      NEXTEST_JOBS = "8";
      NEXTEST_TEST_THREADS = "8";

      # Wayland specific
      MOZ_ENABLE_WAYLAND = "1";
      QT_QPA_PLATFORM = "wayland";
      NIXOS_OZONE_WL = "1";

      # Dark mode preference - respected by many apps and browsers
      GTK_THEME = "${theme.gtkThemeName}:dark";
      # NO QT_STYLE_OVERRIDE here: this mkForce "kvantum" (2026-04-28) beat
      # the qt.style = "fusion" setting from the 2026-08-18 polkit-crash fix
      # at every layer — the session ran with an UNRESOLVABLE style override
      # (no kvantum package was ever deployed; Qt silently fell back) while
      # the config claimed fusion. Qt style selection belongs to the
      # qt.platformTheme/style block below, nothing else.

      # Cursor theme for Wayland compositors
      # Cursor size is determined by the cursor theme's built-in sizes
      # Bibata has XL size (96px) built-in
      XCURSOR_THEME = theme.cursorTheme;

      # Fallback for X11 applications (rarely used)
      XCURSOR_SIZE = toString theme.cursorSize;
    };

    # NixOS-specific packages
    packages = [
      # GUI Tools
      pkgs.pwvucontrol # Native PipeWire volume control (GTK, Rust)
      pkgs.mpv # Media player — default for audio MIME types (see mimeApps below)
      pkgs.signal-desktop # Secure messaging application
      pkgs.spotify # Music streaming (unfree — flake-level allowUnfree covers it)

      # AI Tools
      pkgs.jan # Local AI assistant — nixpkgs FHS-wrapped Tauri app (data → /data/ai/models/jan via activation)

      # XL Cursor theme for TV viewing (2 meters away)
      pkgs.bibata-cursors

      # Development tools
      pkgs.cargo # Rust package manager
      pkgs.rustc # Rust compiler
      pkgs.rustfmt # Rust code formatter
      pkgs.clippy # Rust linter
      pkgs.rust-analyzer # Rust language server
      pkgs.sccache # Rust/C compile cache — global, content-addressed, 32G LRU (see sessionVariables)
      pkgs.gitui # Terminal UI for git

      # Memory-limited + I/O-throttled dev commands — wrap go/cargo/pnpm with
      # cgroup MemoryMax (prevents OOM on Strix Halo under GPUActive pressure)
      # and BFQ I/O scheduling BE/7 + Nice=10 (prevents QLC NAND I/O storms
      # from starving the desktop — fixes Helium 3 FPS video drops during
      # build storms). Usage: go-test-memlimit ./..., cargo-build-memlimit --release
      (wrapWithMemoryLimit pkgs {
        name = "go-test";
        maxMemory = "4G";
        command = lib.getExe pkgs.go_1_27;
        extraArgs = [ "test" ];
      })
      (wrapWithMemoryLimit pkgs {
        name = "go-build";
        maxMemory = "4G";
        command = lib.getExe pkgs.go_1_27;
        extraArgs = [ "build" ];
      })
      (wrapWithMemoryLimit pkgs {
        name = "cargo-test";
        maxMemory = "8G";
        command = lib.getExe pkgs.cargo;
        extraArgs = [ "test" ];
      })
      (wrapWithMemoryLimit pkgs {
        name = "cargo-build";
        maxMemory = "8G";
        command = lib.getExe pkgs.cargo;
        extraArgs = [ "build" ];
      })
      (wrapWithMemoryLimit pkgs {
        name = "pnpm-test";
        maxMemory = "4G";
        command = lib.getExe pkgs.pnpm;
        extraArgs = [ "test" ];
      })

      # Cursor themes
      pkgs.adwaita-icon-theme
      pkgs.hicolor-icon-theme

      # GTK Theming
      pkgs.catppuccin-gtk
      pkgs.papirus-icon-theme
      pkgs.libsForQt5.qt5ct
      pkgs.qt6.qtbase

      # System Tools
      # Note: xdg-utils moved to base.nix for cross-platform consistency

      # Desktop packages
      # Note: ghostty managed by programs.ghostty above — don't add to packages
      # Note: kitty managed by programs.kitty above — don't add to packages
      # Note: cliphist CLI in base.nix (manual use only, service retired — DMS manages clipboard)
      pkgs.libnotify
      pkgs.swappy
      pkgs.playerctl
      pkgs.brightnessctl
      pkgs.ddcutil
      pkgs.wl-clipboard # Wayland clipboard utilities (wl-copy, wl-paste)
      pkgs.gawk # Text processing
      # pamu2fcfg: enroll a security key for the DMS lock screen's key-only
      # PAM service (modules/nixos/desktop/dms-lock-pam.nix). Auth stays off
      # in quickshell.nix until ~/.config/Yubico/u2f_keys exists.
      pkgs.pam_u2f

      # macOS-style opener that works locally AND over SSH
      # (defined in the let block above)
      openCommand
    ];
  };

  # blueman-applet autostart (xdg-autostart-generator: Restart=no) starts with
  # graphical-session.target, before the compositor's display exists, and
  # Gtk dies at once ("'NoneType' object has no attribute
  # 'prepend_search_path'"): 20 of 20 starts from 2026-11-22 to 11-28 ended
  # in that traceback, the unit sat failed until the next deploy reset it (a
  # permanent member of the health-check popups), and the tray icon never
  # ran. Started once the session is up, the applet runs (10 s probe,
  # 2026-11-29). The generator unit cannot be edited in place; this drop-in
  # is read on top of it (live-verified: DropInPaths names it) and lets the
  # applet retry until the display exists.
  xdg.configFile."systemd/user/app-blueman@autostart.service.d/10-retry-until-display.conf".text = ''
    [Unit]
    # The first attempts of a login race the compositor; give them two minutes.
    StartLimitIntervalSec=120
    StartLimitBurst=24

    [Service]
    Restart=on-failure
    RestartSec=5s
  '';

  # Nightly go-cqrs-lite benchmark gate (2026-09-21, T18b follow-up):
  # verifies the committed benchmark baseline inside a quiet window. The
  # wrapped gate refuses loud machines (load + noise gates) and never
  # re-pins on its own; logs land in /var/tmp/cqrs-nightly/<UTC-date>.log.
  # go_1_27 rides the unit PATH because the repo's go.work floor is 1.27.1
  # and systemd user units do not inherit the dev shell's toolchain.
  systemd.user.services.go-cqrs-nightly-bench = {
    Unit = {
      Description = "go-cqrs-lite nightly benchmark gate (verification vs committed baseline)";
    };
    Service = {
      Type = "oneshot";
      # Exit 3 is quiet-window-run's "no quiet window before the deadline":
      # the bench was SKIPPED on a loud night (load never under 5), not
      # failed. It ended 4 of 7 nights that way and none since 11-21 ran.
      SuccessExitStatus = 3;
      # The script's own deadline is 3 h; the bound covers the bench after it.
      TimeoutStartSec = "4h";
      ExecStart =
        let
          nightlyBench = pkgs.writeShellApplication {
            name = "go-cqrs-nightly-bench";
            runtimeInputs = [
              pkgs.go_1_27
              pkgs.git
              pkgs.coreutils
            ];
            text = ''
              exec "$HOME/projects/go-cqrs-lite/scripts/nightly-bench.sh"
            '';
          };
        in
        "${nightlyBench}/bin/go-cqrs-nightly-bench";
    };
  };
  systemd.user.timers.go-cqrs-nightly-bench = {
    Unit = {
      Description = "Nightly go-cqrs-lite benchmark gate";
    };
    Timer = {
      OnCalendar = "03:00";
      Persistent = true;
      RandomizedDelaySec = "30m";
    };
    Install = {
      WantedBy = [ "timers.target" ];
    };
  };

  # Website-fleet timers (canonical since 2026-10-31; before, these were
  # hand-symlinked into ~/.config/systemd/user/timers.target.wants/ and any
  # home-manager switch wiped them). Scripts live in the vision-review-agent
  # checkout; the wrappers give the units their runtime deps.
  systemd.user.services.site-monitor = {
    Unit = {
      Description = "HTTP+TLS monitor for lars.software site fleet";
    };
    Service = {
      Type = "oneshot";
      ExecStart =
        let
          siteMonitor = pkgs.writeShellApplication {
            name = "site-monitor";
            runtimeInputs = [
              pkgs.curl
              pkgs.openssl
              pkgs.libnotify
              pkgs.coreutils
            ];
            text = ''
              exec "$HOME/projects/vision-review-agent/scripts/site-monitor.sh"
            '';
          };
        in
        "${siteMonitor}/bin/site-monitor";
      # Set to a healthchecks.io-style URL for the off-machine dead-man's
      # switch (the script pings it on every clean run).
      Environment = [ "SITE_MONITOR_PING_URL=" ];
    };
  };
  systemd.user.timers.site-monitor = {
    Unit = {
      Description = "Hourly site fleet monitor";
    };
    Timer = {
      OnCalendar = "hourly";
      Persistent = true;
    };
    Install = {
      WantedBy = [ "timers.target" ];
    };
  };

  systemd.user.services.fleet-review = {
    Unit = {
      Description = "Monthly capture+review cycle for the 17-site fleet";
    };
    Service = {
      Type = "oneshot";
      TimeoutStartSec = "2h";
      ExecStart =
        let
          fleetReview = pkgs.writeShellApplication {
            name = "fleet-review";
            runtimeInputs = [
              pkgs.bash
              pkgs.coreutils
              pkgs.findutils
              pkgs.gnugrep
              pkgs.gawk
              pkgs.jq
              pkgs.python3
            ];
            text = ''
              exec "$HOME/projects/vision-review-agent/scripts/review-fleet.sh"
            '';
          };
        in
        "${fleetReview}/bin/fleet-review";
      # The review binary is the Nix-built package the system unit runs
      # (see `visionreviewd` above). review-fleet.sh reads VISIONREVIEWD_BIN
      # and skips its source-mtime freshness check for it: its old default,
      # a binary inside the checkout, no longer exists, and every monthly
      # tick aborted on that from 2026-10-01 to 2026-12-01. The model
      # endpoint is a systemd socket in front of a demand-loaded backend, so
      # the script waits for it and never starts its own llama-server
      # (VISION_STACK_MANAGED=1, vision-stack-up.sh --no-spawn).
      Environment = [
        "VISION_STACK_MANAGED=1"
      ]
      ++ lib.optionals ((visionreviewd.package or null) != null) [
        "VISIONREVIEWD_BIN=${lib.getExe' visionreviewd.package "visionreviewd"}"
      ];
    };
  };
  systemd.user.timers.fleet-review = {
    Unit = {
      Description = "Monthly fleet review (capture -> verify -> review)";
    };
    Timer = {
      OnCalendar = "monthly";
      Persistent = true;
    };
    Install = {
      WantedBy = [ "timers.target" ];
    };
  };

  xdg.desktopEntries.helium = {
    name = "Helium";
    genericName = "Web Browser";
    # Single-writer chokepoint (2026-11-08 four-instance incident): NEVER
    # bare `helium` — a wedged singleton turns a direct launch into a
    # takeover instance on the shared profile. helium-open delegates via
    # the singleton and kill-and-replaces through helium.service when
    # wedged.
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

  # XDG configuration (Linux specific)
  xdg = {
    enable = true;

    # User directories
    userDirs = {
      enable = true;
      createDirectories = true;
      # Override to lowercase "projects" for consistency with all other custom paths
      extraConfig = {
        PROJECTS = "${config.home.homeDirectory}/projects";
      };
      # Explicitly disable session variables to silence Home Manager deprecation warning
      # (default changed from true to false in Home Manager 26.05)
      setSessionVariables = false;
    };

    # Application config files
    configFile = {
      # Dark mode preference for xdg-desktop-portal (respected by browsers and modern apps)
      "xdg-desktop-portal/config".text = ''
        [preferred]
        color-scheme=dark
      '';

      # Niri session manager — declarative app mappings
      # Prevents duplicate spawns and maps niri app_ids to actual launch commands.
      # Generated from the niriSessionManager* lists above; the eval-time
      # assertions below pin the storm-prevention invariants.
      "niri-session-manager/config.toml".text = niriSessionManagerConfigToml;

      "swappy/config".text = ''
        [Default]
        save_dir=$HOME/Pictures/screenshots
        save_filename_format=screenshot_%Y%m%d_%H%M%S.png
        show_panel=false
        line_size=5
        text_size=20
        text_font=${theme.font.mono}
        paint_mode=arrow
        early_exit=true
      '';
    };

    # Default applications for MIME types
    mimeApps = {
      enable = true;
      defaultApplications = {
        # Web browsing
        "text/html" = [ "helium.desktop" ];
        "application/xhtml+xml" = [ "helium.desktop" ];
        "x-scheme-handler/http" = [ "helium.desktop" ];
        "x-scheme-handler/https" = [ "helium.desktop" ];

        # Terminal
        "x-scheme-handler/terminal" = [ "com.mitchellh.ghostty.desktop" ];
        "application/x-terminal-emulator" = [ "com.mitchellh.ghostty.desktop" ];

        # File manager
        "inode/directory" = [ "org.gnome.Nautilus.desktop" ];

        # Text / code files
        "text/plain" = [ "dev.zed.Zed.desktop" ];
        "text/x-nix" = [ "dev.zed.Zed.desktop" ];
        "text/markdown" = [ "dev.zed.Zed.desktop" ];
        "text/x-yaml" = [ "dev.zed.Zed.desktop" ];
        "application/json" = [ "dev.zed.Zed.desktop" ];
        "application/x-yaml" = [ "dev.zed.Zed.desktop" ];

        # PDF — Helium (Chromium's built-in PDFium viewer; no dedicated PDF
        # viewer installed)
        "application/pdf" = [ "helium.desktop" ];
        "application/x-pdf" = [ "helium.desktop" ];

        # Images
        "image/avif" = [ "helium.desktop" ];
        "image/bmp" = [ "helium.desktop" ];
        "image/gif" = [ "helium.desktop" ];
        "image/heif" = [ "helium.desktop" ];
        "image/jpeg" = [ "helium.desktop" ];
        "image/png" = [ "helium.desktop" ];
        "image/svg+xml" = [ "helium.desktop" ];
        "image/tiff" = [ "helium.desktop" ];
        "image/webp" = [ "helium.desktop" ];
        "image/x-icon" = [ "helium.desktop" ];

        # Audio — mpv (browsers handle audio files poorly; mpv works via `open`
        # from SSH too)
        "audio/aac" = [ "mpv.desktop" ];
        "audio/flac" = [ "mpv.desktop" ];
        "audio/mpeg" = [ "mpv.desktop" ];
        "audio/mp4" = [ "mpv.desktop" ];
        "audio/ogg" = [ "mpv.desktop" ];
        "audio/opus" = [ "mpv.desktop" ];
        "audio/wav" = [ "mpv.desktop" ];
        "audio/webm" = [ "mpv.desktop" ];
        "audio/x-flac" = [ "mpv.desktop" ];
        "audio/x-matroska" = [ "mpv.desktop" ];
        "audio/x-wav" = [ "mpv.desktop" ];

        # Videos
        "video/mp4" = [ "helium.desktop" ];
        "video/ogg" = [ "helium.desktop" ];
        "video/quicktime" = [ "helium.desktop" ];
        "video/webm" = [ "helium.desktop" ];
        "video/x-matroska" = [ "helium.desktop" ];
        "video/x-msvideo" = [ "helium.desktop" ];
      };
    };
  };

  # GTK settings for Catppuccin Mocha theme
  gtk = {
    enable = true;
    gtk4.theme.name = theme.gtkThemeName;
    font = with theme.font; {
      inherit name size;
    };
    theme = {
      name = theme.gtkThemeName;
      package = pkgs.catppuccin-gtk.override {
        accents = [ theme.accent ];
        size = lib.strings.toLower theme.density;
        inherit (theme) variant;
      };
    };
    iconTheme = {
      name = theme.iconTheme;
      package = pkgs.papirus-icon-theme;
    };
    cursorTheme = {
      name = theme.cursorTheme;
      package = pkgs.bibata-cursors;
      size = theme.cursorSize;
    };
    # Force dark mode preference for all GTK applications
    gtk3.extraConfig = {
      gtk-application-prefer-dark-theme = true;
    };
    gtk4.extraConfig = {
      gtk-application-prefer-dark-theme = true;
    };
  };

  # Niri session manager invariants (2026-08-31 terminal-storm class).
  # Same checker as tests/test-niri-session-config.nix — fires at
  # eval/build time so the config lists can never silently rot.
  assertions =
    map
      (message: {
        assertion = false;
        inherit message;
      })
      (
        nsmApps.mkInvariantViolations nsmApps
        ++ map (
          path:
          "home.nix buildcache symlink ${path} is missing from "
          + "scripts/lib/buildcache-reap-names.sh — add it to the matching "
          + "reap list or the dead-mount real-dir reap cannot converge it"
        ) buildcacheReapMissing
        ++ buildcacheSymlinkMountCollisions
      );

  # Qt settings for consistency with GTK.
  # NEVER use gtk2 here: the gtk2 Qt platform/theme plugins are Qt5-only —
  # on Qt6 every QQC2 app then aborts with `module "gtk2" is not installed`
  # (2026-08-18: niri-flake-polkit crash-looped 49x, auth dialogs dead; an
  # earlier user-sudo prompt storm surfaced it). "adwaita" platform theme
  # (qadwaitadecorations — the maintained successor of the archived
  # qgnomeplatform, same FedoraQt lineage) honors the GTK dark preference;
  # "fusion" is a built-in QQC2 style that always resolves and stays
  # look-neutral (Adwaita *style* would fight the Catppuccin Mocha palette).
  qt = {
    enable = true;
    platformTheme.name = "adwaita";
    style = {
      name = "fusion";
      package = pkgs.qt6.qtbase;
    };
  };

  # Dunst disabled — DankMaterialShell provides its own notification server
  services.dunst.enable = lib.mkForce false;

  # The polkit authentication agent of the desktop (2026-12-16). DMS's own
  # agent registered with polkitd but was unreachable (quickshell.nix, the
  # DMS_DISABLE_POLKIT note), so the GTK agent owns the slot again, as it did
  # before 2026-10-04. It retries every 10 s while registration is refused, so
  # it comes back by itself once polkitd drops a dead agent's registration
  # (deploy.sh's polkit_agent_heal restarts polkitd for exactly that).
  services.polkit-gnome.enable = true;
  systemd.user.services.polkit-gnome.Service = {
    Restart = "on-failure";
    RestartSec = "10s";
  };
}
