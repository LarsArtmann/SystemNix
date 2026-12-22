# VM test for services.television-hook: the real unit, started the way its
# timer starts it, on a booting system (tests/test-television-hook.nix reads
# the unit's shape and runs its script by hand).
#
# Neither reading saw the defect of the unit's first shape: as root without
# capabilities it could not open the 0600 key of another user, so the watch
# failed on each of its 129 runs under two generations, from 2026-12-21 10:49 to
# 2026-12-22 17:58
# while every line of its evaluation read well. Only systemd starting the unit
# proves what the unit can read, so this test starts it and reads what it
# printed:
#   1. The shape of the unit as systemd sees it: a user of its own, /home
#      closed, the host read-only, the two halves of the key as credentials.
#   2. The start of the timer reaches the network stage: a host that does not
#      answer is reported as such, the key is never named unreadable, and the
#      run ends well.
#   3. The control that makes 2 mean something: the same key, handed to the
#      apply script in the unit's first shape (root, no capabilities), is
#      not readable there.
{
  pkgs,
  ...
}:
let
  hookModule =
    (import ../modules/nixos/services/television-hook.nix { }).flake.nixosModules.television-hook;

  # The key as it is on evo-x2: a file of a user, 0600, not root's. The test
  # makes it after the boot and gives it to nobody.
  keySource = "/var/lib/television-hook-test/key";
in
{
  name = "television-hook-vm";

  nodes.machine = _: {
    imports = [ hookModule ];
    services.television-hook = {
      enable = true;
      # Nothing listens on port 22 of this node: the script's line for a set
      # that does not answer.
      host = "127.0.0.1";
      sshIdentity = keySource;
    };
    environment.systemPackages = [ pkgs.openssh ];
  };

  testScript = ''
    import re

    machine.start()
    machine.wait_for_unit("multi-user.target")

    key = "${keySource}"
    machine.succeed("mkdir -p " + key.rsplit("/", 1)[0])
    machine.succeed("ssh-keygen -q -t ed25519 -N \"\" -f " + key)
    machine.succeed("chown nobody:nogroup " + key + " " + key + ".pub")
    machine.succeed("chmod 600 " + key)

    with subtest("1. the shape of the unit as systemd sees it"):
        # systemctl show answers the credentials of a unit as "[unprintable]",
        # and the unit file carries one LoadCredential line per file: both are
        # read from the unit file itself.
        shape = machine.succeed(
            "systemctl show television-hook.service"
            " -p DynamicUser -p ProtectHome -p ProtectSystem -p CapabilityBoundingSet"
        )
        assert "DynamicUser=yes" in shape.splitlines(), shape
        assert "ProtectHome=yes" in shape.splitlines(), shape
        assert "ProtectSystem=strict" in shape.splitlines(), shape
        # No capability follows the sign.
        assert "CapabilityBoundingSet=" in shape.splitlines(), shape
        unit_file = machine.succeed("systemctl cat television-hook.service")
        assert "LoadCredential=ssh_key:" + key + "\n" in unit_file, unit_file
        assert "LoadCredential=ssh_key.pub:" + key + ".pub\n" in unit_file, unit_file

    with subtest("2. the start of the timer reaches the network stage"):
        machine.succeed("systemctl start television-hook.service")
        # "log" is the driver's own logger, so the journal is read into another name.
        run_log = machine.succeed("journalctl -u television-hook.service --no-pager -o cat")
        assert "cannot read the key" not in run_log, run_log
        assert "does not answer" in run_log, run_log
        assert machine.succeed("systemctl show television-hook.service -p Result --value").strip() == "success"

    with subtest("3. control: the first shape of the unit cannot read this key"):
        # The apply script of the generation, read from the unit's own script.
        exec_start = machine.succeed("systemctl show -p ExecStart --value television-hook.service")
        compare_match = re.search(r"path=([^ ;]+)", exec_start)
        assert compare_match, f"no path in the unit's ExecStart: {exec_start}"
        compare = compare_match.group(1)
        compare_text = machine.succeed("cat " + compare)
        apply_match = re.search(r'apply="\$\{TELEVISION_APPLY-([^}]+)\}"', compare_text)
        assert apply_match, f"no apply script named in the unit's script: {compare_text[:400]}"
        apply = apply_match.group(1)
        first_shape = machine.succeed(
            "systemd-run --quiet --wait --pipe --collect"
            " -p ProtectHome=read-only -p ProtectSystem=full -p CapabilityBoundingSet="
            " -p NoNewPrivileges=yes"
            # The script's refusal goes to stderr, which a succeed() does not return.
            " " + apply + " --check --host 127.0.0.1 --identity " + key + " 2>&1 || true"
        )
        assert "cannot read the key" in first_shape, first_shape
  '';
}
