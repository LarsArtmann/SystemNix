# media-atlas issue draft: poll-embeddings walks the whole library every night

Title: `atlas poll-embeddings` walks every asset and every smart_search row each night: 3-5 min idle, 10-min timeout under load

---

## Symptom

Last ten starts of the nightly `media-atlas-poll-embeddings` unit, from systemd's accounting:

| Start       | Wall     | CPU      | Peak RSS | Swap peak | Read    | Written | Timed out at 10 min |
| ----------- | -------- | -------- | -------- | --------- | ------- | ------- | ------------------- |
| 11-25 02:05 | 10 min   | 48 s     | 410.8 MB | 1.1 GB    | 7.8 GB  | 5.8 GB  | yes                 |
| 11-25 03:27 | 3 m 08 s | 1 m 07 s | 411.7 MB | 1.4 GB    | 9.8 GB  | 6.2 GB  |                     |
| 11-26 02:26 | 3 m 18 s | 1 m 21 s | 411.5 MB | 1.5 GB    | 10.9 GB | 6.9 GB  |                     |
| 11-26 03:08 | 5 m 24 s | 59 s     | 411.6 MB | 1.3 GB    | 7.0 GB  | 6.2 GB  |                     |
| 11-27 02:21 | 10 min   | 1 m 14 s | 411.2 MB | 1.3 GB    | 8.9 GB  | 6.8 GB  | yes                 |
| 11-27 03:16 | 4 m 01 s | 1 m 27 s | 411.1 MB | 1.5 GB    | 12.2 GB | 10.4 GB |                     |
| 11-28 02:28 | 10 min   | 2 m 07 s | 410.9 MB | 1.5 GB    | 10.9 GB | 7.4 GB  | yes                 |
| 11-28 03:02 | 10 min   | 7 s      | 410.8 MB | 74 MB     | 1.5 GB  | 77 MB   | yes                 |
| 11-29 02:09 | 10 min   | 1 m 04 s | 411.6 MB | 1.7 GB    | 11.2 GB | 7.2 GB  | yes                 |
| 11-29 03:10 | 10 min   | 1 m 12 s | 411.9 MB | 1.6 GB    | 12.1 GB | 7.4 GB  | yes                 |

Six of ten hit the 10-min start limit. A run moves 8 to 12 GB of reads and 6 to 10 GB of writes (block IO, swap traffic included), and every run ends at the same 411 MB peak RSS. The 03:02 run on 11-28 is a different shape: 7 s of CPU and almost no IO, so it waited on something else and was not looked at further.

A second run between 03:02 and 03:27 happens every night. On 11-25 and 11-27 it is the one that finished; on 11-28 and 11-29 both timed out.

## Root cause (source)

At `30dedf1` (master when this was filed; the same lines in the local clone's `84b9bb3`):

```go
// internal/cli/pull_embedding_join.go:47 (joinEmbeddings)
err := source.Walk(ctx, func(row immich.SmartSearchRow) error {
	...
	cmd, cerr := domain.NewIngestAsset(domain.IngestAsset{..., Embedding: &domain.EmbeddingInput{Model: row.Model, Values: row.Values}, ...}) // :55
	if derr := sys.CommandDispatcher().Dispatch(ctx, cmd); derr != nil {                                                                // :72
```

Every `smart_search` row is walked and every known asset gets an `IngestAsset` command, changed or not. The "unchanged emits nothing" check sits inside the command (`internal/domain/asset_decider.go:140`), after `system.Execute` loaded and folded the asset's stream (`asset_decider.go:106`). Nothing is persisted between runs, so a killed run repeats all of it. Afterwards `pollEmbeddedCount` (`pull_embedding_join.go:165-197`) rescans all assets every 100 ms for up to 30 s. Each run also pays `bootSystem` first (`internal/cli/poll_embeddings.go:25`), the same call `serve` makes.

The 411 MB peak is the unit's throttle mark in SystemNix (512M bound, the deployment side; the serve unit was raised to 6G on 2026-11-29 in `7ee8dfa0c`, the poll unit still has 512M). How much of the working set is live heap was not measured.

## Fix

**Make the poll cost proportional to what changed, not to the size of the library.**

- [ ] Skip unchanged rows before dispatching: keep a hash of the stored embedding in the asset read model and compare it with the walked row
- [ ] Or walk from a persisted cursor, so a night sees only new and changed rows
- [ ] Replace the 100 ms rescan loop in `pollEmbeddedCount` with one count query or a change notification
- [ ] Log the per-run counts before the walk starts, so a killed run shows how far it got

## To verify

- [ ] A second poll over an unchanged library returns in seconds and dispatches no command
- [ ] A poll over the production shape (about 15.5k assets) stays under the 512M unit bound without swap traffic

💘 Generated with Crush (glm-5.4)
