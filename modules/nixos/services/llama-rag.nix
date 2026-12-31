# Runbook: docs/services/llama-rag.md
# llama.cpp RAG stack - embeddings (+ optional reranking) on the GPU (ROCm)
#
# Lightweight llama-server instances for retrieval-augmented generation:
#
#   llama-embeddings  127.0.0.1:8848  bge-m3          --embedding
#   llama-reranker    127.0.0.1:8849  bge-reranker-v2-m3  --reranking --pooling rank
#     (reranker leg: module default off, ON on evo-x2 since 2026-12-27. Its
#      consumer is hermes's Mnemosyne memory, which reranks through :8849.
#      It was switched off on 2026-10-02 as consumerless — that audit never
#      looked at hermes's runtime config — and hermes's nightly reindex job
#      spawned its OWN reranker (and, whenever the embeddings unit was
#      wedged, its own bge-m3) as the hermes user from then on: uncapped,
#      unwatched, holding this module's ports. Owner decision 2026-12-27:
#      NixOS serves both servers, hermes starts none; the leak collector's
#      rogue gauge and the Gatus check "llama.cpp Rogue Servers" watch it)
#
# Both models are ~568M params: cold load ~1s, VRAM ~1-2 GB each. No socket
# activation needed (unlike FastFlowLM's 13.6 GB NPU model) - always-on is
# affordable for services that need instant embedding/rerank responses.
#
# Why separate instances: llama.cpp's --embedding and --reranking modes are
# mutually exclusive per server process. Ollama could serve embeddings but
# does NOT support reranking (issue #3368, open since Mar 2024). Using
# llama-server for both keeps the RAG stack on a single engine, fully
# Nix-native, zero Docker.
#
# Model files (GGUF) are downloaded at activation into modelDir
# (/data/ai/models/gguf, created by ai-models.nix) by the
# llama-rag-model-fetch oneshot, then the servers are started:
#   /data/ai/models/gguf/bge-m3.gguf
#   /data/ai/models/gguf/bge-reranker-v2-m3.gguf   (only with the reranker leg)
# Sources are gpustack's verified GGUF conversions of the BAAI checkpoints
# (gpustack/bge-m3-GGUF, gpustack/bge-reranker-v2-m3-GGUF).
_: {
  flake.nixosModules.llama-rag =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.llama-rag;
      libHelpers = import ../../../lib/default.nix lib;
      inherit (libHelpers)
        harden
        ports
        ioTier
        ;
      inherit (config.users) primaryUser;

      # llama.cpp on the iGPU — the ROOT nixpkgs HIP build, the same
      # derivation llama-chat and llama-vlm run (lib/rocm.nix llamaCppHip, so
      # one store path for every consumer on this pkgs).
      #
      # HISTORY OF THE RETIRED PIN (2026-09-14 .. 2026-12-07): this module
      # imported a REV-PINNED second nixpkgs (`nixpkgs-llama-rag`, llama.cpp
      # 0.3.0) because the then-current 0.4.0 build wedged BOTH servers
      # mid-load — 94 % single-thread CPU spin right after "model vocab missing
      # newline token", GPU idle, /health 503 forever (3/3 repros, and again on
      # the pinned build under the real units = freeze #5). The regression was
      # later attributed UPSTREAM (llama.cpp #19482, the ROCr/HSA userptr
      # registration path — docs/status/2026-11-14_07-59_…), the 1.x HIP build
      # escapes it by loading off the mmap path (`--load-mode none`), and that
      # escape was proven live for the 23.4 GB chat model (2026-11-28) and both
      # vision models (2026-12-05). The pin is therefore gone: ONE llama.cpp in
      # the tree, the version every other AI unit runs, no two-major-versions-
      # old binary holding the embedding endpoint.
      rocm = libHelpers.rocm { inherit pkgs; };
      onIgpu = cfg.accelerator == "igpu";
      llamaServer = lib.getExe' (if onIgpu then rocm.llamaCppHip else pkgs.llama-cpp) "llama-server";
      ldLibPath = rocm.makeLdLibraryPath lib;

      # Post-crash calm gate deps (options-guarded: single-module VM tests
      # importing only llama-rag stay self-contained; evo-x2 carries the
      # gate enabled — freezes #40–#48 recovery-boot storm wiring,
      # 2026-11-05). llama-embeddings is a measured top boot reader
      # (6.2 GB in the first 120 s of the freeze-#48 recovery boot; the
      # 163 GB re-embed backlog class since #45).
      calmGateDeps = lib.optionals (
        (options ? services.post-crash-calm-gate) && config.services.post-crash-calm-gate.enable
      ) [ "post-crash-calm-gate.service" ];
      # The admit stamp the barrier writes on admission (and clears on a
      # refusal): ConditionPathExists keeps a gated unit skipped without a
      # failed dependency inside a switch transaction (2026-12-31).
      calmGateAdmitStamp = lib.optionals (
        (options ? services.post-crash-calm-gate) && config.services.post-crash-calm-gate.enable
      ) [ config.services.post-crash-calm-gate.admitStamp ];

      commonServiceConfig = {
        Type = "exec";
        User = cfg.user;
        Group = cfg.group;
        SupplementaryGroups = [ "render" ];
        NoNewPrivileges = false;
        Restart = "on-failure";
        RestartSec = "10";
        # Crash-loop backoff (2026-11-14, the flm ×5 SIGABRT pile-driver
        # class): a fixed RestartSec=10 lets a crash-loop fire five FULL
        # model loads in ~50s under an IO storm. RestartSteps raises the
        # delay exponentially (10s→…→15min cap) over 5 consecutive restarts;
        # a stable run resets the step counter. Matches the fastflowlm /
        # llama-vlm units' 5-step/15min pattern; no RestartRandomizedDelaySec
        # jitter (systemd 262 supports it) to keep restart timing
        # deterministic for probes (same choice flm/vlm made).
        RestartSteps = 5;
        RestartMaxDelaySec = "15min";
        OOMScoreAdjust = 300;
        CPUQuota = "200%";
        # Bounded stop budget. A restart while the disk is saturated can
        # wedge the server in uninterruptible I/O (SIGTERM/SIGKILL both stay
        # pending until the read completes); without an explicit bound
        # systemd's 90s default applies and the unit fails into stop-timeout
        # anyway. This documents the budget; true D-state corpses can only
        # be unwound by their I/O completing (monitor: the leak-metrics
        # collector + Gatus check below).
        TimeoutStopSec = "2min";
      };

      # Start contract (2026-12-27, llama-chat's doctrine): "started" means
      # /health serves 200, not that execve succeeded. llama-server binds and
      # answers 503 while the model loads, and a load that wedges stays 503
      # forever: 15 consecutive starts from 2026-12-22 17:49 spun at one core
      # in ROCr's code-object load (`hsa_executable_freeze` ->
      # `InvalidateCodeCaches` -> a PM4 that never completes) while the unit
      # read "active" and nothing failed anywhere for five days. `-f` with
      # `--retry-all-errors` retries through a real load (18 s calm, 2 min
      # 32 s under IO pressure, 2026-12-21); 140 retries at 2 s stay inside
      # the 5 min TimeoutStartSec, so a wedge FAILS the unit and the
      # RestartSteps backoff retries it instead of active-but-dead.
      startContract = port: {
        TimeoutStartSec = "5min";
        ExecStartPost = "${lib.getExe pkgs.curl} -sf --max-time 3 --retry 140 --retry-delay 2 --retry-all-errors http://${cfg.host}:${toString port}/health";
      };

      # Deterministic per-model download specs. The fetch oneShot installs
      # each file into modelDir (same filesystem → atomic rename from .part),
      # verifies the GGUF magic, and stamps the source URL next to the model
      # (a URL change re-fetches; a truncated/partial file is re-downloaded).
      modelFetches = [
        {
          url = "https://huggingface.co/gpustack/bge-m3-GGUF/resolve/main/bge-m3-FP16.gguf";
          file = cfg.embeddingsModel;
        }
      ]
      ++ lib.optionals cfg.reranker.enable [
        {
          url = "https://huggingface.co/gpustack/bge-reranker-v2-m3-GGUF/resolve/main/bge-reranker-v2-m3-FP16.gguf";
          file = cfg.rerankerModel;
        }
      ];

      # Ports with a legitimate owner under the current shape. The leak
      # monitor and its expected-instance count derive from this; a dropped
      # reranker leg must not make a single legit embeddings server read as
      # "expected 2, saw 1".
      activePorts = [ cfg.embeddingsPort ] ++ lib.optionals cfg.reranker.enable [ cfg.rerankerPort ];
      activePortRegex = lib.concatStringsSep "|" (map toString activePorts);

      fetchScript = pkgs.writeShellScript "llama-rag-model-fetch.sh" ''
          set -euo pipefail
          fetch_one() {
            local url="$1" file="$2"
            local target="${cfg.modelDir}/$file"
            local part="$target.part"
            local stamp="$target.source"
            if [ -e "$target" ]; then
              local magic
              magic="$(head -c 4 "$target" 2>/dev/null)" || true
              if [ "$magic" = "GGUF" ] && [ "$(cat "$stamp" 2>/dev/null || true)" = "$url" ]; then
                echo "llama-rag: $file present and current"
                return 0
              fi
              echo "llama-rag: $file stale (magic or source changed), re-fetching"
            fi
            echo "llama-rag: downloading $file from $url"
            if ! curl -fLsS --retry 3 --retry-delay 5 --connect-timeout 30 -o "$part" "$url"; then
              echo "llama-rag: FAILED to download $url" >&2
              rm -f -- "$part"
              return 1
            fi
            local magic
            magic="$(head -c 4 "$part" 2>/dev/null)" || true
            if [ "$magic" != "GGUF" ]; then
              echo "llama-rag: downloaded $file is not GGUF, aborting" >&2
              rm -f -- "$part"
              return 1
            fi
            mv -f -- "$part" "$target"
            printf '%s' "$url" > "$stamp"
            echo "llama-rag: installed $file"
          }
        ${lib.concatMapStrings (m: "fetch_one '${m.url}' '${m.file}'\n") modelFetches}
          echo "llama-rag: all models ready"
      '';

      # --ubatch-size 2048: llama.cpp's default PHYSICAL batch (512) caps a
      # single embedding input at 512 tokens — anything larger gets HTTP 500
      # "input (N tokens) is too large to process" (paperless llm_index
      # chunks reach ~800; RAG sat dark ~30d on this, 2026-10-29). 2048
      # covers llama-index's 1024-token chunks with headroom; bge-m3 is
      # small enough that the larger compute buffer is negligible.
      #
      # --parallel 1: llama.cpp's default (4 slots) wedged this unit on
      # 2026-11-25. Four concurrent embedding tasks launched at 19:37:07 and
      # none ever processed a token; the server sat 11 h with /health 200, GPU
      # 1% busy and the main thread spinning in
      # amdgpu_amdkfd_gpuvm_alloc_memory_of_gpu, serving 182 upstream 502s to
      # paperless. The hermes-spawned duplicate of the same pinned build, run
      # with -np 1, stayed healthy through that whole window. One slot
      # serializes inference and removes the concurrent-GPUVM-alloc path.
      embeddingsExecStart =
        "${llamaServer} --embedding"
        + " -m ${cfg.modelDir}/${cfg.embeddingsModel}"
        + " --alias ${cfg.embeddingsAlias}"
        + " --host ${cfg.host}"
        + " --port ${toString cfg.embeddingsPort}"
        + " --ctx-size ${toString cfg.ctxSize}"
        + " --ubatch-size 2048"
        # GPU offload, llama-chat/llama-vlm shape. EXPLICIT since 2026-12-07:
        # the old 0.3.0 build offloaded every layer implicitly (probed at
        # `-lv 4`: "offloaded 25/25 layers to GPU"), so the unit looked
        # CPU-only to anyone reading it and the posture depended on a default
        # nobody had verified. `--load-mode none` keeps the load off the mmap
        # upload that carries the llama.cpp #19482 ROCr spin; `--parallel 1`
        # is the 2026-11-25 request-time-wedge mitigation (concurrent GPUVM
        # allocation across four default slots, /health 200 and zero tokens).
        + lib.optionalString onIgpu " --gpu-layers all --load-mode none"
        + " --parallel 1";

      rerankerExecStart =
        "${llamaServer} --reranking --pooling rank"
        + " -m ${cfg.modelDir}/${cfg.rerankerModel}"
        + " --alias ${cfg.rerankerAlias}"
        + " --host ${cfg.host}"
        + " --port ${toString cfg.rerankerPort}"
        + " --ctx-size ${toString cfg.ctxSize}"
        + lib.optionalString onIgpu " --gpu-layers all --load-mode none"
        + " --parallel 1";

      # Orphan-port guard: kill any llama-server holding this unit's port
      # that is NOT managed by this module's units. The 2026-09-18 deploy hit
      # the class live: a rogue 0.4.0 llama-server (spawned by a hermes cron
      # worker and orphaned to PID 1) survived the config-disable era holding
      # :8849, so the re-enabled reranker unit bind-failed into
      # start-limit-hit while the rogue kept serving stale code. Runs
      # `+`-privileged (root) because the rogue runs as a foreign user;
      # spares anything inside this module's own unit cgroups. Idempotent:
      # after the kill the port is free and the real server binds.
      #
      # EXTRACTED into the shared lib helper 2026-10-23 (berth-patterns plan
      # T1: this proven script — live since 2026-09-18 — became
      # lib/port-guard.nix, gaining PID start-time identity + release
      # verification; fastflowlm consumes the same helper). Single source of
      # the pattern; do not fork a copy back in here.
      portGuardScript = libHelpers.mkPortGuard {
        inherit pkgs;
        name = "llama-rag-port-guard";
        logTag = "llama-rag";
        ownerUnits = [
          "llama-embeddings.service"
          "llama-reranker.service"
        ];
      };

      # Leak monitor (2026-09-02 incident: 10 leaked llama-server pairs in
      # D-state up to 55h, each restart under QLC saturation stranding
      # another pair that ignores SIGKILL). A llama-server process that does
      # NOT own a listener on either configured port is leaked/leaking -
      # either wedged pre-bind or an orphan the unit lost track of.
      # Fail-closed: on scrape failure the leak gauges are OMITTED (absence
      # fails the Gatus pats) and llama_rag_scrape_errors goes to 1.
      textfileDir = "/var/lib/prometheus-node-exporter/textfile_collectors";
      leakMetricsScript = pkgs.writeShellScript "llama-rag-leak-metrics.sh" ''
        set -euo pipefail
        OUT="${textfileDir}/llama-rag-leaks.prom"
        mkdir -p "${textfileDir}"
        TMP="$(mktemp "${textfileDir}/llama-rag-leaks.prom.XXXXXX")"
        chmod 644 "$TMP"
        trap 'rm -f "$TMP"' EXIT

        # /proc/<pid>/stat field 22 (starttime) — after the LAST ') ' of
        # comm it is field 20 of the remainder (berth PID identity, plan T3).
        stat22() {
          local stat rem
          stat="$(${pkgs.coreutils}/bin/cat "/proc/$1/stat" 2>/dev/null || true)"
          [ -n "$stat" ] || return 0
          rem="''${stat##*) }"
          printf '%s' "$rem" | ${pkgs.gawk}/bin/awk '{print $20}'
        }

        scrape_errors=1
        leaks=""
        rogues=""
        # The uid of the account this module's servers run as — on this host
        # also the account of every other declared llama unit (llama-chat,
        # llama-vlm) and of the owner's own ad-hoc servers. An unresolvable
        # name is a scrape error (fail-closed: the rogue gauge is withheld
        # and the Gatus check goes red).
        module_uid="$(${pkgs.coreutils}/bin/id -u ${cfg.user} 2>/dev/null || true)"
        if ss_out="$(timeout 10 ${pkgs.iproute2}/bin/ss -tlnp 2>/dev/null)" && [ -n "$module_uid" ]; then
          scrape_errors=0
          leaks=0
          rogues=0
          for pid in $(${pkgs.procps}/bin/pgrep -x llama-server 2>/dev/null || true); do
            cgroup="$(${pkgs.coreutils}/bin/cat "/proc/$pid/cgroup" 2>/dev/null || true)"
            # /proc/<pid>/status Uid line: the first field is the REAL uid
            uid="$(${pkgs.gawk}/bin/awk '/^Uid:/{print $2}' "/proc/$pid/status" 2>/dev/null || true)"
            case "$cgroup" in
              *llama-embeddings.service*|*llama-reranker.service*)
                # Module-owned instance (berth identity triple: cgroup + pid
                # + starttime, plan T3): a leak is one of OUR processes that
                # holds no listener on a module port. A pid recycled between
                # pgrep and the ss match voids the verdict (skip + journal).
                st0="$(stat22 "$pid")"
                if [ -n "$st0" ] && [ "$st0" != "$(stat22 "$pid")" ]; then
                  echo "llama-rag: leak check skipped pid $pid (pid recycled mid-scan - verdict void)" >&2
                  continue
                fi
                if ! grep -F "pid=''${pid}," <<<"$ss_out" | grep -Eq ":(${activePortRegex})[^0-9]"; then
                  leaks=$((leaks + 1))
                fi
                ;;
              *)
                # Foreign-cgroup llama-server (llama-chat, the owner's ad-hoc
                # llamacpp-server): NOT this module's leak - counting it made
                # the live metric read 3 with leaks_present 1 since llama-chat
                # landed (standing RED on the Gatus check, found live
                # 2026-10-23). But a foreign listener ON a module port while
                # the module is ENABLED is the rogue class (the 2026-09-18
                # hermes-cron orphan; the dark-guard only runs when disabled):
                # journal it every cycle.
                if grep -F "pid=''${pid}," <<<"$ss_out" | grep -Eq ":(${activePortRegex})[^0-9]"; then
                  echo "llama-rag: FOREIGN llama-server pid $pid (uid ''${uid:-?}, cgroup ''${cgroup:-unknown}) holds a module port - rogue class, dark-guard does not run while enabled" >&2
                fi
                # ROGUE by ownership (2026-12-27): on this host llama-server is
                # served by NixOS units (this module, llama-chat, llama-vlm -
                # all run as ${cfg.user}) or started by hand by that same
                # account (the interactive llamacpp-server, the soak). A
                # llama-server owned by ANY OTHER account is undeclared by
                # construction. The class is hermes's nightly mnemosyne
                # reindex, which spawned its own bge-m3 and reranker as the
                # hermes user whenever this module's pair did not answer -
                # uncapped, unwatched, holding these ports - until 2026-12-27
                # (owner decision: NixOS serves them, hermes starts none).
                # Counted and journalled with owner and cgroup; alerted through
                # the Gatus check "llama.cpp Rogue Servers". Nothing is
                # killed here (the port guard clears a holder of a module
                # port at the unit's next start). A pid that vanished between
                # pgrep and the status read has no uid and is not counted.
                if [ -n "$uid" ] && [ "$uid" != "$module_uid" ]; then
                  rogues=$((rogues + 1))
                  echo "llama-rag: ROGUE llama-server pid $pid owned by uid $uid (cgroup ''${cgroup:-unknown}) - not a unit of this module and not run by ${cfg.user}: an undeclared server (the hermes mnemosyne class)" >&2
                fi
                ;;
            esac
          done
        fi

        {
          echo "llama_rag_expected_instances ${toString (lib.length activePorts)}"
          if [ -n "$leaks" ]; then
            echo "llama_rag_leaked_instances $leaks"
            if [ "$leaks" -gt 0 ]; then
              echo "llama_rag_leaks_present 1"
            else
              echo "llama_rag_leaks_present 0"
            fi
          fi
          echo "llama_rag_scrape_errors $scrape_errors"
          if [ -n "$rogues" ]; then
            echo "# HELP llama_rag_rogue_servers llama-server processes owned by an account other than the module's user - undeclared servers outside every unit (the hermes-spawned mnemosyne class); 0 is the only healthy value"
            echo "# TYPE llama_rag_rogue_servers gauge"
            echo "llama_rag_rogue_servers $rogues"
          fi
        } > "$TMP"
        mv -f "$TMP" "$OUT"
        trap - EXIT
      '';

      paperlessWantsRag = (config.services.paperless or { }).enable or false;

      # Dark guard (module DISABLED): once this module is off, the llama-rag
      # ports have NO legitimate owner - any listener is a foreign orphan.
      # The 2026-09-18/19 hermes-cron orphan class recurred 3x (rogue
      # llama-servers holding :8848/:8849 for 8h+ on the WEDGED 0.4.0
      # build while the module ran the pinned 0.3.0 one; intermittent-spin,
      # 2h+ CPU burned) with zero detection. This collector is its
      # tripwire. When paperless is enabled it also keeps the RAG
      # capability loss visible: the embedding endpoint is dark, so
      # paperless semantic search silently degrades - a standing signal
      # (Turso precedent), emitted BY CONFIG so a rogue listener can never
      # turn it green. Fail-closed: on scrape failure the rogue gauge is
      # omitted (absence fails the Gatus pat) and
      # llama_rag_dark_scrape_errors goes to 1.
      darkGuardScript = pkgs.writeShellScript "llama-rag-dark-guard.sh" ''
        set -euo pipefail
        OUT="${textfileDir}/llama-rag-dark.prom"
        mkdir -p "${textfileDir}"
        TMP="$(mktemp "${textfileDir}/llama-rag-dark.prom.XXXXXX")"
        chmod 644 "$TMP"
        trap 'rm -f "$TMP"' EXIT

        # /proc/<pid>/stat field 22 (starttime) — same shape as the leak
        # collector (berth PID identity, plan T3).
        stat22() {
          local stat rem
          stat="$(${pkgs.coreutils}/bin/cat "/proc/$1/stat" 2>/dev/null || true)"
          [ -n "$stat" ] || return 0
          rem="''${stat##*) }"
          printf '%s' "$rem" | ${pkgs.gawk}/bin/awk '{print $20}'
        }

        rogues=""
        scrape_errors=1
        if ss_out="$(timeout 10 ${pkgs.iproute2}/bin/ss -tlnp 2>/dev/null)"; then
          scrape_errors=0
          rogues="$(grep -cE ":(${toString cfg.embeddingsPort}|${toString cfg.rerankerPort})[^0-9]" <<<"$ss_out")" || rogues=0
          # berth identity (2026-10-23, plan T3): the socket COUNT stays the
          # signal, but every rogue now gets a forensic journal line (pid,
          # starttime, cgroup) — the 2026-09-18 hermes-cron class took 8h to
          # attribute with nothing but a port number. -tlnp (was -tln): the
          # pids are the evidence.
          while IFS= read -r line; do
            rpid="$(printf '%s' "$line" | ${pkgs.gnused}/bin/sed -n 's/.*pid=\([0-9]*\).*/\1/p' | ${pkgs.coreutils}/bin/head -1)"
            [ -n "$rpid" ] || continue
            rcg="$(${pkgs.coreutils}/bin/cat "/proc/$rpid/cgroup" 2>/dev/null || true)"
            rst="$(stat22 "$rpid")"
            echo "llama-rag dark-guard: rogue listener pid $rpid (starttime ''${rst:-gone}, cgroup ''${rcg:-unreadable}): $line" >&2
          done <<<"$(grep -E ":(${toString cfg.embeddingsPort}|${toString cfg.rerankerPort})[^0-9]" <<<"$ss_out" || true)"
        fi

        {
          if [ -n "$rogues" ]; then
            echo "# HELP llama_rag_ports_rogue_listeners Listeners on the llama-rag ports while the module is disabled - foreign orphans by construction (hermes-cron orphan class, intermittent-spin)"
            echo "# TYPE llama_rag_ports_rogue_listeners gauge"
            echo "llama_rag_ports_rogue_listeners $rogues"
          fi
          echo "# HELP llama_rag_dark_scrape_errors Scrape status of the dark-guard collector: 0 = OK, 1 = failed (fail-closed)"
          echo "# TYPE llama_rag_dark_scrape_errors gauge"
          echo "llama_rag_dark_scrape_errors $scrape_errors"
          ${lib.optionalString paperlessWantsRag ''
            echo "# HELP paperless_rag_embeddings_dark 1 while llama-rag is disabled and paperless consumes the embedding endpoint - standing capability-loss signal (RAG semantic search degraded), not an actionable outage. Config-emitted: a rogue listener must never turn this green."
            echo "# TYPE paperless_rag_embeddings_dark gauge"
            echo "paperless_rag_embeddings_dark 1"
          ''}
        } > "$TMP"
        mv -f "$TMP" "$OUT"
        trap - EXIT
      '';
    in
    {
      options.services.llama-rag = {
        enable = lib.mkEnableOption "llama.cpp RAG stack (embeddings + reranking, ROCm GPU)" // {
          default = false;
        };

        accelerator = lib.mkOption {
          type = lib.types.enum [
            "igpu"
            "cpu"
          ];
          default = "igpu";
          description = ''
            Where both servers run. "igpu" is the HIP build with every layer in
            GTT (`--gpu-layers all --load-mode none`), the same posture as
            llama-chat and llama-vlm; "cpu" is the plain build, the escape
            hatch if a future HIP/ROCm float re-wedges on gfx1150. Owner
            directive 2026-11-27: AI models run on the iGPU or NPU, never the
            CPU; flip this only with a soak verdict for the new build.
          '';
        };

        modelDir = lib.mkOption {
          type = lib.types.str;
          default = "/data/ai/models/gguf";
          description = "Directory containing GGUF model files. Created by ai-models.nix.";
        };

        embeddingsModel = lib.mkOption {
          type = lib.types.str;
          default = "bge-m3.gguf";
          description = "GGUF model filename for the embeddings server (BERT-family, --embedding mode).";
        };

        embeddingsAlias = lib.mkOption {
          type = lib.types.str;
          default = "bge-m3";
          description = "Model alias reported via the /v1/models endpoint and accepted in API requests.";
        };

        reranker.enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Serve the reranking leg (bge-reranker-v2-m3 on rerankerPort).
            ON on evo-x2 since 2026-12-27: its consumer is hermes's Mnemosyne
            memory, which reranks through :8849 (/v1/rerank) in its nightly
            reindex and in every memory search. The leg was OFF from
            2026-10-02 as "consumerless" (AI-max plan A13; paperless has no
            rerank support) — and for all that time hermes's cron job spawned
            its own reranker as the hermes user. With the leg on, the unit,
            the Gatus checks (liveness and a functional /v1/rerank probe), the
            signoz rule and the post-deploy probe all follow this switch. Turn
            it off only together with hermes's rerank consumer.
          '';
        };

        rerankerModel = lib.mkOption {
          type = lib.types.str;
          default = "bge-reranker-v2-m3.gguf";
          description = "GGUF model filename for the reranking server (cross-encoder, --reranking mode).";
        };

        rerankerAlias = lib.mkOption {
          type = lib.types.str;
          default = "bge-reranker-v2-m3";
          description = "Model alias reported via the /v1/models endpoint and accepted in API requests.";
        };

        ctxSize = lib.mkOption {
          type = lib.types.int;
          default = 8192;
          description = "Context window size (tokens). bge-m3 and bge-reranker-v2-m3 both support 8192.";
        };

        memoryMax = lib.mkOption {
          type = lib.types.str;
          default = "4G";
          description = "Memory ceiling per service; harden derives MemoryHigh as 80% of it. 4G because the bge-m3 server's charged working set measured 2.0-2.35 GiB on 2026-11-25/26 (RSS pinned at the old 1.6 GiB watermark plus 0.36-0.7 GiB in swap): the former 2G sat under the working set, so the unit thrashed at memory.high (10.8M throttle events, 1.3e9 major faults in 10.5 h).";
        };

        host = lib.mkOption {
          type = lib.types.str;
          default = "127.0.0.1";
          description = "Bind address - keep loopback only.";
        };

        embeddingsPort = lib.mkOption {
          type = lib.types.port;
          default = ports.llama-embeddings;
          description = "Port for the embeddings server (/v1/embeddings).";
        };

        rerankerPort = lib.mkOption {
          type = lib.types.port;
          default = ports.llama-reranker;
          description = "Port for the reranking server (/v1/rerank).";
        };

        user = lib.mkOption {
          type = lib.types.str;
          default = primaryUser;
          description = "User to run the services as.";
        };

        group = lib.mkOption {
          type = lib.types.str;
          default = "users";
          description = "Group for the service user.";
        };
      };

      config = lib.mkMerge [
        (lib.mkIf cfg.enable {
          assertions = [
            {
              assertion = cfg.embeddingsPort != cfg.rerankerPort;
              message = "services.llama-rag.embeddingsPort and rerankerPort must differ (two separate instances).";
            }
            {
              assertion = cfg.host == "127.0.0.1" || cfg.host == "::1";
              message = "services.llama-rag.host must be loopback. Expose via reverse proxy if you need remote access.";
            }
            {
              # Self-pin for the leak collector (2026-11-29): read the RENDERED
              # unit, so a later merge or override stripping the cap fails eval
              # instead of re-arming the standing false positive.
              assertion = lib.hasInfix "CAP_SYS_PTRACE" (
                toString config.systemd.services.llama-rag-leak-metrics.serviceConfig.CapabilityBoundingSet
              );
              message = "llama-rag-leak-metrics: CapabilityBoundingSet lost CAP_SYS_PTRACE - ss -p cannot map the ${cfg.user}-owned listener pids, so the collector counts every healthy server as a leak (llama_rag_leaks_present 1, Gatus 'llama.cpp Leaked Instances' standing RED)";
            }
          ];

          systemd.services.llama-rag-model-fetch = {
            description = "Fetch llama.cpp RAG GGUF models (bge-m3 + bge-reranker-v2-m3)";
            wantedBy = [ "multi-user.target" ];
            after = [ "network-online.target" ];
            wants = [ "network-online.target" ];
            before = [
              "llama-embeddings.service"
            ]
            ++ lib.optionals cfg.reranker.enable [ "llama-reranker.service" ];
            path = [
              pkgs.curl
              pkgs.coreutils
            ];
            unitConfig.ConditionPathIsDirectory = cfg.modelDir;
            serviceConfig = lib.mkMerge [
              # BE/6 background: multi-GB GGUF downloads + writes on the cold
              # first fetch — bulk data movement that must finish but never
              # contends with interactive tiers (btrbk-send precedent).
              ioTier.background
              {
                Type = "oneshot";
                User = cfg.user;
                Group = cfg.group;
                ExecStart = "${fetchScript}";
                # Two ~1.2 GB downloads from HuggingFace; slow links need headroom
                # (the global 3min default cannot cover a cold first fetch).
                TimeoutStartSec = "20min";
                # Stay active after success: the servers' Requires= pulls must be
                # no-ops — re-running this fetch per server restart piled up starts
                # past the burst limit and exit-4'd activations (2026-09-18).
                RemainAfterExit = true;
              }
            ];
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
          };

          systemd.services.llama-embeddings = {
            description = "llama.cpp embeddings server (bge-m3, ROCm GPU)";
            # NO network-online.target: loopback-only binder, models already
            # local via the required model-fetch oneshot (the fetch unit
            # alone keeps the gate — network-online sweep 2026-10-17).
            after = [ "llama-rag-model-fetch.service" ] ++ calmGateDeps;
            wantedBy = [ "multi-user.target" ];
            requires = [ "llama-rag-model-fetch.service" ] ++ calmGateDeps;
            unitConfig.ConditionPathExists = calmGateAdmitStamp;

            # ROCm env is the iGPU posture's: the cpu rollback runs the plain
            # build and needs neither the HSA overrides nor the ROCm lib path.
            environment = lib.mkIf onIgpu (
              lib.mkMerge [
                rocm.env
                { LD_LIBRARY_PATH = ldLibPath; }
              ]
            );

            serviceConfig = lib.mkMerge [
              commonServiceConfig
              {
                ExecStart = embeddingsExecStart;
                ExecStartPre = "+${portGuardScript} ${toString cfg.embeddingsPort}";
              }
              (startContract cfg.embeddingsPort)
              (lib.mkIf onIgpu rocm.deviceCgroup)
              # MemoryMax flows INTO harden so the MemoryHigh throttle
              # watermark derives from it (80%); a bare outside merge leaves
              # harden's phantom watermark strangling the unit
              # (memory-watermark-audit class, llama-chat 2026-10-08).
              (harden { MemoryMax = cfg.memoryMax; })
              ioTier.background
            ];

            startLimitBurst = 5;
            startLimitIntervalSec = 300;
          };

          systemd.services.llama-reranker = lib.mkIf cfg.reranker.enable {
            description = "llama.cpp reranking server (bge-reranker-v2-m3, ROCm GPU)";
            # NO network-online.target: same loopback-only/local-models
            # shape as llama-embeddings (network-online sweep 2026-10-17).
            after = [ "llama-rag-model-fetch.service" ] ++ calmGateDeps;
            wantedBy = [ "multi-user.target" ];
            requires = [ "llama-rag-model-fetch.service" ] ++ calmGateDeps;
            unitConfig.ConditionPathExists = calmGateAdmitStamp;

            environment = lib.mkIf onIgpu (
              lib.mkMerge [
                rocm.env
                { LD_LIBRARY_PATH = ldLibPath; }
              ]
            );

            serviceConfig = lib.mkMerge [
              commonServiceConfig
              {
                ExecStart = rerankerExecStart;
                ExecStartPre = "+${portGuardScript} ${toString cfg.rerankerPort}";
              }
              (startContract cfg.rerankerPort)
              (lib.mkIf onIgpu rocm.deviceCgroup)
              (harden { MemoryMax = cfg.memoryMax; })
              ioTier.background
            ];

            startLimitBurst = 5;
            startLimitIntervalSec = 300;
          };

          # Leak monitor: 5-min textfile collector counting llama-server
          # processes that hold no :8848/:8849 listener (wedged pre-bind or
          # orphaned - the 2026-09-02 D-state leak class). Root + CAP_FOWNER
          # per the sticky-textfile-dir doctrine (unique mktemp, rename-over-
          # foreign fails without it).
          systemd.services.llama-rag-leak-metrics = {
            description = "llama-rag leaked llama-server instance metrics";
            after = [
              "llama-embeddings.service"
            ]
            ++ lib.optionals cfg.reranker.enable [ "llama-reranker.service" ];
            serviceConfig = lib.mkMerge [
              (harden { })
              {
                Type = "oneshot";
                ExecStart = leakMetricsScript;
                # CAP_SYS_PTRACE (2026-11-29): `ss -tlnp` resolves a socket to
                # its pid through /proc/<pid>/fd, and the servers run as
                # cfg.user while this unit is root. A uid mismatch is waived
                # only for CAP_SYS_PTRACE, so without it the healthy listener
                # printed no users:(...) and every module-owned server read as
                # leaked: leaks_present 1 in 1157 of 1159 active 5-min buckets
                # (2026-11-20..29), 0 only while the unit was down.
                CapabilityBoundingSet = "CAP_FOWNER CAP_DAC_OVERRIDE CAP_SYS_PTRACE";
                TimeoutStartSec = "1min";
              }
              ioTier.background
            ];
            startLimitBurst = 3;
            startLimitIntervalSec = 300;
          };

          systemd.timers.llama-rag-leak-metrics = {
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = "*:0/5";
              Persistent = true;
            };
          };

          # Service-integration registry entry: loopback-only servers (no
          # vHost - a direct probe policy and port registry forbid external
          # exposure), the two Gatus health checks, and the decorative
          # homepage tile. The embeddings/reranker units self-register with
          # system-health (moved out of monitoredServices' default list).
          # Replaces rows in gatus-config.nix / homepage.nix.
          services.integration = lib.optionalAttrs (options ? services.integration) {
            llama-rag = {
              inherit (cfg) enable;
              vHost.layer = "none";
              checks = [
                {
                  name = "llama.cpp Embeddings";
                  group = "AI";
                  url = "http://localhost:${toString cfg.embeddingsPort}/health";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 1000"
                  ];
                  alert = "llama.cpp embeddings server down - RAG indexing and semantic search unavailable";
                }
                {
                  # Functional probe: /health reports 200 while the server is
                  # wedged (2026-11-25: 4 tasks hung in the amdkfd GPUVM alloc
                  # for 11 h, /health green, 182 upstream 502s). A real
                  # embedding request is the only condition that fails on that
                  # class, so it must be part of the check.
                  name = "llama.cpp Embeddings Inference";
                  group = "AI";
                  url = "http://localhost:${toString cfg.embeddingsPort}/v1/embeddings";
                  method = "POST";
                  headers = {
                    Content-Type = "application/json";
                  };
                  body = ''{"model":"${cfg.embeddingsAlias}","input":"gatus probe"}'';
                  interval = "2m";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 5000"
                    ''[BODY] == pat(*"embedding":*)''
                  ];
                  alert = "llama.cpp embeddings inference hung - server accepts requests but never completes an embedding (wedge class: check /slots n_prompt_tokens_processed, then restart llama-embeddings)";
                }
              ]
              ++ lib.optionals cfg.reranker.enable [
                {
                  name = "llama.cpp Reranker";
                  group = "AI";
                  url = "http://localhost:${toString cfg.rerankerPort}/health";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 1000"
                  ];
                  alert = "llama.cpp reranker down - RAG reranking unavailable, search quality degraded";
                }
                {
                  # Functional probe, the embeddings one's sibling: /health is
                  # 200 while the server is wedged (2026-11-25 class).
                  name = "llama.cpp Reranker Inference";
                  group = "AI";
                  url = "http://localhost:${toString cfg.rerankerPort}/v1/rerank";
                  method = "POST";
                  headers = {
                    Content-Type = "application/json";
                  };
                  body = ''{"model":"${cfg.rerankerAlias}","query":"gatus probe","documents":["probe one","gatus probe text"]}'';
                  interval = "2m";
                  conditions = [
                    "[STATUS] == 200"
                    "[RESPONSE_TIME] < 5000"
                    ''[BODY] == pat(*"results":*)''
                  ];
                  alert = "llama.cpp rerank inference hung - server accepts requests but never ranks (wedge class: check /slots n_prompt_tokens_processed, then restart llama-reranker)";
                }
              ]
              ++ [
                {
                  # Metric-based (node-exporter textfile): leaked llama-server
                  # processes holding no port listener - the restart-under-QLC-
                  # saturation D-state leak class. Fail-closed: a dead or
                  # wedged collector omits the gauges and fails the pats.
                  name = "llama.cpp Leaked Instances";
                  group = "AI";
                  url = "http://localhost:${toString ports.signoz-node-exporter}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nllama_rag_leaks_present 0*)"
                    "[BODY] != pat(*\nllama_rag_scrape_errors 1*)"
                  ];
                  alert = "llama.cpp leaked server instances detected (llama-server procs holding no :${activePortRegex} listener) - the restart-under-IO-saturation D-state leak class. Check: pgrep -ax llama-server, journalctl -u llama-embeddings -u llama-reranker -n 50; a clean reboot unwinds D-state corpses";
                }
                {
                  # Metric-based (node-exporter textfile): a llama-server owned
                  # by an account other than the module's user - undeclared,
                  # outside every unit. The class is hermes's nightly mnemosyne
                  # reindex, which spawned its own bge-m3 and reranker as the
                  # hermes user whenever this module's pair did not answer
                  # (2026-10-02 to 2026-12-26). Fail-closed like the leak
                  # check: a dead collector omits the gauge and fails the pat.
                  name = "llama.cpp Rogue Servers";
                  group = "AI";
                  url = "http://localhost:${toString ports.signoz-node-exporter}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nllama_rag_rogue_servers 0\n*)"
                    "[BODY] != pat(*\nllama_rag_scrape_errors 1*)"
                  ];
                  alert = "a llama-server owned by another account runs on this host - an undeclared server (the hermes mnemosyne class; journalctl -u llama-rag-leak-metrics names uid and cgroup). NixOS serves embeddings and reranking (llama-embeddings, llama-reranker) and hermes starts none since 2026-12-27: find what started it and stop that spawner";
                }
              ];
              # Decorative tile: loopback-only embeddings + reranking on GPU.
              # Gatus alerts on /health endpoints; no vHost.
              homepage = {
                name = "llama.cpp RAG";
                group = "AI";
                description = "Embeddings + Reranking (bge-m3, bge-reranker-v2-m3)";
                icon = "llama-cpp.png";
                iconFile = ../../../assets/llama-cpp-logo.png;
              };
            };
            llama-embeddings = {
              inherit (cfg) enable;
              vHost.layer = "none";
              monitored = true;
            };
            llama-reranker = lib.mkIf cfg.reranker.enable {
              enable = cfg.enable && cfg.reranker.enable;
              vHost.layer = "none";
              monitored = true;
            };
          };
        })

        # Module DISABLED: the ports have no legitimate owner, so watch
        # them for foreign orphans and keep paperless' RAG loss visible.
        (lib.mkIf (!cfg.enable) {
          systemd.services.llama-rag-dark-guard = {
            description = "llama-rag dark-guard metrics (rogue port listeners + paperless RAG loss)";
            serviceConfig = lib.mkMerge [
              (harden { })
              {
                Type = "oneshot";
                ExecStart = darkGuardScript;
                CapabilityBoundingSet = "CAP_FOWNER CAP_DAC_OVERRIDE";
                TimeoutStartSec = "1min";
              }
              ioTier.background
            ];
            startLimitBurst = 3;
            startLimitIntervalSec = 300;
          };

          systemd.timers.llama-rag-dark-guard = {
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = "*:0/5";
              Persistent = true;
            };
          };

          services.integration = lib.optionalAttrs (options ? services.integration) {
            llama-rag-dark = {
              enable = true;
              vHost.layer = "none";
              checks = [
                {
                  # Rogue-orphan tripwire (node-exporter textfile): ANY
                  # listener on the llama-rag ports while the module is
                  # disabled is foreign by construction - this module's own
                  # units cannot run when disabled. First post-ship cycle
                  # is expected RED: the live rogues are exactly the alert
                  # working as designed.
                  name = "llama.cpp Port Rogues (dark)";
                  group = "AI";
                  url = "http://localhost:${toString ports.signoz-node-exporter}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\nllama_rag_ports_rogue_listeners 0\n*)"
                    "[BODY] != pat(*\nllama_rag_dark_scrape_errors 1*)"
                  ];
                  alert = "Rogue llama-server listener(s) on :${toString cfg.embeddingsPort}/:${toString cfg.rerankerPort} while llama-rag is DISABLED - the hermes-cron orphan class (2026-09-18/19, 3 recurrences; intermittent-spin, 2h+ CPU burned). Consumers may be pinned to the stale wedged 0.4.0 build. Fix: verify identity (ps -o user:16 -p <pid>; cat /proc/<pid>/cgroup), kill the orphan, then trace WHY it spawned (hermes cron definitions).";
                }
              ]
              ++ lib.optionals paperlessWantsRag [
                {
                  # Standing capability-loss signal (Turso precedent):
                  # red BY DESIGN while llama-rag is disabled with
                  # paperless enabled - one persistent alert + standing
                  # dashboard red instead of a silent degradation. The
                  # metric is config-emitted (never listener-probed), so a
                  # rogue cannot turn it green. Disappears on re-enable,
                  # when the enabled entry's /health checks take over.
                  name = "Paperless RAG Embeddings Dark";
                  group = "AI";
                  url = "http://localhost:${toString ports.signoz-node-exporter}/metrics";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\npaperless_rag_embeddings_dark 0\n*)"
                  ];
                  alert = "Paperless RAG semantic search is degraded: llama-rag is disabled (2026-09-18 mid-load CPU-spin escape condition) so the embedding endpoint :${toString cfg.embeddingsPort} is dark. Stays red until llama-rag re-enables behind the upstream soak gate - standing signal, not an actionable outage.";
                }
              ];
            };
          };
        })
      ];
    };
}
