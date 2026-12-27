# llama-vlm — socket-activated llama.cpp vision-language servers
#
# Generalizes the fastflowlm.nix pattern (socket → per-connection socat
# bridge → backend llama-server) to N vision models. Created 2026-09-19 for
# the Immich NSFW-audit stack: gemma-4-E4B-Uncensored (verdicts) and, until
# 2026-12-13, nsfwcaption-qwen3-vl-8b (captions). Replaces ad-hoc `nohup llama-server`
# processes that die on reboot and pin RAM while unused.
#
# Same NAMING RULE as fastflowlm.nix (systemd 261): for Accept=true sockets
# the per-connection unit is ALWAYS derived from the SOCKET's own name —
# llama-vlm-<name>.socket ⇒ llama-vlm-<name>@<conn>.service. The template
# MUST be named after the socket; never reintroduce Service= here.
#
# NIX EVALUATION NOTE: all dynamic-key attrsets (systemd.sockets,
# systemd.services, systemd.timers) are built with mapAttrs UNDER STATIC
# option paths. Do NOT convert this to a `mkMerge (map ...) instances` list
# at the config spine — forcing a definition list that reads
# `config.services.llama-vlm` recurses through `_module.freeformType`
# (live incident 2026-09-19).
#
# Where the model runs — `accelerator` (2026-12-05; owner directive
# 2026-11-27: "ALL AI models should be ran on iGPU or NPU and NEVER on the
# CPU", the llama-chat precedent of 2026-11-28):
#   cpu    the historical posture and the default: the plain llama.cpp
#          build, model in page cache.
#   igpu   the HIP build with every layer in GTT (`--gpu-layers all
#          --load-mode none --parallel 1`, llama-chat's exact flags), the
#          render group + strict device cgroup of the other ROCm units.
# The ROCm path has a wedge history here (post-load 94%-CPU spins,
# llama-rag freeze #5, 2026-09-18), so an igpu flip rides on a sandbox
# soak of BOTH models plus a real vision request first
# (`scripts/llama-rag-soak.sh --mode chat --server-arg=--mmproj ...`).
# GTT is not charged to the unit's cgroup: MemoryMax bounds host memory
# only, never the model copy. If the spin signature ever appears HERE
# (high single-thread CPU after load, /health 503), stop the units — do
# not let them burn cores.
#
# Idle TTL: a per-instance timer stops the backend when its journal has no
# "processing task" lines for ≥ keepAlive AND the backend has been active
# ≥ 10 min AND no per-connection bridge is live (cold-load guard, same
# reasoning as fastflowlm). The socket keeps listening, so the next request
# re-activates everything. llama-server cold-loads these models in ~10-40 s.
#
# SOAK-TEST RULE (from the llama-rag incident): a direct-run smoke test is
# NOT sufficient evidence that the units work — verify under the real units
# (health endpoint + one real vision request + ≥10 min idle stability) before
# decommissioning any manual nohup server.
_: {
  flake.nixosModules.llama-vlm =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.llama-vlm;
      inherit (import ../../../lib/default.nix lib)
        harden
        ioTier
        llamaMmproj
        ;
      inherit ((import ./_llama-idle-activity.nix { inherit lib pkgs; })) templateActivity;
      inherit (config.users) primaryUser;

      # ROCm helpers. Lazy: forced only while accelerator == "igpu", so the
      # cpu posture and the standalone-module tests never build the HIP
      # package.
      rocm = (import ../../../lib/default.nix lib).rocm { inherit pkgs; };

      # The projector of a server's model is found and mounted at the unit's
      # start (lib/llama-mmproj.nix): a vision server without it serves no
      # image, so `mmproj` defaults to true and the unit does not start while
      # the model has none. The derivation is forced for a server only, so a
      # module that is imported and not enabled builds nothing.
      mmprojBin = llamaMmproj.bin { inherit pkgs; };
      mmprojOf = s: if s.mmprojPath != null then s.mmprojPath else s.mmproj;
      onIgpu = cfg.accelerator == "igpu";

      serverType = lib.types.submodule {
        options = {
          modelPath = lib.mkOption {
            # str, not path: these are multi-GB runtime files on /data —
            # types.path would copy them into the nix store (and forbids
            # absolute paths in pure eval). Only ever interpolated into
            # ExecStart args, so a string is the honest type.
            type = lib.types.str;
            description = "Main GGUF model file.";
          };
          # The projector this server mounts, looked for beside the model at
          # every start (owner directive 2026-12-21: a model with a projector
          # is always mounted with it). true: the unit does not start without
          # one, because a vision server without it serves no image.
          mmproj = llamaMmproj.option true "this server's model (modelPath)";
          mmprojPath = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "The projector to mount, wherever it lives. An older spelling of mmproj's path value; when set it is the projector.";
          };
          port = lib.mkOption {
            type = lib.types.port;
            description = "Public socket-activated port (stable for clients).";
          };
          backendPort = lib.mkOption {
            type = lib.types.port;
            description = "Internal backend port — bridge forwards here.";
          };
          context = lib.mkOption {
            type = lib.types.int;
            default = 8192;
            description = "Context size (-c).";
          };
          keepAlive = lib.mkOption {
            type = lib.types.str;
            default = "2h";
            description = "Idle TTL window before the backend is stopped.";
          };
          extraArgs = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Extra llama-server CLI args (each element = one argv token).";
          };
          memoryMax = lib.mkOption {
            type = lib.types.str;
            default = "24G";
            description = "Cgroup MemoryMax ceiling (model + KV + runtime).";
          };
          user = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Service user (null = primary user).";
          };
        };
      };

      # NOTE: systemd.serviceConfig.ExecStart takes ONE command LINE per entry —
      # a Nix list renders as MULTIPLE ExecStart lines (systemd rejects the unit
      # at load: the argv tokens are not absolute executable paths). Join to a
      # single string (caught by pre-deploy-check §12, 2026-09-19).
      # The command line is the wrapper's from its `--` on (llama-mmproj-exec,
      # mmprojBin above).
      execStart =
        s:
        llamaMmproj.execStart mmprojBin (mmprojOf s) s.modelPath (
          lib.concatStringsSep " " (
            [
              (lib.getExe' cfg.package "llama-server")
              "-m"
              "${s.modelPath}"
              "--port"
              (toString s.backendPort)
              "-c"
              (toString s.context)
            ]
            # iGPU offload (header narrative): llama-chat's flags. `--parallel 1`
            # removes the concurrent-GPUVM-allocation path of the 2026-11-25
            # request-time wedge; overlapping bridges queue instead.
            ++ lib.optionals onIgpu [
              "--gpu-layers"
              "all"
              "--load-mode"
              "none"
              "--parallel"
              "1"
            ]
            ++ s.extraArgs
          )
        );

      bridgeConn =
        name: s:
        pkgs.writeShellApplication {
          name = "llama-vlm-${name}-proxy-conn";
          runtimeInputs = [ pkgs.coreutils ];
          text = ''
            host="127.0.0.1"
            port="${toString s.backendPort}"
            deadline=$((SECONDS + 300))
            until (exec 3<>"/dev/tcp/$host/$port") 2>/dev/null; do
              if [ "$SECONDS" -ge "$deadline" ]; then
                echo "llama-vlm-${name}-proxy: backend $host:$port not reachable within 300 s" >&2
                exit 1
              fi
              sleep 1
            done
            exec ${lib.getExe' pkgs.socat "socat"} - "TCP:$host:$port"
          '';
        };

      idleCheck =
        name: s:
        pkgs.writeShellApplication {
          name = "llama-vlm-${name}-idle-check";
          runtimeInputs = [
            pkgs.coreutils
            pkgs.gawk
            pkgs.gnugrep
            pkgs.systemd
          ];
          text = ''
            # A bridge whose backend never came up gives up at its deadline and
            # exits 1, which parks the instance FAILED. The backend unit owns
            # that failure; a pile of per-connection corpses only buries real
            # entries in `systemctl --failed` (88 of 96 on 2026-11-26, every
            # one a "backend not reachable" deadline), so each sweep clears the
            # template's failed state. Active bridges are untouched.
            systemctl reset-failed 'llama-vlm-${name}@*.service' 2>/dev/null || true
            if ! systemctl is-active --quiet llama-vlm-${name}.service; then
              exit 0
            fi
            # Live per-connection bridges = active traffic; also the only
            # reliable cold-load guard (the backend logs no "processing
            # task" until the first request is accepted).
            if systemctl list-units 'llama-vlm-${name}@*.service' --state=active --no-legend 2>/dev/null | grep -q .; then
              exit 0
            fi
            now_us=$(awk '{printf "%d", $1 * 1000000}' /proc/uptime)
            active_us=$(systemctl show llama-vlm-${name}.service -p ActiveEnterTimestampMonotonic --value) || true
            if [ -z "$active_us" ] || [ $((now_us - active_us)) -lt 600000000 ]; then
              exit 0
            fi
            if ${lib.getExe' pkgs.systemd "journalctl"} -u llama-vlm-${name}.service --since "${s.keepAlive} ago" --grep "processing task" -n 1 --output cat 2>/dev/null | grep -q .; then
              exit 0
            fi
            # Freeze #56 (2026-11-17) local fallback: short /v1/models probes
            # (visionreviewd, 10-min cadence) start AND finish a bridge between
            # two idle-check runs, so the live-bridge check above never sees
            # one, yet every probe IS traffic. Any bridge-unit journal line
            # inside the keepAlive window counts as activity; without this leg
            # the idle TTL unloads the model and the next probe cold-loads
            # 8-9G (the idle-TTL reload treadmill: 47 reloads across the
            # freeze-#56 death boot; the 13:10:49 reload is the fatal
            # 35->75% IO-PSI step). Upstream leg (probe counts as keep-alive
            # natively) stays owned by docs/todo/stability.md [blocked:push].
            # Indexed by message id (see _llama-idle-activity.nix): a unit
            # glob here read up to 72 GB of journal in one run and returned
            # no line at all.
            if ${templateActivity} 'llama-vlm-${name}@' "${s.keepAlive}"; then
              exit 0
            fi
            systemctl stop 'llama-vlm-${name}@*.service' llama-vlm-${name}.service
          '';
        };
    in
    {
      options.services.llama-vlm = {
        enable = lib.mkEnableOption "llama.cpp vision-language servers (socket-activated)";

        accelerator = lib.mkOption {
          type = lib.types.enum [
            "cpu"
            "igpu"
          ];
          default = "cpu";
          description = "Where every server's model runs. cpu: the plain llama.cpp build in page cache. igpu: the HIP/ROCm build with every layer in GTT on the Strix Halo iGPU.";
        };

        package = lib.mkOption {
          type = lib.types.package;
          default = if onIgpu then rocm.llamaCppHip else pkgs.llama-cpp;
          description = "llama.cpp package. Defaults to the build that matches accelerator; set only to pin a specific build.";
        };

        servers = lib.mkOption {
          type = lib.types.attrsOf serverType;
          default = { };
          description = "VLM server instances, each socket-activated.";
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = lib.concatLists (
          lib.mapAttrsToList (
            name: s:
            [
              {
                assertion = s.port != s.backendPort;
                message = "llama-vlm ${name}: port and backendPort must differ (proxy hop).";
              }
            ]
            ++ llamaMmproj.assertions "services.llama-vlm.servers.\"${name}\".mmproj" s.modelPath (mmprojOf s)
          ) cfg.servers
        );

        warnings = lib.optional (cfg.servers != { }) ''
          llama-vlm: after deploy, SOAK-TEST under the real units (health + one
          vision request + 10 min idle stability) before decommissioning any
          manual llama-server process — see the llama-rag freeze-#5 lesson in
          the module header.
        '';

        systemd.sockets = lib.mapAttrs' (
          name: s:
          lib.nameValuePair "llama-vlm-${name}" {
            description = "llama.cpp VLM server '${name}' (public socket)";
            wantedBy = [ "sockets.target" ];
            listenStreams = [ "127.0.0.1:${toString s.port}" ];
            socketConfig = {
              Accept = true;
              # llama-server default n_slots=4; cap concurrent bridges below it.
              MaxConnections = 4;
            };
          }
        ) cfg.servers;
        systemd.services =
          # Per-connection bridges — template name MUST match the socket
          # name (systemd 261 naming rule, see module header). The three
          # families never collide: "<name>@", "<name>", "<name>-idle".
          lib.mapAttrs' (
            name: s:
            lib.nameValuePair "llama-vlm-${name}@" {
              description = "llama-vlm ${name} per-connection proxy: client fd ↔ backend TCP";
              after = [ "llama-vlm-${name}.service" ];
              wants = [ "llama-vlm-${name}.service" ];
              serviceConfig = lib.mkMerge [
                {
                  Type = "exec";
                  ExecStart = lib.getExe (bridgeConn name s);
                  StandardInput = "socket";
                  StandardOutput = "socket";
                  # ... and stderr is the JOURNAL, never the wire: with
                  # StandardInput=socket systemd defaults stdout AND stderr to
                  # the client socket, so one diagnostic line ("backend ... not
                  # reachable within 300 s") opens the HTTP response with text
                  # and the client's parser rejects it (llama-chat's real
                  # 2026-12-06 outage: ai-meter answered 502 "malformed HTTP
                  # status code"). Same fix as llama-chat.nix.
                  StandardError = "journal";
                  # Same class as fastflowlm@ (2026-10-07): the socat bridge
                  # exits 143 on any planned stop (memory-guard sacrifice,
                  # idle TTL, unit churn, shutdown) — without this every
                  # planned stop parks the bridge FAILED and exit-4s any
                  # deploy running at that moment. Per-connection bridges
                  # are stateless; the socket re-spawns them per client.
                  SuccessExitStatus = [ 143 ];
                }
                (harden { MemoryMax = "64M"; })
              ];
              startLimitBurst = 5;
              startLimitIntervalSec = 300;
            }
          ) cfg.servers
          // lib.mapAttrs' (
            name: s:
            lib.nameValuePair "llama-vlm-${name}" {
              description = "llama.cpp VLM server '${name}' (backend, model resident)";
              # Deliberately NOT wantedBy multi-user.target — socket activation
              # keeps RAM free until first request; the socket re-arms after
              # idle-stop.
              # NO network-online.target: local-model backend with no outbound
              # at start (network-online sweep 2026-10-17).
              # ROCm runtime env for the HIP build (the llama-chat unit shape).
              environment = lib.mkIf onIgpu (
                lib.mkMerge [
                  rocm.env
                  {
                    LD_LIBRARY_PATH = rocm.makeLdLibraryPath lib;
                  }
                ]
              );
              serviceConfig = lib.mkMerge (
                [
                  {
                    Type = "exec";
                    User = if s.user != null then s.user else primaryUser;
                    Group = "users";
                    ExecStart = execStart s;
                    # Backoff after OOM kills: a fast restart of a multi-GB cold
                    # load pile-drives an exhausted machine (fastflowlm lesson,
                    # 2026-08-18). Exponential: 60→120→240→480→900 s.
                    Restart = "on-failure";
                    RestartSec = "60";
                    RestartSteps = 5;
                    RestartMaxDelaySec = "15min";
                    # Preferred global-OOM victim: stateless, socket-activated,
                    # self-heals on the next connection.
                    OOMScoreAdjust = 300;
                    MemoryMax = s.memoryMax;
                    MemoryHigh = s.memoryMax;
                    # psi-wait-gate holds the multi-GB GGUF cold-load until
                    # io-PSI calms (M10.3 wiring, 2026-11-05: freeze #48's
                    # eight-minute recovery-boot death re-armed the whole
                    # cold-load fleet at once). The @ bridges queue client
                    # connections in the socket backlog meanwhile — slow
                    # answer, never a refused one. 15-min wait + 10-min load.
                    # on-exhausted refuse (freeze #56, 2026-11-17): the
                    # idle-TTL reload treadmill (visionreviewd's 10-min probes
                    # never reset the idle clock, so the backend unloads and
                    # the next probe cold-loads 9 G — 47 reloads across the
                    # death boot) made "proceed after budget" storm fuel: the
                    # 15:10:49 exhausted proceed admitted a 9 G read 7 s
                    # before the cut. Exhaustion now fails the unit; restart
                    # backoff (60→900 s) retries, the backlog still queues.
                    ExecStartPre = "${lib.getExe pkgs.psi-wait-gate} --name llama-vlm-${name} --psi-max 30 --max-wait-sec 900 --on-exhausted refuse";
                    TimeoutStartSec = "25min";
                    # The start contract judges the load (the llama-rag shape,
                    # 2026-12-27): under Type=exec the unit reads started at
                    # exec, so a loader that wedges in the GPU stack would sit
                    # active (running) with /health at 503 and no unit state
                    # saying so (llama-embeddings did for five days). Sixty
                    # tries 10 s apart fill the 10-min load budget of the
                    # 25-min TimeoutStartSec; an exhausted judge fails the
                    # unit and the restart backoff above takes over.
                    ExecStartPost = "${lib.getExe pkgs.curl} -sf --max-time 3 --retry 60 --retry-delay 10 --retry-all-errors http://127.0.0.1:${toString s.backendPort}/health";
                  }
                  (harden { })
                  ioTier.background
                ]
                ++ lib.optionals onIgpu [
                  rocm.deviceCgroup
                  {
                    SupplementaryGroups = [ "render" ];
                  }
                ]
              );
              startLimitBurst = 5;
              startLimitIntervalSec = 300;
            }
          ) cfg.servers
          // lib.mapAttrs' (
            name: s:
            lib.nameValuePair "llama-vlm-${name}-idle" {
              description = "Stop llama-vlm ${name} backend after idle TTL expires";
              serviceConfig = lib.mkMerge [
                {
                  Type = "oneshot";
                  ExecStart = lib.getExe (idleCheck name s);
                }
                # 2G (2026-12-10): the idle check's journalctl walks charge
                # page cache to the cgroup; the old 512M default (bare
                # harden {}) made every 5-min run a cold journal re-read
                # (unit-budget thrash, stability.md).
                (harden { MemoryMax = "2G"; })
              ];
              startLimitBurst = 5;
              startLimitIntervalSec = 300;
            }
          ) cfg.servers;

        systemd.timers = lib.mapAttrs' (
          name: _:
          lib.nameValuePair "llama-vlm-${name}-idle" {
            description = "Probe llama-vlm ${name} idle state every 5 minutes";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "5min";
              OnUnitActiveSec = "5min";
              AccuracySec = "1min";
            };
          }
        ) cfg.servers;

        services.gatus-coverage-audit.allowPorts = lib.concatMap (s: [
          s.port
          s.backendPort
        ]) (lib.attrValues cfg.servers);
      };
    };
}
