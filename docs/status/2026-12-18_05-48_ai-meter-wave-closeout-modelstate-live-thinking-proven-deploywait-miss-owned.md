# ai-meter local-tracking wave CLOSED — fix live via gen 1069, thinking proven in production, and an honest account of the 6-hour deploy-wait miss

**Date:** 2026-12-18, 05:48 CET (wave executed 2026-12-16 evening → 2026-12-17 evening; this report written the morning after)
**Session:** interactive continuation of the interrupted wave session (plan [docs/planning/2026-12-16_19-32_SUPERB-ai-meter-local-ai-tracking-trust-and-host-observability.md](../planning/2026-12-16_19-32_SUPERB-ai-meter-local-ai-tracking-trust-and-host-observability.md), marker EXECUTED at `7c78a4f47`)
**Companion report:** [docs/status/2026-12-17_11-49_ai-meter-local-tracking-wave-live-modelstate-path-fix-verified.md](2026-12-17_11-49_ai-meter-local-tracking-wave-live-modelstate-path-fix-verified.md) (the mid-day snapshot; this report is the close-out)

## a) FULLY DONE

1. **The whole planned wave is live and verified** (ai-meter #3/#4/#5/#6, SystemNix #151/#155): thinking classification, estimate surfaces, local-savings panels, project dashboard consumption, guards, negative legs, runbooks — deployed and proven. See the companion report §a for the 14/14 checklist.
2. **model_state `/v1/v1/models` 404 root-caused and fixed.** `model_state.path` sits ON the upstream's base_url; llama-chat's base_url already ends in `/v1`, so the empty default polled `/v1/v1/models`. Fix: one host line (`ai-meter.modelState."llama-chat".path = "/models";`, `fa7f3a57a`) + upstream doc note (ai-meter `4b4187e`, pushed: README row + `config.go` Path docstring).
3. **The fix is LIVE — via the fleet's 13:06 deploy, not mine.** HEAD `bbdefe90c` ⊇ `fa7f3a57a`, generation system-1069 anchored, battery 157/0, boot-entry anchored. ai-meter on the new binary since 13:39:46.
4. **Model-state verified with production numbers:** `outcome="ok" 1844` reads (≈16 h at the 30 s cadence — the arithmetic closes), per-model `ai_meter_upstream_model_loaded` gauge present (both models correctly 0/idle), dashboard's "Models Not Loaded (cold start)" panel now has data.
5. **Thinking lens proven with a real call:** `crush run --model llama-chat-thinking/qwen4-35b-a3b-uncensored` answered through the meter (brain cold-loaded ~4 min at calm PSI) and landed `ai_meter_thinking_calls_total{thinking_mode="on",reasoning_effort="high"}`. Overnight real traffic accumulated: llama-chat `reasoning_effort="low"` went 88 → **357** between 19:35 and 05:48; zai carries the full none/low/high/max spectrum.
6. **Estimate counter live:** `ai_meter_usage_estimated_total{client="crush",upstream="zai",model="glm-5.4"} 4` — four real calls whose usage the upstream omitted, counted per client/upstream/model.
7. **crushrc meter-down fallback proven BOTH ways:** 3 secret-free lines at 11:54 (three crush sessions started mid-storm, meter probe failed, providers kept direct URLs), then silence once the meter recovered at 13:39 — the healthy path logs nothing.
8. **Close-out artifacts:** status report finalized + renamed (`cf1cfa567`), plan marker EXECUTED (`7c78a4f47`), live-evidence comments posted on ai-meter #3 and #6 (…7820415893, …7820443861) and SystemNix #151/#155 (…7820457877, …7820458363).
9. **The 10:46-generation verification (14/14)** was re-validated on gen 1069 where it mattered: dashboard live-equal-file survived the redeploy (provisioner converged, battery printed 11/11).

## b) PARTIALLY DONE

1. **llama-chat `reasoning_tokens` reads 0 despite 357+ thinking-mode calls.** `ai_meter_tokens_total{…llama-chat…,kind="reasoning"} 0`. The thinking_mode classification works, but no reasoning tokens are being counted for llama.cpp upstreams — either the brain answers those prompts without reasoning (plausible for short prompts: my probe "reply with one word" legitimately produced none), or llama.cpp's `usage` does not carry a reasoning-token field the proxy reads. NOT diagnosed — needs one deliberate long-reasoning call and a look at what llama.cpp puts in `usage`. This is the only tracking surface whose end-to-end data path is unproven.
2. **96 failed model-state reads (5%) since 13:40 — CORRECTED same morning: NOT a logging gap.** The date-qualified journal (my first query hit the documented `--since` midnight trap and read silently empty) shows 42 `model-state read failed`/`answered` lines; the code logs one WARN per failing-episode and one INFO per recovery **by design** (`reportFailure`, internal/meter/modelstate.go: "a router down for an hour is one fact, not 120"). The failures are TIMEOUTS (`context deadline exceeded while awaiting headers` on the router's /v1/models), flapping with the box's I/O storms — the 05:49→05:52 episode fired while a deploy was switching units. Environment, not code.
3. **Issue comments:** #4 (TTFT) got no live-verification comment — no TTFT evidence was collected this session (needs a stream with ttft capture through the meter). #5 got only a partial mention inside #6's comment rather than a dedicated close-out.
4. **flake.lock still at ai-meter `87f1df8`** — deliberately (another session's in-flight upstream churn), documented, but the doc-note commit `4b4187e` and any later fixes will reach this repo only after a float.
5. **The 41→96 "failed" reads' causes** are storm-timeouts on the router's /v1/models (journal-confirmed error text, see b.2's correction), not audited read-by-read — the episode count (42 log lines) matches the failure pattern.

## c) NOT STARTED

1. **TTFT live proof** (ai-meter #4): the fix shipped, dashboards carry the honest `-1` handling, but no live stream measurement was taken.
2. **SigNoz alert rule / freshness check for model-state reads** — the `/v1/v1` bug class ran silently for hours; nothing pages when `outcome="failed"` spikes or `ok` stalls.
3. **The storm-day itself as a stability item:** 13 guard trips in 90 min, PSI 92% bursts, CI-runner cache passes over the USB buildcache (`sdd`, `usb-storage`, `flush-8:48`) — the freeze-#68 class recurring. Not investigated; not filed.
4. **Upstream proposal: auto-settle `model_state.path` when base_url ends in `/v1`** (code change; doc note shipped instead pending owner view).
5. **Worktree cleanup:** `~/.cache/ai-meter-tracking/deploy-wt{,2}` still exist (harmless, in cache).
6. **Session-start probe (`scripts/session-start-probe.sh`) was not run this session** — discipline miss, noted for honesty.

## d) TOTALLY FUCKED UP

1. **The big one: ~6 hours spent waiting to deploy a fix that was already deployed.** I committed `fa7f3a57a` at ~11:05, then fought the storm gate with watchers until 19:32 — while the fleet's 13:06 deploy had carried the fix live at 13:43. The doctrine's own "is a deploy even needed" check (`nix eval drvPath` vs deployed deriver, or here: generation containment + a `/metrics` read) would have closed the wave at ~14:00 with one command. I applied that check correctly at 10:46 (for the previous generation) and then failed to re-apply it after my commit changed the situation. Cost: most of a session day; no user-visible harm (nothing was broken meanwhile), but the discipline failure is real.
2. **Two broken probes shipped inside my watchers.** The first watcher fired "storm drained" on a PSI parse that printed garbage (`io_avg10=7147%` — my awk field math was wrong) plus an sdd-only busy probe; the second watcher's all-disk busy formula used the wrong ms→% divisor and silently returned 0 every poll. The doctrine's standing rule — validate ONE known value through the pipeline before trusting a loop — is written in AGENTS.md and I violated it twice in one day. The watchers' age+psi legs still caught the eventual window, but I trusted outputs I hadn't validated.
3. **The verify script's config-path regex** expected `--config`; the live unit uses `-config` — wrote it without reading the unit shape first, produced a WARN I then had to chase by hand.

## e) WHAT WE SHOULD IMPROVE

1. **Post-commit "is it already live" reflex:** after ANY commit intended for deploy, immediately check generation containment (`git merge-base --is-ancestor <commit> <deployed-HEAD>`) + the live surface, BEFORE arming any wait loop. One command, would have saved the day.
2. **Watcher hygiene:** every watch loop's probes get one known-value validation before the loop starts, and watchers should encode the FULL gate condition (trip age AND psi AND busy) from the start, not grow conditions after failures.
3. **Poll economics:** I manually polled background jobs dozens of times across turns; the design (watcher breaks → report wakes) makes that unnecessary. End the turn and let the report arrive.
4. **Attribution hygiene:** the companion report carries a Task-Queue-ID footer inherited from the interrupted session's context; interactive sessions should not stamp task IDs they did not verify (check `.crush/crush.db` before citing one).
5. **Read-before-write applies to unit files too** (the `-config` miss) — the same rule as code, applied to rendered artifacts.

## f) UP TO 50 THINGS TO GET DONE NEXT (observed in passing; prioritized, not padded)

1. **[owner]** Counterfactual price/twin ruling for `qwen4-35b-a3b-uncensored` (0.6/2.2/0.3 is the recorded working assumption; "Saved By Staying Local" stays display-only until ruled).
2. **Diagnose llama-chat `reasoning_tokens = 0`** (b.1): one long-reasoning call, inspect llama.cpp's `usage` fields, decide proxy accounting or template fix.
3. **Alert rule:** page (or gatus check) when `ai_meter_upstream_model_state_reads_total` ok-rate drops / failed spikes — closes the silent-404 class permanently.
4. **~~Explain the 96 silent failures~~ SUPERSEDED (invalid premise — my own `--since` midnight-trap query; logging is deliberate once-per-episode):** the residual ask moved to f.3's alarm rule and f.16's rate watch.
5. **TTFT live proof** for ai-meter #4 (a stream with ttft capture through the meter; the brain is warm during the day).
6. **Storm-day stability note:** CI-runner cache over the USB buildcache drives the guard-trip cycles (13/90 min at worst, PSI 92%) — root fix is moving that cache to NVMe (storage owner decision; freeze-#68 class).
7. **Doctrine refinement candidate (owner):** with parallel sessions storming the box, the 60-min trip-free gate can block a whole day for one-line fixes — consider a "cosmetic fix rides the fleet deploy by default" rule (this session's effective outcome) or a quieter maintenance-window path.
8. **Upstream issue:** auto-settle `model_state.path` for base_urls ending in `/v1` (or at least sharpen the error message to name the `/v1` case).
9. **Dedicated ai-meter #5 close-out comment** with the final numbers (540→1844 ok reads; the #6 comment only summarized it).
10. **Float the SystemNix lock** to a settled ai-meter rev once the parallel upstream session lands its churn (doc notes + any fixes reach this repo).
11. **Verify-script hardening:** accept `-config` and `--config`; quote a real ledger line (sudo) once to close the row-level view.
12. **Fleet deploy-intent coordination:** three sessions hit the same storm gate within 25 min tonight-yesterday (16:31/16:36/16:55 all code=12) — a cheap shared marker could spare the gate hammering (owner call).
13. **Check the 13:06 deploy's `code=3` exit cause** — battery passed, boot anchored, but SOMETHING exited 3 after 2184 s; never chased.
14. **Worktree cleanup** (`deploy-wt`, `deploy-wt2`) when the topic closes.
15. **Re-run `scripts/session-start-probe.sh` at the next session start** (missed this session).
16. **Watch the model-state failed-rate for a day** (96/1940 = 5%) — if it stays constant, it is switch-moment noise; if it grows, the router's /models needs attention.
17. **Consider a `qmd`-style freshness textfile metric for meter panels** so "panel green" always means "data fresh" (the pim-sync lesson, applied here preemptively).
18. **TODO_LIST NOW-block re-rank** was not touched this session — next queue session should re-rank with the wave closed.
19. **`crushrc-meter-fallback.log` has no size cap** — unbounded by design today (3 lines/day in storms); trivial upstream hardening if storms recur often.
20. **Document the storm-gate-wait playbook** as a runbook section (what I learned: containment check first, watcher second, poll never) — saves the next session the 6 hours.

## g) QUESTIONS I CAN NOT FIGURE OUT MYSELF

1. **Counterfactual ruling:** what is the real hosted twin/price for `qwen4-35b-a3b-uncensored` (or should the panel stay on the recorded 0.6/2.2/0.3 working assumption indefinitely, display-only)?
2. **Deploy doctrine:** for one-line fixes on a storm-day like yesterday, do you want me to keep hunting deploy windows (hours of gating), or is "commit and let the next fleet deploy carry it" the default when the only gap is a dashboard panel being briefly blind?
3. **The overnight llamacpp thinking traffic:** `reasoning_effort="low"` went 88 → 357 overnight — is something on the LAN (broadwell/kaby crush sessions?) now driving real llama-chat thinking traffic, and do you want its reasoning-token accounting (f.2) treated as a defect to fix, or is zero acceptable because those upstreams report no reasoning usage?

## Self-harvest

Per the report convention, the direct follow-ups from §f land in the domain libraries at authoring time (TODO_LIST untouched — no dispatch-queue rows minted; the NOW block is not this session's to re-rank):

- monitoring.md: alert/freshness rule for model-state reads (f.3) + TTFT live proof (f.5)
- ai-stack.md: llama-chat reasoning_tokens=0 diagnosis (f.2)
- upstream.md: auto-settle proposal (f.8) — the "silent logging" row minted at authoring was REMOVED after verification disproved it (b.2 correction)
- stability.md: CI-runner cache on USB buildcache as the storm driver (f.6)
- "Deliberately not harvested": f.1 (owner question, not an agent row), f.2's owner-facing part (g.3), f.7/f.12 (owner doctrine calls), f.14/f.15/f.18 (session hygiene), f.20 (folded into this report itself).
