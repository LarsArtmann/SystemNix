# llama-chat residency: hidden dashboard probe, ctx 64k, thinking override, abliteration softened — status + self-review

**Date:** 2026-11-29 04:35 CET (session started 2026-11-28 10:57 CET)
**HEAD at report time:** `939c99424`; HEAD moved to `576b4f6d7` while this file was being written (daemon auto-commit swept my six changed files plus two other sessions' reports/tasks). The change verification below was re-done against `576b4f6d7`: all six of my files carry the edits.
**Scope:** everything below was VERIFIED in this session with the command named beside it. Explicitly NOT verified: any switch/activation of the changes in this report (nothing I changed is deployed), the rendered Caddyfile (eval only), the 64k memory footprint live, the post-deploy idle-unload behavior, and the new `probePaths` feature's runtime behavior. CI run `46178578696` was inspected through `gh run view`; its statix failure predates this session's commits and was not caused by them (my four changed files pass statix, see §a.9).

---

## 0. Why this session ran

The session opened with "Why did we just crashed ~20 minutes ago?" (freeze #66, 2026-11-28 10:43:28, hardware-watchdog reset, panic-class pstore evidence, last pre-`crash_kexec_post_notifiers` cut). That diagnosis is already published:

- `docs/status/2026-11-28_12-15_freeze-66-llama-chat-idle-ttl-engine-panic-last-pre-fix-capture-cut.md`
- `docs/status/2026-11-28_14-10_freeze-66-status-watchdog-resets-without-dumps-breakers-retries.md`
- `docs/status/2026-11-28_16-40_freeze-66-second-status-self-review-live-storm-in-flight-deploy.md`
- ledger row **#66** in `docs/agents/stability.md`; evidence `docs/status/tasks/2026-11-28_11-04_boot-0737ecd7-evidence-pull.md`

The owner then asked three follow-ups that became this report's work: (1) should llama-chat stay resident at ~33 GB or keep the 60-min unload; (2) what model is it and what should replace it; (3) ctx size and consumer-chosen thinking. The new instruction line for this report was to fix the NixOS/service-management issues FIRST, to soften the abliteration rule, and to report comprehensively.

---

## 1. Direct answers to the owner's questions

### 1.1 The 60-min TTL was dead — and the cause was not the TTL

**PapDashboard was probing the model every 30 s.** Verified live three ways:

| Evidence                                      | Result                                                                                                                                                        |
| --------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `ss -tnp` + `sudo -n ss -tnp`                 | every 30 s: `127.0.0.1:<ephemeral> → 127.0.0.1:8850` owned by **caddy** (fd 307), then a socat bridge `:8850 ↔ :8851`                                         |
| `/var/log/caddy/access-llama.home.lan.log`    | `GET /` from `192.168.1.200`, UA `Go-http-client/1.1`, every 30.0 s (17:39:42, 17:40:12, 17:40:42 …)                                                          |
| `ss -tnpH` loop over `192.168.1.150:443`      | `papdashboard` (pid 952309, user `papdashboard`) holds the long-lived client sockets                                                                          |
| tile config `/etc/papdashboard/services.json` | `llama.cpp Chat` tile has `href: https://llama.home.lan` and no `checkUrl`; papdashboard.nix:386 documents "tile status is probed SERVER-SIDE … against href" |

Each probe spawns a per-connection bridge. The idle check counts bridge lifecycle lines inside the keep-alive window as traffic, so the window was **never** empty: the 23.4 GB model stayed resident (~33 GB of RAM) with zero real chat traffic, and the 60-min `keepAlive` was effectively infinite. The dashboard dot also meant "model warm", not "service healthy", and probes consumed the 4-bridge `MaxConnections` budget.

### 1.2 Residency verdict

- Memory is the cheap resource on this box: 124 GiB total, **66.9 GB MemAvailable** with the model resident (`grep MemAvailable /proc/meminfo` at 04:28).
- IO is the expensive one: the model is 23.4 GB and a cold load reads all of it. Measured iGPU reload **78 s** (17:31:58 ExecStart → 17:33:16 `/health` 200), ~2m29s in the soak; 175 loads in 7 days (journalctl count) ≈ **4 TB/week** of QLC reads, and every load is the freeze-#40/#43/#66 storm-seed class.
- GTT is pinned and invisible to the unit's cgroup: `mem_info_gtt_used` 25,466,904,576 B card-wide, cgroup 10.46 GB now / 17.37 GB peak, `memory.events` all zero. The guard's global view sees the RAM, its per-cgroup ranking does not.
- **Recommendation:** treat residency as a deliberate choice, not a probe side-effect — keep it warm during the day, let a real TTL unload it when unused, and cut the footprint when the model changes (a 9B at Q6_K is ~7.5 GB, making the question disappear). No TTL change was made in this pass; the decision depends on the model swap.

### 1.3 ctxSize: is ≥50k right?

**Yes, and 64k is the conservative pick — the old 32k was a leftover from the CPU era.** The model is a hybrid linear-attention MoE (`Qwen3_6Moe` config: 40 layers, `full_attention_interval: 4` → only 10 full-attention layers, `num_key_value_heads: 2`, `head_dim: 256`, `max_position_embeddings: 262144`). KV ≈ 10 × 2 × 256 × 2 (K+V) × 2 B ≈ **20 KiB/token**:

| ctx                   | KV (full-attn layers only) | KV if llama.cpp sizes all 40 layers |
| --------------------- | -------------------------- | ----------------------------------- |
| 32k                   | ~0.64 GiB                  | ~2.6 GiB                            |
| **64k (new default)** | **~1.3 GiB**               | ~5.2 GiB                            |
| 128k                  | ~2.6 GiB                   | ~10.4 GiB                           |
| 262k (native max)     | ~5.0 GiB                   | ~20 GiB                             |

Both readings fit; the live cgroup must confirm which llama.cpp chose. Real measured turns are 4.9k (InboxClean) and 6.1k (browser-history summary), so 64k is already 10× headroom. If a later need is genuine, 128k is affordable; going below 50k is not worth arguing about because the cost is this small.

### 1.4 Thinking: consumer decides, server default stays off

Implemented as a real option, not prose:

- `services.llama-chat.thinkingDefault` (`nullOr bool`, default `false`) → emits `--chat-template-kwargs '{"enable_thinking":<bool>}'`; `null` omits the flag and leaves the template default.
- `services.llama-chat.extraArgs` (`listOf str`, default `[]`) → appended, shell-quoted, for build/model tuning without a module edit.
- Per-request override is supported by llama.cpp 1.0.0: the README documents `chat_template_kwargs` on `/v1/chat/completions` with `{"enable_thinking": false}` as the example, and the binary contains `chat_template_kwargs` plus `invalid type for "enable_thinking" (expected boolean, got string)` (grep of `libllama-server-impl.so`). Consumers can therefore send `{"enable_thinking": true}` and get a reasoning block; InboxClean, which sends nothing, keeps today's safe default.

### 1.5 Model: one mid-size model, per the owner's direction

Facts verified against the HF API this session:

| Candidate                                               | Params / arch                                                            | Native ctx | License    | GGUF availability                                                      | Uncensored variant                  | Verdict                                                                                                                                                                                                                        |
| ------------------------------------------------------- | ------------------------------------------------------------------------ | ---------- | ---------- | ---------------------------------------------------------------------- | ----------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **MiMo-V2.6-Distill-Qwen-9B**                           | 9.41B dense, Qwen3.5 hybrid (same `qwen3_5` family as the current brain) | 262,144    | MIT        | bartowski / ggml-org: Q4_K_M 5.84, Q5_K_M 6.88, Q6_K 7.51 GB           | mradermacher **ARA-Abliterated-i1** | **Best first trial** — the whole runtime path (hybrid-linear kernels, gfx1150 HIP, `--jinja` tool calls, `enable_thinking=false`) is already proven by the current Qwen3.6 unit; `libllama.so` 1.0.0 carries the `qwen35` arch |
| **Inkling-2-Mini** (thinkingmachines)                   | 26.4B MoE / ~5.4B active, looped transformer (`Inkling2Loop`), 1M ctx    | 1,048,576  | Apache-2.0 | unsloth UD quants (Q4_K_M 16.6, Q6_K ~23.9 GB), uncensored GGUFs exist | yes                                 | Most capable on paper, but brand-new arch and a different thinking knob (`reasoning_effort`, not `enable_thinking`); revisit after the llama.cpp path matures                                                                  |
| **DeepSeek-V4.1-Flash-1017-Distill-Qwen-9B** (Jackrong) | 9.41B, Qwen3.5-9B LoRA distill of the Flash teacher                      | 262,144    | Apache-2.0 | Jackrong Q4_K_M 5.78, Q5 6.64, Q6 7.56 GB                              | none found                          | Drop: the card's own table puts it at parity with base Qwen3.5-9B (89.53 vs 89.60 self-eval) and it is code/reasoning-focused, not agentic                                                                                     |

**Recommendation:** trial **MiMo-V2.6-Distill-Qwen-9B** first, at **Q5_K_M or Q6_K** (owner dislikes low quants), using an abliterated GGUF as a bonus, not a gate. Keep the current 35B as the quality/fallback model. Gate the swap on evidence, not vibes: structured `tool_calls`, a real InboxClean turn inside 3 min, logprobs YES/NO margin for paperless-triage, >=64k ctx at ~8–10 GB, and the iGPU soak under the unit sandbox.

### 1.6 Abliteration policy softened (owner instruction, 2026-11-28)

Three surfaces changed together:

- `modules/nixos/services/llama-chat.nix` header — "Abliteration is a PREFERENCE, not a hard gate … the 2026-10-12 directive … is retired".
- `docs/services/llama-chat.md` Model section — same, plus the binding gates named.
- `docs/todo/ai-stack.md` bench row — title now "(abliterated preferred — owner revision 2026-11-28; family-only retired)" plus an `UPDATE 2026-11-28` clause and a softened variant clause.

---

## 2. a) FULLY DONE

### a.1 Freeze #66 autopsy (earlier in this session, already published)

- Dying boot `0737ecd7…` 2026-11-25 11:06:51 → 2026-11-28 10:43:28 (71 h 36 m), journal cut on sub-ms lines; next boot `56ba232e…` at 10:46:06 (158 s gap).
- Reset reason `0x02000800` hardware watchdog in the recovery boot; EFI pstore holds 16 `Panic#1` records of the 512 MiB kdump capture kernel (OOM inside the capture kernel, `System is deadlocked on memory` at 9.476 s).
- Engine: the gen-1033 idle check ran the store **directory** (`lib.getExe` missing), so both llama-chat and llama-vlm unloaded at the first check; clients re-triggered cold loads. Fix `2818c0751` landed in tree 2026-11-28 03:09.

### a.2 The idle-check fix is LIVE and healthy (gen 1034)

- Unit active since 17:33:16 with the iGPU build; `llama-chat-idle.timer` fires every 5 min (17:26/17:31/17:36/17:41 …) and every run finishes without a failure line (before the fix they failed with `… Is a directory`, exit 126).
- 15 loads on the current boot, 4 failed starts — all before the 17:33 iGPU start; no stop/reload since.

### a.3 Hidden-residency cause identified (the dashboard probe)

See §1.1. Commands and outputs recorded; the `llama-chat` tile in `/etc/papdashboard/services.json` carries `href` without `checkUrl`, so the probe falls through to the proxied root.

### a.4 `vHost.probePaths` implemented end-to-end (in tree, not deployed)

- `modules/nixos/services/integration.nix`: new `vHost.probePaths` option (list of str, default `[]`) + pass-through into `services.caddy-config.extraVHosts`.
- `modules/nixos/services/caddy.nix`: new `probePaths` option on the `extraVHosts` submodule; `syntheticProbeBlock` renders
  ```
  @syntheticProbe path /healthz
  handle @syntheticProbe { respond "ok" 200 }
  ```
  ahead of every auth/proxy `handle`, and `renderVHost` wraps whichever vhost shape (plain / protected / static) with it.
- `modules/nixos/services/llama-chat.nix`: entry now sets `vHost.probePaths = [ "/healthz" ]` and `homepage.checkUrl = "https://llama.${config.networking.domain}/healthz"`; a comment explains that a probe reaching :8850 is a load, not a health check.
- Design note: `/healthz` is deliberately answered before `forward_auth`, so external probes do not trigger oauth2-proxy; the response is a constant `ok` and leaks nothing.

### a.5 ctxSize raised 32768 → 65536

With the hybrid-attention KV math in the option description and the measured-turn evidence (4.9k/6.1k). Native max 262144 documented; the description tells the operator to confirm the live cgroup after any bump rather than trust the arithmetic.

### a.6 Thinking/consumer control implemented

See §1.4. `execStart` now conditionally emits the kwargs flag and appends `extraArgs`; the option description, the module header narrative, and the runbook all state the per-request override.

### a.7 Abliteration rule softened on all three surfaces

See §1.6; verified with `rg -n -i 'abliterat'` afterwards (no remaining "HARD requirement" claim in the llama-chat module or runbook).

### a.8 Foreign breakage that blocked every deploy fixed

`flake/parts/checks/selftests.nix:511` called `lib.assertMsg cond msg unit.serviceConfig.ExecStart` — three arguments, so the check evaluated `true` (a Boolean) as a function and every `nix flake check` died with `attempt to call something which is not a function but a Boolean: true`. This is what aborted the 17:40 deploy (`/var/log/systemnix-deploys/2026-11-28_17-40-32.log`, exit 1 after 363 s, line 42 + 56). Replaced with an explicit `if … then … else throw`; `nix eval --raw .#checks.x86_64-linux.signoz-retention-rendered.drvPath` now returns `nnl7myx5da5xazmlhlh43j1ppnvxbgyf-signoz-retention-rendered.drv`. **Disclosure:** this is another session's file, committed-but-broken in HEAD; I patched it because it blocked all deploys and no uncommitted work was present in it.

### a.9 Tree health after the changes

| Check                                                                                             | Result                                                                                                                                                                    |
| ------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath`                | `bi919arjrshb4b1jzbxvwd2q8i47qkkp-nixos-system-evo-x2-26.11.20261124.58d0d3e.drv` (clean, only pre-existing warnings)                                                     |
| `nix run nixpkgs#statix -- check` on llama-chat.nix / caddy.nix / integration.nix / selftests.nix | rc 0 on all four                                                                                                                                                          |
| `nix fmt -- --fail-on-change` on the same four                                                    | first run flagged llama-chat.nix and treefmt rewrote the `+ lib.optionalString` continuation (cosmetic, AST unchanged); **final re-run: `formatted 0 files (0 changed)`** |
| `bash scripts/check-todo-system.sh`                                                               | "OK: TODO queue/library structure clean"; WARN 97 unharvested §f-bearing reports (pre-existing + parallel sessions')                                                      |

### a.10 Boot-chain and mirror verified (no repair needed)

- `readlink /run/current-system` == `readlink -f /nix/var/nix/profiles/system` == `/nix/store/c25v4icr4zj94l9z0nl5hgn7y9hz67sf-nixos-system-evo-x2-…` (gen 1034).
- Both ESPs carry an entry whose `options init=` is that store path; `/boot/loader/loader.conf` and `/boot-mirror/loader/loader.conf` both `preferred nixos-d9af2cbe…conf` (file on disk is `…+3.conf`, the boot-counting suffix). Verified via `sudo -n sh -c 'grep -l c25v4icr… /boot*/loader/entries/*'`.
- `boot-mirror-sync` last ran 17:00:56 OK ("50 entries, 402M mirrored"); the 16:24:54 divergence failure was healed by that run.
- The kernel cmdline now carries `crash_kexec_post_notifiers` (gen 1034) — #66 was the last pre-fix cut, consistent with the autopsy.

### a.11 CI inspected (not trusted from memory)

`gh run view 46178578696`: 5/5 non-green. Real reasons:

- **nix-check** fails on **statix warnings in `tests/test-ai-meter.nix`** (`useless_parens` at 199:15 and 232:2) → exit 1; every later step (deadnix, formatting, eval, trap-lint, ports, templ) is skipped. Not my files; my four files pass statix.
- **vm-tests (niri-session)** and **(pool-recovery)** fail at evaluation with `error: Failed to fetch git repository 'ssh://git@github.com/LarsArtmann/Code-To-CV-Agent'` — the known private-input credential step, not a test defect.
- **shellcheck** passes.

---

## 3. b) PARTIALLY DONE

1. **The residency fix is in the tree only.** Gen 1034 does not carry `probePaths`, 64k, or the thinking option. Nothing was deployed (owner instruction); no deploy fired by me.
2. **Synthetic probe is eval-proven, not runtime-proven.** The Caddyfile was not adapted/validated locally; `caddy validate` runs at deploy. No test asserts the rendered block.
3. **Tile `checkUrl` takes effect only after PapDashboard re-reads `/etc/papdashboard/services.json`** (a restart); the deploy restart covers it, but that is unverified.
4. **64k memory footprint unverified.** Live unit is still at 32k; cgroup peak 17.37 GB is the 32k number.
5. **Thinking override unverified live** (default-off still runs; the per-request path was verified only by documentation + binary strings).
6. **Idle-unload behavior unverified over a full window.** The probe would have kept it hot; with the probe removed a genuine 60-min quiet period must be observed after deploy.
7. **llama-vlm-cap treadmill** is explained by the same broken idle check (13-min stop / 20-min reload cycles until 16:24) and the fix is live, but no >2 h quiet-window verification was done.
8. **TODO harvest** added only two rows (blocked:deploy verification, blocked:user model trial); the rest of §f is deliberately not harvested (owner-gated, or already tracked).
9. **Self-review items in §5** are recorded, not implemented.

---

## 4. c) NOT STARTED

1. Deploy of anything in this report.
2. Live verification of `probePaths` / tile checkUrl / idle unload / 64k cgroup.
3. MiMo 9B download (~6.6–7.5 GB), soak, tool-call and logprobs tests.
4. Decision + wiring for a memory-guard stop lever on llama-chat (pinned GTT is upstream of its cgroup accounting).
5. Watchdog documentation drift fix (stability rows still say the WDT contract is "30 s"; live `watchdogd` runs `timeout = 90`).
6. CI unblock: statix fix in `tests/test-ai-meter.nix`, private-input credentials in workflows (owner step), workflow re-verification.
7. Negative test for the new `probePaths` Caddy feature.
8. Any change to `keepAlive` (60 min unchanged this pass).
9. `docs/services/caddy.md` note for the new synthetic-probe seam.
10. Re-running the TODO gate after the two harvested rows land (structure was clean before them).

---

## 5. d) TOTALLY FUCKED UP (self-inflicted, all repaired)

1. **A comment edit anchored on a prefix** turned
   `# The template-kwargs kill the template's default  thinking phase —`
   into a mangled block; then `sed -i '169,170d'` deleted the wrong two lines (it took the replacement's tail plus the original), which I repaired with a targeted `sed …a\`. Cause: the View output renders the literal `thinking` as a tag, so my exact-match string silently differed from the file.
2. **A one-write atomicity failure:** my option definitions and the `execStart` consumer were separated by a daemon auto-commit, so HEAD briefly contained `cfg.thinkingDefault` with **no option defined**. Any session's eval failed in that window. Re-inserted the options; verified by `grep` + a clean toplevel eval. Lesson: add an option and every consumer in ONE write.
3. **An invalid absence probe:** `sudo -n grep -h '^options' /boot/loader/entries/*.conf` returned 0 matches because the glob expanded in the _user's_ shell (root-only dir), which I nearly read as "the boot entry is missing → UNANCHORED". Corrected by running the glob inside `sudo -n sh -c`; the anchor was fine.
4. **Hallucinated identifier in an edit anchor** (`amdgpu_amdkfd_uvm_alloc…` vs the real `…_gpuvm_alloc…`) — two failed edits burned on it.
5. **I trusted a background eval's completion** (job `0C7`) without recording its output; the shell was gone when I looked, so that eval had to be re-run. Verify-then-report, not report-then-hope.

---

## 6. e) WHAT WE SHOULD IMPROVE (process, not features)

1. **Atomic option + consumer edits.** One python/write call per logical change; then `rg` the definition. The daemon is fast enough to commit half a change.
2. **Anchor edits on structurally unique lines, never on lines whose text contains CJK-free angle-bracket tags** (`thinking`), and never on a prefix of a line (the tail survives).
3. **Root-only globs must travel with the privilege:** `sudo -n sh -c '...'`, not `sudo -n cmd /root-only/*`.
4. **Prove the delivering layer:** the new probe is eval-proven only; the next session must read the rendered Caddyfile and the live access log, exactly as the freeze-#66 work required.
5. **Label inference vs measurement.** The papdashboard client attribution is strong (UA + tile config + process sockets) but not packet-attributed; future reports should keep that distinction.
6. **Do not treat the repo's auto-commit as a green build.** It runs `--no-verify`; the foreign statix failure in HEAD is the proof. Run the same linters locally on your own files, and check CI before trusting HEAD.
7. **When a foreign commit breaks every eval, fix it loudly.** I patched `selftests.nix` and disclosed it; the alternative — waiting — costs every session.
8. **Report context is a snapshot:** HEAD moved three times during this work and another session wrote two status reports. Pin the sha and quote commands, as done here.

---

## 7. f) Up to 50 things to do next (ordered by impact)

**Deploy + verify (P0)**

1. Deploy the tree containing `probePaths`, 64k ctx, `thinkingDefault`/`extraArgs` (gen 1035).
2. Assert `readlink /run/current-system` == the new profile generation and that the new toplevel has a boot entry on **both** ESPs; re-run `boot-mirror-sync` and require `ExecMainStatus=0`.
3. Read the rendered Caddyfile: `@syntheticProbe path /healthz` + `handle` present on `llama.home.lan`, ordered before `forward_auth`.
4. Probe `https://llama.home.lan/healthz` from the LAN and assert 200 with `ok`.
5. Watch `access-llama.home.lan.log` for 2+ minutes: no `GET /` from papdashboard; only `/healthz`.
6. After 60 quiet minutes, assert `llama-chat.service` inactive and `mem_info_gtt_used` back near baseline.
7. Set llama-chat `keepAlive` to the chosen value (60 min / 4 h / 24 h) and note it in the runbook.
8. Measure the 64k cgroup: `memory.current`, `memory.peak`, `memory.events` after a real load.
9. Verify a per-request `chat_template_kwargs {"enable_thinking": true}` returns `reasoning_content` and the default does not.
10. Verify `inboxclean doctor` after the restart (served alias unchanged).

**Model (P1)**
11. Download the chosen MiMo GGUF (Q5_K_M/Q6_K, abliterated if preferred) under `/data/ai/models/...`; record sha256.
12. Soak it with `scripts/llama-rag-soak.sh --mode chat --force` in the unit sandbox.
13. Tool-call contract: OpenAI `tool_calls` parsed, arguments valid, round trip.
14. InboxClean-shaped turn: 4.9k ctx + one tool call, must finish <3 min.
15. Paperless-triage logprobs margin test (YES/NO).
16. 64k prompt-processing/decode benchmark at `--parallel 1`.
17. Side-by-side quality set (email triage, summary, tool choice) vs the 35B.
18. Only then swap `modelPath`/`alias`/`memoryMax` (8–12 GB) and update inboxclean's `LLM_MODEL` by alias.
19. Keep the 35B as the documented fallback alias/unit.
20. Revisit Inkling-2-Mini after its llama.cpp/gfx support matures; evaluate `reasoning_effort`.
21. Drop the Jackrong distill from the candidate list (documented reason).
22. If MiMo is rejected, try the current family's Unsloth UD-Q4_K_M + `--cache-type-k/v q8_0`.

**Guard / memory (P1)**
23. Decide the GTT reclaim policy: add `llama-chat.service` to a memory-guard stop list at a named watermark, or rely on OOM preference.
24. Measure `MemAvailable` with the model resident vs unloaded to pick the watermark.
25. Document the cgroup blind spot in the guard runbook (already in llama-chat.md; make it guard-side).
26. Add a llama-chat "unload" helper action for the owner (`systemctl stop` is the lever).

**Docs (P2)**
27. Fix the WDT "30 s" drift in the freeze-#34 ledger row and the family table (live: 90 s).
28. Note the new synthetic-probe seam in `docs/services/caddy.md`.
29. Record the per-request thinking override in `docs/agents/ai-stack` or the llama runbook consumers section.
30. Record the dashboard-probe class in the integration-registry doc (tile probe = synthetic path for on-demand backends).
31. Update `docs/services/llama-chat.md` Numbers table with the 64k/iGPU figures once measured.
32. Add the prefix-anchor and root-glob lessons to the project's agent notes (candidates for `docs/agents/*`).

**Tests (P2)**
33. Negative test for `probePaths`: render must contain the handle; a vhost without `probePaths` must not.
34. Extend `tests/test-llama-chat-accelerator.nix`: execStart carries `--chat-template-kwargs` iff `thinkingDefault != null`; ctx appears; `extraArgs` appended.
35. A check that the llama tile's `checkUrl` is the synthetic path (registry fan-out assertion).
36. Add the papdashboard-probe regression idea to `scripts/negative-test-lints.sh` or the VM tests.

**CI (P1, partly owner)**
37. Fix `tests/test-ai-meter.nix` statix warnings (useless_parens) so `nix-check` reaches the later steps.
38. Re-run `nix flake check --no-build --all-systems` locally after the statix fix.
39. Request/refresh the read-only PAT + deploy keys for private inputs (owner, plan v6 T02).
40. Re-run the vm-tests after credentials land; confirm niri-session and pool-recovery pass.
41. Re-check `go-deps-audit`, `negative-tests`, `secret-history-scan` after that.
42. Decide whether statix should be a pre-commit blocking leg for daemon commits (or teach the daemon to run it).

**Backlog / housekeeping (P3)**
43. Run `scripts/check-todo-system.sh` after the two harvested rows and confirm the ratchet.
44. Harvest the remaining §f items that the owner names; do not bulk-harvest the owner-gated ones.
45. Triage the 97 unharvested §f-bearing reports (docs-health HARVEST mode), oldest first.
46. Re-run `session-start-probe.sh --gate` at the next session start and compare with this snapshot.
47. Check `llama-vlm-cap` over a >2 h quiet window (confirm the cold-load treadmill is gone).
48. Confirm the ai-meter ledger shows the real chat call counts (decide the TTL from data, not guesses).
49. Add the freeze-#66 capture-cage decision (2 GiB + detector order) to the owner ruling queue if not already.
50. Re-verify the boot anchor + mirror after the next deploy and after any reset (the gen-1030 class).

---

## 8. g) Three questions I cannot answer myself

1. **Deploy now, or hold the whole batch until the model decision?** A 9B swap changes `memoryMax`, ctx and the resident footprint; deploying 64k on the 35B first costs a load/restart cycle but proves the probe fix today. I cannot choose your appetite for one more iGPU reload cycle.
2. **Which quant and which model do you want downloaded first?** Q5_K_M (~6.9 GB, abliterated vs untuned) is my pick, Q6_K (~7.5 GB) if quality outranks 0.6 GB; Inkling-2-Mini would be ~16.6 GB and an unproven arch. This is taste plus download/disk policy.
3. **What is the memory-guard rule for the pinned GTT copy?** The cgroup cannot see it, so the choice is a global `MemAvailable` watermark at which `llama-chat.service` is stopped, or "kernel OOM preference only". Guard zones are owner-gated; I will not invent a watermark.

---

## 9. Live snapshot at report time (2026-11-29 04:28 CET)

| Item              | Value                                                                                                                      |
| ----------------- | -------------------------------------------------------------------------------------------------------------------------- |
| HEAD              | `576b4f6d7` (this report's own file + two foreign files were still uncommitted when it was written)                        |
| Toplevel eval     | `bi919arjr…-nixos-system-evo-x2-26.11.20261124.58d0d3e.drv` (clean)                                                        |
| Running system    | `c25v4icr…` = profile `system-1034-link`; preferred boot entry Gen 1034 on both ESPs                                       |
| io PSI            | some avg10 1.53 %, avg60 1.89 %, avg300 4.23 % (calm)                                                                      |
| MemAvailable      | 66.9 GB                                                                                                                    |
| llama-chat (live) | active since 17:33:16; cgroup 10.46 GB (peak 17.37); GTT 25.47 GB card-wide; ctx 32768 (old); `--parallel 1`; thinking off |
| Loads             | 175 in 7 days; 15 this boot; 4 failed starts (all pre-17:33)                                                               |
| Tile probe (live) | still `GET /` every 30 s from papdashboard via caddy — the fix is in tree only                                             |
| CI                | run 46178578696: 5/5 non-green; nix-check = statix in tests/test-ai-meter.nix; vm-tests = private-input SSH fetch          |

---

## 10. Artifacts and files

**Changed by me (all committed by the daemon except the last rows):**

| File                                     | Change                                                                                                                                            |
| ---------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| `modules/nixos/services/integration.nix` | `vHost.probePaths` option + pass-through                                                                                                          |
| `modules/nixos/services/caddy.nix`       | `probePaths` on `extraVHosts`, `syntheticProbeBlock`, `renderVHost` wrapper                                                                       |
| `modules/nixos/services/llama-chat.nix`  | tile `checkUrl` + `probePaths`; `ctxSize` 65536; `thinkingDefault` + `extraArgs`; conditional execStart; abliteration policy + thinking narrative |
| `docs/services/llama-chat.md`            | policy softened; ctx/thinking override; dashboard-probe warning                                                                                   |
| `docs/todo/ai-stack.md`                  | bench-row retitle/UPDATE; two harvested follow-up rows                                                                                            |
| `flake/parts/checks/selftests.nix`       | foreign `lib.assertMsg` 3-arg bug fixed (deploy unblock)                                                                                          |

**Evidence artifacts from earlier in this session** (unchanged): `docs/status/tasks/2026-11-28_11-04_boot-0737ecd7-evidence-pull.md`, the three freeze-#66 reports, ledger #66, `~/.cache/crash-20261128/`.

**CI commands used:** `gh run view 46178578696 --repo LarsArtmann/SystemNix`, `gh run view --job <id> --log[-failed]`.

---

## 11. Harvest status (explicit, per the TODO rule)

- Harvested: two rows in `docs/todo/ai-stack.md` — the `[blocked:deploy]` deploy/verify row and the `[blocked:user]` MiMo trial row, both citing this report.
- Deliberately NOT harvested: the guard-watermark decision (owner-gated, §8.3), the CI credential steps (owner, plan v6 T02), and the P2/P3 hygiene items 27–50, most of which are duplicates of existing rows or ROADMAP fuel. They stay here as §f input for an explicit harvest pass.

---

_Written as a point-in-time snapshot; HEAD moves under the auto-commit daemon. Nothing in this report was deployed, stopped, masked, or committed by hand._
