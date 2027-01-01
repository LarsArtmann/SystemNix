# The resolved shape of services.legal-graph on a minimal host: the unit,
# the rendered config, the registry fan-out, the three body patterns of its
# checks through the pinned gatus's own matcher, beside the YAML layer, and
# the module's own assertions tripped once each. A VM runs the real binary:
# tests/test-legal-graph-vm.nix.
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
    baseStubs
    portStubs
    siblingEnableStubs
    ;
  inherit ((import ../lib/default.nix lib)) ports;
  module =
    (import ../modules/nixos/services/legal-graph.nix { inherit inputs; })
    .flake.nixosModules.legal-graph;
  baseModules = [
    { system.stateVersion = "26.11"; }
    inputs.sops-nix.nixosModules.sops
    (mod "catalog.nix" "catalog")
    (mod "caddy.nix" "caddy")
    (mod "gatus-config.nix" "gatus-config")
    (mod "papdashboard.nix" "papdashboard")
    (mod "system-health.nix" "system-health")
    (mod "pocket-id.nix" "pocket-id")
    (mod "integration.nix" "integration")
    { options.users.primaryUser = lib.mkOption { type = lib.types.str; }; }
    { options = lib.recursiveUpdate (lib.recursiveUpdate baseStubs portStubs) siblingEnableStubs; }
    {
      users.primaryUser = "alice";
      users.users.alice = {
        isNormalUser = true;
        uid = 1000;
      };
      networking.domain = "home.lan";
      services.caddy.enable = true;
      services.gatus-config.enable = true;
      services.system-health.enable = true;
      sops.secrets.dnsblockd_server_cert.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.secrets.dnsblockd_server_key.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.templates."gatus-env".content = "";
    }
    module
  ];
  evalConfig =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = baseModules ++ extra;
    }).config;
  unit = "legal-graph";
  serviceUnit = "${unit}.service";
  on = [
    { services.legal-graph.enable = true; }
  ];
  enabled = evalConfig on;
  disabled = evalConfig [ ];
  notDynamic = evalConfig (
    on
    ++ [
      { systemd.services.${unit}.serviceConfig.DynamicUser = lib.mkForce false; }
    ]
  );
  noFilter = evalConfig (
    on
    ++ [
      { systemd.services.${unit}.serviceConfig.IPAddressDeny = lib.mkForce [ ]; }
    ]
  );
  noConfigFlag = evalConfig (
    on
    ++ [
      {
        systemd.services.${unit}.serviceConfig.ExecStart = lib.mkForce (
          lib.getExe inputs.legal-graph-ai-system.packages.${system}.default
        );
      }
    ]
  );
  noBind = evalConfig (
    on
    ++ [
      { systemd.services.${unit}.serviceConfig.BindReadOnlyPaths = lib.mkForce [ ]; }
    ]
  );
  cfg = enabled.services.legal-graph;
  svc = enabled.systemd.services.${unit}.serviceConfig;
  package = inputs.legal-graph-ai-system.packages.${system}.default;
  execStart = lib.elemAt (lib.toList svc.ExecStart) 0;
  configFile = lib.last (lib.splitString " " execStart);
  configText = builtins.readFile configFile;
  port = toString ports.legal-graph;
  readyUrl = "http://127.0.0.1:${port}/health/ready";
  findCheck = c: name: lib.findFirst (e: e.name == name) null c.services.gatus-config.extraEndpoints;
  liveness = findCheck enabled unit;
  ready = findCheck enabled "${unit} ready";
  search = findCheck enabled "${unit} search";
  tile = lib.findFirst (t: t.icon == "${unit}.svg") null enabled.services.papdashboard.extraTiles;
  entry = enabled.services.integration.legal-graph;
  inherit (import ../platforms/common/dns-local.nix) localSubdomains;
  tripped = c: prefix: lib.any (a: !a.assertion && lib.hasPrefix prefix a.message) c.assertions;
  failing = c: builtins.filter (a: !a.assertion) c.assertions;
  clean-failing = builtins.length (failing enabled);
  # The gatus config as the host renders it (the nixpkgs gatus module's own
  # generator over services.gatus.settings).
  gatusYaml = (pkgs.formats.yaml { }).generate "gatus.yaml" enabled.services.gatus.settings;
  conditionsHold = shared.gatusConditionsHold pkgs unit {
    ${unit} = liveness.conditions;
    "${unit} ready" = ready.conditions;
    "${unit} search" = search.conditions;
  } gatusYaml;
  patOf = cond: lib.removeSuffix ")" (lib.removePrefix "[BODY] == pat(" cond);
  # The bodies follow the server's own encoders (struct order), read from
  # its sources at ce07172: /health is HealthResponse, /health/ready is
  # ReadinessResponse, the search is SearchResponse.
  healthBody = ''{"status":"healthy","timestamp":"2027-01-01T00:00:00Z","version":"dev","service":"legal-graph","uptime":"1h0m0s","cache":{"loaded":true,"loadedAt":"2027-01-01T00:00:00Z","generation":1},"checks":{"search":"ok"}}'';
  readyBody = ''{"status":"ready"}'';
  searchBody = ''{"query":"faktura","provider":"hash","model":"","hits":[{"id":"doc-1","title":"A document","score":0.9}],"contextText":"…","index":{"documents":1},"degraded":false}'';
  patternCases = [
    {
      name = "health: healthy";
      pattern = patOf (lib.elemAt liveness.conditions 1);
      body = healthBody;
      want = true;
    }
    {
      name = "health: a gateway page";
      pattern = patOf (lib.elemAt liveness.conditions 1);
      body = "<html><body>502 Bad Gateway</body></html>";
      want = false;
    }
    {
      name = "health: draining is not healthy";
      pattern = patOf (lib.elemAt liveness.conditions 1);
      body = ''{"status":"draining","timestamp":"2027-01-01T00:00:00Z","version":"dev"}'';
      want = false;
    }
    {
      name = "ready: ready";
      pattern = patOf (lib.elemAt ready.conditions 1);
      body = readyBody;
      want = true;
    }
    {
      name = "ready: draining is not ready";
      pattern = patOf (lib.elemAt ready.conditions 1);
      body = ''{"status":"draining","reason":"shutdown"}'';
      want = false;
    }
    {
      name = "ready: an empty body";
      pattern = patOf (lib.elemAt ready.conditions 1);
      body = "";
      want = false;
    }
    {
      name = "search: hits, whole";
      pattern = patOf (lib.elemAt search.conditions 1);
      body = searchBody;
      want = true;
    }
    {
      name = "search: degraded is not whole";
      pattern = patOf (lib.elemAt search.conditions 2);
      body = ''{"query":"faktura","provider":"hash","model":"","hits":[],"contextText":"","index":{},"degraded":true,"degradedDetail":"embedding provider failed"}'';
      want = false;
    }
    {
      name = "search: no hits is still a search result";
      pattern = patOf (lib.elemAt search.conditions 1);
      body = ''{"query":"faktura","provider":"hash","model":"","hits":[],"contextText":"","index":{},"degraded":false}'';
      want = true;
    }
    {
      name = "search: whole, with hits";
      pattern = patOf (lib.elemAt search.conditions 2);
      body = searchBody;
      want = true;
    }
    {
      name = "search: the error of an empty corpus";
      pattern = patOf (lib.elemAt search.conditions 1);
      body = ''{"error":"Corpus yielded no indexable documents"}'';
      want = false;
    }
  ];
  patternCheck = shared.gatusPatternCheck pkgs unit patternCases;
  corpusMount = "/run/legal-graph-corpus";
  checks = {
    enabled = cfg.enable;
    disabled-leaves-nothing =
      !disabled.services.legal-graph.enable
      && !(disabled.systemd.services ? ${serviceUnit})
      && !(disabled.services.caddy.virtualHosts ? "legal-graph.home.lan");
    package-is-the-inputs = cfg.package == package;
    port = cfg.port == ports.legal-graph;
    corpus-default = cfg.corpus == "/home/lars/projects/legal-cases";

    # The unit.
    start-contract-is-exec = svc.Type == "exec";
    start-contract-has-its-budget = svc.TimeoutStartSec == "5min";
    start-contract-polls-ready = lib.any (l: lib.hasInfix readyUrl l) (lib.toList svc.ExecStartPost);
    corpus-check-runs-first = lib.any (l: lib.hasInfix "legal-graph-check-corpus" l) (
      lib.toList svc.ExecStartPre
    );
    runs-in-the-inputs-root = svc.WorkingDirectory == inputs.legal-graph-ai-system.outPath;
    dynamic-user = svc.DynamicUser;
    no-state-directory = !(svc ? StateDirectory);
    filter =
      lib.toList svc.IPAddressAllow == [ "localhost" ] && lib.toList svc.IPAddressDeny == [ "any" ];
    corpus-bound-read-only =
      lib.toList svc.BindReadOnlyPaths == [ "/home/lars/projects/legal-cases:${corpusMount}" ];
    memory-max = svc.MemoryMax == "1G";
    restarts-on-the-package = lib.elem package (
      lib.toList enabled.systemd.services.${unit}.restartTriggers
    );
    # configFile here is the string of the command line: compare as text.
    restarts-on-the-config = lib.any (t: toString t == configFile) (
      lib.toList enabled.systemd.services.${unit}.restartTriggers
    );
    restarts-are-far-apart =
      enabled.systemd.services.${unit}.startLimitBurst == 3
      && enabled.systemd.services.${unit}.startLimitIntervalSec == 600;
    no-backup-unit =
      !(enabled.systemd.services ? "${unit}-backup") && !(enabled.systemd.timers ? "${unit}-backup");
    no-secret =
      builtins.attrNames (lib.filterAttrs (n: _: lib.hasPrefix unit n) enabled.sops.secrets) == [ ];
    no-template =
      builtins.attrNames (lib.filterAttrs (n: _: lib.hasPrefix unit n) enabled.sops.templates) == [ ];

    # The rendered config: loopback, this port, the bound corpus, prewarm,
    # both store paths empty, the proxy trusted, JSON logging, no reranker
    # and no embedding endpoint.
    config-address =
      lib.hasInfix "host: 127.0.0.1\n" configText && lib.hasInfix "port: ${port}\n" configText;
    config-corpus =
      lib.hasInfix "root: ${corpusMount}\n" configText && lib.hasInfix "prewarm: true\n" configText;
    config-writes-nothing =
      lib.hasInfix "store_path: ''\n" configText && lib.hasInfix "evidence_path: ''\n" configText;
    config-proxy = lib.hasInfix "trusted_proxies:\n    - 127.0.0.1\n" configText;
    config-logging = lib.hasInfix "format: json\n" configText;
    config-no-reranker =
      lib.hasInfix "base_url: ''\n" configText && !lib.hasInfix "base_url: http" configText;
    config-offline-embedder = lib.hasInfix "provider: hash\n" configText;
    config-no-key = lib.hasInfix "api_key: ''\n" configText;
    config-every-interface-nowhere = !lib.hasInfix "0.0.0.0" configText;

    # The registry fan-out.
    liveness-check =
      liveness.url == "http://127.0.0.1:${port}/health"
      && liveness.interval == "60s"
      && liveness.group == "Documents";
    liveness-conditions =
      liveness.conditions == [
        "[STATUS] == 200"
        "[BODY] == pat(*\"status\":\"healthy\"*)"
      ];
    ready-check =
      ready.url == readyUrl
      && ready.interval == "60s"
      &&
        ready.conditions == [
          "[STATUS] == 200"
          "[BODY] == pat(*\"status\":\"ready\"*)"
        ];
    search-check =
      search.url == "http://127.0.0.1:${port}/api/legal-graph/search?q=faktura&limit=1"
      && search.interval == "5m";
    search-conditions =
      search.conditions == [
        "[STATUS] == 200"
        "[BODY] == pat(*\"hits\"*)"
        "[BODY] == pat(*\"degraded\":false*)"
      ];
    gatus-seven-conditions =
      builtins.length (liveness.conditions ++ ready.conditions ++ search.conditions) == 7;
    tile-is-the-service =
      tile != null
      && tile.name == "Legal Graph"
      && tile.group == "Documents"
      && tile.href == "https://legal-graph.home.lan/legal-graph";
    tile-icon-ships = enabled.services.papdashboard.extraIcons ? "${unit}.svg";
    tile-probes-ready = tile != null && tile.checkUrl == readyUrl;
    vhost = enabled.services.caddy.virtualHosts ? "legal-graph.home.lan";
    entry = entry.port == ports.legal-graph && entry.monitored && entry.subdomain == "legal-graph";
    catalog-subdomain-is-a-local-name = lib.elem "legal-graph" localSubdomains;

    # The module's own assertions, one at a time.
    not-dynamic-trips-it = tripped notDynamic "services.legal-graph: the unit must run under DynamicUser";
    not-dynamic-costs-one-more = builtins.length (failing notDynamic) == clean-failing + 1;
    no-filter-trips-it = tripped noFilter "services.legal-graph: the unit must keep IPAddressAllow";
    no-filter-costs-one-more = builtins.length (failing noFilter) == clean-failing + 1;
    no-config-flag-trips-it = tripped noConfigFlag "services.legal-graph: ExecStart must pass the rendered config file";
    no-config-flag-costs-one-more = builtins.length (failing noConfigFlag) == clean-failing + 1;
    no-bind-trips-it = tripped noBind "services.legal-graph: the corpus must be bound read-only";
    no-bind-costs-one-more = builtins.length (failing noBind) == clean-failing + 1;
  };
  failed = lib.filterAttrs (_: v: !v) checks;
in
if failed != { } then
  pkgs.runCommand "legal-graph-test" { } ''
    echo "services.legal-graph FAILED checks: ${toString (builtins.attrNames failed)}"
    echo "--- rendered config:"
    cat ${configFile}
    exit 1
  ''
else
  pkgs.runCommand "legal-graph-test"
    {
      # Inputs, not files the script reads: building these builds the two
      # gatus legs, and their failure is this check's.
      patterns = patternCheck;
      conditions = conditionsHold;
    }
    ''
      fail() { echo "FAIL: $*" >&2; exit 1; }
      test -n "${search.url}" || fail "the search check names no url"
      touch "$out"
    ''
