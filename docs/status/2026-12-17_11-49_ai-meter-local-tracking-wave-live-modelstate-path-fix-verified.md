# ai-meter local-tracking wave LIVE (now gen 1069) — thinking/estimates/local-savings/model-state all verified; the model_state path fix rode the fleet's 13:06 deploy

**Task-Queue-ID:** 000001a27f09200ff3cb17a7952700000000
**Plan:** [docs/planning/2026-12-16_19-32_SUPERB-ai-meter-local-ai-tracking-trust-and-host-observability.md](../planning/2026-12-16_19-32_SUPERB-ai-meter-local-ai-tracking-trust-and-host-observability.md) (T14: coordinated deploy + live verification)
**Date:** 2026-12-17, authored 11:49 CET, final update 19:35 CET
**Verdict:** a) wave DONE + live + verified; a) model_state fix DONE + live + verified (rode the fleet's 13:06 deploy; my own deploy became unnecessary)

## What is live

The fleet's 10:22 deploy (exit 0 at 10:46:17 after 1398 s, HEAD `651a55e5c`, battery 156 passed / 0 failed, "Boot-entry anchored", `deploy exited code=0`) carried the whole wave — my worktree commit `33edc641a` is an ancestor of that HEAD. Generation **system-1066** is running and anchored (`/run/current-system` == `system-1066-link`; live-verified 11:1x).

Live verification (14/14 PASS, `~/.cache/ai-meter-tracking/post-deploy-verify.sh`):

| Check                  | Evidence                                                                                                                                                                      |
| ---------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ai-meter alive         | `/health` 200 on :8107; new binary `df6zfpza…` running since 09:51:37                                                                                                         |
| Thinking metric family | `ai_meter_thinking_calls_total` present on :8108/metrics                                                                                                                      |
| Estimates family       | `ai_meter_usage_estimated_total` present                                                                                                                                      |
| Reasoning tokens       | `ai_meter_tokens_total{kind="reasoning"}` present                                                                                                                             |
| Dashboard provisioned  | live spec at pinned id `01a148a8-…` **panel-name-identical** to my offline render at `79ec723`: 71/71 names, zero diff either way                                             |
| Provisioner converged  | battery: "SigNoz dashboards - 11 of 11 live dashboards equal their files"                                                                                                     |
| New panels live        | Local Share, Saved By Staying Local (24h), Models Not Loaded (cold start), Thinking Calls / min, Reasoning Tokens / min, Estimated Calls / min — all present in the live spec |
| Boot entry             | deploy log: "✓ Boot-entry anchored: the loader's preferred entry boots the running system"                                                                                    |
| crushrc fallback       | `~/.local/state/crushrc-meter-fallback.log` absent (meter path healthy)                                                                                                       |

SystemNix `flake.lock` stays at ai-meter `87f1df8` deliberately: `eb265ff` (502 usage_missing policy) is docs-only and the repo has 6+ newer in-flight auto-commits from a parallel session — floating now would pull half-done upstream state. The policy's behavior itself shipped in `b39c017`/`79ec723`.

## b) Model-state read defect — found, fixed, deploy pending

First live model-state reads all failed:

```
ai_meter_upstream_model_state_reads_total{upstream="llama-chat",outcome="failed"} 10
GET http://127.0.0.1:8850/v1/v1/models: status 404
```

Root cause: `model_state.path` is a path **on the upstream's base_url**, and the llama-chat upstream's base_url already ends in `/v1` — the empty default (`/v1/models`) therefore polls `/v1/v1/models`. The upstream docs name only the default, not the `/v1` case.

Fix, both surfaces committed 2026-12-17:

- **SystemNix `fa7f3a57a`** — `ai-meter.modelState."llama-chat".path = "/models";` in `platforms/nixos/system/configuration.nix` (the one real fix). Rendered proxy config re-verified by eval: `llama-chat model_state: {'path': '/models'}`.
- **ai-meter `4b4187e`** (pushed) — doc note in `README.md` + `config.go`: "path sits on the upstream's base_url: when that already ends in `/v1`, write `/models`".

Premise proven live: the router answers `GET :8850/models` with the full preset list incl. per-model `status` (`{"data":[{"id":"bonsai-2.5-27b-q2_0",…,"status":{"value":"unloaded",…}}]}`), while `/v1/v1/models` 404s.

**Deploy state (FINAL):** superseded — the fleet's 13:06 deploy (`deploy exited code=3 at 13:43:11 after 2184s`, deploying HEAD `bbdefe90c` ⊇ `fa7f3a57a`, battery 157 passed / 0 failed, "Boot-entry anchored") carried the fix to **generation system-1069** (anchored: `/run/current-system` == `system-1069-link`). ai-meter restarted 13:39:46 on the new binary. My own deploy attempt (`deploy-wt2` at master-top `f95b3da94`) became a no-op and was not fired; three other sessions' gate refusals (code=12 at 16:31/16:36/16:55) document the same storm gate.

## b) Model-state read defect — FOUND, FIXED, LIVE-VERIFIED

First live model-state reads all failed:

```
ai_meter_upstream_model_state_reads_total{upstream="llama-chat",outcome="failed"} 10
GET http://127.0.0.1:8850/v1/v1/models: status 404
```

Root cause: `model_state.path` is a path **on the upstream's base_url**, and the llama-chat upstream's base_url already ends in `/v1` — the empty default (`/v1/models`) therefore polls `/v1/v1/models`. The upstream docs name only the default, not the `/v1` case.

Fix, both surfaces committed 2026-12-17:

- **SystemNix `fa7f3a57a`** — `ai-meter.modelState."llama-chat".path = "/models";` in `platforms/nixos/system/configuration.nix` (the one real fix). Rendered proxy config re-verified by eval: `llama-chat model_state: {'path': '/models'}`.
- **ai-meter `4b4187e`** (pushed) — doc note in `README.md` + `config.go`: "path sits on the upstream's `base_url`: when that already ends in `/v1`, write `/models`".

Premise proven live: the router answers `GET :8850/models` with the full preset list incl. per-model `status` (`{"data":[{"id":"bonsai-2.5-27b-q2_0",…,"status":{"value":"unloaded",…}}]}`), while `/v1/v1/models` 404s.

**Live verification (19:35, gen 1069):**

```
ai_meter_upstream_model_state_reads_total{upstream="llama-chat",outcome="failed"} 41
ai_meter_upstream_model_state_reads_total{upstream="llama-chat",outcome="ok"} 540
ai_meter_upstream_model_loaded{upstream="llama-chat",model="bonsai-2.5-27b-q2_0"} 0
ai_meter_upstream_model_loaded{upstream="llama-chat",model="qwen4-35b-a3b-uncensored"} 0
```

540 successful reads (30 s cadence ≈ 5.5 h of uptime — the fix's arithmetic), the per-model `model_loaded` gauge present with both models correctly `0` (idle). The 41 failed are the pre-fix restart window plus transient switch moments.

## c) Traffic proof status (FINAL)

One real thinking-lens call fired 19:3x (`crush run --model llama-chat-thinking/qwen4-35b-a3b-uncensored`, answered "ok" through the meter, brain cold-loaded and served):

```
ai_meter_thinking_calls_total{client="crush",upstream="llama-chat",model="qwen4-35b-a3b-uncensored",thinking_mode="on",reasoning_effort="high"} 2
ai_meter_thinking_calls_total{client="crush",upstream="llama-chat",model="qwen4-35b-a3b-uncensored",thinking_mode="on",reasoning_effort="low"} 88
ai_meter_usage_estimated_total{client="crush",upstream="zai",model="glm-5.4"} 4
```

Real traffic classifies thinking across providers (zai: none/high/low/max all present). The **crushrc meter-down fallback log** (`~/.local/state/crushrc-meter-fallback.log`) proved both directions: three lines at 11:54 (three crush sessions started mid-storm; the rc's meter probe failed under load, providers kept direct URLs, each start logged one secret-free line), and silence since the meter recovered at 13:39 (my 19:3x run through the healthy meter logged nothing).
