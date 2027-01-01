# Wise statement archive import, the second done prompt: the code is live since generation 1109 and holds; what was forgotten since the morning, the mistakes of landing the first report, thirty-seven next steps and three questions — full status a to g and self-review

**Scope line.** Written at 15-24 on `efe993436` on the owner's repeated done
prompt ("What did you forget? What could you have done better? What could
you still improve?"), five hours and fifty minutes after the first one. It
covers the same session (the evening of 2026-12-31 to now) and the interval
since the report of 09-30, which stays the record of the import itself; this
one is the second pass: what changed in between, what the first pass still
missed, and what the landing of that first report itself went through.

**Verified here** (each a command run this session; the time is the reading's):

- The live generation at 15:18: `system-1109-link`, switched by another
  session's deploy at 12:05; its `bank-sync.service` runs bank-sync
  `eb59f8dd`, and `git merge-base --is-ancestor` puts `9b9dd6e8` (the
  decoders) and `1b6fb2fa` (the documents) among its ancestors.
- The daemon since that restart: 22 sync cycles, 0 errors in any sync; 68
  cycles since the import of 06:16 with 4 `ERROR` lines in total, all four
  `dashboard query` of one id in three spellings (below).
- The store at 15:19: Wise 5,278 rows, Qonto 1,080, Mercury 623 (three live
  rows more than at 09:28); statement coverage unchanged under the new
  binary — 2026-12-30 on the ten camt balances, 2025-05-10 on the NZD
  account.
- The four errors, read in full: `storage.transaction_not_found` for
  `transfer-454392752` (15:11:07 and 15:13:43), for `T` (15:12:57) and for
  `transfer-454392752#2022-07-15` (15:13:43). The store holds that transfer
  as `TRANSFER-454392752` (uppercase) on balance 28331642, dated 2022-07-14:
  a balance outside the import, in the profile that syncs live. Who sent
  the four lookups was not read.
- This tree at 15:17: `efe993436`; pending edits of other sessions in
  `flake.lock`, `lib/lars-packages.nix` and
  `modules/nixos/services/_journal-package.nix` (untouched).
- The purge of the last scratch directory (15:22): the staging copies and
  logs of the first report, trashed and purged, `info` entries left 0.

**Not verified here:** the dashboard's pages in a browser (still); the mesh
consumers; that every MT940 set of the download has a camt twin (read on
2026-12-31, not re-read); who made the four lookups; the exact start time of
the session.

## Verdict in seven lines

1. Nothing of the import changed since the morning: 14 files, 11 balances,
   5,125 facts, Wise rows 153 → 5,278, coverage through 2026-12-30 on ten
   balances.
2. What changed is the deployment: generation 1109 (12:05) runs bank-sync
   `eb59f8dd`, which carries the decoders, the leg law and the coverage
   guard; 22 cycles of that binary later the coverage has not moved.
3. The first done-prompt report (09-30) landed with an addendum and three
   more slips of my own; the runbook and the CHANGELOG said "live from the
   next deploy" until this report corrected them.
4. Four `dashboard query` errors at 15:11 are lookups of one transfer id in
   three spellings that the store does not hold (lowercase, a single letter,
   a date-only suffix); the id itself is there, uppercase, on a balance
   outside the import.
5. Still open and the owner's: the two QIF-only accounts, the two missing
   downloads, the journal's stream, the PDFs, the offsite set.
6. Still open and mine: the browser, a data-ownership row, a
   coverage-freshness check, a README in the archive directory.
7. The scratch of the session is gone from every disk I wrote to; the
   813 MB pre-import backup stays beside the store until the owner trashes it.

## a) Fully done

1. The import and everything the 09-30 report lists under a): decoders,
   id law, leg law, coverage guard, the Wise refusal of `import camt053`,
   tests, the rehearsal, the production import after a backup, the archive
   of the 135 files on the pool, the documents of both repositories, the
   cleanup of the rehearsal copy and the statement scratch.
2. **Since the morning**: the deploy of the code by another session's
   switch (generation 1109) and its proof — ancestry of the deployed rev,
   22 clean cycles, coverage and row counts read back under the new binary.
3. The first done-prompt report with its index row, the second-instance note
   on the open whitespace-leg row (library and queue) and the `trash-rm`
   lesson in `AGENTS.md` (`82be05e5d`), its addendum (`27e1c56da`).
4. This report, its index row, and two stale sentences corrected in the
   same commit: the runbook section and the CHANGELOG entry now say the
   code is live since generation 1109.
5. The last scratch directory (staging copies and logs, no financial data)
   trashed and purged.

## b) Partially done

1. **The dashboard**: its JSON API was read per balance at 07:27; its pages
   are still unopened in a browser; the four lookups of 15:11 show somebody
   using it on an id in spellings the store does not hold.
2. **The durability of the store and the archive**: read, written down,
   one decision row; not decided.
3. **Lint in bank-sync**: 31 findings remain in files this session did not
   touch.
4. **The verification tooling**: the reconciliation of a statement file
   against the store exists as prose (SQL and an API probe in the runbook),
   not as a command.
5. **The archive**: 14 statement files in; two QIF files (two accounts, 108
   records) not, for want of a balance.

## c) Not started

1. The browser read of `/banks` and of a transaction list of an imported
   balance.
2. MT940 and PDF decoders (refused by name; owed only by a file without a
   camt twin).
3. The mesh envelopes for statement imports.
4. The batch import (`--dir`, `--map`), the `--verify` command, `--backup`
   before a write, the missing-key text (a ready row).
5. This tree: a `docs/agents/data-ownership.md` row for the store and the
   archive; a coverage-freshness leg in the battery or Gatus; a README
   inside the archive directory on the pool.
6. An annotation of the two earlier reports' start time ("20:00"; the
   download's name says 21:00:35 CET).
7. The two missing downloads and the two QIF-only accounts (owner).

## d) TOTALLY FUCKED UP — what I forgot, what went wrong, what was luck

**Of the import (the 09-30 report's list, unchanged):**

1. The first real import on the copy failed fourteen times on the missing
   encryption key, read for a moment as a codec conflict.
2. Commit `bf323d906` swept another session's unstaged paragraph of the
   runbook (the hook's whitespace leg; my dirty-tree read two minutes old).
3. The bank-sync code and documents ride in heuristic daemon commits
   (`fe14670c..bf87af1e`); my labeled commit `1b6fb2fa` holds the status
   report alone.
4. `trash-rm` with the full original path purged nothing, twice, printing
   rc 0 (a relative `Path=` on a subvolume mount); caught by counting.
5. The rehearsal copy of the production store lived ten hours without an
   expiry.
6. The archive was copied to the pool before I read where backups go.
7. Two claims were nearly written unverified ("every balance `new=0`",
   "none of the Wise PDFs is in Paperless").
8. The dashboard was never opened in a browser.

**Since the morning — what the first done-prompt report still missed:**

9. **The first report was written before the lease was taken**, so the
   daemon committed it as a heuristic blob (`939121dcc`, 09:34:26) and my
   labeled commit `82be05e5d` carries only its four companions. The lesson
   of 07:21 (lease first, then write) was one report old and I did the
   order wrong again.
10. **The deadman of the addendum's lease was armed after the command had
    started**, not before it: had the session been cut in those two
    minutes, the marker would have stalled the repository's history until
    somebody read `.tq/`.
11. **Three slips while landing that report**, each caught by a check and
    recorded in its addendum (d16 there): a wrapper that copied its
    before-file after the edit, an index link with a double slash, a queue
    row whose appended source tripped the todo gate's first-link rule.
12. **Two sentences of mine went stale within six hours** and I did not
    think of them when the deploy switched: the runbook section and the
    CHANGELOG entry said the code was "live from the next deploy" while
    generation 1109 carried it from 12:05. A claim with a time fuse ("from
    the next deploy") gets a re-read at the event it waits for.
13. **The four `dashboard query` errors were six minutes old when this
    prompt came** and I would not have read them without it: my last read
    of the daemon was at 09:28. A one-off write deserves one more look at
    the next deploy's first cycles, and the deploy happened without me.
14. **The start time of the two earlier reports is wrong by an hour** (the
    download is 20:00:35 UTC, the session began after it) and I left it
    standing: reports are snapshots, but a known wrong sentence deserves an
    annotation, and none was written.
15. **The claim "every MT940 set has a camt twin" is a memory of a night's
    reading**: the statements that would settle it in a minute sit on the
    pool as the service user, and I have not re-read them since the scratch
    was purged.
16. **The todo gate's first-link rule** (a row that names a second library
    in its prose is checked against the first one) turned a correct
    annotation into a DRIFT warning; I reworded my row and queued nothing
    about the rule.
17. **The verification scripts are gone**: `verify.py` and `pairs.py` were
    purged with the rehearsal directory, and with them the only executable
    form of the reconciliation; the runbook has the SQL and the API probe,
    not the per-file comparison.
18. **Luck, again**: the import ran 82 s before a daemon cycle and the code
    reached production through another session's deploy, not through
    anything I scheduled; had that deploy been refused, the runbook's
    "live from the next deploy" would have aged further unnoticed.
19. **The runbook carried another session's pending hunks** (fifteen lines at
    its Qonto section, uncommitted) when I was about to stage my two-line
    correction of it; the diff stat, not the status line, said so. The commit
    was built in a detached worktree from my hunk alone, and their lines wait
    in the shared tree for their own commit.

## e) WHAT WE SHOULD IMPROVE

1. **bank-sync, the import as a product**: `import wise-statement --dir
   <archive> --map <file>`, `--verify <file>` (the reconciliation as a
   command), `--backup` before any write against the live store, a missing
   key named as a missing key.
2. **bank-sync, the id lookup**: four not-found answers to one transfer in
   three spellings in three minutes say the dashboard's lookup is exact
   (case and suffix); a case-insensitive match, or a search that finds
   `TRANSFER-454392752` for `transfer-454392752`, would have answered three
   of the four. Not mine, and worth a question to its owner.
3. **bank-sync, naming**: `total_transactions` is the last cycle's count;
   `sync diff preview new=0` beside `balance synced new=17` is two
   different "new"s.
4. **This tree, durability and regression**: the offsite decision for the
   store; a coverage-freshness check that would show an older binary or a
   broken import within a day.
5. **This tree, the hook and the gate**: the whitespace leg (open row, two
   live instances); the first-link rule of the todo gate (a row's link
   should be its `→` link, not its first mention).
6. **Process, mine, in order of cost**: lease before the first write of a
   report; deadman before the lease; a re-read of the daemon after the next
   deploy; an expiry on every copy of production data at creation; keep the
   verification scripts in a repository; annotate a known wrong sentence
   instead of leaving it to a reader.
7. **Process, sessions**: the second prompt found what the first did not —
   a second pass a few hours later is worth more than a longer first one.

## f) Things to get done next (thirty-seven; each harvested or recorded)

Each item is harvested (the row's title), done in this commit, or recorded
as deliberately not harvested (the owner asked to wait for instructions).

**bank-sync (upstream)**

1. Not harvested (design owed): `import wise-statement --dir --map`.
2. Not harvested (design owed): `import wise-statement --verify`.
3. Harvested: "bank-sync: a one-off write without the encryption key must
   name the missing key" (`docs/todo/upstream.md`, queue).
4. Not harvested (one line for the file owner): `total_transactions`
   printed as "Total Transactions".
5. Harvested as the owner's question: balances for statement-only accounts
   (decision row 1).
6. Not harvested (after item 1): `--backup` before a write.
7. Harvested as the owner's question: envelopes for imports (decision row 2).
8. Not harvested (owed only by a file without a camt twin): an MT940 note at
   sniff time.
9. Not harvested (theirs): the 31 lint findings.
10. Not harvested (not verified whether missing): a test pinning the read
    rule for fallback rows past coverage.
11. Not harvested: `bank-sync doctor` reads the age of statement coverage.
12. Not harvested (the owner's convention): an ADR for the leg law and the
    coverage guard.
13. Not harvested (not read): whether `/banks` shows statement coverage and
    the superseded count per balance.
14. Not harvested (one sentence of help text): the summary's "through
    2027-01-01" is the local day of `2026-12-30T23:00Z`.
15. Not harvested (unexplained): the one-off sync on the copy logged
    `SQLITE_BUSY` read-model failures; the live import none.
16. Not harvested (a question for its owner, e2): a case-insensitive or
    suffix-tolerant id lookup in the dashboard.

**This tree**

17. Harvested: "Where the Wise statements and bank-sync's store are kept
    durably" (the PDFs, the offsite set).
18. Not harvested (one doc line, on go): a `docs/agents/data-ownership.md`
    row for the store and the statement archive.
19. Not harvested (on go): the coverage-freshness leg of e4.
20. Not harvested (the owner's hand): trash the 813 MB pre-import backup
    after the confidence window.
21. Not harvested (after bank-sync item 1): a flake app wrapping the
    one-off with the backup built in.
22. Harvested: the decision rows for the two QIF-only accounts, the two
    missing downloads and the journal's stream.
23. Done at 09:39 (`82be05e5d`): the `trash-rm` lesson in `AGENTS.md`.
24. Not harvested (a helper is owed): a deadman that trashes and purges a
    scratch copy of production data at a set hour.
25. Harvested (existing row, second instance annotated): "pre-commit: the
    trailing-whitespace leg must not sweep unstaged hunks into the commit".
26. Not harvested (on go, first thing): the browser read of `/banks` and a
    transaction list of an imported balance.
27. Not harvested (one sentence): the daemon's cadence reading beside the
    runbook's open interval question.
28. Not harvested (on go): a README inside the archive directory on the
    pool (what it is, the ZIP's sha256).
29. Done in this commit: the runbook section and the CHANGELOG entry say
    the code is live since generation 1109.
30. Not harvested (an annotation, on go): the two earlier reports' start
    time.
31. Not harvested (a row for `docs/todo/pipeline.md`, on go): the todo
    gate's first-link rule reads a row's first mention, not its `→` link.
32. Not harvested (one minute, on go): re-read on the pool archive whether
    every MT940 set has a camt twin.
33. Not harvested (nothing to do): the lock floats past `eb59f8dd` with the
    next wave.

**Process (mine)**

34. Not harvested (a habit): lease before the first write; deadman before
    the lease.
35. Not harvested (a habit): one more read of the daemon after the next
    deploy of anything I wrote into a store.
36. Not harvested (a habit): keep or port the verification scripts (item 2).
37. Not harvested (a habit): annotate a known wrong sentence; re-read each
    claim's source; long outputs to files; wrappers tested end to end.

## g) Questions I cannot answer myself

1. **The rest of the archive**: the two QIF-only accounts of one profile
   (22 and 86 records) have no balance in bank-sync, and two profiles'
   statement downloads were not in the ZIP set. Do I create balances for
   the two accounts and import their QIF, and do you export the two missing
   downloads for the same import — or do these stay out?
2. **The books**: the imported history (2020 to 2026, three profiles, of
   which the books map two) is in bank-sync and not in the journal's
   stream. Should statement imports publish `transactions.v1` envelopes for
   the mapped balances, should the journal ingest the history another way,
   or do the books start at a date?
3. **Durability and the four lookups**: the statement PDFs into Paperless
   and `/mnt/pool/services/bank-sync` into the offsite Borg set — yes or
   no, and when may the 813 MB pre-import backup go? And were the four
   lookups of `transfer-454392752` at 15:11 yours (then the dashboard's
   exact-match lookup is a defect to file) or another session's probe?

## Self-review

- Every number above was read this session from the store, the daemon's
  journal, git or the filesystem; the counts of the import are the 09-30
  report's, re-read at 15:19 and equal.
- The four errors are reported as what their lines say; who sent the
  requests is not known and is asked, not asserted.
- What this report does not know: how the dashboard's pages render the
  imported rows; whether every MT940 set has a camt twin; when the session
  began; whether the three spelling variants were a person or a probe.
- The balance ids and the one transfer id (which the store holds, and
  which names no person) are the only identifiers of the data in this tree.
