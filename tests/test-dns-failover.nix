# VM test for services.dns-failover (modules/nixos/services/dns-failover.nix):
# the keepalived VRRP pair that moves the DNS virtual address between evo-x2
# and rpi3-dns, RUN with the real module on two nodes.
#
# Why a VM: the module's central promise is "a failing DNS probe releases
# the virtual IP", and that promise was silently void in production, behind
# two defects that hid each other. keepalived drops to a script's user before
# it execs the probe; the NixOS module renders `user keepalived_script` (its
# default) and creates no such account, so keepalived refused the probe while
# loading its config ("Script user 'keepalived_script' does not exist",
# "(VI_DNS) track script chk_dns not found, ignoring") and every instance ran
# untracked. And the probe named `bind.dnsutils/bin/host`, a binary that
# package does not ship: with the account alone fixed the probe exited 127 on
# every run and both nodes sat in FAULT. A render check sees a well-formed
# file; only the daemon's own state shows either.
#
# Proves, two nodes on one segment (eth1, the harness's second VLAN):
#   1. The probe is registered: neither keepalived journal carries the
#      refusal lines, and the primary (priority 100) holds the address while
#      the backup (priority 50, nopreempt) stays BACKUP.
#   2. The probe is quiet: the resolver's output never reaches the journal
#      (keepalived execs an executable script directly, no shell runs).
#   3. DNS dies on the primary: it enters FAULT, releases the address, and
#      the backup takes it.
#   4. DNS returns on the primary: it holds the address again and the
#      backup yields.
#   5. A dead probe on the BACKUP keeps it out (FAULT), and with both probes
#      dead nobody holds the address: it disappears rather than naming a
#      resolver that cannot answer.
{
  pkgs,
  inputs,
}:
let
  lib = inputs.nixpkgs.lib;
  mod = (import ./shared.nix lib).mod inputs;

  # On the harness's second network, 192.168.2.0/24 (nodes are .1 and .2).
  vip = "192.168.2.53";
  vipCidr = "${vip}/24";
  passwordFile = pkgs.writeText "vrrp-test-env" "VRRP_AUTH_PASSWORD=vmtest53\n";

  # One node of the pair: the failover module plus the loopback resolver the
  # probe asks. One attrset, no `//` across the `services` key.
  node =
    priority:
    { ... }:
    {
      imports = [ (mod "dns-failover.nix" "dns-failover") ];

      services.dns-failover = {
        enable = true;
        virtualIP = vip;
        inherit priority passwordFile;
        interface = "eth1";
      };
      services.dnsmasq = {
        enable = true;
        resolveLocalQueries = false;
        settings = {
          port = 53;
          listen-address = "127.0.0.1";
          bind-interfaces = true;
          no-resolv = true;
          address = [ "/google.com/203.0.113.1" ];
        };
      };
    };
in
{
  name = "dns-failover";

  nodes = {
    primary = node 100;
    backup = node 50;
  };

  testScript = ''
    import time

    holds = "ip -4 -o addr show dev eth1 | grep -q '${vipCidr}'"
    # The LAST transition keepalived logged is the instance's current state.
    # (A whole-journal grep would pass on the boot-time lines: a node starts
    # in BACKUP, and whichever node's timer fires first is MASTER for a
    # moment until the higher priority preempts it.)
    last_state = "journalctl -u keepalived --no-pager | grep -o 'Entering [A-Z]* STATE' | tail -1 | awk '{print $2}'"

    def state(node):
        return node.succeed(last_state).strip()

    def refusal_lines(node):
        journal = node.succeed("journalctl -u keepalived --no-pager")
        return [line for line in journal.splitlines()
                if "does not exist" in line
                or "track script chk_dns not found" in line
                or "disabling" in line
                or "exited with status" in line]

    primary.start()
    backup.start()
    for node in primary, backup:
        node.wait_for_unit("dnsmasq.service")
        # keepalived is started by a 5 s boot-delay timer, not by the target;
        # a plain wait_for_unit gives up while the unit is still inactive.
        node.wait_until_succeeds("systemctl is-active --quiet keepalived.service", timeout=30)

    # 1. The probe is registered, and the higher priority holds the address
    time.sleep(10)
    for node in primary, backup:
        lines = refusal_lines(node)
        assert lines == [], "keepalived refused the DNS probe on " + node.name + ": " + " | ".join(lines)
    primary.wait_until_succeeds(holds, timeout=30)
    assert state(primary) == "MASTER", "the primary should be MASTER, is " + state(primary)
    assert state(backup) == "BACKUP", "the backup should be BACKUP, is " + state(backup)
    backup.fail(holds)

    # 2. The probe is quiet: three probe intervals pass, nothing is logged
    time.sleep(16)
    for node in primary, backup:
        probe_output = node.succeed(
            "journalctl -u keepalived --no-pager | grep -c -e 'Using domain server' -e 'has address' || true"
        ).strip()
        assert probe_output == "0", "the DNS probe leaks resolver output into the journal on " + node.name

    # 3. DNS dies on the primary: FAULT there, the backup takes the address
    primary.succeed("systemctl stop dnsmasq.service")
    primary.wait_until_fails(holds, timeout=90)
    primary.wait_until_succeeds(last_state + " | grep -qx FAULT", timeout=30)
    backup.wait_until_succeeds(holds, timeout=30)
    backup.wait_until_succeeds(last_state + " | grep -qx MASTER", timeout=30)

    # 4. DNS returns on the primary: it preempts back, the backup yields
    primary.succeed("systemctl start dnsmasq.service")
    primary.wait_until_succeeds(holds, timeout=90)
    primary.wait_until_succeeds(last_state + " | grep -qx MASTER", timeout=30)
    backup.wait_until_fails(holds, timeout=30)
    backup.wait_until_succeeds(last_state + " | grep -qx BACKUP", timeout=30)

    # 5. A dead probe on the backup keeps it out; both dead: nobody holds it
    backup.succeed("systemctl stop dnsmasq.service")
    backup.wait_until_succeeds(last_state + " | grep -qx FAULT", timeout=90)
    primary.succeed("systemctl stop dnsmasq.service")
    primary.wait_until_fails(holds, timeout=90)
    primary.wait_until_succeeds(last_state + " | grep -qx FAULT", timeout=30)
    time.sleep(10)
    backup.fail(holds)
    primary.fail(holds)
  '';
}
