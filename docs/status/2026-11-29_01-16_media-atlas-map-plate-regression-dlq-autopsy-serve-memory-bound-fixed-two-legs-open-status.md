# MediaAtlas map plate regression DLQ autopsy: serve-unit memory bound fixed, two legs of the same page remain open

**Autopsy task:** 000001a221b3883eb7ab466d7bcc00000000, of dead task 000001a21d8ac6bdd955057cfc8600000000 (a regression of incident `805fcbfbe8c1aa9b`, first task 000001a20f598692b387d6d4e14300000000) - 2026-11-29 01:20 CET

The verdict file was written first (01:09), this report second. Earlier runs of this same autopsy ran into the 30-minute context wall at least three times (four dispatch prompts); the 00:38 run was cut while it waited on the pre-commit hook, and this run finished on its re-dispatch.

## 1. What recurred, and what did not

The double-restart storm the first fix (`17b6930ef`, one `systemctl restart` transaction for the three media-atlas provisioners) addressed did not recur. The unit journal shows no transition at all between the 11-25 19:37 start and the reboot on 11-28, and the 16:23:19 deploy restart is one clean stop (6 s) followed by starts; the `stop-sigterm` kills after it are terminations of starts that had already timed out.

The page came back for other reasons. Incident facts (`tq facts`, stream `incident:805fcbfbe8c1aa9b`): `error.observed` at 11-24 21:50, 11-27 16:00 and 16:19, 11-28 02:59, 05:01 and 11:02. The unit journal splits them into three legs.

| Leg                                                      | Evidence                                                                                                                                                                              | Duration               |
| -------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------- |
| A. Start under load: the hub cannot reach READY          | boot 11-28 10:47:45 start killed at the 10-min `TimeoutStartSec`, retry 3 m 52 s; deploy restart 16:23:19 turned into seven starts, five killed at the timeout, up 17:31:42           | 17 min and 68 min down |
| B. Plate while running: `GET /` answers 500 after 5-10 s | journal 11-28 11:03:44-11:04:56 (`status=500 duration=4.99s` to `10.12s`); gatus pages 11-27 06:31, 16:00, 16:19, 11-28 02:59, 03:06, 05:01, all on the instance up since 11-25 19:37 | minutes per episode    |
| C. Boot starts on 11-25                                  | 08:59 and 11:07 starts killed at the timeout, retries 7 and 2 min                                                                                                                     | 19 and 14 min down     |

## 2. Root cause found in this repository (leg A, memory half)

`modules/nixos/services/media-atlas.nix` gave the serve unit `harden { MemoryMax = "1G" }`, which derives `MemoryHigh = 800 MiB` (`lib/systemd.nix`). The start replays the whole journal (about 0.9 GB; systemd's own lines show 430-890 MB read per attempt) and those pages are charged to the same cgroup.

Measured on the live cgroup of the instance started 17:26 (read 2026-11-29 00:39, unprivileged):

- `memory.high` 858992640, `memory.peak` 861466624: the cgroup sat on the mark.
- `memory.events`: `high 16735`, `max 0`, `oom 0`.
- `memory.swap.peak` 1288904704; `pswpout` 1203181 pages (4.9 GB), `pswpin` 889756 pages (3.6 GB), all on zram (`io.stat` 253:0).
- At rest: `memory.current` 86.6 MB, of which `file` 33.8 MB. `MemAvailable` was 62 GB, so the eviction of the journal's pages is the cgroup's own, not the box's.

The five killed starts of 16:24-17:24 never got that far (memory peaks 227-417 MB, 2.1-3.6 s CPU in 11.5 min, 430-890 MB read): they were still in the cold read. So the start is two phases: a cold journal read, then a replay that runs into the 800 MiB mark and thrashes. The memory half is the part this repository owns and can fix.

## 3. The change

- `7ee8dfa0c` - serve unit `MemoryMax` 1G to 6G (`MemoryHigh` 4.8 GiB). The measured peak demand is RSS plus swap of about 2.1 GB, plus the journal. Steady state is unchanged (87-150 MB).
- The auto-commit daemon swept the first edit into `a7df7fa5e` (00:44:38) 16 s before my commit; `7ee8dfa0c` carries the corrected comment and the task footer. HEAD holds the final text (`git show HEAD:modules/nixos/services/media-atlas.nix`, `MemoryMax = "6G"` at line 451).
- Runbook entry in `docs/services/media-atlas.md` (same commit as this report).

## 4. Proof

- `nix eval --json .#nixosConfigurations.evo-x2.config.systemd.services.media-atlas.serviceConfig --apply '...'` printed `{"MemoryHigh":"5153960755","MemoryMax":"6G"}`; every eval guard ran in that eval and none threw.
- The pre-commit hook passed in full on `7ee8dfa0c`: `Nix flake check passed!` (eval-only, all systems).
- Not run: a real restart under the new bound. A restart is an outage of the unit under autopsy and needs root; it was not attempted.

## 5. Not fixed

- Leg A, IO half: the cold journal read at BE/6 inside boot and deploy IO storms. On BFQ with many default-priority queues the unit's share was under 1.3 MB/s. Raising the IO class moves a 1% share to about 2%, so it is not a fix; the module's `ioTier.background` carries an explicit design comment and was left alone. The start timeout was left at upstream's 10 min on purpose: the unit is wanted by `multi-user.target`, and a longer notify start holds the boot transaction for longer. Filed upstream as LarsArtmann/media-atlas#2 (the read before READY) and #3 (SIGTERM not honoured during that window).
- Leg B: `GET /` failing under IO storms while the hub is up. The first dead attempt (session `70bd7e69`) read the upstream source and attributed it to a full read-model scan per plate request; that reading was repeated here before filing (LarsArtmann/media-atlas#1). It needs a change in `media-atlas` and a ruling on the open `[watch]` row for the 1 s response-time budget.
- Sibling, same family: the nightly `atlas poll-embeddings` unit, six of its last ten starts killed at the 10-min limit (LarsArtmann/media-atlas#4).
- The four filing drafts are in `docs/drafts/2026-11-29_media-atlas-*.md`.
- Expect the page again on a boot or deploy inside an IO storm until both legs are addressed.

## 6. How the earlier attempts died

The dead task's own two attempts (session `70bd7e69`, queue facts): claimed 09:19:46 and failed 09:49:47; claimed 10:19:49, released 10:58:45 with its effect unknown after the reboot, failed 11:28:46; dead-lettered 11:28:46. Both ended in `agent run cancelled (context deadline exceeded)` at about 30 minutes. Their reasoning (read from the session store) had reached the same two-leg picture and was still choosing between `GOMEMLIMIT`, a larger bound and an IO tier change when the wall hit. They edited nothing: no commit carries the dead task's footer, no commit between 11:18 and 11:55 on 11-28 touches a media-atlas path, and the tree was clean at 00:38.

The cut runs of this autopsy are the same wall, tracked by the queued row on the 30-minute context deadline (`docs/todo/pipeline.md`).

## Re-dispatch protocol (docs/CONTRIBUTING.md)

1. Footers and queue surfaces: the dead task left nothing to carry over. No row was edited by this autopsy.
2. Live spot-check: section 2.
3. Source §f sweep: the dead run wrote no report.
4. Footer: on `7ee8dfa0c` and on the commit that carries this report.
5. BLOCKED reasons: none on this item.

## §f Follow-ups

- §f.1 Verify the new bound at the first restart after the deploy (`memory.events` `high`, `memory.swap.peak`). Deliberately not harvested as a new row: the existing ready pair "media-atlas: pre-ready wait ... find what blocks READY" (`docs/todo/services.md` + `TODO_LIST.md`) already asks for a live start measurement, and this report is its newest evidence.
- §f.2 Leg B (the plate's per-request scan) is upstream work. Deliberately not harvested: the open `[watch]` row on the 1 s response-time budget already holds the owner decision, and a row to change another repository is not agent-actionable here.
- §f.3 The 30-minute wall on autopsy dispatches is already queued (`docs/todo/pipeline.md`, "Locate the ~30-minute context deadline").
