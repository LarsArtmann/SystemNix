# ai-stack — ROCm llama.cpp + AI tooling on PATH

> Layer: `modules/nixos/services/ai-stack.nix` · No unit: packages, wrappers, session env and PAM limits only — nothing starts, listens, or gets probed · Enabled: evo-x2 (`configuration.nix`, `ai-stack.enable = true`)

## What it is

The AI tooling layer of the host: it puts the HIP/ROCm llama.cpp build and
the helper tools on PATH, ships three wrappers that bake in the ROCm
environment, exports the session-level ROCm variables and raises the memlock
limits. It starts no service of its own — the long-running llama.cpp servers
are [llama-chat.md](llama-chat.md) (:8850/:8851) plus llama-rag and
llama-vlm; this module is what makes AD-HOC runs work from any shell. The
llama.cpp derivation is single-sourced in `lib/rocm.nix` (`llamaCppHip`) so
this module's package, the llama-chat iGPU unit and the llama-rag/llama-vlm
servers are the SAME derivation by construction.

Ollama was REMOVED from here 2026-10-12 (owner directive: "bad abstraction
on top of llama.cpp" — service, gatus check, dashboard tile, SigNoz rule,
DMS widget, port 11434 and the ai-models ollama paths are all gone;
`/data/ai/models/ollama` (~15 G) is owner-reclaim residue). Never re-add it.

## What ships

| Name                                      | Kind        | What it does                                                                                                               | How to call it                                            |
| ----------------------------------------- | ----------- | -------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------- |
| llama.cpp HIP build (`llama-cpp-rocwmma`) | package     | `pkgs.llama-cpp.override { rocmSupport = true; }` on the root nixpkgs; `llama-server`, `llama-cli`, … with the HIP backend | bare `llama-server` works (Nix RPATH); prefer the wrapper |
| `llama-server-rocm`                       | wrapper     | bakes `LD_LIBRARY_PATH` (ROCm runtime libs) around `llama-server` so gfx1150 is detected on Strix Halo                     | `llama-server-rocm <llama-server args>`                   |
| `llamacpp-server`                         | wrapper     | ad-hoc personal chat launcher: gemma-4-12B + mmproj + MTP draft on 127.0.0.1:8899, all layers on the iGPU                  | `llamacpp-server [extra llama-server args]`               |
| `gpu-python`                              | wrapper     | runs a command with the ROCm env and the PyTorch allocator cap baked in                                                    | `gpu-python <command> [args...]`                          |
| `tesseract5`, `poppler-utils`             | packages    | OCR and PDF text extraction for AI pipelines                                                                               | as usual                                                  |
| `jupyter`, `python313`                    | packages    | notebooks and the Python 3.13 interpreter                                                                                  | `gpu-python jupyter lab`, `gpu-python python3 x.py`       |
| `rocmEnv`                                 | session env | `HSA_OVERRIDE_GFX_VERSION` + `HSA_ENABLE_SDMA` via `environment.sessionVariables`                                          | automatic in every login shell                            |
| memlock `*` soft + hard `unlimited`       | PAM limits  | `security.pam.loginLimits` — lets ROCm pin host memory (ROCr userptr registration)                                         | automatic                                                 |

## The ROCm environment

Single source: `lib/rocm.nix` returns `env`; ai-stack exports it
(`environment.sessionVariables = rocmEnv`) — the fix for the 136 days where
standalone `llama-server` silently fell back to CPU: the variables existed
only inside services.

| Variable                   | Value                                                                                               | Scope                                                | Why it exists                                                                                                                                   |
| -------------------------- | --------------------------------------------------------------------------------------------------- | ---------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| `HSA_OVERRIDE_GFX_VERSION` | `11.5.1`                                                                                            | session + all three wrappers                         | gfx1150 (RDNA 3.5 / Strix Halo) is NOT officially supported by ROCm; without the override the runtime finds no HIP device and falls back to CPU |
| `HSA_ENABLE_SDMA`          | `0`                                                                                                 | session + all three wrappers                         | avoids SDMA hang bugs on gfx11 APUs                                                                                                             |
| `PYTORCH_CUDA_ALLOC_CONF`  | `per_process_memory_fraction:${GPU_MEM_FRACTION:-0.95}`                                             | `gpu-python` only (NOT session)                      | caps PyTorch's allocator at 95 % of the visible GPU pool (≈ all system RAM, GTT-first); per-call override `GPU_MEM_FRACTION=0.8 gpu-python …`   |
| `LD_LIBRARY_PATH`          | `makeLdLibraryPath`: stdenv cc.lib, zstd, rocm clr/rocminfo/rocrand/rocblas/rocm-runtime/rocm-comgr | baked into `llama-server-rocm` and `gpu-python` only | dlopen'd ROCm runtime libs resolve outside nix-store RPATHs                                                                                     |

The same two HSA variables are consumed elsewhere, all from the same
`lib/rocm.nix`: the llama-chat iGPU unit and the llama-rag / llama-vlm
servers carry them in their unit `environment` (pinned by
`tests/test-llama-{chat,vlm}-accelerator.nix`); `scripts/bench-cold-load.sh`
and `scripts/llama-rag-soak.sh` export them outside nix. A `gfxVersion`
change moves every consumer at once. What the memory physically is (GTT =
system RAM, 1 GiB BIOS floor) is the GPU paragraph of
[AGENTS.md](../../AGENTS.md) — not restated here.

## Wrappers

```sh
# llama-server-rocm
exec env LD_LIBRARY_PATH=<rocm runtime libs> /nix/store/…-llama-cpp/bin/llama-server "$@"

# llamacpp-server (the CAPS defaults are env-overridable)
MODEL=<jan>/llamacpp/models/gemma-4-12B-qat-uncensored-hauhaucs-balanced/Gemma4-12B-QAT-…-Q4_K_M.gguf
PORT=${LLAMACPP_PORT:-8899} HOST=${LLAMACPP_HOST:-127.0.0.1} CTX=${LLAMACPP_CTX:-131072} SLOTS=${LLAMACPP_SLOTS:-1}
exec llama-server-rocm -m "$MODEL" --alias gemma-4-12b-qat-uncensored --mmproj <…-BF16.gguf> \
  --spec-draft-model <mtp-gemma-4-12B-it.gguf> --spec-type draft-mtp --host "$HOST" --port "$PORT" \
  -ngl all -c "$CTX" -np "$SLOTS" --jinja --flash-attn on "$@"

# gpu-python
exec env PYTORCH_CUDA_ALLOC_CONF=… HSA_OVERRIDE_GFX_VERSION=11.5.1 HSA_ENABLE_SDMA=0 \
  LD_LIBRARY_PATH=<rocm runtime libs> "$@"
```

## Operations

**Run an ad-hoc llama server on the iGPU**

```console
$ llamacpp-server                          # gemma-4-12B QAT on 127.0.0.1:8899, weights in GTT
$ curl -s http://127.0.0.1:8899/v1/models  # alias: gemma-4-12b-qat-uncensored
```

- Extra arguments pass through to `llama-server-rocm` (`llamacpp-server --threads 8`).
- Port, host, context and slots are env-overridable
  (`LLAMACPP_{PORT,HOST,CTX,SLOTS}`); the port default is the registry
  entry `llamacpp` = 8899 (`lib/ports.nix`).
- 8899 is DISTINCT from the llama-chat service pair 8850/8851: this launcher
  is crush's `llamacpp` provider endpoint; crush's `llama-chat` provider
  rides :8850 (see [crush.md](crush.md)).
- Verify the GPU is really used: GPUActive in `/proc/meminfo` climbs (GTT,
  see [DOMAIN_LANGUAGE.md](../DOMAIN_LANGUAGE.md)). A CPU fallback means the
  HSA variables did not reach the process (see Traps).

**Run a Python GPU job**

```console
$ gpu-python python3 script.py             # HSA vars + ROCm libs + 0.95 allocator cap
$ GPU_MEM_FRACTION=0.8 gpu-python jupyter lab
```

`gpu-python` with no arguments prints `usage: gpu-python <command>
[args...]` and exits 2 (2026-12-07 review fix: the bare `exec env …` used to
print the whole environment — a silent no-op that looked like it worked).
Notebook scratch belongs in `/data/ai/workspaces` ([ai-models.md](ai-models.md)).

## Traps

- **Never add `overrideAttrs` with `-DGGML_HIP_MFMA=ON`.** A NO-OP on RDNA
  3.5 (MFMA is CDNA-only; Strix Halo uses WMMA, always on via `__gfx1150__`
  builtins) that only changes the store hash: 30+ min source builds on every
  nixpkgs bump instead of the binary cache. Removed 2026-08-02; the module
  header carries the rationale.
- **A systemd unit does NOT inherit the session variables.** `rocmEnv`
  reaches login shells only; the llama-chat/rag/vlm units carry their own
  `environment` from the same `lib/rocm.nix`. A new unit pointing at bare
  `llama-server` without them silently falls back to CPU.
- **GTT residency is invisible to the cgroup** and shows as GPUActive in
  `/proc/meminfo` — not charged to the allocating unit's `MemoryMax`. See
  the GPU paragraph of [AGENTS.md](../../AGENTS.md).
- **The launcher's three GGUFs are hardcoded under the jan tree**
  (`services.ai-models.paths.jan`; the literal `/data/ai/models/jan` fallback
  keeps the module evaluable without ai-models — UNEXERCISED on evo-x2, per
  the [2026-12-07 review](../status/2026-12-07_11-09_ai-modules-review-catalog-vhost-lie-mint-writeshallapplication-path-coercion-eval-crash-status-self-review.md)).
  Nothing downloads them; a missing file fails the exec.
- **Nothing here is a service**: no gatus check, no dashboard tile, no
  probe. A broken wrapper shows up only when someone runs it.
- **The 2026-12-07 review corrections** (honest `rocmSupport` binding, the `paths.jan` root,
  `gpu-python` usage guard, port from `ports.llamacpp`) are live since generation 1042
  (switched 2026-12-07 21:58; `/run/current-system/sw/bin/llamacpp-server` renders
  `PORT="${LLAMACPP_PORT:-8899}"` from the registry).
