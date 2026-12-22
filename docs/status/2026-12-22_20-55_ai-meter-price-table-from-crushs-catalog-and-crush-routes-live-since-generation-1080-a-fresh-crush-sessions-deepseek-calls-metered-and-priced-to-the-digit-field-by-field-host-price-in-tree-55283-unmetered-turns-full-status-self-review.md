# ai-meter: the price table is crush's catalog and every hosted upstream must be ridden by a crush provider. Live on evo-x2 since generation 1080; the field-by-field host price is in tree (2026-12-22 20:45)

**Scope.** The owner's question, verbatim: "Why do we need to manually add models from Z.ai and synthetic to ai-meter? Like https://github.com/charmbracelet/crush/ just uses https://github.com/charmbracelet/catwalk why can't we be smarter? I hate that e.g. DeepSeek via synthetic.new did not got tracked at all!" Under the standing instruction (read, break down, execute and verify one step at a time, keep going until it works).

**State in one line.** Two causes, two changes, both on master and one of them live: the routing hole (crush's `synthetic` provider kept its direct URL for five weeks) is closed and live since generation 1080, switched 2026-12-22 17:46:45; the hand price table is now derived from the catwalk snapshots of the `crush-config` input (29 rows), and the way a host price replaces one catalog price is corrected in tree (committed 18:34, live from the next deploy).

**Verified here**

- Live, generation 1080: the running system's crushrc carries `gemini`, `synthetic` and `zai` through the proxy inside the meter gate (lines 215 to 217); the proxy's rendered config carries 29 price rows (28 priced), read with sudo as counts and names only (17:5x).
- Live end to end (17:58:29 to 17:58:36): a fresh headless crush session called `synthetic/syn:small:text` and answered `OK`; the proxy shows `client="crush",upstream="synthetic"` with 2 requests, 43,200 prompt and 411 completion tokens and `ai_meter_cost_usd_total` 0.0045255, which is the catalog's price to the digit (43,200 x $0.10 plus 411 x $0.50 per million).
- `CASES=aimeter` of `scripts/negative-test-lints.sh`: 24 of 24 on the frozen snapshot of the worktree (17:45:28 to 17:51:38, `aimeter-harness-5`); the module, the test and the runbook of that snapshot are byte-identical to master's committed files, and the group's 87 case lines are identical to master's.
- Clean worktree at `e751c0778` plus the override change (`aimeter-proof-7`, 20:13:34 to 20:18:23, rc 0): evo-x2 evaluates with 29 rows, 0 failed assertions, 0 ai-meter warnings, routes `gemini`, `synthetic`, `zai`, no unrouted upstream, five meter lines in the crushrc; one host price `glm-5.4.input = 9` yields `input` 9 beside the catalog's `output` 4.4 and `cachedInput` 0.26 while `glm-5.3` and the other 27 rows stay; a new model's row with two prices gets the catalog's `cachedInput` 0.0; `lib.mkForce` on one field passes; rows per case 29, 29, 30, 29, 29.
- `ai-meter-spend-promql` rc 0 at 18:13:11 on the same tree (its output is an empty marker file, byte-identical to yesterday's; the exit code is the verdict).
- `ai-meter-vm` on the same tree: green at 20:25:34, 56 s; the output's deriver is `/nix/store/5mhfbhk981rai6ksrdf343nbhpi8sbx6-vm-test-run-ai-meter.drv`, the derivation the proof named.
- Formatter idempotent on the three Nix files (17:4x), shellcheck of the harness at warning severity rc 0, `bash -n` and `nix-instantiate --parse` after every ported edit.

**Not verified, open**

- The per-field host price is not live: generation 1080 carries the first form (the catalog table as one option default), which behaves the same for every host that writes no price, and drops the other rows for one that does.
- Sessions that loaded the crushrc before the switch keep the direct route: 66 of 74 crush processes alive at 20:25 started before 17:38. Each rides the proxy from its next start.
- The past stays counted, not priced: the session stores hold no token counts per message.
- The deploy's battery ended `234 passed, 5 failed` and `deploy exited code=3`; none of the five failures is ai-meter's (section e).

**Commits.** First form, 2026-12-21 17:29: `984294403` (module), `3715bf78b` (test), `dc305dad8` (crushrc), `f36ce7413` (runbook, todo library, domain language, changelog row). Per-field host price, 2026-12-22 18:34: `985ec349d` (module), `4658e4098` (test), `a57b472f7` (harness), `4ed75b79b` (runbook, todo library), `6574a657c` and `98b43207f` (the changelog row). All were committed by the auto-commit daemon from the working tree of this session.

**Deployed.** Generation 1080 by another session's deploy of 17:24:52 (activation 17:37:46 to 17:46, profile written 17:46:45). The per-field form is in tree only.

## a. The question and the two answers

"Why do we need to manually add models" has two independent causes, and the complaint "DeepSeek via synthetic.new did not get tracked at all" is the first one.

1. **A routing hole.** The proxy's `synthetic` upstream existed since 2026-11-12 for the CV clients, but the meter guard in the crushrc (`platforms/nixos/users/home.nix`) named `zai` and `gemini` only. So crush's `synthetic` provider kept the catalog's direct URL and its raw key, and every crush call to a synthetic model bypassed the proxy: no tokens, no cost, no series, nothing in the dashboard.
2. **A hand price table.** `services.ai-meter.costs` was three rows, each hand-verified against a pricing page (2026-10-17 and 2026-12-03). Every other model was metered at $0 until somebody typed a row.

The tree now derives the table from what crush itself uses: the two catwalk snapshots that the `crush-config` input carries (`modules/home-manager/catwalk/zai.json` and `synthetic.json`). One model joins when the input floats. The owner's "why can't we be smarter" is answered by that; "did not get tracked at all" by the routes.

**Both causes were diagnosed before.** `docs/status/2026-12-03_11-54_ai-meter-synthetic-deepseek-unmetered-diagnosis-status.md` answered the same question on 2026-12-03 with the same two causes and named the fix (a `provider add synthetic` line inside the meter gate, a price row), and carried it as not started; its queue row was never minted because it waited on an owner question. The hole stayed open for eighteen more days. That report carries the annotation today.

## b. Evidence

**The census** (2026-12-21, 309 session stores under `~/.local/share/crush` and the project `.crush` directories, assistant messages with a `synthetic` model id, 2026-11-12 to 2026-12-21): 55,283.

| Model                                     | Turns  |
| ----------------------------------------- | ------ |
| `hf:deepseek-ai/DeepSeek-V4.1-Flash-1017` | 41,174 |
| `hf:deepseek-ai/DeepSeek-V4.1-Flash-1214` | 7,264  |
| `syn:large:text`                          | 2,743  |
| `hf:zai-org/GLM-5.3-Flash`                | 2,244  |
| `hf:zai-org/GLM-5.3`                      | 830    |
| `syn:small:vision`                        | 498    |
| `hf:moonshotai/Kimi-K3.1-Pro`             | 236    |
| `syn:small:text`                          | 232    |
| `hf:Qwen/Qwen3.8-27B`                     | 32     |
| `syn:large:vision`                        | 16     |
| `hf:zai-org/GLM-4.7-Flash`                | 14     |

The stores keep no usage per message, so these turns are counted and cannot be priced. Before the change the proxy had seen 974 calls on that upstream, every one from two CV clients (`cv-tailor` 723, `cv-coaching` 251; `/var/lib/ai-meter/usage.jsonl`, read with sudo as counts and names only).

**Providers with no proxy upstream at all** (outside the new assertion): `kimi-coding` 60,651, `hyper` 17,958 and `mimo` 4,027 assistant turns in the same census.

**The ledger before and after.** The proxy's replay line: `cost_usd` 33,470.88 over 1,457,254 calls at 2026-12-21 10:51:14, against 34,214.16 over 1,476,327 calls at 2026-12-22 17:38:59 and 34,226.02 over 1,476,544 at 17:50:54. The restatement of the whole ledger at the catalog's prices moved the all-time figure by the traffic of the day, not by a step.

## c. The change

- `modules/nixos/services/ai-meter.nix`: `services.ai-meter.costs` defaults to the rule over the catwalk snapshots of the `crush-config` input (one row per listed model, each priced as its record; the `zai` and `synthetic` snapshots must exist); each catalog price is a definition weaker than a host's (`lib.mkOverride 1200`, in tree from 18:34), so `services.ai-meter.costs.<model>.<field>` replaces that price alone. New option `services.ai-meter.crushRoutes` (a crush provider to the hosted upstream it rides; default `zai`, `gemini`, `synthetic`) with assertions: every hosted upstream is the target of a route unless it is named in `unroutedUpstreams`, every route names a hosted upstream, and no route renders outside the meter gate.
- `platforms/nixos/users/home.nix`: the meter guard's `provider add` lines are rendered from `crushRoutes`, which adds `synthetic`.
- `tests/test-ai-meter.nix`: the rendered table must equal the rule restated from the snapshot files; a host price replaces its catalog price alone and keeps every other row and price; the routes; the default render's pin is the sha256 of the render with its price rows lifted out, so a catalog price move does not fail it.
- `scripts/negative-test-lints.sh`, group `aimeter`: 24 legs, seven new (`route-dropped`, `route-typo`, `route-escape-accepted`, `catalog-price-misread`, `catalog-comment-control`, `catalog-host-price-dropped`, `catalog-price-default-conflict`).
- `docs/services/ai-meter.md` (the price table, the routes, a host price), `docs/DOMAIN_LANGUAGE.md` (`Reference price`, `Restatement`), `CHANGELOG.md` (one row), `docs/todo/ai-stack.md` (rows 189 and 235, one watch row, two more below).

## d. What it took

- **Three regressions of the module split were repaired on the way** (2026-12-21): the test's boot render still removed the quota pair by the upstream option's old name, a stale marker named `max_concurrency-1` where the upstream module writes `maxConcurrency-1`, and one more leg of the same rename class; `checks.x86_64-linux.ai-meter-vm` was red on master at `a9312d931` for that reason, proven by probe VM runs on the pristine base and on the worktree.
- **A foreign eval outage** (2026-12-21 17:44 to 17:53): a `;` before `else` in `flake/parts/checks/selftests.nix` sat in `1c95c46f6` and failed every `nix flake check` until the other session's `ddd4647d8`. Flagged, not touched.
- **The first form of the table default was wrong** (found 2026-12-22 06:4x): with `lib.mkOptionDefault` around the whole table, one host price (`glm-5.4.input = 9`) left 1 row of 29, because the module system filters whole-value definitions by priority before it merges per attribute; per field at the same priority it conflicts with the field's own default (also 1500). Both read on evo-x2's configuration; repaired with a priority between the two and pinned by a check and two legs. The repair ran its harness (24 of 24), its evaluation proof and its VM before it was called done.
- **A claim written ahead of its code, corrected.** The runbook of the main tree said at 06:55 that one host price keeps the other rows while the module there still dropped them; the module followed at 18:34. From then on the runbook and the module agree, byte for byte with the worktree that the harness ran on.
- **The clock.** The session was cut three times (2026-12-21 18:06 to 2026-12-22 06:41, about 08:00 to 17:45, and twice in the evening); each resume began with the date, HEAD and the live generation.

## e. Live on evo-x2 since generation 1080

- **The deploy** was another session's (log `2026-12-22_17-24-52.log`): pre-deploy battery 157 passed, 0 failed; activation 17:37:46 to 17:46 ended with exit 4 on `television-hook.service` (not this change); the profile anchor was self-repaired to `system-1080` at 17:46:45 and the boot entry is anchored. The proxy restarted at 17:38:05 and at 17:49:56.
- **The battery**: 234 passed, 5 failed, 4 skipped, 22 warnings; `deploy exited code=3`. The five: `llama.cpp Embeddings` twice (503 on `/health`, `/v1/embeddings` unreachable), `Hermes - workspace doc`, `Service Sanity CPU` (llama-chat 200 %), and `Hydra jobsets`: the three SystemNix jobsets fail on the lock audit of the pushed master (`flake.lock infra-follows audit failed: go-nix-helpers_6 at input path pink-ribbon/docs-gates/erraudit/go-nix-helpers locks its own treefmt-nix deep copy`). origin and the Forgejo mirror both stand at `e09ea0012` (08:21), 65 commits behind local HEAD, whose audit passes (the proof above evaluated the whole host); that the failing evaluation fetched that commit is an inference from the mirror's ref. None of the five is ai-meter's.
- **The routing**: lines 215 to 217 of the live crushrc (`provider add gemini|synthetic|zai --base-url "http://127.0.0.1:8107/v1/<upstream>" --api-key "$(cat /run/ai-meter-keys/crush)" --disable false`).
- **The table**: 29 rows in `/run/secrets/rendered/ai-meter-config` (3835 bytes, `ai-meter` 0400), 28 priced; `infinite:small:vision` is the 0/0/0 record.
- **The call**: see the header. A second cost series of that upstream, `model="hf:deepseek-ai/DeepSeek-V4.1-Flash-1017"` at 4.14e-05, is yesterday's proxy-path proof (37 prompt and 16 completion tokens at 07:58, ledger time in UTC), restated at the restart at its catalog price.
- **The complaint's own case, in the ledger**: a crush session started after the switch ran `hf:deepseek-ai/DeepSeek-V4.1-Flash-1214` from 19:52; by 20:49 the proxy held 32 calls of it with 2,816,066 prompt and 19,115 completion tokens (and 8 streams cancelled before their usage block), beside the two rows of the proof call. That is the traffic the five weeks' census found nowhere in the proxy.
- **What is still direct**: every crush session alive since before 17:38 (66 of 74 at 20:25), and every provider without an upstream (`kimi-coding`, `hyper`, `mimo`).

## f. Follow-ups

Harvested into `docs/todo/ai-stack.md` (library rows; none in the queue):

- row 189 `[decision]`, corrected today: `syn:large:text` carries a list price in the snapshot (input $0.60, output $1.20, cache hit $0.03 per million), so the earlier note that priced it at nothing was wrong.
- row 235 `[decision]`: must every enabled crush provider ride the proxy.
- `[watch]`: read the four spend panels under load and the restated all-time figure.
- `[blocked:user]`: end or restart the crush sessions that predate generation 1080.
- `[watch]`: once the last of them ended, count crush's synthetic turns after 17:38 in the session stores and compare with the proxy's series.

Deliberately not harvested:

- The Hydra jobsets' lock audit failure belongs to the pushed master and the owner's push window (`docs/todo/pipeline.md` already carries a push-window row); nothing to add until a push shows whether it clears.
- The other four battery failures are named in the deploy log and belong to their services' sessions.

## g. Owner questions

1. **Must every enabled crush provider ride the proxy?** Today the assertion covers the upstreams the proxy hosts; `kimi-coding` (60,651 turns), `hyper` (17,958) and `mimo` (4,027) have no upstream and stay unmetered. Option A: the module reads the crushrc's enabled provider list at evaluation and refuses a provider that is neither routed nor declared direct. Option B: keep the census as a check by hand. I recommend A; it is the same assertion one level wider.
2. **Is the catalog's list price the reference price?** The table no longer waits for a hand-verified row: a wrong price is a catwalk bug, and until catwalk moves, a host price replaces one field (`services.ai-meter.costs.<model>.<field>`, live in that form from the next deploy). The three hand-verified rows equal the catalog's records.
3. **The 66 old sessions.** Each keeps the direct route until it restarts. Restarting them is yours; nothing in the tree can do it.

## h. Self-review

- **Answered**: the question asked why models needed a manual row and why DeepSeek through synthetic was not tracked; both causes are named with evidence, both are closed on master, and the routing one is proven live by a call through the real path with a cost that matches the catalog to the digit.
- **Not overclaimed**: the per-field host price is called in tree, not live; the old sessions are named as still direct; the census is called counted, not priced; the Hydra attribution carries its inference.
- **A slip of this session**: the runbook claimed the per-field behaviour eleven hours before the module of the main tree had it. It is corrected, and the lesson is recorded.
- **Found late**: the 2026-12-03 report had diagnosed both causes and proposed the row; the todo gate listed it as unharvested on the evening of the second day, not the status-report pre-read at the start. It is cited above and annotated.
- **What I would check next**: the first crush session restarted after generation 1080 that uses DeepSeek heavily, in the dashboard's `Spend Rate by Model` under `syn:small:text` and `hf:deepseek-ai/DeepSeek-V4.1-Flash-1017`.
