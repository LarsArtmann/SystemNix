# media-atlas issue draft: the plate scans the whole read model per request and 500s when the scan is slow

Title: `GET /` fails with 500 whenever the asset scan is slow: the plate scans the whole read model per request

---

## Symptom

`GET /` (the map plate) answered 500 on 165 of 19,755 requests between 2026-11-24 12:00 and 2026-11-29 04:30 on the production hub (build `02f6f1a`). Every one of them is a request that ran 3 to 11 s before failing: 103 at about 5 s, 47 at about 10 s, none under 3 s. Two probers hit the page, one on loopback and one through the vHost, and the two clusters are their deadlines, so the store did not reject these requests, the client gave up on them. The one line the journal holds for this class says so: `ERROR atlas: render page error="context canceled"` (2026-11-26 12:40:46, a 10.08 s request). In a quiet window the same request takes 55 to 71 ms (2026-11-29 00:38).

Counted from `journalctl -u media-atlas`: `method=GET path=/ status=500`, durations rounded to seconds. Per day: 33 (11-24), 23, 1, 38, 70 (11-28).

## Root cause (source)

At `84b9bb3` (the same two calls at the deployed `02f6f1a`):

```go
// internal/cli/serve_ui.go:154 (registerHome)
records, err := scanAssets(r.Context(), sys)
if err != nil {
	http.Error(w, "read model unavailable", http.StatusInternalServerError)

	return
}
```

```go
// internal/cli/inventory.go:114 (scanAssets)
records, err := metaengine.NewReader[domain.AssetRecord](sys.MetaEngine(), domain.CollectionAssetsScan).
	Scan(ctx, metaengine.WithLimit(domain.ScanLimit))
```

The page needs four counters (assets, with embedding, with coords, lanes: `serve_ui.go:161-189`). To get them it loads and decodes every asset record on every request, up to `ScanLimit = 100000` (`internal/domain/domain.go:29`), for about 15.5k assets. Any stall of the read model longer than the client's deadline fails the page, and the error branch logs nothing, so the request log carries the status and never the cause. `/api/assets` has the same shape (`internal/cli/serve_api.go:42-47`). `/status` scans too and keeps serving on error (`serve_status.go:114`).

## What is already handled on the deployment side

The stalls on this host came from the unit's memory bound in SystemNix: 1G put the throttle mark at 800 MiB, under the database's page cache, so the cgroup sat on its mark (16,735 throttle events, swap peak 1.29 GB) and held 33 MB of file cache at rest. Raised to 6G in SystemNix `7ee8dfa0c` on 2026-11-29, deploy pending. That should remove the trigger here. It does not change the coupling: the plate's availability is the read model's scan latency.

## Fix

**Serve the plate without waiting for the scan.** Either of:

- keep the counters in a background refresh (on a change notification or a short TTL) and render the last known values; when a refresh fails or lags, show them as stale instead of failing the page
- cache the rendered counters for a few seconds, so two probers a minute and a browser reload do not each pay a full scan

In both: log the error on the 500 path with the duration. A cancelled context should read as `context canceled` in the log, not as a bare `read model unavailable`.

## To verify

- [ ] `GET /` under an artificial scan delay (a slow engine fake in the hub fixture) returns 200 with the last known counters
- [ ] A cancelled scan leaves one log line naming the error
- [ ] The plate tests in `serve_ui_test.go` stay green, plus one for the stale-counters path

💘 Generated with Crush (glm-5.4)
