# ai-meter local-AI tracking: trustworthy TTFT and accounting, thinking-mode visibility, estimated-usage surfaces, host local observability (Pareto plan, 15 tasks, 78 steps)

- **Created:** 2026-12-16 19:32 CET (`date` CLI).
- **EXECUTING (instance crush session 2026-12-16T19:45 CET, 2026-12-16 20:06 CET, HEAD `4f2d14f3d`):** executing (see AGENTS.md plan-execution tombstone)
- **Date:** 2026-12-16 19:32 CET (`date` CLI). **Tree:** SystemNix HEAD `5f99d3657`; ai-meter master `b2474c9` (2026-12-16). Other sessions commit continuously.
- **Request:** From the session that audited ai-meter's Qwen4 thinking vs non-thinking tracking and filed ai-meter #3-#6 and SystemNix #155: read/understand/research/reflect; break down into actionable steps; identify the 20 percent for 80 percent, 4 percent for 64 percent and 1 percent for 51 percent plus the rest to 100 percent; build a very comprehensive plan of 30 to 100 minute tasks covering ALL TODOs; break that into steps of at most 12 minutes each covering ALL TODOs; sort by importance, impact, effort and customer value; write this plan with an execution graph; commit and push.
- **Status:** PLANNED, not executing. Before any task runs: `scripts/plan-marker.sh <this file> start "<instance>"` and commit the marker (AGENTS.md "Plan-execution tombstone").
- **Outcome this plan buys:** local Qwen4 traffic on evo-x2 becomes trustworthy to read and act on: TTFT averages stop counting never-answered calls as 0 ms, cancelled-stream token estimates are marked wherever read, thinking vs non-thinking calls and reasoning tokens are separable, the host shows local share and counterfactual savings instead of only $0 spend, and every follow-up from the 2026-12-16 audit has an owner, a verification and an out-of-scope boundary.
- **Cost:** about 17 hours across ai-meter and SystemNix work, plus a deploy window and three owner decisions. Tier 1 (the first 1 percent) is small and independent of the host deploy.

## 0. Inputs and scope (verified in the 2026-12-16 audit)

- Status report: `docs/status/2026-12-16_18-53_ai-meter-qwen4-tracking-audit-and-issue-filing-status.md` (read in full).
- Filed issues, all open and verified at plan time:
  - ai-meter #3: streamed calls that end before the first byte record a 0 ms TTFT sample.
  - ai-meter #4: track thinking mode, reasoning effort and reasoning tokens per call.
  - ai-meter #5: `ledgerEntry.call()` drops `UsageEstimated`, `Admission`, `Attempts`, `QueueMS`, `UpstreamCode`.
  - ai-meter #6: expose `usage_estimated` per call in spans, report and labelled metrics.
  - SystemNix #155: wire `localUpstreams`, `embeddingUpstreams`, `counterfactualCosts`, `modelState` on evo-x2.
- Related open issue, not duplicated: SystemNix #151 (consume project-owned dashboards: ai-meter, browser-history, dns).
- Existing ai-meter backlog row: `TODO_LIST.md:101` (ledger storage type / `call()` drops fields); owner decision at `TODO_LIST.md:465` (price of chunk-estimated completion).
- Source anchors from the audit: `internal/meter/answer.go:146` (`callRecord` leaves `TTFTMS` zero), `internal/meter/metrics.go:314` (`rec.Stream && rec.TTFTMS >= 0`), `internal/meter/ledger.go:183-184`, `internal/meter/usage.go:20,32,92-120` (no thinking/reasoning fields), `internal/meter/ledger_entry.go:84` (`call()` mapper), `internal/meter/span.go:162-182` (no `usage_estimated` attribute), `internal/meter/metrics_outcome.go:125-136` (unlabelled estimate counter), `internal/meter/ledger_report_fold.go:63` (report ignores estimated flag).
- SystemNix anchors: `modules/nixos/services/ai-meter.nix:107-122` (local template, only `costs` passed), `flake.lock` ai-meter rev `a63e190` (2026-12-11), `platforms/nixos/system/configuration.nix:1959` (`llama-chat.slots = 4`), `modules/nixos/services/_llama-chat-crush.nix` (two lenses over one served model).
- Live evidence at audit time: 580 `llama-chat` ledger lines today (545x200, 28x499, 7x502, 56 `usage_missing`, 44,077,279 prompt and 209,605 completion tokens, all one model label); live config lacks `counterfactual_costs` and `model_state`; live `/metrics` has `ai_meter_usage_estimated_total 4`, `ai_meter_metering_errors_total 3`, and the TTFT count includes never-answered streams.
- Not researched for this plan, on purpose: no new live probes, no unrelated SystemNix subsystems, no implementation of the issues. The audit's evidence is the basis.

## 1. Pareto breakdown: what really moves the result

### 1 percent that delivers 51 percent

**T01 + T02 (the two correctness fixes).** The smallest changes that make existing numbers trustworthy: initialise the TTFT sentinel so never-answered streams stop reading as sub-millisecond answers, and make the ledger round-trip stop dropping fields. Under an hour of code and tests each; they remove the "tracking feels buggy" doubt from every average, alert and replay path before any new feature is added.

### 4 percent that delivers 64 percent

**T03 + T05 + T10 (thinking-mode model, estimate visibility, host local config).** With the two bugs fixed: record the thinking signal and reasoning tokens so Qwen4's two lenses stop collapsing into one series; mark estimated tokens on spans/report/labels; set `localUpstreams`, `embeddingUpstreams`, `counterfactualCosts` and `modelState` on the host so the dashboard actually shows local share and savings. These make the local-AI question answerable end to end.

### 20 percent that delivers 80 percent

**T04 + T07 + T09 + T11 + T12 (surfaces, proof, module bump, dashboard migration, host verification).** The new fields reach metrics, spans and dashboard panels; a live wire capture proves the thinking body survives crush -> ai-meter -> llama.cpp; SystemNix's copied module catches up; the project-owned dashboard replaces the local template (#151); local panels and target policies are verified on live data.

### The other 80 percent to reach 100 percent

**T06 + T08 + T13 + T14 + T15 (audit, docs, gates, deploy, runbooks).** Zero-value sentinel audit across other fields, TTFT baselines and alert behavior, documentation and cross-links, all quality gates and negative tests, the coordinated deploy and post-deploy checks, and runbook/fallback notes. This closes the work with evidence and leaves no known loose ends.

## 2. Comprehensive task table (30 to 100 minutes, all TODOs, sorted by importance/impact/effort/value)

Priority key: P0 = correctness blocker; P1 = high customer value; P2 = enables verification or docs; P3 = polish. Impact and effort are 1-5 (5 highest); Value is the operator/customer result.

| ID  | Task                                                                                                    | Covers N#               | Impact | Effort | Value                                                                           | Priority | Depends            | Minutes |
| --- | ------------------------------------------------------------------------------------------------------- | ----------------------- | ------ | ------ | ------------------------------------------------------------------------------- | -------- | ------------------ | ------- |
| T01 | Fix TTFT zero-sample bug (#3): failing tests, `callRecord` sentinel, live baseline for TTFT alerts      | N1, N2, N3, N4          | 5      | 2      | High: trustworthy TTFT and alert thresholds                                     | P0       | none               | 80      |
| T02 | Fix ledger mapper drift (#5) and settle `TotalTokens` ownership in `Record` vs ledger                   | N5, N6, N40             | 4      | 2      | High: replay cannot silently lose call facts                                    | P0       | none               | 60      |
| T03 | Add thinking mode, reasoning effort and reasoning-token model in ai-meter (#4 core)                     | N12, N13, N14, N15      | 5      | 4      | High: Qwen4 plain vs thinking separable per call                                | P1       | none               | 90      |
| T04 | Surface thinking/reasoning in metrics, spans and dashboard (#4 surfaces)                                | N16, N17, N18           | 4      | 4      | High: thinking share, effort and token cost visible                             | P1       | T03                | 90      |
| T05 | Expose `usage_estimated` in spans, report, labelled metrics and docs (#6)                               | N7, N8, N9, N10, N11    | 4      | 3      | High: estimates distinguishable from measured tokens                            | P1       | T02                | 80      |
| T06 | Audit other sentinel fields and provider TTFT behavior; capture TTFT baseline                           | N32, N33, N34           | 4      | 3      | Medium: prevents the next zero-value trap                                       | P2       | T01                | 60      |
| T07 | Live wire capture of thinking and plain lenses through ai-meter                                         | N19, N20                | 4      | 2      | High: forwarding is proven, not inferred from source                            | P1       | T03                | 45      |
| T08 | Update ai-meter TODO rows, cross-links, CLIENT_ABORT, GOTCHAS and DOMAIN_LANGUAGE                       | N35, N36, N37, N38, N39 | 3      | 2      | Medium: next session starts from current truth                                  | P2       | T01, T02, T03      | 60      |
| T09 | Bump/port SystemNix ai-meter module options (counterfactual, local, embedding, modelState)              | N21, N22, N48           | 5      | 4      | High: host gains the local observability vocabulary                             | P1       | none               | 90      |
| T10 | Wire local observability config on evo-x2 (local/embedding upstreams, modelState, counterfactual price) | N23, N24, N25           | 5      | 3      | High: local share and savings become real                                       | P1       | T09                | 60      |
| T11 | Migrate SystemNix to project-owned ai-meter dashboard (#151) and keep drift check                       | N26, N27                | 4      | 4      | High: local dashboard matches the emitting code                                 | P2       | T09                | 80      |
| T12 | Verify local panels and local $0 spend; investigate zero-chunk 499/502 token loss and 502 policy        | N28, N29, N30, N31      | 4      | 3      | Medium: confirms what the board means and closes accounting edge cases          | P2       | T10, T11           | 60      |
| T13 | Run ai-meter quality gates and add negative test for new metrics/dashboard surfaces                     | N41, N49                | 4      | 2      | High: the change is shippable and guarded                                       | P2       | T01, T03, T04, T05 | 60      |
| T14 | Deploy ai-meter fixes through SystemNix; verify live ledger, metrics, SigNoz and dashboard drift        | N42, N43, N44, N50      | 5      | 4      | High: results exist in production, not only in source                           | P2       | T10, T11, T13      | 90      |
| T15 | Runbook notes and crushrc meter-health fallback observability                                           | N45, N46, N47           | 3      | 3      | Medium: next operator knows how to read local AI and when it bypasses the meter | P3       | T14                | 45      |

## 3. 12-minute step table (every task broken down, all TODOs, same priority order)

Each step is at most 12 minutes; a step is done when its verification passes.

| Step  | Parent | Action                                                                                                                                      | Covers                  | Minutes | Done when                                                                      |
| ----- | ------ | ------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------- | ------- | ------------------------------------------------------------------------------ |
| T01.1 | T01    | Add failing unit test for a streamed 499 before first byte; assert ledger `ttft_ms` is -1 and no TTFT sum/count sample                      | N1                      | 12      | test fails on HEAD for the right reason                                        |
| T01.2 | T01    | Add failing tests for streamed gate 429 timeout/circuit and streamed 502 transport error                                                    | N3                      | 12      | both tests fail on HEAD with 0 ms TTFT                                         |
| T01.3 | T01    | Initialise `TTFTMS: -1` in `callRecord` and audit every `Record` constructor that creates a stream record                                   | N2                      | 10      | focused tests pass; no constructor leaves the sentinel unset                   |
| T01.4 | T01    | Run focused ai-meter tests and inspect `/metrics` rendering assertions for TTFT families                                                    | N2                      | 8       | `go test ./internal/meter -run 'TTFT\|Abort\|Stream'` passes                   |
| T01.5 | T01    | Capture the pre-fix live TTFT/alert baseline for `llama-chat` and record it under `~/.cache/ai-meter-issues/`                               | N4, N32                 | 12      | baseline note names query, count and date                                      |
| T02.1 | T02    | Add round-trip test preserving `UsageEstimated`, `Admission`, `Attempts`, `QueueMS`, `UpstreamCode`, `Probed`, `Priority`, `TransportError` | N6                      | 12      | test fails on HEAD for the dropped fields                                      |
| T02.2 | T02    | Copy the missing fields in `ledgerEntry.call()` (or introduce the shared storage view if chosen)                                            | N5                      | 12      | round-trip test passes                                                         |
| T02.3 | T02    | Decide whether `TotalTokens` belongs on `Record`; record the decision and update mapper/tests if yes                                        | N40                     | 10      | decision recorded in code comment or issue #5                                  |
| T02.4 | T02    | Run replay/window/ledger tests and document the round-trip invariant in GOTCHAS                                                             | N5, N6                  | 12      | `go test ./internal/meter -run 'Replay\|Ledger'` passes                        |
| T03.1 | T03    | Write the label vocabulary decision in issue #4: thinking off/on/effort values, cardinality bound, null behavior                            | N13                     | 12      | vocabulary approved or recorded with open question                             |
| T03.2 | T03    | Extend `RequestInfo` and `ParseRequest` for `reasoning_effort`, `thinking`, `chat_template_kwargs.enable_thinking`                          | N12                     | 12      | parser tests cover llama.cpp and OpenAI shapes                                 |
| T03.3 | T03    | Extend `usageRaw`/`Usage` to read reasoning token counts where the protocol reports them                                                    | N14                     | 12      | extraction tests cover present/absent/malformed fields without metering errors |
| T03.4 | T03    | Add reasoning fields to `Record` and `ledgerEntry`, update append/call and round-trip tests                                                 | N15                     | 12      | round-trip test covers the new fields                                          |
| T03.5 | T03    | Add tests for plain vs thinking request bodies and reasoning-token parsing edge cases                                                       | N12, N14                | 12      | package tests pass; malformed fields degrade safely                            |
| T03.6 | T03    | Run focused tests and inspect a sample ledger line via a local test stack                                                                   | N15                     | 10      | one test ledger line shows mode/effort/reasoning facts                         |
| T04.1 | T04    | Choose metric shape for mode (label vs sibling family) and write metric tests                                                               | N13                     | 12      | metric family tests pin the chosen shape                                       |
| T04.2 | T04    | Add reasoning token metric family if upstream reports it; add tests and exposition golden update                                            | N16                     | 12      | `/metrics` test shows the new family                                           |
| T04.3 | T04    | Add span attributes for thinking mode/effort/reasoning tokens and span tests                                                                | N16                     | 12      | span test asserts attributes for both modes                                    |
| T04.4 | T04    | Add dashboard panels comparing thinking vs plain calls and reasoning tokens; renderer tests                                                 | N17                     | 12      | dashboard render test covers new placeholders/queries                          |
| T04.5 | T04    | Run dashboard/PromQL family guard tests after panel changes                                                                                 | N17                     | 10      | `nix flake check` dashboard families pass                                      |
| T04.6 | T04    | Verify with a live or `/props` probe whether llama.cpp reports reasoning tokens; record result                                              | N18                     | 12      | issue #4 notes observed support or absence                                     |
| T05.1 | T05    | Add `ai_meter.usage_estimated` span attribute and tests (present only for estimated calls)                                                  | N8                      | 12      | span tests pass for estimated and measured calls                               |
| T05.2 | T05    | Add estimated calls/tokens fields to `LedgerSummary` and report fold; add report tests                                                      | N9                      | 12      | report JSON test shows per-cell estimates                                      |
| T05.3 | T05    | Decide labelled counter vs sibling for `ai_meter_usage_estimated_total`; implement and test                                                 | N10                     | 12      | metrics test pins chosen labels                                                |
| T05.4 | T05    | Update dashboard queries/alerts and promtool fixtures for the estimated label choice                                                        | N10                     | 12      | promql/alert checks pass                                                       |
| T05.5 | T05    | Update README, DASHBOARD.md and report JSON docs for estimated surfaces                                                                     | N11                     | 12      | docs describe every new field/attribute                                        |
| T05.6 | T05    | Resolve replay semantics for estimated calls (count or not) and implement/test                                                              | N7                      | 12      | decision recorded and replay test passes                                       |
| T06.1 | T06    | Audit every `Record` literal and sentinel field (`TTFTMS`, `PromptEvalMS`, `DecodeMS`, `QueueMS`, `UpstreamMS`)                             | N33                     | 12      | checklist note lists each constructor and outcome                              |
| T06.2 | T06    | Check `providerTTFTMS()` on zero/negative samples; add a regression test if needed                                                          | N34                     | 12      | test pins provider TTFT behavior for aborted streams                           |
| T06.3 | T06    | Re-check TTFT count vs request count after T01 and record baseline delta for `llama-chat`                                                   | N32                     | 12      | baseline note names both counts and explains difference                        |
| T07.1 | T07    | Start a capture harness for plain and thinking lenses through ai-meter (scratch dir, no prod load)                                          | N19                     | 12      | harness can send both request shapes to the mock/real path                     |
| T07.2 | T07    | Capture the thinking request through ai-meter and verify `enable_thinking` plus `reasoning_effort` reach upstream                           | N19                     | 12      | captured body/headers show both fields intact                                  |
| T07.3 | T07    | Capture the plain request and confirm neither thinking field is added                                                                       | N20                     | 12      | diff of two captures shows only expected differences                           |
| T07.4 | T07    | Save evidence and comment on issue #4 (or #3 if relevant)                                                                                   | N19, N20                | 8       | issue comment links the evidence path                                          |
| T08.1 | T08    | Update ai-meter `TODO_LIST.md` row 101 and add issue links for #3, #4, #5, #6                                                               | N35                     | 12      | rows name issue numbers and current state                                      |
| T08.2 | T08    | Cross-link SystemNix #155 with #151 and ai-meter #5/TODO row 101                                                                            | N36                     | 10      | both issue bodies/comments carry the cross-links                               |
| T08.3 | T08    | Update `docs/CLIENT_ABORT.md` for the TTFT sentinel fix and estimated surfaces                                                              | N37                     | 12      | doc matches tests                                                              |
| T08.4 | T08    | Add the zero-value TTFT sentinel gotcha to `docs/GOTCHAS.md`                                                                                | N38                     | 10      | gotcha cites the bug and the fix                                               |
| T08.5 | T08    | Add `DOMAIN_LANGUAGE.md` terms for thinking mode and estimated usage (if new terms land)                                                    | N39                     | 10      | terms match code vocabulary                                                    |
| T08.6 | T08    | Run docs formatting/checks on the changed docs                                                                                              | N35, N36, N37, N38, N39 | 12      | docs checks pass                                                               |
| T09.1 | T09    | Record old ai-meter lock rev and float/update to target master, noting exact new rev                                                        | N21                     | 12      | `flake.lock` diff names old/new revs                                           |
| T09.2 | T09    | Diff ai-meter module against SystemNix local copy and list options/renders to port                                                          | N22                     | 12      | written diff checklist in the task scratch note                                |
| T09.3 | T09    | Port or consume `counterfactualCosts`, `localUpstreams`, `embeddingUpstreams`, per-upstream `modelState`                                    | N22                     | 12      | module option surface evaluates                                                |
| T09.4 | T09    | Add/adjust checks for module render/config summary to cover the new options                                                                 | N22                     | 12      | module check asserts new fields                                                |
| T09.5 | T09    | Evaluate evo-x2 ai-meter module with the new options (targeted eval)                                                                        | N22                     | 12      | eval returns the rendered config with new fields                               |
| T09.6 | T09    | Verify live binary vs lock rev drift and record whether live matches `a63e190` or another derivation                                        | N48                     | 12      | drift note names live deriver or store path evidence                           |
| T09.7 | T09    | Run targeted flake checks for ai-meter module and tests                                                                                     | N21, N22                | 12      | targeted checks pass                                                           |
| T10.1 | T10    | Set `localUpstreams = [ "llama-chat" ]` and `embeddingUpstreams = [ "llama-embeddings" ]` in evo-x2 config                                  | N23                     | 12      | eval config shows both lists                                                   |
| T10.2 | T10    | Set `modelState = { }` on the `llama-chat` upstream and inspect rendered config                                                             | N24                     | 10      | rendered config has `model_state` for llama-chat                               |
| T10.3 | T10    | Decide hosted twin/price for `counterfactualCosts."qwen4-35b-a3b-uncensored"` with owner and set it                                         | N25                     | 12      | decision recorded; config carries the row                                      |
| T10.4 | T10    | Add check-config / render assertions for local config fields                                                                                | N23, N24, N25           | 12      | checks fail if any field is dropped                                            |
| T10.5 | T10    | Run `ai-meter check-config` equivalent/build check and inspect secret-free summary                                                          | N23, N24, N25           | 12      | summary names local upstream, counterfactual row, model-state read             |
| T11.1 | T11    | Switch SystemNix dashboard to `inputs.ai-meter.lib.signoz.dashboard { costs; counterfactualCosts; localUpstreams; embeddingUpstreams; }`    | N26                     | 12      | rendered dashboard diff shows project-owned template                           |
| T11.2 | T11    | Delete `_ai-meter-dashboard.nix` and local `dashboards/ai-meter.json` references; keep UUID, viewer, provisioner                            | N26                     | 12      | no stale local template reference remains                                      |
| T11.3 | T11    | Update dashboard/signoz guard checks and provisioner fixtures for the new source                                                            | N26                     | 12      | `nix flake check` for signoz/dashboard passes                                  |
| T11.4 | T11    | Verify post-deploy drift comparison reads the rendered project file                                                                         | N27                     | 12      | drift script/fixture test passes against new file path                         |
| T11.5 | T11    | Run targeted SystemNix eval/checks covering dashboard migration                                                                             | N26, N27                | 12      | targeted checks pass                                                           |
| T12.1 | T12    | Verify Local Share / Saved By Staying Local panels are non-zero after local calls                                                           | N28                     | 12      | live query or dashboard read shows non-zero values                             |
| T12.2 | T12    | Verify local calls remain absent from Spend panels and document why                                                                         | N29                     | 10      | note explains counterfactual vs `costs` behavior                               |
| T12.3 | T12    | Investigate zero-chunk 499/502 cases for token loss; draft estimate/fallback options                                                        | N30                     | 12      | written options with data from ledger                                          |
| T12.4 | T12    | Decide and record the 502 `usage_missing` accounting policy with owner                                                                      | N31                     | 12      | policy recorded on issue #3/#6 or TODO                                         |
| T13.1 | T13    | Run `go test -race ./...` in ai-meter                                                                                                       | N41                     | 12      | suite green                                                                    |
| T13.2 | T13    | Run the ai-meter quality gate (`buildflow --build-mode dev` scope)                                                                          | N41                     | 12      | gate green or documented host pressure block                                   |
| T13.3 | T13    | Run `nix flake check` for ai-meter checks                                                                                                   | N41                     | 12      | checks green                                                                   |
| T13.4 | T13    | Add one negative test/leg for a new metric family or dashboard placeholder                                                                  | N49                     | 12      | negative leg fails on mutated source and passes restored                       |
| T13.5 | T13    | Re-run focused gates after negative test addition and record results                                                                        | N41, N49                | 12      | final gate note lists commands and outcomes                                    |
| T14.1 | T14    | Commit and push ai-meter fixes after gates; note changed issue numbers                                                                      | N42                     | 12      | commits pushed and issue comments updated                                      |
| T14.2 | T14    | Prepare the coordinated SystemNix deploy (clean worktree, derivation identity, restart warning)                                             | N42                     | 12      | deploy pre-check and identity note ready                                       |
| T14.3 | T14    | Run the deploy and keep the session alive through completion                                                                                | N42                     | 12      | deploy log reaches `deploy exited code=0` and summary                          |
| T14.4 | T14    | Verify live ledger TTFT values and `ai_meter_usage_estimated_total` after deploy                                                            | N43                     | 12      | live sample lines show -1 on aborted streams and expected estimate count       |
| T14.5 | T14    | Query SigNoz local spans for estimated/zero-TTFT markers after deploy                                                                       | N44                     | 12      | query result recorded or gap reported                                          |
| T14.6 | T14    | Run post-deploy dashboard drift check and record output                                                                                     | N50                     | 12      | PASS line reports live dashboards equal their files                            |
| T14.7 | T14    | Record final evidence and close/update all five issues with links                                                                           | N42, N43, N44, N50      | 12      | issues reflect deployed state or remaining blockers                            |
| T15.1 | T15    | Add local-AI tracking note to `docs/services/ai-meter.md` (spend $0, counterfactual, estimates)                                             | N45                     | 12      | runbook updated and reviewed                                                   |
| T15.2 | T15    | Add llama-chat two-lens shared model-series note to `docs/services/llama-chat.md` until #4 lands/ships                                      | N46                     | 12      | runbook updated                                                                |
| T15.3 | T15    | Design or implement observability for crushrc meter-health fallback (unmetered path)                                                        | N47                     | 12      | concrete proposal or code+tests recorded                                       |
| T15.4 | T15    | Final plan review: map every N# to a completed task or explicit follow-up                                                                   | N45, N46, N47           | 10      | checklist shows 50/50 coverage                                                 |

## 4. Execution graph

```mermaid
flowchart TD
  T01["T01 TTFT zero-sample fix (#3)"] --> T06["T06 Sentinel audit + TTFT baseline"]
  T01 --> T08["T08 Docs/TODO cross-links"]
  T02["T02 Ledger mapper fix (#5)"] --> T05["T05 Estimated-usage surfaces (#6)"]
  T02 --> T08
  T03["T03 Thinking/reasoning core (#4)"] --> T04["T04 Thinking surfaces"]
  T03 --> T07["T07 Live wire capture"]
  T03 --> T08
  T04 --> T13["T13 Gates + negative tests"]
  T05 --> T13
  T01 --> T13
  T06 --> T14["T14 Deploy + live verification"]
  T07 --> T14
  T08 --> T14
  T09["T09 SystemNix ai-meter module bump"] --> T10["T10 Host local config"]
  T09 --> T11["T11 Project-owned dashboard (#151)"]
  T10 --> T12["T12 Verify local panels + 499/502 policy"]
  T11 --> T12
  T10 --> T14
  T11 --> T14
  T12 --> T14
  T13 --> T14
  T14 --> T15["T15 Runbooks + fallback observability"]
```

## 5. Guardrails (do not worsen the system)

- Never edit or commit unrelated other-session files: at plan time SystemNix had `.docs-gates-preflight.json`, `platforms/nixos/desktop/quickshell.nix` modified and `scripts/broadwell-verify.sh`, `tests/broadwell-deploy-scenarios.sh` staged. Commit plan/status pathspec-only.
- Do not force-enable services, do not deploy from a dirty shared tree without derivation-identity proof, and do not restart ai-meter casually: a restart ends every in-flight call.
- Owner decisions must be answered before their steps: hosted twin price (T10.3), SystemNix module consumption mode (T09.2/T09.3), chunk-estimate pricing policy (T05.6 / TODO row 465), 502 usage-missing policy (T12.4).
- Treat `llama-chat` as a shared production AI path: wire-capture tests use a mock or a scratch port, never an active owner session; never send requests when the brain is sleeping/loading unless explicitly scheduled.
- Keep markdown tables free of unescaped pipes inside code spans; run the repository formatter on changed files before commit.

## 6. Owner questions carried forward

1. Which hosted model/price should `counterfactualCosts."qwen4-35b-a3b-uncensored"` use?
2. Should SystemNix consume `inputs.ai-meter`'s NixOS module directly or keep porting options into its local module?
3. For chunk-estimated completions, should the full-price policy stand, become zero-price, or stay tokens-only for the dashboard to price (`TODO_LIST.md:465`)?

## 7. Plan-wide acceptance criteria

- ai-meter #3 fixed: a streamed call ending before its first byte writes `ttft_ms: -1` in the ledger and adds no `ai_meter_ttft_seconds_*` or `ai_meter_upstream_ttft_seconds_*` sample.
- ai-meter #5 fixed: a ledger-entry round-trip preserves `UsageEstimated`, `Admission`, `Attempts`, `QueueMS`, `UpstreamCode`, `Probed`, `Priority`, `TransportError`, `TTFTMS`, `PromptEvalMS` and `DecodeMS`.
- ai-meter #4 shipped: thinking and plain requests produce distinct ledger/metric/dashboard views and reasoning tokens are exposed when the upstream reports them.
- ai-meter #6 shipped: spans carry an estimated-usage marker, report cells expose estimated calls/tokens, and the estimate metric is attributable by client/upstream/model.
- SystemNix #155 shipped: evo-x2 renders `localUpstreams`, `embeddingUpstreams`, `counterfactualCosts` and `llama-chat` `modelState`; live Local Share and Saved By Staying Local are non-zero after local calls while Spend stays $0.
- SystemNix #151 shipped for ai-meter: the provisioned dashboard equals the project-owned rendered file and the post-deploy drift check passes.
- All gates green (`go test -race ./...`, ai-meter buildflow, `nix flake check`), live post-deploy checks recorded, and every one of N1-N50 is marked done or explicitly deferred with an owner question.
