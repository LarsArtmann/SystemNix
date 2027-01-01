# The Wise statement archive is in bank-sync: 14 camt.053 and QIF files into 11 balances, 5,125 facts, the two approval-blocked profiles completed; the decoders, the leg law and the coverage guard landed upstream — full status a to g and self-review

**Scope line.** Written at 07-21 on `3289a39bc` on the owner's request (the
Wise statement download of 2026-12-31 "gets all superbly added to
bank-sync"; keep going until everything works). Covers one session from
2026-12-31 20:00 to 2027-01-01 07:20, cut several times by its length and
resumed. The download is the owner's file
`Download-20261231T200035Z-1-001.zip`: 16 ZIPs, five profiles, 135 files,
periods 2020-05-27 to 2026-12-30.

**Verified here** (each a command run this session; the time is the reading's):

- The live store before anything was written (06:02, read as the service
  user): 153 Wise rows in 1,853, no statement coverage on the eleven
  balances the download holds files for.
- The online backup of 2027-01-01 06:06 (232 s): `PRAGMA integrity_check`
  ok, 1,853 rows, schema 17.
- The dry run of the whole plan against the live store (06:12): 14 files,
  14 × rc 0, would import 5,125 facts, nothing written.
- The import (06:16:27 to 06:19:43): 14 × rc 0; the SQL reads at 06:20 and
  06:44 (per balance, coverage, the counts by provider); the camt
  reconciliation of every statement-only balance to the cent.
- The daemon's journal from 06:16 to 07:10: seven sync cycles over the
  imported balances (06:21:05 to 07:08:52), 0 `ERROR` lines; the row
  count of every imported balance, read at 06:44 and at 07:11, equals the
  import's (the first cycle re-served the transfer ledger of three
  balances, 17, 4 and 9 facts that were already present).
- The live server's own answer (07:27, `GET
  /api/v1/transactions?provider=wise&balanceID=<id>&limit=1` on the loopback
  port): the `total` of every imported balance equals its stored rows minus
  the fallback rows the read rule hides (175, 68, 54, 3, 195, 22, 12, 2566,
  951, 1063, 18): the dashboard's data path serves the import, and the
  server is the deployed binary.
- bank-sync's battery on its tree at `bf87af1e`: `GOEXPERIMENT=jsonv2 go
  vet ./...`, `golangci-lint run` (0 findings in the touched packages),
  `cqrs-lint --strict .`, `go test ./...`, `nix flake check --no-build`
  (rc 0, 06:28), `nix build .#default` (rc 0, 06:28).
- The rehearsal on a copy of the store (824 MB, 2026-12-31 23:40 to
  2027-01-01 02:30): three import passes, one sync cycle of each binary the
  daemon ran that night (`37b5feca`, `ab43834f`) against the imported copy.
- This tree's lock: `bank-sync` at `9b9dd6e8` (the daemon's commit
  `805f35192` of 01-01 03:36); the live generation 1108 still runs
  `ab43834f`.

**Not verified here:** the dashboard's pages in a browser (the JSON API
behind them was read instead, per balance: see above); the mesh consumers (the import publishes nothing, see g); the two
QIF-only accounts (see b); MT940 and PDF (refused by name, see c).

## Verdict in seven lines

1. Fourteen statement files (ten camt.053, four QIF) are in the live store
   of bank-sync: 5,125 new facts, 372 of them legs of multi-balance
   transactions; the Wise rows went from 153 to 5,278.
2. Eleven balances of three profiles are covered by statements: ten through
   2026-12-30, the NZD account through its last record (2025-05-10).
3. The two approval-blocked profiles are complete for the first time: their
   coverage watermark no longer yields to the fallback's `last_sync_at`.
4. The copy and the live store agree to the fact: every per-balance count of
   the import is the same number in both, and the QIF history of three
   accounts reported exactly its camt twin's entry count as already present.
5. bank-sync reads QIF and camt.053 since `9b9dd6e8`, keeps every leg,
   guards the coverage against `statement_coverage`, and refuses a Wise
   balance on `import camt053`; the code is upstream and committed, its
   documents with it (`bf87af1e`, `1b6fb2fa`).
6. Nothing is deployed for it: the live daemon of generation 1108 reads the
   rows without the new code (seven clean cycles), and the next deploy of
   anyone carries the lock's rev.
7. Not in the store: the two QIF-only accounts of one profile (108 records,
   no balance to import into) and the two profiles whose downloads are not
   in this ZIP set (see g).

## a) Fully done

1. **The decoders** (bank-sync `internal/importer/wise/statement_qif.go`,
   `statement_camt.go`, `statement_format.go`): the encoding is sniffed per
   file; QIF (`MM/DD/YYYY`, no currency, the balance's is taken), camt.053
   (BOOK entries only, TransferWise's id per entry, opening plus entries
   must equal closing, the booking instant at second precision, coverage
   through the period's end), and refusals with their own error codes: a
   pending entry, an entry without Wise's id, an unbalanced statement, a
   foreign namespace, a `DOCTYPE` or `ENTITY` envelope.
2. **One id law in every encoding**: the occurrence suffix of a reused Wise
   id (`#<day>#<cents>`, then `#n`) is computed from the statement rows too.
3. **The leg law**: a row whose id another balance holds is stored as
   `<id>@<balance id>` and counted in the summary (`stored as … legs`),
   where the importer dropped it before.
4. **The coverage guard**: `advanceCoverage` is guarded against
   `statement_coverage` and moves forward only; the result says whether it
   advanced and through which day.
5. **The Wise door is the only door**: `import camt053` refuses a Wise
   balance (`camt.wise_statement`), because its balance-qualified ids would
   land every Wise fact a second time.
6. **Tests** for all of the above in bank-sync, and the two CLI template
   gates green.
7. **The rehearsal** on a copy with the daemon's key: the import, a re-import
   as a no-op, and one sync cycle of each older binary the daemon ran.
8. **The production import** after the backup, the dry run, between two
   sync cycles, with the reads under Verified here.
9. **The archive of the download's 135 files** on the pool under the
   service's data directory (the runbook section names it).
10. **bank-sync's documents**: the runbook `docs/runbooks/wise-statements.md`,
    README, FEATURES, CHANGELOG, glossary, ADR-030 annotation, the gotchas,
    and the session's own status report; this tree's runbook section, the
    todo rows and this report.

| Balance   | Currency | Files                                   | Rows before | Rows after | Legs | Coverage after (UTC) |
| --------- | -------- | --------------------------------------- | ----------- | ---------- | ---- | -------------------- |
| 12708707  | EUR      | camt, 2020-05-27 to 2026-12-30          | 0           | 175        | 0    | 2026-12-30 23:00     |
| 12708708  | USD      | camt, same                              | 0           | 68         | 8    | 2026-12-30 23:00     |
| 56671268  | PLN      | camt, same                              | 0           | 54         | 8    | 2026-12-30 23:00     |
| 82704788  | CHF      | camt, same                              | 0           | 3          | 0    | 2026-12-30 23:00     |
| 108989341 | EUR      | camt, 2024-12-25 to 2026-12-30          | 10          | 204        | 36   | 2026-12-30 23:00     |
| 108989474 | PLN      | camt, same                              | 2           | 24         | 7    | 2026-12-30 23:00     |
| 108989445 | USD      | camt, same                              | 0           | 12         | 2    | 2026-12-30 23:00     |
| 50739256  | EUR      | camt 2026, QIF 2023-02-20 to 2026-12-30 | 19          | 2584       | 73   | 2026-12-30 23:00     |
| 50739434  | PLN      | camt 2026, QIF, same                    | 6           | 957        | 95   | 2026-12-30 23:00     |
| 57978904  | USD      | camt 2026, QIF, same                    | 0           | 1063       | 137  | 2026-12-30 23:00     |
| 118084224 | NZD      | QIF, same                               | 0           | 18         | 6    | 2025-05-10 00:00     |

No profile name, account number or payee of the download is written in
either repository; the balance ids and currencies above are the whole of it.

## b) Partially done

1. **Two QIF-only accounts of one profile** (a second EUR account with 22
   records of 2025 and a second USD account with 86 records of 2024 and
   2025): their QIF files are in the archive, the store holds no balance for
   them, and the importer never mints one. Not imported; the owner decides
   (g).
2. **Lint in bank-sync**: every finding in a file this session touched is
   fixed; 31 findings remain in files nobody of this session touched
   (`internal/bank/wise/*_test.go`, `work/liveledger/main.go`, single lines
   in six others).
3. **The history of the profile that syncs live**: its statements reach
   today through the daemon, but its rows before the daemon's first window
   are not in the store; its download is not in this ZIP set (g).

## c) Not started

1. **MT940**: refused by name. Every MT940 set of the download has a camt
   twin, and MT940 carries no Wise id on its `:61:` line. A decoder is owed
   only for a file that has no twin.
2. **The mesh**: the import publishes no `transactions.v1` envelope (the
   mesh is fed by the daemon's sync cycles), so the 5,125 facts are not in
   the journal's stream. A decision (g), harvested.
3. **A better text for the missing key**: a one-off write without
   `BANK_SYNC_SECURITY_ENCRYPTION_KEY` fails every file with `decode
   snapshot: unexpected EOF` or `cbor: … extraneous data`. Harvested.

## d) What I forgot, what went wrong, what was luck

1. **The first real import on the copy failed fourteen times** on the
   missing key, and I read it for a moment as a codec conflict between the
   importer's build and the deployed daemon. The dry run had passed because
   it reads no snapshot: a rehearsal that stops at the dry run proves
   nothing about the write. The rule is in bank-sync's gotchas now.
2. **The production import ran with a binary of the checkout, not of the
   deployed rev.** The deployed daemon (`ab43834f`) cannot read these
   files; the on-disk result had to be proven against it, which the sync
   cycles of both deployed binaries on the copy did, and the seven live
   cycles after the import did again.
3. **Another session deployed bank-sync twice during the rehearsal**
   (`37b5feca` to `ab43834f` at 02:40), so the compatibility proof was made
   twice. Cheap, and the second was the one that counted.
4. **The session was cut four times for its length.** Each resume had to
   re-derive what the summary had lost: the backup's exact name came back
   from a job report, the archive path and the per-balance counts from the
   files and the store. Nothing was cited from memory.
5. **The verification script's reconciliation line** reports a mismatch on
   the three QIF-extended balances (`stored rows in period` 1579 against
   1562 entries): expected, since the period also holds QIF rows the camt
   file does not carry. A reader who does not know that would call it a
   defect.
6. **Luck**: the import ended 06:19:43 and the daemon's cycle began
   06:21:05, a gap of 82 s that was timed but could have been lost to a
   slower file; the store's busy timeout would have serialized the two
   writers, and the copy's concurrent cycles said so, but it was never
   proven on the live store.

## e) What we should improve

1. `import wise-statement` could take a directory and a balance map, so an
   archive of fourteen files is one command instead of a session's shell.
2. A verification that reconciles a statement file against the stored rows
   (movement and entry count) belongs beside the importer as a command, not
   as a session's Python.
3. The store should name a missing key as a missing key (c3).
4. `sync_states.total_transactions` is the last cycle's count, not a total;
   `bank-sync status` prints it as "Total Transactions" (175 after the
   import, 0 after the next cycle).
5. The rehearsal's copy of the store (824 MB) and the extracted statements
   lived under `/var/tmp` and `~/.cache` for seven hours; both are trashed
   and purged at the end of this session, and a future rehearsal should
   plan its purge as a step.

## f) Things to get done next

Each follow-up is either harvested (name of the row) or recorded here as
deliberately not harvested (reason).

1. Harvested — `docs/todo/services.md` (three decision rows): the remainder
   of the archive (the two QIF-only accounts, the two missing downloads);
   the imported history and the journal's stream; where the statements and
   the store are kept durably (the statement PDFs, the offsite set).
2. Harvested — `docs/todo/upstream.md` and `TODO_LIST.md`: bank-sync names a
   missing encryption key on a one-off write.
3. Closed — `docs/todo/upstream.md` and `TODO_LIST.md`: "Wise corpus import",
   whose statement half this session did; its XLS half is the open row
   "Import the Wise XLS activity exports", its PDF half the new decision row.
4. Not harvested: the lock needs no float (`9b9dd6e8` carries the code; the
   two later commits are a lint fix and documents) and no deploy is owed by
   this session (the next deploy of anyone carries it).
5. Not harvested: the thirty-one lint findings in bank-sync belong to the
   owners of those files (the row is in bank-sync's own status report).

## g) Questions I cannot answer myself

1. **The journal:** the imported history (2020 to 2026, three profiles, of
   which the books map two) is in bank-sync and not in the journal's
   stream. Should statement imports publish `transactions.v1` envelopes for
   the balances the books map, should the journal ingest the history another
   way, or do the books start at a date?
2. **The two QIF-only accounts** (22 and 86 records): closed accounts whose
   history belongs to one of the existing balances, or two balances of
   their own?
3. **The two profiles whose downloads are missing:** export and import them
   the same way, or leave the one that syncs live to the daemon and the
   empty one alone?
4. **The statement PDFs:** into Paperless the way the Qonto statements went,
   or is the pool archive enough? And **the store's offsite copy:**
   `/mnt/pool/services/bank-sync` is in the pool's snapshot set and in no
   offsite set (the Borg job's path list does not name it, and no job copies
   it under `/mnt/pool/backups`); it is rebuildable from Wise, the Qonto
   corpus and this archive — should it join the offsite set anyway?

## Self-review

- Every number above was read this session from the store, the import log,
  the daemon's journal or git; none is an estimate. The counts of the copy
  and of the live store were read separately and agree.
- The statement coverage is written in UTC; the table says so, because
  `2026-12-30 23:00` UTC is midnight 2027-01-01 in the statements' own
  offset.
- The balance ids are the only identifiers of the download in this tree; no
  profile name, account number or payee is in either repository, and the
  transcripts of the cut sessions are not copied anywhere.
- What this report does not know: how the dashboard's pages render the
  imported rows (never opened in a browser; the API behind them answered
  the expected total for each of the eleven balances), and whether the two
  QIF-only accounts matter to the books.
