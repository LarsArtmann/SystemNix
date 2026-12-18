# tests/test-broadwell-netbird.nix
#
# One machine: the installed laptop's module list
# (systems/broadwell-modules.nix, profile = "vm", the NetBird client on) with
# its enrollment key ARMED for the recipient `.sops.yaml` binds to
# `&broadwell` (the fixture file is read the way the module reads it), and no
# management server anywhere: the guest has no route off the harness's VLAN,
# so nothing here reaches the real control plane. What is proven, in this
# order:
#
#   the boot      multi-user.target is active while the login unit is still
#                 in its first wait: the target does not wait for the login
#                 (the nixpkgs shape of 2026-12-16 left a boot waiting).
#   the shape     wanted by the target and ordered after it, needing the
#                 daemon, ending inactive, started again on failure after
#                 30 s, with no start limit and a bound of two minutes.
#   the retry     the first attempt gives up (the daemon never says
#                 Connected), the unit is not failed, no unit is, and the
#                 next attempt starts by itself.
#   the client    the daemon is up; the two switches are in its
#                 configuration file and the control plane in its
#                 environment; the key is rendered for root alone; a restart
#                 of the daemon changes nothing on the machine while it is no
#                 peer (the resolvers are the LAN's before and after).
#   the proof     the `netbird` section of scripts/broadwell-verify.sh, fed
#                 as `deploy-broadwell verify` feeds it, passes every check
#                 but the one that needs the control plane.
#
# What it does NOT prove:
#   - that broadwell becomes a peer of the real control plane: that is the
#     owner's enrollment key's doing, read on the machine after the deploy
#     (docs/services/broadwell.md, "NetBird");
#   - that the key's file decrypts on the laptop: this node carries the mock
#     sops module and a key that is nobody's (the rule that arms a file is
#     tests/test-broadwell-config.nix's).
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
    netbird = true;
  };

  sopsRecipients = import ../platforms/nixos/broadwell/sops-recipients.nix;
  # Who `.sops.yaml` binds to `&broadwell`: the module's own reading.
  recipient = builtins.head (sopsRecipients.ofAnchor "broadwell" ../.sops.yaml);

  # The enrollment key's file as an armed one looks: sops's metadata, the
  # key name the module declares, and `&broadwell`'s recipient. The value is
  # nobody's and is never decrypted here.
  armedKeyFile = pkgs.writeText "netbird-broadwell-armed.yaml" (
    "sops:\n    age:\n"
    + "        - recipient: ${recipient}\n          enc: |\n            LS0tCg==\n"
    + "    mac: ENC[AES256_GCM,data:x]\n"
    + "netbird_setup_key: ENC[AES256_GCM,data:y]\n"
  );
  # Keeps the node's other facts as on the installed machine: no client key.
  unarmedKeyFile = pkgs.writeText "ai-meter-broadwell-unarmed.yaml" (
    "sops:\n    age:\n"
    + "        - recipient: age1${lib.concatStrings (lib.genList (_: "e") 58)}\n"
    + "          enc: |\n            LS0tCg==\n"
    + "    mac: ENC[AES256_GCM,data:x]\n"
    + "client_key: ENC[AES256_GCM,data:y]\n"
  );

  # The proof `deploy-broadwell verify` feeds the machine (as in
  # tests/test-broadwell-boot.nix: a built file, never a bare path).
  verifyScript = pkgs.writeTextFile {
    name = "broadwell-verify.sh";
    executable = true;
    text = builtins.readFile ../scripts/broadwell-verify.sh;
    checkPhase = ''${lib.getExe pkgs.shellcheck} "$target"'';
  };
in
{
  name = "broadwell-netbird";

  # The harness hands every node a read-only package set (node.pkgs); the
  # installed profile's list carries its own. A node that builds its own
  # package set is the only way to boot that list unchanged.
  node.pkgs = lib.mkForce null;

  nodes.broadwell = {
    _module.args = broadwell.specialArgs;
    # The real sops-nix would try to decrypt the armed file at activation
    # and fail: there is no private key here. The mock renders nothing, and
    # tmpfiles below puts the file where sops-nix would.
    imports = lib.filter (module: module != inputs.sops-nix.nixosModules.sops) broadwell.modules ++ [
      ./mock-sops.nix
      (
        { config, ... }:
        {
          broadwell.crush.clientKeyFile = unarmedKeyFile;
          broadwell.netbird = {
            setupKeyFile = armedKeyFile;
            # The module's 100 s shortened: one wait is observed at the
            # boot, and the whole run stays a few minutes.
            loginWaitSeconds = 90;
          };
          # The key as sops-nix renders it (root alone, 0400). The value is
          # a marker: if it ever reaches a journal, the test finds it.
          systemd.tmpfiles.rules = [
            "d /run/secrets 0750 root root -"
            "f /run/secrets/netbird_setup_key 0400 root root - the-key-of-the-test"
          ];
          # What the verify script needs from the module, read by the script
          # as `deploy-broadwell verify` feeds it: the configuration's own
          # values, each one shell word.
          environment.etc."broadwell-test/facts".text =
            let
              netbird = config.broadwell.netbird;
              facts = {
                ARMED = lib.boolToString config.broadwell.crush.clientKeyArmed;
                HEALTH = config.broadwell.crush.aiMeterHealthUrl;
                KEY_PATH = config.broadwell.crush.clientKeyPath;
                NETBIRD = lib.boolToString netbird.enable;
                NETBIRD_ARMED = lib.boolToString netbird.armed;
                NETBIRD_MESH = lib.boolToString netbird.useMeshNetwork;
                NETBIRD_UNIT = netbird.unit;
                NETBIRD_LOGIN_UNIT = netbird.loginUnit;
                NETBIRD_MANAGEMENT = netbird.managementUrl;
                NETBIRD_INTERFACE = netbird.interface;
                NETBIRD_KEY_PATH = netbird.setupKeyPath;
              };
            in
            lib.concatMapStringsSep "\n" (name: "${name}=${lib.escapeShellArg facts.${name}}") (
              builtins.attrNames facts
            );

          virtualisation.memorySize = 2048;
          # The caches of the real machine are not this VM's to reach: no
          # minute per substituter is spent on retries.
          nix.settings.substituters = lib.mkForce [ ];
          nix.settings.extra-substituters = lib.mkForce [ ];
        }
      )
    ];
    services.openssh.settings.PermitRootLogin = lib.mkForce "prohibit-password";
    users.users.root.hashedPasswordFile = lib.mkForce null;
  };

  testScript = ''
    import datetime as dt
    import re

    broadwell.start()

    # This host's memory-emergency guard may SIGSTOP a whole build tree, the
    # driver included, for up to an hour at a time (tests/test-broadwell-boot.nix).
    a_pause = dt.timedelta(seconds=5400)
    a_boot = a_pause + dt.timedelta(seconds=600)
    # The login's first wait (90 s here) and a margin.
    a_first_attempt = dt.timedelta(seconds=240)
    # The pause between two attempts (30 s) and a margin.
    a_retry = dt.timedelta(seconds=180)
    # The verify section waits a minute for a connection before it says no.
    a_proof = dt.timedelta(seconds=300)

    daemon = "netbird-broadwell.service"
    login = "netbird-broadwell-login.service"
    key_path = "/run/secrets/netbird_setup_key"
    cli = "netbird-broadwell"

    def prop(unit, name):
        return broadwell.succeed(f"systemctl show -p {name} --value {unit}").strip()

    def the_words(unit, name):
        return prop(unit, name).split()

    # --- the boot: the target is up while the login is still in its first wait.
    broadwell.wait_for_unit("multi-user.target", timeout=a_boot)
    state = prop(login, "ActiveState")
    restarts = prop(login, "NRestarts")
    substate = prop(login, "SubState")
    print(f"at multi-user.target: the login is {state} ({substate}), {restarts} restarts")
    jobs = broadwell.succeed("systemctl list-jobs --no-legend --plain")
    assert state == "activating" and restarts == "0", (
        f"the login was {state} ({substate}) with {restarts} restarts when multi-user.target became active; "
        "the target must be reached while the login is still in its first wait"
    )
    assert login in jobs, f"no job of the login is listed while it runs:\n{jobs}"
    assert broadwell.succeed("systemctl is-active multi-user.target").strip() == "active"

    # --- the shape of the login unit.
    assert "multi-user.target" in the_words(login, "After"), prop(login, "After")
    assert the_words(login, "WantedBy") == ["multi-user.target"], prop(login, "WantedBy")
    assert daemon in the_words(login, "Requires"), prop(login, "Requires")
    # The target does not wait for the login: its After does not name it (its
    assert login not in the_words("multi-user.target", "After"), prop("multi-user.target", "After")
    # Before does, the reverse edge of the login's After, and says the target is up first).
    expected = {
        "Type": "oneshot",
        "RemainAfterExit": "no",
        "Restart": "on-failure",
        "RestartUSec": "30s",
        "TimeoutStartUSec": "2min",
    }
    for name, want in expected.items():
        got = prop(login, name)
        assert got == want, f"the login unit's {name} is {got!r}, not {want!r}"
    assert prop(login, "StartLimitIntervalUSec") == "0", prop(login, "StartLimitIntervalUSec")

    # --- the client, while the login waits.
    assert broadwell.succeed(f"systemctl is-active {daemon}").strip() == "active"
    broadwell.succeed(
        "jq -e '.DisableClientRoutes == true and .DisableDNS == true' /etc/netbird-broadwell/config.d/50-nixos.json"
    )
    # The control plane rides the client's command line (the wrapper is a
    # makeWrapper script), not the daemon unit's environment (2026-12-18).
    found = re.search(r"path=([^ ;]*)", prop(daemon, "ExecStart"))
    assert found, prop(daemon, "ExecStart")
    wrapper_path = found.group(1)
    wrapper_text = broadwell.succeed(f"cat {wrapper_path}")
    wrapper_line = [line for line in wrapper_text.splitlines() if "NB_MANAGEMENT_URL" in line]
    assert wrapper_line and "https://netbird.larsartmann.cloud" in wrapper_line[0], wrapper_text
    print("the client's command names the control plane: " + wrapper_line[0])
    assert broadwell.succeed(f"stat -c '%U %G %a' {key_path}").strip() == "root root 400"
    # No peer yet: whatever the interface is, it carries no mesh address.
    addresses = broadwell.succeed("ip -4 address show nb-broadwell 2>&1 || true")
    assert "inet " not in addresses, f"the mesh interface carries an address before the login:\n{addresses}"
    print("the interface, not a peer: " + addresses.strip().replace("\n", " | "))
    resolvers_before = broadwell.succeed("cat /etc/resolv.conf")
    status = broadwell.succeed(f"{cli} status --json || true")
    print("the daemon says, before any login: " + status.strip()[:600])
    # A daemon without a stored configuration names NetBird's cloud as its
    # control plane until the first login names another: the laptop's deploy
    # brings its key in the same generation as the daemon (docs/services/
    # broadwell.md, "NetBird").
    cloud = broadwell.succeed(f"journalctl -u {daemon} -b --no-pager -q -o cat | grep -c 'using default Management URL' || true").strip()
    print("the daemon's first profile names the default control plane: " + cloud + " line(s)")

    # --- the retry: the first attempt gives up, nothing fails, the next starts.
    broadwell.wait_until_succeeds(
        f"test \"$(systemctl show -p NRestarts --value {login})\" -ge 1", timeout=a_first_attempt
    )
    broadwell.fail(f"systemctl is-failed --quiet {login}")
    assert prop(login, "ActiveState") == "activating", prop(login, "ActiveState")
    print(
        "after the first attempt: "
        + f"{prop(login, 'SubState')}, result {prop(login, 'Result')}, exit {prop(login, 'ExecMainCode')}/{prop(login, 'ExecMainStatus')}"
    )
    failed = broadwell.succeed("systemctl --failed --no-legend --plain")
    assert failed.strip() == "", f"a unit is failed while the login retries:\n{failed}"
    system_state = broadwell.succeed("systemctl is-system-running").strip()
    print(f"the system, between two attempts: {system_state}")
    assert system_state != "degraded", system_state
    journal = broadwell.succeed(f"journalctl -u {login} -b --no-pager -q -o cat")
    assert "the-key-of-the-test" not in journal, f"the enrollment key's value is in the login's journal:\n{journal}"
    print("the login's journal, first attempt:\n" + journal.strip())

    # --- the proof the laptop gets after a deploy, for its netbird section.
    # One check needs the control plane, which is nowhere here; its exit code
    # is the contract, so the script is asked for it.
    target = "/etc/broadwell-test/broadwell-verify.sh"
    broadwell.copy_from_host("${verifyScript}", target)
    broadwell.fail(
        f"set -a; . /etc/broadwell-test/facts; set +a; export CHECKS=netbird; bash -s < {target}"
    )
    out = broadwell.succeed(
        f"set -a; . /etc/broadwell-test/facts; set +a; export CHECKS=netbird; bash -s < {target} || true"
    )
    lines = out.strip().splitlines()
    assert lines[-1] == "VERIFY FAILED", f"the verify script said {lines[-1]!r}:\n{out}"
    refused = [line for line in lines if line.startswith("FAIL")]
    assert len(refused) == 1, f"one check is refused here, the connection's:\n{out}"
    assert "NetBird is not connected, although the enrollment key is armed" in refused[0], refused
    kept = [line for line in lines if line.startswith("ok")]
    for text in (
        "the NetBird daemon is active",
        "the login unit is not failed",
        "the enrollment key is rendered for root alone (0400)",
    ):
        assert any(text in line for line in kept), f"no ok line carries {text!r}:\n{out}"
    assert "the-key-of-the-test" not in out, f"the verify script printed the enrollment key:\n{out}"

    # --- the next attempt starts by itself, and the machine is as it was.
    starts = broadwell.succeed(
        f"journalctl -u {login} -b --no-pager -q -o cat | grep -c 'Started Log broadwell into NetBird' || true"
    ).strip()
    assert int(starts) >= 2, f"the login started {starts} times; the second attempt was not queued:\n{journal}"
    broadwell.fail(f"systemctl is-failed --quiet {login}")
    failed = broadwell.succeed("systemctl --failed --no-legend --plain")
    assert failed.strip() == "", f"a unit is failed after the retry:\n{failed}"
    broadwell.systemctl(f"restart {daemon}")
    broadwell.wait_for_unit(daemon, timeout=a_retry)
    resolvers_after = broadwell.succeed("cat /etc/resolv.conf")
    assert resolvers_before == resolvers_after, "the resolvers changed under the daemon's restart"
    assert "nameserver 100." not in resolvers_after, f"a mesh resolver is in /etc/resolv.conf:\n{resolvers_after}"
    print("the login's journal, whole:\n" + broadwell.succeed(f"journalctl -u {login} -b --no-pager -q -o cat").strip())
  '';
}
