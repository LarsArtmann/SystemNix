# VM test for services.stargazer-log (modules/nixos/services/stargazer-log.nix).
#
# The resolved shape is tests/test-stargazer-log.nix. This test runs the real
# unit under its real sandbox, with a stand-in for the token file, and proves:
#   1. It comes up as a notify unit: READY=1 reached systemd (the unit is
#      active, not activating), the watchdog is armed and pinged, a dynamic
#      user under a read-only system.
#   2. It answers on loopback only: the liveness documents, the health page,
#      the version, and a 404 for a page that does not exist.
#   3. The credential path under the sandbox: a PLACEHOLDER file exports no
#      token and the journal says so; the census answers 503 while the sweep
#      fails (the test holds no real token), never a 200.
#   4. A real-shaped token (derived at run time) reaches the process as
#      GITHUB_TOKEN after a restart.
#   5. It stops cleanly (STOPPING=1, exit 0).
# The census behind an accepted token is proven on the host only (the GitHub
# API has no stand-in: the base URL is fixed in the binary).
{
  pkgs,
  inputs,
  ...
}:
let
  lib = inputs.nixpkgs.lib;
  module =
    (import ../modules/nixos/services/stargazer-log.nix { inherit inputs; })
    .flake.nixosModules.stargazer-log;
  # The layer declares its catalog entry unconditionally: a host that
  # imports it co-imports the catalog, as every real host does.
  catalogModule = (import ../modules/nixos/services/catalog.nix { }).flake.nixosModules.catalog;
  port = toString (import ../lib/default.nix lib).ports.stargazer-log;
  tokenFile = "/etc/stargazer-log-test/github_token";
in
{
  name = "stargazer-log-vm";

  nodes.machine =
    { ... }:
    {
      imports = [
        module
        catalogModule
        (import ../platforms/nixos/system/primary-user.nix)
      ];
      services.stargazer-log.enable = true;
      # The stand-in of the sops secret: what it holds until the owner sets
      # the token. /etc is writable in the test, for the second leg.
      services.stargazer-log.tokenFile = tokenFile;
      environment.etc."stargazer-log-test/github_token".source = pkgs.writeText "github_token" ''
        PLACEHOLDER
      '';
    };

  testScript = ''
    base = "http://127.0.0.1:${port}"
    token_file = "${tokenFile}"

    start_all()

    with subtest("1. the unit comes up as a notify unit under its sandbox"):
        machine.wait_for_unit("stargazer-log.service")
        machine.wait_for_open_port(${port})
        props = machine.succeed(
            "systemctl show -p ActiveState -p SubState -p Type -p DynamicUser -p ProtectSystem"
            " -p ProtectHome -p MemoryMax -p Result -p NRestarts stargazer-log.service"
        )
        for wanted in ["ActiveState=active", "SubState=running", "Type=notify", "DynamicUser=yes", "ProtectSystem=strict", "ProtectHome=yes", "Result=success", "NRestarts=0"]:
            assert wanted in props, f"{wanted} is missing:\n" + props
        cap = [line for line in props.splitlines() if line.startswith("MemoryMax=")][0]
        assert not cap.endswith("infinity"), "the unit has no memory cap:\n" + props
        # READY=1 made it active (a notify unit without the notice ends
        # activating/failed); WATCHDOG=1 stamps the watchdog.
        machine.succeed("systemctl show -p WatchdogTimestampMonotonic --value stargazer-log.service | grep -qx '[1-9][0-9]*'")
        machine.succeed("systemctl show -p WatchdogUSec --value stargazer-log.service | grep -qx 30s")
        # A dynamic user, never root.
        pid = machine.succeed("systemctl show -p MainPID --value stargazer-log.service").strip()
        owner = machine.succeed(f"stat -c %U /proc/{pid}").strip()
        assert owner != "root" and owner != "", "the process runs as " + repr(owner)

    with subtest("2. loopback only: the documents, the health page, a 404"):
        listeners = machine.succeed("ss -ltnH")
        lines = [line for line in listeners.splitlines() if ":${port} " in line]
        assert len(lines) == 1 and "127.0.0.1:${port}" in lines[0], listeners
        for path in ["/healthz", "/readyz", "/startupz"]:
            doc = machine.succeed(f"curl -fsS {base}{path}")
            assert '"status":"pass"' in doc, path + " does not answer the pass document:\n" + doc
        version = machine.succeed(f"curl -fsS {base}/version")
        assert version.startswith('{"version":"'), version
        health = machine.succeed(f"curl -fsS {base}/health")
        assert "<title>Health Dashboard</title>" in health, health[:400]
        status = machine.succeed(f"curl -fsS {base}/api/status")
        assert '"status":"ok"' in status, status
        machine.fail(f"curl -fsS {base}/nope")

    with subtest("3. a placeholder token exports nothing, and the census is a 503 while the sweep fails"):
        # The process' environment carries no token, and the launcher said
        # why in the journal (the message of a placeholder credential).
        environ = machine.succeed(f"tr '\\0' '\\n' </proc/{pid}/environ")
        assert "GITHUB_TOKEN=" not in environ, "a placeholder token was exported:\n" + environ
        journal = machine.succeed("journalctl -u stargazer-log.service --no-pager")
        assert "holds no GitHub token" in journal, journal[-3000:]
        code = machine.succeed(f"curl -s -o /dev/null -w '%{{http_code}}' --max-time 150 {base}/api/stars").strip()
        assert code == "503", "the census answers " + code + " for a failed sweep (want 503)"

    with subtest("4. a real-shaped token reaches the process after a restart"):
        # Derived in the machine, never written into the tree.
        token = machine.succeed("printf 'ghp_%s\\n' \"$(head -c 12 /dev/urandom | od -An -tx1 | tr -d ' \\n')\"").strip()
        # /etc/<file> is a link into the store: replace it by a plain file.
        machine.succeed(f"rm -f {token_file} && printf '%s\\n' '{token}' >{token_file}")
        # The journal's cursor before the restart (the last token of the
        # line "-- cursor: s=…"): what follows it is the new run's journal.
        cursor = machine.succeed("journalctl -u stargazer-log.service -n 1 --show-cursor").strip().rsplit("\n", 1)[1].rsplit(" ", 1)[1]
        machine.succeed("systemctl restart stargazer-log.service")
        machine.wait_for_unit("stargazer-log.service")
        machine.wait_for_open_port(${port})
        pid = machine.succeed("systemctl show -p MainPID --value stargazer-log.service").strip()
        environ = machine.succeed(f"tr '\\0' '\\n' </proc/{pid}/environ")
        assert f"GITHUB_TOKEN={token}" in environ, "the token did not reach the process:\n" + environ
        journal = machine.succeed(
            "journalctl -u stargazer-log.service --no-pager --after-cursor='" + cursor + "'"
        )
        assert "holds no GitHub token" not in journal, journal[-3000:]

    with subtest("5. it stops cleanly"):
        machine.succeed("systemctl stop stargazer-log.service")
        props = machine.succeed("systemctl show -p Result -p ExecMainStatus stargazer-log.service")
        for wanted in ["Result=success", "ExecMainStatus=0"]:
            assert wanted in props, f"{wanted} is missing:\n" + props
        machine.fail(f"curl -fsS --max-time 5 {base}/healthz")
  '';
}
