# contract-automation under its real unit in a VM, behind a firewall that
# trusts the LAN the way evo-x2 does: the port refused from a second machine
# while an unfiltered twin on the same wire answers; the page and its
# stylesheet from the input's root; the compute path with the neutral input,
# a PDF through typst, an invalid input's answer; a clean stop; a start that
# never answers ending failed.
{
  pkgs,
  inputs,
  ...
}:
let
  lib = inputs.nixpkgs.lib;
  module =
    (import ../modules/nixos/services/contract-automation.nix { inherit inputs; })
    .flake.nixosModules.contract-automation;
  catalogModule = (import ../modules/nixos/services/catalog.nix { }).flake.nixosModules.catalog;
  port = toString (import ../lib/default.nix lib).ports.contract-automation;
  probeFile = pkgs.writeText "contract-automation-probe.yaml" (
    builtins.readFile ../modules/nixos/services/contract-automation-probe.yaml
  );
  twinPort = 18137;
  probePage = pkgs.writeTextDir "index.html" "wildcard-probe\n";
  common = _: {
    imports = [
      module
      catalogModule
    ];
    services.contract-automation.enable = true;
    # evo-x2's shape: the firewall on, the LAN interface trusted wholesale
    # (its accept sits early in the chain).
    networking.firewall.enable = true;
    networking.firewall.trustedInterfaces = [
      "eth0"
      "eth1"
    ];
    # The probe input as a file of the machine's own closure (a guest does
    # not always list every store path of its build sandbox).
    environment.etc."contract-automation-probe.yaml".source = probeFile;
    environment.systemPackages = [
      pkgs.curl
      pkgs.iproute2
    ];
  };
in
{
  name = "contract-automation-vm";

  nodes = {
    machine = _: {
      imports = [ common ];
      services.openssh.enable = true;
      # The twin that makes the refusal mean something: a listener on every
      # interface with no rule against it. It must answer the second
      # machine — the trusted interface accepts every other port — so the
      # refusal on the server's port is this module's rule and nothing
      # else.
      systemd.services.wildcard-open = {
        description = "control: a wildcard listener with no rule against it";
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
      systemd.services.contract-automation.serviceConfig = {
        TimeoutStartSec = lib.mkForce "20s";
        ExecStart = lib.mkForce "${pkgs.coreutils}/bin/sleep 900";
      };
      # The stand-in is not the server, so the module's shape assertion
      # about its command line is true to fire; this node proves the start
      # contract alone (the shape is the `machine` node's and the pure
      # test's).
      assertions = lib.mkForce [ ];
    };
  };

  testScript = ''
    import json

    port = "${port}"
    twin = "${toString twinPort}"
    base = "http://127.0.0.1:" + port
    service = "contract-automation.service"

    with subtest("1. the unit is active once /health answered, under a dynamic user"):
        machine.wait_for_unit(service)
        machine.succeed("systemctl show -p ActiveState --value " + service + " | grep -x active")
        machine.succeed("systemctl show -p Type --value " + service + " | grep -x exec")
        # Not root: DynamicUser names a user of its own.
        machine.succeed(
            "test \"$(awk '/^Uid:/{print $2}' /proc/$(systemctl show -p MainPID --value " + service + ")/status)\" != 0"
        )
        health = machine.succeed("curl -fsS " + base + "/health")
        doc = json.loads(health)
        assert doc["status"] == "healthy" and doc["version"], doc
        assert len(doc["services"]) >= 10 and all(v == "\u2705 operational" for v in doc["services"].values()), doc
        print("health names", len(doc["services"]), "services")
        # The server runs in the input's root: it serves ./web/static from it.
        machine.succeed("readlink /proc/$(systemctl show -p MainPID --value " + service + ")/cwd | grep -xE '/nix/store/[a-z0-9]+-source'")

    with subtest("2. loopback only, by the firewall, on a LAN the firewall trusts"):
        # The twin's unit reads active before its listener is bound: wait
        # for the port itself (the gmbhg VM test's way).
        machine.wait_for_open_port(${toString twinPort})
        # Whatever address the harness hands the machine, outside loopback;
        # read once the unit is up (the network is not configured at 0 s).
        lan = machine.succeed("ip -4 -o addr show scope global | awk '{print $4}' | cut -d/ -f1 | grep -v '^127\\.' | head -1").strip()
        assert lan != "", "the machine has no address outside loopback"
        print("machine lan address:", lan)
        # The rule is the FIRST of both chains: the trusted interface's
        # accept comes after it. iptables prints a rule in its own dialect
        # (the negated interface before the port), not in the order the
        # command gave it.
        # Read whole, matched here: a pipe into grep -q or head can fail a
        # true reading under the driver's pipefail (the writer's SIGPIPE).
        for tool in ("iptables", "ip6tables"):
            # The listing opens with the chain's declaration (-N): the
            # rules are its -A lines, in order.
            rules = [line for line in machine.succeed(tool + " -S nixos-fw").splitlines() if line.startswith("-A ")]
            assert rules and "! -i lo " in rules[0] and "--dport " + port + " -j REJECT" in rules[0], tool + " lists another first rule:\n" + "\n".join(rules)
        machine.succeed("curl -fsS -o /dev/null " + base + "/health")
        # What the rule does NOT do: keep the host's own processes off the
        # port. A request to the machine's own address travels over loopback,
        # so `! -i lo` lets it through — the rule guards the wire alone (read
        # in this guest on 2027-01-01: the request succeeded).
        machine.succeed("curl -fsS -o /dev/null --max-time 5 http://" + lan + ":" + port + "/health")
        # The second machine: refused on the server's port (at once: a
        # reject, curl's 7), served on the twin and on ssh.
        client.fail("curl -s -o /dev/null --max-time 5 http://" + lan + ":" + port + "/health")
        # errexit is on in the guest's shell: a failing command ends the
        # line unless it is switched off for that one read.
        client.succeed("set +e; curl -s -o /dev/null --max-time 5 http://" + lan + ":" + port + "/health; rc=$?; set -e; test $rc -eq 7")
        # The second machine boots late under a loaded host: it has only its
        # loopback address for a while ("Network is unreachable"), so it is
        # waited for until it holds an address.
        client.wait_until_succeeds("ip -4 -o addr show scope global | grep -q -v '^127\\.'")
        assert client.succeed("curl -fsS --max-time 5 http://" + lan + ":" + twin + "/").strip() == "wildcard-probe"
        client.succeed("bash -c 'exec 3<>/dev/tcp/" + lan + "/22'")

    with subtest("3. the page, from the input's root"):
        assert '"status":"running"' in machine.succeed("curl -fsS " + base + "/")
        assert "<html" in machine.succeed("curl -fsS " + base + "/calculate").lower()
        machine.succeed("curl -s -o /dev/null -w '%{http_code}' " + base + "/static/css/main.css | grep -x 200")
        machine.succeed("curl -s -o /dev/null -w '%{http_code}' " + base + "/api/form/guided | grep -x 200")

    with subtest("4. the compute path: validate, calculate, a PDF, an invalid input"):
        probe = "/etc/contract-automation-probe.yaml"
        # The functional check's request, answered as the check reads it.
        out = machine.succeed(f"curl -fsS --data-urlencode yaml_content@{probe} {base}/api/validate")
        assert "bg-green-50" in out, out[:300]
        out = machine.succeed(f"curl -fsS --data-urlencode yaml_content@{probe} {base}/api/calculate")
        assert 'id="results-yaml-content"' in out, out[:300]
        # A POST of the same form the check sends.
        body = machine.succeed(
            f"curl -fsS -o /dev/null -w '%{{http_code}}' -H 'Content-Type: application/x-www-form-urlencoded' "
            f"--data-urlencode yaml_content@{probe} {base}/api/validate"
        )
        assert body.strip() == "200", body
        # A PDF: typst, found on the unit's PATH.
        code = machine.succeed(
            f"curl -s -o /tmp/doc.pdf -w '%{{http_code}} %{{content_type}} %{{size_download}}' "
            f"--data-urlencode yaml_content@{probe} '{base}/api/document/preview/final_balance_sheet?format=pdf'"
        )
        print("document preview:", code.strip())
        machine.succeed("head -c 4 /tmp/doc.pdf | grep -x '%PDF'")
        # An invalid structure is never a pass, whatever its status.
        code = machine.succeed(
            f"curl -s -o /tmp/invalid.html -w '%{{http_code}}' --data-urlencode 'yaml_content=entities: [not' {base}/api/validate"
        )
        body = machine.succeed("head -c 600 /tmp/invalid.html")
        print("invalid input: status", code.strip(), "body", body[:200])
        assert not (code.strip() == "200" and "bg-green-50" in body), (code, body[:300])
        mem = machine.succeed("systemctl show -p MemoryCurrent --value " + service).strip()
        print("MemoryCurrent after the legs:", int(mem) // 1048576, "MiB")
        assert int(mem) < 1073741824, mem

    with subtest("5. a stop is clean and the service comes back"):
        machine.succeed("systemctl stop " + service)
        machine.succeed("systemctl show -p Result --value " + service + " | grep -x success")
        machine.fail("curl -s -o /dev/null --max-time 3 " + base + "/health")
        machine.succeed("systemctl start " + service)
        machine.succeed("curl -fsS -o /dev/null --retry 30 --retry-delay 1 --retry-all-errors --max-time 3 " + base + "/health")
        assert '"status":"healthy"' in machine.succeed("curl -fsS " + base + "/health")

    with subtest("6. a start whose endpoint never answers FAILS (the start contract)"):
        wedged.wait_until_succeeds("test $(systemctl show -p NRestarts --value " + service + ") -ge 1")
        journal = wedged.succeed("journalctl -u " + service + " --no-pager -o cat")
        assert "Failed with result 'timeout'" in journal, journal[-500:]
        for _ in range(3):
            state = wedged.succeed("systemctl show -p ActiveState -p SubState " + service)
            assert "ActiveState=active" not in state, "a wedge read active:\n" + state
        wedged.fail("curl -s -o /dev/null --max-time 3 " + base + "/health")
  '';
}
