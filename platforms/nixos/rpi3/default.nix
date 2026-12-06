{
  config,
  pkgs,
  lib,
  nix-ssh-config,
  nixos-hardware,
  inputs,
  ...
}:
let
  blocklists = import ../../common/dns-blocklists.nix;
  inherit (import ../../../lib/default.nix lib) ports;
  dnsLocal = import ../../common/dns-local.nix;
  inherit (config.networking.local)
    lanIP
    piIP
    virtualIP
    gateway
    subnet
    cloudDomain
    ;
  interface = "eth0";
  domain = "home.lan";
  # nixos-hardware's Pi 3 profile builds its vendor kernel through this
  # host's own pkgs. On evo-x2 that is an aarch64 compile under binfmt
  # emulation (never run here, so its cost is unmeasured); the same
  # expression through an x86_64 to aarch64 cross pkgs set compiles
  # natively (75 min for the kernel under load, 2026-12-04). Source,
  # defconfig and patches are identical because hostPlatform is aarch64
  # in both; U-Boot builds from the same set for the same reason. The
  # kernel can then only be built on x86_64 Linux, the one builder this
  # host has.
  kernelPkgs = import inputs.nixpkgs.outPath {
    system = "x86_64-linux";
    crossSystem = "aarch64-linux";
  };
  pi3Kernel = kernelPkgs.callPackage "${nixos-hardware}/raspberry-pi/common/kernel.nix" {
    rpiVersion = 3;
  };
  # nixpkgs' sd-image `expand-root-partition` takes the partition number
  # from `lsblk -npo MAJ:MIN | awk -F: '{print $2}'`. util-linux 2.42 pads
  # that column to the header width, so the value is `179:2  ` and sfdisk
  # refuses `-N"2  "` (`failed to parse partition number`, journal of the
  # 2026-12-04 diagnosis). Every other line is upstream's; only blanks are
  # stripped. Lift when nixpkgs strips the padding itself (then drop this
  # script and the ExecStart force below).
  expandRootPartition = pkgs.writeShellScript "expand-root-partition" ''
    # Upstream's unit script runs under set -e; writeShellScript adds none,
    # so without it a failed sfdisk would be masked by resize2fs.
    set -e
    rootPart=$(${lib.getExe' pkgs.util-linux "findmnt"} -n -o SOURCE /)
    bootDevice=$(${lib.getExe' pkgs.util-linux "lsblk"} -npo PKNAME "$rootPart")
    partNum=$(${lib.getExe' pkgs.util-linux "lsblk"} -npo MAJ:MIN "$rootPart" \
      | ${lib.getExe pkgs.gawk} -F: '{print $2}' \
      | ${lib.getExe' pkgs.coreutils "tr"} -d '[:space:]')

    echo ",+," | ${lib.getExe' pkgs.util-linux "sfdisk"} -N"$partNum" --no-reread "$bootDevice"
    ${lib.getExe' pkgs.parted "partprobe"}
    ${lib.getExe' pkgs.e2fsprogs "resize2fs"} "$rootPart"
  '';
in
{
  imports = [
    ../../common/nix-settings.nix
    ../../common/dns-resolver.nix
    ../../common/locale.nix
    ../system/local-network.nix
    ../system/primary-user.nix
    ./desktop.nix
  ];

  system.stateVersion = "25.11";

  boot = {
    kernelPackages = kernelPkgs.linuxPackagesFor pi3Kernel;
    tmp.cleanOnBoot = true;
    initrd.availableKernelModules = [
      "usbhid"
      "usb_storage"
      "vc4"
    ];
    supportedFilesystems.zfs = lib.mkForce false;
  };

  hardware.enableRedistributableFirmware = lib.mkForce false;

  hardware.raspberry-pi.firmware.uboot = {
    enable = true;
    package = kernelPkgs.ubootRaspberryPiAarch64;
  };

  image.baseName = "nixos-rpi3-dns";
  sdImage.compressImage = false;

  networking = {
    hostName = "rpi3-dns";
    inherit domain;
    useDHCP = false;
    enableIPv6 = true;
    interfaces.eth0 = {
      useDHCP = false;
      ipv4.addresses = [
        {
          address = piIP;
          prefixLength = 24;
        }
      ];
    };
    defaultGateway = gateway;
    timeServers = [
      "162.159.200.1"
      "162.159.200.123"
      "216.239.35.0"
    ];
    firewall = {
      enable = true;
      allowedTCPPorts = [
        22
        53
      ];
      allowedUDPPorts = [ 53 ];
    };
  };

  services.sops-config.enable = true;

  zramSwap = {
    enable = true;
    memoryPercent = 50;
    algorithm = "lz4";
  };

  services = {
    openssh = {
      enable = true;
      settings = {
        PermitRootLogin = "prohibit-password";
        PasswordAuthentication = false;
      };
    };

    # dnsblockd: embedded DNS resolver + block page server.
    # DoT forwarders (same as evo-x2 — sdns root recursion requires
    # middleware.Setup() which dnsblockd doesn't call). Local zones
    # mirror evo-x2 for LAN consistency.
    dns-blocker = {
      enable = true;

      blockIP = piIP;
      blockPort = 80;
      blockTLSPort = 443;
      blockInterface = "eth0";
      blockIPPrefix = 24;
      statsPort = ports.dns-blocker-stats;

      # Block-IP mode is what this host is built for: "zero_ip" is upstream's
      # name for the ADDRESS answer, so blocked names resolve to blockIP and a
      # browser lands on the block page on :80 and :443 (the module opens both
      # in the firewall). Those ports serve the block page only: the dashboard
      # and admin API are on the loopback stats listener, and the operator panel
      # is dnsblock.home.lan on evo-x2.
      dnsBlockResponse = "zero_ip";

      inherit (blocklists)
        blocklists
        whitelist
        extraDomains
        categories
        ;

      enableDNSSEC = true;
      dnsForwarders = [
        "tls://1.1.1.1:853"
        "tls://9.9.9.9:853"
      ];
      tempAllowAll = false;
      journal.enable = false;
      memoryMax = "768M";

      # Local DNS records — mirror evo-x2 for LAN consistency.
      # On failover, clients query rpi3 and get the same home.lan records.
      localRecords =
        builtins.listToAttrs (
          map (subdomain: {
            name = "${subdomain}.${domain}.";
            value = lanIP;
          }) dnsLocal.localSubdomains
        )
        // {
          "*.${domain}." = lanIP;
          "${domain}." = lanIP;
        }
        # Split-horizon alias zone — mirrors evo-x2 (dns-blocker-config.nix)
        # so failover clients resolve the cloud namespace too. Zone policy
        # mirrors evo-x2 since 2026-10-23: the cloud zone is records +
        # forwarding (unknown names answer from the encrypted upstreams),
        # NOT a closed boundary — the NXDOMAIN burn class and the live MX
        # defect died with the boundary (offline-proven against the engine,
        # see dns-blocker-config.nix for the full rationale).
        // builtins.listToAttrs (
          map (subdomain: {
            name = "${subdomain}.${cloudDomain}.";
            value = lanIP;
          }) dnsLocal.localSubdomains
        )
        // {
          "${cloudDomain}." = lanIP;
        }
        # Public hosts that must not be shadowed by the alias twins (see
        # dns-local.nix cloudPublicRecords) — mirrors evo-x2. auth is
        # load-bearing (its alias twin would shadow the public pbx record);
        # netbird/relay are redundant-but-kept since the boundary drop.
        // lib.mapAttrs' (
          sub: ip: lib.nameValuePair "${sub}.${cloudDomain}." ip
        ) dnsLocal.cloudPublicRecords;
      # Closed NXDOMAIN boundaries — home.lan ONLY (cloud zone rides
      # records + forwarding; must NOT reappear here, test-cloud-domain
      # pins this since 2026-10-23).
      localZones = [
        "${domain}."
      ];
      allowedNetworks = [
        "127.0.0.0/8"
        "::1/128"
        "${subnet}"
      ];
      dnsIPv6Enabled = false;
    };

    dns-failover = {
      enable = true;
      inherit virtualIP interface;
      priority = 50;
      routerID = 53;
      subnetPrefix = 24;
      passwordFile = config.sops.templates."dns-failover-env".path;
    };
  };

  users = {
    mutableUsers = false;
    users.root = {
      hashedPassword = "!";
      openssh.authorizedKeys.keys = [
        nix-ssh-config.sshKeys.lars
        nix-ssh-config.sshKeys.lars-evo-x2
      ];
    };
  };

  environment.systemPackages = [
    pkgs.btop
    pkgs.dig
    pkgs.glow
    pkgs.nur.repos.charmbracelet.crush
    pkgs.tree
  ];

  # The evo-x2 shortcut `t` (platforms/common/programs/shell-aliases.nix)
  # lives in home-manager config; root on this host has no home-manager, so
  # the same alias is repeated here for the system shells.
  programs.bash.shellAliases.t = "tree -h -L 2 -C --dirsfirst";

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
    services = {
      crush-update-providers = {
        description = "Update Crush AI providers";
        onFailure = [ "crush-update-failure.service" ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${lib.getExe' pkgs.nur.repos.charmbracelet.crush "crush"} update-providers";
          StandardOutput = "journal";
          StandardError = "journal";
        };
      };
      crush-update-failure = {
        description = "Log crush provider update failure";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${lib.getExe' pkgs.util-linux "logger"} -t crush-update-providers -p user.err 'Crush provider update failed — check journalctl -u crush-update-providers'";
        };
      };
      # Upstream's `script` sets this too; the force replaces it (see
      # expandRootPartition above).
      expand-root-partition.serviceConfig.ExecStart = lib.mkForce "${expandRootPartition}";
    };
  };
}
