# ksef-sandbox under its real unit in a VM, behind a firewall that trusts
# the LAN the way evo-x2 does: ready answered under its own user; the two
# requests of its checks and the emulator's auth ladder; the wildcard
# listener refused by the unit's filter from the wire and from the machine's
# own LAN address while a twin on the same wire answers; the store absent
# before the first write in a directory the service's user owns; a clean
# stop and a restart; a start that never answers ending failed.
{
  pkgs,
  inputs,
  ...
}:
let
  lib = inputs.nixpkgs.lib;
  module =
    (import ../modules/nixos/services/ksef-sandbox.nix { inherit inputs; })
    .flake.nixosModules.ksef-sandbox;
  catalogModule = (import ../modules/nixos/services/catalog.nix { }).flake.nixosModules.catalog;
  port = toString (import ../lib/default.nix lib).ports.ksef-sandbox;
  stateDir = "/var/lib/ksef-sandbox";
  twinPort = 18145;
  probePage = pkgs.writeTextDir "index.html" "wildcard-probe\n";
  common = _: {
    imports = [
      module
      catalogModule
    ];
    services.ksef-sandbox.enable = true;
    # evo-x2's shape: the firewall on, the LAN interface trusted wholesale.
    networking.firewall.enable = true;
    networking.firewall.trustedInterfaces = [
      "eth0"
      "eth1"
    ];
    environment.systemPackages = [
      pkgs.curl
      pkgs.iproute2
    ];
  };
in
{
  name = "ksef-sandbox-vm";

  nodes = {
    machine = _: {
      imports = [ common ];
      services.openssh.enable = true;
      # The twin that makes the refusal mean something: a listener on
      # every interface with no filter against it.
      systemd.services.wildcard-open = {
        description = "control: a wildcard listener with no address filter";
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          DynamicUser = true;
          ExecStart = "${pkgs.python3}/bin/python3 -m http.server ${toString twinPort} --bind 0.0.0.0 --directory ${probePage}";
          Restart = "always";
        };
      };
    };
    # A second machine on the same wire: what a LAN device would be.
    client = _: {
      networking.firewall.enable = false;
      environment.systemPackages = [ pkgs.curl ];
    };
    # The same unit behind a start that never answers: the contract must cut
    # it (the budget shortened for the test; the mechanism is the module's).
    wedged = _: {
      imports = [ common ];
      systemd.services.ksef-sandbox.serviceConfig = {
        TimeoutStartSec = lib.mkForce "20s";
        ExecStart = lib.mkForce "${pkgs.coreutils}/bin/sleep 900";
      };
      # The stand-in is not the server, so the module's assertion about
      # its command line is true to fire; this node proves the start
      # contract alone (the command line is the `machine` node's and the
      # pure test's).
      assertions = lib.mkForce [ ];
    };
  };

  testScript = ''
    import json

    port = "${port}"
    base = "http://127.0.0.1:" + port
    service = "ksef-sandbox.service"
    twin = "${toString twinPort}"
    state_dir = "${stateDir}"
    # A signed authorization as the emulator reads it (its Nip and nothing
    # else): a placeholder, ten zeros.
    authorization = "<?xml version=\"1.0\"?><AuthTokenRequest><ContextIdentifier><Nip>0000000000</Nip><InternalId>probe</InternalId></ContextIdentifier></AuthTokenRequest>"

    with subtest("1. the unit is active once /healthz answered, under its own user, within its memory cap"):
        machine.wait_for_unit(service)
        machine.succeed("systemctl show -p ActiveState --value " + service + " | grep -x active")
        machine.succeed("systemctl show -p Type --value " + service + " | grep -x exec")
        machine.succeed("test $(systemctl show -p NRestarts --value " + service + ") -eq 0")
        # The user the module named (a static one: the store outlives the
        # unit), and not root.
        user = machine.succeed("systemctl show -p User --value " + service).strip()
        assert user == "ksef-sandbox", user
        machine.succeed(
            "test \"$(awk '/^Uid:/{print $2}' /proc/$(systemctl show -p MainPID --value " + service + ")/status)\" != 0"
        )
        health = json.loads(machine.succeed("curl -fsS " + base + "/healthz"))
        assert health["status"] == "ready" and health["service"] == "ksef-sandbox v2 emulator", health
        memory = int(machine.succeed("systemctl show -p MemoryCurrent --value " + service).strip())
        print("memory after the start, bytes:", memory)
        assert 0 < memory < 268435456, memory

    with subtest("2. the requests of its checks, and the emulator's auth ladder"):
        assert '"service":"ksef-sandbox v2 emulator"' in machine.succeed("curl -fsS " + base + "/healthz")
        challenge = json.loads(machine.succeed("curl -fsS -X POST " + base + "/v2/auth/challenge"))
        assert challenge["challenge"], challenge
        # The ladder before a session is canned in the emulator (no
        # signature is checked): a signed authorization with a Nip issues an
        # authentication token, and the token reads the status.
        issued = json.loads(
            machine.succeed(
                "curl -fsS -H 'Content-Type: application/xml' --data '" + authorization + "' "
                + base + "/v2/auth/xades-signature"
            )
        )
        token = issued["authenticationToken"]["token"]
        assert token, issued
        status = json.loads(
            machine.succeed(
                "curl -fsS -H 'Authorization: Bearer " + token + "' "
                + base + "/v2/auth/" + issued["referenceNumber"]
            )
        )
        assert status["status"]["description"] == "Authorization confirmed", status
        # And what the report read on a scratch run: an unknown session is
        # refused by name.
        machine.succeed("curl -s -o /dev/null -w '%{http_code}' " + base + "/v2/sessions/abc | grep -x 401")

    with subtest("3. the store: absent before the first write, in a directory the service's user owns"):
        machine.fail("test -e " + state_dir + "/state.json")
        machine.succeed("stat -c '%U %a' " + state_dir + " | grep -x 'ksef-sandbox 700'")
        # The mechanism the binary's one write relies on (persistence.go:
        # MkdirAll, WriteFile, Rename under the path --store names): a unit
        # with the service's user and StateDirectory writes there. A real
        # write of the emulator would need a session key encrypted to its
        # certificate, which this test does not make.
        machine.succeed(
            "systemd-run --quiet --wait --pipe --collect -p User=ksef-sandbox -p Group=ksef-sandbox"
            " -p StateDirectory=ksef-sandbox -p ProtectSystem=strict"
            " ${pkgs.coreutils}/bin/touch " + state_dir + "/probe"
        )
        machine.succeed("test -e " + state_dir + "/probe")
        machine.succeed("rm " + state_dir + "/probe")

    with subtest("4. loopback only: the wildcard listener refused by the unit's filter, a twin on the same wire answering"):
        machine.wait_for_open_port(${toString twinPort})
        lan = machine.succeed(
            "ip -4 -o addr show scope global | awk '{print $4}' | cut -d/ -f1 | grep -v '^127\\.' | head -1"
        ).strip()
        assert lan != "", "the machine has no address outside loopback"
        print("machine lan address:", lan)
        # The listener itself is on every interface: the filter, not the
        # bind, must undo that.
        listeners = machine.succeed("ss -Hltn 'sport = :" + port + "'")
        assert "*:" + port in listeners or "0.0.0.0:" + port in listeners, listeners
        # The spelling is read from the unit file: systemd's show expands
        # `localhost` into its address ranges.
        machine.succeed("grep -xE '^IPAddressAllow=localhost$' /etc/systemd/system/" + service)
        machine.succeed("grep -xE '^IPAddressDeny=any$' /etc/systemd/system/" + service)
        # The wire carries a wildcard port: the twin answers the second
        # machine, and so does ssh.
        # The second machine boots late under a loaded host: it has only its
        # loopback address for a while ("Network is unreachable"), so it is
        # waited for until it holds an address.
        client.wait_until_succeeds("ip -4 -o addr show scope global | grep -q -v '^127\\.'")
        twin_body = client.succeed("curl -fsS --max-time 5 http://" + lan + ":" + twin + "/")
        assert twin_body.strip() == "wildcard-probe", twin_body
        client.succeed(f"bash -c 'exec 3<>/dev/tcp/{lan}/22'")
        # The emulator's port does not answer there, nor on the machine's
        # own LAN address (the address is not loopback, whichever interface
        # the packet took).
        client.fail("curl -s -o /dev/null --max-time 5 http://" + lan + ":" + port + "/healthz")
        machine.fail("curl -s -o /dev/null --max-time 5 http://" + lan + ":" + port + "/healthz")
        # Loopback answers.
        machine.succeed("curl -fsS -o /dev/null " + base + "/healthz")

    with subtest("5. a stop is clean and the service comes back"):
        machine.succeed("systemctl stop " + service)
        machine.succeed("systemctl show -p Result --value " + service + " | grep -x success")
        machine.fail("curl -s -o /dev/null --max-time 3 " + base + "/healthz")
        machine.succeed("systemctl start " + service)
        machine.succeed(
            "curl -fsS -o /dev/null --retry 30 --retry-delay 1 --retry-all-errors --max-time 3 " + base + "/healthz"
        )
        # The other half of SuccessExitStatus: a death is still a restart.
        # The signal sent to the main process alone (no stop job): the server
        # shuts down, ends with its status 1, and the unit comes back.
        machine.succeed("systemctl kill --signal=SIGTERM --kill-who=main " + service)
        machine.wait_until_succeeds("test $(systemctl show -p NRestarts --value " + service + ") -ge 1")
        machine.succeed(
            "curl -fsS -o /dev/null --retry 30 --retry-delay 1 --retry-all-errors --max-time 3 " + base + "/healthz"
        )

    with subtest("6. a start whose endpoint never answers FAILS (the start contract)"):
        wedged.wait_until_succeeds("test $(systemctl show -p NRestarts --value " + service + ") -ge 1")
        journal = wedged.succeed("journalctl -u " + service + " --no-pager -o cat")
        assert "Failed with result 'timeout'" in journal, journal[-500:]
        for _ in range(3):
            state = wedged.succeed("systemctl show -p ActiveState -p SubState " + service)
            assert "ActiveState=active" not in state, "a wedge read active:\n" + state
        wedged.fail("curl -s -o /dev/null --max-time 3 " + base + "/healthz")
  '';
}
