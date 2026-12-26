# VM test for services.business-networking (modules/nixos/services/business-networking.nix).
#
# The resolved shape is tests/test-business-networking.nix. This test runs the
# real unit under its real sandbox, with the primary user's checkout as the
# CLI leaves it before its first `bn ingest` (prospects.csv there,
# contacts.csv not), and proves:
#   1. The dashboard comes up on loopback from that checkout: bn's bare
#      defaults make the missing file an empty table, not a failed start.
#   2. Loopback only, the primary user's process, a read-only home and
#      system, and nothing written into the checkout.
#   3. A CSV that changes restarts the running dashboard (path unit ->
#      try-restart) and the page shows the new file.
#   4. A dashboard the owner stopped by hand stays stopped through a change.
#   5. Started again, it reads the files as they are now.
{
  pkgs,
  inputs,
  ...
}:
let
  lib = inputs.nixpkgs.lib;
  bnModule =
    (import ../modules/nixos/services/business-networking.nix { inherit inputs; })
    .flake.nixosModules.business-networking;
  # The layer declares its catalog entry unconditionally: a host that
  # imports it co-imports the catalog, as every real host does.
  catalogModule = (import ../modules/nixos/services/catalog.nix { }).flake.nixosModules.catalog;
  port = toString (import ../lib/default.nix lib).ports.business-networking;

  prospects = pkgs.writeText "prospects.csv" ''
    name,birthday,wealth,wikidata,description,business_signal,sitelinks,employer,companies_founded,net_worth,education,pageviews_60d,triage
    Test Founder,1984-05-01,founder of a software agency,Q0000000001,Invented founder of Example Software for the test,businessperson,1,Example Software GmbH,Example Software GmbH,,Example University,10,yes
    Second Owner,1979-11-12,owner of a hotel group,Q0000000002,Invented owner for the test,businessperson,1,Example Hotels,Example Hotels,100M US-Dollar,,5,yes
  '';
  contacts = pkgs.writeText "contacts.csv" ''
    name,birthday,wealth,employer,net_worth
    Known Contact,1990-02-03,friend,Example GmbH,
  '';
in
{
  name = "business-networking-vm";

  nodes.machine =
    { ... }:
    {
      imports = [
        bnModule
        catalogModule
        (import ../platforms/nixos/system/primary-user.nix)
      ];
      users.users.lars = {
        isNormalUser = true;
        group = "users";
      };
      services.business-networking.enable = true;
      # The second CSV arrives while the test runs, from this file.
      environment.etc."bn-test/contacts.csv".source = contacts;
      # The checkout as the CLI leaves it before its first `bn ingest`: one
      # boot oneshot, ordered before the dashboard. Not a tmpfiles rule: in
      # a VM the activation creates the user's home between two runs of
      # systemd-tmpfiles, and the second refuses to own a directory it just
      # made below that home ("unsafe path transition", found 2026-12-25).
      systemd.services.bn-test-checkout = {
        description = "VM test: the checkout as bn leaves it before its first ingest";
        wantedBy = [ "multi-user.target" ];
        before = [ "business-networking.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = [
            "${pkgs.coreutils}/bin/install -d -o lars -g users -m 0755 /home/lars/projects/business-networking"
            "${pkgs.coreutils}/bin/install -o lars -g users -m 0600 ${prospects} /home/lars/projects/business-networking/prospects.csv"
          ];
        };
      };
    };

  testScript = ''
    base = "http://127.0.0.1:${port}"

    start_all()

    with subtest("1. the dashboard comes up on loopback from a checkout without contacts.csv"):
        machine.wait_for_unit("business-networking.service")
        machine.wait_for_open_port(${port})
        checkout = machine.succeed("ls -la /home/lars/projects/business-networking")
        assert "prospects.csv" in checkout and "contacts.csv" not in checkout, "the fixture is not the checkout of a first run:\n" + checkout
        home = machine.succeed(f"curl -fsS {base}/")
        # The titles as the Gatus checks read them: bn joins page and name
        # with an em dash, and the patterns stop before it.
        assert "<title>Dashboard " in home and " bn</title>" in home, home[:2000]
        prospects = machine.succeed(f"curl -fsS {base}/prospects")
        assert "<title>Prospects " in prospects and " bn</title>" in prospects, prospects[:2000]
        assert "Test Founder" in prospects and "Second Owner" in prospects, prospects
        contacts = machine.succeed(f"curl -fsS {base}/contacts")
        assert "<title>Contacts " in contacts and " bn</title>" in contacts, contacts[:2000]
        assert "Known Contact" not in contacts, contacts
        journal = machine.succeed("journalctl -u business-networking.service --no-pager")
        assert "contacts.csv not found - showing an empty table" in journal, journal
        machine.succeed("systemctl show -p NRestarts --value business-networking.service | grep -qx 0")
        machine.fail("systemctl is-failed --quiet business-networking.service")
        # The path unit is armed (SubState, not ActiveState: an active path
        # unit whose watch is gone reads active all the same).
        sub = machine.succeed("systemctl show -p SubState --value business-networking-refresh.path").strip()
        assert sub == "waiting", sub

    with subtest("2. loopback only, the primary user's process, a read-only home and system, nothing written"):
        listeners = machine.succeed("ss -ltnH")
        lines = [line for line in listeners.splitlines() if ":${port} " in line]
        assert len(lines) == 1 and "127.0.0.1:${port}" in lines[0], listeners
        props = machine.succeed(
            "systemctl show -p User -p Group -p ProtectHome -p ProtectSystem -p MemoryMax"
            " -p Restart business-networking.service"
        )
        for wanted in ["User=lars", "Group=users", "ProtectHome=read-only", "ProtectSystem=strict", "Restart=always"]:
            assert wanted in props, f"{wanted} is missing:\n" + props
        cap = [line for line in props.splitlines() if line.startswith("MemoryMax=")][0]
        assert not cap.endswith("infinity"), "the unit has no memory cap:\n" + props
        pid = machine.succeed("systemctl show -p MainPID --value business-networking.service").strip()
        # The owner of a process's directory under /proc is its real uid.
        owner = machine.succeed(f"stat -c %U /proc/{pid}").strip()
        assert owner == "lars", owner
        machine.succeed("touch /var/tmp/stamp && sleep 5")
        changed = machine.succeed("find /home/lars/projects/business-networking -newer /var/tmp/stamp -print").splitlines()
        assert changed == [], "the dashboard wrote into the checkout:\n" + repr(changed)

    with subtest("3. a CSV that changes restarts the running dashboard and the page shows the new file"):
        before = machine.succeed("systemctl show -p MainPID --value business-networking.service").strip()
        machine.succeed(
            "install -o lars -g users -m 0600 /etc/bn-test/contacts.csv"
            " /home/lars/projects/business-networking/contacts.csv"
        )
        machine.wait_until_succeeds(f"curl -fsS {base}/contacts | grep -q 'Known Contact'", timeout=120)
        after = machine.succeed("systemctl show -p MainPID --value business-networking.service").strip()
        assert after != before, "the dashboard was not restarted: its process is the one from before the change"
        machine.succeed("systemctl show -p Result --value business-networking-refresh.service | grep -qx success")
        # A restart by the path unit is no automatic restart.
        machine.succeed("systemctl show -p NRestarts --value business-networking.service | grep -qx 0")
        machine.succeed("systemctl is-active --quiet business-networking.service")

    with subtest("4. a dashboard the owner stopped by hand stays stopped through a change"):
        machine.succeed("systemctl stop business-networking.service")
        machine.fail(f"curl -fsS --max-time 5 {base}/")
        ran = machine.succeed(
            "systemctl show -p ExecMainStartTimestampMonotonic --value business-networking-refresh.service"
        ).strip()
        machine.succeed(
            "printf '%s\\n' 'Third Person,1970-01-01,investor,Example Ventures,'"
            " >> /home/lars/projects/business-networking/contacts.csv"
        )
        machine.wait_until_succeeds(
            "test \"$(systemctl show -p ExecMainStartTimestampMonotonic --value business-networking-refresh.service)\" != '" + ran + "'",
            timeout=120,
        )
        machine.sleep(5)
        state = machine.succeed("systemctl show -p ActiveState --value business-networking.service").strip()
        assert state == "inactive", "the restart unit started a dashboard the owner stopped by hand: " + state

    with subtest("5. started again, the dashboard reads the files as they are now"):
        machine.succeed("systemctl start business-networking.service")
        machine.wait_for_open_port(${port})
        contacts = machine.succeed(f"curl -fsS {base}/contacts")
        assert "Known Contact" in contacts and "Third Person" in contacts, contacts
  '';
}
