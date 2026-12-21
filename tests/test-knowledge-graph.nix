# Pure-eval test for services.knowledge-graph (the static Knowledge Graph
# web view at knowledge.<domain>, modules/nixos/services/knowledge-graph.nix).
# No VM boot: assertions over the resolved config of minimal hosts built
# with lib.nixosSystem (the tests/test-infra-health.nix pattern). The VM
# half, Caddy serving the root over TLS, lives in
# tests/test-knowledge-graph-vm.nix.
#
#   1. Enabled: the module adds exactly ONE registry entry, subdomain
#      "knowledge", Layer 2 ("protected"), with a STATIC root (the site
#      store path) and no port. Its own "nothing runs" claim holds: no
#      systemd unit, timer, path or socket, and no registered port.
#   2. The fan-out surfaces: Caddy renders a file_server vHost with the
#      forward-auth / LAN-bypass split and no reverse_proxy; Gatus carries
#      one "Knowledge Graph" check on the absolute URL with the body
#      pattern on the title marker and an alert that names its causes; the
#      dashboard tile and its icon-pack slot name the site's own favicon,
#      which must exist in the locked input; the catalog row is the
#      informational no-port mirror.
#   3. The default package is the site derivation built from the LOCKED
#      input by that input's own dotgen.
#   4. Disabled: none of it exists, and the two hosts differ.
#   5. The entry sits inside the DNS-consistency gate: moving it to an
#      unregistered subdomain fails eval.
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

  titleMarker = "<title>Knowledge Graph</title>";
  pageAlert = "Knowledge Graph page failed: knowledge.home.lan did not answer 200 with the Knowledge Graph title within 2 s. Nothing runs for this site (Caddy serves a Nix store path read-only), so there is no unit to restart: read the chain in front of it. This module pins the name in /etc/hosts (nsswitch reads files before dns), so a dnsblockd restart no longer fails this check: its two pages before the pin (2026-12-16 20:56 and 2026-12-21 11:20) came from resolver outages of 24 and 19 minutes, which the DNS family pages for. What pages now: (1) A host storm of memory or IO pressure that makes the page slower than 2 s (2026-12-15 16:48, beside Memory Pressure; not established). (2) Caddy or the site's store path, not seen yet. (3) A stale pin, if the LAN address of this host moved. Two reads separate them: getent hosts knowledge.home.lan (an address Caddy does not serve on: the pin, in this module), then curl -s -o /dev/null -w '%{http_code}' https://knowledge.home.lan/ (200: the site is up and the page was a transient of the storm; anything else: Caddy or the root, journalctl -u caddy --since -30m)";
  inherit (import ../lib/default.nix lib) ports;

  # The real consumer modules of the registry fan-out, loaded the way
  # tests/test-integration.nix loads them; papdashboard and the service
  # stay in their load-only state (entries are what is asserted).
  baseModules = [
    inputs.sops-nix.nixosModules.sops
    (mod "caddy.nix" "caddy")
    (mod "catalog.nix" "catalog")
    (mod "gatus-config.nix" "gatus-config")
    (mod "papdashboard.nix" "papdashboard")
    (mod "pocket-id.nix" "pocket-id")
    (mod "integration.nix" "integration")
    (mod "knowledge-graph.nix" "knowledge-graph")
    {
      options = lib.recursiveUpdate (lib.recursiveUpdate shared.baseStubs portStubs) siblingEnableStubs;
    }
    {
      networking.domain = "home.lan";
      services.caddy.enable = true;
      services.gatus-config.enable = true;
      # Options the enabled consumer modules force (caddy TLS cert paths,
      # gatus env template); content is irrelevant in an eval-only test.
      sops.secrets.dnsblockd_server_cert.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.secrets.dnsblockd_server_key.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.templates."gatus-env".content = "";
    }
  ];

  evalConfig =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = baseModules ++ [ { system.stateVersion = "26.11"; } ] ++ extra;
    }).config;

  lanAddress = {
    options.networking.local.lanIP = lib.mkOption { type = lib.types.str; };
    config.networking.local.lanIP = "192.168.1.150";
  };
  enabled = evalConfig [
    lanAddress
    { services.knowledge-graph.enable = true; }
  ];
  disabled = evalConfig [ lanAddress ];
  partialLocal = evalConfig [
    { options.networking.local.subnet = lib.mkOption { type = lib.types.str; }; }
    { services.knowledge-graph.enable = true; }
  ];

  entry = enabled.services.integration.knowledge-graph or null;
  package = enabled.services.knowledge-graph.package;
  vhost = enabled.services.caddy.virtualHosts."knowledge.home.lan".extraConfig or "";
  gatusCheck = lib.findFirst (
    ep: ep.name == "Knowledge Graph"
  ) null enabled.services.gatus.settings.endpoints;
  gatusCheckCount = builtins.length (
    lib.filter (ep: ep.name == "Knowledge Graph") enabled.services.gatus.settings.endpoints
  );
  tile = lib.findFirst (t: t.name == "Knowledge Graph") null enabled.services.papdashboard.extraTiles;
  tileCount = builtins.length (
    lib.filter (t: t.name == "Knowledge Graph") enabled.services.papdashboard.extraTiles
  );
  tileIcon =
    if tile == null then null else enabled.services.papdashboard.extraIcons.${tile.icon} or null;
  pretty = lib.generators.toPretty { };
  # Context-free copies for substring tests and failure messages: a regex
  # built from a string that refers to a store path is rejected by eval,
  # and so is a derivation input carrying one.
  root = builtins.unsafeDiscardStringContext (toString package);
  vhostText = builtins.unsafeDiscardStringContext vhost;
  pinnedAddresses = enabled.networking.hosts."192.168.1.150" or [ ];

  # Every systemd unit-shaped namespace: a static site must add none. The
  # first five are attrsets keyed by unit name; mounts is a list of unit
  # definitions (its name is the mount point).
  unitNames =
    cfg:
    lib.concatLists (
      map (kind: builtins.attrNames cfg.systemd.${kind}) [
        "services"
        "timers"
        "paths"
        "sockets"
        "slices"
      ]
    )
    ++ map (mount: mount.where or "") cfg.systemd.mounts;
  knowledgeUnits = cfg: builtins.filter (name: lib.hasPrefix "knowledge" name) (unitNames cfg);

  integrationFailures =
    cfg: builtins.filter (a: !a.assertion && lib.hasPrefix "integration:" a.message) cfg.assertions;

  # Disabled host + the one line that enables the service: what the module
  # itself contributes to the registry.
  addedEntries = builtins.attrNames (
    builtins.removeAttrs enabled.services.integration (builtins.attrNames disabled.services.integration)
  );

  dotgen = inputs.knowledge-graph.packages.${system}.dotgen;
  buildInputsByPath = map (dep: dep.outPath) package.nativeBuildInputs;

  # Negative case: the registry's DNS-consistency assertion must see this
  # module's entry. The module sets the subdomain at plain priority, so the
  # override needs mkForce.
  unregisteredFires =
    let
      moved = evalConfig [
        { services.knowledge-graph.enable = true; }
        { services.integration.knowledge-graph.subdomain = lib.mkForce "ghost-zone"; }
      ];
    in
    builtins.any (a: lib.hasInfix "ghost-zone" (builtins.unsafeDiscardStringContext a.message)) (
      integrationFailures moved
    );

  cases = [
    {
      name = "one-registry-entry";
      msg = "the module must add exactly the registry entry knowledge-graph, got: ${pretty addedEntries}";
      ok = addedEntries == [ "knowledge-graph" ] && entry != null;
    }
    {
      name = "subdomain-knowledge";
      msg = "subdomain must be knowledge, got: ${toString (entry.subdomain or "no entry")}";
      ok = entry != null && entry.subdomain == "knowledge";
    }
    {
      name = "layer-protected";
      msg = "vHost.layer must be protected (the graph carries family data), got: ${
        toString (entry.vHost.layer or "no entry")
      }";
      ok = entry != null && entry.vHost.layer == "protected";
    }
    {
      name = "static-root-no-port";
      msg = "the entry must serve the site package as a static root and carry no port, got root: ${
        toString (entry.vHost.root or "no entry")
      }, port: ${toString (entry.port or "no entry")}";
      ok = entry != null && entry.vHost.root == toString package && entry.port == null;
    }
    {
      name = "no-systemd-unit-in-any-namespace";
      msg = "a static site must add no unit, timer, path or socket, got: ${
        lib.generators.toPretty { } (knowledgeUnits enabled)
      }";
      ok = knowledgeUnits enabled == [ ] && knowledgeUnits disabled == [ ];
    }
    {
      name = "no-registered-port";
      msg = "lib/ports.nix must hold no knowledge-graph entry (nothing listens)";
      ok = !(ports ? knowledge-graph);
    }
    {
      name = "caddy-file-server-with-auth-split";
      msg = "the vHost must be a file_server over the package root behind the forward-auth / LAN-bypass split, got: ${vhostText}";
      ok =
        lib.hasInfix "root * ${root}" vhostText
        && lib.hasInfix "file_server" vhostText
        && lib.hasInfix "forward_auth" vhostText
        && lib.hasInfix "@external not remote_ip" vhostText
        && !lib.hasInfix "reverse_proxy" vhostText;
    }
    {
      name = "gatus-one-check-on-absolute-url";
      msg = "exactly one Gatus check named Knowledge Graph on https://knowledge.home.lan/ every 5m, got ${toString gatusCheckCount} named${
        if gatusCheck == null then "" else ", first: ${pretty { inherit (gatusCheck) url interval; }}"
      }";
      ok =
        gatusCheck != null
        && gatusCheckCount == 1
        && gatusCheck.url == "https://knowledge.home.lan/"
        && gatusCheck.interval == "5m";
    }
    {
      name = "gatus-body-pattern-pins-title-marker";
      msg = "the check must pin status, the title marker and the response time, got: ${
        pretty (gatusCheck.conditions or [ ])
      }";
      ok =
        gatusCheck != null
        &&
          gatusCheck.conditions == [
            "[STATUS] == 200"
            "[BODY] == pat(*${titleMarker}*)"
            "[RESPONSE_TIME] < 2000"
          ];
    }
    {
      name = "gatus-group-and-alert";
      msg = "the check belongs to Development and carries one alert whose description names what makes the check page (what it demands, DNS, a storm, Caddy, the two reads) and holds no double quote or backslash (Gatus refuses such a config whole), got: ${
        pretty {
          group = gatusCheck.group or "no check";
          alerts = gatusCheck.alerts or [ ];
        }
      }";
      ok =
        gatusCheck != null
        && gatusCheck.group == "Development"
        && builtins.length gatusCheck.alerts == 1
        && (lib.head gatusCheck.alerts).description == pageAlert
        && !lib.hasInfix "\"" pageAlert
        && !lib.hasInfix "\\" pageAlert;
    }
    {
      name = "check-host-pinned-in-etc-hosts";
      msg = "the module must pin the check's name in /etc/hosts at the LAN address (networking.hosts), so a dnsblockd restart does not fail the check, got: ${
        pretty { "192.168.1.150" = pinnedAddresses; }
      }";
      ok = pinnedAddresses == [ "knowledge.home.lan" ];
    }
    {
      name = "no-pin-without-a-lan-address-option";
      msg = "a host that declares networking.local without lanIP (the shape of the VM test) must evaluate and get no pin, got: ${
        pretty (partialLocal.networking.hosts or { })
      }";
      ok = !(partialLocal.networking.hosts ? "192.168.1.150");
    }
    {
      name = "dashboard-tile";
      msg = "exactly one tile named Knowledge Graph under Utilities linking https://knowledge.home.lan, got ${toString tileCount} named, first: ${
        pretty (if tile == null then { } else lib.removeAttrs tile [ "outPath" ])
      }";
      ok =
        tile != null
        && tileCount == 1
        && tile.href == "https://knowledge.home.lan"
        && tile.group == "Utilities"
        && tile.icon == "knowledge-graph.png";
    }
    {
      name = "dashboard-tile-icon-is-the-sites-own-mark";
      msg = "the tile's icon-pack slot must hold a file that exists in the locked input, got: ${toString tileIcon}";
      ok =
        tileIcon != null
        && lib.hasPrefix inputs.knowledge-graph.outPath tileIcon
        && builtins.pathExists tileIcon;
    }
    {
      name = "catalog-row-mirrors-the-entry";
      msg = "services.catalog.knowledge-graph must be the informational no-port row, got: ${
        pretty (enabled.services.catalog.knowledge-graph or { })
      }";
      ok =
        (enabled.services.catalog ? knowledge-graph)
        && enabled.services.catalog.knowledge-graph.subdomain == "knowledge"
        && enabled.services.catalog.knowledge-graph.port == null
        && enabled.services.catalog.knowledge-graph.healthPath == "/";
    }
    {
      name = "package-is-the-locked-inputs-site";
      msg = "the default package must be knowledge-graph-site built from the locked input with its own dotgen, and its shape must follow the locked upstream: the networked frameworkCache derivation exists exactly while upstream does not declare the page libraries (importsDeclared), and the seeded library list exactly while it does. Got name: ${toString package.name}, src: ${builtins.unsafeDiscardStringContext (toString package.src)}, importsDeclared: ${lib.boolToString package.importsDeclared}, frameworkCache offered: ${
        lib.boolToString (package ? frameworkCache)
      }, library list offered: ${lib.boolToString (package ? frameworkRegistryLibraries)}";
      ok =
        lib.isDerivation package
        && package.name == "knowledge-graph-site"
        && toString package.src == inputs.knowledge-graph.outPath
        && builtins.elem dotgen.outPath buildInputsByPath
        && package ? bunDeps
        && (package ? frameworkCache) == (!package.importsDeclared)
        && (package ? frameworkRegistryLibraries) == package.importsDeclared;
    }
    {
      name = "disabled-adds-nothing";
      msg = "with the service disabled there must be no registry entry, catalog row, vHost, Gatus check or tile";
      ok =
        !(disabled.services.integration ? knowledge-graph)
        && !(disabled.services.catalog ? knowledge-graph)
        && !(disabled.services.caddy.virtualHosts ? "knowledge.home.lan")
        && !(builtins.elem "Knowledge Graph" (map (ep: ep.name) disabled.services.gatus.settings.endpoints))
        && !(disabled.networking.hosts ? "192.168.1.150")
        && !(builtins.any (t: t.name == "Knowledge Graph") disabled.services.papdashboard.extraTiles);
    }
    {
      # Branch distinctness: the two hosts differ in resolved VALUES, so a
      # case that ignored services.knowledge-graph.enable could not pass
      # both branches.
      name = "branches-distinct";
      msg = "the enabled and disabled hosts must resolve to different configurations";
      ok =
        enabled.services.knowledge-graph != disabled.services.knowledge-graph
        &&
          (enabled.services.integration ? knowledge-graph)
          != (disabled.services.integration ? knowledge-graph)
        && vhost != (disabled.services.caddy.virtualHosts."knowledge.home.lan".extraConfig or "");
    }
    {
      name = "no-failing-integration-assertions";
      msg = "the enabled host must pass every integration assertion, failed: ${
        lib.concatMapStrings (a: a.message + "; ") (integrationFailures enabled)
      }";
      ok = integrationFailures enabled == [ ];
    }
  ];

  failed = builtins.filter (c: !c.ok) cases;
  okLines = lib.concatStringsSep "\n" (map (c: "OK   ${c.name}") cases) + "\n";
  # Failure messages quote store paths (the vHost text, the package root);
  # the report derivation only prints them, so the context is dropped.
  report = builtins.unsafeDiscardStringContext (
    "knowledge-graph eval test FAILED: ${toString (builtins.length failed)} of"
    + " ${toString (builtins.length cases)} cases\n"
    + lib.concatMapStrings (c: "FAIL ${c.name}: ${c.msg}\n") failed
  );
in
if failed != [ ] then
  pkgs.runCommand "knowledge-graph-eval-test"
    {
      inherit report;
      passAsFile = [ "report" ];
    }
    ''
      cat "$reportPath"
      exit 1
    ''
else if !unregisteredFires then
  pkgs.runCommand "knowledge-graph-eval-test" { } ''
    echo "knowledge-graph eval test FAILED: the DNS-consistency assertion did not fire for the moved subdomain ghost-zone"
    exit 1
  ''
else
  pkgs.runCommand "knowledge-graph-eval-test"
    {
      inherit okLines;
      passAsFile = [ "okLines" ];
    }
    ''
      cat "$okLinesPath"
      echo "knowledge-graph eval test: all ${toString (builtins.length cases)} cases OK, DNS gate fires on a moved subdomain"
      touch $out
    ''
