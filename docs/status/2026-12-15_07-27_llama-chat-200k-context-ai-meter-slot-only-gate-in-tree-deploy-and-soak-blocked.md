# llama-chat 200k context + ai-meter slot-only gate: in tree, verified by eval, deploy and soak blocked by the live IO storm

**Date:** 2026-12-15 07:27 CET · **HEAD at report time:** `edfa93660` · **Host:** evo-x2

**Scope.** This report covers one session: (1) raising the local chat brain's context from 128k to 200k, including crush's two model records; (2) asking whether the brain serves parallel agents (it does not); (3) a ranked "what to improve" answer; (4) executing its items 1-3, of which only item 2 (the ai-meter gate) was landable.

Verified, with the command or artifact named:
`nix eval .#nixosConfigurations.evo-x2.config.services.llama-chat.ctxSize` → `204800`; the rendered router preset read from the store (`c = 204800` on the host posture, `819200` in the 4-slot test posture); the two crush rc lines rendered through `_llama-chat-crush.nix` (`--context-window 204800` on both lenses); the host's rendered meter config (`llama-chat` upstream = `{"slot_only": true, "max_concurrency": 1, "max_wait_seconds": 330}`, zai block unchanged); `nix build .#checks.x86_64-linux.llama-chat-accelerator` green; `scripts/test-llama-chat-catalogue.sh` 27/27; `nix eval .#checks.x86_64-linux.ai-meter-vm.drvPath` green with the new render legs and the moved default-render hash `de738f92`; the negative-test sed anchor replayed against a copy of `llama-chat.nix`.

NOT verified, and why:

- **No deploy ran.** `scripts/deploy.sh:359` refuses a guard trip inside 60 min, and the guard tripped 34 times in the 2 h before this report (last 07:28:16). Nothing in this report is live: the host still serves `--ctx-size 131072` and the deployed meter still has no gate.
- **The 4-slot soak did not run.** io PSI 48-59 % and `MemAvailable` 21.0 GiB at report time; the brain alone is 28.3 GB of weights, so a soak would not fit, let alone finish (2026-12-11: the same load range did not finish a cold load in 15 min).
- **The new negative leg `gate-ignores-slots` was never executed.** I proved its sed pattern matches (grep + replay on a copy of the anchor it mutates), not that the case fires red. `CASES=aimeter bash scripts/negative-test-lints.sh` has not been run.
- **The KV buffer at 204800 was not measured.** The 2.1 GiB (q8_0) / 4.1 GiB (f16) figures are arithmetic from the 2026-12-11 measurement at 131072 cells (1360 MiB), scaled by cell count.
- **`checks.x86_64-linux.llama-chat-accelerator` was not rebuilt after `nix fmt` rewrapped one line in `llama-chat.nix`** (whitespace-only, but the order is wrong).
- `docs/services/architecture-catalog.md` and an untracked `docs/planning/2026-12-15_06-15_SUPERB-…pareto-plan.md` are **another session's** work, present in the tree while I worked; I did not read or touch them.

---

## a) FULLY DONE

| #   | Item                                                                                                                                                                                                                  | Evidence                                                             |
| --- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| a1  | `services.llama-chat.ctxSize` default 131072 → **204800** (200k), with the option description rewritten (KV at 200k, crush compaction arithmetic, measured-at-131072 provenance kept distinct from the scaled number) | `modules/nixos/services/llama-chat.nix:586-590`; eval returns 204800 |
| a2  | The `slots` option description follows the new default (2.1 GiB per slot at q8_0, 4.1 GiB at f16)                                                                                                                     | same file, `slots` description                                       |
| a3  | Both crush lenses inherit it with no second edit: `llama-chat/…` and `llama-chat-thinking/…` render `--context-window 204800`                                                                                         | rendered through the module with the live config                     |
| a4  | evo-x2's `kvCacheType` comment re-derives the window cost (200k: 4.1 GiB f16 → 2.1 GiB q8_0) and keeps the 131072 measurement labelled as the then-default                                                            | `platforms/nixos/system/configuration.nix:1912-1920`                 |
| a5  | `scripts/negative-test-lints.sh` ctx anchor moved with the default (`s                                                                                                                                                | default = 204800;                                                    |
| a6  | `scripts/test-llama-chat-catalogue.sh` fixtures synced to 204800 (3 sites) so the "production preset shape" comment stays true                                                                                        | script 27/27                                                         |
| a7  | `docs/services/llama-chat.md` context bullet rewritten (200k, crush compaction at 184,800, KV numbers), budget bullet, `/props` template line                                                                         | runbook                                                              |
| a8  | `FEATURES.md` llama-chat row says 200k and names `ctxSize` as crush's window                                                                                                                                          | FEATURES.md:125                                                      |
| a9  | ai-meter's `llama-chat` upstream is now a **slot-only gate**: `slot_only = true`, `max_concurrency` derived from `services.llama-chat.slots`, `max_wait_seconds = 330`                                                | `modules/nixos/services/ai-meter.nix` (let + upstream entry)         |
| a10 | The count is **derived, not copied** (`llamaChatSlots`), so a slots flip cannot leave the gate behind; fallback 1 for hosts/VMs without the module                                                                    | same                                                                 |
| a11 | Host-wide class settings (`priorityAgingSeconds`, `interactiveReserve`) now also reach this gate; pinned by a test leg so nobody is surprised                                                                         | `tests/test-ai-meter.nix` leg "must reach the llama-chat gate too"   |
| a12 | Render legs added: gate shape, "only zai and llama-chat are gated", and the slots coupling rendered at a second slot count (`renderConfigAt 2`)                                                                       | `tests/test-ai-meter.nix`; eval green                                |
| a13 | Default-render hash moved deliberately to `de738f92…`, and the hash check's message now prints the actual hash (it used to cost a blind round-trip)                                                                   | same file                                                            |
| a14 | The `interactiveReserve = 2` fixture survives because the VM stubs `services.llama-chat.slots = 4` (a 1-slot gate would fail the reserve assertion)                                                                   | both stub modules                                                    |
| a15 | A new negative leg `gate-ignores-slots` freezes the count at the fixture's 4 and expects the coupling marker                                                                                                          | `scripts/negative-test-lints.sh` (see scope: **unexecuted**)         |
| a16 | `provider-on-ungated-upstream` retargeted from `llama-chat` (now gated) to `synthetic`                                                                                                                                | same file                                                            |
| a17 | `docs/services/ai-meter.md` gained a "local brain has a gate too, of a different kind" subsection: why slot_only, why the count is derived, why 330 s, what it buys and what it does not                              | runbook                                                              |
| a18 | `docs/services/llama-chat.md` gained the matching bullet (visible queue, no throughput)                                                                                                                               | runbook                                                              |
| a19 | CHANGELOG entry for the pair, with Why/What/Proven and an explicit "not live" clause                                                                                                                                  | `CHANGELOG.md` top bullet                                            |
| a20 | The two changed nix files formatted with the pinned formatter (`nix fmt -- <paths>`)                                                                                                                                  | `nix fmt` ran; one canonical rewrap                                  |

## b) PARTIALLY DONE

| #   | Item                                             | State                                                                                                                                                                                                                                   |
| --- | ------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| b1  | **The deploy**                                   | Not run. Blocked by the guard-trip recency gate (34 trips/2 h, io PSI 48-59 %). Both a9-a11 and a1-a3 ride that one deploy.                                                                                                             |
| b2  | **Live verification of the 200k window**         | Impossible before the deploy: the running child still carries `--ctx-size 131072` (read from `/proc` argv). No `/props` `n_ctx_slot` read at 204800 exists.                                                                             |
| b3  | **The slot-only gate's live behaviour**          | Designed and rendered, never served a request. `queue_ms > 0`, the admission gauges and the 330 s budget are unproven on this host.                                                                                                     |
| b4  | **The new negative leg**                         | Written; sed pattern proven to match; the case never run.                                                                                                                                                                               |
| b5  | **Parallel agents (the user's actual question)** | Answered (no: 1 slot), not improved: the soak is item c1.                                                                                                                                                                               |
| b6  | **T08 of the ai-meter plan**                     | Only the gate half landed. `modelState = {}`, `counterfactualCosts`, `localUpstreams`/`embeddingUpstreams` into the SigNoz dashboard render are untouched, so the dashboard cannot yet show the local gate's queue.                     |
| b7  | **Cross-repo bookkeeping**                       | The ai-meter repo's own TODO rows ("Land the SystemNix gate on llama-chat", "Ask SystemNix to retire its two hardcoded llama-chat TTFT rules") are now half-true; I did not edit that repo (different repo, different release cadence). |
| b8  | **Queue bookkeeping**                            | No SystemNix TODO row was minted for the live verification (see e5 and the harvest note at the end).                                                                                                                                    |
| b9  | **Markdown formatting**                          | `dprint check` is red on both runbooks I edited, but on **pre-existing** content (`_Whose 429?_` italics, line 129 of ai-meter.md), not on my bullets. Tree-wide this is the known 2026-12-14 red state. I left it alone on purpose.    |
| b10 | **`llama-chat.nix` canonicality**                | `nix fmt` rewrapped one `lib.optionalString (…)` call that was already in HEAD. The file is now canonical; that HEAD was not is worth knowing.                                                                                          |

## c) NOT STARTED

| #  | Item                                                                                                | Why it did not start                                                                                                                                      |
| -- | --------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| c1 | Qwen4 four-slot soak in the unit's real shape, then `services.llama-chat.slots = 4`                 | Needs a calm window and ~45 GiB; `MemAvailable` is 21 GiB now. Existing row: `docs/todo/ai-stack.md:194`.                                                 |
| c2 | Per-upstream class settings (`interactive_reserve`, `priority_aging_seconds`)                       | Host-wide in the module; with a 1-slot gate any reserve ≥ 1 is impossible, which is why the test stubs 4 slots. A proxy/module change, not a config edit. |
| c3 | Dashboard wiring for the local queue (gate limit/waiting, `queue_ms` panels, local-vs-hosted share) | ai-meter plan T08 remainder (b6).                                                                                                                         |
| c4 | Client-timeout alignment (crush first part 300 s, paperless-triage 300 s vs the 330 s budget)       | Owner decision; see g1.                                                                                                                                   |
| c5 | Slots-flip deploy + verification checklist in the runbook                                           | Follows c1.                                                                                                                                               |
| c6 | Retiring the two hardcoded llama-chat TTFT rules (`_signoz-alerts.nix`)                             | Owner decision D5 in the ai-meter repo; unchanged by this session.                                                                                        |
| c7 | Moving the soak tooling from `~/.local/share/llama-chat-slot-soak/` into `scripts/`                 | Follows c1 (the tooling must first pass on the real brain).                                                                                               |

## d) TOTALLY FUCKED UP

Nothing was damaged: no deploy, no service restarted, no live config changed, no secret touched, and the two eval reds I hit were caught before anything shipped. Four process failures, honestly:

| #  | Failure                                                                                                                                                                                                                                                                                                                                                       | Cost / lesson                                                                                                                              |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------ |
| d1 | **I added a negative-test leg and never ran it.** The session's own standard ("prove the gate, not the text") applies to the gate I wrote. A leg that does not fire is worse than no leg: it reads as coverage.                                                                                                                                               | The cheapest fix is `CASES=aimeter bash scripts/negative-test-lints.sh` (~10 cases, ~2 min each under a storm) in a calm window.           |
| d2 | **I shipped a 330 s wait budget while the consumers allow 300 s** (crush abandons a stream without a first part at 5 min; paperless-triage allows 300 s). The ai-meter runbook says 330 is the number here because it must cover a 149 s cold load, and its own TODO carries the open owner question D2 about exactly this. I followed the doc, not a ruling. | A call that waits 300-330 s is abandoned by the client and the gate answers into the void; the ledger records it as `cancelled`. Needs g1. |
| d3 | **First ai-meter test leg compared the wrong render.** I asserted the gate shape against `fullConfig` (which also carries the host-wide class settings) instead of `defaultConfig`; eval red, fixed by splitting the leg into shape + reach.                                                                                                                  | Cheap, but it shows the fixture's two renders are easy to confused; the new leg comments now say which is which.                           |
| d4 | **Order-of-operations gap:** `nix fmt` touched `llama-chat.nix` _after_ the accelerator check had passed, and I did not rebuild it afterwards. Whitespace-only, but the proof no longer covers the exact bytes in HEAD.                                                                                                                                       | Rebuild the check after any formatter pass, or format before the first check.                                                              |

## e) WHAT WE SHOULD IMPROVE

| #  | Improvement                                                                                                                                  | Why                                                                                                                              |
| -- | -------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| e1 | Run every gate you write, in the same session, or say loudly that you did not (d1)                                                           | An unexecuted negative leg is a false coverage signal                                                                            |
| e2 | Check the **consumer-side** timeout before choosing `max_wait_seconds` (d2)                                                                  | The budget has to end before the client's own clock, or the answer has no reader                                                 |
| e3 | Make the class settings per-upstream (c2)                                                                                                    | With one slot, a host-wide `interactiveReserve` makes gating impossible; the fixture stub is a workaround, not a design          |
| e4 | Measure, never scale, the KV at a new context (scope)                                                                                        | llama.cpp's buffer plan decides; the 2.1 GiB is arithmetic                                                                       |
| e5 | Mint the live-verification obligation into the queue at authoring time                                                                       | As of HEAD there is no SystemNix row that says "after the next deploy, prove `queue_ms` and the gauges move for llama-chat"      |
| e6 | Keep the two runbooks (`ai-meter.md`, `llama-chat.md`) and the ai-meter repo's TODO in the same change when they describe one behaviour (b7) | The plan's T08 is now half-landed and both repos say so differently                                                              |
| e7 | Treat the daemon's batching as attribution risk, not just noise                                                                              | `4c398290f` swept 18 files from several sessions into one heuristic commit; my hunks are unreviewable in it                      |
| e8 | Prefer one combined deploy for a session's related changes from the start                                                                    | Item 1 ("deploy the 200k change") became item 2 ("the gate") and both now wait on the same gate; sequencing was luck, not design |

## f) UP TO 50 THINGS TO GET DONE NEXT

Grouped, tagged with the queue lifecycle vocabulary. Items marked **[dup]** already exist as rows and should be _referenced_, not re-minted.

**Live landing (all blocked on the storm)**

1. `[blocked:deploy]` Run `nix run .#deploy` in a ≥60-min trip-free window; it carries the 200k default, the gate, and whatever else the tree holds.
2. `[blocked:deploy]` Prove the window live: `/props` `n_ctx_slot` = 204800 on the loaded child, `total_slots` = 1.
3. `[blocked:deploy]` Prove crush's record: `crush models` shows `llama-chat/…` with a 204800 window after activation.
4. `[blocked:deploy]` Prove the gate boots: `journalctl -u ai-meter` names `slot_only` for `llama-chat`; `/metrics` `ai_meter_admission_limit{upstream="llama-chat"}` = 1.
5. `[blocked:deploy]` Prove the queue moves: two concurrent completions → the second's ledger line carries `queue_ms > 0`.
6. `[blocked:deploy]` Prove the cold-load budget: after the idle unload, one call waits inside the gate instead of 429ing, and its `queue_ms` is under 330 s.
7. `[ready]` Re-run `llama-chat-accelerator` after any formatter pass on `llama-chat.nix` (d4).
8. `[ready]` `CASES=aimeter bash scripts/negative-test-lints.sh` and record the 12-case verdict (d1).
9. `[ready]` `nix flake check --no-build` once at a quiescent moment; the session never ran the repo-wide walk.
10. `[ready]` `nix build .#checks.x86_64-linux.ai-meter-vm --no-link` in a calm window (eval is green; the VM has not booted with the new upstream entry).
11. `[blocked:push]` Watch the first real `slot_only` lines in `/var/lib/ai-meter/usage.jsonl` and confirm `queue_ms` is present for `llama-chat` and 0 for `synthetic`.

**Parallelism (the user's question)**

12. `[blocked:deploy]` Soak Qwen4 at 4 slots in the unit's real shape — **[dup]** `docs/todo/ai-stack.md:194`.
13. `[blocked:deploy]` Set `services.llama-chat.slots = 4` after a PASS; rollback is `slots = 1`.
14. `[decision]` Choose 2 vs 4 slots and whether every slot keeps 200k (8.4 GiB KV at 4) or the per-slot window shrinks for agent traffic.
15. `[ready]` Move the soak tooling from `~/.local/share/llama-chat-slot-soak/` into `scripts/` with a `--mode chat` entry.
16. `[ready]` Add a soak gate to the runbook table: PASS/FAIL criteria, the wedge verdict, and the memory floor to start from.
17. `[watch]` Instrument prefill re-processing per request (the 2026-12-11 92/713 figure) so slot sizing has a number, not a hunch.
18. `[ready]` Decide whether a second model id of the same GGUF at a smaller context is worth the double load for agent-only traffic.
19. `[watch]` Raise `--cache-ram` only after reading parked-context evictions; today's 8192 MiB holds ~4 full 200k contexts.
20. `[watch]` `--slot-prompt-similarity` (default 0.10) — measure lost prefixes before touching it.

**Gate correctness**

21. `[decision]` Answer g1: keep 330 s, or align to the clients (300 s) and accept cold-load 429s.
22. `[decision]` Per-upstream `interactive_reserve`/`priority_aging_seconds` support (module + proxy) so a 1-slot gate can coexist with a reserve.
23. `[ready]` Document the arrival-order consequence: an InboxClean background call at boot can hold the only slot for up to its whole prefill.
24. `[decision]` The ai-meter repo's open question: `quota_provider` beside `slot_only` — allowed or refused.
25. `[watch]` Confirm no client sets `routing.localFirst` on this host today (checked: none do), so gating cannot silently spend z.ai credits.
26. `[ready]` When the first local-first client appears, its fallback now works — prove it deliberately, not by accident.
27. `[watch]` `ai_meter_admission_outcomes_total{upstream="llama-chat",outcome="timeout"}` is the metric that would show the budget is too short.

**Observability**

28. `[ready]` Wire the ai-meter SigNoz dashboard's local-vs-hosted panels (`localUpstreams`, `embeddingUpstreams`) — T08 remainder (b6).
29. `[ready]` `modelState = {}` on the `llama-chat` upstream so `/v1/models` state is scraped and the "loaded or asleep" question has a metric.
30. `[ready]` `counterfactualCosts` for the chat model, so the savings figure has a hosted twin to compare against.
31. `[watch]` Retire SystemNix's two hardcoded llama-chat TTFT rules once the generic `AI Upstream Hold Slow` rule covers it (D5, other repo).
32. `[watch]` Add the local gate to `docs/agents/monitoring.md`'s attribution checklist (whose 429 / queue or provider / tonight or always) — the third upstream family it now covers.

**Docs, queue, memory**

33. `[ready]` Mint one SystemNix row: "after the next deploy, verify the llama-chat gate and the 200k window live" (e5) — see harvest note.
34. `[ready]` Cross-link the ai-meter runbook's gate subsection from `docs/agents/monitoring.md`.
35. `[ready]` Note in `docs/services/llama-chat.md` that `interactiveReserve` is unusable at 1 slot (c2), so the next reader is not surprised by the eval assertion.
36. `[ready]` Update the ai-meter repo's TODO rows that this landed (b7), in that repo, with this report as the source.
37. `[ready]` Add the 200k window to `docs/DOMAIN_LANGUAGE.md`'s Local AI table (context, compaction threshold) if the glossary is meant to carry numbers.
38. `[watch]` Re-take the KV measurement in the server's own log after the deploy and replace the scaled 2.1 GiB with the measured line (e4).
39. `[ready]` Record in AGENTS.md that `ctxSize` is the single knob behind both the server window and crush's records — one sentence, so the next swap does not hunt.
40. `[watch]` Decide whether the plain lens (commit daemon, budget-bound turns) wants 204800 at all, or a smaller declared window for cheaper compaction.

**Process / hygiene**

41. `[ready]` Format before the first check, not after (d4).
42. `[ready]` When a check's message cannot tell you the actual value, fix the message (done for the render hash).
43. `[ready]` Prove a negative leg's sed anchor against a copy _and_ run the case; the first half is not the gate (d1).
44. `[watch]` Watch for the daemon sweeping another session's files into your commit; state it in the report, do not co-verify it (e7).
45. `[ready]` `dprint check` is red on the two runbooks I touched — decide whether touched files get a scoped format pass (with the pipe-in-code-span escape first) or stay as they are.
46. `[watch]` Keep the 200k change and the gate in one deploy when possible (e8); the battery is the expensive half.
47. `[ready]` After the deploy, re-read `docs/todo/ai-stack.md:13` (hipBLASLt + q8_0 KV) — the same deploy may close it.
48. `[watch]` If the storm persists past the next 24 h, check whether the llama-chat cold-load treadmill is part of the load (it reads 43.65 GB per load).
49. `[ready]` Verify the gate does not change `ai-meter`'s startup validation on the locked rev (`a63e1904` supports `slot_only`; the VM boot is the proof, item 10).
50. `[watch]` Revisit this report's "not verified" list after the deploy; every line there is a cheap command.

## g) QUESTIONS I CANNOT ANSWER MYSELF

1. **The wait budget: 330 s or 300 s?** The ai-meter runbook (and its plan) say 330 s on this host, because the brain's cold load takes ~149 s and the module default 30 s would 429 every legitimate cold call. But crush abandons a stream with no first part after 300 s and paperless-triage allows a call 300 s, so a call that actually waits out 330 s has no client left. Do you want the budget kept at 330 (cold-load safety, some abandoned calls), lowered to ~240 (fits every consumer, a cold call beyond it gets a fast 429 and re-sends), or decided per client? The ai-meter repo carries this as its open question D2.
2. **When the soak passes: 2 slots or 4, and does every slot keep the full 200k?** 2 slots ≈ 4.2 GiB of KV at 200k, 4 slots ≈ 8.4 GiB, on top of 28.3 GB of weights; `MemAvailable` has ranged from 10 to 46 GiB this week (21 GiB right now). Fewer slots with the full window keeps agents' long contexts intact; 4 slots with a smaller per-slot window is cheaper and serves more conversations. I cannot pick your memory/parallelism trade-off.
3. **Do you want the deploy armed or held?** `scripts/deploy-when-quiescent.sh --fire` would poll until the tree and the guard are quiet and then switch, unattended, at an hour nobody chose; or I hold it and you fire `nix run .#deploy` in a window you pick. Both are correct; the choice is who owns the switch.

---

**Harvest note (deliberate, per the TODO rules).** §f was NOT harvested into `TODO_LIST.md` at authoring time because you asked this report to wait for instructions, and because items 1-6 depend on one deploy that cannot run yet. Existing rows already own the two structural items: `docs/todo/ai-stack.md:194` (soak + slots flip) and `docs/todo/ai-stack.md:13` (deploy-time verification of the same unit). Item 33 is the one genuinely new obligation (verify the gate live); it should be minted together with closing one of those rows, not beside them. Nothing here is entombed: every item names a command or a file.
