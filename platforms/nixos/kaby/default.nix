# kaby — the retired gaming PC turned home server (Intel i7-7700K, 32 GB DDR4,
# GeForce GTX 1080). Runbook: docs/services/kaby.md
#
# Small on purpose: SSH is the only surface the box needs, so the desktop and
# the AI server are OPTIONS that are off until the owner flips them. Nothing
# from evo-x2's desktop monolith or its service catalogue is imported here —
# the pieces are copied and kept small, the same way rpi3/desktop.nix does it.
#
# No disk geometry and no boot loader live in this file: they are in
# hardware.nix beside it. That split is what lets this exact module boot as the
# live install image (systems/kaby.nix, profile = "iso"), where a loader and a
# labelled root filesystem would be wrong.
{
  config,
  pkgs,
  lib,
  nix-ssh-config,
  ...
}:
let
  cfg = config.kaby;
  inherit (import ../../../lib/default.nix lib) ports;

  llamaModel = cfg.ai.model;

  # Key-only accounts: the same two keys rpi3-dns authorises, so the fleet has
  # one answer to "who may log in here".
  adminKeys = [
    nix-ssh-config.sshKeys.lars
    nix-ssh-config.sshKeys.lars-evo-x2
  ];
in
{
  imports = [
    ../../common/nix-settings.nix
    ../../common/locale.nix
    ../system/primary-user.nix
  ];

  options.kaby = {
    desktop.enable = lib.mkEnableOption "the Niri desktop on kaby (greetd + niri + audio + the NVIDIA driver)";

    ai = {
      enable = lib.mkEnableOption "the llama.cpp inference server on kaby";

      model = lib.mkOption {
        type = lib.types.path;
        default = "/var/lib/llama/models/Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00001-of-00002.gguf";
        example = "/var/lib/llama/models/Qwen4-35B-A3B-Uncensored-AD-IQ3_S-00001-of-00002.gguf";
        description = ''
          GGUF the server loads. The first shard of a split GGUF is enough;
          llama.cpp opens the rest itself. Sizing matters on this box: the
          machine has 32 GB RAM and 8 GB VRAM, so the Q5_K_M of Qwen4-35B-A3B
          (43.7 GB) does NOT fit and would page from disk, while IQ2_XS
          (22.9 GB) does.
        '';
      };

      port = lib.mkOption {
        type = lib.types.port;
        default = ports.llama-kaby;
        description = "TCP port the OpenAI-compatible API listens on (all interfaces; the firewall keeps it on the LAN).";
      };

      contextSize = lib.mkOption {
        type = lib.types.ints.positive;
        default = 32768;
        description = "Context window in tokens (llama.cpp --ctx-size). The KV cache is RAM, so this is a memory decision.";
      };

      threads = lib.mkOption {
        type = lib.types.ints.positive;
        default = 4;
        description = "Generation threads (llama.cpp --threads). Four = the physical cores of the i7-7700K.";
      };

      gpuLayers = lib.mkOption {
        type = lib.types.ints.unsigned;
        default = 0;
        description = ''
          Layers offloaded to the GPU. 0 = CPU only, which is what the shipped
          CPU build of llama.cpp can do. A non-zero value needs a CUDA build
          whose compute capability includes 6.1 (Pascal); nixpkgs' default
          cudaCapabilities does not, so this is deliberately not wired yet
          (docs/todo/ai-stack.md).
        '';
      };

      extraArgs = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        example = [ "--no-mmap" ];
        description = "Extra llama-server arguments, appended verbatim.";
      };
    };
  };

  config = lib.mkMerge [
    {
      system.stateVersion = "25.11";

      # One network path for both postures. NetworkManager is enabled ALWAYS,
      # not only with the desktop: it is the tool that moves the box onto a
      # static lease later, and running plain `useDHCP` on the server alongside
      # NM on the desktop would be two configurations to get wrong (nixpkgs
      # refuses both at once).
      networking = {
        hostName = "kaby";
        domain = "home.lan";
        networkmanager.enable = true;
        firewall.enable = true;
      };

      # mDNS, because the box has no home.lan record and must not get one by
      # accident: dnsblockd's local zone resolves every home.lan name to
      # evo-x2, so `kaby.home.lan` would point at the wrong machine. `kaby.local`
      # is true by construction.
      services.avahi = {
        enable = true;
        nssmdns4 = true;
        openFirewall = true;
      };

      services.openssh = {
        enable = true;
        openFirewall = true;
        settings = {
          PermitRootLogin = "prohibit-password";
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
        };
      };

      users = {
        mutableUsers = false;
        users.lars = {
          isNormalUser = true;
          uid = 1000;
          extraGroups = [ "wheel" ] ++ lib.optional cfg.desktop.enable "video";
          openssh.authorizedKeys.keys = adminKeys;
          # Key-only by design. There is no secret in this repo; set one after
          # the first boot with `passwd` (mutableUsers = false does not stop
          # that, it only stops the account being created from a password file).
          hashedPassword = "!";
        };
        users.root = {
          openssh.authorizedKeys.keys = adminKeys;
          hashedPassword = "!";
        };
      };

      # The account has no password, so a password prompt could only ever fail.
      # This is a home-LAN box whose only login is an authorised SSH key.
      security.sudo.wheelNeedsPassword = false;

      # Compressed swap in RAM: the AI server's mmap working set is the one
      # thing here that benefits from a fast second tier, and the box has no
      # disk swap.
      zramSwap = {
        enable = true;
        memoryPercent = 50;
        algorithm = "zstd";
      };

      boot.tmp.cleanOnBoot = true;

      # ext4/btrfs/vfat only. ZFS is banned in this repo on Darwin (ADR-003)
      # and unwanted here: without it the initrd stays small and the
      # `boot.zfs.forceImportRoot` data-loss warning of the 26.11 default
      # disappears instead of being papered over.
      boot.supportedFilesystems.zfs = lib.mkForce false;
      boot.zfs.forceImportRoot = false;

      # The desktop board's NIC/WiFi/audio all want redistributable firmware.
      hardware.enableRedistributableFirmware = true;

      # A live image is not a place for the NixOS manual, and neither is a
      # server; the option is priority 100, so this also wins over the
      # installer medium's mkOverride 500.
      documentation.enable = false;

      environment.systemPackages = [
        pkgs.btop
        pkgs.dig
        pkgs.git
        pkgs.tree
      ];
    }

    (lib.mkIf cfg.desktop.enable {
      # Pascal (GP104) is the last generation the proprietary module supports
      # and the first the open one does not: legacy_580 is the final branch
      # that lists the GTX 1080, `open = false` and `gsp.enable = false` follow
      # from that (GSP firmware exists from Turing on).
      services.xserver.videoDrivers = [ "nvidia" ];
      hardware.nvidia = {
        package = config.boot.kernelPackages.nvidiaPackages.legacy_580;
        open = false;
        gsp.enable = false;
        modesetting.enable = true;
      };

      hardware.graphics.enable = true;

      programs.niri = {
        enable = true;
        # Nautilus is the niri module's portal file-chooser default and costs
        # most of a desktop environment; a server with a compositor does not
        # need it.
        useNautilus = false;
      };

      services.greetd = {
        enable = true;
        settings.default_session.command = "${lib.getExe pkgs.tuigreet} --time --remember --cmd niri-session";
      };

      security.polkit.enable = true;

      xdg.portal = {
        enable = true;
        extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
        config.common.default = [ "gtk" ];
      };

      services.pipewire = {
        enable = true;
        alsa.enable = true;
        pulse.enable = true;
      };

      environment.systemPackages = [
        pkgs.foot
        pkgs.xwayland-satellite
      ];
    })

    (lib.mkIf cfg.ai.enable {
      # Fail at EVAL, not at the first request: a typo in the model path must
      # not survive a deploy.
      assertions = [
        {
          assertion = builtins.pathExists llamaModel;
          message = "kaby.ai.model does not exist: ${llamaModel}. Copy the GGUF there first (docs/services/kaby.md).";
        }
      ];

      networking.firewall.allowedTCPPorts = [ cfg.ai.port ];

      systemd.services.llama-kaby = {
        description = "llama.cpp OpenAI-compatible inference server (CPU, ${llamaModel})";
        wantedBy = [ "multi-user.target" ];
        after = [ "network.target" ];
        unitConfig = {
          # A bad model path must not turn into a restart storm on a box that
          # is expected to be quiet.
          StartLimitIntervalSec = 300;
          StartLimitBurst = 5;
        };
        serviceConfig = {
          ExecStart = lib.concatStringsSep " " (
            [
              (lib.getExe' pkgs.llama-cpp "llama-server")
              "--model"
              llamaModel
              "--host"
              "0.0.0.0"
              "--port"
              (toString cfg.ai.port)
              "--ctx-size"
              (toString cfg.ai.contextSize)
              "--threads"
              (toString cfg.ai.threads)
              "--gpu-layers"
              (toString cfg.ai.gpuLayers)
              "--jinja"
            ]
            ++ cfg.ai.extraArgs
          );
          Restart = "always";
          RestartSec = 5;
          DynamicUser = true;
          ProtectSystem = "strict";
          ProtectHome = true;
          PrivateTmp = true;
          PrivateDevices = true;
          NoNewPrivileges = true;
          RestrictAddressFamilies = [
            "AF_INET"
            "AF_INET6"
            "AF_UNIX"
          ];
        };
      };
    })
  ];
}
