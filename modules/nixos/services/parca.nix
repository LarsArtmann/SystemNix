# Runbook: docs/services/parca.md
# parca — continuous profiling for the whole host.
#
# Two units:
#
#   parca.service         the Parca server: stores the profiles on the
#                         Samsung hot tier (services.hot-db entry "parca"),
#                         extracts DWARF debuginfo for symbolization, serves
#                         the UI and the query API on the loopback port
#                         (parca.<domain> through the registry vHost).
#   parca-agent.service   parca-agent: an eBPF program samples every CPU
#                         19 times a second (whole host, kernel and user
#                         stacks, no instrumentation in any target) and
#                         streams pprof-shaped profiles to the server.
#
# What it answers: "where does the CPU time of process X go", for any
# process — Go, Rust, C++, Python — as a flamegraph over any time window,
# plus the host-wide ranking of who burns CPU. Query forms live in the
# runbook; the one-liner for scripts is:
#
#   curl -G 'http://127.0.0.1:<port>/api/profiles/query' \
#     --data-urlencode 'mode=MODE_MERGE' \
#     --data-urlencode 'merge.query=parca_agent:samples:count:cpu:nanoseconds:delta{comm="<comm>"}' \
#     --data-urlencode "merge.start=<rfc3339>" --data-urlencode "merge.end=<rfc3339>" \
#     --data-urlencode 'reportType=REPORT_TYPE_PPROF' | jq -r .pprof | base64 -d > x.pb.gz
#   go tool pprof -top x.pb.gz
#
# Facts measured on evo-x2 before this module landed (2026-12-09 trials,
# kernel 7.3.6, parca 0.29.1, parca-agent 0.49.1 — the narrative is in
# docs/research/2026-12-09_ebpf-continuous-profiling-parca-trial.md):
#
#   - The agent needs root and reads every mapped executable. First start
#     is a census: ~1650 build IDs, ~3.7 GB of debuginfo written in ~20 min,
#     agent RSS ~340 MB and ~20% of one core while the census runs. After
#     that it only uploads binaries it has not seen (new builds).
#   - The server keeps an EXTRACTED copy of every debuginfo object in its
#     cache dir (~2.2 GB for the same census), so the debuginfo footprint is
#     roughly twice the upload volume. Everything lands in the state
#     directory, which is why that directory sits on the hot tier.
#   - DWARF unwinding fails for many binaries on this kernel ("batch
#     update: key too big for map", upstream parca-agent#3290) and logs one
#     ERROR line per attempt. Those lines are dropped from the journal by
#     LogFilterPatterns below; the profile itself is unaffected (frame
#     pointers unwind Go and Rust).
#   - Parca 0.29 has no retention setting for stored profiles: growth is
#     measured (parca_state_bytes) and the debuginfo store is pruned by
#     age; see docs/services/parca.md "Storage".
#   - Transient-unit probes of the unit shapes (2026-12-09, same day):
#     the server has no --analytics-opt-out (it exits 1 on the unknown
#     flag) while the agent ships anonymous usage statistics ON by default;
#     the server resolves its default --storage-path ("data") against its
#     working directory, which is / for a system unit; parca-agent does
#     nothing until the store answers (5 tries about 50 s apart, then exit).
_: {
  flake.nixosModules.parca =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      cfg = config.services.parca;
      inherit (cfg) agent;
      inherit (config.networking) domain;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        serviceOneshotDefaults
        onFailure
        ioTier
        ports
        mkStateDir
        ;
      stateDir = "/var/lib/parca";
      textfileDir = "/var/lib/prometheus-node-exporter/textfile_collectors";
      # One file: the bucket directory is the whole state (profiles,
      # debuginfo objects, the extracted debuginfo cache, the metastore).
      serverConfig = pkgs.writeText "parca.yaml" ''
        object_storage:
          bucket:
            type: "FILESYSTEM"
            config:
              directory: "${stateDir}/bucket"
      '';
      metricsScript = pkgs.writeShellApplication {
        name = "parca-metrics";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.curl
          pkgs.gawk
        ];
        text = builtins.readFile ../../../scripts/parca-metrics.sh;
      };
      addr = "127.0.0.1:${toString cfg.port}";
      # One list per binary feeds BOTH ExecStart and the flag-contract gate.
      serverArgs = [
        "--config-path=${serverConfig}"
        "--http-address=${addr}"
        "--enable-persistence"
        # The metastore and the write-ahead log. The default is "data",
        # resolved against the working directory (/ for a system unit).
        "--storage-path=${stateDir}"
      ]
      ++ lib.optionals cfg.writeAheadLog [ "--storage-enable-wal" ]
      ++ [
        "--storage-active-memory=${toString cfg.storageActiveMemory}"
        # Inside the state directory: the extracted debuginfo cache churns
        # as much as the debuginfo store and belongs on the same (hot-tier)
        # filesystem.
        "--debuginfo-cache-dir=${stateDir}/debuginfo-cache"
        # Local symbolization only: no build ID leaves the host and no
        # lookup waits on a third party. "Share profile" is off too.
        "--debuginfod-upstream-servers="
        "--profile-share-server="
      ];
      agentArgs = [
        "--node=${config.networking.hostName}"
        "--http-address=127.0.0.1:${toString agent.httpPort}"
        "--remote-store-address=${addr}"
        "--remote-store-insecure"
        "--profiling-cpu-sampling-frequency=${toString agent.samplingFrequency}"
        # Symbolization needs DWARF; strip and compress keep the upload to
        # the sections that carry it.
        "--debuginfo-strip"
        "--debuginfo-compress"
        "--debuginfo-temp-dir=/run/parca-agent"
        "--debuginfo-upload-max-parallel=${toString agent.uploadParallelism}"
        # parca-agent ships anonymous usage statistics ON by default.
        "--analytics-opt-out"
        "--telemetry-disable-panic-reporting"
        "--log-level=info"
      ]
      ++ lib.optionals (agent.offCpuProbability > 0) [
        "--off-cpu-threshold=${toString agent.offCpuProbability}"
      ];
      flagName = arg: lib.removePrefix "--" (lib.head (lib.splitString "=" arg));
      # Build-time gate: every flag these units pass must exist in the
      # binary's own --help. A version bump that renames or drops a flag must
      # fail the deploy build, not the service: the server exited 1 at start
      # on "unknown flag --analytics-opt-out" (probe, 2026-12-09).
      flagContract = pkgs.runCommand "parca-flag-contract" { } ''
        set -euo pipefail
        ${lib.getExe cfg.package} --help > server.txt
        ${lib.getExe agent.package} --help > agent.txt 2>&1 || true
        for flag in ${lib.concatStringsSep " " (map flagName serverArgs)}; do
          grep -q -- "--$flag" server.txt || {
            echo "parca does not know --$flag (passed by services.parca)" >&2
            exit 1
          }
        done
        for flag in ${lib.concatStringsSep " " (map flagName agentArgs)}; do
          grep -q -- "--$flag" agent.txt || {
            echo "parca-agent does not know --$flag (passed by services.parca.agent)" >&2
            exit 1
          }
        done
        touch $out
      '';
    in
    {
      imports = [
        # Platform-truth catalog entry (ADR-008): unconditional — describes
        # what EXISTS platform-wide. Hosts/VMs importing this module MUST
        # co-import nixosModules.catalog (loud eval failure otherwise).
        {
          services.catalog.parca = {
            subdomain = "parca";
            port = ports.parca;
            description = "Continuous profiling: whole-host eBPF CPU samples as flamegraphs (parca.<domain> is the query UI)";
            healthPath = "/healthz";
          };
        }
      ];

      options.services.parca = {
        enable = lib.mkEnableOption "Parca continuous profiling (eBPF agent + profile server)";

        package = lib.mkOption {
          type = lib.types.package;
          default = pkgs.parca;
          description = "Parca server package.";
        };

        port = lib.mkOption {
          type = lib.types.port;
          default = ports.parca;
          description = "Loopback port of the Parca server (UI, REST gateway and gRPC share it).";
        };

        storageActiveMemory = lib.mkOption {
          type = lib.types.ints.positive;
          default = 268435456;
          description = "Bytes of profile data the server keeps in memory before flushing a block (--storage-active-memory).";
        };

        debuginfoRetentionDays = lib.mkOption {
          type = lib.types.ints.positive;
          default = 14;
          description = ''
            Age at which a stored debuginfo object is deleted. A binary
            still running after its object was pruned is uploaded again
            the next time the agent sees it.
          '';
        };

        writeAheadLog = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Keep a write-ahead log for profile storage
            (--storage-enable-wal). On, samples survive a crash or a power
            loss up to the last write; off, everything since the last
            flushed block is lost on a hard stop (a graceful stop flushes).
          '';
        };

        agent = {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Run the eBPF sampling agent. Without it the server only serves what was stored before.";
          };

          package = lib.mkOption {
            type = lib.types.package;
            default = pkgs.parca-agent;
            description = "parca-agent package.";
          };

          httpPort = lib.mkOption {
            type = lib.types.port;
            default = ports.parca-agent;
            description = "Loopback port of the agent's own /metrics endpoint.";
          };

          samplingFrequency = lib.mkOption {
            type = lib.types.ints.positive;
            default = 19;
            description = "Samples per second per CPU (--profiling-cpu-sampling-frequency). 19 avoids lockstep with periodic work.";
          };

          offCpuProbability = lib.mkOption {
            type = lib.types.float;
            default = 0.0;
            description = "Probability (0.0-1.0) of recording an off-CPU event (--off-cpu-threshold). 0 disables off-CPU profiles.";
          };

          uploadParallelism = lib.mkOption {
            type = lib.types.ints.positive;
            default = 4;
            description = "Concurrent debuginfo uploads (--debuginfo-upload-max-parallel). Low keeps the first-start census from becoming an IO burst.";
          };
        };
      };

      config = lib.mkIf cfg.enable {
        system.extraDependencies = [ flagContract ];
        assertions = [
          {
            assertion = agent.offCpuProbability >= 0.0 && agent.offCpuProbability <= 1.0;
            message = "services.parca.agent.offCpuProbability must be within 0.0..1.0";
          }
          {
            assertion = agent.httpPort != cfg.port;
            message = "services.parca.agent.httpPort must differ from services.parca.port: both bind 127.0.0.1";
          }
          # Pinned by transient-unit trials on evo-x2 (2026-12-09): with any
          # one of these three undone the tracer refuses to start
          # ("open /proc/kallsyms: permission denied", "unable to read
          # kallsyms addresses"). Negative legs: scripts/negative-test-lints.sh
          # group "parca".
          {
            assertion =
              !agent.enable
              || (
                config.systemd.services.parca-agent.serviceConfig.ProtectKernelLogs == false
                && config.systemd.services.parca-agent.serviceConfig.ProtectKernelTunables == false
                && lib.hasInfix "CAP_SYSLOG" (
                  toString config.systemd.services.parca-agent.serviceConfig.CapabilityBoundingSet
                )
                && lib.hasInfix "CAP_BPF" (
                  toString config.systemd.services.parca-agent.serviceConfig.CapabilityBoundingSet
                )
              );
            message = "services.parca-agent must keep ProtectKernelLogs=false, ProtectKernelTunables=false and CAP_SYSLOG + CAP_BPF in CapabilityBoundingSet: without them the eBPF tracer cannot read kallsyms and exits at start";
          }
          # /var/lib/parca is the mountpoint of the hot-db "parca" entry;
          # DynamicUser would replace it with a symlink (the 2026-12-01
          # emergency-boot class).
          {
            assertion = !(config.systemd.services.parca.serviceConfig.DynamicUser or false);
            message = "services.parca: the server must not use DynamicUser: /var/lib/parca is the hot-db mountpoint and DynamicUser turns it into a symlink";
          }
          # The server's default --storage-path is "data", relative to a
          # working directory of /: the metastore would go to /data/metastore
          # and the server exit at start (transient-unit probe 2026-12-09).
          # Negative legs: scripts/negative-test-lints.sh group "parca".
          {
            assertion = lib.hasInfix "--storage-path=${stateDir}" (
              toString config.systemd.services.parca.serviceConfig.ExecStart
            );
            message = "services.parca: ExecStart must pass --storage-path=${stateDir}: the server resolves its default (data) against a working directory of /";
          }
          # Loopback-only by construction: the server talks to Caddy, gatus
          # and parca-agent on 127.0.0.1 and to nothing else (probe
          # 2026-12-09: server and agent both work under it).
          {
            assertion =
              # toListOf: the option accepts one value or a list.
              lib.toList (config.systemd.services.parca.serviceConfig.IPAddressDeny or [ ]) == [ "any" ]
              &&
                lib.toList (config.systemd.services.parca.serviceConfig.IPAddressAllow or [ ]) == [
                  "localhost"
                ];
            message = "services.parca: the server must keep IPAddressDeny=any with IPAddressAllow=localhost: it symbolizes locally and must not reach the network";
          }
        ];

        users.users.parca = {
          isSystemUser = true;
          group = "parca";
          description = "Parca continuous-profiling server";
        };
        users.groups.parca = { };

        systemd.services.parca = {
          description = "Parca continuous-profiling server";
          wantedBy = [ "multi-user.target" ];
          after = [ "network.target" ];
          inherit onFailure;
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          serviceConfig = lib.mkMerge [
            (harden {
              MemoryMax = "1G";
              CPUQuota = "150%";
            })
            (serviceDefaults { })
            ioTier.service
            {
              User = "parca";
              Group = "parca";
              # A static user, never DynamicUser: with DynamicUser systemd
              # replaces /var/lib/<name> by a symlink into /var/lib/private,
              # and this path is the mountpoint of the hot-db "parca" entry
              # (a symlink at a Required mountpoint is the 2026-12-01
              # emergency-boot class).
              StateDirectory = "parca";
              StateDirectoryMode = "0750";
              ExecStart = lib.concatStringsSep " " ([ (lib.getExe cfg.package) ] ++ serverArgs);
              RestrictAddressFamilies = [
                "AF_INET"
                "AF_INET6"
                "AF_UNIX"
              ];
              # The network edge of the unit, not of its flags: loopback only.
              IPAddressAllow = "localhost";
              IPAddressDeny = "any";
            }
          ];
        };

        systemd.services.parca-agent = lib.mkIf agent.enable {
          description = "Parca Agent: whole-host eBPF CPU sampling";
          wantedBy = [ "multi-user.target" ];
          # Profiles have nowhere to go without the server (it also skips
          # when the hot-tier mount is absent), so the agent stops with it.
          requires = [ "parca.service" ];
          after = [ "parca.service" ];
          partOf = [ "parca.service" ];
          inherit onFailure;
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          serviceConfig = lib.mkMerge [
            (harden {
              MemoryMax = "2G";
              CPUQuota = "100%";
              ProtectSystem = "strict";
              # Dev builds under /home are profiled too (cargo target
              # directories, node_modules native modules): the agent must
              # be able to open them.
              ProtectHome = false;
              # The eBPF tracer reads /proc/kallsyms for kernel frame
              # names; ProtectKernelTunables makes that file unreadable
              # (sandbox trial 2026-12-09: "open /proc/kallsyms: permission
              # denied", the agent exits 2 in under a second).
              ProtectKernelTunables = false;
              # ProtectKernelLogs removes CAP_SYSLOG from the bounding set,
              # and kallsyms answers with zeroed addresses without it
              # (sandbox trial 2026-12-09: "unable to read kallsyms
              # addresses - check capabilities").
              ProtectKernelLogs = false;
              # bpf(), perf_event_open() and the memlock accounting;
              # CAP_SYSLOG reads real kallsyms addresses under
              # kernel.kptr_restrict=1.
              CapabilityBoundingSet = "CAP_SYS_ADMIN CAP_BPF CAP_PERFMON CAP_SYS_RESOURCE CAP_IPC_LOCK CAP_SYSLOG";
              ReadWritePaths = [ "/run/parca-agent" ];
            })
            (serviceDefaults { })
            ioTier.background
            {
              User = "root";
              DynamicUser = false;
              RuntimeDirectory = "parca-agent";
              RuntimeDirectoryMode = "0700";
              LimitMEMLOCK = "infinity";
              # Known upstream defect (parca-agent#3290): DWARF stack-delta
              # loading fails for many binaries and logs one ERROR per
              # attempt. Nothing here acts on it and the frames still
              # unwind through frame pointers, so the lines stay out of the
              # journal.
              LogFilterPatterns = "~key too big for map";
              ExecStart = lib.concatStringsSep " " ([ (lib.getExe agent.package) ] ++ agentArgs);
            }
          ];
        };

        # Freshness and storage gauges: a profiling stack that silently
        # stopped sampling looks exactly like a quiet host.
        systemd.tmpfiles.rules = [
          (mkStateDir textfileDir "1777" "nobody" "nogroup")
        ];
        systemd.services.parca-metrics = {
          description = "Parca freshness and storage textfile collector";
          after = [ "parca.service" ];
          inherit onFailure;
          serviceConfig = lib.mkMerge [
            (harden { MemoryMax = "64M"; })
            (serviceOneshotDefaults { })
            {
              User = "parca";
              Group = "parca";
              ExecStart = lib.getExe metricsScript;
              Environment = [
                "PARCA_ADDR=${addr}"
                "PARCA_STATE_DIR=${stateDir}/bucket"
                "PARCA_STORAGE_DIR=${stateDir}"
                "PARCA_METRICS_DIR=${textfileDir}"
              ];
              # Reads of the state directory need no grant (it belongs to
              # this user); only the textfile output is written.
              ReadWritePaths = [ textfileDir ];
              RestrictAddressFamilies = [
                "AF_INET"
                "AF_INET6"
                "AF_UNIX"
              ];
            }
          ];
        };
        systemd.timers.parca-metrics = {
          description = "Run the Parca freshness and storage collector";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnActiveSec = "2min";
            OnUnitActiveSec = "5min";
          };
        };

        # Prune stored debuginfo by age. One find, no pipe: the retention
        # script is the only writer besides the server.
        systemd.services.parca-debuginfo-prune = {
          description = "Parca debuginfo retention";
          serviceConfig = lib.mkMerge [
            (harden {
              MemoryMax = "64M";
              ProtectSystem = "strict";
              ReadWritePaths = [ "${stateDir}/bucket/debuginfo" ];
            })
            (serviceOneshotDefaults { })
            {
              # The stored objects belong to the server's user, so the prune
              # runs as that user: no capability is needed to delete them.
              User = "parca";
              Group = "parca";
              ExecStart = toString (
                pkgs.writeShellScript "parca-debuginfo-prune" ''
                  dir=${stateDir}/bucket/debuginfo
                  [ -d "$dir" ] || exit 0
                  find "$dir" -mindepth 1 -maxdepth 1 -type d -mtime "+${toString cfg.debuginfoRetentionDays}" -exec rm -rf -- {} +
                ''
              );
            }
          ];
        };
        systemd.timers.parca-debuginfo-prune = {
          description = "Parca debuginfo retention";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = "daily";
            Persistent = true;
            RandomizedDelaySec = "30min";
          };
        };

        # The agent has no web surface, so only the server carries registry
        # fan-out; both units are watched by system-health.
        services.system-health.extraMonitoredServices = lib.optionals (
          agent.enable && options ? services.system-health
        ) [ "parca-agent.service" ];

        # Registry entry (docs/agents/integration-registry.md step 6): the
        # UI behind the Layer 2 forward-auth vHost, loopback API checks,
        # a dashboard tile in the Monitoring group.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          parca = {
            subdomain = "parca";
            inherit (cfg) port;
            vHost.layer = "protected";
            monitored = true;
            # The first two checks pass while the agent is dead (a stored
            # profile type outlives its producer), so the agent's own
            # listener is probed too. Its HTTP server serves /metrics only
            # (/healthz and / answer 404) and comes up with the store
            # connection.
            checks = [
              {
                name = "Parca";
                path = "/healthz";
                interval = "60s";
                conditions = [ "[STATUS] == 200" ];
                alert = "The Parca profile server (parca.${domain}) is down: no new profiles can be stored or queried and parca-agent has nothing to deliver to. Check: systemctl status parca, journalctl -u parca -n 50. Runbook: docs/services/parca.md";
              }
              {
                name = "Parca Profile API";
                path = "/api/profiles/types";
                interval = "60s";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*parca_agent*)"
                ];
                alert = "Parca answers but its query API does not list the agent profile type: profiles cannot be read even while the UI loads. Check: journalctl -u parca -u parca-agent -n 50. Runbook: docs/services/parca.md";
              }
            ]
            ++ lib.optionals agent.enable [
              {
                name = "Parca Agent";
                url = "http://127.0.0.1:${toString agent.httpPort}/metrics";
                interval = "60s";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*parca_agent_num_cpu*)"
                ];
                alert = "parca-agent does not answer on its own metrics port: no CPU samples reach parca.${domain} and every profile goes stale from now on while the UI keeps serving old data. Check: systemctl status parca-agent, journalctl -u parca-agent -n 50. Runbook: docs/services/parca.md";
              }
            ];
            homepage = {
              name = "Parca";
              group = "Monitoring";
              icon = "parca.svg";
              iconFile = ../../../assets/parca-logo.svg;
              description = "Continuous profiling: whole-host eBPF CPU samples as flamegraphs";
            };
          };
        };
      };
    };
}
