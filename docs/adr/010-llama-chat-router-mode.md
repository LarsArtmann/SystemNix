# ADR-010: llama-chat serves a model catalogue via llama.cpp router mode

**Status:** Accepted (in tree 2026-12-06; live verification pending the deploy)
**Date:** 2026-12-06
**Deciders:** Lars Artmann (owner), session author
**Related:** ADR-009 style constraints do not apply here; `modules/nixos/services/llama-chat.nix`, `docs/services/llama-chat.md`, `docs/status/2026-12-06_07-48_llama-chat-router-mode-in-tree-not-deployed-status-self-review.md`

---

## Context

`llama-chat` was a socket-activated, single-model llama.cpp backend: one unit,
one GGUF, one API model id (`qwen3.6-35b-a3b-aggressive`), iGPU-resident
(23.4 GB of weights in GTT), with an idle TTL that unloads it after 60 min of no
bridge traffic. Its consumers (InboxClean `/chat`, paperless-triage through
ai-meter, paperless-gpt, crush) all name that one id.

A second model was wanted (Ternary Bonsai 2.5 27B Q2_0, 7.7 GB) for occasional
use. Every shape that adds a model to a single-model unit pays for the second
model at all times: a second unit duplicates the socket/bridge/gate/TTL
machinery, a second port duplicates the proxy surface, and a per-model unit file
generator duplicates the module.

## Decision

Run the backend in **llama.cpp router mode** (`--models-preset`). The unit
becomes a weightless parent (measured: 1.5 s start, ~220 MB RSS, no weights
mapped) that spawns one child `llama-server` per model a **request names**, with:

1. **The generated INI preset is the only catalogue truth.** Section names are
   the API model ids. Adding a model is one option entry
   (`services.llama-chat.router.models."<id>".path`) — no restart of anything,
   no new port, no memory until it is asked for. The post-deploy assertion and
   the bridge read the ids from the preset the running unit names, never from a
   second hand-maintained list.
2. **The primary id is preserved** (`cfg.alias` becomes the primary preset
   section), so every consumer contract survives unchanged: InboxClean's
   `LLM_MODEL`, paperless-gpt's `llama-chat.alias` default, ai-meter's
   `llama-chat` upstream, crush's `llama-chat/<alias>`.
3. **`load-on-startup = false`** and a start contract that FAILS the unit if any
   model is `loaded` at start. A boot that maps 23.4 GB was the freeze #40/#43
   seed; the router must stay weightless until traffic arrives.
4. **`modelsMax = 1`.** Weights live in GTT, which is NOT charged to the unit's
   cgroup `MemoryMax` (measured in the 2026-11-28 soak: ~27 GB GTT against a
   5.2 GB cgroup peak), so residency is bounded by `ttm.pages_limit` and
   physical RAM only. One resident model is the policy; the router's LRU evicts.
5. **A private, empty `LLAMA_CACHE`** (`StateDirectory=llama-chat`). With the
   default cache the router published 9 previously downloaded GGUFs as loadable
   models — a catalogue nobody configured.
6. **The io-PSI gate moved from the parent's `ExecStartPre` to the request
   path** (the per-connection bridge). The parent maps no memory, so gating it
   gated nothing; the child that maps 23.4 GB is only spawned by a request. The
   bridge reproduces queue-never-refuse: wait for calm, retry, refuse only at
   the 1800 s deadline.
7. **Only the primary GGUF is a `ConditionPathExists` gate.** A deleted
   secondary model must not darken the brain; it fails that one request.

`router.enable = false` restores the exact pre-change single-model unit
(`ExecStart`, `ExecStartPre`, `ExecStartPost`), which is the rollback.

## Consequences

**Positive.** One option per model; consumer contracts untouched; zero cost at
rest; `/health`, `/props`, `/v1/models`, `/metrics` answer instantly and are
exempt from the idle timer, so probes and dashboards cannot warm the backend
(the 2026-11-28 hazard class dies); a model swap no longer restarts the unit.

**Negative — accepted, each with an owner or a queued row.**

- **Failure semantics changed from start-time to request-time.** A corrupt or
  deleted GGUF no longer fails the unit; it fails the one request that names it
  while `/health` and `/v1/models` stay green. Gatus therefore proves the router,
  not the brain. Mitigation queued: a per-model presence metric sourced from the
  preset (`docs/todo/ai-stack.md`, collector row).
- **The catalogue is visible and selectable to anyone who can reach the vHost.**
  The `llama.home.lan` vHost is LAN-bypassed, so a LAN client can name Bonsai and
  evict the warm Qwen. Open decision (§g of the status report): accept, API-key
  the catalogue, or drop LAN bypass.
- **`modelsMax = 1` makes the second model an eviction, not a coexistence.**
  Accepted deliberately (see 4); `--models-memory-margin` remains unevaluated.
- **A model id that never reaches `/v1/models` is invisible** to every liveness
  check. Mitigation landed: three eval assertions with negative-test legs, a
  post-deploy catalogue assertion (fixture-pinned), and a queued VM test.

## Alternatives considered and rejected

1. **Second unit + second socket/port** — duplicates the bridge, gate, idle TTL
   and proxy surface; two places to drift.
2. **A generated unit per model** (Nix-side fan-out) — every model pays a
   resident process and a socket; the module becomes a factory.
3. **Ollama** — owner-rejected as an AI-stack foundation (2026-10-12): "bad
   abstraction on top of llama.cpp".
4. **Keeping one model and swapping the GGUF by hand** — no on-demand second
   model, and a swap is a unit restart (a cold 23.4 GB load).
5. **`--models-max` > 1 with `--models-memory-margin`** — plausible later, but
   GTT residency is invisible to cgroups, so the ceiling would be physical RAM
   with no per-unit backstop.
