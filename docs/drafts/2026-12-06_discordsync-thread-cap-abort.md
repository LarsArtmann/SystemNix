# DiscordSync issue draft: process aborts once parallel attachment requests exhaust the 64-thread limit

Title: Process aborts once parallel `/attachments/<id>/file` requests exhaust the 64-thread limit (`TasksMax`)

---

## Symptom

`discordsync.service` on evo-x2 aborted at 2026-12-06 05:04:45 CET after 3d 14h of uptime (deployed `discordsync-60cf3d5`), exit code 2, and the API was gone for 6 minutes (restart, a 2 min `discordsync-db-heal` run, a 4 min DB startup):

```
kernel: cgroup: fork rejected by pids controller in /system.slice/discordsync.service
discordsync[176048]: fakecgo: pthread_create failed: 11
discordsync[176048]: SIGABRT: abort
```

A browser was on `/attachments` with dozens of `GET /attachments/<id>/file` requests in flight while the content store (a slow disk pool) was under an I/O storm. The goroutine dump at the abort: 172 goroutines, 58 in `[syscall]`, 59 stacks in `handleAttachmentFile` (57 inside `localFileExists`), highest thread id `m=64`, which is the unit's `TasksMax = 64` (`nixos-module.nix:276`). A fresh process of the same binary holds 9 threads. The host runbook records the same `fakecgo: pthread_create` abort once before, on 2026-10-14 at 16:47:22, without a cause.

## Root cause (source)

At `e5d16223` (master when this was filed; `60cf3d5` has the same lines):

```go
// internal/web/handlers_attachments.go:66
resolvedPath, resolved := blobstore.ResolveLocalPath(
    v.localContentBasePath, att.LocalPath, att.ContentHash, att.Filename)
// internal/blobstore/path_resolver.go:45
func localFileExists(path string) bool {
    _, err := os.Stat(path)

    return err == nil
}
```

Every file request makes blocking `stat`, open and read calls (opens go through `internal/web/media_serve.go:38`). A goroutine blocked in a syscall pins its OS thread, and the runtime starts another one to keep the other goroutines running. Nothing bounds how many requests block at once (no semaphore, `SetLimit`, `SetMaxThreads` or `GOMAXPROCS` setting in `internal/web`, `internal/api`, `internal/blobstore` or `cmd`), so the thread count follows the client's parallelism. At 64 the kernel refuses the next thread and the Go runtime aborts; a failed thread creation is fatal and is not retried. `serveEmbedMediaLocal` (`internal/web/handlers_embeddings.go:83`) resolves through the same call.

`go.mod` is `go 1.27`, so `GOMAXPROCS` follows the cgroup CPU quota. That keeps the idle process small; it does not bound the threads parked in syscalls.

## Fix

**The app stays inside `TasksMax = 64` under any client behaviour. The limit stays.**

- [ ] One limiter shared by every route that serves local content, permit taken before the first blocking call (the `GetAttachmentByID` lookup in front of the stat blocks too) and held until the response is written
- [ ] Waiters hold no thread; after a bounded wait answer 503 with `Retry-After` instead of an unbounded queue
- [ ] A thread budget in one place in code: baseline + `GOMAXPROCS` + request limit + background worker bounds, documented to stay under 64 with margin; `GOMAXPROCS` set or justified in the app instead of left to the quota default
- [ ] The `internal/bot` callers of `ResolveLocalPath` (`reconcile_gcs.go`, `reconcile_compress.go`, `reconcile_gcs_rekey.go`, `integrity_repair.go`, `integrity_verify_file.go`, `backfill_thumb_hash.go`): bound their parallelism or record the bound they already have
- [ ] A comment next to `TasksMax = 64` in `nixos-module.nix` stating the budget, so one side is not changed without the other

## To verify

- [ ] A regression test drives several times the limit in concurrent requests through a slow dependency and asserts the peak inside the protected section never exceeds the limit; red with the limiter disabled
- [ ] After deploy: the unit's `pids.current` stays under 64 with the attachments page loading under load, and the journal has no `pthread_create failed` line

💘 Generated with Crush (glm-5.4)
