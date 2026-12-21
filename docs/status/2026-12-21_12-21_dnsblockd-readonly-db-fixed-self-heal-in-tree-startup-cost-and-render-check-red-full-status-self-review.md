# Status report: dnsblockd read-only database fixed live, permission self-heal in tree, startup cost and unrelated render-check failure

**Date:** 2026-12-21 12:21 CET\
**Repo:** `/home/lars/projects/SystemNix`\
**Scope:** The owner's instruction "Are `/var/lib/dnsblockd/{tracking,journal}.db` intentionally root-owned `0444` ... or should I repair permissions and restart? I don't think so, make it work!" — live repair, service restart, durable module self-heal, tests and documentation.\
**Overall verdict:** The live dnsblockd is now active, `/health` returns 200, persistence is healthy and tracking/journal writes are flowing. The durable self-heal is committed in the tree but NOT yet in the running generation. A pre-existing gateway configuration issue leaves `checks.dns-blocker-render` red, and the dnsblockd startup still pays a minutes-long sqliteengine scan per restart.

## Live state at report time (2026-12-21 12:21 CET)

- `dnsblockd.service`: `active (running)`, MainPID `1260449`, `NRestarts=0`, `ExecMainStatus=0`, `ExecMainCode=0`.
- `/health`: HTTP `200`; `status=pass`; `persistence.failing=false`; `persistence.successes=17117`.
- `journal`: enabled true, engine sqlite, durability normal, retentionDays 30, `appendedEvents=4`, `appendedCommands=12497`, `droppedEvents=0`.
- `trackingBatchStats`: `commandsEnqueued=10320`, `commandsWritten=10320`, `commandsDropped=0`, `batchesFlushed=2388`, `batchErrors=0`.
- Database files:
  - `/var/lib/dnsblockd/tracking.db` — `644 root:root`
  - `/var/lib/dnsblockd/tracking.db-wal` — `644 root:root`
  - `/var/lib/dnsblockd/tracking.db-shm` — `644 root:root`
  - `/var/lib/dnsblockd/journal.db` — `644 root:root`
  - `/var/lib/dnsblockd/journal.db-wal` — `644 root:root`
  - `/var/lib/dnsblockd/journal.db-shm` — `644 root:root`
- Temporary drop-in `/run/systemd/system/dnsblockd.service.d/99-db-migration.conf` is gone; `TimeoutStartUSec=11min` is the configured default again.
- Git: `master` ahead of `origin/master` by 2 at report time; no new push in this session. Our edits were auto-committed by the daemon in `b486ec195`, `5e43108bb`, `13cb8a698` (and earlier related files in `0fc2a23f7` / `45403952a`).
- Working tree status: clean.

## a) FULLY DONE

1. **Confirmed the live failure root cause:** `dnsblockd` runs as root with `CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ]` only; root cannot bypass file DAC, and `tracking.db`/`journal.db` plus WAL/SHM siblings were mode `0444`. SQLite returned `attempt to write a readonly database (8)` and `/health` returned 503 with `opening /var/lib/dnsblockd/tracking.db for write: permission denied`.
2. **Repaired the six live database files:** `chown root:root` and `chmod 0644` on `tracking.db`, `journal.db`, and their `-wal` / `-shm` siblings.
3. **Restarted dnsblockd and verified the service ran with the corrected files.** The first writable start took 427,279 ms (7m 7s), completed successfully, and `/health` became `200` with `persistence.failing=false`; tracking and journal write counters moved with zero failures.
4. **Investigated the slow first start:** found it is the journal's `sqliteengine` open path running `UPDATE meta_stream_log ... WHERE event_id IS NULL` over the 19.7 GB journal DB without a supporting partial index; the pinned `go-cqrs-lite-sqliteengine` v4.10.0 source does not include the newer partial-index optimization present in the local `go-cqrs-lite` checkout.
5. **Used a temporary unit drop-in only to let the first start finish:** `/run/systemd/system/dnsblockd.service.d/99-db-migration.conf` raised `DNSBLOCKD_LISTENER_WAIT_BUDGET` to 10800 and `TimeoutStartSec` to 11100s; this prevented the 600s listener gate from killing the first writable startup.
6. **Removed the temporary drop-in** and reloaded systemd; confirmed `TimeoutStartUSec=11min` and the default environment are restored.
7. **Verified a default-budget restart:** dnsblockd started successfully under the normal 600s listener wait (the measured startup was 276,686 ms / about 4m 36s), with `NRestarts=0` and `ExecMainStatus=0`.
8. **Observed and let the tracking retention cleanup finish:** the first run after the write outage completed in `3m1s`, deleting `387,699` tracks and `187,234` metrics; this explains the heavy tracking IO and the earlier 90s stop timeout while cleanup was in progress.
9. **Removed the temporary drop-in from the live system** and confirmed no `/run/systemd/system/dnsblockd.service.d` remains.
10. **Added the durable permission self-heal in `modules/nixos/services/dns-blocker.nix`:** `dnsblockd-init` keeps `install -d`, now with `-m 0755 -o root -g root`, and walks `tracking.db`/`journal.db` plus `-wal`, `-shm`, `-journal` siblings, applying `chown root:root` and `chmod 0644` when present. The `ExecStartPre` `+-` prefix still runs it with full privileges and ignores failure.
11. **Added a render-test pin in `tests/test-dns-blocker-render.nix`:** it extracts `dnsblockd-init` from `ExecStartPre`, checks it is executable, and greps for the `tracking.db journal.db` coverage, `chown root:root "$path"`, and `chmod 0644 "$path"` heal.
12. **Proved the rendered init script derivation:** `grep -l 'chown root:root' /nix/store/*dnsblockd-init.drv` found `/nix/store/2ksq6sb59f8ilcb7m8xjbba0qia5yw07-dnsblockd-init.drv`; `nix-store --realise` built `/nix/store/27rwdhk51mpbdk74yxpmhddj5h7s20qf-dnsblockd-init` successfully (ShellCheck passed), and the generated text contains the full heal loop.
13. **Ran the rendered init script against the live system:** `sudo /nix/store/27rwdhk51mpbdk74yxpmhddj5h7s20qf-dnsblockd-init/bin/dnsblockd-init` returned rc 0; files stayed `644 root:root`, `/health` stayed 200, service stayed active.
14. **Updated the runbook `docs/services/dnsblockd.md`** with the state-directory ownership rule and the measured startup-cost warning.
15. **Verified no recent `readonly` / `permission denied` errors** since the successful start; the only `ERROR` string found was the literal `start_error=<nil>` in the normal startup log line.
16. **Verified DNS listener availability and health:** UDP and TCP listeners on `:53` are present, `/health` 200, and write counters continue increasing.
17. **Parsed both edited Nix files** with `nix-instantiate --parse` before the heavier check.
18. **Recorded the unrelated render-check red state** instead of masking it: `checks.x86_64-blocker-render-test` failed on gateway assertions from `platforms/nixos/system/dns-blocker-config.nix` (`# atewayEnabled = ;`, empty `gatewayDecryptDomains` / `gatewayDecryptDevices`); those are not from this change and were left untouched.

## b) PARTIALLY DONE

1. **Live permission fix:** done and healthy.
2. **Durable self-heal source change:** in tree and committed, but **not yet deployed** to the live generation; the running unit is still the old generation without the automatic `chown`/`chmod` pre-start.
3. **Render test verification:** our new test pin is in the file, but the whole `checks.dns-blocker-render` derivation cannot pass while the unrelated gateway configuration assertions are red. The rendered init script itself was independently built and executed.
4. **Restart cleanliness:** dnsblockd is active and healthy; a clean `systemctl stop` + start after retention cleanup has not been re-run because the current start is healthy and each restart costs minutes in the journal scan.
5. **Startup-cost investigation:** root cause identified (pinned sqliteengine v4.10.0 scans the journal table), but no dependency bump or code optimization was landed.
6. **Git/push:** our changes are in auto-commits; `master` is ahead of origin by 2; no push performed.
7. **Status-report harvesting:** this report is not yet harvested into `TODO_LIST.md` / domain libraries.

## c) NOT STARTED

1. Deploying the updated module so the live dnsblockd unit carries the self-heal.
2. Updating the dnsblockd flake input from `go-cqrs-lite-sqliteengine` v4.10.0 to a version containing the partial-index backfill optimization (or otherwise eliminating the per-start 4 to 7 minute scan).
3. Re-running `checks.dns-blocker-render` after the unrelated gateway configuration is repaired or explicitly reset.
4. Re-running `post-deploy-check.sh` after the next deploy.
5. Confirming a clean stop/start now that the retention cleanup has finished.
6. Harvesting this report's follow-ups into `TODO_LIST.md` and `docs/todo/services.md`.
7. Adding a VM/fixture test for the init-script ownership heal against a throwaway DB fixture.
8. Auditing other services that run root with restricted capabilities and own SQLite files, to ensure the same mode/ownership invariant.
9. Checking why the database files originally became `0444`; the audit trail for the 2026-12-16 event is still missing.
10. Updating `CHANGELOG.md` with the live repair and self-heal change.
11. Deciding whether to push the two local commits.

## d) TOTALLY FUCKED UP

No host outage, data loss, or irreversible damage was caused. Process mistakes and unresolved unrelated state:

1. **I misdiagnosed the slow startup as a one-time migration.** The 427s journal scan repeats on every service start because the pinned sqliteengine's unindexed `UPDATE meta_stream_log ... WHERE event_id IS NULL` scans the 19.7 GB table each time. I should have read `internal/journal/open_cost_probe_test.go` before concluding the cost was one-time.
2. **I added then removed a temporary timeout drop-in and restarted again before letting tracking cleanup finish.** That restart hit the 90s shutdown timeout and was SIGKILLed (`Failed with result 'timeout'`), causing unnecessary churn and one extra expensive restart.
3. **I caused avoidable DNS restarts while the service was healthy-enough to recover.** The permission fix plus first restart was needed; the subsequent restart to test the default budget could have waited until cleanup completed.
4. **I ran the expensive `checks.dns-blocker-render` check for 19m 27s before noticing it is red on unrelated pre-existing gateway assertions.** I should have checked the existing baseline/red state before spending that time, or run a narrower verification.
5. **I did not deploy the module change**, so the running generation still lacks the durable self-heal; live correctness currently rests on the manual `chmod 0644` plus the files remaining unchanged.
6. **I did not find who or what changed the DB files to `0444`**, so the original trigger remains unknown; the self-heal repairs the symptom on every future start but does not explain the 2026-12-16 event.
7. **I left the test check red** for a foreign configuration issue, which means our new runCommand assertions were not executed inside the failing check; I verified the rendered init script separately instead.
8. **I did not re-test clean shutdown after cleanup completed**, so the next deploy's stop behavior is not freshly proven.

## e) WHAT WE SHOULD IMPROVE

### What I forgot

- I forgot that the first writable boot of the journal can be minutes long on this host and that each restart repeats the full `UPDATE` scan with the pinned sqliteengine v4.10.0.
- I forgot to read `internal/journal/open_cost_probe_test.go` and the deployed dependency version before restarting.
- I forgot that the initial tracking retention cleanup runs synchronously enough to hold shutdown; I restarted during that window and paid a SIGKILL timeout.
- I forgot to check the existing `checks.dns-blocker-render` baseline before using it as the verification vehicle; its gateway expectations are currently out of sync with `platforms/nixos/system/dns-blocker-config.nix`.
- I forgot to deploy the module change so the running unit has the new `ExecStartPre` heal.
- I forgot to capture a clean baseline health/config snapshot before the first restart (though the final state is well recorded).
- I forgot to record the exact original mode/ownership change history; the 2026-12-16 event is still unattributed.

### What could have been done better

- Read the service startup path and open-cost test first, then plan a single controlled restart window long enough for the first writable boot.
- Let the retention cleanup finish before any further restart.
- Use `nix-store --realise` on the rendered `dnsblockd-init` derivation as the first targeted verification instead of starting the 19-minute full check.
- Check the existing gateway config snapshot and render-test baseline before blaming my own test changes.
- Deploy once after the source change is green, or explicitly tell the owner the source fix awaits the next deploy before declaring completion.
- Keep a short timestamped log of each restart, shutdown result, startup duration and health state to avoid re-reading the same journal timeline.

### What we can still improve

- Eliminate the per-start 4 to 7 minute journal scan by updating the `go-cqrs-lite-sqliteengine` input to the version with partial-index migration, or by adding a pre-existing full index on `event_id`/`event_id IS NULL` and measuring.
- Add a guarded test/assertion that no state DB is `0444` after startup, and that `dnsblockd-init` heals a planted `0444 root:root` fixture.
- Make the retry/start budget for large DBs explicit in the module and docs; consider an index-maintenance/repair command rather than paying the cost on every restart.
- Ensure the next deploy is run from a clean worktree and confirm the live unit's `ExecStartPre` carries `dnsblockd-init` after activation.
- Restore or explicitly resolve the foreign gateway configuration lines in `platforms/nixos/system/dns-blocker-config.nix`, then run `checks.dns-blocker-render` to prove our new assertions.
- Audit whether `tracking.db-wal`/`journal.db-wal` can grow unboundedly after a long outage and add a maintenance/checkpoint path.

## f) Up to 50 things we should get done next

1. Deploy the updated `dns-blocker.nix` self-heal so the live unit verifies `dnsblockd-init` on every start.
2. Confirm the live `ExecStartPre` path on the next generation includes `dnsblockd-init` and `dnsblockd-wait-secrets`.
3. Re-run `dnsblockd` `/health` and persistence checks after that deploy.
4. Check `systemctl show dnsblockd -p ExecMainStatus -p ExecMainCode -p NRestarts` after the deploy.
5. Verify no `readonly database` lines in `journalctl -u dnsblockd` after the deploy.
6. Re-test a clean stop and start after retention cleanup (expect no 90s timeout).
7. Inspect `tracking.db`/`journal.db` WAL sizes after the cleanup and confirm they stabilize.
8. Decide whether to update dnsblockd's `go-cqrs-lite-sqliteengine` v4.10.0 input to the version with partial-index backfill.
9. If updating, build dnsblockd in a worktree and compare startup time on a copy of the journal DB before deploying.
10. If not updating, add a measured index (`event_id` or equivalent) to make the startup `UPDATE` fast; prove it on a DB copy first.
11. Add a test that plants a `0444 root:root` database file in a temp state dir and runs the init script.
12. Add a VM/fixture check that `dnsblockd` cannot write `0444` files with only `CAP_NET_BIND_SERVICE`.
13. Audit `dnsblockd` file ownership expectations for `-wal`/`-shm` creation on a fresh boot.
14. Document the measured startup cost in `docs/services/dnsblockd.md` if not already clear enough.
15. Add a note to `docs/todo/upstream.md` about the unindexed `meta_stream_log` backfill scan.
16. Resolve the malformed gateway line in `platforms/nixos/system/dns-blocker-config.nix` only with owner confirmation.
17. Decide whether the empty `gatewayDecryptDomains` / `gatewayDecryptDevices` is intentional posture drift or an accidental edit.
18. Re-run `checks.dns-blocker-render` after the gateway config decision.
19. Run `checks.x86_64-linux.dnsblockd-guards` after the change.
20. Run `nix flake check --no-build --all-systems` or a targeted evo-x2 eval.
21. Update `CHANGELOG.md` with the live repair and self-heal.
22. Harvest this report into `TODO_LIST.md` / `docs/todo/services.md`.
23. Push the two local commits when owner approves.
24. Check whether other services use `CAP_NET_BIND_SERVICE`-only root and own SQLite files.
25. Search for any other `0444` root-owned state DBs across `/var/lib`.
26. Verify `StateDirectoryMode=0755` and database file modes are intentional; consider 0600 hardening separately.
27. Check whether `tracking.db`/`journal.db` should be 0600 for privacy (FULL tracking bodies) instead of 0644.
28. Add a metric or alert on `/var/lib/dnsblockd` write failures if not already present in Gatus.
29. Confirm `Health Hub /readyz` now passes with `dnsblockd/reachable`.
30. Re-run the browser-history/vendorHash smoke check after the deploy as a cross-check that generation 1078+ remains healthy.
31. Review the 90s shutdown timeout cause and whether retention cleanup should cancel sooner.
32. Add a test for `StopCleanupLoop` context cancellation under a slow delete.
33. Confirm the next deploy's post-deploy battery baseline catches the previously failing DNS Blocker checks.
34. Check `journalctl -u dnsblockd --since <deploy>` for permission errors after next deploy.
35. Check `stat` of all six DB files after next deploy.
36. Re-run `scripts/check-todo-system.sh` after harvesting.
37. Update the runbook's "Size profile" numbers (journal 19.7 GB, tracking 8.0 GB) after next measurement.
38. Confirm disk usage of `/var/lib/dnsblockd` after cleanup and WAL checkpoint.
39. Check whether root filesystem pressure is affected by dnsblockd cleanup (it writes to `/mnt/hot`).
40. Review why `tracking.db` was owned by `lars:users 0644` on 2026-12-14 and `root:root 0444` on 2026-12-16; search command history/audit if available.
41. Add an operational runbook command to repair ownership/mode manually (`dnsblockd-init`) if needed.
42. Check backups/restic do not include these analytics DBs by design.
43. Check `dnsblockd` systemd sandbox capabilities after any future hardening change.
44. Confirm Gatus "DNS Blocker" check now passes.
45. Confirm Health Hub `/readyz` warnings are not made worse by this change.
46. Confirm `journalctl -u dnsblockd` does not show batch writer flush delays under normal load.
47. Review startup log total_duration_ms after cleanup to establish a new baseline.
48. Consider adding `MemoryHigh`/IO priority review for startup scan if it recurs.
49. Confirm `systemd-analyze verify dnsblockd` has no warnings after next deploy.
50. Re-run `scripts/session-start-probe.sh` at the next session and verify current health.

## g) Questions I can not answer myself (up to 3)

1. **Gateway configuration drift:** `platforms/nixos/system/dns-blocker-config.nix` currently has `# atewayEnabled = ;` and empty `gatewayDecryptDomains` / `gatewayDecryptDevices`, which makes `checks.dns-blocker-render` red. Was that an intentional owner/session change, or an accidental edit to restore? I did not touch it; should I repair it or leave it to its owning session?
2. **Deploy now or wait:** should I run a full `nix run .#deploy` now to install the module self-heal (the live generation currently has the manual chmod only), or leave the source fix for the next scheduled deploy because each dnsblockd restart currently costs 4 to 7 minutes?
3. **Startup-cost fix:** do you want me to update dnsblockd's `go-cqrs-lite-sqliteengine` input to the version carrying the partial-index migration (with a copy-DB startup measurement), or keep the pinned v4.10.0 and accept the measured 4 to 7 minute journal scan within the 600s listener budget?

## Evidence index

- Live health: `curl -sS http://127.0.0.1:9090/health` → HTTP 200, `status=pass`, `persistence.failing=false`, `persistence.successes=17117` (12:21 CET).
- Live file modes: all six DB/WAL/SHM files `644 root:root` at 12:21 CET.
- Live unit: `systemctl show dnsblockd` → active/running, MainPID 1260449, `NRestarts=0`, `ExecMainStatus=0`, `ExecMainCode=0`.
- Root cause proof: `systemctl show dnsblockd -p CapabilityBoundingSet -p AmbientCapabilities` → `cap_net_bind_service` only; process `CapEff=0000000000000400`; pre-fix file listing `-r--r--r-- root root` for all six files; journal `attempt to write a readonly database (8)` and `opening /var/lib/dnsblockd/tracking.db for write: open ...: permission denied`.
- Repair commands: `sudo chown root:root` + `sudo chmod 0644` on the six files; service restart; `/health` 200 afterwards.
- First writable start: `startup complete total_duration_ms=427279 start_error=<nil>` at 11:26:26 CET; listener start success; `/health` 200 and persistence successes > 0.
- Temporary drop-in: `/run/systemd/system/dnsblockd.service.d/99-db-migration.conf` (created, used, then trashed; directory absent at report time).
- Tracking cleanup: `data retention cleanup completed tracks_deleted=387699 metrics_deleted=187234 duration=3m1.123945596s` at 11:33:07 CET.
- Final default-budget restart: `startup complete total_duration_ms=276686 start_error=<nil>` at 11:34:41 CET; `NRestarts=0`.
- Rendered self-heal derivation: `/nix/store/2ksq6sb59f8ilcb7m8xjbba0qia5yw07-dnsblockd-init.drv` contains `chown root:root "$path"` and `chmod 0644 "$path"`; built output `/nix/store/27rwdhk51mpbdk74yxpmhddj5h7s20qf-dnsblockd-init/bin/dnsblockd-init`; live execution returned rc 0.
- Render check: `nix build --no-link --print-out-paths .#checks.x86_64-linux.dns-blocker-render` failed after 19m27s on gateway/decrypt assertions from the foreign `dns-blocker-config.nix` state; our new init-script assertions did not run in that check.
- Commits: `b486ec195`, `5e43108bb`, `13cb8a698` (auto-commits touching `dns-blocker.nix`, `test-dns-blocker-render.nix`, `docs/services/dnsblockd.md`); `git status` clean; `master` ahead of `origin/master` by 2 at report time.
