# broadwell — the Latitude E5450 laptop at the desk (Intel i5-5300U, 8 GB,
# HD Graphics 5500). Runbook: docs/services/broadwell.md
#
# Small on purpose: SSH for the owner, a light desktop, crush for the
# primary user, the Forgejo runner and the NetBird client, and nothing else.
# Nothing from evo-x2's
# desktop monolith or its
# service catalogue is imported here: the pieces are copied and kept small, the
# same way rpi3/desktop.nix does it. The desktop itself (labwc + Helium + foot,
# greetd autologin, and a fullscreen ghostty running btop at every session
# start) is desktop.nix beside this file; this file only declares the
# switch and what hangs off it (the primary user's groups).
#
# The other tenant is crush (owner ruling 2026-12-11): `broadwell.crush.enable`
# gives the primary user the evo-x2 set and only that set: the NUR build, a
# Home Manager home whose rc comes from crush-config, and the key that lets
# its calls through evo-x2's ai-meter. This box holds NO provider key (owner
# ruling 2026-12-12): every AI call leaves through the LAN door of that proxy
# (platforms/common/ai-meter-api.nix) with a client key from sops, metered
# per client like every call on evo-x2 itself. This module declares the home,
# the client key and the trust in the CA that signs the door; the host
# assembly (systems/broadwell-modules.nix) imports Home Manager, sops-nix and
# NUR, and the assertions below fail the eval when one of them is missing.
#
# The wired jack answers on one static address (`broadwell.staticAddress`,
# owner ruling 2026-12-12: reachable must not depend on a lease).
#
# The third tenant is the Forgejo runner (`broadwell.forgejoRunner.enable`,
# 2026-12-16, forgejo-runner.nix beside this file): CI jobs for the Forgejo on
# evo-x2, only those a workflow sends here by label. It holds no key but the
# one-time registration token, and reaches the same LAN HTTPS as the door.
#
# The fourth tenant is NetBird (`broadwell.netbird.enable`, 2026-12-17,
# netbird.nix beside this file): this machine as a peer of the owner's mesh.
# Its daemon runs from the switch; its login, which needs the enrollment key
# only the owner can mint, once that key's file is armed for this host.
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

  # The LAN door of evo-x2's ai-meter: its name is a contract both hosts
  # import, so the client URL cannot drift from the vHost.
  aiMeterApi = import ../../common/ai-meter-api.nix;

  # The age key `.sops.yaml` binds to `&broadwell`: empty until the anchor
  # exists. Both line shapes are parsed by sops-recipients.nix, which
  # forgejo-runner.nix reads its registration file with too.
  sopsRecipients = import ./sops-recipients.nix;
  captures = sopsRecipients.captures;
  broadwellRecipients = sopsRecipients.ofAnchor "broadwell" cfg.crush.sopsYaml;
  # The recipients named in the `sops:` metadata of the encrypted key file.
  keyFileRecipients = sopsRecipients.ofFile cfg.crush.clientKeyFile;
  clientKeyArmed =
    broadwellRecipients != [ ] && builtins.elem (builtins.head broadwellRecipients) keyFileRecipients;

  # The dnsblockd CA, the public half of the pair that signs the wildcard
  # leaf evo-x2's Caddy serves on the LAN door. Read from the one place the
  # repo spells it out in the clear (the trust anchor of the dnsblockd nodes),
  # so this box trusts what they trust and a rotated CA lands here by itself.
  # The private key is a sops secret this host is no recipient of.
  caSource = ../system/dns-blocker-config.nix;
  caBlocks = captures "[[:space:]]*(-----BEGIN CERTIFICATE-----)" caSource;
  caBody = builtins.match ".*-----BEGIN CERTIFICATE-----(.*)-----END CERTIFICATE-----.*" (
    builtins.readFile caSource
  );
  dnsblockdCa =
    if builtins.length caBlocks != 1 || caBody == null then
      throw "broadwell: platforms/nixos/system/dns-blocker-config.nix must hold exactly one PEM certificate (the dnsblockd CA), found ${toString (builtins.length caBlocks)}"
    else
      "-----BEGIN CERTIFICATE-----\n"
      + lib.concatStringsSep "\n" (
        map lib.trim (
          builtins.filter (line: lib.trim line != "") (
            builtins.filter builtins.isString (builtins.split "\n" (builtins.head caBody))
          )
        )
      )
      + "\n-----END CERTIFICATE-----";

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
    ./keyboard.nix
    ./lid.nix
    ./forgejo-runner.nix
    ./netbird.nix
    ./watchdog.nix
  ];

  options.broadwell = {
    desktop.enable = lib.mkEnableOption "the labwc desktop on broadwell (greetd autologin into labwc, Helium, foot, audio, and a fullscreen ghostty running btop at every session start)";

    # broadwell's one address in the LAN. Read-only on purpose: the single
    # source is platforms/common/dns-local.nix (hostRecords.broadwell), the
    # value both dnsblockd nodes hand out for broadwell.home.lan. The wired
    # jack is configured from it (`staticAddress.enable`).
    lanAddress = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = dnsLocal.hostRecords.broadwell;
      description = "The box's static LAN address (platforms/common/dns-local.nix, hostRecords.broadwell).";
    };

    staticAddress.enable = lib.mkEnableOption ''
      the static wired NetworkManager profile `broadwell-lan`: broadwell.lanAddress
      with the LAN prefix and gateway from networking.local, both dnsblockd
      nodes as resolvers, and no NetworkManager-made DHCP profile beside it
    '';

    crush = {
      enable = lib.mkEnableOption ''
        crush for the primary user with the evo-x2 set: the NUR build, a Home
        Manager home whose rc comes from crush-config (platforms/nixos/broadwell/home.nix),
        the daily update-providers timer, and the ai-meter client key from sops
        once broadwell's age recipient is registered
      '';

      sopsYaml = lib.mkOption {
        type = lib.types.path;
        default = ../../../.sops.yaml;
        description = "The .sops.yaml whose `&broadwell` anchor is broadwell's age identity (test injection point).";
      };

      clientKeyFile = lib.mkOption {
        type = lib.types.path;
        default = ../../../platforms/nixos/secrets/ai-meter-broadwell.yaml;
        description = "The encrypted file holding broadwell's ai-meter client key (test injection point).";
      };

      ageRecipient = lib.mkOption {
        type = lib.types.str;
        readOnly = true;
        default = if broadwellRecipients == [ ] then "" else builtins.head broadwellRecipients;
        description = ''
          The age recipient .sops.yaml binds to `&broadwell`, empty while the
          anchor does not exist. scripts/broadwell-deploy.sh compares it with
          the recipient the installed machine's SSH host key derives, before
          it copies anything: sops-nix would fail the activation on a key
          file the machine cannot decrypt.
        '';
      };

      clientKeyArmed = lib.mkOption {
        type = lib.types.bool;
        readOnly = true;
        default = clientKeyArmed;
        description = ''
          True once the encrypted key file carries the age recipient that
          .sops.yaml binds to `&broadwell`. The secret is declared only then:
          sops-nix installs every declared secret in one transaction, so a
          file this host cannot decrypt would fail the activation. A new host
          is unarmed until it has a host key, its recipient is anchored and
          the file is encrypted for it
          (docs/services/broadwell.md, "The client key").
        '';
      };

      clientKeyPath = lib.mkOption {
        type = lib.types.str;
        readOnly = true;
        default = config.sops.secrets.ai-meter-client-key.path or "/run/secrets/ai-meter-client-key";
        description = "Where sops-nix renders the ai-meter client key for the primary user (once armed).";
      };

      aiMeterUrl = lib.mkOption {
        type = lib.types.str;
        readOnly = true;
        default = aiMeterApi.url config.networking.domain;
        description = ''
          The LAN door of evo-x2's ai-meter (platforms/common/ai-meter-api.nix):
          the base URL of every metered provider in the primary user's crush rc.
        '';
      };

      aiMeterHealthUrl = lib.mkOption {
        type = lib.types.str;
        readOnly = true;
        default = aiMeterApi.url config.networking.domain + aiMeterApi.healthPath;
        description = ''
          The LAN door's health endpoint: `aiMeterUrl` plus the contract's
          `healthPath`. What the primary user's crush rc and the deploy
          script probe to decide whether the door is open.
        '';
      };
    };
  };

  config = lib.mkMerge [
    {
      system.stateVersion = "27.05";

      # NetworkManager owns every interface. The radio keeps DHCP: a laptop
      # roams, and the profiles the desktop makes for a chosen network are
      # its own. The wired jack takes the static profile where one is
      # declared (`broadwell.staticAddress.enable`, the block below) and DHCP
      # otherwise. No plain `useDHCP` beside NM: that would be a second
      # configuration to get wrong (nixpkgs refuses both at once).
      networking = {
        hostName = "broadwell";
        domain = "home.lan";
        networkmanager = {
          enable = true;
          # The static address and the published name hang on the hardware
          # address: no randomized MAC on either the jack or the radio.
          ethernet.macAddress = "permanent";
          wifi.macAddress = "permanent";
        };
        firewall.enable = true;
      };

      # mDNS stays for the clients that ask it (a LAN without dnsblockd, a
      # laptop that roams): `broadwell.local` is true by construction there.
      # It is NOT the name to reach this box by on this LAN: the dnsblockd
      # nodes answer every `.local` name with the block address (measured
      # 2026-12-13: broadwell.local -> 192.168.1.200 from evo-x2), so a host
      # that resolves through them uses broadwell.home.lan
      # (platforms/common/dns-local.nix) or the address, `broadwell.lanAddress`.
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

    (lib.mkIf cfg.staticAddress.enable {
      assertions = [
        {
          assertion = config.networking.networkmanager.enable;
          message = "broadwell.staticAddress.enable configures NetworkManager: keep networking.networkmanager.enable on.";
        }
        {
          assertion = lanInSubnet;
          message =
            "broadwell.lanAddress (${cfg.lanAddress}) is not inside networking.local.subnet (${localNet.subnet}), "
            + "or that subnet is not a whole-octet prefix.";
        }
      ];

      # `lanIP` means "this machine" on every host that declares it.
      networking.local.lanIP = cfg.lanAddress;

      networking.networkmanager = {
        # Without this NetworkManager makes its own DHCP profile ("Wired
        # connection N") for the first ethernet device it sees, and
        # `ensureProfiles` only lands AFTER NetworkManager is up: whichever is
        # first at boot decides whether the box answers on broadwell.lanAddress.
        # Found on kaby before any hardware existed (2026-12-10,
        # tests/test-kaby-network.nix); nixpkgs' own networkmanager test sets
        # it for the same reason.
        settings.main.no-auto-default = "*";
        ensureProfiles.profiles.broadwell-lan = {
          connection = {
            id = "broadwell-lan";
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
        "${config.networking.networkmanager.package}/bin/nmcli connection up broadwell-lan";
    })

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

    # The LAN's HTTPS is signed by the dnsblockd CA, which no public trust
    # store carries. Two consumers: the ai-meter door, without it the health
    # gate in the primary user's crush rc never opens (curl refuses the
    # certificate) and the box silently has no AI provider; and the Forgejo
    # runner, which reaches evo-x2's Caddy through the same CA.
    (lib.mkIf (cfg.crush.enable || cfg.forgejoRunner.enable) {
      security.pki.certificates = [ dnsblockdCa ];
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
              "broadwell.crush.enable renders the ai-meter client key through sops-nix: "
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
          secrets = lib.optionalAttrs cfg.crush.clientKeyArmed {
            # The key that authenticates this box's crush at evo-x2's
            # ai-meter: the same encrypted file evo-x2 renders for its daemon
            # mirror (clients.crush-broadwell.persistentKey in
            # modules/nixos/services/ai-meter.nix). Its value is in the repo
            # encrypted only, and on this box readable by the primary user.
            ai-meter-client-key = {
              sopsFile = cfg.crush.clientKeyFile;
              key = "client_key";
              owner = config.users.primaryUser;
              group = "users";
              mode = "0400";
            };
          };
        };
      }
    ))
  ];
}
