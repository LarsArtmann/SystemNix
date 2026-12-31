# llama-chat was broken in Crush for two stacked reasons; the embeddings were never on the CPU — the 0.3.0 pin was real and is now retired

Written 2026-12-07 10:20 CET (`date` = `2026-12-07_10-12 Monday CET`). Session span
~09:44 → 10:20 CET on evo-x2, starting from the owner's two questions:

> "Why does it look like that embedding models A) run on the fucking CPU? B) run on a
> VERY old llama-server version!??!?!" … "Why does llama-chat not work in Crush?"

Nothing in this session was deployed. Every edit is committed (the auto-commit daemon
swept them: `b09876c20`, `20bbcb15f`, `58e212e99`, `909b6e3bc`).

---

## §0. The answer in five lines

1. **The embeddings were NOT on the CPU.** `-lv 4` on the deployed binary prints
   `offloaded 25/25 layers to GPU`, `ROCm0 model buffer size = 577.23 MiB`,
   `graph splits = 1`. A calm 1442-token embedding takes 0.20 s wall / 0.18 s CPU
   (~7,200 tok/s). The "CPU" look is a **storm-time CPU burn** (5.83 s wall /
   4.28 s CPU for the same request at 09:20, 24× more CPU) plus the fact that the
   module **never passed `--gpu-layers`**, so the unit reads as CPU-only.
2. **The old version is real.** `llama-embeddings` ran
   `/nix/store/sj4rpa8y…-llama-cpp-0.3.0` (`version: 0.3.0 (build 10621, commit
   c1d0e7a)`) from a REV-PINNED second nixpkgs, while `llama-chat`/`llama-vlm` run
   `/nix/store/cmga42jb…-llama-cpp-1.1.0` (`1.1.0 (build 12774, commit 1715275)`).
   Two major versions apart.
3. **`llama-chat` in Crush had two stacked, live-reproduced causes:**
   (a) the per-connection bridge's **stderr is the client socket**, so the psi gate's
   verdict line opens the HTTP response — ai-meter answers
   `502 … malformed HTTP status code "llama-chat-request"`;
   (b) the gate's cold check asked "is **any** router model unloaded", which is
   permanently true once `router.models."bonsai-2.5-27b-q2_0"` exists, so **every**
   connection paid the gate and a storm could hold a request for an already-loaded
   model until the bridge's 1800 s deadline.
4. **The backend was never the problem.** A real completion through the public socket
   returned `200 OK`, content `OK`, 49.7 tok/s decode, after a 1m36s cold load of the
   23.4 GB model on the iGPU.
5. Everything is fixed **in tree and verified**; **nothing is live** — gen 1041's
   `llama-chat@.service` still has no `StandardError` line, so Crush is still broken
   until a deploy lands.

---

## §a. Fully done (with evidence)

### a.1 Diagnosis, falsifications, and the honesty corrections that came with them

| Item                                            | Evidence                                                                                                                                                                                                                                                                                                                   |
| ----------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Running embeddings binary identified            | `/proc/1967611/exe` → `sj4rpa8y…-llama-cpp-0.3.0/bin/llama-server`; cmdline `--embedding -m /data/ai/models/gguf/bge-m3.gguf … --parallel 1`; cgroup `llama-embeddings.service`                                                                                                                                            |
| Version gap quantified                          | `--version` on both binaries: `0.3.0 (build 10621, commit c1d0e7a)` vs `1.1.0 (build 12774, commit 1715275)`                                                                                                                                                                                                               |
| **"Runs on the CPU" FALSIFIED**                 | Deployed flags replayed on a scratch port with `-lv 4`: `using device ROCm0 (AMD Radeon 8060S Graphics)`, `load_tensors: offloaded 25/25 layers to GPU`, `ROCm0 model buffer size = 577.23 MiB`, `graph splits = 1`                                                                                                        |
| Embedding speed on GPU, calm box                | 1442 tokens: `wall=0.20s cpu=0.18s` (~7,200 tok/s); short inputs 8.6–34 ms; the Gatus functional probe's 6-token calls land in ~7 ms every 2 min                                                                                                                                                                           |
| The "CPU" impression explained                  | Same 1442-token request at 09:20 (io PSI some avg10 71.5 %, a llama-vlm child on the GPU): `wall=5.83s cpu=4.28s` — 24× the CPU, reads as ~100 % of one core in btop. **Mechanism NOT proven** (see §b)                                                                                                                    |
| Why it _looks_ CPU-only in review               | `--gpu-layers`/`--load-mode` never appeared in the unit; the 0.3.0 build offloaded implicitly. `llama-chat` and `llama-vlm` both pass them explicitly                                                                                                                                                                      |
| Gate stream corruption reproduced byte-for-byte | `socat TCP-LISTEN:18852 EXEC:<deployed bridge>,stderr` → response body begins `OK: llama-chat-request — admitted after 1 check(s), 0s (IO PSI some avg10=1.61% < 30%)` then `HTTP/1.1 200 OK` (the `,stderr` socat option reproduces systemd's `StandardInput=socket` default that makes stdout **and** stderr the socket) |
| The user-visible failure captured live          | `POST http://127.0.0.1:8107/v1/llama-chat/chat/completions` → `HTTP/1.0 502 Bad Gateway`, `X-Selected-Upstream: llama-chat`, body `upstream unreachable: Post "http://127.0.0.1:8850/v1/chat/completions": … malformed HTTP status code "llama-chat-request"`                                                              |
| The second cause captured live                  | `GET /v1/models` on the backend: `"id":"qwen3.6-35b-a3b-aggressive" … "value":"loaded"` **and** `"id":"bonsai-2.5-27b-q2_0" … "value":"unloaded"` — the old `all_loaded` test greps for any `unloaded`, so the gate ran on every connection even with the primary loaded                                                   |
| Backend health proven end-to-end                | Through the socket at 09:44 (calm): `200 OK`, `{"content":"OK"}`, `prompt_per_second 11.9` (cold, incl. load), `predicted_per_second 49.69`; router spawned the child on port 59925, `model loaded` after 1m36s                                                                                                            |
| ai-meter was never the fault                    | `GET :8107/health` → `{"status":"ok"}`, `ai-meter.service active`, key file present (`/run/ai-meter-keys/crush`, 49 B)                                                                                                                                                                                                     |

### a.2 Code: `llama-chat` bridge (`modules/nixos/services/llama-chat.nix`)

| Change                                                                                                                                                | Why                                                                                                                                                                                                                                                               |
| ----------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `cold()` replaces `all_loaded()`, keyed on `cfg.alias` (jq, `.data[]? \| select(.id == $id) \| .status.value`), fail-safe (unreadable/unknown ⇒ COLD) | "any preset model unloaded" can never be false once the catalogue holds a secondary the owner rarely runs; measured live today. A secondary's 7.7 GB load is owner-triggered and documented as not gated                                                          |
| `pkgs.jq` added to the bridge's `runtimeInputs`                                                                                                       | real jq (a systemd unit, not crush's Go builtin) parses the listing; no regex to rot                                                                                                                                                                              |
| gate budget `--max-wait-sec 900` → `180`, `--on-exhausted refuse` → `proceed`                                                                         | the freeze-#56 inversion fits an `ExecStartPre` (systemd retries, backlog queues); in the bridge a refusal is a dead client. `psi-wait-gate`'s own contract is "never refuses". Storm protection = the 180 s wait + memory-emergency-guard + post-crash-calm-gate |
| Rationale written in place, including the flip-back instruction                                                                                       | the next reader must be able to choose `refuse` without re-deriving today                                                                                                                                                                                         |

### a.3 Code: the latent siblings

| Change                                             | Why                                                                                                                                |
| -------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| `StandardError = "journal"` on `llama-vlm-<name>@` | its proxy writes `llama-vlm-…-proxy: backend … not reachable within 300 s` to stderr (`llama-vlm.nix:167`) — same corruption class |
| `StandardError = "journal"` on `fastflowlm@`       | two stderr diagnostics (`fastflowlm.nix:148,155`) — same class (unit disabled on evo-x2, so latent only)                           |

### a.4 Code: `llama-rag` on the current build

| Change                                                                                               | Why                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| ---------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `nixpkgs-llama-rag` import replaced by the root `pkgs`; build is `rocm.llamaCppHip` (`lib/rocm.nix`) | one llama.cpp in the tree, the derivation chat + vision already run                                                                                                                                                                                                                                                                                                                                                                                        |
| new `accelerator = "igpu" \| "cpu"` option (default `igpu`)                                          | explicit rollback lever, mirroring llama-chat/llama-vlm; owner directive 2026-11-27 is quoted in the option                                                                                                                                                                                                                                                                                                                                                |
| `--gpu-layers all --load-mode none` **explicit** on both ExecStarts                                  | the posture stops depending on an implicit default; `--load-mode none` keeps the load off the mmap upload carrying llama.cpp #19482                                                                                                                                                                                                                                                                                                                        |
| ROCm env + `rocm.deviceCgroup` gated on `onIgpu`                                                     | the `cpu` rollback should not carry ROCm plumbing                                                                                                                                                                                                                                                                                                                                                                                                          |
| Rendered proof                                                                                       | `nix eval …llama-embeddings.serviceConfig.ExecStart` → `…-llama-cpp-1.1.0/bin/llama-server --embedding -m /data/ai/models/gguf/bge-m3.gguf --alias bge-m3 --host 127.0.0.1 --port 8848 --ctx-size 8192 --ubatch-size 2048 --gpu-layers all --load-mode none --parallel 1`; `HSA_OVERRIDE_GFX_VERSION` still `11.5.1`                                                                                                                                       |
| **SOAK PASS** (the gate this migration needed)                                                       | `sudo ./scripts/llama-rag-soak.sh --server …-llama-cpp-1.1.0/bin/llama-server --model …/bge-m3.gguf --minutes 4 --warmup-max 120 --port 18848 --force --as-user lars --memory-max 4G --server-arg=--gpu-layers --server-arg=all --server-arg=--load-mode --server-arg=none --server-arg=--parallel --server-arg=1 …` → 35 samples, `/health` 200 every sample, `cpu_delta` 0 ticks (two samples at 1), **PASS** after 6m01s; no leftover listener or scope |

### a.5 Code: the pin and its scaffolding

| Change                                                                                            | Evidence                                                       |
| ------------------------------------------------------------------------------------------------- | -------------------------------------------------------------- |
| `nixpkgs-llama-rag` input removed from `flake.nix` (+ a retirement note, hermes comment reworded) | `nix-instantiate --parse flake.nix` → OK                       |
| allowlist row removed from `lib/flake-input-pin-audit.nix`                                        | stale rows fail eval unconditionally                           |
| `.github/workflows/llama-rag-pin-expiry.yml` trashed                                              | its subject (the pin) no longer exists; 0 llama workflows left |

### a.6 Regression pins (both red-proofed)

| Pin                                                                                                                                                                             | Where                                                                                      | Red-proof                                                                                                                                              |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Artifact-level gate-policy check: greps the **rendered** proxy script for `--on-exhausted proceed`, `--max-wait-sec 180`, `select(.id == $id)`, and the absence of `all_loaded` | `tests/test-llama-chat-accelerator.nix` (`gatePolicyCheck`, now the green branch's output) | sed `proceed`→`refuse` ⇒ `llama-chat gate policy check FAILED: the bridge gate refuses at budget exhaustion again …`; file restored, build green again |
| `StandardError == journal` on `llama-vlm-<name>@`                                                                                                                               | `tests/test-llama-vlm-accelerator.nix`                                                     | line deleted ⇒ `llama-vlm accelerator render test FAILED for: bridge: stderr is not routed to the journal …`; restored                                 |

Both checks build green: `nix build .#checks.x86_64-linux.llama-chat-accelerator .#checks.x86_64-linux.llama-vlm-accelerator` → two store paths.

### a.7 Live A/B of the fixed bridge (no deploy needed)

`socat TCP-LISTEN:18853 EXEC:<new bridge>,stderr` (same vector as the failure):

- **deployed** (`148xbxb6…`): `OK: llama-chat-request — admitted after 1 check(s) …` precedes `HTTP/1.1 200 OK`.
- **fixed** (`bdqdajl83…`): first bytes are `HTTP/1.1 200 OK`, stderr **empty** (0 bytes out, 0 bytes err on a bare run), because `cold()` sees the primary model loaded and skips the gate entirely.
- gate policy semantics verified directly against a storm fixture: `proceed` ⇒ rc 0 (`WAIT-BUDGET-EXHAUSTED`), `refuse` ⇒ rc 1 (`WAIT-BUDGET-REFUSED`).

---

## §b. Partially done

1. **The tree-eval re-verification is GREEN, but only from a frozen worktree.**
   Two direct evals of the live tree died `rc=102 store path … contents have changed
   … Make sure files do not change during evaluation` — the documented shared-tree
   churn class (another session committed four times during the sessions). The
   documented workaround settled it: `git worktree add --detach ~/.cache/lc-verify/wt
   HEAD` (HEAD `340f2dabd`, which contains every edit below) evaluated clean →
   `/nix/store/jncyy5rjyq2fxzlr8sf0sq47bmb0m64q-nixos-system-evo-x2-27.05.20261201.c555305.drv`.
   An eval **before** the input removal was also green (`02dc63n5…`), so the whole
   wave (module migration + input removal + audit edits) is eval-proven.
2. **flake.lock is clean — the node pruned itself.** `nix flake lock` produced no
   diff because the lock was already pruned: `env jq -r '.nodes | keys[]' flake.lock`
   lists no `nixpkgs-llama-rag` node and `nodes.root.inputs` has no entry for it. The
   daemon commit that took the `flake.nix` edit (`58e212e99`, 10:11) carried the pruned
   lock with it.
3. **The 24× storm-time CPU burn of `llama-embeddings` is unexplained.** Candidates:
   GPU contention with llama-vlm's captioner child (`gpu_busy_percent` read 100 at that
   moment) and the known ROCm/HIP spin class (llama.cpp #19482 family). The 2026-11-25
   request-time wedge had the same shape (main thread spinning in
   `amdgpu_amdkfd_gpuvm_alloc_memory_of_gpu`, GPU 1 %). This is a hypothesis, **not**
   measured.
4. **`fastflowlm@` has no test pin** for its new `StandardError` line (it has no render
   test of its own; `tests/test-fastflowlm-idle.nix` exercises the idle checker against
   evo-x2's config, and flm is disabled there so the template may not render).
5. **The durable, fleet-wide guard is not built**: an eval-time audit
   "`StandardOutput = "socket"` without `StandardError`" belongs in the
   `nixos-modules` collection's `systemd-shape-audit` (a locked input; not editable
   from here without a separate upstream change). Today the guarantee is three
   hand-written lines plus two test cases.
6. **Docs are not updated** except this report (see §c.5).
7. **Nothing is deployed**, so the owner's symptom is unchanged in production.

---

## §c. Not started

1. **A deploy.** Gen 1041's `llama-chat@.service` template has no `StandardError` line (read from `/etc/systemd/system/llama-chat@.service`), so cause 1 is still live; cause 2 lives in the script, also unchanged on the host.
2. **Verification of the fix on the real units** (the four checks): `/v1/models` through `:8850` starts with `HTTP/1.1`; gate verdicts appear in `journalctl -u 'llama-chat@*'`; an ai-meter `/v1/llama-chat` call returns 200; a Crush turn with the `llama-chat` provider succeeds.
3. **Post-deploy watch for `llama-rag`** (row already exists): functional `/v1/embeddings` 1024-dim, `llama_rag_leaks_present 0` while active, 15 min CPU-time deltas at 0, paperless RAG indexing.
4. **`llama-rag` reranker leg**: still off by default (`reranker.enable = false`, zero consumers). Migrated in the same edit but **not** soaked with `bge-reranker-v2-m3`.
5. **Doc truth-up**: `AGENTS.md` still says "llama-chat is a llama.cpp ROUTER since 2026-12-06 (in tree, NOT deployed)" — false since 2026-12-06 13:56 (first `router catalogue` start, journal line 19694); and its llama-rag sentence still describes the 0.3.0 pin; `docs/services/llama-rag.md` and `docs/services/llama-chat.md` do not mention today's changes; `docs/agents/nix-flakes.md:64` still lists `nixpkgs-llama-rag` as a live scoped instance.
6. **TODO surfaces**: `docs/todo/ai-stack.md` rows 145 ("Drop the nixpkgs-llama-rag input") and 180 ("Drop nixpkgs-llama-rag after the real embeddings unit runs the 1.0.0 HIP build") are now done-in-tree but unticked; `TODO_LIST.md:2891` and `:3344` still carry the watch rows; the llama-chat gate/parked-bridge row (ai-stack 166) needs today's cause-2 appended.
7. **The `--trip-window-min` parsing risk** in `pkgs/psi-wait-gate.nix`: `trip_blocks` does `tr -d '[:space:]' <"$TRIP_STATE_FILE"`, so a two-line `last-trip` (seen at 06:09:07 and 06:10:17 today, later a single 07:30:42) concatenates into one 20-digit number, making the age negative, which the code clamps to "a trip just happened". Harmless **today** because no caller passes a window (llama-chat and llama-vlm both default it to 0), but it silently inverts the check for the first caller that does.
8. Nothing was run against the **deployed** `llama-rag` unit to prove the old 0.3.0 was the only CPU-burn variable; the `-lv 4` probe and the soak used the new build.

---

## §d. Totally fucked up (mine)

1. **I nearly shipped a false claim.** My first measurement (1442 tokens, `wall=5.83s cpu=4.28s`, taken mid-storm) was read as "the embeddings run on the CPU" — the premise I then went looking to confirm. Only the `-lv 4` replay (`offloaded 25/25 layers`) and a calm re-measurement (0.20 s / 0.18 s) refuted it. The number was right; the inference was wrong; the trustworthiness of a reading (storm vs calm) is part of the reading.
2. **I re-derived a fix that was already in tree.** The pre-read rule (`rg -il <signature> docs/status/ docs/todo/`) would have found `docs/status/2026-12-06_20-41_…-bridge-stderr-in-client-socket-root-caused-fix-in-tree-status.md` and `…_22-19_…` in seconds. I instead re-proved the whole stream bug and only found them while checking whether anyone had already set `StandardError`. Cost: roughly half the session's diagnosis.
3. **I edited a shared tree while another session was committing.** One evo-x2 eval died `rc=102 contents have changed` exactly as `AGENTS.md` predicts; my red-proof cycles were atomic (single command, restore verified) but the eval that mattered could not finish.
4. **I left `flake.lock` unpruned** after removing the input — the cheapest of the mechanical follow-ups, skipped.
5. **I did not deploy**, so after all of this the owner's two complaints are still live on the host. That is the honest headline of §b.7/§c.1.

---

## §e. What we should improve

1. **Storm-time readings need a PSI label.** Every performance number quoted from this box should carry `io PSI some/full avg10` and `gpu_busy_percent` beside it. Today's 24× swing on the identical request proves it.
2. **"It looks like X" is a first-class bug report.** `llama-rag` looked CPU-only because it never named its offload flags. Units that place work on hardware should say so in the command line; a reviewer must not need a `-lv 4` soak to learn where the model runs.
3. **Bridge templates need a fixed shape, not three copies.** `fastflowlm@`, `llama-vlm-<name>@` and `llama-chat@` repeat the same socket+stderr+socat pattern; the stderr line had to be added to two of them by hand. One helper (`mkBridgeUnit`) would have made the bug impossible.
4. **The durable guard belongs upstream** in `nixos-modules`' `systemd-shape-audit` (class 11: `StandardOutput="socket"` without `StandardError`). In-repo test pins are a stopgap.
5. **A gate that cannot open is worse than no gate.** Any admission policy keyed on a metric whose baseline sits above its threshold is a denial-of-service with good intentions. `psi-wait-gate` callers should be required to record the box's observed baseline beside the threshold.
6. **Read the library before the machine.** Two reports from 2026-12-06 already held cause 1; the todo library already held the 38-refusals-vs-13-successes evidence behind the gate. The pre-read is cheaper than the reproduction.
7. **Deploys are the real bottleneck.** Two independent diagnoses, four code fixes and two new regression pins are parked because the 09:02 deploy was refused (guard trip at 09:02, an eval failure naming port 6379 via `infra-health`, toplevel `--dry-run` exit 1) and the tree never stood still long enough afterwards.

---

## §f. Up to 50 things we should get done next

Ordered by impact. `[D]` = needs the deploy window, `[O]` = owner decision.

1. `[D]` Deploy the llama-chat stderr fix; verify `/v1/models` on `:8850` starts with `HTTP/1.1 200 OK`.
2. `[D]` Verify gate verdicts land in `journalctl -u 'llama-chat@*'` and **not** in the response body.
3. `[D]` One real ai-meter call: `POST :8107/v1/llama-chat/chat/completions` → 200, not 502.
4. `[D]` One real Crush turn on the `llama-chat` provider, with the model cold, timed end to end.
5. `[D]` Prove the fixed gate on a loaded-primary/storm window: request must not wait 900 s.
6. `[D]` Re-soak `llama-chat` on the deployed unit (row "Post-deploy watch of llama-chat on the iGPU").
7. `[D]` Post-deploy `llama-rag` watch: functional `/v1/embeddings` 1024-dim, `llama_rag_leaks_present 0`, 15 min CPU deltas ~0.
8. `[D]` Prove paperless RAG indexing works against the 1.1.0 embeddings server (its consumer path, not `/health`).
9. `[D]` Confirm `llama-reranker` stayed inert (still `inactive`) after the migration.
10. `[D]` Soak `bge-reranker-v2-m3` on 1.1.0 before anyone flips `reranker.enable` (documented, not done).
11. Re-run `nix flake check --no-build --all-systems` once the tree is quiescent; capture the log to `~/.cache/` first (one eval, N reads).
12. Make "eval from a frozen worktree" the standing verification step in this repo's session discipline (`git worktree add --detach ~/.cache/<topic>/wt HEAD`, eval there, remove with `--force`): two direct evals of the live tree died `rc=102` today and the worktree settled it in one pass.
13. Investigate the 24× storm-time CPU burn: per-thread CPU samples of `llama-embeddings` during a storm, joined with `gpu_busy_percent` and the llama-vlm child's activity.
14. Add an idle-spin leg to `scripts/llama-rag-soak.sh` (already a `[ready]` row) — today's PASS cannot see a ROCr idle spin.
15. Extract `mkBridgeUnit` (socket + args + `SuccessExitStatus` + `StandardError=journal`) and convert all three call sites.
16. Propose `StandardOutput="socket"` without `StandardError` as `systemd-shape-audit` class 11 upstream in `nixos-modules`.
17. Add a negative-test leg for the new pins in `scripts/negative-test-lints.sh` (a group, so CI runs them).
18. Fix `psi-wait-gate` `trip_blocks`: read the LAST line of `last-trip` (`tail -1`), not the concatenated file; add a fixture leg with two timestamps.
19. Document the box's io-PSI baseline next to every `--psi-max` in the tree (and in `psi-wait-gate`'s header).
20. `[O]` Decide whether a 180 s wait + proceed is the permanent bridge policy, or whether the plateau detection should be smarter (e.g. `full avg10` + free-memory).
21. Update `AGENTS.md`: the router **is** deployed (2026-12-06 13:56), and the llama-rag GPU-posture sentence now names the root HIP build.
22. Update `docs/services/llama-rag.md` with the retirement, the explicit flags, the `accelerator` option and today's soak verdict.
23. Update `docs/services/llama-chat.md` with the primary-keyed gate and the 180 s/proceed budget (and the flip-back instruction).
24. Update `docs/agents/nix-flakes.md:64` (scoped-nixpkgs list: drop `nixpkgs-llama-rag`).
25. Tick `docs/todo/ai-stack.md` rows 145 and 180; append cause 2 to row 166.
26. Tick/retire `TODO_LIST.md:2891` and `:3344` (the pin watch rows).
27. Add a `[blocked:deploy]` row for the four live verification checks above (item 1-5).
28. Delete the now-dead `docs/agents/nix-flakes.md` "pin policy" mention of the llama-rag example, if any remains.
29. Check whether `inputs` is still referenced in `llama-rag.nix` after the pin removal and tidy the module's function args.
30. Consider `--mlock` for the llama-rag weights (open stability row: nothing passes `--mlock`; GTT paging is the re-read hypothesis).
31. `[O]` Decide the `llama-rag` `accelerator` rollback trigger (which ROCm version / which spin signature forces `cpu`).
32. Measure embedding _quality_ parity between 0.3.0 and 1.1.0 (cosine on a fixed paragraph set) before paperless re-indexes anything.
33. Check whether 1.1.0's default pooling for bge-m3 still matches 0.3.0's (the reranker needs `rank`; the embedder silently needs the right one).
34. Watch the `paperless` 502 rate for `upstream="llama-embeddings"` for 24 h after the deploy (a SigNoz rule already exists).
35. Verify `ai-meter`'s `llama-chat` upstream record (`/var/lib/ai-meter/usage.jsonl`) starts showing 200s again after the deploy.
36. Add an ai-meter assertion: any `code="502"` with a body matching `malformed HTTP status code` should be a named alert (it was invisible for a day).
37. Give browser-history's `/api/doctor` `checks[].ai` a probe that catches this class (it reported nothing while `:8850` was answering garbage).
38. Re-check `MaxConnections = 64` is still enough with a 180 s (not 900 s) gate budget; consider lowering back.
39. Add `StandardError=journal` assertions for `ai-meter`'s own socket units, if any exist.
40. Audit every `StandardInput = "socket"` in the tree for the same default-to-socket stderr (only three found today; prove it with a grep, not memory).
41. `[O]` Decide whether `llama-embeddings` should be socket-activated/idle-stopped like chat (it is always-on, ~1 GB ROCm0 + 577 MiB, and its burn matters only under storms).
42. Re-examine the `--ubatch-size 2048` choice on 1.1.0 (the flag's semantics shifted across versions; verify the chunk size still covers llama-index's 1024-token chunks).
43. Document the retrieval of the retired pin: where the 0.3.0 build's store path came from, so a future bisect can still reach it.
44. Check `docs/todo/upstream.md`'s llama.cpp #19482 / #31886 watch rows — the unpin argument is now stronger (we run 1.1.0 with `--load-mode none`); record that.
45. Add a session-discipline bullet: "a performance number measured during an IO storm is not a hardware verdict".
46. Add a session-discipline bullet: "check the two most recent reports about the exact error string before reproducing it".
47. Re-run `scripts/check-todo-system.sh` after the TODO edits and record the WARN count.
48. `nix fmt -- <changed files> --fail-on-change` over the six touched files.
49. Re-verify the whole `flake-input-pin-audit` after the allowlist edit (the audit fails on stale rows — prove the tree still evals without it).
50. `[O]` Decide whether to keep `docs/status` reports referencing the retired pin as-is (historical) or add a one-line banner to `docs/services/llama-rag.md` pointing at this report.

---

## §g. Three questions I cannot answer myself

1. **Deploy authority and timing.** The 09:02 deploy was refused (guard trip 1917 s old; a port-registry eval failure naming `6379` via `infra-health`; toplevel `--dry-run` exit 1 at tree `e3a292b`), and another session is committing every few minutes. Do you want me to (a) drive `scripts/deploy-when-quiescent.sh --fire` and fix whatever blocks it, (b) hand you the list and stop, or (c) deploy only after you clear the shared tree? Everything in this report is inert until that call.
2. **Is `proceed` after a 180 s wait the policy you want for a cold 23.4 GB load?** The alternative is `refuse` with a realistic threshold, but under this box's IO profile a refuse-based gate is what made llama-chat unusable. If you prefer "never load during a storm", say so and I will gate on `full avg10` with a threshold measured from a real quiet window instead.
3. **Does the bonsai catalogue entry belong on `evo-x2` at all right now?** It is unsoaked, never loaded, and it was the trigger that turned a harmless check into a permanent gate. Options: keep it (the gate is now primary-keyed and cannot misbehave), move it to a `[blocked:deploy]` soak first, or drop it until it has a consumer.

---

## Appendix: evidence paths and commands used

- Journal: `journalctl -u llama-embeddings`, `journalctl -u llama-chat`, `journalctl -u 'llama-chat@*'`
- Unit shapes: `/etc/systemd/system/llama-embeddings.service`, `/etc/systemd/system/llama-chat@.service`
- Offload proof: `sj4rpa8y…-llama-cpp-0.3.0/bin/llama-server --embedding -m …/bge-m3.gguf --port 18849 … -lv 4`
- A/B: `socat TCP-LISTEN:<port>,fork,reuseaddr EXEC:<bridge>,stderr`
- Policy: `psi-wait-gate --psi-file /tmp/storm.psi --max-wait-sec 2 --on-exhausted {proceed,refuse}`
- Soak: `sudo ./scripts/llama-rag-soak.sh …` (PASS, 35 samples)
- Checks: `nix build .#checks.x86_64-linux.llama-chat-accelerator .#checks.x86_64-linux.llama-vlm-accelerator`
- Prior reports: `docs/status/2026-12-06_20-41_…-bridge-stderr-in-client-socket-root-caused-fix-in-tree-status.md`, `docs/status/2026-12-06_22-19_…-parked-bridges-sigpipe-cycle-status.md`

---

## §h. Continuation (2026-12-07, later the same day) — truth-up, a latent trip-gate bug, and the deploy

**Docs and TODO truth-up (all in tree).** `AGENTS.md` now says the router is live since generation 1041, llama-rag left its 0.3.0 pin, and the llama-vlm iGPU flip is in tree/not deployed. `docs/services/llama-rag.md` gained a 2026-12-07 bullet (pin retired, HIP build, `accelerator` option, soak) and its 2026-09-14 pin bullet is marked RETIRED. `docs/services/llama-chat.md` head now describes the primary-keyed cold test + 180 s-then-proceed, its stderr bullet says the fix is in tree/deploy pending, and a new bullet names "llama-chat does not work in Crush" plus the two stacked causes. `docs/agents/nix-flakes.md:64` drops `nixpkgs-llama-rag` from the scoped-nixpkgs list. `docs/todo/ai-stack.md` row 145 is DONE, row 180 records the switch/input-drop done and the real-unit watch owed, row 166 gained the second cause; the `TODO_LIST.md` NOW bullet was updated and the dead queue row removed. `scripts/check-todo-system.sh` passes (structure clean; 134 pre-existing unharvested §f WARNs unchanged).

**A latent trip-gate bug found while hardening (both fixed + fixtures).** `psi-wait-gate`'s `trip_blocks` and `deploy.sh`'s `deploy_trip_recency_gate` both parsed the guard's `last-trip` file with `tr -d '[:space:]'`. A multi-line file (torn write / second writer — live 2026-12-07 it held two epochs) glues into one 20-digit future epoch whose negative age clamps to "a trip just happened", permanently blocking every gated wait and every deploy. Both now take the MAX numeric epoch instead. `psi-wait-gate selftest` gained legs 12/13 (all-aged multi-line admits; newest-fresh multi-line holds) and `scripts/test-deploy-pipeline.sh` gained the matching pair — 105 assertions hold; `nix build .#checks.x86_64-linux.psi-wait-gate-selftest` green; `shellcheck scripts/deploy.sh` clean.

**Pre-deploy live capture (proves the symptom is still live on the host).** A raw `GET /health` through `:8850` returned, byte for byte, `OK: llama-chat-request — admitted after 1 check(s), 0s (IO PSI some avg10=1.19% < 30%)\nHTTP/1.1 200 OK…` — the gate verdict ahead of the status line, exactly what ai-meter rejects as a malformed status. The deployed `llama-embeddings` still runs `sj4rpa8y…-llama-cpp-0.3.0` with no `--gpu-layers`; the tree renders `cmga42jb…-llama-cpp-1.1.0 --gpu-layers all --load-mode none` and `llama-chat@` `StandardError=journal`.

**Deploy path.** Deployed from a frozen detached worktree at the committed HEAD (`~/.cache/lc-deploy/wt`, never the shared dirty tree — two other sessions hold uncommitted WIP in `dns-blocker.nix` and `integration-registry.md`). The 09:02 blockers had cleared: the guard trip aged past the 60-min window, PSI was calm (some avg10 < 5), and the 6379/`gatus-coverage-audit` assertion had already been fixed in tree (`infra-health.nix` allowPorts). Outcome and the post-deploy verifications are recorded in the next report section as they land.

### §h.1 Deploy outcome: BLOCKED by three upstream red tips (not by anything in this session's work)

The frozen-worktree keep-going toplevel build (HEAD + all local repairs) ends with **0 hash mismatches** and exactly three root builder failures, all upstream:

| Package                          | Root cause                                                                                                                                                                                                       | Fixable here?                                                                                                                                                            |
| -------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `browser-history-server-bfa5ef7` | Go syntax error in `api/dashboard.go` — a mid-refactor struct with its `type TokenUsage struct {` line replaced by a comment (`non-declaration statement outside function body`)                                 | No. **Still red at the newest upstream commit `d7da94b`** (read via `gh api contents`), so float-forward cannot fix it; only the upstream author can finish the refactor |
| `cv-9dbdad6-go-modules`          | `go mod tidy inside the vendor FOD changed committed go.sum` (go.mod/go.sum drift)                                                                                                                               | No, upstream — locked `9dbdad6`, a newer `58c7ae3` exists so a float MAY clear it, but it must be verified by a build                                                    |
| `atlas-cec668d`                  | `internal/cli` test suite HANGS 600 s (watermill event loops idle, `database/sql` opener parked); locked rev == upstream tip `cec668d`; the previous deploy ran `atlas-36dadcb` where checkPhase passed in 1m17s | Owner call: the `doCheck = false` sandbox-suite precedent exists, but masking a same-day test regression is not an agent decision                                        |

Everything I could repair locally is repaired and proven: 10 stale go-modules vendorHash literals (via `scripts/fod-hash-diff.sh --apply`, got values from the enumeration), 3 `overrideAttrs` shims re-added (PMA module+lib twin, go-humanize-linter, quotaboard's upstream `lib.fakeHash` regression), and a local `pkgs/infra-health` test compile bug (`_ = t.Cleanup(...)` is invalid Go) fixed — `.#infra-health` builds green. What is NOT done is the deploy, because the tree cannot produce a toplevel until the three upstream tips are fixed; pinning owner repos is forbidden by doctrine and float-forward was disproved for browser-history.

**Pre-deploy symptom capture stands as proof the fix is needed** (byte-for-byte, §Pre-deploy live capture): `:8850` still emits the gate verdict ahead of `HTTP/1.1 200 OK`, and `llama-embeddings` still runs `sj4rpa8y…-llama-cpp-0.3.0` with no `--gpu-layers`.
