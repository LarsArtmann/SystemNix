# 2026-11-30 07:05 — CI runner cache cap LIVE via a stopgap timer, unit sandbox proven, two upstream pushes block the deploy. Status and self-review

**Scope.** One session, resumed on the owner's "fix it all properly" (05:48-07:05 CET), continuing the
02:01 report. Tree: HEAD `e20de8f94` plus this session's later commits. Boot `854ac6dc`, running generation
`system-1036`.

## What is live now

- **The 50 GiB cap on `/mnt/buildcache/ci-runner-cache` is enforced**, by a transient timer:
  `forgejo-runner-cache-trim-stopgap.timer`, `*-*-* 06,18:00:00`, `Persistent=yes`. It runs the BUILT unit
  wrapper (store path `2iil6cgh4…-unit-script-forgejo-runner-evo--x2dx2-cache-trim-start`, pinned by the GC
  root `~/.cache/buildcache-fixall/trim-unit`) inside the same sandbox as the in-tree unit (root, oneshot,
  `CapabilityBoundingSet=cap_dac_override cap_fowner`, `ProtectHome=yes`, `ProtectSystem=full`,
  `ReadWritePaths` = cache tree + textfile dir, `MemoryHigh=2G`, `MemoryMax=4G`, nice 10, IO idle).
  First service run (started by hand as the timer would, 06:43:45): `Result=success`, 7.0 s,
  "within cap: 40.53 GiB <= 50.00 GiB", 214 MB peak. Next timer fire 18:00.
  It is transient: gone at the next reboot. The deployed unit replaces it.
- **Cache tree at 06:07:** 40.53 GiB, 355,864 files (was 94.19 GiB before the 02:01 trim; hub runs added
  0.53 GiB since). Disk `/mnt/buildcache` 170G used, 82 %.
- **Node exporter serves it** (read at 127.0.0.1:9400, 06:0x): `ci_runner_cache_bytes`,
  `ci_runner_cache_limit_bytes`, `ci_runner_cache_over_limit`, `ci_runner_cache_trim_time_seconds`.
- **Gatus check "Filesystem/CI Runner Cache Cap"** (in tree, not deployed): 6 h interval, fails when
  `ci_runner_cache_over_limit 1`. A failed run alerts through the unit's `OnFailure`.

## Unit sandbox proof (the open item of the 02:01 report)

Three runs in a `systemd-run` transient unit with the evaluated `serviceConfig` of the real unit:

| Run                               | Result                                                                                  |
| --------------------------------- | --------------------------------------------------------------------------------------- |
| real, cap 50 GiB                  | rc 0 in 33 s, 491 MB peak; prom file and `/run/forgejo-runner-cache-trim.lock` written  |
| cap 30 GiB with floor above cap   | rc 1, `ERROR: target (42949672960) must be below the limit (32212254720)`               |
| dry run, cap 30 GiB, floor 20 GiB | rc 0 in 11 s, 297 MB peak; plan evicts 49,068 gocache files, 20.53 GiB, nothing deleted |

Peak memory 0.3-0.5 GB at 356k files against a 1G ceiling, with 1.3M inodes seen on this tree: raised to
`MemoryHigh = 2G`, `MemoryMax = 4G` (`forgejo.nix`). The first version of that edit (1G/4G) failed the
memory-watermark audit and broke every evo-x2 eval in HEAD for about 8 minutes; fixed, eval green.

## The deploy is blocked upstream, twice

Frozen-worktree keep-going build of HEAD `53d96e625` (06:04-06:38), 13 failed derivations, two roots:

1. `dnsblockd-38e6802`: `query_log_page_templ.go:15:2: templ redeclared`. Same defect as at `1bdb26e`
   (the 21:58 report's diagnosis). The kept build dir shows the regenerated file with
   `import "github.com/a-h/templ"` three times. Fix applied in the local dnsblockd checkout: the import
   line dropped from `query_log_page.templ`, `_templ.go` regenerated with the pinned 0.3.1100 generator
   plus goimports; `go build ./cmd/dnsblockd` and `go vet ./internal/server/views/` pass. NOT pushed
   (checkout is 9 commits ahead of origin).
2. `atlas-474be56`: `internal/domain` fails `TestScenario_IngestLifecycle` and
   `TestPullTwice_MetadataAndEmbeddingIsNoOp` (expectation wants an empty `EmbeddingHash`). The local
   media-atlas checkout is 51 commits ahead of origin and its tests already expect the hash;
   `go test ./internal/domain/` passes there. NOT pushed.

Fixed in this repo: `subvol-backup-freshness.sh` (two `ls -1 | …` shapes that failed the wrapper's
shellcheck; now `find`, its own fixture passes) and `pkgs.findutils` added to its `runtimeInputs`.
`flake.lock`: dnsblockd floated `1bdb26e9` -> `38e68025` (no help, same defect at the later rev).

## Root disk

- `/` 538G -> 509G used (79 % -> 75 %): `~/.cache/.Trash-1000` purged of entries older than 2 h
  (305 entries, 31 GiB; the 21 left are other sessions' last-hour entries, 3G).
- Trashed: `~/.cache/go-tmp` (14G, writers now use `/mnt/buildcache/go-tmp`), `crush-flagtest` (9G,
  11-28), `ds-gate` (4.9G, 11-02), `fio-eval-root.bin` (4G, 08-31). They sit in the trash dir.
- Left alone on purpose: `~/.local/share/Trash` (46G, meeting recordings, owner's), `crm-diag` (15G,
  modified 06:17 by an active session), `healthcheck` (4.2G, 11-29).

## Harvest

Done: 2 ticked rows (queue + library pair, superseded by the reversal), 1 rewritten, 3 appended to
`storage.md`, 2 to `services.md`, 1 to `upstream.md`, updates on the dnsblockd and pipeline rows. No new
queue row (every item is blocked on a push or an owner decision).

## Self-review

- Wrong when first done: the 1G/4G memory edit went into HEAD through the daemon commit before any eval;
  the watermark audit caught it. Rule already in AGENTS.md (eval in a throwaway worktree first); not followed.
- The Gatus alert text first carried a backslash; the gatus-alert-text-audit caught it at eval.
- Three failed attempts arming the stopgap (wrong wrapper path twice, `ProtectHome` hid `/home` on the
  third: 203/EXEC). A `systemctl start` of the armed unit is what proved it; the timer's own `LAST`
  stamp was a leftover from an earlier arm and proved nothing.
- `nix build <drv>` no-op trap hit once more (rc 0, empty log) before `nix-store --realise` was used.
- Not done: the deploy; the real unit's first timer run; CV buildcache exemptions and stale CV docs;
  the 14 repos' uncommitted cache fixes (no commit without a word); `swap-to-buildcache.sh` (no boot on
  generation >= 1036 yet).

## Follow-ups

| Item                                                                     | Where                                                        |
| ------------------------------------------------------------------------ | ------------------------------------------------------------ |
| Push dnsblockd + media-atlas, float the lock, deploy, retire the stopgap | `docs/todo/upstream.md`, `docs/todo/services.md`             |
| go-build size cap; CI sharing the standard caches                        | `docs/todo/storage.md`, `docs/todo/services.md` `[decision]` |
| Samsung Go subvols, cutover script, two trash dirs, m365fix, ojev-lab    | `docs/todo/storage.md`                                       |
| runtimeInputs audit                                                      | `docs/todo/pipeline.md` (row updated)                        |

## Evidence

- `~/.cache/buildcache-fixall/`: `build.log` (frozen toplevel, rc 1), `dns.log`, `keep.log`, `sc.json`
  (evaluated serviceConfig), `sandbox-{0,1}.out`, `stopgap.sh`, `harvest.py`.
- `journalctl -u forgejo-runner-cache-trim-stopgap.service`, `trim-sandbox-0.service`, `trim-sandbox-1.service`.
