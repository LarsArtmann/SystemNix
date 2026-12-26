# Root at 97 percent: the scratch under `~/.cache` grew from 20 to 335 GiB in two months, dead copies hold about 150 GiB more, the nightly nix-gc aborts on a guard that measures the root instead of the store, and the gatus early warning cannot fire this boot; nothing was deleted and no configuration was changed (2026-12-25 17:05)

Written on the owner's prompt "Research and explain our current disk space issues" and the standing instruction (read, understand, break down, execute and verify one step at a time), at 2026-12-25 17:05 on `916674613`, by the interactive session that probed the host read-only on 2026-12-24 and 25. Its state: every figure below was read from the live host (sudo was used for reads only); no file was deleted, no unit was restarted, no configuration was changed; the two defects of section e are harvested as queue rows. Evidence files are under `~/.cache/disk-space/` (unsnapshotted, in no backup).

## a. State (2026-12-25 15:51 CET, boot of 2026-12-21 01:58, generation 1087)

| Filesystem | Size | Used | Free | Use | At chunk level |
| --- | --- | --- | --- | --- | --- |
| `/` (Lexar 2 TB, btrfs: `@`, `@cache-home`, `@home-hermes`) | 723G | 674G | 25G | 97% | 1 MiB of the device is not in a chunk; data chunks 664.10 GiB allocated and 639.05 used; metadata 29.17 allocated and 17.82 used (61 percent) |
| `/data` (same Lexar, btrfs) | 1.1T | 947G | 71G | 94% | 22.44 GiB not in a chunk |
| Samsung 970 EVO Plus (`/nix`, `~/projects`, `~/tmp`, `/mnt/hot`) | 928G | 564G | 296G | 66% | 3.00 GiB not in a chunk; data chunks 806.48 GiB allocated and 491.23 used |
| `/mnt/buildcache` (SanDisk 240G, ext4) | 220G | 164G | 45G | 79% | 156 to 200 GiB between 2026-12-23 and 25 |
| `/mnt/pool` (two 16 TB, RAID1) | 15T | 4.7T | 9.9T | 33% | 19.73 TiB not in a chunk; its metadata chunks read 99 percent used, which is harmless with that much room |

The root is the one in trouble. `btrfs_health_critical` reads 1 (the unallocated share is under 5 percent): no new chunk can be made on that device, and what is left is the free space inside existing chunks (25 GiB of data, 11 GiB of metadata). `/data` is one model download away from full. The Samsung and the pool have room; their problem is shape, not size (section d).

## b. What occupies the root (logical sizes by `du` on 2026-12-24; on-disk sizes by `compsize` where a row says so)

| Tree | Logical | On disk | Note |
| --- | --- | --- | --- |
| `~/.cache` (`@cache-home`, no snapshots: a delete frees at once) | 335 GiB | 139 GiB (43 percent: 80 GiB incompressible, 238 GiB at a quarter) | 20G on 2026-10-28, 119G on 2026-11-03, 190G on 2026-11-22 |
| `@/home/lars` (in `@`, snapshotted) | 312 GiB | 214 GiB (68 percent) | `projects` shadow 132G, `.local` 77G, `tmp` shadow 25G, `go` 23G, `.config` 16G |
| `@/var/lib` (in `@`, snapshotted) | 186 GiB | 159 GiB (85 percent) | `monitor365-server` 92 GiB on disk, the `clickhouse` shadow 27G, `private` 17G, `inboxclean` 15G, `media-atlas` 11G |
| `/root` (in `@`) | 43 GiB | about 43 GiB (its trash is one uncompressed DuckDB file of 38.85 GiB) | `.debug` 2.8G |
| `@home-hermes` (3 snapshots of its own) | 104 GiB | 57 GiB (54 percent) | Hugging Face cache 31G, `go` 21G, venvs 19G, `go-build` 12G |
| daily snapshots | - | 2.30 and 3.52 GiB exclusive for those of 2026-12-23 and 24 | the one of 2026-12-21 (4.85 GiB) has rotated since; the two rescue copies were not measured |

Those four trees are 569 of the 675 GiB on the device. The rest is metadata (about 18 GiB), the snapshots, `/var/cache` (8G), the `journal` shadow (6.5G) and about 20 GiB this ledger does not name.

The logical sum (about 1,020 GiB) against 675 GiB on disk is compression and shared extents, and it is not even, so du figures must be read with the tree in mind: Go build caches compress to about a quarter (`go-build.backup` 49G logical is 13G on disk, `cv-go` 22G is 7.4G, the whole of `~/.cache` 319 GiB is 139 GiB), while databases do not (`/var/lib/monitor365-server` 101G logical is 92G on disk; `/var/lib/media-atlas` 11G is 11G; `/var/lib/inboxclean` 15G is 10G).

Inside `~/.cache` (3,910 top-level entries on 2026-12-25; a day earlier 1,931 of the 3,870 were born in December and 1,471 in November). The largest: `go-build.backup` 51G and `go-mod.backup` 8.7G (copies of the Go caches born on 2026-12-01, while the live `GOCACHE` and `GOMODCACHE` are on `/mnt/buildcache`; no status report names them), `cv-go` 23G (2026-11-30), `m365fix` 22G (2026-10-29, the `legacy.duckdb` of a `[decision]` row), its own trash `.Trash-1000` 20G (830 entries, 2026-12-20 to 25), `uv` 11G, then session scratch such as `systemnix-forensics`, `gc-tc-fresh`, `vast-ai-benchmark`, `go-apps-merge`, `go-appkit`, `tq-discordsync-backup`. By the entry's own modification time, 27.5 GiB were untouched for 60 days or more, 29.5 GiB for 45 to 59 days and 8.0 GiB for 30 to 44 days: about 65 GiB of scratch nobody has touched for a month, 203 GiB for two weeks.

Dead or stale copies on the snapshotted `@` (a delete frees them only after the snapshots that pin them have gone, three days at most):

| Copy | Size | Fact |
| --- | --- | --- |
| `/root/.local/share/Trash/files/retention-diag.duckdb` | 38.85 GiB | in the trash since 2026-11-11 |
| `/var/lib/monitor365-server/monitor365.duckdb.pre-shrink` | 38.85 GiB | written 2026-11-11, never read since |
| `~/projects` (the root copy under the Samsung subvolume) | 132G | no file newer than 2026-11-01 |
| `~/tmp` (same) | 25G | 251,010 entries written 2026-11-02 to 07, none after |
| `/var/lib/clickhouse` (under the XFS mount) | 27G | no file newer than 2026-11-01 |
| `/var/log/journal` (under the hot-tier mount), `/var/lib/discordsync`, `/var/lib/dnsblockd`, `/mnt/buildcache` | 6.5G, 5.4G, 4.5G, 2.8G | shadows of the same move |
| `~/.local/share/Trash/files/pdg-cache` | 17G | the purge of 2026-11-28 stopped at the reset; the body is still there |

Live consumers worth knowing: the monitor365 family is about 150 GiB logical on this disk although the runbooks call the service disabled. `monitor365-server` is running (process and watchdog timer read on 2026-12-25 15:11): its state is 101 GiB logical, 92 GiB on disk (`pre-shrink` 38.85, the live database 15.46, two nightly backups that are reflink copies and share its extents: 4.75 MiB and 0 exclusive, an `archives` directory of about 15G); its graphical helper keeps 24.4 GiB of screenshots in `~/.local/state/monitor365-helper` (20,187 files from 2026-11-29 to 12-24, about 1.2 GiB a day); `~/.cache/m365fix` is another 21G logical, 10G on disk. `~/.local/share/cv-verify` holds 12G of verification runs from October and November.

## c. Growth, and what wrote it

The storage collector keeps about 1.6 days locally (six files of 10 MB), so the fine trend covers 2026-12-23 06:24 to 2026-12-25 10:06 CET:

| Window | Root | `/data` | Samsung | Build cache |
| --- | --- | --- | --- | --- |
| 2026-12-23 06:24 to 2026-12-24 05:48 CET | 643.2 to 672.4 GiB (+29.2) | +71.9 in 117 minutes | 634 to 654 GiB | 164 to 200 GiB |
| 2026-12-24 05:48 to 2026-12-25 10:06 CET | 672.4 to 672.9 GiB (peak 676.8 at 19:27) | flat | 654 to 494 GiB between 01:15 and 01:39, back to 557 | 122 to 179 GiB, 164G at 15:51 |

- `/data`: the jump of 71.9 GiB is the two Qwen4 brain candidates of the 17:28 report (77.3 GB; the directories' times are 07:48 and 08:12 on 2026-12-23). `/data` holds 1002G logical: `/data/ai` 544G (models 403G, cache 110G), `/data/models` 296G (`llm` 164G, `self-3d-avatar` 48G, `vision-embed` 26G), Steam 130G, `gcs-staging` 24G, a trash of 11G. It was 28G under `/data/models` on 2026-11-03: the partition's growth is model downloads.
- Root, 2026-12-23 to 25, by comparing three snapshots with the live tree: `/var/lib/media-atlas` 1.96 to 10.75 GiB (an `atlas.db-wal` of 8.76 GiB that no checkpoint has cleared), `~/esp` and `~/.espressif` 0 to 6.15 GiB (an ESP-IDF install on 2026-12-23 at 19:00), `~/.local/state` +3.1 GiB (the screenshots above), the monitor365 database +0.06 a day. That is about 19 of the 29 GiB; the rest is a long tail of databases and tool caches under 3 GiB each.
- Root since November: 78 percent on 2026-11-28, 643 GiB on 2026-12-23, 674 GiB on 2026-12-24. Over the same weeks `~/.cache` alone grew by about 145 GiB (190G on 2026-11-22). The scratch is the growth; everything else is a slow drip.
- The Samsung lost 160 GiB in twenty minutes on 2026-12-24 from 01:15 CET and has regrown 62 GiB since. What deleted them is not established: no garbage-collect or sudo line of that window names it.

## d. The mechanisms that keep it full

1. **A write-only convention.** Every session is told to keep its evidence under `~/.cache/<topic>/`; nothing removes it. The triage row "Triage the ~/.cache regrowth" in `docs/todo/storage.md` has been `[ready]` since 2026-11-03 with the figure 119G; the directory is now 335 GiB.
2. **Trash nobody empties.** Three trash bodies hold about 78 GiB logical: root's 39G (one file), the user's 19G, the cache subvolume's own 20G.
3. **Dead copies under mounts.** The move of `~/projects`, `~/tmp` and the service directories to the Samsung and the XFS volume left the originals on the root disk: about 200 GiB logical, waiting for Phase F of that plan.
4. **State of a service the documents call disabled.** monitor365: a pre-shrink copy, archives, screenshots every half minute, a legacy database in the cache.
5. **Nothing returns space to the device.** `nix-gc.service` has aborted at midnight on 2026-12-22, 23 and 25 (on 2026-12-24 the admission gate skipped the run first): `btrfs-gc-guard` aborts on "device-unallocated at 1048576 bytes (0%), below the 5368709120-byte floor" (2026-12-25 00:00; `nix-build-cleanup` the same at 02:39 and 06:40). The guard runs `btrfs-chunk-check /` (`platforms/nixos/system/btrfs-health.nix:172`): it measures the root filesystem, while the store has lived on the Samsung since 2026-09-07. The store would fail the same floor (3.00 GiB), so the outcome is right today and the measurement is still of the wrong device. 54 system generations (1034 to 1087) are retained. Both balance jobs skip by design below 5 GiB and 10 GiB of unallocated space, and the weekly runs of 2026-12-21 were refused by the IO admission gate anyway. So the deadlock is complete: unallocated space can only come from a balance, the balances refuse to run without unallocated space, and on the Samsung 315 GiB of allocated data chunks are empty.
6. **`/data` has no second copy.** The nightly pool send is skipped on purpose since the known read error (`btrbk-data`: "deliberately SKIPPED ... This failure is the tripwire"). Six local snapshots of 2026-12-01 to 12-23 are all there is.

## e. The gates, and two that do not see it

- The gatus check "Root FS Early Warning (93%)" cannot fire this boot. Its conditions pin `device="/dev/nvme1n1p6"` (`modules/nixos/services/gatus-config.nix:1126-1127`); this boot's root is `/dev/nvme0n1p6`, so both negative patterns match nothing and pass. The metric itself reads 93. This is the second phantom green of that check (the first was the label order, 2026-10-27): a kernel device name is not a stable identity.
- The deploy gate is byte-based and still passes: FAIL below 5G free, WARN below 15G (`scripts/pre-deploy-check.sh:466-485`); 25G are free. The deploys refused on 2026-12-25 were refused by the pressure gate, a tree that changed mid-run, an evaluation failure and a stale-hash preview, not by disk space.
- The desktop `disk-monitor` did its job: 95 percent on 2026-12-23 at 20:28, 97 percent on 2026-12-24 at 05:44.

## f. Reclaim plan (owner's hand; nothing of it was done)

| Rank | Action | Frees about | When | Risk |
| --- | --- | --- | --- | --- |
| 1 | Purge `~/.cache/.Trash-1000` and `~/.local/share/Trash` (17G is the interrupted `pdg-cache` purge) | 20 to 37 GiB (on-disk size not measured) | at once | none: already in the trash |
| 2 | Delete `~/.cache/go-build.backup` and `go-mod.backup` after one look at what they are | 15 to 22 GiB on disk (60G logical) | at once | none: the live caches are on `/mnt/buildcache` |
| 3 | Decide a retention for `~/.cache` scratch (30 days frees about 65 GiB logical, 14 days about 203; at the cache's 43 percent that is 28 and 87 on disk) and the fate of `cv-go`, `m365fix` | 28 to 104 GiB on disk | at once | the evidence of old sessions goes; owner's window |
| 4 | Empty root's trash and delete `monitor365.duckdb.pre-shrink` (its exports landed on 2026-11-13) | 78 GiB | three days (the snapshots of 2026-12-23 and 24 pin them) | none known |
| 5 | Phase F of the Samsung move: diff each shadow against its live subvolume, then delete the six shadows | about 200 GiB logical, less on disk (source trees compress; the ClickHouse parts do not) | three days | needs the diff; `~/tmp` holds 251,010 entries of 2026-11-02 to 07 |
| 6 | monitor365: a checkpoint or restart for the 8.76 GiB WAL of media-atlas, the relocation decision, a retention for the screenshots | 35 to 50 GiB (WAL 8.8, archives about 15, screenshots 24) | three days | service state; owner's decision |
| 7 | Structural: move `@cache-home` to the Samsung (doctrine C) or give the scratch a sweeper; fix the guard's target and the gatus pattern | stops the refill | a deploy | the two fixes are queue rows |

Ranks 1, 2 and 4 together free about 120 GiB on disk and take the root from 674G to about 555G (77 percent by df) without touching anything that is read. With ranks 3 and 5 it leaves the ninety percent range altogether.

## g. Not verified, and the limits of this report

- On-disk sizes are measured for the four trees of section b and for six service and cache directories; the subtrees inside them (the `~/projects` shadow, `~/.local`, the `clickhouse` shadow) are being measured tree by tree by a unit (`~/.cache/disk-space/sub-*.txt`) and its figures are not in this report.
- What freed 10 GiB on the root between 2026-12-23 23:57 and 01:54 CET and 6.8 GiB between 2026-12-24 23:21 and 01:18, and what deleted 160 GiB on the Samsung at 01:15 on 2026-12-24, is not established.
- The rescue snapshots' exclusive sizes were not measured (a walk over them did not finish in twenty minutes on 2026-12-24).
- `/data/docker` and `/data/containers` are unreadable as the user and were not sized (about 15G by the last record).
- The three walks of 2026-12-24 ran into IO pressure twice before the unit of 2026-12-25 ran them in a calm window; figures of `/data`, the build cache and `~/.local` are from that unit (16:11 to 16:32).

Harvested: two queue rows, "Root FS Early Warning gatus check is blind again: its pattern pins the root device name of an older boot" and "btrfs-gc-guard measures the root filesystem, not the nix store's: nix-gc aborts nightly while the store keeps 54 generations". Deliberately not harvested: the purge ranks 1 to 7 (owner's hand; rows for the cache triage, `m365fix` and Phase F exist in `docs/todo/storage.md`) and the short history of the storage collector (a question for its owner, not a defect with a fix in sight).

## h. Addendum of 2026-12-26 02:05 CET

- Not by this session: the root reads 640G used and 58G free (92 percent), and the host runs generation 1088 (switched about 01:58). Gone are `~/.cache/go-build.backup`, `go-mod.backup`, the content of `~/.cache/cv-go` and `retention-diag.duckdb` out of root's trash (that last one lies in `@`, so its space returns when the snapshots of 2026-12-23 and 24 have rotated). Still there: `~/.cache/m365fix`, the cache's own trash, `pdg-cache` in the user's trash, `monitor365.duckdb.pre-shrink`, the shadows.
- The WAL of media-atlas, read at 01:36 an hour before it vanished: `atlas.db-wal` was 9,406,343,192 bytes (8.76 GiB, 2,283,093 frames of 4,120 bytes), born 2026-12-24 01:15:24 at the hub's start, last written 2026-12-25 04:50:33 at the end of the lane join. Its wal-index header (read from `atlas.db-shm`, the database itself was not opened) said `mxFrame` 2429 and `nBackfill` 2429: about 9.5 MiB of live frames, every one of them copied back into `atlas.db`, the rest dead pages of the file. The file held no data that the database lacks; it was large because SQLite never shrinks a WAL, it resets it and writes again from the front, and it deletes it only when the last connection closes (the hub, pid 1728822 since 2026-12-24 02:18:12, held it open). All its extents were shared with the snapshots of 2026-12-24 22:30 and 23:00 and every later one.
- How it grew: on the night of 2026-12-24 both walkers were killed by their 40-minute timeout (`media-atlas-poll-embeddings` 03:21:52 to 04:02:07, `media-atlas-lane-join` 04:16:09 to 04:56:13) after a deploy had restarted the hub twice (01:15 and 02:18); by 15:55 the file had its final size. On 2026-12-25 the same jobs finished in 6.5, 24 and 29 minutes and the WAL was reset and reused without growing. A WAL is reset only after a checkpoint has copied every frame back; that did not happen while the walkers ran (the cause, a reader holding an older snapshot or the killed jobs' open transactions, is an inference: the engine's transaction code was not read).
- Now: the restart of 2026-12-26 01:58:08 closed the hub cleanly, SQLite deleted the WAL and made a new one, 0 bytes. The 8.76 GiB of old extents stay allocated until the snapshots of 2026-12-24 22:30, 2026-12-24 23:00, 2026-12-25 22:30 and 2026-12-26 00:15 have rotated.
- What would keep it from coming back: a `journal_size_limit` among the DSN pragmas of media-atlas (`internal/cqrsstore/compose.go:54-58` carries `journal_mode=WAL`, `synchronous=NORMAL`, `busy_timeout=5000` and no limit), a look at why the checkpoint stalls under the walkers, and a gauge on the WAL's size. None of the three is harvested: they belong to the media-atlas checkout, which holds unmerged work.
