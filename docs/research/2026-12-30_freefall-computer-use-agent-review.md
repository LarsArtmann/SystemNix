# Freefall (voice + screen computer-use agent) on evo-x2 — review

**Date:** 2026-12-30
**Source:** <https://github.com/walidboulanouar/freefall> (v0.6.0, 2026-12-30 release date, MIT)
**Verdict:** **NOT ADOPTED** into SystemNix. Optional out-of-tree experiment only: local-model, Guide/Dry-run, throwaway profile, never a service.

## What it is

Freefall is an open-source computer-use agent: it streams screen frames and (optionally)
voice to a model, which writes one command per line (`click`, `type`, `press`, `scroll`,
`drag`, ...) that a local executor injects as mouse/keyboard input. Four modes: Dry-run
(plans only), Background (accessibility-tree actions inside one app), Drive (real mouse
and keyboard), Guide (points/highlights, never acts). Ships a macOS Swift menu-bar app
plus a Python brain (3.11+ / uv); Windows MSI and Linux AppImage are **preview** and
unsigned. MCP server over stdio or loopback HTTP with bearer token; no telemetry; MIT.
Model-agnostic: OpenAI, Anthropic, Gemini, OpenRouter, DeepSeek, `ollama`/`lmstudio`/
`vllm`/`openai-compatible` servers, or ChatGPT plan via Codex CLI.

## PRO

- **Open source, MIT, no telemetry.** Timing logs stay local under `runs/`; frames go
  only to the provider you configure.
- **Local-model path exists end to end.** Planner can be any `openai-compatible` server
  (evo-x2's llama-chat router is reachable at loopback); decision backend has `local`
  offline heuristics, `structured:`, `jev` (TypeSafe) and `nemotron`; speech-to-text has
  on-device Parakeet/Canary/Whisper (ONNX) so push-to-talk audio can stay on the box too.
- **Consent before first frame** (Linux/Windows) — explicit yes before any screen leaves.
- **Safety gate by design:** confirmation for sends, deletes, payments, credentials;
  Esc twice stops everything; typed text is logged by length/kind only; password and
  secure-field values are never read; whole-screen vs one-app Private mode.
- **Useful desktop capability** if it works: voice-driven UI actions, Guide mode as a
  pointing/teaching overlay, and `freefall mcp` to let other agents (crush) observe and
  drive a desktop through the same gate.
- **Vision is plausible on evo-x2 today** — the Qwen4 brain mounts its mmproj projector
  and works through llama-chat (OpenAI-compatible).

## CONTRA

- **High-impact attack surface on the primary desktop.** An agent that reads any visible
  window and injects mouse/keyboard input is a prompt-injection target (any page, email
  or terminal content on screen can steer it) and an accident surface (misfires click or
  type in live windows). On evo-x2 that means a session with KeePassXC, bank-sync,
  sops/secret files, Forgejo admin pages and crush sessions.
- **Password-manager blackout not covered on Linux Wayland** (stated in the README:
  "Browser extension popups and Linux Wayland are not covered"). evo-x2's desktop is
  niri (Wayland), so the one privacy guard against secrets appearing in frames does not
  apply here.
- **Linux and Wayland are unproven preview.** AppImage only, unsigned; README says
  "expect rough edges"; accessibility-tree actions are tested against a macOS
  `FixtureApp`, and Linux input path is X11/Wayland best-effort.
- **No Nix package, no flake, no FHS-free story.** Installing via SystemNix would mean
  either vendoring an unsigned AppImage or maintaining a Python/uv + FHS brain (plus
  ONNX speech runtime) ourselves — new maintenance debt for a preview feature.
- **Does not fit evo-x2's local-AI economics.** llama-chat is a weightless router with
  `slots = 1` and on-demand child models that sleep after ~60 idle minutes. Freefall's
  loop asks repeated screen frames + planning + decision calls; per task it cold-loads
  the 43.65 GB Qwen4 brain and monopolizes the single slot against crush and other
  consumers. `--decider local` degrades safety checks to heuristics; a second model call
  doubles the load.
- **Redundant with what evo-x2 already has.** crush + ai-meter + llama-chat + the
  service/tool stack already covers agent work; Freefall's unique value is GUI-level
  pointing, which is exactly the risky part.
- **Maturity/trust:** single-maintainer project with a look-alike-domain warning in its
  own README, not code-signed, no upstream nixpkgs presence, short history (v0.6.0).

## Local-AI-only variant

Routing planner, decider and STT to in-box models removes the "screen leaves the
machine" concern, so the privacy objection shrinks to the Wayland password-manager gap.
It does NOT fix: input-injection/prompt-injection risk, unsigned preview packaging,
missing Nix packaging, or the single-slot llama-chat contention with cold loads. Worth
trying only as a manual, isolated experiment (Guide or Dry-run mode, throwaway profile,
no provider keys in the environment).

## Refresh triggers

- a nixpkgs package or upstream flake (with a Linux Wayland password-manager blackout
  and non-preview status), or
- a second llama-chat slot/vision budget that makes screen-frame streaming affordable.

## Where it would land if adopted

Not as a system service. At most a user-run `nix run .#freefall` app/shell package,
disabled by default, under an isolated test user with no secrets in reach.
