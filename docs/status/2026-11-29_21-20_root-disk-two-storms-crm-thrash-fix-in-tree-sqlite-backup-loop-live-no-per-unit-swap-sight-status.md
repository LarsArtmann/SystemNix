# Status 2026-11-29 21:20: the root-disk storm was two storms; the CRM one is root-caused with its fix in tree, the second is live right now; the throttle warning's line is exceeded a thousand-fold by five units at once and nothing measures swap per unit

Written at the owner's order ("FULL COMPREHENSIVE & DETAILED STATUS UPDATE"). It continues the
17:00 report of this session
(`2026-11-29_17-00_root-disk-pinned-by-crm-memory-budget-thrash-diagnosed-fix-in-tree-status.md`),
whose evidence lists are not repeated, and it answers the two questions put to this session:
"What is wrong with I/O that we have 100% root disk usage sustained?" and "How can we not notice
excessive SWAPing per service?"

**Three answers in as many paragraphs.**

**Storm one, 14:18 to 14:53, is understood and its fix is in tree, not live.** `crm-server` ran
under a 1 GiB memory cap with a 1.54 GB SQLite journal whose page cache is charged to the unit.
It could never keep the journal cached: the kernel throttled it against its `memory.high` line,
pushed its Go heap out to zram and faulted it back about 17,000 times a second, and every scan
re-read the journal from the QLC root disk in 4 KB pieces. That is the 100% busy root disk (a
few MB/s of small reads) and the "150 GB read, 137 GB written": 36,065,435 writes of exactly one
4 KB page each (147.7 GB, swap pages and nothing else) and 36,480,997 reads averaging 4,428
bytes (at least 12.1 GB from the disk, up to 149 GB from zram). The by-phone 500s in the same
journal are the same fault seen from the API. `MemoryMax = "10G"` and a memory-budget alarm are
committed (`d272fb20d`), proven by a sandbox A/B and by a toplevel eval at `f96fc7429`. The live
unit still has the 1 GiB cap, so `crm-server` must stay stopped until a deploy.

**Storm two has been live since 15:57:57 and is not mine to stop.** One process,
pid 1713451, `sqlite3 file:/var/lib/dnsblockd/tracking.db?mode=ro .backup
/home/lars/tmp-dnsblockd-repro/tracking.db`, running inside another agent session's scope
(session-160, a `crush` started 14:57:52), has written 2,250.9 GB to the root partition. That
is 94% of everything written to the root disk in this boot (2,390 GB). In two samples it wrote
76 to 136 MB/s and the root disk (`nvme0n1`) was 93% busy with 14.6 ms write latency. The disk
has been busy 21,696 of the 25,362 seconds of this boot. The copy has not finished in 5 h 23 min
(destination 1.44 GB of a 4.8 GB source plus a 564 MB WAL). Inference, not verified against the
SQLite documentation or a trace: the online backup restarts whenever another process modifies
the source, and dnsblockd writes that database continuously.

**Why nobody noticed the swapping: the counter was exported, the rule over it was exceeded a
thousand-fold, and it is exceeded by five units at once; swap traffic itself is measured
nowhere.** `system-health` exports every monitored service's `memory.events high` (throttle
passes) every two minutes, and a live SigNoz rule, "Chronic Memory Throttle (>1000 MemoryHigh
passes in 1h)", severity warning, channel Discord Alerts, consumes it. SigNoz holds crm-server's
series across the whole incident: +537,245 passes in half an hour at 11:30 on 11-28; +446,261 in
the 86 minutes after the 16:34 restart; then **zero for 20 hours**; then +5,378 and +36,490 in
the four minutes of the 14:12 restart; then, on the 14:18 boot, 1,017 at 14:30 rising to 447,715
at 14:54 (+446,698 in 24 minutes, about one million per hour); then nothing after the stop. At
14:50 the same rule's condition was true for five units: crm-server 283,626 per hour, dnsblockd
85,830, forgejo 9,451, geometrikks 9,294, boot-mirror-sync 1,281. A warning that is always on is
not a notice. Three things made it worse. The rule counts throttle passes, not swap: `pswpin`,
`pswpout` and `memory.swap.*` are exported by nothing (my crm alarm is the only reader in the
repo). Every surface that shows the bytes calls them disk IO: systemd prints "written to disk",
`/proc/<pid>/io` and the guard's IO-TOP count them as storage, so three earlier investigations
(2026-11-14, 11-19, 11-24) filed it as a read-volume or disk storm. And the one unit-specific
alarm on the path, the by-phone storm alarm, fired in 20 hours of the last three days with a
WHY/FIX text that blamed the app version. Last: the damage is done in the first 90 minutes after
every start; afterwards the unit shows zero throttle events and every gauge reads calm until the
next start.

## Scope line

**Verified for this report (commands run at report time, artifacts read):**

- `date` at 21:08:33 and 21:20:30 CET. HEAD `941096073` at 21:20, tree clean. Earlier in the
  session: `d9790008a` to `5ba68a050`. This session's commits, all daemon-made ("heuristic"):
  `30679640e`, `a06ef772f`, `7372e69c8` (crm.nix), `b6ecf837c` (networking.nix), `d272fb20d`
  (crm.nix final + overlays/shared.nix), `f96fc7429`, `5ecc2b0ac` (docs, queue, changelog).
  `d0cf32fa1` (20:46, another session) re-pinned the vendorHash in crm.nix and five siblings.
- `git show HEAD:` of my three code files: `crm.nix` line 434 `MemoryMax = lib.mkForce "10G"`,
  alarm at 674/683/759; `overlays/shared.nix` lines 12 to 18 (`saneBackendNames`);
  `networking.nix` lines 177 to 184 (no `extraBackends` line).
- `busctl get-property` on `crm-server.service` at 21:09: `ActiveState=inactive`,
  `SubState=dead`, `MemoryMax=1073741824`, `MemoryHigh=858993459`,
  `ExecMainStartTimestamp` 14:18:04. `/etc/systemd/system/crm-server.service:22-23`:
  `MemoryHigh=858993459`, `MemoryMax=1G`. No `crm-alarm-memory-budget` timer in
  `/etc/systemd/system/timers.target.wants/`. `readlink /run/current-system` equals
  `system-1035-link` (created 13:57, nixpkgs `26.11.20261124.58d0d3e`); HEAD's lock is
  nixpkgs `78cc855`. Nothing built after 13:57 is live.
- `/var/log/systemnix-deploys/`: seven attempts since 17:00, all read. `17-21-47` ran the
  battery for 1554 s and exited 1 ("148 passed, 67 warnings, 8 failed": eight stale go-modules
  vendorHashes, among them `kith-crm-b8c759d…` specified `sha256-QwestxHh…`, got
  `sha256-UfQaI2z8…`). `18-23-32` refused at entry: "I/O PSI some avg10 = 21.43% WITH disk busy
  = 101.0%" plus the same eight hashes. `17-17-02` and `17-17-55`: rc 12, pressure refusals.
  `17-17-03`, `17-30-09`, `17-37-37`: rc 13, another deploy held the lock.
  `/var/lib/memory-emergency-guard/last-trip` = 19:05:32. No attempt after 18:23.
- `/proc/1713451/{io,stat,cmdline,fd}` at 21:09, 21:15 and 21:20; `/proc/diskstats`;
  `/proc/pressure/io`; one 10 s run of `~/.cache/io-diag/iosample.sh` at 21:09 (output
  `~/.cache/io-diag/sample-2109.txt`); `ls -la` of the two database files. The guard's journal
  in the last 40 minutes names `session-160.scope @128MB/s [pattern]`.
- `git grep -E 'pswpin|pswpout|memory\.swap\.(current|peak)|memory\.events'` over the tracked
  tree without `docs/` and `*.md` (no `head`): the only reader of `pswpin`/`pswpout` is my
  `crm.nix`. `system-health.nix` lines 100 to 134 (90% of MemoryMax, `max` threshold 100),
  608 to 628, 1056 to 1090 (census by `memory.current`), 1650 to 1696 (`high` counter per
  monitored service), 3356 to 3366 (Gatus "Memory Events Thrash" on `max` only).
  `_signoz-alerts.nix:283-300`: the "Chronic Memory Throttle" rule, `increase(…[1h]) > 1000`,
  severity warning, `preferredChannels = [ "Discord Alerts" ]` (line 96).
  `/etc/signoz/rules/memory-throttle-chronic.json` is a live symlink dated 14:17.
- Four SigNoz queries over loopback through `systemnix_signoz_api_get`
  (`scripts/lib/signoz-dashboards-drift.sh`, `PORT_SIGNOZ=8080`), results in
  `~/.cache/io-diag/signoz-{throttle-crm,throttle-top,crm-day,crm-storm}.json`:
  `system_service_memory_events_throttle_high{service="crm-server"}` from 11-28 11:00 to
  11-29 15:10, and `topk(8, increase(…[1h]))` at 14:50.
- Arithmetic on the unit's exit counters: `IOWriteBytes` 147,733,061,632 over 36,065,435 writes
  = 4,096 bytes each; `IOReadBytes` 161,527,844,864 over 36,480,997 reads = 4,428 bytes each.
- `~/.cache/crm-diag/exp-v2-relaxed.out` (the parallel session's summary, read only).
- The 17:00 report's verification list, not re-run.

**Not verified here:**

- Whether the "Chronic Memory Throttle" rule actually went to firing state and whether Discord
  delivered it: the rule file is live and its query condition was exceeded (above), but the
  rule engine's state history and the channel were not queried.
- Why the `.backup` never finishes: the restart-on-source-change mechanism is my reading of the
  numbers, not a test.
- Which share of the root disk's reads in storm one was `crm-server`'s (cgroup gone), and
  whether freeze #67 of this evening (reports 17:20 and 20:31 exist) overlaps the write storm.
  Not investigated.
- That the eight re-pinned vendorHashes are right: no deploy or keep-going build has run since
  `d0cf32fa1`.
- That the interim `systemctl set-property --runtime` path works (needs root).
- That the CPU burn after startup is the Go GC against `GOMEMLIMIT=768MiB`: a hypothesis with
  no GC trace.
- Anything about dnsblockd's tracking database beyond its size. The other session's task owns it.
- The three `crm` repo items (rebuild context, post-start catch-up, webphone backoff): read,
  not changed.

## §0 The three self-review questions

**What did you forget?**

1. To keep answering the question after I had answered it. At 15:12 I sampled the root disk
   once (4.2% busy) and reported it quiet. At 15:57:57 another writer started and has pinned
   the same disk for five and a half hours. The cumulative line in `/proc/diskstats` would
   have shown 2 TB of writes at any moment; I never looked at it until this report.
2. To look for the signal that already existed. I wrote "no layer watches this" at 17:00 and
   again in the first draft of this report. The throttle counter is exported every two
   minutes, and SigNoz had crm-server's whole story, including the 20 calm hours that explain
   why nobody saw it between starts. I found it only when I made the absence claim exhaustive.
3. To ask why five units are over the throttle line at once. I built a swap alarm for one unit
   and filed the rest.
4. That my own alarm's static leg is too low. I sized `PEAK_PER_LEDGER = 2.5` from my runs
   without CV load; the parallel session measured a 2.5 GiB heap under CV replay, which makes
   the need about 2.7× the ledger. The dynamic legs still fire; the predictive one would stay
   silent.
5. That `GOMEMLIMIT=768MiB` sits under a 1.5 to 2.5 GiB live heap. I recorded the CPU burn as
   "not explained" and stopped there.
6. That my fix could not deploy even with a green gate: the 15:00 lock wave made the CRM
   vendorHash stale, and the first deploy battery lost 26 minutes finding out.
7. The small things from the 17:00 report still stand (believing "150 GB" were disk bytes for
   the first 20 minutes, the `dbstat` scan, the client-free run that had a client).

**What could you have done better?**

1. Read the per-partition cumulative counters at the start and at the end. One `awk` over
   `/proc/diskstats` is the difference between "quiet at 15:12" and "written 2.3 TB since
   boot".
2. Queried SigNoz before designing an alarm. One `query_range` would have shown the start-time
   shape (450k passes in the first 90 minutes, then zero) and pointed at the catch-up phase
   hours earlier.
3. Checked the parallel session's results before sizing. Their harness had already measured
   the heap under load; my 2.5 was written at 16:45 and not revisited.
4. Run a keep-going build in the worktree after my change. The eval was green; the CRM FOD
   was not, and §11 of the deploy battery found it 35 minutes later.
5. The 17:00 list: the `dbstat` scan on the live ledger, about 20 minutes of harness bugs,
   three versions of the budget comment.

**What could you still improve?**

1. Make the existing throttle signal actionable and add the missing one (swap traffic per
   unit): f3, f7, f28.
2. Turn the sampler and the budget A/B harness into scripts under `scripts/` with selftests
   (f12). They exist only in `~/.cache/io-diag/`.
3. Make the guard's IO-TOP line split bytes per device and label zram (f6). It listed
   `crm-server` as a disk mover at 3 to 22 MB/s and lists `session-160.scope @128MB/s` without
   saying which disk.
4. Fix the by-phone alarm's WHY/FIX text in the crm repo (f10). It sent three days of readers
   to "check the crm-server version".
5. Teach the status-report scope line to include cumulative disk counters and one SigNoz
   query for any IO or memory report.

## a) FULLY DONE

1. **Storm one root-caused with numbers.** `harden { MemoryMax = "1G" }` gives `MemoryHigh`
   819 MiB; the unit's memory peak was 821.5M. Timeline: 14:18:04 start, 14:20:04 "composing
   engine", 14:33:09 composed (784,911 ms), 14:33:16 to 14:33:26 five by-phone 500s, 14:33:41
   "phone index ready", 14:33 to 14:43 by-phone 121 per minute all 200, 14:43:41 the TTL rebuild,
   14:44 to 14:53 every poll a 500 after 3 s (41 per minute), 14:53:22 stopped by the owner.
   Exit counters: 150.4G read, 137.5G written, 36.5M reads + 36.1M writes. System-wide in that
   boot at 15:19: `pswpin` 36,869,166, `zram0` 151.0 GB read, the Lexar 14.6 GB written.
   Evidence: the 17:00 report §a; `~/.cache/io-diag/crm-journal.txt`.
2. **The throttle counter tells the same story from the monitoring side.** crm-server's
   `memory.events high` rose by 446,698 between 14:30 and 14:54 today (SigNoz, 2 min step), by
   444,842 in the 86 minutes after the 11-28 16:34 restart, and by 537,245 in half an hour at
   11:30 on 11-28; between those starts it did not move for 20 hours.
3. **Why the rebuild never finishes.** `internal/machineapi/phoneindex.go` `contacts()` runs
   `FindContacts` under the first caller's request context behind the index mutex (deployed
   rev `e961dcb`, lock rev `b8c759d`, unchanged at crm HEAD `8486e82`).
4. **A/B, deployed binary, cold reflink copies, bounded sandbox unit.** 6G cap: engine
   composed in 49.6 s / 34.0 s / 74.2 s, `high` events 0, swap pages 0, peak 2.8G to 3.2G,
   by-phone 150 of 150 at 200, p50 9 ms, p99 107 ms, max 220 ms, the journal read once
   (1,426 MB). Artifacts `~/.cache/io-diag/repro/{b,b2,c1}/`.
5. **Fix 1, budget.** `modules/nixos/services/crm.nix:434` `MemoryMax = "10G"` (commit
   `d272fb20d`). Evaluated at `f96fc7429`: `MemoryHigh` 8,589,934,592. Toplevel eval rc 0
   (`/nix/store/ncakcg7gwn5kl7i6c9qi8a3cqpdwx953-nixos-system-evo-x2-27.05.20261127.78cc855.drv`,
   17:06:45).
6. **Fix 2, alarm.** `crm-alarm-memory-budget.service` + `.timer` (same commit, crm.nix:674 and
   :759): ledger × factor against `memory.high`, `high` events ≥ 100, swap pages ≥ 10,000,
   storage ≥ 20 MB/s per window (state file `~/.local/state/crm/memory-budget.state`). The
   budget, throttle and swap branches were run on fixtures on the first version of the script
   and are unchanged since; the storage-rate leg with its short-window and counter-reset cases
   was run on the final version. Exit 0 / 2 / 1 as specified.
7. **Fix 3, found on the way: the evo-x2 toplevel did not evaluate at HEAD.** Since the 15:00
   lock wave (`642188bca`, nixpkgs `78cc855`) every extra SANE backend needs
   `passthru.saneBackendNames`. Removed `hardware.sane.extraBackends = [ pkgs.sane-backends ];`
   from `platforms/nixos/system/networking.nix` (`b6ecf837c`); added the passthru to `brscan5`
   in `overlays/shared.nix` with the same store path (`d272fb20d`). Red at pure HEAD
   `7372e69c8`, green at `f96fc7429`. `nix fmt -- --fail-on-change` clean,
   `checks.x86_64-linux.statix` and `.deadnix` rc 0.
8. **Docs and queue, first pass.** `docs/services/crm.md` "Traps" (first bullet);
   `docs/agents/stability.md` section "Unit-budget thrash" + index entry; `CHANGELOG.md` two
   entries. Two queue rows closed (`TODO_LIST.md:3751`, `:3755`; `docs/todo/stability.md:45`,
   `:50`). New rows: upstream queue row `TODO_LIST.md:848` + `docs/todo/upstream.md` (last
   row); `[blocked:deploy]` row `docs/todo/stability.md:561`; `[decision]` row
   `docs/todo/storage.md` (last row). NOW bullet `TODO_LIST.md:27` extended.
9. **Sandbox cleaned.** Transient units reset, ledger copies trashed, both worktrees removed,
   no process of mine alive (`pgrep -af io-diag/repro` empty at 17:0x).
10. **Second pass, this report.** Storm two identified to one PID with its command line, files
    and rates. The swap question answered from the monitoring side: the existing counter, its
    history, the rule over it, and the five units over its line at 14:50, all read from SigNoz
    and the repo. The `crm.md` trap corrected (writes are exactly one page each; reads average
    4,428 bytes, at least 12.1 GB from the disk).

## b) PARTIALLY DONE

1. **The fix is not live.** Works: in tree, evaluated, formatter and linters clean. Open: no
   deploy since 13:57. Blockers at 21:20: the IO gate (the root disk is pinned by storm two)
   and unproven vendorHash re-pins. `crm-server` has been down 6 h 27 min: CV sync, webphone
   lookups and `/api/contacts` for InboxClean are off; `crm-liveness` and
   `crm-alarm-projection-lag` are failed. Effort: S once the gates clear.
2. **My alarm's predictive leg is too low.** Works: three dynamic legs (verified on fixtures).
   Open: `PEAK_PER_LEDGER = 2.5` should be 3.0 or more (parallel session, `high=3G`: anon
   2,505 MB, swap peak 162 MB, `high` events 12,309 under a CV replay of 2,244 PATCHes). With
   `memory.high` 8 GiB the budget is still right; only the alarm's early warning is late.
   Effort: S. Folded into the `[blocked:deploy]` row.
3. **Per-unit swap visibility.** Works: the throttle counter for monitored services (every two
   minutes) and for `crm-server` a swap alarm after the deploy. Open: swap traffic per unit is
   exported nowhere, and the throttle warning is standing for several units. Effort: M (f3).
4. **The 2026-11-24 attribution row** ("crm-server ~12MB/s writes + PSI ≥45% for ~14h"):
   the 2026-11-29 numbers fit the same mechanism; the 11-24 window was not re-measured. Row
   annotated on both surfaces, still open. Effort: S (tick when the deploy lands).
5. **Queue hygiene of my two closed rows.** They are `[x]` on both surfaces, and a later pass
   re-stamped them: `TODO_LIST.md:3751` and `:3755` now read `[x] [ready] [ready]`,
   `docs/todo/stability.md:45` and `:50` read `[x] [done 2026-11-29] [ready]`. Gate-clean,
   ugly, not pruned. Effort: S.

## c) NOT STARTED

1. **Swap traffic per unit, and an actionable throttle alert.** Not started: this session was
   scoped to the CRM incident, then told to report and wait. Priority: highest (the owner's
   question). Spec in f3 and f7.
2. **Triage of the standing throttle offenders** (dnsblockd, forgejo, geometrikks,
   boot-mirror-sync at 14:50). Not started: not looked at beyond the numbers. Priority: the
   owner's call (§g2).
3. **The crm repo items:** rebuild detached from the caller's context with a stale snapshot
   served meanwhile; the post-start catch-up bounded; webphone backoff; the by-phone alarm
   text. Not started: two sessions were active in that repo, and its daemon pushes every
   commit. Queued on both surfaces (`TODO_LIST.md:848`).
4. **`goMemLimit` re-sizing** (`GOMEMLIMIT` 768MiB under a 1.5 to 2.5 GiB live heap). Not
   started: hypothesis without a GC trace; needs an A/B. Priority: high after the deploy.
5. **Ledger on the Samsung hot tier.** Decision row only.
6. **Guard IO-TOP per-device split.** Not started.
7. **Storm two.** Identified, not touched. It is another session's process.

## d) TOTALLY FUCKED UP

1. **The root disk is pinned right now by one process of another session.** pid 1713451,
   `sqlite3 file:/var/lib/dnsblockd/tracking.db?mode=ro .backup
   /home/lars/tmp-dnsblockd-repro/tracking.db`, started 15:57:57, parent `crush` 1824000 in
   `session-160.scope`, cwd `/home/lars/tmp-dnsblockd-repro`. `write_bytes` 2,215.9 GB at
   21:15 and 2,250.9 GB at 21:20; `rchar` 7,600 GB; 76 to 136 MB/s in two samples.
   `nvme0n1`: 2,390 GB written this boot, busy 21,696 s of 25,362 s (85%), 93% busy with
   `w_await` 14.6 ms in the 21:09 sample; IO PSI some avg60 14 to 47% across the evening.
   Severity: blocks every deploy (the 18:23 refusal names "disk busy = 101.0%"), 2.3 TB of
   writes on the QLC disk in seven hours. Root cause: inferred (backup restarts on every source
   change). Mitigation: stop that PID, which I will not do without the owner (§g1); then take
   the copy from a btrfs snapshot or a stopped writer instead.
2. **The throttle alarm cries wolf.** Severity: the one rule that covers this class is a
   standing warning on this box. Root cause: its threshold (1,000 passes per hour) sits far
   below what several units do all day (dnsblockd 85,830 per hour, forgejo 9,451, geometrikks
   9,294 at 14:50), nothing routes a firing to a row or a fix, and it does not look at swap.
   Mitigation today: the one-off probe in `docs/agents/stability.md` "Unit-budget thrash".
   Fix: f3, f7, f28.
3. **Swap traffic per unit is exported nowhere.** Severity: the quantity that made this storm
   (36.07M swap pages written and up to 36.48M read in 35 minutes) is invisible as swap on
   every dashboard. Root cause: no reader of `pswpin`/`pswpout`/`memory.swap.*` (exhaustive
   `git grep`). Fix: f3.
4. **Every surface calls swap traffic disk IO.** systemd ("written to disk"), `/proc/<pid>/io`,
   the guard's IO-TOP. Severity: it sent three investigations down the disk path. Fix: f6 and
   the probe written in `docs/agents/stability.md`.
5. **`crm-server` is down since 14:53** (owner's stop, correct under the 1 GiB cap).
   Severity: CV sync and the CRM API are off; two alarms are failed. Mitigation: deploy and
   start; interim `set-property --runtime` (unverified, root).
6. **The toplevel did not evaluate at HEAD from 15:00 to 16:38** and nothing said so: the
   first proof that hit it was mine. Fixed (`b6ecf837c`, `d272fb20d`).
7. **My alarm's `PEAK_PER_LEDGER = 2.5` is below the measured need under CV load.** Severity:
   low (dynamic legs fire); it is a defect in a change I called done. Fix: S.
8. **The by-phone storm alarm's WHY/FIX text** (`scripts/byphone-health-check.py`, crm repo)
   says "check crm-server version carries the phoneindex wave; inspect DEBUG rebuild lines".
   It fired in 20 hours of the last three days and pointed away from the cause. Severity:
   medium (it is the alarm that should have found this). Fix: S, crm repo.
9. **Two deploy batteries were spent on a stale vendorHash set** (1554 s + 283 s) after the
   15:00 lock wave, which ran without a keep-going proof. Known class (`docs/todo/pipeline.md`
   rows), recurred today.
10. **Noticed, not investigated:** freeze #67 of this evening (two reports exist); seven failed
    units at session start; CI `negative-tests.yml` red since forever; the Samsung at 87 to 91%
    busy in both of my samples from agent sessions' `rg`/`crush` reads (2.9 TB read since boot).

## e) WHAT WE SHOULD IMPROVE

1. **Export swap traffic per unit.** Impact: the quantity that turns throttling into an IO
   storm is not on any dashboard. Fix: in the `system-health` collector, next to the existing
   `high` counter, read `memory.stat pswpin`/`pswpout` and `memory.swap.current` for every
   monitored service; metrics `system_service_swap_pages_in_total`, `…_out_total`,
   `system_service_swap_bytes`.
2. **Make the throttle rule mean something.** Impact: it has been true for several units all
   day. Fix: (a) a first-fire routes to a TODO row per unit (the pool already harvests); (b)
   severity rises to page when the same unit has swap traffic; (c) the standing offenders are
   fixed or waived explicitly, so that a firing is news again.
3. **`system-health`'s per-service memory line.** Impact: a unit at `memory.high` sits at 80%
   of Max and never crosses the 90% line; the Gatus check watches `max` only. Fix: Gatus
   condition on the per-unit rate of `high` events and on swap pages.
4. **The memory guard's IO-TOP.** Impact: it ranks a zram-thrashing unit as a disk mover and
   does not say which disk a real mover hits. Fix: print bytes per device, name zram, name the
   busiest device.
5. **The deploy gate's refusal text.** "disk busy = 101.0%" does not say which disk or who.
   Fix: print the top device and the top three cgroups on it.
6. **Copies of live databases.** A `.backup` of a hot 4.8 GB database onto the root disk ran
   for five hours. Fix: a house rule (snapshot or stopped source, destination off the QLC
   root) and a guard pattern that treats a long-running `sqlite3 … .backup` into `$HOME` as a
   pausable headless tree.
7. **Unit budgets for page-cache workloads.** The budget must clear the file plus the heap
   with room; the eval-time audit (MemoryHigh ≥ 50% of MemoryMax) cannot see that. Fix: a
   per-unit declared working-set size checked at eval time, or item 1.
8. **`GOMEMLIMIT` above the live heap.** Impact: likely the CPU burn after every start. Fix:
   A/B, then set `goMemLimit` from the measured heap.
9. **Proof before deploy.** A keep-going toplevel build in a worktree after any lock wave; the
   eval alone was green while the FOD was stale.
10. **Status reports about IO or memory.** Scope lines should quote cumulative per-partition
    counters and one SigNoz series, not one sample and not an absence claim without an
    exhaustive grep.
11. **The upstream phone index.** Rebuild on a detached context, stale snapshot meanwhile.

## f) NEXT (ordered by impact; 30 items, not padded to 50)

| #  | Task                                                                                                                                                                                                                                                                         | Impact   | Effort | Category      |
| -- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------ | ------------- |
| 1  | Stop or let finish pid 1713451 (the `.backup` loop); then trash the 1.44 GB partial copy in `/home/lars/tmp-dnsblockd-repro`                                                                                                                                                 | Critical | S      | Incident      |
| 2  | Deploy, start `crm-server`, verify: `memory.events` `high 0`, `memory.stat` `pswpin 0`, a `Consumed` line in GB, first `crm-alarm-memory-budget` PASS                                                                                                                        | Critical | S      | Bug           |
| 3  | `system-health`: export swap pages in and out and swap bytes per monitored service; SigNoz alert on pages per second                                                                                                                                                         | Critical | M      | Monitoring    |
| 4  | Raise `PEAK_PER_LEDGER` to 3.0 in `crm.nix`, re-run the fixture cases                                                                                                                                                                                                        | High     | S      | Bug           |
| 5  | Re-prove the eight re-pinned vendorHashes with a keep-going toplevel build in a worktree                                                                                                                                                                                     | High     | M      | Pipeline      |
| 28 | Triage the units over the throttle line at 14:50: dnsblockd (85,830 per hour), forgejo (9,451), geometrikks (9,294), boot-mirror-sync (1,281): fix or waive each                                                                                                             | High     | M      | Bug           |
| 6  | Guard IO-TOP: bytes per device, zram labelled, busiest device named                                                                                                                                                                                                          | High     | S      | Monitoring    |
| 7  | "Chronic Memory Throttle" rule: a firing opens or updates a per-unit row; severity page when the unit also swaps; Gatus leg on the per-unit `high` rate                                                                                                                      | High     | S      | Monitoring    |
| 8  | crm repo: phone-index rebuild under `context.WithoutCancel` with its own timeout, stale snapshot served during a refresh                                                                                                                                                     | High     | M      | Bug           |
| 9  | crm repo: find what the post-start catch-up does (3+ CPU-minutes, about 450k throttle passes in the first 90 minutes under the old cap; the parallel session's replay logs 2,014 PATCHes at 200 and 230 non-200, with WARN lines for `deal.update_description`) and bound it | High     | M      | Performance   |
| 10 | crm repo: correct the by-phone alarm's WHY/FIX text                                                                                                                                                                                                                          | Medium   | S      | Bug           |
| 11 | `GOMEMLIMIT` A/B (768MiB against a value above the measured heap), then set `goMemLimit`                                                                                                                                                                                     | High     | S      | Performance   |
| 12 | Productize `iosample.sh` and the budget A/B harness under `scripts/` with selftests                                                                                                                                                                                          | Medium   | M      | Quality       |
| 13 | Deploy gate refusal: name the disk and its top writers                                                                                                                                                                                                                       | Medium   | S      | Feature       |
| 14 | House rule and guard pattern for copies of live databases onto the root disk                                                                                                                                                                                                 | High     | S      | Quality       |
| 15 | Post-deploy §17 sweep: `high` events and swap pages become a FAIL, and the sweep runs on a timer                                                                                                                                                                             | Medium   | S      | Monitoring    |
| 16 | webphone poller: backoff on 5xx                                                                                                                                                                                                                                              | Medium   | S      | Bug           |
| 17 | Decision: ledger on the Samsung hot tier                                                                                                                                                                                                                                     | Medium   | M      | Decision      |
| 18 | Verify (or refute) the interim `set-property --runtime` start path on the live unit                                                                                                                                                                                          | Medium   | S      | Documentation |
| 19 | Check whether freeze #67 of this evening overlaps the write storm                                                                                                                                                                                                            | High     | M      | Stability     |
| 20 | `docs/agents/monitoring.md`: the standing-warning trap, the swap gap and the SigNoz probe                                                                                                                                                                                    | Medium   | S      | Documentation |
| 21 | Session-start probe: top three units by throttle rate and swap traffic                                                                                                                                                                                                       | Medium   | S      | Feature       |
| 22 | `crm.md`: record the parallel session's CV-replay numbers (heap 2.5 GiB, 12,309 `high` events at a 3G line) and the SigNoz start-time shape                                                                                                                                  | Medium   | S      | Documentation |
| 29 | Read the "Chronic Memory Throttle" rule's state history and the Discord channel for 11-28 and 11-29: did it fire, was it delivered, who saw it                                                                                                                               | High     | S      | Monitoring    |
| 30 | SigNoz dashboard: a panel of throttle rate and swap traffic per unit (rates, not cumulative gauges)                                                                                                                                                                          | Medium   | S      | Monitoring    |
| 23 | Fix the double tags on the two closed rows, both surfaces, and prune them                                                                                                                                                                                                    | Low      | S      | Cleanup       |
| 24 | Tick the 2026-11-24 attribution row when the deploy lands                                                                                                                                                                                                                    | Low      | S      | Cleanup       |
| 25 | dnsblockd `tracking.db`: 4.8 GB with a 564 MB WAL (noticed while naming the writer; the other session's task)                                                                                                                                                                | Medium   | S      | Investigation |
| 26 | nixpkgs: confirm `brscan5` lacks `passthru.saneBackendNames` upstream, file or watch, drop the shim when fixed                                                                                                                                                               | Low      | S      | Upstream      |
| 27 | Measure (not infer) whether a stopped unit's journal pages stay cached under the parent slice                                                                                                                                                                                | Low      | S      | Investigation |

## g) QUESTIONS I CANNOT ANSWER MYSELF

1. **Do you want pid 1713451 stopped now?** It is another session's process
   (`session-160.scope`, a `crush` working in `/home/lars/tmp-dnsblockd-repro`), it is the
   reason the root disk is at 93% and the reason deploys are refused, and the standing rule is
   to ask before touching a PID that is not mine. I identified it from `/proc` and two samples;
   I did not signal it.
2. **The throttle warning is standing for dnsblockd, forgejo, geometrikks and
   boot-mirror-sync. Which of them do you want treated as incidents now, and which waived on
   record?** I can read their counters (85,830, 9,451, 9,294 and 1,281 passes per hour at
   14:50) but not which of them you already know about and accept; the rule's `designed` flag
   covers only units that have no `MemoryMax`, and these four have one.
3. **Does the 2026-09-18 "the live journal stays in place" decision cover a bind mount of the
   same home path onto the Samsung hot tier?** I read the decision text in the module header
   and the runbook; it rules out a `/var/lib` migration and says nothing about a same-path
   mount, and a cold boot still reads 1.4 GB from the QLC disk (34 to 74 s) with the right
   budget.

## h) HARVEST RECORD

**HARVESTED** (each on both surfaces):

- NEW queue row + library row: "Per-unit swap traffic: export it and alert on its rate, and
  give the standing throttle warning a triage path" (`TODO_LIST.md` monitoring section;
  `docs/todo/monitoring.md` last row). Covers f3, f7, f29, f30 and e1 to e3.
- NEW library row `[blocked:user]`: "Root disk pinned since 15:57:57 by another session's
  `sqlite3 … .backup` of dnsblockd's tracking.db (pid 1713451, session-160): stop it or let it
  finish" (`docs/todo/stability.md` last row). Covers f1, f14 and g1.
- NEW library row `[decision]`: "Throttle offenders under the standing 'Chronic Memory
  Throttle' warning: fix or waive dnsblockd, forgejo, geometrikks, boot-mirror-sync"
  (`docs/todo/monitoring.md`, second to last row). Covers f28 and g2.
- EXISTING row extended: "Deploy the crm-server memory-budget fix and start the unit with live
  verification" (`docs/todo/stability.md:561`; the NOW bullet `TODO_LIST.md:27` names it):
  the vendorHash and IO-gate blockers and the factor correction (f2, f4, f5) written in.

**NOT HARVESTED, deliberately:**

- f6, f12, f13, f15, f20, f21 are new asks for the monitoring and guard owners. The session
  has minted two queue rows against a cap of three; they stay in this report for the next
  harvest pass.
- f8 to f11, f16 belong to the existing upstream row (`TODO_LIST.md:848`), not re-edited.
  f17 is the existing decision row. f18 is part of the blocked row. f19, f25 are other
  sessions' subjects, listed as noticed.
- f22 to f24, f26, f27 are S-sized follow-ups of this session's own work, listed here so the
  next pass on this topic finds them.

**Intake balance:** 2 queue rows minted this session, 2 closed.

**NOW block:** its first bullet now points at the `[blocked:user]` row above (the block had
nine bullets, it has ten, the cap).

**TODO gate** (`bash scripts/check-todo-system.sh`, 21:36): rc 0, "TODO queue/library structure
clean"; its three WARN lines are the standing ones (3567 open rows against a cap of 3555, 133
entry drifts, 99 unharvested reports) and none names this session's rows or reports.

**Lesson written:** `docs/agents/stability.md` "Unit-budget thrash" (probe set);
`docs/services/crm.md` "Traps" (corrected tonight). The standing-warning trap is written here
and in the new monitoring row, not yet in `docs/agents/monitoring.md` (f20).

## Evidence files

- `~/.cache/io-diag/`: `crm-journal.txt`, `iosample.sh`, `samples/20261129-151239/`,
  `sample-2109.txt`, `repro.sh`, `repro/{b,b2,c1}/obs.txt|journal.txt|requests.txt`,
  `alarm-src.py`, `eval-wt.log`, `eval-final.log`, `session-probe.txt`,
  `signoz-throttle-crm.json`, `signoz-throttle-top.json`, `signoz-crm-day.json`,
  `signoz-crm-storm.json`.
- `/var/log/systemnix-deploys/2026-11-29_17-*.log` and `_18-23-32.log` (not copied).
- The 17:00 report for the first pass.
- `~/.cache/crm-diag/exp-v2-relaxed.out` (read only, the parallel session's).
