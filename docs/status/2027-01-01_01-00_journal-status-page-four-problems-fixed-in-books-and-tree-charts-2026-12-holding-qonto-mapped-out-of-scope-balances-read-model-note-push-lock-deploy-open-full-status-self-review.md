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

## g. Eighteen hours later (2027-01-01 18:40 to 21:10): live, declared, and the blocker fixed upstream

The session sat idle from 02:24 to 18:36 after the owner's answer, and the box
moved under it: 12 deploys were attempted in between; the 02:19 one (exit 3)
wrote generation 1108 at 02:43 with journal `44387972`, the first generation
to carry section b, the 11:58 one wrote 1109 at 12:06 (journal `3e303e78`),
and the generation of 15:49 (`system-1110`, journal `7d2c6775`, 09:30)
carries every commit of section b (corrected 2027-01-02 03:35: this said 14
attempts and named 1108 as the 11:58 generation). Nothing in section b is "open" any more.

- **Live, read from the running system at 18:52.** `journal status` prints
  `read models : settled (1 projection workers)` and no lag figure; the page
  over loopback (`GET /` on 8484, 200, 21,484 bytes) carries the Balance
  column, "Last sync day (UTC)", the hint beside each verdict, the note "A
  balance is covered only while …", and "Declared out of scope: 19 synced
  balance(s)"; it carries neither "synced but not in the books" nor
  "Projection settling". The status output goes to stderr (the first read of
  the evening grepped an empty stdout file).
- **The 19 are declared (19:05, the owner's ruling: all 19, each with its
  reason).** `source_mappings.bank_sync.out_of_scope` in `~/books/journal.yaml`
  names the 13 Wise and the 6 Qonto account ids with one reason each; no
  profile name is in it (Qonto and Wise are providers, which the tree may
  name). `journal doctor`: healthy, "28 coverage row(s), 9 mapped balance(s),
  0 synced but unmapped, 0 mapped but never synced, 19 declared out of
  scope". `journal-mesh` and `journal-serve` restarted at 19:09; the six
  envelopes since carry `skipped=` 4, 138, 241 and no `ingest.unmapped_balance`
  (18 in the 40 minutes before). Backup: `~/books/journal.yaml.bak-2027-01-01`.
- **The Wise statements sync again**: at 18:55 the Wise balances read
  "partial: statements prove only through 2026-12-30T23:00:00Z" (the owner
  passed the SCA approval during the day). "sync degraded" on six balances
  stays bank-sync's flag (the backfill error row in `docs/todo/upstream.md`);
  the two Qonto balances stay blind (frozen history, no watermark).
- **The §11 blocker of 01:29 is fixed at both ends.** The templ tag pin
  (`lib/indexer-package.nix`, measured `sha256-4ARBfw…`) was committed at
  01:55. crush-daily's `vendorHash.nix` had carried the templ SOURCE hash in
  the go-modules slot since 17:42 on 2026-12-31 (`7d7e81a`): measured twice
  17 hours apart, the module tree of that rev hashes `sha256-NxeVJQ…`. The
  owner approved the push; the proof build with the restored value built the
  module derivation and passed 24 package test lines, and `2904cc7` is on
  origin (18:39). The lock's `crush-daily` node floats to `2904cc73` in a
  detached worktree; only that node changed.
- **Not deployed.** The 18:22 deploy died at "nixosConfigurations.evo-x2
  evaluation failed" (another session's in-flight tree; the log prints the
  trace but not the message), and the evening runs inside an I/O storm (io
  PSI some 46 to 63 %, load 28 to 50), which the entry gates refuse. Whether
  the 11:58 deploy passed §11 with the crossed hash is not explained: its log
  reads "153 go-modules FOD(s) … 104 by prior receipt", and the module path
  of that derivation is not valid in the store now. At 21:10 the toplevel
  evaluates again (`58ab5f26b`, rc 0 after one rc 102 on tree churn) and the
  §11 leg alone passes on it: "158 go-modules FOD(s) of the closure verified
  (53 by deriver identity, 1 re-verified by check-mode rebuild, 104 by prior
  receipt)". What is left is the window: a guard trip at 20:49 and `sda` at
  97 % busy refuse the entry gates. The next deploy of anyone carries it.
- **The subagent for the link enrichment died on the first generation**
  (`Usage limit reached for 5 hour`, reset 04:06 CET; no provider switch was
  made, none dispatched since). It had left four half-edited files in its
  worktree; those were discarded with the worktree. The change was written in
  the evening instead, in the journal tree (`master`, unpushed at 21:10):
  `transfer_id` and `related_id` left the transaction content hash
  (`events_hash.go`), a pinned fact that learns one appends
  `ingest.transaction_linked` (`wiring_ingest.go`, `state_ingest.go`, the
  fold moved out of `state.go`), the `bank_facts` read model takes the event
  through the same handler as the first sighting (`readmodels_mesh.go`), and
  the payload decoder knows it (`readmodels_infra.go`). Fill-only, so a link
  once learned is never replaced and a stream grows at most once per field; a
  changed substance stays `ingest.transaction_mutated`. No upcaster: the
  ingest aggregate has no snapshot strategy (`WithSnapshotStrategy` appears
  nowhere in the repository), its state is folded from the stream's events at
  every command. `journal status` also prints the declared count now.
  Tests: `internal/app/transactions_link_enrichment_test.go` (four specs),
  the extended `ingest_out_of_scope_test.go`, the catalog count 22 in
  `entry_documents_test.go`; green on the main tree: `internal/cqrs` 7.6 s,
  `internal/server` 19.0 s, `internal/app` 11.3 s (749 of 750 specs, see the
  next bullet), the Bilanz, import, mesh, status and golden tests of
  `cmd/journal`. Law in `docs/conventions/kernel-laws.md`, two terms in
  `docs/DOMAIN_LANGUAGE.md`, the CHANGELOG block of 2027-01-01, the FEATURES
  row. It reaches the books with a push (the owner's word) and the next
  journal build.
- **A foreign spec hangs the whole `internal/app` suite** (from `ee3e1e14`,
  19:10, not this session's): the booking-order property of
  `results_currency_test.go` never returns. With it skipped the package
  passes in 11 s; alone it runs into a 6-minute timeout with and without this
  session's change. Row in the journal `TODO_LIST.md`.
