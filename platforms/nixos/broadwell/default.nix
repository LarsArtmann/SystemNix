# broadwell — the Latitude E5450 laptop at the desk (Intel i5-5300U, 8 GB,
# HD Graphics 5500). Runbook: docs/services/broadwell.md
#
# Small on purpose: SSH for the owner, a light desktop, and crush for the
# primary user, and nothing else. Nothing from evo-x2's desktop monolith or its
# service catalogue is imported here: the pieces are copied and kept small, the
# same way rpi3/desktop.nix does it. The desktop itself (labwc + Helium + foot,
# greetd autologin) is desktop.nix beside this file; this file only declares the
# switch and what hangs off it (the primary user's groups).
#
# The other tenant is crush (owner ruling 2026-12-11): `broadwell.crush.enable`
# gives the primary user the evo-x2 set and only that set: the NUR build, a
# Home Manager home whose rc comes from crush-config, and the provider keys
# from sops. This module declares the home and the secrets; the host assembly
# (systems/broadwell-modules.nix) imports Home Manager, sops-nix and NUR, and
# the assertions below fail the eval when one of them is missing.
#
# No disk geometry and no boot loader live in this file: they are in
# hardware.nix beside it. The `vm` profile boots this exact module without
# that file, on the disks the test supplies.
{
  config,
  pkgs,
  lib,
  nix-ssh-config,
  options,
  ...
}:
let
  cfg = config.broadwell;
  dnsLocal = import ../../common/dns-local.nix;

  # The aliases of every evo-x2 shell (common/programs/shell-aliases.nix),
  # minus the one that opens a program this box does not have.
  shellAliases = removeAttrs (import ../../common/programs/shell-aliases.nix { }).commonShellAliases [
    "kop"
  ];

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
  # The age key `.sops.yaml` binds to `&broadwell`: empty until the anchor exists.
  broadwellRecipients = captures "[[:space:]]*- &broadwell (${ageRecipient})" cfg.crush.sopsYaml;
  # The recipients named in the `sops:` metadata of the encrypted key file. The
  # line shape is the one sops-recipient-audit reads; if sops changes it, both
  # regexes move together.
  keyFileRecipients = captures "[[:space:]]*-?[[:space:]]*recipient:[[:space:]]*(${ageRecipient})" cfg.crush.providerKeysFile;
  providerKeysArmed =
    broadwellRecipients != [ ] && builtins.elem (builtins.head broadwellRecipients) keyFileRecipients;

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
    ./desktop.nix
  ];

  options.broadwell = {
    desktop.enable = lib.mkEnableOption "the labwc desktop on broadwell (greetd autologin into labwc, Helium, foot, audio)";

    # broadwell's one address in the LAN. Read-only on purpose: the single
    # source is platforms/common/dns-local.nix (hostRecords.broadwell), the
    # value both dnsblockd nodes hand out for broadwell.home.lan. The host
    # does NOT configure its interface from it: DHCP hands the address out,
    # so this is a statement about the router's lease, true while the router
    # keeps it.
    lanAddress = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = dnsLocal.hostRecords.broadwell;
      description = "The box's LAN address (platforms/common/dns-local.nix, hostRecords.broadwell).";
    };

    crush = {
      enable = lib.mkEnableOption ''
        crush for the primary user with the evo-x2 set: the NUR build, a Home
        Manager home whose rc comes from crush-config (platforms/nixos/broadwell/home.nix),
        the daily update-providers timer, and the provider keys from sops once
        broadwell's age recipient is registered
      '';

      sopsYaml = lib.mkOption {
        type = lib.types.path;
        default = ../../../.sops.yaml;
        description = "The .sops.yaml whose `&broadwell` anchor is broadwell's age identity (test injection point).";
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
          .sops.yaml binds to `&broadwell`. The secrets are declared only then:
          sops-nix installs every declared secret in one transaction, so a
          file this host cannot decrypt would cost it all of them and fail
          the activation. A new host is unarmed until it has a host key, its
          recipient is anchored and `sops updatekeys` re-encrypted the file
          (docs/services/broadwell.md, "Provider keys").
        '';
      };
    };
  };

  config = lib.mkMerge [
    {
      system.stateVersion = "27.05";

      # NetworkManager owns the interface and runs DHCP everywhere: on the
      # ethernet jack and on the WiFi, because a laptop roams. No profile is
      # ensured and no address is pinned here; plain `useDHCP` beside NM
      # would be a second configuration to get wrong (nixpkgs refuses both
      # at once).
      networking = {
        hostName = "broadwell";
        domain = "home.lan";
        networkmanager = {
          enable = true;
          # The published address is the router's DHCP lease, and the lease
          # hangs on the hardware address: no randomized MAC on either the
          # jack or the radio.
          ethernet.macAddress = "permanent";
          wifi.macAddress = "permanent";
        };
        firewall.enable = true;
      };

      # mDNS stays as the name that needs no resolver: `broadwell.local` is
      # true by construction, also before both dnsblockd nodes carry the
      # `broadwell.home.lan` record (platforms/common/dns-local.nix) and on a
      # LAN without dnsblockd. The record is the router's DHCP lease,
      # `broadwell.lanAddress`.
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
          # video: write access to the backlight. audio, networkmanager: the
          # desktop's own groups. A server needs none of the three.
          extraGroups = [
            "wheel"
          ]
          ++ lib.optionals cfg.desktop.enable [
            "video"
            "audio"
            "networkmanager"
          ];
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

      # Compressed swap in RAM: a browser is the one thing here that can push
      # 8 GB, and the box has no disk swap.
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

      # The Intel 7265 WiFi card needs its iwlwifi firmware.
      hardware.enableRedistributableFirmware = true;

      # This box is not a place for the NixOS manual.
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
      assertions = [
        {
          assertion = (options ? home-manager) && (options.home-manager ? users);
          message =
            "broadwell.desktop.enable adds to the primary user's Home Manager home: "
            + "import home-manager.nixosModules.home-manager (systems/broadwell-modules.nix).";
        }
      ];
    })

    (lib.mkIf cfg.crush.enable (
      {
        assertions = [
          {
            assertion = (options ? home-manager) && (options.home-manager ? users);
            message =
              "broadwell.crush.enable declares the primary user's Home Manager home: "
              + "import home-manager.nixosModules.home-manager (systems/broadwell-modules.nix).";
          }
          {
            assertion = (options ? sops) && (options.sops ? secrets);
            message =
              "broadwell.crush.enable renders the provider keys through sops-nix: "
              + "import sops-nix.nixosModules.sops (systems/broadwell-modules.nix).";
          }
          {
            assertion = config.users.users.${config.users.primaryUser}.isNormalUser or false;
            message = "broadwell.crush.enable needs the primary user (${config.users.primaryUser}) as a normal user.";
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
      # `options ?` instead of relying on the enable flag alone. A host assembly
      # that imports neither module is named by the assertions above.
      // lib.optionalAttrs (options ? home-manager) {
        home-manager.users.${config.users.primaryUser} = {
          imports = [ ./home.nix ];
        };
      }
      // lib.optionalAttrs (options ? sops) {
        sops = {
          # The identity of the host is its SSH host key, the fleet's rule.
          # The shared secret module sets the same two values; it is not
          # imported here (systems/broadwell-modules.nix says why).
          age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
          gnupg.sshKeyPaths = [ ];

          # Declared only once broadwell's recipient is in the file: sops-nix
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
