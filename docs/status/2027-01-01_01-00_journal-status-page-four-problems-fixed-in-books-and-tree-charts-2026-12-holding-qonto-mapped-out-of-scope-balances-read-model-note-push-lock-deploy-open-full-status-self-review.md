# The Status page's four problems are fixed in the books and in the journal tree: charts at 2026-12, the Holding's second bank account mapped with its 117 facts, balances declarable out of scope, a read-model note in place of the lag figure; push, lock bump and deploy are open

**Scope line.** Written at 01-00 on `aced8d15` of the journal repository and
`ecda823e4` of this one, on the owner's request ("review and fix all journal
problems!" with a paste of the Hauptbuch Status page, then "GET EVERYTHING
THAT MATTERS DONE! You are the manager, not the worker"). Covers one session,
2026-12-31 21:30 to 2027-01-01 01-00, cut by compactions; the manager ran the
live-books steps and the tests, subagents on the z.ai pool wrote six of the
code items (two died at the pool's five-hour limit at 22:27 and their edits
were finished here).

**Verified here** (each a command run this session; the time is the reading's):

- Live books, `journal status` and `journal doctor` after the imports (22:05
  to 22:10): 1245 entries (2494 postings), 3540 bank facts (1216 matched,
  2324 parked as exceptions, 0 pending proposal, 0 unexplained), open
  exceptions 2324; the coverage block names 28 rows, 9 mapped balances, 19
  synced but unmapped, 0 mapped but never synced; `doctor` prints no warning
  (the mapping warning of the pasted page is gone).
- The trial balance of each entity is identical before and after the chart
  import (`journal trial-balance` into `~/.cache/journal-review/tb-*.txt`,
  compared with `diff`); the charts in `~/books` are the repository's
  `examples/chart-*.yaml`, version `2026-12`, 50 and 39 accounts.
- `bank-sync import` of the Holding's Qonto export: "117 facts, 117 imported,
  0 failures"; `journal reconcile`: "0 auto-book, 0 propose, 117 exception,
  0 skip, 0 waived, 2207 standing".
- `journal-serve.service` active since 22:10:13, `journal-mesh.service`
  restarted 22:09, both `active` (`systemctl show -p ActiveState -p
  ExecMainStartTimestamp`).
- The journal packages after the last edit (00:50): `GOEXPERIMENT=jsonv2 go
  test ./internal/app/ ./internal/server/ ./internal/config/ ./internal/cqrs/
  -count=1` → `ok` four times; `go test ./cmd/journal/ -run 'Mesh|…'` ok;
  `go build ./...` rc 0; `gofmt -l internal/ cmd/` prints nothing.
- `nix build --no-link .#checks.x86_64-linux.bank-sync-legal-entities` through
  a transient unit: rc 0 (`~/.cache/journal-review/legal-entities-check.txt`).
- The live generation is `system-1107` from `4acd53062` (20:40), whose lock
  names journal `b53c9b3e`: the binary on the host predates every line of this
  session. Three deploys of other sessions between 00:19 and 00:46 did not
  switch (one blocked by a failing battery, two refused by the entry gates).
- journal `master` is 7 commits ahead of `origin/master` at 01-15 (another
  session pushed up to `cf7adbce` at 00:57, which carries every line of this
  session except the Bilanz test alignment of section c.6); nothing was
  pushed from this session.
- `GOEXPERIMENT=jsonv2 go test ./cmd/journal/ -count=1` → `ok` at 01:14, after
  the alignment of section c.6.

## a. What the pasted page said, and what was done

| Problem on the page                                                                                                  | Cause, as read                                                                                                                                            | Done                                                                                                                                                                                                                                           |
| -------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Mapping warning: chart version `2026-11` against books `2026-12`, accounts missing                                   | The books held an older import than the repository's examples                                                                                             | Charts imported into `~/books` (backup `backups/journal-pre-chart-2026-12-31.db`); warning gone                                                                                                                                                |
| "19 synced balances not in the books"                                                                                | bank-sync syncs balances the books do not map; every mesh cycle rejected their rows (66 `ingest.unmapped_balance` failures per cycle)                     | The one in-scope balance among them (the Holding's second German bank account) mapped in `~/books/journal.yaml` and its 117 facts imported; the 19 others are declarable since tonight (`source_mappings.bank_sync.out_of_scope`, id → reason) |
| Coverage column read "blind: statements never synced" on every row, and the page did not say which balance a row was | The table showed books accounts only; 7 Wise balances wait on the SCA approval at Wise, the Qonto ones are frozen CSV history with no statement watermark | The table names each row's balance, the reason of its verdict and the UTC day of its last sync (in tree, not deployed); the data state is the owner's (section c)                                                                              |
| "Projection settling: lag 2.6 s" on an idle kernel                                                                   | The lag was the time since the last processed event, so it grew on every idle box                                                                         | A read-model note replaces it: workers, draining, each failed worker with its error (in tree, not deployed)                                                                                                                                    |

## b. The code (journal repository, all in `master`, unpushed)

- `internal/config`: `out_of_scope` on `source_mappings.bank_sync`, two
  validation codes (`config.bank_sync_scope_conflict`: mapped and out of scope
  at once; `config.bank_sync_out_of_scope_reason`: blank reason).
- `internal/app/ingest.go`: rows of a declared balance are skipped and counted
  (`skipped`), their coverage watermark still recorded (the only way to tell a
  synced balance from a stale declaration); failures carry their balance.
- `internal/app/doctor_balance_mapping.go`: declared balances are neither
  unmapped nor a gap; a declared balance that never synced is a warning.
- `internal/app/status.go` (+ `status_coverage.go`, `status_format.go`),
  `settle.go`, `internal/cqrs/catchup_wait.go`: `ReadModels` state
  (workers, draining, failed) in the snapshot; `OutOfScopeBalances`.
- `internal/server`: `views_coverage_rows.go` (the seven columns and the
  verdict hints), `status.templ`, `lists.templ`, `golden-status.html`
  refreshed; three other goldens keep their committed bytes (their pages did
  not change; a refresh rewrites only the CSRF token).
- `cmd/journal/mesh.go`: `mesh rows rejected` names balances, deduplicated.
- `internal/app/export_trialbalance.go`: names are cut on rune boundaries.
- `status.go` (465 lines) and `ingest.go` (412) were split at their seams
  after the file-size check named them: 271, 126, 83 and 312, 108 lines.

The BuildFlow gate of the repository is red for reasons that predate this
session (`buildflow --build-mode fast`: docs-gates red on three gates, 22
files over 350 lines, AGENTS.md at 236 lines over its 220 budget, a `vulnix`
tool failure); no finding names a file of this session.

## c. Open, and whose

1. **Push, lock and deploy.** Every line of this session is on origin up to
   `cf7adbce` (pushed by another session at 00:57) except the Bilanz test
   alignment of item 6; the lock of this repository names `33c05c92` (21:28,
   before the fixes) and the host runs `b53c9b3e`. The lock must not float
   before that commit (`14778e7e`) is on origin: the journal package runs
   `go test` on `cmd/journal` in its nix build (`enableCheck` of
   go-nix-helpers, true by default), and at `cf7adbce` that test is red. A
   float to `cf7adbce` was done once in a detached worktree and dropped again
   for that reason. Then: `nix flake update journal` in a detached worktree,
   a deploy when the gates allow, and read the Status page.
2. **Declare the 19.** The live `~/books/journal.yaml` must not carry
   `out_of_scope` before the deploy (the running parser refuses the key).
   Whether all 19 belong there is the owner's ruling: six belong to the
   profile bank-sync names after its provider.
3. **The Wise approval.** The seven mapped Wise balances stay blind until the
   SCA approval at Wise lets bank-sync sync statements.
4. **Frozen history has no watermark.** bank-sync exports no
   `statement_coverage` for the Qonto CSV history; the books' two Qonto
   balances can be covered only when bank-sync exports the last statement's
   date for them.
5. **28 Wise facts rejected every mesh cycle** (`ingest.transaction_mutated`):
   pinned before bank-sync filled `transfer_id` in; every money field is
   identical. A design decision in the journal repository (re-pin path, or
   the field leaves the content hash).
6. **A red test, aligned here.** `TestBilanzCompositeWritesArtifactsAndExitsTwoOnTheStandin`
   passed at `b0d9ab54` and failed from `4a70db09` (23:43), where another
   session's fiscal equity law landed (journal `AGENTS.md`: the A.V is
   synthesized from the descriptor the chart tree carries, `STRUCT.NO_EQUITY`
   fires only without one); a probe showed the stand-in books exiting 0 with
   no findings. The test now pins that outcome and refuses a
   `STRUCT.NO_EQUITY` on a sheet with a descriptor
   (`TestBilanzCompositeWritesArtifactsOnTheStandin`, `14778e7e`); the first
   bisect of the evening was misjudged because its predicate counted a build
   failure as a test failure.

## d. This repository

- `modules/nixos/services/bank-sync.nix`: `legalEntities` lists the Holding's
  second balance id (`26d8e513c`); from the deploy that carries it `/banks`
  shows that account under the holding instead of `Unassigned`.
- [docs/services/journal.md](../services/journal.md): the nine in-scope
  mappings, the charts at `2026-12`, the new bullet of 2026-12-31
  (`8c2b502b8`); [docs/services/bank-sync.md](../services/bank-sync.md): the
  `Unassigned` count from that deploy (`97f9a0eec`).

## e. Lessons

- A subagent that dies at the pool's limit leaves a half-edit that the daemon
  commits within minutes: the first bisect of the evening was misjudged for
  that reason (a predicate that counts a build failure as a test failure
  names the commit that broke the build, not the test).
- Three goldens whose pages did not change differed from their committed
  bytes only in the CSRF token: a golden refresh is read per file before it
  is kept.
- A parallel session edits `TODO_LIST.md` every few minutes; an exact-anchor
  replace in a script lands where the edit tool's staleness check refuses.

## f. Self-review

- Every number above was read this session; the live figures are from 22:05
  to 22:10 and will have moved with the mesh cycles since.
- Not proven: the Status page in a browser (the binary that renders it is not
  deployed; the goldens and the package tests stand in), and the behaviour of
  a declared balance on the live mesh (covered by `ingest_out_of_scope_test.go`
  and the config tests only).
- The row of `docs/todo/services.md` that asked for the Holding's Qonto
  balance is closed below; five rows were added (section c), none `[ready]`.
