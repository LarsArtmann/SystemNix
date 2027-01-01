# VM test for services.gmbhg (modules/nixos/services/gmbhg.nix).
#
# The resolved shape is tests/test-gmbhg.nix. This test runs the real unit
# under its real sandbox, behind the real sops module (its activation step
# stood in for), and proves:
#   1. It comes up under its sandbox (Type=exec: active only after its health
#      probe answered) as its own user, with the signing key the activation
#      step rendered into the real template's path reaching the process. The
#      sops activation has a stand-in here (below): it renders from a key
#      made at run time, nothing of which is in the tree.
#   2. It answers on loopback only: the listener, the health document, the
#      register, the law catalog, the page; the machine's own LAN address and
#      a second machine get nothing (no firewall in the way: the refusal is
#      the kernel filter's).
#   3. The open door of the upstream route table: a registration, a login
#      that yields a token, the profile that needs it, a company, a full
#      verification.
#   4. The nightly copy reads the running WAL store and carries the register;
#      the pool directory unit and the timer are in place.
#   5. A stop is clean, and the register survives the restart.
#   6. A start whose endpoint never answers FAILS (the start contract) and
#      is never active.
{
  pkgs,
  inputs,
  ...
}:
let
  lib = inputs.nixpkgs.lib;
  module = (import ../modules/nixos/services/gmbhg.nix { inherit inputs; }).flake.nixosModules.gmbhg;
  # The layer declares its catalog entry unconditionally: a host that
  # imports it co-imports the catalog, as every real host does.
  catalogModule = (import ../modules/nixos/services/catalog.nix { }).flake.nixosModules.catalog;
  port = toString (import ../lib/default.nix lib).ports.gmbhg;
  stateDir = "/var/lib/gmbhg";
  backupDir = "/mnt/pool/backups/gmbhg";
  template = "/run/secrets/rendered/gmbhg-env";
  # The control's port: a port of the test machine alone.
  wildcardPort = 18136;
  wildcardOpenPort = 18137;
  probePage = pkgs.writeTextDir "index.html" "wildcard-probe\n";

  # The stand-in for the sops installation. The real one (the activation's
  # `setupSecrets`) decrypts the secret's file with the host's key, which
  # exists on no test machine (and sops-nix takes only a path in the tree
  # for that file, so nothing built in the sandbox can stand in for it).
  # Ordered after it, this renders the same template path from a key made
  # at run time and leaves that key where the test can read it. The
  # decryption itself is proven on the host (the pre-deploy gate's decrypt
  # smoke over the real file).
  sopsStandIn = ''
    key="$(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')"
    install -d -m 0750 -o root -g root /run/secrets/rendered
    umask 0377
    printf 'JWT_SECRET=%s\n' "$key" > ${template}
    printf '%s' "$key" > /run/gmbhg-expected-key
  '';

  common = _: {
    imports = [
      module
      catalogModule
      (import ../platforms/nixos/system/primary-user.nix)
      inputs.sops-nix.nixosModules.sops
    ];
    services.gmbhg.enable = true;
    system.activationScripts.gmbhgSopsStandIn = lib.stringAfter [ "setupSecrets" ] sopsStandIn;
    # No firewall: a refusal on the LAN address is the unit's filter and
    # nothing else. sshd is the control (a port the wire reaches).
    networking.firewall.enable = false;
    services.openssh.enable = true;
    # The pool's root as a plain directory (the touchbase VM test's
    # shape): the backup pair's units need it to exist.
    systemd.tmpfiles.rules = [ "d /mnt/pool 0755 root root -" ];
    environment.systemPackages = [
      pkgs.curl
      pkgs.sqlite
      pkgs.iproute2
    ];
  };
in
{
  name = "gmbhg-vm";

  nodes = {
    machine = _: {
      imports = [ common ];
      # The controls that make the refusals above mean something: a
      # listener on EVERY interface, once under gmbhg's address filter and
      # once with none. The unfiltered one must answer the second machine
      # (the wire carries a wildcard port) and the filtered one must not
      # (a system unit's filter stops inbound traffic too). gmbhg is off
      # the LAN by its bind address AND by that filter.
      systemd.services.wildcard-open = {
        description = "control: a wildcard listener with no address filter";
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          DynamicUser = true;
          ExecStart = "${pkgs.python3}/bin/python3 -m http.server ${toString wildcardOpenPort} --bind 0.0.0.0 --directory ${probePage}";
          Restart = "always";
        };
      };
      systemd.services.wildcard-probe = {
        description = "control: a wildcard listener under the loopback filter";
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          DynamicUser = true;
          IPAddressAllow = "localhost";
          IPAddressDeny = "any";
          ExecStart = "${pkgs.python3}/bin/python3 -m http.server ${toString wildcardPort} --bind 0.0.0.0 --directory ${probePage}";
          Restart = "always";
        };
      };
    };
    # A second machine on the same wire: what a LAN device would be.
    client = _: {
      networking.firewall.enable = false;
      environment.systemPackages = [ pkgs.curl ];
    };
    # The same unit behind a start that never answers: the contract must
    # cut it (the budget shortened for the test; the mechanism is the
    # module's).
    wedged = _: {
      imports = [ common ];
      systemd.services.gmbhg.serviceConfig = {
        TimeoutStartSec = lib.mkForce "20s";
        ExecStart = lib.mkForce "${pkgs.coreutils}/bin/sleep 900";
      };
    };
  };

  testScript = ''
    import json

    base = "http://127.0.0.1:${port}"
    state_dir = "${stateDir}"
    backup_dir = "${backupDir}"
    template = "${template}"
    wildcard_port = ${toString wildcardPort}
    wildcard_open_port = ${toString wildcardOpenPort}

    start_all()

    with subtest("1. the unit comes up under its sandbox, on the key the template rendered"):
        machine.wait_for_unit("gmbhg.service")
        machine.wait_for_open_port(${port})
        props = machine.succeed(
            "systemctl show -p ActiveState -p SubState -p Type -p ProtectSystem -p ProtectHome"
            " -p MemoryMax -p Result -p NRestarts -p User gmbhg.service"
        )
        for wanted in [
            "ActiveState=active",
            "SubState=running",
            "Type=exec",
            "ProtectSystem=strict",
            "ProtectHome=yes",
            "Result=success",
            "NRestarts=0",
            "User=gmbhg",
        ]:
            assert wanted in props, f"{wanted} is missing:\n" + props
        # Measured on the host after one verification (a 10.5 MB peak): 256M.
        assert "MemoryMax=268435456" in props, props
        pid = machine.succeed("systemctl show -p MainPID --value gmbhg.service").strip()
        owner = machine.succeed(f"stat -c %U /proc/{pid}").strip()
        assert owner == "gmbhg", "the process runs as " + repr(owner)
        # The key that reached the process is the fixture's, through the
        # root-owned template; the listen switches are the module's.
        expected = machine.succeed("cat /run/gmbhg-expected-key").strip()
        environ = machine.succeed(f"cat /proc/{pid}/environ | tr '\\0' '\\n'").splitlines()
        assert "JWT_SECRET=" + expected in environ, "the signing key did not reach the process"
        assert len([l for l in environ if l.startswith("JWT_SECRET=")]) == 1, environ[:3]
        for line in ["HOST=127.0.0.1", "PORT=${port}", "DB_PATH=" + state_dir + "/gmbhg.db"]:
            assert line in environ, line + " is missing from the process environment"
        assert not any(l.startswith("DEV_MODE") for l in environ), "DEV_MODE is set"
        assert machine.succeed(f"stat -c '%U %G %a' {template}").strip() == "root root 400"
        assert machine.succeed(f"stat -c '%U %G %a' {state_dir}").strip() == "gmbhg gmbhg 700"
        # Type=exec goes active only once ExecStartPost passed: the probe
        # answered before the unit was called up.

    with subtest("2. loopback only: the listener, the documents, and a LAN address that gets nothing"):
        listeners = machine.succeed("ss -ltnH")
        lines = [line for line in listeners.splitlines() if ":${port} " in line]
        assert len(lines) == 1 and "127.0.0.1:${port}" in lines[0], listeners
        # The raw answers carry what the three checks' body patterns read;
        # the patterns themselves are run through gatus's own matcher in
        # tests/test-gmbhg.nix.
        health_text = machine.succeed(f"curl -fsS {base}/health")
        health = json.loads(health_text)
        assert health["status"] == "ok" and len(health["version"]) >= 7, health
        assert '"status":"ok"' in health_text and '"version":"' in health_text, health_text[:300]
        register_text = machine.succeed(f"curl -fsS {base}/api/v1/companies")
        register = json.loads(register_text)
        assert register["companies"] == [] and "pagination" in register, register
        assert '"companies":' in register_text and '"pagination":' in register_text, register_text[:300]
        laws_text = machine.succeed(f"curl -fsS {base}/api/v1/verify/laws")
        laws = json.loads(laws_text)
        assert len(laws["laws"]) > 0 and laws["laws"][0]["section"], str(laws)[:200]
        assert '"laws":[{"section":"' in laws_text, laws_text[:200]
        page = machine.succeed(f"curl -fsS {base}/")
        assert "GmbHG Compliance" in page, page[:300]
        machine.fail(f"curl -fsS {base}/nope")
        lan = machine.succeed(
            "ip -4 -o addr show scope global | awk '{print $4}' | cut -d/ -f1"
            " | grep -v '^127\\.' | head -1"
        ).strip()
        assert lan != "", "the machine has no address outside loopback"
        # The wire reaches the machine on that address (ssh's port answers a
        # connection) and the engine's port does not: the filter's refusal.
        client.succeed(f"bash -c 'exec 3<>/dev/tcp/{lan}/22'")
        client.fail(f"bash -c 'exec 3<>/dev/tcp/{lan}/${port}'")
        machine.fail(f"bash -c 'exec 3<>/dev/tcp/{lan}/${port}'")
        client.fail(f"curl -s -o /dev/null --max-time 5 http://{lan}:${port}/health")
        # The controls: the same wire, two listeners on every interface, one
        # under gmbhg's address filter and one with none; both waited for
        # first (the machine reaches multi-user while this subtest already
        # runs). The unfiltered one answers the second machine: the wire
        # carries a wildcard port. The filtered one does not — a drop, not a
        # refusal: in a system unit the kernel's filter stops what ARRIVES
        # for a denied address, as it refuses the unit's own connects. (A
        # USER unit on the host let the LAN through the same two settings,
        # 2027-01-01: the filter of a user manager is not a system unit's.)
        # So gmbhg is off the LAN twice, by its bind address and by its
        # filter, and either alone would do.
        machine.wait_for_unit("wildcard-probe.service")
        machine.wait_for_unit("wildcard-open.service")
        machine.wait_for_open_port(wildcard_port)
        machine.wait_for_open_port(wildcard_open_port)
        machine.succeed(f"curl -fsS --max-time 5 http://127.0.0.1:{wildcard_port}/ | grep -qx wildcard-probe")
        client.succeed(f"curl -fsS --max-time 5 http://{lan}:{wildcard_open_port}/ | grep -qx wildcard-probe")
        client.fail(f"curl -s -o /dev/null --max-time 5 http://{lan}:{wildcard_port}/")
        machine.fail(f"curl -s -o /dev/null --max-time 5 http://{lan}:{wildcard_port}/")

    with subtest("3. the open door: a registration, a login, a company, a verification; the login door stays shut without a token"):
        def call(method, path, body=None, token=None):
            args = f"-sS -o /tmp/body -w '%{{http_code}}' -X {method} {base}{path}"
            if body is not None:
                machine.succeed(
                    "cat > /tmp/body-req.json <<'EOF'\n" + json.dumps(body) + "\nEOF"
                )
                args += " -H 'Content-Type: application/json' --data @/tmp/body-req.json"
            if token:
                args += f" -H 'Authorization: Bearer {token}'"
            code = machine.succeed(f"curl {args}").strip()
            return int(code), machine.succeed("cat /tmp/body")

        pw = "Aa1!" + machine.succeed("head -c 12 /dev/urandom | od -An -tx1 | tr -d ' \\n'").strip()
        code, text = call(
            "POST",
            "/api/v1/auth/register",
            {"username": "probe", "email": "probe@example.invalid", "password": pw,
             "first_name": "Probe", "last_name": "User"},
        )
        assert code in (200, 201), f"the registration answered {code}: {text[:300]}"
        code, text = call("POST", "/api/v1/auth/login", {"username": "probe", "password": pw})
        assert code == 200, f"the login answered {code}: {text[:300]}"
        token = json.loads(text)["access_token"]
        assert len(token) > 20
        code, text = call("GET", "/api/v1/auth/profile", token=token)
        assert code == 200 and '"probe"' in text, f"the profile answered {code}: {text[:200]}"
        code, text = call("GET", "/api/v1/auth/profile")
        assert code == 401, f"the profile without a token answered {code}"
        company = {
            "name": "Example Alpha GmbH", "company_type": "GmbH",
            "registration_number": "HRB 000000", "share_capital": 25000,
            "employee_count": 5, "is_publicly_traded": False, "fiscal_year_end": "2026-12-31",
        }
        code, text = call("POST", "/api/v1/companies", company)
        assert code in (200, 201), f"the company answered {code}: {text[:300]}"
        register = json.loads(machine.succeed(f"curl -fsS {base}/api/v1/companies"))
        names = [c["name"] for c in register["companies"]]
        assert names == ["Example Alpha GmbH"], names
        code, text = call(
            "POST",
            "/api/v1/verify/",
            {
                "company": {"id": "c-vm-1", "name": "Example Alpha GmbH", "type": "GmbH",
                            "registration_number": "HRB 000000", "share_capital": 25000,
                            "employee_count": 5, "fiscal_year_end": "12-31"},
                "stakeholders": [{"id": "s-vm-1", "first_name": "Probe", "last_name": "User",
                                  "type": "managing_director", "date_of_birth": "1980-01-01",
                                  "nationality": "DE", "shareholding": 100}],
            },
        )
        assert code == 200 and '"success":true' in text, f"the verification answered {code}: {text[:300]}"

    with subtest("4. the nightly copy reads the running WAL store and carries the register"):
        # WAL mode: the sidecars exist while the engine runs.
        machine.succeed(f"ls {state_dir}/gmbhg.db-wal")
        assert machine.succeed("systemctl is-active gmbhg-backup-dir.service").strip() == "active"
        machine.succeed("systemctl start gmbhg-backup.service")
        out = machine.succeed("journalctl -u gmbhg-backup.service --no-pager -o cat")
        assert "wrote " + backup_dir + "/gmbhg-db-" in out, out[-600:]
        copies = machine.succeed(f"ls {backup_dir}").split()
        assert len(copies) == 1 and copies[0].startswith("gmbhg-db-") and copies[0].endswith(".sqlite"), copies
        copy = backup_dir + "/" + copies[0]
        # The copy is complete on its own (the WAL folded in): its register
        # equals what the running engine lists.
        in_copy = int(machine.succeed(f"sqlite3 'file:{copy}?immutable=1' 'select count(*) from companies'").strip())
        live = json.loads(machine.succeed(f"curl -fsS {base}/api/v1/companies"))["pagination"]["total_items"]
        assert in_copy == live == 1, f"the copy holds {in_copy} companies, the engine lists {live}"
        assert machine.succeed(f"stat -c '%U' {backup_dir} {copy}").split() == ["gmbhg", "gmbhg"]
        machine.succeed("systemctl is-enabled gmbhg-backup.timer")
        machine.succeed("systemctl list-timers gmbhg-backup.timer --no-pager | grep -q gmbhg-backup.timer")
        # The copy ran as the engine's user and never as root.
        assert machine.succeed("systemctl show -p User --value gmbhg-backup.service").strip() == "gmbhg"

    with subtest("5. a stop is clean, and the register survives the restart"):
        machine.succeed("systemctl stop gmbhg.service")
        props = machine.succeed("systemctl show -p Result -p ExecMainStatus gmbhg.service")
        assert "Result=success" in props and "ExecMainStatus=0" in props, props
        machine.fail(f"curl -s -o /dev/null --max-time 3 {base}/health")
        machine.succeed("systemctl start gmbhg.service")
        machine.wait_for_open_port(${port})
        register = json.loads(machine.succeed(f"curl -fsS {base}/api/v1/companies"))
        assert [c["name"] for c in register["companies"]] == ["Example Alpha GmbH"], register
        # The token the first start signed with the fixture key still opens the login door.
        code, text = call("GET", "/api/v1/auth/profile", token=token)
        assert code == 200, f"the token stopped working after the restart: {code}"

    with subtest("6. a start whose endpoint never answers FAILS (the start contract)"):
        wedged.wait_until_succeeds("test $(systemctl show -p NRestarts --value gmbhg.service) -ge 1")
        journal = wedged.succeed("journalctl -u gmbhg.service --no-pager -o cat")
        assert "Failed with result 'timeout'" in journal, journal[-500:]
        for _ in range(3):
            state = wedged.succeed("systemctl show -p ActiveState -p SubState gmbhg.service")
            assert "ActiveState=active" not in state, "a wedge read active:\n" + state
        wedged.fail("curl -s -o /dev/null --max-time 3 http://127.0.0.1:${port}/health")
  '';
}
