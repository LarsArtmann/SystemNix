# VM test for broadwell's installed profile: it boots on its static address,
# and it comes back.
#
# The node imports the SAME module list as the installed host
# (systems/broadwell-modules.nix, profile = "vm": the installed configuration
# minus the disk geometry, which the test framework supplies, and minus the
# desktop). So this test answers "does the installed profile boot at all",
# and it pins what only a boot can show:
#
#   the address   the static profile `broadwell-lan` is what eth0 runs, on
#                 broadwell.lanAddress, with the dnsblockd nodes as resolvers.
#                 `ensureProfiles` lands only AFTER NetworkManager is up, and
#                 NetworkManager makes its own DHCP profile for the first
#                 ethernet device it sees: whichever is first at boot decides
#                 the address (kaby, 2026-12-10, tests/test-kaby-network.nix).
#   the trust     the system bundle verifies the certificate the ai-meter LAN
#                 door really served (held in this file, below).
#   the proof     scripts/broadwell-verify.sh, what `deploy-broadwell verify`
#                 feeds the laptop, passes in the guest on every section a
#                 VM shares with the machine (system, units, key, route,
#                 network), and fails the way it must on a wrong expectation.
#   the keyboard   the console map is the German one, and the second console
#                 holds it (platforms/nixos/broadwell/keyboard.nix). The
#                 session's half, labwc's XKB environment, is pinned by
#                 tests/test-broadwell-config.nix: this VM has no desktop.
#
# The driver reaches the guest through the test backdoor (a root shell on a
# virtio console), so the guest needs no address for the test itself.
#
# The desktop is OFF here because the test VM has no GPU; that the installed
# machine autologins lars into labwc is pinned by tests/test-broadwell-config.nix,
# not by a boot.
#
# What it does NOT prove:
#   - that broadwell.home.lan resolves: that is the dnsblockd nodes' answer,
#     not this host's (measured 2026-12-13: the DNS virtual IP 192.168.1.53
#     answers broadwell.lanAddress, the backup node's own address 192.168.1.151
#     still answers evo-x2's for it);
#   - the armed side of the client key. The VM has no host key, so it cannot
#     decrypt anything; it is kept UNARMED with a fixture (below) and asserts
#     that no key file exists. The rule itself is pinned by
#     tests/test-broadwell-config.nix on the real files, and that sops-nix
#     renders the very same encrypted file for a real host key is shown by
#     evo-x2, which renders it as ai-meter-client-crush-broadwell-key;
#   - that the door answers (that needs evo-x2): the crush rc's health gate
#     is checked on the machine after the deploy (docs/services/broadwell.md).
{
  pkgs,
  inputs,
  ...
}:
let
  inherit (pkgs) lib;

  broadwell = import ../systems/broadwell-modules.nix {
    inherit inputs;
    profile = "vm";
  };

  # The LAN facts the profile composes, from their single sources.
  dnsLocal = import ../platforms/common/dns-local.nix;
  address = dnsLocal.hostRecords.broadwell;
  localNetwork =
    (import ../platforms/nixos/system/local-network.nix { inherit lib; }).options.networking.local;
  prefix = lib.last (lib.splitString "/" localNetwork.subnet.default);
  gateway = localNetwork.gateway.default;
  firstResolver = localNetwork.virtualIP.default;
  secondResolver = localNetwork.piIP.default;

  # Keeps the node unarmed: a key file whose only recipient is not the one
  # `.sops.yaml` binds to `&broadwell` (tests/test-broadwell-config.nix
  # exercises that rule in all four of its states).
  unarmedKeyFile = pkgs.writeText "ai-meter-broadwell-unarmed.yaml" (
    "sops:\n    age:\n"
    + "        - recipient: age1${lib.concatStrings (lib.genList (_: "e") 58)}\n"
    + "          enc: |\n            LS0tCg==\n"
    + "    mac: ENC[AES256_GCM,data:x]\n"
    + "client_key: ENC[AES256_GCM,data:y]\n"
  );

  # The certificate evo-x2's Caddy served on the ai-meter LAN door on
  # 2026-12-13, as `openssl s_client -servername ai-meter-api.home.lan` handed
  # it out: the dnsblockd CA's wildcard leaf (SANs home.lan, *.home.lan and the
  # cloud zone), valid to 2027-12-12. A PUBLIC certificate, held here so the
  # guest can ask its own trust bundle to verify the chain the door really
  # serves. The leaf is re-minted yearly; a new one is not needed as long as
  # the CA is the same, and a rotated CA breaks this on purpose
  # (tests/test-broadwell-config.nix pins the CA's fingerprint). PEM files are
  # gitignored in this repo, so it is a Nix string.
  doorLeaf = {
    pem = ''
      -----BEGIN CERTIFICATE-----
      MIIEbTCCAlWgAwIBAgIQL+OMnKQEV7OwfkWUlVygyDANBgkqhkiG9w0BAQsFADAt
      MRQwEgYDVQQKDAtETlMgQmxvY2tlcjEVMBMGA1UEAwwMZG5zYmxvY2tkLUNBMB4X
      DTI2MTIxMjIxMDMyOFoXDTI3MTIxMjIxMDMyOFowKTERMA8GA1UEAwwIaG9tZS5s
      YW4xFDASBgNVBAoMC0ROUyBCbG9ja2VyMIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8A
      MIIBCgKCAQEAr4LFF5xJBa4/GvEtlhc8pCvqdwnltXb3GRwYgAKlroLcQ/QkXjW4
      HTYUl+o9k61j9YV+O0s58sLR+tCCrd4EEe4e9vgW3nyNpAdKLxVY2FaP3pleMFza
      JGTRGruJYIJcRtbK+EOrz2oRLGbWEizFkm+D74g0kQAPKgtuSnox2LdDoZo5VET/
      ZDQVaicsKJ1oLCmbk3CtcZ/gex7rO5hvY583svdQaii1EFJjhWkoHzK+Zqmb6sdF
      MlJSTCIfwf5ONHUe15rxcDRiRGNojEh5Adi/ZqhqwrfyXRR4aioKJylllS7oDx+J
      pmk2nUeF+AtgKHcl5vjrr1NNqGQBR9B30QIDAQABo4GMMIGJMEcGA1UdEQRAMD6C
      CGhvbWUubGFuggoqLmhvbWUubGFughFsYXJzYXJ0bWFubi5jbG91ZIITKi5sYXJz
      YXJ0bWFubi5jbG91ZDAdBgNVHQ4EFgQUCssz0Oqjm8/NjLPFNwuJ1sLbq0MwHwYD
      VR0jBBgwFoAUBinFT/s3XD7Yev2b7n0lN4x6+wQwDQYJKoZIhvcNAQELBQADggIB
      AJ7sLyF1Kaj0PrGtmsVLw0CyzAEk2YNuhNh4wQVSlSX5kAtckkC1QlHw1qaBVBaG
      MdlRmv4RG8R2awUUPLLi7fobNbrbRv0Mxk3bEEnegKu/3yB/S2LfSpqBp+eLIJ+O
      rknUs31cFx5gmJ8Ta+bxDZzYNKEpTag65R08A1nOF+SIYd8r8FDy86xYS63pxweU
      A64cDyvUYSguJjJldlZ8tExZYAH3wvlJXBGVaVU0Y6ns4DJpZlN0/R/lELu15vYy
      Mt9uhrz9JZRg/47WqQCuIm3sbuQ2yQjK8zVDiNebFEyPx40LBXWsNUBgvUm8tr5X
      APuZkOtfWFR1BjZ3LI6b2tnbqrfo9VMn4rbpHnvr5psxK3aeokRT4HGimenDKgha
      cd+KircpBZZ6JYdnpVOedFN60RnONr9tGt+4Gdf17zQG9AiW0bgRCs1jx5XDfR9m
      Gqv6hvMZY8WQUXAinWAHahd6MCJVuFaoXmg1KbjrIdGB+jwFwG41dKl4crJpLf1K
      wKHDZ1TulqU4uN7wiRvNC9fCl+kGnEFS3xdTt9rrTqd504qeifZBSupRbK8V3a3G
      l2DfGvMOqi5j/MIusea9w3xaClHwhvyvk7nzxe8ASxa71MJMh6KmgnETATgc2I2Z
      DzaRv67gSNxw4179FyBZo/9bQiHLO7Bi0bIg+Mp4nBEO
      -----END CERTIFICATE-----
    '';
    # When to verify it: noon UTC on the day it was captured, inside its year
    # of validity. A fixed time keeps the check meaningful after the leaf
    # itself has expired.
    verifyAt = 1797163200;
  };
  doorLeafFile = pkgs.writeText "ai-meter-api-door-2026-12-13.pem" doorLeaf.pem;

  # The proof `deploy-broadwell verify` feeds the machine. Run here as there:
  # on stdin, with the configuration's facts in front of it. A built file, not
  # the path literal: a build is ordered before the machine that reads it (and
  # lints the script on the way), where a bare path reached the guest only when
  # something else had already put it in the store (one run found it missing).
  verifyScript = pkgs.writeTextFile {
    name = "broadwell-verify.sh";
    executable = true;
    text = builtins.readFile ../scripts/broadwell-verify.sh;
    checkPhase = ''${pkgs.lib.getExe pkgs.shellcheck} "$target"'';
  };
in
{
  name = "broadwell-boot";

  # The harness hands every node a read-only package set (node.pkgs); the
  # installed profile's list carries its own. A node that builds its own
  # package set is the only way to boot that list unchanged.
  node.pkgs = lib.mkForce null;

  nodes.broadwell = {
    _module.args = broadwell.specialArgs;
    imports = broadwell.modules ++ [
      (
        { config, ... }:
        {
          broadwell.crush.clientKeyFile = unarmedKeyFile;

          # What the verify script needs from the module, written into the
          # guest and read by the script: the configuration's own values, each
          # one shell word, as `deploy-broadwell verify` feeds them.
          environment.etc."broadwell-test/facts".text =
            let
              lan = config.networking.networkmanager.ensureProfiles.profiles.broadwell-lan.ipv4;
              facts = {
                ARMED = lib.boolToString config.broadwell.crush.clientKeyArmed;
                HEALTH = config.broadwell.crush.aiMeterHealthUrl;
                KEY_PATH = config.broadwell.crush.clientKeyPath;
                LAN_ADDRESS1 = lan.address1;
                LAN_DNS = lan.dns;
              };
            in
            lib.concatMapStringsSep "\n" (name: "${name}=${lib.escapeShellArg facts.${name}}") (
              builtins.attrNames facts
            )
            + "\n";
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
    services.openssh.settings.PermitRootLogin = lib.mkForce "prohibit-password";
    # The harness gives root an empty password file; the module locks the
    # account (hashedPassword "!"). Both set is only a warning, and a warning
    # inside a check is noise nobody reads.
    users.users.root.hashedPasswordFile = lib.mkForce null;
    virtualisation.memorySize = 2048;
  };

  testScript = ''
    import datetime as dt

    # This host's memory-emergency guard may SIGSTOP a whole build tree, the
    # driver included, for up to an hour at a time. An action's timeout is
    # wall-clock time, so the waits below must outlast one pause: the run of
    # 2026-12-13 22:18 died in its second wait_for_unit, 2870 paused seconds
    # against the 15-minute default.
    a_pause = dt.timedelta(seconds=5400)

    def the_address(where):
        # Every profile that exists was declared: each is a keyfile under
        # /run, and none is a NetworkManager-made default profile ("Wired
        # connection N"). The harness declares two of its own (lo, and eth1,
        # the router of the test's VLAN); on the machine the declared set is
        # exactly broadwell-lan (tests/test-broadwell-config.nix).
        declared = broadwell.succeed("ls /run/NetworkManager/system-connections/").strip().splitlines()
        declared = sorted(name.removesuffix(".nmconnection") for name in declared)
        names = broadwell.succeed("nmcli --terse --fields NAME connection show").strip().splitlines()
        names.sort()
        assert names == declared, f"{where}: the connection profiles are {names}, the declared ones {declared}"
        assert "broadwell-lan" in names, f"{where}: broadwell-lan is not among the profiles {names}"
        # The declarative profile is what eth0 runs.
        active = broadwell.succeed("nmcli --terse --fields NAME,DEVICE connection show --active").strip().splitlines()
        on_eth0 = [line for line in active if line.endswith(":eth0")]
        assert on_eth0 == ["broadwell-lan:eth0"], f"{where}: the active connection on eth0 is {on_eth0!r}"
        # nmcli's terse form prefixes each value with its field name.
        addresses = broadwell.succeed("nmcli --terse --fields IP4.ADDRESS device show eth0").strip()
        assert addresses.removeprefix("IP4.ADDRESS[1]:") == "${address}/${prefix}", f"{where}: eth0 has {addresses!r}"
        route = broadwell.succeed("ip -4 route show default").strip()
        assert "via ${gateway} dev eth0" in route, f"{where}: the default route is {route!r}"
        dns = broadwell.succeed("nmcli --terse --fields ipv4.dns connection show broadwell-lan").strip()
        assert dns.removeprefix("ipv4.dns:") == "${firstResolver},${secondResolver}", f"{where}: the profile's resolvers are {dns!r}"
        # Exactly the two dnsblockd nodes: nothing added a third resolver.
        resolv = broadwell.succeed("cat /etc/resolv.conf")
        servers = sorted(line.split()[1] for line in resolv.splitlines() if line.startswith("nameserver "))
        assert servers == sorted(["${firstResolver}", "${secondResolver}"]), f"{where}: /etc/resolv.conf names {servers}:\n{resolv}"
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
        broadwell.succeed("systemctl is-active NetworkManager.service sshd.service acpid.service broadwell-lid-backlight.service home-manager-lars.service")
        broadwell.succeed("test -f /home/lars/.config/crush/crushrc")
        broadwell.succeed("test -f /home/lars/.config/crush/crush.json")
        broadwell.succeed("runuser -u lars -- crush --version")
        # Unarmed HERE, by the fixture of this test: no client key on the
        # machine. sops-nix adds nothing at all for an empty secrets set (no
        # unit, no activation, no package), so there is no unit to ask: the
        # key file is the fact.
        armed = [line for line in broadwell.succeed("cat /etc/broadwell-test/facts").splitlines() if line.startswith("ARMED=")]
        assert armed == ["ARMED=false"], f"{where}: the module declares the client key although this VM has no host key: {armed}"
        broadwell.fail("test -e /run/secrets/ai-meter-client-key")
        # The system trust bundle carries the dnsblockd CA: it verifies the
        # chain of the certificate the LAN door served on 2026-12-13, at a
        # fixed time inside that certificate's validity. The certificate is
        # handed over like the verify script is (the_script): read from the
        # store inside the guest, it was one of the 45 of 939 entries that the
        # guest's store overlay did not list, on every run on broadwell.
        leaf = "/etc/broadwell-test/door-leaf.pem"
        broadwell.copy_from_host("${doorLeafFile}", leaf)
        broadwell.succeed(
            "${pkgs.openssl}/bin/openssl verify -attime ${toString doorLeaf.verifyAt}"
            " -CAfile /etc/ssl/certs/ca-certificates.crt " + leaf
        )
        # The kernel carries the short name (first boot on the machine,
        # 2026-12-12: `hostname` printed "broadwell"); the fully qualified one
        # is what resolves, through /etc/hosts.
        short = broadwell.succeed("hostname -s").strip()
        assert short == "broadwell", f"{where}: the short hostname is {short}"
        fqdn = broadwell.succeed("hostname -f").strip()
        assert fqdn == "broadwell.home.lan", f"{where}: the fully qualified hostname is {fqdn}"
        # The vm profile has no desktop: the test VM has no GPU.
        broadwell.fail("systemctl is-enabled greetd.service")

    def the_keyboard(where):
        # The console map is the German one, and it is loaded: the file the
        # system declares says so, and the second console holds the map
        # (platforms/nixos/broadwell/keyboard.nix). A US map has y on 21,
        # z on 44 and a bracket on 26.
        broadwell.succeed("grep -qx KEYMAP=de-latin1 /etc/vconsole.conf")
        keys = {}
        for line in broadwell.succeed("dumpkeys -C /dev/tty2").splitlines():
            fields = line.split()
            if len(fields) >= 4 and fields[0] == "keycode":
                keys[int(fields[1])] = fields[3]
        for number, want in [(21, "z"), (44, "y"), (26, "+udiaeresis")]:
            got = keys.get(number)
            assert got == want, f"{where}: keycode {number} gives {got!r}, want the German {want!r}"

    verify = "${verifyScript}"
    fed = "set -a; . /etc/broadwell-test/facts; set +a; export CHECKS='system units key route network'"

    def the_script():
        # Not read through /nix/store. Four runs ended in "No such file or
        # directory" for a file the driver had just read, and its lower layer
        # had, while the guest's store overlay listed 37 of the sandbox's 925
        # entries not at all (this file among them; the overlay of /nix/store
        # over the host store is mounted with x-initrd.mount). So the driver
        # hands the file over, through the shared directory, before every
        # use: /etc does not survive the reboot below.
        target = "/etc/broadwell-test/broadwell-verify.sh"
        broadwell.copy_from_host(verify, target)
        return target

    def the_proof(where):
        # The proof the laptop gets after a deploy, on the sections a VM
        # shares with the machine. Its exit code is the contract, so the
        # script is asked for it, not only for its last line.
        script = the_script()
        out = broadwell.succeed(fed + "; bash -s < " + script)
        lines = out.strip().splitlines()
        assert lines[-1] == "VERIFY PASS", f"{where}: the verify script said {lines[-1]!r}:\n{out}"
        failed = [line for line in lines if line.startswith("FAIL")]
        assert failed == [], f"{where}: the verify script passed with failures: {failed}"
        kept = [line for line in lines if line.startswith("ok")]
        # Five sections, each with several checks: a section that silently
        # did not run cannot hide behind the others.
        assert len(kept) >= 20, f"{where}: only {len(kept)} ok lines, a section did not run:\n{out}"
        assert any("crush keeps zai unconfigured while the door is closed" in line for line in lines), f"{where}:\n{out}"
        assert any("crush keeps gemini unconfigured while the door is closed" in line for line in lines), f"{where}:\n{out}"
        # The verdicts themselves belong in the log: a count proves that
        # sections ran, not which checks they made.
        print(f"VERIFIED {where}: {len(kept)} checks")
        print("\n".join(line for line in lines))

    def the_proof_fails(where):
        # A verdict is worth what its refusal is: each wrong expectation must
        # be named, must make the script exit non-zero, and must end in
        # VERIFY FAILED.
        def refused(name, extra, expected):
            script = the_script()
            broadwell.fail(fed + extra + "; bash -s < " + script)
            # The same run again, this time read to the last line.
            out = broadwell.succeed(fed + extra + "; bash -s < " + script + " || true")
            lines = out.strip().splitlines()
            assert lines[-1] == "VERIFY FAILED", f"{where}, {name}: the last line is {lines[-1]!r}:\n{out}"
            named = [line for line in lines if line.startswith("FAIL") and expected in line]
            assert named, f"{where}, {name}: no FAIL line names {expected!r}:\n{out}"

        # The running system is not the one claimed. Each refusal asks the
        # script for its own section only: the route section's two crush
        # starts cost 40 seconds, and the verdict does not depend on them.
        refused(
            "another system",
            "; export CHECKS=system EXPECTED=/nix/store/not-this-system",
            "the running system is the configuration's toplevel",
        )
        # Declared armed, but there is no key.
        refused(
            "armed without a key",
            "; export CHECKS=key ARMED=true",
            "the ai-meter client key is rendered for lars, mode 0400",
        )
        # An input the caller forgot is the caller's mistake, named as one.
        refused("a missing input", "; unset HEALTH", "HEALTH is not set")
        # A section that does not exist.
        refused("a misspelt section", "; export CHECKS='system netwrk'", "CHECKS names 'netwrk'")

    # Without allow_reboot QEMU runs with -no-reboot and exits at the guest's
    # reset (kaby's first run of 2026-12-11 ended in "Shell disconnected").
    broadwell.start(allow_reboot=True)
    broadwell.wait_for_unit("multi-user.target", timeout=a_pause)

    with open(verify) as probe:
        probe.readline()
    print("the driver reads the verify script: " + verify)

    the_address("after the first boot")
    the_profile("after the first boot")
    the_keyboard("after the first boot")
    the_proof("after the first boot")
    the_proof_fails("after the first boot")

    # The proof that the address is not a one-time boot accident. The guest's
    # shutdown can wait on nix-daemon workers that outlived the Home Manager
    # activation, so the reboot takes a while.
    broadwell.reboot()
    broadwell.wait_for_unit("multi-user.target", timeout=a_pause)

    the_address("after the reboot")
    the_profile("after the reboot")
    the_keyboard("after the reboot")
    the_proof("after the reboot")
  '';
}
