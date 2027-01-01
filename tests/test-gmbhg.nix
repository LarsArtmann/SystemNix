# gmbhg.nix (the HGB annual-statements engine, github:LarsArtmann/GmbH), as a
# service. No VM boot here: assertions over the resolved config of minimal
# hosts built with lib.nixosSystem, loaded with the real consumer modules the
# way tests/test-integration.nix does it. The real start of the unit under
# its sandbox, a registration, a verification and a backup copy while the
# engine runs are tests/test-gmbhg-vm.nix.
#
#   1. The unit: hgb-engine on loopback on its registry port through the
#      binary's own HOST and PORT, a system user with a state directory, the
#      signing key through a root-owned sops template, the kernel's loopback
#      filter, Type=exec with a polled health probe, a strict read-only
#      system, an inaccessible home, the tree's restart policy, its start
#      limit, a failure route and a restart on a new package.
#   2. The backup pair: the pool directory unit, the nightly copy that reads
#      the store as the owner and waits for the service.
#   3. The registry fan-out: the protected vHost with forward-auth in front
#      of the proxy, the local name, three checks by name, URL and body
#      pattern, the dashboard tile with the product's own mark and its
#      liveness probe in the rendered services.json, the liveness metric row,
#      the backup freshness block and the catalog entry.
#   4. The module's own assertions, each tripped once: HOST off loopback,
#      DEV_MODE in the environment, the filter dropped.
#   5. Disabled: no unit, no timer, no user, no vHost.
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

  gmbhg = (import ../modules/nixos/services/gmbhg.nix { inherit inputs; }).flake.nixosModules.gmbhg;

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
      # The backup block makes consumer modules speak of the primary user's
      # uid in their own assertions; a real host always has the user.
      users.users.alice = {
        isNormalUser = true;
        uid = 1000;
      };
      networking.domain = "home.lan";
      services.caddy.enable = true;
      services.gatus-config.enable = true;
      services.system-health.enable = true;
      # Options the enabled consumer modules force (caddy TLS cert paths,
      # gatus env template); content is irrelevant in an eval-only test.
      sops.secrets.dnsblockd_server_cert.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.secrets.dnsblockd_server_key.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.templates."gatus-env".content = "";
    }
    gmbhg
  ];
  evalConfig =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = baseModules ++ extra;
    }).config;

  enabled = evalConfig [ { services.gmbhg.enable = true; } ];
  disabled = evalConfig [ ];
  # The three negative legs: each changes one line of the unit and must trip
  # the module's own assertion for it.
  wrongHost = evalConfig [
    {
      services.gmbhg.enable = true;
      systemd.services.gmbhg.serviceConfig.Environment = lib.mkForce [
        "HOST=0.0.0.0"
        "PORT=${toString ports.gmbhg}"
        "DB_PATH=/var/lib/gmbhg/gmbhg.db"
      ];
    }
  ];
  devMode = evalConfig [
    {
      services.gmbhg.enable = true;
      systemd.services.gmbhg.serviceConfig.Environment = lib.mkForce [
        "HOST=127.0.0.1"
        "PORT=${toString ports.gmbhg}"
        "DEV_MODE=true"
      ];
    }
  ];
  noFilter = evalConfig [
    {
      services.gmbhg.enable = true;
      systemd.services.gmbhg.serviceConfig.IPAddressAllow = lib.mkForce [ "0.0.0.0/0" ];
    }
  ];

  cfg = enabled.services.gmbhg;
  unit = enabled.systemd.services.gmbhg;
  svc = unit.serviceConfig;
  package = inputs.GmbH.packages.${system}.default;
  execStart = lib.elemAt (lib.toList svc.ExecStart) 0;
  post = toString (lib.elemAt (lib.toList svc.ExecStartPost) 0);
  port = toString ports.gmbhg;
  healthUrl = "http://127.0.0.1:${port}/health";
  stateDir = "/var/lib/gmbhg";
  backupDir = "/mnt/pool/backups/gmbhg";

  backup = enabled.systemd.services.gmbhg-backup;
  backupSvc = backup.serviceConfig;
  backupScript = lib.elemAt (lib.toList backupSvc.ExecStart) 0;
  timer = enabled.systemd.timers.gmbhg-backup;
  dirUnit = enabled.systemd.services.gmbhg-backup-dir;

  findCheck = c: name: lib.findFirst (e: e.name == name) null c.services.gatus-config.extraEndpoints;
  liveness = findCheck enabled "gmbhg";
  register = findCheck enabled "gmbhg register";
  laws = findCheck enabled "gmbhg law catalog";
  tile = lib.findFirst (t: t.icon == "gmbhg.svg") null enabled.services.papdashboard.extraTiles;
  vhost = enabled.services.caddy.virtualHosts."gmbhg.home.lan".extraConfig;
  entry = enabled.services.integration.gmbhg;
  inherit (import ../platforms/common/dns-local.nix) localSubdomains;

  tripped = c: prefix: lib.any (a: !a.assertion && lib.hasPrefix prefix a.message) c.assertions;
  # Only a failing assertion's message is ever forced (a passing one's
  # message may not even render: sops-nix's interpolates a nullable owner).
  failing = c: builtins.filter (a: !a.assertion) c.assertions;
  # A leg is read as "one assertion more than the clean host fails".
  clean-failing = builtins.length (failing enabled);

  checks = {
    # 1. The unit
    enabled = cfg.enable;
    package-is-the-inputs = cfg.package == package;
    port = cfg.port == ports.gmbhg;
    exec-start-is-the-engine = execStart == lib.getExe' package "hgb-engine";
    host-on-loopback = lib.elem "HOST=127.0.0.1" svc.Environment;
    port-env = lib.elem "PORT=${port}" svc.Environment;
    store-env = lib.elem "DB_PATH=${stateDir}/gmbhg.db" svc.Environment;
    no-dev-mode = !lib.any (e: lib.hasPrefix "DEV_MODE" e) svc.Environment;
    env-file-is-the-template =
      lib.toList svc.EnvironmentFile == [
        enabled.sops.templates."gmbhg-env".path
      ];
    # The template is the one line, carrying the secret's placeholder token
    # (sops-nix renders each placeholder as a hash of the key's name).
    template-is-the-one-line =
      enabled.sops.templates."gmbhg-env".content
      == "JWT_SECRET=${enabled.sops.placeholder.gmbhg_jwt_secret}\n";
    template-root-owned =
      enabled.sops.templates."gmbhg-env".owner == "root"
      && enabled.sops.templates."gmbhg-env".mode == "0400";
    secret-restarts-the-unit =
      enabled.sops.secrets.gmbhg_jwt_secret.restartUnits == [
        "gmbhg.service"
      ];
    template-restarts-the-unit =
      enabled.sops.templates."gmbhg-env".restartUnits == [
        "gmbhg.service"
      ];
    type-exec = svc.Type == "exec";
    start-budget = svc.TimeoutStartSec == "90s";
    start-post-polls-health =
      lib.hasInfix "curl" post
      && lib.hasInfix "--retry 30 --retry-delay 2" post
      && lib.hasSuffix " ${healthUrl}" post;
    system-user = svc.User == "gmbhg" && svc.Group == "gmbhg";
    state-directory = lib.toList svc.StateDirectory == [ "gmbhg" ];
    state-directory-private = svc.StateDirectoryMode == "0700";
    loopback-filter =
      lib.toList svc.IPAddressAllow == [ "localhost" ] && lib.toList svc.IPAddressDeny == [ "any" ];
    read-only-system = svc.ProtectSystem == "strict";
    home-inaccessible = svc.ProtectHome == true;
    private-tmp = svc.PrivateTmp == true;
    no-new-privileges = svc.NoNewPrivileges == true;
    restarts = svc.Restart == "always" && svc.RestartSec == "5s";
    start-limit = unit.startLimitBurst == 5 && unit.startLimitIntervalSec == 300;
    failure-route = lib.length unit.onFailure > 0;
    memory-cap = svc.MemoryMax == "256M";
    memory-high-below-the-cap =
      svc.MemoryHigh != null && svc.MemoryHigh != "infinity" && svc.MemoryHigh != svc.MemoryMax;
    wanted-at-boot = unit.wantedBy == [ "multi-user.target" ];
    restarts-on-a-new-package = unit.restartTriggers == [ package ];
    # The key's file exists before any service starts (the activation
    # installs it); `sops-nix.service` names a unit the host does not have.
    names-no-missing-secrets-unit =
      !lib.elem "sops-nix.service" unit.after && !lib.elem "sops-nix.service" unit.wants;

    # 2. The backup pair
    backup-unit = enabled.systemd.services ? gmbhg-backup;
    backup-timer = enabled.systemd.timers ? gmbhg-backup;
    backup-calendar = lib.toList timer.timerConfig.OnCalendar == [ "*-*-* 03:35:00" ];
    backup-delay = timer.timerConfig.RandomizedDelaySec == "3min";
    backup-also-after-boot = timer.timerConfig.OnBootSec == "10min";
    backup-after-the-pool-mount = lib.elem "mnt-pool.mount" (timer.after or [ ]);
    backup-wanted-by-timers = lib.elem "timers.target" (timer.wantedBy or [ ]);
    backup-reads-the-store = lib.hasInfix "${stateDir}/gmbhg.db" (builtins.readFile backupScript);
    backup-copies-through-sqlite = lib.hasInfix ".backup" (builtins.readFile backupScript);
    backup-runs-as-the-owner = backupSvc.User == "gmbhg" && backupSvc.Group == "gmbhg";
    backup-waits-for-the-service = lib.elem "gmbhg.service" backup.after;
    backup-waits-for-the-directory = lib.elem "gmbhg-backup-dir.service" backup.after;
    backup-failure-route = lib.length backup.onFailure > 0;
    dir-unit = enabled.systemd.services ? gmbhg-backup-dir;
    dir-unit-stays = dirUnit.serviceConfig.RemainAfterExit == true;
    dir-unit-at-boot = lib.elem "multi-user.target" dirUnit.wantedBy;
    # No restic module in this host: the guarded option is named nowhere.
    no-restic-option-named = !(enabled.services ? restic-app-dumps);

    # 3. The registry fan-out
    entry = entry.enable;
    entry-unit = entry.unit == "gmbhg";
    entry-names-no-bogus-unit = !enabled.systemd.services ? "gmbhg.service";
    entry-subdomain = entry.subdomain == "gmbhg";
    entry-port = entry.port == ports.gmbhg;
    entry-protected = entry.vHost.layer == "protected";
    entry-backup-block =
      entry.backup == {
        directory = backupDir;
        filePattern = "gmbhg-db-*.sqlite";
        maxAgeHours = 25;
      };
    entry-monitored = entry.monitored == true;
    local-name = lib.elem "gmbhg" localSubdomains;
    vhost-exists = enabled.services.caddy.virtualHosts ? "gmbhg.home.lan";
    vhost-has-forward-auth = lib.hasInfix "forward_auth" vhost;
    vhost-proxies-the-port = lib.hasInfix "reverse_proxy localhost:${port}" vhost;
    gatus-liveness-check = liveness != null;
    gatus-liveness-url = liveness.url == healthUrl;
    gatus-liveness-interval = liveness.interval == "60s";
    gatus-liveness-conditions =
      liveness.conditions == [
        "[STATUS] == 200"
        "[BODY] == pat(*\"status\":\"ok\"*)"
        "[BODY] == pat(*\"version\":\"*)"
      ];
    # Liveness never touches the store: a health path, no register path.
    gatus-liveness-cheap = lib.hasSuffix "/health" liveness.url && !lib.hasInfix "/api/" liveness.url;
    gatus-register-check = register != null;
    gatus-register-url = register.url == "http://127.0.0.1:${port}/api/v1/companies";
    gatus-register-conditions =
      register.conditions == [
        "[STATUS] == 200"
        "[BODY] == pat(*\"companies\":*)"
        "[BODY] == pat(*\"pagination\":*)"
      ];
    gatus-laws-check = laws != null;
    gatus-laws-url = laws.url == "http://127.0.0.1:${port}/api/v1/verify/laws";
    gatus-laws-slow = laws.interval == "5m";
    gatus-laws-conditions =
      laws.conditions == [
        "[STATUS] == 200"
        "[BODY] == pat(*\"laws\":\\[{\"section\":*)"
      ];
    gatus-one-group =
      liveness.group == "Finance" && register.group == "Finance" && laws.group == "Finance";
    gatus-five-body-patterns = builtins.length bodyPatterns == 5;
    gatus-every-check-opens-with-the-status =
      builtins.all (c: lib.elemAt c.conditions 0 == "[STATUS] == 200")
        [
          liveness
          register
          laws
        ];
    # The registry turns each check's alert text into its Discord alert.
    gatus-every-check-alerts =
      lib.length liveness.alerts > 0 && lib.length register.alerts > 0 && lib.length laws.alerts > 0;
    gatus-liveness-alert-text = builtins.any (
      a: lib.hasInfix "no longer answers its liveness document" (a.description or "")
    ) liveness.alerts;
    gatus-rides-the-pipeline =
      builtins.all (name: builtins.any (e: e.name == name) enabled.services.gatus.settings.endpoints)
        [
          "gmbhg"
          "gmbhg register"
          "gmbhg law catalog"
        ];
    tile-present = tile != null;
    tile-name = tile.name == "GmbH Compliance";
    tile-group = tile.group == "Finance";
    tile-href = tile.href == "https://gmbhg.home.lan";
    tile-icon = tile.icon == "gmbhg.svg";
    # The product's own mark rides into the icon pack under the tile's icon
    # name (the registry's iconFile fan-out).
    tile-mark-is-the-products = lib.hasSuffix "/server/web/static/favicon.svg" (
      toString enabled.services.papdashboard.extraIcons."gmbhg.svg"
    );
    # The tile probes liveness, never the register.
    tile-probes-liveness = tile.checkUrl == healthUrl;
    monitored = builtins.elem "gmbhg" enabled.services.system-health.extraMonitoredServices;
    catalog-subdomain = enabled.services.catalog.gmbhg.subdomain == "gmbhg";
    catalog-port = enabled.services.catalog.gmbhg.port == ports.gmbhg;
    catalog-health = enabled.services.catalog.gmbhg.healthPath == "/health";

    # 4. The module's own assertions
    clean-host-trips-none = !tripped enabled "services.gmbhg:";
    wrong-host-trips-its-assertion = tripped wrongHost "services.gmbhg: HOST";
    wrong-host-trips-exactly-one = builtins.length (failing wrongHost) == clean-failing + 1;
    dev-mode-trips-its-assertion = tripped devMode "services.gmbhg: the unit must never carry DEV_MODE";
    dev-mode-trips-exactly-one = builtins.length (failing devMode) == clean-failing + 1;
    dropped-filter-trips-its-assertion = tripped noFilter "services.gmbhg: the unit must keep IPAddressAllow";
    dropped-filter-trips-exactly-one = builtins.length (failing noFilter) == clean-failing + 1;

    # 5. Disabled
    disabled-no-unit = !disabled.systemd.services ? gmbhg;
    disabled-no-backup = !disabled.systemd.timers ? gmbhg-backup;
    disabled-no-user = !disabled.users.users ? gmbhg;
    disabled-no-secret = !disabled.sops.secrets ? gmbhg_jwt_secret;
    disabled-no-vhost = !disabled.services.caddy.virtualHosts ? "gmbhg.home.lan";
    disabled-no-check = findCheck disabled "gmbhg" == null;

    # The integration and caddy assertions are the fan-out's own contract.
    no-failing-assertions =
      builtins.filter (
        a:
        !a.assertion && (lib.hasPrefix "integration:" a.message || lib.hasPrefix "caddy-config:" a.message)
      ) enabled.assertions == [ ];
  };

  failed = lib.filterAttrs (_: v: !v) checks;

  # The rendered dashboard config is a real derivation: prove the tile
  # lands in the services.json PapDashboard serves.
  json =
    (evalConfig [
      {
        services.gmbhg.enable = true;
        services.papdashboard.enable = true;
        services.papdashboard.package = pkgs.hello;
        sops.templates."papdashboard-env".content = "";
      }
    ]).environment.etc."papdashboard/services.json".source;
  # The gatus config as the host renders it — with the nixpkgs gatus
  # module's own generator (`pkgs.formats.yaml { }` over
  # `services.gatus.settings`): the YAML layer must carry the module's
  # conditions unchanged, the escaped bracket included.
  gatusYaml = (pkgs.formats.yaml { }).generate "gatus.yaml" enabled.services.gatus.settings;
  conditionsHold = shared.gatusConditionsHold pkgs "gmbhg" {
    "gmbhg" = liveness.conditions;
    "gmbhg register" = register.conditions;
    "gmbhg law catalog" = laws.conditions;
  } gatusYaml;

  # The body patterns of the three checks, as the module names them
  # (`[BODY] == pat(<pattern>)`), run through the pinned gatus's own
  # matcher (pattern.Match, the function behind pat()): each must match the
  # engine's answer shape and none may match an error shell, an empty
  # catalog, a bare list or an HTML page. The bodies follow the engine's
  # own encoders, read from its source: the health document is a map (its
  # keys sorted, so `"status":"ok"` is contiguous), and the catalog's
  # first law carries its section first.
  patOf = cond: lib.removeSuffix ")" (lib.removePrefix "[BODY] == pat(" cond);
  bodyPatterns = map patOf (
    lib.filter (c: lib.hasPrefix "[BODY] == pat(" c) (
      liveness.conditions ++ register.conditions ++ laws.conditions
    )
  );
  healthOk = ''{"services":{"database":"ok","verification":"ok"},"status":"ok","timestamp":"2027-01-01T00:00:00Z","uptime":"1h0m0s","version":"1.0.0"}'';
  registerBody = ''{"companies":[],"pagination":{"page":1,"page_size":20,"total_items":0,"total_pages":0}}'';
  lawsBody = ''{"total":2,"laws":[{"section":"298a","title":"Section 298a","priority":"p0"},{"section":"298b","title":"Section 298b","priority":"p0"}]}'';
  livenessStatus = lib.elemAt liveness.conditions 1;
  livenessVersion = lib.elemAt liveness.conditions 2;
  registerCompanies = lib.elemAt register.conditions 1;
  registerPagination = lib.elemAt register.conditions 2;
  lawsSections = lib.elemAt laws.conditions 1;
  patternCases = [
    {
      name = "health: status ok";
      pattern = patOf livenessStatus;
      body = healthOk;
      want = true;
    }
    {
      name = "health: version";
      pattern = patOf livenessVersion;
      body = healthOk;
      want = true;
    }
    {
      name = "health: a degraded document";
      pattern = patOf livenessStatus;
      body = ''{"services":{"database":"down"},"status":"degraded","timestamp":"2027-01-01T00:00:00Z","uptime":"1h0m0s","version":"1.0.0"}'';
      want = false;
    }
    {
      name = "health: an empty body";
      pattern = patOf livenessStatus;
      body = "";
      want = false;
    }
    {
      name = "health: a gateway page";
      pattern = patOf livenessVersion;
      body = "<html><body>502 Bad Gateway</body></html>";
      want = false;
    }
    {
      name = "register: an empty register";
      pattern = patOf registerCompanies;
      body = registerBody;
      want = true;
    }
    {
      name = "register: pagination";
      pattern = patOf registerPagination;
      body = registerBody;
      want = true;
    }
    {
      name = "register: an error shell";
      pattern = patOf registerCompanies;
      body = ''{"error":"internal_error","message":"nope"}'';
      want = false;
    }
    {
      name = "register: a bare list";
      pattern = patOf registerPagination;
      body = "[]";
      want = false;
    }
    {
      name = "laws: the catalog";
      pattern = patOf lawsSections;
      body = lawsBody;
      want = true;
    }
    {
      name = "laws: an empty catalog";
      pattern = patOf lawsSections;
      body = ''{"total":0,"laws":[]}'';
      want = false;
    }
    {
      name = "laws: a law without its section first";
      pattern = patOf lawsSections;
      body = ''{"laws":[{"title":"x"}]}'';
      want = false;
    }
  ];
  patternCheck = shared.gatusPatternCheck pkgs "gmbhg" patternCases;
in
if failed != { } then
  pkgs.runCommand "gmbhg-test" { } ''
    echo "services.gmbhg FAILED checks: ${toString (builtins.attrNames failed)}"
    echo "monitored by system-health: ${toString enabled.services.system-health.extraMonitoredServices}"
    exit 1
  ''
else
  pkgs.runCommand "gmbhg-test"
    {
      inherit json;
      # An input, not a file the script reads: building this builds the
      # matcher check, and its failure is this check's.
      patterns = patternCheck;
      # The same for the YAML layer: the rendered gatus config against the
      # module's conditions.
      conditions = conditionsHold;
    }
    ''
      fail() { echo "FAIL: $*" >&2; exit 1; }
      grep -q '"name": "GmbH Compliance"' "$json" || fail "the GmbH Compliance tile is missing from the rendered services.json"
      grep -q '"name": "Finance"' "$json" || fail "the Finance group is missing from the rendered services.json"
      grep -q '"icon": "gmbhg.svg"' "$json" || fail "the gmbhg tile icon is missing from the rendered services.json"
      touch "$out"
    ''
