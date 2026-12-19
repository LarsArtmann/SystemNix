# VM test for services.time-server (modules/nixos/services/time-server.nix):
# the LAN time server, RUN with the real module on three nodes and no WAN.
#
#   reference  the stand-in for the public pool: chronyd serving its local
#              clock at stratum 5; started late, so the server boots without
#              a source the way the Pi boots without WAN
#   server     the Pi's shape: the module, chrony, the firewall with the one
#              pinned rule; its source is the reference's address through
#              networking.timeServers, as the Pi's three public addresses are
#   client     the module's client half: systemd-timesyncd lists the server
#              first and the public pool after it
#
# Proves, on the harness's own network (eth1, 192.168.1.0/24; eth0 is
# QEMU's user network):
#   1. Without the reference the server has no time and keeps running: the
#      unit is active without a restart, its rule admits the client's request
#      and it answers `stratum 0, leap 3`, which the client does not follow.
#   2. With the reference up the server synchronises to it and the client to
#      the server: a correct clock with neither WAN nor resolver.
#   3. The client's rendered list names the server first and the pool after
#      it; the server runs chronyd and no timesyncd; the rule is the one the
#      module promises.
#
# tests/test-time-server-config.nix pins the real hosts and the assertions.
{
  pkgs,
  inputs,
}:
let
  lib = inputs.nixpkgs.lib;
  mod = (import ./shared.nix lib).mod inputs;
  timeServer = mod "time-server.nix" "time-server";
  localNetwork = ../platforms/nixos/system/local-network.nix;

  # The harness numbers the nodes by name: client .1, reference .2, server
  # .3 on its VLAN 1 (eth1). The script reads the server's address back
  # before it relies on it.
  referenceIP = "192.168.1.2";
  serverIP = "192.168.1.3";
  subnet = "192.168.1.0/24";

  # One mode-3 request, the three fields of the answer that matter.
  probe = pkgs.writeText "ntp-probe.py" ''
    import socket
    import sys

    address = sys.argv[1]
    request = b"\x1b" + 47 * b"\0"
    client = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    client.settimeout(5)
    client.sendto(request, (address, 123))
    reply, _ = client.recvfrom(1024)
    print("stratum=%d leap=%d mode=%d" % (reply[1], reply[0] >> 6, reply[0] & 7))
  '';
in
{
  name = "time-server";

  nodes = {
    reference =
      { ... }:
      {
        imports = [ localNetwork ];
        networking = {
          timeServers = [ ];
          firewall = {
            enable = true;
            allowedUDPPorts = [ 123 ];
          };
        };
        services.chrony = {
          enable = true;
          extraConfig = ''
            allow ${subnet}
            local stratum 5
          '';
        };
      };

    server =
      {
        config,
        pkgs,
        ...
      }:
      {
        imports = [
          timeServer
          localNetwork
        ];
        environment.systemPackages = [
          pkgs.chrony
          config.networking.firewall.package
        ];
        networking = {
          timeServers = [ referenceIP ];
          firewall.enable = true;
        };
        services.time-server = {
          enable = true;
          address = serverIP;
          allow = subnet;
        };
      };

    client =
      { lib, ... }:
      {
        imports = [
          timeServer
          localNetwork
        ];
        # The VM module switches timesyncd off; here it is the thing under test.
        services.timesyncd.enable = lib.mkForce true;
        environment = {
          systemPackages = [ pkgs.python3 ];
          etc."ntp-probe.py".source = probe;
        };
        services.time-server = {
          client.enable = true;
          address = serverIP;
        };
      };
  };

  testScript = ''
    import time

    server_ip = "${serverIP}"
    reference_ip = "${referenceIP}"
    probe = "python3 /etc/ntp-probe.py " + server_ip

    server.start()
    client.start()

    # 1. The server has no time: its source is not running.
    server.wait_for_unit("chronyd.service")
    client.wait_for_unit("systemd-timesyncd.service")
    addresses = server.succeed("hostname -I")
    assert server_ip in addresses.split(), "the server is not at " + server_ip + " (harness numbering changed?): " + addresses
    restarts = server.succeed("systemctl show -p NRestarts --value chronyd.service").strip()
    assert restarts == "0", "chronyd restarted " + restarts + " time(s) on a server without a source"
    assert server.succeed("systemctl is-active chronyd.service").strip() == "active"
    without_time = client.succeed(probe).strip()
    assert without_time == "stratum=0 leap=3 mode=4", "a server without time must answer stratum 0 and leap 3, answered: " + without_time
    time.sleep(20)
    followed = client.succeed("timedatectl show -p NTPSynchronized --value").strip()
    assert followed == "no", "the client followed a server without time (NTPSynchronized=" + followed + ")"

    # 2. The source comes up. A chronyd that started without it backs off
    #    (its poll interval doubles), and the runbook records what that cost
    #    here: for 180 s after the reference's chronyd was active, the server
    #    had still not selected it. So the server's chronyd is started afresh, the way the
    #    Pi starts when its WAN is already up: a fresh chronyd polls with
    #    iburst. The client is NOT restarted: it has to find the server again
    #    on its own.
    reference.start()
    reference.wait_for_unit("chronyd.service")
    server.succeed("systemctl restart chronyd.service")
    server.wait_for_unit("chronyd.service")
    server.wait_until_succeeds("chronyc tracking | grep -q 'Leap status *: *Normal'", timeout=120)
    client.wait_until_succeeds("timedatectl show -p NTPSynchronized --value | grep -qx yes", timeout=600)
    status = client.succeed("timedatectl timesync-status")
    assert "Server: " + server_ip + " (" + server_ip + ")" in status, "the client does not name the LAN time server:\n" + status
    with_time = client.succeed(probe).strip()
    assert with_time == "stratum=6 leap=0 mode=4", "a synchronised server must answer the source stratum plus one, answered: " + with_time

    # 3. What each node runs and renders.
    # -n: chronyc prints a source by host name when the VM's hosts file knows it.
    sources = [line for line in server.succeed("chronyc -n sources").splitlines() if reference_ip in line]
    assert len(sources) == 1 and sources[0].startswith("^*"), "the reference is not the server's selected source:\n" + "\n".join(sources)
    # is-active exits non-zero for an inactive unit, which is the wanted answer.
    timesyncd = server.succeed("systemctl is-active systemd-timesyncd.service || true").strip()
    assert timesyncd == "inactive", "timesyncd must not run beside chronyd on the server: " + timesyncd
    fallback = client.succeed("grep '^FallbackNTP=' /etc/systemd/timesyncd.conf").strip()
    expected = "FallbackNTP=" + server_ip + " 0.nixos.pool.ntp.org 1.nixos.pool.ntp.org 2.nixos.pool.ntp.org 3.nixos.pool.ntp.org"
    assert fallback == expected, "the client's list must name the server first and the pool after it:\n" + fallback
    rules = [line for line in server.succeed("iptables -S nixos-fw").splitlines() if "--dport 123" in line]
    assert len(rules) == 1, "UDP 123 must have exactly one rule:\n" + "\n".join(rules)
    # iptables prints implicit matches (-m udp) in its own dialect; the words
    # of the rule are the contract, not its spacing.
    words = rules[0].split()
    for wanted in ["-A", "nixos-fw", "-s", "${subnet}", "-p", "udp", "--dport", "123", "-j", "nixos-fw-accept"]:
        assert wanted in words, "the rule must admit " + wanted + " from the LAN subnet only:\n" + rules[0]
    server.shutdown()
  '';
}
