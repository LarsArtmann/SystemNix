# ai-meter's price table is crush's catalog and every hosted upstream is ridden by a crush provider: done and live through generations 1080 to 1082, a crush session's DeepSeek calls are metered; what was forgotten, what ran ahead of its code and what is still open (2026-12-23 01:35)

**Date:** 2026-12-23 01:35 CET
**Branch / HEAD:** `master` @ `c1e3e1514` at 01:07 (moving: the auto-commit daemon commits every session's work); tree clean at that read, two lines of mine re-edited at 01:33 (changelog row, one library row)
**Trigger:** the owner's question of 2026-12-21 ("Why do we need to manually add models from Z.ai and synthetic to ai-meter? … I hate that e.g. DeepSeek via synthetic.new did not got tracked at all!") under the standing instruction, and the status request of 2026-12-23 (what did you forget, what could you have done better, what could you still improve)
**Deployed:** by three deploys of other sessions, none by this session: generation 1080 (profile written 2026-12-22 17:46:45), 1081 (22:26), 1082 (2026-12-23 01:29)
**Nothing was pushed. No deploy was started by this session. No worktree, unit or timer of this session is left.**

**The one-line state.** Both causes are closed on master and live: the price table is derived from crush's own catalog (29 rows) and each catalog price yields to one host field; the crushrc's meter guard is rendered from an option that asserts every hosted upstream is ridden by a crush provider. Crush sessions started after the switch put 84 calls on DeepSeek-V4.1-Flash-1214 into the proxy's ledger in seven hours. What remains is rollout (61 of 79 crush processes alive at 01:07 loaded the old crushrc), three owner decisions, and work this session did not start (a recurring census, a battery leg, three runbook notes).

## §a FULLY DONE

1. **The causes, with evidence.** (i) The crushrc's meter guard named `zai` and `gemini` only, so crush's `synthetic` provider kept its direct URL: 55,283 assistant turns from 2026-11-12 to 2026-12-21 in 309 session stores, of which 41,174 on `hf:deepseek-ai/DeepSeek-V4.1-Flash-1017`; the proxy's ledger held 974 calls on that upstream before the change, every one from two CV clients (`cv-tailor` 723, `cv-coaching` 251). (ii) `services.ai-meter.costs` was three hand-typed rows. The same two causes were diagnosed on 2026-12-03 (`docs/status/2026-12-03_11-54_ai-meter-synthetic-deepseek-unmetered-diagnosis-status.md`) and carried as not started; that report carries two annotations since 2026-12-22.
2. **The catalog price table** (`modules/nixos/services/ai-meter.nix`): the rule over the catwalk snapshots of the `crush-config` input, one row per listed model, 29 on evo-x2; the `zai` and `synthetic` snapshots must exist. Committed 2026-12-21 17:29 (`984294403`), live since generation 1080.
3. **The host price, per field** (`lib.mkOverride 1200` on each price): `services.ai-meter.costs.<model>.<field>` replaces that price and keeps the row's other prices and every other row. Module `985ec349d`, test `4658e4098`, two harness legs `a57b472f7`, runbook and library rows `4ed75b79b`, all at 2026-12-22 18:34; in generation 1081 by the date of the tree it was built from (21:56; no artifact distinguishes the two forms).
4. **The routes.** New option `services.ai-meter.crushRoutes` (a crush provider to the upstream it rides; default `zai`, `gemini`, `synthetic`) with three assertions (every hosted upstream is ridden unless named in `unroutedUpstreams`; every route names a hosted upstream; no route renders outside the meter gate). `platforms/nixos/users/home.nix` renders the meter guard's `provider add` lines from it (`dc305dad8`). Live since generation 1080: lines 215 to 217 of the running crushrc.
5. **Proof on the tree.** `CASES=aimeter` of `scripts/negative-test-lints.sh` 24 of 24 on a frozen snapshot (2026-12-22 17:45:28 to 17:51:38), seven legs new. In a clean worktree at `e751c0778` plus the per-field change: evo-x2 evaluates (20:13:34 to 20:18:23, rc 0) with 29 rows, 0 failed assertions, 0 ai-meter warnings, 3 routes, no unrouted upstream; one host price leaves `input` 9 beside the catalog's `output` 4.4 and `cachedInput` 0.26 and every other row; rows per case 29, 29, 30, 29, 29. `ai-meter-vm` green at 20:25:34 (its output's deriver is the derivation the proof named). `ai-meter-spend-promql` rc 0 at 18:13:11.
6. **Proof live.** At 17:58:29 on 2026-12-22 a fresh headless crush session called `synthetic/syn:small:text`: `client="crush",upstream="synthetic"`, 43,200 prompt and 411 completion tokens, `ai_meter_cost_usd_total` 0.0045255, the catalog's price to the digit. The rendered config carries 29 rows (28 priced). The dashboard was updated in SigNoz at 17:38:14 (`OK dashboard updated: systemnix-ai-meter`), and the battery of that deploy read "11 of 11 live dashboards equal their files". By 01:07 on 2026-12-23 the ledger held 87 crush rows on that upstream: 84 on DeepSeek-V4.1-Flash-1214 from sessions started after the switch, 2 of the proof call, 1 of the proof of 2026-12-21.
7. **Docs.** Runbook `docs/services/ai-meter.md` (the table, the routes, the host price, the legs), `docs/DOMAIN_LANGUAGE.md` (`Reference price`, `Restatement`), one `CHANGELOG.md` row (dated through generation 1081 at 01:33), five rows in `docs/todo/ai-stack.md` (189, 235, 236, 237, 238), the report of 2026-12-22 20:55 with its section in `docs/status/README.md`, one lesson in `AGENTS.md`.
8. **Tree gates, run late but run** (clean worktree at `c1e3e1514`, 01:10 to 01:23): `features-drift`, `doc-counts` and `statix` built. `nix fmt --fail-on-change` is a no-op on my four Nix files, shellcheck of the harness is clean at warning severity, dprint is clean on `docs/DOMAIN_LANGUAGE.md`, the status README and my report. The todo gate and the doc link check passed at 21:0x on 2026-12-22.
9. **Cleanup.** Seven worktrees removed, 318 MB of probe copies trashed, evidence (2.6 MB of logs and patches) under `~/.cache/aimeter-catalog/`.

## §b PARTIALLY DONE

1. **The harness on master itself.** 24 of 24 ran on a snapshot at `a9312d931` plus my change. On master the module and the test are byte-identical to that snapshot and the group's 87 case lines are identical, but the fail legs were not re-run there after the lock wave of 2026-12-22; only the clean VM leg was (20:25:34).
2. **The per-field form live.** Generation 1081 was built at 21:56 from the shared tree, whose HEAD at 20:26 already carried `985ec349d`. The store path carries no revision, so this is dated by the tree, not proven by derivation identity.
3. **The rollout.** crush reads its rc once, at start: 61 of 79 crush processes alive at 01:07 on 2026-12-23 began before the switch and keep the direct route. It ends as they end, or when they are restarted (row 237).
4. **The past.** Counted, not priced: the session stores keep no token counts.
5. **The tree checks that are red on master are not mine, and I did not repair them.** `checks.x86_64-linux.nix-import-lint`: three dangling references (`platforms/nixos/broadwell/forgejo-runner.nix:70` to `platforms/nixos/secrets/forgejo-runner-broadwell.yaml`; `platforms/nixos/rpi3/default.nix:363` and `:368` to `platforms/nixos/secrets/netbird-rpi3.yaml`); both files are untracked and not on disk. `checks.x86_64-linux.deadnix`: an unused binding `ports` at `tests/test-overview.nix:31`. They turn the tree checks red (CI, Hydra) and refuse every hand commit that stages one of those files, until their owners repair them.
6. **The formatter gate under its own name was not run.** `checks.x86_64-linux.formatter` does not exist; I did not look up the real name. The three markdown files I edited beside the ones above carry formatter drift that predates my change on 14, 78 and 276 lines (`docs/todo/ai-stack.md`, the runbook, `CHANGELOG.md`; the same counts at `a9312d931`), none on a line of mine.
7. **The dashboard under load.** Each of the four spend queries names 116 selectors (29 models by prompt, completion, cached and reasoning) where three priced models named 12 and an older two-model render in the store names 8; not read under load (row 236).
8. **The report of 2026-12-03.** Its §c items 1 and 2 and its §f items 1 to 4 and 47 are annotated as done; its other §f items were not re-read.
9. **The deploy of 01:03:49.** Another session's; it switched (profile `system-1082` at 01:29) and its battery was running at 01:32 (pre-deploy 156 passed, 0 failed). Its outcome is not read.

## §c NOT STARTED

1. A recurring check that compares crush's session stores with the proxy's ledger, so a route that escapes the gate is found in hours. There is one `[watch]` row for a single census (238).
2. A post-deploy battery leg that reads the live crushrc for one meter line per hosted upstream (today the battery reads ai-meter's two vHosts and the crushrc's header, not its routes).
3. Three runbook notes: sessions load the rc once (rollout); the ledger's `time` is UTC; the cost series after a restart is the replayed ledger.
4. A `Crush route` and `meter guard` entry in `docs/DOMAIN_LANGUAGE.md`.
5. Providers with no upstream (`kimi-coding` 60,651, `hyper` 17,958, `mimo` 4,027 turns): waiting on the owner (row 235).
6. `FEATURES.md`: not read for the ai-meter row (`features-drift` is green, so no claim there is stale by that check's rule).

## §d TOTALLY FUCKED UP

1. **A living document lied for eleven hours, and the wrong form went live.** At 06:55 on 2026-12-22 the runbook of the main tree said one host price keeps the other rows; its module dropped them until 18:34. Generation 1080 (17:46) carries the dropping form. It harms no host today because no host writes a price.
2. **The first form itself.** `lib.mkOptionDefault` around the whole table left 1 row of 29 when a host set one price. I never asked what a host definition does to an option default, and the check I wrote covered the default config only. Found by accident the morning after the port.
3. **Two numbers written from memory into tracked text.** A library row said "87 selectors, three token kinds" (read: 116 and four); corrected at 22:0x. The first draft of the 20:55 report said the proxy had seen "ten requests from one CV client" (read: 974 from two) and explained a cost series as the proxy booking the served model's price (read: the replayed cost of the proof call of the day before); both corrected before the report landed, because the ledger was read and disagreed.
4. **The status-report pre-read did not happen.** The hole was diagnosed on 2026-12-03 with the same two causes and the same fix. I found that report on the second evening, in the todo gate's list of unharvested reports.
5. **A port that was not atomic.** The first batch of the per-field port applied the module and the test and then died on an input file I had not written (`legs-block.txt`); the harness legs, the runbook, the library rows and the changelog followed two minutes later. No harm, and no dry run.
6. **A proof expression with a flat key.** `{ ${"glm-5.4"}.input = 9; }` names one key `glm-5.4.input`; the proof failed once (rc 1) and was rewritten with `costs."glm-5.4".input`.
7. **The tree gates ran after two deploys had carried the change.** The daemon commits with `--no-verify`; `features-drift`, `doc-counts`, `statix`, `deadnix` and `nix-import-lint` first ran on my change at 01:10 on 2026-12-23. They are green where they are mine.
8. **Three interruptions of the session** (2026-12-21 18:06 to 2026-12-22 06:41; about 08:00 to 17:45; twice in the evening, and 22:09 to 01:07). Each resume began with the date, HEAD and the live generation; one unit I "launched" at 18:2x started at 20:13.

## §e WHAT WE SHOULD IMPROVE

1. **An option default that is a table is designed for the host definition first**: the per-field priority, a check with one host row and one new row, from the first commit.
2. **A claim and its code land in one batch.** A sentence about a worktree's module says so, or waits.
3. **Every number in a row or a report comes from a command in the same step.** Three of mine did not; two were wrong.
4. **The pre-read by signature before a diagnosis**: `rg -il '<the error or the symptom>' docs/status/ docs/todo/` costs ten seconds.
5. **Tree gates right after a port**, in a clean worktree, because the daemon will not run them: `features-drift`, `doc-counts`, `statix`, `deadnix`, `nix-import-lint`, the formatter under its real name.
6. **Rollout belongs to the design** when a change touches a file that a long-lived process reads once.
7. **Ports: every input written first, the whole script dry-run, then one batch.**
8. **Proof expressions use the forms the tests use** (an attrpath with a quoted key, never an interpolation followed by a dot).
9. **The red tree checks of other sessions are named the day they appear** (two secret files that were never committed, one unused binding): they turn the tree checks red and refuse any hand commit that stages their files.

## §f NEXT — concrete items

Harvested (library rows of `docs/todo/ai-stack.md`, cited to the report of 2026-12-22 20:55): row 189 (the price of `syn:large:text`, `[decision]`), row 235 (must every enabled crush provider ride the proxy, `[decision]`), row 236 (the spend panels under load, `[watch]`), row 237 (restart the sessions that predate the switch, `[blocked:user]`), row 238 (one census against the ledger, `[watch]`).

Deliberately not harvested into the queue this session: this session closed no queue row, and the queue header's rule is to close at least as many rows as one mints. The items below are the first candidates of the next session, in the order I would take them.

1. Run `CASES=aimeter` on master itself once (24 legs; about six minutes).
2. Write the recurring census as a timer unit with a textfile gauge, or a Gatus endpoint: crush's session stores since the last run against the ledger's `client="crush"` rows per upstream.
3. Add the battery leg: the live crushrc carries one `provider add … --base-url "http://127.0.0.1:8107/v1/<upstream>"` line per hosted upstream, inside the gate.
4. Write the three runbook notes (§c 3) and the two terms of the domain language (§c 4).
5. Read the four spend panels under load (row 236) and decide whether the renderer groups models by price class.
6. Read the outcome of the deploy of 01:03:49 and the first minutes of generation 1082.
7. Prove the per-field form by derivation identity: the derivation of evo-x2 at the commit the 21:56 deploy built from against the running system's deriver.
8. Read the ai-meter row of `FEATURES.md` and add the catalog table and the routes if it lacks them.
9. Re-read the other §f items of the report of 2026-12-03 and give each a verdict.
10. Foreign, for their owners: the two secret files that `platforms/nixos/broadwell/forgejo-runner.nix:70` and `platforms/nixos/rpi3/default.nix:363` and `:368` reference and that exist nowhere; the unused binding `ports` of `tests/test-overview.nix:31`; the Hydra jobsets that fail on the lock audit of the pushed master (`e09ea0012`, 65 commits behind local at 20:3x on 2026-12-22).
11. Noticed, not acted on: the proxy replays a ledger of 468 MB and 1.48 million lines at every start (54 s on 2026-12-22 17:49:56 to 17:50:54; the battery warns of 577 passes of its memory high watermark).
12. After the next deploy that touches ai-meter: re-date the changelog row and the runbook.

## §g QUESTIONS ONLY THE OWNER CAN ANSWER

1. **Must every enabled crush provider ride the proxy?** `kimi-coding` (60,651 turns), `hyper` (17,958) and `mimo` (4,027) have no upstream. Hosting them means an upstream and a route each; refusing them means the module reads the crushrc's enabled provider list and fails the evaluation on a provider that is neither routed nor declared direct. I recommend the second, with the first for whichever of the three you want metered.
2. **Is the catalog's list price the reference price of a router alias?** `syn:small:text` is booked at its own list price ($0.10 and $0.50 per million) while synthetic.new serves whatever model stands behind it; on 2026-12-22 that was DeepSeek at $0.60 and $1.20. Metering by the requested id is what the proxy does today; whether that is the figure you want is an accounting decision.
3. **Who restarts the 61 crush sessions that predate the switch?** They include your terminals and other sessions' agents; restarting them from here would cut their work.

## Evidence appendix (commands, privilege, windows)

| #  | Read                                                                                                                                  | Privilege  | Window                              | Result                                                                              |
| -- | ------------------------------------------------------------------------------------------------------------------------------------- | ---------- | ----------------------------------- | ----------------------------------------------------------------------------------- |
| 1  | `date`; `git rev-parse HEAD`; `git status --short`; the newest `system-N-link` against `readlink /run/current-system`                 | user       | every resume, last 2026-12-23 01:07 | `c1e3e1514`, clean, `system-1081-link` at 01:07, `system-1082-link` at 01:32        |
| 2  | `grep -c 'provider add synthetic --base-url "http://127.0.0.1:8107/v1/synthetic"' ~/.config/crush/crushrc`                            | user       | 2026-12-22 22:09                    | 1                                                                                   |
| 3  | `sudo -n cat /run/secrets/rendered/ai-meter-config \| jq` (names and counts only)                                                     | sudo       | 2026-12-22 17:5x                    | 29 rows, 28 priced, 5 upstreams, 10 clients                                         |
| 4  | `curl :8108/metrics`                                                                                                                  | user       | 2026-12-22 17:58                    | `client="crush",upstream="synthetic"`: 2 requests, 43,200 and 411 tokens, 0.0045255 |
| 5  | `sudo -n jq` over `/var/lib/ai-meter/usage.jsonl` (selected fields)                                                                   | sudo       | 2026-12-22 20:49, 2026-12-23 01:07  | crush rows on `synthetic`: 35, then 87 (84 on `-1214`)                              |
| 6  | `journalctl --user -u aimeter-harness-5`, `-u aimeter-proof-7`, `-u aimeter-vm-proof-8`                                               | user       | 2026-12-22 17:45 to 20:25           | 24 of 24; rc 0; the VM output path and its deriver                                  |
| 7  | `nix build --keep-going` of `features-drift`, `doc-counts`, `statix`, `deadnix`, `nix-import-lint` in a clean worktree at `c1e3e1514` | user       | 2026-12-23 01:10 to 01:23           | three built, two failed on findings in files of other sessions                      |
| 8  | `git ls-files`, `test -e`, `git check-ignore` for the two secret files                                                                | user       | 2026-12-23 01:2x                    | untracked, absent, ignored                                                          |
| 9  | `ps -o lstart= -p` over `pgrep -x crush`                                                                                              | user       | 2026-12-23 01:07                    | 79 processes, 61 started before 2026-12-22 17:38                                    |
| 10 | `psql` over Hydra's `jobsets.errormsg`; `git ls-remote` to origin and the Forgejo mirror                                              | sudo; user | 2026-12-22 18:2x, 20:3x             | the lock audit's message on three jobsets; both remotes at `e09ea0012`              |

Not read, by the instruction to report only on this session's run: the three providers without an upstream beyond their turn counts; the seven battery failures of the 21:56 deploy (the five of the 17:24 deploy are named in section e of the report of 20:55) beyond their names.
