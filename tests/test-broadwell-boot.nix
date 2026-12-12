# VM test for broadwell's installed profile: it boots, and it comes back.
#
# The node imports the SAME module list as the installed host
# (systems/broadwell-modules.nix, profile = "vm": the installed configuration
# minus the disk geometry, which the test framework supplies, and minus the
# desktop). So this test answers "does the installed profile boot at all":
# Home Manager activation for lars, the rendered crushrc, the provider keys
# on the machine exactly when the module declared them, and NetworkManager
# taking a DHCP lease on the test VM's ethernet device with no profile of
# broadwell's. The driver reaches the guest through the test backdoor (a
# root shell on a virtio console), so the guest needs no address for the
# test itself.
#
# The desktop is OFF here because the test VM has no GPU; that the installed
# machine autologins lars into labwc is pinned by
# tests/test-broadwell-config.nix, not by a boot.
#
# What it does NOT prove: that broadwell.home.lan resolves (that needs the
# dnsblockd deploy). Which day the provider keys are armed is decided by
# tests/test-broadwell-config.nix; this test only checks that the booted
# machine agrees with that decision.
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
    imports = broadwell.modules ++ [
      # The one fact the script needs from the module: whether the provider
      # keys are declared. Written into the guest, read by the script. (A
      # function with a set pattern needs its parentheses inside a list.)
      (
        {
          config,
          lib,
          pkgs,
          ...
        }:
        {
          environment.etc."broadwell-test/armed".text =
            lib.boolToString config.broadwell.crush.providerKeysArmed;
          # The address eth0 has before NetworkManager starts: the reference
          # for "the hardware address stayed" in the script.
          systemd.services.broadwell-test-hwaddr = {
            description = "Record eth0's address before NetworkManager runs";
            after = [ "systemd-udev-trigger.service" ];
            before = [ "network-pre.target" ];
            wantedBy = [ "network-pre.target" ];
            serviceConfig.Type = "oneshot";
            serviceConfig.ExecStart = "${pkgs.writeShellScript "record-eth0-address" ''
              for _ in 1 2 3 4 5 6 7 8 9 10; do
                [[ -e /sys/class/net/eth0/address ]] && break
                sleep 0.1
              done
              cat /sys/class/net/eth0/address > /run/broadwell-test-hwaddr
            ''}";
          };
        }
      )
    ];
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
    def nm_default(name):
        # The name NetworkManager gives the profile it makes itself for a
        # device that has none: "Wired connection <n>".
        head, _, tail = name.partition("Wired connection ")
        return head == "" and tail.isdigit()

    def the_connections(where):
        # No profile of broadwell's. Every profile that exists was made by the
        # harness (lo, and eth1, the router of the test's VLAN) or by
        # NetworkManager itself for an ethernet device. First run 2026-12-11:
        # "exactly one active connection" failed on the harness's two, the
        # second on NetworkManager's own two.
        stored = broadwell.succeed("ls /run/NetworkManager/system-connections/").strip().splitlines()
        stored = sorted(name.removesuffix(".nmconnection") for name in stored)
        foreign = [name for name in stored if name not in ("eth1", "lo") and not nm_default(name)]
        assert foreign == [], f"{where}: profiles exist that neither the harness nor NetworkManager made: {foreign}"
        # DHCP on the jack: the one connection on eth0 is the profile
        # NetworkManager made for it, and it asks for its address.
        active = broadwell.succeed("nmcli --terse --fields NAME,UUID,DEVICE connection show --active").strip().splitlines()
        on_eth0 = [line.rsplit(":", 2) for line in active if line.endswith(":eth0")]
        assert len(on_eth0) == 1, f"{where}: the active connections on eth0 are {on_eth0}"
        name, uuid, _ = on_eth0[0]
        assert nm_default(name), f"{where}: the connection on eth0 is {name}, not one NetworkManager made"
        method = broadwell.succeed(f"nmcli --terse --fields ipv4.method connection show uuid {uuid}").strip()
        assert method.removeprefix("ipv4.method:") == "auto", f"{where}: the ipv4 method of {name} is {method}, not DHCP"
        # The lease: the test network's DHCP server hands eth0 10.0.2.15.
        broadwell.wait_until_succeeds("ip -4 -o address show dev eth0 | grep -q 'inet 10.0.2.15/24'")
        # The hardware address stayed: eth0 runs with the address it had before
        # NetworkManager started (a unit of this test wrote it down). (The
        # third run of 2026-12-11 asked for a globally administered address and
        # failed: QEMU's own 52:54:00:12:34:56 is locally administered.)
        before = broadwell.succeed("cat /run/broadwell-test-hwaddr").strip()
        now = broadwell.succeed("cat /sys/class/net/eth0/address").strip()
        assert now == before, f"{where}: eth0 had {before} before NetworkManager and runs with {now}"

    def the_profile(where):
        # No unit of the installed profile failed on the way up.
        failed = broadwell.succeed("systemctl --failed --no-legend --plain").strip()
        assert failed == "", f"{where}: failed units:\n{failed}"
        broadwell.succeed("systemctl is-active NetworkManager.service sshd.service home-manager-lars.service")
        broadwell.succeed("test -f /home/lars/.config/crush/crushrc")
        broadwell.succeed("test -f /home/lars/.config/crush/crush.json")
        broadwell.succeed("runuser -u lars -- crush --version")
        # The provider keys are on the machine exactly when the module
        # declared them. sops-nix adds nothing at all for an empty secrets set
        # (no unit, no activation, no package), so there is no unit to ask:
        # the key file is the fact. The rule itself is pinned by
        # tests/test-broadwell-config.nix.
        armed = broadwell.succeed("cat /etc/broadwell-test/armed").strip()
        present = broadwell.succeed("if test -e /run/secrets/zai_api_key; then echo yes; else echo no; fi").strip()
        expected = "yes" if armed == "true" else "no"
        assert present == expected, f"{where}: the module declared the keys: {armed}, the zai key file is present: {present}"
        if present == "yes":
            broadwell.succeed("stat -c '%U %G %a' /run/secrets/zai_api_key | grep -qx 'lars users 400'")
        # The kernel carries the short name (first boot on the machine,
        # 2026-12-12: `hostname` printed "broadwell"); the fully qualified one
        # is what resolves, through /etc/hosts.
        short = broadwell.succeed("hostname -s").strip()
        assert short == "broadwell", f"{where}: the short hostname is {short}"
        fqdn = broadwell.succeed("hostname -f").strip()
        assert fqdn == "broadwell.home.lan", f"{where}: the fully qualified hostname is {fqdn}"
        # The vm profile has no desktop: the test VM has no GPU.
        broadwell.fail("systemctl is-enabled greetd.service")

    # Without allow_reboot QEMU runs with -no-reboot and exits at the guest's
    # reset (kaby's first run of 2026-12-11 ended in "Shell disconnected").
    broadwell.start(allow_reboot=True)
    broadwell.wait_for_unit("multi-user.target")

    the_connections("after the first boot")
    the_profile("after the first boot")

    # The proof that the profile is not a one-time boot accident. The guest's
    # shutdown can wait on nix-daemon workers that outlived the Home Manager
    # activation, so the reboot takes a while.
    broadwell.reboot()
    broadwell.wait_for_unit("multi-user.target")

    the_connections("after the reboot")
    the_profile("after the reboot")
  '';
}
