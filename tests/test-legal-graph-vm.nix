# legal-graph under its real unit in a VM: the corpus bound read-only from a
# path of the host's disk; the unit active once /health/ready answered (the
# index built by the prewarm), under a dynamic user, within its memory cap; a
# search with hits from the fixture and the three requests of its checks; the
# page and its static files from the input's root; loopback only, by the bind
# address; the unit's address filter; a corpus change reaching the service
# with a restart; a clean stop; a corpus without readable documents failing
# loudly before the server starts; a start that never answers ending failed.
{
  pkgs,
  inputs,
  ...
}:
let
  lib = inputs.nixpkgs.lib;
  module =
    (import ../modules/nixos/services/legal-graph.nix { inherit inputs; })
    .flake.nixosModules.legal-graph;
  catalogModule = (import ../modules/nixos/services/catalog.nix { }).flake.nixosModules.catalog;
  port = toString (import ../lib/default.nix lib).ports.legal-graph;
  corpusMount = "/run/legal-graph-corpus";
  # The corpus as the host holds it: a directory of the machine's own disk
  # that a fixture unit fills before the service starts (a store path would
  # be read-only by itself and could not change).
  corpusHost = "/var/lib/legal-graph-corpus";
  # Two documents with a word each that no other document holds.
  firstDoc = pkgs.writeText "first.md" ''
    # Rechnung

    Eine Rechnung ist ein Dokument mit einer faktura. Das Wort
    zimtzickzack kommt nur in diesem Dokument vor.
  '';
  secondDoc = pkgs.writeText "second.md" ''
    # Vertrag

    Ein Vertrag zwischen zwei Parteien. Das Wort quokkaquarz kommt nur
    in diesem Dokument vor.
  '';
  twinPort = 18139;
  probePage = pkgs.writeTextDir "index.html" "wildcard-probe\n";
  common = _: {
    imports = [
      module
      catalogModule
    ];
    services.legal-graph.enable = true;
    services.legal-graph.corpus = corpusHost;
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
  # The corpus on the host's disk, the way a checkout would be: the service
  # reads it through its bind, and leg 6 adds to it. Every node that starts
  # the real service needs it: without the directory the unit dies at step
  # NAMESPACE of its pre-start check, before anything a leg could read (the
  # wedged node's own journal, 2027-01-01: "Failed to set up mount
  # namespacing: /run/legal-graph-corpus: No such file or directory").
  corpusFixture = {
    # The corpus on the host's disk, the way a checkout would be: the
    # service reads it through its bind, and leg 6 adds to it.
    systemd.services.legal-graph-corpus-fixture = {
      description = "the corpus on the host's disk";
      wantedBy = [ "multi-user.target" ];
      requiredBy = [ "legal-graph.service" ];
      before = [ "legal-graph.service" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = [
          "${pkgs.coreutils}/bin/mkdir -p ${corpusHost}/documents"
          "${pkgs.coreutils}/bin/cp ${firstDoc} ${corpusHost}/documents/first.md"
          "${pkgs.coreutils}/bin/cp ${secondDoc} ${corpusHost}/documents/second.md"
          # Readable by the dynamic user the service runs as.
          "${pkgs.coreutils}/bin/chmod -R a+rX ${corpusHost}"
        ];
      };
    };
  };
in
{
  name = "legal-graph-vm";

  nodes = {
    machine = _: {
      imports = [
        common
        corpusFixture
      ];
      services.openssh.enable = true;
      # The twin that makes the refusals mean something: a listener on
      # every interface with no rule against it.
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
    # A corpus that exists and holds nothing the server can read: the
    # service must refuse to start and say why.
    nocorpus = _: {
      imports = [ common ];
      services.legal-graph.corpus = lib.mkForce "/var/lib/legal-graph-empty";
      systemd.tmpfiles.rules = [ "d /var/lib/legal-graph-empty 0755 root root -" ];
    };
    # The same unit behind a start that never answers: the contract must cut
    # it (the budget shortened for the test; the mechanism is the module's).
    wedged = _: {
      imports = [
        common
        corpusFixture
      ];
      systemd.services.legal-graph.serviceConfig = {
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
    import re

    port = "${port}"
    base = "http://127.0.0.1:" + port
    service = "legal-graph.service"
    twin = "${toString twinPort}"
    corpus = "${corpusHost}"
    search = base + "/api/legal-graph/search"

    def hits(node, word):
        answer = json.loads(node.succeed("curl -fsS '" + search + "?q=" + word + "&limit=5'"))
        assert not answer["degraded"], answer
        return answer["hits"]

    with subtest("1. the unit is active once ready, under a dynamic user, within its memory cap"):
        machine.wait_for_unit(service)
        machine.succeed("systemctl show -p ActiveState --value " + service + " | grep -x active")
        machine.succeed("systemctl show -p Type --value " + service + " | grep -x exec")
        machine.succeed("test $(systemctl show -p NRestarts --value " + service + ") -eq 0")
        # Not root: DynamicUser names a user of its own.
        machine.succeed(
            "test \"$(awk '/^Uid:/{print $2}' /proc/$(systemctl show -p MainPID --value " + service + ")/status)\" != 0"
        )
        ready = machine.succeed("curl -fsS " + base + "/health/ready")
        assert json.loads(ready)["status"] == "ready", ready
        health = machine.succeed("curl -fsS " + base + "/health")
        assert json.loads(health)["status"] == "healthy", health
        # The server runs in the input's root: it serves ./web/static and
        # reads docs/openapi.yaml from it.
        machine.succeed(
            "readlink /proc/$(systemctl show -p MainPID --value " + service + ")/cwd"
            " | grep -xE '/nix/store/[a-z0-9]+-source'"
        )
        memory = int(machine.succeed("systemctl show -p MemoryCurrent --value " + service).strip())
        print("memory after the prewarm, bytes:", memory)
        assert 0 < memory < 1024 * 1024 * 1024, memory

    with subtest("2. the corpus is bound read-only, and the index was built from it"):
        # systemd lists the bind twice, once with its normal suffix :rbind.
        machine.succeed(
            "systemctl show -p BindReadOnlyPaths --value " + service
            + " | grep -xE '${corpusHost}:${corpusMount}(:rbind)?'"
        )
        # Each document's own word finds it.
        for word in ("zimtzickzack", "quokkaquarz"):
            found = hits(machine, word)
            assert found, "no hit for " + word
            assert any(word in json.dumps(hit).lower() for hit in found), found
            print("hits for", word, len(found))
        # The three requests of the module's checks, as gatus sends them.
        # Bodies read whole and matched here: a pipe into grep -q can fail
        # a true reading under the driver's pipefail (the writer's SIGPIPE).
        assert '"status":"healthy"' in machine.succeed("curl -fsS " + base + "/health")
        assert '"status":"ready"' in machine.succeed("curl -fsS " + base + "/health/ready")
        assert '"degraded":false' in machine.succeed("curl -fsS '" + search + "?q=faktura&limit=1'")

    with subtest("3. the page, from the input's root"):
        page = machine.succeed("curl -fsS " + base + "/legal-graph")
        assert "<html" in page.lower(), page[:200]
        static = re.search(r"/static/[A-Za-z0-9_./-]+\.css", page)
        assert static, "the page names no stylesheet under /static: " + page[:300]
        machine.succeed("curl -fsS -o /dev/null " + base + static.group(0))
        # The OpenAPI document is read from the working directory.
        assert "openapi:" in machine.succeed("curl -fsS " + base + "/api/docs/openapi.yaml")
        machine.succeed("curl -fsSL -o /dev/null " + base + "/")
        machine.fail("curl -fsS -o /dev/null " + base + "/static/no-such-file.css")

    with subtest("4. loopback only, by the bind address"):
        # The twin's unit reads active before its listener is bound: wait
        # for the port itself (the gmbhg VM test's way).
        machine.wait_for_open_port(${toString twinPort})
        lan = machine.succeed(
            "ip -4 -o addr show scope global | awk '{print $4}' | cut -d/ -f1 | grep -v '^127\\.' | head -1"
        ).strip()
        assert lan != "", "the machine has no address outside loopback"
        print("machine lan address:", lan)
        # The listener is on loopback alone.
        machine.succeed(
            "ss -Hltn 'sport = :" + port + "' | awk '{print $4}' | grep -x '127.0.0.1:" + port + "'"
        )
        # Refused on the machine's own LAN address and from the second
        # machine (a connect to a closed port: curl's 7).
        # errexit is on in the guest's shell: a failing command ends the
        # line unless it is switched off for that one read.
        refused = "set +e; curl -s -o /dev/null --max-time 5 http://" + lan + ":" + port + "/health; rc=$?; set -e; test $rc -eq 7"
        machine.succeed(refused)
        client.succeed(refused)
        # The control: the wildcard twin answers the second machine.
        # The second machine boots late under a loaded host: it has only its
        # loopback address for a while ("Network is unreachable"), so it is
        # waited for until it holds an address.
        client.wait_until_succeeds("ip -4 -o addr show scope global | grep -q -v '^127\\.'")
        twin_body = client.succeed("curl -fsS --max-time 5 http://" + lan + ":" + twin + "/")
        assert twin_body.strip() == "wildcard-probe", twin_body

    with subtest("5. the unit's address filter: loopback allowed, every other address refused"):
        # The spelling is read from the unit file: systemd's show expands
        # `localhost` into its address ranges.
        machine.succeed("grep -xE '^IPAddressAllow=localhost$' /etc/systemd/system/" + service)
        machine.succeed("grep -xE '^IPAddressDeny=any$' /etc/systemd/system/" + service)
        # From a transient unit with the same two properties: loopback
        # answers, the wire does not.
        props = "-p DynamicUser=yes -p IPAddressAllow=localhost -p IPAddressDeny=any"
        machine.succeed(
            "systemd-run --quiet --wait --pipe --collect " + props
            + " -- ${pkgs.curl}/bin/curl -fsS -o /dev/null " + base + "/health"
        )
        machine.fail(
            "systemd-run --quiet --wait --pipe --collect " + props
            + " -- ${pkgs.curl}/bin/curl -s -o /dev/null --max-time 5 http://" + lan + ":" + twin + "/"
        )

    with subtest("6. a corpus change reaches the service with a restart"):
        # The search ranks the whole corpus (the default minimum score is
        # 0: a word no document holds still lists documents), so "absent"
        # means: no hit names the late document.
        def late(hs):
            return [hit for hit in hs if "late.md" in json.dumps(hit).lower()]
        before = hits(machine, "waldmeisterpolka")
        assert late(before) == [], before
        # Shaped like a document of the corpus: a heading, and a section
        # over the chunker's floor (a section under 80 characters is
        # dropped, so a one-line file is read and found by nothing).
        machine.succeed(
            "printf '# Waldmeisterpolka\\n\\nEin spaetes Dokument ueber die waldmeisterpolka. Das Wort kommt nur in diesem Dokument vor und in keinem anderen.\\n' > "
            + corpus + "/documents/late.md"
            " && chmod a+r " + corpus + "/documents/late.md"
        )
        # The running index is a build of the corpus at its start.
        assert late(hits(machine, "waldmeisterpolka")) == [], "indexed without a restart"
        machine.succeed("systemctl restart " + service)
        after = hits(machine, "waldmeisterpolka")
        assert late(after), after
        print("the late document after the restart:", json.dumps(late(after)[0])[:300])
        # The older documents are still found.
        assert hits(machine, "zimtzickzack")

    with subtest("7. a stop is clean and the service comes back"):
        machine.succeed("systemctl stop " + service)
        machine.succeed("systemctl show -p Result --value " + service + " | grep -x success")
        machine.fail("curl -s -o /dev/null --max-time 3 " + base + "/health/ready")
        machine.succeed("systemctl start " + service)
        machine.succeed("curl -fsS -o /dev/null --retry 30 --retry-delay 1 --retry-all-errors --max-time 3 " + base + "/health/ready")
        assert '"status":"ready"' in machine.succeed("curl -fsS " + base + "/health/ready")

    with subtest("8. a corpus without readable documents fails loudly, before the server starts"):
        nocorpus.wait_until_succeeds("systemctl is-failed " + service)
        journal = nocorpus.succeed("journalctl -u " + service + " --no-pager -o cat")
        assert "no readable documents (.md, .txt, .html)" in journal, journal[-600:]
        # The server was never started: no main process ran.
        nocorpus.succeed("test $(systemctl show -p ExecMainPID --value " + service + ") -eq 0")

    with subtest("9. a start whose endpoint never answers FAILS (the start contract)"):
        # The fixture is a oneshot that has run on this node already: its
        # effect is what the leg needs, not its state.
        wedged.wait_until_succeeds("test -r " + corpus + "/documents/first.md")
        wedged.wait_until_succeeds("test $(systemctl show -p NRestarts --value " + service + ") -ge 1")
        journal = wedged.succeed("journalctl -u " + service + " --no-pager -o cat")
        assert "Failed with result 'timeout'" in journal, journal[-500:]
        for _ in range(3):
            state = wedged.succeed("systemctl show -p ActiveState -p SubState " + service)
            assert "ActiveState=active" not in state, "a wedge read active:\n" + state
        wedged.fail("curl -s -o /dev/null --max-time 3 " + base + "/health/ready")
  '';
}
