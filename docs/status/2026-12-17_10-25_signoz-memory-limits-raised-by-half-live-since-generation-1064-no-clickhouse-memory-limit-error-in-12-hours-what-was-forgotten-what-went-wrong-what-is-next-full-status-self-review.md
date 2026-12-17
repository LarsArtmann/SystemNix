# SigNoz's memory limits raised by half, live since generation 1064: no ClickHouse memory-limit error in the 12 hours after the switch (384 failed queries in two bursts the day before); what was forgotten, what went wrong and what is next (2026-12-17 2026-12-17 10:25)

**Scope.** One owner request of 2026-12-16, "up the memory limit for SigNoz 50%", and only what this session did, verified and noticed around it. Nothing else was researched.

**Verified in this session, each by a command run in it:**

- The three always-on SigNoz units and their limits before the change, read from the cgroups on 2026-12-16 at 14:10: `clickhouse.service` at 4 GiB with 219,327 throttle passes and 698 MB swapped, `signoz.service` at 123 MB of 1 GiB, `signoz-collector.service` at 374 MB of 1 GiB with 2,962 passes.
- The failure under the old cap, from ClickHouse's journal and `system.query_log`: 384 queries failed with Code 241 on 2026-12-16 in two bursts (42, 9 and 107 in the 12:00, 13:00 and 14:00 hours; 94 and 132 in the 20:00 and 21:00 hours; per-hour counts re-read at 10:19 on 2026-12-17), each refused while holding at most 189 MiB; 17,074 `memory limit exceeded` journal lines between 12:32:26 and 21:56:31, none from the journal's start on 2026-12-09 at 14:23 to 12:32.
- The rendered units after the edit, by `nix eval` on the evo-x2 configuration (three runs, exit 0, 16 to 21 s each): `MemoryMax` `6G`, `1536M`, `1536M`; `MemoryHigh` 5153960755, 1288490188, 1288490188; `GOMEMLIMIT=1152MiB` on both Go units; `collector.yaml` carries `limit_mib` 1152 and `spike_limit_mib` 288.
- The whole configuration at `cdcde2c1f`, evaluated in a frozen worktree (`nix eval` of `system.build.toplevel.drvPath` with every assertion flag and warning forced, exit 0): 3,025 assertions, none failed, 4 warnings, none about SigNoz. The same worktree method at `5973266d2` showed SigNoz and ClickHouse enabled on evo-x2 only.
- The `harden` helper run on the values: `1G` gives 858993459, `4G` 3435973836, `1536M` 1288490188, `6G` 5153960755, and `1.5G` gives `80%` (exit 0).
- The live state on 2026-12-17 at 08:32, 08:42, 09:21, 10:19 and 10:24, read from `/sys/fs/cgroup/system.slice/<unit>/`: the three cgroups carry the new `memory.max` and `memory.high`; `memory.peak` is 5157511168 (4.80 GiB) for ClickHouse, 202207232 bytes (193 MiB) for the query service and 1289990144 (1.20 GiB) for the collector; `max`, `oom` and `oom_kill` are 0 on all three; `GOMEMLIMIT=1152MiB` in the unit environment of both Go units, read through `busctl get-property`; the two Go units are running since 22:17:34 and 22:17:37 on 2026-12-16, ClickHouse since 2026-12-12 22:04.
- Anchoring and generations: at 09:21 `/run/current-system` equaled `system-1064-link` and no deploy was running. At 10:19 and 10:24 `/run/current-system` and the profile named `system-1065-link`: the 09:26 deploy of another session had switched it (its log ends `deploy exited code=3 at 10:10:32`, with "Boot-entry anchored"), the three units were not restarted by it and their cgroups still carried the new limits. At 10:24 another deploy holder was present.
- No `memory limit exceeded` line from 21:56:32 on 2026-12-16 to 10:24 on 2026-12-17 (12 hours 28 minutes).

**Not verified here:**

- The deploys of other sessions on 2026-12-17: the 09:26 one ended with exit 3 (which battery legs failed was not read) and another attempt was running at 10:24.
- ClickHouse's own hard limit at runtime (5.4 GiB is 0.9 of the live cgroup cap, by the ratio in the rendered `config.xml` and by the error lines that named 3.59 and 3.60 GiB at the 4 GiB cap): no metric or query exposed it, and ClickHouse was not restarted.
- What held ClickHouse's memory during the two bursts (the refused queries were small); whether 6 GiB is enough for the next burst of that kind.
- Whether any SigNoz rule paged during the bursts (one read of `/api/v3/rules` printed nothing usable and was not retried).
- The helper one-shot units' caps (`signoz-provision`, `signoz-retention`, `signoz-clickhouse-log-ttl`, `clickhouse-xfs-metrics`): not examined, not changed.
- `scripts/validate-gomemlimit.sh` after the change: not run (it calls `systemctl`, which this shell blocks).
- The post-deploy battery of the 22:10 deploy: its summary line was not read; only its anchor lines and its exit line were.
- The next items f9 to f18 were not checked against the tree beyond the greps named in section f.

**Commit:** `de874f3f4` (`git rev-parse --short HEAD`, 2026-12-17 2026-12-17 10:25).

## Timeline

| Time                       | Event                                                                                                                                                                                 |
| -------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 2026-12-16 14:08 to 14:20  | Diagnosis from the live cgroups, the journals and `system.query_log`                                                                                                                  |
| 2026-12-16 14:13 to 15:14  | Another session's deploy ran (`2026-12-16_14-13-25.log`, exit 0 after 3656 s, generation 1063); no tracked file was touched while it ran                                              |
| 2026-12-16 15:16           | ClickHouse cap 4G to 6G committed (`45061eb1c`, that one line of `modules/nixos/services/signoz.nix`)                                                                                 |
| 2026-12-16 16:07 and 16:10 | Query service (`3cb06a8d3`) and collector (`d6ed9f352`) raised in the same file, each proven by eval                                                                                  |
| 2026-12-16 16:14           | First CHANGELOG entry committed (`fd276c887`); FEATURES row and runbook bullet followed the same hour, formatter neutrality proven on copies                                          |
| 2026-12-16 after 16:30     | Whole-configuration proof: two main-tree runs died with exit 102 (the tree changed under them), one worktree hit another session's parse error, the run at `cdcde2c1f` passed         |
| 2026-12-16 22:10 to 22:39  | Another session's deploy switched generation 1064 with the change (units restarted 22:17:34 and 22:17:37, "anchor repaired" and "Boot-entry anchored" in its log, exit 0 at 22:39:14) |
| 2026-12-17 08:28 to 08:32  | Another session's deploy refused (exit 12 after 247 s, I/O pressure gate: 28.47 % with the disk 99.9 % busy)                                                                          |
| 2026-12-17 08:32 to 08:42  | Session resumed, live state re-read, CHANGELOG entry and runbook bullet corrected (daemon commits `627e565db`, `7a875ccd2`)                                                           |
| 2026-12-17 09:26 to 10:10  | Another session's deploy switched generation 1065 (exit 3, boot entry anchored); the three units kept running with the new limits; a further attempt was running at 10:24             |

## a) FULLY DONE

1. **ClickHouse's cap 4G to 6G.** `modules/nixos/services/signoz.nix:766`, commit `45061eb1c`. Evidence: eval renders `MemoryMax` `6G` and `MemoryHigh` 5153960755; the live cgroup reads `memory.max` 6442450944 and `memory.high` 5153959936 (the kernel rounds down to pages). ClickHouse kept running (unit active since 2026-12-12 22:04): the limits apply live.
2. **Query service 1G to 1536M, `GOMEMLIMIT` 768MiB to 1152MiB.** `modules/nixos/services/signoz.nix:1127` and `modules/nixos/services/signoz.nix:1133`, commit `3cb06a8d3`. Evidence: eval; live cgroup `memory.max` 1610612736, `memory.high` 1288486912; running since 22:17:34 on 2026-12-16 from the new unit file; `GOMEMLIMIT=1152MiB` in the unit environment read through `busctl`.
3. **Collector 1G to 1536M, `GOMEMLIMIT` 1152MiB, `memory_limiter` 1152 MiB with a 288 MiB spike (was 768 and 192).** `modules/nixos/services/signoz.nix:1267`, `modules/nixos/services/signoz.nix:1275`, `modules/nixos/services/signoz.nix:1602`, `modules/nixos/services/signoz.nix:1603`, commit `d6ed9f352`. Evidence: eval of the unit and of the rendered `collector.yaml`; live `/etc/signoz/collector.yaml`; running since 22:17:37; `GOMEMLIMIT=1152MiB` through `busctl`.
4. **Whole-configuration proof** at `cdcde2c1f`: toplevel derivation evaluates, 3,025 assertions, none failed. Includes the memory watermark audit, whose parser accepts both new forms.
5. **The trap behind the spelling `1536M` proven by a run:** `harden { MemoryMax = "1.5G"; }` renders `MemoryHigh = "80%"`, which systemd resolves against the host's RAM.
6. **Records:** the CHANGELOG entry at `CHANGELOG.md:18` (corrected on 2026-12-17 to the live state), the runbook bullet at `docs/services/signoz.md:35`, the GOMEMLIMIT row at `FEATURES.md:392`. Formatter neutrality proven by formatting the HEAD copy and the working copy of each file through `dprint fmt --stdin` and diffing: FEATURES.md differed in that one cell at equal byte count (424881), the runbook differed by the bullet alone and `dprint check` passed on it (exit 0).
7. **Effect after the switch:** 0 Code 241 failures and 0 limit lines in 12 hours 28 minutes, against 384 failures the day before, with the new room in use: the ClickHouse cgroup peaked at 4.80 GiB (above the old 4 GiB cap) and the collector's at 1.20 GiB (above its old 1 GiB cap), with no `max` or OOM event.

## b) PARTIALLY DONE

1. **"Live" for ClickHouse's own limit is an inference.** Works now: the cgroup cap is live and no error occurred since. Open: the server's own limit (0.9 of the cap) was never read; nothing exposes it. Blocker: no metric, and no restart to read the startup line from. Effort: S once it is a config value (item f2).
2. **The collector's throttle passes are not attributed.** 3,088 `high` passes in its cgroup since its 22:17 restart, against 2,962 in the cgroup of the four days before. At 09:21 its cgroup held 254 MB of anonymous memory and 154 MB of file cache; the split at the 1.20 GiB peak was not measured. Effort: S (one read during the next backlog).
3. **Report bookkeeping.** This file, its entry in `docs/status/README.md`, one queue row and one decision row (section f). The remaining follow-ups are recorded here as not harvested, with reasons.
4. **Commit messages.** Every edit of this session was committed by the auto-commit daemon under heuristic messages; the three commits that carry `signoz.nix` carry that file alone, the documentation rode batch commits. They were not rewritten: the harness forbids commits without a request, and the tree is shared. The CHANGELOG entry is the durable record.

## c) NOT STARTED

1. **A deploy of my own.** Not needed: the 22:10 deploy of another session carried the change, and the 08:28 attempt of a third session was refused by the I/O pressure gate.
2. **Session-start discipline.** `scripts/session-start-probe.sh` was not run and the NOW block of `TODO_LIST.md` was not read when the request arrived; neither was caught up. The request was a direct ask outside the queue, which is a reason and not an excuse.
3. **The helper one-shot caps** (512M, 256M, 256M, 128M): left as they are.
4. **Which rules fired** during the two bursts.
5. **`scripts/validate-gomemlimit.sh`** after the change.
6. **An AGENTS.md bullet** for the `harden` fractional-size trap: the fact is in the runbook and the CHANGELOG only (item f13 has the wording).

## d) TOTALLY FUCKED UP

1. **The first CHANGELOG entry was too rosy within six hours.** Committed at 16:14:21 on 2026-12-16 (`fd276c887`), it said the burst "had ended at 14:06 with the old cap still live" and that nothing needed proof under load. A second burst then ran from the 20:00 hour to 21:56:31 (226 failed queries, 13,460 journal lines). Severity: record only, no operational effect. Root cause: an absence claim stamped at one read (16:10), then a session that paused for 15 hours. Fixed on 2026-12-17 at 08:42 on both surfaces that carried it (`CHANGELOG.md:18`, `docs/services/signoz.md:35`).
2. **No progress lines.** Three long waits (the hour of a running deploy, minutes per formatter call, repeated evaluations) passed in silence and the owner had to send "keep going" several times. Severity: the owner's time and trust.
3. **The scope was decided twice.** The ClickHouse line landed alone (`45061eb1c`); the other two units followed later in separate commits. The outcome is right (the collector later peaked above its old cap), but one decision at 14:20 would have been the same work in one commit.
4. **Six probes failed by my own hand** before the ones in the scope line: `PIPESTATUS` in this shell; a `fromJSON` over YAML text; `config.system.assertions` (the option is `config.assertions`); a `deepSeq` over every assertion message, which breaks on a passing sops-nix assertion that interpolates a null owner; `services.signoz` on a host that never imports the module; and a wrong padding check in the FEATURES.md edit. One more: the whole rendered `collector.yaml` (one JSON line) was printed into the transcript. None of them wrote to the tree.
5. **The pre-edit copy of `signoz.nix` was taken after the edit**, so it could never have restored anything; it sat in `~/.cache` until it was trashed the next morning.
6. **Hit, not caused:** HEAD could not be evaluated on the afternoon of 2026-12-16 (another session's `modules/nixos/desktop/niri-config.nix` committed with a syntax error, fixed by 16:45; two worktree evaluations of this session failed on it). That session reported it itself in its 20:21 report of 2026-12-16.

Nothing broke in production: no OOM event, no failed unit, no ClickHouse restart, no failed deploy caused by this session.

## e) WHAT WE SHOULD IMPROVE

1. **Unparsable memory caps fail silently, twice.** `lib/systemd.nix:77-106` answers `80%` for anything but an integer with an optional suffix, which is 80 % of the host's RAM on evo-x2, and the memory watermark audit skips a unit whose cap does not parse. One typed character (`1.5G`) removes a unit's throttle watermark. Fix: throw for an unparsable value that is not a percentage, or parse fractions, with a negative leg in `flake/parts/checks/lib-parse-memory.nix`.
2. **Six literals linked only by comments.** The cap, the 75 % `GOMEMLIMIT`, the collector's `memory_limiter` and its spike live 840 lines apart in `signoz.nix`; the next raise has to find all of them by grep. Fix: one option per unit with the rest derived, and an eval assertion that pins the 75 % relation.
3. **ClickHouse's own limit sits above the kernel's watermark.** 0.9 against 0.8 of the cap: in the band between them the kernel swaps ClickHouse's heap while ClickHouse still counts it as free room (a line of 2026-12-16: "would use 3.60 GiB ..., current RSS: 2.85 GiB, maximum: 3.59 GiB", with 698 MB swapped in the cgroup). Fix: owner decision (item f2).
4. **Nothing paged on the failure.** The owner found it by reading. The standing rule at `modules/nixos/services/_signoz-alerts.nix:343` counts throttle passes, not refused queries. Fix: a rule on the collector's failed span exports, which carry the ClickHouse error text.
5. **No panel shows a unit's memory against its cap.** No expression in `modules/nixos/services/dashboards/*.json` names memory together with ClickHouse or a SigNoz unit (`rg`, 0 lines, 2026-12-17).
6. **The toplevel-proof recipe is not written down.** Force every assertion's flag, never its message; use `config.assertions`; evaluate from a frozen worktree when the main tree changes under the run (two of my three main-tree runs died with exit 102).
7. **My own process:** settle an ambiguous scope once and say so in the first line; send a progress line during every wait; extract fields instead of printing documents; copy before editing.
8. **Formatter checks under load.** `dprint check` took minutes per file and answered 14 and 20 for two files whose meaning I could not establish; formatting the HEAD copy and the working copy through `dprint fmt --stdin` and diffing was exact and is worth a line in `docs/CONTRIBUTING.md`.

## f) Up to 50 things to get done next

Harvested now: f1 (one queue row in `TODO_LIST.md` with its library entry in `docs/todo/pipeline.md`) and f2 (a decision row in `docs/todo/services.md`). Intake rule: this session minted one queue row and closed none; the rest is recorded here as not harvested, with the reason.

1. **Make `harden` refuse a cap it cannot parse.** Throw for an unparsable non-percent `MemoryMax` or parse fractions in `lib/systemd.nix:77-106`, mirror it in the nixos-modules collection, add the negative leg to `flake/parts/checks/lib-parse-memory.nix`. Impact: High. Effort: S. Bug. HARVESTED.
2. **Decide where ClickHouse's own limit sits.** Pin `max_server_memory_usage` at the kernel watermark (80 % of the cap) so ClickHouse refuses a query before the kernel swaps its heap, or leave it at 0.9. Impact: High. Effort: S. Decision. HARVESTED as a decision row.
3. **Attribute the collector's throttle passes** since its 22:17 restart: read `memory.stat` (anonymous against file cache) during the next backlog and decide whether the 1.20 GiB watermark is page cache or heap. Impact: Medium. Effort: S. Investigation. Not harvested: needs one reading at the right moment.
4. **Name the holder of ClickHouse's memory in a burst.** The 384 refused queries of 2026-12-16 held at most 189 MiB each; what kept the server at its limit (merges, the asynchronous insert queue, caches) is unknown and decides whether 6 GiB is enough. Impact: High. Effort: M. Investigation. Not harvested: no bounded ask yet, ROADMAP fuel.
5. **Page on the failure signature.** A rule on the collector's failed span exports (they carry `memory limit exceeded`) so the next ceiling is an alert and not a finding. Impact: High. Effort: S. Monitoring. Not harvested: belongs in the open row `docs/todo/monitoring.md:475` (throttle triage path).
6. **Panel: memory against the cap** for the three SigNoz units. Impact: Medium. Effort: S. Monitoring. Not harvested.
7. **Options for the SigNoz memory envelope** with derived `GOMEMLIMIT`, `memory_limiter` and watermark, plus an eval assertion for the 75 % relation. Impact: Medium. Effort: M. Quality. Not harvested: candidate for the next harvest.
8. **Read the two deploy logs that ended with exit 1 after 0 s** (`2026-12-16_23-46-53.log`, `2026-12-17_01-47-53.log` under `/var/log/systemnix-deploys/`). Impact: Medium. Effort: S. Pipeline. Not harvested: not investigated.
9. **Run `scripts/validate-gomemlimit.sh`** from a root-capable shell. Impact: Low. Effort: S. Verification.
10. **Check the four helper one-shot caps** for throttle passes. Impact: Low. Effort: S. Verification.
11. **Read the rule states for 2026-12-16 12:32 to 21:56** through `/api/v3/rules`. Impact: Low. Effort: S. Monitoring.
12. **Write the toplevel-proof recipe** into `docs/agents/nix-flakes.md`. Impact: Low. Effort: S. Documentation.
13. **AGENTS.md bullet** for the fractional-size trap: "`harden` reads integer sizes only: `1.5G` renders a `MemoryHigh` of `80%` of the host's RAM and the watermark audit skips the unit (run 2026-12-16); write `1536M`." Impact: Medium. Effort: S. Documentation.
14. **The collector's one failed span write at 00:20:16** (`context deadline exceeded`, no ClickHouse error in that minute): check the trace exporter's timeout under load. Impact: Low. Effort: S. Bug.
15. **Find what `dprint check` exit codes 14 and 20 mean** before anyone reads them as a count. Impact: Low. Effort: S. Tooling.
16. **Re-prove the whole configuration** at the HEAD of the next change to `signoz.nix`; the proof here covers `cdcde2c1f`. Impact: Low. Effort: S. Verification.
17. **Size ClickHouse's caches for the cap** (mark cache and friends) once the envelope is one option. Impact: Low. Effort: M. Quality. ROADMAP fuel.
18. **Archive pass over `docs/status/`**: `docs-gates cadence .` printed 1,796 unarchived reports (threshold 15), oldest 122 days. Pre-existing; noticed, not touched. Impact: Low. Effort: L. Cleanup.

## g) Questions I can not answer myself

1. **ClickHouse's own limit:** pin it at the kernel watermark (80 % of the cap, 4.8 GiB: a query is refused earlier and the heap stays out of swap) or leave it at 0.9 (5.4 GiB: more room, and the kernel swaps the heap in the band between)? Tried: the metric names in `system.asynchronous_metrics` (none names the limit) and the rendered `/etc/clickhouse-server/config.xml` (lines 459 and 503).
2. **"The memory limit for SigNoz":** the raise landed on all three always-on units. The collector needed it (its cgroup peaked at 1.20 GiB, above the old 1 GiB cap); the query service did not (peak 193 MiB). If you meant ClickHouse alone, the query service goes back to 1G with `GOMEMLIMIT` 768MiB in one edit; say which you want.

## Evidence files

Under `~/.cache/signoz-memory-raise/`: the three unit evaluations, the helper run, the whole-configuration result, the host flags, the formatter copies of both documentation files, and the list of the 3,614 limit lines of the first burst.
