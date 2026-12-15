{
  config,
  options,
  lib,
  pkgs,
  ...
}:
{
  imports = [ ../../common/dns-resolver.nix ];
  # Networking configuration
  networking = {
    hostName = "evo-x2"; # Machine name
    domain = "home.lan"; # Base domain for all local services

    # NetworkManager manages WiFi only; ethernet (eno1) stays on static IP
    networkmanager = {
      enable = true;
      wifi.backend = "iwd";
      unmanaged = [
        "eno1"
        "interface-name:eno1"
      ];
      dns = "none"; # Keep dnsblockd as the sole resolver
    };
    enableIPv6 = true;

    # Static pins for the names an UNATTENDED job resolves, whose only
    # authoritative resolver is dnsblockd (127.0.0.1). The resolv.conf
    # fallback (9.9.9.9, see dns-resolver.nix) cannot answer the private
    # home.lan zone, so a NixOS switch that restarts or overloads dnsblockd
    # opens a resolution window that fails CI and the catalog serving-sync
    # (2026-10-14: runs 84/85 died at 19:07 after a switch restarted
    # dnsblockd; runs 94/96 died mid-job at 20:15 during a switch-time stall).
    # nsswitch resolves `files` BEFORE `dns`, so these entries keep resolving
    # through the window. Keep this list to names consumed by unattended jobs
    # — interactive browsing still uses the full dnsblockd zone.
    hosts."${config.networking.local.lanIP}" = [
      "forgejo.home.lan"
      "catalog.home.lan"
    ];

    # Firewall - deny by default, trust LAN, allow public-facing ports
    firewall = {
      enable = true;
      trustedInterfaces = [ "eno1" ];
      allowedTCPPorts = [
        22
        53
        80
        443
      ];
      allowedUDPPorts = [
        53
        853
        443
      ]; # 53=plain DNS + DoQ, 853=DoQ-over-QUIC, 443=HTTP/3 QUIC (caddy serves
      # h3 and advertises it via Alt-Svc — dropping UDP/443 here sent every
      # VPN/external client chasing QUIC into a blackhole before the TCP
      # fallback; LAN is unaffected either way, eno1 is a trusted interface)
    };

    # Static IP configuration
    useDHCP = false;
    interfaces.eno1 = {
      useDHCP = false;
      ipv4.addresses = [
        {
          address = config.networking.local.lanIP;
          prefixLength = 24;
        }
      ];
    };
    defaultGateway = config.networking.local.gateway;
  };

  # GitHub SSH host-key pinning (2026-09-10, adopted from paepckehh/nixos
  # siteconfig). The `git insteadOf` rewrite sends github.com traffic over
  # git+ssh (deploy keys, private flake inputs, pushes) — pinning the host
  # key system-wide turns any SSH MITM into a loud failure instead of a
  # silent TOFU accept. Key verified against https://api.github.com/meta
  # (ssh_keys + SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU) at pin
  # time. GitHub rotates keys RARELY but DOES rotate (RSA 2023-03) — a
  # rotation fails LOUDLY here (every git+ssh op); fix = update this pin.
  programs.ssh.knownHosts.github = {
    hostNames = [
      "github.com"
      "ssh.github.com"
    ];
    publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";
  };

  # dhcpcd disabled - using static IP
  networking.dhcpcd.enable = false;

  systemd = {
    # Prevent dbus-broker and polkit from restarting on every rebuild.
    # These services have X-Restart-Triggers tied to the system-path hash,
    # which changes whenever any package changes — causing a full D-Bus restart
    # that drops network connections (SSH, etc). Reload is sufficient for
    # picking up new D-Bus service files.
    services = {
      dbus-broker = {
        restartIfChanged = lib.mkForce false;
        reloadIfChanged = lib.mkForce false;
      };
      # polkit reads its actions at start and at a reload, and it keeps watching its action
      # directory by the inode /run/current-system/sw/share/polkit-1/actions had when it
      # started: after a switch the watch stays on the old generation, and an action a package
      # newly ships is never read (KeePassXC Quick Unlock, 2026-12-11). A switch reloads a
      # changed unit only when it carries X-ReloadIfChanged (switch-to-configuration-ng,
      # handle_modified_unit), and polkit's restartTriggers entry, the system path, makes the
      # unit "changed" on nearly every switch: with the restart off and no reload, nothing
      # happened until a reboot. The reload re-reads actions and rules and keeps the registered
      # authentication agents. nixpkgs warns when a reloadTriggers entry sits beside
      # reloadIfChanged, so its rules trigger is cleared here and the rules file is a
      # restartTriggers entry instead: a change to it changes the unit, which the reload reads.
      polkit = {
        restartIfChanged = false;
        reloadIfChanged = true;
        reloadTriggers = lib.mkForce [ ];
        restartTriggers = lib.optionals config.security.polkit.enable [
          config.environment.etc."polkit-1/rules.d/10-nixos.rules".source
        ];
      };

      # nix-daemon: deprioritize builds so SSH/desktop/services keep I/O priority.
      # BFQ respects IOSchedulingClass — nix builds get best-effort/7 (lowest BE),
      # while interactive sessions stay at default BE/4. Nice=10 drops CPU priority
      # so builds don't starve the desktop under heavy compilation.
      nix-daemon = {
        restartIfChanged = true;
        serviceConfig = {
          LimitNOFILE = 65536;
          IOSchedulingClass = lib.mkForce "best-effort";
          IOSchedulingPriority = lib.mkForce 7;
          Nice = 10;
          # nix-daemon is critical infrastructure — it must be the LAST process
          # killed under memory pressure. Two independent OOM mechanisms exist:
          #
          # 1. systemd-oomd (PSI-based): ManagedOOMPreference = "omit" tells oomd
          #    to NEVER select nix-daemon for killing. oomd kills other services
          #    first. This alone fixed the 2026-08-12 outage where oomd killed
          #    nix-daemon mid-build (4-8G peak) → socket activation re-triggered
          #    → start-limit-hit → "Connection refused" on ALL nix operations.
          #
          # 2. Kernel OOM killer (invoked only when system is truly exhausted):
          #    OOMScoreAdjust = -1000 makes nix-daemon the absolute lowest kill
          #    priority. The kernel OOM killer scores every process 0-1000 and
          #    kills the highest scorer; -1000 means "never kill this unless
          #    there is literally nothing else left." This protects against the
          #    scenario where ManagedOOMPreference=omit prevents oomd from
          #    killing nix-daemon, but the system genuinely runs out of RAM and
          #    the kernel's own OOM killer fires.
          #
          # Together: oomd never touches it, kernel OOM killer targets it last.
          # If nix-daemon IS killed, it means the system was completely out of
          # memory with no other reclaimable processes — a hard reboot was
          # imminent anyway.
          ManagedOOMPreference = "omit";
          OOMScoreAdjust = -1000;

          # ── Workload admission control (2026-08-22 freeze class) ──────────
          # Every nix build — user- or root-initiated, interactive or CI —
          # executes inside this unit's cgroup (the daemon multiplexes all
          # builders). The 2026-08-22 05:49 freeze census counted 10 concurrent
          # builds × 4-8 GB against a zram-full machine, with NOTHING bounding
          # their aggregate footprint (oomd-exempt + no MemoryHigh).
          # MemoryHigh (NOT MemoryMax) throttles instead of killing: past
          # 32 GB the kernel reclaims/swaps the builders' pages, so builds
          # slow down while SSH/desktop/services keep headroom. The daemon
          # itself is tiny — anything above this line is build working set.
          MemoryHigh = "32G";
        };
      };
    };

    user.services.dbus-broker = {
      restartIfChanged = lib.mkForce false;
      reloadIfChanged = lib.mkForce false;
    };

    # Increase file descriptor limits to prevent "Too many open files" errors
    settings.Manager = {
      DefaultLimitNOFILE = 65536;
      DefaultLimitNPROC = 65536;
    };
  };

  # Enable CUPS to print documents.
  services.printing.enable = true;
  services.printing.drivers = [ pkgs.gutenprint ];

  # Enable SANE for scanning (Canon PIXMA MG2500 scanner, Brother ADS-1800W).
  # sane-backends itself must NOT be listed in extraBackends: enable already
  # installs it (hardware.sane.backends-package), and since nixpkgs 78cc855
  # every extra backend must carry passthru.saneBackendNames, which the
  # package itself does not: the old line failed every toplevel eval after
  # the 2026-11-29 lock wave (642188bca).
  hardware.sane.enable = true;
  # Brother ADS-1800W (USB): not in sane-backends, all four USB interfaces are
  # vendor-proprietary (no IPP-USB, so no eSCL route) — requires brscan5.
  hardware.sane.brscan5.enable = true;

  # nix.gc is defined in platforms/common/nix-settings.nix (shared)

  # Service-integration registry entry: unit-state monitoring for the nix
  # daemon (the 2026-08-22 oomd-kill class made daemon liveness a monitored
  # surface; the daemon is always present on this host, so the entry is
  # unconditional like the rest of this host-configuration module).
  services.integration = lib.optionalAttrs (options ? services.integration) {
    nix-daemon = {
      vHost.layer = "none";
      monitored = true;
    };
  };
}
