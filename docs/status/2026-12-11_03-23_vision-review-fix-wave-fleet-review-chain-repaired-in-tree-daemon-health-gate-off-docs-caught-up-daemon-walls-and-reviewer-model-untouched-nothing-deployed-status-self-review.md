# Vision review fix wave: fleet-review chain repaired in tree, daemon health gate off, docs caught up; the daemon's own walls and the reviewer model are untouched; nothing deployed

_Point-in-time snapshot. When superseded, annotate, do not rewrite._

- **Reported:** 2026-12-11 03:23 CET (`date`)
- **Pinned:** SystemNix `baec389b4` · vision-review-agent `f7175c0`
- **Order executed:** "Now go spawn an agent that fixes all this. Z.AI GLM-5.3-flash!" after the 00:42 report (`docs/status/2026-12-11_00-42_visionreviewd-reviews-nothing-dynamicuser-cannot-traverse-home-fleet-review-aborts-caption-model-pinned-by-health-probe-nsfwcaption-dated-better-models-on-disk-untested-status-self-review.md`, called "the first report" below).
- **Self-review:** section 10, as ordered.

## Scope line

**Verified here** (commands run in this session as unprivileged user `lars`, no sudo):

- Every subagent diff read by me from the auto-commit daemon's commits: vision-review-agent `c193958`, `c14cf64`, `0c55d7c`, `5556057`, `f7175c0`; SystemNix `0d0ab2930` to `3c0756e64` (list in section 3).
- Targeted eval of the evo-x2 configuration, rc 0, 1 min 50 s, started at io PSI some avg10 78.65:
  - `/etc/visionreviewd/config.json` renders `healthGate: {enabled: false}` and `baseUrl` `http://127.0.0.1:8128/v1`.
  - The home-manager `fleet-review` unit carries `VISION_STACK_MANAGED=1` and `VISIONREVIEWD_BIN=/nix/store/vlgsz6wnvds5vqzb9fzj4mpj5cd1vq9r-visionreviewd-33c1f7ff…/bin/visionreviewd`.
- `nix fmt --fail-on-change` on my two Nix files: `configuration.nix` already canonical, `home.nix` reformatted by one line (the formatter's `++` placement).
- `nix-instantiate --parse` after every Nix edit; `shellcheck` on both changed scripts (only the pre-existing SC2086 in `review-fleet.sh` line 28).
- Live: `vision-stack-up.sh --port 8128 --no-spawn --wait 10` answers healthy in 1 s, rc 0, and starts nothing.
- `~/.config/visionreviewd/websites.json` diffed against its backup: two fields changed.
- TODO gate `scripts/check-todo-system.sh`: exit 0 with 5 WARN lines before the doc edits, after the doc agent's edits, and after my row edits.
- Subagent claims re-run by me where cheap: the four `rg` hits of the docs agents, the no-spawn healthy path.

**NOT verified here:**

- The full evo-x2 toplevel eval. It is in flight behind an io PSI watcher (`~/.cache/vision-fix/eval-when-calm-v3.sh`); io PSI some avg60 was 48 to 68 at 03:21 to 03:23.
- The derivation of the `fleet-review` wrapper: my eval expression for `runtimeInputs` was wrong and returned an empty list, so the four added inputs are proven by source text only.
- The `--no-spawn` dead-port path (exit 1, no server started) is the subagent's result; I did not re-run it.
- Nothing is deployed. Every statement below about behaviour is "in tree".
- Whether the vision-review-agent flake's own lint (shfmt and friends) accepts the two scripts: shellcheck only.

## 1. a) FULLY DONE (in tree)

| #  | What                                                                                                                                         | Where                                                                                                            | Evidence                                                                                   |
| -- | -------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| 1  | Monthly cycle takes the daemon binary from `VISIONREVIEWD_BIN`; the source-mtime freshness check runs only for a checkout binary             | `scripts/review-fleet.sh`                                                                                        | `c193958`, read by me                                                                      |
| 2  | Canary and stack-up port derived from the config's `baseUrl` (fallback 8390); `jq` looked up on PATH with the NixOS path as fallback         | `scripts/review-fleet.sh`                                                                                        | `c193958`, `c14cf64`, `5556057`                                                            |
| 3  | Endpoint wait moved before the canary; `--no-spawn` passed when `VISION_STACK_MANAGED=1`                                                     | `scripts/review-fleet.sh`                                                                                        | `5556057`, read by me                                                                      |
| 4  | `--no-spawn` mode: polls `/health`, exits 1 after `--wait`, never starts a server; the spawn path is unchanged                               | `scripts/vision-stack-up.sh`                                                                                     | `0c55d7c`, diff shows additions only; live healthy path re-run by me                       |
| 5  | Monthly config points at the socket-activated server: `baseUrl` `:8128`, model id `nsfwcaption-qwen3-vl-8b-v3`                               | `~/.config/visionreviewd/websites.json`                                                                          | diff against backup, two fields                                                            |
| 6  | The user timer passes the Nix-built daemon binary, `VISION_STACK_MANAGED=1`, and lists `findutils gnugrep gawk jq python3` as runtime inputs | `platforms/nixos/users/home.nix`                                                                                 | `0d0ab2930`, `f5edaf31f`, `3c0756e64`; eval rc 0                                           |
| 7  | Daemon health gate off for this host                                                                                                         | `platforms/nixos/system/configuration.nix`                                                                       | `b46fb8bc1`, `d9fdc1f42`; eval renders `enabled: false`                                    |
| 8  | Four stale comments corrected (CPU to iGPU, the false "reads them through its sandbox" line)                                                 | `configuration.nix`                                                                                              | `b46fb8bc1`, `d9fdc1f42`                                                                   |
| 9  | The module comment that claimed `/home` stays readable                                                                                       | `nixos/visionreviewd.nix` (upstream repo)                                                                        | `c630af1`, parse OK                                                                        |
| 10 | README, FEATURES and the llama-vlm runbook no longer say CPU or "deploy pending"                                                             | `README.md:124`, `FEATURES.md:127`, `docs/services/llama-rag.md:39`                                              | `958d1e3f3`, `9b6f4f73b`, `b35621de3`; `rg` hits re-run by me                              |
| 11 | `docs/services/visionreviewd.md` gained a Traps section (no views, unreadable reviews, probe keeps the model)                                | same                                                                                                             | `1115d549c` plus my uncommitted addition (gate switched off in tree)                       |
| 12 | Three library rows carry the new facts; one library-only `[blocked:deploy]` row holds the post-deploy verification                           | `docs/todo/services.md:759`, `docs/todo/stability.md:61`, `docs/todo/ai-stack.md` (row 139 and the new last row) | `d7e245cdc`, `910f756d3`, `203f4ff01`, my later additions uncommitted; gate exit 0, 5 WARN |
| 13 | Upstream activation doc corrected in four places (iGPU, gate off, globs are not reachable, reviews unreadable)                               | `docs/visionreviewd-systemnix.md` (upstream repo)                                                                | `f7175c0`, read by me                                                                      |

## 2. b) PARTIALLY DONE

1. **Proof of the Nix changes.** Targeted eval green; full toplevel eval in flight; wrapper derivation unproven. Blocker: io PSI on the host (83% some avg10 at 03:23). Effort: S once calm.
2. **Monthly cycle.** Repaired at script and unit level. Not live: the unit changes need a home-manager activation, the script changes are already on disk. Never executed end to end: a real run captures 17 sites and reviews about 128 views with the current model, about two hours of iGPU. Effort: S to start, then reading the log.
3. **Waste of the pinned model.** The gate is off in tree, so after the switch the backend should idle out two hours after its last request. Not live. Effort: the deploy, then one check (`systemctl is-active llama-vlm-cap.service` answers `inactive`).
4. **Docs.** Two runbooks, README, FEATURES, three rows, one new row, the upstream activation doc. Not done: the TODO_LIST queue has no row for this wave, and `docs/status/README.md` has no addendum for either report. Reason: the owner ordered report-then-wait before the fix order, and the intake limit applies.

## 3. c) NOT STARTED

1. **The daemon's read and write walls** (first report F3 to F5). It still reviews nothing. Needs the owner's choice: a `BindReadOnlyPaths` mount in the system unit, a user unit beside the other fleet timers, or retiring the daemon. No code written.
2. **The reviewer model.** Still the NSFW caption fine-tune. The comparison against Qwen3.6-35B-A3B (with projector) and Gemma-4-E4B has not run: 22 to 31 GB free, 45 GB swapped.
3. **Section captures, typed issues, the fleet section leaderboard, the propagation rule** (first report, section 8, items 12 to 34).
4. **Upstream health gate order** (scan first, probe only with work). The host config avoids it for this host; the upstream default is unchanged.
5. **Stale rows in the vision-review-agent TODO** (three named in the first report). That file was being edited by another session.
6. **Queue harvest and README addendum** (see 2.4).
7. **Addendum on the first report.** Appended with this report: a pointer to this file.

## 4. d) TOTALLY FUCKED UP

1. **The main defect is still there.** The systemd daemon remains blind and its reviews would be unreadable. What this wave fixed around it (gate, monthly cycle, docs) does not produce one review from the daemon.
2. **The daemon auto-commits every edit within minutes, proofs came an hour later.** My first Nix edit sat in master unproven for about 90 minutes while other sessions evaluated the tree. Parse-checked only during that time. Nothing broke that I know of; I did not check whether any other session's eval failed in that window.
3. **Wrong eval path in my first proof.** `config.systemd.user.services.fleet-review` does not exist; home-manager units live under `config.home-manager.users.<user>`. The proof run exited 1 at that step and the toplevel eval never started in that window. Cost: one window, about 35 minutes.
4. **Two script defects I should have seen before the first dispatch.** `vision-stack-up.sh` starts its own server when `/health` is not immediately 200, and the canary ran before any warm-up. Found by reading the script after the agent's first report; fixed in a second round.
5. **A host-specific path I prescribed.** I told the agent to call `/run/current-system/sw/bin/jq` inside an upstream script. Replaced by a PATH lookup in the second round.
6. **My first watcher threshold was mine, not the host's.** 15% io PSI never happened in 30 minutes; the host's own old refusal line was 80%. Killed and relaunched at 30%.
7. **I evaluated in a storm.** The targeted eval started at some avg10 78.65. Two evals and one formatter run by me, about four minutes in total, in a window where other work was already stalled.
8. **Host state at report time, not attributed by me:** io PSI some avg10 83.21, avg300 65.26; `MemAvailable` 31.8 GB; the caption backend PID 3663128 and the daemon PID 3581621 are still the processes of 2026-12-07 and 2026-12-03.
9. **Uncommitted at report time, mine:** `docs/services/visionreviewd.md`, `docs/todo/ai-stack.md`, `docs/todo/services.md`, `docs/todo/stability.md` (the daemon commits them). The tree also holds 13 dirty files from other sessions, among them `flake.nix`, `flake.lock`, `lib/flake-input-pin-audit.nix`, `AGENTS.md`. Not touched by me.

## 5. e) WHAT WE SHOULD IMPROVE

1. **Read the whole chain before the first dispatch.** One `sed` of `vision-stack-up.sh` before dispatch would have saved the second agent round.
2. **Prove before the daemon can commit.** For Nix edits in this tree: edit, parse, scoped `nix fmt`, targeted eval within one minute, or work in a detached worktree and port once proven.
3. **Learn the home-manager eval path once.** `nixosConfigurations.<host>.config.home-manager.users.<user>.systemd.user.services.<unit>` is the only place a user unit can be proven from the system config. Worth one line in `docs/agents/nix-flakes.md`.
4. **Formatter right after the edit.** It took 292 ms once evaluated; leaving it late produced a formatter-only commit (`3c0756e64`).
5. **One fleet manifest.** The monthly cycle now has three places for the model endpoint: the system config, `websites.json`, and the llama-vlm unit. Still open.
6. **A stamp for the monthly cycle.** `review-fleet.sh` writes only to a log. A `fleet-review-last-success` stamp with a check would have shown three aborted months on a dashboard.
7. **Keep the first report's design list** (typed issues, section captures, decision model for A/B, one fleet manifest, propagation by guard rule plus sweep): all still open, none changed by this wave.

## 6. f) Things to get done next (ranked)

Impact: Critical / High / Medium / Low. Effort: S (under 30 min), M (30 min to 2 h), L (over 2 h). State: in tree = landed, not deployed.

| #  | Task                                                                                                                                        | Repo                           | Impact   | Effort | Category      | State             |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------ | -------- | ------ | ------------- | ----------------- |
| 1  | Decide the daemon's access model (question 1) and implement it with a one-project pilot pass                                                | SystemNix, vision-review-agent | Critical | M      | Bug           | not started       |
| 2  | Full evo-x2 toplevel eval of this wave (watcher in flight), then deploy or hand over                                                        | SystemNix                      | Critical | S      | Quality       | in flight         |
| 3  | After the deploy: confirm the caption backend idle-stops (`inactive` within 2 h)                                                            | SystemNix                      | High     | S      | Bug           | in tree           |
| 4  | After the deploy: start `fleet-review.service` once by hand, read `~/.local/state/site-monitor/fleet-review.log`                            | SystemNix                      | High     | S      | Bug           | in tree           |
| 5  | Prove the wrapper derivation's runtime inputs (`nix build` of the unit or a derivation inspect)                                             | SystemNix                      | Medium   | S      | Quality       | open              |
| 6  | Run the reviewer comparison on three sections (current, Qwen3.6-35B-A3B with projector, Gemma-4-E4B) in a calm window with about 40 GB free | SystemNix                      | High     | M      | Decision      | blocked on memory |
| 7  | Swap the reviewer to the winner; keep `cap` only if the NSFW-caption role is wanted (question 2)                                            | SystemNix                      | High     | M      | Feature       | not started       |
| 8  | Harvest: one queue row for item 1 once the owner answers; no `[ready]` row before that                                                      | SystemNix                      | Medium   | S      | Documentation | not started       |
| 9  | Addendum for both reports in `docs/status/README.md`                                                                                        | SystemNix                      | Low      | S      | Documentation | not started       |
| 10 | One line on the home-manager eval path in `docs/agents/nix-flakes.md`                                                                       | SystemNix                      | Medium   | S      | Documentation | not started       |
| 11 | Capture per section from the DOM, section name in the file name                                                                             | vision-review-agent            | High     | M      | Feature       | not started       |
| 12 | Re-capture the fleet (shots are from 2026-09-19 and 20)                                                                                     | vision-review-agent            | High     | M      | Feature       | not started       |
| 13 | Typed review output and a JSON sidecar per view (ROADMAP question 6)                                                                        | vision-review-agent            | High     | M      | Feature       | not started       |
| 14 | Fixed issue-tag list; score per section, never per full page                                                                                | vision-review-agent            | High     | S      | Design        | not started       |
| 15 | Freshness stamp for the review pipeline plus a check                                                                                        | SystemNix                      | High     | S      | Feature       | not started       |
| 16 | Capture-quality gate (blank regions, scroll-reveal sections)                                                                                | vision-review-agent            | Medium   | M      | Feature       | not started       |
| 17 | Capture one site after its deploy (hook in `family-redeploy.sh`)                                                                            | vision-review-agent            | Medium   | M      | Feature       | not started       |
| 18 | Hand the reviewer the axe facts of the same page as text                                                                                    | vision-review-agent            | Medium   | M      | Feature       | not started       |
| 19 | One fleet manifest for five site lists and two configs                                                                                      | vision-review-agent, SystemNix | High     | M      | Quality       | not started       |
| 20 | Fleet section leaderboard (site x section x score x tags)                                                                                   | vision-review-agent            | High     | M      | Feature       | not started       |
| 21 | Improvement trigger: section score jump between two captures                                                                                | vision-review-agent            | High     | M      | Feature       | not started       |
| 22 | Routing rule written down: shared sections become guard rule plus sweep, the hero stays local                                               | vision-review-agent            | High     | S      | Design        | not started       |
| 23 | Each confirmed shared-section fix becomes a `family-a11y-guard.sh` rule; `--check` in one pilot repo's CI                                   | vision-review-agent            | High     | M      | Quality       | not started       |
| 24 | Token completeness: 9 of 14 repos lack `--color-on-accent`                                                                                  | 14 site repos                  | High     | S      | Bug           | not started       |
| 25 | Shared improvements land in `website-template`                                                                                              | website-template               | Medium   | S      | Feature       | not started       |
| 26 | Decision model (Sing VL S1 4B or Jev) for A/B verdicts                                                                                      | vision-review-agent            | Medium   | M      | Feature       | not started       |
| 27 | Align the daemon interval with the capture cadence                                                                                          | SystemNix                      | Medium   | S      | Quality       | not started       |
| 28 | Retention policy for the blob store and journal                                                                                             | vision-review-agent            | Medium   | M      | Quality       | not started       |
| 29 | `visionreviewd doctor` as `ExecStartPre`                                                                                                    | SystemNix                      | Medium   | S      | Quality       | not started       |
| 30 | Upstream: scan first, probe only with work (other hosts)                                                                                    | vision-review-agent            | Medium   | M      | Bug           | not started       |
| 31 | Tick the three stale vision-review-agent TODO rows                                                                                          | vision-review-agent            | Low      | S      | Documentation | not started       |
| 32 | Run the vision-review-agent flake lint on the two changed scripts                                                                           | vision-review-agent            | Low      | S      | Quality       | not started       |
| 33 | Measure the resident footprint of the caption backend                                                                                       | SystemNix                      | Low      | S      | Documentation | not started       |
| 34 | Explain the 19-minute model load of 2026-12-07                                                                                              | SystemNix                      | Low      | M      | Bug           | not started       |
| 35 | Keep or retire `llama-vlm-e4b` together with item 7                                                                                         | SystemNix                      | Medium   | S      | Decision      | not started       |
| 36 | Case-duplicate HF cache directories for one model                                                                                           | local disk                     | Low      | S      | Cleanup       | not started       |
| 37 | Host IO at report time (some avg10 83): attribute                                                                                           | SystemNix                      | High     | M      | Bug           | not started       |

## 7. g) Questions only the owner can answer

1. **How should the daemon get at its inputs and outputs?** I tried to settle it by reading the upstream module: with `DynamicUser` the state sits behind `/var/lib/private` by design, so no one-line fix exists for the output side. Three ways: (a) a `BindReadOnlyPaths` mount for the screenshots, reviews stay unreadable to agents; (b) a user unit beside `site-monitor` and `fleet-review`, which removes both walls (my recommendation); (c) retire the daemon and keep only the monthly cycle. Which one?
2. **May the reviewer be a stock instruct model?** Every Gemma-4 and Qwen3.6 build on disk is an uncensored tune. May I download a stock instruct VLM with projector (10 to 25 GB), and is the NSFW-caption role of `llama-vlm-cap` still wanted?
3. **Who deploys this wave?** It is live only after a home-manager activation and a system switch. Do I fire `scripts/deploy-when-quiescent.sh --fire` when io PSI eases, or do you deploy? The tree also holds other sessions' undeployed work, and you ordered report-then-wait on one of those waves today.

## 8. Side effects of this wave

- **Bridge connections to `127.0.0.1:8128`** by the agent and me (one 1-token canary completion, three `/health` requests). Each resets the backend's 2 h keep-alive; the backend was already resident through the daemon's probes.
- **Nix load from me:** two targeted evals (one failed on my expression, one green, about 2 minutes each) and one formatter run, under io PSI up to 78.65 some avg10.
- **Scratch under `~/.cache/vision-fix/`:** agent logs and progress files, gate outputs, the config backup `fleet-review-scripts/websites.json.bak`, the two watcher scripts.
- **No sudo, no systemctl mutation, no commit by me** (the auto-commit daemons of both repos committed every edit), nothing deployed, no TODO_LIST.md change.

## 9. Commits of this wave

| Repo                | Commit                                | File                                                            | Author of the edit   |
| ------------------- | ------------------------------------- | --------------------------------------------------------------- | -------------------- |
| SystemNix           | `0d0ab2930`                           | `platforms/nixos/users/home.nix`                                | me                   |
| SystemNix           | `b46fb8bc1`                           | `platforms/nixos/system/configuration.nix` (gate off, comments) | me                   |
| SystemNix           | `958d1e3f3`                           | `README.md`                                                     | docs agent           |
| SystemNix           | `9b6f4f73b`                           | `FEATURES.md`                                                   | docs agent           |
| SystemNix           | `b35621de3`                           | `docs/services/llama-rag.md`                                    | docs agent           |
| SystemNix           | `1115d549c`                           | `docs/services/visionreviewd.md`                                | docs agent           |
| SystemNix           | `f5edaf31f`                           | `home.nix` (managed endpoint, jq)                               | me                   |
| SystemNix           | `d7e245cdc`, `910f756d3`, `203f4ff01` | three library rows                                              | docs agent           |
| SystemNix           | `d9fdc1f42`                           | `configuration.nix` (comment reflow)                            | me                   |
| SystemNix           | `3c0756e64`                           | `home.nix` (formatter)                                          | `nix fmt`            |
| SystemNix           | uncommitted                           | four doc files (my additions and the new row)                   | me                   |
| vision-review-agent | `c193958`                             | `scripts/review-fleet.sh`                                       | scripts agent        |
| vision-review-agent | `c630af1`                             | `nixos/visionreviewd.nix` (comment)                             | me                   |
| vision-review-agent | `c14cf64`, `5556057`                  | `scripts/review-fleet.sh`                                       | scripts agent        |
| vision-review-agent | `0c55d7c`                             | `scripts/vision-stack-up.sh`                                    | scripts agent        |
| vision-review-agent | `f7175c0`                             | `docs/visionreviewd-systemnix.md`                               | activation-doc agent |

All three agents ran on `zai/glm-5.3-flash`, one item each, with the forbidden-file lists and verification commands from the prompts; all three reported inside their scope.

## 10. Self-review (the twelve questions)

**1. What did you forget?** The content of `vision-stack-up.sh` before the first dispatch. The home-manager eval path. The formatter. That my edits would be committed long before their proof. The first report's addendum until this report. That the upstream activation doc repeats the false statements (caught late, third agent).

**2. What is stupid that we do anyway?** A unit whose success line is printed 144 times a day while it does nothing. A model server kept resident by a health check. Five hand-maintained lists of the same seventeen sites. An auto-commit daemon that makes "unproven in master" the default state of every Nix edit in this tree.

**3. What could you have done better?** Everything in section 5, items 1 to 4. And I should have asked question 1 in the first report with the three options spelled out; it would have saved a round.

**4. What could you still improve?** Section 6, in order.

**5. Did you lie?** No sentence is false against what I had read. Three were ahead of their evidence: my first `home.nix` comment described script behaviour that did not exist yet in the other repo (true since `c193958`); the interim message said the timer "passes `jq`", which the eval did not prove (my probe was wrong); "format check plus evals queued" was true, but the first queue ran with a 15% threshold that could not be met.

**6. How can we be less stupid?** Section 5: prove before commit, read the chain first, a stamp for every pipeline, one fleet manifest.

**7. Ghost systems.** Unchanged from the first report, plus one more: `vision-stack-up.sh`'s spawn path is now dead code on this host (the timer always passes `--no-spawn`); it stays for other hosts.

**8. Scope creep?** No: every edit maps to a finding of the first report. The wave is smaller than "fix all this" because two items need the owner (questions 1 and 2).

**9. Did we remove something useful?** No.

**10. Split brains.** Unchanged. This wave added one dependency without removing its twin: the monthly cycle now reads the endpoint from `websites.json` while the daemon reads it from the generated system config.

**11. Tests?** No automated test added. The fix wave rests on one eval, shellcheck, and two live calls. A test that would have caught the four breaks: render the user unit and run the script up to the canary against a fake endpoint.

**12. Inherited claims re-verified?** Yes for every subagent diff (read from the commits) and for the gate counts (re-run). Not re-run: the agent's dead-port test, the agent's fallback-port test.

## 11. Harvest statement

**No queue row minted.** One library-only row was added (`docs/todo/ai-stack.md`, `[blocked:deploy]`, the post-deploy verification) and three existing rows were amended; the gate stayed at exit 0 with 5 WARN lines. The queue row for the daemon's access model waits on question 1, and the row for the model swap on question 2. The other 35 items of section 6 stay in this file until then.

## Annotation (2026-12-11 04:10, after the session resumed)

- **Full evo-x2 toplevel eval: green.** The watcher fired at 04:01:21 (io PSI some avg60 29.39, then 26.97) and evaluated `e40d01863`: rc 0 at 04:07:02, 5 min 41 s, drv `/nix/store/s3fjdskm51ng8vyrl4v7rw4pnyhpv413-nixos-system-evo-x2-27.05.20261206.f13cc22.drv`. Stderr: 10 `evaluation warning` lines and the pin-audit trace, none about this wave (`grep -c -i 'fleet-review\|visionreviewd\|vision-review'` gives 0); the run waited part of its time on other Nix processes fetching inputs. Log: `~/.cache/vision-fix/eval-when-calm.log`. My two Nix files carry no commit after the pinned `baec389b4`, so the proof covers this wave. Three commits landed after the proven rev (HEAD `208d816b2` at 04:08): `platforms/nixos/kaby/default.nix` and `CHANGELOG.md` from another session, plus my two doc edits of this annotation round. They are not covered; a deploy evaluates its own rev. Item 2 of section 6 is thereby half done (eval done, deploy or hand-over waits on question 3).
- **Committed since the report.** The auto-commit daemon committed this file as `fe048b85f` (03:36). The four doc files called "uncommitted" above were committed at 03:25: `61279e8c5` (`docs/services/visionreviewd.md`, `docs/todo/ai-stack.md`, `docs/todo/stability.md`) and `1ac360700` (`docs/todo/services.md`). The tree was clean when the session resumed.
- **Correction to section 3 item 7.** The pointer on the first report was not appended with this report. It is appended now, together with one `docs/status/README.md` addendum for both reports, so section 6 items 6 and 9 are done except the queue row, which waits on question 1.
- **Not done, by order:** nothing deployed, no queue row minted, no model downloaded or compared. Waiting for the owner's instructions (section 7).

## Annotation (2026-12-11 07:05)

- **Options matrix written.** The three questions of section 7, the capture trigger, and the owner's follow-up (why the reviewer is not the llama-chat model and does not go through ai-meter) are laid out with picks in [the options matrix](../planning/2026-12-11_06-24_vision-review-options-matrix-daemon-access-reviewer-model-deploy-capture-trigger-owner-ruling-open.md). New fact from that follow-up: the review calls bypass ai-meter, which has no vision upstream and no reviewer client (`modules/nixos/services/ai-meter.nix:149-261`), against the single-endpoint direction of 2026-10-27. It is option 5b there. Nothing else changed: nothing deployed, no queue row minted.
