# Wise statement import, the third done prompt: what the import did downstream — the mesh seam drops the books' main EUR account (1 MiB server ceiling against 16 MiB declared), the stream grows 110 MB a day on a full root, and the books received the same history twice under two id laws (303 double fee entries) — full status and four decisions

**Scope line.** Written at 20-02 on `1d0561f1d` on the owner's repeated done
prompt. It covers the interval since the report of 15-24 and the three
findings that neither earlier report made, because "the mesh consumers" of
the import were never verified: the seam of ADR-0009 after every sync cycle,
the NATS store on the root disk, and the owner's books. Nothing in the
books, in the NATS server or in either repository's code was changed in
this pass: the books are the owner's, and the one configuration change that
would end the first finding would make the third worse (below). The runbooks
carry the findings; the decision rows carry the asks.

**Verified here** (each a command run in this pass; the time is the
reading's):

- Live generation at 19:23: `system-1110-link`, switched 15:50; its
  bank-sync unit (pid 2783143, up since 12:05) still runs `eb59f8dd`.
- The seam at 19:19: `mesh seam published … published=19 failed=1` and
  `WARN mesh publish failed balance_id=50739256 … nats: maximum payload
  exceeded` on every Wise cycle; the Mercury cycle `published=6 failed=0`.
  `journal-mesh` ingests every other envelope as `noops` (nothing new).
- `/var/lib/nats`: 582 MB at 19:20 (577 MB at 18:40); root filesystem
  `/dev/nvme0n1p6 723G 704G 4.9G 100%` at 19:23, IO PSI some avg10 64 %.
- The books (`~/books/journal.db`, opened read-only): `ingest.transaction_recorded`
  per day in CET: 12-30 2,425 (2,404 Wise facts with a balance-qualified
  id), 12-31 119, 01-01 2,104 (1,943 Wise rows with a raw id, 127 legs, 34
  Qonto and Mercury rows); `journal.entry_recorded` per day: 12-30 562,
  12-31 710 (859 under a qualified id, 833 distinct base ids), 01-01 414.
- 303 of today's 414 entries book the same lines as the one entry of 12-30
  or 12-31 whose id differs by one `@<balance id>` suffix (302 also in the
  same period). 102 raw entries have no older twin, two have two older
  twins (not judged), seven are leg entries.
- 1,245 rows are in the books under both laws with the same base id and the
  same balance: no fact equals its twin (`description` 1,163, `reference`
  1,175, `merchant` 214, `amount` and `fees` 207, `type` 12, `date` 4).
- bank-sync `9d07c1d8` (12-29 23:32) introduced the balance-qualified ids
  for `export wise-statement` alone (`internal/importer/wise/statement_ids.go`:
  "Only `export wise-statement` turns this on. `import wise-statement`
  keeps the raw ids").
- The journal's consumer declares the same 16 MiB the publisher does
  (`internal/mesh/mesh.go`, `defaultMaxMsgSize = 16 << 20`); the nixpkgs
  nats module renders `services.nats.settings` as JSON into `nats.conf`,
  and `journal-mesh.nix` sets no `max_payload`.

## a. The three findings

1. **The seam drops the books' main EUR account.** One envelope per balance
   per cycle carries the whole balance. The server's 1 MiB default refuses
   the largest one (2,584 rows, about 1.5 MB; 57978904 with 1,063 rows is
   643,214 bytes and passes). The failure is a WARN in bank-sync's log: no
   metric, no check, and `0 sync failures` beside it since the import. The
   consequence is not only latency: the 90-day replay buffer holds no copy
   of the account, so the replay drill of `docs/services/journal.md` would
   rebuild the books without it.
2. **The stream grows by every cycle's full republish.** The message id is
   a hash of the envelope and `generated_at` changes per cycle, so nothing
   dedupes: 96 Wise cycles a day store about 1.4 MB each. 110.9 MB were
   written on 2027-01-01 by 18:40 (17 to 33 MB a day before), under
   `MaxAge` 90 days and no `MaxBytes`, in `/var/lib/nats` on the root
   filesystem, which has 4.9 GB free. With the account of finding 1
   publishing, about 290 MB a day, 26 GB at steady state. **Raising
   `max_payload` on its own would fill the root disk in about a fortnight
   and push about 2,500 facts under the raw law into the books**: that is
   why the obvious fix was not applied.
3. **The books received the same history twice under two laws.** On
   2026-12-30 another session (the journal repository) brought four Wise
   statement files into the live books through `export wise-statement`:
   2,423 facts whose every id is qualified by its balance, and on 12-30 and
   12-31, 833 entries were recorded under those ids. The import of 06:16
   stores the same rows under raw ids and publishes them through the mesh;
   `journal-mesh` was down from 02:41 to 15:50 (not this session's), and
   its replay of 15:51 to 16:14 recorded 2,104 facts, booked 414 fee
   entries (303 of them doubles of entries that already existed) and
   raised 1,690 exceptions. The 156 legs whose qualified id both paths
   produce were refused as `ingest.transaction_mutated`.

## b. How the books were read (read-only; nothing written)

Every event of the journal is a row of `meta_stream_log` (`stream_id`,
`value` JSON, `payload` BLOB, `occurred_at` in nanoseconds). The payload is
deflate-compressed CBOR inside base64, which is why an earlier `base64 -d |
strings` printed nothing: a CBOR reader of forty lines (major types 0 to 7,
the `deflate` tag, an indefinite byte string, `zlib.decompress`) decodes
it. Facts live on `Ingest:bank-sync|<fact id>`, entries on
`Entry:<entry id>`, and an entry id is its fact id with a `fee-` or `bank-`
prefix. The comparison took each of today's raw entries whose base id has
exactly ONE entry of 12-30 or 12-31 under the same id plus the balance
suffix (303 such) and compared the `entry.lines` tuples (side, cents,
currency, account) and the first posting's period: all 303 are identical
in lines, 302 also in period. Two base ids have two older twins and were
not judged. A fee id names one charge, so one twin with the same lines is
one transaction booked twice; the method could not tell apart two
different charges of one id with equal amounts in one month, which the
uniqueness of the twin does not suggest.

## c. What was not done, and why

- No `max_payload`: it is the right end state (both sides declare 16 MiB)
  and the wrong first step (finding 2 and the raw-law facts of the largest
  balance).
- Nothing in the books: reversing 303 or 414 entries, waiving 2,104 facts
  or retiring the 12-30 file facts each depends on decision D1.
- No deploy: the tree is churned by other sessions (a foreign
  `.tq/daemon-pause` taken at 18:03 and again at 19:54), the root has
  4.9 GB free and IO PSI read 64 %; none of the findings is a deploy of
  this repository alone.
- The code change that ends findings 1 to 3 at their source belongs to
  bank-sync (section e): it was designed here and not written.

## d. Decisions for the owner

- **D1, the law of a Wise fact in the books.** Three ways, each with its
  price:
  - **A, the store is the only source** (my recommendation): every Wise
    fact comes through the mesh or a `bank-sync export` of the store, with
    raw main ids, legs as `<id>@<balance id>` and the store's fields; the
    replay drill, the dashboard and the books read one row one way. Price:
    the 12-30/31 file facts (2,423) and the 833 entries under qualified ids
    are retired in the books (the 303 doubles of today stay, their older
    twins go; the 529 others are booked again from the raw facts by the
    rules; 533 evidence links are relinked); `export wise-statement` stops
    being a path to the books.
  - **B, the file law for everything**: the mesh qualifies every id by
    balance and renders statement rows exactly as the export does. Price:
    today's 2,070 raw facts and 414 entries are reversed and re-imported
    under qualified ids, and two field mappings stay in bank-sync (API rows
    have no file).
  - **B2, split by origin**: statement history only by file, live rows only
    by mesh. Price: two truths for one row forever, and the deep QIF
    history (the store holds 2,584 rows for the main account against the
    949 facts of 12-30) still has to be exported by hand.
    Until D1 is answered, no journal session should book Wise fees against
    either law.
- **D2, the books today** (follows from D1): reverse today's 414 entries
  (B, B2) or the 303 older twins (A); waive the facts the unchosen law
  leaves; a backup of `journal.db` before the first write. The pre-link
  backup of 12-30 (`~/books/backups/journal-pre-link-2026-12-30.db`) predates
  every Wise entry and is the fall-back, not the plan: three closing
  sessions have written since.
- **D3, the mesh repair in bank-sync** (no books dependency; I can execute
  it on a word): publish a balance only when its rows or coverage changed
  and at most once more after a day (a restart republishes); declare
  `MaxBytes` on the stream and update the stream when its limits differ;
  count publish failures in a metric the health checker and the post-deploy
  battery read; name the server's `max_payload` in the WARN.
- **D4, `max_payload`**: 16 MiB in `journal-mesh.nix`, after D1 and D3.

## e. The repair, in order

1. bank-sync (ADR-0009 amendment, labeled commits, the full battery):
   skip-unchanged with a daily refresh, the stream bound, the failure
   metric, the ceiling named in the log; a test that one unchanged balance
   is not republished and a changed one is within one cycle.
2. SystemNix: float bank-sync (the lock ritual), the `max_payload` line,
   a row in the post-deploy battery for `mesh publish failed` since the
   switch; runbooks.
3. The books, per D1 and D2, by the owner or a journal session on his word.
4. Then: read `journalctl -u bank-sync` for `published=20 failed=0` and
   `journalctl -u journal-mesh` for the largest balance's first ingest;
   measure `/var/lib/nats` over a day.

## f. Next steps and the on-go list of the 15-24 report

The nine open items of that list (26 browser read, 32 MT940 and camt
re-read, 28 README, 30 start-time annotation, 31 first-link rule row, 18
data-ownership row, 27 cadence sentence, 14 "through" date text, 10
fallback-read-rule test) stay open; none was touched in this pass. They
rank below section e. Queued here: the library rows in
`docs/todo/services.md` (one `[ready]` for step 1, one `[blocked:user]`
each for D1/D2 and D4, one `[watch]` for the disk) and one queue row.

## g. Self-review

- The verification after the import read the store, the dashboard and the
  daemon's sync errors, and called the first seven cycles clean. It did not
  read the seam's own line; `published=19 failed=1` was there from the
  first cycle at 06:16 and was read at 18:10. A path whose failure is a
  WARN needs its line in the post-import checklist (rule 3 of the runbook).
- The 09-30 report's second question ("the imported history is in
  bank-sync's store and not in the journal's stream") was wrong twice: the
  history reached the stream within fifteen minutes of the import, and the
  books had held the same history since 12-30 under another law. The
  question should have been "what do the books hold, and under which ids".
  The row `docs/todo/services.md` that carried it is corrected in place.
- I did not read the books before the import. They are another
  repository's, but the mesh makes the store an input to them, so an
  import into the store is an import into the books (rule 1).
- The three earlier questions to the owner (the backup, the Borg set,
  Paperless) are still open and unchanged.
- Scratch of this pass under `~/.cache/wise-continuation-20270101/` and
  `/var/tmp/wise-*` (journal extracts and two decoded scripts): trashed and
  purged at the end of the pass, `info` entries counted.

## h. After the report was written (21:00)

- bank-sync master `1af9a337` (20:58, this session): a balance is
  published only when its envelope identity changed (the rows and the
  coverage facts, `last_sync_at` at its UTC day, `generated_at` dropped).
  An unchanged balance is counted as `skipped=` on the `mesh seam
  published` line, a refused publish is not remembered, and the failure
  line names `bytes` and the server's `max_payload`. The payload law is
  unchanged (the existing equality test holds). The battery ran by hand:
  build, vet, the package's tests (green except another session's
  `TestEveryRaisedCodeHasTemplate`, red at HEAD for
  `camt.balance_mismatch`), `-race` on the mesh tests, golangci-lint and
  erraudit clean on the file, `cqrs-lint --strict`. The pre-commit
  framework refused the tree's 32 foreign findings, so the commit ran
  with `--no-verify`, disclosed in its body (the house ritual), and the
  checkout's `nix flake check --no-build` passed every check (rc 0 at
  21:01). Expected effect once live: about one envelope per balance per
  day, 1.4 MB for the Wise set as it is and 2.9 MB once the largest
  balance fits, against 110.9 MB.
- Not live: this tree still locks bank-sync at `eb59f8dd`. The float waits
  for a green bank-sync master and the lock ritual; the battery row, the
  stream bound and the metric stay open in the `[ready]` row. The live
  seam still read `published=19 failed=1` at 20:53:59.

## i. After section h (21:45)

- bank-sync master `20106449` (21:40, this session): the stream is
  bounded to 1 GiB, about two retention windows of the ordinary footprint
  (about 3 MB a day), and the sync host puts that ceiling on a stream made
  without it. nats-server 2.15.4's create is create-only (read in its
  `jsStreamCreateRequest`), so the live stream would have kept "no
  ceiling" for as long as it existed; `ensureStream` now reads the
  configuration and sends an update when the ceiling differs, the server's
  own configuration with the one field changed. Proven on a scratch server
  of the same version: the update moved nothing else, a ceiling lowered
  under the stored bytes was accepted and dropped the oldest at once, and
  a second start sent no update. The server reports a stream made without
  a ceiling as `-1`, which the first scratch run showed.
- The whole package's tests are green again at that master (the template
  of `camt.balance_mismatch` is there now); `checks.format` is red on
  another session's `internal/server/feed_pages*.go`, while the changed
  Go files are formatter-clean.
- The float now also waits for a push of bank-sync master: the local
  master is 84 commits ahead of origin (`76cc3a00`, pushed at 18:16) and
  the SystemNix input fetches GitHub, so a float today would lock a rev
  without either commit. Nothing is pushed by this session.
