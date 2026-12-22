# kaby — the retired gaming PC turned home server (Intel i7-7700K, 32 GB DDR4,
# GeForce GTX 1080). Runbook: docs/services/kaby.md
#
# Small on purpose: SSH is the only surface the box needs, so the desktop and
# the AI server are OPTIONS that are off until the owner flips them. Nothing
# from evo-x2's desktop monolith or its service catalogue is imported here —
# the pieces are copied and kept small, the same way rpi3/desktop.nix does it.
#
# The one exception is crush (owner ruling 2026-12-11): `kaby.crush.enable`
# gives the primary user the evo-x2 set and only that set: the NUR build, a
# Home Manager home whose rc comes from crush-config, and the provider keys
# from sops. This module declares the home and the secrets; the host assembly
# (systems/kaby-modules.nix) imports Home Manager, sops-nix and NUR, and the
# assertions below fail the eval when one of them is missing.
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
  options,
  ...
}:
let
  cfg = config.kaby;
  inherit (import ../../../lib/default.nix lib) ports llamaMmproj;
  dnsLocal = import ../../common/dns-local.nix;

  llamaModel = cfg.ai.model;
  # Forced only while kaby.ai.enable is on (ExecStart below).
  mmprojBin = llamaMmproj.bin { inherit pkgs; };

  # The aliases of every evo-x2 shell (common/programs/shell-aliases.nix),
  # minus the one that opens a program this box does not have.
  shellAliases = removeAttrs (import ../../common/programs/shell-aliases.nix { }).commonShellAliases [
    "kop"
  ];

  # The fleet's LAN facts (platforms/nixos/system/local-network.nix): the
  # static profile repeats no address, it composes them.
  localNet = config.networking.local;
  lanSubnet = builtins.match "([0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+)/([0-9]+)" localNet.subnet;
  lanPrefix = lib.toInt (builtins.elemAt lanSubnet 1);
  lanGateway = localNet.gateway;
  # Keyfile list syntax: semicolons, with a trailing one.
  lanDns = "${localNet.virtualIP};${localNet.piIP};";
  # Whole-octet prefixes only (8, 16, 24): this is a home LAN.
  lanInSubnet =
    lanSubnet != null
    && lib.mod lanPrefix 8 == 0
    &&
      lib.take (lanPrefix / 8) (lib.splitString "." cfg.lanAddress)
      == lib.take (lanPrefix / 8) (lib.splitString "." (builtins.elemAt lanSubnet 0));

  # The three provider keys of crush.yaml: the block evo-x2 renders for
  # interactive crush (modules/nixos/services/sops.nix), under the same names.
  providerKeys = [
    "zai_api_key"
    "gemini_api_key"
    "minimax_api_key"
  ];

  ageRecipient = "age1[a-z0-9]+";
  fileLines = file: builtins.filter builtins.isString (builtins.split "\n" (builtins.readFile file));
  # The first capture group of every line that matches, in file order.
  captures =
    pattern: file:
    map builtins.head (
      builtins.filter (found: found != null) (map (line: builtins.match pattern line) (fileLines file))
    );
  # The age key `.sops.yaml` binds to `&kaby`: empty until the anchor exists.
  kabyRecipients = captures "[[:space:]]*- &kaby (${ageRecipient})" cfg.crush.sopsYaml;
  # The recipients named in the `sops:` metadata of the encrypted key file. The
  # line shape is the one sops-recipient-audit reads; if sops changes it, both
  # regexes move together.
  keyFileRecipients = captures "[[:space:]]*-?[[:space:]]*recipient:[[:space:]]*(${ageRecipient})" cfg.crush.providerKeysFile;
  providerKeysArmed =
    kabyRecipients != [ ] && builtins.elem (builtins.head kabyRecipients) keyFileRecipients;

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
    ../system/local-network.nix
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

      # The projector is looked for beside the model at every start of the
      # unit, and the unit does not start without one (owner directive
      # 2026-12-21: a model with a projector is always mounted with it).
      mmproj = llamaMmproj.option true "the server's model (kaby.ai.model)";
    };

    # kaby's one address in the LAN. Read-only on purpose: the single source
    # is platforms/common/dns-local.nix (hostRecords.kaby), the value both
    # dnsblockd nodes hand out for kaby.home.lan, so DNS and the interface
    # cannot drift apart.
    lanAddress = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = dnsLocal.hostRecords.kaby;
      description = "The box's static LAN address (platforms/common/dns-local.nix, hostRecords.kaby).";
    };

    staticAddress.enable = lib.mkEnableOption ''
      the static wired NetworkManager profile `kaby-lan`: kaby.lanAddress
      with the LAN prefix and gateway from networking.local, both dnsblockd
      nodes as resolvers, and no NetworkManager-made DHCP profile beside it
    '';

    crush = {
      enable = lib.mkEnableOption ''
        crush for the primary user with the evo-x2 set: the NUR build, a Home
        Manager home whose rc comes from crush-config (platforms/nixos/kaby/home.nix),
        the daily update-providers timer, and the provider keys from sops once
        kaby's age recipient is registered
      '';

      sopsYaml = lib.mkOption {
        type = lib.types.path;
        default = ../../../.sops.yaml;
        description = "The .sops.yaml whose `&kaby` anchor is kaby's age identity (test injection point).";
      };

      providerKeysFile = lib.mkOption {
        type = lib.types.path;
        default = ../../../platforms/nixos/secrets/crush.yaml;
        description = "The encrypted file holding the three provider keys (test injection point).";
      };

      providerKeysArmed = lib.mkOption {
        type = lib.types.bool;
        readOnly = true;
        default = providerKeysArmed;
        description = ''
          True once the encrypted key file carries the age recipient that
          .sops.yaml binds to `&kaby`. The secrets are declared only then:
          sops-nix installs every declared secret in one transaction, so a
          file this host cannot decrypt would cost it all of them and fail
          the activation. A new host is unarmed until it has a host key, its
          recipient is anchored and `sops updatekeys` re-encrypted the file
          (docs/services/kaby.md, "Provider keys").
        '';
      };
    };
  };

  config = lib.mkMerge [
    {
      system.stateVersion = "25.11";

      # One network path for both postures. NetworkManager is enabled ALWAYS,
      # not only with the desktop: it owns the interface in the installer
      # image (DHCP) and in the installed system (the static profile behind
      # `kaby.staticAddress.enable`), and running plain `useDHCP` on the
      # server alongside NM on the desktop would be two configurations to
      # get wrong (nixpkgs refuses both at once).
      networking = {
        hostName = "kaby";
        domain = "home.lan";
        networkmanager.enable = true;
        firewall.enable = true;
      };

      # mDNS stays as the name that needs no resolver: `kaby.local` is true
      # by construction, also before both dnsblockd nodes carry the
      # `kaby.home.lan` record (platforms/common/dns-local.nix) and on a LAN
      # without dnsblockd. The record is the installed system's static
      # address, `kaby.lanAddress`.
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
          # fish for the primary user; root keeps bash, as on evo-x2.
          shell = pkgs.fish;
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

      # The toolset, in the two groups it is chosen in. Everything sits in the
      # system profile, so root and lars get the same box (the owner's bar:
      # "bit worried you go too minimal").
      environment.systemPackages =
        # Diagnose the machine: load, the NIC, temperatures, the PCIe and USB
        # inventory, the disks' health, what fills them, the boot entries, and
        # sessions that survive a lost SSH connection.
        [
          pkgs.btop
          pkgs.dig
          pkgs.ethtool
          pkgs.lm_sensors
          pkgs.pciutils
          pkgs.usbutils
          pkgs.smartmontools
          pkgs.efibootmgr
          pkgs.ncdu
          pkgs.tmux
        ]
        # Work on it: edit, search, move and unpack data, talk to HTTPS and
        # sockets, and to GitHub.
        ++ [
          pkgs.git
          pkgs.neovim
          pkgs.ripgrep
          pkgs.fd
          pkgs.jq
          pkgs.curl
          pkgs.rsync
          pkgs.unzip
          pkgs.zip
          pkgs.tree
          pkgs.file
          pkgs.socat
          pkgs.gh
        ];

      programs = {
        fish.enable = true;
        neovim.defaultEditor = true;
        bash.shellAliases = shellAliases;
        fish.shellAliases = shellAliases;
      };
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
      ]
      ++ llamaMmproj.assertions "kaby.ai.mmproj" (toString llamaModel) cfg.ai.mmproj;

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
          # llama-mmproj-exec starts the server with `--mmproj <file>` when
          # the model has a projector beside it (lib/llama-mmproj.nix).
          ExecStart = llamaMmproj.execStart mmprojBin cfg.ai.mmproj (toString llamaModel) (
            lib.concatStringsSep " " (
              [
                (lib.getExe' pkgs.llama-cpp "llama-server")
                "--model"
                (toString llamaModel)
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
            )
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

    (lib.mkIf cfg.staticAddress.enable {
      assertions = [
        {
          assertion = config.networking.networkmanager.enable;
          message = "kaby.staticAddress.enable configures NetworkManager: keep networking.networkmanager.enable on.";
        }
        {
          assertion = lanInSubnet;
          message =
            "kaby.lanAddress (${cfg.lanAddress}) is not inside networking.local.subnet (${localNet.subnet}), "
            + "or that subnet is not a whole-octet prefix.";
        }
      ];

      # `lanIP` means "this machine" on every host that declares it.
      networking.local.lanIP = cfg.lanAddress;

      networking.networkmanager = {
        # Without this NetworkManager makes its own DHCP profile ("Wired
        # connection N") for the first ethernet device it sees, and
        # `ensureProfiles` only lands AFTER NetworkManager is up: whichever is
        # first at boot decides whether the box answers on kaby.lanAddress.
        # nixpkgs' own networkmanager test sets it for the same reason.
        settings.main.no-auto-default = "*";
        ensureProfiles.profiles.kaby-lan = {
          connection = {
            id = "kaby-lan";
            type = "ethernet";
            autoconnect = true;
          };
          ipv4 = {
            method = "manual";
            address1 = "${cfg.lanAddress}/${toString lanPrefix},${lanGateway}";
            gateway = lanGateway;
            dns = lanDns;
          };
        };
      };

      # `ensureProfiles` writes the keyfile and tells NetworkManager to reload.
      # The activation is explicit, so the address does not depend on whether
      # a reloaded autoconnect profile is picked up on its own.
      systemd.services.NetworkManager-ensure-profiles.serviceConfig.ExecStartPost =
        "${config.networking.networkmanager.package}/bin/nmcli connection up kaby-lan";
    })

    (lib.mkIf cfg.crush.enable (
      {
        assertions = [
          {
            assertion = (options ? home-manager) && (options.home-manager ? users);
            message =
              "kaby.crush.enable declares the primary user's Home Manager home: "
              + "import home-manager.nixosModules.home-manager (systems/kaby-modules.nix).";
          }
          {
            assertion = (options ? sops) && (options.sops ? secrets);
            message =
              "kaby.crush.enable renders the provider keys through sops-nix: "
              + "import sops-nix.nixosModules.sops (systems/kaby-modules.nix).";
          }
          {
            assertion = config.users.users.${config.users.primaryUser}.isNormalUser or false;
            message = "kaby.crush.enable needs the primary user (${config.users.primaryUser}) as a normal user.";
          }
        ];

        environment.systemPackages = [ pkgs.nur.repos.charmbracelet.crush ];

        systemd = {
          timers.crush-update-providers = {
            description = "Daily Crush AI provider update";
            timerConfig = {
              OnCalendar = "00:00";
              Persistent = true;
              RandomizedDelaySec = "30m";
            };
            wantedBy = [ "timers.target" ];
          };
          services.crush-update-providers = {
            description = "Update Crush AI providers";
            # Runs as the user whose crush sessions read the provider catalog;
            # root never opens crush here.
            serviceConfig = {
              Type = "oneshot";
              User = config.users.primaryUser;
              Group = "users";
              ExecStart = "${lib.getExe' pkgs.nur.repos.charmbracelet.crush "crush"} update-providers";
              StandardOutput = "journal";
              StandardError = "journal";
            };
          };
        };
      }
      # An option that no imported module declares is an eval error even under
      # `mkIf false`, so the two consumers of this block are guarded with
      # `options ?` instead of relying on the enable flag alone. The image
      # imports neither module; with crush enabled the assertions above then
      # name the one that is missing.
      // lib.optionalAttrs (options ? home-manager) {
        home-manager.users.${config.users.primaryUser} = {
          imports = [ ./home.nix ];
          # The rc's one host-coupled value: with the AI server on, crush's
          # llama.cpp provider talks to it over loopback (evo-x2 passes the
          # same kind of value in platforms/nixos/users/home.nix).
          programs.crush-config.llamacppBaseUrl = lib.mkIf cfg.ai.enable "http://127.0.0.1:${toString cfg.ai.port}/v1";
        };
      }
      // lib.optionalAttrs (options ? sops) {
        sops = {
          # The identity of the host is its SSH host key, the fleet's rule.
          # The shared secret module sets the same two values; it is not
          # imported here (systems/kaby-modules.nix says why).
          age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
          gnupg.sshKeyPaths = [ ];

          # Declared only once kaby's recipient is in the file: sops-nix
          # installs every declared secret in one transaction, and a file the
          # host cannot decrypt would fail the activation
          # (docs/agents/secrets.md).
          secrets = lib.optionalAttrs cfg.crush.providerKeysArmed (
            builtins.listToAttrs (
              map (name: {
                inherit name;
                value = {
                  sopsFile = cfg.crush.providerKeysFile;
                  owner = config.users.primaryUser;
                  group = "users";
                  mode = "0400";
                };
              }) providerKeys
            )
          );
        };
      }
    ))
  ];
}
