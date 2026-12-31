# MediaAtlas map plate regression task: a re-fire of the 16:52 page; the memory-bound fix is in the tree and not live

**Task:** 000001a222dda9f5925837dbf3fb00000000 (regression fix task of incident `805fcbfbe8c1aa9b`; first task 000001a20f598692b387d6d4e14300000000, dead task 000001a21d8ac6bdd955057cfc8600000000, DLQ autopsy 000001a221b3883eb7ab466d7bcc00000000) - 2026-11-29 01:52 CET

The verdict file was written first (01:48), this report second. Earlier runs of the autopsy ran into the 30-minute context wall; this run keeps to that budget.

## 1. This dispatch is not a new failure

Queue facts (`tq show`, pool journal):

- Seven `error.observed` on the incident stream: 11-24 21:50, 11-27 16:00 and 16:19, 11-28 02:59, 05:01, 11:02 and 16:52 (seq 28099). Nothing since 16:52:25.
- This task was minted at 16:54:42 on 11-28 (seq 28105), nine hours BEFORE the autopsy committed its fix (`7ee8dfa0c`, 00:44:54). Its "did not hold" sentence is written against the dead task, which never edited a file.
- It waited for a clean tree: 7 claims, 6 requeues (4 dirty-tree preflights, the last one naming `M modules/nixos/services/media-atlas.nix`; 1 provider rate limit; 1 daily budget exhausted), first real start 01:41:53, attempts 0.

## 2. Live verification of the landed fix (re-dispatch protocol step 2)

| Claim                                            | Probe                                                                                   | Result                                                                                                                                                              |
| ------------------------------------------------ | --------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| The fix is at HEAD                               | `git show HEAD:modules/nixos/services/media-atlas.nix`                                  | `MemoryMax = "6G"` at line 451; HEAD `c988b0865`; no commit after `7ee8dfa0c` touches the module or `scripts/deploy.sh`                                             |
| The fix is live                                  | cgroup of the running hub, `/sys/fs/cgroup/system.slice/media-atlas.service` (01:44:35) | NO. `memory.max 1073741824`, `memory.high 858992640`: the 1G bound. Running generation is 1034 (profile 16:59:26 on 11-28, equal to `/run/current-system`)          |
| The old bound still evicts the journal           | same cgroup                                                                             | `memory.peak 861466624` (on the mark), `memory.events high 16735`, `memory.swap.peak 1288904704`, `pswpout 1203196` pages (4.9 GB), `pswpin 889756` pages (3.6 GB)  |
| The journal is re-read from disk, not from cache | `io.stat` + `findmnt -T /var/lib/media-atlas`                                           | 259:3 (nvme0n1 = Lexar NQ790 QLC by `/dev/disk/by-id`, this boot) `rbytes=2177290240`: 2.18 GB read by this one instance, while `memory.stat file` is 30 MB at rest |
| The check passes now                             | hub journal `--since "2026-11-28 17:20"`                                                | 1474 `GET /` since 17:33:20, all 200, slowest 949.7 ms; `/health/ready` 200 every 30 s                                                                              |

The gatus API answered 401 to an unauthenticated loopback read, so "passes now" rests on the hub's own request log for the gatus traffic (`client_ip=192.168.1.200`, one `GET /` per 60 s), not on gatus's stored statuses.

## 3. What the journal of the running instance adds

Start 17:26:09 to 17:31:42, then the first 90 seconds:

```
17:26:09 INFO atlas up addr=127.0.0.1:8493
17:31:42 INFO atlas: API key auth enabled (OQ-5) ...
         INFO startup phase complete phase=start_hooks duration=820ns
         INFO atlas ready addr=127.0.0.1:8493
17:31:56 GET /health/ready 503 duration=2.002s
17:32:11 GET /            500 duration=4.998s
17:32:25 INFO readiness recovered reason=engine
17:32:27 GET /            200 duration=2.930s
17:32:41 GET /            500 duration=4.990s
17:33:10 GET /            200 duration=3.716s
```

- **The five and a half minutes sit before `service.Start()`.** Source order at `internal/cli/serve.go:57-95` (repo `~/projects/media-atlas`, checkout `84b9bb3`): `atlas up` is logged, then `bootSystem(ctx, cfg.DB)`, then `newHubService`, then `service.Start()` (the appkit `startup phase complete` line, 820 ns), then READY and `atlas ready`. Nothing logs in between, so the wait is inside `bootSystem` or `newHubService`. The deployed build is `30dedf1`; the statement inside those two calls is NOT named here. One level deeper: `bootSystem` (`serve.go:315-332`) is `cqrsstore.Compose` (it calls go-cqrs-lite `system.New` with `DeploymentFor(dsn)`, `internal/cqrsstore/compose.go:40-71`: `journal_mode=WAL`, `busy_timeout=5000`) followed by `sys.Start(ctx)`; `compose.go` sets no snapshot option (one grep of that file). That makes the library's store open and projection catch-up the candidates, by reading and not by measurement.
- **READY does not mean the engines answer.** `/health/ready` is a memoized rollup over every engine's probe with a 2 s probe timeout (`serve_health.go:23,88-123`). The first rollup failed (503, 2.002 s), the next passed 43 s after READY (`readiness recovered reason=engine`). In that window `GET /` answered 500 after 4.99 s twice, then 200 in 2.9 s and 3.7 s.
- **Consequence for the alert.** This start ended with about 90 s in which the plate check fails its 200 or its 1 s budget. Gatus needs 3 failures in a row to alert, so such a window alone stays under the threshold, but it extends any outage that already has two strikes.
- **At rest the hub is quiet:** `memory.pressure total` 3.4 s and `io.pressure full total` 38 s over 8.3 hours; the `high` counter did not move between 00:39 and 01:44. The cost is paid at start and at the next engine build, not per request. That is the half of "leg B" I can support: the page cache holds 30 MB of a 0.9 GB journal, so any rebuild reads it cold again. Whether a rebuild happens on the nightlies (the 02:59, 03:06 and 05:01 pages) is not shown by this instance's journal and is NOT claimed. CORRECTION (closeout): the plate handler is `registerHome` to `scanAssets` per request (`internal/cli/serve_ui.go:143,154`, call site confirmed; "full read-model scan" is the sibling run's reading), so leg B is a per-request scan that outruns its 5 s budget under storms. The page-cache point above is about the start, not about the plate.

## 4. What is fixed, what is not

- Fixed in this repository, not deployed: `MemoryMax` 1G to 6G (`7ee8dfa0c`). Expected effects, none proven on a live start: the replay no longer thrashes at 800 MiB, and the journal's pages stay in the unit's page cache, so a restart reads warm instead of cold.
- Open: the first start after a boot (cold cache, BE/6 on the QLC root inside the boot IO storm), the post-READY engine window (upstream), and the statement that blocks between `atlas up` and `atlas ready` (upstream).

## 5. Why this run does not deploy

`sudo -n true` in this pool shell prints the no-new-privileges hint and does not run; `nh os switch` self-elevates through sudo, and deploy.sh's own battery uses root paths. Deploying is therefore an owner or deploy-capable session step. Not asked through `tq ask`: nothing waits on a ruling, the change rides the next deploy of any session, and 02:00 to 03:30 is the nightly IO window on this box (poll-embeddings 02:00, umap 03:00, the 03:00 backup and export storms), the worst window for a hub restart. CORRECTION (closeout, 01:59): a sibling run on the rescued first task `000001a21d8ac6bdd955057cfc8600000000` asked the owner a ruling at 01:41:36, 17 s before this run started, and is parked until 2026-12-02 (authorize an upstream `media-atlas` fix with or without push authority; keep the plate check strict or relax its 1 s budget). A ruling on this incident IS pending; this run did not duplicate it.

Owner step, in a quiet window: deploy, then read the restarted unit's cgroup: `memory.max` 6442450944, `memory.events` `high` near 0, `memory.swap.peak` small, and the time between `atlas up` and `atlas ready` in `journalctl -u media-atlas`.

## Re-dispatch protocol (docs/CONTRIBUTING.md)

1. Footers and queue surfaces: the autopsy's fix carries `7ee8dfa0c`. The ready pair "media-atlas: pre-ready wait ... find what blocks READY" (`TODO_LIST.md` + `docs/todo/services.md`) is open on both surfaces with one title; its ask is half answered by the autopsy and section 3, so this run appended one UPDATE sentence to both rows (same text, title unchanged) naming what is fixed and what remains.
2. Live spot-check: section 2, six probes on the host, not the tree.
3. Source §f sweep, scope: the autopsy report's three §f items only (item-derived). §f.1 and §f.2 were recorded as deliberately not harvested with their reasons; §f.3 is queued (`docs/todo/pipeline.md`, "Locate the ~30-minute context deadline", open). Clean.
4. Footer: on the commit that carries this report.
5. BLOCKED reasons: none on this item.

## §f Follow-ups

- §f.1 The ready pair now carries the autopsy's finding in its text (one UPDATE sentence on `TODO_LIST.md` and `docs/todo/services.md`: memory half fixed in tree at `7ee8dfa0c`, not live; remaining: the deploy, the restart measurement, the cold read, the statement inside `bootSystem` or `newHubService`). Not harvested as a new row: the pair exists and its title still describes the work, and the deploy is its first remaining step.
- §f.2 `/health/ready` answers 200 for the memo window while an engine can still fail, and READY is sent before any engine probe has passed (`serve.go:86`). Upstream, owner of the media-atlas repo; deliberately not harvested here (a row to change another repository is not agent-actionable in this queue).
