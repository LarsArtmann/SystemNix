# AI stack: llama.cpp (ROCm wrappers), AI tooling
# Ollama was REMOVED 2026-10-12 (owner directive: "bad abstraction on top
# of llama.cpp") — service, gatus check, dashboard tile, SigNoz rule,
# Quickshell DMS widget, port 11434, and the ai-models ollama paths are all
# gone; /data/ai/models/ollama (~15 G) is owner-reclaim residue.
_: {
  flake.nixosModules.ai-stack =
    {
      pkgs,
      config,
      lib,
      options,
      ...
    }:
    let
      inherit (import ../../../lib/default.nix lib) rocm;

      rocmSupport = rocm { inherit pkgs; };
      rocmEnv = rocmSupport.env;

      # Jan's model root is owned by ai-models; the fallback keeps this module
      # evaluable on a host that imports it without ai-models.
      janModels =
        if options ? services.ai-models then
          config.services.ai-models.paths.jan
        else
          "/data/ai/models/jan";

      # ============================================================================
      # IMPORTANT: Do NOT add overrideAttrs with -DGGML_HIP_MFMA=ON here.
      # It is a NO-OP on RDNA 3.5 (gfx1150 / Strix Halo) and only changes the
      # store hash, defeating binary caching for a ~30 min source build every time.
      #
      # Why it's a no-op:
      #   1. GGML_HIP_MMQ_MFMA defaults to ON in upstream CMake already.
      #   2. It only controls CDNA (MI100/200/300/350 datacenter GPUs), NOT RDNA.
      #   3. Strix Halo (gfx1150) is RDNA 3.5 — uses WMMA (always enabled via
      #      compiler builtins __gfx1150__), NOT MFMA. The MFMA code paths are
      #      compiled out by the architecture guard `#if defined(CDNA)`.
      #   4. nixpkgs does not pass -DGGML_HIP_MMQ_MFMA=OFF, so the upstream
      #      default (ON) already applies — no override needed.
      #
      # Adding the flag previously caused 30+ minutes of unnecessary local builds
      # on EVERY nixpkgs bump because the changed derivation hash never matches
      # cache.nixos.org. Removed 2026-08-02 after verifying the flag has zero
      # effect on this hardware.
      #
      # Single-sourced in lib/rocm.nix (2026-11-28) so the llama-chat iGPU unit
      # and this system package are the same derivation by construction.
      # ============================================================================
      llama-cpp-rocwmma = rocmSupport.llamaCppHip;

      cfg = config.services.ai-stack;
    in
    {
      options.services.ai-stack = {
        enable = lib.mkEnableOption "AI inference stack — llama.cpp, gpu-python, AI tooling" // {
          default = false;
        };
      };

      config = lib.mkIf cfg.enable {
        security.pam.loginLimits = [
          {
            domain = "*";
            type = "hard";
            item = "memlock";
            value = "unlimited";
          }
          {
            domain = "*";
            type = "soft";
            item = "memlock";
            value = "unlimited";
          }
        ];

        environment.systemPackages = [
          llama-cpp-rocwmma
          pkgs.tesseract5
          pkgs.poppler-utils
          pkgs.jupyter
          pkgs.python313
          (pkgs.writeShellApplication {
            name = "gpu-python";
            runtimeInputs = [ pkgs.coreutils ];
            text = ''
              if [ "$#" -eq 0 ]; then
                printf 'usage: gpu-python <command> [args...]\n' >&2
                exit 2
              fi
              exec env \
                PYTORCH_CUDA_ALLOC_CONF="per_process_memory_fraction:''${GPU_MEM_FRACTION:-0.95}" \
                HSA_OVERRIDE_GFX_VERSION=${rocmEnv.HSA_OVERRIDE_GFX_VERSION} \
                HSA_ENABLE_SDMA=${rocmEnv.HSA_ENABLE_SDMA} \
                LD_LIBRARY_PATH="${rocmSupport.makeLdLibraryPath lib}" \
                "''${@}"
            '';
          })
          # Wrapper that bakes in LD_LIBRARY_PATH for ROCm runtime libs so the
          # standalone llama.cpp server can use the GPU on Strix Halo. With the
          # 1 GiB BIOS carveout (the board's floor, GTT-first, 2026-09-05) model
          # weights land in GTT (= system RAM) — amdgpu migrates/falls back automatically. Without
          # this + the session-level HSA env vars below, llama-server cannot
          # detect gfx1150 and falls back to CPU — zero GPU usage.
          (pkgs.writeShellApplication {
            name = "llama-server-rocm";
            runtimeInputs = [ pkgs.coreutils ];
            text = ''
              exec env \
                LD_LIBRARY_PATH="${rocmSupport.makeLdLibraryPath lib}" \
                ${lib.getExe' llama-cpp-rocwmma "llama-server"} \
                "''${@}"
            '';
          })
          # Ad-hoc personal chat server launcher (the crush `llamacpp` provider
          # on 127.0.0.1:8899). Nixified 2026-09-16 from the hand-rolled
          # ~/.local/bin/llamacpp-server: routes through llama-server-rocm
          # (GTT-first gfx1150 detection) instead of the bare binary.
          (pkgs.writeShellApplication {
            name = "llamacpp-server";
            runtimeInputs = [ pkgs.coreutils ];
            text = ''
              MODEL_DIR="${janModels}/llamacpp/models/gemma-4-12B-qat-uncensored-hauhaucs-balanced"
              MODEL="''${MODEL_DIR}/Gemma4-12B-QAT-Uncensored-HauhauCS-Balanced-Q4_K_M.gguf"
              MMPROJ="''${MODEL_DIR}/mmproj-Gemma4-12B-QAT-Uncensored-HauhauCS-Balanced-BF16.gguf"
              MTP="''${MODEL_DIR}/mtp-gemma-4-12B-it.gguf"
              PORT="''${LLAMACPP_PORT:-8899}"
              HOST="''${LLAMACPP_HOST:-127.0.0.1}"
              CTX="''${LLAMACPP_CTX:-131072}"
              SLOTS="''${LLAMACPP_SLOTS:-1}"

              exec llama-server-rocm \
                -m "$MODEL" \
                --alias "gemma-4-12b-qat-uncensored" \
                --mmproj "$MMPROJ" \
                --spec-draft-model "$MTP" \
                --spec-type draft-mtp \
                --host "$HOST" \
                --port "$PORT" \
                -ngl all \
                -c "$CTX" \
                -np "$SLOTS" \
                --jinja \
                --flash-attn on \
                "''${@}"
            '';
          })
        ];

        # ROCm compute env vars at session level so ANY ROCm application
        # (llama-server, hipblas-bench, custom HIP code) launched from an
        # interactive shell detects the gfx1150 GPU. Without HSA_OVERRIDE_GFX_VERSION,
        # ROCm does not officially support gfx1150 (RDNA 3.5 / Strix Halo) and
        # silently falls back to CPU — the GTT-backed GPU (1 GiB carveout +
        # system-RAM GTT) stays unused.
        # HSA_ENABLE_SDMA=0 avoids SDMA hang bugs on gfx11 APUs.
        environment.sessionVariables = rocmEnv;
      };
    };
}
