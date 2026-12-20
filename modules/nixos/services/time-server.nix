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
#                                       first in networking.timeServers, and a
#                                       timer returns timesyncd to it when it
#                                       has moved on (client.reanchorEvery)
#
# A server without time (booted with no WAN and no RTC) answers
# `stratum 0, leap 3`, which systemd-timesyncd drops for the next server of
# its list; one that lost its sources keeps answering its drift-corrected
# clock (both measured 2026-12-18, the runbook has the numbers).
#
# systemd-timesyncd walks its list in order and keeps the first server that
# answers; it goes on when that one misses three replies or answers `not
# synchronised`, and it never comes back. So a client that looked while the
# server was down (its own start, a boot before the Pi, the Pi's restart)
# stays on a pool server until that one fails: evo-x2 sat on
# 0.nixos.pool.ntp.org from 2026-12-19 23:39, when its own deploy restarted
# timesyncd two hours before the Pi served, until a restart by hand on
# 2026-12-20 03:10. The client's re-anchor timer makes that walk again.
_: {
  flake.nixosModules.time-server =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      cfg = config.services.time-server;
      inherit (import ../../../lib/default.nix lib)
        harden
        onFailure
        ports
        serviceOneshotDefaults
        ;

      # One mode-3 request in one printf: its header byte and 47 zero
      # bytes. Two printf calls are two datagrams on the socket, and chronyd
      # drops a packet shorter than 48 bytes (the live harness, 2026-12-20).
      requestFormat = "\\x23" + lib.concatMapStringsSep "" (_: "\\x00") (lib.genList (i: i) 47);

      reanchor = pkgs.writeShellApplication {
        name = "time-server-reanchor";
        runtimeInputs = [ pkgs.systemd ];
        text = ''
          # The client's re-anchor (services.time-server.client): the module's
          # header says why it exists. Prints what it read and what it did.
          shopt -s execfail
          export LC_ALL=C

          address="$1"
          port="$2"
          state="/var/lib/time-server-reanchor/last-walk"

          # The address systemd-timesyncd is talking to, empty when none.
          current() {
            timedatectl show-timesync --property=ServerAddress --value 2>/dev/null || echo
          }

          # One mode-3 request and the first two bytes of the answer: leap
          # indicator, version and mode in the first, the stratum in the
          # second. Prints `leap version mode stratum`; with no answer inside
          # three seconds `9 0 0 0`, which no server says.
          probe() {
            local head first second code stratum
            code=0
            if ! exec 3<>"/dev/udp/$address/$port"; then
              echo "9 0 0 0"
              return 0
            fi
            if ! printf '${requestFormat}' >&3; then
              exec 3>&-
              echo "9 0 0 0"
              return 0
            fi
            # One read for both bytes: bash takes the whole datagram in, and
            # a second read finds nothing (measured 2026-12-20). read drops a
            # zero byte, so a zero stratum leaves the second byte empty.
            if ! IFS= read -r -N 2 -t 3 -u 3 head 2>/dev/null; then
              exec 3>&-
              echo "9 0 0 0"
              return 0
            fi
            exec 3>&-
            first="''${head:0:1}"
            second="''${head:1:1}"
            code=$(printf '%d' "'$first")
            stratum=0
            if [ -n "$second" ]; then
              stratum=$(printf '%d' "'$second")
            fi
            echo "$(( (code >> 6) & 3 )) $(( (code >> 3) & 7 )) $(( code & 7 )) $stratum"
          }

          now="$(current)"
          if [ "$now" = "$address" ]; then
            exit 0
          fi
          before="$now"
          if [ -z "$before" ]; then
            before="no server yet"
          fi
          read -r leap version mode stratum <<< "$(probe)"
          if
            [ "$leap" != 0 ] || [ "$version" -lt 3 ] || [ "$version" -gt 4 ] ||
              [ "$mode" != 4 ] || [ "$stratum" -lt 1 ] || [ "$stratum" -gt 15 ]
          then
            echo "time-server-reanchor: $address does not serve time yet (leap $leap, version $version, mode $mode, stratum $stratum); $before keeps the clock"
            exit 0
          fi
          # A walk that did not reach the server is not repeated within the
          # hour: a server this probe accepts and timesyncd refuses would
          # otherwise restart timesyncd on every run.
          last=0
          if [ -f "$state" ]; then
            read -r last < "$state" || true
          fi
          if ! [[ $last =~ ^[0-9]+$ ]]; then
            last=0
          fi
          now_s="$(date +%s)"
          if [ $(( now_s - last )) -lt 3600 ]; then
            echo "time-server-reanchor: the walk at $last did not reach $address; the next one starts an hour after it"
            exit 0
          fi
          mkdir -p "$(dirname "$state")"
          echo "$now_s" > "$state"
          echo "time-server-reanchor: systemd-timesyncd follows $before; walking its list again for $address"
          systemctl restart systemd-timesyncd.service
          after="$(current)"
          for _ in {1..30}; do
            if [ "$after" = "$address" ]; then
              break
            fi
            sleep 1
            after="$(current)"
          done
          if [ "$after" != "$address" ]; then
            echo "time-server-reanchor: systemd-timesyncd names '$after' after the walk, not $address; the next walk starts an hour from now"
            exit 1
          fi
          echo 0 > "$state"
          echo "time-server-reanchor: back on $address"
        '';
      };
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
              is down or not yet synchronised costs the client nothing. A
              timer (client.reanchorEvery) returns systemd-timesyncd to the
              LAN time server when it has moved on to another one.
            '';
          };

          reanchorEvery = lib.mkOption {
            type = lib.types.strMatching "^([0-9]+(s|min|h))+$";
            default = "5min";
            description = ''
              How often the client looks whether systemd-timesyncd still
              follows the LAN time server, and makes timesyncd walk its
              list again when the server answers in sync and timesyncd is
              on another one.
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
            assertion = !cfg.client.enable || config.services.timesyncd.enable;
            message = "time-server: `client.enable` names the servers of systemd-timesyncd and adds its re-anchor timer; a host that keeps time with another daemon lists its servers there (services.timesyncd.enable is off)";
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

        # The client's re-anchor (the module's header): root, two systemd
        # tools, and nothing to reach but the LAN time server.
        systemd.services.time-server-reanchor = lib.mkIf cfg.client.enable {
          description = "Return systemd-timesyncd to the LAN time server";
          inherit onFailure;
          after = [ "systemd-timesyncd.service" ];
          wants = [ "systemd-timesyncd.service" ];
          serviceConfig = lib.mkMerge [
            (harden { MemoryMax = "64M"; })
            (serviceOneshotDefaults { })
            {
              Type = "oneshot";
              StateDirectory = "time-server-reanchor";
              ExecStart = "${lib.getExe reanchor} ${cfg.address} ${toString ports.ntp}";
              TimeoutStartSec = "1min";
              RestrictAddressFamilies = [
                "AF_INET"
                "AF_NETLINK"
                "AF_UNIX"
              ];
              IPAddressAllow = [ cfg.address ];
              IPAddressDeny = [ "any" ];
            }
          ];
        };

        systemd.timers.time-server-reanchor = lib.mkIf cfg.client.enable {
          description = "Look every ${cfg.client.reanchorEvery} whether the clock still follows the LAN time server";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "2min";
            OnUnitActiveSec = cfg.client.reanchorEvery;
            AccuracySec = "30s";
          };
        };
      };
    };
}
