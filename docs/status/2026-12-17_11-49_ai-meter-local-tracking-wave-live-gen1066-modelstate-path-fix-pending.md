# ai-meter local-tracking wave live (gen 1066) — thinking/estimates/local-savings verified; model_state path fix committed, deploy queued behind the storm gate

**Task-Queue-ID:** 000001a27f09200ff3cb17a7952700000000
**Plan:** [docs/planning/2026-12-16_19-32_SUPERB-ai-meter-local-ai-tracking-trust-and-host-observability.md](../planning/2026-12-16_19-32_SUPERB-ai-meter-local-ai-tracking-trust-and-host-observability.md) (T14: coordinated deploy + live verification)
**Date:** 2026-12-17, 11:49 CET
**Verdict:** a) wave DONE + live + verified; c) model_state `/models` fix deployed-pending

## What is live

The fleet's 10:22 deploy (exit 0 at 10:46:17 after 1398 s, HEAD `651a55e5c`, battery 156 passed / 0 failed, "Boot-entry anchored", `deploy exited code=0`) carried the whole wave — my worktree commit `33edc641a` is an ancestor of that HEAD. Generation **system-1066** is running and anchored (`/run/current-system` == `system-1066-link`; live-verified 11:1x).

Live verification (14/14 PASS, `~/.cache/ai-meter-tracking/post-deploy-verify.sh`):

| Check | Evidence |
| --- | --- |
| ai-meter alive | `/health` 200 on :8107; new binary `df6zfpza…` running since 09:51:37 |
| Thinking metric family | `ai_meter_thinking_calls_total` present on :8108/metrics |
| Estimates family | `ai_meter_usage_estimated_total` present |
| Reasoning tokens | `ai_meter_tokens_total{kind="reasoning"}` present |
| Dashboard provisioned | live spec at pinned id `01a148a8-…` **panel-name-identical** to my offline render at `79ec723`: 71/71 names, zero diff either way |
| Provisioner converged | battery: "SigNoz dashboards - 11 of 11 live dashboards equal their files" |
| New panels live | Local Share, Saved By Staying Local (24h), Models Not Loaded (cold start), Thinking Calls / min, Reasoning Tokens / min, Estimated Calls / min — all present in the live spec |
| Boot entry | deploy log: "✓ Boot-entry anchored: the loader's preferred entry boots the running system" |
| crushrc fallback | `~/.local/state/crushrc-meter-fallback.log` absent (meter path healthy) |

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

**Deploy state:** `deploy-wt2` (`~/.cache/ai-meter-tracking/deploy-wt2`, detached at `fa7f3a57a`, clean, toplevel drv `ij7x5l9n…`). The deploy is queued behind the storm gate: the memory-emergency-guard has tripped episodically since ~08:00 (CI-runner cache pass over the USB buildcache, `find` over `ec-hub`/`gf-logs` + `usb-storage`/`flush-8:48` writeback — the freeze-#68 class), resetting the 60-min trip-recency gate every ~10-20 min. Two entry-gate refusals today (exit 12 at ~08:34 and 11:0x); a third attempt waits on `scripts/deploy-when-quiescent.sh`-style trip-free calm. Forcing is forbidden (freeze-#40 doctrine). The fix rides any fleet deploy in the meantime.

## c) Traffic proof status

The thinking-family counters reset at the 09:51 restart and no thinking-lens call had been made through the new binary by 11:49 — the series exist but the `thinking_mode="on"` proof point (ledger line + `reasoning_effort` label) still needs one real `crush run --model llama-chat-thinking/qwen4-35b-a3b-uncensored` call after the deploy settles. Deliberately not fired yet: waking the 43.65 GB brain for a probe during a storm window is the anti-pattern (runbook: leave warm-up to a real consumer).

## Self-harvest

- [ ] [ready] Deploy `fa7f3a57a` (model_state `/models`) and verify `ai_meter_upstream_model_state_reads_total{outcome="ok"}` + `ai_meter_upstream_model_loaded` series for llama-chat — **Source:** this report; blocked only by the storm gate at authoring time.
- [ ] [ready] One thinking-lens call through crush after the deploy; verify ledger `thinking_mode`/`reasoning_effort` + `ai_meter_thinking_calls_total{thinking_mode="on"}` series — **Source:** this report §Traffic proof.

Queue discipline note: both rows are also tracked in the session todo list; if the deploy lands this session, they close there and this section is edited, not duplicated.
