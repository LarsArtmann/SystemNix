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
        # One profile, the declarative one, active on the ethernet device.
        names = kaby.succeed("nmcli --terse --fields NAME connection show").strip().splitlines()
        assert names == ["kaby-lan"], f"{where}: the connection profiles are {names}, not only kaby-lan"
        active = kaby.succeed("nmcli --terse --fields NAME,DEVICE connection show --active").strip()
        assert active == "kaby-lan:eth0", f"{where}: the active connection is {active!r}"
        addresses = kaby.succeed("nmcli --terse --fields IP4.ADDRESS device show eth0").strip()
        assert addresses == "192.168.1.152/24", f"{where}: eth0 has {addresses!r}"
        route = kaby.succeed("ip -4 route show default").strip()
        assert "via 192.168.1.1 dev eth0" in route, f"{where}: the default route is {route!r}"
        dns = kaby.succeed("nmcli --terse --fields ipv4.dns connection show kaby-lan").strip()
        assert dns == "192.168.1.53,192.168.1.151", f"{where}: the profile's resolvers are {dns!r}"
        resolv = kaby.succeed("cat /etc/resolv.conf")
        for server in ("192.168.1.53", "192.168.1.151"):
            assert f"nameserver {server}" in resolv, f"{where}: /etc/resolv.conf lacks {server}:\n{resolv}"

    def the_rest_of_the_profile(where):
        # No unit of the installed profile failed on the way up.
        failed = kaby.succeed("systemctl --failed --no-legend --plain").strip()
        assert failed == "", f"{where}: failed units:\n{failed}"
        kaby.succeed("systemctl is-active NetworkManager.service home-manager-lars.service sops-install-secrets.service")
        kaby.succeed("test -f /home/lars/.config/crush/crushrc")
        kaby.succeed("test -f /home/lars/.config/crush/crush.json")
        kaby.succeed("runuser -u lars -- crush --version")
        # Unarmed: the host has no age recipient yet, so nothing was declared.
        kaby.fail("test -e /run/secrets/zai_api_key")

    kaby.start()
    kaby.wait_for_unit("multi-user.target")

    the_address("after the first boot")
    the_rest_of_the_profile("after the first boot")

    # The proof the plan asked for: the address is not a one-time boot accident.
    kaby.reboot()
    kaby.wait_for_unit("multi-user.target")

    the_address("after the reboot")
    the_rest_of_the_profile("after the reboot")
  '';
}
