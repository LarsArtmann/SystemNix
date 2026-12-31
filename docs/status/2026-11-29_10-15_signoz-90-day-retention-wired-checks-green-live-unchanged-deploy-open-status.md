# SigNoz 90-day retention: wired, checks green, live unchanged, deploy open — status

**Date:** 2026-11-29 10:15 CET (session started 2026-11-28 ~14:00, resumed after two gaps)
**Scope:** `services.signoz.retentionDays` (metrics, traces, logs = 90 days each) and its converger.
**HEAD at writing:** `592e5a0d5` (auto-commit daemon; tree carries this report and two doc edits still uncommitted).
**Live state (read 10:15):** UNCHANGED. API reports metrics 1440 h, traces 360 h, logs 15 days; `system.tables` spot check: `samples_v4` 60 d, `metadata` and `time_series_v4_reduced_1day` 30 d, `signoz_index_v3` and both `tag_attributes_v2` 15 d. No `signoz-retention` unit exists in the running generation (profile `system-1034-link`).

## a) Fully done

| Item                                                                                                                                                                               | Where                               | Proof                                                                                                                                                                                                                                                        |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Converger script (368 lines)                                                                                                                                                       | `scripts/signoz-retention.sh`       | 41 assertions pass locally and in the sandbox; shellcheck clean at style severity                                                                                                                                                                            |
| Fixture harness, 7 legs (in sync, repair, fail-closed x4, HTTP 409, absent table, mutation x3)                                                                                     | `scripts/test-signoz-retention.sh`  | 41 PASS, rc 0; each of the three mutants (final verify skipped, API table ALTERed, repair dropped) turns the harness red                                                                                                                                     |
| Three fixture bugs fixed (missing file argument, wrong failure pattern, 409 branch not recording the applied hours)                                                                | `9cf6a0014`                         | leg 1, leg 4a and leg 5 green since                                                                                                                                                                                                                          |
| Mutation leg added                                                                                                                                                                 | `bbff692f9`                         | leg 7 lines in every run                                                                                                                                                                                                                                     |
| `services.signoz.retentionDays` option (submodule, positive ints, default 90 each)                                                                                                 | `modules/nixos/services/signoz.nix` | evaluated: `{"logs":90,"metrics":90,"traces":90}`                                                                                                                                                                                                            |
| `signoz-retention.service` + 04:35 timer, repo-file-backed wrapper, environment from config, `ioTier.background`, `serviceOneshotDefaults`, `onFailure`, `restartTriggers`         | same                                | evaluated unit: `Type=oneshot`, no `RemainAfterExit`, `TimeoutStartSec=5min`, `Restart=no`, `MemoryMax=256M`, `after=[signoz.service signoz-collector.service]`, `wantedBy=[signoz.service]`, `partOf=[signoz.service]`, timer `04:35` under `timers.target` |
| Design change versus the plan: `RemainAfterExit` dropped                                                                                                                           | same                                | an active (exited) oneshot ignores its timer; see the sibling finding in section f                                                                                                                                                                           |
| `signoz-retention` in the deploy provisioner loop with a comment                                                                                                                   | `scripts/deploy.sh`                 | `for provisioner in signoz-provision signoz-retention …`                                                                                                                                                                                                     |
| Gatus "ClickHouse Data Usage" alert text now names `services.signoz.retentionDays`                                                                                                 | `signoz.nix`                        | in `65dc94b5f9`                                                                                                                                                                                                                                              |
| Two flake checks: `signoz-retention-selftest` (repo text) and `signoz-retention-rendered` (eval-time environment match, runtimeInputs present, real wrapper through the same legs) | `flake/parts/checks/selftests.nix`  | `nix build` of both in the sandbox: 82 PASS, rc 0                                                                                                                                                                                                            |
| Pre-commit gate green on the tree with the module and both checks                                                                                                                  | hook log                            | "Nix flake check passed" (eval-only, all systems) and "All validation checks passed" on the harness commit                                                                                                                                                   |
| Docs: runbook bullet (signoz.md), agent gotcha (monitoring.md), two shell gotchas (shell-devtools.md: glibc ERE `[+]`, wrapper PATH), FEATURES row 79                              | `65dc94b5f9` and later              | on disk                                                                                                                                                                                                                                                      |
| Domain library rows                                                                                                                                                                | `docs/todo/monitoring.md`           | one `[decision]` (ramp vs materialize), one `[ready]` (dead sibling timer)                                                                                                                                                                                   |

## b) Partially done

- **Deploy: not fired.** Three attempts by other sessions between 04:45 and 06:55 bounced (rc 12 pressure gate twice, rc 13 flock once); no deploy is running now. The unit reaches production only with the next successful deploy.
- **First real run: not done.** The script has never talked to the live API or live ClickHouse; every run so far was against stubs (sandbox or local harness).
- **Commit hygiene: daemon commits only.** My two pathspec commits were both aborted (first: pre-commit failed on my own broken check; second: 78-char subject against the 72 limit) and the daemon swept the files under heuristic messages. No amend-forward done. `65dc94b5f9` mixes my module with five foreign files; never rewrite it.
- **FEATURES.md header re-stamp** for the retention row: not done.

## c) Not started

- Live verification after a deploy: API 2160 h / 2160 h / 90 days, every table at 90 days through the inventory query, `journalctl -u signoz-retention` ending in `converged — metrics 90d, traces 90d, logs 90d`, anchor checks (profile vs current-system, boot entry), day-2 journal check.
- `~/.cache/signoz-retention/` cleanup (probe logs, `ch-src/`, six debug `.nix` files, `dbg*` scratch dirs).
- Queue row for the dead sibling timer (library row only; see intake rule below).

## d) What went wrong

1. **Four module edits vanished.** The option, the script binding, the unit and the timer were applied to `signoz.nix` around 16:50 and were gone from disk by 16:54 (mtime 16:54, content equal to the pre-edit file plus nothing of mine; only the Gatus text survived because it was written later by a separate script). Cause not established: either a parallel session wrote the file from a stale buffer, or the edit tool's "applied" did not land. Consequence: the flake check that reads the unit got committed at 17:06 (`cbeb37625`) while the unit did not exist in HEAD, so `nix flake check` failed for every session on that HEAD until the module landed at 19:03 (`65dc94b5f9`). Found at 18:55 by building the check, re-applied from a script with exact-match asserts.
2. **I trusted "Applied" without reading the tree back.** A five-second grep after the edits would have caught it.
3. **The rendered check was wrong twice:** `lib.assertMsg` used as a function (it returns the message), then `serviceConfig.ExecStart` (a unit-script wrapper not present in the sandbox) instead of `script`.
4. **The rendered leg ran the REAL `curl` and `clickhouse-client` for five builds.** A `writeShellApplication` wrapper prepends its runtimeInputs to `PATH`, so the harness' PATH-first stubs lost inside it. Harmless only because every one of those runs was in the nix sandbox (connection refused). Had I run the rendered leg on the host before the fix, the script's ALTERs on the twelve extra tables would have hit the live store. The fix is by construction: the harness shadows both commands with shell functions through `BASH_ENV`, which beat any `PATH` order. First version of that fix was broken too (an unquoted heredoc ate `"$@"`); caught locally by the repo-text leg, where the stub was reached with no arguments.
5. **Sandbox gaps found late, one per build round:** no `/usr/bin/env` (stubs need `#!$BASH`), no `awk`/`sed` on the check `PATH`.
6. **Two commits aborted** on my own hook (broken check, 78-char subject).
7. **A queued row carried an unverified claim** ("deploy.sh already restarts it"); `grep` showed deploy.sh does not list that unit, corrected before commit.

## e) What to improve

- **Read back after every edit to a shared file** (`grep` the anchor), and build the check that consumes an edit in the same step as the edit. The AGENTS rule "re-read before every edit" is not enough: this was a loss after the edit.
- **A fixture that stubs commands for a rendered wrapper must shadow by function, never by `PATH`** (now written into `docs/agents/shell-devtools.md`).
- **Never run a rendered-wrapper fixture on the host until the sandbox run is green:** the wrapper's first real call is a `MODIFY TTL` on production tables.
- **The deploy blast radius of this unit:** it runs inside the switch transaction (`wantedBy = signoz.service`). If it fails there (API not ready in 120 s, a stale pending `ttl_setting` row making the POST answer 409 until the 120 s budget dies), the activation ends with exit 4 and the boot entry is skipped (the gen-1030 class; deploy.sh now self-repairs that anchor, but it is still a failed activation). Same exposure as `signoz-provision`; flagged, not changed.
- **Minutes spent on nested quoting in debug expressions:** after the second failed `sed`, I should have switched to file-based scripts (`builtins.readFile`) immediately instead of two rounds later.
- **Report cadence:** the first status report (14:42) went stale three times (module lost and restored, design change, check failures) without an interim note.

## f) Next (ranked; first three are the owner's call)

1. Decide ramp vs one-off `MATERIALIZE TTL` (library row, `[decision]`). Default on no answer: ramp.
2. Decide whether the first real run happens inside the deploy transaction (default) or by hand before it: `SIGNOZ_URL=http://127.0.0.1:8080 DB_METRICS=signoz_metrics DB_TRACES=signoz_traces DB_LOGS=signoz_logs RETENTION_DAYS_METRICS=90 RETENTION_DAYS_TRACES=90 RETENTION_DAYS_LOGS=90 /nix/store/nxp97wchh2w9vllxapzmb8wf9ypk2vvn-signoz-retention/bin/signoz-retention` as root, once the tree is quiescent. **Not harvestable as a queue row: it needs the owner.**
3. Fire the deploy: `scripts/deploy-when-quiescent.sh --fire`, then the live verification list in section c.
4. `signoz-clickhouse-log-ttl`: drop `RemainAfterExit` so its 04:20 timer runs (library row, `[ready]`; deliberately NOT minted as a queue row: this session closed nothing and the intake rule is close-as-many-as-you-mint).
5. Consider the same `RemainAfterExit` + timer review for other oneshots with daily timers (not surveyed).
6. Read `signoz.db`'s `ttl_setting` table for a stale `pending` row before the first run (root-only sqlite; owner or a root unit). Not harvestable for the same reason.
7. Day-2 check: `journalctl -u signoz-retention` shows one run at the first deploy and one timer-driven run at 04:35 (harvest after the deploy).
8. Re-stamp the FEATURES.md header for row 79.
9. Amend-forward proper messages onto `30c93dc7a` and `592e5a0d5` if they are still unpushed HEADs at that time (check `git show --stat` first; never `65dc94b5f9`).
10. Trash `~/.cache/signoz-retention/` once the deploy is verified.
11. After 30 and 75 days: confirm the ramp (metrics reach 90 days of data around 2026-12-28, traces around 2027-02-11) with `min(toDate(...))` per table.
12. Watch the XFS partition: about 37 GiB at steady state against the 85 % Gatus threshold.
13. Nightly `clickhouse-db-backup` grows to about 37 GiB per run; confirm the 3-run retention holds on the pool (11 T free at measurement).
14. Existing log rows keep 15 days by design; if the owner wants them longer, the only path is export and re-insert (not planned).
15. `clickhouse-db-backup.service` was in failed state when noticed on 11-28 (4 backup dirs vs keep-3, `.last_success` 2026-11-27); another session's 07:07 report covers failed units.
16. CI run 46178578696: `nix-check` fails in statix at `tests/test-ai-meter.nix:199` (not this work); both VM-test jobs fail fetching a private input (the documented auth class). Nothing here to fix in this scope.
17. `docs/todo/monitoring.md` is being edited by other sessions at the same time; my two rows were appended at the end and read back.
18. The `[decision]` ramp row and this report should get an inline verdict once question 1 is answered.

Harvest note: items 1, 2 and 6 are owner or root actions and are deliberately not queued; item 4 is in the domain library; item 7 is queued after the deploy happens.

## g) Questions

1. **Fire the deploy when the box is quiescent, or hold?** Every deploy from now on carries the unit; a failing first run fails that activation with exit 4.
2. **Ramp (default) or one `MATERIALIZE TTL` pass now?** Ramp: traces reach a full 90 days around 2027-02-11, existing log rows keep 15 days. Materialize: hours of rewrite IO on the XFS partition now, about 37 GiB at once.
3. **Should I run the store wrapper by hand once before any deploy** (root command in item 2; agents cannot elevate here), so the deploy only re-verifies?
