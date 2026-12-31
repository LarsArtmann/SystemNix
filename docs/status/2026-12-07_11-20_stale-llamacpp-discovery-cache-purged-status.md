# Stale llamacpp Discovery-Cache Purge — Session Status & Self-Review

**Date:** 2026-12-07 11:20 CET · **Session scope:** single ask + follow-up deletion
**HEAD at report time:** `2e52b3496` (git rev-parse --short, quoted verbatim)

---

## Scope Line — what this report VERIFIED vs NOT verified

**Session task:** user asked (1) why `/data/ai/models/jan/llamacpp/models/sentence-transformer-mini/model.gguf` is registered in Crush, then (2) "can you 'delete it'?" This report covers only that work and what the session's own tool output surfaced. No repo files were changed by the work itself; the only repo artifact is this report.

### Verified here (fresh commands, all run 2026-12-07 11:00–11:15)

| # | Claim                                                                                                                                                                                             | Command / artifact                                                                                 |
| - | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------- |
| 1 | `crush models` listed `llamacpp//data/ai/models/jan/llamacpp/models/sentence-transformer-mini/model.gguf` before deletion                                                                         | `crush models 2>&1 \| grep -i 'llamacpp\|sentence'` → 1 match                                      |
| 2 | The entry lived ONLY in `~/.local/share/crush/discovered_models/llamacpp.json` (365 B, mtime 2026-10-29 21:54)                                                                                    | `ls -la ~/.local/share/crush/discovered_models/` → single file                                     |
| 3 | Cache content: one model, id/name = full GGUF path, `base_url :8899/v1`, ctx 512, zero pricing                                                                                                    | `cat` of the file (read verbatim)                                                                  |
| 4 | Data-dir `~/.local/share/crush/crush.json` had NO llamacpp provider (`providers` keys: gemini, hyper, kimi-coding, minimax, zai; `.providers.llamacpp` = null)                                    | `env jq '.providers \| keys'` + `.providers.llamacpp`                                              |
| 5 | :8899 (ad-hoc server) dead; :8850 + :8851 (llama-chat) listening                                                                                                                                  | `ss -ltn` output read line-by-line                                                                 |
| 6 | Deletion executed and effective: `trash` rc 0, dir empty, post-delete `crush models` grep rc=1 (no match)                                                                                         | command chain + trash receipt                                                                      |
| 7 | Deletion recoverable                                                                                                                                                                              | `trash-list` → `2026-12-07 11:08:48 /home/lars/.local/share/crush/discovered_models/llamacpp.json` |
| 8 | Live crushrc (`/nix/store/zvlf4sn1q8…-hm_crushcrushrc`): `llamacpp` provider STILL declared (line 125, `:8899`); llama-chat lines present (193–194 direct, 207 metered via `:8107/v1/llama-chat`) | `readlink -f` + `grep -n 'llamacpp\|llama-chat'`                                                   |
| 9 | No TODO row tracked the cache file; adjacent rows exist (ai-stack.md:138 alias cosmetics; pipeline.md:31 rollout; security.md:22 `:8899` keeper decision; TODO_LIST:3130 AI-page `:8899` probe)   | `grep -n` over TODO_LIST.md + docs/todo/*.md                                                       |

### NOT verified here (named gaps, with why)

- **Which generation/deploy landed the llama-chat feature.** The 2026-11-30 report says "still not live"; :8850/:8851 now listen and the live rc carries the llama-chat lines. Attribution requires journal/generation research — deliberately NOT done (user instruction: report only this session's run).
- **Functional llama-chat smoke.** Ports probed only; no inference fired; "assert WHICH entity served it" discipline not executed (out of scope).
- **ai-meter metered override health** (rc line 207 health gate, `/run/ai-meter-keys/crush` key presence) — not probed.
- **Dangling picker defaults.** `projects.json` (70 KB) and any persisted per-project default pointing at the purged `llamacpp//…` id — not grepped; a dangling picker entry would surface on next picker use.
- **Fresh-session behavior.** No new crush session started to confirm the provider (now zero models) starts cleanly and what the dead-:8899 discovery probe costs.
- **Provider parity.** Only llamacpp grepped; zai/gemini/synthetic/minimax(disabled)/hyper/hyper rows not re-listed after the mutation.
- **CI on master.** The session injected a notice: 5 of last 5 runs red, latest `47782361997` (Nix flake check, 2026-12-07T08:39Z). NOT inspected — unrelated to this session; this session changed no repo files, so local-tree trust for THIS work is unaffected.
- **The sentence-transformer GGUF file itself** — existence/ownership on `/data/ai/models/jan` not probed (only its registration was deleted).

---

## a) FULLY DONE

1. **Root-cause explanation of the registration** — the GGUF was auto-registered by crush's model discovery, not hand-maintained: the rc declares `llamacpp` with an EMPTY model list, and per the empty-list rule (crush `internal/config/discovery.go`; documented `docs/services/crush.md:204-213`) a custom provider with no models is discovered via `/v1/models`; the 2026-10-29 21:54 verification session served the 45 MB sentence-transformer GGUF on :8899 as its test model (docs/status/2026-10-29_23-15, §T8), and discovery cached it. The full-path model id is llama-server's no-`--alias` behavior (queued row docs/todo/ai-stack.md:138). Evidence: items 1–4 in the verified table.
2. **Stale registration deleted** — `trash ~/.local/share/crush/discovered_models/llamacpp.json` (recoverable, verified via trash-list); post-state: `crush models` lists no llamacpp/sentence entry (grep rc=1); `discovered_models/` now empty. It cannot be re-added by discovery while :8899 stays dead (verified item 5). Scope: live crush state ONLY — zero repo files touched.
3. **TODO-drift check** — no queued row tracked this cache file; the three adjacent rows that DO exist were identified (ai-stack:138, pipeline.md:31, security.md:22) so nothing was silently duplicated or orphaned.

## b) PARTIALLY DONE

1. **"Delete it" — registration yes, provider no.** The model entry is gone, but the `llamacpp` provider that minted it is still declared (live rc line 125, `:8899`), so every new session start still probes a dead port (3 s class, per the 2026-11-30 report; not measured this session). **Remaining:** retire the provider from the rc renderer (`platforms/nixos/users/home.nix` feed) + deploy — owner-gated by the `:8899 llama-server keeper decision` (docs/todo/security.md:22). Effort: S once decided.
2. **llama-chat liveness observation.** :8850 and :8851 listen and the live rc carries the llama-chat provider/model/metered-override lines — a deploy clearly landed since the 2026-11-30 "still not live" snapshot. What works: sockets + rc lines (verified items 5, 8). What remains: functional smoke through ai-meter, deploy attribution, and reconciling AGENTS.md's "router :8851 in tree, NOT deployed" claim with BOTH ports listening (is 8850 backend + 8851 router, or is AGENTS.md stale?). Effort: S–M. Blocker: none — simply not this session's ask.

## c) NOT STARTED

1. **Dangling-reference sweep** of `projects.json`/picker state for the purged model id (planned as a follow-up check, skipped as beyond the ask's scope; priority: High — cheap and closes the deletion loop).
2. **Post-mutation provider-parity battery** (only a targeted grep ran; the standard parity check from the deploy checklist was not executed).
3. **Provider retirement + launcher keeper decision** (queued, owner-gated; NOT STARTED by decision, not by omission).
4. **Upstream crush report** on discovered-model cache entries outliving a dead endpoint (would require verify-before-filing source research; not started).

## d) TOTALLY FUCKED UP

Nothing this session broke or destroyed — the mutation was a single regenerable cache file, trashed (recoverable, verified), and the post-state was probed. Honest defects in HOW it was done:

1. **My own verification design violated the repo's own rule.** The probe `ss -ltn | grep -E ':(8899|8850|8851)\b'; echo rc=$?` cannot isolate 8899: the other two ports match, so rc=0 regardless of 8899's state. The verdict ("8899 dead") rests on READING the printed lines, not on the exit code — a check whose rc proves nothing. Same family as the `producer | grep -q` pipefail traps already documented 2026-11-27. Severity: none (output was read correctly); lesson: an absence-probe must match ONLY the absence target.
2. **Inherited, still-unfixed (pre-existing, flagged twice by earlier reports):** the ad-hoc `llamacpp` provider probes a dead :8899 at every session start; the 2026-11-30 report listed its retirement as follow-up #15 and it is still in the live rc today. Severity: latency-only. Mitigation exists (retire or `--discover-models false`); blocked only on the owner decision.
3. **CI master red ×5 (latest 47782361997) predates this session and was NOT inspected** per the user's scope instruction. If it is the documented auth/fetch class of the 2026-11-26 probe it is known-red and not a gate; unconfirmed. Flagged, not diagnosed.

## e) WHAT WE SHOULD IMPROVE

1. **State-mutation verification battery.** After ANY crush-state mutation, run the full provider-parity listing + a fresh-session smoke, not just a targeted grep for the mutated entity. This is the "assert WHICH entity served it / assert WHICH surface the fix touched" family applied to live config state.
2. **Absence-probe hygiene.** A check meant to prove absence must pattern-match only the absent thing (or use `grep -c` / an explicit per-port `ss` test), so its rc IS the verdict — the trap this session's own probe walked into (see d.1).
3. **Back the recoverability claim at claim time.** "It's recoverable" was asserted first and verified via trash-list only at report time; the habit should be verify-then-claim, in the same command chain as the trash itself.
4. **Session-resolved follow-ups need a back-pointer.** The 2026-11-30 report's follow-up #38 ("inspect `discovered_models/` for a stale `llamacpp.json`") is now EXECUTED by this session, but that report carries no annotation (annotating it was out of scope). Rule extension worth considering: when a session executes a prior report's follow-up, link it from the new report's scope line, as done here.
5. **Upstream design gap worth pressing:** crush lets discovered-model cache entries outlive a dead endpoint indefinitely, so a one-off test model pollutes the picker forever (this session's whole task). A TTL or dead-endpoint GC in `discovery.go` would prevent the class; needs verify-before-filing before any issue.

## f) Top #N things we should get done next (23 items; "up to 50" not padded — further items would need research this session was told not to do)

Ranked by impact. Impact / Effort (S<30min, M≤2h, L>2h) / Category.

**Purge follow-ups (this session's direct loop-closers)**

1. Grep `~/.local/share/crush/projects.json` + data-dir `crush.json` for the purged id `llamacpp//data/…/sentence-transformer-mini/model.gguf`; clean any dangling picker default. — High / S / Quality
2. Provider-parity battery: `crush models` must list zai, gemini, synthetic, minimax (disabled), hyper, llama-chat — and NO llamacpp row. — High / S / Quality
3. Fresh-session smoke: start one throwaway crush session; confirm clean start and time the dead-:8899 discovery probe (was claimed 3 s in the 11-30 report, never measured). — Medium / S / Quality
4. Confirm the sentence-transformer-mini GGUF file's fate: Jan's pre-installed fallback embedding model (09-06 report) vs test residue — record keep/remove in the Jan tree notes. — Low / S / Cleanup
5. One-line addition to `docs/services/crush.md`: the stale `discovered_models/llamacpp.json` was purged 2026-12-07 (stops a future session re-diagnosing the same ghost). — Low / S / Documentation

**Provider retirement (owner-gated)**
6. Decide the `:8899 llama-server keeper` question (docs/todo/security.md:22): retire or keep the ad-hoc provider + `~/.local/bin/llamacpp-server` launcher. — High / S / Decision
7. If retire: drop rc line 125 at the renderer source, deploy, re-run parity; close 2026-11-30 report follow-up #15 explicitly. — High / S / Cleanup
8. If keep: add `--discover-models false` to the ad-hoc provider so full-path ids can never re-register; consider `--alias` in the launcher instead. — Medium / S / Cleanup
9. Re-scope or close the alias-cosmetics row (docs/todo/ai-stack.md:138) per 7-vs-8 — it is conditional on the keeper decision and currently floats free. — Low / S / Cleanup

**llama-chat verification (deploy landed; never functionally proven in this session)**
10. Attribute the deploy that landed llama-chat (ports live; 11-30 report said not-live) and write the close-out. — High / M / Documentation
11. Functional smoke: a session answered by `llama-chat/qwen3.6-35b-a3b-aggressive` THROUGH ai-meter (:8107), asserting WHICH entity served it. — High / S / Feature
12. Verify the metered-override health gate (rc line 207): `/run/ai-meter-keys/crush` readable, gate behavior on ai-meter down. — High / S / Quality
13. Reconcile listener topology with AGENTS.md: both :8850 AND :8851 listen now; AGENTS.md (2026-12-06) said router :8851 "in tree, NOT deployed" — establish 8850-backend/8851-router vs stale doc and fix the runbook. — High / S / Documentation
14. Re-verify `docs/todo/pipeline.md:31` ("crush 0.99.0 rollout … NOT deployed"): the live rc store path changed since 11-30, so a deploy clearly landed — the row's premise may be satisfied; re-verify and tick or re-scope. — Medium / S / Cleanup
15. Verify the boot-entry anchor + post-deploy battery of whatever generation carried llama-chat (deploy discipline applies; attribution first). — Medium / S / Quality

**Queue hygiene (harvest accounting for THIS report)**
16. Mint-or-record the 2026-11-30 report follow-ups #15/#38 in the queue: #38 is now executed (this report), #15 is open with NO row — currently deliberately not harvested (see Harvest note below); HARVEST later or mint on owner instruction. — Medium / S / Cleanup
17. The AI-page row (TODO_LIST:3130) carries a "probe :8899 holder" sub-question that THIS session answers: no listener exists now — annotate that portion when the row is next touched. — Low / S / Cleanup

**Upstream / tooling**
18. Verify-then-file the crush upstream candidate: discovered-model cache entries outliving a dead endpoint (GC or TTL in `internal/config/discovery.go`); verify-before-filing gate first. — Medium / M / Feature
19. Extend `scripts/crush-rc-test.sh`: assert full provider parity from its `models.out` capture (it currently only greps provider prefixes at line 128), so a state mutation like today's is caught by the harness. — Medium / S / Quality
20. Consider a repo convention: every rc-declared ad-hoc provider gets an explicit `--discover-models` value (no silent empty-list discovery), preventing the stale-cache class at the source. — Medium / S / Quality

**Adjacent queued rows that passed through this session's greps (NOT re-verified — noticed only)**
21. CI master red ×5 (latest 47782361997, Nix flake check 2026-12-07T08:39Z) — inspect per the injected notice; confirm whether it is the known auth/fetch red class or a new regression. — High / M / Bug
22. Crush key-hygiene leftovers (docs/todo/security.md:22: rotate zai/gemini/minimax, inert mimo PLACEHOLDER line, residue vacuum) — still open as of the grep. — Medium / M / Security
23. /data sizing staleness cluster noticed in TODO_LIST:54/55, :131 and docs/todo/storage.md:138 (535 G ai figure from 10-11; 67 % watch row; du re-baseline owed) — untouched this session. — Medium / M / Cleanup

## g) Top questions I cannot figure out myself (user allowed 3; skill default 1)

1. **Retire or keep the ad-hoc `llamacpp` :8899 provider and the `~/.local/bin/llamacpp-server` launcher?** This single decision gates items 6–9 (plus the per-session dead-port probe). I tried: the queue marks it a decision (security.md:22) with no recorded owner verdict; grep found no rationale for keeping the launcher beyond "ad-hoc experiments".
2. **Does sentence-transformer-mini still have a job?** It is Jan's pre-installed fallback embedding model per the 2026-09-06 session, but it last served as a crush TEST model in October. I cannot decide whether it stays in the Jan tree or is residue for the next model-hygiene pass — that is a "what do you still use Jan for" question.
3. **Where should the stale-discovered-cache fix live — upstream crush, or a local rc convention?** I can research the code (verify-before-filing) either way, but whether you want another upstream thread (crush is charm's) versus a two-line local `--discover-models false` convention is a strategy call I should not make alone.

---

## Harvest note (standing rule compliance)

`docs-health` HARVEST input: §f above. **Deliberately not harvested at authoring time because:** (1) the user instruction for this turn was "write the report, THEN WAIT FOR INSTRUCTIONS" — queue edits mint rows the owner has not ranked yet; (2) intake control (TODO_LIST NOW block: close ≥ minted, ≤3 new rows/session) — this session closed zero rows and minting rows 1–20 without closures would breach the cap; (3) the largest items (provider retirement, keeper decision) are explicitly owner-gated and already have existing rows or decisions to attach to (check-for-existing-row satisfied: ai-stack:138, pipeline:31, security:22). This note is the explicit "deliberately not harvested because X" record required by AGENTS.md TODO System rules.

## Commit note

Per harness contract (no commit without explicit user request), the report is NOT manually committed; the auto-commit daemon picks it up. Zero other repo changes exist (`git status --short` empty at report time).

**END OF REPORT — WAITING FOR INSTRUCTIONS.**
