# The Forgejo runner of broadwell: this laptop runs CI jobs for the Forgejo on
# evo-x2 (2026-12-16). Runbook: docs/services/broadwell.md, "The runner".
#
# Why: evo-x2 is often overloaded, and its one runner adds to it. Measured on
# its runner from 2026-12-14 to 16: 81 jobs, about 25 hours of job time, in two
# slots, beside the desktop and the agent sessions. A job on this machine costs
# evo-x2 nothing.
#
# What it takes: `broadwell`, the label a workflow asks for (`runs-on:
# broadwell`). With takeSharedLabels on it declares evo-x2's two labels as
# well (`native`, `ubuntu-latest`), and an idle runner here takes those jobs
# first: it polls every two seconds, evo-x2's runner every fifteen, and the
# server has no priority (the first runner whose labels fit takes the job).
# A job that must stay on evo-x2 says `runs-on: evo-x2`: seven jobs in six
# workflow files of three repositories write state under
# /mnt/buildcache/ci-runner-cache that exists on evo-x2 only (three jobs of
# gogenfilter, two of eventcatalog-hub, the website deploy of
# artmann-technologies-website), so the switch stays off until they do
# (docs/services/broadwell.md, "The runner").
# With two cores and 8 GB this machine is for the light jobs: lint, format,
# evaluation, small builds. It holds no provider key (owner ruling 2026-12-12)
# and nothing from evo-x2's catalogue.
#
# How it is built: the nixpkgs module (services.forgejo-runner, the v13
# daemon: a uuid and a token per connection), shaped like evo-x2's runner
# (modules/nixos/services/forgejo.nix): host mode, the same tools on PATH, the
# same three cache variables, a drain instead of a kill on a restart. Three
# things differ, each because of this host:
#
#   the identity   is registered ONCE, from a registration token in a sops
#                  file. evo-x2 mints a token at every start through its local
#                  forgejo; this box has no forgejo to run and gets no admin
#                  credential. Once the identity is written the token is not
#                  read again, and its file can go.
#   the boot       does not wait for it. The unit is in no target: a timer
#                  starts it two minutes after a boot and every minute after
#                  that, so a Forgejo that is down holds no boot job, and no
#                  start limit is ever hit. On a machine with neither an
#                  identity nor a token every start is skipped (the unit's
#                  condition): inactive, not failed.
#   the cache      is on this disk (/var/lib/forgejo-runner-cache), capped by
#                  the trim script evo-x2 runs (scripts/ci-runner-cache-trim.sh),
#                  at 30 GiB.
#
# What the unit's memory cap does not cover: nix builds run in nix-daemon's
# cgroup. They are bounded three ways: one derivation at a time, four threads
# each (nix.extraOptions below), and the daemon's own cap (4 GB before the
# kernel reclaims hard, 5 GB before it kills, no swap).
#
# What proves it: tests/test-broadwell-config.nix pins the shape and runs the
# registration leg against a fake `act_runner`; tests/test-broadwell-runner.nix
# boots this module list beside a Forgejo and lets a job run; the `runner`
# section of scripts/broadwell-verify.sh proves it on the laptop.
{
  config,
  lib,
  pkgs,
  options,
  ...
}:
let
  cfg = config.broadwell.forgejoRunner;

  name = "broadwell";
  unit = "forgejo-runner-${name}";
  instance = config.services.forgejo-runner.instances.${name};
  runnerPackage = pkgs.forgejo-runner;
  stateDir = "/var/lib/forgejo-runner/${name}";

  cacheGroup = "forgejo-runner-cache";
  cacheRoot = "/var/lib/forgejo-runner-cache";
  # The cgroup.procs file of the runner unit: the trim script deletes nothing
  # while it holds more than one process (a job is running).
  runnerCgroupProcs = "/sys/fs/cgroup/system.slice/${unit}.service/cgroup.procs";

  registrationSecret = ../../../platforms/nixos/secrets/forgejo-runner-broadwell.yaml;
  # Who may decrypt the two files this platform declares: the parser both
  # arming rules share.
  sopsRecipients = import ./sops-recipients.nix;

  # The tools a job finds on PATH, the list evo-x2's runner gives its jobs
  # (modules/nixos/services/forgejo.nix: the hub workflow's first run died on
  # a missing gzip). The nixpkgs module adds its own small set beside it.
  jobTools = [
    pkgs.nix
    pkgs.jq
    pkgs.python3
    pkgs.go
    pkgs.git
    pkgs.nodejs
    pkgs.gzip
    pkgs.gnutar
    pkgs.gcc
    pkgs.curl
  ];

  # What the runner is really given, after every module had its say: the
  # two assertions below read this, not the option, so a second definition of
  # the labels cannot go round them.
  runnerLabels = config.services.forgejo-runner.instances.${name}.settings.runner.labels or [ ];

  runnerSettings = {
    # debug, for the reason evo-x2 gives: at info the journal is silent
    # between a task's receipt and its end; debug adds the job's own progress.
    log.level = "debug";
    # Two cores: one job at a time.
    runner.capacity = 1;
    runner.labels = cfg.labels;
    # Let a running job finish for a minute on a restart, instead of killing
    # it; the unit's stop timeout outlives the wait.
    runner.shutdown_timeout = "60s";
  };

  # Root leg, once in the life of an identity: register the runner at the
  # Forgejo and keep the pair the daemon connects with. After that the two
  # files are the identity and this script says so and exits 0.
  #
  # Three arguments, all from the unit line: the runner binary (the legacy
  # name of the same program the daemon runs under), the state directory and
  # the token file. tests/test-broadwell-config.nix runs this text against a
  # fake binary and fake directories, which is why they are arguments.
  register = pkgs.writeShellApplication {
    name = "forgejo-runner-broadwell-register";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnused
      pkgs.jq
    ];
    text = ''
      runner_bin=''${1:?the runner binary}
      state=''${2:?the state directory}
      token_file=''${3:?the registration token file}
      if [ ! -x "$runner_bin" ]; then
        echo "registration: there is no runner binary at '$runner_bin'" >&2
        exit 1
      fi
      if [ -s "$state/.uuid" ] && [ -s "$state/.token" ]; then
        echo "registration: the identity is present, nothing to do"
        exit 0
      fi
      if [ -z "$token_file" ] || [ ! -r "$token_file" ]; then
        echo "registration: there is no registration token at '$token_file'." >&2
        echo "Mint one on evo-x2 and put it in platforms/nixos/secrets/forgejo-runner-broadwell.yaml (docs/services/broadwell.md, \"The runner\")" >&2
        exit 1
      fi
      # sops-nix renders the value of the one key the secret names: the bare
      # token, no line of its own and no newline (the first deploy of
      # 2026-12-16 found it so). A whole YAML file is read as well.
      token="$(sed -n 's/^registration_token:[[:space:]]*//p' "$token_file" | head -n 1)"
      [ -n "$token" ] || token="$(head -n 1 "$token_file")"
      token="$(printf '%s' "$token" | tr -d '[:space:]')"
      # A registration token is twenty or more signs of base64's alphabet,
      # and nothing else is taken for one: another key's line is no token.
      if [ "''${#token}" -lt 20 ]; then
        echo "registration: $token_file holds no registration token" >&2
        exit 1
      fi
      case "$token" in
        *[!A-Za-z0-9_-]*)
          echo "registration: $token_file holds no registration token (another key's line is not one)" >&2
          exit 1
          ;;
      esac
      cd "$state"
      rm -f ./.runner
      # The token is the one argument a process list could show, for the
      # moment of this call: `register` takes no file and no variable. The
      # box has one account that could look (the owner's), and the token is
      # retired with the secret file once the identity exists.
      # Whatever the forge answers, a `.runner` is not left behind: the
      # daemon reads its connection from the rendered config, and a `.runner`
      # beside it is a second connection source, which v13 refuses.
      if ! "$runner_bin" register --no-interactive \
        --instance ${lib.escapeShellArg cfg.url} \
        --name ${lib.escapeShellArg name} \
        --labels ${lib.escapeShellArg (lib.concatStringsSep "," cfg.labels)} \
        --token "$token"; then
        rm -f ./.runner
        echo "registration: the Forgejo at ${cfg.url} refused the registration (its reason is above). A registration token is minted on evo-x2 for a short life: a fresh one may be needed (docs/services/broadwell.md, \"The runner\")" >&2
        exit 1
      fi
      uuid="$(jq -r '.uuid // empty' ./.runner)"
      secret="$(jq -r '.token // empty' ./.runner)"
      if [ -z "$uuid" ] || [ -z "$secret" ]; then
        rm -f ./.runner
        echo "registration: register left no uuid and token in $state/.runner" >&2
        exit 1
      fi
      # The pair is root's alone. Only the render leg reads it, and that
      # leg is root's too: the number of a dynamic user changes with every
      # switch (evo-x2 learned it on 2026-11-08), so nothing may depend on
      # a file of the unit's user being readable at the next start (the VM
      # test met a pair the render could not read on 2026-12-16). Neither
      # the daemon nor a job can read the pair: the daemon gets what it
      # needs in the rendered connection.
      printf '%s' "$uuid" > "$state/.uuid"
      printf '%s' "$secret" > "$state/.token"
      chmod 0400 "$state/.uuid" "$state/.token"
      rm -f ./.runner
      echo "registration: the identity is written (uuid ''${uuid:0:8}...)"
    '';
  };

  # Root leg at every start: the workspaces of the jobs that ran before.
  # No job runs while the unit starts, and a workspace made by the dynamic
  # user of an earlier start may belong to a number nobody has now: the
  # next job could not write into it (evo-x2's run #235 class). A start
  # with a clean tree cannot meet one, and the tree cannot grow.
  cleanWorkspaces = pkgs.writeShellApplication {
    name = "forgejo-runner-broadwell-clean";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      rm -rf --one-file-system ${stateDir}/.cache/act
    '';
  };

  # The connection the daemon runs with, at every start: the store config
  # with the identity's pair in place of the placeholders. A root leg, as on
  # evo-x2: it reads the pair, which is root's. The rendered file is made
  # the unit's own user's, for that user alone: the owner of the state
  # directory, which is what `.` is here (the path the unit names is a
  # symlink to it). replace-secret, so the token is never on a command line.
  render = pkgs.writeShellApplication {
    name = "forgejo-runner-broadwell-render";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.replace-secret
    ];
    text = ''
      cp ${instance.configFile} ./connection-config.yaml
      chmod u+w ./connection-config.yaml
      ${lib.getExe pkgs.replace-secret} '@UUID@' ./.uuid ./connection-config.yaml
      ${lib.getExe pkgs.replace-secret} '@TOKEN@' ./.token ./connection-config.yaml
      chown "$(stat -c '%u:%g' .)" ./connection-config.yaml
      chmod 0400 ./connection-config.yaml
    '';
  };

  # Not in the boot transaction (see the head): this timer is what starts
  # the runner, two minutes after a boot and every minute after that (evo-x2
  # runs the same at one minute): a token that arrives, or a stop, is a
  # minute old at most.
  ensure = pkgs.writeShellScript "forgejo-runner-broadwell-ensure" ''
    state="$(${pkgs.systemd}/bin/systemctl show -p ActiveState --value ${unit}.service)"
    case "$state" in
      active | activating | deactivating | reloading) exit 0 ;;
    esac
    ${pkgs.systemd}/bin/systemctl reset-failed ${unit}.service 2>/dev/null || true
    ${pkgs.systemd}/bin/systemctl start --no-block ${unit}.service
  '';

  # The same text evo-x2's timer runs, with this host's numbers. The script
  # is repo-file-backed so the fixture (checks.ci-runner-cache-trim-selftest)
  # and this unit execute one text.
  trimScript = pkgs.writeShellApplication {
    name = "forgejo-runner-cache-trim";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
      pkgs.gawk
      pkgs.gnugrep
      pkgs.gnused
      pkgs.util-linux
    ];
    text = builtins.readFile ../../../scripts/ci-runner-cache-trim.sh;
  };
in
{
  options.broadwell.forgejoRunner = {
    enable = lib.mkEnableOption ''
      the Forgejo runner: a host-mode runner for the Forgejo on evo-x2 that
      takes the jobs whose workflow says `runs-on: broadwell`, with the Go,
      npm and nix build caches on this disk
    '';

    url = lib.mkOption {
      type = lib.types.str;
      default = "https://forgejo.${config.networking.domain}";
      description = ''
        The Forgejo this runner connects to, as the jobs reach it from here:
        through evo-x2's Caddy, under the dnsblockd CA the system bundle
        trusts. tests/test-broadwell-runner.nix points it at its own.
      '';
    };

    takeSharedLabels = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Declare evo-x2's two labels (`native`, `ubuntu-latest`) beside this
        machine's own. An idle runner here then takes the jobs of those labels
        first: it polls every two seconds and evo-x2's runner every fifteen.
        A job that must stay on evo-x2 says `runs-on: evo-x2`.
      '';
    };

    labels = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "broadwell:host"
      ]
      ++ lib.optionals cfg.takeSharedLabels [
        "native:host"
        "ubuntu-latest:host"
      ];
      description = ''
        What a workflow asks for to run a job here (`runs-on: broadwell`), and
        with takeSharedLabels the two labels it shares with evo-x2. Never
        `evo-x2`: that label is the opt-out from this machine.
      '';
    };

    registrationFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = if builtins.pathExists registrationSecret then registrationSecret else null;
      description = ''
        The encrypted file holding the one-time registration token
        (`registration_token`), or null: before it exists, and after the
        runner is registered.
      '';
    };

    registrationArmed = lib.mkOption {
      type = lib.types.bool;
      readOnly = true;
      default =
        cfg.registrationFile != null
        && cfg.ageRecipient != ""
        && builtins.elem cfg.ageRecipient (sopsRecipients.ofFile cfg.registrationFile);
      description = ''
        True once the registration file exists and carries the age recipient
        .sops.yaml binds to `&broadwell`. The secret is declared only then:
        sops-nix installs every declared secret in one transaction, so a file
        this host cannot decrypt would fail the activation.
      '';
    };

    ageRecipient = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = config.broadwell.crush.ageRecipient;
      description = ''
        The age recipient .sops.yaml binds to `&broadwell`, empty while the
        anchor does not exist (the same value the ai-meter client key is armed by).
      '';
    };

    registrationTokenPath = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default =
        config.sops.secrets.forgejo-runner-registration.path or "/run/secrets/forgejo-runner-registration";
      description = "Where sops-nix renders the registration token (once armed).";
    };

    stateDir = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = stateDir;
      description = "The runner's state directory: its identity (.uuid, .token), the rendered connection and the job workspaces.";
    };

    cacheRoot = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = cacheRoot;
      description = "The cache tree of the jobs (Go module and build caches, npm), capped by cacheLimitBytes.";
    };

    cacheLimitBytes = lib.mkOption {
      type = lib.types.ints.positive;
      default = 30 * 1024 * 1024 * 1024;
      description = "Disk usage in bytes at which the cache tree counts as over its cap.";
    };

    unit = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = "${unit}.service";
      description = "The runner's unit, for the verify script and the docs.";
    };

    nixBuildJobs = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 1;
      description = ''
        How many derivations nix builds at once on this machine while it runs
        CI. nix.conf puts extraOptions last and the last line wins, so this
        replaces the shared setting, which is evo-x2's (4).
      '';
    };

    nixBuildCores = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 4;
      description = "How many threads one build gets (this machine has four: two cores, hyperthreading).";
    };

    extraJobTools = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = ''
        Additional packages placed on the job PATH beside jobTools (the
        installed machine adds the fleet BuildFlow binary so jobs can call
        `buildflow` without installing it).
      '';
    };
  };

  config = lib.mkIf cfg.enable (
    {
      assertions = [
        {
          assertion = runnerLabels != [ ] && builtins.all (label: lib.hasSuffix ":host" label) runnerLabels;
          message = "broadwell.forgejoRunner.labels must name host labels (\"name:host\"): this box has no container runtime, got ${lib.concatStringsSep ", " cfg.labels}";
        }
        {
          assertion = !builtins.any (label: lib.hasPrefix "evo-x2" label) runnerLabels;
          message = "broadwell.forgejoRunner.labels must not carry the label `evo-x2`: a job says `runs-on: evo-x2` to stay off this machine (docs/services/broadwell.md, \"The runner\")";
        }
        {
          assertion =
            cfg.takeSharedLabels
            -> builtins.all (label: builtins.elem label runnerLabels) [
              "native:host"
              "ubuntu-latest:host"
            ];
          message = "broadwell.forgejoRunner.takeSharedLabels is on, but the runner does not declare evo-x2's two labels";
        }
        {
          assertion =
            !cfg.takeSharedLabels
            -> !(
              builtins.any (
                label: lib.hasPrefix "native" label || lib.hasPrefix "ubuntu-latest" label
              ) runnerLabels
            );
          message = "broadwell.forgejoRunner.labels must not carry evo-x2's labels `native` and `ubuntu-latest` while takeSharedLabels is off: workflows on them name paths that exist on evo-x2 only (docs/services/broadwell.md, \"The runner\")";
        }
        {
          assertion = cfg.cacheLimitBytes > 2 * 1024 * 1024 * 1024;
          message = "broadwell.forgejoRunner.cacheLimitBytes must leave room for a trim (the script evicts to four fifths of it)";
        }
      ];

      users.groups.${cacheGroup} = { };

      # The cache tree exists before any unit that names it in ReadWritePaths
      # starts. systemd sets a unit's mount namespace up before its first
      # Exec line, a root leg included, and a missing path fails the unit at
      # step NAMESPACE (226) before a script of ours runs: that is what the
      # first VM test saw on 2026-12-16, when a root leg still made the tree.
      # tmpfiles makes it at every activation and at every boot: root's
      # (a DynamicUser cannot own a directory), of the group the runner
      # joins, setgid so what a job makes inherits the group.
      systemd.tmpfiles.rules = [
        "d ${cacheRoot} 2770 root ${cacheGroup} -"
      ];

      services.forgejo-runner = {
        package = runnerPackage;
        instances.${name} = {
          enable = true;
          # The real uuid and token are written into the rendered copy at
          # every start (the render leg, as root): the store copy carries
          # placeholders.
          settings = runnerSettings // {
            server.connections.default = {
              url = cfg.url;
              uuid = "@UUID@";
              token = "@TOKEN@";
            };
          };
        };
      };

      # nix.conf puts extraOptions last, and the last line wins: the shared
      # settings there (4 derivations, 8 threads each) are evo-x2's numbers.
      # One derivation at a time keeps the two cores and the 8 GB to one build.
      nix = {
        extraOptions = lib.mkAfter ''

          # broadwell runs CI on two cores (forgejo-runner.nix)
          build-max-jobs = ${toString cfg.nixBuildJobs}
          cores = ${toString cfg.nixBuildCores}
        '';
        # The daily GC (nix-gc.timer) stops deleting at this much free space:
        # with the shared 30 GB a CI store could grow to 430 GB. 150 GB keeps
        # the store under about 310 GB.
        settings.max-free = 150 * 1024 * 1024 * 1024;
      };

      # A build through nix is nix-daemon's, outside the runner unit's cap.
      # With no swap of its own a build that outruns the box dies at 5 GB in
      # minutes, instead of feeding the two cores to zram for an hour (the
      # Pi's first benchmark run, 2026-12-20). The kill takes the largest
      # process of the cgroup, which is a build, not the daemon.
      systemd.services.nix-daemon.serviceConfig = {
        MemoryHigh = "4G";
        MemoryMax = "5G";
        MemorySwapMax = "0";
      };

      systemd.services.${unit} = {
        wantedBy = lib.mkForce [ ];
        # Enabled is not registered. With neither an identity nor a token
        # on the machine there is nothing this unit could do, so systemd
        # skips the start: inactive, not failed, and no restart loop (the
        # laptop's first day, 2026-12-16: 110 failed starts in two hours,
        # and a boot test's `system` section would count one). Either file
        # lets it run: the pipe makes each a trigger (one that applies is
        # enough). Two plain conditions are one AND, and then a registered
        # machine, whose token is gone, would never start again (the VM
        # test found it, 2026-12-17, before the laptop did).
        unitConfig.ConditionPathExists = [
          "|${stateDir}/.uuid"
          "|${cfg.registrationTokenPath}"
        ];
        # The service's own `path`, which NixOS writes as the unit's PATH
        # (nixpkgs gives the list its first entries). Inside serviceConfig
        # the word is a key systemd does not know: it logs "Unknown key
        # 'path'" for every line and ignores them, and a job then finds no
        # tool (the first deploy, 2026-12-16).
        path = jobTools ++ cfg.extraJobTools;
        serviceConfig = {
          Restart = lib.mkForce "always";
          # Slow enough that the default start limit (five in ten seconds) is
          # never reached: a Forgejo that is down is retried for as long as it
          # is down, without a timer to clear a limit.
          RestartSec = lib.mkForce "30s";
          # Outlives runner.shutdown_timeout, so the drain is never cut short.
          TimeoutStopSec = "120s";
          # The jobs' own processes. A build through nix is nix-daemon's.
          MemoryMax = "5G";
          MemorySwapMax = "3G";
          UMask = "002";
          SupplementaryGroups = [ cacheGroup ];
          ReadWritePaths = [ cacheRoot ];
          Environment = [
            "GOMODCACHE=${cacheRoot}/gomodcache"
            "GOCACHE=${cacheRoot}/gocache"
            "npm_config_cache=${cacheRoot}/npm"
          ];
          ExecStartPre = [
            # Order is the list, and all three lines are root's (`+`):
            # register (once), a clean workspace tree, then the render,
            # which needs the pair the first line may have written. Not in
            # `preStart`: the module system puts that FIRST, and it runs as
            # the unit's own user.
            "+${lib.getExe register} ${lib.getExe' runnerPackage "act_runner"} ${stateDir} ${cfg.registrationTokenPath}"
            "+${lib.getExe cleanWorkspaces}"
            "+${lib.getExe render}"
          ];
          ExecStart = lib.mkForce "${lib.getExe runnerPackage} daemon --config ${stateDir}/connection-config.yaml";
        };
      };

      systemd.services."${unit}-ensure" = {
        description = "Start the Forgejo runner if it is not running";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = ensure;
        };
      };
      systemd.timers."${unit}-ensure" = {
        description = "Start the Forgejo runner outside the boot transaction, and again whenever it is not running";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "2min";
          OnUnitActiveSec = "1min";
          AccuracySec = "1s";
        };
      };

      systemd.services."${unit}-cache-trim" = {
        description = "Keep the Forgejo runner's cache tree under its cap";
        serviceConfig = {
          Type = "oneshot";
          # The shared script trims below a mountpoint only (its guard
          # against the shadow directory a dead automount leaves), and it
          # cannot take the root filesystem as that mount: `CI_CACHE_MOUNT=/`
          # came to its first check as an empty word, and the trim died
          # there (2026-12-17, the VM test; a trim a day would have failed
          # on the laptop). Here the mount is the tree itself: ReadWritePaths
          # binds it into the unit's namespace, where it is a mountpoint.
          # The root is that same directory spelled with a trailing `/.`,
          # a directory below the mount to the script's check.
          Environment = [
            "CI_CACHE_ROOT=${cacheRoot}/."
            "CI_CACHE_MOUNT=${cacheRoot}"
            "CI_CACHE_LIMIT_BYTES=${toString cfg.cacheLimitBytes}"
            "CI_CACHE_TARGET_BYTES=${toString (cfg.cacheLimitBytes * 4 / 5)}"
            "CI_CACHE_MIN_AGE_SECONDS=86400"
            "CI_CACHE_BUSY_CGROUP=${runnerCgroupProcs}"
            "CI_CACHE_MAX_IO_PSI=45"
          ];
          ExecStart = lib.getExe trimScript;
          ProtectSystem = "strict";
          ProtectHome = true;
          PrivateTmp = true;
          ReadWritePaths = [ cacheRoot ];
        };
      };
      systemd.timers."${unit}-cache-trim" = {
        description = "Daily look at the Forgejo runner's cache tree";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = "*-*-* 06:00:00";
          Persistent = true;
          RandomizedDelaySec = "30m";
        };
      };
    }
    // lib.optionalAttrs (options ? sops) {
      # Inside the `mkIf`. Beside it these lines were a module of their
      # own: the module system reads a condition and a content from that,
      # and nothing else, so the first deploy (2026-12-16 17:37) activated
      # a system that was armed and declared no token.
      sops.secrets = lib.optionalAttrs cfg.registrationArmed {
        forgejo-runner-registration = {
          sopsFile = cfg.registrationFile;
          key = "registration_token";
          mode = "0400";
        };
      };
    }
  );
}
