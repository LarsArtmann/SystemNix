# Pins for broadwell's configuration (pure eval, no VM; 2026-12-11).
#
# systems/broadwell-modules.nix builds ONE host out of one platform module:
#
#   nixosConfigurations.broadwell   the installed laptop: the desktop and the
#                                   crush parity set
#
# There is no install image for this host (it is installed from the stock NixOS
# installer), so unlike kaby nothing here compares two hosts. What is pinned
# instead: the installed configuration's own shape (DNS record, the static
# wired profile, the two labelled partitions, the desktop, key-only accounts),
# the AI route (the box holds no provider key: the ai-meter client key, the
# LAN door's URL and the CA that signs it), and the rule that decides when
# the client key is declared. That rule is exercised on fixtures in all four
# of its states; the real host is read only as an implication, so the test
# does not flip on the day its age recipient is registered.
#
# And the Forgejo runner (platforms/nixos/broadwell/forgejo-runner.nix,
# 2026-12-16): its shape as pins that are FUNCTIONS of a configuration, each
# asked of the installed one and of one broken on purpose (a pin that stays
# true when its fact is broken proves nothing), the rule that decides when the
# registration token is declared, and the registration leg itself against a
# fake forgejo.
#
# tests/test-broadwell-boot.nix boots the installed profile and proves it
# comes back after a reboot, on the same address. tests/test-broadwell-runner.nix
# boots it beside a Forgejo and lets a job run.
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;

  installed = inputs.self.nixosConfigurations.broadwell.config;

  dnsLocal = import ../platforms/common/dns-local.nix;
  broadwellRecord = dnsLocal.hostRecords.broadwell;
  aiMeterApi = import ../platforms/common/ai-meter-api.nix;

  lan = installed.networking.local;
  lanPrefix = lib.last (lib.splitString "/" lan.subnet);
  lanProfile = installed.networking.networkmanager.ensureProfiles.profiles.broadwell-lan or null;

  armed = installed.broadwell.crush.clientKeyArmed;
  declaredKeys = builtins.attrNames installed.sops.secrets;
  clientKey = "ai-meter-client-key";
  registration = "forgejo-runner-registration";
  # The secret the NetBird client declares while its enrollment key is armed.
  netbirdSetupKey = "netbird_setup_key";
  # The secret the watchdog declares while its webhook file is armed.
  webhookKey = "broadwell-watchdog-webhook";

  # The Forgejo runner as the machine runs it, and its registration leg: the
  # one pre-start line that carries the register script, which names its
  # inputs as arguments (`+<script> <runner binary> <state directory> <token file>`).
  runner = installed.broadwell.forgejoRunner;
  runnerService = config: config.systemd.services."forgejo-runner-broadwell";
  registerLine =
    config:
    builtins.head (
      builtins.filter (line: lib.hasInfix "-forgejo-runner-broadwell-register/bin/" line) (
        lib.toList (runnerService config).serviceConfig.ExecStartPre
      )
    );
  registerScript =
    config: lib.removePrefix "+" (builtins.elemAt (lib.splitString " " (registerLine config)) 0);
  # The lines of a file where the last one wins (nix.conf).
  linesStartingWith =
    prefix: text: builtins.filter (line: lib.hasPrefix prefix line) (lib.splitString "\n" text);

  larsHome = installed.home-manager.users.lars;
  rcText = larsHome.xdg.configFile."crush/crushrc".text;
  crushJson = larsHome.xdg.configFile."crush/crush.json".text;

  # The lid backlight handler as the machine runs it.
  lidBacklight = installed.systemd.services.broadwell-lid-backlight.serviceConfig.ExecStart;

  # The CA the box trusts for the LAN door, as the platform module read it
  # out of the dnsblockd nodes' own trust anchor.
  trustedCertificates = installed.security.pki.certificates;
  dnsblockdCaPem = lib.head trustedCertificates;

  # The lines of the rc that route a provider through the door, and the
  # health gate in front of them, as the test looks for them.
  meteredLine =
    upstream:
    ''provider add ${upstream} --base-url "${installed.broadwell.crush.aiMeterUrl}${aiMeterApi.upstreamPath upstream}" --api-key "$(cat ${installed.broadwell.crush.clientKeyPath})" --disable false'';
  meteredZai = meteredLine "zai";
  meteredGemini = meteredLine "gemini";
  healthGate = ''[ "$(curl -fsS --max-time 3 "${installed.broadwell.crush.aiMeterHealthUrl}" 2>/dev/null)" = '{"status":"ok"}' ]; then'';
  rendererZaiLine = "crush_key zai zai_api_key";

  # The arming rule on fixtures: the `.sops.yaml` text and the encrypted
  # file's text, through the REAL module, which answers with the flag the
  # secret is declared under and with the recipient the deploy script
  # compares the machine's host key with.
  recipient = c: "age1" + lib.concatStringsSep "" (map (_: c) (lib.range 1 58));
  sopsYaml =
    anchor:
    "keys:\n  - &evo-x2 ${recipient "e"}\n"
    + lib.optionalString (anchor != null) "  - &broadwell ${anchor}\n";
  keyFile =
    recipients:
    "sops:\n    age:\n"
    + lib.concatMapStrings (
      r: "        - recipient: ${r}\n          enc: |\n            LS0tCg==\n"
    ) recipients
    + "    mac: ENC[AES256_GCM,data:x]\nclient_key: ENC[AES256_GCM,data:y]\n";
  # The real module over the files a case brings: the `.sops.yaml` text, the
  # client key's text, the registration file's text ("" for a file
  # encrypted for nobody, null for no file at all) and the NetBird setup
  # key's text (null for no file at all).
  evaluated =
    {
      sopsYamlText,
      keyFileText,
      registrationFileText ? null,
      netbirdFileText ? null,
      extra ? [ ],
    }:
    (lib.nixosSystem {
      inherit system;
      modules = [
        {
          _module.args.nix-ssh-config = inputs.nix-ssh-config;
          _module.args.helium = inputs.helium;
        }
        ../platforms/nixos/system/primary-user.nix
        ../platforms/nixos/system/local-network.nix
        ../platforms/nixos/broadwell/default.nix
        {
          system.stateVersion = "27.05";
          broadwell.crush.sopsYaml = pkgs.writeText "sops.yaml" sopsYamlText;
          broadwell.crush.clientKeyFile = pkgs.writeText "ai-meter-broadwell.yaml" keyFileText;
        }
      ]
      ++ lib.optional (registrationFileText != null) {
        broadwell.forgejoRunner.registrationFile = pkgs.writeText "forgejo-runner-broadwell.yaml" registrationFileText;
      }
      ++ lib.optional (registrationFileText == null) { broadwell.forgejoRunner.registrationFile = null; }
      ++ lib.optional (netbirdFileText != null) {
        broadwell.netbird.setupKeyFile = pkgs.writeText "netbird-broadwell.yaml" netbirdFileText;
      }
      ++ extra;
    }).config;
  ruleWith =
    sopsYamlText: keyFileText: (evaluated { inherit sopsYamlText keyFileText; }).broadwell.crush;
  registrationArmedWith =
    sopsYamlText: registrationFileText:
    (evaluated {
      inherit sopsYamlText registrationFileText;
      keyFileText = "";
    }).broadwell.forgejoRunner.registrationArmed;
  armedWith = sopsYamlText: keyFileText: (ruleWith sopsYamlText keyFileText).clientKeyArmed;
  recipientWith = sopsYamlText: keyFileText: (ruleWith sopsYamlText keyFileText).ageRecipient;
  netbirdArmedWith =
    sopsYamlText: netbirdFileText:
    (evaluated {
      inherit sopsYamlText netbirdFileText;
      keyFileText = "";
    }).broadwell.netbird.armed;

  # Every runner pin is a function of a configuration. `cases` asks each one
  # of the installed configuration, and again of one whose fact is broken on
  # purpose (the mutations below): the pin that names the fact must be the one
  # that fails.
  runnerName = "forgejo-runner-broadwell";
  runnerOf = config: config.services.forgejo-runner.instances.broadwell.settings;
  runnerPins = {
    label = config: (runnerOf config).runner.labels == [ "broadwell:host" ];
    capacity = config: (runnerOf config).runner.capacity == 1;
    # The module system adds two lists of its own to a connection
    # (`assertions`, `warnings`): anything else beside the three is a second
    # source for the pair, which v13 refuses.
    connection =
      config:
      let
        connection = (runnerOf config).server.connections.default;
      in
      builtins.attrNames (runnerOf config).server.connections == [ "default" ]
      &&
        builtins.removeAttrs connection [
          "url"
          "uuid"
          "token"
          "assertions"
          "warnings"
        ] == { }
      && connection.url == "https://forgejo.${config.networking.domain}"
      && connection.uuid == "@UUID@"
      && connection.token == "@TOKEN@";
    drain = config: (runnerOf config).runner.shutdown_timeout == "60s";
    journal = config: (runnerOf config).log.level == "debug";
    restart =
      config:
      (runnerService config).serviceConfig.Restart == "always"
      && (runnerService config).serviceConfig.RestartSec == "30s"
      && (runnerService config).serviceConfig.TimeoutStopSec == "120s";
    outsideTheBoot = config: (runnerService config).wantedBy == [ ];
    ensureTimer =
      config:
      config.systemd.timers."${runnerName}-ensure".wantedBy == [ "timers.target" ]
      && config.systemd.timers."${runnerName}-ensure".timerConfig.OnBootSec == "2min"
      && config.systemd.timers."${runnerName}-ensure".timerConfig.OnUnitActiveSec == "1min"
      && config.systemd.timers."${runnerName}-ensure".timerConfig.AccuracySec == "1s";
    # The tools ride the service's own `path`, the list NixOS writes as the
    # unit's PATH. A `path` inside serviceConfig is a key systemd does not
    # know: it logs one line per entry and ignores them, and a job finds no
    # tool (the first deploy, 2026-12-16).
    tools =
      config:
      let
        service = runnerService config;
        names = map (package: package.pname or package.name) service.path;
      in
      !(service.serviceConfig ? path)
      && builtins.all (tool: builtins.elem tool names) [
        "nix"
        "jq"
        "python3"
        "go"
        "git"
        "nodejs"
        "gzip"
        "gnutar"
        # pkgs.gcc is the wrapper that puts the C standard headers on the compile line.
        "gcc-wrapper"
        "curl"
      ];
    caches =
      config:
      let
        service = (runnerService config).serviceConfig;
        root = config.broadwell.forgejoRunner.cacheRoot;
      in
      service.Environment == [
        "GOMODCACHE=${root}/gomodcache"
        "GOCACHE=${root}/gocache"
        "npm_config_cache=${root}/npm"
      ]
      && service.ReadWritePaths == [ root ]
      && service.UMask == "002"
      && service.SupplementaryGroups == [ "forgejo-runner-cache" ]
      # Declared, so that it exists before the unit's namespace is set up.
      && builtins.elem "d ${root} 2770 root forgejo-runner-cache -" config.systemd.tmpfiles.rules;
    memory =
      config:
      (runnerService config).serviceConfig.MemoryMax == "5G"
      && (runnerService config).serviceConfig.MemorySwapMax == "3G";
    # A build through nix is the daemon's, outside the unit's cap: the
    # daemon's own cap is what bounds a CI build.
    daemonCap =
      config:
      let
        daemon = config.systemd.services.nix-daemon.serviceConfig;
      in
      daemon.MemoryHigh or null == "4G"
      && daemon.MemoryMax or null == "5G"
      && daemon.MemorySwapMax or null == "0";
    anonymous = config: (runnerService config).serviceConfig.DynamicUser == true;
    start =
      config:
      lib.toList (runnerService config).serviceConfig.ExecStart == [
        "${config.services.forgejo-runner.package}/bin/${config.services.forgejo-runner.package.meta.mainProgram} daemon --config ${config.broadwell.forgejoRunner.stateDir}/connection-config.yaml"
      ];
    # The three pre-start lines in their order, all root's (`+`): register
    # (once), the clean workspace tree, then the render, which needs the
    # pair. `preStart` is where the module system puts a script FIRST, and
    # it would run as the unit's own user.
    order =
      config:
      let
        lines = lib.toList (runnerService config).serviceConfig.ExecStartPre;
        # The register line is `+<script> <runner binary> <state directory>
        # <token file>`, compared word by word: a whole line with a store
        # path in it is not something to match a pattern against.
        register = lib.splitString " " (builtins.elemAt lines 0);
        runner = config.services.forgejo-runner.package;
      in
      builtins.length lines == 3
      && builtins.length register == 4
      && lib.hasPrefix "+/nix/store/" (builtins.elemAt register 0)
      && lib.hasSuffix "-forgejo-runner-broadwell-register/bin/forgejo-runner-broadwell-register" (
        builtins.elemAt register 0
      )
      && lib.hasSuffix "-${runner.name}/bin/act_runner" (builtins.elemAt register 1)
      && builtins.elemAt register 2 == config.broadwell.forgejoRunner.stateDir
      && builtins.elemAt register 3 == config.broadwell.forgejoRunner.registrationTokenPath
      && lib.hasSuffix "-forgejo-runner-broadwell-clean/bin/forgejo-runner-broadwell-clean" (
        builtins.elemAt lines 1
      )
      && lib.hasSuffix "-forgejo-runner-broadwell-render/bin/forgejo-runner-broadwell-render" (
        builtins.elemAt lines 2
      )
      && builtins.all (line: lib.hasPrefix "+" line) lines
      && (runnerService config).preStart == "";
    # Enabled is not registered. With neither an identity nor a token a
    # start is skipped: the unit is inactive, not failed, and there is no
    # restart loop (the laptop's first day, 2026-12-16: 110 failed starts in
    # two hours).
    skippedWhenUnregistered =
      config:
      # Each with the pipe: a trigger. Two plain conditions are one AND, and
      # then a registered machine, whose token is gone, never starts.
      (runnerService config).unitConfig.ConditionPathExists == [
        "|${config.broadwell.forgejoRunner.stateDir}/.uuid"
        "|${config.broadwell.forgejoRunner.registrationTokenPath}"
      ];
    nixLimits =
      config:
      builtins.length (linesStartingWith "build-max-jobs" config.nix.extraOptions) == 2
      && lib.last (linesStartingWith "build-max-jobs" config.nix.extraOptions) == "build-max-jobs = 1"
      && lib.last (linesStartingWith "cores" config.nix.extraOptions) == "cores = 4";
    storeCap = config: config.nix.settings.max-free == 150 * 1024 * 1024 * 1024;
    trim =
      config:
      let
        service = config.systemd.services."${runnerName}-cache-trim";
        root = config.broadwell.forgejoRunner.cacheRoot;
      in
      config.systemd.timers."${runnerName}-cache-trim".wantedBy == [ "timers.target" ]
      # The root with a trailing `/.`, below the mount (the tree itself,
      # bound into the unit by ReadWritePaths): the shared script refuses the
      # root filesystem as a mount.
      && builtins.elem "CI_CACHE_ROOT=${root}/." service.serviceConfig.Environment
      && builtins.elem "CI_CACHE_MOUNT=${root}" service.serviceConfig.Environment
      && builtins.elem "CI_CACHE_LIMIT_BYTES=${toString config.broadwell.forgejoRunner.cacheLimitBytes}" service.serviceConfig.Environment
      && builtins.elem "CI_CACHE_BUSY_CGROUP=/sys/fs/cgroup/system.slice/${config.broadwell.forgejoRunner.unit}/cgroup.procs" service.serviceConfig.Environment
      && service.serviceConfig.ReadWritePaths == [ root ];
    identity =
      config:
      config.broadwell.forgejoRunner.unit == "${runnerName}.service"
      && config.broadwell.forgejoRunner.stateDir == "/var/lib/forgejo-runner/broadwell"
      && config.broadwell.forgejoRunner.registrationTokenPath == "/run/secrets/${registration}"
      && config.broadwell.forgejoRunner.cacheRoot == "/var/lib/forgejo-runner-cache";
    # Arming is a claim about a file; the secret is what the switch renders.
    # The first deploy activated a system that was armed and declared no
    # token (2026-12-16): the declaration sat beside the `mkIf`, where the
    # module system does not read it.
    tokenSecret =
      config:
      let
        secret = config.sops.secrets.${registration};
        # Root alone, as this sops-nix spells it: a user and a group are
        # numbers, 0 unless a name is given.
        forRoot =
          (secret.uid or 0) == 0
          && (secret.gid or 0) == 0
          && (secret.owner or null) == null
          && (secret.group or null) == null;
      in
      if config.broadwell.forgejoRunner.registrationArmed then
        (config.sops.secrets ? ${registration})
        && secret.sopsFile == config.broadwell.forgejoRunner.registrationFile
        && secret.key == "registration_token"
        && secret.mode == "0400"
        && forRoot
      else
        !(config.sops.secrets ? ${registration});
  };
  runnerSays = {
    label = "the label is broadwell alone, in host mode, while takeSharedLabels is off (native is evo-x2's)";
    capacity = "one job at a time (two cores)";
    connection = "one connection, to evo-x2's Forgejo by its LAN name, with placeholders for the pair";
    drain = "a running job gets a minute to finish on a restart";
    journal = "the job's own progress lands in the journal (debug, as on evo-x2)";
    restart = "restarts always, slowly, with a stop timeout that outlives the drain";
    outsideTheBoot = "the unit is in no boot transaction";
    ensureTimer = "a timer starts it two minutes after a boot and every minute after";
    tools = "a job finds nix, jq, python3, go, git, nodejs, gzip, gnutar, gcc and curl on PATH, as on evo-x2";
    caches = "the Go and npm caches are on this disk, under the cache tree the unit may write";
    memory = "the jobs' own processes are capped at 5 GB, 3 GB of them swap";
    daemonCap = "a build through nix is the daemon's: 5 GB at most, and no swap of its own";
    anonymous = "the runner is a dynamic user: no account, no home of an owner";
    start = "the daemon runs on the rendered connection, not on the store copy";
    order = "register, then a clean workspace tree, then the render, all three as root";
    nixLimits = "nix builds one derivation at a time, four threads each, and the shared numbers come first";
    storeCap = "the daily GC keeps 150 GB free for a CI store";
    trim = "the cache tree is trimmed daily by the shared script, which waits while a job runs";
    identity = "the state directory, the token path and the cache root are where the runbook says";
    tokenSecret = "an armed registration token is one secret for root alone, 0400, from the registration file; unarmed, none is declared";
    skippedWhenUnregistered = "with neither an identity nor a token a start is skipped: a machine that is enabled and not registered shows no failing unit";
  };
  runnerCases = map (pin: {
    name = "runner: ${runnerSays.${pin}}";
    pass = runnerPins.${pin} installed;
  }) (builtins.attrNames runnerPins);

  # The installed configuration with one fact broken on purpose. The pins on
  # read-only options (identity) have no mutation: a second definition of
  # such an option is an error, which is the module system refusing it.
  brokenConfig =
    module: (inputs.self.nixosConfigurations.broadwell.extendModules { modules = [ module ]; }).config;
  # The mutations carry mkForce where the module's definition is plain: two
  # plain definitions of one value are a conflict, an error instead of a pin.
  theNativeLabel = {
    services.forgejo-runner.instances.broadwell.settings.runner.labels = lib.mkForce [
      "broadwell:host"
      "native:host"
    ];
  };
  mutations = [
    {
      fact = "the native label on the runner";
      pin = "label";
      module = theNativeLabel;
    }
    {
      fact = "two slots";
      pin = "capacity";
      module = {
        services.forgejo-runner.instances.broadwell.settings.runner.capacity = lib.mkForce 2;
      };
    }
    {
      fact = "another Forgejo";
      pin = "connection";
      module = {
        broadwell.forgejoRunner.url = "https://forgejo.example.org";
      };
    }
    {
      fact = "a kill instead of a drain";
      pin = "drain";
      module = {
        services.forgejo-runner.instances.broadwell.settings.runner.shutdown_timeout = lib.mkForce "0s";
      };
    }
    {
      fact = "a quiet journal";
      pin = "journal";
      module = {
        services.forgejo-runner.instances.broadwell.settings.log.level = lib.mkForce "info";
      };
    }
    {
      fact = "a restart rule for failures only";
      pin = "restart";
      module = {
        systemd.services.${runnerName}.serviceConfig.Restart = lib.mkOverride 0 "on-failure";
      };
    }
    {
      fact = "the unit back in the boot transaction";
      pin = "outsideTheBoot";
      module = {
        systemd.services.${runnerName}.wantedBy = lib.mkOverride 0 [ "multi-user.target" ];
      };
    }
    {
      fact = "an ensure timer that comes every five minutes";
      pin = "ensureTimer";
      module = {
        systemd.timers."${runnerName}-ensure".timerConfig.OnUnitActiveSec = lib.mkOverride 0 "5min";
      };
    }
    {
      fact = "no ensure timer";
      pin = "ensureTimer";
      module = {
        systemd.timers."${runnerName}-ensure".wantedBy = lib.mkOverride 0 [ ];
      };
    }
    {
      fact = "no go on the job PATH";
      pin = "tools";
      module =
        { pkgs, ... }:
        {
          systemd.services.${runnerName}.path = lib.mkForce [
            pkgs.nix
            pkgs.jq
            pkgs.python3
            pkgs.git
            pkgs.nodejs
            pkgs.gzip
            pkgs.gnutar
            pkgs.gcc
            pkgs.curl
          ];
        };
    }
    {
      fact = "a cache in a directory of evo-x2's";
      pin = "caches";
      module = {
        systemd.services.${runnerName}.serviceConfig.Environment = lib.mkForce [
          "GOMODCACHE=/mnt/buildcache/ci-runner-cache/gomodcache"
        ];
      };
    }
    {
      fact = "no rule that makes the cache tree before the unit starts";
      pin = "caches";
      module = {
        systemd.tmpfiles.rules = lib.mkForce [ ];
      };
    }
    {
      fact = "no memory cap";
      pin = "memory";
      module = {
        systemd.services.${runnerName}.serviceConfig.MemoryMax = lib.mkForce null;
      };
    }
    {
      fact = "a named account";
      pin = "anonymous";
      module = {
        systemd.services.${runnerName}.serviceConfig.DynamicUser = lib.mkForce false;
      };
    }
    {
      fact = "the daemon on the store copy";
      pin = "start";
      module = {
        systemd.services.${runnerName}.serviceConfig.ExecStart =
          lib.mkOverride 0 "/run/current-system/sw/bin/true";
      };
    }
    {
      fact = "the render in preStart, before the registration";
      pin = "order";
      module = {
        systemd.services.${runnerName} = {
          preStart = "cp /dev/null ./connection-config.yaml";
          serviceConfig.ExecStartPre = lib.mkOverride 0 (
            lib.filter (line: !(lib.hasSuffix "-render/bin/forgejo-runner-broadwell-render" line)) (
              lib.toList installed.systemd.services.${runnerName}.serviceConfig.ExecStartPre
            )
          );
        };
      };
    }
    {
      fact = "the shared build numbers";
      pin = "nixLimits";
      module = {
        nix.extraOptions = lib.mkForce "build-max-jobs = 4\ncores = 8\n";
      };
    }
    {
      fact = "the shared store cap";
      pin = "storeCap";
      module = {
        nix.settings.max-free = lib.mkForce (30 * 1024 * 1024 * 1024);
      };
    }
    {
      fact = "a trim timer nobody wants";
      pin = "trim";
      module = {
        systemd.timers."${runnerName}-cache-trim".wantedBy = lib.mkOverride 0 [ ];
      };
    }
    {
      fact = "the root filesystem as the trim's mount (the shared script reads it as an empty word)";
      pin = "trim";
      module = {
        systemd.services."${runnerName}-cache-trim".serviceConfig.Environment = lib.mkOverride 0 [
          "CI_CACHE_ROOT=/var/lib/forgejo-runner-cache/."
          "CI_CACHE_MOUNT=/"
          "CI_CACHE_LIMIT_BYTES=32212254720"
          "CI_CACHE_TARGET_BYTES=25769803776"
          "CI_CACHE_MIN_AGE_SECONDS=86400"
          "CI_CACHE_BUSY_CGROUP=/sys/fs/cgroup/system.slice/forgejo-runner-broadwell.service/cgroup.procs"
          "CI_CACHE_MAX_IO_PSI=45"
        ];
      };
    }
    {
      fact = "a trim unit that does not bind the tree (no mountpoint in its namespace)";
      pin = "trim";
      module = {
        systemd.services."${runnerName}-cache-trim".serviceConfig.ReadWritePaths = lib.mkOverride 0 [ ];
      };
    }
    {
      fact = "a job PATH systemd does not read (path inside serviceConfig)";
      pin = "tools";
      module =
        { pkgs, ... }:
        {
          systemd.services.${runnerName}.serviceConfig.path = lib.mkForce [ pkgs.go ];
        };
    }
    {
      fact = "a registration token declared for another user";
      pin = "tokenSecret";
      module = {
        sops.secrets.${registration}.owner = lib.mkForce "lars";
      };
    }
    {
      fact = "a registration token everyone may read";
      pin = "tokenSecret";
      module = {
        sops.secrets.${registration}.mode = lib.mkForce "0444";
      };
    }
    {
      fact = "a registration token rendered from another key";
      pin = "tokenSecret";
      module = {
        sops.secrets.${registration}.key = lib.mkForce "token";
      };
    }
    {
      fact = "a unit that starts, and fails, on a machine with neither a token nor an identity";
      pin = "skippedWhenUnregistered";
      module = {
        systemd.services.${runnerName}.unitConfig.ConditionPathExists = lib.mkOverride 0 [
          "/run/systemd/system"
        ];
      };
    }
    {
      fact = "two plain conditions (one AND: a registered machine, its token gone, would never start again)";
      pin = "skippedWhenUnregistered";
      module = {
        systemd.services.${runnerName}.unitConfig.ConditionPathExists = lib.mkOverride 0 [
          "/var/lib/forgejo-runner/broadwell/.uuid"
          "/run/secrets/${registration}"
        ];
      };
    }
    {
      fact = "only the identity lets the unit run (a machine with a token and no identity would never register)";
      pin = "skippedWhenUnregistered";
      module = {
        systemd.services.${runnerName}.unitConfig.ConditionPathExists = lib.mkOverride 0 [
          "|/var/lib/forgejo-runner/broadwell/.uuid"
        ];
      };
    }
    {
      fact = "an unbounded nix daemon";
      pin = "daemonCap";
      module = {
        systemd.services.nix-daemon.serviceConfig = lib.mkForce { };
      };
    }
  ];
  mutationCases = map (mutation: {
    name = "runner pin refuses ${mutation.fact}";
    pass = !(runnerPins.${mutation.pin} (brokenConfig mutation.module));
  }) mutations;

  # The off-box watchdog (platforms/nixos/broadwell/watchdog.nix): the
  # installed unit, its timer, and the rule that hands it the webhook. The
  # same shape: a function per pin, asked of the installed configuration
  # and again of one whose fact is broken on purpose.
  watchdogName = "broadwell-watchdog";
  watchdogOf = config: config.systemd.services.${watchdogName};
  watchdogScript =
    config:
    lib.findFirst (word: lib.hasInfix "/bin/broadwell-watchdog" word) null (
      lib.splitString " " (watchdogOf config).serviceConfig.ExecStart
    );
  # The command line without the webhook's prefix, which an armed unit
  # carries in front of it (the `webhook` pin reads that prefix).
  watchdogCommand =
    config:
    lib.removePrefix "${pkgs.coreutils}/bin/env WEBHOOK_FILE=%d/webhook " (watchdogOf config).serviceConfig.ExecStart;
  watchdogPins = {
    timer =
      config:
      let
        timer = config.systemd.timers.${watchdogName};
      in
      timer.wantedBy == [ "timers.target" ]
      && timer.timerConfig.OnBootSec == "2min"
      && timer.timerConfig.OnUnitActiveSec == "1min"
      && timer.timerConfig.AccuracySec == "1s";
    run =
      config:
      let
        service = (watchdogOf config).serviceConfig;
        watch = config.broadwell.watchdog;
      in
      service.Type == "oneshot"
      && service.DynamicUser == true
      && service.StateDirectory == watchdogName
      && watchdogScript config != null
      && lib.removePrefix (watchdogScript config) (watchdogCommand config)
      == " ${watch.stateDir} ${watch.watchedAddress} ${watch.dnsAddress} ${watch.dnsName} ${toString watch.failAfter} ${toString watch.remindAfter}";
    commands =
      config:
      let
        names = map (package: package.pname or package.name) (watchdogOf config).path;
      in
      builtins.all (tool: builtins.elem tool names) [
        "iputils"
        "bind"
        "curl"
        "tcp-probe"
      ];
    ownMemory =
      config:
      (watchdogOf config).serviceConfig.MemoryMax == "256M"
      && (watchdogOf config).serviceConfig.MemorySwapMax == "0";
    # The webhook reaches the unit exactly when its file is armed for this
    # host, and by no other way.
    webhook =
      config:
      let
        service = (watchdogOf config).serviceConfig;
        secret = config.sops.secrets.broadwell-watchdog-webhook;
      in
      if config.broadwell.watchdog.webhookArmed then
        (config.sops.secrets ? broadwell-watchdog-webhook)
        && secret.sopsFile == config.broadwell.watchdog.webhookFile
        && secret.key == "discord_webhook"
        && service.LoadCredential == [ "webhook:${secret.path}" ]
        && lib.hasPrefix "${pkgs.coreutils}/bin/env WEBHOOK_FILE=%d/webhook " service.ExecStart
      else
        !(config.sops.secrets ? broadwell-watchdog-webhook)
        && service.LoadCredential == [ ]
        && lib.head (lib.splitString " " service.ExecStart) == watchdogScript config;
    defaults =
      config:
      let
        watch = config.broadwell.watchdog;
      in
      watch.failAfter == 3
      && watch.remindAfter == 1800
      && watch.interval == "1min"
      && watch.watchedAddress == "192.168.1.150"
      && watch.dnsAddress == "192.168.1.53";
  };
  watchdogSays = {
    timer = "a timer starts the watchdog two minutes after a boot and every minute after";
    run = "one run names the state directory, evo-x2, the DNS address, the name, three bad runs and half an hour";
    commands = "the run finds ping, dig, curl and tcp-probe on the PATH of its unit";
    ownMemory = "the run gets 256 MB and no swap";
    webhook = "the webhook is handed to the unit as a credential exactly when its file is armed for this host";
    # The command line agrees with the options (the `run` pin), so a changed
    # number breaks nothing there: the numbers themselves are pinned here.
    defaults = "three bad runs page, a page every half hour, a run every minute, evo-x2 at .150 and the DNS at .53";
  };
  watchdogCases = map (pin: {
    name = "watchdog: ${watchdogSays.${pin}}";
    pass = watchdogPins.${pin} installed;
  }) (builtins.attrNames watchdogPins);
  watchdogMutations = [
    {
      fact = "a watchdog without its timer";
      pin = "timer";
      module = {
        systemd.timers.${watchdogName}.wantedBy = lib.mkForce [ ];
      };
    }
    {
      fact = "a watchdog that swaps";
      pin = "ownMemory";
      module = {
        systemd.services.${watchdogName}.serviceConfig.MemorySwapMax = lib.mkForce "1G";
      };
    }
    {
      fact = "a watchdog that pages after one bad run";
      pin = "defaults";
      module = {
        broadwell.watchdog.failAfter = 1;
      };
    }
  ];
  watchdogMutationCases = map (mutation: {
    name = "watchdog pin refuses ${mutation.fact}";
    pass = !(watchdogPins.${mutation.pin} (brokenConfig mutation.module));
  }) watchdogMutations;
  # The arming rule on a file that is, and one that is not, encrypted for
  # this host: the real recipient out of .sops.yaml, in the metadata shape
  # sops writes.
  watchdogFor =
    recipients:
    brokenConfig {
      broadwell.watchdog.webhookFile = pkgs.writeText "broadwell-watchdog.yaml" (keyFile recipients);
    };
  watchdogThisHost = watchdogFor [ installed.broadwell.watchdog.ageRecipient ];
  watchdogAnotherHost = watchdogFor [ (recipient "e") ];
  # The same armed file, with one fact of the armed unit broken on purpose.
  watchdogArmedWith =
    module:
    brokenConfig (
      {
        broadwell.watchdog.webhookFile = pkgs.writeText "broadwell-watchdog.yaml" (
          keyFile [ installed.broadwell.watchdog.ageRecipient ]
        );
      }
      // module
    );
  watchdogArmedCases = [
    {
      name = "watchdog arming rule: a webhook file encrypted for this host arms the watchdog, and the unit gets it as a credential";
      pass =
        watchdogThisHost.broadwell.watchdog.webhookArmed
        && watchdogPins.webhook watchdogThisHost
        && watchdogCommand watchdogThisHost == watchdogCommand installed;
    }
    {
      name = "watchdog arming rule: a file encrypted for another host leaves the watchdog unarmed, with no secret and no credential";
      pass =
        !watchdogAnotherHost.broadwell.watchdog.webhookArmed
        && watchdogPins.webhook watchdogAnotherHost;
    }
    {
      name = "watchdog arming rule: the installed unit's command line is the script and its six arguments, the webhook only in front of them";
      pass = watchdogPins.run installed && watchdogPins.webhook installed;
    }
    {
      name = "watchdog arming rule: the pin refuses an armed unit that loads no credential";
      pass = !(
        watchdogPins.webhook (watchdogArmedWith {
          systemd.services.${watchdogName}.serviceConfig.LoadCredential = lib.mkForce [ ];
        })
      );
    }
    {
      name = "watchdog arming rule: the pin refuses an armed unit whose command line lost the webhook";
      pass = !(
        watchdogPins.webhook (watchdogArmedWith {
          systemd.services.${watchdogName}.serviceConfig.ExecStart = lib.mkForce (watchdogScript installed);
        })
      );
    }
  ];

  # The desktop's btop window (platforms/nixos/broadwell/desktop.nix): the
  # same shape, a function per pin. Both scripts are readable without a build
  # (writeShellScript keeps `text`), so what labwc and greetd run is pinned
  # line for line.
  btopName = lib.removeSuffix ".service" installed.broadwell.desktop.btopWindow.unit;
  btopOf =
    config:
    config.home-manager.users.lars.systemd.user.services.${lib.removeSuffix ".service" config.broadwell.desktop.btopWindow.unit};
  # The unit's command on one line (the module keeps a list of commands). For
  # the patterns, without context: a regular expression may not carry a store
  # path's context.
  execOf = config: lib.concatStringsSep " " (lib.toList (btopOf config).Service.ExecStart);
  execTextOf = config: lib.unsafeDiscardStringContext (execOf config);
  installedExec = execOf installed;
  # btop's path is read from the installed command: the configuration's own
  # packages are not reachable from outside it.
  installedBtop = builtins.elemAt (lib.splitString " " (execTextOf installed)) 7;
  # A script's lines without its shebang and its newline at the end (an
  # indented string leaves an empty last line as well).
  bodyLinesOf =
    text: lib.drop 1 (lib.splitString "\n" (lib.removeSuffix "\n" (lib.removeSuffix "\n" text)));
  autostartBodyOf =
    config:
    lib.concatStringsSep "\n" (
      bodyLinesOf config.home-manager.users.lars.xdg.configFile."labwc/autostart".source.text
    );
  sessionTextOf = config: config.services.greetd.settings.default_session.command.text;
  withExec = from: to: {
    home-manager.users.lars.systemd.user.services.${btopName}.Service.ExecStart = lib.mkForce (
      lib.replaceStrings [ from ] [ to ] installedExec
    );
  };
  desktopPins = {
    fullscreen = config: lib.hasInfix " --fullscreen=true " (execTextOf config);
    ownProcess = config: lib.hasInfix " --gtk-single-instance=false " (execTextOf config);
    asRoot =
      config: lib.hasInfix " -e ${config.security.wrapperDir}/sudo ${installedBtop} " (execTextOf config);
    rate =
      config:
      config.broadwell.desktop.btopWindow.updateMs == 500
      && lib.hasSuffix " --update 500" (execTextOf config);
    restarts =
      config:
      let
        unit = btopOf config;
      in
      unit.Service.Restart == "always"
      && toString unit.Service.RestartSec == "3"
      && unit.Unit.StartLimitBurst == 5
      && unit.Unit.StartLimitIntervalSec == 600;
    sessionBound =
      config:
      let
        unit = btopOf config;
      in
      (unit.Unit.PartOf or [ ]) == [ "graphical-session.target" ]
      && (unit.Install.WantedBy or [ ]) == [ ];
    autostart =
      config:
      autostartBodyOf config == ''
        systemctl --user import-environment WAYLAND_DISPLAY DISPLAY
        systemctl --user --no-block start labwc-session.target
        systemctl --user reset-failed btop-window.service 2>/dev/null || true
        systemctl --user --no-block restart btop-window.service'';
    wrappersLead =
      config: lib.hasInfix "export PATH=\"${config.security.wrapperDir}:" (sessionTextOf config);
  };
  desktopSays = {
    fullscreen = "the window asks ghostty to start fullscreen";
    ownProcess = "the window is a process of its own (no single ghostty instance)";
    asRoot = "btop runs as root, through the setuid sudo wrapper";
    rate = "btop starts at 500 ms";
    restarts = "a closed or crashed window comes back (3 s, five starts per 10 min)";
    sessionBound = "the window lives and dies with the graphical session, in no target";
    autostart = "labwc's autostart opens the window at every session start";
    wrappersLead = "the session's PATH leads with the setuid wrappers (sudo works in its terminals)";
  };
  desktopCases = map (pin: {
    name = "desktop: ${desktopSays.${pin}}";
    pass = desktopPins.${pin} installed;
  }) (builtins.attrNames desktopPins);
  desktopMutations = [
    {
      fact = "a window without ghostty's fullscreen";
      pin = "fullscreen";
      module = withExec " --fullscreen=true" "";
    }
    {
      fact = "a window opened through ghostty's single instance";
      pin = "ownProcess";
      module = withExec "--gtk-single-instance=false" "--gtk-single-instance=true";
    }
    {
      fact = "the sudo of the store, which is not setuid";
      pin = "asRoot";
      module = withExec "${installed.security.wrapperDir}/sudo" (lib.getExe pkgs.sudo);
    }
    {
      fact = "a 2000 ms update rate";
      pin = "rate";
      module = {
        broadwell.desktop.btopWindow.updateMs = lib.mkForce 2000;
      };
    }
    {
      fact = "a window that stays closed once it is closed";
      pin = "restarts";
      module = {
        home-manager.users.lars.systemd.user.services.${btopName}.Service.Restart = lib.mkForce "no";
      };
    }
    {
      fact = "a window the graphical session target wants (a compositor restarted by greetd would get none)";
      pin = "sessionBound";
      module = {
        home-manager.users.lars.systemd.user.services.${btopName}.Install.WantedBy = lib.mkForce [
          "graphical-session.target"
        ];
      };
    }
    {
      fact = "an autostart that opens a plain foot instead of the window";
      pin = "autostart";
      module = {
        home-manager.users.lars.xdg.configFile."labwc/autostart".source = lib.mkForce (
          pkgs.writeShellScript "labwc-autostart" "foot &"
        );
      };
    }
    {
      fact = "a session whose PATH has no wrappers (sudo in its terminals finds the store binary)";
      pin = "wrappersLead";
      module = {
        services.greetd.settings.default_session.command = lib.mkForce (
          pkgs.writeShellScript "labwc-autologin" (
            lib.replaceStrings [ "export PATH=\"${installed.security.wrapperDir}:" ] [ "export PATH=\"" ] (
              sessionTextOf installed
            )
          )
        );
      };
    }
  ];
  desktopMutationCases = map (mutation: {
    name = "desktop pin refuses ${mutation.fact}";
    pass = !(desktopPins.${mutation.pin} (brokenConfig mutation.module));
  }) desktopMutations;

  # The NetBird client (platforms/nixos/broadwell/netbird.nix). The installed
  # configuration declares it and holds no enrollment key (the owner mints
  # one), so `installed` is asked for the shape of a machine that is declared
  # and not enrolled: the daemon, and no login. The enrolled shape, with the
  # login, is read from the real module over a file armed for a fixture
  # recipient (the way the arming rule is read); that evaluation imports no
  # sops-nix, so what the secret is asked of `installed` alone.
  netbirdOf = config: config.broadwell.netbird;
  netbirdClientOf = config: config.services.netbird.clients.broadwell;
  netbirdLoginOf =
    config: config.systemd.services.${lib.removeSuffix ".service" config.broadwell.netbird.loginUnit};
  netbirdLoginScriptOf =
    config: lib.unsafeDiscardStringContext ((netbirdLoginOf config).script or "");
  # Whether the tree holds the laptop's enrollment key: a fact of the file
  # alone, as the module reads it. The pins on the installed configuration
  # follow it, so they hold before the key is minted, while it is armed, and
  # after the file is trashed.
  netbirdKeyIsArmed = builtins.pathExists ../platforms/nixos/secrets/netbird-broadwell.yaml;
  netbirdPins = {
    declared = config: (netbirdOf config).enable;
    daemonUnit = config: (netbirdOf config).unit == "netbird-broadwell.service";
    loginUnit = config: (netbirdOf config).loginUnit == "netbird-broadwell-login.service";
    interface = config: (netbirdOf config).interface == "nb-broadwell";
    controlPlane = config: (netbirdOf config).managementUrl == "https://netbird.larsartmann.cloud";
    armedAsTheFileSays = config: (netbirdOf config).armed == netbirdKeyIsArmed;
    keyFileAsTheFileSays = config: ((netbirdOf config).setupKeyFile != null) == netbirdKeyIsArmed;
    whereTheKeyRenders = config: (netbirdOf config).setupKeyPath == "/run/secrets/netbird_setup_key";
    oneClient = config: builtins.attrNames config.services.netbird.clients == [ "broadwell" ];
    daemonWantedByTheTarget =
      config: config.systemd.services.netbird-broadwell.wantedBy == [ "multi-user.target" ];
    daemonRestarts =
      config: config.systemd.services.netbird-broadwell.serviceConfig.Restart == "always";
    secretAsTheFileSays = config: (config.sops.secrets ? netbird_setup_key) == netbirdKeyIsArmed;
    loginAsTheFileSays = config: (netbirdClientOf config).login.enable == netbirdKeyIsArmed;
    # Once the file is there, the login is the module's own: wanted by the
    # target, and with no start limit.
    onceArmedTheLoginIsTheModules =
      config:
      !netbirdKeyIsArmed
      || (
        builtins.elem "multi-user.target" (netbirdLoginOf config).wantedBy
        && (netbirdLoginOf config).unitConfig.StartLimitIntervalSec == 0
      );
    urlRidesTheEnvironment =
      config:
      ((netbirdClientOf config).environment.NB_MANAGEMENT_URL or null)
      == "https://netbird.larsartmann.cloud";
    # What the daemon's start really runs: a makeWrapper script whose
    # --set-default line names the control plane (the unit's own environment
    # does not carry it; the VM test read that on 2026-12-18).
    urlRidesTheClientsCommand =
      config:
      lib.hasInfix "NB_MANAGEMENT_URL https://netbird.larsartmann.cloud" (
        lib.unsafeDiscardStringContext ((netbirdClientOf config).wrapper.buildCommand or "")
      );
    noUrlInTheConfigFile =
      config:
      !(netbirdClientOf config).config ? ManagementUrl
      && !(netbirdClientOf config).config ? ManagementURL;
    routesNothing = config: ((netbirdClientOf config).config.DisableClientRoutes or null) == true;
    managesNoDns = config: ((netbirdClientOf config).config.DisableDNS or null) == true;
    clientRoutesOnly = config: config.services.netbird.useRoutingFeatures == "client";
    reversePathIsLoose = config: config.networking.firewall.checkReversePath == "loose";
    theInterfaceIsUnmanaged =
      config: builtins.elem "interface-name:nb-broadwell" config.networking.networkmanager.unmanaged;
    # The watch (the same module): a oneshot run by a timer, ordered after
    # the daemon, ten minutes after the boot and then every five minutes.
    # What the script decides is proven by tests/test-broadwell-netbird.nix,
    # with the daemon's words handed to it.
    watchUnit = config: (netbirdOf config).watchUnit == "netbird-broadwell-watch.service";
    watchTimer = config: (netbirdOf config).watchTimer == "netbird-broadwell-watch.timer";
    watchFollowsTheDaemon =
      config: config.systemd.services.netbird-broadwell-watch.after == [ "netbird-broadwell.service" ];
    watchIsOneshot =
      config: config.systemd.services.netbird-broadwell-watch.serviceConfig.Type == "oneshot";
    watchTimerIsWantedByTimersTarget =
      config: config.systemd.timers.netbird-broadwell-watch.wantedBy == [ "timers.target" ];
    watchRunsTenMinutesAfterTheBoot =
      config: (config.systemd.timers.netbird-broadwell-watch.timerConfig.OnBootSec or null) == "10min";
    watchRunsEveryFiveMinutes =
      config:
      (config.systemd.timers.netbird-broadwell-watch.timerConfig.OnUnitActiveSec or null) == "5min";
    # The watch names the client by its store path, and one run is bounded.
    # On the bare name it found nothing from its unit (a system service's
    # PATH is not the system's), read no state and restarted a connected
    # daemon once an hour for four hours, on 2026-12-18.
    watchNamesTheClientByStorePath =
      config:
      lib.hasInfix "client=/nix/store/" (netbirdOf config).watchScript.text
      && !(lib.hasInfix "client=netbird-broadwell" (netbirdOf config).watchScript.text);
    theClientIsAStorePath =
      config:
      lib.hasPrefix "/nix/store/" (netbirdOf config).clientExe
      && lib.hasSuffix "/bin/netbird-broadwell" (netbirdOf config).clientExe;
    watchBoundsOneRun =
      config: config.systemd.services.netbird-broadwell-watch.serviceConfig.TimeoutStartSec == "60s";
    watchFailsOnAnUnreadableState =
      config: lib.hasInfix "the daemon's state could not be read" (netbirdOf config).watchScript.text;
  };
  netbirdCases = map (pin: {
    name = "netbird, declared: ${pin}";
    pass = netbirdPins.${pin} installed;
  }) (builtins.attrNames netbirdPins);

  # The enrolled shape: the client enabled, a setup key file encrypted for
  # the recipient the fixture `.sops.yaml` binds to `&broadwell`.
  netbirdEnrolledFiles = {
    sopsYamlText = sopsYaml (recipient "b");
    keyFileText = "";
    netbirdFileText = keyFile [ (recipient "b") ];
  };
  netbirdEnrolled = (
    evaluated (
      netbirdEnrolledFiles
      // {
        extra = [ { broadwell.netbird.enable = true; } ];
      }
    )
  );
  brokenEnrolled =
    module:
    (evaluated (
      netbirdEnrolledFiles
      // {
        extra = [
          { broadwell.netbird.enable = true; }
          module
        ];
      }
    ));
  netbirdLoginPins = {
    armed = config: (netbirdOf config).armed;
    loginIsOn = config: (netbirdClientOf config).login.enable;
    loginReadsTheRenderedKey =
      config: (netbirdClientOf config).login.setupKeyFile == "/run/secrets/netbird_setup_key";
    loginIsWantedByTheTarget = config: (netbirdLoginOf config).wantedBy == [ "multi-user.target" ];
    loginFollowsTheTarget = config: builtins.elem "multi-user.target" (netbirdLoginOf config).after;
    loginFollowsTheDaemon =
      config: builtins.elem "netbird-broadwell.service" (netbirdLoginOf config).after;
    loginNeedsTheDaemon =
      config: builtins.elem "netbird-broadwell.service" (netbirdLoginOf config).requires;
    loginEndsInactive = config: (netbirdLoginOf config).serviceConfig.RemainAfterExit == false;
    loginTriesAgain = config: (netbirdLoginOf config).serviceConfig.Restart == "on-failure";
    loginTriesAgainHalfAMinuteLater = config: (netbirdLoginOf config).serviceConfig.RestartSec == "30";
    loginHasNoStartLimit = config: (netbirdLoginOf config).unitConfig.StartLimitIntervalSec == 0;
    loginIsBounded = config: (netbirdLoginOf config).serviceConfig.TimeoutStartSec == "2min";
    theWaitIsBounded =
      config:
      lib.hasInfix "deadline=$((SECONDS + 100))" (netbirdLoginScriptOf config)
      && lib.hasInfix "exit 75" (netbirdLoginScriptOf config);
    everyStateThatNeedsALoginIsOne =
      config:
      builtins.all (word: lib.hasInfix word (netbirdLoginScriptOf config)) [
        "NeedsLogin"
        "LoginFailed"
        "SessionExpired"
      ];
    theKeyIsReadByTheDaemon =
      config:
      !lib.hasInfix "--setup-key" (netbirdLoginScriptOf config)
      && builtins.any (credential: lib.hasPrefix "setup-key:" credential) (
        (netbirdLoginOf config).serviceConfig.LoadCredential
      );
    theKeyIsNeverEchoed = config: !lib.hasInfix "set -x" (netbirdLoginScriptOf config);
    theScriptAsksTheDaemonFirst = config: lib.hasInfix " status " (netbirdLoginScriptOf config);
  };
  netbirdLoginCases = map (pin: {
    name = "netbird, enrolled: ${pin}";
    pass = netbirdLoginPins.${pin} netbirdEnrolled;
  }) (builtins.attrNames netbirdLoginPins);
  # The mutations carry mkOverride 0 where the module's definition is a
  # mkForce (the shape nixpkgs gives the login unit), and mkForce where it is
  # plain: two plain definitions of one value are a conflict, an error
  # instead of a pin.
  netbirdLoginMutations = [
    {
      fact = "a login wanted only by the daemon (the nixpkgs shape systemd 261.3 never queued)";
      pin = "loginIsWantedByTheTarget";
      module = {
        systemd.services.netbird-broadwell-login.wantedBy = lib.mkOverride 0 [
          "netbird-broadwell.service"
        ];
      };
    }
    {
      fact = "a login not ordered after the target";
      pin = "loginFollowsTheTarget";
      module = {
        systemd.services.netbird-broadwell-login.after = lib.mkOverride 0 [ "netbird-broadwell.service" ];
      };
    }
    {
      fact = "a login that does not need the daemon";
      pin = "loginNeedsTheDaemon";
      module = {
        systemd.services.netbird-broadwell-login.requires = lib.mkOverride 0 [ ];
      };
    }
    {
      fact = "a login that stays active (so it would never ask again)";
      pin = "loginEndsInactive";
      module = {
        systemd.services.netbird-broadwell-login.serviceConfig.RemainAfterExit = lib.mkOverride 0 true;
      };
    }
    {
      fact = "a login that is not tried again";
      pin = "loginTriesAgain";
      module = {
        systemd.services.netbird-broadwell-login.serviceConfig.Restart = lib.mkForce "no";
      };
    }
    {
      fact = "a login with a start limit";
      pin = "loginHasNoStartLimit";
      module = {
        systemd.services.netbird-broadwell-login.unitConfig.StartLimitIntervalSec = lib.mkForce 600;
      };
    }
    {
      fact = "an unbounded login";
      pin = "loginIsBounded";
      module = {
        systemd.services.netbird-broadwell-login.serviceConfig.TimeoutStartSec = lib.mkForce "infinity";
      };
    }
    {
      fact = "a login whose wait for the daemon has no bound (the nixpkgs script)";
      pin = "theWaitIsBounded";
      module = {
        systemd.services.netbird-broadwell-login.script = lib.mkOverride 0 ''
          status() { x status 2>&1 || :; }
          until status | grep --quiet ': Connected\|NeedsLogin'; do sleep 1; done
          if status | grep --quiet 'NeedsLogin'; then x up; fi
        '';
      };
    }
    {
      fact = "a login that treats NeedsLogin alone as a state to log in from";
      pin = "everyStateThatNeedsALoginIsOne";
      module = {
        systemd.services.netbird-broadwell-login.script = lib.mkOverride 0 ''
          status() { x status 2>&1 || :; }
          deadline=$((SECONDS + 100))
          until status | grep --quiet ': Connected\|NeedsLogin'; do
            if (( SECONDS >= deadline )); then exit 75; fi
            sleep 2
          done
          if ! status | grep --quiet ': Connected'; then x up; fi
        '';
      };
    }
    {
      fact = "a login that passes the key on the command line";
      pin = "theKeyIsReadByTheDaemon";
      module = {
        systemd.services.netbird-broadwell-login.script = lib.mkOverride 0 ''
          deadline=$((SECONDS + 100))
          until x status 2>&1 | grep --quiet ': Connected\|NeedsLogin\|LoginFailed\|SessionExpired'; do
            if (( SECONDS >= deadline )); then exit 75; fi
            sleep 2
          done
          if ! x status 2>&1 | grep --quiet ': Connected'; then x up --setup-key "$(cat "$NB_SETUP_KEY_FILE")"; fi
        '';
      };
    }
    {
      fact = "a login that echoes its commands";
      pin = "theKeyIsNeverEchoed";
      module = {
        systemd.services.netbird-broadwell-login.script = lib.mkOverride 0 "set -x\nstatus() { x status 2>&1 || :; }\ndeadline=$((SECONDS + 100))\nexit 75";
      };
    }
    {
      fact = "a login that is off although the key is armed";
      pin = "loginIsOn";
      module = {
        services.netbird.clients.broadwell.login.enable = lib.mkForce false;
      };
    }
    {
      fact = "a login that reads another file";
      pin = "loginReadsTheRenderedKey";
      module = {
        services.netbird.clients.broadwell.login.setupKeyFile = lib.mkForce "/etc/another-key";
      };
    }
    {
      fact = "a control plane URL in the client's configuration (netbird 0.80 and later crash on it)";
      pin = "noUrlInTheConfigFile";
      module = {
        services.netbird.clients.broadwell.config.ManagementUrl = "https://netbird.larsartmann.cloud";
      };
    }
    {
      fact = "another control plane";
      pin = "urlRidesTheClientsCommand";
      module = {
        services.netbird.clients.broadwell.environment.NB_MANAGEMENT_URL =
          lib.mkForce "https://netbird.example";
      };
    }
    {
      fact = "another control plane in the client's environment, where the wrapper reads it";
      pin = "urlRidesTheEnvironment";
      module = {
        services.netbird.clients.broadwell.environment.NB_MANAGEMENT_URL =
          lib.mkForce "https://netbird.example";
      };
    }
    {
      fact = "a client that takes the mesh's routes and DNS";
      pin = "routesNothing";
      module = {
        broadwell.netbird.useMeshNetwork = true;
      };
    }
    {
      fact = "a client that takes the mesh's DNS";
      pin = "managesNoDns";
      module = {
        broadwell.netbird.useMeshNetwork = true;
      };
    }
    {
      fact = "a client that forwards (a routing peer)";
      pin = "clientRoutesOnly";
      module = {
        services.netbird.useRoutingFeatures = lib.mkForce "server";
      };
    }
  ];
  netbirdLoginMutationCases = map (mutation: {
    name = "netbird pin refuses ${mutation.fact}";
    pass =
      !((netbirdLoginPins.${mutation.pin} or netbirdPins.${mutation.pin}) (
        brokenEnrolled mutation.module
      ));
  }) netbirdLoginMutations;

  cases = [
    {
      name = "installed: broadwell.lanAddress is the DNS record of broadwell.home.lan";
      pass = installed.broadwell.lanAddress == broadwellRecord;
    }
    {
      name = "installed: the static profile, the desktop and crush are on, NetworkManager with them";
      pass =
        installed.broadwell.staticAddress.enable
        && installed.broadwell.desktop.enable
        && installed.broadwell.crush.enable
        && installed.networking.networkmanager.enable;
    }
    {
      name = "installed: NetworkManager makes no default profile for a wired device";
      pass = installed.networking.networkmanager.settings.main.no-auto-default == "*";
    }
    {
      name = "installed: exactly one connection profile, broadwell-lan";
      pass =
        builtins.attrNames installed.networking.networkmanager.ensureProfiles.profiles == [
          "broadwell-lan"
        ]
        && lanProfile != null;
    }
    {
      name = "installed: broadwell-lan is a manual ethernet profile that is not pinned to an interface name";
      pass =
        lanProfile != null
        &&
          lanProfile.connection == {
            id = "broadwell-lan";
            type = "ethernet";
            autoconnect = true;
          };
    }
    {
      name = "installed: broadwell-lan carries the DNS record with the LAN prefix and gateway";
      pass =
        lanProfile != null
        && lanProfile.ipv4.method == "manual"
        && lanProfile.ipv4.address1 == "${broadwellRecord}/${lanPrefix},${lan.gateway}"
        && lanProfile.ipv4.gateway == lan.gateway;
    }
    {
      name = "installed: broadwell-lan resolves through both dnsblockd nodes, the virtual address first";
      pass = lanProfile != null && lanProfile.ipv4.dns == "${lan.virtualIP};${lan.piIP};";
    }
    {
      name = "installed: networking.local.lanIP means this machine";
      pass = lan.lanIP == broadwellRecord;
    }
    {
      # Whichever profile is first at boot decides the address (kaby,
      # 2026-12-10); the explicit activation is what makes it the declared one.
      name = "installed: writing the profile is followed by switching it up";
      pass = lib.any (line: lib.hasSuffix "nmcli connection up broadwell-lan" line) (
        lib.toList installed.systemd.services.NetworkManager-ensure-profiles.serviceConfig.ExecStartPost
      );
    }
    {
      name = "installed: NetworkManager keeps the hardware MAC on the jack and the radio (the static address and the published name hang on it)";
      pass =
        installed.networking.networkmanager.ethernet.macAddress == "permanent"
        && installed.networking.networkmanager.wifi.macAddress == "permanent";
    }
    {
      name = "installed: the root filesystem is the nixos-broadwell label";
      pass = installed.fileSystems."/".device == "/dev/disk/by-label/nixos-broadwell";
    }
    {
      name = "installed: /boot is the broadwell label";
      pass = installed.fileSystems."/boot".device == "/dev/disk/by-label/broadwell";
    }
    {
      name = "installed: the ESP's label is one mkfs.fat writes (a FAT volume label has at most 11 characters)";
      pass =
        let
          boot = installed.fileSystems."/boot";
          label = lib.last (lib.splitString "/" boot.device);
        in
        boot.fsType == "vfat"
        && lib.hasPrefix "/dev/disk/by-label/" boot.device
        && lib.stringLength label <= 11;
    }
    {
      name = "installed: nouveau is the one blacklisted kernel module (the dGPU drives nothing)";
      pass = installed.boot.blacklistedKernelModules == [ "nouveau" ];
    }
    {
      name = "installed: a closed lid changes nothing for logind, on AC and on battery (used like a server)";
      pass =
        installed.services.logind.settings.Login.HandleLidSwitch == "ignore"
        && installed.services.logind.settings.Login.HandleLidSwitchExternalPower == "ignore";
    }
    {
      name = "installed: acpid runs the lid backlight handler for every lid event, and once at boot after the saved brightness is restored";
      pass =
        installed.services.acpid.enable
        && installed.services.acpid.handlers.lid-backlight.event == "button/lid.*"
        && installed.systemd.services ? broadwell-lid-backlight
        && lib.elem "systemd-backlight@backlight:intel_backlight.service" installed.systemd.services.broadwell-lid-backlight.after;
    }
    {
      name = "installed: greetd logs lars in without a prompt into the labwc session";
      pass =
        installed.services.greetd.enable
        && installed.services.greetd.settings.default_session.user == "lars"
        && lib.hasInfix "labwc-autologin" installed.services.greetd.settings.default_session.command;
    }
    {
      # platforms/nixos/broadwell/keyboard.nix: the Latitude's keyboard is German.
      name = "installed: the console map is the German one (the Latitude's keyboard is QWERTZ)";
      pass = installed.broadwell.keyboardLayout == "de" && installed.console.keyMap == "de-latin1";
    }
    {
      name = "installed: labwc starts on the German layout and a 105-key model";
      pass =
        larsHome.xdg.configFile ? "labwc/environment"
        &&
          larsHome.xdg.configFile."labwc/environment".text
          == "XKB_DEFAULT_LAYOUT=de\nXKB_DEFAULT_MODEL=pc105\n";
    }
    {
      name = "installed: both accounts are key-only and sshd refuses passwords";
      pass =
        installed.users.users.lars.hashedPassword == "!"
        && installed.users.users.root.hashedPassword == "!"
        && installed.services.openssh.settings.PasswordAuthentication == false;
    }
    {
      name = "installed: system.stateVersion is the nixpkgs pin's release";
      pass = installed.system.stateVersion == "27.05";
    }
    {
      name = "installed: fish for lars, bash for root";
      pass =
        installed.users.users.lars.shell.outPath == pkgs.fish.outPath
        && installed.users.users.root.shell.outPath == pkgs.bashInteractive.outPath;
    }
    {
      name = "installed: crush is on the system PATH";
      pass = builtins.any (
        package: (package.pname or null) == "crush"
      ) installed.environment.systemPackages;
    }
    {
      name = "installed: the unfree gate lets exactly crush through";
      pass =
        let
          crush = builtins.head (
            builtins.filter (package: (package.pname or null) == "crush") installed.environment.systemPackages
          );
          # allowUnfree itself is never set: a pin on a missing option would
          # throw, so the gate is read as "off unless declared".
          predicate = installed.nixpkgs.config.allowUnfreePredicate;
        in
        !(installed.nixpkgs.config.allowUnfree or false) && predicate crush && !(predicate pkgs.hello);
    }
    {
      name = "installed: the provider catalog update runs daily as lars";
      pass =
        installed.systemd.timers ? crush-update-providers
        && installed.systemd.services.crush-update-providers.serviceConfig.User == "lars";
    }
    {
      name = "installed: lars has a Home Manager home";
      pass = installed.home-manager.users ? lars;
    }
    {
      name = "installed: the generated crush.json is valid JSON";
      pass = (builtins.tryEval (builtins.fromJSON crushJson)).success;
    }
    {
      name = "installed: lars' ssh config knows broadwell and evo-x2";
      pass =
        larsHome.programs.ssh.settings.broadwell.data.HostName == broadwellRecord
        && larsHome.programs.ssh.settings ? ${broadwellRecord}
        && larsHome.programs.ssh.settings.evo-x2.data.HostName == "192.168.1.150";
    }
    {
      # The door's name is a contract file both hosts import (evo-x2's
      # registry asserts the name against the same list).
      name = "installed: the AI route is evo-x2's ai-meter over the LAN door, a name the fleet's DNS list carries";
      pass =
        installed.broadwell.crush.aiMeterUrl
        == "https://${aiMeterApi.subdomain}.${installed.networking.domain}"
        &&
          installed.broadwell.crush.aiMeterHealthUrl
          == "https://${aiMeterApi.subdomain}.${installed.networking.domain}${aiMeterApi.healthPath}"
        && builtins.elem aiMeterApi.subdomain dnsLocal.localSubdomains
        && installed.broadwell.crush.clientKeyPath == "/run/secrets/${clientKey}";
    }
    {
      name = "installed: exactly one certificate is trusted on top of the public bundle: the dnsblockd CA, one PEM block";
      pass =
        trustedCertificates == [ dnsblockdCaPem ]
        && lib.hasPrefix "-----BEGIN CERTIFICATE-----\n" dnsblockdCaPem
        && lib.hasSuffix "\n-----END CERTIFICATE-----" dnsblockdCaPem
        && builtins.length (lib.splitString "-----BEGIN CERTIFICATE-----" dnsblockdCaPem) == 2
        && !lib.hasInfix "\n " dnsblockdCaPem;
    }
    {
      name = "installed: each secret is declared only once its file is armed (the client key, the runner's registration token, the watchdog's webhook)";
      pass =
        (armed || !builtins.elem clientKey declaredKeys)
        && (runner.registrationArmed || !builtins.elem registration declaredKeys)
        && (installed.broadwell.watchdog.webhookArmed || !builtins.elem webhookKey declaredKeys);
    }
    {
      name = "installed: no secret is declared beyond the client key, the runner's registration token, the NetBird enrollment key and the watchdog's webhook (the last two only while their files are in the tree)";
      pass =
        builtins.all (
          key:
          key == clientKey || key == registration || key == netbirdSetupKey || key == webhookKey
        ) declaredKeys
        && (builtins.elem netbirdSetupKey declaredKeys) == netbirdKeyIsArmed
        && (builtins.elem webhookKey declaredKeys) == installed.broadwell.watchdog.webhookArmed;
    }
    {
      name = "installed: once armed, exactly the ai-meter client key is declared for lars, and no provider key";
      pass =
        !armed
        || (
          builtins.filter (
            key: key != registration && key != netbirdSetupKey && key != webhookKey
          ) declaredKeys
          == [ clientKey ]
          && installed.sops.secrets.${clientKey}.sopsFile == installed.broadwell.crush.clientKeyFile
          && installed.sops.secrets.${clientKey}.key == "client_key"
          && installed.sops.secrets.${clientKey}.owner == "lars"
          && installed.sops.secrets.${clientKey}.group == "users"
          && installed.sops.secrets.${clientKey}.mode == "0400"
        );
    }
    {
      name = "arming rule: no `&broadwell` anchor in .sops.yaml, not armed";
      pass = armedWith (sopsYaml null) (keyFile [ ]) == false;
    }
    {
      name = "arming rule: anchor registered, file not encrypted for it, not armed";
      pass = armedWith (sopsYaml (recipient "b")) (keyFile [ (recipient "e") ]) == false;
    }
    {
      name = "arming rule: anchor registered and file encrypted for it, armed";
      pass = armedWith (sopsYaml (recipient "b")) (keyFile [
        (recipient "e")
        (recipient "b")
      ]);
    }
    {
      name = "arming rule: a reinstalled host (new anchor, file still on the old key), not armed";
      pass =
        armedWith (sopsYaml (recipient "n")) (keyFile [
          (recipient "e")
          (recipient "b")
        ]) == false;
    }
    {
      name = "arming rule: the recipient the deploy script compares the machine's host key with is the anchor, and empty without one";
      pass =
        recipientWith (sopsYaml null) (keyFile [ ]) == ""
        && recipientWith (sopsYaml (recipient "b")) (keyFile [ (recipient "e") ]) == recipient "b";
    }
    {
      name = "runner: the forgejo name is one the fleet's DNS list carries";
      pass = builtins.elem "forgejo" dnsLocal.localSubdomains;
    }
    {
      name = "runner: every assertion of the installed configuration holds";
      pass = builtins.all (assertion: assertion.assertion) installed.assertions;
    }
  ]
  ++ runnerCases
  ++ mutationCases
  ++ watchdogCases
  ++ watchdogMutationCases
  ++ watchdogArmedCases
  ++ desktopCases
  ++ desktopMutationCases
  ++ netbirdCases
  ++ netbirdLoginCases
  ++ netbirdLoginMutationCases
  ++ [
    {
      # The label is refused where it is written, before anything is built.
      name = "runner: the native label is refused at evaluation";
      pass = builtins.any (assertion: !assertion.assertion) (brokenConfig theNativeLabel).assertions;
    }
    {
      # The switch that lets this runner take evo-x2's two labels: on, the
      # runner declares them beside its own and every assertion holds.
      name = "runner: takeSharedLabels on declares evo-x2's two labels beside its own, and nothing else";
      pass =
        let
          switched = brokenConfig { broadwell.forgejoRunner.takeSharedLabels = true; };
        in
        (runnerOf switched).runner.labels == [
          "broadwell:host"
          "native:host"
          "ubuntu-latest:host"
        ]
        && builtins.all (assertion: assertion.assertion) switched.assertions;
    }
    {
      name = "runner: takeSharedLabels on without both shared labels is refused at evaluation";
      pass =
        builtins.any (assertion: !assertion.assertion)
        ((brokenConfig {
          broadwell.forgejoRunner.takeSharedLabels = true;
          services.forgejo-runner.instances.broadwell.settings.runner.labels = lib.mkForce [
            "broadwell:host"
            "native:host"
          ];
        }).assertions);
    }
    {
      name = "runner: the opt-out label evo-x2 is refused at evaluation";
      pass =
        builtins.any (assertion: !assertion.assertion)
        ((brokenConfig {
          services.forgejo-runner.instances.broadwell.settings.runner.labels = lib.mkForce [
            "broadwell:host"
            "evo-x2:host"
          ];
        }).assertions);
    }
    {
      name = "runner arming rule: no registration file, not armed";
      pass = registrationArmedWith (sopsYaml (recipient "b")) null == false;
    }
    {
      name = "runner arming rule: anchor registered, file encrypted for nobody, not armed";
      pass = registrationArmedWith (sopsYaml (recipient "b")) "" == false;
    }
    {
      name = "runner arming rule: anchor registered, file not encrypted for it, not armed";
      pass = registrationArmedWith (sopsYaml (recipient "b")) (keyFile [ (recipient "e") ]) == false;
    }
    {
      name = "runner arming rule: anchor registered and file encrypted for it, armed";
      pass = registrationArmedWith (sopsYaml (recipient "b")) (keyFile [ (recipient "b") ]);
    }
    {
      name = "runner arming rule: no anchor, file encrypted for the key of a former installation, not armed";
      pass =
        registrationArmedWith (sopsYaml null) (keyFile [ (recipient "b") ]) == false
        && registrationArmedWith (sopsYaml (recipient "n")) (keyFile [ (recipient "b") ]) == false;
    }
    {
      name = "netbird arming rule: no setup key file, not armed";
      pass = netbirdArmedWith (sopsYaml (recipient "b")) null == false;
    }
    {
      name = "netbird arming rule: anchor registered, file encrypted for nobody, not armed";
      pass = netbirdArmedWith (sopsYaml (recipient "b")) "" == false;
    }
    {
      name = "netbird arming rule: anchor registered, file not encrypted for it, not armed";
      pass = netbirdArmedWith (sopsYaml (recipient "b")) (keyFile [ (recipient "e") ]) == false;
    }
    {
      name = "netbird arming rule: anchor registered and file encrypted for it, armed";
      pass = netbirdArmedWith (sopsYaml (recipient "b")) (keyFile [ (recipient "b") ]);
    }
    {
      name = "netbird arming rule: no anchor, file encrypted for the key of a former installation, not armed";
      pass =
        netbirdArmedWith (sopsYaml null) (keyFile [ (recipient "b") ]) == false
        && netbirdArmedWith (sopsYaml (recipient "n")) (keyFile [ (recipient "b") ]) == false;
    }
  ];
  broken = map (case: case.name) (builtins.filter (case: !case.pass) cases);

  rcFile = pkgs.writeText "broadwell-crushrc" rcText;
  caFile = pkgs.writeText "broadwell-dnsblockd-ca.pem" dnsblockdCaPem;
  # sha256 of the CA's DER form. The certificate is the one in
  # platforms/nixos/system/dns-blocker-config.nix; a rotated CA updates it.
  dnsblockdCaDerSha256 = "eea9e1be592b9d7b194a08714a2bfbeca67f961d307b214cd2ce82c6b60d4988";

  rcChecks = pkgs.runCommand "broadwell-config-test" { nativeBuildInputs = [ pkgs.openssl ]; } ''
        fail() { echo "broadwell-config test FAILED: $1" >&2; exit 1; }
        bash -n ${rcFile} || fail "broadwell's rendered crushrc is not valid bash"
        grep -qF -- '${rendererZaiLine}' ${rcFile} \
          || fail "broadwell's rendered crushrc lost the renderer's zai key line, which the metered provider add overrides"
        grep -qF -- 'if crush_at_least 0.105; then' ${rcFile} \
          || fail "broadwell's rendered crushrc lost the version gate around default-mode"
        grep -qF -f ${pkgs.writeText "metered-zai" meteredZai} ${rcFile} \
          || fail "broadwell's rendered crushrc no longer routes zai through the ai-meter LAN door"
        grep -qF -f ${pkgs.writeText "metered-gemini" meteredGemini} ${rcFile} \
          || fail "broadwell's rendered crushrc no longer routes gemini through the ai-meter LAN door"
        grep -qF -f ${pkgs.writeText "health-gate" healthGate} ${rcFile} \
          || fail "broadwell's rendered crushrc lost the body-checked health gate in front of the metered providers"
        # Later statements win: the metered line must follow the renderer's.
        key_line=$(grep -nF -- '${rendererZaiLine}' ${rcFile} | cut -d: -f1)
        metered_line=$(grep -nF -f ${pkgs.writeText "metered-zai" meteredZai} ${rcFile} | cut -d: -f1)
        test -n "$key_line" && test -n "$metered_line" && test "$key_line" -lt "$metered_line" \
          || fail "the metered zai line does not follow the renderer's crush_key line"
        openssl x509 -in ${caFile} -noout -checkend 86400 2>/dev/null \
          || fail "the dnsblockd CA broadwell trusts expires within a day (rotate it in platforms/nixos/system/dns-blocker-config.nix)"
        test "$(openssl x509 -in ${caFile} -outform DER | sha256sum | cut -d' ' -f1)" = "${dnsblockdCaDerSha256}" \
          || fail "the certificate in security.pki.certificates is not the dnsblockd CA of platforms/nixos/system/dns-blocker-config.nix"
        test "$(openssl x509 -in ${caFile} -noout -ext basicConstraints | tail -n 1 | tr -d ' ')" = "CA:TRUE" \
          || fail "the certificate in security.pki.certificates is not a CA"

        # The lid backlight handler (platforms/nixos/broadwell/lid.nix) against
        # fake trees: closed, open, a second event while closed, and the VM.
        lid_fake=$(mktemp -d)
        lid_mk() {
          mkdir -p "$lid_fake/$1/backlight/intel_backlight" "$lid_fake/$1/lid/LID0" "$lid_fake/$1/run"
          echo 937 > "$lid_fake/$1/backlight/intel_backlight/max_brightness"
          echo "$3" > "$lid_fake/$1/backlight/intel_backlight/brightness"
          [ -z "$2" ] || echo "state: $2" > "$lid_fake/$1/lid/LID0/state"
        }
        lid_run() {
          LID_BACKLIGHT_ROOT="$lid_fake/$1/backlight" LID_LID_STATE_DIR="$lid_fake/$1/lid" LID_BACKLIGHT_SAVED_DIR="$lid_fake/$1/run" \
            "${lidBacklight}" > "$lid_fake/out" 2>&1 \
            || fail "the lid backlight handler exits non-zero ($1): $(cat "$lid_fake/out")"
        }
        lid_value() { cat "$lid_fake/$1/backlight/intel_backlight/brightness"; }
        lid_saved() { cat "$lid_fake/$1/run/intel_backlight" 2>/dev/null || echo none; }
        lid_mk a closed 600
        lid_run a
        test "$(lid_value a)" = 0 || fail "lid closed: the backlight is not off"
        test "$(lid_saved a)" = 600 || fail "lid closed: the brightness to restore was not kept"
        echo 1 > "$lid_fake/a/backlight/intel_backlight/brightness"
        lid_run a
        test "$(lid_saved a)" = 600 || fail "a second lid event while closed made 0 the value to restore"
        echo "state: open" > "$lid_fake/a/lid/LID0/state"
        lid_run a
        test "$(lid_value a)" = 600 || fail "lid open: the backlight is not back at its saved value"
        test "$(lid_saved a)" = none || fail "lid open: the saved brightness outlived the reopening"
        # No lid state readable (a machine without a lid): nothing is touched.
        lid_mk b "" 600
        lid_run b
        test "$(lid_value b)" = 600 || fail "without a readable lid state the handler touched the backlight"
        grep -q "no readable lid state" "$lid_fake/out" || fail "without a readable lid state the handler said nothing"
        # No backlight (the VM): exit 0.
        lid_mk c closed 600
        mv "$lid_fake/c/backlight" "$lid_fake/c/backlight-away"
        lid_run c

        # The runner's registration leg (platforms/nixos/broadwell/forgejo-runner.nix)
        # against a fake forgejo: `act_runner` is a script that records its
        # arguments and answers as `register` does, with a .runner file holding
        # the pair. The script under test is the one the unit runs.
        reg=$(mktemp -d)
        mkdir -p "$reg/bin" "$reg/first" "$reg/second" "$reg/bare" "$reg/refused" "$reg/no-pair" "$reg/leftover"
        cat > "$reg/bin/act_runner" <<'FAKE'
        #!/bin/sh
        echo "act_runner $*" >> "$REG/calls"
        if [ "''${REGISTER_FAILS:-0}" = 1 ]; then
          echo "fake forgejo: the token is not valid" >&2
          exit 1
        fi
        if [ "''${REGISTER_NO_PAIR:-0}" = 1 ]; then
          echo '{"id":1,"name":"broadwell"}' > .runner
        else
          echo '{"id":1,"uuid":"11111111-2222-3333-4444-555555555555","token":"the-runner-secret","name":"broadwell"}' > .runner
        fi
    FAKE
        chmod +x "$reg/bin/act_runner"
        printf 'registration_token: the-registration-token\n' > "$reg/token.yaml"
        # As sops-nix renders the secret: the value of the one key, bare, with
        # no newline (the laptop's first deploy, 2026-12-16).
        printf 'the-registration-token' > "$reg/bare.yaml"
        printf 'registration_token:  spaced-token-0123456789abcd  \n' > "$reg/spaced.yaml"
        echo "another_key: x" > "$reg/nokey.yaml"
        : > "$reg/empty.yaml"
        # reg_rc <state directory> <token file> [VARIABLE=value ...]: the leg once. Prints the exit code, the output in $REG/out.
        reg_rc() {
          # The builder runs under `set -e`: a leg that must fail would end the
          # build here instead of reporting its code.
          local state=$1 token_file=$2 code
          shift 2
          set +e
          env REG="$reg" "$@" "${registerScript installed}" "$reg/bin/act_runner" "$state" "$token_file" > "$reg/out" 2>&1
          code=$?
          set -e
          echo $code
        }
        reg_must() { # <what> <state directory> <token file> [VARIABLE=value ...]
          local what=$1
          shift
          rc=$(reg_rc "$@")
          test "$rc" = 0 || fail "register, $what: exit code $rc: $(cat "$reg/out")"
        }
        reg_must_not() {
          local what=$1
          shift
          rc=$(reg_rc "$@")
          test "$rc" != 0 || fail "register, $what: it exited 0: $(cat "$reg/out")"
        }

        : > "$reg/calls"
        reg_must "a first start with a token" "$reg/first" "$reg/token.yaml"
        test "$(cat "$reg/first/.uuid")" = 11111111-2222-3333-4444-555555555555 \
          || fail "register: .uuid is not the uuid the forgejo answered"
        test "$(cat "$reg/first/.token")" = the-runner-secret \
          || fail "register: .token is not the token the forgejo answered"
        test "$(stat -c '%a' "$reg/first/.uuid")" = 400 && test "$(stat -c '%a' "$reg/first/.token")" = 400 \
          || fail "register: the pair is readable by others than its owner"
        # The pair is root's alone (this builder is not root): nothing hands it
        # to the unit's user or to a job. The number of a dynamic user changes
        # with every switch, and a file of an earlier start may be nobody's.
        ! grep -q chown "${registerScript installed}" \
          || fail "register: something gives the pair away (chown): only root reads it, in the render leg"
        test ! -e "$reg/first/.runner" || fail "register: the .runner file is left beside the pair (a second connection source)"
        want="act_runner register --no-interactive --instance ${runner.url} --name broadwell --labels ${lib.concatStringsSep "," runner.labels} --token the-registration-token"
        test "$(cat "$reg/calls")" = "$want" \
          || fail "register: the forgejo was asked as: $(cat "$reg/calls")"
        ! grep -q "nothing to do" "$reg/out" || fail "register: a first start said there was nothing to do"
        grep -q "the identity is written" "$reg/out" || fail "register: a first start does not say what it did: $(cat "$reg/out")"
        ! grep -q the-runner-secret "$reg/out" || fail "register: the runner's own token is printed"
        ! grep -q the-registration-token "$reg/out" || fail "register: the registration token is printed"

        : > "$reg/calls"
        reg_must "a second start" "$reg/first" "$reg/token.yaml"
        test ! -s "$reg/calls" || fail "register: a second start asked the forgejo again"
        grep -q "nothing to do" "$reg/out" || fail "register: a second start does not say the identity is there: $(cat "$reg/out")"
        test "$(cat "$reg/first/.token")" = the-runner-secret || fail "register: a second start changed the identity"

        : > "$reg/calls"
        reg_must "a token as sops-nix renders it, bare" "$reg/bare" "$reg/bare.yaml"
        test "$(cat "$reg/bare/.token")" = the-runner-secret || fail "register: a bare token was not read"
        test "$(cat "$reg/calls")" = "$want" || fail "register: with a bare token the forgejo was asked as: $(cat "$reg/calls")"
        : > "$reg/calls"
        reg_must "a token with spaces around it" "$reg/second" "$reg/spaced.yaml"
        test "$(cat "$reg/second/.token")" = the-runner-secret || fail "register: a token with spaces around it was not read"
        grep -q -- "--token spaced-token-0123456789abcd" "$reg/calls" || fail "register: the spaces of the token were not cut: $(cat "$reg/calls")"

        # Where the unit runs, the state directory is a SYMLINK (a dynamic user's
        # state lives under /var/lib/private): the leg runs once through a link.
        : > "$reg/calls"
        mkdir "$reg/linked-real"
        ln -s "$reg/linked-real" "$reg/linked"
        reg_must "a state directory that is a symlink" "$reg/linked" "$reg/token.yaml"
        test "$(cat "$reg/linked-real/.token")" = the-runner-secret || fail "register: through a link the pair is not written into the directory"
        test ! -e "$reg/linked-real/.runner" || fail "register: through a link the .runner file is left behind"

        : > "$reg/calls"
        reg_must_not "a token file that is empty" "$reg/refused" "$reg/empty.yaml"
        test ! -s "$reg/calls" || fail "register: it asked the forgejo with an empty token file"
        test ! -e "$reg/refused/.uuid" && test ! -e "$reg/refused/.token" || fail "register: an empty token file still wrote an identity"
        reg_must_not "no identity and no token file" "$reg/refused" "$reg/absent.yaml"
        grep -q "docs/services/broadwell.md" "$reg/out" || fail "register: without a token it does not name the runbook: $(cat "$reg/out")"
        test ! -s "$reg/calls" || fail "register: it asked the forgejo without a token"
        test ! -e "$reg/refused/.uuid" && test ! -e "$reg/refused/.token" || fail "register: it wrote an identity without a token"
        reg_must_not "a token file without the key" "$reg/refused" "$reg/nokey.yaml"
        test ! -s "$reg/calls" || fail "register: it asked the forgejo with a token file that holds no token"
        reg_must_not "a forgejo that refuses" "$reg/refused" "$reg/token.yaml" REGISTER_FAILS=1
        grep -q "the token is not valid" "$reg/out" || fail "register: the forgejo's reason is not in the output"
        test ! -e "$reg/refused/.uuid" && test ! -e "$reg/refused/.token" || fail "register: a refused registration still wrote an identity"
        reg_must_not "a forgejo that answers without the pair" "$reg/no-pair" "$reg/token.yaml" REGISTER_NO_PAIR=1
        test ! -e "$reg/no-pair/.uuid" && test ! -e "$reg/no-pair/.token" \
          || fail "register: an answer without the pair still wrote an identity"
        test ! -e "$reg/no-pair/.runner" || fail "register: an answer without the pair leaves a .runner behind"

        # A registration left over from an earlier attempt (another instance,
        # another pair) is not carried into this one.
        echo '{"uuid":"99999999-9999-9999-9999-999999999999","token":"stale"}' > "$reg/leftover/.runner"
        reg_must "a leftover .runner" "$reg/leftover" "$reg/token.yaml"
        test "$(cat "$reg/leftover/.token")" = the-runner-secret || fail "register: a leftover .runner is reused"

        touch $out
  '';
in
if broken == [ ] then
  rcChecks
else
  throw ''
    broadwell-config test FAILED for:
      ${lib.concatStringsSep "\n  " broken}
    broadwell's installed configuration drifted from
    systems/broadwell-modules.nix and platforms/nixos/broadwell/default.nix,
    or the arming rule changed. The names above say which pin broke; the
    design is in docs/services/broadwell.md.
  ''
