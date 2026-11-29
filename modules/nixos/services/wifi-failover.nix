# Runbook: docs/services/wifi-failover.md
# WiFi standby failover — default-route guard for eno1, on two triggers: cable
# carrier and (2026-11-29) uplink reachability.
#
# DELEGATED to the collection module (inputs.nixos-modules.nixosModules.
# wifi-failover, repo github:LarsArtmann/nixos-modules — VM-tested in the
# collection's own checks.wifi-failover-vm, decisions in its
# checks.wifi-failover-state-machine): options, the watch script, unit
# definition, hardening, the gateway-resolution option, the dual-wan conflict
# assertion and the loose reverse-path filtering all live upstream. This file
# layers ONLY the SystemNix-specific concerns (collection-delegation recipe,
# docs/agents/integration-registry.md):
#   - gateway feed from networking.local.gateway (the fleet's local-network
#     option; upstream falls back to networking.defaultGateway when unset)
#   - the reachability trigger: on, with a desktop notice on every failover,
#     restore and outage and every 5 GiB of hotspot traffic (owner ruling
#     2026-11-29: "log only + desktop alert every 5 GB")
#   - integration-registry entry (unit-state monitoring only — the daemon
#     has no HTTP surface, vHost, tile, or backup)
{
  inputs,
  ...
}:
{
  flake.nixosModules.wifi-failover =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.wifi-failover;

      # True once the locked collection module declares the reachability
      # trigger. The lock before the float that carries it renders the
      # carrier-only unit, so this tree stays evaluable on both sides of that
      # float. Remove the guard with the float.
      hasReachability = options.services.wifi-failover ? reachabilityCheck;

      # Root reaches the desktop session only through the machined user bus
      # proxy (docs/agents/systemd.md): sd-bus ignores a foreign
      # XDG_RUNTIME_DIR, and the direct user bus is not connectable from a
      # hardened root unit. Without a logged-in session the call is a no-op,
      # never an error, and the daemon cuts it off after ten seconds anyway.
      desktopAlert = pkgs.writeShellApplication {
        name = "wifi-failover-desktop-alert";
        runtimeInputs = [
          pkgs.systemd
          pkgs.libnotify
        ];
        text = ''
          # <event> <summary> <body>: the failover daemon's alert hook
          # (events: failover, usage, restore, fallback-lost, outage,
          # outage-over).
          event="''${1:?event}"
          summary="''${2:?summary}"
          body="''${3:-}"

          # Baked in by the module; overridable so the contract test can
          # capture the call without a session.
          desktop_user="''${WIFI_FAILOVER_DESKTOP_USER:-${config.users.primaryUser}}"
          systemd_run="''${WIFI_FAILOVER_SYSTEMD_RUN:-systemd-run}"
          notify_send="''${WIFI_FAILOVER_NOTIFY_SEND:-${lib.getExe' pkgs.libnotify "notify-send"}}"

          urgency=normal
          expire_ms=15000
          case "$event" in
            failover) expire_ms=30000 ;;
            usage) expire_ms=10000 ;;
            outage | fallback-lost)
              # No internet at all is the one state that stays on screen
              # until it is gone.
              urgency=critical
              expire_ms=0
              ;;
          esac

          exec "$systemd_run" --machine="$desktop_user@.host" --user --collect \
            "$notify_send" -u "$urgency" -t "$expire_ms" -a "WiFi failover" "$summary" "$body"
        '';
      };
    in
    {
      imports = [ inputs.nixos-modules.nixosModules.wifi-failover ];

      config = lib.mkIf cfg.enable {
        # Service-integration registry entry: unit-state monitoring only (the
        # daemon has no HTTP surface, vHost, tile, or backup). Lives HERE,
        # not upstream: an `options ? services.integration` guard cannot
        # survive the enclosing mkIf cfg.enable with enable=true against an
        # undeclared option (2026-09-15 lesson) — the delegation layer is
        # always co-evaluated with integration.nix on this fleet.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          wifi-failover = {
            inherit (cfg) enable;
            vHost.layer = "none";
            monitored = true;
          };
        };

        services.wifi-failover =
          {
            # Fleet gateway truth (platforms/nixos/system/local-network.nix);
            # plain priority — the upstream null default never contests it.
            gateway = config.networking.local.gateway;
          }
          # Uplink reachability trigger (owner ruling 2026-11-29): defaults for
          # the probe (1.1.1.1 + 9.9.9.9, fail over after 30 s of silence,
          # promote back after 120 s of answers), the 5 GiB usage cadence and
          # the desktop hook.
          // lib.optionalAttrs hasReachability {
            reachabilityCheck.enable = true;
            fallbackUsageAlertBytes = 5 * 1024 * 1024 * 1024;
            alertCommand = "${desktopAlert}/bin/wifi-failover-desktop-alert";
          };
      };
    };
}
