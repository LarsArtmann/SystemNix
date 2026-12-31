# 2026-11-29 20:30 — "keep ai-meter metrics forever in SigNoz": research finished, NOTHING built, the history is expiring one day per day since today, a probe deadlocked for 4 h 40 m and was cleaned

**Session type:** owner task "Make sure we keep ai-meter metrics for ever in SigNoz", interrupted by
the owner at ~20:30 for this report. Reads, source reading and two scratch probes only: **no repo
file was edited** (tree clean at report time). Evidence live-probed 15:30–20:35 CET in boot
`854ac6dc` (up since 14:17:49). Session start: HEAD `d6505d182311`.

## Scope line: what this report verified, and what it did not

**Verified in this session (command or artifact named beside each claim):**

- Live SigNoz metric tables, their TTL clauses and settings: `SELECT name, engine_full FROM
  system.tables WHERE database='signoz_metrics'` (15:3x and 19:32 UTC, identical).
- Stored per-part TTL info of the oldest `samples_v4` partitions: `delete_ttl_info_min/max` from
  `system.parts` (partitions 2026-10-30 … 2026-11-04 at 19:32 UTC; 2026-11-28 and 11-29 at 14:3x UTC).
- ai-meter families, series and sample density: four `SELECT … GROUP BY metric_name` reads against
  `signoz_metrics.time_series_v4` and `signoz_metrics.samples_v4`.
- The oldest ai-meter sample still present: `min(toDateTime(…))` over `samples_v4` at 19:32 UTC.
- How SigNoz applies a metric TTL and which tables it touches: read in the pinned source, rev
  `a6be4d8`, `/nix/store/bdgpm44pk08b93cjfjinv3wwrjnl3qvc-source/pkg/query-service/app/clickhouseReader/reader.go`
  (`setTTLMetrics`, 1781–1900; `SetTTLV2`, 1264–1355) and `pkg/telemetryschema/metricstelemetryschema/const.go`.
- Which table a query reads, by range: `WhichTSTableToUse` and `WhichSamplesTableToUse` in the
  same `const.go` (66–218). Read, not executed.
- Two ClickHouse behaviours on a scratch table (probe 1 and probe 2, below).

**NOT verified, and why:**

- **The core mechanism is unproven.** Whether a conditional TTL (`… DELETE WHERE metric_name NOT
  LIKE 'ai\_meter\_%'`) keeps the ai-meter rows while the other rows expire was never observed:
  probe 2, built to show it, deadlocked in its own setup (§d). Nothing in §b's design is proven.
- What `engine_full` looks like after that ALTER (the text the convergence check would match).
- Whether the stored TTL info of old parts matters once `ttl_only_drop_parts = 0` (variant `m0d0`).
- What a `materialize_ttl_after_modify = 1` ALTER costs on a 3.3 GiB table, and whether inserts
  continue while it blocks (probe 2 showed that it blocks; on a scratch table with 4 rows).
- Whether `SYSTEM STOP TTL MERGES` exists on 26.8.7.19-lts as an emergency hold. Not tried.
- Whether the ai-meter spans (traces, 90 d) are in the owner's "metrics". A scope question (§g).
- Whether `/var/lib/ai-meter/usage.jsonl` can rebuild the lost front. Not read (ownership, scope).
- The stored TTL info of partitions 2026-11-05 … 2026-11-27: not read one by one; 11-28 mixes
  30-day and 90-day infos, so 11-05 … 11-27 are presumed 30-day and not proven.
- CI: `negative-tests.yml` red (run 46268288036, named by the harness at session start). Not
  inspected; unrelated to this task; a red workflow is not a gate.

**Commit this report describes:** `11f28c5f2` (`git rev-parse --short HEAD` at 20:35:47 CET). Tree
clean at that moment (`git status --short` printed nothing). HEAD moved from `d6505d182311` during
the session; no commit in the last 8 h touched `scripts/signoz-retention.sh`,
`scripts/test-signoz-retention.sh`, `modules/nixos/services/signoz.nix`,
`modules/nixos/services/ai-meter.nix`, `docs/services/ai-meter.md` or `docs/services/signoz.md`
(`git log --since "8 hours ago" -- <those paths>` printed nothing).

---

## Verdict

**The request is not done, and it is getting harder every day.** The SigNoz tables are at a plain
90-day TTL (`toIntervalSecond(7776000)`), which deletes the ai-meter families like every other
metric. That clause is not what is deleting the history right now: **parts written before the
2026-11-28 retention change carry a 30-day TTL in their stored TTL info**, so each day's partition
of ai-meter samples dies 30 days after it was written, one partition per day, whatever the table
clause says.

- At 19:32 UTC the oldest ai-meter sample in `signoz_metrics.samples_v4` was from
  **2026-10-30 19:14:39 UTC**. Everything before that day was already gone when the session began
  (the store's oldest partition was 2026-10-30 at 15:30).
- The rest of the 2026-10-30 partition is fully expired at **2026-11-29 23:59:57 CET** and is
  dropped by the next TTL pass (`merge_with_ttl_timeout = 14400`: within 4 h). Then 2026-10-31
  tomorrow, one day per day, through the 2026-11-27 partition on 2026-12-27.
- I read that expiry date at 15:3x, saw it was today, and spent the next five hours reading source
  and probing a scratch table instead of holding the deletion first. See §d.

What exists is the design (§b): a conditional TTL on nine metric tables, asserted fail-closed by the
existing `signoz-retention` converger. It is not written, not tested, not applied.

---

## a) FULLY DONE

1. **The retention mechanism, read end to end.** `scripts/signoz-retention.sh` (368 lines),
   `modules/nixos/services/signoz.nix` (the `retentionDays` option, 569–579; the
   `signoz-retention` unit and timer, 1144–1190), `docs/services/signoz.md`, `docs/services/ai-meter.md`.
2. **SigNoz's side, from the pinned source (rev `a6be4d8`).**
   - `SetTTL` is called only by the HTTP handlers (`/api/v1/settings/ttl`; `reader.go:1762–1776`,
     `http_handler.go:378–381, 960`). No startup path re-applies a TTL.
   - `setTTLMetrics` ALTERs eight tables with `MODIFY TTL toDateTime(toUInt32(unix_milli / 1000),
     'UTC') + INTERVAL <n> SECOND DELETE SETTINGS materialize_ttl_after_modify=0`
     (`reader.go:1793–1802, 1843–1872`): `samples_v4`, `samples_v4_agg_5m`, `samples_v4_agg_30m`,
     `exp_hist`, `time_series_v4`, `time_series_v4_6hrs`, `time_series_v4_1day`, `time_series_v4_1week`.
   - SigNoz has no per-series retention for metrics: the v2 "custom retention" with conditions is
     logs only (`reader.go:1311–1313`: "custom retention TTL only supported for logs").
   - A query's tables follow its range (`const.go:105–131, 162–218`): under 6 h reads
     `time_series_v4` + `samples_v4`; 6 h–1 d `time_series_v4_6hrs` + `samples_v4`; 1 d–1 w
     `time_series_v4_1day` + `samples_v4_agg_5m`; 1 w and more `time_series_v4_1week` +
     `samples_v4_agg_30m`. So "forever" has to cover the series tables and the rollups too, or an
     old range resolves no series or no values.
3. **The live store, measured.**
   - 21 `ai_meter_*` families (underscore form in `metric_name`). Raw samples in `samples_v4`,
     30 s apart; `time_series_v4` is the series catalogue (one row per series per hour, labels
     included), not samples.
   - Sizes: `samples_v4` 3.30 GiB / 2.09 B rows (31 partitions, ≈95 MiB a day), `samples_v4_agg_5m`
     829 MiB, `time_series_v4` 436 MiB, `samples_v4_agg_30m` 193 MiB, `time_series_v4_6hrs` 128 MiB,
     `_1day` 67 MiB, `_1week` 27 MiB, `metadata` 9.58 MiB. ClickHouse XFS partition: 42 G of 100 G used.
   - ai-meter share of raw samples, last 24 h: **354,023 of 76,755,572 rows = 0.461 %**. A
     rows-share estimate, not a byte measurement: keeping every raw ai-meter sample forever grows
     the store by roughly 0.4 MiB a day, about 160 MiB a year.
   - Every metric table carries `ttl_only_drop_parts = 1` and `TTL … + toIntervalSecond(7776000)`.
   - `signoz-retention.service` last ran 14:25:03 today: "converged — metrics 90d, traces 90d,
     logs 90d" in 1.6 s.
4. **ClickHouse behaviour, two facts from the scratch tables (database `systemnix_ttl_probe`,
   created 15:49 CET, dropped 20:33 CET).**
   - **Expired rows go at once.** Table with `TTL … 600 s`, `ttl_only_drop_parts = 1`,
     `merge_with_ttl_timeout = 1`: rows older than the TTL inserted and merged in the same script
     were gone before the first read of `system.parts`.
   - **`MODIFY TTL … SETTINGS materialize_ttl_after_modify = 1` blocks until the materialization
     ends, and that materialization does not advance while merges are stopped.** The ALTER ran
     server-side for 16,850 s (≈ 15:52 → 20:31 CET) with `(MATERIALIZE TTL) parts_to_do = 1,
     is_done = 0` the whole time under `SYSTEM STOP MERGES`; after `SYSTEM START MERGES` the
     mutation finished within 5 s.
5. **Cleanup of the probe, verified.** Probe script and its `clickhouse-client` child killed by
   PID (1247678, 1249257); merges resumed on both scratch tables; `DROP DATABASE
   systemnix_ttl_probe SYNC` rc 0; then 0 rows in `system.databases`, `system.tables` and
   `system.parts` for that name; `pgrep -af 'aimeter-forever|systemnix_ttl_probe'` empty; the
   background shell 014 terminated. Two probe scripts remain under `~/.cache/aimeter-forever/`
   (`probe1.sh`, `probe2.sh`), kept as the record of what ran.

## b) PARTIALLY DONE

**The design, reasoned and not built.** Nothing below is in the repo or on the host.

1. **Mechanism.** On each metric table that holds a `metric_name` column and a table-level TTL,
   keep the time expression SigNoz wrote and append a condition:
   `… + toIntervalSecond(7776000) DELETE WHERE metric_name NOT LIKE 'ai\_meter\_%'`, plus
   `MODIFY SETTING ttl_only_drop_parts = 0`. The setting is load-bearing by reasoning, not by
   observation: with `1`, ClickHouse drops only parts whose every row is expired, and a part that
   holds an ai-meter row never becomes one, so nothing in it would ever be deleted.
2. **Tables.** The eight the API manages, plus `metadata` (the label catalogue; its time column is
   `last_reported_unix_milli`). The `*_reduced*` tables hold nothing for ai-meter today (no
   reduction rule); include them for uniformity or leave them out, undecided.
3. **Where it lives.** A new option beside `services.signoz.retentionDays` (a list of metric-name
   prefixes kept forever), rendered into `signoz-retention.service` as one more environment
   variable. In the script: after the API convergence and its repair pass, apply the conditional
   clause to each table, then verify every table against `system.tables` and exit non-zero naming
   each mismatch, as the script already does for the plain interval. Order matters: SigNoz's own
   ALTER writes an unconditional clause, so the exemption has to be re-applied after every API
   call; the repair pass (`converge_v1 … 1`) does re-issue it.
4. **Open inside the design.** Whether the ALTER must materialize (probe 2 showed that form
   blocks; on `samples_v4` that could hold the ingest path), or whether `materialize_ttl_after_modify
   = 0` with `ttl_only_drop_parts = 0` is enough for parts whose stored info still says "expired".

## c) NOT STARTED

- The Nix option and the `signoz-retention` unit change.
- The script change (`scripts/signoz-retention.sh`) and its fail-closed verification.
- Fixture legs in `scripts/test-signoz-retention.sh` (`checks.signoz-retention-selftest`) and
  negative legs in `scripts/negative-test-lints.sh`.
- Any live ALTER on a SigNoz table. The production tables are exactly as they were at 15:30.
- Docs: `docs/services/ai-meter.md`, `docs/services/signoz.md`, `docs/agents/monitoring.md`,
  the AGENTS.md gotcha for §a.4.
- The TODO harvest for this report (§f): **deliberately not harvested, because the owner asked for
  a report and then a wait.** The rows are written out in §f so the harvest is one edit.
- The existing `[decision]` row "ai-meter scrape interval/retention review"
  (`docs/todo/monitoring.md:301`, `TODO_LIST.md:2583`): today's task is the ruling on its retention
  half. Not edited.

## d) TOTALLY FUCKED UP

1. **I watched the first day of ai-meter history die and did not stop it.** At 15:3x I read the
   stored TTL info of partition 2026-10-30 (`delete_ttl_info_max = 2026-11-29 23:59:57`) and noted
   in so many words that the data was expiring today. I then read source for an hour and built a
   scratch experiment. At 19:32 UTC the oldest ai-meter sample was from 2026-10-30 19:14:39 UTC:
   the first 20 hours of that day are gone, and the rest goes before ≈ 04:00 CET.
   _What is not proven:_ that those rows were still there at 15:30. I never read the `samples_v4`
   partition 2026-10-30 at session start (only `time_series_v4`'s), so I cannot date the loss
   inside the session. The TTL info made it certain they were going that day, and a reversible
   hold was one statement away.
2. **A deadlocked ALTER sat on the production ClickHouse server for 4 h 40 m.** Probe 2 issued
   `SYSTEM STOP MERGES` and then the materializing ALTER, which waits on a mutation that merges
   being stopped holds back. My own design error, with no timeout on the script. The harness
   backgrounded the job; `job_output wait=true` came back `Status: running` without blocking; I
   ended the turn and the job ran unsupervised until 20:31.
   _Blast radius, as far as I read it:_ none outside the scratch database. One scratch database
   with two tables (`ctl`, `exp`: 4 rows each), one pending mutation, one ALTER query. I did not
   measure whether the stuck mutation delayed merges on other tables. Cleaned in §a.5.
3. **Five hours, zero repo changes.** A design that fits in one script function and one option is
   still only in this file.

## e) WHAT WE SHOULD IMPROVE

1. **Hold first, design second.** A reading that says "this expires today" earns a reversible
   hold in the same minute, or a one-line message to the owner, before any source reading.
2. **Bound every probe.** `timeout 120 …` around each `clickhouse-client`, `--max_execution_time`
   on DDL that can wait, and never `SYSTEM STOP MERGES` before an ALTER with
   `materialize_ttl_after_modify = 1`. A harness job that was backgrounded is not watched:
   `job_output wait=true` did not block on this harness, so poll the PID (`test -d /proc/<pid>`)
   until it is gone.
3. **"Retention ramps, it does not jump" has a price the docs do not state.** `docs/services/signoz.md`
   says the 90-day retention holds and that old parts keep their old schedule, "metrics 60 d".
   The stored info I read says **30 days** for partitions 2026-10-30 … 11-04 (10-30's max is
   11-29 23:59:57, exactly 30 days). Either the doc's 60 is wrong or the parts were re-materialized
   under 30 at some point; unresolved. The consequence holds either way: everything written before
   2026-11-28 still dies at 30 days, for every metric, while `signoz-retention` prints "converged
   — metrics 90d" because it reads the table clause, not the stored info.
4. **The converger verifies the clause, not the data.** A TTL check that reads `system.tables`
   cannot see a part about to be dropped under an older TTL. For the ai-meter exemption the proof
   has to be a row count on an expired partition, not a clause.
5. **An empty part stayed behind.** After the mutation and the TTL pass emptied the scratch
   partition, `system.parts` showed an active part `20261129_1_1_3_2` with 0 rows. One
   observation, not investigated; it decides whether pruned daily partitions leave 365 empty
   parts a year behind.
6. **Catalogue rows outlive their samples.** `time_series_v4` still holds the series rows for
   2026-10-30 00:00–20:00 CET (629,208 rows in 3 parts, unchanged since 15:30) while the samples
   of those hours are gone. What the dashboards draw for that window was not checked.
7. **The task is urgent in a way the queue does not show.** Its row is a `[decision]` from
   2026-10-17 ("5m default may hide short bursts"). Nothing in the queue says the history is
   being deleted daily since today.

## f) Things to get done next

Direct follow-ups of this session, ranked. Thirteen items; the list was not padded to fifty.

| #  | Item                                                                                                                                                                                                                                                                                             | Where                                                                | Gate            |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------- | --------------- |
| 1  | **Emergency hold on TTL deletion for the metric tables** until row 4 is live. Needs the owner's go (§g 1).                                                                                                                                                                                       | live ClickHouse                                                      | owner           |
| 2  | **Re-run the probe correctly:** no `STOP MERGES`, `timeout` on every statement, a concurrent INSERT during the materializing ALTER. Answer: does the conditional clause keep ai rows; is `materialize=0` + `ttl_only_drop_parts=0` enough; does the ALTER block inserts; the `engine_full` text. | `~/.cache/aimeter-forever/`                                          | row 1 or none   |
| 3  | **Decide the form** from row 2 (materializing ALTER, or a separate async `MATERIALIZE TTL`).                                                                                                                                                                                                     | this design                                                          | row 2           |
| 4  | **Apply the exemption to the nine live tables** and prove it from bytes: ai-meter rows survive on a partition older than its TTL.                                                                                                                                                                | live ClickHouse                                                      | row 3           |
| 5  | **Option + script + fail-closed verification** (`services.signoz.<forever list>` → `RETENTION_FOREVER_METRIC_PREFIXES`; apply after the repair pass; verify clause and `ttl_only_drop_parts`).                                                                                                   | `modules/nixos/services/signoz.nix`, `scripts/signoz-retention.sh`   | row 4           |
| 6  | **Fixture legs and negative legs:** exemption missing, setting back at 1, clause without the condition, a table that vanished.                                                                                                                                                                   | `scripts/test-signoz-retention.sh`, `scripts/negative-test-lints.sh` | row 5           |
| 7  | **Deploy, then read the proof:** the journal line, the nine clauses, and a range query 31 days back once 2026-11-28 is 31 days old.                                                                                                                                                              | `nix run .#deploy`, `journalctl -u signoz-retention`                 | row 6           |
| 8  | **Docs:** ai-meter.md (retention section), signoz.md (the exemption; fix "metrics 60 d", §e.3), monitoring.md, AGENTS.md gotcha for the blocking ALTER.                                                                                                                                          | `docs/`                                                              | row 7           |
| 9  | **Harvest this table** into `TODO_LIST.md` + `docs/todo/monitoring.md`, and rule the retention half of the `[decision]` row at `docs/todo/monitoring.md:301` / `TODO_LIST.md:2583`.                                                                                                              | queue + library                                                      | none (owed now) |
| 10 | **Growth in the disk alert text:** "ClickHouse Data Usage" names 90-day retention as the only cause; add the forever set and its ≈160 MiB a year.                                                                                                                                                | `modules/nixos/services/signoz.nix:1838`                             | row 8           |
| 11 | **Scope decisions:** traces (§g 2), backfill of the lost front from the ledger (§g 3).                                                                                                                                                                                                           | owner                                                                | owner           |
| 12 | **Investigate the empty part** after a full TTL prune (§e.5).                                                                                                                                                                                                                                    | scratch table                                                        | none            |
| 13 | **Reconcile the converger's verdict with the stored TTL info** so "converged" cannot print while old parts still carry a shorter TTL (§e.3, §e.4).                                                                                                                                               | `scripts/signoz-retention.sh`                                        | row 9           |

## g) Questions I cannot answer myself

1. **May I stop TTL deletion on the metric tables now, as an emergency hold?** The rest of the
   2026-10-30 ai-meter samples are fully expired at 23:59:57 CET and are gone within 4 h; after
   that it is one day of history per day. The hold is a production change outside the deploy path
   (which one: `SYSTEM STOP TTL MERGES` on 26.8.7, or the conditional clause itself once row 2 has
   proven it; each costs a disk-growth risk I would state before running it). I stopped because
   you said to wait.
2. **Are the ai-meter spans ("metrics" only, or traces too)?** The per-call GenAI spans under
   `service.name = ai-meter` have their own 90-day TTL. I would leave them out (the ledger holds
   the per-call facts, and spans are the heavier signal); it changes the table list.
3. **Should the lost front be rebuilt from the ledger?** `usage.jsonl` holds one fact line per
   call since 2026-10-16. Whether to replay it into the store as samples for the days that are
   gone (everything before 2026-10-30 20:14 CET, plus whatever falls before the hold) or to accept
   the gap and start "forever" from what survives, is a call on how much the missing weeks matter.
