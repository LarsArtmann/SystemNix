# llama-rag leak collector blind to its own server: CAP_SYS_PTRACE fix in tree, not live — status, 2026-11-29 04:50 CET

**Clock:** 2026-11-29 04:49:57 CET. **Task:** incident fix task `000001a222e6d35f0762a63d412900000000` (Gatus "AI/llama.cpp Leaked Instances", first seen 2026-11-28 17:00 CET). **Boot:** `56ba232e` (up since 2026-11-28 10:46). **Running system:** generation 1034 (`evo-x2-26.11.20261124.58d0d3e`). **HEAD at writing:** `75b9212ae`.

**One sentence:** the alert is a standing false positive with no leaked process behind it; the cause is fixed in the tree (daemon commits `62d587446`, `a529bd8f1`, `5597fdf86`) and is NOT live, so the check stays red until a root deploy. Verdict recorded: `blocked`, reason `deploy-pending-root`.

## Root cause

`llama-rag-leak-metrics` runs as root with `CapabilityBoundingSet=CAP_FOWNER CAP_DAC_OVERRIDE`. `llama-embeddings` runs as `lars`. `ss -tlnp` maps a socket to its pid only through `/proc/<pid>/fd`, which a uid mismatch forbids without `CAP_SYS_PTRACE`. The healthy `:8848` listener printed no `users:(...)`, the collector's `grep -F "pid=${pid},"` found nothing, and the one healthy server counted as leaked.

## Evidence gathered this run

- **Metric history (SigNoz, 2026-11-20 to 11-29):** joining `llama_rag_leaks_present` against `node_systemd_unit_state` for `llama-embeddings.service`: `leaks_present` read 1 in 11,543 of 11,569 scrapes with the unit active. It read 0 only while the unit was down (the `Job llama-embeddings.service/start failed with result 'dependency'` lines after calm-gate failures: 11-22 21:51, 11-23 19:25, 11-24 21:46, 11-25 12:07, 11-28 11:47).
- **Why it fired at 17:00 on 11-28:** the unit came back at 16:25 (generation 1034 activation) after being dark since boot.
- **Live state (unprivileged):** the `llama-embeddings.service` cgroup holds exactly one process, PID 2756327, listening on `127.0.0.1:8848` since 17:04:42. The textfile reads `llama_rag_leaked_instances 1`, `leaks_present 1`, `scrape_errors 0`.
- **Mechanism A/B:** the same `ss` 7.3.0 binary names the uid-1000 listener's pid for a uid-1000 reader and for no reader lacking the cap (`readlink /proc/2756327/fd/5` denied under `unshare -U -r`, `socket:[55499847]` as lars). Listeners owned by uid 0, 64707, 979, 964 show no pid to lars.
- **Collector's live capability set (captured 04:50:00.272, `/proc/<pid>/status`):** the unit's `ss` child (pid 988614) ran as uid 0 with `CapEff`, `CapPrm` and `CapBnd` all `000000000000000a` (DAC_OVERRIDE + FOWNER, bit 19 unset) and `NoNewPrivileges 1`. Its `pgrep` child (pid 988905) and the script show the same set.
- **The deployed script, run by a reader that can read the fd table:** the generation 1034 store script with only its output directory redirected, run as uid 1000 (the server's uid), writes `llama_rag_leaked_instances 0`, `llama_rag_leaks_present 0`, `llama_rag_scrape_errors 0`. Same script, same binaries, same sockets: the verdict flips on fd readability alone.
- **Ruled out:** the generation 1034 iproute2 bump (7.2.0 to 7.3.0). Output format identical. The collector unit body is unchanged since generation 995 (2026-11-10). The iproute2 `ss` reads `/proc/<pid>/fd/` (strace).
- **Journal on 11-26 07:15:** a `systemctl start llama-rag-leak-metrics` plus the timer run wrote 0 while the unit was active, then 07:20 wrote 1 again. Not explained (26 such transitional samples exist); it does not change the picture.

## Change (in tree)

| File                                   | Change                                                                                                                                                               |
| -------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `modules/nixos/services/llama-rag.nix` | `CAP_SYS_PTRACE` added to the collector's `CapabilityBoundingSet`; module assertion on the rendered unit fails eval with "CapabilityBoundingSet lost CAP_SYS_PTRACE" |
| `scripts/negative-test-lints.sh`       | `CASES=ragleak`: `cap-stripped` must throw the marker, `comment-control` must stay green                                                                             |
| `docs/services/llama-rag.md`           | runbook bullet: cause, evidence, post-deploy proof                                                                                                                   |
| `CHANGELOG.md`                         | one entry                                                                                                                                                            |

No explicit commit by this session; the auto-commit daemon swept the four files into heuristic commits.

## a) Fully done

1. Pre-read (`docs/status`, `docs/todo`), session probe, live probe, boot id pinned (unchanged all run).
2. Root cause found and measured (two independent sources: unit journal and SigNoz store).
3. Fix written: one capability, one assertion, two negative legs, runbook and changelog.
4. Verified in tree: rendered evo-x2 `CapabilityBoundingSet = CAP_FOWNER CAP_DAC_OVERRIDE CAP_SYS_PTRACE`; `CASES=ragleak` 2 passed 0 failed (two full toplevel evals); `nix fmt -- --fail-on-change` 0 changed on all four files; shellcheck clean; `module-shape-lint`, `textfile-emission-lint`, `binary-coverage-lint` built rc 0.
5. Interim verdict written early, final verdict written at 04:50.

## b) Partially done

1. **Live proof of the fix.** Not possible from this shell: `sudo -n true` exits 1 (no new privileges). The fix is on disk in git only.
2. **Live capture of the collector's `CapEff`.** Done at 04:50:00 (see Evidence). The first poll loop (04:45) caught nothing: `SECONDS` is empty in the tool shell. An earlier version of this file said the capture had failed; corrected in this revision.

## c) Not started

1. Deploy. Attempted by another session at 04:45:28 and stopped at the pre-switch gate (Run 3 below).
2. Post-deploy proof (three checks below).
3. Status report in the `docs/status/tasks/` closeout shape (this file is the plain status form).

## d) What went wrong

1. **Wrong attribution in the interim verdict.** At 04:41 I wrote that the in-tree fix came "from a sibling session". Wrong: the edits were mine (made at about 04:34), swept by the daemon. I saw my own work in `git log` and read it as foreign. Corrected in the final verdict.
2. **A wrong turn on the kernel rule.** I concluded for a while that the collector could not ever see lars' pid and then spent several queries trying to reconcile that with 0 readings. The reconciliation was the unit being down, visible in one journal query I ran late.
3. **Several wasted ClickHouse queries** (unknown column `time_unix_nano`, unaliased joins, `printf '%04X'` unsupported in the tool shell, `env` blocked in yolo mode, `SECONDS` empty). About six round trips lost.
4. **Wall-clock gap.** The first dispatch (2026-11-28 17:07) ended without a verdict; the second arrived 11 hours later. One observation is not one run.
5. **The edit went through the tool shell edit tools and was parsed in the next call, not the same call** (the AGENTS rule for eval-forced files). The change was one token, parse passed.
6. **Run 2's full verdict went to the wrong file.** At 04:40 `tq verdict --file /tmp/tq-verdict-80321477.json` was used: the first dispatch's path, no run behind it. The live file (`675860665`) then got an interim at 04:41 and the final at 04:50. The stray 2,931-byte file is still in `/tmp`.
7. **This report was first written from a stale reading.** At 04:49:57 the 04:50 capture had not run yet and its line read as a failure. The first version went into the daemon commit `17c94bc48`; this revision corrects it.

## e) What we should improve

1. The collector script swallows `pgrep` errors (`2>/dev/null || true`) and then reports `leaks 0`: a second, fail-open path. Not touched (out of scope).
2. The check is green when the unit is down. A leak gauge alone cannot tell "healthy" from "absent"; the Gatus check could also require the unit active, or the collector could emit `llama_rag_expected_instances` versus seen.
3. `llama-embeddings` does not come back after a post-crash reboot (dark 11-17 to 11-21, and 10:46 to 16:24 on 11-28) until a deploy restarts it. Separate incident, bigger than this one.
4. The dark-guard script (`llama-rag-dark-guard.sh`) has the same bounding set; its port count works, its pid forensic lines cannot name non-root rogues.
5. Verdict value "fixed in tree, deploy needs root" is still an open decision (row in `docs/todo/pipeline.md`). This run used `blocked`, as the map plate task did.
6. Daemon heuristic commits carry no task footer; the queue cannot derive completion from `git log`.

## f) Next (ordered; 1 to 3 close this incident)

1. Deploy: in flight since 04:45:28 (`/var/log/systemnix-deploys/2026-11-29_04-45-28.log`, started by another session, entry gates green, pre-deploy validation running at 04:59). The 11-28 17:40 attempt was blocked at pre-deploy by `attribute 'signoz-retention' missing` at `flake/parts/checks/selftests.nix:489`.
2. After the deploy: a collector run shows `CapEff=000000000000800a` in `/proc/<pid>/status`.
3. After the deploy: `llama-rag-leaks.prom` reads `llama_rag_leaks_present 0` while `llama-embeddings.service` is active, and the Gatus check is green within 15 minutes.
4. Close the `docs/todo/ai-stack.md` watch row "Post-deploy llama-rag verification chain" on both surfaces once 2 and 3 hold.
5. Collector: fail closed when `pgrep` exits 2 or 3.
6. Collector: make "unit active with zero module-owned processes" its own gauge so a dark unit is not a pass.
7. Dark guard: add `CAP_SYS_PTRACE` or drop the pid forensic lines.
8. Investigate why `llama-embeddings` fails its start dependency after every post-crash boot (calm gate `Requires=`).
9. Explain the 26 `active and leaks 0` samples (11-26 07:15 to 07:19 and single-sample blips).
10. Decide the verdict value for "fixed in tree, deploy needs root" (open decision row).
11. Decide whether a fix dispatch may arm the quiescent-deploy watcher (open decision row).
12. Fold the leak collector trap into the `scripts/ai-stack-status.sh` output so `leaks present=1` names the capability cause.
13. `journalctl -u llama-rag-leak-metrics`: log the raw verdict per run (pids seen, pids mapped) so the next diagnosis does not need the store.
14. Re-check `docs/todo/services.md:22` (berth-patterns live verification cluster, `[blocked:deploy]`) after the deploy; it expects `leaks present=0`.
15. FEATURES.md line 121 still says llama-rag is "BROKEN / re-disabled 2026-09-18"; stale since 2026-10-10.
16. `docs/status/tasks/2026-11-29_03-59_task-000001a222e6d3232c597e13569900000000.md` is the Bank-Sync Sync Health closeout (another incident, another session); read in part for its verdict and ask conventions.
17. The deploy process seen running at 04:49 (`depl…` bash, PID 715598) is foreign; whoever owns it should re-check the boot-entry anchor after it.
18. Uncommitted foreign edits at 04:49: `docs/todo/monitoring.md`, `tests/test-ai-meter.nix`.
19. io PSI `some` sat at 30 to 40 percent during the 11-28 evening and 8 percent at 04:39; the deploy gates read it at fire time.
20. `tq tasks` / `tq show` cannot see the queue from a dispatched shell (`TQ_DB` stripped); a run cannot check for a sibling's parked question. Add a queue-side command that works.
21. Tool shell: `SECONDS`, `${PIPESTATUS[0]}`, `printf '%04X'`, fd 3+ redirects, `env` (yolo) are unavailable; a short list in `docs/agents/shell-devtools.md` would have saved this run six round trips.
22. ClickHouse sample table columns are `unix_milli` / `fingerprint`, not `time_unix_nano`; one documented example query in `docs/agents/monitoring.md`.
23. Server timezone handling: the store buckets by server time; always pass `'Europe/Berlin'` in `toDateTime`.
24. The Gatus alert text says "a clean reboot unwinds D-state corpses"; with this cause fixed the text is still right for real leaks. No change.
25. Post-deploy: confirm the FOREIGN journal leg stays silent (no foreign llama-server on 8848/8849 today).
26. Check `llama_rag_leaks_present` does not flap during model load (4 minutes on 11-28 17:00 to 17:04 under IO pressure): one collector cycle can read 1; Gatus needs three failures, so no page expected. Measure once.

## g) Questions I cannot settle myself

1. **Who deploys?** The fix needs root; this shell has none. Do you run the deploy, or may a dispatch arm the quiescent-deploy watcher itself (the open decision row in `docs/todo/pipeline.md`)?
2. **Is the deploy seen running at 04:49 (PID 715598) yours, and should it carry this fix?** If it started before `62d587446` (04:34:48) was HEAD, it may not include it.
3. **Should I write the `docs/status/tasks/` closeout form for this task with the `Task-Queue-ID` footer and commit it?** The session rule forbids committing unless you say so; the daemon would sweep it otherwise.

## Run 3 (2026-11-29 04:58 to 05:15 CET): deploy blocked, task parked on an owner question

- The queue dispatched this task a third time with a new verdict file; the run-2 file was consumed by then. Boot unchanged (`56ba232e`), generation 1034, textfile still `leaks_present 1` (04:55 run), cgroup still PID 2756327 on `:8848`.
- **A deploy by another session (04:45:28, `/var/log/systemnix-deploys/2026-11-29_04-45-28.log`) carried the fix and did not switch.** Pre-deploy battery: 153 passed, 11 warnings, 0 failed, in 1612 s. Stopped at the pre-switch guard-trip recency gate: "the 15s journalctl read TIMED OUT — guard-trip recency UNVERIFIABLE", exit code 12 at 05:12:57. Load average 123 at 05:14.
- **Owner question parked:** `tq ask`, question `3e2a6cfaa1bcb757` (expires 2026-12-02 05:15): who deploys; answer `deployed` (this task verifies the live check and closes) or `close` (close as fixed-in-tree, deploy pending). Reason: three runs in 12 hours, the last two 32 minutes apart; no agent shell has root.
- **Verdict:** `blocked`, reason `deploy-pending-root`, file `/tmp/tq-verdict-1436266984.json`.
- **Post-deploy proof, three parts:** a collector run with `CapEff=000000000000800a`; `llama_rag_leaks_present 0` in the textfile while `llama-embeddings.service` is active; `gatus-alert-relay` logs `endpoint="AI/llama.cpp Leaked Instances" state=resolved` (its trigger line is 11-28 17:00:24).

## Harvest record

Minted: 0 rows (intake cap and the "close as many as you open" rule; the chain is already tracked by the `docs/todo/ai-stack.md` watch row and `docs/todo/services.md:22`). Deliberately not harvested: items 5 to 9 and 12 to 13 of section f (they need the deploy's evidence first). Uncommitted foreign edits untouched.

Task-Queue-ID: 000001a222e6d35f0762a63d412900000000
