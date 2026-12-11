# VM test for kaby's installed profile: the static address, across a reboot.
#
# The bug class (found 2026-12-10, before any hardware existed): the plan's
# own verification, an eval and then `dig` after a deploy, cannot see boot
# ORDER. `networking.networkmanager.ensureProfiles` writes its keyfile and
# reloads only AFTER NetworkManager is up, and NetworkManager makes its own
# DHCP profile ("Wired connection 1") for the first ethernet device it sees:
# whichever is first at boot decides on which address the box answers. The
# fix is `settings.main.no-auto-default = "*"` plus an explicit activation,
# and only a booting machine can prove it.
#
# The node imports the SAME module list as the installed host
# (systems/kaby-modules.nix, profile = "vm": the installed configuration
# minus the disk geometry, which the test framework supplies). So this test
# also answers "does the installed profile boot at all": Home Manager
# activation for lars, the rendered crushrc, sops-nix with nothing to
# decrypt. The driver reaches the guest through the test backdoor (a root
# shell on a virtio console), so the guest needs no address for the test
# itself.
#
# What it does NOT prove: that the resolvers answer kaby.home.lan (that
# needs the dnsblockd deploy), and the armed side of the provider keys (the
# host has no age recipient yet; tests/test-kaby-config.nix pins the rule).
{
  pkgs,
  inputs,
  ...
}:
let
  kaby = import ../systems/kaby-modules.nix {
    inherit inputs;
    profile = "vm";
  };
in
{
  name = "kaby-network";

  # The harness hands every node a read-only package set (node.pkgs); the
  # installed profile's list carries its own, the NUR overlay and allowUnfree.
  # A node that builds its own package set is the only way to boot that list
  # unchanged.
  node.pkgs = pkgs.lib.mkForce null;

  nodes.kaby = {
    _module.args = kaby.specialArgs;
    imports = kaby.modules;
    # The harness's own SSH backdoor allows root logins at the same priority
    # at which the platform module forbids password logins for root; the
    # module's value is the one under test.
    services.openssh.settings.PermitRootLogin = pkgs.lib.mkForce "prohibit-password";
    # The harness gives root an empty password file; the module locks the
    # account (hashedPassword "!"). Both set is only a warning, and a warning
    # inside a check is noise nobody reads.
    users.users.root.hashedPasswordFile = pkgs.lib.mkForce null;
    virtualisation.memorySize = 2048;
  };

  testScript = ''
    def the_address(where):
        # Every profile that exists was declared: each is a keyfile under
        # /run, and none is a NetworkManager-made default profile. The
        # harness declares two of its own (lo, and eth1, the router of the
        # test's VLAN); on the machine the declared set is exactly kaby-lan
        # (tests/test-kaby-config.nix). First run 2026-12-11: the stricter
        # "only kaby-lan" failed on the harness's own two profiles.
        declared = kaby.succeed("ls /run/NetworkManager/system-connections/").strip().splitlines()
        declared = sorted(name.removesuffix(".nmconnection") for name in declared)
        names = kaby.succeed("nmcli --terse --fields NAME connection show").strip().splitlines()
        names.sort()
        assert names == declared, f"{where}: the connection profiles are {names}, the declared ones {declared}"
        assert "kaby-lan" in names, f"{where}: kaby-lan is not among the profiles {names}"
        # The declarative profile is what eth0 runs.
        active = kaby.succeed("nmcli --terse --fields NAME,DEVICE connection show --active").strip().splitlines()
        on_eth0 = [line for line in active if line.endswith(":eth0")]
        assert on_eth0 == ["kaby-lan:eth0"], f"{where}: the active connection on eth0 is {on_eth0!r}"
        # nmcli's terse form prefixes each value with its field name.
        addresses = kaby.succeed("nmcli --terse --fields IP4.ADDRESS device show eth0").strip()
        assert addresses.removeprefix("IP4.ADDRESS[1]:") == "192.168.1.152/24", f"{where}: eth0 has {addresses!r}"
        route = kaby.succeed("ip -4 route show default").strip()
        assert "via 192.168.1.1 dev eth0" in route, f"{where}: the default route is {route!r}"
        dns = kaby.succeed("nmcli --terse --fields ipv4.dns connection show kaby-lan").strip()
        assert dns.removeprefix("ipv4.dns:") == "192.168.1.53,192.168.1.151", f"{where}: the profile's resolvers are {dns!r}"
        # Exactly the two dnsblockd nodes: nothing added a third resolver.
        resolv = kaby.succeed("cat /etc/resolv.conf")
        servers = sorted(line.split()[1] for line in resolv.splitlines() if line.startswith("nameserver "))
        assert servers == ["192.168.1.151", "192.168.1.53"], f"{where}: /etc/resolv.conf names {servers}:\n{resolv}"

    def the_rest_of_the_profile(where):
        # No unit of the installed profile failed on the way up.
        failed = kaby.succeed("systemctl --failed --no-legend --plain").strip()
        assert failed == "", f"{where}: failed units:\n{failed}"
        kaby.succeed("systemctl is-active NetworkManager.service home-manager-lars.service")
        # A oneshot without RemainAfterExit reads inactive after a good run,
        # so its result is the fact (is-active said inactive on the first run).
        result = kaby.succeed("systemctl show -p Result --value sops-install-secrets.service").strip()
        assert result == "success", f"{where}: sops-install-secrets.service ended with {result}"
        kaby.succeed("test -f /home/lars/.config/crush/crushrc")
        kaby.succeed("test -f /home/lars/.config/crush/crush.json")
        kaby.succeed("runuser -u lars -- crush --version")
        # Unarmed: the host has no age recipient yet, so nothing was declared.
        kaby.fail("test -e /run/secrets/zai_api_key")

    # Without allow_reboot QEMU runs with -no-reboot and exits at the guest's
    # reset: the first run of 2026-12-11 ended in "Shell disconnected".
    kaby.start(allow_reboot=True)
    kaby.wait_for_unit("multi-user.target")

    the_address("after the first boot")
    the_rest_of_the_profile("after the first boot")

    # The proof the plan asked for: the address is not a one-time boot accident.
    # The guest's shutdown waits up to 90 s for nix-daemon workers that outlived
    # the Home Manager activation (2026-12-11), so the reboot takes a while.
    kaby.reboot()
    kaby.wait_for_unit("multi-user.target")

    the_address("after the reboot")
    the_rest_of_the_profile("after the reboot")
  '';
}
