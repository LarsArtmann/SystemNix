# Status: bridge relay fixed and the harness is green (128 / 0), but the new bridge exits 1 on every served connection (my own EXIT trap under errexit, unfixed); z.ai quota exhausted, both agents dead, solo since 21:15; gen 1042 is live with the stderr half deployed; outage open; nothing landed

> **Session:** Crush agent session on evo-x2, 2026-12-07 20:05 → 22:50 CET (third segment of the llama-chat bridge chain; predecessor: `2026-12-07_19-44_llama-chat-bridge-manager-pass-…`).
> **Trigger:** the owner's go-ahead to finish the request-aware bridge chain as manager (z.ai subagents only, one item per prompt), then `FULL COMPREHENSIVE & DETAILED STATUS UPDATE! RIGHT NOW! THEN WAIT FOR INSTRUCTIONS!`.
> **State at 22:50:** ⚠ **OPEN.** The relay bug that made the first harness fail is fixed and proven on the host (24 legs, 128 assertions, 0 FAIL), and the review at report time found a second defect of my own making: the bridge returns exit status 1 after a normal, fully served connection (22 of 24 legs). Under systemd that would park every connection as a FAILED `llama-chat@` instance. One-token fix known, not applied. Nothing is ported to the shared tree, nothing deployed. The live box runs generation 1042 (deploy by another session, 21:17 → 22:28), whose bridge still gates before reading a byte; `:8851` was not listening at 22:38 and a `/health` probe on `:8850` stayed empty for 12 s.
> **Nothing in section (f) was executed after this report was requested.**

## Scope

**Verified this segment, by command or artifact:**

- Every count below comes from the three host harness runs whose logs and work dirs sit under `~/.cache/llama-fix/`: `run-a.log` + `run-a/work` (21:19:49 → 21:23:35), `run-b.log` + `run-b/work` (→ 21:50:41), `run-c.log` + `run-c/work` (→ 22:10:41). Per-leg exit codes were read from `run-c/work/resp/*.bridge-rc`.
- The bridge helper parses (`nix-instantiate --parse`, rc 0) and builds through `writeShellApplication`, shellcheck included (`nix build --impure --no-link --print-out-paths --file bridge-instances.nix`, rc 0 at 21:1x and 22:0x). The four instances are named in `bridge-instances.map`, identified by their content.
- The exit-status mechanism is proven by `~/.cache/llama-fix/mgr/trap-rc-test.sh` (bash 5.3.20): under `set -o errexit` a failing command inside an EXIT trap turns `exit 0` into exit 1; `|| true` guards it.
- Router source facts read from the pinned copies in `~/.cache/llama-fix/` (`server-models-b1b770d.h:57-60`, `server-models-b1b770d.cpp:2084-2133`).
- Live state at 22:38: `readlink /run/current-system`, `system-1042-link`, the unit file `llama-chat@.service` of generations 1041 and 1042, `ss -ltn`, `/proc/pressure/io`, `journalctl -u llama-chat.service`, `/var/log/systemnix-deploys/2026-12-07_21-17-44.log`.
- Subagent fate: the reports of `andre-bridge`, `francis-harness` (both `Usage limit reached for 5 hour. Your limit will reset at 2026-12-08 04:04:25`) and `simon-review-classifier` (`dial tcp 127.0.0.1:8107: connect: connection refused`).

**Not verified, and why:**

- The mutation suite does not exist, so no leg of the harness has been seen to fail against a broken BRIDGE yet (runs A and B failed on harness bugs and a wrong instance map). "The harness proves the bridge" is therefore still a claim without a killed mutant behind it.
- The adversarial review of the classifier is two fifths done: the route table (`server_models_routes::init_routes`, `server-models-b1b770d.cpp:2048`), the WebSocket upgrade header check, cpp-httplib's handling of two `Content-Length` lines and the web UI's WebSocket use were not read. The full source tree path named by the derivation (`/nix/store/bqwrmzgwxb60kpdcx7xi2i4fca536irp-source`) is not present in the store; only five files were fetched by the earlier segment.
- No flake check was built with the new files, no toplevel eval ran on a tree containing them, no formatter or linter ran (`nix fmt`, statix, deadnix, nix-import-lint).
- The 30-iteration stress for the intermittent socat `Interrupted system call` was not run. Run C alone shows 0 such lines.
- No live end-to-end check of the new bridge exists (it is not deployed). The live `/health` probe was one 12 s read.
- The deploy of generation 1042 was another session's; I read its log tail and unit file, nothing else.

**HEAD at report time:** `9aa907425` (shared tree). The work tree `~/.cache/llama-fix/wt` is detached at `8e8b1f816`, 20 commits behind master.

## §0 State at 22:50

| Item                          | State                                                                                                                                | Evidence                                                                       |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------ |
| Live generation               | `system-1042-link`, switched about 21:52 by another session's deploy (exit 0 at 22:28:11 after 4227 s, "Some smoke checks failed")   | `/var/log/systemnix-deploys/2026-12-07_21-17-44.log`                           |
| Live bridge unit              | `StandardError=journal` is DEPLOYED (the gate line no longer opens the HTTP response); the gate still runs before any byte is read   | `…/system-1042-link/etc/systemd/system/llama-chat@.service:31`                 |
| Live backend                  | `:8851` not listening at 22:38; instance `qwen3.6-35b-a3b-aggressive` "exited with status 1" at 22:34:32, unit stopped 22:34:57      | `ss -ltn`, `journalctl -u llama-chat.service`                                  |
| Live socket                   | `:8850` listening; `/health` probe empty for 12 s (22:45)                                                                            | `timeout 12 bash ~/.cache/llama-fix/probe-health.sh`                           |
| Box pressure                  | io PSI some avg10 47.19 %, avg300 65.96 %; load 57.79 / 114.05 / 128.70 (22:38)                                                      | `/proc/pressure/io`, `/proc/loadavg`                                           |
| Bridge helper (worktree)      | 516 lines; relay end rebuilt; builds clean; exits 1 on served connections (unfixed)                                                  | `modules/nixos/services/_llama-chat-bridge.nix`, `run-c/work/resp/*.bridge-rc` |
| Harness (worktree, untracked) | 859 lines, 24 legs; run C 128 passed / 0 failed / 0 skipped, rc 0 in 1 min 40 s                                                      | `run-c.log`                                                                    |
| Landed                        | Nothing. All work sits in the detached worktree                                                                                      | `git status --short` in both trees                                             |
| Subagents                     | All dead. z.ai 5-hour quota exhausted until 04:04:25                                                                                 | three failure reports                                                          |
| Stale processes               | Two of mine killed by explicit PID (2329712 fake router of run A, 2308006 orphaned writer of run A); 0 listeners left on 18861/18862 | `ss -ltn`, `/proc`                                                             |

## a) Fully done (in the worktree, each verified)

1. **The relay end of the bridge is rebuilt and proven on the host.** The background writer that feeds socat now keeps the client socket (`<&0`; before, a non-interactive bash gave it `/dev/null` and nothing after the classified bytes ever flowed), the dial happens after the gate in the main shell with 30 s of redials and one journal line (`llama-chat-proxy: backend 127.0.0.1:18861 not reachable within 30 s after the gate; closing the connection`, exit 1), socat adopts the bridge's own socket (`FD:3 -`), and the writer is killed when socat has exited and by an EXIT trap on every other exit path. Rendered lines 87 to 108 of the main instance (`/nix/store/c8241caff23ybfzl52hh3g34ksbprqcd-llama-chat-proxy-conn/bin/llama-chat-proxy-conn`). The single-model posture (`router = false`) is unchanged from master.
2. **Harness run C is green: 24 legs, 128 assertions, 0 FAIL, 0 SKIP, rc 0.** It covers the ungated legs under a storm (`/health`, `/v1/models`, no-model POST, `?autoload=false`, `/models/unload`, loaded model, loading model), the held legs (cold, sleeping, secondary, `?model=` on `/props`, `/models/load`, unknown route, chunked, body above the cap, `Expect: 100-continue`, partial head), the exhausted budget, an idle-then-request connection, the stalled body, the single-model posture, and both backend-down legs (`redial-storm` served byte for byte, `backend-gone-storm` closed with the reason logged).
3. **Four harness defects fixed by me** (the harness agent never reported, so nothing it wrote was verified before): two `case` patterns that lacked the closing `*` (every leg was reported "missing from ALL_LEGS" and "never started", 48 false FAILs in run A); `held_leg` used a fixed `sleep 1` before checking that nothing reached the backend, which lost the race against the classifier and the catalogue check on this loaded box (10 false FAILs in run A); the fake router and the bridge listener bound `0.0.0.0` while `port_listening` reads `127.0.0.1` in `/proc/net/tcp`, so the stale-listener guard was blind and a failed `backend_start` overwrote `BACKEND_PID` with a dead process, which left the real listener up for the next run to talk to (run B's 22 FAILs: its requests were answered by run A's leftover fake router).
4. **Instances are identified by content, never by output order.** `~/.cache/llama-fix/build-instances.sh` rebuilds and writes `bridge-instances.map` (classifier `kcwl7vfx…`, main 180 s `c8241caf…`, short 2 s `87dkpp96…`, single `7zb028ff…`); `run-harness.sh <name> [legs]` runs the harness on that map.
5. **Two stale processes of my own cleaned up**, each after reading its full command line: the fake router listener of run A (`socat TCP-LISTEN:18861 … run-a/work/backend.sh`) and an orphaned writer of run A's pre-trap instance (blocked in `wait_for_partner` on the relay FIFO, holding the dead client's socket).
6. **Two router facts read from the pinned source:** `status.value` is one of `unloaded`, `loading`, `loaded`, `sleeping` (`server-models-b1b770d.h:57-60`), so `loaded | loading` warm and `sleeping` cold is right; `ensure_model_ready` is reached from `proxy_get` (query `model`, `:2093`), `proxy_ws` (query `model`, `:2111`) and `proxy_post` (body `model`, behind `autoload &&`, `:2133`).

## b) Partially done

1. **Bridge exit status (defect, unfixed, found at report time).** 22 of 24 legs end with bridge exit 1, including every fully served one; only the single-model posture and the stalled body end with 0. Cause: my `trap 'kill "$relay_writer" 2>/dev/null' EXIT` runs after the writer was already killed and reaped, the `kill` fails, and under `set -o errexit` that failure replaces `exit "$relay_rc"` with 1 (proven, `mgr/trap-rc-test.sh`: unguarded rc 1, guarded rc 0). The harness does not assert the exit status of a served leg, which is why 128 / 0 read green. Fix: `|| true` in the trap, plus `bridge_exited <leg> 0` assertions on every served leg.
2. **Adversarial review of the classifier: 2 of 5 questions answered.** Open: the route table (is there any proxied route whose model comes from the PATH rather than the query or the body?), the WebSocket handshake (the classifier rewrites every `Connection:` line to `Connection: close`; `proxy_ws` exists, so an upgrade through the public socket would lose its `Connection: Upgrade` and fail), two `Content-Length` lines (the classifier comment "later headers win, as in the request the router will see" is unverified for cpp-httplib), and whether the bundled web UI opens a WebSocket.
3. **Mutation suite: designed, not written.** 26 legs with exact anchors in the rendered scripts (classifier `echo unknown` at lines 112, 215, 251, 257, 282; `Connection: close` at 157 and 199; bridge `loaded | loading) return 0`, `hold=0`, `exec cat; }`, `<&0 &`, `drop)`, `redial_deadline=$((SECONDS + 30))`, the EXIT trap, `--on-exhausted proceed`, `--psi-max 30`, `--max-wait-sec 2` on the short instance). File `tests/llama-chat-bridge-gate-mutations.sh` does not exist.
4. **Check extension: designed, not written** (`tests/test-llama-chat-accelerator.nix`, 202 lines, unchanged).
5. **Docs: edited by the two flash agents at 18:1x, unchanged since, and now three points behind the bridge:** `docs/services/llama-chat.md` (section "The request-aware bridge", lines 96-240) does not describe the EXIT trap, the writer kill after socat, or the loopback-bound harness listeners; its 30 s and stdin numbers still have to be read against the final helper. `docs/agents/systemd.md` (+1 bullet at line 68) is unaffected.
6. **Manager mode ended at 21:15.** Both glm-5.4 agents died on the quota after 2 h 34 min without a report ($1.66 spent); one flash retry on a different route died at 21:52 because ai-meter was restarting. Everything after 21:15 is my own work.

## c) Not started

- Applying the trap fix and the exit-status assertions.
- The 30-iteration no-gate stress for the socat `Interrupted system call` (unidentified since the 16:17 report).
- The `Connection: Upgrade` decision and its harness leg; an `unparsed-storm` leg for the JSON-unparseable → `unknown` path.
- `tests/llama-chat-bridge-gate-mutations.sh`; the check extension in `tests/test-llama-chat-accelerator.nix`.
- `checks.x86_64-linux.llama-chat-accelerator` build with the new files; `nix fmt -- <paths>`; statix, deadnix, nix-import-lint.
- Atomic port of seven files to the shared tree; frozen-worktree toplevel eval.
- `AGENTS.md` llama-chat router bullet (master changed `AGENTS.md` twice since `8e8b1f816`; `llama-chat.nix`, the test and both docs are untouched there); TODO rows `docs/todo/ai-stack.md:212`, `TODO_LIST.md:4150`, re-word of `ai-stack.md:166`.
- Deploy and live verification on `:8850`; cleanup (worktree, `~/.cache/llama-fix/`, `stash@{0}`).

## d) What went wrong

1. **My EXIT trap makes every served connection a failed unit.** Written 21:1x to close a real hole (the writer kept the client socket open after the dial gave up; run A's `backend-gone-storm` client timed out at 75 s with the bridge already gone). I added the trap next to the explicit `kill` + `wait` and never read the bridge exit codes until this report. Under systemd: one FAILED `llama-chat@…` instance per request, the family of `docs/todo/ai-stack.md:166`.
2. **A green harness that cannot see the defect.** No leg asserts how a served bridge ends; the leg runner records `bridge-rc` and only `backend-gone-storm` checks it. A harness proves what it asserts.
3. **I mapped the four instances by output order.** The 19:44 hand-over said "output order classifier, main, short, single"; nix printed short, main, single, classifier. Run A therefore tested the 2 s instance as the main bridge and the 180 s instance as the budget one: 64 FAILs, most of them consequences of the wrong map. Fixed by identifying instances by content.
4. **Two agents, 2 h 34 min, no report.** `andre-bridge` wrote the fix I dictated only after my time-box message (20:34:59); `francis-harness` left three bugs. I waited 62 minutes before the first dispatch of the previous segment and 1 h 05 minutes this segment before sending a time box. Their prompts had no time box and no "report what you have" rule.
5. **Run A leaked into run B.** A fake router of run A survived (dead `BACKEND_PID`), answered run B's requests and wrote run B's captures into run A's work dir; an orphaned writer survived until 22:45. The harness kills the listener only, never the bridge's children.
6. **My 19:44 assumption "socat's default `-t 0.5` means no lingering-connection problem" was wrong** once the writer kept the socket: the client saw EOF only when the writer died. Corrected in the bridge (kill + trap), and the trap then caused item 1.
7. **The live outage is open and currently total.** Gen 1042 closes the 502 half (gate line on the socket). Under io PSI 47 % the backend refuses to start, `:8851` is down, and master's bridge waits for the backend before it relays anything, so `/health` and `/v1/models` hang with it. The parallel session's report of 22:39 lists `llama-chat` among three services down after the same deploy.
8. **Subagent dispatch is unavailable** although the task is defined as manager-only: z.ai quota until 04:04:25, then the ai-meter restart window.

## e) What we should improve

1. **Assert the whole outcome of a leg**: response, bytes on the wire, journal lines AND the bridge's exit status. Every served leg gets `bridge_exited <leg> 0`.
2. **Kill the process group of a leg, not its listener.** Start each leg's listener under `set -m` and `kill -- "-$pid"`, so writers and socat children never outlive the run on the host.
3. **Never trust an unreported file.** Run the agent's file as soon as it parses; a time box and a "report what you have" rule go into every prompt.
4. **Identify build outputs by content** (a name or a flag inside the artifact), never by position.
5. **Keep the WebSocket handshake intact.** Preserve a `Connection:` line that carries the `Upgrade` token, so `proxy_ws` routes stay reachable through the public socket; document that such a head is replayed as it came.
6. **Shorten the slow legs.** `backend-gone-storm` waits 75 s for a client that only needs 30 s of redials plus a margin; 45 s halves the cost of the two mutation legs built on it.
7. **Decide the exit-code policy of the relay phase on evidence.** Today the bridge returns socat's status; whether a client abort makes socat exit non-zero is unmeasured (run C: socat logged one `E read(...): Connection reset by peer` in the fake router's log).
8. **Verify the classifier comment about two `Content-Length` lines against cpp-httplib**, or delete the claim.
9. **Verify the delivered layer, not the report**: before any "landed", the flake check must build with the new files from a frozen worktree.

## f) Next (ranked; 1 to 16 close this chain, 17 to 30 are recorded here and deliberately not harvested)

1. Fix the trap (`|| true`), rebuild the instances, add `bridge_exited <leg> 0` to every served leg, rerun twice: expect 0 FAIL and bridge exit 0 on every leg except `backend-gone-storm` (1).
2. Run the no-gate legs 30 times and count `Interrupted system call` in the stderr logs.
3. Finish the adversarial review: route table, WebSocket upgrade check, two `Content-Length` lines, web UI WebSocket use (fetch the missing files at `b1b770d` from the flake input's repository).
4. Preserve `Connection: Upgrade` in the classifier and add a harness leg for it.
5. Add `unparsed-storm` (non-JSON body on a known route → held).
6. Harness: process-group kill per leg; `backend-gone-storm` client timeout 75 → 45 s.
7. Write `tests/llama-chat-bridge-gate-mutations.sh` (26 legs, comment-only controls, every `fail` leg killed).
8. Extend `tests/test-llama-chat-accelerator.nix`: ExecStart equals the helper with production parameters, real psi-wait-gate, three instances, harness + mutations in one `runCommand`, `router.enable = false` cases, reword the "primary model id" grep message.
9. Build `checks.x86_64-linux.llama-chat-accelerator` in the worktree.
10. `nix fmt -- <paths>`, statix, deadnix, nix-import-lint on the result.
11. Sync `docs/services/llama-chat.md` with the final helper (trap, exit codes, listeners, WebSocket note).
12. Port the seven files atomically; `git add` the three new ones; frozen-worktree toplevel eval.
13. `AGENTS.md` router bullet (surgical; master moved), tick `docs/todo/ai-stack.md:212` + `TODO_LIST.md:4150` in one call each, re-word `ai-stack.md:166`.
14. Deploy once the owner answers g.1; live checks on `:8850`.
15. Cleanup: worktree, `~/.cache/llama-fix/`, `stash@{0}`.
16. Final status report.

Recorded, not harvested (owned elsewhere or not yet a task):

17. The backend is down live: instance `qwen3.6-35b-a3b-aggressive` exited with status 1 at 22:34:32 and `:8851` stays away under PSI; the 22:39 report of the parallel session tracks the service-down list.
18. The relay-phase exit policy (socat's status or always 0) and its effect on the failed-unit list of `ai-stack.md:166`.
19. `llama-vlm.nix` carries the same pre-read gate bridge; this chain touches `llama-chat` only.
20. ai-meter restarted at 21:52 during the generation 1042 switch and refused a subagent dispatch; every z.ai route on the box shares that dependency.
21. A deploy takes 70 minutes on this box (21:17:44 → 22:28:11) and ends with "Some smoke checks failed".
22. `kernel`-level: io PSI some avg10 between 33 % and 47 % for the whole segment; the guard-recency gate blocks deploys after each trip (other sessions' reports).
23. `nix build --file` output order is not the attribute order; nothing in the scratch tooling should rely on it (fixed in `build-instances.sh`, worth a line in `docs/agents/nix-flakes.md` if it recurs).
24. bash: a failing command in an EXIT trap overrides the exit status under errexit (candidate for the Nix shell lessons in `docs/agents/shell-devtools.md`).
25. socat binds `0.0.0.0` by default; a `/proc/net/tcp` probe for `127.0.0.1` never sees it (same home as 24).
26. The hand-over of 19:44 carried a wrong fact (instance output order); hand-over notes need the same "prove before writing it down" rule as reports.
27. `docs/todo/ai-stack.md:166` still describes the 1800 s deadline path as the cause of piled-up instances; after this chain the bridge has a second give-up path (30 s after the gate, exit 1) that belongs in the same row.
28. The subagent quota (5 h window) makes long manager sessions fragile: one review agent on flash died at the first request.
29. The harness needs ports 18861 and 18862 free; a concurrent run is impossible, and a stale listener is silent (now a loud FAIL at start).
30. `pkgs/psi-wait-gate.nix` `--max-wait-sec` with `--interval-sec 3`: a 2 s budget is exhausted only at the next check (3 s), which the `budget-storm` leg tolerates implicitly.

## g) Questions I cannot answer myself

1. **Who fires the deploy once the bridge is landed and proven, and may it be forced (`DEPLOY_FORCE_PRESSURE`) if the guard window does not open?** Facts for the decision: generation 1042 went live at 21:52 through a 70-minute deploy that another session ran; io PSI sits at 47 %; the backend refuses to start under that pressure regardless of which bridge is live. Until answered: no forcing.
2. **Is the down backend (`:8851` not listening since 22:34:57, instance "exited with status 1" at 22:34:32) being handled by the session behind the 22:39 report, or is it mine to diagnose inside this chain?** It decides whether item f.17 becomes a task of mine.
3. **First rollback if the new bridge misbehaves live: the single-model posture (`router.enable = false`) only, or should I also add a middle switch that returns to master's simple 180 s gate?** Default if unanswered: single-model posture only. (Unchanged from 19:44: per-connection `Connection: close` ships unless you object.)

## h) Self-review: the three questions

**What did I forget?**

- That "served" includes how the bridge ends. I read the per-leg exit codes only while collecting numbers for this report, three hours after writing the trap.
- To clean up after each harness run. Run A left a listener and a process behind for 85 and 106 minutes.
- That a `Connection:` rewrite to `close` cannot be right for every request. `proxy_ws` is in the pinned source since 01:40; I read the classifier's rewrite at 21:1x and did not connect the two.
- That agents can die without a report. I planned waves around two agents and had no solo path written down when the quota hit.
- To re-check a hand-over fact (instance output order) before building a map on it.

**What could I have done better?**

- Send the time box at 20:05, not 20:08 after 1 h 05 minutes of reading, and set a hard stop at 20:30 for both agents; run the harness file myself the moment it parsed.
- Write the trap guarded (`|| true`) and assert the exit status in the same edit; the cost would have been one minute at 21:1x instead of a defect in the report.
- Read the per-leg `bridge-rc` files of every run, not only the FAIL lines.
- Identify the instances by content from the first build.

**What can I still improve?**

- Everything in section e: exit-status assertions, process-group cleanup, time-boxed prompts, the WebSocket case, shorter slow legs, an evidence-based exit policy.
- Land nothing before the mutation suite has killed at least one broken bridge per leg class; that is the difference between "the harness passes" and "the harness would fail if the bridge were wrong".
- Keep the live outage in the first line of every report until a generation with the request-aware bridge is running and `/health` answers under a storm.

## Resume

1. Trap fix + exit-status assertions (f.1); rebuild (`~/.cache/llama-fix/build-instances.sh`); `./run-harness.sh d`, then `e`.
2. Stress loop (f.2): `for i in $(seq 1 30); do ./run-harness.sh s$i health-storm,models-storm,nomodel-storm,unload-storm,warm-storm; done`, then `grep -l -i 'interrupted' run-s*/work/log/*.err | wc -l`.
3. f.3 to f.6 (review, WebSocket, unparsed leg, harness cleanup).
4. f.7 to f.10 (mutations, check extension, check build, format and lint).
5. f.11 to f.13 (docs, port, AGENTS.md and TODO rows), then STOP for g.1.
6. f.14 to f.16 (deploy per owner, live checks, cleanup, final report).

Work tree: `~/.cache/llama-fix/wt` (detached at `8e8b1f816`; `M docs/agents/systemd.md`, `M docs/services/llama-chat.md`, `AM modules/nixos/services/_llama-chat-bridge.nix`, `M modules/nixos/services/llama-chat.nix`, `?? tests/llama-chat-bridge-gate-harness.sh`). Scratch: `~/.cache/llama-fix/` (`build-instances.sh`, `run-harness.sh`, `bridge-instances.nix`, `bridge-instances.map`, `run-{a,b,c}.log`, `mgr/`). Stash: `stash@{0}` in the shared repo (my superseded half-edit, safe to drop).
