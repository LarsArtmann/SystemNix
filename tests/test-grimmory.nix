# Pure-eval test for services.grimmory (Kanyu's ebook, comic and audiobook
# library at grimmory.<domain>, modules/nixos/services/grimmory.nix: the
# host layer over the nixpkgs services.grimmory module). No VM boot:
# assertions over the resolved config of minimal hosts built with
# lib.nixosSystem (the tests/test-knowledge-graph.nix pattern), plus one
# build-time read of the REALISED backup script inside the report
# derivation (the tests/test-integration.nix services.json pattern): a
# script is a store text file, so its content is read at build time, never
# through an eval-time build.
#
#   1. Enabled: the module adds exactly ONE registry entry, subdomain
#      "grimmory", port 8130, a PLAIN vHost with a public PKCE Pocket ID
#      OIDC client (no forward-auth), monitored, with the backup freshness
#      entry over the nightly MariaDB dump.
#   2. The fan-out surfaces: Caddy renders a reverse_proxy vHost to the
#      loopback port and no forward_auth; Gatus carries exactly two checks
#      (loopback + vHost) on /api/v1/healthcheck, both pinning the app's own
#      liveness body with a pat() that stays inside the monitoring.md escape
#      rules, and each carries one Discord alert naming its causes; the
#      dashboard tile ships the upstream brand mark (assets/grimmory.svg)
#      through the icon pack (extraIcons).
#   3. The catalog row is UNCONDITIONAL (ADR-008 platform truth): a host
#      that runs nothing of the service keeps it.
#   4. services.grimmory config: loopback bind, port 8130, the local MariaDB
#      database on 127.0.0.1:3306, the pool leaves for books and BookDrop,
#      the state dir; the units (the app, three pool-leaf creators, the
#      dump, the local-admin/Pocket ID provisioner, MariaDB) with their
#      gates and start limits; the 03:30 backup timer and the 2-min OIDC
#      provisioner timer; the dump runs as root over the unix socket, so no
#      password value rides any unit text, and every command of the dump
#      script is a store path (the module's bareCommands self-pin, read
#      again on the realized script for the tool that failed live).
#   5. Disabled: none of the runtime surface exists, and the two hosts
#      differ.
#   6. The entry sits inside the DNS-consistency gate: moving it to an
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
  inherit (import ../lib/default.nix lib) ports;
  dnsLocal = (import ../platforms/common/dns-local.nix).localSubdomains;

  healthPath = "/api/v1/healthcheck";
  upPattern = "[BODY] == pat(*\"status\":\"UP\"*)";
  booksDir = "/mnt/pool/services/grimmory/books";
  bookdropDir = "/mnt/pool/services/grimmory/bookdrop";
  backupDir = "/mnt/pool/backups/grimmory";

  # The real consumer modules of the registry fan-out, loaded the way
  # tests/test-integration.nix loads them; papdashboard, backup-coordination
  # and system-health stay in their load-only state (the registry's
  # extraTiles / extraIcons / backups / extraMonitoredServices seams are
  # what is asserted).
  baseModules = [
    inputs.sops-nix.nixosModules.sops
    (mod "caddy.nix" "caddy")
    (mod "catalog.nix" "catalog")
    (mod "gatus-config.nix" "gatus-config")
    (mod "papdashboard.nix" "papdashboard")
    (mod "pocket-id.nix" "pocket-id")
    (mod "backup-coordination.nix" "backup-coordination")
    (mod "system-health.nix" "system-health")
    (mod "integration.nix" "integration")
    (mod "grimmory.nix" "grimmory")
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
      sops.secrets.dnsblockd_ca_cert.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.templates."gatus-env".content = "";
      # The service's ONE secret (modules/nixos/services/sops.nix declares
      # it on real hosts, gated on the service): the module passes only its
      # path to nixpkgs, so the fixture value is never read.
      sops.secrets.grimmory_db_password.sopsFile = ./fixtures/sops-fixture.yaml;
      sops.secrets.grimmory_admin_password.sopsFile = ./fixtures/sops-fixture.yaml;
    }
  ];

  evalConfig =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = baseModules ++ [ { system.stateVersion = "26.11"; } ] ++ extra;
    }).config;

  enabled = evalConfig [ { services.grimmory.enable = true; } ];
  disabled = evalConfig [ ];
  pretty = lib.generators.toPretty { };

  entry = enabled.services.integration.grimmory or null;
  cfg = enabled.services.grimmory;
  vhost = enabled.services.caddy.virtualHosts."grimmory.home.lan".extraConfig or "";
  vhostText = builtins.unsafeDiscardStringContext vhost;
  gatusAll = enabled.services.gatus.settings.endpoints;
  isGrimmoryCheck = ep: ep.name == "Grimmory" || ep.name == "Grimmory vHost";
  grimmoryChecks = lib.filter isGrimmoryCheck gatusAll;
  extraChecks = lib.filter isGrimmoryCheck enabled.services.gatus-config.extraEndpoints;
  loopCheck = lib.findFirst (ep: ep.name == "Grimmory") null gatusAll;
  vhostCheck = lib.findFirst (ep: ep.name == "Grimmory vHost") null gatusAll;
  tile = lib.findFirst (t: t.name == "Grimmory") null enabled.services.papdashboard.extraTiles;
  tileCount = builtins.length (
    lib.filter (t: t.name == "Grimmory") enabled.services.papdashboard.extraTiles
  );
  tileIcon =
    if tile == null then null else toString enabled.services.papdashboard.extraIcons.${tile.icon} or "";
  brandMark = toString ../assets/grimmory.svg;

  secretPath = enabled.sops.secrets.grimmory_db_password.path;
  adminSecretPath = enabled.sops.secrets.grimmory_admin_password.path;
  dnsblockdCaPath = enabled.sops.secrets.dnsblockd_ca_cert.path;
  truststoreFile = "/var/lib/grimmory/truststore/cacerts";
  appUnit = enabled.systemd.services.grimmory or null;
  appSc = appUnit.serviceConfig;
  # systemd's list-valued keys: nixpkgs hands a scalar through as one
  # string, so a single ExecStartPre reads as a string, not a list.
  execStartPre =
    if builtins.isList appSc.ExecStartPre then appSc.ExecStartPre else [ appSc.ExecStartPre ];
  backupUnit = enabled.systemd.services.grimmory-backup or null;
  backupSc = backupUnit.serviceConfig;
  timer = enabled.systemd.timers.grimmory-backup or null;
  provisionUnit = enabled.systemd.services.grimmory-provision or null;
  provisionSc = provisionUnit.serviceConfig;
  provisionTimer = enabled.systemd.timers.grimmory-provision or null;
  poolUnits = map (n: enabled.systemd.services.${n} or null) [
    "grimmory-books-dir"
    "grimmory-bookdrop-dir"
    "grimmory-backup-dir"
  ];
  booksUnit = lib.head poolUnits;
  bookdropUnit = lib.elemAt poolUnits 1;
  backupDirUnit = lib.elemAt poolUnits 2;

  # Every systemd unit-shaped namespace (the knowledge-graph helper): the
  # first five are attrsets keyed by unit name; mounts is a list of unit
  # definitions (its name is the mount point).
  unitNames =
    c:
    lib.concatLists (
      map (kind: builtins.attrNames c.systemd.${kind}) [
        "services"
        "timers"
        "paths"
        "sockets"
        "slices"
      ]
    )
    ++ map (mount: mount.where or "") c.systemd.mounts;
  grimmoryUnits = c: builtins.filter (name: lib.hasPrefix "grimmory" name) (unitNames c);

  integrationFailures =
    c: builtins.filter (a: !a.assertion && lib.hasPrefix "integration:" a.message) c.assertions;

  # The assertions owned by the module under test and by the consumers its
  # entry reaches (the timer self-pin; caddy renders the vHost, gatus-config
  # validates the alert texts and endpoint names). Two classes are left out
  # on purpose: base-NixOS assertions (fileSystems root, bootloader, the sops
  # key source) trip in this minimal eval, and caddy's blind-spot assertion
  # names the hand-written auth/dnsblock/seo/tasks vHosts whose registry
  # entries come from modules this fixture does not load.
  serviceFailures =
    let
      owned = [
        "grimmory"
        "caddy"
        "gatus"
        "catalog:"
        "papdashboard"
        "backup"
        "system-health"
      ];
      # The message of an assertion, context-free (the texts quote paths).
      text = a: builtins.unsafeDiscardStringContext a.message;
      isOwned = a: builtins.any (p: lib.hasPrefix p (text a)) owned;
    in
    builtins.filter (
      a:
      !a.assertion
      && isOwned a
      && !(lib.hasPrefix "caddy: vHost subdomain(s) with no services.integration entry" (text a))
    ) enabled.assertions;

  # Disabled host + the one line that enables the service: what the module
  # itself contributes to the registry.
  addedEntries = builtins.attrNames (
    builtins.removeAttrs enabled.services.integration (builtins.attrNames disabled.services.integration)
  );

  # The body of every pat() in a condition list (the monitoring.md escape
  # rules: no ? and no + inside the pattern, filepath.Match reads both as
  # a one-character class and a quantifier).
  patBodies =
    conditions:
    lib.flatten (
      map (
        c:
        lib.optionals (lib.hasInfix "pat(" c) [
          (lib.head (lib.match ".*pat\\((.*)\\).*" c))
        ]
      ) conditions
    );

  # Negative case: the registry's DNS-consistency assertion must see this
  # module's entry. The module sets the subdomain at plain priority, so the
  # override needs mkForce.
  unregisteredFires =
    let
      moved = evalConfig [
        { services.grimmory.enable = true; }
        { services.integration.grimmory.subdomain = lib.mkForce "ghost-zone"; }
      ];
    in
    builtins.any (a: lib.hasInfix "ghost-zone" (builtins.unsafeDiscardStringContext a.message)) (
      integrationFailures moved
    );

  cases = [
    {
      name = "one-registry-entry";
      msg = "the module must add exactly the registry entry grimmory, got: ${pretty addedEntries}";
      ok = addedEntries == [ "grimmory" ] && entry != null;
    }
    {
      name = "subdomain-and-port";
      msg = "subdomain must be grimmory on port ${toString ports.grimmory}, got: ${
        pretty {
          subdomain = entry.subdomain or "no entry";
          port = entry.port or "no entry";
        }
      }";
      ok =
        entry != null
        && entry.subdomain == "grimmory"
        && entry.port == 8130
        && ports.grimmory == 8130
        && builtins.elem "grimmory" dnsLocal;
    }
    {
      name = "layer-plain-with-pocket-id-oidc";
      msg = "vHost.layer must stay plain and carry the Pocket ID public PKCE client (callback https://grimmory.home.lan/oauth2-callback), got: ${
        pretty {
          layer = entry.vHost.layer or "no entry";
          lanOnly = entry.vHost.lanOnly or "no entry";
          oidc = entry.oidc or "no entry";
        }
      }";
      ok =
        entry != null
        && entry.vHost.layer == "plain"
        && !entry.vHost.lanOnly
        && entry.oidc != null
        && entry.oidc.name == "Grimmory"
        && entry.oidc.clientId == "grimmory"
        && entry.oidc.launchURL == "https://grimmory.home.lan"
        && entry.oidc.callbackURLs == [ "https://grimmory.home.lan/oauth2-callback" ]
        && entry.oidc.pkceEnabled == true
        && entry.oidc.isPublic == true
        && entry.unit == null;
    }
    {
      name = "monitored-and-backup-entry";
      msg = "the entry must be monitored and carry the nightly-dump freshness entry (25 h), got: ${
        pretty {
          monitored = entry.monitored or "no entry";
          backup = entry.backup or "no entry";
        }
      }";
      ok =
        entry != null
        && entry.monitored == true
        &&
          entry.backup == {
            directory = backupDir;
            filePattern = "grimmory-*.sql.gz";
            maxAgeHours = 25;
          };
    }
    {
      name = "registry-fan-out-seams";
      msg = "the entry must reach the caddy-config, backup-coordination and system-health seams (loaded, not enabled), got: ${
        pretty {
          caddy = enabled.services.caddy-config.extraVHosts.grimmory or "no vHost";
          backups = builtins.attrNames enabled.services.backup-coordination.backups;
          monitored = enabled.services.system-health.extraMonitoredServices;
        }
      }";
      ok =
        entry != null
        && enabled.services.caddy-config.extraVHosts ? grimmory
        && enabled.services.caddy-config.extraVHosts.grimmory.port == 8130
        && enabled.services.caddy-config.extraVHosts.grimmory.layer == "plain"
        && (enabled.services.backup-coordination.backups ? grimmory)
        && enabled.services.backup-coordination.backups.grimmory.directory == backupDir
        && enabled.services.backup-coordination.backups.grimmory.filePattern == "grimmory-*.sql.gz"
        && enabled.services.backup-coordination.backups.grimmory.maxAgeHours == 25
        && builtins.elem "grimmory" enabled.services.system-health.extraMonitoredServices
        && !(disabled.services.backup-coordination.backups ? grimmory)
        && !(builtins.elem "grimmory" disabled.services.system-health.extraMonitoredServices);
    }
    {
      name = "caddy-plain-reverse-proxy-no-forward-auth";
      msg = "grimmory.home.lan must be a plain reverse_proxy to the loopback port with no forward_auth, got: ${vhostText}";
      ok =
        lib.hasInfix "reverse_proxy localhost:${toString ports.grimmory} {" vhostText
        && lib.hasInfix "# proxy-port:${toString ports.grimmory}" vhostText
        && !lib.hasInfix "forward_auth" vhostText
        && !lib.hasInfix "@outside" vhostText
        # One proxy target only: the nixpkgs module's own caddy vHost
        # (services.grimmory.caddy) stays off, so no second upstream.
        &&
          builtins.length (lib.filter (l: lib.hasInfix "reverse_proxy" l) (lib.splitString "\n" vhostText))
          == 1
        && !cfg.caddy.enable
        && !cfg.nginx.enable;
    }
    {
      name = "gatus-exactly-two-checks";
      msg = "exactly two Gatus checks named Grimmory and Grimmory vHost must ride the seam and the full pipeline, got ${toString (builtins.length grimmoryChecks)}: ${
        pretty (map (ep: ep.name) grimmoryChecks)
      }";
      ok =
        builtins.length grimmoryChecks == 2
        && builtins.length extraChecks == 2
        &&
          (map (ep: ep.name) grimmoryChecks) == [
            "Grimmory"
            "Grimmory vHost"
          ]
        && loopCheck.group == "Media"
        && vhostCheck.group == "Media"
        && builtins.all (ep: ep.tags or [ ] == [ ]) grimmoryChecks;
    }
    {
      name = "gatus-loopback-check";
      msg = "the loopback check must probe http://127.0.0.1:8130${healthPath} every 30s for status, response time and the app's own liveness body, got: ${
        pretty (if loopCheck == null then { } else lib.removeAttrs loopCheck [ "alerts" ])
      }";
      ok =
        loopCheck != null
        && loopCheck.url == "http://127.0.0.1:${toString ports.grimmory}${healthPath}"
        && loopCheck.interval == "30s"
        &&
          loopCheck.conditions == [
            "[STATUS] == 200"
            "[RESPONSE_TIME] < 1000"
            upPattern
          ];
    }
    {
      name = "gatus-vhost-check";
      msg = "the vHost check must probe https://grimmory.home.lan${healthPath} every 5m for status, response time and the same body, got: ${
        pretty (if vhostCheck == null then { } else lib.removeAttrs vhostCheck [ "alerts" ])
      }";
      ok =
        vhostCheck != null
        && vhostCheck.url == "https://grimmory.home.lan${healthPath}"
        && vhostCheck.interval == "5m"
        &&
          vhostCheck.conditions == [
            "[STATUS] == 200"
            "[RESPONSE_TIME] < 2000"
            upPattern
          ];
    }
    {
      name = "gatus-pat-escape-rules";
      msg = "every pat() body must be *\"status\":\"UP\"* with no ? or + inside (filepath.Match reads both; a broken pattern is a chronic red), got: ${
        pretty (
          map (ep: {
            inherit (ep) name;
            pats = patBodies ep.conditions;
          }) grimmoryChecks
        )
      }";
      ok =
        builtins.length grimmoryChecks == 2
        && builtins.all (
          ep:
          patBodies ep.conditions == [ "*\"status\":\"UP\"*" ]
          && builtins.all (b: !lib.hasInfix "?" b && !lib.hasInfix "+" b) (patBodies ep.conditions)
        ) grimmoryChecks;
    }
    {
      name = "gatus-alerts";
      msg = "each check must carry ONE Discord alert, the module's own text (naming what to check and the runbook), with no double quote or backslash (Gatus refuses such a config whole), got: ${
        pretty (map (ep: { inherit (ep) name alerts; }) grimmoryChecks)
      }";
      ok =
        entry != null
        && builtins.length entry.checks == 2
        && loopCheck != null
        && vhostCheck != null
        && builtins.length loopCheck.alerts == 1
        && builtins.length vhostCheck.alerts == 1
        && (lib.head loopCheck.alerts).type == "discord"
        && (lib.head loopCheck.alerts).description == (lib.head entry.checks).alert
        && (lib.head vhostCheck.alerts).description == (lib.elemAt entry.checks 1).alert
        && builtins.all (
          c:
          c.alert != null
          && c.alert != ""
          && lib.hasInfix "docs/services/grimmory.md" c.alert
          && !lib.hasInfix "\"" c.alert
          && !lib.hasInfix "\\" c.alert
        ) entry.checks;
    }
    {
      name = "dashboard-tile";
      msg = "exactly one tile named Grimmory under Media linking https://grimmory.home.lan, got ${toString tileCount} named, first: ${
        pretty (if tile == null then { } else lib.removeAttrs tile [ "outPath" ])
      }";
      ok =
        tile != null
        && tileCount == 1
        && tile.href == "https://grimmory.home.lan"
        && tile.group == "Media"
        && tile.description == "Ebook library (Kanyu)"
        && tile.icon == "grimmory.svg";
    }
    {
      name = "dashboard-tile-icon-is-the-brand-mark";
      msg = "the tile's icon name must be registered in the icon pack with the existing assets/grimmory.svg file, got: ${tileIcon}";
      ok =
        tileIcon != null
        && tileIcon != ""
        && tileIcon == brandMark
        && lib.hasSuffix "/assets/grimmory.svg" tileIcon
        && builtins.pathExists tileIcon
        && lib.hasInfix "<svg" (builtins.readFile ../assets/grimmory.svg)
        && (enabled.services.papdashboard.extraIcons."grimmory.svg" or null) != null;
    }
    {
      name = "catalog-row-unconditional";
      msg = "services.catalog.grimmory must carry subdomain, port and healthPath on BOTH hosts (the platform truth outlives a disabled host), got enabled: ${
        pretty (enabled.services.catalog.grimmory or { })
      }, disabled: ${pretty (disabled.services.catalog.grimmory or { })}";
      ok =
        (enabled.services.catalog ? grimmory)
        && (disabled.services.catalog ? grimmory)
        && enabled.services.catalog.grimmory.subdomain == "grimmory"
        && enabled.services.catalog.grimmory.port == 8130
        && enabled.services.catalog.grimmory.healthPath == healthPath
        && enabled.services.catalog.grimmory.description != ""
        && disabled.services.catalog.grimmory == enabled.services.catalog.grimmory;
    }
    {
      name = "service-config-loopback-and-database";
      msg = "the service must bind 127.0.0.1:8130 with a locally created MariaDB database grimmory/user grimmory on 127.0.0.1:3306 and the pinned posture env, got: ${
        pretty {
          inherit (cfg)
            host
            port
            stateDir
            booksDir
            bookdropDir
            ;
          database = lib.removeAttrs cfg.database [ "passwordFile" ];
          environment = cfg.environment;
        }
      }";
      ok =
        cfg.host == "127.0.0.1"
        && cfg.port == 8130
        && cfg.stateDir == "/var/lib/grimmory"
        && cfg.booksDir == booksDir
        && cfg.bookdropDir == bookdropDir
        && cfg.database.createLocally == true
        && cfg.database.name == "grimmory"
        && cfg.database.user == "grimmory"
        && cfg.database.host == "127.0.0.1"
        && cfg.database.port == 3306
        && ports.mysql == 3306
        && cfg.environment.SERVER_ADDRESS == "127.0.0.1"
        && cfg.environment.BOOKLORE_PORT == "8130"
        && cfg.environment.APP_PATH_CONFIG == "/var/lib/grimmory"
        && cfg.environment.APP_BOOKDROP_FOLDER == bookdropDir
        && cfg.environment.DATABASE_HOST == "127.0.0.1"
        && cfg.environment.DATABASE_PORT == "3306"
        && cfg.environment.API_DOCS_ENABLED == "false"
        && cfg.environment.OIDC_ALLOW_UNSAFE_HOSTS == "true"
        && cfg.environment.SPRING_THREADS_VIRTUAL_ENABLED == "false"
        && cfg.environment.SERVER_TOMCAT_THREADS_MAX == "200"
        && lib.hasInfix "-Djavax.net.ssl.trustStore=${truststoreFile}" cfg.environment.JAVA_TOOL_OPTIONS
        && lib.hasInfix "trustStorePassword=changeit" cfg.environment.JAVA_TOOL_OPTIONS
        && !(cfg.environment ? FORCE_DISABLE_OIDC)
        && !(cfg.environment ? DATABASE_PASSWORD)
        && !(cfg.environment ? TZ);
    }
    {
      name = "mariadb-enabled-loopback-only";
      msg = "createLocally must enable MariaDB with the database and user, bound to the loopback address, got: ${
        pretty {
          enable = enabled.services.mysql.enable;
          bind = enabled.services.mysql.settings.mysqld.bind-address or "unset";
          databases = enabled.services.mysql.ensureDatabases;
          users = map (u: u.name) enabled.services.mysql.ensureUsers;
        }
      }";
      ok =
        enabled.services.mysql.enable == true
        && enabled.services.mysql.settings.mysqld.bind-address == "127.0.0.1"
        && enabled.services.mysql.ensureDatabases == [ "grimmory" ]
        &&
          enabled.services.mysql.ensureUsers == [
            {
              name = "grimmory";
              ensurePermissions = {
                "grimmory.*" = "ALL PRIVILEGES";
              };
            }
          ]
        && !disabled.services.mysql.enable;
    }
    {
      name = "app-unit-exists-with-start-limits";
      msg = "grimmory.service must exist on the enabled host with the 5/300 start limit, alert routing and the 2G ceiling, got: ${
        pretty {
          exists = appUnit != null;
          onFailure = appUnit.onFailure or [ ];
          startLimitBurst = appUnit.startLimitBurst or null;
          startLimitIntervalSec = appUnit.startLimitIntervalSec or null;
          memoryMax = appSc.MemoryMax or null;
          memoryHigh = appSc.MemoryHigh or null;
          wantedBy = appUnit.wantedBy or [ ];
          user = appSc.User or null;
          restart = appSc.Restart or null;
        }
      }";
      ok =
        appUnit != null
        && appUnit.wantedBy == [ "multi-user.target" ]
        && appUnit.onFailure == [ "notify-failure@%n.service" ]
        && appUnit.startLimitBurst == 5
        && appUnit.startLimitIntervalSec == 300
        && appSc.MemoryMax == "2G"
        && appSc.MemoryHigh == toString (2 * 1024 * 1024 * 1024 * 4 / 5)
        && appSc.User == "grimmory"
        && appSc.Group == "grimmory"
        && appSc.StateDirectory == "grimmory"
        && enabled.users.users.grimmory.isSystemUser
        && enabled.users.groups ? grimmory;
    }
    {
      name = "app-unit-pool-mount-gate";
      msg = "the app unit must be gated on the pool mount and ordered after the two pool-leaf creators, with both leaves writable and the background IO tier, got: ${
        pretty {
          requiresMountsFor = appUnit.unitConfig.RequiresMountsFor or [ ];
          inherit (appUnit) after wants;
          readWritePaths = appSc.ReadWritePaths or [ ];
          io = {
            class = appSc.IOSchedulingClass or null;
            priority = appSc.IOSchedulingPriority or null;
          };
        }
      }";
      ok =
        appUnit != null
        && appUnit.unitConfig.RequiresMountsFor == [ "/mnt/pool" ]
        && builtins.all (u: builtins.elem u appUnit.after) [
          "grimmory-books-dir.service"
          "grimmory-bookdrop-dir.service"
          "mysql.service"
        ]
        && builtins.all (u: builtins.elem u appUnit.wants) [
          "grimmory-books-dir.service"
          "grimmory-bookdrop-dir.service"
        ]
        && builtins.elem booksDir appSc.ReadWritePaths
        && builtins.elem bookdropDir appSc.ReadWritePaths
        && appSc.IOSchedulingClass == "best-effort"
        && appSc.IOSchedulingPriority == 6;
    }
    {
      name = "app-unit-password-by-credential-only";
      msg = "the DB password must reach the app as a LoadCredential from the sops path (never a value in unit text), and the ExecStartPre must be nixpkgs' root password setter, got: ${
        pretty {
          inherit (appSc) LoadCredential;
          execStartPre = execStartPre;
          environmentKeys = builtins.attrNames appUnit.environment;
        }
      }";
      ok =
        appUnit != null
        && secretPath == "/run/secrets/grimmory_db_password"
        && cfg.database.passwordFile == secretPath
        &&
          appSc.LoadCredential == [
            "db-password:${secretPath}"
            "dnsblockd-ca:${dnsblockdCaPath}"
          ]
        && dnsblockdCaPath == "/run/secrets/dnsblockd_ca_cert"
        && (appSc.Environment or [ ]) == [ ]
        && builtins.length execStartPre == 2
        && builtins.any (p: lib.hasPrefix "+" p && lib.hasSuffix "-update-grimmory-password" p) execStartPre
        && builtins.any (
          p: !lib.hasPrefix "+" p && lib.hasSuffix "-grimmory-oidc-truststore" p
        ) execStartPre
        && builtins.all (v: !lib.hasInfix "PASSWORD" v) (builtins.attrValues appUnit.environment);
    }
    {
      name = "pool-dir-units";
      msg = "the three pool-leaf creators must be mount-gated root oneshots (multi-user-wanted, RemainAfterExit, the mount root as their write path) creating the right leaves with the right ownership and the background IO tier, got: ${
        pretty (
          map (
            u:
            if u == null then
              null
            else
              {
                inherit (u) script wantedBy;
                type = u.serviceConfig.Type;
                remain = u.serviceConfig.RemainAfterExit;
                mounts = u.unitConfig.RequiresMountsFor;
                write = u.serviceConfig.ReadWritePaths;
                caps = u.serviceConfig.CapabilityBoundingSet;
                memoryMax = u.serviceConfig.MemoryMax;
              }
          ) poolUnits
        )
      }";
      ok =
        builtins.all (u: u != null) poolUnits
        &&
          booksUnit.script
          == "mkdir -p ${booksDir}\nchown grimmory:grimmory ${booksDir}\nchmod 0750 ${booksDir}"
        &&
          bookdropUnit.script
          == "mkdir -p ${bookdropDir}\nchown grimmory:grimmory ${bookdropDir}\nchmod 0750 ${bookdropDir}"
        && backupDirUnit.script == "mkdir -p ${backupDir}\nchmod 0755 ${backupDir}"
        && builtins.all (
          u:
          u != null
          && u.wantedBy == [ "multi-user.target" ]
          && u.unitConfig.RequiresMountsFor == [ "/mnt/pool" ]
          && u.serviceConfig.Type == "oneshot"
          && u.serviceConfig.RemainAfterExit == true
          && u.serviceConfig.User == "root"
          && u.serviceConfig.ReadWritePaths == [ "/mnt/pool" ]
          && u.serviceConfig.MemoryMax == "128M"
          && u.serviceConfig.IOSchedulingClass == "best-effort"
          && u.serviceConfig.IOSchedulingPriority == 6
        ) poolUnits
        # chown to the service user needs the three capabilities; the
        # root-owned backup leaf needs none.
        && booksUnit.serviceConfig.CapabilityBoundingSet == "CAP_CHOWN CAP_FOWNER CAP_DAC_OVERRIDE"
        && bookdropUnit.serviceConfig.CapabilityBoundingSet == "CAP_CHOWN CAP_FOWNER CAP_DAC_OVERRIDE"
        && backupDirUnit.serviceConfig.CapabilityBoundingSet == "";
    }
    {
      name = "mysql-unit-exists-with-db-tier";
      msg = "MariaDB must arrive through this service (the nixpkgs unit) with the database IO tier, got: ${
        pretty {
          exists = enabled.systemd.services ? mysql;
          io = {
            class = enabled.systemd.services.mysql.serviceConfig.IOSchedulingClass or null;
            priority = enabled.systemd.services.mysql.serviceConfig.IOSchedulingPriority or null;
          };
        }
      }";
      ok =
        enabled.systemd.services ? mysql
        && enabled.systemd.services.mysql.serviceConfig.IOSchedulingClass == "best-effort"
        && enabled.systemd.services.mysql.serviceConfig.IOSchedulingPriority == 5;
    }
    {
      name = "backup-unit-mount-gate-and-ordering";
      msg = "grimmory-backup must be a root oneshot gated on the backup dir, ordered after MariaDB, the app and the backup-dir creator, with the 5/300 start limit, alert routing, the dir as its only write path and no credential or env, got: ${
        pretty {
          inherit (backupUnit)
            after
            wants
            wantedBy
            environment
            startLimitBurst
            startLimitIntervalSec
            onFailure
            ;
          execStart = toString (backupSc.ExecStart or "");
          execStartType = builtins.typeOf backupSc.ExecStart;
          mounts = backupUnit.unitConfig.RequiresMountsFor;
          type = backupSc.Type;
          user = backupSc.User or "root (implicit)";
          write = backupSc.ReadWritePaths;
          credentials = backupSc.LoadCredential or [ ];
          env = backupSc.Environment or [ ];
        }
      }";
      ok =
        backupUnit != null
        && backupUnit.unitConfig.RequiresMountsFor == [ backupDir ]
        && builtins.all (u: builtins.elem u backupUnit.after) [
          "mysql.service"
          "grimmory.service"
          "grimmory-backup-dir.service"
        ]
        && builtins.all (u: builtins.elem u backupUnit.wants) [
          "grimmory-backup-dir.service"
          "mysql.service"
        ]
        && backupUnit.startLimitBurst == 5
        && backupUnit.startLimitIntervalSec == 300
        && backupUnit.onFailure == [ "notify-failure@%n.service" ]
        && backupUnit.wantedBy == [ ]
        && backupSc.Type == "oneshot"
        && (backupSc.User or "root") == "root"
        && backupSc.ReadWritePaths == [ backupDir ]
        && (backupSc.LoadCredential or [ ]) == [ ]
        && (backupSc.Environment or [ ]) == [ ]
        && builtins.all (v: !lib.hasInfix "PASSWORD" v) (builtins.attrValues backupUnit.environment)
        && lib.hasSuffix "-grimmory-backup" (toString backupSc.ExecStart);
    }
    {
      name = "backup-timer-0330-with-boot-trigger";
      msg = "grimmory-backup.timer must fire nightly at 03:30, persist across downtime, sit 10 min after boot (the miniflux 2026-12-01 lesson the module pins by its own assertion) and order after the pool mount, got: ${
        pretty (
          if timer == null then
            { }
          else
            {
              inherit (timer) wantedBy after;
              inherit (timer.timerConfig)
                OnCalendar
                OnBootSec
                RandomizedDelaySec
                Persistent
                ;
            }
        )
      }";
      ok =
        timer != null
        && timer.wantedBy == [ "timers.target" ]
        && timer.after == [ "mnt-pool.mount" ]
        && timer.timerConfig.OnCalendar == "*-*-* 03:30:00"
        && timer.timerConfig.RandomizedDelaySec == "10min"
        && timer.timerConfig.Persistent == true
        && timer.timerConfig.OnBootSec == "10min";
    }
    {
      name = "provision-unit-converges-pocket-id";
      msg = "grimmory-provision must be a loopback-API oneshot that reads the admin password as a LoadCredential and follows grimmory + Pocket ID, with the timer trigger below it, got: ${
        pretty {
          exists = provisionUnit != null;
          after = provisionUnit.after or [ ];
          wants = provisionUnit.wants or [ ];
          type = provisionSc.Type or null;
          remain = provisionSc.RemainAfterExit or null;
          credentials = provisionSc.LoadCredential or [ ];
          timeout = provisionSc.TimeoutStartSec or null;
          execStart = provisionSc.ExecStart or null;
          timer = provisionTimer.timerConfig or null;
        }
      }";
      ok =
        provisionUnit != null
        &&
          provisionUnit.after == [
            "grimmory.service"
            "pocket-id.service"
          ]
        &&
          provisionUnit.wants == [
            "grimmory.service"
            "pocket-id.service"
          ]
        && provisionUnit.wantedBy == [ ]
        && provisionSc.Type == "oneshot"
        && provisionSc.RemainAfterExit == true
        && provisionSc.LoadCredential == [ "admin-password:${adminSecretPath}" ]
        && adminSecretPath == "/run/secrets/grimmory_admin_password"
        && provisionSc.TimeoutStartSec == "10min"
        && lib.hasSuffix "/grimmory-provision" (toString provisionSc.ExecStart)
        && provisionSc.IOSchedulingClass == "best-effort"
        && provisionSc.IOSchedulingPriority == 6
        && provisionTimer != null
        && provisionTimer.wantedBy == [ "timers.target" ]
        && provisionTimer.timerConfig.OnBootSec == "2min"
        && !(disabled.systemd.services ? grimmory-provision)
        && !(disabled.systemd.timers ? grimmory-provision);
    }
    {
      name = "disabled-host-runs-nothing";
      msg = "with the service disabled there must be no registry entry, vHost, Gatus check, tile, icon, systemd unit or timer of the service, and no MariaDB, got: ${
        pretty {
          units = grimmoryUnits disabled;
          entry = disabled.services.integration ? grimmory;
          vhost = disabled.services.caddy.virtualHosts ? "grimmory.home.lan";
          checks = map (ep: ep.name) (
            lib.filter (ep: lib.hasPrefix "Grimmory" ep.name) disabled.services.gatus.settings.endpoints
          );
          tiles = map (t: t.name) (
            lib.filter (t: t.name == "Grimmory") disabled.services.papdashboard.extraTiles
          );
          icon = disabled.services.papdashboard.extraIcons ? "grimmory.svg";
          mysql = disabled.systemd.services ? mysql;
        }
      }";
      ok =
        !(disabled.services.integration ? grimmory)
        && !(disabled.services.caddy.virtualHosts ? "grimmory.home.lan")
        && !(disabled.services.caddy-config.extraVHosts ? grimmory)
        && !(builtins.any (ep: lib.hasPrefix "Grimmory" ep.name) disabled.services.gatus.settings.endpoints)
        && !(builtins.any (
          ep: lib.hasPrefix "Grimmory" ep.name
        ) disabled.services.gatus-config.extraEndpoints)
        && !(builtins.any (t: t.name == "Grimmory") disabled.services.papdashboard.extraTiles)
        && !(disabled.services.papdashboard.extraIcons ? "grimmory.svg")
        && grimmoryUnits disabled == [ ]
        && !(disabled.systemd.services ? mysql)
        && !(disabled.users.users ? grimmory)
        && disabled.services.mysql.ensureDatabases == [ ];
    }
    {
      # Branch distinctness: the two hosts differ in resolved VALUES, so a
      # case that ignored services.grimmory.enable could not pass both
      # branches.
      name = "branches-distinct";
      msg = "the enabled and disabled hosts must resolve to different configurations";
      ok =
        enabled.services.grimmory.enable != disabled.services.grimmory.enable
        && vhost != (disabled.services.caddy.virtualHosts."grimmory.home.lan".extraConfig or "")
        && (enabled.systemd.services ? grimmory) != (disabled.systemd.services ? grimmory)
        && (enabled.services.integration ? grimmory) != (disabled.services.integration ? grimmory);
    }
    {
      name = "no-failing-integration-assertions";
      msg = "the enabled host must pass every integration assertion, failed: ${
        lib.concatMapStrings (a: a.message + "; ") (integrationFailures enabled)
      }";
      ok = integrationFailures enabled == [ ] && integrationFailures disabled == [ ];
    }
    {
      name = "no-failing-service-assertions";
      msg = "the enabled host must pass every assertion of the module under test and its direct consumers (the timer self-pin, caddy, gatus), failed: ${
        lib.concatMapStrings (a: builtins.unsafeDiscardStringContext a.message + "; ") serviceFailures
      }";
      ok = serviceFailures == [ ];
    }
  ];

  failed = builtins.filter (c: !c.ok) cases;
  okLines = lib.concatStringsSep "\n" (map (c: "OK   ${c.name}") cases) + "\n";
  # Failure messages quote store paths (the vHost text, the units); the
  # report derivation only prints them, so the context is dropped.
  report = builtins.unsafeDiscardStringContext (
    "grimmory eval test FAILED: ${toString (builtins.length failed)} of"
    + " ${toString (builtins.length cases)} cases\n"
    + lib.concatMapStrings (c: "FAIL ${c.name}: ${c.msg}\n") failed
  );
in
if failed != [ ] then
  pkgs.runCommand "grimmory-eval-test"
    {
      inherit report;
      passAsFile = [ "report" ];
    }
    ''
      cat "$reportPath"
      exit 1
    ''
else if !unregisteredFires then
  pkgs.runCommand "grimmory-eval-test" { } ''
    echo "grimmory eval test FAILED: the DNS-consistency assertion did not fire for the moved subdomain ghost-zone"
    exit 1
  ''
else
  pkgs.runCommand "grimmory-eval-test"
    {
      inherit okLines;
      # The REAL dump script the unit runs (a store text file): read at
      # build time from the realised artifact, never through an eval-time
      # build. It is the unit's ExecStart, so a drift of the script moves
      # this input and the check with it.
      script = enabled.systemd.services.grimmory-backup.serviceConfig.ExecStart;
      provisionScript = enabled.systemd.services.grimmory-provision.serviceConfig.ExecStart;
      passAsFile = [ "okLines" ];
    }
    ''
      # Dump binary from the MariaDB package, the database it dumps, the
      # atomic tmp-then-mv and the 14-day retention (the runbook contract).
      grep -q 'bin/mariadb-dump' "$script" || {
        echo "FAIL backup-script: $script does not call mariadb-dump"
        exit 1
      }
      grep -q -- '--databases grimmory' "$script" || {
        echo "FAIL backup-script: $script does not dump the grimmory database"
        exit 1
      }
      grep -q -- '-mtime +14 -delete' "$script" || {
        echo "FAIL backup-script: $script lost the 14-day retention"
        exit 1
      }
      # gzip by store path, never bare: the PATH of a system unit holds
      # coreutils, findutils, grep, sed and systemd alone, and the first
      # live run died `gzip: command not found` (127) with no dump
      # (2026-12-29, the Backup Freshness page). The module's own assertion
      # reads every command; this reads the artifact the unit runs.
      grep -q '/bin/gzip -c' "$script" || {
        echo "FAIL backup-script: $script does not gzip through a store path"
        exit 1
      }
      if grep -qE '(^|[^/])gzip -c' "$script"; then
        echo "FAIL backup-script: $script names gzip bare (resolved through the unit PATH)"
        exit 1
      fi
      # Peer auth over the unix socket: no password anywhere in the script
      # (the service's password secret is a LoadCredential of the app unit
      # alone; the sops file and its value are never referenced here).
      if grep -i -q 'password' "$script"; then
        echo "FAIL backup-script: $script mentions a password"
        exit 1
      fi
      # Provisioner contract: loopback only, never prints or takes the admin
      # password as an argument, and converges setup + OIDC force-only.
      grep -q 'http://127.0.0.1:8130' "$provisionScript" || {
        echo "FAIL provision-script: $provisionScript does not target the loopback API"
        exit 1
      }
      grep -q 'CREDENTIALS_DIRECTORY' "$provisionScript" || {
        echo "FAIL provision-script: $provisionScript does not read the credential dir"
        exit 1
      }
      grep -q 'OIDC_FORCE_ONLY_MODE' "$provisionScript" || {
        echo "FAIL provision-script: $provisionScript does not enable OIDC force-only mode"
        exit 1
      }
      grep -q 'api/v1/setup' "$provisionScript" || {
        echo "FAIL provision-script: $provisionScript does not bootstrap the local admin"
        exit 1
      }
      grep -q '/mnt/pool/services/audible/books' "$provisionScript" || {
        echo "FAIL provision-script: $provisionScript does not import the Audiblesync archive"
        exit 1
      }
      grep -q 'AUDIOBOOK' "$provisionScript" || {
        echo "FAIL provision-script: $provisionScript does not create an AUDIOBOOK-only library"
        exit 1
      }
      grep -q 'assignedLibraries' "$provisionScript" || {
        echo "FAIL provision-script: $provisionScript does not map the admin to its libraries"
        exit 1
      }
      cat "$okLinesPath"
      echo "OK   backup-script-dumps-with-mariadb-dump-no-password"
      echo "OK   backup-script-gzip-by-store-path"
      echo "OK   provision-script-bootstraps-admin-and-forces-pocket-id"
      echo "OK   provision-script-imports-audiblesync-and-maps-admin"
      echo "grimmory eval test: all ${toString (builtins.length cases)} cases OK, DNS gate fires on a moved subdomain"
      touch $out
    ''
