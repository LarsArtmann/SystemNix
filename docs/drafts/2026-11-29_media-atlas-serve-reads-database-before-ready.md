# media-atlas issue draft: serve reads most of the database before READY

Title: `atlas serve` reads most of the database before it reports ready: 20 s idle, 10+ min under IO load

---

## Symptom

`atlas serve` logs `atlas up` at once and then nothing until `atlas ready`. systemd's accounting for that window, 2026-11-28:

| Start             | Outcome                               | CPU   | Peak RSS | Read from disk |
| ----------------- | ------------------------------------- | ----- | -------- | -------------- |
| 10:47:45 (boot)   | killed at the 10-min start limit      | 1.5 s | 819.8 MB | 880.7 MB       |
| 10:59:25          | ready after 3 m 52 s                  |       |          |                |
| 16:24:35 (deploy) | killed at the limit                   | 2.7 s | 227.8 MB | 577.2 MB       |
| 16:36:12          | killed at the limit                   | 2.1 s | 236.4 MB | 453.6 MB       |
| 16:47:47          | killed at the limit                   | 2.5 s | 337.7 MB | 430.7 MB       |
| 16:59:25          | stopped mid-boot, exit after 3 m 35 s | 0.5 s | 92 MB    | 114.5 MB       |
| 17:02:55          | killed at the limit                   | 3.6 s | 417.3 MB | 888.1 MB       |
| 17:14:31          | killed at the limit                   | 2.4 s | 339.8 MB | 571.8 MB       |
| 17:26:09          | ready after 5 m 33 s                  |       |          |                |

The 16:23 restart was down for 68 minutes. The two boots on 2026-11-25 lost 19 and 14 minutes the same way. Reference on an idle disk: 2026-11-24 23:34:27 to 23:34:53, 26.5 s, 860.8 MB read.

Cgroup of the instance started 17:26, read 7 h later: `memory.peak` 861 MB, `memory.swap.peak` 1.29 GB, `memory.events high 16735`, 4.9 GB swapped out and 3.6 GB swapped in. At rest the same process holds 87 MB.

Inventory about 15.5k assets. Build `02f6f1a`; `system/v4 v4.16.0`, `metaengine/sqliteengine/v4 v4.6.0` (vendored at `30dedf1`).

## Root cause (source)

At `30dedf1` (master when this was filed; the deployed `02f6f1a` and the local clone's `84b9bb3` carry the same calls at other lines). The whole window is `bootSystem`:

```go
// internal/cli/serve.go:56
logger.Info("atlas up", "addr", cfg.Addr, "db", cfg.DB, "build", buildStamp())
// internal/cli/serve.go:59
sys, err := bootSystem(ctx, cfg.DB)
```

```go
// internal/cli/serve.go:294 (bootSystem)
sys, cerr := cqrsstore.Compose(ctx, domain.RegisterDomain(), dsn) // :299, system.New
if err := sys.Start(ctx); err != nil {                            // :304
```

`atlas up` is only a log line. The listener starts at `serve.go:72` and `daemon.NotifyReady` is sent at `serve.go:85`, after `newHubService` and `service.Start()`, so systemd sees a process that does IO for the whole window and reports nothing.

Not pinned: which call inside `system.New` and `sys.Start` does the read. Checked in the vendored library: `System.Start` hands off to `projHost.Start` (`system/v4/system_lifecycle.go:58`), and the sqlite engine carries the Map ADT, so checkpoints are engine-backed (`system/v4/checkpoint.go`, `resolveCheckpointStore`). A projection resuming from a stored checkpoint should not need 880 MB, which points at the constructor rebuilding something over the existing collections. That is a guess until one start is profiled.

`ROADMAP.md` already lists go-daemon's deferrable-READY ("F3") as a future adoption. That would hide the window from systemd; the read itself stays.

## Ask

**Profile one start first; the fix depends on which call it is.**

- [ ] CPU and block profile around `bootSystem` on a copy of the production database, and one duration log line per phase (`system.New`, `sys.Start`, `newHubService`, `service.Start`)
- [ ] Remove or shrink the start-time read: persist what is rebuilt at boot, or build it after READY in the background
- [ ] Measure what the boot holds in memory: 2.1 GB of RSS plus swap against a database of about 0.9 GB

The deployment side removed its own share on 2026-11-29 (SystemNix `7ee8dfa0c`: unit bound 1G to 6G, deploy pending). That stops the throttle at the 800 MiB mark. The read stays.

## To verify

- [ ] A start on the idle-disk reference reads a fraction of the database size, not 860 MB
- [ ] `memory.events high` stays 0 through a start with the unit bound back at 1G
- [ ] The 10-min `TimeoutStartSec` is no longer hit on a boot or a deploy under IO load

💘 Generated with Crush (glm-5.4)
