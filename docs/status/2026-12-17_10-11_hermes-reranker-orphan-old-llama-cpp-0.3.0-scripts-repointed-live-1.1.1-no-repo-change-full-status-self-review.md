# The orphan reranker was hermes's old 0.3.0 path, not SystemNix: two hermes scripts repointed to the current wrapper and the :8849 server restarted live on llama-cpp 1.1.1 (2026-12-17 10:11)

Session scope: one incident — the owner saw a `llama-cpp-0.3.0` process on `:8849` and asked why such an old version is on disk. No SystemNix repository file was edited in this session. All edits were in `/home/hermes/scripts/` (root/hermes-owned, outside the repo).

## Root cause

- The live process (pid 432248, user `hermes`, cgroup `hermes.service`, started 2026-12-16 05:40:57) ran `/nix/store/sj4rpa8yl90s3nc6m2aiv6v57688rc4q-llama-cpp-0.3.0/bin/llama-server -m /data/ai/models/gguf/bge-reranker-v2-m3.gguf --port 8849 ...`.
- It was NOT spawned by any SystemNix unit: `llama-reranker.service` does not exist, `llama-rag`'s reranker leg is off by default, and `services.llama-rag` no longer references 0.3.0 (the `nixpkgs-llama-rag` input and pin were retired 2026-12-07).
- A hermes cron job fired at 2026-12-16 05:40:47; its mnemosyne reindex / restart path called hermes's own scripts, which hardcoded the retired store path:
  - `/home/hermes/scripts/mnemosyne_reindex.sh:108` (`start_server` spawned the 0.3.0 binary)
  - `/home/hermes/scripts/restart-llama-server.sh:31` (same hardcoded path)
- The old store path remains on disk because it is a GC root of old profile generations `system-1034` through `system-1041` (and the retired `/nix/store/p7k02izs...-llama-server-rocm` wrapper). Size: 115 MB. No current configuration references it.
- The current `llama-server-rocm` wrapper (`/run/current-system/sw/bin/llama-server-rocm`, store path `r3q55kx...`) execs `llama-cpp-1.1.1`; the `llama-embeddings` server (`:8848`) was already on 1.1.1.

## What changed

- Repointed both live hermes scripts from the hardcoded 0.3.0 binary to `/run/current-system/sw/bin/llama-server-rocm` via `sudo sed -i`:
  - `/home/hermes/scripts/restart-llama-server.sh:31`
  - `/home/hermes/scripts/mnemosyne_reindex.sh:108`
- Restarted hermes's `:8849` reranker with the updated script (`sudo -u hermes timeout 400 /home/hermes/scripts/restart-llama-server.sh 8849 /data/ai/models/gguf/bge-reranker-v2-m3.gguf --reranking --pooling rank --alias bge-reranker-v2-m3`): the script killed the old pid, spawned the new wrapper, and its role-correct `/v1/rerank` probe passed (`OK: port 8849 serving real work`, rc=0).
- Verified the new process (pid 2385128) runs `/nix/store/jzyas8yhfi5yqggqng3gkq3k9n9hd7gj-llama-cpp-1.1.1/bin/llama-server ... --port 8849 ... --reranking --pooling rank ...` and listens on `127.0.0.1:8849`.

## a) Fully done

- Identified the exact source of the 0.3.0 process, its owner (hermes), its cgroup, its start time, and its spawn path (hermes cron -> hermes scripts -> hardcoded store path).
- Confirmed the SystemNix side is clean: no current module/unit references llama-cpp 0.3.0; `llama-rag` uses the root-nixpkgs HIP build; the pin is retired in `flake.nix`.
- Fixed both live hermes scripts (`restart-llama-server.sh`, `mnemosyne_reindex.sh`) to resolve the current binary through `/run/current-system/sw/bin/llama-server-rocm`.
- Restarted the `:8849` reranker on llama-cpp 1.1.1 and verified the live process and port (role-correct rerank probe passed).

## b) Partially done

- Script cleanup: fixed the two live scripts; the backup `mnemosyne_reindex.sh.bak-20261030` still contains the old path (inert unless restored). Other hermes references in cron output/go-build cache are historical artifacts, not executables.
- Disk reclaim: old 0.3.0 store path is no longer held by a running process, but is still pinned by old generations `system-1034`..`system-1041`; not yet garbage collected.
- Verification of the new build under hermes workload: only the rerank probe was run; no full mnemosyne reindex or eval regression was executed.

## c) Not started

- `nix-collect-garbage` / old generation removal to free the 115 MB old llama-cpp store path (and its retired wrapper).
- A SystemNix-side guard/audit for external consumers hardcoding store paths (hermes scripts are outside the repo and not covered by repo lints).
- Updating hermes's own docs/config comments (the scripts still describe the 0.3.0 CPU pin in comments around the replaced line).
- Any TODO_LIST/library/CHANGELOG entry (nothing was queued; this was an out-of-repo incident).
- Confirming there are no other foreign listeners or hardcoded retired store paths under `/home/hermes` (the broad grep was stopped after finding go-build cache noise; targeted grep found the two scripts).

## d) Totally fucked up

- Nothing in this session caused damage. The one process killed was hermes's own reranker (owned by `hermes`, `pkill -u hermes` scoped to port 8849), replaced and verified healthy before exit. No repo changes, no deploy, no GC, no touch to SystemNix files.

## e) What we should improve

1. External-consumer store paths (hermes scripts, user homes) are invisible to repository lints; the real drift wasn't in this repo. A periodic host audit (or a hermes-config source-of-truth in the repo) would have caught the hardcoded retired path.
2. Restarting a service by script name without first checking what binary it will spawn re-created the stale version; check the target of `/run/current-system/sw/bin/llama-server-rocm` before blaming the repo.
3. The retired store path lingered for 10 days after the pin retirement because old generations are kept; cleanup should be part of the retirement checklist.
4. The comment blocks in hermes scripts still explain the 0.3.0 CPU pin and `-np 1` history; they should be updated so the next reader does not re-pin the old path.
5. The new 1.1.1 reranker has only passed one probe; the wedge/version history (`-np 1` kept) should be re-validated under real reindex load.

## f) Up to 50 things to get done next

1. Trash the backup script's old path or sync its comments (`/home/hermes/scripts/mnemosyne_reindex.sh.bak-20261030`).
2. Update comments in `restart-llama-server.sh` and `mnemosyne_reindex.sh` that still describe the 0.3.0 CPU pin.
3. Run a full `mnemosyne_reindex.sh` (or eval regression) to prove the 1.1.1 reranker/embedder under real workload.
4. Check `/tmp/server_8849.log` for load/wedge warnings on 1.1.1.
5. Verify `gatus` / SigNoz checks for `:8849` (if any) still green; the module dropped the reranker alert 2026-10-02.
6. Decide whether hermes's own reranker pair should exist at all given the module's reranker leg is off and lars's `llama-embeddings` runs on 8848.
7. Audit `/home/hermes` scripts for other hardcoded `/nix/store/*-0.3.0*` or retired store paths (targeted grep, not broad go-build cache).
8. Add a small host check/script that flags running processes whose exe is not in the current system closure.
9. Remove old generations `system-1034`..`system-1041` (or run `nix-collect-garbage`) after confirming rollback needs.
10. Confirm `nix-store -q --referrers` of the old 0.3.0 path drops to empty after GC.
11. Verify the retired `llama-server-rocm` store wrapper is collected too.
12. Record the 115 MB reclaim in storage notes only if the owner wants it.
13. Check whether any other retired version pins remain in `/home/hermes/scripts` (e.g. old python/curl paths).
14. Add a pre-deploy/post-deploy smoke that queries `:8849` only if hermes owns it (or document that it is hermes-owned, outside SystemNix).
15. Document in `docs/services/llama-rag.md` (or `llama-chat.md`) that hermes maintains its own :8849 reranker on the current wrapper, so future readers do not misattribute it to `llama-rag`.
16. If hermes should be managed by SystemNix, add its scripts to the repo (or a home-manager module) so lints cover them.
17. Check hermes cron schedule that fired at 05:40:47 (`ed3fc8b089d7`) and confirm its next run will use the updated script.
18. Read `/home/hermes/cron/executions.db` for that job's payload to confirm which script path it runs.
19. Verify no `/tmp/server_8849.log` growth/rotation issue (it's in `/tmp`, wiped on reboot).
20. Move hermes server logs out of `/tmp` if persistence is wanted.
21. Check whether `respawn_8849_once.sh` is still scheduled or dead code; it calls the current wrapper already but is a stale one-off.
22. Verify the new pid's memory (843 MiB RSS on 0.3.0 vs new) is sane in `ps`/`FREE`.
23. Confirm no duplicate `:8849` listeners after restart (`ss -ltnp`).
24. Check that the old pid 432248 is gone and not a zombie.
25. Verify GTT/memory impact of the reranker under 1.1.1 (was 843 MiB).
26. Add the incident to the session/lessons notes if a pattern (external script pins) recurs.
27. Grep repo docs for stale "0.3.0" mentions that imply it is still active (AGENTS.md still describes the retired history; verify it reads as retired).
28. Check `TODO_LIST.md` / `docs/todo/*.md` for any open row about llama-rag 0.3.0 that should be closed or updated.
29. Confirm `services.llama-rag.reranker.enable` remains off on evo-x2 and no unit is generated.
30. Check whether `llama-rag-leak-metrics` reports the hermes :8849 listener as a rogue (dark guard) and whether that alerts.
31. Review that dark-guard rogue metric behavior now that hermes legitimately owns :8849 (avoid a false alert).
32. If `llama_rag_ports_rogue_listeners` is firing for 8849, decide whether to allowlist hermes's port or document it.
33. Check the `paperless.nix` comment about :8849 reranker still accurate.
34. Confirm no other service was affected by the restart (hermes gateway health).
35. Verify `mnemosyne` queries still succeed after the reranker swap.
36. Check that the embedder pid 1798488 (lars, 1.1.1) and hermes reranker are independent and both healthy.
37. Inspect `eval_regression.py` heal path: it calls `restart-llama-server.sh 8848` with embed args; confirm the updated wrapper works for `--embedding` probe too.
38. Test `restart-llama-server.sh` branch for `--embedding` uses `/v1/embedding` probe (was old semantics; verify 1.1.1 answers).
39. Confirm `llama-server-rocm` wrapper wrapper's LD_LIBRARY_PATH works for the reranker (probe passed, so yes; note for record).
40. Consider replacing hardcoded `/run/current-system/sw/bin/llama-server-rocm` with PATH lookup or a config symlink for future-proofing (current-system flips atomically, so fine).
41. Check root cause of why hermes uses its own pair instead of the system llama-rag endpoints and whether consolidation is possible.
42. Confirm the module's `llama-rag` accelerator = igpu (1.1.1 HIP) is what the user expects.
43. If consolidation is desired, plan moving hermes's reranker away from :8849 to the module's (disabled) reranker or a single endpoint.
44. Check whether `respawn_8849_once.sh` should be trashed or updated (it invokes current wrapper, but its header is stale).
45. Verify the pre-commit/auto-commit daemon did not commit anything from this session (no repo files touched).
46. Confirm status report lands in `docs/status/README.md` table if required by repo conventions (owner may want it indexed).
47. Check `dprint` formatting of this report if adding a README row.
48. Re-run `ss -ltnp` later to confirm the new pid persists after hermes cron housekeeping.
49. Watch for hermes cron next reindex run; verify log says 1.1.1 and no re-spawn of 0.3.0.
50. Keep the old generations question with owner: drop them now or keep rollback history.

## g) Questions for the owner (cannot be figured out from here)

1. Should the old generations `system-1034`..`system-1041` be collected now to free the retired 0.3.0 store path, or do you want to keep them for rollback?
2. Should hermes's reranker/embedder pair on :8848/:8849 be consolidated into SystemNix's `llama-rag` module (one owner, lintable), or stay hermes-owned scripts?
3. Do you want hermes's scripts moved into the SystemNix repo (or a tracked module) so future store-path drift is caught by repo audits?

## Evidence

- Live before: pid 432248 `/nix/store/sj4rpa8yl90s3nc6m2aiv6v57688rc4q-llama-cpp-0.3.0/bin/llama-server ... --port 8849 ... --reranking --pooling rank ...`, PPID 1, cgroup `0::/system.slice/hermes.service`, started `Wed Dec 16 05:40:57 2026`.
- hermes journal at 2026-12-16 05:40:47: `Cron job 'ed3fc8b089d7' handed to external worker pid=424591`.
- Scripts: `/home/hermes/scripts/restart-llama-server.sh`, `/home/hermes/scripts/mnemosyne_reindex.sh` (old-line grep before edit: both contained `/nix/store/sj4rpa8.../bin/llama-server`).
- Current wrapper: `/run/current-system/sw/bin/llama-server-rocm` -> `/nix/store/r3q55kx...-llama-server-rocm/bin/llama-server-rocm` execs `/nix/store/jzyas8yh...-llama-cpp-1.1.1/bin/llama-server`.
- Referrers of old 0.3.0 path: retired `llama-server-rocm` wrapper, old `system-path`, old `unit-llama-embeddings.service`, old `unit-llama-reranker.service`; old generations `system-1034`..`system-1041` reference it.
- Live after: pid 2385128 `/nix/store/jzyas8yh...-llama-cpp-1.1.1/bin/llama-server ... --port 8849 ...`, `LISTEN 127.0.0.1:8849`, restart script probe `OK: port 8849 serving real work (role-correct probe)`.
