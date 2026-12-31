# Regression test for the services.integration registry fan-out (pure eval,
# test-sops-key-audit pattern — no VM needed: every fan-out surface is an
# eval-time product; the papdashboard services.json is a real derivation we
# grep).
#
# Proves, against the REAL consumer modules (caddy/gatus-config/papdashboard/
# system-health/backup-coordination/signoz-coverage/otel-endpoint-audit/
# pocket-id):
#   1. A registry entry fans out to every surface with the right shapes.
#   2. The DNS-consistency assertion fires on an unregistered subdomain.
#   3. The unit override is honored everywhere units are keyed (monitored,
#      signoz-coverage.expected, otel-endpoint-audit.expectations).
#   4. The rendered homepage services.yaml actually contains the tile.
#   5. Alerting semantics: explicit description passes through, "" is silent,
#      null auto-generates one.
#   6. vHost.lanOnly: a plain vHost refuses clients outside loopback and
#      the LAN ahead of its proxy; the default plain render carries no guard;
#      the flag on a protected entry fails eval.
#   7. knownRed (2026-12-28): the name carries the reason, the endpoint
#      carries the gatus tag "known-red", nothing pages; a known-red check
#      with an alert text fails eval.
#   8. vHost.rootRedirect (2026-12-31): the root answers a 302 to the
#      target ahead of the layer's handles, an entry without the option
#      renders no redirect, a door check's absolute URL and client timeout
#      ride verbatim; an off-origin target, a static root and layer "none"
#      each fail eval naming the entry.
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;
  shared = import ./shared.nix lib;
  mod = shared.mod inputs;
  inherit (shared)
    portStubs
    siblingEnableStubs
    ;

  # Minimal stubs for options the real consumer modules read unconditionally
  # from siblings that are NOT part of this test's import set (test-paperless
  # precedent — cheaper than importing the full sibling closure). The sibling
  # `.enable` stubs these modules read unguarded (browser-history, monitor365,
  # monitor365-server, discordsync, overview, file-and-image-renamer, …) come
  # from shared.siblingEnableStubs below.
  stubs = shared.baseStubs;

  baseModules = [
    inputs.sops-nix.nixosModules.sops
    (mod "caddy.nix" "caddy")
    (mod "gatus-config.nix" "gatus-config")
    (mod "papdashboard.nix" "papdashboard")
    (mod "system-health.nix" "system-health")
    (mod "backup-coordination.nix" "backup-coordination")
    (mod "signoz-coverage.nix" "signoz-coverage")
    (mod "otel-endpoint-audit.nix" "otel-endpoint-audit")
    (mod "pocket-id.nix" "pocket-id")
    (mod "integration.nix" "integration")
    { options = lib.recursiveUpdate (lib.recursiveUpdate stubs portStubs) siblingEnableStubs; }
    {
      networking.domain = "home.lan";
      services.caddy.enable = true;
      services.gatus-config.enable = true;
      # papdashboard stays DISABLED in the positive case: its module is loaded
      # (so the extraTiles option + fan-out exist and are assertable) but its
      # registry entry is mkIf-gated, keeping the Gatus count assertions pure.
      services.system-health.enable = true;
      services.backup-coordination.enable = true;
      services.signoz-coverage.enable = true;
      services.otel-endpoint-audit.enable = true;
      # Options the enabled consumer modules force (caddy TLS cert paths,
      # gatus env template) — content is irrelevant in an eval-only test.
      sops.secrets.dnsblockd_server_cert.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.secrets.dnsblockd_server_key.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.templates."gatus-env".content = "";
    }
  ];

  evalConfig =
    extra:
    (inputs.nixpkgs.lib.nixosSystem {
      inherit system;
      modules = baseModules ++ [ { system.stateVersion = "26.11"; } ] ++ extra;
    }).config;

  # Positive case: one entry exercising every seam, with a unit override and
  # a second plain-layer entry (forward-auth must NOT appear there).
  positive =
    let
      c = evalConfig [
        {
          systemd.services.demo-server.description = "demo upstream unit";
          services.integration.demo = {
            subdomain = "graph"; # in dns-local.nix, no caddy collision here
            port = 8099;
            vHost.layer = "protected";
            # The root redirect (2026-12-31): the paperless-facts shape.
            vHost.rootRedirect = "/api/census?format=text";
            unit = "demo-server";
            checks = [
              {
                name = "Demo Health";
                group = "Media";
                path = "/health";
                alert = "demo check failed";
              }
              {
                name = "Demo TCP";
                url = "tcp://127.0.0.1:8099";
                conditions = [ "[CONNECTED] == true" ];
                alert = "";
              }
              { name = "Demo Auto Alert"; }
              {
                # The door check (2026-12-31): an absolute URL through the
                # vHost, status and body, a client timeout and no
                # response-time bound — the shape of the check that opens
                # the page a person uses. The URL must ride verbatim: the
                # loopback form would skip the edge it exists for.
                name = "Demo Door";
                group = "Media";
                url = "https://graph.home.lan/";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*Documents:*)"
                ];
                client = {
                  timeout = "30s";
                };
                alert = "demo door closed";
              }
              {
                # A red on purpose (2026-12-28): the reason rides the name.
                name = "Demo Mirror";
                path = "/api/health/backup";
                knownRed = "no sync engine until the plan decision";
              }
            ];
            homepage = {
              name = "Demo";
              group = "Media";
              description = "Demo service";
              icon = "miniflux.png";
            };
            backup = {
              directory = "/mnt/pool/backups/demo";
              filePattern = "demo-*.tar";
            };
            monitored = true;
            otel = {
              serviceName = "demo";
              shape = "http-host-port";
            };
          };
          services.integration.demo-plain = {
            subdomain = "timers";
            port = 8098;
            vHost.layer = "plain";
            # Minimal tile (icon only): exercises the tile-coverage
            # assertion's contract that name/group/href all derive — a
            # subdomain'd entry MUST carry a tile, and the minimal form is
            # one line (integration.nix dashboardTile defaults).
            homepage = {
              icon = "miniflux.png";
            };
            # The native OIDC client sits on the plain entry: since 2026-12-10
            # the registry refuses an oidc block behind a protected vHost.
            oidc = {
              name = "Demo";
              clientId = "demo";
              callbackURLs = [ "https://timers.home.lan/cb" ];
            };
          };
          # A LAN-only plain entry: forward-auth must not appear here either,
          # and the refusal must run before the proxy.
          services.integration.demo-lan = {
            subdomain = "health";
            port = 8097;
            vHost.layer = "plain";
            vHost.lanOnly = true;
            homepage.icon = "miniflux.png";
          };
        }
      ];
      protectedCfg = c.services.caddy.virtualHosts."graph.home.lan".extraConfig;
      plainCfg = c.services.caddy.virtualHosts."timers.home.lan".extraConfig;
      lanCfg = c.services.caddy.virtualHosts."health.home.lan".extraConfig;
      # The rendered vHost with every run of whitespace folded to one space,
      # so a check reads the directive order and not the indentation.
      protectedTokens = lib.concatStringsSep " " (
        builtins.filter (t: t != "") (
          lib.splitString " " (lib.replaceStrings [ "\n" "\t" ] [ " " " " ] protectedCfg)
        )
      );
      lanTokens = lib.concatStringsSep " " (
        builtins.filter (t: t != "") (
          lib.splitString " " (lib.replaceStrings [ "\n" "\t" ] [ " " " " ] lanCfg)
        )
      );
      tile = lib.findFirst (t: t.name == "Demo") null c.services.papdashboard.extraTiles;
      plainTile = lib.findFirst (t: t.name == "timers") null c.services.papdashboard.extraTiles;
      demoCheck = n: lib.findFirst (e: e.name == n) null c.services.gatus-config.extraEndpoints;
      healthCheck = demoCheck "Demo Health";
      tcpCheck = demoCheck "Demo TCP";
      autoCheck = demoCheck "Demo Auto Alert";
      knownRedCheck = demoCheck "Demo Mirror (KNOWN-RED: no sync engine until the plan decision)";
      doorCheck = demoCheck "Demo Door";
    in
    {
      # Debug aid for the failure branch (empty on green runs).
      failingAssertionMessages = map (a: a.message) (builtins.filter (a: !a.assertion) c.assertions);
      caddy-protected-has-forward-auth = lib.hasInfix "forward_auth" protectedCfg;
      caddy-protected-proxies-port = lib.hasInfix "reverse_proxy localhost:8099" protectedCfg;
      caddy-plain-no-forward-auth = !lib.hasInfix "forward_auth" plainCfg;
      caddy-plain-proxies-port = lib.hasInfix "reverse_proxy localhost:8098" plainCfg;
      # The default plain render carries no LAN guard: the flag is opt-in.
      caddy-plain-no-lan-guard = !lib.hasInfix "@outside" plainCfg;
      caddy-lan-only-no-forward-auth = !lib.hasInfix "forward_auth" lanCfg;
      # One check for the three things the guard must get right: the matcher,
      # the refusal, and their place ahead of the proxy's own handle.
      caddy-lan-only-guard-then-proxy = lib.hasInfix "@outside not remote_ip 127.0.0.1/8 192.168.1.0/24 handle @outside { respond 403 } handle { reverse_proxy localhost:8097 {" lanTokens;
      # vHost.rootRedirect: the redirect is rendered once, with its matcher
      # in block form, ahead of everything the layer renders (on "protected"
      # the forward-auth handle comes first); entries without the option
      # render none.
      caddy-root-redirect-rendered = lib.hasInfix ''@rootRedirect { method GET path / } redir @rootRedirect "/api/census?format=text" 302'' protectedTokens;
      caddy-root-redirect-ahead-of-auth =
        let
          parts = lib.splitString ''redir @rootRedirect "/api/census?format=text" 302'' protectedCfg;
        in
        builtins.length parts == 2
        && !lib.hasInfix "forward_auth" (builtins.head parts)
        && lib.hasInfix "forward_auth" (builtins.elemAt parts 1);
      caddy-plain-no-root-redirect = !lib.hasInfix "rootRedirect" plainCfg;
      caddy-lan-no-root-redirect = !lib.hasInfix "rootRedirect" lanCfg;
      # The door check rides as written: an absolute URL is not resolved
      # against the loopback port, and the client timeout survives the
      # fan-out (without it a slow census fails on the 10 s default).
      gatus-door-url-verbatim = doorCheck != null && doorCheck.url == "https://graph.home.lan/";
      gatus-door-conditions =
        doorCheck != null
        &&
          doorCheck.conditions == [
            "[STATUS] == 200"
            "[BODY] == pat(*Documents:*)"
          ];
      gatus-door-client-timeout =
        doorCheck != null
        &&
          (doorCheck.client or null) == {
            timeout = "30s";
          };
      gatus-door-alert =
        doorCheck != null && (lib.head doorCheck.alerts).description == "demo door closed";
      # Pin the demo entry's checks by NAME, not by total count: the
      # registry legitimately grows (parallel fan-out entries add their own
      # endpoints), so exact-count assertions go stale on every registry
      # addition.
      gatus-demo-checks-present =
        let
          names = map (e: e.name) c.services.gatus-config.extraEndpoints;
        in
        lib.all (n: builtins.elem n names) [
          "Demo Health"
          "Demo TCP"
          "Demo Auto Alert"
          "Demo Door"
        ];
      gatus-relative-url = healthCheck.url == "http://127.0.0.1:8099/health";
      gatus-explicit-alert =
        builtins.length healthCheck.alerts == 1
        && (lib.head healthCheck.alerts).description == "demo check failed";
      gatus-silent-alert = tcpCheck.alerts == [ ];
      gatus-auto-alert-from-subdomain =
        (lib.head autoCheck.alerts).description == "Demo Auto Alert down — graph.home.lan unreachable";
      gatus-rides-full-pipeline = builtins.any (
        e: e.name == "Demo Health"
      ) c.services.gatus.settings.endpoints;
      # knownRed: self-documenting by construction. The suffix is the
      # marker the chronic-red escalation reads (system-health.nix), so its
      # exact shape is pinned here.
      gatus-known-red-named = knownRedCheck != null;
      gatus-known-red-tag = knownRedCheck != null && knownRedCheck.tags == [ "known-red" ];
      gatus-known-red-silent = knownRedCheck != null && knownRedCheck.alerts == [ ];
      gatus-known-red-rides-full-pipeline = builtins.any (
        e:
        e.name == "Demo Mirror (KNOWN-RED: no sync engine until the plan decision)"
        && e.tags or [ ] == [ "known-red" ]
      ) c.services.gatus.settings.endpoints;
      gatus-conditions-default = healthCheck.conditions == [ "[STATUS] == 200" ];
      dashboard-tile-present = tile != null;
      dashboard-tile-href-derived = tile.href == "https://graph.home.lan";
      dashboard-tile-group = tile.group == "Media";
      # The tile logo must survive the fan-out verbatim (it is what the
      # PapDashboard tile renders, and papdashboard.nix's icon gates check it
      # against the pack). Kept a REAL pack name so enabling papdashboard in
      # this fixture cannot fail the build-time icon gate.
      dashboard-tile-icon = tile.icon == "miniflux.png";
      # Minimal-tile defaults: name derives from the subdomain, group falls
      # back to "Services", href derives https://<subdomain>.<domain>.
      defaults-tile-present = plainTile != null;
      defaults-tile-name-derived = plainTile != null && plainTile.name == "timers";
      defaults-tile-group-default = plainTile != null && plainTile.group == "Services";
      defaults-tile-href-derived = plainTile != null && plainTile.href == "https://timers.home.lan";
      backup-registered =
        (c.services.backup-coordination.backups ? demo)
        && c.services.backup-coordination.backups.demo.directory == "/mnt/pool/backups/demo"
        && c.services.backup-coordination.backups.demo.filePattern == "demo-*.tar";
      # The unit override must rename the entry ("demo" absent, its unit
      # "demo-server" present) — without exact-list equality, which the
      # growing registry makes unassertable (see gatus-demo-checks-present).
      monitored-unit-override =
        !builtins.elem "demo" c.services.system-health.extraMonitoredServices
        && builtins.elem "demo-server" c.services.system-health.extraMonitoredServices;
      monitored-in-all = builtins.elem "demo-server" (
        c.services.system-health.monitoredServices ++ c.services.system-health.extraMonitoredServices
      );
      otel-env-on-unit =
        c.systemd.services.demo-server.environment.OTEL_EXPORTER_OTLP_ENDPOINT == "localhost:4318";
      signoz-keyed-by-unit =
        (c.services.signoz-coverage.expected ? demo-server)
        && c.services.signoz-coverage.expected.demo-server.serviceName == "demo"
        && c.services.signoz-coverage.expected.demo-server.wiring == "env";
      otel-audit-shape = c.services.otel-endpoint-audit.expectations ? demo-server;
      oidc-client-registered = builtins.any (
        cl: cl.clientId == "demo"
      ) c.services.pocket-id-config.provision.extraOidcClients;
      # Only INTEGRATION assertions count: the minimal eval also trips
      # base-NixOS assertions (sops key source, fileSystems root, bootloader)
      # that are irrelevant to the fan-out.
      no-failing-assertions =
        builtins.filter (a: !a.assertion && lib.hasPrefix "integration:" a.message) c.assertions == [ ];
    };

  # Negative case: an unregistered subdomain must fail the DNS assertion.
  negativeFires =
    let
      c = evalConfig [
        {
          services.integration.ghost = {
            subdomain = "ghost-zone";
            port = 8097;
          };
        }
      ];
      failing = builtins.filter (a: !a.assertion) c.assertions;
    in
    builtins.any (
      a: lib.hasPrefix "integration:" a.message && lib.hasInfix "ghost-zone" a.message
    ) failing;

  # Negative case (tile coverage, 2026-10-25): a web-facing (subdomain'd)
  # entry without a homepage tile must fail the tile-coverage assertion —
  # the class that silently ate forgejo/paperless/immich tiles.
  negativeTileFires =
    let
      c = evalConfig [
        {
          services.integration.ghost-tile = {
            subdomain = "timers"; # registered in dns-local, no collisions here
            port = 8098;
            vHost.layer = "plain";
          };
        }
      ];
      failing = builtins.filter (a: !a.assertion) c.assertions;
    in
    builtins.any (
      a: lib.hasPrefix "integration:" a.message && lib.hasInfix "ghost-tile" a.message
    ) failing;

  # Warning case (tile icons, 2026-10-25 owner directive: WARN, don't
  # fail): a registry tile with a null icon must emit a config.warnings
  # entry (monogram fallback renders) — the eval stays green; §16 is the
  # hard block at deploy time.
  iconWarnFires =
    let
      c = evalConfig [
        {
          services.integration.ghost-icon = {
            subdomain = "timers";
            port = 8098;
            vHost.layer = "plain";
            homepage = {
              name = "Ghost";
              group = "Media";
            };
          };
        }
      ];
    in
    builtins.any (a: lib.hasPrefix "integration:" a && lib.hasInfix "ghost-icon" a) c.warnings;

  # Negative case (opt-out contradiction, 2026-10-25): noDashboardTile is
  # only consulted for tile-less entries, so an entry carrying BOTH the
  # flag and a homepage tile must fail eval naming the entry — otherwise a
  # comment-justified "no tile" sits next to a silently rendered tile.
  optoutContradictionFires =
    let
      c = evalConfig [
        {
          services.integration.ghost-optout = {
            subdomain = "timers"; # registered in dns-local, no collisions here
            port = 8098;
            vHost.layer = "plain";
            homepage.icon = "miniflux.png";
            noDashboardTile = true;
          };
        }
      ];
      failing = builtins.filter (a: !a.assertion) c.assertions;
    in
    builtins.any (
      a: lib.hasPrefix "integration:" a.message && lib.hasInfix "ghost-optout" a.message
    ) failing;

  # Negative case (LAN-only guard, 2026-12-12): vHost.lanOnly is rendered
  # by the plain renderer alone, so the flag on a protected entry must fail
  # eval instead of reading as enforced. The assertion names the subdomain
  # (caddy-config keys its vHosts by subdomain, here "timers").
  lanOnlyOnProtectedFires =
    let
      c = evalConfig [
        {
          services.integration.ghost-lan = {
            subdomain = "timers";
            port = 8098;
            vHost.layer = "protected";
            vHost.lanOnly = true;
            homepage.icon = "miniflux.png";
          };
        }
      ];
      failing = builtins.filter (a: !a.assertion) c.assertions;
    in
    builtins.any (
      a: lib.hasPrefix "caddy-config:" a.message && lib.hasInfix "timers" a.message
    ) failing;

  # The stale-exemption negative has no pure-eval shape (the opt-out lives
  # on each entry as noDashboardTile, so it cannot go stale) — the
  # negative-test harness (scripts/negative-test-lints.sh, group
  # tilecoverage) proves the fire paths against the real toplevel eval.

  # Negative case (known-red contradiction, 2026-12-28): a known-red check
  # never pages, so one that also declares an alert text must fail eval
  # naming the entry; otherwise a reason and a page sit side by side and the
  # page is the one nobody reads.
  knownRedContradictionFires =
    let
      c = evalConfig [
        {
          services.integration.ghost-known-red = {
            subdomain = "timers";
            port = 8098;
            vHost.layer = "plain";
            homepage.icon = "miniflux.png";
            checks = [
              {
                name = "Ghost Mirror";
                knownRed = "a decision is open";
                alert = "this text would reach nobody";
              }
            ];
          };
        }
      ];
      failing = builtins.filter (a: !a.assertion) c.assertions;
    in
    builtins.any (
      a: lib.hasPrefix "integration:" a.message && lib.hasInfix "ghost-known-red" a.message
    ) failing;

  # Negative cases (root redirect, 2026-12-31): vHost.rootRedirect is a
  # page the entry's own vHost serves, so the registry refuses a target
  # anywhere else (another host would turn every root into an open
  # redirector), the slash alone (a loop), a character that ends the
  # Caddyfile token or leaves the line, a static root (the redirect would
  # shadow its index) and layer "none" (no vHost answers it). Each must
  # fail eval naming the entry and the option; the positive case above
  # proves the accepted form passes.
  rootRedirectMisplacedFires =
    name: entry:
    let
      c = evalConfig [
        {
          services.integration.${name} = entry // {
            homepage.icon = "miniflux.png";
          };
        }
      ];
      failing = builtins.filter (a: !a.assertion) c.assertions;
    in
    builtins.any (
      a:
      lib.hasPrefix "integration:" a.message
      && lib.hasInfix "vHost.rootRedirect" a.message
      && lib.hasInfix name a.message
    ) failing;

  rootRedirectOffOriginFires = rootRedirectMisplacedFires "ghost-redirect-host" {
    subdomain = "timers";
    port = 8098;
    vHost.layer = "plain";
    vHost.rootRedirect = "https://elsewhere.invalid/census";
  };
  rootRedirectSlashAloneFires = rootRedirectMisplacedFires "ghost-redirect-slash" {
    subdomain = "timers";
    port = 8098;
    vHost.layer = "plain";
    vHost.rootRedirect = "/";
  };
  rootRedirectTokenBreakFires = rootRedirectMisplacedFires "ghost-redirect-token" {
    subdomain = "timers";
    port = 8098;
    vHost.layer = "plain";
    vHost.rootRedirect = "/a b";
  };
  rootRedirectOnStaticFires = rootRedirectMisplacedFires "ghost-redirect-static" {
    subdomain = "timers";
    vHost = {
      root = "/var/www/demo";
      rootRedirect = "/census";
    };
  };
  rootRedirectOnNoneFires = rootRedirectMisplacedFires "ghost-redirect-none" {
    subdomain = "timers";
    vHost.layer = "none";
    vHost.rootRedirect = "/census";
  };

  failedChecks = lib.filterAttrs (_: v: !v) (
    builtins.removeAttrs positive [ "failingAssertionMessages" ]
  );
in
if failedChecks != { } then
  pkgs.runCommand "integration-registry-test"
    { messages = builtins.concatStringsSep "\n\n" positive.failingAssertionMessages; }
    ''
      echo "integration registry fan-out FAILED checks: ${toString (builtins.attrNames failedChecks)}"
      echo "failing assertions:"
      echo "$messages"
      exit 1
    ''
else if !negativeFires then
  pkgs.runCommand "integration-registry-test" { } ''
    echo "integration registry DNS assertion did NOT fire for ghost-zone"
    exit 1
  ''
else if !negativeTileFires then
  pkgs.runCommand "integration-registry-test" { } ''
    echo "integration registry tile-coverage assertion did NOT fire for ghost-tile"
    exit 1
  ''
else if !iconWarnFires then
  pkgs.runCommand "integration-registry-test" { } ''
    echo "integration registry icon warning did NOT fire for ghost-icon"
    exit 1
  ''
else if !optoutContradictionFires then
  pkgs.runCommand "integration-registry-test" { } ''
    echo "integration registry opt-out contradiction assertion did NOT fire for ghost-optout"
    exit 1
  ''
else if !lanOnlyOnProtectedFires then
  pkgs.runCommand "integration-registry-test" { } ''
    echo "caddy-config lanOnly-on-protected assertion did NOT fire for ghost-lan"
    exit 1
  ''
else if !knownRedContradictionFires then
  pkgs.runCommand "integration-registry-test" { } ''
    echo "integration registry known-red contradiction assertion did NOT fire for ghost-known-red"
    exit 1
  ''
else if !rootRedirectOffOriginFires then
  pkgs.runCommand "integration-registry-test" { } ''
    echo "integration registry root-redirect assertion did NOT fire for an off-origin target (ghost-redirect-host)"
    exit 1
  ''
else if !rootRedirectSlashAloneFires then
  pkgs.runCommand "integration-registry-test" { } ''
    echo "integration registry root-redirect assertion did NOT fire for the slash alone (ghost-redirect-slash)"
    exit 1
  ''
else if !rootRedirectTokenBreakFires then
  pkgs.runCommand "integration-registry-test" { } ''
    echo "integration registry root-redirect assertion did NOT fire for a target with a space (ghost-redirect-token)"
    exit 1
  ''
else if !rootRedirectOnStaticFires then
  pkgs.runCommand "integration-registry-test" { } ''
    echo "integration registry root-redirect assertion did NOT fire on a static root (ghost-redirect-static)"
    exit 1
  ''
else if !rootRedirectOnNoneFires then
  pkgs.runCommand "integration-registry-test" { } ''
    echo "integration registry root-redirect assertion did NOT fire on layer none (ghost-redirect-none)"
    exit 1
  ''
else
  pkgs.runCommand "integration-registry-test"
    {
      # The rendered dashboard config is a real derivation: prove the folded
      # tile lands in the services.json PapDashboard will actually serve.
      # Enabling papdashboard forces its package and sops env template —
      # stub both (package = cheap stub so the flake's papdashboard input
      # stays untouched; the content of the env file is irrelevant here).
      json =
        (evalConfig [
          {
            systemd.services.demo-server.description = "demo upstream unit";
            services.integration.demo = {
              subdomain = "graph";
              port = 8099;
              homepage = {
                name = "Demo";
                group = "Media";
                description = "Demo service";
                icon = "miniflux.png";
              };
            };
            services.papdashboard.enable = true;
            services.papdashboard.package = pkgs.hello;
            sops.templates."papdashboard-env".content = "";
          }
        ]).environment.etc."papdashboard/services.json".source;
    }
    ''
      grep -q '"name": "Demo"' "$json" || { echo "tile missing from rendered services.json"; exit 1; }
      grep -q '"name": "Media"' "$json" || { echo "Media group missing from rendered services.json"; exit 1; }
      grep -q '"icon": "miniflux.png"' "$json" || { echo "tile icon missing from rendered services.json"; exit 1; }
      grep -q '"title"' "$json" || { echo "title missing from rendered services.json"; exit 1; }
      touch "$out"
    ''
