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
#      file serve; a missing path answers 404 with the branded not-found
#      page, never the site's own index (the edge's error routes belong to
#      the whole listener, so the catch-alls' handler answers this site and
#      must carry its own root).
#   4. An EXTERNAL client never reaches the root directly: with the auth
#      gateway up it is sent to sign in (302), with the gateway down it gets
#      an error status, never protected content.
#   5. The LAN bypass never depended on the gateway: LAN stays 200 while the
#      gateway is down.
#   6. The split-horizon mirror serves the same root under the cloud zone
#      (one dual-SAN leaf).
#   7. The same page answers a missing path everywhere the listener's error
#      route runs: on both catch-alls themselves and on the cloud mirror.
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
  # The heading of the not-found page caddy.nix renders (notFoundRoot): the
  # branded page is a caddy module concern, so the marker is shared by every
  # site this test asks for a missing path.
  notFoundMarker = "No service at this address";

  # Every error route of the REAL render (the Caddyfile of evo-x2) carries
  # the edge's security headers, and the frame policy of its site follows it
  # there (eval level; the VM below asserts the same on the wire for the
  # knowledge site, the catch-alls and the gateway-down 502). A handle_errors
  # route runs outside the site's directive chain, so until 2026-12-23 its
  # answers carried `server: Caddy` and none of the five headers.
  errorRouteProblems =
    let
      # The text of every site before the formatter sees it (the built
      # Caddyfile is a derivation an evaluation must not read).
      edge = inputs.self.nixosConfigurations.evo-x2.config.services.caddy;
      caddyfile = lib.concatStringsSep "\n" (
        lib.mapAttrsToList (name: v: name + " {\n" + (v.extraConfig or "") + "\n}") edge.virtualHosts
      );
      # One pass over the lines: the brace-balanced blocks that open with
      # handle_errors (each now holds a nested header block).
      step =
        state: line:
        let
          inherit (state) depth block acc;
          chars = lib.stringToCharacters line;
          opens = lib.length (lib.filter (c: c == "{") chars);
          closes = lib.length (lib.filter (c: c == "}") chars);
          depth' = depth + opens - closes;
        in
        if builtins.match "[ 	]*handle_errors[^
]*\\{" line != null then
          {
            depth = depth';
            block = [ line ];
            acc = acc;
          }
        else if block != [ ] then
          if depth' == 0 then
            {
              depth = 0;
              block = [ ];
              acc = acc ++ [ (lib.concatStringsSep "\n" (block ++ [ line ])) ];
            }
          else
            {
              depth = depth';
              block = block ++ [ line ];
              acc = acc;
            }
        else
          {
            depth = depth';
            block = [ ];
            acc = acc;
          };
      blocks =
        (lib.foldl' step {
          depth = 0;
          block = [ ];
          acc = [ ];
        } (lib.splitString "\n" caddyfile)).acc;
      five = [
        "Strict-Transport-Security"
        "X-Content-Type-Options"
        "Referrer-Policy"
        "Permissions-Policy"
        "-Server"
      ];
      framed = lib.filter (b: lib.hasInfix "frame-ancestors" b) blocks;
      plain = lib.filter (b: !lib.hasInfix "frame-ancestors" b) blocks;
    in
    lib.optional (blocks == [ ]) "no handle_errors block in the Caddyfile of evo-x2"
    ++ lib.optional (
      framed == [ ]
    ) "no error route of a framed site (the render lost its frameAncestors site)"
    ++ lib.concatMap (
      b:
      lib.optional (
        !lib.all (h: lib.hasInfix h b) five
      ) "an error route lacks one of the five security headers:\n${b}"
    ) blocks
    ++ lib.concatMap (
      b:
      lib.optional (lib.hasInfix "X-Frame-Options" b) "the error route of a framed site puts X-Frame-Options back:\n${b}"
    ) framed
    ++ lib.concatMap (
      b:
      lib.optional (
        !lib.hasInfix ''X-Frame-Options "SAMEORIGIN"'' b
      ) "an unframed error route lacks X-Frame-Options SAMEORIGIN:\n${b}"
    ) plain;
  errorRoutesPin =
    if errorRouteProblems == [ ] then
      ""
    else
      throw "caddy error routes (evo-x2 render):\n${lib.concatStringsSep "\n---\n" errorRouteProblems}";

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
    ${errorRoutesPin}
    machine.start()
    machine.wait_for_unit("mint-test-ca-fixture.service")
    machine.wait_for_unit("mock-oauth2-proxy.service")
    # The fail-closed chain: caddy reaches active only once the mint
    # produced the leaf.
    machine.wait_for_unit("caddy.service")

    marker = "${titleMarker}"
    not_found_marker = "${notFoundMarker}"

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

    # The security headers of the edge on an error page. An error route runs
    # outside the site's directive chain and carries its own header block
    # (errorRouteHeaders in caddy.nix): until 2026-12-23 every error answer
    # carried `server: Caddy` and none of the five (measured in this VM on
    # 2026-12-20 and on the live edge on generation 1084).
    def assert_error_headers(label, headers):
        lines = {}
        for line in headers.splitlines():
            name, sep, value = line.partition(":")
            if sep:
                lines[name.strip().lower()] = value.strip()
        for name in (
            "strict-transport-security",
            "x-content-type-options",
            "x-frame-options",
            "referrer-policy",
            "permissions-policy",
        ):
            assert name in lines, label + ": the error page lacks the header " + name + ":\n" + headers
        assert lines["strict-transport-security"].startswith("max-age="), label + ": HSTS: " + headers
        assert lines["x-content-type-options"] == "nosniff", label + ": nosniff: " + headers
        assert lines["x-frame-options"] == "SAMEORIGIN", label + ": frame policy: " + headers
        assert lines["referrer-policy"] == "strict-origin-when-cross-origin", label + ": referrer policy: " + headers
        assert "server" not in lines, label + ": the error page still names the server:\n" + headers
        print(label + " response headers:\n" + headers)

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
    code, body, headers = fetch("knowledge.home.lan", "/missing.html")
    assert code == "404", "a missing path must answer 404, got " + code
    # The branded not-found page, never the site's own index. handle_errors
    # routes belong to the whole listener: a site that serves files without a
    # handler of its own is answered by the catch-alls' handler, which read
    # THIS site's root until 2026-12-20 (the index page under the 404).
    assert not_found_marker in body, "a missing path lacks the branded not-found page: " + body[:200]
    assert marker not in body, "a missing path answered the site's own index page under the 404"
    assert "fixture-index-page" not in body, "a missing path answered the site's own index page under the 404"
    assert_error_headers("knowledge.home.lan 404", headers)

    # 4. External client: the gateway decides, never the file_server ------
    machine.succeed("ip addr add 203.0.113.10/32 dev lo")
    code, body, headers = fetch("knowledge.home.lan", source="203.0.113.10")
    assert code == "302", "external + gateway up must answer the sign-in redirect, got " + code
    location = [line for line in headers.splitlines() if line.lower().startswith("location:")]
    assert location, "the redirect carries no Location header: " + headers
    assert "https://auth.home.lan/oauth2/sign_in" in location[0], "redirect target: " + location[0]
    assert marker not in body, "GATEWAY UP: the external answer carries the protected page"
    machine.succeed("systemctl stop mock-oauth2-proxy.service")
    code, body, headers = fetch("knowledge.home.lan", source="203.0.113.10")
    assert code[0] == "5", "external + gateway down must answer an error status, got " + code
    assert marker not in body, "DEAD GATEWAY SERVED THE PROTECTED PAGE (code " + code + ")"
    assert_error_headers("knowledge.home.lan gateway-down " + code, headers)

    # 5. The LAN bypass never needed the gateway --------------------------
    code, body, _ = fetch("knowledge.home.lan")
    assert code == "200", "LAN request with the gateway down answered " + code
    assert marker in body, "LAN index page with the gateway down lacks the title marker"

    # 6. Split-horizon mirror ---------------------------------------------
    code, body, _ = fetch("knowledge.${testDomain}")
    assert code == "200", "the cloud-zone mirror answered " + code
    assert marker in body, "the cloud-zone mirror lacks the title marker"

    # 7. One error route for the whole listener ----------------------------
    # Both catch-alls carry the 404 handler and the cloud mirror has none of
    # its own: all three answer the same page. An unknown host is the
    # catch-all's own request, so the root inside the handler must not have
    # changed its answer.
    for host in ("no-such-site.home.lan", "knowledge.${testDomain}", "no-such-site.${testDomain}"):
        code, body, headers = fetch(host, "/missing.html")
        assert code == "404", host + " /missing.html answered " + code
        assert not_found_marker in body, host + " /missing.html lacks the branded not-found page: " + body[:200]
        assert marker not in body, host + " /missing.html answered the knowledge index under the 404"
        assert_error_headers(host + " 404", headers)
  '';
}
