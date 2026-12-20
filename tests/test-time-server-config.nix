# Pure-eval test for services.time-server (the LAN time server,
# modules/nixos/services/time-server.nix). No VM boot.
#
#   1. The real hosts, read from their evaluated configurations: rpi3-dns is
#      the server (chrony on, timesyncd off, its public addresses as sources,
#      UDP 123 admitted by one rule and one rule only); evo-x2, kaby and
#      broadwell are clients (the Pi first, the public pool unchanged after
#      it); the kaby install image is neither.
#   2. The module's four assertions, each exercised on a minimal host that
#      trips exactly it, beside a clean server and a clean client that trip
#      none.
#
# tests/test-time-server.nix runs the module on three VMs.
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;
  mod = (import ./shared.nix lib).mod inputs;
  timeServer = mod "time-server.nix" "time-server";
  localNetwork = ../platforms/nixos/system/local-network.nix;

  host = name: inputs.self.nixosConfigurations.${name}.config;
  pi = host "rpi3-dns";
  piAddress = pi.networking.local.piIP;
  # The list nixpkgs gives every host that overrides nothing.
  pool = [
    "0.nixos.pool.ntp.org"
    "1.nixos.pool.ntp.org"
    "2.nixos.pool.ntp.org"
    "3.nixos.pool.ntp.org"
  ];
  clients = map host [
    "evo-x2"
    "kaby"
    "broadwell"
  ];

  addressLiteral = address: builtins.match "^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+$" address != null;

  evalConfig =
    settings:
    (lib.nixosSystem {
      inherit system;
      modules = [
        {
          system.stateVersion = "26.11";
        }
        localNetwork
        timeServer
        settings
      ];
    }).config;

  # The messages of the module's assertions, as the eval prints them (the
  # base modules' own assertions about a bootable system are not its).
  failures =
    settings:
    map (a: a.message) (
      lib.filter (
        a: !(builtins.deepSeq a.assertion a.assertion) && lib.hasPrefix "time-server: " a.message
      ) (evalConfig settings).assertions
    );

  rule = subnet: "iptables -w -A nixos-fw -s ${subnet} -p udp --dport 123 -j nixos-fw-accept";

  serverUp = {
    services.time-server.enable = true;
    networking.firewall.enable = true;
  };
  cleanServer = evalConfig serverUp;
  cleanClient = evalConfig { services.time-server.client.enable = true; };

  cases = [
    {
      name = "pi-is-the-server";
      msg = "rpi3-dns must run the time server on chrony, with timesyncd and RTC tracking off";
      ok =
        pi.services.time-server.enable
        && pi.services.chrony.enable
        && !pi.services.timesyncd.enable
        && !pi.services.chrony.enableRTCTrimming
        && pi.services.time-server.client.enable == false;
    }
    {
      name = "pi-sources-are-addresses-and-not-itself";
      msg = "the Pi's sources must be its own networking.timeServers: IPv4 literals, none of them the Pi";
      ok =
        pi.services.chrony.servers == pi.networking.timeServers
        && pi.networking.timeServers != [ ]
        && builtins.all addressLiteral pi.networking.timeServers
        && !builtins.elem piAddress pi.networking.timeServers;
    }
    {
      name = "pi-admits-the-lan-by-one-rule";
      msg = "UDP 123 on the Pi must be admitted by the one pinned rule, not by allowedUDPPorts";
      ok =
        pi.networking.firewall.enable
        && lib.hasInfix (rule pi.networking.local.subnet) pi.networking.firewall.extraCommands
        && !builtins.elem 123 pi.networking.firewall.allowedUDPPorts;
    }
    {
      name = "pi-chrony-allows-the-lan";
      msg = "chrony.conf must carry the allow line for the LAN subnet";
      ok = lib.strings.trim pi.services.chrony.extraConfig == "allow ${pi.networking.local.subnet}";
    }
    {
      name = "clients-list-the-pi-first";
      msg = "evo-x2, kaby and broadwell must list the Pi first, the pool unchanged after it, on timesyncd";
      ok = builtins.all (
        h:
        h.services.time-server.client.enable
        && !h.services.time-server.enable
        && h.networking.timeServers == [ piAddress ] ++ pool
        && h.services.timesyncd.enable
        && !h.services.chrony.enable
      ) clients;
    }
    {
      name = "kaby-image-lists-nothing-of-the-lan";
      msg = "the install image must keep the plain pool: it boots on any network";
      ok =
        (host "kaby-iso").networking.timeServers == pool
        && !(host "kaby-iso").services.time-server.client.enable;
    }
    {
      name = "client-order-survives-the-defaults";
      msg = "a minimal client must render the address ahead of the pool nixpkgs declares, and a host's own servers after both";
      ok =
        cleanClient.networking.timeServers == [ piAddress ] ++ pool
        &&
          (evalConfig {
            services.time-server.client.enable = true;
            networking.timeServers = [ "10.0.0.1" ];
          }).networking.timeServers == [
            piAddress
          ]
          ++ pool
          ++ [ "10.0.0.1" ]
        && failures { services.time-server.client.enable = true; } == [ ];
    }
    {
      name = "clean-server-trips-nothing";
      msg = "a minimal server must trip no assertion, run chrony and drop timesyncd";
      ok =
        failures serverUp == [ ]
        && cleanServer.services.chrony.enable
        && !cleanServer.services.timesyncd.enable;
    }
    {
      name = "both-roles-refused";
      msg = "a host that enables both roles must fail on the both-on assertion, on listing its own address as a source, and, because chrony switches timesyncd off there, on the re-anchor needing it; on nothing else";
      ok =
        failures {
          services.time-server = {
            enable = true;
            client.enable = true;
          };
          networking.firewall.enable = true;
        } == [
          "time-server: `enable` and `client.enable` are both on; a host is the LAN time server or its client, never both"
          "time-server: the server names its own address (${piAddress}) as a time source (services.chrony.servers, by default networking.timeServers)"
          "time-server: `client.enable` names the servers of systemd-timesyncd and adds its re-anchor timer; a host that keeps time with another daemon lists its servers there (services.timesyncd.enable is off)"
        ];
    }
    {
      name = "server-as-its-own-source-refused";
      msg = "a server that names its own address as a source must fail on exactly that assertion";
      ok =
        failures {
          services.time-server.enable = true;
          networking = {
            firewall.enable = true;
            timeServers = [ piAddress ];
          };
        } == [
          "time-server: the server names its own address (${piAddress}) as a time source (services.chrony.servers, by default networking.timeServers)"
        ];
    }
    {
      name = "client-as-its-own-server-refused";
      msg = "a client whose address is its own must fail on exactly that assertion";
      ok =
        failures {
          services.time-server.client.enable = true;
          networking.local.lanIP = piAddress;
        } == [ "time-server: a client names its own address (${piAddress}) as the time server" ];
    }
    {
      name = "clients-reach-for-the-pi-again";
      msg = "every client must run the re-anchor every five minutes: its timer enabled, its run bound to the Pi's address and port";
      ok = builtins.all (
        h:
        h.systemd.timers.time-server-reanchor.wantedBy == [ "timers.target" ]
        && h.systemd.timers.time-server-reanchor.timerConfig.OnUnitActiveSec == "5min"
        && lib.hasInfix "${piAddress} 123" h.systemd.services.time-server-reanchor.serviceConfig.ExecStart
        && h.systemd.services.time-server-reanchor.serviceConfig.IPAddressAllow == [ piAddress ]
      ) clients;
    }
    {
      name = "server-and-image-have-no-re-anchor";
      msg = "the Pi and the install image carry no re-anchor timer: only a client returns to the server";
      ok =
        !(pi.systemd.timers ? time-server-reanchor)
        && !((host "kaby-iso").systemd.timers ? time-server-reanchor);
    }
    {
      name = "client-without-timesyncd-refused";
      msg = "a client that does not run systemd-timesyncd must fail on exactly that assertion";
      ok =
        failures {
          services.time-server.client.enable = true;
          services.timesyncd.enable = false;
        } == [
          "time-server: `client.enable` names the servers of systemd-timesyncd and adds its re-anchor timer; a host that keeps time with another daemon lists its servers there (services.timesyncd.enable is off)"
        ];
    }
    {
      name = "server-without-firewall-refused";
      msg = "a server on a host without the firewall must fail on exactly that assertion";
      ok =
        failures {
          services.time-server.enable = true;
          networking.firewall.enable = false;
        } == [
          "time-server: the server's one firewall rule needs networking.firewall.enable; without the firewall UDP 123 is open on every interface"
        ];
    }
  ];

  failed = builtins.filter (c: !c.ok) cases;
  okLines = lib.concatStringsSep "\n" (map (c: "OK   ${c.name}") cases) + "\n";
  report =
    "time-server eval test FAILED: ${toString (builtins.length failed)} of"
    + " ${toString (builtins.length cases)} cases\n"
    + lib.concatMapStrings (c: "FAIL ${c.name}: ${c.msg}\n") failed;
in
if failed == [ ] then
  pkgs.runCommand "time-server-eval-test"
    {
      inherit okLines;
      passAsFile = [ "okLines" ];
    }
    ''
      cat "$okLinesPath"
      echo "time-server eval test: all ${toString (builtins.length cases)} cases OK"
      touch $out
    ''
else
  pkgs.runCommand "time-server-eval-test"
    {
      inherit report;
      passAsFile = [ "report" ];
    }
    ''
      cat "$reportPath"
      exit 1
    ''
