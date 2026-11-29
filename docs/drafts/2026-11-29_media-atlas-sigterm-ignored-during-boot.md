# media-atlas issue draft: SIGTERM is not honoured while serve is still booting

Title: SIGTERM during the boot window is not honoured: a stop of a starting hub always ends in the 90 s SIGKILL

---

## Symptom

Every stop that lands while `atlas serve` is between `atlas up` and `atlas ready` runs into systemd's stop timeout. Unit journal, 2026-11-28: six start-timeout terminations, each followed 90 s later by the kill, plus one explicit stop at about 17:01 that ended the same way. One pair:

```
16:34:35.646 media-atlas.service: start operation timed out. Terminating.
16:36:05.653 media-atlas.service: State 'stop-sigterm' timed out. Killing.
```

The same pair at 10:57:45, 16:46:12, 16:57:47, 17:12:55 and 17:24:31, and earlier ones on 2026-11-24 at 21:45 and on 2026-11-25 at 09:10 and 11:18. A hub that is up stops in 5 to 6 s (`Stopping` 16:23:19.450, `Stopped` 16:23:25.266), so the signal is handled once `serve` reaches its wait.

## Root cause (source)

At `30dedf1` (master when this was filed; the deployed `02f6f1a` and the local clone's `84b9bb3` carry the same calls at other lines):

```go
// internal/cli/serve.go:44
ctx, stop := signal.NotifyContext(ctx, os.Interrupt, syscall.SIGTERM)
// internal/cli/serve.go:59
sys, err := bootSystem(ctx, cfg.DB) // blocks for the whole boot window
// internal/cli/serve.go:65, :72, :85 run unconditionally afterwards
service, closeEvents, serr := newHubService(cfg, sys, logger)
errCh, err := service.Start()
daemon.NotifyReady(logger)
// internal/cli/serve.go:96
select {
case <-ctx.Done():
```

SIGTERM only cancels `ctx`. Nothing reads the context before the `select` at `serve.go:96`, so a signal that arrives during `bootSystem` changes nothing until the boot ends on its own. Then the HTTP server is still built and started and READY is still sent for a process that is being stopped. `daemon.NotifyStopping` goes out at `serve.go:105`, after that. The SIGKILL skips the deferred `GracefulClose` (`serve.go:63`), so those stops are crash-like for the journal.

Whether `system.New` and `sys.Start` return early on a cancelled context is inside go-cqrs-lite and was not measured. The journal shows the process ran the full 90 s each time.

## Fix

**Return from `serve` as soon as the signal context is cancelled, before anything else is started.**

- [ ] After `bootSystem` returns, check `ctx.Err()` and return without building or starting the service; the deferred `closeSystemGracefully` still runs, bounded by `shutdownGrace` (10 s, `serve.go:119`)
- [ ] Run `bootSystem` behind a `select` against `ctx.Done()`, so a stop during the boot returns in milliseconds and the abandoned boot ends with the process
- [ ] Send `daemon.NotifyStopping` when the signal arrives, not after the service drain

## To verify

- [ ] A SIGTERM between `atlas up` and `atlas ready` (a boot stub that sleeps, or the hub fixture on a large database) exits within `shutdownGrace` and leaves no `stop-sigterm timed out` line
- [ ] A stop after ready keeps the current 5 s drain

💘 Generated with Crush (glm-5.4)
