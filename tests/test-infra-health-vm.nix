# VM test for the infra-health bridge (modules/nixos/services/infra-health.nix).
#
# The probe/handler wire format is covered by the Go suite inside the package;
# this test verifies what only the assembled SYSTEM can prove:
#   1. infra-health.service is active.
#   2. GET /, /healthz, /postgres and /redis on the bridge answer 200 with the
#      body "ok" against REAL PostgreSQL and Redis servers.
#   3. The bridge listens on loopback only (ss -ltn shows no wildcard listener
#      on its port).
#   4. A stopped Redis server turns /redis into 503 with a line naming that
#      server (its socket path) while /postgres and /healthz stay 200; the
#      route recovers once the server is back.
#   5. A stopped PostgreSQL turns /postgres into 503 while /healthz stays 200.
#
# The bridge port and every target are read from the DEPLOYED unit's ExecStart,
# never from literals here: a port or target move in the module or the port
# registry moves the test with it instead of leaving it green against a ghost.
{
  pkgs,
  inputs,
  ...
}:
let
  inherit (import ../lib/default.nix pkgs.lib) ports;

  infraHealthModule =
    (import ../modules/nixos/services/infra-health.nix { }).flake.nixosModules.infra-health;
  # Co-imports for the module's enable-gated registry entry and its
  # gatus-coverage exemption: both write options this minimal node does not
  # declare otherwise, and a mkIf-wrapped definition of an undeclared option
  # still fails eval ("option does not exist") on a module subset.
  integrationModule =
    (import ../modules/nixos/services/integration.nix { }).flake.nixosModules.integration;
  gatusCoverageAuditModule =
    (import ../modules/nixos/services/gatus-coverage-audit.nix { inherit inputs; })
    .flake.nixosModules.gatus-coverage-audit;
in
{
  name = "infra-health-vm";

  nodes.machine =
    {
      lib,
      pkgs,
      ...
    }:
    {
      imports = [
        infraHealthModule
        integrationModule
        gatusCoverageAuditModule
      ];

      services.infra-health.enable = true;

      # Real PostgreSQL on the default port. The bridge probes it with a bare
      # SSLRequest and the test checks it with unauthenticated psql, so trust
      # on loopback keeps the VM free of secrets (added rules sit above the
      # nixpkgs defaults, which stay in place for the socket).
      services.postgresql = {
        enable = true;
        authentication = ''
          host all all 127.0.0.1/32 trust
        '';
      };

      # One server per transport the module supports, so a 503 always names
      # the transport that broke. The KEYS are "tcp" and "sock" because the
      # nixpkgs module prefixes them: key sock becomes unit redis-sock with
      # group redis-sock and socket /run/redis-sock/redis.sock, exactly the
      # shape of the host's redis-paperless cache (port = 0, socket only).
      # redis-tcp is the TCP loopback counterpart, socketless.
      services.redis.servers.tcp = {
        enable = true;
        port = ports.redis;
        bind = "127.0.0.1";
        unixSocket = null;
      };
      services.redis.servers.sock.enable = true;

      environment.systemPackages = [
        pkgs.curl
        pkgs.iproute2
      ];
    };

  testScript = ''
    import datetime as dt
    import re

    start_all()

    machine.wait_for_unit("postgresql.service")
    machine.wait_for_unit("redis-tcp.service")
    machine.wait_for_unit("redis-sock.service")

    # The probe targets straight out of the deployed unit: the postgres and
    # TCP redis addresses for the sanity pings, the unix-socket target for
    # the 503-body assertion below. The bridge address comes from the
    # deployed unit too, never from a literal in this test.
    exec_start = machine.succeed("systemctl show -p ExecStart --value infra-health.service")
    listen = re.search(r"-listen ([^ ;]+)", exec_start)
    assert listen, f"no -listen flag in the unit's ExecStart: {exec_start}"
    bridge = listen.group(1)
    assert bridge.startswith("127.0.0.1:"), f"bridge not bound to loopback: {bridge}"
    postgres_match = re.search(r"-postgres ([^ ;]+)", exec_start)
    assert postgres_match, f"no -postgres target in the unit's ExecStart: {exec_start}"
    postgres_target = postgres_match.group(1)
    redis_targets = re.findall(r"-redis ([^ ;]+)", exec_start)
    socket_targets = [t for t in redis_targets if t.startswith("/")]
    tcp_targets = [t for t in redis_targets if not t.startswith("/")]
    assert len(socket_targets) == 1, f"expected one unix-socket redis target: {redis_targets}"
    assert len(tcp_targets) == 1, f"expected one TCP redis target: {redis_targets}"
    socket_target = socket_targets[0]
    tcp_target = tcp_targets[0]

    # Sanity precondition for the 503 legs below: the probe targets are real
    # servers (live PING over both redis transports, live psql over TCP), not
    # just open ports.
    with subtest("0. the probe targets are real servers"):
        tcp_port = tcp_target.split(":")[1]
        machine.succeed(f"redis-cli -h 127.0.0.1 -p {tcp_port} ping | grep -q PONG")
        machine.succeed(f"redis-cli -s {socket_target} ping | grep -q PONG")
        # psql wants the host and the port as separate flags.
        postgres_host, _, postgres_port = postgres_target.rpartition(":")
        machine.succeed(
            "runuser -u postgres -- psql -h "
            + postgres_host
            + " -p "
            + postgres_port
            + " -d postgres -tAc 'select 1'"
            + " | grep -q 1"
        )

    with subtest("1. infra-health.service is active"):
        machine.wait_for_unit("infra-health.service")
        machine.succeed("systemctl is-active --quiet infra-health.service")

    bridge_port = int(bridge.split(":")[1])
    machine.wait_for_open_port(bridge_port, "127.0.0.1", timeout=dt.timedelta(seconds=60))

    def get(path):
        # One request per check: the body and the status code travel together
        # (-w appends "\n<code>" after the body), so a target cannot flip
        # between two calls.
        out = machine.succeed("curl -s -w '\\n%{http_code}' http://" + bridge + path).rstrip("\n")
        body, _, status = out.rpartition("\n")
        return status, body.strip()

    with subtest("2. every route answers 200 ok while all targets are up"):
        for path in ["/", "/healthz", "/postgres", "/redis"]:
            status, body = get(path)
            assert status == "200", f"{path} answered {status}, want 200"
            assert body == "ok", f"{path} body is {body!r}, want ok"

    with subtest("3. the bridge listens on loopback only"):
        # -H drops the header row; Local Address:Port is the 4th column.
        listeners = [line.split()[3] for line in machine.succeed("ss -ltnH").splitlines()]
        assert f"127.0.0.1:{bridge_port}" in listeners, (
            f"no loopback listener on :{bridge_port}:\n" + "\n".join(listeners)
        )
        # Anything else on the port (0.0.0.0, *, [::]) would expose the
        # bridge beyond the host.
        wildcards = [
            a for a in listeners if a.endswith(f":{bridge_port}") and a != f"127.0.0.1:{bridge_port}"
        ]
        assert not wildcards, f":{bridge_port} has a non-loopback listener: {wildcards}"

    with subtest("4. a stopped redis server degrades /redis to 503 and recovers"):
        # The socket lives in the unit's RuntimeDirectory, so the stop takes
        # the socket file with it and the probe fails on a missing path.
        machine.succeed("systemctl stop redis-sock.service")
        status, body = get("/redis")
        assert status == "503", f"/redis answered {status} with redis-sock down, want 503"
        assert socket_target in body, (
            f"the 503 body does not name redis-sock ({socket_target}): {body!r}"
        )
        for path in ["/postgres", "/healthz"]:
            status, body = get(path)
            assert status == "200", f"{path} answered {status} with redis-sock down, want 200"
            assert body == "ok", f"{path} body is {body!r} with redis-sock down, want ok"
        machine.succeed("systemctl start redis-sock.service")
        # -f fails on 503, so this polls until /redis is green again.
        machine.wait_until_succeeds(
            "curl -sf http://" + bridge + "/redis", timeout=dt.timedelta(seconds=30)
        )
        status, body = get("/redis")
        assert status == "200", f"/redis answered {status} after redis-sock returned, want 200"
        assert body == "ok", f"/redis body is {body!r} after redis-sock returned, want ok"

    with subtest("5. a stopped postgresql degrades /postgres to 503"):
        machine.succeed("systemctl stop postgresql.service")
        status, body = get("/postgres")
        assert status == "503", f"/postgres answered {status} with postgresql down, want 503"
        assert postgres_target in body, (
            f"the 503 body does not name postgres ({postgres_target}): {body!r}"
        )
        status, body = get("/healthz")
        assert status == "200", f"/healthz answered {status} with postgresql down, want 200"
        assert body == "ok", f"/healthz body is {body!r} with postgresql down, want ok"
  '';
}
