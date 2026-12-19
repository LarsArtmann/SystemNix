# Runbook: docs/services/time-server.md
# The LAN time server. One host (rpi3-dns) runs chrony, keeps syncing to its
# public sources and answers NTP on UDP 123 for the LAN. Every other NixOS
# host lists that server before the public pool and keeps systemd-timesyncd:
# with the server up a correct clock needs neither the WAN nor a resolver,
# and with the server down nothing changes.
#
#   services.time-server.enable         the server: chrony over the upstream
#                                       module, one `allow` line, one firewall
#                                       rule pinned to the LAN source
#   services.time-server.client.enable  a client: the server's address goes
#                                       first in networking.timeServers
#
# A server without time (booted with no WAN and no RTC) answers
# `stratum 0, leap 3`, which systemd-timesyncd drops for the next server of
# its list; one that lost its sources keeps answering its drift-corrected
# clock (both measured 2026-12-18, the runbook has the numbers).
_: {
  flake.nixosModules.time-server =
    {
      config,
      lib,
      options,
      ...
    }:
    let
      cfg = config.services.time-server;
      inherit (import ../../../lib/default.nix lib) ports;
    in
    {
      options.services.time-server = {
        enable = lib.mkEnableOption "the LAN time server (chrony answering NTP for the LAN)";

        address = lib.mkOption {
          type = lib.types.nonEmptyStr;
          default = config.networking.local.piIP;
          description = "LAN address of the time server, the address every client lists.";
        };

        allow = lib.mkOption {
          type = lib.types.nonEmptyStr;
          default = config.networking.local.subnet;
          description = "The subnet (CIDR) the server answers NTP requests from.";
        };

        client = {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = ''
              List the LAN time server first in networking.timeServers and
              the servers of client.fallbackServers after it: a server that
              is down or not yet synchronised costs the client nothing.
            '';
          };

          fallbackServers = lib.mkOption {
            type = lib.types.listOf lib.types.nonEmptyStr;
            default = options.networking.timeServers.default;
            description = ''
              The servers the client tries after the LAN time server. The
              default is the list nixpkgs gives every host that defines none
              of its own (read from that option's declaration, so it cannot
              drift from it).
            '';
          };
        };
      };

      config = {
        assertions = [
          {
            assertion = !(cfg.enable && cfg.client.enable);
            message = "time-server: `enable` and `client.enable` are both on; a host is the LAN time server or its client, never both";
          }
          {
            assertion = !(cfg.enable && builtins.elem cfg.address config.services.chrony.servers);
            message = "time-server: the server names its own address (${cfg.address}) as a time source (services.chrony.servers, by default networking.timeServers)";
          }
          {
            assertion = !(cfg.client.enable && cfg.address == config.networking.local.lanIP);
            message = "time-server: a client names its own address (${cfg.address}) as the time server";
          }
          {
            assertion = !cfg.enable || config.networking.firewall.enable;
            message = "time-server: the server's one firewall rule needs networking.firewall.enable; without the firewall UDP 123 is open on every interface";
          }
        ];

        services.chrony = lib.mkIf cfg.enable {
          enable = true;
          extraConfig = "allow ${cfg.allow}";
        };

        # The Pi keeps the explicit-port model (evo-x2 trusts its LAN
        # interface wholesale), so the accept is pinned to the LAN source,
        # like the node_exporter rule beside it. iptables, not ip46tables: an
        # IPv4 source in an ip6tables rule aborts the firewall script.
        networking.firewall.extraCommands = lib.mkIf cfg.enable ''
          iptables -w -A nixos-fw -s ${cfg.allow} -p udp --dport ${toString ports.ntp} -j nixos-fw-accept
        '';

        # The whole list in one definition, at mkBefore priority. A
        # definition at any priority replaces the option's default, so the
        # public servers come from client.fallbackServers; and a host that
        # lists servers of its own keeps them, after these.
        networking.timeServers = lib.mkIf cfg.client.enable (
          lib.mkBefore ([ cfg.address ] ++ cfg.client.fallbackServers)
        );
      };
    };
}
