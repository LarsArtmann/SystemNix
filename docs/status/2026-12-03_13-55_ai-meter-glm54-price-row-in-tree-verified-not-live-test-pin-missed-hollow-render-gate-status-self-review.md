# Status: GLM-5.4 reference price is in ai-meter's table (verified, not live); the test pin I missed; the render gate that cannot fail

**Date:** 2026-12-03 13:55 CET (`date`, cli) · **Author:** one Crush session (zai `glm-5.4`), 10:51 to 13:55 CET · **Trigger:** the owner order "ai-meter should have https://docs.z.ai/guides/overview/pricing GLM-5.4 prices", then the status order (full status with self-review, then wait).

**Scope line.** This report covers ONE session run in one repo I wrote to (SystemNix) and three I only read (crush-config, the catwalk fork, the box). VERIFIED here, each with its command or artifact named in §1: the published GLM-5.4 prices (raw fetch of the pricing page), the price row and its wiring (`checks.x86_64-linux.ai-meter-spend-promql`, rc 0), formatting and two lints on the module, the TODO gate before and after, the live ai-meter counters per model, the two failed deploy batteries and their failure lines, the render hash of the ai-meter module before and after my row, and that the VM test's render checks are never evaluated. NOT verified here: the live restatement (no deploy landed today), which check makes `nix flake check --no-build` fail in the batteries, what crush v0.104.0 does with `pricing.cache_hit` against `pricing.cache_create` (its source is not on this box), anything inside the parallel sessions' work beyond commit subjects and the three files I read, and the VM test after my last edit (one string literal changed, parse only). HEAD at report time: SystemNix `4330336cf` (13:53:14), crush-config `91b152d` (13:47:23), catwalk fork `50473bf` on `fix/zai-cached-input-cache-hit` (branch content not read).

## 0. Where this stands

- **The ask is in tree and not live.** `services.ai-meter.costs."glm-5.4"` is 1.4 input / 0.26 cached input / 4.4 output per 1M tokens (`280ec90d7`), the dashboard's four spend queries carry it, and the live proxy still reports `ai_meter_cost_usd_total{model="glm-5.4"}` at 0.00 (metrics read 12:52). Two deploy batteries by other sessions were blocked before the switch, a third bounced on the flock.
- **I missed a test pin, and the pin turned out to be dead.** `tests/test-ai-meter.nix` pins the sha256 of the module's default render and says a price change updates it. I did not. Computing it afterwards showed the pin stale (`2a4fd586…` pinned, `077efe20…` actual) and, further, that the gate which reads it has never been able to fail: the line meant to force it evaluates nothing. Pin updated (`4330336cf`); the forcing repair is NOT done.
- **The second half is not mine today.** The watch row paired the ai-meter row with crush-config's model record. An owner-ordered session was rewriting that record and its check all day, so I left it and wrote the exact state into the row (`docs/todo/services.md:1305`).
- **Waiting.** Per the order: no further action until the questions in §g are answered.

## 1. Facts established in this run

| # | Fact | How |
| - | ---- | --- |
| 1 | Z.ai lists GLM-5.4 at $1.4 input, $0.26 cached input, $4.4 output per 1M tokens, cached-input storage "Limited-time Free"; same row as GLM-5.3 | raw `fetch` of docs.z.ai/guides/overview/pricing, 10:5x |
| 2 | All Coding Plan tiers support GLM-5.4, GLM-5.3 and GLM-5.3-Flash | raw `fetch` of docs.z.ai/devpack/overview, 11:3x |
| 3 | `checks.x86_64-linux.ai-meter-spend-promql` passes with the row: "the dashboard prices glm-5.3 glm-5.3-flash glm-5.4" | `nix build` of the check, rc 0, 11:50:39 to 11:51:05, tree `08e796a12` |
| 4 | The module is in canonical format | `nix fmt -- modules/nixos/services/ai-meter.nix --fail-on-change`, 0 changed |
| 5 | Tree-wide statix and deadnix pass | `nix build .#checks.x86_64-linux.statix .#checks.x86_64-linux.deadnix`, rc 0, 12:31:45 to 12:31:51, tree `f66e4069e` (before my last edit) |
| 6 | The TODO gate reads the same before and after my row rewrite | WARN 3, DRIFT 133, UNHARVESTED 113 at `0c76dba83` (detached worktree) and on the working tree at 11:5x, rc 0 both |
| 7 | Live ai-meter: started 2026-12-02 14:41:51; reference cost by model glm-5.3 11,461.34, glm-5.3-flash 2,489.47, glm-5.4 0.00 USD | `GET /metrics` on the loopback admin port (HTTP 200), read 12:52 |
| 8 | Since that start glm-5.4 moved prompt 2,028,301,587 tokens (cached 1,943,330,432, 95.8 %) and completion 11,454,518: about 675 USD at the new row for those 22 hours alone (578 to 2,890 depending on the cached share) | same read; arithmetic in §b |
| 9 | No other model with traffic since that start has a published price and no row: glm-5-turbo (1,175 tokens) is not on the fetched page; bge-m3 and qwen3.6-35b are local; syn:large:text has no published price | same read, tokens summed per model |
| 10 | Generation unchanged all day: running = booted = profile `system-1039` (`vfysz5w17…e713fda`) | `readlink` of `/run/current-system`, `/run/booted-system`, the profile link, 12:31 and 12:56 |
| 11 | Deploy attempts today, none mine: 10:28:48 ended 148 passed / 69 warnings / 10 failed at 11:16:07; 11:54:28 ended 149 / 69 / 9 failed at 12:40:58; 12:25:02 exited 13 (flock) after 28 s | `/var/log/systemnix-deploys/2026-12-03_{10-28-48,11-54-28,12-25-02}.log` |
| 12 | The 11:54 battery's nine failures: `nix flake check --no-build`; seven stale vendorHashes (buildflow-67b7f5d, cqrs-bench-5206f36…, erraudit-9e68236, project-discovery-daemon-c72408b, signoz-otel-collector-756319c, tracking-papers, admin-c72408b); cv-8cba507-go-modules not realised | `rg '✗'` over that log, lines 35 and 247 to 254 |
| 13 | The default render of the ai-meter module hashes to `2a4fd586…` at `0c76dba83` (equal to the pin, so the method reproduces the test) and to `077efe20…` at `cba55d284` with my row | throwaway `~/.cache/aimeter-glm54/render-hash.nix` (replicates `renderModule` of the test), 13:23:52 to 13:25:05 |
| 14 | The VM test's derivation evaluates at `cba55d284` although the pin is stale; forcing its `testScript` returns the script text | `nix eval` of `.#checks.x86_64-linux.ai-meter-vm.drvPath`, rc 0, and of `.testScript`, both at 13:2x to 13:4x |
| 15 | `lib.concatStringsSep "" (map (_: "") [ (throw "boom") ])` is the empty string; `builtins.deepSeq [ (throw "boom") ] "ok"` throws | two `nix eval --expr` one-liners, 13:39 |
| 16 | Parallel sessions: catwalk fork `fde6f63` 11:28:44 adds the glm-5.4 price to zai.json on `chore/zai-glm-5.4-pricing` (pushed to the fork remote); its HEAD at 13:55 is `50473bf` on `fix/zai-cached-input-cache-hit`. crush-config moved `5426f24` (10:56) to `91b152d` (13:47:23); its glm-5.4 record has no `pricing`, its check still pins `has("pricing") \| not`, its vendored catwalk zai.json still says 0/0 (read 12:31 and 12:44) | `git log`, `git status -sb`, `rg` in both repos |

## a) FULLY DONE

| Item | Evidence | Scope |
| ---- | -------- | ----- |
| Price row `"glm-5.4"` (1.4 / 4.4 / 0.26) added to `services.ai-meter.costs`; the "no row yet" comment rewritten; the plan-coverage comment corrected ("exactly glm-5.3 + glm-5.3-flash" was stale) | `280ec90d7`, 11:41:15, one file; check rc 0 (§1 #3); parse rc 0; fmt 0 changed | `modules/nixos/services/ai-meter.nix` |
| Runbook: price list, the glm-5.4 example in "Restatement", plan coverage, and where crush's own pricing lives (a `pricing` block in the generated `crush.json`, no longer rc `--price-*` flags) | `ca096b696`, 11:45:59, four lines | `docs/services/ai-meter.md` lines 45, 70, 79, 86 |
| Watch row rewritten: `[watch]` to `[blocked:deploy]`, the ai-meter half marked in tree and not deployed, the crush half spelled out with the two unverified facts | `08e796a12`, 11:49:36; gate counts unchanged (§1 #6) | `docs/todo/services.md:1305` |
| The stale render pin replaced by `077efe20…`, with provenance and a note that the gate below it is not forced | `4330336cf`, 13:53:14; parse rc 0 at 13:55:58 | `tests/test-ai-meter.nix:224` to `236` |
| Scratch removed: both detached worktrees under `~/.cache/aimeter-glm54/` deleted; logs stay in that directory | `git worktree list` shows none of mine, 13:55 | none in the repo |

## b) PARTIALLY DONE

**1. GLM-5.4 priced live.** In tree, proven by the check, not deployed.
- Works now: the row, its wiring into the four spend queries, the docs.
- Open: the restart that replays the ledger at the new table. Expected size, from the live counters of one process (22 h to 12:52): `(2,028,301,587 − 1,943,330,432) × 1.4 + 1,943,330,432 × 0.26 + 11,454,518 × 4.4`, per 1M, is 674.63 USD; the ledger replay at the deploy adds every glm-5.4 call since 2026-11-24 that the process counters no longer hold. That figure is arithmetic on my reading of the metrics, not an observation of a restatement.
- Blocker: no deploy can pass the pre-deploy battery today (§1 #12); none of the nine failures is in ai-meter.
- Effort to finish: S, once a deploy lands (read the two panels named in the row).

**2. The render pin of the ai-meter VM test.** Updated, not re-proven by eval after the edit, and the gate around it still hollow.
- Works now: the pin equals the render of the current module (`077efe20…`, computed at `cba55d284` before the edit; the edit changed one string literal and comments).
- Open: `tests/test-ai-meter.nix:395` must force the elements of `renderChecks`. The one-line change is `testScript = builtins.deepSeq renderChecks ''` (no parenthesis: the script's closing `''` ends the argument). It needs two legs in a detached worktree before it is ported: new hash, `testScript` evaluates; old hash, it throws "the default render is no longer byte-identical". Making the list live also wakes the other render checks in it, which nothing has evaluated since 2026-11-28, so one of them may be false today.
- What stopped me: my proof run at 13:45 wrote `deepSeq renderChecks (''` with an unbalanced parenthesis and died on a parse error in the worktree only (`~/.cache/aimeter-glm54/fixproof.log`); the report was due and the box read load 206.
- Effort: S.

**3. The crush-config half.** Not started by me, by decision: an owner-ordered session was rewriting the same record and the same check from 10:56 to at least 13:47 (§1 #16). Recorded in the row. Effort S for whoever lands it.

## c) NOT STARTED

| Item | Why not | Still wanted? |
| ---- | ------- | ------------- |
| Repair of the forcing at `tests/test-ai-meter.nix:395`, plus a negative leg in `scripts/negative-test-lints.sh` (group `aimeter`) for the pin | Found at 13:2x, proof slipped, report due | Yes: without it the next missed pin is invisible again |
| `pricing` block for glm-5.4 in crush-config, the `has("pricing") \| not` conjunct flipped, three prose claims there refreshed (`crush.nix` comment "GLM-5.4 pricing is unpublished", `FEATURES.md:38`, `AGENTS.md:588`) | Parallel session on those lines | Yes, once that session lands |
| Verify from crush v0.104.0's source which pricing key is the cached-INPUT price | Source not on this box (prebuilt release tarball, `crush_0.104.0_Linux_x86_64.tar.gz`); I stopped the hunt after seven calls | Yes; the catwalk fork's current branch name suggests that session is on the same question |
| Trim the comment I wrote in `ai-meter.nix`: its second paragraph restates the option's own `description` and the runbook | Noticed while writing this report; an eval-relevant edit, and deploy batteries were running all day | Yes, under five minutes |
| Format-check of the two Markdown edits with the pinned formatter | A formatter run rewrites files; batteries were live | Yes, under five minutes |
| Annotation of `docs/status/2026-11-25_05-46_…` (its §f row 3 asks for "the crushrc `--price-*` flags", a mechanism that no longer exists) | Status reports are annotated by a docs-health pass, not edited ad hoc | Yes, low |
| Rows for other priced z.ai models (glm-5.2, glm-5.1 at 1.4 / 0.26 / 4.4) | No traffic since the process start (§1 #9); the table's rule is "extend as consumers adopt them" | Only if traffic appears |

## d) TOTALLY FUCKED UP

**d1. I changed a pinned default and did not look for the pin (mine).** `tests/test-ai-meter.nix:224` to `239` hashes the module's default render and says in its own comment that a price change updates it. My search for consumers at 11:5x printed lines 99, 124 and 228 of that file; I concluded "the VM test uses its own costs fixture, unaffected" and moved on. That was wrong: the test also renders the module's defaults. Severity today: none, because of d2; it would have been a red `nix flake check` for everyone. Root cause: a grep hit read past, not read. Fixed in `4330336cf`.

**d2. The render checks of the ai-meter VM test cannot fail (pre-existing since 2026-11-28; found through d1).** Line 395 forces them with `lib.concatStringsSep "" (map (_: "") renderChecks)`. `map` with a function that ignores its argument builds the result list without evaluating the elements (§1 #15), so the list's spine is forced and no assertion is. Proven on the real test: with the stale pin in place, forcing `testScript` returned the script (§1 #14). The comment two lines above says the opposite ("prepending its (empty) text forces it at eval"). Consequences: the byte pin, the "new fields are the only difference" check and the quota checks in that list have guarded nothing for five days; no negative leg covers them (`rg` over `scripts/negative-test-lints.sh`: no match). Mitigation: none in place; repair in §c row 1.

**d3. Two deploys were blocked today for 46 and 47 minutes each by the same nine failures, and the tree is still there.** Seven stale go-modules vendorHashes, one FOD that will not realise, and a `nix flake check --no-build` failure whose check I did not identify (the log keeps only the ✗ line; the same step failed at 10:28, before my change). Every session that lands code today, me included, lands it on a box that cannot take a deploy. Not worked by me: the owner of the FOD wave is unknown to me (§g Q3).

**d4. The history scanner is red on 257 hits and can therefore not signal a new one.** Run 47060606174 (`Secret history scan`, 07:45:45Z): 37,215 blobs scanned, 8 allowlisted skips, then HIT lines in six rule classes: Context7 API key 198 (196 historical `AGENTS.md` blobs, 2 blobs of `docs/status/2026-01-14_04-10_CRUSH-NIX-MIGRATION-SUCCESS.md`), Synthetic API key 19 (status reports of 2026-07-29 and 07-30, archived and live), Private key PEM 18 (16 in `flake/parts/checks/lint-static.nix`, 2 in `scripts/test-predeploy-sops.sh`), Slack token 16 (15 there, 1 in `.gitleaks.toml`), Groq API key 5 and Google API key 1 (the gzip'd `iTerm2 State.itermexport` blob). Which of these are live keys and which are fixture shapes I did not determine; I read rule names and paths only, never a value. The set is tracked across `docs/todo/security.md:14, 19, 33, 54, 68`, `TODO_LIST.md:3735` and `docs/todo/pipeline.md:1143`; the counts above are a baseline for the "failure set unchanged" watch at `security.md:54`.

**d5. Four readers converged on one model record in one day.** The owner-ordered `zaiContextWindowCap` refactor in crush-config's main tree, the 12:07 session's proven-but-unported worktree patch for the same record (`docs/status/2026-12-03_12-07_glm54-catalog-verbatim-record-proven-in-worktree-…-status.md`), the catwalk pricing branch, and my row rewrite, which that 12:07 report already lists as "a third session". Nobody collided because two of the four wrote nothing. That is luck, not a mechanism.

## Self-review

**What did you forget?**
1. The pin (d1). The short version: I verified the change with the check I knew and never asked what else reads the default render.
2. The pin's gate is hollow (d2): I ran past the comment "an unintended one fails here, before the VM boots" without testing that it could.
3. To say that the CI reminder had been inspected. At 10:5x I extracted one date field, called it the known red and reported nothing. Completed at 12:3x (d4).
4. To flag the cached-input key question for glm-5.3-flash's existing record, not only for glm-5.4: catwalk's zai.json spells the same vendor column `cache_hit` for glm-5.3 and `cache_create` for flash, 5.1, 5-turbo and the 4.x rows. If crush maps `cache_create` to a cache write, flash's cached reads are costed at zero by crush while ai-meter costs them at 0.03. Unverified, and untracked in crush-config's `TODO_LIST.md` (`rg` at 12:31: no match).
5. To check for a live deploy battery before editing `modules/`. My edits at 11:41 to 11:49 preceded the 11:54 battery by five minutes. Nothing checked that.
6. To pin the sibling repos for parallel sessions before planning a two-repo wave. I learned of the crush-config refactor at 11:3x, by accident, from a catwalk commit timestamp.
7. To group before printing: the first read of the scan log printed about 270 raw HIT lines into my context. Capture once, then count.
8. To use a todo list for a nine-step task.

**What could you have done better?**
- Search for pins of a changed default as a step of its own: `rg -n 'hashString' tests/ flake/parts/checks` names the pin in a second.
- Decide scope from evidence: `git log --since 2h --stat` in crush-config and the catwalk fork at minute five would have shown both in motion and cut the session to the ai-meter half.
- Stop the crush source hunt at "prebuilt tarball, no source here" (two calls) instead of seven.
- Write less comment: the paragraph I added to `ai-meter.nix` restates the option description below it (§c).
- Say "formatting clean for the one file I formatted", not "formatting is clean"; say "the battery started after my commits, so it evaluates them" for the foreign deploy, not "it carries the row".

**What could you still improve?** The items in §c and §f: repair the hollow gate and give it a negative leg; re-prove the pin by eval; live-verify the restatement; single-source the Z.ai prices so the next price lands once.

**Did you lie?** Not on purpose. Three sentences in my first close-out were stronger than their evidence: "formatting is clean" (one file), "the deploy carries the row" (inferred from timestamps, and that deploy was then blocked), "the restart prices every glm-5.4 call" (inherited from the runbook and the VM test's design, not observed; the VM test's restatement leg 7 is separate from the hollow list and I did not run it).

**Ghost systems.** One: the render-check list in `tests/test-ai-meter.nix` (d2). It should be integrated, not removed: the checks are right, only the forcing is missing.

**Split brains.** (i) The price of one z.ai model now lives in up to five places: ai-meter's table, crush-config's model record, crush-config's vendored copy of catwalk's zai.json, catwalk's zai.json itself, and crush's provider cache. Today they disagree three ways (1.4/4.4/0.26 in ai-meter and the catwalk branch; 0/0 in the vendored copy and the catalog; absent in the crush-config record). (ii) One vendor column, two schema keys in catwalk (forget 4 above). (iii) The comment at `tests/test-ai-meter.nix:393` against the behaviour of line 395. (iv) `AGENTS.md` says `scripts/` is "zero Python since 2026-10-15"; six scripts there still run `python3 - ` from a heredoc (`rg -l 'python3 - ' scripts/*.sh scripts/lib/*.sh`, 12:3x, names not captured; `scripts/scan-history-secrets.sh:82` to `178` is a whole Python program in a bash wrapper). Whether the claim means zero `.py` files is the owner's wording to settle.

**Scope creep.** Three adjacent claims corrected in files I was already editing (plan coverage twice, crush's pricing mechanism once), each verified against a primary source first. No functional scope beyond the ask.

**Tests.** Nothing new written. The wiring is covered by an existing check; the pin has no working gate and no negative leg. The VM test itself was not run (load).

## e) WHAT WE SHOULD IMPROVE

| Practice | Cost seen today | Fix |
| -------- | --------------- | --- |
| A changed default is "done" without a search for what pins it | d1 | One line in AGENTS.md "Multi-agent write discipline": a changed default or literal is not done until the search for its old value, old hash and `hashString` consumers is empty |
| Eval-time checks are trusted because they sit in a test file | d2, five days | Sweep `tests/` and `flake/parts/checks/` for lists forced through `map (_: …)` or `concatStringsSep ""`; each negative-test group gets one leg that must throw |
| The content pin covers "my target files" in one repo | forget 6, d5 | Pin every repo in the item's blast radius (`git log --since 2h --stat`) before planning a cross-repo wave |
| Deploy-battery awareness exists for firing a deploy, not for editing | forget 5 | Same check before an eval-relevant edit: `pgrep -f 'bin/deploy'` and the newest `/var/log/systemnix-deploys/*.log` without an exit line |
| One price, five copies | split brain (i) | Derive ai-meter's zai rows from the vendored catwalk zai.json through the crush-config input, or assert equality at eval; needs the `cache_hit` / `cache_create` question settled first |
| Daemon commits skip the pre-commit legs | I had to remember statix and deadnix | A small script that runs the skipped legs on the files of the last daemon commit, or a post-commit daemon step |

## f) Things to get done next

Twenty-six real items; a list padded to fifty would be invention. "Harvest" names the row that owns the item or why none was minted.

| # | Task | Impact | Effort | Category | Harvest |
| - | ---- | ------ | ------ | -------- | ------- |
| 1 | Repair the forcing at `tests/test-ai-meter.nix:395` (`builtins.deepSeq renderChecks ''`), two-leg proof in a detached worktree, port | High | S | Quality | not minted: intake control (queue over its cap; this session closes no queue row); the row at `services.md:1305` points at this report |
| 2 | Negative leg for the pin in `scripts/negative-test-lints.sh`, group `aimeter`: old hash must make the VM test throw | High | S | Quality | with 1 |
| 3 | Re-prove the pin by eval on a quiet box: `nix eval` of `.#checks.x86_64-linux.ai-meter-vm.drvPath` after 1 | Medium | S | Quality | with 1 |
| 4 | Live-verify the restatement after the next successful deploy: Spend (all-time) and Spend Rate by Model show glm-5.4 with history before the deploy | High | S | Verification | `docs/todo/services.md:1305` (`[blocked:deploy]`) |
| 5 | Trim the duplicated paragraph in `ai-meter.nix` | Low | S | Cleanup | not minted: under five minutes, with the next touch of that file |
| 6 | Format-check `docs/services/ai-meter.md` and `docs/todo/services.md` with the pinned formatter | Low | S | Quality | not minted: under five minutes |
| 7 | crush-config: `pricing` for glm-5.4, flip `has("pricing") \| not`, refresh the three prose claims | Medium | S | Feature | `services.md:1305`; waits for the owner-ordered refactor |
| 8 | Verify crush v0.104.0's cached-input pricing key from upstream source | Medium | S | Bug | facts in `services.md:1305` |
| 9 | Settle the pre-existing flash record (`cache_create = 0.03` for a cached-input price) in crush-config | Medium | S-M | Bug | not minted here: owning repo is crush-config (its `TODO_LIST.md` has no row; that tree was being rewritten). This report is the only record |
| 10 | After catwalk PR #813 merges: refresh crush-config's vendored `modules/home-manager/catwalk/zai.json` and re-diff ai-meter's table | Medium | S | Feature | the 12:07 report, §f item 13 |
| 11 | Decide derive-or-assert for ai-meter's zai rows against catwalk's zai.json, then implement | High | M | Architecture | not minted: owner decision (§g Q2 is adjacent); queue over its cap |
| 12 | Docs-health ANNOTATE of the 2026-11-25 ai-meter report (§f row 3 half-superseded) | Low | S | Documentation | not minted: annotation pass |
| 13 | Sweep `tests/` and `flake/parts/checks/` for check lists that are never forced | High | M | Quality | not minted: needs a first inventory before it is a task |
| 14 | AGENTS.md: pin every repo in the blast radius; check for a battery before an eval-relevant edit; search for pins of a changed default | Medium | S | Documentation | not minted: three sentences, proposed in §e; AGENTS.md is shared by twelve sessions today |
| 15 | Script the post-daemon lint re-run (statix, deadnix, formatter) for the files of the last daemon commit | Medium | S | Tooling | not minted: idea level |
| 16 | Secret-history scan: record the 257-hit baseline per rule as the "failure set" for `security.md:54` | Medium | S | Security | `docs/todo/security.md:54` and `:68` own the red; this report adds numbers |
| 17 | Triage the 12 failed units the probe listed at 10:51 (borgbackup-job-hetzner, btrbk-data, crm-alarm-memory-budget, crowdsec-setup, cvagent-scan, inboxclean-sync, monitor365-pool-copy, nix-optimise, paperless-exporter, pim-sync, post-crash-calm-gate, service-health-check) | High | M | Bug | not minted: probe output only, not triaged; existing per-service rows not checked |
| 18 | tq read model trailed the journal by 21,214 facts at 10:51 (probe WARN) | Medium | M | Bug | not minted: probe output only |
| 19 | The FOD wave that blocks deploys: seven stale vendorHashes and cv-8cba507-go-modules (§1 #12) | Critical | M | Bug | owner unknown to me (§g Q3); `scripts/fod-hash-diff.sh <log> --apply` is the documented batch repair |
| 20 | Identify which check fails `nix flake check --no-build` (the batteries keep only the ✗ line) | High | S | Bug | not minted: one `--keep-going` run on a quiet box answers it |
| 21 | Worktree hygiene: about 30 registered worktrees, several `deploy-*` and `healthcheck/wt…wt7`, on a box at load 206 | Medium | S | Cleanup | not minted: owners are other sessions |
| 22 | `/run/current-system` pointed at the profile link at 12:31, read empty at 12:52, at the store path at 12:56, same generation; something re-linked it outside a deploy log | Low | S | Investigation | not minted: unexplained; one `journalctl _COMM=sudo` read would name the actor |
| 23 | Settle the "zero Python" wording in AGENTS.md against the six heredoc scripts | Low | S | Documentation | not minted: owner wording |
| 24 | A `docs/status/README.md` index for SystemNix (crush-config has one) so sessions find each other's reports without reading the tree | Medium | S | Documentation | not minted: idea level |
| 25 | Upstream catwalk: one key for the cached-input price on OpenAI-style providers | Medium | M | Architecture | not minted: upstream; the fork's `fix/zai-cached-input-cache-hit` branch may be exactly this (not read) |
| 26 | ai-meter has no cost kind for cache storage; Z.ai's "Cached Input Storage" is free for a limited time | Low | - | Watch | not minted: nothing to do until the promotion ends |

**Harvest log.** Row `docs/todo/services.md:1305` owns items 4, 7 and 8 and now cites this report. Items 9, 16 and 25 belong to other repos or other owners and are recorded here only. Items 1 to 3, 5, 6, 12, 13 to 15 and 17 to 26 are deliberately not harvested: the queue is above its ratchet (3,580 open against `BACKLOG_MAX_OPEN` 3555 at 10:51), this session closes no queue row, and each is either under five minutes, an idea, or someone else's blocker. Item 1 is the one that should not wait for a harvest pass.

## g) Questions I cannot answer myself

1. **Who lands the glm-5.4 `pricing` block in crush-config, and in which commit?** Three parties hold pieces of the same record: the owner-ordered `zaiContextWindowCap` refactor in the main tree, the 12:07 session's unported worktree patch, and the row at `services.md:1305`. Should the pricing ride that refactor as one commit, or follow it as a separate one, and is it mine?
2. **What should "spend" mean on the ai-meter dashboard?** Today it is pay-as-you-go reference dollars (owner decision 2026-10-17). Z.ai's plan page publishes per-model credit multipliers; my parse of its flattened table reads GLM-5.4 as input 4.6 / cached 1.1 / output 16 and GLM-5.3 as 6.9 / 1.7 / 24, so the equal 1.4 / 0.26 / 4.4 rows show GLM-5.4 as expensive as GLM-5.3 while it burns about a third fewer plan credits. Keep reference dollars only, or add plan-credit consumption as a second view? (Re-read the table before relying on those multipliers.)
3. **Who owns the FOD wave that blocks every deploy today** (seven stale vendorHashes, cv-8cba507-go-modules, plus the unidentified `nix flake check --no-build` failure)? I can see two blocked batteries and no owner; whether a session is already on it decides whether the glm-5.4 row waits hours or days.

## Appendix: artifacts

- Logs and the throwaway hash expression: `~/.cache/aimeter-glm54/` (`check.log`, `lint.log`, `gate.log`, `gate-base.log`, `pin.log`, `metrics.txt`, `render-hash.nix`, `fixproof.log`).
- Deploy logs: `/var/log/systemnix-deploys/2026-12-03_10-28-48.log`, `…_11-54-28.log`, `…_12-25-02.log`.
- CI run: `gh run view 47060606174 --repo LarsArtmann/SystemNix --log-failed` (rule names and paths only were read; value prefixes were masked before display).
- Boot id `9d597963` at 10:51 and at 13:55, unchanged.
