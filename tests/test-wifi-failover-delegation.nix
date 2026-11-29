# Pin for the wifi-failover delegation layer (modules/nixos/services/
# wifi-failover.nix) on the evo-x2 render: pure eval, no VM (2026-11-29).
#
# The collection module owns the daemon; the delegation layer owns the three
# things that must not rot silently: the gateway feed, the reachability
# trigger with its 5 GiB usage cadence and the desktop hook, and the hook's
# call shape. The trigger is wired only when the LOCKED collection module
# declares those options (a lock from before the 2026-11-29 float renders the
# carrier-only unit), so this check must stay green on both sides of that
# float and says which side it is on. The hook is executed here against a
# stand-in for systemd-run, so the machined user-bus call is pinned argument
# by argument without a desktop session.
{
  pkgs,
  inputs,
}:
let
  lib = inputs.nixpkgs.lib;
  host = inputs.self.nixosConfigurations.evo-x2;
  cfg = host.config.services.wifi-failover;
  service = host.config.systemd.services.wifi-failover.serviceConfig;
  env = lib.toList service.Environment;

  # The unit environment as an attrset ("GW=192.168.1.1" -> "192.168.1.1").
  envValue =
    name:
    let
      hits = builtins.filter (e: lib.hasPrefix "${name}=" e) env;
    in
    if hits == [ ] then null else lib.removePrefix "${name}=" (builtins.head hits);
  hasReachability = host.options.services.wifi-failover ? reachabilityCheck;
  caps = lib.concatStringsSep " " (map toString (lib.toList service.CapabilityBoundingSet));
  usageCadence = 5 * 1024 * 1024 * 1024;
  hook = envValue "ALERT_COMMAND";
  sysctl = host.config.boot.kernel.sysctl;

  cases = [
    {
      name = "gateway-no-longer-fed-from-networking.local.gateway";
      pass = (envValue "GW") == host.config.networking.local.gateway;
    }
    {
      name = "fallback-interface-no-longer-trusted";
      pass = builtins.elem cfg.fallbackInterface host.config.networking.firewall.trustedInterfaces;
    }
    {
      name = "integration-registry-entry-missing";
      pass = host.config.services.integration ? wifi-failover;
    }
    {
      name = "reachability-trigger-not-enabled";
      pass = !hasReachability || (envValue "PROBE_ENABLED") == "1";
    }
    {
      name = "usage-alert-cadence-is-not-5GiB";
      pass = !hasReachability || (envValue "USAGE_ALERT_BYTES") == toString usageCadence;
    }
    {
      name = "alert-hook-is-not-the-desktop-hook-executable";
      pass = !hasReachability || (hook != null && lib.hasSuffix "/bin/wifi-failover-desktop-alert" hook);
    }
    {
      name = "reachability-probe-lacks-CAP_NET_RAW";
      pass = !hasReachability || lib.hasInfix "CAP_NET_RAW" caps;
    }
    {
      name = "loose-reverse-path-filtering-not-set-on-both-interfaces";
      pass =
        !hasReachability
        || (
          (sysctl."net.ipv4.conf.${cfg.ethernetInterface}.rp_filter" or null) == 2
          && (sysctl."net.ipv4.conf.${cfg.fallbackInterface}.rp_filter" or null) == 2
        );
    }
    {
      # The lock before the float: the layer must keep the carrier-only unit
      # exactly as it was (no probe, no raw socket, no hook).
      name = "pre-float-lock-must-stay-carrier-only";
      pass =
        hasReachability
        || (
          # (the pre-float module does not know the variable at all)
          (envValue "PROBE_ENABLED") == null && hook == null && !(lib.hasInfix "CAP_NET_RAW" caps)
        );
    }
  ];
  broken = map (c: c.name) (builtins.filter (c: !c.pass) cases);

  # The hook's call shape, argument by argument. The stand-in prints its argv.
  fakeSystemdRun = pkgs.writeShellScript "fake-systemd-run" ''
    printf '%s\n' "$@"
  '';
  # <event> <urgency> <expire ms>
  hookCases = [
    [
      "failover"
      "normal"
      "30000"
    ]
    [
      "usage"
      "normal"
      "10000"
    ]
    [
      "restore"
      "normal"
      "15000"
    ]
    [
      "outage-over"
      "normal"
      "15000"
    ]
    [
      "outage"
      "critical"
      "0"
    ]
    [
      "fallback-lost"
      "critical"
      "0"
    ]
  ];
  hookCheck =
    if !hasReachability then
      ""
    else
      ''
        run_hook() {
          WIFI_FAILOVER_DESKTOP_USER="$1" \
          WIFI_FAILOVER_SYSTEMD_RUN=${fakeSystemdRun} \
          WIFI_FAILOVER_NOTIFY_SEND=/stand-in/notify-send \
            ${hook} "$2" "the summary" "the body"
        }
        expect() {
          local event="$1" urgency="$2" expire="$3" out
          out="$(run_hook alice "$event")"
          printf '%s\n' \
            "--machine=alice@.host" "--user" "--collect" "/stand-in/notify-send" \
            "-u" "$urgency" "-t" "$expire" "-a" "WiFi failover" "the summary" "the body" > expected
          if ! diff -u expected <(printf '%s\n' "$out") > diff.out; then
            echo "wifi-failover-delegation: hook argv changed for event $event:"
            cat diff.out
            exit 1
          fi
        }
        ${lib.concatStringsSep "\n" (map (c: "expect ${lib.concatStringsSep " " c}") hookCases)}
      '';
in
if broken != [ ] then
  pkgs.runCommand "wifi-failover-delegation-check" { } ''
    echo "wifi-failover-delegation check FAILED for: ${lib.concatStringsSep ", " broken}"
    exit 1
  ''
else
  pkgs.runCommand "wifi-failover-delegation-check" { } ''
    set -eu
    ${hookCheck}
    echo "wifi-failover-delegation: delegation layer pinned (reachability trigger ${
      if hasReachability then "enabled" else "not in the locked collection module: carrier-only"
    })" > $out
  ''
