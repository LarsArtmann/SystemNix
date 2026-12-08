# SEV1 bridge batch fully closed: five of five rows done, the bridge-death alert landed in tree, the crash fix live through two generations, VM builds still waiting for a calm hour

**Date:** 2026-12-08 23:40 CET · **Host:** evo-x2 · **Task:** `Task-Queue-ID: 000001a24b5a0f5cc4f7bde7d54900000000` (the five-row stability batch) · **Predecessors:** the 17:07 close-out (2026-12-07), the 22:35 and 11:46 continuations, the 13:52 correction report. Everything below is from this run (2026-12-08 13:17 to 23:40) and the three subagent reports it dispatched; nothing unrelated was researched.

**Verdict at writing:** the batch is closed on all five rows and on the one follow-up row that was ready. The crash fix is live (generation 1042 since 2026-12-07 21:58:49, still in generation 1043). The bridge-death alert (row "Alert when the SEV1 bridge itself stops running") is in tree and verified, not yet live. Item 4 is answered at class level with an evidence file. Nothing was deployed, pushed or mutated by this session. Open: one deploy, two `[decision]` rows, 39 VM tests without a recorded run.

---

## a) FULLY DONE

1. **The crash fix is live, re-verified on the running generation.** Generation 1043 (switched 2026-12-08 19:00:42 by another session's quiescent deploy, log `2026-12-08_17-08-36.log`, exit 0 after 7948 s) runs `/nix/store/31vgdzpymazizj44if3679gmiswzb1j1-sev1-bridge-check/bin/sev1-bridge-check`; its `prom_value()` carries the guard (`[ -r "$1" ] || return 0`, awk line `|| true`). Journal: 0 lines with `Failed with result` from the 1042 switch to the 1043 switch and 0 since (1,266 finished runs in that window); `sev1_bridge_runs_total` 874,075 at 23:36. First proof and the correction of two "not live" reports: `docs/status/2026-12-08_13-52_sev1-bridge-fix-live-in-gen-1042-verified-two-not-live-claims-corrected-stale-deploy-reading-lesson-status-self-review.md` (`b0b3bc64d`).
2. **All five rows are `[x]` on both surfaces.** 213 to 215 and 222 since 2026-12-07; the item 4 rows (TODO_LIST 221 and 3386, `docs/todo/stability.md` twins) since `df498c021`.
3. **Item 4: PID 302440 answered at class level, the unit is not recoverable.** Evidence file `docs/status/tasks/2026-12-08_14-30_boot-7b12c3db-pid-302440-timeline-from-crush-db-transcripts.md` (607 lines, every number quoted from the extracted crush DB transcripts): the PID was allocated before 2026-11-02 01:04:21 (PID-counter reconstruction with three wraps), so it was at least 10 h 22 min old at its only surviving line (11:26:58, 19.13 tokens per second); llama-chat (killed server PID 2872163, running since 2026-10-31 18:11:17; later instances 2117368 and 2449540) and llama-embeddings (PID 2872245) are excluded; the complete 01:53:03 census does not list it. Sources exhausted for the unit name, including backups and snapshots (none covers the journal directory). The freeze #39 ledger bullet is corrected, and `docs/agents/stability.md` gains the crush DB transcript recipe plus the rule that a deploy-state reading expires with the next deploy.
4. **The bridge-death alert is in tree (`d61c61c40`).** `system-health` derives `system_sev1_bridge_metrics_fresh` from the mtime of `sev1-bridge.prom` (rewritten every 10 s run; budget 180 s = 18 missed runs, the 3 minutes the row asked for); the new Gatus check "SEV1 Bridge Fresh" (Monitoring group, 2 min) fails on 0 and on a missing line. The row's question is answered in its tick note: before this change a dead bridge was visible on the desktop only (`notify-failure@` one popup per unit per hour; `service-health-check` PENDING on the first sweep, one critical popup on the second). Pinned by `scripts/test-system-health-freshness.sh` (budget per composite, pinned fixture clock, emission-line gauge pin) and by three legs in `tests/test-gatus-patterns.nix`. CHANGELOG, FEATURES and the README count (336) updated.
5. **Verification of 4, measured:** full pre-commit hook green (deadnix, statix, shellcheck, nix-import-lint, `nix flake check --no-build --all-systems`, systemnix-lint); `checks.x86_64-linux.doc-counts` built (README 336 equals the evaluated endpoint count); `checks.x86_64-linux.system-health-freshness-selftest` built in the sandbox (45 passed, 0 failed; 13 further local runs green); `checks.x86_64-linux.system-health-rendered-unique` built, which built the collector derivation `bf0wmc4m…` (writeShellApplication: `bash -n` and shellcheck over the whole script); four scratch-copy mutants each fail exactly one selftest leg (budget 180 to 1800: 3 legs; clock-skew guard removed; bridge gauge renamed in the emission; sibling guard gauge renamed).
6. **README registrations:** the 11:46 report (`22267d9e0`) and the 13:52 correction report (`b0b3bc64d`).

## b) PARTIALLY DONE

1. **VM suite.** Census unchanged since the 11:46 report: 48 VM tests, 9 with a valid output at master `1e744481b`, 39 without. Master has since gained `tests/test-infra-health-vm.nix` (another session). `tests/test-gatus-patterns.nix` now carries two sessions' new legs (four pim-sync, three sev1; the rebase conflict was merged by hand and the file parse-checked) and has no recorded run. Reason: the guard logged 198 "io escalation" lines between 11:20 and 23:02 today; the longest gap between two of them was 56 min 04 s (12:42:57 to 13:39:01), under the deploy gate's own hour. The two low-PSI reads of the day (14:01 and 23:30) sat between trips.
2. **The bridge-death alert is not live.** The running generation's collector (`lnjcci5xnn8071cjx2jj76hn62skr0m1-system-health-metrics`) has no `SEV1_BRIDGE_FRESH`; the change landed at 23:33, after generation 1043 was built.

## c) NOT STARTED

- A generation that carries `d61c61c40`. Post-deploy check for it: `grep system_sev1_bridge_metrics_fresh /var/lib/prometheus-node-exporter/textfile_collectors/system_health.prom` prints a line with value 1, and `Monitoring / SEV1 Bridge Fresh` is green in Gatus.
- The two `[decision]` rows: `docs/todo/stability.md:94` (how long an IO-PAUSE DISARMED alert stays latched) and `docs/todo/pipeline.md:1321` (VM-test cadence).

## d) WHAT WENT WRONG IN THIS RUN

1. **Two reports said "fix still not live" while it was** (22:35 and 11:46; the switch was 21:58:49). One `/run/current-system` reading taken before 21:17 was reused; the owner was asked for a deploy path twice. Corrected at 13:52 with banners on three reports, a README correction and a rule in `docs/agents/stability.md`.
2. **The research brief for the evidence file carried three wrong premises** (PID 302440 as the 41.7 GB guard victim, which is PID 2872163; a freeze time of 11:47 instead of the 11:34:07 cut; `pid_max` without a source). The research subagent flagged all three instead of writing them down; the file carries the corrections and the live `pid_max` read.
3. **The first commit attempt of the alert change was refused after 44 minutes.** `nix-import-lint` was not on PATH (the hook wants it built first), and the statix leg counted nix's own stderr line "waiting for another Nix process to finish fetching input" as a finding (the staged files had none; `/tmp/statix.log` held only that line). Second attempt with the tool on PATH: all legs green in 35 minutes.
4. **Smaller slips, all caught before landing:** the evidence file is named for the hour its assembly started while it was committed at 16:58 (header now says so); one landing loop used a wrong upstream and stopped; a diagnostic line was briefly staged into a FEATURES.md diff.

## e) WHAT WE SHOULD IMPROVE

1. **The pre-commit statix leg merges `nix shell`'s stderr into its findings log** (`.githooks/pre-commit`, the `2>&1` in the statix loop). On a box where parallel sessions hold the nix input lock most of the day, that is a false refusal after a 40-minute hook run. Fix shape: keep statix stdout as the findings, and fail closed only when statix itself exits non-zero without a finding line.
2. **`nix-import-lint` must be on PATH before every Nix commit**; a session that forgets it pays the full hook before the refusal. The hook could run `nix run .#nix-import-lint` as a fallback.
3. **Two sessions extended `tests/test-gatus-patterns.nix` on one day and neither has built it.** The VM-test cadence decision (`docs/todo/pipeline.md:1321`) is the row that owns this.
4. **The detection latency of the new Gatus check is not measured** (it depends on the collector interval, the 2 min probe and Gatus' failure threshold).

Both e.1 and e.2 are deliberately not harvested into rows: the follow-up budget of this task (three queue rows) was spent by `3e51ed3c8`.

## f) NEXT THINGS (all point at existing rows or at a deploy)

1. Deploy, then run the two-line check in c).
2. Build `checks.x86_64-linux.gatus-patterns` first of the unbuilt VM tests (it now holds seven new legs), then the other 38, one at a time, in a trip-free hour.
3. The two `[decision]` rows.

## g) OWNER QUESTIONS

1. **Deploy.** The bridge-death alert and today's other in-tree work need a switch; the gate wants an hour without a guard trip and today's longest gap was 56 minutes. Wait for a real calm hour, or force one as was done for 1042?
2. **DISARMED latch** (`docs/todo/stability.md:94`): clear the alert on IO-RESUME, or keep it latched until a matching zone-6 pause?
3. **VM-test cadence** (`docs/todo/pipeline.md:1321`): nightly local run, weekly owner-triggered run, or a cheap always-on subset?

**Harvest state: HARVESTED.** No row is minted by this report: every follow-up is an existing row or the deploy in g.1; e.1 and e.2 are recorded here by decision (budget).

**Box state at writing (23:36):** boot `9d597963`, running generation 1043 (`67h6lzd4wj…`, switched 19:00:42), load 27.3 / 28.7 / 31.4, io PSI some avg10 6.9 % and avg60 24.8 %, MemAvailable about 17 GiB. No deploy, no systemctl mutation, no push by this session.
