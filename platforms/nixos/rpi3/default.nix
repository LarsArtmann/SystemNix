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
  dnsBlockerRegistry = import ../../common/dns-blocker-devices.nix;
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
  # emulation (never run here for the kernel, so its cost is unmeasured; the
  # emulation itself took 4 min 4 s for the aarch64 `hwid`, a small Rust
  # CLI, on 2026-12-19); the same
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
    inputs.nix-base.nixosModules.default
  ];

  nix-base.enable = true;

  system.stateVersion = "25.11";

  # GC must not run on the boot path (measured 2026-12-07): the shared
  # platforms/common/nix-settings.nix default is `persistent = true; dates =
  # "daily"`, and a persistent timer whose window was missed fires
  # IMMEDIATELY at boot. `systemd-analyze blame` put nix-gc.service at 70.354 s
  # on a boot that finished in 1 min 47 s, STARTED at T+36.78 — i.e. its SD-card
  # read storm ran straight across dnsblockd's two full blocklist parses (26.7 s
  # in extras_and_validation, then 36.5 s loading 23 lists / 2 160 110 domains),
  # on a single SD card. A fixed 04:30 window plus persistent = false means a
  # missed run is deferred to the next night instead of landed on the boot: the
  # host is a 24/7 DNS peer, so the window is normally hit, and OnFailure
  # alerting plus the boot trace still show a GC that never ran.
  nix.gc = {
    persistent = lib.mkForce false;
    dates = lib.mkForce "04:30";
  };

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
      # node_exporter is scraped by the SigNoz collector on evo-x2, so the
      # fleet port has to be reachable ACROSS the LAN — but only from it.
      # This host keeps the explicit-port model (evo-x2 trusts eno1 wholesale
      # via trustedInterfaces; the Pi does not), so the accept is pinned to
      # the LAN source and appended to the nixos-fw chain before the final
      # refuse rule. iptables, not ip46tables: an IPv4 source in an ip6tables
      # rule aborts the whole firewall script under `set -e`.
      extraCommands = ''
        iptables -w -A nixos-fw -s ${subnet} -p tcp --dport ${toString ports.signoz-node-exporter} -j nixos-fw-accept
      '';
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

      # Device registry + owners: single source of truth in
      # platforms/common/dns-blocker-devices.nix, shared with evo-x2. This
      # host carried NO registry until 2026-12-15, so every client (the
      # MacBook's block-page visit included) showed as "unconfigured" here
      # — the failover resolver attributed nobody. The evidence discipline
      # travels with the registry file.
      inherit (dnsBlockerRegistry)
        devices
        users
        ;

      enableDNSSEC = true;
      dnsForwarders = [
        "tls://1.1.1.1:853"
        "tls://9.9.9.9:853"
      ];
      tempAllowAll = false;
      journal.enable = false;
      memoryMax = "768M";

      # Nothing on this host consumes either telemetry path (measured
      # 2026-12-07, boot f461d3b4, generation 4):
      #
      #   otlpEndpoint = null — there is no OTLP collector here (`ss -ltn`
      #   showed 0 listeners on 4318), so every export fails: the goroutine keeps
      #   retrying a connection that can never succeed and every span is encoded
      #   for a sink that does not exist. Over the first 400 s of uptime it held
      #   1926 of the process's CPU ticks against the main goroutine's 2115 (no
      #   steady-state percentage is claimed: the unit measures 0.76% of a core
      #   averaged over 10 h and 4.7% inside a 90 s window, i.e. bursty). The
      #   alternative is exporting to evo-x2 (plan Q1) — that would put LAN
      #   traffic on the boot path of a host whose DNS must answer with the LAN
      #   down, and it moves work ONTO a 1 GB box rather than off it.
      #
      #   otelObserver.enable = false — the observer writes
      #   /var/lib/prometheus-node-exporter/textfile_collectors, and this
      #   host's node_exporter runs WITHOUT the textfile collector (see the
      #   prometheus.exporters.node block below: "no textfile directory"), so
      #   its output had no reader. It cost 12.1 s wall / ~1.9 s CPU / 8.8 MB
      #   of SD reads per fire at a 60 s interval — a separate unit, so ~3% of a
      #   core that never shows up in dnsblockd's own counters. Re-arm it in the
      #   same change that adds the collector, never before: while the stats API
      #   wedges (plan T7, seen intermittently) samples fail closed and the file
      #   only ever carries `observer_ok 0`, which is a fleet-wide false red.
      otelEndpoint = null;
      otelObserver.enable = false;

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
        ) dnsLocal.cloudPublicRecords
        # Hosts that are not this one (dns-local.nix hostRecords), merged
        # last like on evo-x2: failover answers kaby.home.lan identically.
        // lib.mapAttrs' (host: ip: lib.nameValuePair "${host}.${domain}." ip) dnsLocal.hostRecords;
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

    # Metrics (2026-12-07): the same node_exporter evo-x2 scrapes on loopback,
    # on the same fleet port, but bound to the LAN — the Pi cannot host a
    # collector (886 MiB RAM; dnsblockd already holds ~445 MB), so evo-x2
    # PULLS from it. The collector renames every series to rpi3_node_*
    # (modules/nixos/services/signoz.nix) so not one evo-x2 rule or panel
    # changes meaning; the Pi's dashboards/alerts query the prefixed names.
    # Collectors are trimmed for this box: no btrfs/xfs/zfs/mdadm (ext4 SD
    # card), no nvme, no ipvs/nf_conntrack, no textfile directory (nothing
    # writes collector files here). hwmon IS on — the SoC temperature is the
    # only thermal signal a throttling Pi gives (its undervoltage events are
    # vcgencmd-only and invisible to node_exporter).
    prometheus.exporters.node = {
      enable = true;
      port = ports.signoz-node-exporter;
      listenAddress = "0.0.0.0";
      enabledCollectors = [
        "cpu"
        "diskstats"
        "filesystem"
        "hwmon"
        "loadavg"
        "meminfo"
        "netdev"
        "pressure"
        "stat"
        "systemd"
        "time"
        "vmstat"
      ];
      extraFlags = [
        "--collector.filesystem.mount-points-exclude=^/(dev|proc|sys|run).*$"
        "--collector.netdev.device-exclude=^(lo|wg.*|veth.*|br-.*|tailscale.*)$"
      ];
    };

    # NetBird mesh client (2026-12-07). The control plane already knows two
    # peers (evo-x2 + the owner's devices); the Pi joins it so VPN clients
    # reach the failover resolver and the owner can SSH in from off-LAN
    # (docs/services/net-vpn.md, phase-2 DNS nameserver group).
    #
    # FAIL-CLOSED, SELF-ARMING: the module renders sops.secrets.
    # netbird_setup_key from setupKey.sopsFile, so enabling without the
    # encrypted file would fail ACTIVATION on a box that is not at the desk.
    # The enable below is therefore the file's existence. OWNER STEP — the
    # only thing standing between this host and the mesh:
    #   1. NetBird dashboard → Setup Keys → new key for peer "rpi3"
    #      (reusable is fine; it must be an enrollment key, not evo-x2's).
    #   2. sops platforms/nixos/secrets/netbird-rpi3.yaml   (add
    #      `netbird_setup_key: <key>`; .sops.yaml already carries the
    #      evo-x2 + rpi3 recipients rule for that path).
    #   3. commit, then `nix run .#deploy-rpi3` — the login oneshot enrols.
    # RAM: the client is ~43 MiB RSS on evo-x2 (measured 2026-12-07); the Pi
    # had 223 MiB MemAvailable idle with the desktop at that moment.
    netbird-client = {
      enable = builtins.pathExists ../secrets/netbird-rpi3.yaml;
      name = "rpi3";
      # Client, never server: IP forwarding on a DNS failover node would
      # turn the failover resolver into a router for the mesh.
      routingFeatures = "client";
      setupKey.sopsFile = ../secrets/netbird-rpi3.yaml;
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

  # btop, dig and tree come from nix-base; glow and crush stay explicit here.
  environment.systemPackages = [
    pkgs.glow
    pkgs.nur.repos.charmbracelet.crush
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
