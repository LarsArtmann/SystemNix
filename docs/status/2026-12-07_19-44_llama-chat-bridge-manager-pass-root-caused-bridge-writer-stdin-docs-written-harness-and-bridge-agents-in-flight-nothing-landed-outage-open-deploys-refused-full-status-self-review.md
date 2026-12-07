# llama-chat bridge, manager pass: the bridge's own relay bug is root-caused, two docs are written, the harness and the bridge fixes are still inside two running subagents; nothing is landed, the outage is open, six deploys since 18:00 did not switch

**Session window:** 2026-12-07 17:03 → 19:44 CET (manager session, owner prompt: "get this all done … You are the manager, not a worker. Dispatch (via Z.ai ONLY) … one item per prompt").
**Authoring state:** shared tree HEAD `746f8f019` at 19:44 (`e12ecc03a` at 19:35); live generation `system-1041-link`; no deploy holder at 19:37; detached worktree `~/.cache/llama-fix/wt` at `8e8b1f816`, carrying every change of this session uncommitted.
**HARVEST:** no new queue rows. The chain already has owner rows (`docs/todo/ai-stack.md:212` `[ready]`, queue twin `TODO_LIST.md:4150`); §f items 1 to 12 are execution steps of that row and close with it, items 13 to 30 are deliberately not harvested (a brainstorm list, and the queue is over its ratchet cap).

**Scope line.** VERIFIED in this session, each by a command run here: time and HEAD (`date`, `git rev-parse`); worktree state and diff stat (`git -C ~/.cache/llama-fix/wt status --short`, `git diff --stat`); the live response of `127.0.0.1:8850` (probe script `~/.cache/llama-fix/probe-health.sh`, rc 0, output quoted in §d.1); deploy outcomes (`/var/log/systemnix-deploys/2026-12-07_1[68]-*.log`, exit lines and failure lines quoted); the stdin behaviour of a background job (the one-line experiment in §a.2); loopback inside the nix build sandbox (`nix build --impure --file ~/.cache/llama-fix/lo-sandbox-test.nix`, rc 0); the production journal census (§a.4); subagent state (`agent_status`, 19:35:44). NOT verified here: the harness after its rewrite (822 lines, written by a subagent that has not reported, never run by me); the bridge helper after the subagent's fixes (at 19:36 the file still held only my two earlier fixes, so there was nothing new to build); the `llama-chat-accelerator` check (last green before the helper's final two edits, not rebuilt since); any eval of the worktree; the content of the new `docs/services/llama-chat.md` section beyond the subagent's report (I read the `systemd.md` diff in full, the other only through `git diff --stat`); formatting of the two docs; whether today's DEPLOYED bridge suffers the socat connect interrupt (the journal cannot show it, §a.4).

## 0. Where things stand

| Item | State at 19:44 | Where |
| --- | --- | --- |
| Request-aware bridge helper `_llama-chat-bridge.nix` | 499 lines; written before this session; three further fixes specified, subagent `andre-bridge` running since 18:10 (1 h 34 min, 17 tool calls, no report) | worktree, staged |
| Module splice `llama-chat.nix` | done before this session (976 → 916 lines), parses | worktree, modified |
| Behavior harness `tests/llama-chat-bridge-gate-harness.sh` | rewritten by subagent `francis-harness` (515 → 822 lines), running since 18:10 (1 h 34 min, 21 tool calls, no report) | worktree, untracked |
| Mutation script, check extension | not started | nowhere |
| Runbook `docs/services/llama-chat.md` | new section written (+166 −11), not formatted, not ported | worktree, modified |
| `docs/agents/systemd.md` | one bullet written and reviewed by me (+1) | worktree, modified |
| Shared tree | untouched by this session except the 16:17 report | HEAD `746f8f019` |
| Host | gen 1041, old bridge live, outage open | `readlink /nix/var/nix/profiles/system` |

## a) FULLY DONE

1. **Re-pinned and reconciled.** HEAD, profile, pressure and deploy holders read at 17:03 and again at 19:36. No commit on master between `431c1adca` and `e12ecc03a` touches my files (`git log --oneline 431c1adca..master -- <my paths>`: only `tests/test-dns-blocker-render.nix` and the sev1 test). The owner-forced deploy of 16:06 is someone else's; I did not fire one.
2. **Root-caused the bridge's "rest of the socket" loss (the open item of the 16:17 report).** The relay writer `{ cat "$peek/head" "$peek/body"; exec cat; } >"$peek/relay" &` is a background job of a non-interactive bash, which hands it `/dev/null` as stdin unless stdin is redirected explicitly. Measured here (bash 5.3.20): `printf abc | bash -c '{ cat; } >out & wait'` writes 0 bytes, the same with `<&0` writes 3. Consequence in the old copy of the helper: every byte the classifier did not consume is lost (an idle-first connection, a body above the read cap, an unparseable head), and the writer exits at once. That explains `idle-storm`, the byte check of `big-storm` and `partial-storm` in run 1 (`harness-host-1.log` lines 107, 123, 133; `cap/big-storm.body` 0 bytes, no `cap/partial-storm.head`), and it is the best candidate for the intermittent `Interrupted system call` on socat's connect (the writer's exit signal lands in the freshly exec'd socat; 2 of 22 legs). The signal itself is still NOT identified: this is a diagnosis by mechanism, to be confirmed by stress runs of the fixed bridge.
3. **Loopback works inside the nix build sandbox on this host** (`sandbox = true`, `nix build --impure --file ~/.cache/llama-fix/lo-sandbox-test.nix` rc 0: a socat `TCP-LISTEN` plus a bash `/dev/tcp` connect). The harness can therefore run inside `checks.x86_64-linux.llama-chat-accelerator` without a VM.
4. **Production journal census, and its limit.** `journalctl -u 'llama-chat@*' --since '2026-12-07 00:00'`: 219 lines, 50 starts, 31 clean exits, 19 `status=1/FAILURE`, 0 `Interrupted system call`, 0 lines naming socat. Zero is not a verdict: gen 1041 sends the bridge's stderr to the client socket (the root cause of the outage), so the journal is blind to socat errors.
5. **Worktree repaired onto master.** `git switch --detach master` carried `M llama-chat.nix`, `AM _llama-chat-bridge.nix` and the untracked harness onto `8e8b1f816` (now 8+ commits behind again). A frozen copy of the pre-rewrite harness is at `~/.cache/llama-fix/harness-frozen-1715.sh` for A/B runs.
6. **`docs/agents/systemd.md`** (+1 line, bullet at line 68): a socket-activated per-connection unit whose stdin and stdout are the client socket must set `StandardError` explicitly. Mechanism quoted from the local `systemd.exec(5)` ("defaults to … `inherit`", and `inherit` "duplicates the file descriptor used for standard output for standard error"). I reviewed the diff; one over-claim ("makes every switch end in exit 4") was reworded to what the sources say. No lint or eval gate exists for a missing `StandardError` (subagent grep over `modules/` and `lib/`).
7. **`docs/services/llama-chat.md`** (+166 −11): new section "The request-aware bridge (in tree 2026-12-07, NOT deployed)", lines 96 to 240, plus two corrected spots (the intro no longer describes the superseded primary-keyed gate as current; the Crush bullet names the request-aware bridge as the in-tree fix). Written by a subagent from the helper and the module; not read line by line by me.
8. **Wave 1 dispatched under your manager rules:** four z.ai subagents (glm-5.4 ×2, glm-5.3-flash ×2), one file each, exact verification command each, five-line report each. Two returned (the docs), two are running. Spend so far USD 1.20.

## b) PARTIALLY DONE

1. **Harness (`francis-harness`, glm-5.4, running).** Present in the file at 19:36: the leg filter (`LLAMA_CHAT_HARNESS_LEGS`, one `ALL_LEGS` list, `SKIP` counted, an unknown name fails the run), the stall leg at `Content-Length: 20`, a rewritten `served()`, the new `redial-storm` leg. Open: no run of mine, no report, `backend-gone-storm` and the fake-router fix not confirmed in the file. Effort to close: S (one review, two runs).
2. **Bridge helper (`andre-bridge`, glm-5.4, running).** The three fixes are specified in its prompt: explicit stdin on the relay writer; the post-gate dial in the main shell with a 30 s retry window and `exec socat FD:3 - <fifo>`; the same descriptor adoption in the `router = false` posture. At 19:36 the file held 15 insertions and 3 deletions against the staged copy, all mine from before (`gateFixtureArgs` strings, the exit-64 handling): none of the three was written yet. The agent is proving socat `FD:3` in scratch (`bridge/fd3-test.sh`, 11 KB). Blocker: none known; it is slow. Effort to close: M.
3. **Module splice.** `ExecStart = "${bridgeConn}/bin/llama-chat-proxy-conn"` and the import line are unchanged since the 16:17 report. Not re-evaluated since the helper's last edits. Effort: S (one build).
4. **TODO rows located, not edited:** `docs/todo/ai-stack.md:212` and `TODO_LIST.md:4150` (this chain); `docs/todo/ai-stack.md:166` `[blocked:deploy]` (failed bridge instances piling up, 96 units on 2026-11-26) is the same defect family and should be re-worded or closed with this work.

## c) NOT STARTED

| Planned | Why not | Still wanted |
| --- | --- | --- |
| `tests/llama-chat-bridge-gate-mutations.sh` | needs the final harness and bridge text | yes |
| Extension of `tests/test-llama-chat-accelerator.nix` (ExecStart pin, harness and mutations in the check, `router.enable = false` cases) | needs the mutations script | yes |
| Build of `checks.x86_64-linux.llama-chat-accelerator` with the new tests | needs both files above | yes |
| Independent review of the classifier as an HTTP parser (gate bypass by an odd request shape) | planned for wave 2, not dispatched | yes |
| `nix fmt -- <paths>`, statix, deadnix, nix-import-lint | needs final files | yes |
| Atomic port to the shared tree with `git add` of the three new files, then a frozen-worktree toplevel eval | needs everything above | yes |
| `AGENTS.md` llama-chat router bullet | deliberately last: a shared, daemon-swept file | yes |
| Deploy and live verification | deploys are failing for reasons outside this work (§d.4); your answer to §g.1 | yes |
| Cleanup: worktree, scratch (147 MB plus this session's), `stash@{0}` | end of chain | yes |

## d) TOTALLY FUCKED UP

1. **llama-chat is still broken for its users.** Probe at 19:37 on `127.0.0.1:8850` (rc 0): the first line is `OK: llama-chat-request — admitted after 1 check(s), 1s (IO PSI some avg10=5.33% < 30%)`, the second `HTTP/1.1 200 OK`. The gate line still opens the HTTP response. It admits fast only because io PSI is low right now (some avg10 4.5 %); above 30 % every request parks again. Generation 1041, unchanged since 2026-12-06. Severity: user-facing outage of a day and a half. Mitigation: none live; the fix exists twice in the worktree and once in master, none deployed.
2. **The bridge I wrote in the previous segment was wrong, my harness caught it, and I mis-triaged it.** The 16:17 report lists three harness bugs and calls `idle-storm` "uninvestigated". The fourth defect was in the bridge (§a.2) and would have truncated every request that was not fully read by the classifier: in production any body above 4 MiB and any unparseable head. Found today in one ten-second experiment. Severity: would have shipped.
3. **`served()` was hollow.** It matched only by accident and only for a body of exactly `{"status":"ok"}`, so "17 of 22 legs served" in the 16:17 report was a byte count over response files, not a verdict. Stated as such there, but it means the harness had no teeth for `/v1/models`.
4. **Six deploy attempts since 18:00, none by me, none switched:** 18:19 exit 12, 18:21 exit 12 after 1351 s (`I/O PSI some avg10 = 40.16% … disk busy = 81.2%`), 18:22 and 18:28 exit 13, 18:36 and 18:42 exit 1 (`Another deploy is already running`). The owner-forced 16:06 deploy aborted after 5093 s: `eval-relevant tree MUTATED during §11 (ab59bcd → 8e8b1f8)`. Last guard trip 18:44:43, so the trip-recency gate shuts deploys until 19:44:43. Not my doing, but it caps what "get this all done" can reach today: a perfect landing still needs one passing battery.
5. **Manager latency.** 62 minutes passed between my first re-pin (17:03:18) and the first dispatch (18:05), on about eight tool rounds; the two glm-5.4 agents then ran 1 h 34 min each without reporting. The fix for a day-old outage is two hours closer and still sits in a worktree. Cost is trivial (USD 1.20); wall clock is not.
6. **The EINTR question cannot be answered from production.** The census is blind (§a.4). After the fix the answer comes from stress runs, not from the journal.

## e) WHAT WE SHOULD IMPROVE

1. **A socket-facing bash parser needs an adversarial review before it ships.** The classifier decides whether a request may skip the storm gate from a hand-parsed request head. Impact: an odd request shape that classifies as `nop` while the router loads a model is the ungated cold load this bridge exists to prevent. Fix: the read-only review I planned (duplicate `Content-Length`, `Transfer-Encoding` beside `Content-Length`, header case variants, absolute-form targets, `model` given twice in the JSON, a non-string `model`), and one mutation leg per confirmed bypass.
2. **Harness assertions must be able to fail.** `grep_out` takes a file; piping into it matched by accident. Fix (in the rewrite): `served` compares the body length against the response's own `Content-Length`; the mutation suite proves every assertion can fail.
3. **Subagent items need a wall-clock budget in the prompt.** Both glm-5.4 agents were given exact commands but no time box. Fix: name a deadline and a "report what you have" rule in every prompt; prefer two narrow agents over one wide one.
4. **Dispatch before analysis paralysis.** The manager spent an hour reading before the first dispatch. The three harness bugs were known at 16:36 and could have been dispatched at 17:05.
5. **The production journal is blind for this unit.** `StandardError = "journal"` (in master, undeployed) fixes it; until then, every stderr census of `llama-chat@` is a failed read. Rule for the runbook: name the privilege and the channel before quoting a zero.
6. **`rm -f` is hook-blocked even on scratch files** (hit once here). The house rule is `trash`; my prompts now say so.
7. **The exit-4 and `StandardError` defect classes have no eval gate.** `bridge-exit-contract` covers `SuccessExitStatus`; nothing covers a missing `StandardError` on an `Accept = true` unit. A one-line `config.assertions` rule in the systemd-shape audit would have caught the 2026-12-06 outage at eval.

## f) Next (ranked; 1 to 12 close this chain, 13 to 30 are the brainstorm tail)

| # | Task | Impact | Effort | Category |
| --- | --- | --- | --- | --- |
| 1 | Collect the two subagent reports; rebuild the instance map; run the full harness on the host twice, 0 FAIL | Critical | S | Test |
| 2 | Write `tests/llama-chat-bridge-gate-mutations.sh` (gate-everything, `if true`, `refuse`, `loading` dropped, `sleeping` admitted, `nop` arm renamed, rest-of-socket dropped, `Connection: close` sites, verdict on stdout, body not replayed, `unknown` → `nop`, `drop` arm, 100-continue removed, redial window, comment-only control) | Critical | M | Test |
| 3 | Extend `tests/test-llama-chat-accelerator.nix`: `llama-chat@` ExecStart equals the helper built with production parameters; no bridge gate in the `router = false` posture; harness and mutations run in the check | Critical | M | Test |
| 4 | Build `checks.x86_64-linux.llama-chat-accelerator` in the worktree, green | Critical | M | Quality |
| 5 | Independent adversarial review of the classifier; fix or pin every finding | High | M | Bug |
| 6 | `nix fmt -- <paths>`; statix, deadnix, nix-import-lint | High | S | Quality |
| 7 | Atomic port to the shared tree in one command (with `git add` of the three new files); frozen-worktree toplevel eval; deploy-anchor read after any switch | Critical | M | Feature |
| 8 | `AGENTS.md` llama-chat router bullet (request-aware bridge, `Connection: close`, the writer-stdin fact) | High | S | Documentation |
| 9 | Tick `docs/todo/ai-stack.md:212` and `TODO_LIST.md:4150`; re-word or close `ai-stack.md:166` | High | S | Documentation |
| 10 | Deploy (per §g.1), then verify live: first line `HTTP/1.1 200 OK` on `:8850`, `GET /v1/models` under PSI ≥ 30 without a wait, one cold completion waits for calm | Critical | M | Feature |
| 11 | Cleanup: `git worktree remove --force ~/.cache/llama-fix/wt`, trash `~/.cache/llama-fix/`, drop `stash@{0}` after checking it is mine | Medium | S | Cleanup |
| 12 | Add the negative-test group for the new mutation suite to `scripts/negative-test-lints.sh` | Medium | S | Quality |
| 13 | Eval assertion: an `Accept = true` unit with `StandardInput`/`StandardOutput = socket` must set `StandardError` | High | S | Quality |
| 14 | Stress evidence: 200 fast legs against the fixed bridge, 0 failures; record it in the runbook | High | S | Test |
| 15 | Read the new runbook section line by line against the final helper; correct the two numbers the doc agent flagged | Medium | S | Documentation |
| 16 | `FEATURES.md` / `CHANGELOG.md` entry when deployed | Medium | S | Documentation |
| 17 | VM or host leg for the real cpp-httplib server: does it honour the rewritten `Connection: close`? | Medium | M | Test |
| 18 | Pin the wait budget (`--max-wait-sec 180`, `--psi-max 30`) in the check, not only by grep | Medium | S | Test |
| 19 | Make the harness a `checks` attribute of its own so `llama-chat-accelerator` stays a pure-eval check | Low | S | Quality |
| 20 | Bound a client that ignores `Connection: close` (unit `RuntimeMaxSec` or socat idle timeout) | Medium | S | Bug |
| 21 | After deploy: one journal census with stderr in the journal, to settle the EINTR question with data | Low | S | Observability |
| 22 | Document the `/dev/tcp` probe pattern (`exec 3<>` fails in the agent tool shell; script file works) in `docs/agents/shell-devtools.md` | Low | S | Documentation |
| 23 | Retire `llama-fix/bridge-instances.nix` pattern by moving the three harness instances into the check (no scratch Nix left) | Low | S | Cleanup |
| 24 | Re-read `docs/todo/ai-stack.md:166` after deploy: do failed instances stop piling up? | Medium | S | Bug |
| 25 | Add "time box" and "report what you have" to the project's subagent prompt rules in `AGENTS.md` | Medium | S | Documentation |
| 26 | `deploy-when-quiescent.sh`: model the guard-recency gate and the flock holder (two other sessions asked for it today) | High | M | Pipeline |
| 27 | §11 "tree mutated" aborts: a deploy that survives a moving tree (queue the re-run instead of aborting after 85 minutes) | High | M | Pipeline |
| 28 | Decide the USB buildcache's future (`docs/todo/stability.md:27`, `[decision]`): it is what trips the guard all day | Critical | L | Stability |
| 29 | Ask the router upstream for a `loaded`-only admission endpoint so the bridge can drop its own catalogue query | Low | L | Upstream |
| 30 | Consider moving the bridge from bash to a small Go program once the behaviour is pinned by this harness | Low | L | Architecture |

## g) Questions I cannot answer myself

1. **Who fires the deploy, and may it be forced?** Every attempt since 18:00 by other sessions failed on the storm gate, the lock, or a mutating tree; the guard's 60-minute window rarely opens on this box. Once the bridge is landed and proven: do I wait for the window and run `nix run .#deploy` myself, may I use `DEPLOY_FORCE_PRESSURE` as you did at 16:06, or will you carry it with your next forced deploy? Until you answer I will not force anything.
2. **Is per-connection `Connection: close` acceptable for ai-meter's traffic to `:8850`?** The bridge inspects only the first request of a connection, so it rewrites every head to one `Connection: close`; ai-meter then reconnects per request (loopback, cheap, untested against the real server). I can prove it works; whether any client of yours needs keep-alive here is your call. Default if unanswered: ship it.
3. **What is the first rollback if the new bridge misbehaves live?** Today the ladder is all or nothing: `services.llama-chat.router.enable = false` (single model, no bridge gate) or nothing. Should I add a middle switch that keeps the router but replaces the request-aware gate with the simple 180 s gate from master, or is the single-model posture good enough as the first move?

## h) Self-review

1. **What did you forget?** That a background job in a non-interactive bash loses stdin. I reasoned about the EINTR for a long time yesterday's segment and never ran the ten-second experiment; the harness had told me the truth (`idle-storm`, `big-storm`, `partial-storm`) and I filed it under "uninvestigated". I also forgot to give subagents a time box, and to `git add` the harness before anyone builds the check from the worktree.
2. **Something stupid we do anyway?** A 500-line bash script parses HTTP on a socket. It is justified only by the outage and should be the last of its kind (§f.30).
3. **What could you have done better?** Dispatch at 17:05 what I dispatched at 18:05; read the run-1 artifacts (`cap/big-storm.body` was 0 bytes) before writing a status report that called them harness bugs.
4. **What could you still improve?** The three items above, plus the adversarial review before landing.
5. **Did you lie?** No. Two statements of mine were weaker than they read: the 16:17 "17 of 22 legs served" (a byte count) and "three harness bugs" (there were four defects, one in the bridge). Both are corrected here.
6. **How can we be less stupid?** Run the smallest experiment before the longest theory; make every harness assertion prove it can fail; time-box delegated work.
7. **Ghost systems?** The request-aware bridge is a ghost until it is ported and deployed: it exists in a worktree and nothing imports it outside that worktree. The `--psi-file`/`--interval-sec` fixture flags of psi-wait-gate are used only by this harness, which is their purpose. Nothing else.
8. **Scope creep?** The leg filter and the two backend-down legs grew the harness from 515 to 822 lines. Both serve the mutation suite (otherwise 17 minutes per run); the `backend-gone` leg costs 30 s per full run. Acceptable, but it is scope.
9. **Did we remove something useful?** No. The parallel session's wait policy, rationale and four test greps are kept. The stash `stash@{0}` still holds my superseded half-edit, to be dropped at cleanup.
10. **Split brains?** Two: the wait policy (`30 / 180 / proceed`) lives in the helper's defaults and in the grep of `gatePolicyCheck`; the verdict table lives in the helper's header and in the new runbook section. Both are documentation twins of one code site; the check should read the values from the helper instead of grepping literals (§f.18).
11. **Tests?** Better than yesterday: the harness now has (pending my run) a leg filter, honest `served`, and legs for a backend that is down at relay time. Missing: the mutation suite, the check wiring, the adversarial cases, the real-server leg.
12. **Did I re-verify inherited claims?** Yes for the ones I used: "master did not touch my files" (git log), "loopback works in the sandbox" (built), "the three upstream red tips block deploys" (NOT re-verified; another session's 16:39 report says that premise was false for the current tree, and I did not check either way), "EINTR in production" (cannot be verified, said so).

## Resume block

1. `agent_status`; read the reports of `andre-bridge` and `francis-harness` when they arrive. If either is still running past 20:15, stop it and take its file as is.
2. Rebuild the instance map: `cd ~/.cache/llama-fix && nix build --impure --no-link --print-out-paths --file bridge-instances.nix` (order classifier, main, short, single). Run the harness twice with the command in the harness agent's prompt; expect 0 FAIL both times; 30 iterations of the no-gate legs for the EINTR count.
3. Then §f.2 to §f.12 in order. `git -C ~/.cache/llama-fix/wt add` the harness and the mutations script before any check build.
4. Deploy only per §g.1. After any switch: profile anchor by generation number, boot entry, then the three live checks of §f.10.

_The two subagents named above keep running while this report waits for instructions; their files are in the worktree and nowhere else._
