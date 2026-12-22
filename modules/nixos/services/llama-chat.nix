# Runbook: docs/services/llama-chat.md
# llama.cpp chat server — the interactive agent brain behind InboxClean's
# dashboard chat (/chat) and any other local OpenAI-compatible consumer.
#
#   llama-chat.socket   127.0.0.1:8850  (public, Accept=true)
#   llama-chat@.service                (per-connection socat bridge → :8851)
#   llama-chat.service                 (backend, private :8851, ROUTER mode)
#
# ROUTER MODE since 2026-12-06 (`router.enable`, default true): the backend is
# a weightless llama.cpp router — it parses an INI preset and spawns one child
# llama-server per model a request NAMES, so the unit serves a catalogue
# instead of one GGUF and /v1/models, /health, /props, /metrics answer in
# milliseconds with nothing mapped. Every one of those endpoints is EXEMPT
# from the child's idle timer, so no probe can warm a model; a load happens
# only for a request that names it. `router.models` adds a model with no
# second port and no unit restart; `router.enable = false` restores the
# single-model posture as the rollback path (the pre-2026-12-06 shape).
# Consequence for the storm guard: the router never maps the primary GGUF, so
# the psi-wait-gate moved from this unit's ExecStartPre into the bridge, in
# front of the request that can spawn a child (see bridgeGate below).
#
# ON-DEMAND since 2026-11-18 (freeze-41 report item 30 — this module's
# sanctioned return path): the freeze #41-#44 chain (Nov 2-3, 5 WDT cuts)
# retired the always-on posture — the 23.4 GB GGUF cold page-in was the
# boot-time storm seed (#40: ~110 GB of reads in the first 75 min) and
# llama-server at OOMScoreAdjust=300 was the kernel's preferred victim at
# every memory cliff (#34/#38/#43). Socket activation (the proven
# llama-vlm pattern, generalized from fastflowlm) kills the re-arm class
# entirely: nothing cold-loads at boot, the socket spawns a per-connection
# socat bridge on first client traffic, the bridge pulls the backend up
# (psi-wait-gated: the primary model's cold load WAITS for io-PSI calm —
# clients see a slow first answer queued in the socket backlog, never a
# refused one),
# and the idle TTL unloads the model after cfg.keepAlive without traffic.
# The llama-chat-ensure convergence timer is RETIRED with the always-on
# posture — the socket IS the convergence now. Pairing defense that landed
# with this return (per the configuration.nix re-enable recipe):
# memory-emergency-guard ioPause cgroupPatterns += llama-chat.service
# (2026-11-03, "the re-enable-day guard") and the psi-wait-gate below.
#
# THE PROJECTOR since 2026-12-21 (owner directive: "--mmproj is always added
# for all llama models that support it"): every model is started with
# `--mmproj <file>` when a projector sits beside it. llama.cpp looks for none
# on its own, so the brain was listed ["text"] with
# mmproj-Qwen4-35B-A3B-F16.gguf beside its shards. The file is looked for at
# the unit's start because a pure evaluation cannot list the model's
# directory: this unit's only ExecStartPre writes the preset the router
# loads (/run/llama-chat/models.ini) from the store TEMPLATE with each
# model's projector added and loads nothing, and the single-model posture
# starts through llama-mmproj-exec (lib/llama-mmproj.nix). The option is
# `mmproj`, here and on every catalogue model; a model that requires a
# projector and owns none fails the start with the reason in the journal.
# Runbook: docs/services/llama-chat.md "The projector".
#
# Where the model runs — `accelerator` (owner directive 2026-11-27: "ALL
# AI models should be ran on iGPU or NPU and NEVER on the CPU"):
#
#   igpu  (evo-x2, 2026-11-28): the HIP/ROCm build of llama.cpp from the root
#          nixpkgs (lib/rocm.nix llamaCppHip — the same derivation ai-stack's
#          llama-server-rocm runs) with all 41 layers in GTT on the Radeon
#          8060S. The expert pool is RESIDENT for as long as the backend is
#          up, so inference no longer rides on page-cache hits: the cpu
#          posture's prompt processing fell to 5-18 tok/s whenever IO
#          pressure evicted experts (the 2026-11-27 browser-history summary
#          timeout). Measured under the unit-shaped sandbox on 2026-11-28:
#          load_mode none, 41/41 layers offloaded, 22.1 GiB ROCm0 model
#          buffer, ~1,245 tok/s prompt processing, 53-56 tok/s decode, cold
#          load 2m29s — table + method:
#          docs/status/2026-11-28_03-20_llama-chat-igpu-flip-hip-build-verified.md
#          Those figures are the Qwen3.6 brain; the Qwen4 brain's own soak
#          (2026-12-11, both load modes) is in the `loadMode` option and the
#          runbook's measurement table.
#
#   cpu   the escape hatch and this host's posture 2026-10-05..2026-11-27:
#          the plain llama.cpp build, experts in page cache. One line in
#          configuration.nix rolls the flip back.
#
# WHY IT WAS CPU, AND WHAT CHANGED. The llama.cpp/ROCm path on gfx1150 WEDGED
# under systemd units regardless of llama.cpp version — freeze #5
# (2026-09-18) saw the rev-pinned 0.3.0 build spin identically to 0.4.0 (94%
# single-thread CPU right after the vocab warning; llama-rag.nix's ESCAPE
# CONDITION narrative), and a shell direct-run had looked healthy, so
# direct-run verification outside the unit context was ruled insufficient
# evidence. Upstream attribution (2026-11-14,
# docs/status/2026-11-14_07-59_llama-cpp-spin-upstream-attribution.md):
# llama.cpp #19482 — a ROCr userptr-registration spin on the MMAP upload of
# a large model; llama.cpp is only the trigger, so no llama.cpp version ever
# "fixed" it. What changed is the trigger: llama.cpp >=0.9 resolves
# `--load-mode auto` to `none` on iGPUs (ggml-cuda.cu: mmap_support is false
# for IGPU-type devices), leaving the mmap upload path entirely, and the
# 1.0.0 build loads the 23.4 GB chat model cleanly under the unit sandbox.
# This module spells the load mode out (`loadMode`) so it never rides on
# HIP's integrated-flag detection: `none` was the pin from 2026-11-28; the
# Qwen4 brain defaults to `mmap` + `--lazy-mode on` (soaked under the
# unit-shaped sandbox 2026-12-11, both arms PASS — see the Model paragraph).
#
# Guardrails that came out of that history, all load-bearing:
#   - the start contract judges the load: ExecStartPost /health under
#     TimeoutStartSec, so a spin fails the unit and Restart backoff heals
#     instead of active-but-dead;
#   - the slot count is explicit (`slots`, rendered as `--parallel N
#     --no-kv-unified`): 1 serializes inference and was the posture from
#     2026-11-28, because the 2026-11-25 request-time wedge on the pinned
#     embeddings build spun in amdgpu_amdkfd_gpuvm_alloc_memory_of_gpu with
#     four AUTO-sized slots taken at once while /health stayed 200 —
#     liveness cannot see that class. evo-x2 runs 4 slots since 2026-12-15
#     (owner directive "set it to min 4", overriding the soak gate; the
#     Qwen4 soak record never completed, docs/services/llama-chat.md
#     "Slots"). Any future slot-count change still soaks overlapping
#     requests on the real model BEFORE deploying it here;
#   - the render group + strict device cgroup (lib/rocm.nix deviceCgroup):
#     /dev/kfd and renderD128 only, so libdrm's device enumeration cannot
#     open the NPU node (the 2026-09-04 D-state corpse class);
#   - a shell direct-run is NOT evidence. Re-soak every new llama.cpp or
#     ROCm build BEFORE deploying it:
#       sudo ./scripts/llama-rag-soak.sh --mode chat --force --as-user lars \
#         --memory-max 64G --warmup-max 900 --minutes 6 \
#         --server <hip llama-server> --model <gguf> --port <scratch port> \
#         --server-arg=--jinja --server-arg=-ngl --server-arg=all \
#         --server-arg=--load-mode --server-arg=mmap \
#         --server-arg=--lazy-mode --server-arg=on \
#         --server-arg=--parallel --server-arg=<slots> \
#         --server-arg=--no-kv-unified \
#         --server-arg=--ctx-size --server-arg=<slots x ctxSize>
#     then probe a real completion against the scratch port: the harness
#     judges the LOAD, the request-time wedge needs a request.
#
# Why a dedicated server and NOT the existing options (posture note
# 2026-11-18: llama-chat itself is now ALSO socket-activated — the on-demand
# tradeoff is the same one FastFlowLM made, accepted because the crash
# history makes "resident at boot" unsellable on this host; interactive
# consumers pay a first-token cold load, queued not refused):
#   - FastFlowLM (:52625, NPU): socket-activated with a 2-5 min cold load,
#     idle-unloads after 1h, and is the memory-emergency-guard's designated
#     sacrifice — perfect for ASYNC workloads (paperless-gpt tagging,
#     commit-message generation), hostile for interactive agent turns
#     (InboxClean bounds one chat turn at 3 min; a guard trip mid-turn kills
#     the conversation).
#   - Ollama (:11434): owner-REJECTED — "bad abstraction on top of
#     llama.cpp" (standing directive 2026-10-12, fleet-wide). Never wire a
#     SystemNix service to it; the evo-x2 instance was REMOVED the same day
#     (service + widget + SigNoz rule + port + ai-models paths);
#     /data/ai/models/ollama (~15 G) is owner-reclaim residue.
#
# Model: Qwen4-35B-A3B-Uncensored, Atomic Dynamic Q5_K_M (two shards, 43.65 GB
# on disk under /data/models/llm) since 2026-12-11 — the owner's choice of
# default brain, replacing the abliterated Qwen3.6-35B-A3B HauhauCS tune
# served 2026-10-08..2026-12-11 (still on disk at
# /data/ai/models/jan/llamacpp/models/qwen3.6-35b-a3b-aggressive; rolling
# back = restore the four defaults below in ONE commit: modelPath, alias,
# loadMode "none", memoryMax "48G", with the pins the render check names.
# There is no single swap commit: the auto-commit daemon spread the swap
# over heuristic commits that carry other sessions' files too). Abliteration
# is a PREFERENCE, not a hard gate (owner revision 2026-11-28:
# "soft prefer/bonus points"): an
# abliterated build wins when quality, tool-calling and footprint are
# otherwise close. Shard 1 carries every weight the GPU offloads (28.28 GB);
# shard 2 is ONE tensor, the hashed n-gram per-layer-embedding table
# (`per_layer_token_embd.weight`, 15.36 GB), which llama.cpp reads from disk
# on demand under `--lazy-mode on` — that is why the default load mode is
# `mmap`. llama.cpp opens the other shards by name next to modelPath, so a
# missing shard fails every request that names the model, at request time.
# The GGUF ships a native tool-call chat template, which --jinja enables —
# the InboxClean agent drives its Gmail tools through OpenAI-format tool
# calls. Round-trip on this brain under the unit-shaped sandbox 2026-12-11:
# finish_reason "tool_calls" with parsed arguments, the tool-result turn
# answered, `enable_thinking` honoured both ways, first-token top_logprobs
# present (the paperless-triage verdict). To swap brains, change modelPath +
# alias here: every consumer's model id follows the alias (inboxclean
# LLM_MODEL, paperless-gpt, paperless-triage, browser-history, crush's
# provider line), and `inboxclean doctor` verifies the served model id
# against /v1/models at deploy time.
#
# Thinking OFF (--chat-template-kwargs, 2026-10-10): the Qwen3.6 template
# defaults enable_thinking=true, so every chat completion opened a <think>
# block BEFORE any content. Measured live: a trivial plan-style probe burned
# 600/600 max_tokens on reasoning alone (content EMPTY, finish=length) in
# 59s at ~10-25 t/s CPU; the real InboxClean turn (4.9k-token context) never
# finished thinking inside the app's 3-minute turn budget — 4/4 turns died
# with "context deadline exceeded" since the brain landed. With
# enable_thinking=false the same probe returns converging JSON in 80 tokens
# (finish=stop). The default is applied SERVER-side (config option
# `thinkingDefault`) so consumers that send no template kwargs — InboxClean
# included — get it; any consumer may override it PER REQUEST with
# `chat_template_kwargs: {"enable_thinking": true}` (llama-server 1.0.0
# accepts the field on /v1/chat/completions). The Qwen4 template carries the
# same switch: both settings were exercised on it in the 2026-12-11 soak.
#
# No fetch unit: no service owns a download. The Qwen4 shards were pulled by
# hand (2026-12-09) into /data/models/llm, a rebuildable tree the offsite
# Borg excludes (platforms/nixos/system/backup.nix: re-pull from Hugging
# Face); the previous brain was part of the Jan-managed model tree
# (/data/ai/models/jan/llamacpp, ~92 G). If the file is missing the
# unit skips (ConditionPathExists) instead of crash-looping.
_: {
  flake.nixosModules.llama-chat =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.llama-chat;
      libHelpers = import ../../../lib/default.nix lib;
      inherit ((import ./_llama-idle-activity.nix { inherit lib pkgs; })) templateActivity;
      inherit (libHelpers)
        harden
        ioTier
        ports
        ;
      inherit (config.users) primaryUser;

      # ROCm helpers. Lazy: only forced while accelerator == "igpu", so the
      # cpu posture and the standalone-module tests never instantiate the
      # HIP build.
      rocm = libHelpers.rocm { inherit pkgs; };
      onIgpu = cfg.accelerator == "igpu";

      # Inference slots, explicit on the iGPU only. An explicit --parallel is
      # also what leaves llama.cpp's unified KV cache off (it switches on only
      # when the slot count is left at auto): every slot then owns one fixed
      # KV buffer, allocated at load. The cpu posture passes no --parallel and
      # keeps llama.cpp's defaults, as before.
      nSlots = if onIgpu then cfg.slots else 1;

      llamaServer = lib.getExe' cfg.package "llama-server";

      # --jinja makes llama-server apply the GGUF's embedded chat template,
      # which is what turns OpenAI-format `tools` into native tool-call
      # responses.
      # The template-kwargs default the template's thinking phase OFF — see
      # the header narrative (2026-10-10 deadline-exceeded class). This is a
      # SERVER-SIDE DEFAULT only: every consumer can override it per request
      # with `chat_template_kwargs: {"enable_thinking": true}` (llama-server
      # accepts that field on /v1/chat/completions; 1.0.0 README + the
      # binary's param table). `thinkingDefault = null` omits the flag and
      # leaves the template's own default in charge.
      # Arguments shared by both postures. iGPU offload (header narrative):
      # every layer resident in GTT, with the load mode spelled out
      # (`loadMode`) instead of riding on llama.cpp's `auto` resolution,
      # which follows HIP's integrated-device flag. `mmap` adds
      # `--lazy-mode on`: llama.cpp then reads the tensors it marks lazy (the
      # Qwen4 n-gram embedding table) from disk on demand instead of making
      # them resident.
      # --parallel N --no-kv-unified: N inference slots (`slots`), each one
      # KV context of ctxSize tokens. The count is explicit because the
      # 2026-11-25 request-time wedge hit a server on llama.cpp's AUTO slot
      # count (four slots): it spun in
      # amdgpu_amdkfd_gpuvm_alloc_memory_of_gpu while /health stayed 200, a
      # class liveness cannot see. 1 was the posture from 2026-11-28 to
      # 2026-12-11: every request serialized, and with one slot 92 of 713
      # requests on 2026-12-11 00:00-08:14 each re-processed 32k or more
      # prompt tokens (85% of the unit's prefill tokens, 78% of its prefill
      # time). More conversations than slots queue, or come back through
      # the host prompt cache (llama.cpp --cache-ram). Record of the soak:
      # docs/services/llama-chat.md ("Slots").
      # In the router posture these ride on the ROUTER's command line and are
      # inherited by every child instance (verified: a child's own argv in
      # /v1/models and the journal carries --n-gpu-layers, --load-mode,
      # --lazy-mode, --parallel and --no-kv-unified from here, 2026-12-11).
      sharedArgs =
        " --host ${cfg.host}"
        # Backend binds the PRIVATE port (one proxy hop behind the public
        # socket, llama-vlm pattern): cfg.port is served by
        # systemd.sockets.llama-chat, never by llama-server itself.
        + " --port ${toString cfg.backendPort}"
        + " --threads ${toString cfg.threads}"
        + lib.optionalString onIgpu (
          " --gpu-layers ${cfg.gpuLayers} --load-mode ${cfg.loadMode}"
          + lib.optionalString (cfg.loadMode == "mmap") " --lazy-mode on"
          + " --parallel ${toString cfg.slots} --no-kv-unified"
        )
        + lib.optionalString (
          !cfg.router.enable && cfg.kvCacheType != "f16"
        ) " --cache-type-k ${cfg.kvCacheType} --cache-type-v ${cfg.kvCacheType}"
        + lib.optionalString (cfg.extraArgs != [ ]) (
          " " + lib.concatMapStringsSep " " lib.escapeShellArg cfg.extraArgs
        );

      # Single-model posture (router.enable = false): one process, one GGUF,
      # loaded before the port serves. Kept as the rollback path. It starts
      # through llama-mmproj-exec, which adds `--mmproj <file>` when the brain
      # has a projector beside it (mmprojLib below).
      singleExecStart = mmprojLib.execStart mmprojBin cfg.mmproj cfg.modelPath (
        "${llamaServer}"
        + " -m ${cfg.modelPath}"
        + " --alias ${cfg.alias}"
        + " --ctx-size ${toString (nSlots * cfg.ctxSize)}"
        + " --jinja"
        # Single-quoted for systemd: the unit parser strips bare double
        # quotes and word-splits the JSON into separate argv entries
        # (2026-10-10 deploy: llama-server received "{e" and exited 1).
        +
          lib.optionalString (cfg.thinkingDefault != null)
            " --chat-template-kwargs '{\"enable_thinking\":${if cfg.thinkingDefault then "true" else "false"}}'"
        + sharedArgs
      );

      # ---- the projector (owner directive 2026-12-21: "--mmproj is always
      # added for all llama models that support it") ----------------------
      # A model supports it when a projector GGUF sits beside it, and
      # llama.cpp does not look there (lib/llama-mmproj.nix: measured on
      # 1.1.1, a local `-m` model with its projector in the same directory is
      # listed text-only until the preset names the file). The directory is
      # read where it is, at the unit's start, so in the router posture
      # modelsIni is a TEMPLATE: it carries the projectors named as paths
      # (checked), and ExecStartPre writes the preset the router loads with
      # `mmproj = <file>` added to the section of every other model that has
      # one. The brain (mmproj = true) does not start without its projector;
      # a catalogue model without one is served text-only.
      mmprojLib = libHelpers.llamaMmproj;
      mmprojBin = mmprojLib.bin { inherit pkgs; };
      modelsRuntimeDir = "llama-chat";
      modelsRuntimeIni = "/run/${modelsRuntimeDir}/models.ini";
      mmprojModels = [
        {
          id = cfg.alias;
          model = cfg.modelPath;
          setting = cfg.mmproj;
        }
      ]
      ++ lib.mapAttrsToList (id: m: {
        inherit id;
        model = m.path;
        setting = m.mmproj;
      }) cfg.router.models;
      presetStart = mmprojLib.presetStart pkgs "llama-chat" modelsIni mmprojModels;

      # ---- router posture (default since 2026-12-06) ---------------------
      # ONE weightless front process (the router) owns the backend port and
      # spawns a child llama-server per model that a request NAMES, so a
      # single unit serves a catalogue instead of one GGUF. Facts measured on
      # this box (llama.cpp 1.1.0 b1b770d, iGPU, scratch unit):
      #   - router start 1.5 s, RSS 211 MB, ZERO weights mapped; /v1/models
      #     lists every preset immediately with status "unloaded";
      #   - the first completion naming a model loads it (0.5B GPU cold load
      #     plus generation 37 s end-to-end) and then answers;
      #   - --sleep-idle-seconds unloads the model, and /health, /props,
      #     /v1/models, /metrics are EXEMPT from the idle timer (4 listing
      #     probes across 32 s left the model asleep); reload from sleep 5.9 s.
      # Model ids are the preset SECTION NAMES, so cfg.alias keeps
      # InboxClean's LLM_MODEL contract, and a second model is one option
      # entry away (router.models) with no unit restart.
      iniScalar = v: if builtins.isBool v then (if v then "true" else "false") else toString v;
      iniSection =
        name: attrs:
        "[${name}]\n"
        + lib.concatStrings (lib.mapAttrsToList (k: v: "${k} = ${iniScalar v}\n") attrs)
        + "\n";
      primaryPreset = {
        model = cfg.modelPath;
        c = nSlots * cfg.ctxSize;
      }
      // lib.optionalAttrs (cfg.thinkingDefault != null) {
        chat-template-kwargs = ''{"enable_thinking":${iniScalar cfg.thinkingDefault}}'';
      }
      // lib.optionalAttrs (builtins.isString cfg.mmproj) { mmproj = cfg.mmproj; };
      extraPresets = lib.mapAttrs (
        _id: m:
        {
          model = m.path;
          c = nSlots * m.ctxSize;
        }
        // lib.optionalAttrs (builtins.isString m.mmproj) { mmproj = m.mmproj; }
        // m.preset
      ) cfg.router.models;
      # `//` keeps the LEFT side on a key collision, so an extra model that
      # reuses cfg.alias would silently vanish — asserted against below.
      modelPresets = {
        ${cfg.alias} = primaryPreset;
      }
      // extraPresets;
      modelsIni = pkgs.writeText "llama-chat-models.ini" (
        "version = 1\n\n"
        + iniSection "*" (
          {
            # A private (empty) LLAMA_CACHE keeps the HF download cache out of
            # the listing: with the default cache the router published 9
            # previously downloaded models, every one of them loadable by
            # anything that can reach the socket. The router owns the preset,
            # so presets stay the only catalogue.
            dedup-cache-models = true;
            load-on-startup = false;
            jinja = true;
          }
          # Router keys ride on every preset, so the cache types need no
          # per-model entry. Verified 2026-12-08 against llama.cpp 1.1.0: a "*"
          # section key reaches the child's argv as its long flag
          # (--cache-type-k q8_0).
          // lib.optionalAttrs (cfg.kvCacheType != "f16") {
            cache-type-k = cfg.kvCacheType;
            cache-type-v = cfg.kvCacheType;
          }
        )
        + lib.concatStrings (lib.mapAttrsToList iniSection modelPresets)
      );
      routerExecStart =
        "${llamaServer}"
        + " --models-preset ${modelsRuntimeIni}"
        + " --models-max ${toString cfg.router.modelsMax}"
        + " --sleep-idle-seconds ${toString cfg.router.sleepIdleSeconds}"
        + sharedArgs;

      execStart = if cfg.router.enable then routerExecStart else singleExecStart;

      # Start contract for the router posture, same doctrine as the old /health
      # retry (2026-10-08): "started" means the unit does what it advertises.
      # /health answers instantly here (nothing maps weights), so the contract
      # moves to the catalogue: every configured id must be listed, and NOTHING
      # may be loaded at start — a preset with load-on-startup, or a model the
      # router auto-loaded, would put the at-deploy cold load back.
      presetIdChecks = lib.concatMapStrings (id: ''
        grep -qF '"id":"${id}"' <<<"$body" || { echo "llama-chat: model '${id}' is missing from the router listing" >&2; exit 1; }
      '') (builtins.attrNames modelPresets);
      routerStartContract = pkgs.writeShellApplication {
        name = "llama-chat-router-contract";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.curl
          pkgs.gnugrep
        ];
        text = ''
          base="http://${cfg.host}:${toString cfg.backendPort}"
          curl -sf --max-time 3 --retry 60 --retry-delay 1 --retry-all-errors "$base/health" >/dev/null
          body=$(curl -sf --max-time 5 "$base/v1/models")
          ${presetIdChecks}
          if grep -qE '"value"[[:space:]]*:[[:space:]]*"loaded"' <<<"$body"; then
            echo "llama-chat: the router reports a LOADED model at startup; it must start weightless" >&2
            exit 1
          fi
        '';
      };

      # Per-connection bridge (llama-vlm pattern): the public socket hands
      # each accepted connection's fd to one of these; it waits for the
      # backend to become reachable and then pipes bytes. Starting a bridge
      # starts the backend (wants/after below) — that IS the on-demand
      # activation.
      #
      # psi-wait-gate, router posture: the router maps no weights, each CHILD
      # does, and only a request can spawn one — so the storm guard moves off
      # the backend's ExecStartPre and into the request path. A connection
      # that cannot trigger a load (the primary model already loaded;
      # /v1/models and /health are exempt from the child's idle timer) dials
      # straight through. Otherwise it waits for io-PSI calm, bounded, and then
      # proceeds: the queue-never-refuse contract the single-model posture got
      # from a refusing ExecStartPre plus this TCP retry loop.
      bridgeGate = lib.optionalString cfg.router.enable ''
        # Cold check, keyed on the PRIMARY model. The gate exists to keep THE
        # primary GGUF's cold load out of an IO storm, and that load
        # is triggered by a request naming the primary id — the one every
        # automated consumer sends (Crush, InboxClean, paperless-gpt,
        # browser-history). The previous test asked "is ANY preset model
        # unloaded", which stopped meaning that the moment the catalogue gained
        # a secondary the owner rarely runs: with
        # router.models."bonsai-2.5-27b-q2_0" in it the answer was permanently
        # "yes", so EVERY connection paid the gate — and under a storm a
        # request for a model that was already loaded could be held to the
        # deadline (live 2026-12-07: primary "loaded", bonsai "unloaded").
        # A secondary's own load (7.7 GB, and --models-max 1 means it evicts
        # the primary) is owner-triggered and is not gated here.
        #
        # Fail-safe direction: an unreadable listing, an unknown primary id or
        # an unparseable body all read as COLD, so a broken probe buys the wait
        # instead of admitting a load blind.
        cold() {
          local body status
          body=$(curl -sf --max-time 5 "http://$host:$port/v1/models") || return 0
          status=$(printf '%s' "$body" | jq -r --arg id "${cfg.alias}" \
            'first(.data[]? | select(.id == $id) | .status.value) // "unknown"' 2>/dev/null) || status=unknown
          case "$status" in
          loaded) return 1 ;;
          *) return 0 ;;
          esac
        }
        if cold; then
          # 180 s of ordered waiting, then PROCEED — psi-wait-gate's own
          # contract ("the waiting gate never refuses") and the shape this
          # bridge needs. --on-exhausted refuse (the freeze-#56 inversion) fits
          # a unit's ExecStartPre, where systemd retries and the socket backlog
          # keeps clients queued; here a refusal is a dead client with nothing
          # behind it, and with io PSI some avg10 above 30 % for much of this
          # box's day the 900 s/refuse pair failed every cold request (live
          # 2026-12-07: 38 refused backend starts vs 13 successful since
          # 2026-11-25). The storm keeps its protection: the wait itself, the
          # memory-emergency-guard and post-crash-calm-gate. A slow answer beats
          # a dead one; flip back to "refuse" if a cold load ever rides an
          # exhausted budget into a cut.
          until ${lib.getExe pkgs.psi-wait-gate} --name llama-chat-request --psi-max 30 --max-wait-sec 180 --on-exhausted proceed; do
            if [ "$SECONDS" -ge "$deadline" ]; then
              echo "llama-chat-proxy: io pressure never calmed within 1800 s; not cold-loading a model into a storm" >&2
              exit 1
            fi
            # An exhausted gate returns non-zero only in refuse mode; without
            # this the bridge would spin the gate for the whole deadline.
            sleep 15
          done
        fi
      '';
      bridgeConn = pkgs.writeShellApplication {
        name = "llama-chat-proxy-conn";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.curl
          pkgs.gnugrep
          pkgs.jq
          pkgs.psi-wait-gate
        ];
        text = ''
            host="${cfg.host}"
            port="${toString cfg.backendPort}"
            deadline=$((SECONDS + 1800))
            until (exec 3<>"/dev/tcp/$host/$port") 2>/dev/null; do
              if [ "$SECONDS" -ge "$deadline" ]; then
                echo "llama-chat-proxy: backend $host:$port not reachable within 1800 s (psi-wait-gate holding a cold load?)" >&2
                exit 1
              fi
              sleep 1
            done
          ${bridgeGate}
            exec ${lib.getExe' pkgs.socat "socat"} - "TCP:$host:$port"
        '';
      };

      # Idle TTL (llama-vlm pattern, freeze-#56 legs): stop the backend
      # after cfg.keepAlive with NO traffic. Traffic signal = per-connection
      # bridge units — every real client connection spawns one (Accept=true),
      # so a live bridge OR any bridge journal line inside the keepAlive
      # window counts as activity; a held-open HTTP keep-alive pool
      # connection (ai-meter) keeps the model resident by design.
      idleCheck = pkgs.writeShellApplication {
        name = "llama-chat-idle-check";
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
          systemctl reset-failed 'llama-chat@*.service' 2>/dev/null || true
          if ! systemctl is-active --quiet llama-chat.service; then
            exit 0
          fi
          # Live per-connection bridges = active traffic; also the only
          # reliable cold-load guard (no request is served before the first
          # bridge dials in).
          if systemctl list-units 'llama-chat@*.service' --state=active --no-legend 2>/dev/null | grep -q .; then
            exit 0
          fi
          now_us=$(awk '{printf "%d", $1 * 1000000}' /proc/uptime)
          active_us=$(systemctl show llama-chat.service -p ActiveEnterTimestampMonotonic --value) || true
          if [ -z "$active_us" ] || [ $((now_us - active_us)) -lt 600000000 ]; then
            exit 0
          fi
          # Freeze-#56 fallback leg (llama-vlm): short probes start AND
          # finish a bridge between two idle-check runs, yet every probe IS
          # traffic — any bridge-unit journal line inside the window counts.
          # Indexed by message id (see _llama-idle-activity.nix): a unit glob
          # here read gigabytes of journal on every run and was the io storm.
          if ${templateActivity} 'llama-chat@' "${cfg.keepAlive}"; then
            exit 0
          fi
          systemctl stop 'llama-chat@*.service' llama-chat.service
        '';
      };
    in
    {
      options.services.llama-chat = {
        enable = lib.mkEnableOption "llama.cpp chat server (socket-activated, OpenAI-compatible with native tool calls)";

        accelerator = lib.mkOption {
          type = lib.types.enum [
            "cpu"
            "igpu"
          ];
          default = "cpu";
          description = "Where the model runs. cpu: the plain llama.cpp build, MoE experts in page cache (this host's posture 2026-10-05..2026-11-27). igpu: the HIP/ROCm build with every layer resident in GTT on the Strix Halo iGPU.";
        };

        package = lib.mkOption {
          type = lib.types.package;
          default = if onIgpu then rocm.llamaCppHip else pkgs.llama-cpp;
          description = "llama.cpp package. Defaults to the build that matches accelerator; set only to pin a specific build.";
        };

        gpuLayers = lib.mkOption {
          type = lib.types.str;
          default = "all";
          description = "accelerator = \"igpu\" only: the --gpu-layers value (a layer count, \"auto\", or \"all\").";
        };

        loadMode = lib.mkOption {
          type = lib.types.enum [
            "none"
            "mmap"
          ];
          default = "mmap";
          description = ''
            accelerator = "igpu" only: the --load-mode the server loads the
            GGUF with. The cpu posture passes no flag (llama.cpp's `auto`).
            mmap (default): the file stays memory-mapped and
            `--lazy-mode on` is added, so tensors llama.cpp marks lazy are
            read from disk on demand instead of being made resident. The
            default brain's second shard is one such tensor (15.36 GB of its
            43.65 GB), so this is the posture that fits the box: 28.28 GB in
            GTT plus page cache. Measured under the unit-shaped sandbox
            2026-12-11: health in 141 s, 777 tok/s prompt processing on a
            5.6k-token prompt, 28-30 tok/s generation, under a 90 % io-PSI
            storm.
            none: every tensor is read into memory before the port serves,
            the whole file resident. The pin from 2026-11-28 to 2026-12-11;
            on the same brain and day as the mmap figures it took 713 s to
            health under the storm and held 16.7 GB resident in the cgroup
            beside the GTT copy, generation 28-33 tok/s.
          '';
        };

        modelPath = lib.mkOption {
          type = lib.types.str;
          default = "/data/models/llm/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M-00001-of-00002.gguf";
          description = "GGUF to serve: shard 1 of a split file, whose other shards llama.cpp opens by name beside it. Must embed a tool-call chat template.";
        };

        alias = lib.mkOption {
          type = lib.types.str;
          default = "qwen4-35b-a3b-uncensored";
          description = "Model id reported via /v1/models and accepted in API requests; every consumer's model id follows it (inboxclean LLM_MODEL, paperless-gpt, paperless-triage, browser-history, crush's provider line).";
        };

        # The brain reads images: true (the default) means the unit does not
        # start while no projector sits beside modelPath (owner directive
        # 2026-12-21). The file is looked for at every start, because a pure
        # evaluation reads no directory outside the store.
        mmproj = libHelpers.llamaMmproj.option true "the primary model (modelPath)";

        ctxSize = lib.mkOption {
          type = lib.types.int;
          default = 204800;
          description = "Context window per slot, so per conversation (tokens); the iGPU posture sizes the server's total context as slots x ctxSize. Qwen4-35B-A3B is a hybrid recurrent/attention MoE: by the GGUF header's shapes only 10 of 41 layers keep a KV cache (2 kv heads x 256 dim -> ~20 KiB/token), so 200k costs ~4.1 GiB of KV at f16 and about half that at q8_0; native max is 1048576. 200k is ~42x the measured real turn (4.9k tokens), enough for long email threads with tool-call history and for crush's agent loop; crush's plain and thinking lenses take this value as their --context-window, so its auto-compaction starts at 184,800 tokens. Measured in the server's own log on 2026-12-11 at 131072 with q8_0: a 1360 MiB KV buffer (131072 cells, 10 layers), a 63 MiB recurrent state and 625 MiB of compute buffers; 204800 cells is 1.5625x that cell count, so about 2.1 GiB of KV by the same shape (arithmetic, not measured). After any bump read those lines again: llama.cpp's buffer plan decides, not this arithmetic.";
        };

        slots = lib.mkOption {
          type = lib.types.ints.positive;
          default = 1;
          description = ''
            Inference slots on the igpu accelerator (llama.cpp --parallel):
            how many requests are decoded in one batch and how many
            conversations keep their KV context without a swap through the
            host prompt cache. Each slot owns ctxSize tokens of KV cache,
            allocated at load and pinned in GTT: about 2.1 GiB per slot at
            the default ctxSize 204800 with kvCacheType q8_0 (1360 MiB
            measured at 131072, scaled by the cell count), about 4.1 GiB at
            f16, which MemoryMax does not bound. 1 (default)
            serializes every request,
            the posture from 2026-11-28 to 2026-12-11. Only the igpu
            accelerator renders it: on cpu a value other than 1 fails the
            configuration's assertion.
          '';
        };

        thinkingDefault = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = false;
          description = ''
            Server-side default for the template's thinking/reasoning phase.
            false (default): every request starts with thinking OFF — the
            InboxClean turn budget cannot absorb a 600-token think block
            (2026-10-10). Consumers override PER REQUEST with
            `chat_template_kwargs: {"enable_thinking": true}` (llama-server
            accepts it on /v1/chat/completions). true: thinking on by
            default. null: omit the flag and let the template decide.
          '';
        };

        reasoningEfforts = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "low"
            "high"
            "xhigh"
          ];
          description = ''
            Effort levels the brain's chat template renders distinctly,
            lowest first: the Qwen4 template's `reasoning_effort` values.
            The loaded child's /props lists them as
            `chat_template_caps.reasoning_effort_levels` (2026-12-13: low, high,
            xhigh; the same /props lists minimal, medium and max under
            `reasoning_effort_rejected`, and medium answered HTTP 400 live). Only
            the crush rc reads this (the thinking lens that
            platforms/nixos/users/home.nix renders through
            _llama-chat-crush.nix); the server itself takes the level from each
            request.
          '';
        };

        reasoningEffort = lib.mkOption {
          type = lib.types.str;
          default = "high";
          description = "Default effort of the crush thinking lens; must be one of reasoningEfforts.";
        };

        extraArgs = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = ''
            Extra llama-server arguments appended verbatim (shell-quoted).
            For build- or model-specific tuning without a module change.
          '';
        };

        kvCacheType = lib.mkOption {
          type = lib.types.enum [
            "f16"
            "q8_0"
            "q4_0"
          ];
          default = "f16";
          description = ''
            KV cache data type for K and V. f16 (default): no quantization.
            q8_0 halves the KV cache; only worth it at long context, where
            the KV read per token approaches the active-weight read.
          '';
        };

        rocblasHipblaslt = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            accelerator = "igpu" only: export ROCBLAS_USE_HIPBLASLT=1 so
            rocBLAS routes GEMMs through hipBLASLt's gfx1151 kernels.
          '';
        };

        threads = lib.mkOption {
          type = lib.types.int;
          default = 12;
          description = "CPU threads. 12 of 16 cores — leaves headroom for the desktop session instead of pinning everything.";
        };

        memoryMax = lib.mkOption {
          type = lib.types.str;
          default = "64G";
          description = "Memory ceiling of the unit's cgroup. It bounds the CPU-side charge only: on the igpu posture the offloaded weights live in GTT and are NOT charged — the 2026-11-28 soak reported a 5.2 GB cgroup peak while ~27 GB sat in GTT. What IS charged: under loadMode = \"mmap\" the page cache the loader pulls through the mapping (28.4 GB peak, Qwen4 soak 2026-12-11), under \"none\" the CPU-resident tensors (16.7 GB), and on the cpu posture the whole brain (the Qwen4 file is 43.65 GB plus KV and compute buffers). 64G leaves headroom over all three; harden derives MemoryHigh as 80% of it.";
        };

        host = lib.mkOption {
          type = lib.types.str;
          default = "127.0.0.1";
          description = "Bind address - keep loopback only.";
        };

        port = lib.mkOption {
          type = lib.types.port;
          default = ports.llama-chat;
          description = "Public port (served by systemd.sockets.llama-chat, the on-demand activation surface).";
        };

        backendPort = lib.mkOption {
          type = lib.types.port;
          default = ports.llama-chat-backend;
          description = "Private port the llama-server backend binds behind the socat bridge (one proxy hop, llama-vlm pattern).";
        };

        keepAlive = lib.mkOption {
          type = lib.types.str;
          default = "60min";
          description = "Idle TTL: stop the backend after this much time with no bridge traffic. Longer than llama-vlm's because the primary model's reload is the most expensive on the host (the Qwen3.6-era 23.4 GB file read ~110 GB cold; the Qwen4 mmap load reached /health in 141 s on 2026-12-11).";
        };

        router = {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = ''
              Serve a CATALOGUE instead of one GGUF (llama.cpp router mode,
              2026-12-06): one weightless front process owns the backend port
              and spawns a child llama-server for the model a request names.
              /v1/models lists every configured model with its status
              (unloaded/loaded/sleeping) without mapping a single weight.
              false restores the single-model unit (the 2025-11 posture) as a
              rollback path.
            '';
          };
          modelsMax = lib.mkOption {
            type = lib.types.ints.positive;
            default = 1;
            description = ''
              Maximum simultaneously loaded models (LRU unload, llama.cpp
              --models-max). 1 keeps the iGPU posture deterministic: weights
              live in GTT and are NOT charged to MemoryMax (2026-11-28 soak:
              ~27 GB in GTT while the cgroup peaked at 5.2 GB), so the cgroup
              ceiling bounds nothing here — physical RAM and ttm.pages_limit
              are the only real caps.
            '';
          };
          sleepIdleSeconds = lib.mkOption {
            type = lib.types.ints.positive;
            default = 3600;
            description = ''
              Unload the loaded model after this many seconds without
              inference (llama.cpp --sleep-idle-seconds). /health, /props,
              /v1/models and /metrics do NOT reset the timer, so no probe can
              keep the weights resident. The next request reloads them (measured
              reload from sleep 5.9 s for a 0.5B model; a multi-GB brain pays
              a full cold load). 3600 = the keepAlive default, i.e. no change
              to how long weights stay resident.
            '';
          };
          cacheDir = lib.mkOption {
            type = lib.types.str;
            default = "/var/lib/llama-chat";
            description = ''
              LLAMA_CACHE for the router, created as the unit's StateDirectory.
              It must stay a private, EMPTY directory: the router also
              publishes every model in the default cache (measured: 9
              previously downloaded GGUFs appeared next to the curated
              presets, each one loadable by anything that can reach the
              socket).
            '';
          };
          models = lib.mkOption {
            type = lib.types.attrsOf (
              lib.types.submodule {
                options = {
                  path = lib.mkOption {
                    type = lib.types.str;
                    description = "Absolute path to the GGUF. Costs nothing until a request names this model id.";
                  };
                  ctxSize = lib.mkOption {
                    type = lib.types.int;
                    default = 8192;
                    description = "Per-model context (preset key `c`). Pinning it keeps the router's load measurement at that context instead of letting --fit pick the largest that fits.";
                  };
                  # A catalogue model is served text-only without a projector
                  # (null); `mmproj` in `preset` is refused: a path there is
                  # not checked, and a child whose projector is missing fails
                  # every request.
                  mmproj = libHelpers.llamaMmproj.option null "this catalogue model (path)";
                  preset = lib.mkOption {
                    type = lib.types.attrsOf (
                      lib.types.oneOf [
                        lib.types.bool
                        lib.types.int
                        lib.types.float
                        lib.types.str
                      ]
                    );
                    default = { };
                    description = ''
                      Raw preset keys for this model's INI section: long
                      llama-server option names WITHOUT the leading dashes,
                      e.g. { chat-template-kwargs = "{\"enable_thinking\":false}"; temp = 1.0; }.
                      Format reference: docs/preset.md upstream. The projector
                      is not set here: use the model's `mmproj` option.
                    '';
                  };
                };
              }
            );
            default = { };
            description = ''
              Additional models, id → spec. The attribute name IS the model id
              reported by /v1/models and named in requests. One entry is the
              whole cost of adding a model: no unit restart, no second port,
              no memory until it is asked for.
            '';
          };
        };

        user = lib.mkOption {
          type = lib.types.str;
          default = primaryUser;
          description = "User to run the service as.";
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
              assertion = cfg.host == "127.0.0.1" || cfg.host == "::1";
              message = "services.llama-chat.host must be loopback. Expose via reverse proxy if you need remote access.";
            }
            {
              # modelPresets joins with `//`, which keeps the LEFT side on a key
              # collision: an extra model reusing cfg.alias would silently never
              # be published, and InboxClean's LLM_MODEL would point at the wrong
              # weights.
              assertion = !(builtins.hasAttr cfg.alias cfg.router.models);
              message = "services.llama-chat.router.models must not reuse the primary model id (${cfg.alias}) — it is the id InboxClean's LLM_MODEL and crush's provider model name point at.";
            }
            {
              assertion = lib.all (m: lib.hasPrefix "/" m.path) (lib.attrValues cfg.router.models);
              message = "services.llama-chat.router.models.*.path must be absolute: the router resolves relative paths against the unit's working directory, not the model tree.";
            }
            {
              assertion = lib.all (id: id != "") (lib.attrNames cfg.router.models);
              message = "services.llama-chat.router.models attribute names are the /v1/models ids and must be non-empty.";
            }
            {
              # the cpu posture renders no --parallel: reject a slot count there instead of ignoring it
              assertion = onIgpu || cfg.slots == 1;
              message = "services.llama-chat.slots applies to accelerator = \"igpu\" only; the cpu posture keeps llama.cpp's default slot count.";
            }
            {
              # crush sends the lens's default level in every request; a level
              # the template does not list is an HTTP 400 on each of them, and
              # a record with a default effort but no levels is not one crush
              # reasons with.
              assertion = cfg.reasoningEfforts != [ ] && builtins.elem cfg.reasoningEffort cfg.reasoningEfforts;
              message = "services.llama-chat.reasoningEffort (${cfg.reasoningEffort}) must be one of the non-empty services.llama-chat.reasoningEfforts (${
                if cfg.reasoningEfforts == [ ] then "[] (empty)" else toString cfg.reasoningEfforts
              }): the crush thinking lens declares exactly these levels and sends that effort in every request.";
            }
          ]
          # What an evaluation can see of a wrong projector setting: a
          # relative path and a path a command line would split, always; a
          # file that is not there only for a model inside the store (a
          # pure evaluation sees nothing under /data; the unit's start
          # script checks there: lib/llama-mmproj.nix).
          ++ libHelpers.llamaMmproj.assertions "services.llama-chat.mmproj" cfg.modelPath cfg.mmproj
          ++ lib.concatLists (
            lib.mapAttrsToList (
              id: m:
              libHelpers.llamaMmproj.assertions "services.llama-chat.router.models.\"${id}\".mmproj" m.path
                m.mmproj
            ) cfg.router.models
          )
          ++ [
            {
              # A projector in a raw preset key skips the check of the mmproj
              # option, and the start script leaves an existing key alone.
              assertion = lib.all (m: !(m.preset ? mmproj)) (lib.attrValues cfg.router.models);
              message = "services.llama-chat.router.models.*.preset must not carry a mmproj key: set the model's mmproj option, which is checked at the unit's start.";
            }
            {
              # The router drops an inherited --mmproj from every child (a
              # preset must name its own), so a projector on the router's
              # command line would mount nothing while reading as mounted.
              assertion =
                !builtins.any (
                  a: a == "--mmproj" || a == "-mm" || lib.hasPrefix "--mmproj" a || a == "--no-mmproj"
                ) cfg.extraArgs;
              message = "services.llama-chat.extraArgs must not carry a projector flag: the router strips it from every child. Set each model's mmproj option instead.";
            }
          ];

          systemd.services.llama-chat = {
            description = "llama.cpp chat server (${cfg.alias}${
              if cfg.router.enable then " + router catalogue" else ""
            }, ${if onIgpu then "iGPU" else "CPU"}, native tool calls — backend, socket-activated)";
            # ON-DEMAND (2026-11-18, freeze-41 item 30): deliberately NOT
            # wantedBy anything — the public socket owns activation. History:
            # the always-on posture rode late-applications.target (itself the
            # 2026-10-26 fix for the 2026-10-17 boot-transaction load), and its
            # boot-time cold page-in was the freeze #40/#43 storm seed. The
            # per-connection bridge (llama-chat@.service) wants+after this
            # unit, so first client traffic starts the load; the psi-wait-gate
            # below holds it out of IO storms; the idle TTL unloads it after
            # cfg.keepAlive quiet.
            # NO network-online.target (owner catch 2026-10-17): loopback-only
            # binder (host assertion) + local GGUF + loopback probe — `lo` is
            # up before multi-user on every boot (redis/postgres bind loopback
            # with no network gating).
            # Only the PRIMARY GGUF is a start condition. InboxClean's brain
            # must not go dark because a secondary catalogue entry was deleted
            # to reclaim disk: the router still lists an extra whose file is
            # gone, and only a request naming it fails (the start contract
            # checks the listing, not the bytes).
            unitConfig.ConditionPathExists = cfg.modelPath;

            # ROCm runtime env for the HIP build — the llama-rag unit shape:
            # the HSA vars plus the path of the dlopen'ed ROCm libs.
            environment = lib.mkMerge [
              (lib.mkIf onIgpu (
                lib.mkMerge [
                  rocm.env
                  {
                    LD_LIBRARY_PATH = rocm.makeLdLibraryPath lib;
                  }
                  (lib.mkIf cfg.rocblasHipblaslt { ROCBLAS_USE_HIPBLASLT = "1"; })
                ]
              ))
              (lib.mkIf cfg.router.enable {
                LLAMA_CACHE = cfg.router.cacheDir;
              })
            ];

            serviceConfig = lib.mkMerge (
              [
                {
                  Type = "exec";
                  User = cfg.user;
                  Group = cfg.group;
                  Restart = "on-failure";
                  RestartSec = "10";
                  # Crash-loop backoff (2026-11-14, the flm ×5 SIGABRT pile-driver
                  # class; documented OOM→restart→re-OOM loop 2026-11-02): a fixed
                  # RestartSec=10 lets a crash-loop re-fire the FULL primary model
                  # load every 10s under an IO storm. RestartSteps raises the
                  # delay exponentially (10s→…→15min cap) over 5 consecutive
                  # restarts; a stable run resets the step counter. Matches the
                  # fastflowlm / llama-vlm / llama-rag 5-step/15min pattern; no
                  # RestartRandomizedDelaySec jitter to keep restart timing
                  # deterministic for probes (same choice flm/vlm/rag made).
                  RestartSteps = 5;
                  RestartMaxDelaySec = "15min";
                  OOMScoreAdjust = 300;
                  # Quota matches threads (12 of 16 cores): threads share the CPU
                  # time the quota grants, so a 400% quota would silently quarter
                  # the measured ~17 tok/s interactive throughput.
                  CPUQuota = "1200%";
                  # psi-wait-gate (M10.3 pattern, llama-vlm form): holds the
                  # primary GGUF's cold load until io-PSI calms — the freeze
                  # #40/#43 class was exactly a cold load landing inside an IO
                  # storm. --on-exhausted refuse (freeze #56): an exhausted
                  # proceed admitted a 9 G read 7 s before that cut; exhaustion
                  # fails the unit, restart backoff retries, bridges keep
                  # queuing in the socket backlog. 15-min gate.
                  # psi-wait-gate: guards the cold page-in at start in the
                  # single-model posture. In the ROUTER posture the router maps
                  # nothing at start, so the same gate lives in the bridge, in
                  # front of the request that can spawn a load.
                  ExecStartPre =
                    if cfg.router.enable then
                      # The preset the router loads: the template with each
                      # model's projector added (mmprojLib above). Runs as the
                      # service user, so a projector it accepts is one the
                      # router can read.
                      "${lib.getExe presetStart} ${modelsRuntimeIni}"
                    else
                      "${lib.getExe pkgs.psi-wait-gate} --name llama-chat --psi-max 30 --max-wait-sec 900 --on-exhausted refuse";
                  # Single-model: gate budget (15 min) + cold page-in + probe
                  # budget below (the Qwen3.6-era 23.4 GB load measured ~8.3 min
                  # cold under concurrent IO). Router: /health and the catalogue
                  # answer in seconds; the cold load happens inside a client
                  # request.
                  TimeoutStartSec = if cfg.router.enable then "5min" else "35min";
                  TimeoutStopSec = "2min";
                  ExecStart = execStart;
                  # LLAMA_CACHE must exist and be writable before the router
                  # scans it; StateDirectory creates and owns it.
                  StateDirectory = lib.mkIf cfg.router.enable "llama-chat";
                  # /run/llama-chat holds the preset ExecStartPre writes; it
                  # goes when the unit stops.
                  RuntimeDirectory = lib.mkIf cfg.router.enable modelsRuntimeDir;
                  # Start contract (2026-10-08, same doctrine as the daemon
                  # socket contract): "started" means /health serves 200, not
                  # just that execve succeeded. llama-server binds its listener
                  # early and 503s while the model loads, so -f +
                  # --retry-all-errors retries through the whole load; a load
                  # that wedges (freeze-#5 class) FAILS the unit and
                  # Restart=on-failure heals instead of active-but-dead.
                  # 400 retries (~13min at 2s/iter, attempts return instantly
                  # while 503ing) keeps the probe budget inside the 15min
                  # TimeoutStartSec: 240 exhausted at exactly 8min on the
                  # 2026-10-12 boot (page-in starved by the IO storm), wasting
                  # the 8min load and forcing a full remap on the restart.
                  ExecStartPost =
                    if cfg.router.enable then
                      "${lib.getExe routerStartContract}"
                    else
                      "${lib.getExe pkgs.curl} -sf --max-time 3 --retry 400 --retry-delay 2 --retry-all-errors http://${cfg.host}:${toString cfg.backendPort}/health";
                }
                # harden derives MemoryHigh (the throttle watermark) as 80% of
                # the MemoryMax ARGUMENT — calling `harden {}` bare merges its
                # phantom 512M default: the standalone MemoryMax won at 32G but
                # MemoryHigh stayed at 410M and strangled the first deployment
                # (443 MB peak, 10.7 GB swapped, 1h53m stuck load; a 16-token
                # reply timed out at 45s with 46k throttle events). The ceiling
                # MUST flow into harden so both watermarks agree.
                (harden { MemoryMax = cfg.memoryMax; })
                # BE/5 (heavyDB tier, session row 8): user-facing inference —
                # ahead of the BE/6 background daemons (rag/enrichers), behind
                # desktop BE/3. Only shapes the cold-load window + steady-state
                # checkpoint writes; serving itself is anon-memory (KV cache),
                # barely any IO.
                ioTier.heavyDB
              ]
              ++ lib.optionals onIgpu [
                # GPU device access (llama-rag unit shape): the render group
                # owns /dev/kfd and /dev/dri/renderD128, and the strict device
                # cgroup keeps libdrm's device enumeration away from the NPU
                # node (lib/rocm.nix deviceCgroup).
                rocm.deviceCgroup
                {
                  SupplementaryGroups = [ "render" ];
                }
              ]
            );

            startLimitBurst = 5;
            startLimitIntervalSec = 300;
          };

          # Public activation surface (llama-vlm pattern): Accept=true —
          # every client connection spawns one llama-chat@<conn>.service
          # bridge that dials the backend. Template name MUST match the
          # socket name (systemd 261 naming rule).
          systemd.sockets.llama-chat = {
            description = "llama.cpp chat server '${cfg.alias}' (public socket, on-demand)";
            wantedBy = [ "sockets.target" ];
            listenStreams = [ "${cfg.host}:${toString cfg.port}" ];
            socketConfig = {
              Accept = true;
              # Raised from 4 on 2026-12-06 (maxConnections=64, systemd's own
              # default): the old "4 bridges cap the pipeline below
              # llama-server's 4 slots, the rest queue in the backlog, never
              # refused" premise was TRUE only while a bridge dialled the
              # backend immediately and exited with the connection. Router
              # mode put a BLOCKING psi-wait-gate in front of that dial, so a
              # bridge now lives for as long as the gate waits (up to 1800 s):
              # four queued clients exhausted the socket and every further
              # connection was RESET by systemd, which is exactly the 502 the
              # 2026-12-06 deploy's own smoke caught on llama.home.lan (live:
              # MaxConnections=4, NConnections=4, RefusedConnections climbing,
              # io PSI some avg10 85-90 %). Queued bridges are cheap asleep
              # bash/socat processes, so let them queue instead of refusing.
              MaxConnections = 64;
            };
          };

          # Per-connection bridge — template name MUST match the socket
          # (systemd 261). The "llama-chat@" template and the plain
          # "llama-chat" backend never collide as unit names.
          systemd.services."llama-chat@" = {
            description = "llama-chat per-connection proxy: client fd ↔ backend TCP";
            after = [ "llama-chat.service" ];
            wants = [ "llama-chat.service" ];
            serviceConfig = lib.mkMerge [
              {
                Type = "exec";
                ExecStart = "${bridgeConn}/bin/llama-chat-proxy-conn";
                StandardInput = "socket";
                StandardOutput = "socket";
                StandardError = "journal";
                # socat bridge exits 143 on any planned stop (idle TTL, unit
                # churn, memory-guard sacrifice, shutdown) — without this
                # every planned stop parks the bridge FAILED and exit-4s a
                # deploy running at that moment (fastflowlm 2026-10-07 class).
                # Per-connection bridges are stateless; the socket re-spawns
                # them per client.
                SuccessExitStatus = [ 143 ];
              }
              (harden { MemoryMax = "64M"; })
            ];
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
          };

          systemd.services.llama-chat-idle = {
            description = "Stop llama-chat backend after idle TTL expires";
            serviceConfig = {
              Type = "oneshot";
              ExecStart = "${idleCheck}/bin/llama-chat-idle-check";
            };
          };

          systemd.timers.llama-chat-idle = {
            description = "Probe llama-chat idle state every 5 minutes";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "5min";
              OnUnitActiveSec = "5min";
              AccuracySec = "1min";
            };
          };

          # Port hygiene: the private backend port joins the audit allowlist
          # beside the registry-covered public port (llama-vlm does the same
          # for its hop). KEY-guarded at the config shape below — a VALUE-side
          # lib.optionalAttrs still defines the option path and throws on
          # evals (VM tests) that never import gatus-coverage-audit (the
          # 2026-11-19 deploy battery catch).

          # Service-integration registry entry: loopback-only daemon exposed
          # via the Layer 2 vHost (https://llama.<domain>) — llama-server's
          # built-in web UI (/) + OpenAI API (/v1) behind oauth2-proxy
          # forward-auth for external clients, LAN bypass; the loopback-bind
          # assertion above still holds (Caddy proxies to the PUBLIC SOCKET,
          # the port never binds externally — external requests activate the
          # backend on demand like loopback ones).
          # NO gatus check + monitored = false (2026-11-18, on-demand posture):
          # an active /health probe is a cold-load treadmill — every probe
          # spawns a bridge, starts the backend, reloads the primary model after
          # the idle TTL (the freeze-#56 visionreviewd class, but at 60 s gatus
          # cadence it would be PERMANENT residency). Wedge detection moves
          # to: the ExecStartPost start contract (a wedged load FAILS the
          # unit, restart backoff heals) + the idle TTL (a wedged serving
          # process stops logging traffic and gets stopped) + consumer-side
          # alerting (ai-meter upstream 502s).
          services.integration = lib.optionalAttrs (options ? services.integration) {
            llama-chat = {
              inherit (cfg)
                enable
                port
                ;
              subdomain = "llama";
              vHost.layer = "protected";
              # A tile probe must never wake the backend (2026-11-28: the
              # dashboard's 30 s probe to `/` started a bridge every sweep,
              # which the idle check counts as traffic — the 60-min TTL
              # never fired and the model was permanently resident).
              vHost.probePaths = [ "/healthz" ];
              monitored = false;
              checks = [ ];
              homepage = {
                name = "llama.cpp Chat";
                group = "AI";
                description = "${cfg.alias} brain — OpenAI-compatible, native tool calls (on-demand: first request may wait for the model load)";
                # ggml-org/llama-brand logo/png/app/pwa/pwa-512x512-light.png
                # (the mark on its light ground, readable on both themes).
                icon = "llama-cpp.png";
                iconFile = ../../../assets/llama-cpp-logo.png;
                # Probe the Caddy-answered path, not the model: the dot means
                # "the vHost is up", not "the model is warm".
                checkUrl = "https://llama.${config.networking.domain}/healthz";
              };
            };
          };
        })
        # KEY-guarded (not value-guarded): defining services.gatus-coverage-audit
        # unconditionally throws on evals (VM tests) that never import the
        # audit module — the 2026-11-19 deploy battery catch. The public
        # port rides the integration registry; only the private backend hop
        # needs the allowlist entry (llama-vlm does the same for its hop).
        (lib.mkIf cfg.enable (
          lib.optionalAttrs (options ? services.gatus-coverage-audit) {
            services.gatus-coverage-audit.allowPorts = [
              cfg.port
              cfg.backendPort
            ];
          }
        ))
      ];
    };
}
