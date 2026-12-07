# DiscordSync issue draft: orphans endpoint answers "no orphans" while a sweep is running

Title: `GET /api/integrity/orphans` answers 200 `count: 0` while another sweep is running

---

## Symptom

`GET /api/integrity/orphans` returns 200 `{"orphans":[],"count":0}` when an orphan sweep is already in flight. That is byte for byte the answer for a clean store, with no `skipped` field, no 409 and no `Retry-After`. The only trace is a server log line (`orphan detection sweep skipped: already running`).

On evo-x2 the window opens after every process start: the startup sweep runs 60 s after boot and took 10 s on 2026-12-06 (13:49:10 to 13:49:20), bounded by a 10 min timeout. That sweep found 7480 orphans. A caller in that window would have read "no orphans". The periodic sweeper is off there (`ORPHAN_DETECTION_INTERVAL` unset), so the other way in is two callers overlapping, for example the runbook's curl while a first request is still walking.

## Root cause (source)

At `b82d6175`:

```go
// internal/bot/orphan_detection.go:169
if !b.orphanSweepRunning.CompareAndSwap(false, true) {
    slog.Info("orphan detection sweep skipped: already running")

    return nil, nil
}
// cmd/discordsync/runtime_startup.go:47
result := make([]api.OrphanFileJSON, 0, len(orphans))
// internal/api/handlers_integrity.go:151
writeJSON(ctx, w, http.StatusOK, map[string]any{
    "orphans":    orphans,
    jsonKeyCount: len(orphans),
})
```

The CAS guard (5817ec36, 2026-08-04) returns `(nil, nil)` for "skipped", and nothing between the bot and the response carries that meaning onward: the wiring turns nil into an empty slice and the handler writes 200. `POST /api/integrity/verify` solved the same race on 2026-08-01 with a `Skipped` result and 409 + `Retry-After: 60` (`handlers_integrity.go:88`); the orphans path never got the second half.

Reproduced at `b82d6175` in a detached worktree: wiring the documented skip result into the real handler logs `status=200 body={"orphans":[],"count":0}`; the bot side is pinned by `TestDetectOrphansAndSetGauge_CASGuardReturnsNilWhenAlreadyRunning`. Not reproduced against the live host.

Related, read from source and not reproduced: the same function sets the gauge to 0 when a sweep fails (`orphan_detection.go:179`), so a failed or timed-out sweep clears `DiscordSyncOrphanFilesDetected` as well.

## Fix

**A skipped sweep answers 409 with `Retry-After`, like the verify endpoint. 200 means a sweep completed.**

- [ ] Carry "skipped" out of `DetectOrphansAndSetGauge` to the handler (a result type or a sentinel error mapped at the wiring)
- [ ] `handleIntegrityOrphans` answers 409 + `Retry-After` on skip; keep 200 only for a finished walk
- [ ] Handler test for the skip case next to `TestServer_HandleIntegrityVerify_SkippedReturns409`
- [ ] Decide the error path: keep the last gauge value on a failed sweep, or export a sweep-failed state, instead of reporting 0
- [ ] `docs/runbook/orphan-files.md` step 2: mention the 409

## To verify

- [ ] Two overlapping `GET /api/integrity/orphans` calls: the second gets 409 + `Retry-After`, the first the list
- [ ] A call during the startup sweep gets 409, never an empty 200

💘 Generated with Crush (glm-5.4)
