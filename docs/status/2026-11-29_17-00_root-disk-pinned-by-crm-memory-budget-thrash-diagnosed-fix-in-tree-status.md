# Status 2026-11-29 17:00: the root disk was pinned by crm-server's memory budget, not by a disk fault; the fix is in tree and waits for a deploy

Answers the owner's question of about 15:00 ("What is wrong with I/O that we have 100% root disk
usage sustained? I stopped CRM, since it used like 150GB of disk read in 36 minutes.") and carries
the follow-up order to break it into steps, execute and verify them.

**One-paragraph answer.** Nothing is wrong with the disk. `crm-server` ran under a 1 GiB memory
cap with a 1.54 GB SQLite journal whose page cache is charged to the unit. It could never keep the
journal cached: from 14:18 (boot) to 14:53 (stopped) the kernel throttled it against its
`memory.high` line, pushed its Go heap out to zram and faulted it back about 17,000 times a
second, and every scan re-read the journal from the QLC root disk in 4 KB pieces. That is the
100% busy root disk (a few MB/s of small random reads) and it is where "150 GB read, 137 GB
written" comes from: 36.5M reads and 36.1M writes of 4 KB, almost all of them zram swap traffic.
The by-phone failures in the same journal are the same fault seen from the API. The fix
(`MemoryMax = "10G"` plus a memory-budget alarm) is in tree, proven by a sandbox A/B and by a
toplevel eval, and is not live: the live unit still has the 1 GiB cap, so `crm-server` must stay
stopped until the next deploy.

## Scope line

**Verified in this session (commands run, artifacts read):**

- Boot `854ac6dc…` pinned at start (uptime 2914 s at 15:06:22, same boot at 16:56). HEAD moved
  from `d9790008a` to `5ba68a050` during the session; this session's edits rode the daemon
  commits `30679640e`, `a06ef772f`, `7372e69c8` and later ones (all "heuristic").
- `crm-server.service`: unit file, `ActiveState=inactive` since `InactiveEnterTimestamp`
  1795960408 (14:53:28), `IOReadBytes` 161,527,844,864, `IOWriteBytes` 147,733,061,632,
  `IOReadOperations` 36,480,997, `IOWriteOperations` 36,065,435, `MemoryMax` 1073741824,
  `MemoryHigh` 858993459, `ExecMainStartTimestamp` 14:18:04. Its journal since 14:00 captured
  once to `~/.cache/io-diag/crm-journal.txt` (5,402 lines) and tabulated.
- The unit's exit line (14:53:28): "Consumed 26min 46.370s CPU time over 35min 23.734s wall
  clock time, 821.5M memory peak, 583.5M memory swap peak, 150.4G read from disk, 137.5G
  written to disk".
- System-wide since boot at 15:19 (`/proc/vmstat`, root `io.stat`): `pswpin` 36,869,166,
  `pswpout` 39,596,293; `zram0` (253:0) rbytes 151.0 GB / wbytes 162.2 GB, 36.87M / 39.57M IOs;
  the Lexar `nvme0n1` (259:3) rbytes 80.9 GB in 2.33M IOs, wbytes 14.6 GB; the Samsung
  `nvme1n1` (259:0) rbytes 574 GB.
- Per-device and per-cgroup sampler (10 s window, 15:12): `nvme0n1` 4.2% busy, `nvme1n1`
  86.6% busy at 336 MB/s with 0.2 ms latency (another session's `crush`, pid 1274926,
  session-34, 117 GB `rchar` cumulative).
- Memory guard journal this boot: trips #13933 to #13940 (14:19:53 to 14:38:55), "max disk
  busy 100.0%" in its 14:20:48, 14:30:49 and 14:40:51 heartbeats, IO-TOP samples naming
  `crm-server.service` at 1 to 22 MB/s, IO-RESUME at 15:04:54.
- `crm-alarm-byphone` outcomes per hour for three days from the journal.
- Ledger read-only: `PRAGMA page_size` 4096, `page_count` 376200, `freelist_count` 0,
  `journal_mode` wal; file 1,540,915,200 bytes.
- Sandbox A/B with the deployed binary
  (`/nix/store/abip8hcfldwlc6bwhkf8d6mnbw4vi12g-kith-crm-e961dcb…-bin/crm-server`) on reflink
  copies of the ledger, transient user units with a `RuntimeMaxSec` bound, four runs; artifacts
  under `~/.cache/io-diag/repro/`.
- Config proofs in a detached worktree (`~/.cache/io-diag/wt`): targeted eval of the two
  units; toplevel eval red at pure HEAD `7372e69c8` and green with this session's three files
  (`/nix/store/zxq1qm17kvdsylyl6jrm69x40a2kl5i8-nixos-system-evo-x2-27.05.20261127.78cc855.drv`,
  16:43:35); `nix fmt -- --fail-on-change` clean; `checks.x86_64-linux.statix` and
  `.deadnix` rc 0.
- Final proof at the committed HEAD `f96fc7429` (17:05 to 17:06, fresh worktree): toplevel
  eval rc 0 (`/nix/store/ncakcg7gwn5kl7i6c9qi8a3cqpdwx953-nixos-system-evo-x2-27.05.20261127.78cc855.drv`),
  `crm-server` `MemoryMax` 10G and `MemoryHigh` 8,589,934,592, the alarm's `ExecStart` with
  its state file, `hardware.sane.extraBackends` = brscan5 at its unchanged store path.
- `bash scripts/check-todo-system.sh` after the row edits: rc 0, "TODO queue/library structure
  clean"; this report is not in its unharvested list.
- The alarm script's seven branches run against fixture cgroups (PASS, SKIP, two throttling and
  swap alarms, budget alarm, storage-rate alarm, short window, counter reset, missing ledger).
- Deploy logs: `2026-11-29_13-02-08.log` and `2026-11-29_15-22-50.log`, both rc 12 "memory
  emergency guard tripped inside the last 60 min".

**Not verified here:**

- Which share of the Lexar's 80.9 GB since boot was `crm-server`'s: the unit's cgroup is gone.
  The share follows from arithmetic only (161.5 GB unit reads against 151.0 GB of zram reads
  system-wide), so it is "up to about 14 GB", not a measured number.
- Whether the 14:16:34 reset was caused by the storm. Boot -2 ends mid-activity with no
  shutdown ceremony, boot -1 lasted 23 s; `scripts/crash-triage.sh --boots 6` classifies both
  ABRUPT and names boot -1 an unevidenced crashed boot. Not investigated further here.
- The interim `systemctl set-property --runtime` path for starting `crm-server` without a
  deploy: needs root, not run.
- Why the server burns 3+ CPU-minutes and grows its heap past 1.5 GiB right after its listener
  opens: measured twice, not explained (queued to the crm repo).

## §0 The three self-review questions

**What did you forget?**

1. To ask what the 150 GB were before believing they were disk bytes. The owner's framing and
   systemd's "read from disk" wording carried me for the first 20 minutes; the per-device
   `io.stat` of the root cgroup (zram 151 GB read since boot) corrected it.
2. That a stopped unit's cgroup is gone. I planned per-device attribution of `crm-server`'s IO
   and could only reconstruct it from system-wide counters.
3. That another session was already on this incident (`~/.cache/crm-diag/`, session-146, same
   hypothesis in its harness docstring). I found it only when my sandbox server failed to bind
   `127.0.0.1:18091`. No duplicated repo edits resulted, by luck.
4. To check whether the toplevel still evaluated at HEAD before relying on it as my proof. It
   did not (the sane assertion), and I found out only when my first proof failed.
5. To keep the harness honest: one run I reported to myself as client-free had a client,
   because of a quoting bug in an environment test. Caught because `requests.txt` was not
   empty.

**What could you have done better?**

1. The `dbstat` scan of the live ledger (timed out at 120 s, reading the cold journal from the
   root disk) was an unnecessary IO burst on a box that had just been through a disk storm. The
   table sizes were not needed for the diagnosis.
2. The sampler, the repro harness and their summaries each had a bug (an IFS collapse on the
   root cgroup, an `awk` precedence error, a port collision, mis-columned prints). None changed
   a conclusion; together they cost about 20 minutes.
3. I wrote the budget comment twice (6G, then 10G). Sizing from the growth rate first would
   have produced one version.

**What could you still improve?**

1. The A/B harness lives in `~/.cache/io-diag/` and will be lost. It is the reusable proof for
   any "unit X reads hundreds of GB" report and deserves a place under `scripts/` with a name.
2. The memory guard's IO-TOP line sums bytes across devices, so a zram-thrashing unit ranks as
   a disk mover (it listed `crm-server.service` at 3 to 22 MB/s). A per-device split there would
   have pointed at the budget an hour earlier.
3. The by-phone alarm's FIX text ("check crm-server version carries the phoneindex wave") was
   misleading today: the deployed version carries it.

## a) FULLY DONE

- **Mechanism, with numbers.** `harden { MemoryMax = "1G" }` gives `MemoryHigh` 819 MiB. The
  unit's memory peak was 821.5M: it reached the throttle line, and the swap volumes show it
  stayed there. With a 1.44 GiB journal charged to the same cgroup, every scan was a cold
  scan.
- **The timeline of the 35-minute run.** 14:18:04 start, 14:20:04 "composing engine", 14:33:09
  "engine composed" (784,911 ms). 14:33:16 to 14:33:26 five by-phone 500s, 14:33:41 "phone
  index ready". 14:33 to 14:43 by-phone at 121 per minute, all 200, average rising from 5 ms to
  140 ms. 14:43:41 the ten-minute TTL asks for a rebuild; from 14:44 every poll is a 500 after
  3 s (41 per minute, two pollers) until the stop at 14:53:22.
- **Why the rebuild never finishes.** `internal/machineapi/phoneindex.go` (deployed rev
  `e961dcb`, unchanged at the lock rev `b8c759d`): `contacts()` takes the index mutex and runs
  `FindContacts(ctx)` under the first caller's request context. A caller that times out
  cancels the scan, no snapshot is stored, and the next poll starts a new scan. The error line
  in the journal is that code path: `typed reader scan contact-views: context canceled`.
- **Why it recurs on boots.** Before the reset by-phone was served without failures: 0.7 ms
  average from 14:01 to 14:05 and, after the 14:12 restart that followed the 13:28 deploy,
  121 per minute all 200 (48 to 75 ms average) until the reset. After the 14:17 boot the unit
  thrashed. The
  earlier reports of the same shape (62.96 GB in 17 min on the freeze-#52/#53 boot, 207.4 GB
  in 50 min on the 2026-11-19 recovery boot) are this class.
- **A/B on cold reflink copies, deployed binary, sandbox user unit.** 6G cap: engine composed
  in 49.6 s (run b2), 34.0 s (c1) and 74.2 s (c3); `memory.events high` 0; `pswpin` and
  `pswpout` 0; peak 2.8G to 3.2G; by-phone 150 of 150 at 200, p50 9 ms, p99 107 ms, max
  220 ms (75 s at 2 Hz); the journal was read once (1,426 MB). The first run (b) collided
  with the parallel session's instance on port 18091 and died at bind after 95 s; it still
  shows the same boot picture (1.4G peak, 3.3 s CPU).
- **A finding of its own.** After "ledger crm listening" the server burns CPU and grows its
  heap with zero requests: run c3 (no client) consumed 3 min 22 s of CPU in the 22 s before it
  was stopped, anon 128 MB to 1,456 MB and still rising. With the by-phone poll the heap
  reached 1.9 GiB and the run 11 to 19 CPU-minutes; the 30 s graceful close timed out in the
  two runs that reached it. In production this phase is throttled to `CPUQuota=200%`.
- **Fix 1, `modules/nixos/services/crm.nix`:** `MemoryMax = "10G"` through `harden` (evaluated:
  `MemoryHigh` 8,589,934,592 = 8 GiB). 10G is the verified 6G plus growth headroom; the
  ledger grows about 9 MB/day.
- **Fix 2, same file:** `crm-alarm-memory-budget.service` and `.timer` (every 10 min, the
  by-phone alarm's schedule). It reads the unit's cgroup and alarms on: ledger × 2.5 above
  `memory.high`; 100 or more `memory.high` events since start; 10,000 or more swap pages
  since start; 20 MB/s or more of storage traffic over the window (state file under
  `~/.local/state/crm/`). Healthy run: 0, 0, 0 and one cold read. Storm run: 36.5M + 36.1M
  pages and about 140 MB/s. Exit 0 PASS (or SKIP while the unit is stopped), 2 ALARM,
  1 failure, the family's contract.
- **Fix 3, found on the way and needed for any deploy:** the evo-x2 toplevel did not evaluate
  at HEAD. Since the 15:00 lock wave (`642188bca`, nixpkgs `78cc855`) every extra SANE backend
  must carry `passthru.saneBackendNames`. `platforms/nixos/system/networking.nix` listed
  `sane-backends` itself as an extra (line removed: `hardware.sane.enable` already installs
  it), and nixpkgs' own `brscan5` package lacks the passthru (one attribute added in
  `overlays/shared.nix`, same store path). Proven: red at pure HEAD `7372e69c8`, green with
  the three files.
- **Docs:** `docs/services/crm.md` "Traps" (first bullet), `docs/agents/stability.md` new
  section "Unit-budget thrash", `CHANGELOG.md` two entries.

## b) PARTIALLY DONE

- **The fix is not live.** `crm-server` carries the 1 GiB cap until a deploy. Two deploy
  attempts today were refused rc 12 by the trip-recency gate (13:02, 15:22); the last guard
  trip of the boot was 14:38:55.
- **The 2026-11-24 attribution row** ("crm-server ~12MB/s writes + PSI ≥45% for ~14h"): the
  2026-11-29 numbers fit the same mechanism (137.5G "written" against 14.6 GB of real writes
  on the whole disk), but the 11-24 window was not re-measured. The row stays open with the
  note.

## c) NOT STARTED

- The app-side hardening in the crm repo (rebuild detached from the caller's context, stale
  snapshot served during a refresh, the post-start catch-up bounded) and a retry backoff in
  the webphone poller: queued with the measurements, not implemented here (two sessions were
  active in that repo during this one; the daemon there pushes).
- Hosting the ledger on the Samsung hot tier: a cold boot still reads 1.4 GB from the QLC root
  disk in random 4 KB pieces (34 to 74 s at 100% busy of that disk, even with the right
  budget). Queued as a decision.

## d) TOTALLY FUCKED UP

Nothing in the product. The session's own waste is in §0: the `dbstat` scan and about 20
minutes of harness bugs.

## e) WHAT WE SHOULD IMPROVE

- Split the guard's IO-TOP sample per device, or at least label zram bytes, so a budget-thrash
  unit does not read as a disk mover.
- Give "unit reads hundreds of GB" its own first probe in the Build-Storm Runbook (done in
  `docs/agents/stability.md`): read the unit's `memory.events` before any disk theory.
- The `memory-watermark-audit` (MemoryHigh ≥ 50% of MemoryMax) cannot see a budget that is
  below the unit's working set. A pre-deploy leg "for each unit with a declared database file,
  file size × 2.5 below `memory.high`" would have caught this on 2026-09-18 already; the CRM
  alarm is the single-unit form of it.

## f) NEXT (ordered by impact)

1. **Owner: deploy, then start `crm-server`, then verify** (library row `[blocked:deploy]`,
   `docs/todo/stability.md` last row): after the start read `memory.events` (`high 0`),
   `memory.stat` (`pswpin 0`), the unit's next `Consumed` line (GBs, not hundreds) and the
   first `crm-alarm-memory-budget` PASS. Without a deploy the interim is
   `sudo systemctl set-property --runtime crm-server.service MemoryMax=10G MemoryHigh=8G`
   before the start.
2. **crm repo: harden the phone-index rebuild and bound the post-start catch-up** (queue row +
   `docs/todo/upstream.md` last row).
3. **Decision: move the ledger to the hot tier** (`docs/todo/storage.md` last row).

## g) QUESTIONS I CANNOT ANSWER MYSELF

1. When should the deploy fire? The gate wants 60 minutes without a guard trip; other
   sessions' in-flight work rides the same switch.
2. Should `crm-server.service` stay in the guard's IO-PAUSE pattern list? Today its "IO" was
   mostly zram traffic; pausing it during a storm stops the API, not a disk writer.
3. Does the 2026-09-18 standing decision ("the live journal stays in place, no /var/lib
   migration") cover a bind mount of the same home path onto the Samsung hot tier?

## h) HARVEST RECORD

**HARVESTED** (each on both surfaces):

- CLOSED: "crm-server by-phone read-volume storm: root-cause … and make the by-phone alarm
  volume-aware" (`TODO_LIST.md` queue row, `docs/todo/stability.md` row "crm-server
  by-phone read-volume storm"): root-caused, the per-poll premise refuted, alarm delivered as
  `crm-alarm-memory-budget` (in tree). Covers the root-cause ask.
- CLOSED: "Harden the crm by-phone read-storm premise: 30 s direct io-delta measurement …"
  (`TODO_LIST.md` queue row, `docs/todo/stability.md` row "Harden the crm by-phone
  read-storm premise"): per-poll cost measured (0 bytes over 150 polls on a warm index).
- NEW queue row + library row: "crm: harden the phone-index rebuild and the post-start
  catch-up against a slow journal" (`TODO_LIST.md` upstream section; `docs/todo/upstream.md`
  last row). Covers f2.
- NEW library row `[blocked:deploy]`: "Deploy the crm-server memory-budget fix and start the
  unit with live verification" (`docs/todo/stability.md` last row). Covers f1.
- NEW library row `[decision]`: "Host the crm ledger on the Samsung hot tier"
  (`docs/todo/storage.md` last row). Covers f3.
- EXISTING rows extended: "§17 memory-watermark tuning sweep"
  (`docs/todo/stability.md`, crm clause now in tree); "Attribute the Samsung/nvme0n1
  saturation class" (`TODO_LIST.md` queue row and `docs/todo/stability.md` library row).

**NOT HARVESTED:** f1's interim `set-property` command is part of the blocked row; the three
questions in §g are not rows.

**Intake balance:** 2 queue rows closed, 1 minted.

**Lesson written:** `docs/agents/stability.md` "Unit-budget thrash";
`docs/services/crm.md` "Traps".

## Evidence files

- `~/.cache/io-diag/crm-journal.txt`: `crm-server` journal 14:00 to 15:07 (capture).
- `~/.cache/io-diag/iosample.sh`, `samples/20261129-151239/`: the 10 s per-device and
  per-cgroup sample after the stop.
- `~/.cache/io-diag/repro.sh`, `repro/{b,b2,c1}/obs.txt|journal.txt|requests.txt`: the four
  sandbox runs.
- `~/.cache/io-diag/alarm-src.py`: the alarm script as embedded in `crm.nix`.
- `~/.cache/io-diag/eval-wt.log`: the first toplevel eval with the raw `saneBackendNames`
  error; `~/.cache/io-diag/eval-final.log`: the green toplevel eval at HEAD `f96fc7429` and
  the evaluated unit settings. The worktree's own `top-base.err` / `top-fix.out` /
  `targeted.out` went with the worktree when it was removed; their content is the numbers in
  the Scope line.
- `~/.cache/crm-diag/`: the parallel session's workspace (read, not written).
