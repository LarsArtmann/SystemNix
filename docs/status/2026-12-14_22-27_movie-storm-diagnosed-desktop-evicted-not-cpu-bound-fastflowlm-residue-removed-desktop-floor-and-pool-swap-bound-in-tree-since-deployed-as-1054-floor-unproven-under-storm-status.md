# 2026-12-14 22:27: Movie-storm diagnosis, desktop reclaim floor, FastFlowLM residue removed; floor deployed by another session, unproven under a storm; a new storm is live now

**Scope:** the 02:55 session ("why is the computer so overloaded I can't watch a movie", "disable ALL FastFlowLM based AI, iGPU only"). This report covers only that session's work and what it noticed while probing. Nothing else was researched.

**State at authoring (2026-12-14 22:27):** the tree changes are LIVE as generation `system-1054` (deployed by another session, not by this one): `flm` is gone from `/run/current-system/sw/bin`, the `user@1000` drop-in carries `MemoryLow=6G`, the pool's `memory.swap.max` reads 4 GiB, running system equals profile. `AGENTS.md`'s new bullet is still uncommitted in the working tree.

---

## a) Fully done

| #  | Item                                                                                   | Evidence                                                                                                                                                                                                                                                                                         |
| -- | -------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1  | Diagnosed the 02:55 storm as memory eviction of the desktop, not CPU priority          | load 172.6, `vmstat` b=182..196, IO PSI some 91.6 %, user CPU ~15-22 %, iowait 58-69 %; Helium's browser process at nice -8 already; Chromium scope 246 M resident against 578 M swapped; `user.slice` 9.5 G resident + 16.6 G swapped                                                           |
| 2  | Named the hogs from live counters                                                      | `tq-agent-pool.service` 7.2 G + 16.5 G swapped against `memory.max` 8 G (1,734,308 `max` events); `nix flake check --no-build` (pid 1996149) 7.7 G RSS, `read_bytes` 207 GB in 24.5 min, cwd `/tmp/tq-verify-baseline-…`; Qwen4 cold load 66 GB read for a 43.65 GB file; 32 Go `link` processes |
| 3  | Showed the guard could not act                                                         | trip #16273..#16311: "NO eligible headless tree matched the attribution … nothing pausable"; 520 guard lines in 6 h                                                                                                                                                                              |
| 4  | FastFlowLM: confirmed already disabled since 2026-11-05                                | `fastflowlm.enable = false`, 0 units, 0 processes, no `:52625` listener                                                                                                                                                                                                                          |
| 5  | Removed `pkgs.fastflowlm` from evo-x2 system packages                                  | `configuration.nix`, commit `c5d1171f8`; evo-x2 eval `flm_in_system_packages=no`; live: binary gone                                                                                                                                                                                              |
| 6  | ai-meter `fastflowlm` upstream renders only while `services.fastflowlm.enable` is true | `ai-meter.nix` commit `63d994a82`; evo-x2 eval upstreams `zai gemini synthetic llama-chat llama-embeddings`                                                                                                                                                                                      |
| 7  | ai-meter render-hash pin moved `077efe20…` to `9babc0a3…`                              | old hash confirmed in a detached worktree on `c34b610bc^`; new hash computed with the same stubs; `tests/test-ai-meter.nix` commit `d8784767d`                                                                                                                                                   |
| 8  | Desktop reclaim floor in tree                                                          | `boot.nix` `desktopFloor` (6G on evo-x2, "0" elsewhere): `MemoryLow` on `user.slice`, `user-1000.slice`, and a `user@1000` asDropin with `MemoryLow`/`CPUWeight=400`/`IOWeight=300`; evo-x2 eval printed all three, `ExecStart` absent on the drop-in; commit `1bf1d5a95`                        |
| 9  | Pool swap bound in tree                                                                | `MemorySwapMax = "4G"` on `tq-agent-pool`, comment, test leg `pool-resource-ceilings` extended; `nix build .#checks.x86_64-linux.tq-agent-pool --no-link` rc=0; evo-x2 eval `4G`; commits `e446c4676`, `fef35c6a2`                                                                               |
| 10 | Live cgroup writes at ~11:00 (hand-applied, read back)                                 | `user@1000.service` `memory.low` 6144 M, `cpu.weight` 400, `io.weight` 300; `user.slice` and `user-1000.slice` `memory.low` 6144 M                                                                                                                                                               |
| 11 | Formatter run on the six edited Nix files                                              | `nix fmt -- <files> --fail-on-change` rewrote one (the long test line in `tests/test-tq-agent-pool.nix`)                                                                                                                                                                                         |

## b) Partially done

| # | Item                            | What is missing                                                                                                                                                                                                                                                                                                                                            |
| - | ------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1 | Desktop protection proven       | The floor, `CPUWeight` and `IOWeight` were applied AFTER the box calmed. No before/after measurement under a storm exists. `memory.weight` does not exist on this kernel (write failed "No such file"), so the floor is the only reclaim lever                                                                                                             |
| 2 | The storm that is live at 22:27 | At authoring: load 140.4, IO PSI some avg10 88.7 %, 63 blocked tasks, while 72 GiB are available and the guard's IO-TOP names only small movers (system.slice 63 MB/s, user.slice 43 MB/s, `nix-daemon.service` 20 MB/s). The pool is at 1.3 G + 0.8 G swap, Chromium at 390 M swapped. Cause not investigated (out of this report's scope by instruction) |
| 3 | `AGENTS.md` lesson bullet       | Written, uncommitted in the tree at authoring (the daemon commits without my help)                                                                                                                                                                                                                                                                         |
| 4 | The pool check                  | Built rc=0; I did not read which legs ran beyond `pool-resource-ceilings`                                                                                                                                                                                                                                                                                  |

## c) Not started

1. Re-pointing the six deployed units whose environment still names the dead FastFlowLM address `http://127.0.0.1:52625/v1`: `papdashboard` (`PAP_INSIGHT_LLM_BASE_URL`), `paperless-consumer`, `paperless-scheduler`, `paperless-task-queue`, `paperless-web` (`PAPERLESS_AI_LLM_ENDPOINT`), `projects-management-automation` (`OPENAI_BASE_URL`, with `OPENAI_MODEL=qwen3.6-moe:35b-a3b`). Their calls are refused and fall back; no FastFlowLM AI runs. Tree sources: `papdashboard.nix:831`, `paperless.nix:47`, `projects-management-automation.nix:175`, plus `browser-history.nix:316` (an optional branch).
2. Removing the FastFlowLM export from `flake/parts/packages.nix:87` and its two rows in `flake/parts/apps.nix:451-458` (package output and port-owner rows; nothing runs them).
3. The guard's pause rule: an eval at 172 % CPU is never "I/O-stalled in the trip sample", so the pool's heaviest member is exempt from the only actuator the guard has.
4. Any bound on the brain's cold load (a 43.65 GB mmap load started whenever a client names the model; 3.5 h without serving in the storm).
5. `helium.service` has `MemoryHigh=16G`/`MemoryMax=24G` (`niri-wrapped.nix:927`), but the live browser runs in `app-org.chromium.Chromium-<pid>.scope` under `app.slice`, outside that unit. The unit's limits do not bound the real browser.
6. The 21 crush processes still stopped (`TNl`) from the 2026-12-13 pause, and about 62 crush sessions in total.

## d) Things that went wrong in this session

1. **Fleet-wide eval outage of roughly one minute.** My first ai-meter edit used `++ lib.optional …` inside a list literal; `nix-instantiate --parse` failed at `ai-meter.nix:267`. That file is evaluated by every evo-x2 eval. Fixed in the next step; the file parsed clean before anything else ran.
2. **Two edit attempts were refused** ("you must read the file before editing it") because I used `sed` output instead of the View tool. No damage.
3. **A hash confirmation was run against the wrong revision first.** The first "old" worktree was at HEAD, which already held my change (the daemon had committed it), so both hashes came out equal and I nearly read that as "no change". Redone on `c34b610bc^`, where the old hash `077efe20…` reproduced.
4. **My own session stalled for hours twice** (02:56 to 07:40, then to 10:47) while the box was thrashing; I did not act on the first crisis because the heavy processes had exited by the time my next command ran. Nothing was stopped or killed by this session.
5. **`PIPESTATUS` trap hit once** (printed `rc=`); rerun with the exit code read directly.
6. **A tool-shell arithmetic error** (`$(( ))` containing `)`) cost one probe call.
7. **I wrote the drop-in entry at first with a non-existent option** (`config.users.primaryUserUid`) and a bogus default; replaced by the fixed `"user@1000"` before any eval.
8. **The first deploy caveat was found late, not up front:** a changed `user@1000` drop-in restarts the user manager, which logs the desktop out. I stated it in the final answer, but only after writing the change.

## e) What we should improve

1. **Protect the interactive session by construction.** Every cgroup sat at default weight and zero protection. The floor is in place now; it needs one measured storm to be believed, and if `memory.low` proves too soft, `memory.min` on the user manager (2-4 G) is the next step.
2. **A `MemoryMax` without `MemorySwapMax` bounds nothing.** Audit every unit that has one and not the other (`system-health-metrics` 3.2 G fully swapped in the storm, `monitor365-server` 3.9 G swapped, `geometrikks` 1.8 G swapped on 40 M resident).
3. **The guard needs a second actuator for CPU-bound memory hogs.** Its only pause requires a thread in D state. A pool member above an RSS bar (say 4 G) should be pausable or killable by rule.
4. **The brain's cold load needs an admission rule.** A request into a storm produces hours of 43 GB reads and no answer. The psi-wait-gate exists for the backend; make the router's `ensure_model` wait on the same gate.
5. **`nix flake check --no-build` from a pool task read 207 GB in 24 minutes.** Eval under memory pressure re-reads its own evicted heap. Either the pool refuses eval-type tasks while PSI is high, or the eval runs with a file cache it can keep.
6. **Decide the six dead endpoints.** Pointing async callers at llama-chat would add cold loads; leaving them dead wastes calls into refused connections. Each needs its own answer.
7. **The stopped sessions.** 21 stopped agent processes from yesterday's pause are still stopped; resume by the rule in `AGENTS.md` (pgid against tpgid) or end them.
8. **Record the IO-weight lever honestly.** `IOWeight=300` is set; the 2026-12-13 finding says the IO priority class is not a lever on these BFQ disks. Whether the weight one is remains unmeasured.

## f) Next: what there is to do

Ordered by what I would do first.

1. Explain the live 22:27 storm: load 140, IO PSI ~89 %, 72 GiB free, small movers. Read `vmstat`, the D-state list and the guard's latest trips before anything else.
2. Measure the floor in the next storm: Chromium `memory.swap.current`, `user.slice` swap, `app.slice` `io.pressure`, against the 02:55 numbers (578 M, 16.6 G).
3. If the floor shows no effect, move the user manager to `memory.min` 2-4 G and repeat the measurement.
4. Decide and implement the six dead FastFlowLM endpoints (owner decision: llama-chat, nothing, or removal of the feature).
5. Remove the FastFlowLM rows from `flake/parts/packages.nix` and `flake/parts/apps.nix`, or declare them intentional.
6. Add an RSS bar to the guard's IO-PAUSE eligibility (CPU-bound, memory-heavy pool members).
7. Audit all units with `MemoryMax`/`MemoryHigh` but no `MemorySwapMax`; write the list into `docs/todo/stability.md`.
8. Gate the router's `ensure_model` on the psi-wait-gate so a cold load never starts into a storm.
9. Make `helium.service`'s limits apply to the browser that really runs, or document that the app scope is the live one.
10. Commit the `AGENTS.md` bullet (uncommitted at authoring).
11. Run the `ai-meter` VM check once (`checks.x86_64-linux.<name>` in `flake/parts/checks`); only the hash was recomputed, the VM did not boot in this session.
12. Run `nix flake check --no-build --all-systems` from a detached worktree to prove `desktopFloor = "0"` evaluates on rpi3-dns, kaby and broadwell.
13. Confirm after the next deploy that `user@1000.service` restarted cleanly and niri came back (the drop-in restart).
14. Resolve the 21 stopped crush processes.
15. Count how many agent sessions the box can carry: 62 crush processes at 02:55. Set a pool and terminal budget.
16. Add a `config.assertions` leg that fails eval if `MemoryMax` is set without `MemorySwapMax` on a unit whose children build or evaluate.
17. Add a negative leg for the `user@1000` drop-in in `systemd-shape-audit` if class 11 does not already cover `MemoryLow`.
18. Re-read the oomd settings on `user.slice` (`ManagedOOMMemoryPressure=kill` at 60 % for 30 s): in a storm they kill desktop units, the opposite of the floor.
19. Add the movie-storm numbers to `docs/agents/stability.md` as a third storm shape (memory evict, low disk throughput: NVMe moved ~33 MB/s while PSI read 91 %).
20. Fix the guard's IO-TOP accounting note: its MB/s includes zram traffic, so "IO storm" lines are mostly swap.
21. Decide `swappiness=100` with zram-only swap: the desktop's file pages and the agents' anon pages compete on equal terms.
22. Queue the brain idle rule: the Qwen4 load that served nobody for 3.5 h should have been cancelled by the router's own waiters.
23. Check that `crm-server` at 130 % CPU (seen at 22:27) is expected.
24. Reduce the 63 session scopes' share: agent `session-<n>.scope` carry no `memory.low` (intended), confirm that stays true after deploys.
25. Re-run the pool check and read which legs ran.
26. Update `docs/services/llama-chat.md` with the storm cold-load incident (66 GB read, 3.5 h).
27. Update `docs/services/ai-meter.md`: the `fastflowlm` upstream is conditional now.
28. Update `docs/services/papdashboard.md` and `docs/services/paperless.md`: the insight and extraction endpoints point at a dead port by decision.
29. Add a status-report pre-read line for "stutter" to `docs/agents/desktop.md` pointing at this report.
30. Trash `~/.cache/aimeter-hash/` (hash stubs and logs, no longer needed).
31. Add a `memory.swap.current` per-cgroup line to the guard's IO-TOP output so the next storm names swap hogs directly.
32. Write a queued row for `docs/todo/desktop.md`: desktop reclaim floor, unproven, with the measurement to take.
33. Write a queued row for `docs/todo/stability.md`: pool swap bound, first OOM under it to be recorded.
34. Write a `[decision]` row in `docs/todo/ai-stack.md`: FastFlowLM endpoints and package export.
35. Check whether `llama-vlm-cap`'s slice (`system-llama\x2dvlm\x2dcap.slice`) still exists without its service (seen in the cgroup list; `AGENTS.md` says the unit was removed 2026-12-13).
36. Decide whether `system-health.nix` keeps its FastFlowLM rules and `flm-coredumps` walk (lines 913, 1602-1621, 1996, 3065, 3087) for a service that no longer exists.
37. `tests/shared.nix:72` still lists `"fastflowlm"`; confirm what that list pins.
38. `tests/test-port-guard.nix` keeps FastFlowLM legs behind `flmEnabled`; fine while false, remove with the module when the module goes.
39. The `memory-emergency-guard` unit's description still reads "sacrifice FastFlowLM" with both lists empty; rename to what it does.
40. `ports.fastflowlm` and `ports.fastflowlm-backend` in `lib/ports.nix` plus the `allowPorts` exemption in `configuration.nix:1708`: remove with the module.
41. `gatus-coverage-audit.allowPorts` for a dead port: drop once the six env endpoints are re-pointed.
42. Add the 02:55 and 22:27 IO-TOP lines to one table, so the two storm shapes sit side by side.
43. After the floor is believed, lower `MemoryHigh=80G` on `user-1000.slice` no further; document why the ceiling and the floor coexist.
44. Check the pool's first `MemorySwapMax` kill when it happens (`memory.events` `oom_kill` on `tq-agent-pool.service`) and record what task died.
45. Add `IOWeight` to the niri unit (`session.slice/niri.service`), which sits outside `app.slice` and today gets only the user manager's weight.
46. Check `systemd-shape-audit` class 11 passes on the rendered `user@1000.service.d/` drop-in (eval of evo-x2 succeeded, assertions not inspected).
47. Reduce `page-cluster=0` (zram) and `swappiness=100`: record why they were chosen, then measure one change at a time.
48. Add a Gatus or SigNoz rule for "desktop swap above 1 GiB", the direct signal of tonight's failure.
49. Record in `docs/agents/desktop.md` that `helium`'s niceness -8 is already in place and where it comes from (not found in this session).
50. Owner: decide whether the movie machine should run the agent pool at all while a film plays (a `systemctl stop tq-agent-pool` by hand is the cheapest lever tonight).

## g) Questions I could not answer myself

1. **The six dead FastFlowLM endpoints:** should PapDashboard's insight enricher, paperless's four units and the commit daemon move to llama-chat (iGPU, on-demand 43 GB cold load), stay dead, or should those AI features be removed outright?
2. **Is the agent pool allowed to run while you watch a film?** If not, I can add a "movie mode" switch that stops `tq-agent-pool` and the brain's socket for the evening and restores them in the morning.
3. **May the pool's tasks die?** `MemorySwapMax = 4G` means a pool task is OOM-killed when the pool swaps more than 4 GiB. If failing tasks are worse for you than a stuttering desktop, the number has to go up or the bound has to go.

## Evidence paths

- Live reads in this session: `/proc/pressure/*`, `/proc/loadavg`, `/proc/<pid>/io` and `/proc/<pid>/status`, `/sys/fs/cgroup/**/memory.{current,swap.current,events,high,max,swap.max}`, `journalctl -u memory-emergency-guard`, `journalctl -u llama-chat`.
- Hash stub: `~/.cache/aimeter-hash/hash.nix` (to trash).
- Pool check log: `~/.cache/aimeter-hash/pool-check.log` (rc=0).
- Formatter log: `~/.cache/aimeter-hash/fmt.log`.
- Commits of this session's edits (daemon): `c34b610bc`, `c5d1171f8`, `63d994a82`, `1bf1d5a95`, `e446c4676`, `d8784767d`, `fef35c6a2`.
- Related earlier reports: `2026-12-13_14-07_caption-model-still-not-deployed-paused-sessions-stopped-…`, `2026-12-13_10-23_…-movie-pause-froze-owner-ssh-processes-…`, `2026-12-13_06-22_deploy-gate-unopenable-host-io-churn-…`.
