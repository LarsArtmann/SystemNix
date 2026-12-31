# Status report: ai-meter Qwen4 tracking audit and issue filing

**Date:** 2026-12-16 18:53 CET
**Scope:** One session investigating how ai-meter handles `qwen4-35b-a3b-uncensored` in thinking versus non-thinking mode, why local-AI tracking feels buggy, and filing GitHub issues for every improvement found. No code was modified; five issues were filed.

## Summary

| Item                                                                | Outcome                                                                                                                                                                                                                                   |
| ------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Question: does ai-meter distinguish Qwen4 thinking vs non-thinking? | Answered: no. Both crush lenses hit the same upstream/model and only differ in the request body.                                                                                                                                          |
| Question: does crush forward everything to ai-meter?                | Answered: yes when the meter health guard passes; verified crush v1.0.0 `provider add` merge semantics from source.                                                                                                                       |
| Question: why does tracking feel buggy?                             | Answered with live ledger, metrics, dashboard and config evidence; four ai-meter defects/gaps and one SystemNix wiring gap found.                                                                                                         |
| Issues filed                                                        | ai-meter #3, #4, #5, #6; SystemNix #155.                                                                                                                                                                                                  |
| Code changes                                                        | None requested, none made.                                                                                                                                                                                                                |
| Report self-harvest                                                 | Deliberately not harvested into `TODO_LIST.md`/`docs/todo/*.md`: every direct follow-up is now a GitHub issue (#3 to #6 in ai-meter, #155 in SystemNix) and the session was a read-only audit/issue-filing run, not a work-queue harvest. |

## Evidence collected

### ai-meter behavior for Qwen4

- `modules/nixos/services/_llama-chat-crush.nix` creates two crush providers over one served model: `llama-chat/<alias>` (plain) and `llama-chat-thinking/<alias>` (always thinking, `--reasoning-effort high`, provider `--extra-body '{"chat_template_kwargs":{"enable_thinking":true}}'`).
- ai-meter has one `llama-chat` upstream (`127.0.0.1:8850/v1`) and does not inspect thinking fields. `ParseRequest` reads only `model` and `stream` (`internal/meter/usage.go:20,32`); `Usage` reads only prompt/completion/total/cached (`internal/meter/usage.go:12,92-120`). Both lenses therefore collapse into one ledger/metrics series: `upstream="llama-chat"`, `model="qwen4-35b-a3b-uncensored"`.
- Live `/run/secrets/rendered/ai-meter-config`: `llama-chat` has `admission = { max_concurrency: 4, max_wait_seconds: 330, slot_only: true }`, `costs` holds only `glm-5.3`, `glm-5.3-flash`, `glm-5.4`; no `counterfactual_costs`, no `model_state` on `llama-chat`.
- Live process: generation 1063 (`system-1063-link`, `/run/current-system -> ...-nixos-system-evo-x2-27.05.20261209.a349d4b`), ai-meter pid 408387, `llama-chat` router child `--parallel 4 --ctx-size 819200 --alias qwen4-35b-a3b-uncensored`.

### Does crush forward it all through ai-meter?

- Verified from crush v1.0.0 source (`internal/shellconfig/provider.go`): `provider add` "defines or updates a provider; repeated calls with the same id update the same entry"; `--extra-body` is `opMergeChild`. The later metered `provider add llama-chat-thinking --base-url .../v1/llama-chat --api-key ...` therefore changes only base URL and auth, keeping the thinking extra body and the model record's reasoning levels/effort.
- Caveat: metered lines sit behind the `/health` guard in `platforms/nixos/users/home.nix:327`. If the meter fails the check, crush keeps the direct `:8850` URL and local calls are unmetered.
- Not done: no live wire capture through ai-meter was taken in this session to observe the `enable_thinking` extra body on the upstream request; the conclusion rests on crush source plus the existing pinned lens tests (`tests/test-llama-chat-accelerator.nix`).

### Live local-AI tracking state on 2026-12-16

- Ledger (`/var/lib/ai-meter/usage.jsonl`, 22,814 total `llama-chat` lines at read time; 580 today):
  - 545 status 200, 28 status 499, 7 status 502.
  - 56 lines `usage_missing: true` with 0 tokens (including all 28x499 and 7x502).
  - Clients: crush 570, browser-history 10.
  - Tokens today: prompt 44,077,279, completion 209,605.
  - Model label on all 580 today: `qwen4-35b-a3b-uncensored`.
- Live metrics (`127.0.0.1:8108/metrics`): llama-chat series exist for requests, tokens (prompt/cached/completion), outcomes, TTFT, upstream TTFT/prompt/decode timings, admission inflight/waiting/limit 4; `ai_meter_usage_estimated_total 4`; `ai_meter_metering_errors_total 3`; `ai_meter_cost_usd_total{...,upstream="llama-chat"}` is 0.
- Dashboard: `modules/nixos/services/dashboards/ai-meter.json` (host copy, 55 panels) has Spend queries only for the priced `costs` table, so local AI is absent from all four Spend panels by design; token/request/latency panels include it.
- `/var/lib/ai-meter` is 0700 `ai-meter:ai-meter`; agent reads need sudo (sudo worked for this session's ledger reads).

## Work status

### a) FULLY DONE

- Answered the three user questions with source and live-probe evidence:
  1. ai-meter does not distinguish thinking vs non-thinking for Qwen4; same upstream/model and same request-forwarding path.
  2. Crush forwards the thinking body and provider extra body through ai-meter when the health gate is up; verified crush v1.0.0 `provider add` merge semantics.
  3. Identified why local-AI tracking feels buggy: no mode dimension, $0 local spend by design and absent from Spend panels, `usage_missing` on cancelled/failed streams, TTFT zero-sample bug, and old host dashboard/wiring.
- Inspected ai-meter repo `/home/lars/projects/ai-meter` at master `b2474c9` (initial `0422973`; flake.lock moved in between), verified `gh` issue list was empty and issues enabled.
- Drafted, voice-checked (`check-draft.go --kind body-issue --ai-drafted`, 0 FAIL/0 WARN each), filed and verified five issues:
  - ai-meter #3: streamed calls ending before the first byte record a 0 ms TTFT sample.
  - ai-meter #4: track thinking mode, reasoning effort and reasoning tokens per call.
  - ai-meter #5: `ledgerEntry.call()` drops `UsageEstimated`, `Admission`, `Attempts`, `QueueMS`, `UpstreamCode`.
  - ai-meter #6: expose `usage_estimated` per call in spans, report and labelled metrics.
  - SystemNix #155: wire local-AI observability on evo-x2 (`localUpstreams`, `embeddingUpstreams`, `counterfactualCosts`, `modelState`), complementary to existing SystemNix #151 (consume project-owned dashboards).
- Loaded and followed `github-voice`; drafts kept under `~/.cache/ai-meter-issues/` (not `/tmp`).

### b) PARTIALLY DONE

- Diagnosis of the TTFT zero-sample bug: source-level findings in master (`internal/meter/answer.go:146`, `internal/meter/metrics.go:314`, `internal/meter/ledger.go:183-184`) plus live ledger evidence on the deployed build; no failing unit test or local repro was run in this session.
- Ledger mapper drop (`ledgerEntry.call()`): code confirmed and already tracked in ai-meter `TODO_LIST.md:101`; filed as GitHub #5, no fix implemented.
- Usage-estimated surfacing: confirmed spans/report/counter gaps; filed as #6, no fix implemented.
- Thinking/reasoning tracking: proposal written as #4; no design decision logged in ai-meter docs yet.
- SystemNix local observability gap: filed as #155; depends on #151 and an owner pricing decision.

### c) NOT STARTED

- Any code fix or test for ai-meter #3 to #6.
- Deploying current ai-meter master to evo-x2 (host lock at `a63e190`, 2026-12-11; master at `b2474c9`).
- Porting/consuming `localUpstreams`, `embeddingUpstreams`, `counterfactualCosts`, `modelState` in SystemNix's local ai-meter module.
- Wiring the project-owned ai-meter dashboard in SystemNix (#151).
- A live wire capture proving `chat_template_kwargs.enable_thinking` reaches llama.cpp through crush -> ai-meter -> llama-chat.
- A new ai-meter unit test reproducing the TTFT zero-sample bug and the mapper round-trip.

### d) TOTALLY FUCKED UP

Nothing destructive or irreversible occurred. Mistakes and weaknesses in this session:

- Initial draft line citations were wrong in two places (`internal/meter/answer.go:165` for the admission path; `internal/meter/span.go:158-176` for `usageAttributes`); corrected before filing after re-checking source lines.
- The deployed ai-meter parity was not pinned before explaining live behavior: live has `ai_meter_usage_estimated_total`, so the simple "host is on old 0.2.0 without new features" framing from earlier system knowledge was inaccurate; the report and issues rely only on observed live behavior and master source.
- No live request was sent to test the thinking lens through the meter; the forwarding answer is source-backed, not wire-captured.
- I did not check whether `ai-meter report` output or SigNoz spans live show estimated/zero-TTFT data beyond the ledger and `/metrics`; issue #3/#6 claims about spans/report come from master source, not live SigNoz queries.
- No pre-filing verification that ai-meter #3's TTFT bug is not already fixed in a branch; only master HEAD and TODO search were checked.

## e) WHAT WE SHOULD IMPROVE

- Investigate the `usage_missing` 56 lines/day on local AI: master estimates mid-stream cancellations from chunks, but zero-chunk cancelled/failed streams still lose tokens; decide whether to estimate prompt tokens from the request body when the upstream never answered or left before any chunk.
- Make the thinking/non-thinking split first-class in ai-meter (request mode/effort labels plus reasoning token parsing) so local Qwen4 thinking calls are separable in ledger, metrics, spans and dashboard.
- Fix the TTFT sentinel bug at its root: initialize `TTFTMS = -1` in `callRecord` and audit every `Record` literal for the same zero-value trap (`TTFTMS`, and similar sentinel fields like `PromptEvalMS`/`DecodeMS`).
- Reduce dual-structure drift in `ledgerEntry`/`Record` so replay cannot silently lose fields.
- Mark estimated usage on spans/report and label the estimated counter, so dashboards can show the share of local tokens that are estimates instead of only a global count.
- Close the host observability gap: wire local upstream/counterfactual/model-state options and consume the project-owned dashboard; document that local spend stays $0 while savings are counterfactual.
- Consider making the crushrc meter-health fallback observable (e.g. a note or warning when crush runs unmetered) because today a failed health probe silently bypasses metering.

## f) UP TO 50 THINGS WE SHOULD GET DONE NEXT

1. Reproduce ai-meter #3 in a unit test on master (streamed 499 before first byte -> `ttft_ms:-1`, no TTFT sample).
2. Implement ai-meter #3 fix: initialize `TTFTMS: -1` in `callRecord`; audit other `Record` constructors.
3. Add tests for streamed gate timeout/circuit and streamed 502 transport errors asserting `ttft_ms:-1`.
4. Check whether the TTFT alert rules in SystemNix (`_signoz-alerts.nix`) are diluted today by the zero samples and note the baseline.
5. Implement ai-meter #5 fix: copy all stored fields in `ledgerEntry.call()` or unify `Record`/`ledgerEntry` storage.
6. Add round-trip test for `ledgerEntry.call()` covering `UsageEstimated`, `Admission`, `Attempts`, `QueueMS`, `UpstreamCode`, `Probed`, `Priority`, `TransportError`.
7. Confirm whether replay should count estimated calls in `ai_meter_usage_estimated_total` (derived counter replay question).
8. Implement ai-meter #6 span attribute `ai_meter.usage_estimated` and update span tests.
9. Implement ai-meter #6 report fields for estimated calls/tokens per cell.
10. Decide whether to label `ai_meter_usage_estimated_total{client,upstream,model}` or add a labelled sibling; update dashboard and alert queries.
11. Update `ai-meter report -json` docs and `README.md`/`docs/DASHBOARD.md` for the new estimated fields.
12. Design ai-meter #4 request parsing for `reasoning_effort`, `thinking`, `chat_template_kwargs.enable_thinking`.
13. Decide label cardinality for thinking mode (off/on/effort) so metrics stay bounded.
14. Parse reasoning token usage from OpenAI-compatible `completion_tokens_details.reasoning_tokens` and GenAI equivalents.
15. Add ledger fields for reasoning mode/effort/reasoning tokens; update `Record`, `ledgerEntry`, spans and tests.
16. Add `ai_meter_tokens_total{kind="reasoning"}` or equivalent if upstream reports it, and update dashboard panels.
17. Add dashboard panels splitting thinking vs non-thinking local calls and reasoning tokens.
18. Verify llama.cpp actually reports reasoning token counts; if not, decide whether to estimate or leave absent.
19. Run a live wire capture of crush thinking lens through ai-meter to confirm `enable_thinking` extra body and `reasoning_effort` survive.
20. Verify plain lens sends neither field through ai-meter and check both appear as expected in llama.cpp logs.
21. Bump SystemNix `ai-meter` input from `a63e190` to current master and run `nix build .#ai-meter`/toplevel checks.
22. Port/consume ai-meter NixOS module options in SystemNix (`counterfactualCosts`, `localUpstreams`, `embeddingUpstreams`, `modelState`).
23. Set SystemNix evo-x2 `localUpstreams = [ "llama-chat" ]` and `embeddingUpstreams = [ "llama-embeddings" ]`.
24. Add `modelState = { }` on the `llama-chat` upstream and verify `ai_meter_upstream_model_loaded` appears.
25. Pick and document the hosted-twin price row for `counterfactualCosts."qwen4-35b-a3b-uncensored"`.
26. Wire SystemNix to the project-owned ai-meter dashboard per #151 and delete `_ai-meter-dashboard.nix`/local JSON copy.
27. Keep post-deploy dashboard drift check green after dashboard migration.
28. Verify Saved By Staying Local and Local Share read non-zero after local traffic.
29. Verify local calls still absent from Spend panels and document why.
30. Investigate zero-chunk 499/502 cases and whether prompt-token estimate or request-size fallback is appropriate.
31. Decide policy for token accounting on timed-out 502 upstream calls (`usage_missing` with 0 tokens).
32. Review live TTFT count vs llama-chat request count after ai-meter #3 fix; add a baseline query.
33. Audit other metric families for zero-value sentinel traps (e.g. `PromptEvalMS`, `DecodeMS`, `QueueMS`, `UpstreamMS`).
34. Check whether `ai_meter_upstream_ttft_seconds` on 0ms samples creates negative provider TTFT and whether alerts mishandle it.
35. Update ai-meter `TODO_LIST.md` rows for #3/#5 with issue links and close/cross-link duplicates.
36. Add cross-links in SystemNix #155 to #151 and in ai-meter #5 to `TODO_LIST.md:101`.
37. Check ai-meter `docs/CLIENT_ABORT.md` for required updates after TTFT sentinel fix.
38. Check `docs/GOTCHAS.md` for a new gotcha documenting the zero-value TTFT trap.
39. Add `usage_estimated` semantics to `DOMAIN_LANGUAGE.md` if new fields/labels land.
40. Decide whether `Record.TotalTokens` should exist or ledger-only; include in mapper unification.
41. Run full ai-meter gate (`go test -race ./...`, `buildflow`, `nix flake check`) on any fix branch.
42. Deploy ai-meter fixes via SystemNix after gates; coordinate with owner because restart ends in-flight calls.
43. After deploy, verify live ledger TTFT values on cancelled local streams and live `usage_estimated` counter.
44. Query SigNoz live for local spans and check estimated/zero-TTFT markers after fixes.
45. Add a small runbook note in `docs/services/ai-meter.md` on reading local AI tracking (spend $0, counterfactual, estimates).
46. Add a runbook note in `docs/services/llama-chat.md` on the two lenses sharing one model series until #4 lands.
47. Consider observability for crushrc meter-health fallback (unmetered local calls silent today).
48. Re-check whether ai-meter live binary truly matches lock `a63e190` or has local/module drift; record the derivation.
49. Add a negative test for any new metric family / dashboard placeholder added by #4/#6.
50. Re-run `scripts/post-deploy-check.sh` dashboard comparison after ai-meter deploy and record the output.

## g) QUESTIONS I CANNOT ANSWER MYSELF

1. Which hosted model/price should `counterfactualCosts."qwen4-35b-a3b-uncensored"` use (for example `glm-5.3-flash` or another twin)?
2. Should SystemNix consume `inputs.ai-meter`'s NixOS module directly or keep porting the needed options into its local `modules/nixos/services/ai-meter.nix` fork?
3. For chunk-estimated completions (`usage_estimated`), should the existing full-price policy stand, become zero-price, or stay tokens-only for the dashboard to price (the open owner row at ai-meter `TODO_LIST.md:465`)?
