# VM test for services.knowledge-graph (modules/nixos/services/knowledge-graph.nix):
# the static site's Caddy vHost, RUN against the real caddy module over TLS.
# The pure-eval half (registry entry, Gatus check, tile, catalog row) lives
# in tests/test-knowledge-graph.nix.
#
# The module has no daemon, so what can break at runtime is the edge only:
# whether Caddy serves the site package under knowledge.<domain>. The served
# root is a fixture with the real site's SHAPE (an index page carrying the
# title marker the Gatus check pins, a nested page, one data file); the real
# site build is the package's own concern and is cached per lock rev.
#
# Proves, on the dnsblockd-CA mint path (tests/test-caddy-mint.nix fixture):
#   1. No unit of any kind carries the service's name (nothing runs).
#   2. A LAN client gets the index with the title marker: from loopback and
#      from an address inside the LAN subnet (both sit in the Layer 2 bypass).
#   3. file_server semantics: a nested page, a directory index and a data
#      file serve; a missing path answers 404 (its status is pinned, its
#      body is not: the edge answers it with the site's index page).
#   4. An EXTERNAL client never reaches the root directly: with the auth
#      gateway up it is sent to sign in (302), with the gateway down it gets
#      an error status, never protected content.
#   5. The LAN bypass never depended on the gateway: LAN stays 200 while the
#      gateway is down.
#   6. The split-horizon mirror serves the same root under the cloud zone
#      (one dual-SAN leaf).
{
  pkgs,
  inputs,
}:
let
  lib = inputs.nixpkgs.lib;
  shared = import ./shared.nix lib;
  mod = shared.mod inputs;
  inherit (shared)
    portStubs
    siblingEnableStubs
    ;

  titleMarker = "<title>Knowledge Graph</title>";
  testDomain = "cloud.test";

  # Throwaway CA standing in for the sops'd dnsblockd CA (caddy-mint
  # fixture); installed over the mock-sops placeholders before the mint runs.
  caFixture = pkgs.runCommand "dnsblockd-test-ca" { nativeBuildInputs = [ pkgs.openssl ]; } ''
    ${pkgs.openssl.bin}/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 30 \
      -keyout ca.key -out ca.crt -subj "/CN=Test dnsblockd CA"
    mkdir -p $out
    ${pkgs.coreutils}/bin/install -m 0444 ca.crt $out/dnsblockd_ca_cert
    ${pkgs.coreutils}/bin/install -m 0400 ca.key $out/dnsblockd_ca_key
  '';

  # The served root: the shape of the real store path, with content no
  # other file in the VM shares.
  siteFixture = pkgs.runCommand "knowledge-graph-site-fixture" { } ''
    mkdir -p $out/people
    printf '%s\n' '<!DOCTYPE html>' \
      '<html><head>${titleMarker}</head><body>fixture-index-page</body></html>' > $out/index.html
    printf '%s\n' '<!DOCTYPE html>' \
      '<html><head><title>Person</title></head><body>fixture-person-page</body></html>' > $out/people/index.html
    printf '%s' '{"fixture":"graph"}' > $out/graph.json
  '';

  # The Layer 2 gateway stand-in (tests/test-caddy-auth.nix shape): 401 on
  # the subrequest every protected vHost makes for an external client.
  gatePort = 4180;
  mockOauth2Proxy = pkgs.writeShellApplication {
    name = "mock-oauth2-proxy";
    runtimeInputs = [ pkgs.python3 ];
    text = ''
      python3 -c '
      import http.server
      class H(http.server.BaseHTTPRequestHandler):
          def do_GET(self):
              if self.path == "/oauth2/auth":
                  self.send_response(401)
              else:
                  self.send_response(404)
              self.end_headers()
          def log_message(self, *_):
              pass
      http.server.HTTPServer(("127.0.0.1", ${toString gatePort}), H).serve_forever()
      '
    '';
  };

  # Minimal stubs for options the real caddy module reads unconditionally
  # from siblings outside this test's import set (caddy-mint set), plus the
  # split-horizon option; setting it enables the mint mode.
  stubs = lib.recursiveUpdate shared.baseStubs {
    networking.local.cloudDomain = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
    };
  };
in
{
  name = "knowledge-graph";

  nodes.machine =
    { lib, pkgs, ... }:
    {
      imports = [
        (mod "caddy.nix" "caddy")
        (mod "pocket-id.nix" "pocket-id")
        (mod "integration.nix" "integration")
        # co-import (the miniflux lesson): the module declares a
        # services.catalog row whose options?-guard does not survive
        # cfg.enable, so the catalog namespace must be declared.
        (mod "catalog.nix" "catalog")
        (mod "knowledge-graph.nix" "knowledge-graph")
        { options = lib.recursiveUpdate (lib.recursiveUpdate stubs portStubs) siblingEnableStubs; }
        ./mock-sops.nix
      ];

      networking.domain = "home.lan";
      networking.local.cloudDomain = testDomain;
      services.caddy.enable = true;
      services.oauth2-proxy-config.port = gatePort;

      services.knowledge-graph = {
        enable = true;
        package = siteFixture;
      };

      # caddy.nix asserts that every hand-written vHost owns a registry
      # entry (caddy-mint set: layer "none", tile opt-out, no checks).
      services.integration = {
        pocket-id = {
          subdomain = "auth";
          vHost.layer = "none";
          noDashboardTile = true;
          monitored = false;
        };
        openseo = {
          subdomain = "seo";
          vHost.layer = "none";
          noDashboardTile = true;
          monitored = false;
        };
        taskchampion-sync-server = {
          subdomain = "tasks";
          vHost.layer = "none";
          noDashboardTile = true;
          monitored = false;
        };
        dns-blocker = {
          subdomain = "dnsblock";
          vHost.layer = "none";
          noDashboardTile = true;
          monitored = false;
        };
      };

      environment.systemPackages = [ pkgs.iproute2 ];

      # Paths the caddy module evaluates (mint CA + static-cert fallback);
      # mock-sops materializes empty files there.
      sops.secrets.dnsblockd_server_cert = { };
      sops.secrets.dnsblockd_server_key = { };
      sops.secrets.dnsblockd_ca_cert = { };
      sops.secrets.dnsblockd_ca_key = { };

      systemd.services.mint-test-ca-fixture = {
        description = "VM test: install the test CA over the mock-sops placeholders";
        wantedBy = [ "multi-user.target" ];
        before = [ "dnsblockd-cert-mint.service" ];
        after = [ "systemd-tmpfiles-setup.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          ${pkgs.coreutils}/bin/install -m 0444 ${caFixture}/dnsblockd_ca_cert /run/secrets/dnsblockd_ca_cert
          ${pkgs.coreutils}/bin/install -m 0400 ${caFixture}/dnsblockd_ca_key /run/secrets/dnsblockd_ca_key
        '';
      };

      systemd.services.mock-oauth2-proxy = {
        description = "VM test: oauth2-proxy stand-in for the Layer 2 gateway";
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          ExecStart = lib.getExe mockOauth2Proxy;
          Restart = "always";
        };
      };
    };

  testScript = ''
    machine.start()
    machine.wait_for_unit("mint-test-ca-fixture.service")
    machine.wait_for_unit("mock-oauth2-proxy.service")
    # The fail-closed chain: caddy reaches active only once the mint
    # produced the leaf.
    machine.wait_for_unit("caddy.service")

    marker = "${titleMarker}"

    # One request as one client. Name resolution is pinned to loopback (the
    # VM has no DNS), trust is the dnsblockd CA fixture alone, and `source`
    # is the address the request comes from (which side of the bypass).
    def fetch(host, path="/", source=None):
        bind = " --interface " + source if source else ""
        code = machine.succeed(
            "curl --max-time 20 --cacert /run/secrets/dnsblockd_ca_cert"
            + " --resolve " + host + ":443:127.0.0.1" + bind
            + " -s -D /tmp/kg-headers -o /tmp/kg-body"
            + " -w '%{http_code}' https://" + host + path
        ).strip()
        _, body = machine.execute("cat /tmp/kg-body")
        _, headers = machine.execute("cat /tmp/kg-headers")
        return code, body, headers

    # 1. Nothing runs for the service ------------------------------------
    # list-unit-files exits 1 when nothing matches, which is the wanted state.
    units = machine.succeed("systemctl list-units --all --no-legend 'knowledge-graph*' | wc -l").strip()
    assert units == "0", "a static site must have no unit, found: " + units
    unit_files = machine.succeed("(systemctl list-unit-files --no-legend 'knowledge-graph*' || true) | wc -l").strip()
    assert unit_files == "0", "a static site must install no unit file, found: " + unit_files

    # 2. LAN clients -------------------------------------------------------
    code, body, _ = fetch("knowledge.home.lan")
    assert code == "200", "LAN (loopback) request for the index answered " + code
    assert marker in body, "the index page lacks the title marker: " + body[:200]
    machine.succeed("ip addr add 192.168.1.77/32 dev lo")
    code, body, _ = fetch("knowledge.home.lan", source="192.168.1.77")
    assert code == "200", "LAN-subnet request for the index answered " + code
    assert marker in body, "LAN-subnet index page lacks the title marker: " + body[:200]

    # 3. file_server semantics --------------------------------------------
    code, body, _ = fetch("knowledge.home.lan", "/people/index.html")
    assert code == "200" and "fixture-person-page" in body, "nested page: " + code + " " + body[:120]
    code, body, _ = fetch("knowledge.home.lan", "/people/")
    assert code == "200" and "fixture-person-page" in body, "directory index: " + code + " " + body[:120]
    code, body, _ = fetch("knowledge.home.lan", "/graph.json")
    assert code == "200" and '"fixture":"graph"' in body, "data file: " + code + " " + body[:120]
    code, body, _ = fetch("knowledge.home.lan", "/missing.html")
    assert code == "404", "a missing path must answer 404, got " + code
    # The status is the contract; the body is not pinned: today the edge
    # answers unknown paths with the site's index page under the 404
    # status (also live for catalog.home.lan), and that is not this
    # module's doing.

    # 4. External client: the gateway decides, never the file_server ------
    machine.succeed("ip addr add 203.0.113.10/32 dev lo")
    code, body, headers = fetch("knowledge.home.lan", source="203.0.113.10")
    assert code == "302", "external + gateway up must answer the sign-in redirect, got " + code
    location = [line for line in headers.splitlines() if line.lower().startswith("location:")]
    assert location, "the redirect carries no Location header: " + headers
    assert "https://auth.home.lan/oauth2/sign_in" in location[0], "redirect target: " + location[0]
    assert marker not in body, "GATEWAY UP: the external answer carries the protected page"
    machine.succeed("systemctl stop mock-oauth2-proxy.service")
    code, body, _ = fetch("knowledge.home.lan", source="203.0.113.10")
    assert code[0] == "5", "external + gateway down must answer an error status, got " + code
    assert marker not in body, "DEAD GATEWAY SERVED THE PROTECTED PAGE (code " + code + ")"

    # 5. The LAN bypass never needed the gateway --------------------------
    code, body, _ = fetch("knowledge.home.lan")
    assert code == "200", "LAN request with the gateway down answered " + code
    assert marker in body, "LAN index page with the gateway down lacks the title marker"

    # 6. Split-horizon mirror ---------------------------------------------
    code, body, _ = fetch("knowledge.${testDomain}")
    assert code == "200", "the cloud-zone mirror answered " + code
    assert marker in body, "the cloud-zone mirror lacks the title marker"
  '';
}
