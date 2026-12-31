# ai-models — the `/data/ai` model-tree owner: directories and env vars, nothing else

> Layer: `modules/nixos/services/ai-models.nix` · No unit: tmpfiles rules + session env only — nothing starts, listens, or gets probed · Enabled: evo-x2 (`configuration.nix`, `ai-models.enable = true`)

## What it is

One module that owns the AI model directories on the host: it declares the
`services.ai-models.paths` attrset (12 paths derived from `baseDir`), creates
every one of them at boot via tmpfiles (`d <path> 0755 lars users -`, through
`mkStateDir` in `lib/default.nix`), and exports the Hugging Face / llama.cpp
session variables. It creates EMPTY directories — it downloads nothing, runs
nothing, and has no backup leg of its own. Every AI service on evo-x2 points
into this tree; this module is the only thing that guarantees the directories
exist.

The 2026-12-07 review reshaped it ([report](../status/2026-12-07_11-09_ai-modules-review-catalog-vhost-lie-mint-writeshallapplication-path-coercion-eval-crash-status-self-review.md), §a.1): the redundant
`mkEnableOption // { default = false; }` was dropped; `paths` gained
`readOnly = true` so an override throws at eval instead of pointing consumers
at a tree no tmpfiles rule creates; the tmpfiles list became single-sourced
from `lib.attrValues cfg.paths` (before, a hand-written list could miss a new
`paths` entry — a silent split brain where the dir never existed); and
`HF_HUB_CACHE` joined the exported variables.

## Paths

All directories are owned `lars:users`, mode `0755` (user/group come from the
`user`/`group` options, `user` defaulting to `users.primaryUser` = `lars`).

| Path                                      | Who writes it                                                                                                                               | Declared by                       |
| ----------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------- |
| `/data/ai`                                | — (parent)                                                                                                                                  | tmpfiles literal                  |
| `/data/ai/models`                         | — (parent)                                                                                                                                  | tmpfiles literal                  |
| `/data/ai/cache`                          | — (parent)                                                                                                                                  | tmpfiles literal                  |
| `/data/ai/models/gguf`                    | `llama-rag-model-fetch` oneshot (bge-m3, bge-reranker GGUFs); read by llama-rag's servers                                                   | `paths.gguf` + `LLAMA_MODEL_PATH` |
| `/data/ai/models/whisper`                 | nothing in-tree — reserved                                                                                                                  | `paths.whisper`                   |
| `/data/ai/models/jan`                     | the Jan app (`data_folder`, see [jan.md](jan.md)) incl. its auto-updating llama.cpp engines; GGUFs read by llama-chat/vlm                   | `paths.jan`                       |
| `/data/ai/models/vision`                  | nothing in-tree — reserved                                                                                                                  | `paths.vision`                    |
| `/data/ai/models/image`                   | nothing in-tree — reserved                                                                                                                  | `paths.image`                     |
| `/data/ai/models/embeddings`              | nothing in-tree — reserved (llama-rag embeddings actually live under `gguf`)                                                                | `paths.embeddings`                |
| `/data/ai/models/tts`                     | nothing in-tree — reserved                                                                                                                  | `paths.tts`                       |
| `/data/ai/models/fastflowlm`              | the FastFlowLM runtime (mmap'd model dir) — service currently OFF on evo-x2 (`fastflowlm.enable = false`)                                   | `paths.fastflowlm`                |
| `/data/ai/cache/huggingface`              | HF-honoring tools via `HF_HOME`                                                                                                             | `paths.huggingface`               |
| `/data/ai/cache/huggingface/hub`          | HF downloads via `HF_HUB_CACHE`/`HUGGINGFACE_HUB_CACHE`; the caption model removed on 2026-12-13 still sits here (9.9 GB, nothing loads it) | `paths.huggingface-hub`           |
| `/data/ai/cache/huggingface/transformers` | tools still honoring the deprecated `TRANSFORMERS_CACHE`                                                                                    | `paths.huggingface-transformers`  |
| `/data/ai/workspaces`                     | notebook/agent scratch (jupyter, gpu-python) — no in-tree path reference                                                                    | `paths.workspaces`                |

Env vars exported (`environment.sessionVariables`): `HF_HOME`, `HF_HUB_CACHE`,
`HUGGINGFACE_HUB_CACHE` (legacy alias, same value), `TRANSFORMERS_CACHE`
(deprecated upstream, same value), `LLAMA_MODEL_PATH` (→ the gguf dir).

## Consumers

| Consumer                                          | How it points into the tree                                                                                                                                   |
| ------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `modules/nixos/services/ai-stack.nix` (janModels) | the ONLY code reader of the option: `options ? services.ai-models` guard → `config.services.ai-models.paths.jan`, else literal `/data/ai/models/jan` fallback |
| `platforms/nixos/system/configuration.nix`        | `ai-models.enable = true` (the module ships in every host via the auto-import of `modules/nixos/services`)                                                    |
| `modules/nixos/services/llama-rag.nix`            | by literal: `modelDir` default `/data/ai/models/gguf` (the `paths.gguf` value by another name)                                                                |
| `modules/nixos/services/fastflowlm.nix`           | by literal: `modelPath` default `/data/ai/models/fastflowlm`                                                                                                  |
| `modules/nixos/services/llama-chat.nix`           | by literal: `modelPath` default deep in the jan tree (see [llama-chat.md](llama-chat.md))                                                                     |
| `platforms/nixos/system/configuration.nix` (vlm)  | by literal: the llama-vlm model (e4b) under the jan tree; the caption model it named under the HF hub snapshot path was dropped on 2026-12-13                 |
| `platforms/nixos/users/home.nix`                  | by literal: the Jan data-link activation (`JAN_TARGET=/data/ai/models/jan`)                                                                                   |
| `platforms/nixos/system/backup.nix`               | borg excludes `/data/ai/models` + `/data/ai/cache` as re-pullable weights                                                                                     |
| `modules/nixos/services/system-health.nix`        | alert prose names `/data/ai/models/fastflowlm`                                                                                                                |

The literals are deliberate debt, not an accident: re-pointing llama-rag,
fastflowlm and llama-chat at `services.ai-models.paths` is queued (item 13 in the
[follow-up report](../status/2026-12-07_15-14_ai-review-follow-up-dead-guard-per-site-fixes-journal-glob-cap-check-gated-gatus-backslash-coedit-self-lit-eval-fuse-guard-sim-broken-status-self-review.md)).
Until then a `baseDir` override moves the module's tree but NOT those consumers.

## Operations

- **Add a model directory**: add one attribute to the `paths` default in
  `modules/nixos/services/ai-models.nix` (`foo = "${cfg.baseDir}/models/foo";`).
  That is the whole change — the tmpfiles rule derives from
  `lib.attrValues cfg.paths`, so the dir is created `0755 lars:users` on the
  next boot/deploy with no second edit. Never ALSO add a bare tmpfiles rule:
  the single-source design means every `paths` value gets exactly one rule.
  Exporting an env var for it is a separate, optional edit.
- **A host overrides a path by overriding `baseDir`** (or `user`/`group`) —
  `paths`, the tmpfiles rules and the env vars all derive, so the tree moves
  as one. The module REFUSES `services.ai-models.paths.<x> = …` on a host:
  `paths` is `readOnly = true` ("at most one definition"), and the module's
  default is that one definition, so any host definition throws at eval. That
  throw is the feature — it is what stops a consumer from being pointed at a
  directory no tmpfiles rule creates.
- **Remove a directory**: delete the `paths` attribute — fresh hosts stop
  creating it; existing disk content is NOT deleted (tmpfiles `d` never removes).

## Traps

- **`/data/ai/models/ollama` (~15 G) is owner-reclaim residue.** Ollama was
  removed 2026-10-12 (standing directive: "bad abstraction on top of
  llama.cpp"); the module declares no `paths.ollama` and creates no rule. Do
  not re-add either without reversing the directive (see [llama-chat.md](llama-chat.md)).
- **The module downloads nothing.** An empty gguf dir is a valid module state
  and a broken llama-rag; a missing jan-tree GGUF makes llama-chat's unit skip
  (`ConditionPathExists`) and its bridges time out instead of crash-looping.
- **The env vars are SESSION variables** — they reach login/user sessions, not
  systemd units with `User=`. No in-tree service consumes `HF_HOME` or
  `LLAMA_MODEL_PATH`; every service points at the dirs by its own option
  default. Do not assume a new service inherits them.
- **The weights have no offsite leg**: borg excludes `/data/ai/models` and
  `/data/ai/cache` (re-pull doctrine), so btrbk's nightly `/data` snapshots
  are the only local copy — "you own it until the box is gone", per
  [data-ownership.md](../agents/data-ownership.md).
- **`workspaces` is `0755`** and holds notebook/agent data; whether that mode
  is intended is an open owner question (2026-12-07 report item 35).
- **`/data/llamacpp-models`** is a hand-made 2026-09-06 compat symlink into
  the jan tree that no module declares; ai-stack reads `paths.jan` directly
  now, and the symlink's removal is queued behind the consumer re-pointing.

## Checks

No ai-models-specific check exists. The planned negative leg — a fixture
proving that overriding `services.ai-models.paths.<x>` throws — is NOT in the
tree yet (carried item 3 in the follow-up report), so the read-only invariant
is verified only by hand: define a paths entry on a host and the toplevel
eval must throw. The count is proven by eval (2026-12-07): the module renders
15 tmpfiles rules on evo-x2, 3 parents plus 12 `paths` values
(`nix eval --json .#nixosConfigurations.evo-x2.config.systemd.tmpfiles.rules`),
and `FEATURES.md`'s row says the same.
