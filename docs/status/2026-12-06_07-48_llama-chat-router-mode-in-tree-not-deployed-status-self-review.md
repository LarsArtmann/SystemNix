# llama-chat router mode — in tree, not deployed (status + self-review)

**Scope line.** VERIFIED HERE, in this session only: `nix-instantiate --parse`
on both edited `.nix` files; two full `evo-x2` toplevel evals in frozen
`git stash create` worktrees (snapshots `5aedb7217`, `87bc2755`); `nix-store -r`
builds of the generated preset INI, the generated start-contract script and
BOTH `llama-chat-proxy-conn` variants (NixOS `writeShellApplication` runs
shellcheck, so those three artifacts are lint-clean); four live scratch
`systemd-run --user` router runs on ports 18899/18903/18904 (plus one clean
bind-refusal against the live :8851) against real GGUFs on
this host; the start contract executed positive AND negative. Pinned
`git rev-parse --short HEAD` at report time: **`bbdace70d`** (the session's
edits are inside daemon commits `cf4718fb7`/`21aa55f09`/…, see §d.7).

NOT VERIFIED HERE, stated up front: nothing is deployed (CI on `master` is red —
5 of 5 runs, latest `47558330420`, and the deploy gate is unrelated to this
change); the 23.4 GB Qwen and the 7.7 GB Bonsai were NEVER cold-loaded through
the router (the box carried the already-deployed single-model backend, ~38 GB
`MemAvailable`, io PSI `avg10` 21-26 %); the bridge psi gate was built and
reasoned but never executed; no VM test and no `negative-test-lints` legs were
added; `--all-systems` (darwin) eval was not run; InboxClean `doctor`,
paperless-triage `logprobs` calls and ai-meter end-to-end traffic were not sent
through a router; and the effect of `switch-to-configuration` on a changed
`ExecStart` was not observed.

---

## a) FULLY DONE

1. **Router posture implemented in the module** — `router.enable` (default
   `true`), `router.{modelsMax,sleepIdleSeconds,cacheDir,models}`; the backend
   is now `llama-server --models-preset <ini> --models-max 1
   --sleep-idle-seconds 3600 …` (rendered `ExecStart` read back from eval:
   `/nix/store/cmga42jbn67l6vzh68d4vlkka3s9d1lf-llama-cpp-1.1.0/bin/llama-server
   --models-preset /nix/store/ifaarng76qwarvzkywzj05fv1q7472km-llama-chat-models.ini
   --models-max 1 --sleep-idle-seconds 3600 --host 127.0.0.1 --port 8851
   --threads 12 --gpu-layers all --load-mode none --parallel 1`).
   `modules/nixos/services/llama-chat.nix`.
2. **Preset INI generation** — one `[id]` section per model, ids = section
   names, `[*]` carries `load-on-startup = false`, `dedup-cache-models = true`,
   `jinja = true`. Built the real derivation and read it:
   `[bonsai-2.5-27b-q2_0] c = 32768 / min-p = 0 / model = …Q2_0.gguf` and
   `[qwen3.6-35b-a3b-aggressive] c = 65536 /
   chat-template-kwargs = {"enable_thinking":false} / model = …Q4_K_P.gguf`.
3. **Primary-model contract preserved** — the Qwen id is still
   `qwen3.6-35b-a3b-aggressive`, so InboxClean `LLM_MODEL`, paperless-triage,
   browser-history, ai-meter's `llama-chat` upstream and crush's
   `llama-chat/<alias>` model all keep working without edits.
4. **Bonsai configured** — `llama-chat.router.models."bonsai-2.5-27b-q2_0"`
   (`/data/models/llm/Ternary-Bonsai-2.5-27B-GGUF/Ternary-Bonsai-2.5-27B-Q2_0.gguf`,
   7,673,194,848 B), `ctxSize = 32768`, `preset = { min-p = 0; }` — flags taken
   from the model's own card (262K native ctx, `-ngl 99 -fa on -c 32768`,
   `--min-p 0`, thinks by default at `xhigh`). `platforms/nixos/system/configuration.nix`.
5. **Start contract replaces the `/health` retry** — asserts (i) `/health` 200,
   (ii) every preset id present in `/v1/models`, (iii) NOTHING loaded at start.
   Positive leg: `rc=0` against the real router. Negative leg: `rc=1` +
   `llama-chat: model 'bonsai-2.5-27b-q2_0' is missing from the router listing`
   against a partial preset.
6. **psi-wait-gate moved to the request path** — `bridgeGate`: a bridge whose
   models are all loaded dials straight through; otherwise it waits for io-PSI
   calm, retries with a 15 s backoff on gate exhaustion, and gives up only at
   the 1800 s bridge deadline (queue-never-refuse preserved). Router mode drops
   `ExecStartPre`; the single-model path keeps it.
7. **Cache containment** — `LLAMA_CACHE = /var/lib/llama-chat` +
   `StateDirectory=llama-chat`. With the default cache the router published
   **9** previously downloaded GGUFs as loadable models; with the private empty
   dir it publishes exactly the curated presets (measured both ways).
8. **Rollback path** — `router.enable = false` renders the old single-model
   `ExecStart` verbatim (with its `ExecStartPre` psi gate and `/health` retry),
   so the change is one option away from the 2025-11 posture.
9. **Eval-time assertions** — extra-model id colliding with `cfg.alias`
   (silent `//` loss), non-absolute extra paths, empty ids. Full toplevel eval
   green in frozen snapshots `5aedb7217` and `87bc2755` (the final code), which
   means every existing audit (port registry, systemd shape, memory watermark,
   deploy-restart, gatus coverage, lock audit) passed with the change in tree.
10. **Router facts measured, not assumed** (llama.cpp 1.1.0, build 12359,
    commit `b1b770d`): start 1.5 s, `/v1/models` listing immediate with every
    model `unloaded`, router RSS 211-220 MB with zero weights mapped; the first
    completion naming a model spawns a child that loads and answers (0.5B GPU:
    37.4 s end-to-end incl. generation); `/health`, `/props`, `/v1/models`,
    `/metrics` are EXEMPT from the child idle timer (4 listing probes across
    32 s left the model `sleeping`); reload from sleep 5.9 s; child argv in
    `/v1/models` proves CLI inheritance
    (`--n-gpu-layers 99 --load-mode none --parallel 1` arrive from the router).
11. **Docs/runbook** — `docs/services/llama-chat.md` header rewritten for the
    router posture (why, measured numbers, gate move, cache rule, "adding a
    model" recipe, the 2026-11-28 probe hazard now dead); `AGENTS.md` GPU
    paragraph carries the router facts; `docs/todo/ai-stack.md:46` records that
    the Agent-Router T1 trigger ("router-mode consolidation lands") is now
    satisfied; `docs/todo/services.md` gained
    `[blocked:deploy] llama-chat router mode: deploy + live verification`.
12. **Generated artifacts built, not just evaluated** — the INI, the contract
    script and the router/legacy bridge variants all realise from their `.drv`
    (shellcheck clean).

---

## b) PARTIALLY DONE

1. **The feature is inert.** Everything above is in tree only. The live host
   still runs the single-model unit (active since 04:41:32 today, holding
   :8851 with the 23.4 GB Qwen). Blocker: deploys are gated (CI red + the
   documented deploy gates). Effort to finish: **S** once a deploy window opens.
2. **Bonsai is configured, never loaded.** No iGPU cold-load number, no
   `MemAvailable`/PSI record, no evidence the ternary Q2_0 path works on
   gfx1150 at all. Effort: **M** (load + one completion + memory/PSI read).
3. **The bridge psi gate never ran.** Built + shellchecked, logic proven by
   reading only; neither the "skip when all loaded" nor the "wait then give up
   at 1800 s" branch was executed. Effort: **S**.
4. **Model-id single-sourcing not done.** Ids now live in the module (preset
   section names) AND in `crushrc`, InboxClean env, ai-meter upstream config and
   the runbook. Adding a model still means editing consumers by hand if the new
   model should be selectable. Effort: **M**.
5. **No VM test, no negative-test legs.** The repo's doctrine is "every
   eval-time audit gets a `scripts/negative-test-lints.sh` leg". Three new
   assertions have none. Effort: **M**.
6. **`/props` semantics changed silently.** In router mode a bare
   `GET /props` returns 400 (`model name is missing`) — true upstream behaviour
   (server README), unmentioned in our runbook and untested against consumers.
   Effort: **S**.
7. **LRU/eviction behaviour unproven.** `modelsMax = 1` means a Bonsai request
   evicts a warm Qwen. The eviction path was never observed; neither was the
   "a model serving requests is never unloaded" guarantee. Effort: **S-M**.
8. **`sleepIdleSeconds = 3600` was my choice**, picked to equal `keepAlive` so
   residency did not change by accident. Its interaction with the 60-min idle
   stop (both roughly coincide) is untested and probably means the sleep timer
   rarely fires on this host. Effort: **S** (decision, then proof).
9. **Docs cross-check incomplete.** `docs/services/llama-rag.md`,
   `docs/agents/monitoring.md` and `docs/agents/systemd.md` still describe
   llama-chat only in the single-model terms. Effort: **S**.
10. **Commit hygiene lost to the daemon.** My change set is spread across
    heuristic `chore: auto-commit N changed file(s)` commits that ALSO carry
    other sessions' files; there is no commit message explaining router mode.
    Effort: **S** (an amend-forward is no longer safe — see §d.7).

---

## c) NOT STARTED

1. Deploy + live verification (the harvested `[blocked:deploy]` row).
2. Router TTFT/throughput regression bench vs the single-model unit (the extra
   hop + child spawn cost at steady state; today's numbers are 0.5B-only).
3. `--models-memory-margin` adoption: device-memory-aware LRU instead of a
   model COUNT. Unverified on GTT (docs say host memory is assumed unlimited and
   the router never touches the GPU itself).
4. Per-model load-failure watchdog (see §d.4 — the fail-fast loss this design
   accepted).
5. A `services.llama-chat.router.models.<id>.preset` validation layer (unknown
   keys currently reach llama-server and fail at load, not eval).
6. Exposing the catalogue deliberately: a documented model list in
   `llama.home.lan`'s UI/landing, or a README table of ids.
7. crush-config work: add `llama-chat/bonsai-2.5-27b-q2_0` as a selectable
   model (and decide `--discover-models` stays false).
8. Gatus/SigNoz signal for "a configured model failed to load" (today only the
   requesting client sees the 500).
9. Removing the legacy single-model branch after a soak period (or keeping it
   as the documented rollback and paying the maintenance cost).
10. `--models-preset` file mtime/reload behaviour: the router re-reads presets on
    change; a Nix-store path only changes on deploy, which is what we want, but
    the "new preset file → does the unit restart?" question is untested (see §d.6).

---

## d) TOTALLY FUCKED UP

1. **The design accepts a fail-fast regression and I did not mitigate it.**
   Before: a broken/missing GGUF failed the unit at start (start contract on a
   single `/health` + model load). Now: the router starts weightless, the
   contract only checks the LISTING, and a corrupt file or an unsupported arch
   surfaces as a 500 on somebody's first real request — possibly days later.
   Severity: user-visible, silent until used. Root cause: deliberate choice for
   the multi-model case. Mitigation today: only
   `ConditionPathExists = cfg.modelPath` (primary). Fix queued in §c.4.
2. **An open catalogue on a LAN-bypassed vHost.** `llama.home.lan` is a Layer-2
   `protected` vHost with LAN bypass and Caddy proxies to the socket, so any LAN
   client can now ask for ANY listed model. With `modelsMax = 1` that can evict
   the warm Qwen mid-conversation (a client's next turn pays a 2.5 min cold
   load), and a 7.7 GB load can be triggered by anyone at io PSI just under the
   gate's 30 %. Severity: availability, not confidentiality. Upstream even warns:
   "router mode enabled - do not expose to untrusted environments".
3. **Split brain on model ids.** The authoritative list is the module's preset;
   consumers hardcode ids (`crushrc` model add, InboxClean `LLM_MODEL`,
   ai-meter upstreams, the runbook table). Nothing fails when they drift —
   llama-server happily 404s the unknown model. This is exactly the class this
   repo gates elsewhere with a manifest.
4. **I cannot prove the two headline numbers for the models that matter.** The
   docs now carry "the first completion naming a model loads it (0.5B GPU cold
   load 37 s end-to-end)" — true and labelled, but no 23.4 GB / 7.7 GB number
   exists. A reader can mistake it for Qwen guidance. Not a lie, but a gap I
   should have closed before writing the runbook text.
5. **Not one line of this is deployed, while master's CI is red
   (5/5, latest `47558330420`).** The repo's whole prevention story assumes a
   green deploy path; the feature can sit in tree indefinitely.
6. **`switch-to-configuration` restart risk, unverified.** The unit's
   `ExecStart` changed (different preset path), so a switch SHOULD restart the
   backend — but if it only reloaded or left it running, the live process would
   keep the OLD catalogue until the idle TTL stops it. I never got to observe
   this, and the deploy row depends on it.
7. **My work rode heuristic daemon commits and mixed with other sessions.**
   `cf4718fb7` "auto-commit 6 changed file(s)" contains my module + docs +
   AGENTS edit AND two foreign files (`TODO_LIST.md`, another session's status
   report). Amend-forward is no longer safe (foreign pathspecs), so router mode
   has no explanatory commit message anywhere. Root cause: I edited for ~1.5 h
   without committing; the repo's own rule says to commit semantically before
   the daemon races.
8. **A live-service collision I caused, mildly.** My scratch unit tried to bind
   `:8851` while the real backend was running; it failed cleanly, but for a
   moment the "one model listed" output looked like a router bug. Root cause:
   reusing a production port for a probe. Lesson: scratch units get scratch
   ports, always.

**What I forgot (direct answers):**

- To build the bridge script before claiming it works — closed late (§a.12).
- To ask whether an extra model should be allowed at all on the LAN-bypassed
  vHost (now §g.Q3).
- To check the consumers whose request shape assumes a single model
  (`/props`, any client that omits `model`). `paperless-triage` sends a model;
  I never confirmed InboxClean's doctor or its chat client do.
- To write the VM test for the two-model catalogue (the first thing a reviewer
  will ask for).
- To record the T1 change in `docs/decisions/` or a status report **before**
  being asked — the todo note alone is thin.
- To clean `~/.cache/llama-router-probe/` (probe scripts, preset files, logs) —
  harmless, but it is litter from a finished experiment.

**What I could have done better:**

- Committed a semantic commit immediately after the module change, instead of
  letting three daemon commits absorb it.
- Measured ONE real big-model load (Bonsai Q2_0, 7.7 GB, ~10 GB with KV) on a
  calm box instead of stopping at 0.5B. `MemAvailable` was 38 GB; the risk was
  real but so was the value.
- Built a 2-row VM test (`virtualisation` + two tiny GGUFs) rather than relying
  on a live scratch unit; the scratch unit proves the binary, not the unit.
- Checked `git worktree` freezing FIRST: two full evals burned ~4 min on the
  shared tree's `rc=102` churn before I switched to snapshots.

---

## e) WHAT WE SHOULD IMPROVE

1. **Make the catalogue checkable, not just documented.** Emit the preset ids +
   paths into the integration manifest (or a textfile collector) so
   `post-deploy-check.sh` can assert "every configured model is listed" and a
   future consumer never hardcodes an id. Turns §d.3 into a gate.
2. **Turn "model loads on first use" into an observed fact.** A oneshot timer
   (e.g. every 6 h, only when io PSI is calm) does a 1-token completion per
   configured model, records result + wall time to a textfile collector, and
   exposes "model X last loaded successfully at T" — closes §d.1 and gives the
   big-model numbers the runbook is missing.
3. **Prefer a memory-aware ceiling over a count.** Once measured, replace
   `modelsMax = 1` with `--models-memory-margin` so the router unloads LRU
   models by device memory instead of by arithmetic on model count (matters on
   GTT where the cgroup is blind).
4. **Gate the catalogue behind intent.** Either add an `--api-key` to the router
   and use it in Caddy/consumers, or drop the LAN-bypass on `llama.home.lan` for
   model-management endpoints. A menu of loadable models is a different posture
   from one fixed model.
5. **Extend `scripts/negative-test-lints.sh`** with `eval_case` legs for the
   three new assertions — the repo rule exists because an untested audit has
   already gone deaf once (the 2026-11-27 `grep -q` pipefail class).
6. **VM-test the second model.** A qemu test with two 44 MB GGUFs asserting
   (a) both ids listed unloaded, (b) a completion loads only the named one,
   (c) `sleepIdleSeconds` leaves it asleep across `/v1/models` probes. Cheap and
   permanent.
7. **Document the request-shape change** (`model` is mandatory on POST,
   `?model=` on GET `/props`) in `docs/services/llama-chat.md` and in every
   consumer's runbook bullet that mentions llama-chat.
8. **Probe literal-ports hygiene for scratch units.** Any throwaway router gets
   `18xxx`; the production backend port is never used for tests (this session
   tripped over it once).
9. **Fold the "adding a model" recipe into one place.** Right now the module
   option docs, the runbook bullet and the todo row each describe it; keep the
   runbook as the single narrative and make the others pointers.
10. **Report the idle cost honestly.** The router adds a 220 MB resident process
    whenever the socket is armed. That is the price of instant `/v1/models` and
    a weightless catalogue; today the docs mention it only as a measurement.

---

## f) Up to 50 things we should get done next

Ranked ~by impact/effort. Category in brackets.

1. Deploy the router change in a calm window and verify it live (Critical, S) [Feature]
2. Verify the deploy restarts the backend with the new preset (exec changed) (Critical, S) [Bug/gate]
3. Cold-load Bonsai Q2_0 through the router; record wall time, `MemAvailable`, PSI (High, M) [Verification]
4. Cold-load Qwen through the router (2.5 min baseline) and re-check `/v1/models` after (High, M) [Verification]
5. Prove `modelsMax = 1` evicts LRU in both directions (High, S) [Verification]
6. Run one real InboxClean chat turn + one paperless-triage verdict through the router (High, S) [Verification]
7. Run one ai-meter-metred crush turn on `llama-chat/qwen3.6-35b-a3b-aggressive` (High, S) [Verification]
8. Execute both bridge-gate branches live (all-loaded skip; calm-wait) (High, S) [Verification]
9. Add a `llama-chat-model-health` oneshot timer + textfile collector (High, M) [Feature]
10. Publish preset ids/paths to the integration manifest; assert in post-deploy §-check (High, M) [Gate]
11. Add `negative-test-lints` legs for the three new assertions (High, M) [Quality]
12. Add a qemu VM test with two tiny GGUFs (listing + on-demand load + sleep) (High, M) [Test]
13. Decide `sleepIdleSeconds` policy; document reload cost per model (Medium, S) [Decision]
14. Evaluate `--models-memory-margin` on GTT and adopt if it behaves (Medium, M) [Feature]
15. Add `--api-key` (or vHost tightening) for the model catalogue (Medium, M) [Security]
16. Document `model` mandatory / `?model=` on `/props` for router mode (Medium, S) [Docs]
17. Add Bonsai to crush's selectable models in crush-config (`model add`) (Medium, S) [Config]
18. Cross-update `docs/services/llama-rag.md`, `docs/agents/monitoring.md`, `docs/agents/systemd.md` (Medium, S) [Docs]
19. Record router mode in `docs/decisions/` or a short ADR (Medium, S) [Docs]
20. Add a gatus/SigNoz signal for "configured model failed to load" (Medium, M) [Monitoring]
21. Bench router overhead vs single-model at steady state (TTFT p50/p95) (Medium, M) [Perf]
22. Validate `preset` keys at eval (reject unknown long-option names) (Medium, M) [Quality]
23. Add a `services.llama-chat.router.models.<id>.alias` convenience or document that the attr name IS the id (Low, S) [Docs]
24. Make the runbook's model table authoritative (id, path, ctx, notes) (Medium, S) [Docs]
25. Add "catalogue" to the `llama.home.lan` landing/UI expectations (Low, S) [Docs]
26. Decide whether the legacy single-model branch is removed after the soak (Medium, S) [Decision]
27. Assert in eval that every `router.models.*.path` exists at build time (impure check → post-deploy instead) (Low, M) [Gate]
28. Clean `~/.cache/llama-router-probe/` artifacts (Low, S) [Cleanup]
29. Add a semantic commit message for the router change set (amend-forward blocked; use a follow-up commit note or CHANGELOG-free commit body on the next touch) (Medium, S) [Process]
30. Capture this session's measured numbers into `docs/services/llama-chat.md` "Measured" tables (router row) (Medium, S) [Docs]
31. Verify `/v1/models` JSON shape unchanged for consumers that read `data[]` vs `models[]` (Low, S) [Verification]
32. Check InboxClean `doctor` against a router-mode backend (Low, S) [Verification]
33. Test what happens when a child is killed mid-generation (router behaviour + client error) (Medium, M) [Robustness]
34. Test `TimeoutStopSec=2min` against a mid-load stop (idle TTL edge) (Medium, S) [Robustness]
35. Test a preset with a corrupt GGUF: contract passes, request fails — then decide the watchdog shape (Medium, M) [Robustness]
36. Test a preset pointing at an unreadable path (permissions) (Low, S) [Robustness]
37. Confirm router child cgroup placement (MemoryMax/OOMScoreAdjust apply) (Low, S) [Verification]
38. Confirm children die with the router (no orphan llama-server) (Medium, S) [Robustness]
39. Measure resident RSS of the router + one sleeping child (Low, S) [Perf]
40. Consider `stop-timeout` preset key for faster forced stop (Low, S) [Feature]
41. Document the 9-model cache-publishing trap in `docs/agents/storage.md` or runbook (Low, S) [Docs]
42. Add a "models catalogue" section to the service's Gatus absence-check rationale (Low, S) [Monitoring]
43. Record the `/health` exemption in a comment near `ExecStartPost` (Low, S) [Docs]
44. Re-check the deploy-restart audit's view of the new unit shape (oneshot/restartTriggers unchanged but assert) (Low, S) [Gate]
45. Re-run `nix flake check --no-build --all-systems` when the tree is quiet (Medium, M) [Quality]
46. Add the router measurement method (scratch unit recipe) to the runbook so the next session reproduces it (Low, S) [Docs]
47. Decide the Bonsai thinking policy (it thinks at xhigh by default; consumers' budgets) (Medium, S) [Decision]
48. Consider a per-model `--jinja`/template override table in docs (Low, S) [Docs]
49. Sweep `grep -rn "llama-chat" modules/ platforms/ scripts/` for single-model assumptions (Medium, S) [Quality]
50. Re-open the Agent-Router adoption question now that T1 landed (Low, M) [Decision]

Harvest note: 1 row was minted in `docs/todo/services.md`
(`[blocked:deploy] llama-chat router mode: deploy + live verification`) — items
1-8 are its OWED list, so they are deliberately NOT duplicated. Items 9-14 are
the next `docs-health` HARVEST candidates (`docs/todo/ai-stack.md` /
`docs/todo/services.md`); the rest are ROADMAP fuel unless a deploy window
promotes them.

**HARVESTED 2026-12-06 (same day, follow-up session):** item 11 → three
`negative-test-lints.sh` legs, group `llamachat`, proven 4/4 (three fail legs +
comment control). Item 10 → `scripts/lib/llama-chat-catalogue.sh` + a call in
`scripts/post-deploy-check.sh` (reads the preset path from the unit's own
ExecStart, so the ids cannot drift) with nine fixture legs in
`scripts/test-llama-chat-catalogue.sh` and `checks.llama-chat-catalogue-selftest`.
Item 12 → one `[ready]` row in `docs/todo/ai-stack.md`. Item 9 (+20) → folded
into the existing `llama-chat-side leak/health collector` row as an UPDATE, since
router mode widened that row to model health. Item 16 → runbook bullet "Calling
a router-mode backend". Item 18 → `docs/agents/monitoring.md` (MainPID is the
weightless router; the model is its child) and `docs/agents/systemd.md` (gate and
condition placement for router units). Item 28 → `~/.cache/llama-router-probe/`
trashed. Still open: 1-8 (blocked on the deploy), 13-15, 17, 19-27, 29-50.

---

## g) Questions I cannot answer myself

**Q1 — Which model is the default brain now?** With a catalogue, "the" model is
a choice: keep `qwen3.6-35b-a3b-aggressive` as InboxClean's default (fast MoE,
tool calls, thinking off), or promote Bonsai for reasoning-heavy turns (slower,
8 GB, thinks at xhigh)? This changes `modelPath`/`alias`, what crush defaults
to, and what the soak budget should target. I cannot infer it from the code.

**Q2 — How long may a loaded model stay resident?** `sleepIdleSeconds` is 3600
today (chosen to match `keepAlive`, i.e. no behaviour change). A shorter window
(e.g. 900 s) frees 23.4 GB after 15 min but makes the next turn pay a ~2.5 min
cold load. Only you can price that trade for your own chat rhythm.

**Q3 — Should the LAN-facing catalogue be closed?** `llama.home.lan` has LAN
bypass, and any LAN client can now request any listed model (evicting the warm
one, triggering an 8 GB load at up to 29 % io PSI). Options: add an API key to
the router, drop the LAN bypass for model endpoints, or accept it because the
household is trusted. That is a doctrine call, not a code fact.

---

*Written 2026-12-06 07:48 CET. Report describes HEAD `bbdace70d`; nothing in
this report was deployed.*
