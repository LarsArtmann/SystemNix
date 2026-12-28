# Hermes's llama-servers are NixOS's: full status a to g of the session, with what it forgot, what it could have done better and what is still open

**Scope line.** Written at 13:36 CET on `8e1d871a3` on the owner's prompt (a full status with sections a to g, then wait), by the interactive session on his request of 2026-12-27, "We should move them from whatever hermes managed stuff to nixos!", which ran from 2026-12-27 13:00 to this report with three interruptions for length. It reports this session's work and what it noticed on the way; nothing else of the box was researched. **Verified for this report (all read in this session, the live reads on 2026-12-28):** the clock and HEAD; that every change is in HEAD (nine markers with `git grep`); the live generation (profile and running system equal, `system-1095`, switched 07:39:45 by another session's deploy, battery exit 3 at 08:09:50); the reranker unit's first starts (its journal); the running Gatus configuration (`3jaq7v4x…-gatus.yaml`, lines 2614, 2631, 2657) and its database (`sudo sqlite3`, read-only); the real collector unit against a `hermes`-owned scratch server (textfile and journal of 11:50:01 and 12:00:02); the hermes journal (`upgraded AGENTS.md v3 -> v4` at 07:46:38) and the nightly job's first run under the new gate (05:40:47 to 05:45:47); the state of the five llama units after the stop of 11:59:14 (all `inactive`, read again at 13:36); `scripts/check-doc-links.sh` (rc 0) and `scripts/check-todo-system.sh` (rc 0). The checks and proofs of 2026-12-27 are the ones of [the first report of the session](./2026-12-28_12-11_hermes-llama-servers-moved-to-nixos-live-since-generation-1095-first-nightly-run-under-the-new-gate-rogue-detector-proven-through-its-own-unit-units-stopped-again-by-the-owners-posture-full-status-self-review.md). **Not verified, and why:** that hermes's own state sync committed the four replaced scripts (its repository under `/home/hermes` was not read after the change); how the nightly runs between 2026-12-22 and 12-27 ended (not read); the Monday eval under the new preflight (its first run is on 2026-12-29 at 06:15); the reranker serving on the iGPU (the compute wedge of this boot, the owner's open decision); and the index check the status-report skill names (`scripts/docs-index-check.sh` does not exist in this repository, so the index rows were placed and checked by hand).

## a) FULLY DONE

1. **hermes starts no llama-server.** The pre-script of the nightly `mnemosyne-reindex` (`/home/hermes/scripts/mnemosyne_reindex.sh`) waits up to 300 s for real work from the two NixOS endpoints and ends with `MNEMOSYNE REINDEX FAILED` (exit 1, journal tag `mnemosyne-reindex`); the Monday eval preflight (`eval_regression.py`) stops with `MNEMOSYNE EVAL SKIPPED`; `restart-llama-server.sh` probes and reports; `respawn_8849_once.sh` is retired. Live since 2026-12-27 about 20:55, each old file kept as `.bak-20261227`. Evidence: four runs as `hermes` (the gate passes, waits for a late reranker, fails closed on a closed port and on a listener that does not rerank) and the first real run: 05:40:47 to 05:45:47 on 2026-12-28, the failure reported, nothing started.
2. **The reranker leg of llama-rag is on.** `services.llama-rag.reranker.enable = true` on evo-x2: the unit `llama-reranker` on `:8849/v1/rerank` with the `/health` start contract, the port guard and the memory cap; the SigNoz rule `llama.cpp Reranker Down`; the Gatus checks `llama.cpp Reranker` and `llama.cpp Reranker Inference`. Evidence: in HEAD (`git grep`), in the running system (`/etc/systemd/system/llama-reranker.service`, `/etc/signoz/rules/llama-reranker-down.json`, the Gatus configuration), pinned by `checks.x86_64-linux.llama-rag-reranker-consumer` and six `ragconsumer` legs (6 of 6).
3. **A llama-server owned by another account is a rogue.** The leak collector emits `llama_rag_rogue_servers` and journals each with owner and cgroup; Gatus `llama.cpp Rogue Servers` pages on it. Evidence: through the real timer unit, a `hermes`-owned scratch server (uid 975) made the 11:50:01 run write 1 and journal `ROGUE llama-server pid 198568 owned by uid 975 (cgroup …/system.slice/ragtest-live-rogue.service)`; the 12:00:02 run wrote 0; Gatus recorded one failed probe and no alert.
4. **The rule for hermes agents.** The workspace `AGENTS.md` of hermes is v4 (`NEVER start a llama-server yourself`). Evidence: `hermes-workspace: upgraded AGENTS.md v3 -> v4` at 07:46:38; pinned by `tests/test-hermes.nix` (rc 0, the v4 pins and both upgrade legs).
5. **The queue and the documents.** Six open queue rows closed on both surfaces with their verdicts (the kill-or-legitimize row, the port policy, the why row, the routing row, the silent-FOREIGN row, the decision row), none minted; the runbooks `llama-rag.md` and `hermes.md`, the feature row, the changelog entry, one lesson in the agent guide, and two reports. Evidence: `scripts/check-todo-system.sh` rc 0 and `scripts/check-doc-links.sh` rc 0 at 12:2x; the daemon's commits between 2026-12-27 14:14 and 2026-12-28 12:38.
6. **The owner's posture.** At 11:59:14 the four llama units he stopped on 2026-12-27 were stopped again, together with the new `llama-reranker`; all five `inactive (dead)` and enabled.

## b) PARTIALLY DONE

7. **The reranker as a service.** Declared, watched, pinned and live, but it has not served once: every start of the HIP build hangs at `load_model` in this boot (15 restarts by 11:45, each attempt 4 min 41 s of one core). Blocker: the owner's decision between the reboot and `accelerator = "cpu"` (the row "Embeddings until the reboot"). Effort to finish: S once the GPU answers (read the first serve, close the alerts).
8. **The detector's third leg.** The gauge and the journal line are proven in the unit; the Gatus page is proven by one failed probe in the database, not by a real alert (the threshold of three failures was not reached on purpose, so the owner was not paged for a test). Effort to finish: S (a longer scratch window when the owner agrees to one test page).
9. **The hermes side of the story.** The four scripts are live by hand; they are not declared in the flake and no test in the tree pins them (a hand edit could bring the spawner back; the rogue gauge would then show the effect, not the cause). Effort to finish: M, if wanted (item f.15).

## c) NOT STARTED

10. **The soak of the reranker unit on the iGPU.** Not run, blocked by the wedge (the row in `docs/todo/ai-stack.md`). Priority: high once the GPU answers.
11. **A real rerank through Mnemosyne against the NixOS unit** (one reindex run end to end, the `gate: passed` line in its journal). Waits for a serving unit.
12. **The Monday eval under the new preflight.** Its first run is on 2026-12-29 at 06:15; nothing to do before it.
13. **One probe for two scripts.** The reindex gate (bash) and the eval preflight (Python) each carry their own "probe both endpoints with real work"; one helper would remove the duplication. Not started; wanted (item f.6).

## d) TOTALLY FUCKED UP

14. **Two placeholder links refused every hand commit in the shared tree for about nine hours.** On 2026-12-27 about 21:11 I wrote links to a report not yet written into the changelog and the runbook; the daemon committed them within minutes, `scripts/check-doc-links.sh` failed on them, and the pre-commit hook's link leg refused every hand commit until another session made them plain text at 06:17 on 2026-12-28. Severity: process, tree-wide; other sessions' commits were delayed. Root cause: a link written before its target. Fixed: both point at the report now; lesson recorded in the agent guide.
15. **A parse-broken module sat in HEAD for 2 min 37 s** (`bdcd86343` 14:47:36 to `b0783ccc2` 14:50:13 on 2026-12-27): every evo-x2 evaluation of the shared tree failed in that window. Root cause: an edit whose parse check was not in the same command. Fixed.
16. **The iGPU wedge (not this session's, and the reason the feature is not useful yet).** Since 2026-12-22 about 07:00 every start of the HIP build hangs; embeddings have been down since, so Mnemosyne's index has not been rebuilt by a NixOS server in that time. Severity: users (Paperless semantic search, hermes memory) degraded for six days. Mitigation: none in this boot; the owner's decision is open.
17. **The alert channel.** The two reranker checks crossed their threshold after the switch and sent their Discord alerts at about 08:00; with the embeddings checks that is four red llama-rag checks until the units serve. I foresaw red checks and not the pages. Mitigation: none; they clear at the first serve (or stay muted by a decision I did not take).
18. **Every deploy's battery now fails on four llama-rag legs** (two embeddings, two reranker): the 07:32 deploy exited 3 with `llama.cpp Reranker` among its NEW failures. Mitigation: the next battery reads them as standing failures; the exit stays 3 while they fail.
19. **Two reports of 2026-12-28 were not indexed** (mine of 12:11 and another session's of 07:42): the status index has no gate in this repository, the script the status-report skill names does not exist here. Mine are indexed now; the other session's is not mine to touch.
20. **A number I had not derived.** "Eight weeks" stood in three texts for a leg that was switched off twelve weeks before; caught only while re-reading for the first report. Corrected in the script header, the runbook and the feature row.

## e) WHAT WE SHOULD IMPROVE

21. **A link is written in the same command as its target.** Impact: one placeholder cost every session a commit window of nine hours. Fix: write the report first, or name it as plain text until it exists (now a clause of the agent guide's lesson).
22. **Prove a detector through the thing that runs it, first.** My first collector proofs were root shells with the same script and needed an equivalence argument; the proof through the real timer unit took 70 seconds once the module was live. Fix: for a timer-run script, wait for a deploy (or a unit with the same properties) before calling the proof done.
23. **Markers are written from the mutant's output, never from the intention.** Two of six legs failed on a marker the check does not print. Fix: run the mutant once, copy its message, then pin.
24. **The pins of the consumer check quote message text.** Three strings of the collector's journal line and the exact Gatus message are pinned; a wording change breaks the check without a behaviour change. Fix: pin the gauge line and the check names, and read the messages loosely (item f.8).
25. **One rule, five surfaces.** The hermes rule lives in the reindex script, the eval preflight, the retired tools, the skill note and the workspace doc. Two of them probe the endpoints with their own code. Fix: one probe helper both scripts call (item f.6).
26. **A retired tool keeps a lying name.** `restart-llama-server.sh` no longer restarts anything. Fix: a `check-llama-servers.sh` that does what the name says, the old name left as the stub that says why (item f.7).
27. **Format at the edit, not five hours later.** My block in `flake/parts/checks/selftests.nix` was unformatted in HEAD from 15:41 to 21:28 on 2026-12-27, until a scoped `nix fmt` fixed it. Fix: `nix fmt -- <paths> --fail-on-change` in the same step as the edit.
28. **Close out earlier.** The session ran about 23 hours of wall clock with three interruptions for length; the first natural stopping point was 21:30 on 2026-12-27. A report written there would have had no placeholders. Fix: write the report when the work is proven, then extend it.
29. **The status index has no gate here.** Fix: bring the index check into the tree as a flake check (item f.11).
30. **The feature row's status word.** I wrote "⚠️ WEDGED", a word the table did not use before. Fix: decide the vocabulary once (item f.12).

## f) Next tasks (18; ranked by impact)

| #  | Task                                                                                                       | Impact   | Effort | Category      |
| -- | ---------------------------------------------------------------------------------------------------------- | -------- | ------ | ------------- |
| 1  | Owner: decide the wedge, a reboot of evo-x2 or `accelerator = "cpu"` for the two units until then          | Critical | S      | Decision      |
| 2  | After that decision: read the first serve of both units and close the two reranker alerts                  | High     | S      | Bug           |
| 3  | Then one Mnemosyne reindex end to end against the NixOS servers, the `gate: passed` line in its journal    | High     | S      | Bug           |
| 4  | Soak the reranker unit on the iGPU once the GPU answers (the row in `docs/todo/ai-stack.md`)               | Medium   | M      | Quality       |
| 5  | Read the Monday 06:15 eval of 2026-12-29 under the new preflight (skipped, or the evals)                   | Medium   | S      | Bug           |
| 6  | One probe helper for the reindex gate and the eval preflight                                               | Medium   | M      | Quality       |
| 7  | `check-llama-servers.sh` beside the retired stubs                                                          | Low      | S      | Cleanup       |
| 8  | Replace the message-text pins of the consumer check with behaviour pins                                    | Low      | M      | Quality       |
| 9  | Let the reranker alert text name the owner's stop, so a red check during the posture reads as expected     | Medium   | S      | Documentation |
| 10 | One superseded line in hermes's `local-vision-server.md` (it still teaches a hermes-run server on `:8118`) | Low      | S      | Documentation |
| 11 | An index check for `docs/status/README.md` in the tree, so a report without a row fails                    | Medium   | M      | Quality       |
| 12 | Decide the status vocabulary of `FEATURES.md` ("⚠️ WEDGED" or "⚠️" with the state in the text)               | Low      | S      | Documentation |
| 13 | Confirm that hermes's own state sync committed the four scripts (its repository, read-only)                | Low      | S      | Verification  |
| 14 | The next prune pass of the queue (six rows of this session are `[x]`; the queue is 76 over its cap)        | Medium   | M      | Cleanup       |
| 15 | Owner: want the four hermes scripts declared in the flake instead of hand-managed files?                   | Medium   | L      | Feature       |
| 16 | Soak the reranker in the CPU shape in a unit-shaped sandbox, so the fallback is proven before it is picked | Medium   | M      | Quality       |
| 17 | A longer scratch window for the rogue check, with the owner's yes to one test page                         | Low      | S      | Verification  |
| 18 | Index the 07:42 report of the other session (not mine to touch; named here so it is not lost)              | Low      | S      | Documentation |

Items 1 and 15 are owner decisions; items 4 and 1 sit in the libraries already (`docs/todo/ai-stack.md`); the rest are candidates, not queue rows: the queue is over its ratchet cap and none of them is urgent enough to mint.

## g) Questions I can not answer myself

1. **The wedge:** do you reboot evo-x2, or should the two llama-rag units run in the CPU shape (`accelerator = "cpu"`) until you do? I tried to answer it from the box: the wedge is per boot (the boot of seven days), every start of the HIP build hangs, and the CPU build served both models in 13 seconds in my scratch pair; which of the two you want is yours (the row "Embeddings until the reboot" in `docs/todo/ai-stack.md`).
2. **The posture across deploys:** every switch starts the five llama units again, and someone stops them again by hand. Should the tree hold them down for this boot (a module switch that survives deploys), or is stopping by hand after each switch what you want?
3. **The scripts:** the four hermes cron scripts are hand-managed files in `/home/hermes/scripts` with backups beside them. Do you want them declared in the flake (versioned, no hand edits), or do they stay hers?

After this report: waiting for instructions.
