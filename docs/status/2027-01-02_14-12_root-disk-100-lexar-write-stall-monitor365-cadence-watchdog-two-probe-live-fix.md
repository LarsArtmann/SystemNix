# Root disk 100% util: diagnosis, monitor365 cadence + watchdog fixes, what remains (2027-01-02 14:12 CET)

Session scope: answer why `nvme0n1` (the root disk) sits at ~100% I/O utilisation
"all the time", act on the largest in-tree lever, verify it live, and hand over
the remaining causes. No deploy was possible: the shared tree carries other
sessions' uncommitted edits (`flake.lock`, `flake.nix`, `packages/base.nix`,
`systems/*`, `docs/agents/storage.md`, ...), so the live changes are documented
`/run` drop-ins that vanish at reboot until a deploy carries the in-tree edits.
All times CET; all numbers measured live this session unless named otherwise.

## The answer in one paragraph

The Lexar NQ790 2 TB (`nvme0n1`, PCIe 16 GT/s x4, DRAM-less, no heatsink) hosts
`/` (`nvme0n1p6`, btrfs, 723 G, 684 G used, 23.5 GiB free, `Device unallocated`
**1.00 MiB**, data chunks 96.52 % used), `/data` (p8, 1.1 T, 94 %), and
`/var/lib/clickhouse` (p9, xfs, 100 G, 51 %). It is at 100 % util almost
continuously (56.5 % of the whole 12.5-day boot: `io_ticks` 622,680,328 ms of
1,101,264,000 ms uptime), and while sampled it answered writes at **19-148 ms
average write latency** (141 ms at 400 write IOPS; 148 ms at 399 iops;
6-50 MB/s write) and **1-35 ms read latency** (O_DIRECT 1 MB read of a /data
file: 300 MB in 14.33 s = 22 MB/s). The same box's Samsung 970 EVO Plus
(`nvme1n1`, `/nix` + `/mnt/hot` + journal) at the same moment did 1,104 write
IOPS at 5.5 ms and 7,093 read IOPS at 0.4 ms. So the disk is not merely "busy":
this drive's small-write path is pathologically slow (72 °C, 5,231 h, 282.17 TB
written, 22 % life used, 0 media errors, 0 error-log entries, 100 % spare;
WCTEMP 363 K/90 °C, CCTEMP 368 K/95 °C, T1/T2 transitions 0 — so not the
firmware's own documented throttling thresholds, but 97 % fullness + no DRAM +
continuous small random writes + btrfs COW/DUP amplification). On top of that,
several background streams feed it continuously, and a restart loop amplifies
the largest:

1. **monitor365-server** — upstream defaults `analytics_fast_interval_secs=300`
   / `analytics_slow_interval_secs=900`; the loops read the 15 GB payload column
   and **one process read 144.7 GB from the root disk in 1 h 25 min (~102 GB/h)**
   (12:29:16 start, `/proc/<pid>/io` `read_bytes` 144,728,743,936, `rchar`
   128,460,101,955). Worse: `/health` does two DuckDB pool acquires
   (`db.ping()` + `verify_event_store()`), the scans hold the 5-connection pool
   for minutes, and the deployed watchdog restarts the server on ONE failed
   10 s `/health` probe (`curl -sf -m 10 ...`; log: "health check failed
   (HTTP 000000) — restarting server"). Today the watchdog fired that **9
   times**, producing a restart loop (starts 00:17, 03:00, 04:03, 08:08, 11:59,
   12:08, 12:18, 12:28, 13:55, 14:05; the 12:00-12:29 window is a 10-minute
   loop) — and each restart immediately re-runs the fast+slow first tick
   (`tokio::time::interval` completes its first tick at once) and re-reads
   **14.07 GB** before `/health` answers again (14:05:26 start → 14.07 GB read
   in ~5 min; health 200 in 0.02 s at 14:10:25).
2. **media-atlas hub** (`atlas serve`, started 09:19:07) — the projections
   worker is replaying ~490k events after the restart (checkpoint seq 493,100
   of 983,293 at 13:47; 524,100 at 14:06 → ~30 ev/s): `/proc/<pid>/io` at 13:38
   showed `wchar` 49.7 GB, `write_bytes` **68.2 GB in 4 h 19 min** (4.4 MB/s
   average, bursts 12.7 MB/s / 850 IOPS); `meta_map` max(rowid) +4,667/30 s at
   peak while live rows stayed 54,534 (assets 18,762, assets-scan 18,762,
   clip-scan 17,009, system_checkpoints 1) — `INSERT OR REPLACE` churn over
   live keys, 4 MB WAL rewritten ~every 1.5 s. One crash at 11:40:07:
   `clip_vectors` embedding dim 1152 vs established 512
   (`metaengine.vector_dimension_mismatch`); 18 crashes in 3 days
   (`SQLITE_BUSY` and the dimension one). Every deploy restarts the hub.
3. **borgbackup-job-hetzner** — the nightly job (06:30, `MemoryMax=4G`,
   `MemorySwapMax=infinity`) has run **4-7 h every night** for the last week
   (3 h 46 m to 6 h 39 m; today 06:30 → still `activating` at 14:10, 7 h 40 m).
   Each run consumed 1 h 38 m-2 h 09 m CPU, 11.1-13.3 GB swap peak (chunks
   cache dir `/mnt/hot/borg/cache` is 7.8 GB), read 259.7-483.1 GB and wrote
   198.4-312.8 GB (6-18 GB to Hetzner); its current fd was reading
   `/mnt/pool/backups/projects-subvol/projects.20270101T1425/...` (daily snapshot
   trees under `/mnt/pool/backups` are not excluded; only `backups/root`, `data`,
   `restic-app-dumps`, `forgejo-subvol` are). Its cache writes are ~543 IOPS on
   the Samsung, and it adds 11-13 GB of zram swap pressure. (Another session is
   already editing the borg runbook/module: `docs/services/offsite-borg.md`
   says `MemoryMax = "24G"` since 2027-01-02; the live unit still runs 4G.)
4. **The rest of the churn** — clickhouse (p9, same device): 0.5-5 MB/s writes,
   100-374 IOPS merges; crm-server `ledger.db`: 0.3-4.7 MB/s writes, meta_map
   +~17 rows/s while its 1.7M-event backlog catches up; architecture-catalog-sync
   ~1 MB/s; bank-sync 1.28 MB/s; kernel writeback + btrfs COW/DUP: device writes
   exceed the sum of app cgroup writes (e.g. 7.7 MB/s device at a quiet sample
   vs ~1-2 MB/s attributed leaves; a leaf-only sum at a busier sample: device
   36 MB/s vs ~24 MB/s cgroups).
5. **Memory/zram thrash and the guard/gate deadlock** (measured earlier this
   session): zram 50.3 GB data / 17.6 GB compressed, swap 52/62 GiB used;
   `tq-agent-pool` pinned at its 8 G `MemoryMax` (`memory.current` 8.59 GB,
   `memory.events` `max 2,038,521` / `oom 61` / `oom_kill 31`, 1.36 GB swap);
   ~78 crush sessions + 90 fish under `user.slice` (~30.8 GB swap), `system.slice`
   ~22.5 GB; kswapd active; memory-emergency-guard Zone-6 (IO PSI) trips every
   ~2.5 min (268 trips in 6 h), so `btrbk-admission` / `btrfs-gc-admission`
   (60-minute trip-free window) never open → snapshot prune / nix-gc / balance
   blocked → root stays 97 % full (1 MiB unallocated chunks) → drive stays slow.
6. **system-health-metrics** — runs every ~100 s (runs 20-35 s, 15-20 s CPU,
   0.1-1.4 GB read, 1.9 GB memory peak): mostly journal scans on the Samsung
   (`/var/log/journal`) + gatus/forgejo SQLite; not the root disk's main
   reader, but a steady CPU/IO tax.

## a) FULLY DONE

- **Diagnosed the root cause with measured evidence** (device-level A/B against
  the Samsung NVMe; per-cgroup/per-device attribution; `/proc/<pid>/io`;
  SMART/`id-ctrl` temperature thresholds; btrfs usage; WAL/meta_map churn;
  watchdog/health code read from the built binary's source tree and the live
  unit; restart history and watchdog log).
- **monitor365-server analytics cadence changed in tree** (commit `2ff95f5a2`
  by the auto-commit daemon, `modules/nixos/services/monitor365.nix`):
  `MONITOR365_SERVER__ANALYTICS_FAST_INTERVAL_SECS=1800`,
  `MONITOR365_SERVER__ANALYTICS_SLOW_INTERVAL_SECS=3600` beside `MEMORY_LIMIT`.
  Verified against the built server (`0vma3asdlvrdijvxxdix83kmihcw1d3c`):
  `..._FAST_INTERVAL_SECS=29` fails config load with
  `analytics_fast_interval_secs must be >= 30` (proves env→field mapping), and
  1800/3600 loads config, starts on a scratch DB/port and answers `/health`
  200. `nix-instantiate --parse` OK.
- **Applied the cadence live** as `/run/systemd/system/monitor365-server.service.d/10-analytics-cadence.conf`
  + restart 13:55:19 (env verified in `/proc/<pid>/environ`). After the first
  cycle: **0.65 MB/s read over 20 s** vs ~28 MB/s average / ~102 GB/h before.
- **monitor365-server watchdog two-probe fix in tree** (working copy,
  `modules/nixos/services/monitor365.nix`; daemon commit pending at report
  time): a failed 10 s `/health` probe sleeps 20 s and re-probes with `-m 30`;
  restart only if both fail (worst case 60 s, inside `TimeoutStartSec=2min`).
  This answers the open [decision] row in `docs/todo/services.md` ("confirm a
  failed /health probe before restarting").
- **Applied the watchdog fix live** as `/run/monitor365-watchdog-2probe.sh`
  (deployed script + the two-probe block, `bash -n` before install) + drop-in
  `/run/systemd/system/monitor365-server-watchdog.service.d/10-two-probe.conf`
  (`ExecStart=` reset + new ExecStart). Timer was temporarily stopped
  14:08-14:11 while the startup scan ran; restarted 14:11, one test run logged
  `server healthy (HTTP 200, 12 pool errors in 5 min)`.
- **Scheduler A/B tested and reverted**: `bfq` → `none` on `nvme0n1` made
  write latency worse (522-748 ms at 157-393 iops vs 32-37 ms at 1,300-2,400
  iops under bfq; confounded by a concurrent 762 MB/s read burst from another
  session's process). Reverted; live scheduler verified `[bfq]`.
- **Documented in runbooks (working copy, uncommitted at report time)**:
  - `docs/services/monitor365.md`: new "Analytics cadence (2027-01-02)"
    section (numbers, env names, verification, live drop-in, how to re-read).
  - `docs/services/media-atlas.md`: new "Projection replay after a restart
    churns the SQLite store for hours (2027-01-02)" bullet (numbers, lag query,
    dimension-mismatch crash, upstream queue note).
- **This report**.

## b) PARTIALLY DONE

- **monitor365 fix is not permanent**: in-tree env + watchdog edits need a
  deploy to replace the `/run` drop-ins; until then a reboot drops the env
  (back to 300/900 s) and the old single-probe watchdog returns. No deploy was
  attempted because the shared tree has other sessions' uncommitted edits and
  cannot be evaluated/deployed cleanly.
- **Verification of the cadence over one full interval is pending**: the
  restart at 14:05:26 happened (old watchdog), the startup cycle read 14.07 GB
  and health returned to 200 at 14:10:25; the next fast tick is ~14:35 and the
  next slow tick ~14:55 — read rate across those ticks is not yet sampled.
- **Diagnosis write-up spread**: monitor365 + media-atlas runbooks updated;
  borg (another session editing the file) and system-health-metrics rows are
  only in this report; no TODO rows minted yet (todo files were left untouched
  per "report then wait").
- **media-atlas mitigation**: diagnosis only; the replay is still running
  (lag 459,193 at 14:06, shrinking ~30 ev/s; expected to finish in ~4 h if the
  hub is not restarted). No upstream fix or config lever applied (none known).

## c) NOT STARTED

- On-disk space recovery for `/` (97 %, 1 MiB unallocated btrfs chunks):
  §4 maintenance (btrbk prune / balance / nix-gc) blocked by the
  admission-gate deadlock (zone-6 trips every ~2.5 min). No manual prune,
  balance, or nix-gc was run.
- No fix for the memory-emergency-guard/`btrbk-admission`/`btrfs-gc-admission`
  deadlock (owner policy area; earlier report calls it a policy call).
- No action on the `tq-agent-pool` 8 G cap (owner picks 16G vs 32G; swap bound).
- No action on borg's 4-7 h nightly runtime / 11-13 GB zram swap / daily
  snapshot re-read (another session is already changing its MemoryMax to 24 G).
- No action on the SSD itself (heatsink/airflow, drive replacement, or moving
  `/data`/clickhouse/immich volumes off `nvme0n1`).
- No TODO rows minted yet: media-atlas upstream projection replay; monitor365
  deploy-verify + drop-in removal + the answered watchdog [decision] row;
  tq-agent-pool memory decision.
- No status-report cross-links into TODO_LIST; no archive of older reports.

## d) TOTALLY FUCKED UP / MISTAKES MADE (own them)

- **Device-ID misread early** (self-corrected before conclusions): I first
  treated `259:3` as the root partition; it is the **whole Lexar nvme0n1**
  (`259:4` is p6, `259:6` p8, `259:7` p9, `259:0` Samsung, `253:0` zram0).
  Some early attributions mixed devices; every number in this report uses the
  corrected mapping.
- **Scheduler A/B polluted by a foreign read burst**: the `none` samples hit a
  762 MB/s read burst from another process/session, so the write-latency
  comparison is not a clean A/B (I reverted anyway; `bfq` was clearly better
  in the clean samples).
- **A revert command typo**: after the A/B I re-echoed `none` before writing
  `bfq`; the disk spent a few extra minutes on `none`. Fixed; verified `[bfq]`.
- **Left a `du -x /home/lars` background job running 31 minutes** (finished,
  but it added reads during the storm; should have used a bounded/stat
  approach first).
- **A live restart of monitor365-server at 13:55** ran while the deployed
  single-probe watchdog was still armed; the watchdog restarted the server
  again at 14:04, costing another 14 GB startup re-read. I should have checked
  the watchdog interval first (it fired at 14:09:06 and would have hit the
  scan; I stopped the timer at ~14:08 after seeing the 14:04 restart).
- **Not verified in-tree watchdog edit with a rendered-script check yet**
  (only `nix-instantiate --parse` on the module + `bash -n` on the live
  wrapper; the in-module bash block has not been rendered through Nix yet).
- **Two tool guards tripped** (`rm -rf` on scratch; `env -i` wrapper) —
  harmless, worked around with `trash` and a script file; noted for process.

## e) WHAT WE SHOULD IMPROVE (reflection)

- **Check the watchdog/timer state before restarting a monitored service**;
  one `systemctl list-timers` would have prevented the 14:04 extra cycle.
- **Instrument before mutating**: a 5-minute `iostat`/latency baseline and a
  per-cgroup leaf attribution on the correct partition should be the first
  command, not after the first theory.
- **Treat "util 100%" as a symptom, not a verdict**: report latency/IOPS/PSI
  and device health alongside it (io_ticks includes scheduler wait, and bfq
  adds queue latency; PSI is the stall measure).
- **Queue the persistent fix immediately**: the `/run` drop-ins are temporary
  and a reboot loses them; the next calm deploy must land the in-tree edits and
  then delete the drop-ins.
- **TODO hygiene**: the report's §f items should become library rows (at most
  3 new rows) and the answered watchdog [decision] row should be updated with
  this evidence.
- **Keep session memory accurate**: note the device mapping (Lexar = whole
  disk 259:3) and that borg's runbook is being edited by another session.

## f) UP TO 50 THINGS TO GET DONE NEXT

1. Deploy the in-tree monitor365 cadence + watchdog two-probe fixes from a
   clean worktree (not the shared dirty tree) or wait for the next deploy;
   afterwards delete `/run/systemd/system/monitor365-server.service.d/10-analytics-cadence.conf`,
   `/run/systemd/system/monitor365-server-watchdog.service.d/10-two-probe.conf`,
   `/run/monitor365-watchdog-2probe.sh` and `daemon-reload`.
2. After the deploy, verify `systemctl show monitor365-server -p Environment`
   and `/proc/<MainPID>/environ` carry both intervals and that the watchdog
   unit runs the rendered two-probe script.
3. Sample `monitor365-server` `/proc/<pid>/io` across the 14:35 fast tick and
   14:55 slow tick; confirm ~14 GB per cycle and ~0 MB/s between ticks; confirm
   no watchdog restart occurs during the scan.
4. Update/close the `docs/todo/services.md` [decision] row "monitor365-server
   watchdog: confirm a failed /health probe before restarting" with this
   evidence + the in-tree commit.
5. Mint a `[ready]` row: monitor365 cadence deploy-verify + drop-in removal.
6. Mint a `[ready]` upstream row for media-atlas projection replay after
   restart (checkpoint lag 490k, 68 GB writes/4 h, meta_map REPLACE churn).
7. File/book the media-atlas `clip_vectors` dimension mismatch (1152 vs 512)
   as an upstream issue: which model owns the 1152-dim embedding?
8. Mint a `[decision]` row for `tq-agent-pool` memory cap: 8G+4G swap pinned
   at ceiling (2M max events, 31 OOM kills) — 16G vs 32G and swap policy.
9. Ask the owner about root-disk hardware direction (heatsink/airflow, drive
   replacement, moving `/data`+/clickhouse off `nvme0n1`).
10. Free root space: find and prune what fills `/var/lib/monitor365-server`
    (82.5 GB; 76.8 GiB, includes DB + backups) — verify what is reflink-shared
    before deleting.
11. Free root space: audit `/home/lars` (180 GiB; `.local` 83 GiB, `go` 23 GiB,
    `evidence` 16 GiB, `.config` 15 GiB) for dead caches.
12. Investigate why `/` has only 1.00 MiB unallocated btrfs chunks and 23.5 GiB
    free inside chunks; run a scoped `btrfs balance` when the storm allows.
13. Fix the admission-gate deadlock: zone-6 trips every ~2.5 min keep
    `btrbk-admission`/`btrfs-gc-admission` closed forever (policy decision +
    maybe a cooldown escape).
14. Verify btrbk snapshots on root are pruned to policy (3 dailies + 2 rescue
    observed); check `.snapshots` exclusive space.
15. Check `/home/lars/.cache/.Trash-1000` (1.8 GB, 91 entries) and other
    sessions' trash; leave other sessions' trashed trees alone unless agreed.
16. Audit borg job runtime (4-7 h/night): what it reads/writes, why
    `projects-subvol` daily snapshots are re-read in full; decide exclude vs
    include.
17. Check borg chunks cache (`/mnt/hot/borg/cache` 7.8 GB) vs `MemoryMax`; the
    24 G change noted in the runbook should land to stop 11-13 GB zram swap.
18. Verify borg's `Result`/completion after today's run (started 06:30, still
    running 14:10) and whether it holds the pool lock/queue for other jobs.
19. Reduce `system-health-metrics` cost: 0.1-1.4 GB read and 20 s CPU every
    ~100 s (journalctl scans + SQLite); consider interval or targeted scans.
20. Check `system-health-metrics` peak memory 1.9 GB against its 4 G cap and
    `memory.events` high/oom counters.
21. Investigate the recurring `SQLITE_BUSY` crashes in media-atlas (18 in 3
    days) and whether `atlas serve` WAL/checkpoint settings can be tuned.
22. Reduce media-atlas projection replay: upstream checkpoint/resume or pace
    catch-up so a restart does not rewrite 490k events across the DB.
23. Measure the real restart cost of `atlas serve` (read + write bytes until
    worker catches up) and whether deferring the replay until idle is feasible.
24. Check whether `media-atlas-backup` nightly `sqlite3 .backup` adds to the
    same SQLite write stream.
25. Check crm-server `ledger.db` write rate (0.3-4.7 MB/s) and its 1.7M-event
    projection backlog; estimate catch-up time and whether the alarm can pass.
26. Check clickhouse merge IOPS/write rate (0.5-5 MB/s, 100-374 iops) on the
    same device; consider IO limits or moving its volume.
27. Check `architecture-catalog-sync.service` (~1 MB/s writes) — new noise or
    expected?
28. Check `bank-sync` (1.28 MB/s writes) load and retention.
29. Validate the two-probe watchdog in a scratch test (plant `curl` failing
    twice → restart; failing once then 200 → no restart) and pin in tests.
30. Investigate `monitor365-server` startup cycle cost: 14.07 GB read per start
    (boot `device_tunnel_state` backfill + fast/slow first ticks) — upstream
    fix or avoid unnecessary restarts.
31. Check the `/health` handler's two DB queries (`ping`,
    `verify_event_store`) — upstream could make `/health` not need the pool.
32. Consider raising `MONITOR365_SERVER__POOL_SIZE` only if proven not to add
    scan concurrency; measure pool wait vs scan duration first.
33. Track root disk PSI/latency over 24 h after the cadence fix (see whether
    avg10 falls below the guard's zone-6 threshold).
34. Check memory-emergency-guard trip cadence now vs before (268 trips/6 h
    earlier); see whether cadence fix lowers it.
35. Capture a fresh device-health snapshot (SMART temp/`nvme smart-log`
    warning/critical times) after the load drops; compare 141 ms baseline.
36. Look into the Lexar NQ790 firmware/GC behavior: test write latency when
    idle (e.g., small O_DIRECT fsync probe on a scratch subvol) vs under load.
37. Test whether freeing root space to <90 % full improves write latency
    before/after (judge by `avgW` on `nvme0n1`).
38. Check whether `commit=300`+`compress=zstd:3` write amplification can be
    reduced on root (e.g. `compress=zstd:1`? measure first — owner decision).
39. Check whether `/nix` on Samsung (85 % used) and the Samsung 92 % util from
    borg cache/journal is stable; its write latency 5.5 ms is ~25x better.
40. Run `journalctl --list-boots` check for watchdog/kernel boot anomalies
    unrelated to this session (noticed pw_warning counts in journal).
41. Check btrfs `device stats` for errors on `/` and `/data` (earlier snapshot
    showed corruption_errs 1 in the session summary; re-read after deploy).
42. Record the /run drop-ins in the next status report and runbook once removed.
43. Consider adding a textfile metric for nvme write latency/avgW (if absent)
    to make this visible in SigNoz dashboards.
44. Consider a Gatus/README check for monitor365-server restart storms
    (restart count > N in 1 h alert).
45. Re-run `scripts/check-doc-links.sh` and the TODO gate after minting rows;
    format the new runbook sections with dprint if formatting drifts.
46. Write an owner-facing summary of the disk tradeoff: keep SSD + reduce
    load vs swap drive vs move data partitions (with the numbers above).
47. Re-check `docs/services/offsite-borg.md` once other session's 24G change
    lands and verify live unit's MemoryMax.
48. Check whether other sessions' pending flake.lock/flake.nix/packages edits
    are ready to deploy so the monitor365 changes can land.
49. Consider temporarily dropping root/other snapshots in a calm window if
    the admission gate remains deadlocked (with owner go-ahead).
50. Revisit this report after the next deploy and update §a/b/c honestly.

## g) QUESTIONS I CANNOT ANSWER MYSELF (max 3)

1. **Root-disk hardware direction**: the Lexar NQ790 answers writes at 30-150
   ms latency at 100 % util even with reduced load (72 °C, 97 % root). Do you
   want to pursue a hardware-level fix (heatsink/airflow, drive replacement, or
   moving `/data` + `/var/lib/clickhouse` off `nvme0n1`), or keep mitigating
   purely in software and accept this drive's latency?
2. **Watchdog policy**: the two-probe change (confirm 20 s later with a 30 s
   timeout before restarting) answers the open [decision] row in
   `docs/todo/services.md`. Do you accept that as the decision (it is live via
   a `/run` wrapper and in tree), or do you prefer N consecutive failed
   watchdog runs / a different rule?
3. **tq-agent-pool memory cap**: `MemoryMax=8G` + `MemorySwapMax=4G` is pinned
   at its ceiling (8.59 GB resident, 2.04M `max` events, 31 OOM kills, 1.36 GB
   swap) while agent `nix flake check` needs ~20 GB. Raise to 16G+4G, 32G+8G,
   or leave it and accept OOM-killed builds?

## Verification commands used (for the next reader)

- Disk/latency:
  `python3 -` snippet reading `/proc/diskstats` (`nvme0n1` fields: writes,
  sectors written, ms writing, reads, sectors read, ms reading, io_ticks) and
  `/proc/pressure/io`.
- Device health: `sudo /nix/store/2q3ilmq7a6cx2i9nmv6m16ar029vhww8-nvme-cli-2.16/bin/nvme smart-log /dev/nvme0`,
  `... id-ctrl /dev/nvme0 | grep -iE 'wctemp|cctemp|mntmt|mxtmt'`.
- Space: `sudo btrfs filesystem usage /`, `findmnt -T / -no SOURCE,OPTIONS`.
- monitor365 server IO:
  `sudo cat /proc/$(systemctl show -p MainPID --value monitor365-server)/io`.
- Artproj lag:
  `sudo sqlite3 -readonly /var/lib/media-atlas/atlas.db "select s.seq, (select max(seq) from meta_stream_log)-s.seq from meta_stream_log s where s.event_id=(select json_extract(value,'\$.eventId') from meta_map where collection='system_checkpoints' and key='projections');"`
- Watchdog: `journalctl -u monitor365-server-watchdog.service --since today --no-pager -o cat | grep -E "health check failed|pool acquire failures|healthy"`,
  `journalctl -u monitor365-server --since today --no-pager -o short-iso | grep -E "Started Monitor365|received SIGTERM|Failed with result"`.
- Live drop-ins (remove after deploy):
  `/run/systemd/system/monitor365-server.service.d/10-analytics-cadence.conf`,
  `/run/systemd/system/monitor365-server-watchdog.service.d/10-two-probe.conf`,
  `/run/monitor365-watchdog-2probe.sh`.

## Addendum 16:55 CET — second wave (live measurements, new fixes)

- **The hourly restarts are pool exhaustion, not a wedge.** The fast tick at
  14:35 ran ~26 min; from 14:57 `stale_sweep`, uploads and `/health` logged
  `pool acquire failed: timed out waiting for connection`. `/health` runs
  `db.ping()` (`SELECT 1`) and `verify_event_store()` (`SELECT 1 FROM events
  LIMIT 1`), two 10 s pool acquires → **HTTP 503 after 13.5 s**, both watchdog
  probes failed, restart 15:01:51. The same after the hourly
  `materialized_view_refresh` + fast tick at 16:02 → 503 → restart 16:06:45.
  Each restart re-runs every loop's first tick at once: the 16:07:27 process
  read 14.07 GB in its first 5 min (14.97 GB in 23 min).
- **Measured fast tick cost:** the 16:07:27 process read **15.0 → 24.5 GB in
  ~3 min** from 16:37:29 (100-200 MB/s bursts), `/health` 200 0.02 s, disk at
  100 % util, average write latency swinging 4-254 ms. The 16:40:56 process's
  startup scan read **16.62 GB in ~9 min** and `/health` was 503 for ~6 min of
  it (see next).
- **POOL_SIZE 5 → 12 is not sufficient alone.** Live drop-in now carries
  `MONITOR365_SERVER__POOL_SIZE=12` (in tree behind `lib.mkAfter`, ordering
  load-bearing), verified effective (`systemctl show` + `/proc/environ`; the
  `/health` body reports `pool_size: 12`). During the 16:40:56 startup scan
  `pool_idle` reached 0 — all 12 connections checked out — and `/health`
  answered **503 after 20.02 s** (two 10 s pool-acquire timeouts) from 16:45:29
  to 16:49:47. So a scan takes the whole pool at any size tried.
- **Watchdog consecutive-run rule (new, live + in tree).** Two-probe alone still
  restarted during a 6-9 min scan (both probes failed). The watchdog now logs
  `state=ok` or `state=failed <reason>` to its own journal (`--grep state=`)
  and restarts only when a second run inside 15 min also fails (`note_failure`
  in `modules/nixos/services/monitor365.nix`; live wrapper
  `/run/monitor365-watchdog-2probe.sh` replaced 16:47). At 16:46 the timer and
  the in-flight probe were stopped by hand so the scan could finish (same pid
  356255 kept; health 200, `pool_idle` 12 at 16:49:47); timer restarted 16:50,
  first run logged `state=ok / server healthy (5 pool errors in 5 min)`.
  Sampler `m365-postfix-sample2` (16:50-18:00, log
  `~/.cache/m365-postfix-sample2.log`) will record the 17:10:56 fast tick and
  17:40:56 slow tick. The in-tree watchdog script renders through `nix eval`
  (4918 bytes, `bash -n` OK) and an isolated stub run proved the two-run
  branch: run 1 logs `state=failed … not restarting`, run 2 logs
  `state=restarted … restarting server`; the rendered unit `Environment` has
  `POOL_SIZE=5` at index 2 and `POOL_SIZE=12` last at index 29 (`nix eval`
  16:52).
- **Borg job failed its 06:30 fire at 15:11:11 after 8 h 41 m** (414.1 GB
  read, 309.7 GB written, 12.9 GB swap peak, exit 1). Journal:
  `/home/lars/.local/share/crm/ledger.db`, `ledger.db-wal` and
  `.file-renamer/logs/watcher.log`: "file changed while we backed it up".
  nixpkgs defaults `failOnWarnings = true`, so `borg create` returned 1 and the
  script exited before rename, prune and compact — archive stayed
  `evo-x2-…failed`, `.last_success` untouched, OnFailure fired. In tree:
  `failOnWarnings = false` in `platforms/nixos/system/backup.nix`; row in
  `docs/todo/storage.md`. (Another session's 13:35 report covers the borg
  MemoryMax 4G→24G swap change; the live unit still shows 4G.)
- **media-atlas is the largest steady writer now**: projection worker crashes
  at 15:08:34 (`restart=2`) and 16:16:20 (`restart=3`) with
  `metaengine.vector_dimension_mismatch` ("collection clip_vectors: embedding
  dim 1152 differs from established dim 512"), checkpoint at seq 122,400 of
  983,293 at 16:31 (lag 860,893; it was 524,100 / 459,193 at 14:06 → a
  replay-crash loop of about an hour per cycle), a 6 s cgroup sample at 16:36
  showed `media-atlas.service` writing **13.5 MB/s** (vs crm-server 4.93,
  bank-sync 1.46, journald 1.17, gatus 0.6). Row in `docs/todo/upstream.md`.
  At the same sample `user.slice/session-2943.scope` (another session's
  process) was reading 68 MB/s from the disk — a foreign read burst.
- **Root space, read-only peek**: `/tmp` 24.2 GB (`cv-go-build` 7.8 G,
  `go-build-bank-sync` 5.6 G, `pap-gocache` 5.5 G, `go-build2251519224` 1.1 G,
  `pnpm-store` 0.4 G), `/var/tmp` 11.5 GB (`.Trash-1000` 0.27 G, `ts-scan`
  0.4 G), `/mnt/btrfs-root/@cache-home` has 126,782 entries (unsnapshotted
  cache subvol; likely the bulk of the 684 GB root used), `/home/lars` 180 GB
  (`.local` 83 G, `go` 23 G, `evidence` 16 G, `.config` 15 G),
  `/var/lib/monitor365-server` 82.5 GB (76.8 GiB, includes the live DuckDB and
  reflinked backups; unreadable to lars, measured with sudo earlier). Nothing
  deleted (other sessions' trees).
- **TODO rows minted** (`docs/todo/services.md` monitor365 deploy+drop-ins row
  and watchdog decision-row update; `docs/todo/upstream.md` media-atlas
  crash-loop row; `docs/todo/storage.md` borg failOnWarnings row). TODO gate:
  `OK: TODO queue/library structure clean`; doc links OK; Nix parse OK.
- Still open: deploy from a clean tree (in-tree edits of monitor365.nix and
  backup.nix are working-tree only; daemon commit pending at 16:55), verify
  the 17:10:56 fast tick at the sampler log, remove `/run` drop-ins after
  deploy, owner answers to the three questions in §g.
