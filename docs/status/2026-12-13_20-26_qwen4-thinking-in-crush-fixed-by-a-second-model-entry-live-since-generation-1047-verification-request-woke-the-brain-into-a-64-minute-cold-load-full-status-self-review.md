# Status 2026-12-13 20:26 CET: Qwen4 can think in crush through a second model entry (live since generation 1047); my verification request then woke the brain into a 64-minute cold load

**Scope line.** This report covers one session: the request "make sure thinking is possible for Qwen4", clarified to `qwen4-35b-a3b-uncensored` through crush, from its first measurement to the deployed state, plus what the session noticed on the way. It describes HEAD `d3302c474` (`git rev-parse --short HEAD`, 20:27). Evidence that is not in the tree sits in `~/.cache/llama-chat-thinking/` (a cache directory, not durable) and is named per claim.

**Verified at report time (20:26 to 20:31):**

- Live crushrc: `readlink -f ~/.config/crush/crushrc` is `/nix/store/h5jgrvmkyzjxiwgxmgaw5rbnvfy07w7p-hm_crushcrushrc`; `grep -c llama-chat-thinking` on it prints 4 (20:27).
- `bash scripts/crush-rc-test.sh --expect-model llama-chat-thinking/qwen4-35b-a3b-uncensored --expect-live llama-chat-thinking --expect-model llama-chat/qwen4-35b-a3b-uncensored --expect-live llama-chat`: rc 0 at 20:28:53; both lenses listed, both providers configured (`rc-test-report.log`).
- `nix build '.#checks.x86_64-linux.llama-chat-accelerator' --no-link`: rc 0 at `d3302c474`, 16 s, 20:29:09 (`check-report.log`).
- Anchors of the running system: `/run/current-system` is `/nix/store/dkk65zclkxfhrlacb5kyfkig4dp1g9z3-nixos-system-evo-x2-27.05.20261209.a349d4b`, the target of `system-1047-link` (profile written 16:55:50). `/var/log/systemnix-deploys/2026-12-13_16-34-22.log` carries `✓ Boot-entry anchored` and `deploy exited code=0 at 2026-12-13 17:07:10 after 1968s`.
- Brain: `curl -s 127.0.0.1:8851/v1/models` answers `sleeping` for `qwen4-35b-a3b-uncensored` (20:27:42; child pid 1242721, RSS 0.4 GB).
- Guard: 45 IO-PAUSE trips between 11:16:41 and 20:28:05 (`journalctl -u memory-emergency-guard --since '2026-12-13 11:00'`), 16 of them in the hour after the deploy; io PSI some avg60 40 % at 20:27.
- One failed system unit at 20:28: `pim-sync.service` (`Result=exit-code`, `ExecMainStatus=1`, last state change 20:23:27). No failed user unit.

**Verified earlier in the session (artifact named, not re-run):**

- What each request signal does, measured on the then running generation 1046 against the live router (10:49 to 11:29): `models.json`, `props.json`, `template.jinja`, `body_A…E.json`, `resp_A.json`, `resp_C.json`, `resp_D.json`, `resp_E.json`. Result: the table in `docs/services/llama-chat.md` "Thinking".
- crush v1.0.0 source read and wire captures from rc lines (11:29 to 14:10): `src/` (the checkout), `cap/` (`plain`, `think`, `toggleable`, `always`, `eff_high`, `eff_xhigh`, `toggle_low`, `L1*`, `L2*`, `r_*`).
- Five server defaults on a scratch server with the brain's own template (14:13 to 14:18): `render-141346`, `render-141410`, `render-141416`, `scratch/`.
- From crush itself (14:16 and 15:05): `cap/e2e-141435`, `cap/e2e_crush_think`, `cap/e2e_crush_plain`, `cap/e2e_final_think`, `cap/e2e_final_plain`. Read from crush's session store: a `reasoning` part in the assistant message of every thinking run, none in any plain run.
- The candidate rc loaded in the real binary (15:04, `rc-test.log`); the rc files of kaby and broadwell build and carry no llama-chat line (15:13, `rc-other-hosts.log`).
- `llamathink` negative legs: 8 of 8 at 15:37 (`llamathink-neg-153207.log`).
- Deployed file equal to the proven candidate: `cmp` of the live rc against `/nix/store/h5jgrvmk…-hm_crushcrushrc` printed nothing (16:53); rc test on the live file rc 0 (16:59, `rc-test-live.log`).

**NOT verified here:**

- No answer through the lens on generation 1047. The brain was asleep when I tried; my request woke it into a cold load that the IO storm starved, and every request of mine was cancelled (d.1). The proof on 1047 is the byte-identity of the deployed file plus the load test, not a fresh answer.
- `xhigh` never generated anything (rendered and captured on the wire only). `low` generated once through the plain API (shorter reasoning), never through crush.
- The interactive TUI was never driven: no picker opened, no thinking block seen. `crush models` and headless `crush run` only.
- The cost of a thinking turn (time, output tokens, how long the one slot is held) was not measured.
- The other Qwen4 consumers (InboxClean, paperless-triage and the rest) were neither changed nor tested; the clarified scope was crush.
- The 16:34 deploy was fired by another session. Its battery, build and tail were read from its log, not supervised.
- The smoke FAILs of that deploy (d.6) were re-read as unit state only. The sshd load and the polkit slot were not diagnosed.
- The last `llamathink` run (15:37) predates two later edits to `llama-chat.nix` and `llama-chat.md`: an option description and the assertion's message (it now prints `[] (empty)` for an empty list). Neither is read by the check; the check was green again at 20:29 on the final tree.

## Timeline

| Time (CET) | Event |
| --- | --- |
| 10:49 to 11:29 | Baseline on generation 1046: router listing, child `/props`, the brain's template, five request shapes through the real client path |
| 11:29 to 14:10 | crush v1.0.0 source and wire captures: a thinking field goes out only for a model record that declares reasoning levels |
| 14:13 to 14:18 | Render matrix and five server defaults on a scratch server |
| 14:16 | First proof from crush's own store: a `reasoning` part with levels on the record, none without |
| 14:21 to 14:48 | In tree: the renderer `modules/nixos/services/_llama-chat-crush.nix`, the lens lines in `platforms/nixos/users/home.nix`, the options and assertion in `llama-chat.nix`, the pins |
| 14:40 to 15:37 | `llamathink` negative legs, six runs; the run at 15:09 failed one leg on a marker I had imagined (d.2); 8 of 8 from 15:25 |
| 15:04 to 15:13 | Candidate rc load test; kaby and broadwell rc regression |
| 15:05 | Final pair from crush: reasoning part through the lens, none through the plain lens (`cap/e2e_final_*`) |
| 11:16 to 16:33 | Deploy gate shut by guard trips; the last trip before the window was 15:33:50 |
| 16:34:22 | Another session's deploy starts (its log `2026-12-13_16-34-22.log`) |
| 16:35:50 | My wrapper `deploy-when-quiescent.sh --fire` starts polling (d.3) |
| 16:40:24 | My wrapper fires `nix run .#deploy`; I stop it at about 16:40:27 because the other deploy holds the lock |
| 16:54 to 16:55 | Generation 1047 activated (exit 4 on `pim-sync`, see d.5); profile written 16:55:50 |
| 16:57:44 | The brain goes to sleep (idle for 60 minutes) |
| 16:59 | Live rc test passes |
| 17:00 to 17:21 | My live runs wake the brain at 17:03:28; the cold load crawls; six waiting requests cancelled; I stop my runs at 17:21 |
| 17:07:10 | The other session's deploy ends, rc 0 after 1968 s, four smoke FAILs (d.6) |
| 17:29 | The session is cut for length; the report and its harvest wait three hours |
| 18:07:28 | The cold load is complete: 64 minutes. Nothing was served |
| 19:07:30 | The brain sleeps again, unused |
| 20:26 | This report |

## a) FULLY DONE

| What | Evidence |
| --- | --- |
| Root cause found and written down: the brain can think, the switch is per request, the server default (thinking off) wins over the standard `reasoning_effort` field alone, and crush sends that field only for a record with reasoning levels | `docs/services/llama-chat.md` "Thinking" (two tables: request signals, five server defaults); artifacts `resp_*.json`, `scratch/`, `render-*` |
| The thinking lens: `llama-chat-thinking/qwen4-35b-a3b-uncensored`, always reasoning, default effort `high`, direct and through ai-meter | Live rc names it four times; rc test at 20:28:53 rc 0; renderer `modules/nixos/services/_llama-chat-crush.nix`, lines in `platforms/nixos/users/home.nix` |
| The plain lens unchanged: `llama-chat/<alias>` never thinks; its rc lines are byte-identical to what they replaced | Pinned by the `plain-lens-thinks` leg and `crushLensCheck` in `tests/test-llama-chat-accelerator.nix`; check rc 0 at `d3302c474` |
| Options `services.llama-chat.reasoningEfforts` and `reasoningEffort` with an assertion (the lens's effort must be one of the levels, the list must not be empty) | `modules/nixos/services/llama-chat.nix`; both eval legs of `llamathink` throw the audit marker (`llamathink-neg-153207.log`) |
| Deployed | Generation 1047: profile, running system and boot entry agree (scope line); `CHANGELOG.md` entry at line 9 says so |
| Proven from crush's own store, not from an answer's text | `cap/e2e_final_think` has a `reasoning` part, `cap/e2e_final_plain` has none; the deployed rc is that candidate (`cmp`) |
| Negative legs | `CASES=llamathink`: 8 of 8 (5 render mutations, 2 eval assertions, 1 control) |
| Other hosts unaffected | kaby and broadwell rc files build with 0 llama-chat lines (`rc-other-hosts.log`) |
| Docs | Runbook "Thinking" and "Consumers"; `docs/services/crush.md` (thinking is wired by the model record); `docs/DOMAIN_LANGUAGE.md` lines 133 to 136 (llama-chat, plain lens, thinking lens, effort level); `FEATURES.md` line 125; `AGENTS.md` line 258; `CHANGELOG.md` line 9 |
| Todo rows | `docs/todo/ai-stack.md` row 36 (`[decision]`, the standard field alone), the `[watch]` row 33 annotated; `docs/todo/upstream.md` row 463 carries the note that `model add` has taken levels since v1.0.0 |
| Hygiene | The key copy `hdr` was trashed at 17:31; `grep -rIl 'Bearer …\|Authorization: '` over the cache directory (without the source checkout) finds nothing (20:27) |

## b) PARTIALLY DONE

1. **A fresh answer through the lens on generation 1047.** Works: the deployed rc is the proven file and loads. Open: one warm generation. Blocker: the brain sleeps by design and a request wakes a 43.65 GB load; the box was in a storm. Effort: S (one `crush run`, about one minute on a loaded brain).
2. **Effort levels.** Works: `high` end to end through crush; `low` rendered and generated once on the plain API; `xhigh` rendered and captured on the wire. Open: a generation at `low` and `xhigh`. Effort: S.
3. **Interactive TUI.** Works: `crush models` lists the lens, headless `crush run` reasons. Open: the picker entry as the user sees it, and the thinking block in the transcript view. Effort: S to M (needs a real terminal).
4. **The negative legs on the final tree.** Works: 8 of 8 at 15:37 and the check again at 20:29. Open: two later edits (an option description, the assertion message) were not re-run through the harness; they are text the check does not read. Effort: S (one 9-minute run).

## c) NOT STARTED

1. Thinking for the other Qwen4 consumers (InboxClean, paperless-triage, the title and commit turns). Not started because the scope was crush and the choice is the owner's (g, question 2).
2. Making the standard `reasoning_effort` field alone turn thinking on. Options are in `docs/todo/ai-stack.md` row 36; nothing done.
3. Moving the server default from `--chat-template-kwargs {"enable_thinking":false}` to `--reasoning off` (llama.cpp 1.1.1 logs a deprecation line on every start). Watch row 33, untouched.
4. A pin of the Nix level list against the brain's live template (e.5).
5. The cost measurement of a thinking turn.
6. This report at the end of the work. It was written only when asked, three hours after the session was cut.

## d) TOTALLY FUCKED UP

1. **My verification took the brain out of service for over an hour (mine).** The brain slept at 16:57:44. My live run at about 17:00 woke it at 17:03:28, two minutes after the deploy's activation had started the day's worst storm hour (16 IO-PAUSE trips between 17:00 and 18:00). The cold load took 64 minutes (17:03:28 to 18:07:28, RSS rising about 5 MB/s against a 43.65 GB file, io PSI some avg60 between 40 and 75 %). Five `request cancelled while waiting for model` lines (17:10, 17:15, 17:20, 17:21, 17:23) and one dropped connection (17:05): five fit my two runs, the 17:23 one is not attributed. Nothing was served; the brain slept again at 19:07:30. Severity: medium; any consumer asking in that window got the meter's refusal. Root cause: on-demand design plus a request sent without reading the brain's state or the pressure. Mitigation: none applied; I did not restart the unit and it recovered by itself. The change I was verifying was already proven by byte-identity, so the request bought nothing.
2. **A negative leg whose marker I wrote from imagination (mine, caught).** `lens-no-levels` expected `([])`; `toString []` prints an empty string, so the assertion fired but its message said `()`. The 15:09 run read 7 of 8. Fixed at 15:19 (the message prints `[] (empty)`); 8 of 8 from 15:25.
3. **A deploy race I created (mine, no damage).** My wrapper fired `nix run .#deploy` at 16:40:24 while another session's deploy (started 16:34:22) held the lock. I had read "no holder" at 16:30:59, nine and a half minutes before. I stopped mine about three seconds later; no second battery started (no second deploy log).
4. **Session length (mine).** About 50 minutes of five-minute polling for the gate, three full nine-minute harness runs, then the live runs. The session was cut at 17:29; the report and its harvest slipped three hours.
5. **`pim-sync.service` fails on every start since the activation (not mine).** `Failed to start pim-sync` at 16:54:41 put the deploy on its exit-4 path (nh skipped the boot entry; deploy.sh anchored it). Still `failed`, exit 1, at 20:23:27. New row in `docs/todo/services.md`.
6. **Four smoke FAILs of the 1047 deploy at 17:07 (not mine).** Bank-Sync: `:8097` unreachable and 502 (active again since 18:13). Desktop: "polkit agent slot UNOWNED, GUI auth dead": at 20:28:33 `NameHasOwner org.freedesktop.PolicyKit1.AuthenticationAgent` on the session bus still answered `false` while `dms.service` is active. sshd: `238%CPU` at 17:07, and 153,760 CPU-seconds since 2026-12-12 22:03:30, which is 1.9 cores on average over 22.4 hours, cause not looked for. clickhouse: 1,758 journal lines per minute at 17:07 (4 lines in the ten minutes before 20:28).
7. **A post-deploy check that has never run (not mine).** "Crush - live rc matrix and wire capture" prints its SKIP on both deploys since it was added (`2026-12-13_01-54-04.log`, `2026-12-13_16-34-22.log`): `scripts/post-deploy-check.sh:3080` builds the checkout path from the script's own store directory, which never resolves. New row in `docs/todo/pipeline.md`.
8. **The deploy gate was shut most of the working day (context).** 45 guard trips between 11:16:41 and 20:28:05. The first trip-free hour ended at 16:33:50; the deploy that landed took 33 minutes.

## Self-review: what I forgot, what was worse than it needed to be, what is still open

**What I forgot**

- To read the brain's state before the final request. The router's listing is free and loads nothing; I did not look.
- To re-read the deploy lock holder right before my wrapper fired. I relied on a nine-minute-old reading.
- `xhigh` as a real generation, and the TUI. I proved the path I could prove headlessly and called the rest "done" in my head.
- The report. The house rule is that a session harvests its follow-ups when it writes its report; I wrote none until asked.
- My own checklist named `docs/services/secrets.md` as edited. It was not, and did not need to be.

**What I could have done better**

- Take the marker for the empty-levels leg from the mutated eval's real output, the way I take every other "tool X says Y" claim.
- Write no claim ahead of its evidence. Three were corrected the same session: the 400 for all three non-levels (only `medium` was probed), a `--model` flag on the interactive binary (it has none), and the marker above.
- Re-run only the changed leg first. Three full harness runs cost 27 minutes; one manual eval of the mutated case would have caught the marker in two.
- Stop waiting at the gate after about fifteen minutes and hand over with one command, instead of polling for fifty.
- Compare resolved paths for the anchor check. At 20:27 `readlink` of the profile against `/run/current-system` said "mismatch"; the resolved target was the same store path. It would have been a false alarm in this report.

**What I could still improve**

- Everything in b) and c): the warm generation, low and xhigh, the TUI, the cost measurement.
- The split brain in e.5: the levels live in the Nix option, in two test files and in the model's template. Only literal pins hold them together.
- Nothing was removed that was useful. No ghost system was created: the lens is rendered, deployed and listed.

## e) WHAT WE SHOULD IMPROVE

1. **A request to an on-demand brain is a load.** Rule added to `AGENTS.md`: read `status.value` and the pressure first; when the brain sleeps or loads and the box is under IO pressure, do not send, prove by identity. Impact: today 64 minutes of brain time for nothing.
2. **Negative-leg markers come from observed output.** A marker typed from the assertion's source text is a guess about how Nix prints a value. Impact: one red leg in a run, nine minutes per retry.
3. **A leg-level filter for the harness.** `CASES=group` is the smallest unit today; a single changed leg costs the whole group.
4. **Hand over instead of polling.** When an environmental gate has no opening in sight, a report with the exact next command is worth more than an hour of sleeps, and it keeps the session short enough not to be cut.
5. **Pin the levels against the live template.** `services.llama-chat.reasoningEfforts`, the literal pins in `tests/test-llama-chat-accelerator.nix` and `scripts/negative-test-lints.sh`, and the levels compiled into the GGUF's chat template are three copies of one fact. A llama.cpp bump or a brain change that moves the template makes every thinking request an HTTP 400 with nothing red at eval. The child's `/props` lists what it really renders.
6. **Verification that costs production.** "Prove the delivering layer" needs a stated exception for on-demand resources: byte-identity of the deployed store path is a proof; a fresh request is not required and can be harmful.
7. **A deploy gate that opens for one hour a day** (d.8) turns every deploy into a race between sessions. The gate protects against freezes and stays; what is missing is a queue: one session fires, the others read its log.
8. **Tests.** Good: eight negative legs and one check on one option pair. Missing: anything that would notice a template change (e.5), and any test of what the user sees (the TUI).

## f) Things to get done next

Ranked by impact. "Tracked at" is where the item lives after this report; nothing went into the queue `TODO_LIST.md` because the queue is 36 rows over its ratchet cap (intake rule in its header).

| # | Task | Impact | Effort | Category | Tracked at |
| --- | --- | --- | --- | --- | --- |
| 1 | Owner: thinking defaults beyond the lens (plain lens, InboxClean, paperless-triage, title and commit turns) | High | S | Decision | New `[decision]` row in `docs/todo/ai-stack.md` (g, question 2) |
| 2 | Owner: cold starts of the 43.65 GB brain (pre-warm, longer idle time, or refuse a wake under IO pressure) | High | S | Decision | Data point 2026-12-13 on `docs/todo/ai-stack.md` row 35 (g, question 3) |
| 3 | Finish the lens verification: interactive TUI, a generation at low and at xhigh, on the loaded brain | High | S | Quality | New `[ready]` row in `docs/todo/ai-stack.md` |
| 4 | Pin `reasoningEfforts` against the brain's live template (`/props`), pre-deploy or post-deploy | High | M | Quality | New `[ready]` row in `docs/todo/ai-stack.md` |
| 5 | Fix the checkout default of the post-deploy crush check, or drop the leg | Medium | S | Bug | New `[ready]` row in `docs/todo/pipeline.md` |
| 6 | Triage `pim-sync.service` failing since 16:54:41 | Medium | S | Bug | New `[ready]` row in `docs/todo/services.md` |
| 7 | Identify the sshd load (1.9 cores on average for 22 hours) | Medium | M | Bug | New `[ready]` row in `docs/todo/stability.md` |
| 8 | Polkit agent slot unowned since at least 17:07 (GUI auth dead) | Medium | S | Bug | Data point on `docs/todo/desktop.md` row 68 |
| 9 | Measure a thinking turn per effort level: time to first token, total time, output tokens, slot hold time | Medium | M | Quality | New `[ready]` row in `docs/todo/ai-stack.md` |
| 10 | Decide whether the standard `reasoning_effort` field alone should turn thinking on | Medium | S | Decision | Exists: `docs/todo/ai-stack.md` row 36 |
| 11 | File the crush upstream issue: session `--think` and `--reasoning-effort` are ignored for a level-less record on the llamacpp path | Medium | S | Upstream | New `[blocked:user]` row in `docs/todo/upstream.md` |
| 12 | Move the server default to `--reasoning off` when llama.cpp removes the kwargs | Low | S | Cleanup | Exists: `docs/todo/ai-stack.md` row 33 |
| 13 | Owner rule: may an agent restart `llama-chat` when a cold load starves in a storm? | Medium | S | Decision | In the AGENTS.md bullet, unanswered (g, question 3) |
| 14 | Run the `llamathink` group once more on the final tree (two text-only edits since the last run) | Low | S | Quality | Not harvested: one command, next session in that file |
| 15 | Trash `~/.cache/llama-chat-thinking/` (crush source checkout, captures, isolated configs) once this report has been read | Low | S | Cleanup | Not harvested: cache directory, no secrets in it |
| 16 | crush-config docs: `model add` has taken levels since v1.0.0 | Low | S | Documentation | Exists: note on `docs/todo/upstream.md` row 463 |
| 17 | A one-command thinking probe (`/apply-template` render matrix) as a script | Low | M | Quality | Not harvested: ROADMAP fuel |
| 18 | Leg-level filter for `scripts/negative-test-lints.sh` | Low | M | Quality | Not harvested: ROADMAP fuel |
| 19 | A deploy queue between sessions (one fires, the rest read its log) | Medium | M | Process | Not harvested: needs an owner view first (e.7) |
| 20 | Session rule: stop polling a shut gate after about 15 minutes and hand over | Low | S | Process | Part of the AGENTS.md bullet (e.1, e.4) |

Items 14 to 20 are deliberately not in a library: each is either one command, cache cleanup, or an idea that has no owner yet.

## g) Questions

1. **Thinking defaults:** the plain lens `llama-chat/<alias>` never thinks and still carries the commit daemon and every budget-bound turn; InboxClean, paperless-triage and the rest never reason either. Keep that split, or should named consumers reason at a named level? I cannot weigh your latency and token budget on the one shared slot; the cost side is unmeasured (f.9).
2. **Cold starts:** today a wake cost 64 minutes in a storm and then served nobody. Is the on-demand posture (sleep after 60 idle minutes) still what you want, or should Qwen4 be kept warm while the box is calm, at the price of about 30 to 45 GiB of RAM held? This is item 5 of `docs/todo/ai-stack.md` row 35, asked again with today's number.
3. **Agent authority:** when a cold load is starved in a storm, may an agent restart `llama-chat` itself, or must it leave the unit alone and report? Today I left it; it recovered by itself after 64 minutes.

## Harvest

- New library rows: `docs/todo/ai-stack.md` (four: the defaults decision, the remaining lens verification, the cost measurement, the live-template pin), `docs/todo/pipeline.md` (the skipped crush check), `docs/todo/services.md` (`pim-sync`), `docs/todo/stability.md` (the sshd load), `docs/todo/upstream.md` (the crush issue).
- Data points on existing rows: `docs/todo/ai-stack.md` row 35 (the 64-minute cold load), `docs/todo/desktop.md` row 68 (the polkit slot), `docs/todo/stability.md` row 20 (45 trips in one day).
- `AGENTS.md`: one bullet, a request to an on-demand brain is a load. `docs/services/llama-chat.md` "Operations": the same rule in one sentence.
- Queue `TODO_LIST.md`: nothing added, by the intake rule (36 over the cap). The three `[ready]` rows above are promotable one-liners once rows close.

## Close-out 2026-12-14: the follow-ups of §f, executed

The same session, resumed at 22:40 on 2026-12-13 and cut twice more for
length (about 01:10 and 01:30 on 2026-12-14); finished at 02:30 on 2026-12-14. State read
live on generation 1048: another session's deploy started 23:46:20, profile
and running system agree, "Boot-entry anchored" is in its log, and its
post-deploy battery finished at 01:33:36 with the three PASS lines this
close-out was waiting for (items 4 and 5).

| # | Item of §f | Outcome | Evidence |
| --- | --- | --- | --- |
| 3 | Lens verification: TUI, generation at low and xhigh | **Done.** The picker of crush v1.0.0 on the deployed `crushrc` lists `llama-chat-thinking — Local llama.cpp (qwen4-35b-a3b-uncensored, thinking)`; one turn shows the reasoning as a block with "Thought for 8s" above the answer 22. Through the real client path at every level, brain `loaded`: `low` and `xhigh` return `reasoning_content` then 22 where the plain lens answers 9. | `~/.cache/llama-chat-thinking/tui-thinking-turn.txt`; ten streamed legs in `~/.cache/llama-chat-thinking/levels/`; `docs/services/llama-chat.md` "What a thinking turn costs, per effort level" |
| 4 | Pin `reasoningEfforts` against the brain's template | **Done and proven in a deploy.** Post-deploy §14 leg 5 reads the record levels of the deployed `crushrc` and the levels the template accepts from the file the running unit's preset names; no endpoint, so it cannot wake the brain. The 23:46 deploy's battery (finished 01:33:36) printed `PASS llama-chat thinking levels - qwen4-35b-a3b-uncensored: levels low,high,xhigh and default high are accepted by the brain's chat template`. In tree since 02:15, live with the next deploy: the errexit guard (below). | `scripts/lib/llama-chat-catalogue.sh`, `scripts/test-llama-chat-catalogue.sh` (27 of 27; 18 new legs, under errexit as the battery runs), seven mutations each red, `checks.x86_64-linux.llama-chat-catalogue-selftest` builds. The first version had the bug the seventh mutation pins: an unguarded read of the template aborted the battery under errexit instead of printing its FAIL |
| 5 | Checkout default of the post-deploy crush legs | **Done and proven in a deploy.** The chain is `$CRUSH_CONFIG_SRC`, the sibling checkout, `$HOME/projects/crush-config`. Both legs passed by hand against the live rc, and the 23:46 deploy's battery printed `PASS Crush - live rc matrix OK: OK: 139 live-rc checks passed on crush v1.0.0` and `PASS Crush - wire: glm-5.3-flash sends thinking enabled at effort max`: their first run ever. | "OK: 139 live-rc checks passed on crush v1.0.0" (4 s); "WIRE-CAPTURE … thinking=enabled reasoning_effort=max"; the battery app builds under the strict shellcheck |
| 6 | Triage `pim-sync.service` | **Done, premise corrected.** It has failed on every run since 2026-12-06 07:38:30 (revoked Google grants, the owner gate of the runbook), not since 16:54:41; that failure was the switch transaction starting the oneshot. The activation half is fixed in tree: the service is no longer wanted by `multi-user.target`. | `journalctl -u pim-sync` (about 10 failed runs an hour); eval: `wantedBy` of the service `[]`, of the timer `["timers.target"]` |
| 7 | sshd load | **Done.** The counter is the cgroup total of the processes of non-interactive SSH sessions. The holder is `gortex daemon start` of the CV project (289 GiB written), left running by another session; 0.21 core over the last 5.5 hours, 158,024 CPU-seconds at 02:00. | `/proc/<pid>/cgroup` of the cgroup's 52 tasks; `docs/todo/stability.md` row |
| 8 | Polkit slot unowned | **Diagnosed further, not fixed.** Two restarts of `dms.service` (21:59:21 by hand, 00:37:56 by the activation) left the slot unowned at 01:55. DMS's "Initialized successfully" line is printed unconditionally. Cause not found. | `docs/services/dms.md` and the `docs/todo/desktop.md` row |
| 9 | Cost of a thinking turn per level | **Done under storm, one sample per cell.** Reasoning rises with the level (a five-seat puzzle: `low` 148 to 884 tokens, `high` 674, `xhigh` 4,096 with no answer in 264 s); a 1024-token cap cuts a `high` turn before its answer; decode 3 to 25 tokens/s. Calm-box numbers do not exist. | the runbook table above; ai-meter's ledger |
| 14 | `llamathink` group once more | **Done.** 8 of 8 on the final tree, run under a user unit (`llamathink-negtest-0213`) so a cut turn cannot kill it | `~/.cache/llama-chat-thinking/negtest-llamathink.log` |
| 15 | Trash the cache directory | The crush source checkout (267 MB) and the scratch trees trashed; the small evidence files named here stay until the owner has read this | `~/.cache/llama-chat-thinking/` |
| 1, 2, 10, 13 | Owner decisions | Unchanged. A cost data point was added to the defaults row (question 1) | `docs/todo/ai-stack.md` |
| 11 | Upstream issue | Not filed, as before (blocked on the owner) | `docs/todo/upstream.md` |
| 12, 16 to 20 | — | Unchanged | §f |

### Corrections to this report

- **Timeline, 16:54.** Generation 1047's activation began about 16:42, when home-manager's part stopped `dms.service` (16:43:33); 16:54:41 is the pim-sync start inside that same transaction and the profile was written at 16:55:50. The pim-sync row's "fails on every start since the generation 1047 activation" was wrong in the same way: the unit has failed on every run since 2026-12-06 07:38:30 (item 6).
- **The plain lens's answer, for the record.** On the sheep prompt of the cost table the plain lens answers 9 (wrong) and writes its working as content; the thinking lens answers 22.

### New findings

1. **A request that waits more than 300 s for the single slot fails as HTTP 502 while the brain is healthy.** ai-meter's ledger for 21:55 to 02:07 CET holds 198 llama-chat requests (all through the crush key): 9 are 502 `upstream_unreachable` ("net/http: timeout awaiting response headers") after 300 to 306 s and 6 are 499 (the client hung up). The brain was `loaded`; the router held the requests in the child's queue. The queue is real: agent sessions ran 33,000 to 114,000-token prompts (163 in-flight minutes inside the hour 22:00 to 23:00), and the TUI turn above waited 9 min 16 s for 8 s of thinking. Row in `docs/todo/ai-stack.md`.
2. **The first version of this section said the 23:46 deploy's battery had been cut. It had not: I read its log 2.5 minutes before it finished.** At 01:31 the log ended inside "System & Desktop Checks" with no `deploy exited` line; at 01:33:36 it ended with `deploy exited code=0 … after 6436s`, and §12 to §28 are all there. A deploy log without its exit line is a log still being written unless no holder is alive (`pgrep -af 'bin/deploy'`); the rule is in AGENTS.md now.
3. **The first version of the new leg could have ended the battery instead of failing.** The battery runs under errexit; an unguarded read of the template returned 1 on a template without levels, which under errexit exits the script before its FAIL line. The fixture harness had run without errexit, so 26 legs were green over it. Since 02:15 the harness runs under errexit, a 27th leg (unit absent) and a seventh mutation pin the guard; in tree, live with the next deploy.
4. **The terminal tool cannot start a shell in a session that lived through a generation switch** ("could not start /run/current-system/sw/bin/fish: no such file or directory", twice, while the path is valid in the tool shell). A TUI is still reachable through a detached tmux pane.

### Still the owner's

- The three questions of §g.
- A re-login on evo-x2 for the polkit slot, or a ruling on the DMS build.
- The pim-sync re-consent (publish the app, `scripts/pim-sync-consent.sh`, then `--reseed`).
- Whether the 300 s upstream header timeout of ai-meter should rise for llama-chat, or the brain's queue should answer 429 earlier.

