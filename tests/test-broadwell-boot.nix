# VM test for broadwell's installed profile: it boots, and it comes back.
#
# The node imports the SAME module list as the installed host
# (systems/broadwell-modules.nix, profile = "vm": the installed configuration
# minus the disk geometry, which the test framework supplies, and minus the
# desktop). So this test answers "does the installed profile boot at all":
# Home Manager activation for lars, the rendered crushrc, sops-nix with
# nothing to decrypt, and NetworkManager with exactly one connection on the
# test VM's ethernet device. The driver reaches the guest through the test
# backdoor (a root shell on a virtio console), so the guest needs no address
# for the test itself.
#
# The desktop is OFF here because the test VM has no GPU; that the installed
# machine autologins lars into labwc is pinned by
# tests/test-broadwell-config.nix, not by a boot.
#
# What it does NOT prove: that broadwell.home.lan resolves (that needs the
# dnsblockd deploy), and the armed side of the provider keys (the host has
# no age recipient yet; tests/test-broadwell-config.nix pins the rule).
{
  pkgs,
  inputs,
  ...
}:
let
  broadwell = import ../systems/broadwell-modules.nix {
    inherit inputs;
    profile = "vm";
  };
in
{
  name = "broadwell-boot";

  # The harness hands every node a read-only package set (node.pkgs); the
  # installed profile's list carries its own. A node that builds its own
  # package set is the only way to boot that list unchanged.
  node.pkgs = pkgs.lib.mkForce null;

  nodes.broadwell = {
    _module.args = broadwell.specialArgs;
    imports = broadwell.modules;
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
    def one_connection(where):
      # DHCP on every device, and no profile of our own: NetworkManager's
      # one connection for the test VM's ethernet device, nothing beside it.
      active = broadwell.succeed("nmcli --terse --fields NAME connection show --active").strip().splitlines()
      assert len(active) == 1, f"{where}: the active connections are {active}, not exactly one"

    def the_profile(where):
        # No unit of the installed profile failed on the way up.
        failed = broadwell.succeed("systemctl --failed --no-legend --plain").strip()
        assert failed == "", f"{where}: failed units:\n{failed}"
        broadwell.succeed("systemctl is-active NetworkManager.service sshd.service home-manager-lars.service sops-install-secrets.service")
        broadwell.succeed("test -f /home/lars/.config/crush/crushrc")
        broadwell.succeed("test -f /home/lars/.config/crush/crush.json")
        broadwell.succeed("runuser -u lars -- crush --version")
        # The unarmed/armed distinction is pinned by tests/test-broadwell-config.nix;
        # here the secret may be absent or present, only not something else.
        present = broadwell.succeed("if test -e /run/secrets/zai_api_key; then echo yes; else echo no; fi").strip()
        assert present in ("yes", "no"), f"{where}: the zai key probe printed {present!r}"
        hostname = broadwell.succeed("hostname").strip()
        assert hostname == "broadwell.home.lan", f"{where}: the hostname is {hostname!r}"
        # The vm profile has no desktop: the test VM has no GPU.
        broadwell.fail("systemctl is-enabled greetd.service")

    # Without allow_reboot QEMU runs with -no-reboot and exits at the guest's
    # reset (kaby's first run of 2026-12-11 ended in "Shell disconnected").
    broadwell.start(allow_reboot=True)
    broadwell.wait_for_unit("multi-user.target")

    one_connection("after the first boot")
    the_profile("after the first boot")

    # The proof that the profile is not a one-time boot accident. The guest's
    # shutdown can wait on nix-daemon workers that outlived the Home Manager
    # activation, so the reboot takes a while.
    broadwell.reboot()
    broadwell.wait_for_unit("multi-user.target")

    one_connection("after the reboot")
    the_profile("after the reboot")
  '';
}
