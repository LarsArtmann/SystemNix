# Offline banner — yellow top-strip while offline. SystemNix wrapper around
# the upstream module.
#
# The upstream module (inputs.offline-banner.nixosModules.default,
# github:LarsArtmann/offline-banner — extracted from this file 2026-10-16 at
# v3 behavior: bar push-down animation, last-online caption, click-dismiss)
# provides every option (enable, package, checkIntervalSeconds, probeHost,
# probeTimeoutSeconds, failuresToShow, layerNamespace, and since 2026-11-10
# the tcpProbeHost/tcpProbePort/dnsProbeName/degradedDwellSeconds leg
# options) plus the systemd user service and the inline Quickshell QML. The
# OFFLINE_BANNER_* env vars stay the public runtime-tuning surface (drop-in
# retuning, demos). This file layers only the SystemNix facts upstream cannot
# know: the live-parity layer namespace (systemnix:offline-banner — what the
# niri-msg-layers verification recipes grep) and the DNS leg's external name
# (this host's dnsblockd answers upstream's default with its block page).
# The env-contract and PATH-resolution gates belong upstream and are there
# (`module-contract` resolves the rendered PATH and runs on the nixpkgs this
# flake follows); the local assertion pins just the two overrides' resolved
# values plus the exact pkgs.getent entry, which is the slice a relock to a
# regressed upstream could drift past their CI unseen from here.
# Deep context: docs/agents/desktop.md §Offline banner + the upstream repo's
# README/AGENTS; module debts (observability, VM test, IPv6 leg, demo mode)
# live in the upstream repo's TODO_LIST.
{
  inputs,
  lib,
  ...
}:
{
  flake.nixosModules.offline-banner =
    {
      config,
      pkgs,
      ...
    }:
    {
      imports = [ inputs.offline-banner.nixosModules.default ];

      config.services.offline-banner.layerNamespace = "systemnix:offline-banner";

      # The DNS leg's name must be EXTERNAL, unblocked, and outside the
      # local zones. Upstream's default (one.one.one.one) sits in
      # HaGeZi-doh, so dnsblockd answered it with the block page
      # 192.168.1.200 from config alone — no upstream lookup — and the
      # leg read green through any WAN outage (2026-11-18 live:
      # `getent ahostsv4 one.one.one.one` -> 192.168.1.200). lars.software
      # is ours (Firebase 199.36.158.100), absent from dns_local_records
      # and every blocklist. Cache caveat: TTL 3600, so dnsblockd can hold
      # the leg green up to ~1 h into an outage — since the 2026-11-22
      # upstream ladder fix this only delays the DEGRADED classification
      # while icmp stays up; icmp+tcp both down fires OFFLINE regardless
      # of the cache (the pre-fix QML sat a real 15-min outage invisible:
      # phase=degraded forever, dwell bug on top).
      config.services.offline-banner.dnsProbeName = "lars.software";

      config.systemd.user.services.offline-banner.serviceConfig.MemoryLow = lib.mkIf (
        config.services.offline-banner.enable && (config.systemnix.desktopReclaimFloor or "0") != "0"
      ) "128M";

      # Host-contract pin (queue row 1453, executed 2026-11-10; trimmed
      # 2026-12-07). Updated 2026-12-07: upstream's own `module-contract`
      # check now RESOLVES the rendered PATH (`command -v timeout getent
      # ping head cut`) and owns the OFFLINE_BANNER_* env-contract leg, on
      # the nixpkgs this flake follows — so a local copy of that gate only
      # re-checks their CI. What upstream cannot see, and a relock to a
      # regressed revision could undo invisibly here, is three things: the
      # two host overrides above winning the module-system merge, the DNS
      # env value the QML actually reads, and a PATH carrying THIS
      # nixpkgs' standalone pkgs.getent (gen-995 shipped pkgs.glibc where
      # this nixpkgs keeps getent as its own package; the dns leg failed
      # all 1448 probes while every name-grep stayed green). The getent
      # leg is EXACT (a real PATH entry, not a substring) so a store path
      # merely CONTAINING "getent" cannot satisfy it; referencing
      # pkgs.getent here also makes a nixpkgs that stops shipping it fail
      # THIS eval loudly instead of re-importing a phantom through a
      # relock.
      config.assertions = lib.mkIf config.services.offline-banner.enable [
        {
          assertion =
            let
              env = config.systemd.user.services.offline-banner.environment;
            in
            config.services.offline-banner.layerNamespace == "systemnix:offline-banner"
            && (env.OFFLINE_BANNER_DNS_NAME or null) == "lars.software"
            && lib.elem "${pkgs.getent}/bin" (lib.splitString ":" (env.PATH or ""));
          message = "offline-banner: host contract drifted — expected layerNamespace systemnix:offline-banner, OFFLINE_BANNER_DNS_NAME lars.software (the one external name this host's dnsblockd does not answer with its block page) and an exact ${pkgs.getent}/bin PATH entry; upstream's module-contract check owns the rest of the env/PATH contract";
        }
      ];
    };
}
