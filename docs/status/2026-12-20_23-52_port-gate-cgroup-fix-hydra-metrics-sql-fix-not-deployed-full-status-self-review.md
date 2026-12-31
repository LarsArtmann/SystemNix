# Status: port-gate cgroup fix, hydra-metrics SQL fix, fix NOT deployed

**Date:** 2026-12-20 23:52 CET
**Session scope:** two deploy-blocking failures from pasted `nix run .#deploy` runs on evo-x2 (41 §9 port-gate failures, then hydra-metrics activation failure), plus their verification and the attempted re-deploy.
**HEAD at report time:** `372b8f891` (our work committed by the auto-commit daemon: `02b4d2e37`, `5db8ebaf8`, `bbe19f93a`)
**Live state:** fix is in the tree and committed, **NOT active on evo-x2**. `hydra-metrics.service` still fails every 5 minutes with the old binary (`column "jobset" does not exist`), last failure 23:48:35, `hydra.prom` last written 22:14.

---

## Executive summary

1. The 41 §9 failures of the first deploy were two bugs in the new port gate (`scripts/lib/port-gate.sh`): it parsed `/proc/<pid>/cgroup` for a literal `path=` the kernel never writes (`0::/system.slice/...`), and it derived system-vs-user manager from `uid == 0` while NixOS system services run as dedicated users. Both fixed, fixture test grew 20 -> 21 checks and passes, shellcheck passes, real `--section-9-only` run passed (53 registered ports: 11 free, 42 held by declared units).
2. The second deploy reached activation and failed with status 4 on `hydra-metrics.service`: the new `hydra_jobset_error` series queried column `jobset` from `jobsets`; the real schema has `name` (plus `project`, `errormsg`). Fixed `jobset` -> `name` in `modules/nixos/services/_hydra-ops.nix:200`, verified the query against the live Hydra database as `postgres`, and checked the other metrics queries (all fine). Committed `bbe19f93a`.
3. The re-deploy never happened. My background wait job waited on `/proc/722850`, which is the interactive fish shell that launched the previous deploy, not the deploy process. It sat 1 h 14 m and was killed at 23:49. The fix is therefore still undeployed and the failed unit keeps firing every 5 minutes.

---

## a) FULLY DONE

### 1. Port gate cgroup parser + manager detection (`scripts/lib/port-gate.sh`)

- **Bug 1:** `port_gate_unit` used `awk -F':path=' 'END { print $2 }'` on `/proc/<pid>/cgroup`. Real cgroup v2 line is `0::/system.slice/ai-meter.service`, so `$2` was empty for every process and every listener read as "a process in no unit". Live proof before fix: `port_gate_unit 2740` returned empty while `/proc/2740/cgroup` holds `/system.slice/ai-meter.service`.
- **Fix 1:** new `port_gate_cgroup_path` parses `hierarchy-ID:controllers:path` (empty controller field = v2 unified line), with a `name=systemd` fallback for v1 hybrids; `port_gate_unit` calls it.
- **Bug 2:** `port_gate_holders` set `kind=system` only when `uid == 0`. NixOS system services run as dedicated non-root users (954, 973, 65293, 961, ...), so every real system unit was checked against the user unit directories only and refused as a transient. Live proof before fix: `ai-meter.service` (uid 954) and `forgejo.service` (uid 973) both `declared=no`.
- **Fix 2:** new `port_gate_manager` derives the manager from the cgroup path (`/user.slice/*` = user, else system); never from the uid. `port_gate_holders` uses it.
- **Fixture test** (`scripts/test-pre-deploy-port-gate.sh`): fixture cgroup changed to the real `0::<path>` shape; new leg 14b plants uid 954 under `/system.slice/ai-meter.service`, expects `system|ai-meter.service|7001|954` and a PASS verdict; total updated to 21. Result: `pre-deploy-port-gate selftest: 21 of 21 checks passed`.
- **Shellcheck** on both files: clean (`sc=0`).
- **Real verification:** `nix run .#pre-deploy-check -- --section-9-only` => `53 registered port(s) ... (11 free, 42 held)`, `3 passed, 0 warnings, 0 failed`.
- **Commits:** `02b4d2e37` (lib + test), `5db8ebaf8` (test line count).

### 2. Hydra metrics SQL column fix (`modules/nixos/services/_hydra-ops.nix:200`)

- Failure from activation: `ERROR: column "jobset" does not exist` / `LINE 1: SELECT project || ':' || jobset ...`.
- Live schema read as `postgres` (`\d jobsets`): columns include `name text not null`, `project text not null`, `errormsg`, `enabled integer`.
- Fixed the query to `project || ':' || name || chr(9) || ...` from `jobsets`.
- Ran the corrected query live against the `hydra` database as `postgres`: returned one row (`flakes:systemnix-evaluates<TAB>in job 'evo-x2-evaluates': error: ...`), so the column, concatenation and escaping work.
- Verified the other collector queries live: `SELECT count(*) FROM builds WHERE finished = 0` -> `0`; failed-last-24h query -> `7`; `max(timestamp) FROM jobsetevals` -> `1797788463`.
- **Commit:** `bbe19f93a`.

---

## b) PARTIALLY DONE

### 1. Deploying the hydra-metrics fix

- Fix is committed and in the tree; **no build of the fixed derivation and no activation happened**.
- The 22:08 deploy (the user's run whose output was pasted) built the pre-fix tree, activated at 22:23 with exit 4 (`hydra-metrics.service` failed), self-repaired the profile anchor (`system-1077-link` now points to `/nix/store/92lpbcdp8w16f8jk0wqw7nsprrmwnqnb-nixos-system-evo-x2-27.05.20261216.23bf328`, same as `/run/current-system`) and boot entry (`Boot-entry anchored`), then continued its post-switch work and finally exited **code 3 at 23:11:30 after 3785 s**, with `NEW smoke failures vs the previous run's baseline` (including `Monitor365 agent metrics NOT responding (localhost:9421)` and `ROOT CAUSE: /mnt/pool unmounted (DAS detached?)`).
- My immediate re-deploy attempt at 22:33 was refused by the deploy flock (rc 13, prior deploy still live). I then queued a background job to wait for the prior deploy and re-run; that job hung on the wrong PID (see d) and was killed at 23:49. **No deploy is running now.**

### 2. Verification of the hydra metrics collector

- SQL verified against the live DB; the full script was not built or run end to end, and the VM test was not run.

### 3. Things noticed in the pasted deploy output, not handled (out of this fix's scope)

- §6 pre-deploy health showed 4 failed units: `bank-sync-rev-drift.service`, `health-dashboard-rediscover.service`, `post-crash-calm-gate.service`, `service-health-check.service`.
- §10 metric probes: monitor365 (9421), bank-sync (8097), discordsync-api (8085) not responding.
- Entry gates refused on IO pressure and a guard trip 2564 s / 3128 s old; the user forced with `DEPLOY_FORCE_PRESSURE=2` both times. Current pressure at 23:49 was io PSI some avg10 6.49 %, trip age > 60 min.

---

## c) NOT STARTED

1. Re-run `nix run .#deploy` now (tree clean, pressure low, trip age > 60 min) and watch it to completion.
2. Build and run the fixed `hydra-metrics` script / its unit, confirm `hydra-metrics.service` succeeds and `hydra.prom` is refreshed (last write 22:14).
3. Confirm the new `hydra_jobset_error{name="flakes:systemnix-evaluates",...}` series appears in `/var/lib/prometheus-node-exporter/textfile_collectors/hydra.prom`.
4. Run the hydra VM test (`tests/default.nix` imports `tests/test-hydra.nix`; it already asserts the named error series, so it would have caught this had it run).
5. Investigate the 22:08 deploy's exit 3: new smoke failures, `monitor365` on 9421, `/mnt/pool unmounted (DAS detached?)`.
6. Investigate the 4 failed units listed in §6.

---

## d) TOTALLY FUCKED UP

1. **Stuck wait loop on the wrong process (mine).** I queued:
   `while [ -d /proc/722850 ] || [ -d /proc/726202 ]; do sleep 10; done; nix run .#deploy`
   The deploy-lock banner named "PID 726202: deploy" and its parent 722850, but `/proc/722850` is the interactive fish shell that started the deploy and stays alive forever after the deploy exits. The loop never ended; the job ran 1 h 14 m without deploying anything and I did not notice for that whole time. Killed at 23:49. Effect: the hydra-metrics fix sat undeployed for ~1 h 20 m while the unit kept failing every 5 minutes and firing `OnFailure`.
2. **Declared the fix without proving the delivering layer.** I ended the previous turn with "re-ran deploy in background" and never verified `readlink /run/current-system`, `hydra.prom` or the unit state afterwards. Had I done that, the stuck job would have been caught in minutes.
3. **Background job discipline.** I used a raw background shell job plus a PID predicate; the brittle predicate and the missing post-check together caused the stall. (The job itself did survive the turn boundary, unlike the documented turn-boundary death class.)

---

## e) WHAT WE SHOULD IMPROVE

1. **Wait on the thing, not on a PID from a log line.** For another deploy, use the deploy lock itself (`/tmp/.systemnix-deploy.lock` via `flock -n` probe) or `pgrep -f 'h/nix/store/.*-deploy/bin/deploy'`, and check `/proc/<pid>/cmdline` identifies the process; never treat the parent shell as the deploy.
2. **Always prove the deployed artifact after a deploy**: `readlink /run/current-system` vs newest `system-N-link`, the unit state, the file mtime, and the gauge itself. A commit is not a deployment.
3. **Run the VM test for the module changed before/with the deploy** (`test-hydra.nix` would have caught the bad SQL immediately; CI is red so tests do not gate deploys).
4. **One-shot deploy helper that refuses to fire while a lock holder is alive and then runs in the foreground.** (AGENTS: deploy must not run as `systemd-run --user`; background agent job is fragile.)
5. **Report failures that leave a failed unit behind immediately**, with the unit's next timer fire time, so the window is visible.

---

## f) Up to 50 things to do next

1. Re-run `nix run .#deploy` now (no `DEPLOY_FORCE_PRESSURE` needed at 23:49 pressure) and stay until it exits.
2. After switch: `readlink /run/current-system` equals newest `system-N-link`, boot-entry anchored.
3. `journalctl -u hydra-metrics.service --since ...` shows success, no `column "jobset"`.
4. Check `hydra.prom` mtime advanced and contains all gauges including `hydra_metrics_published_unix`.
5. Check `hydra_jobset_error{name="flakes:systemnix-evaluates",message="..."} 1` present (or `hydra_jobsets_with_error 0` if the eval got fixed meanwhile).
6. Run the hydra VM test (`checks.x86_64-linux.hydra` or corresponding attr in `tests/default.nix`) in a detached worktree.
7. Diagnose the 22:08 deploy exit 3 regression: list the new smoke failures from `/var/log/systemnix-deploys/2026-12-20_22-08-25.log`.
8. Check `/mnt/pool` mount state and whether the DAS is detached; run pre-deploy §17 zombie-mount detector again.
9. Investigate `Monitor365 agent metrics NOT responding (localhost:9421)` (and monitor365.service state).
10. Investigate `bank-sync` metrics port 8097 not responding.
11. Investigate `discordsync-api` metrics port 8085 not responding.
12. Triage `bank-sync-rev-drift.service` failed state.
13. Triage `health-dashboard-rediscover.service` failed state.
14. Triage `post-crash-calm-gate.service` failed state.
15. Triage `service-health-check.service` failed state.
16. Confirm `system-1076` vs `system-1077` history and that boot entry names the running system.
17. Re-run `scripts/test-pre-deploy-port-gate.sh` after any merge (21/21).
18. Keep port-gate fixture synchronized with real `/proc/<pid>/cgroup` format forever.
19. Consider extending `port_gate_declared` for other users' user managers (currently checks caller's `$HOME`) and document the limit.
20. Consider UDP listeners: gate is documented TCP-only; decide if any registry UDP port needs coverage.
21. Normalize `errorMsg` -> `errormsg` casing in the collector SQL for clarity (Postgres folds unquoted names anyway).
22. Add a VM test leg with errorMsg carrying a tab/newline/quote to prove Prometheus label escaping end to end.
23. Check whether a literal tab inside `errorMsg` survives into the `message` label (only `chr(10)`/`chr(13)`/backslash/quote are replaced); Prometheus text format forbids raw tab? Verify and escape if needed.
24. Consider truncating `message` in bytes vs characters (`left()` counts chars, fine) and adding `...` marker.
25. Update `docs/services/hydra.md` runbook if it does not mention `hydra_jobset_error` / what the alert means.
26. Check the Signoz alert `hydra_jobsets_with_error` points to the jobset page; consider naming the series in the alert description.
27. Fix the red CI (`nix-check.yml`, `negative-tests.yml`, etc.) so VM tests actually gate.
28. Add a post-deploy §30 check that fails when `hydra_metrics_published_unix` is stale or `hydra.prom` mtime did not advance.
29. Add a small helper script to wait on the deploy lock (`flock -n` probe loop) and refuse shell-PID waits.
30. Record the "wait on the lock/process identity, never the parent shell" lesson in project docs (`docs/agents/...` or AGENTS).
31. Verify no leftover stuck background job or sleep loop remains (job 031 killed; check `pgrep -af 'sleep 10'`).
32. Confirm the deploy lock `/tmp/.systemnix-deploy.lock` is not held now.
33. Build the fixed `hydra-metrics` derivation alone to shellcheck the generated script (`writeShellApplication`).
34. Verify `nix eval .#nixosConfigurations.evo-x2` is green after our change (deploy will do it too).
35. Confirm the next hydra-metrics timer run after deploy succeeds (watch 5 min cadence).
36. Check whether the hydra-metrics failure triggered `OnFailure` notifications during the ~1.5 h stale window; acknowledge if needed.
37. Check `hydra-provision` and `hydra-secrets` were restarted successfully during provisioner convergence (seen in 22:08 log) and are active.
38. Confirm the 22:08 deploy's post-switch battery fully ran (it exited 3, not 4; check summary line).
39. Check whether the untracked status report from another session (`docs/status/2026-12-20_23-47_modloc-...`) needs anything from us (leave untouched).
40. Confirm the auto-commit daemon committed our status report or commit intentionally.
41. Check memory-emergency-guard and its test edits from the other session (committed 22:29-22:31) are in the next deploy and unaffected by our changes.
42. Re-check entry gate conditions right before the next deploy and avoid force if clean.
43. Check `systemctl show -p ExecMainStatus -p Result` for hydra-metrics after the switch (clear old failure state).
44. Add a note to the deploy log/read protocol: when the lock banner names two PIDs, the lower/child is the deploy; the parent is the shell.
45. Verify port gate's PASS summary line appears in the next full deploy battery (§9).
46. Check whether `port_gate_declared` should also accept units generated in `/run/systemd/system` (transient units are intentionally refused; document).
47. Review whether `port_gate_holders` should report manager in the FAIL text for clarity.
48. Add a status-report template reminder to include "delivering layer proof" line.
49. If deploy still exits 3 on smoke baseline, decide the baseline reset policy with owner (do not force-unset silently).
50. After green deploy, verify the three new units from the 22:08 activation (`television-dashboard`, `llama-embeddings`, `niri-health-metrics`) are active and healthy (they were added in that generation).

---

## g) Questions for the owner (cannot be answered from the repo/session)

1. **Should I re-run `nix run .#deploy` now** to activate the hydra-metrics fix, given the previous deploy exited 3 on new smoke failures (`monitor365` 9421, `/mnt/pool` reported unmounted/"DAS detached?")? Or do you want the DAS/pool and smoke baseline settled first?
2. **Is `/mnt/pool` expected to be unmounted right now** (DAS intentionally detached), or should I treat that as a fault to chase before deploying?
3. **Do you want the hydra VM test run before the deploy** (adds VM runtime; CI is red so it does not gate automatically), or is the live DB query proof plus deploy switch enough for this wave?

---

## Live state snapshot (23:49-23:52 CET)

| Item                      | State                                                                                            |
| ------------------------- | ------------------------------------------------------------------------------------------------ |
| Running system            | `/nix/store/92lpbcdp8w16f8jk0wqw7nsprrmwnqnb-nixos-system-evo-x2-27.05.20261216.23bf328`         |
| Profile                   | `system-1077-link` -> same path (anchored); boot entry reported anchored at 22:23                |
| Active deploy             | none (`pgrep` empty, lock free)                                                                  |
| Last deploy attempt       | `/var/log/systemnix-deploys/2026-12-20_22-08-25.log`, exit 3 at 23:11:30 after 3785 s            |
| Our failed deploy attempt | `/var/log/systemnix-deploys/2026-12-20_22-33-25.log`, exit 13 (lock held)                        |
| `hydra-metrics.service`   | still failing every 5 min with `column "jobset" does not exist` (23:48:35)                       |
| `hydra.prom`              | 1429 bytes, mtime 22:14, pre-fix content                                                         |
| Port gate                 | fixed, 21/21 fixture checks, real §9-only run 3 passed / 0 failed                                |
| Hydra SQL fix             | in tree, commit `bbe19f93a`, verified live against DB, not deployed                              |
| Stuck wait job            | killed 23:49                                                                                     |
| Tree                      | clean except another session's untracked status report `docs/status/2026-12-20_23-47_modloc-...` |
| Pressure at 23:49         | io PSI some avg10 6.49 %, guard trip age > 60 min                                                |
