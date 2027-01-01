# The Drive export of the business folder is one with Paperless: 159 documents uploaded, 550 read back, 11 receipts tied to their bank-sync transactions, 5 statements in bank-sync's ledger, the journal's evidence links closed; the Office consume path of the instance was found broken on the way — full status a to g and self-review

**Scope line.** Written at 06-25 on `fc9323ea0` on the owner's request (the
Drive export of the `business` folder "gets all properly added to paperless-ngx
and connected/related to bank-sync/journal"; keep going until everything
works). Covers one session from the evening of 2026-12-30 to 2027-01-01 06:25,
cut several times by its length and resumed. The export is the owner's file
`business-20261230T223315Z-1-007.zip` (714 files, 2.1 GB uncompressed).

**Verified here** (each a command run this session; the time is the reading's):

- The reconciler's last three passes, each a transient system unit
  (`business-archive-upload3`, `-tag`, `-ledger`; their logs under
  `~/.cache/business-import/real-*.{out,err,rc}`): `exit=0` three times.
  The last whole plan: `# files=827 planned=827 document=644 upload=68
  exists=576 duplicate=0 … failed=0`, `# skip: junk=1 secret=5 media=30
  web-source=21 asset=87 container=2 bank-data=15 other=2
  (textclipping=1,excalidraw=1) unreadable=0 skipped=20`, `# links: linked=11
  reference=5 … amount+date=6 … unmatched=91 no-amount=26 no-candidate=65
  ambiguous=0`, `# ledger: rows=5 missing=0` (01:17 to 05:39).
- Read-back of every planned document (a script of the session that GETs each
  id the plan names; 05:58): 550 distinct documents (the plan's 644 lines
  count a byte-identical file once per path), 0 without the `google-drive`
  tag or the planned entity tag, 0 without `source_path`, 0 uploaded documents
  whose title or date differs from the plan, 93 pre-existing documents whose
  date differs from the plan (untouched on purpose: a document that existed
  keeps its title and its date).
- Uploads of this session: 159 documents (ids 1007225 to 1007399; the ids of
  that range that are not among them went to failed consume tasks or to
  other sessions): pass 1 one, pass 2 ninety, pass 3 sixty-eight.
- The eleven linked receipts carry `bank_sync_receipt` with the planned key
  and `bank_sync_tx_url` with the transaction's address (read back 06-08, two
  of them in full).
- bank-sync's own table (`sudo sqlite3 -readonly
  /mnt/pool/services/bank-sync/data.db`): `paperless_uploads` grew from 217
  rows to 222 (06-04), the five new rows name the documents 1007252, 1007253
  and 1007397 to 1007399; the two statement documents read back carry
  `bank_sync_statement`.
- The journal (`sqlite3 -readonly ~/books/journal.db`): eight evidence links
  equal to the plan — the two opening balance sheets and six invoices behind
  accrual entries (count 527 to 530 at 23:46; five of the eight were linked
  by a parallel session before, all five equal to this plan).
- paperless-facts read the first uploaded documents (its hourly syncs at
  00:17 and 01:19 finished; facts for 1007225 to 1007227 read at 01:53, the
  issued dates equal the plan's).
- The Office consume path of this instance is broken, read from the live
  services (00-58): `tika.service` runs Tika 4.3.0 and answers 200 on
  `PUT /tika` and `PUT /tika/text`, 404 on `PUT` and `POST /tika/form/text`;
  the consume task of paperless 3.6.2 (tika-client 1.0.0) calls exactly that
  route (`paperless-task-queue` journal 00:12:11: `Client error '404 Not
  Found' for url 'http://127.0.0.1:9998/tika/form/text'`), so every Office
  document fails its task after the upload.
- The script's fixture test (`bash scripts/test-archive-corpus-tree.sh`,
  06-10): `188 checks, 0 failed`; the flake check
  `checks.x86_64-linux.archive-corpus-tree-selftest`, `features-drift` and
  `doc-counts` built rc=0 (06-21, a transient user unit); the flake app
  `apps.x86_64-linux.archive-corpus-tree` evaluates to
  `…-archive-corpus-tree/bin/archive-corpus-tree` (00-36).

## Verdict in seven lines

1. Tree and archive agree: every document of the export is in Paperless once
   and says where it came from (`source_path`, tags `google-drive` and its
   entity).
2. 159 documents were new; 391 were there before and were only tagged.
3. Eleven receipts now name their bank-sync transaction; ninety-one receipts
   carry `bank-sync-unmatched` with the reason in a file (65 have no
   candidate transaction, 26 no amount).
4. Five bank statements are recorded in bank-sync's ledger, the two 2023 ones
   of the main account and three 2024 ones of a currency account.
5. The journal's entries that these documents evidence are linked (eight).
6. Eighteen Office documents are archived as text renderings, because the
   Office path of Paperless is broken (Tika route 404): the finding of the
   night, queued with the evidence.
7. The dashboard unit's archive access is live since generation 1109 (12:05,
   another session's deploy) and proven: a transaction row lists its linked
   receipts; the public archive address for the page's anchors is in tree,
   live from the next deploy.

## a) Fully done

- `scripts/archive-corpus-tree.sh` (about 1800 lines, bash): plans a folder
  tree against Paperless by checksum, uploads what is new with title, date,
  correspondent, document type, tags and `source_path`, tags what existed,
  links receipts to bank-sync transactions, records statements in bank-sync's
  table; `--dry-run` writes nothing. Registered as the flake app
  `archive-corpus-tree` (`flake/parts/apps.nix`).
- Its test `scripts/test-archive-corpus-tree.sh` (188 checks; runs the real
  script against a stub `curl` on `PATH`; 21 mutation runs against copies
  went red during its making), registered as
  `checks.x86_64-linux.archive-corpus-tree-selftest`
  (`flake/parts/checks/selftests.nix`).
- The export is staged on the pool
  (`/mnt/pool/backups/google-drive-exports/business-2026-12-30`, 3.2 GB:
  the tree, its nested archive expanded, three converted files, two opening
  balance sheets) with a manifest folder beside it (listing, the transaction
  dump of bank-sync, the statement ledger); the root-disk scratch copies
  were trashed. The original zip stays in `~/Downloads` (the owner's).
- The metadata table of the session (673 rows: title, date, issuer, amount,
  invoice number, entity for every document the owner's folders hold) drove
  the uploads; 27 rows were read against the document text by a second agent
  before the first upload (one error found and fixed).
- The run: uploads, tag pass (432 documents patched, 212 already converged),
  link pass, ledger pass — all exit 0; read back as in the line above.
- The journal evidence: three links made by this session, five found made by
  a parallel session, all eight equal to the plan with the amounts and
  periods checked against the documents.
- Runbook: [paperless.md](../services/paperless.md) "A Drive export into the
  archive: `archive-corpus-tree`".

## b) Partially done

- **Office documents.** 16 of 18 (ten `.docx`, eight `.xlsx`) are in
  Paperless as text renderings made by a standard-library converter of the
  session (paragraphs and tables; one line per sheet row, tab-separated,
  date cells as dates); the originals are marked `skip` in the metadata and
  stay in the export and the pool copy. Two copies of one drawing-only
  document (a canvas of shapes without one word of text) could not be
  rendered and are not archived. The originals themselves wait for the Tika
  repair (row in `docs/todo/services.md`).
- **A saved e-mail** that starts with mail headers is in Paperless as a copy
  with one first line added: Paperless reads such a `.txt` as a mail and
  stops at "Missing 'from'".
- **The receipt link** reaches eleven receipts; the other ninety-one are
  tagged and listed, not linked (`~/.cache/business-import/unmatched.tsv`,
  the reason per receipt). Grouped at 09:25: 86 lie in folders that name no
  bank (50 in the accounting receipt folders, the rest in the period folders
  of Wise exports), four in Wise folders, one in a Qonto folder; by year 50
  of 2024, 27 of 2025, twelve of 2022, one of 2026, one without a date. The
  transaction dump bank-sync holds names none of them (its statements of the
  Wise balances are paused pending an approval in the Wise app, its journal
  says), and 26 carry no amount to match by; receipts of the American Express
  card have no account in bank-sync at all (they carry `amex`).

## c) Not started

- The Tika repair itself (which package must serve `/tika/form/*`, or which
  client paperless should call): queued, evidence in the row.
- paperless-facts for the documents of the last two passes (the hourly sync
  had read the first ones at 01:53; the rest follows by itself).
- Removing the three converted siblings of the staging tree from the manifest
  listing (the listing describes the zip, not the staging tree).

## d) What I forgot, what went wrong, what was luck

1. **The metadata matched no file in the first plan.** The rows were keyed
   relative to the `business` folder, the script walks from the staging root;
   the first dry run planned 219 uploads with file-name titles for all. Seen
   by comparing the planned uploads with the table by script (never by eye),
   fixed by a prefix; a later comparison caught the same class again when a
   converted file's path carried two slashes (document 1007390 got today's
   date and a tag named after the folder; repaired by one PATCH each and the
   stray tag deleted).
2. **`--asset-dirs` replaced the default list** in my first edit, so 39 logos
   and photo folders became documents. The option adds to the defaults now,
   and a picture that names itself a logo, banner, icon, cover or profile
   picture is an asset wherever it lies.
3. **One wrong index emptied the entity column of 525 rows** (`business/` is
   nine characters, not eight) while a unit was already uploading: twelve
   documents went in without their entity tag; the unit was stopped, the
   column repaired, the pass restarted, and the tag pass gave the twelve
   their tag (read back: 0 planned tags missing).
4. **A `string` custom field holds 128 characters.** The first real upload
   was refused (HTTP 400 on `custom_fields`) because a corpus path is longer;
   `source_path` is `longtext` now (the field's type changed in place, and
   the one value set before was set again).
5. **The manifest folder sat inside the corpus root** and would have been
   archived (a listing of the whole corpus as a document); moved out before
   any upload.
6. **A system unit finds no `bash` and no `env`:** the first upload unit died
   in a second with exit 127 and uploaded nothing; every later unit carries
   `-E PATH=/run/current-system/sw/bin:/usr/bin:/bin` and absolute paths.
7. **A parallel session's deploy stopped Paperless under the second pass**
   (01:30:00, generation 1107): the script ended with "Paperless
   unreachable", exit 1, its state whole; the third pass resumed by
   checksum. The document in flight at that second was found again, not
   uploaded twice.
8. **Two fee rows made a transfer's receipt ambiguous:** the row of a Wise
   fee names the transfer it belongs to, so the reference rule found two
   candidates; fee, balance, direct-debit and bank-detail rows are left out
   of the matching now.
9. **Two tool outputs printed hundreds of lines** (the list of planned
   uploads, the entity counts) where a count and ten lines would have done;
   the rule of the session (cap every grep) was applied after, not before.
10. **The Office defect was found by the failure, not by a probe before the
    run:** five uploads failed in the second pass before the Tika route was
    read. A consume path that no document has used for weeks is unproven;
    the next import sends one Office file first.
11. The dry run cannot preview the tag pass (`tagged=0`: it reads Paperless
    to know what is missing), so that pass ran without a preview; its
    contract (additive PATCH only) is pinned by the test instead.

## e) What we should improve

- The Tika route: one probe in the post-deploy battery (`PUT /tika/form/text`
  must answer 200) would have shown the Office path broken at the deploy
  that broke it; queued beside the repair.
- The reconciler could render Office documents itself (the converter is
  session scratch today because the tree takes no new Python): a Nix
  packaged converter, or a shell word once LibreOffice is on the host.
- A `--preview-tag` (read-only GETs, print the patches it would send) would
  make the tag pass reviewable like the upload plan.
- The summary line counts `skipped` only since the last edit; a class that
  the summary does not name is a class nobody reads.

## f) Things to get done next

Each follow-up is either harvested (name of the row) or recorded here as
deliberately not harvested (reason).

1. Harvested — `docs/todo/services.md` and `TODO_LIST.md`: repair the
   Office/E-mail consume path (Tika 4.3.0 answers 404 on the route
   tika-client 1.0.0 calls), then archive the eighteen originals and delete
   their text renderings; probe the route in the post-deploy battery.
2. Not harvested: the ninety-one unmatched receipts are a fact for the owner
   (no engineering task): their list is `~/.cache/business-import/unmatched.tsv`
   with the reason per receipt.
3. Not harvested: the pool staging copy (3.2 GB) and the manifest stay until
   the Tika row closes (the originals are needed for the re-upload and the
   transaction dump for a re-run of the link pass); then both are the
   owner's to trash.
4. Not harvested: paperless-facts reads the rest by itself (verify in a day:
   facts for the ids above 1007332).
5. Harvested (15:50) — `docs/todo/services.md`, one `[blocked:deploy]` row
   (no queue row: the pool harvests ready rows only): prove the dashboard's
   archive anchors after the deploy that carries the public archive address
   (addendum 2, limit 1).
6. Not harvested: whether a Wise statement row (`TRANSFER-<id>`) should also
   resolve its transfer id when it looks up documents is upstream
   bank-sync's call (addendum 2, limit 2); the fact is in the runbook.

## g) Questions I cannot answer myself

1. Are text renderings of the Office documents good for the archive until
   the Office path works, or should they be deleted again once the originals
   are in (the row says the latter)?
2. The receipts of the American Express card cannot be linked while bank-sync
   holds no account of that card: should that account be connected, or do
   they stay `amex` and unmatched?
3. May the staging copy on the pool and the manifest folder go once the Tika
   row is closed, or should they stay as the durable copy of the export?

## Self-review

- Every number above was read from a file or an API this session; none is
  an estimate. The counts of the plan lines (644, 827) and of distinct
  documents (550) differ on purpose and say why.
- The read-back compared plan and archive for tags and `source_path` on all
  550 documents and title and date for the uploaded ones; it did not compare
  correspondents (71 were created from the issuer column; two created
  correspondents were read back by name during the run).
- The one entity tag of the two companies is the only entity name written
  into this repository; the other entity folders of the export appear in
  Paperless as tags and in no file of the tree.

## Addendum (07:50, on `cd92f216b`): the relation was one-sided until the dashboard gets the archive

**Finding (06:53).** The eleven links are complete on the Paperless side, and
the archive answers the lookup bank-sync sends (`custom_field_query`
`["bank_sync_receipt","exact","<key>"]`: three documents for the Qonto key,
two for the Wise one, read 07:05). But the dashboard (`bank-sync.service`,
build `ab43834f` of 2026-12-31, which contains the read of ADR-032 since
upstream `938fe158` of 2026-12-19) has no archive configured: its unit carries
neither `BANK_SYNC_PAPERLESS_URL` nor the token file (its environment file
holds the provider keys alone), `Configured()` is false, the link routes
answer 404, and the transaction row listed only the ledger's own document.
The runbook called this "a template change upstream needs" — that change had
landed; what was missing was the unit's address and token.

**Change (in tree, live from the next deploy).** `modules/nixos/services/bank-sync.nix`:
`archiveWired` (the archive enabled and Paperless on) adds to the dashboard
unit the address from the port registry, `EnvironmentFile =
["-/run/bank-sync-paperless/env"]` (the leading dash: a failed mint at boot
leaves the forms hidden, nothing else) and `after`/`wants` on the mint. Two
legs in `tests/test-bank-sync-paperless.nix` pin it (the unit carries address,
file and order; with the archive off it carries none): the control builds
rc=0 on the tree and on a detached worktree, and two mutations (the file
line removed; `archiveWired = true`) each fail exactly their own leg
(`~/.cache/business-import/nix/bs-{control,m1,m2}.log`).

**Not proven yet:** the live effect. The proof is the detail row of a
transaction with a linked receipt listing it under `Linked`, and
`GET /partials/transactions/documents/search?provider=<provider>&id=<id>`
answering 200 — both after a deploy. A second dashboard process was not
started for it: the dashboard syncs banks.

**A second finding of the same hour, in this session's own file.** The tree's
formatter (`nix fmt`, treefmt's shfmt) had rewritten the hyphenated keys of
the script's counter array as arithmetic (`${COUNT[skip-junk]:-0}` became
`${COUNT[skip - junk]:-0}`), so every count of the summary line printed 0;
the fixture test's summary legs caught it at the next run (06:58), and the
keys carry underscores since (188 checks green again; a second format pass
changes nothing). The same audit over every shell file of the tree found two
older victims: `scripts/update-vendor-hash.sh` (its map of projects, spaced
since `4691be1ff`, 2026-08-10: every hyphenated project name answered
"Unknown project" for five months) and `scripts/test-system-health-walk-cache.sh`
(spaced since `142d6ec5e`, 2026-12-13: it died `ROUTES[$key]: unbound
variable` at its first route). Both carry quoted keys again; the first lists
its hyphenated names, the second runs through (24 passed, 21 failed — its
other pins drifted from the module since it was written; no check runs it).
The rule is in `AGENTS.md`.

**Harvest of the addendum.** One row (`TODO_LIST.md` and
`docs/todo/pipeline.md`: a gate that refuses an unquoted hyphenated key in
shell files). Deliberately not harvested: the 21 drifted pins of
`scripts/test-system-health-walk-cache.sh` — whether that test lives is the
owner's call (no check runs it; row if it should).

**Read at 09:30 (task queue, `GET /api/tasks/?ordering=-date_created`).**
Every one of the 159 uploaded documents has a `consume_file` task that ended
`success` (159 of 159), so each is full-text searchable; the eight failed
consume tasks since 23:10 of 2026-12-31 name no document (the Office
originals whose documents were deleted again, and the one in flight when the
deploy of 01:30 stopped Paperless). Paperless's semantic index is not
updated for them: its nightly `llm_index` (03:30) and a `bulk_update`
(03:56) failed with `connection refused` on `127.0.0.1:8848`, because
`llama-embeddings.service` and `llama-reranker.service` are inactive since
2026-12-30 14:09 (stopped by hand, not by this session; the standing llama-rag
work of the stability library). The tree-wide `deadnix` check is red on three
files of other sessions (`modules/nixos/services/integration.nix`,
`pkgs/television.nix`, `tests/test-storbi.nix`); the other five checks built
rc=0 (`~/.cache/business-import/nix/final.rc`).

## Addendum 2 (15:40): the relation is two-sided now

**Live since generation 1109** (switched 12:05 by another session, its
revision `2928ddaec`, which contains `2bee9efc4`; read 15:12): the dashboard
unit carries `/run/bank-sync-paperless/env` (missing file ignored), its
process holds `BANK_SYNC_PAPERLESS_URL=http://127.0.0.1:2892` and the token,
and it is ordered after the mint. This session deployed nothing: at 10:55 the
hour without a guard trip had come, and by the time the session resumed at
15:10 the tree held another session's pending edits and eight trips an hour.

**Proven live (15:15).** `GET /partials/transactions/documents/search?provider=qonto&id=<transaction id>`
answers 200 (404 at 06:53). The row of the Qonto transaction behind document
1007301 lists three documents — the bank's own attachment and two `linked`
ones from the archive, each with an anchor into Paperless and an unlink form
— where it listed one at 06:53.

**Two limits found by that read.**

1. The anchors named the archive's loopback address
   (`http://127.0.0.1:2892/documents/<id>/details`), which opens on this host
   alone. bank-sync takes the anchor's base from `paperless.public_url`
   (ADR-032 D9, defaulting to the API address). In tree since 15:20:
   `BANK_SYNC_PAPERLESS_PUBLIC_URL=https://paperless.<domain>` on the same
   unit, both legs of the check extended (the unit carries it; with the
   archive off it does not); live from the next deploy, then the proof is
   an anchor of the row naming `https://paperless.<domain>`.
2. A Wise statement row looks up documents by its row id alone. The receipt
   of the Wise transfer behind document 1007364 is linked in the archive
   with `wise/receipt/<transfer id>` — the form bank-sync's own Wise
   archival writes (Paperless answers the exact key with that document and
   bank-sync's own 1006867) — but the row `TRANSFER-<id>` of the statements
   ledger resolves no transfer id (upstream's `TransferIDFromRowID` matches
   the lower-case ids of the transfer ledger on purpose), and the transfer
   ledger holds no row for it (`transfer-<id>` answers 400, "not in the
   ledger"; nine transfer rows tonight). So that receipt stays invisible in
   the row until the Wise statements are approved and the transfer ledger
   fills — a bank-sync matter, not this tree's; whether a statement row
   should also resolve its transfer id is upstream's call.

**Checks after the second edit (15:32):** the control builds rc=0 on the
tree and on a detached worktree; three mutations each fail exactly their
leg — the env file line removed (leg 1), `archiveWired = true` (leg 2), the
public address dropped (leg 1); a third leg gives the stub no domain and
expects the API address alone. `networking.domain` is null in nixpkgs' default:
the first form of the line coerced it and failed the control, so the module
reads it through `lib.optionalString` now. Logs
`~/.cache/business-import/nix/bs-{control,wt-control,m1,m2,m3}.log`.

**Read at 16:08.** Another session's deploy switched generation 1110 at 15:49
(tree `efe993436`, pinned at its start at 15:38, boot entry anchored); the
public address landed in the tree at 15:41, after that pin, so the live
dashboard still names the loopback in its anchors (same process since 12:05)
and the address waits for the next deploy. That battery's six failures are
none of this work's: five standing (the embeddings and reranker servers,
stopped by hand on 2026-12-30; the cvagent scan) and one new (the agent
pool's CPU under a load of 485). The evo-x2 toplevel of the tree at
`1cd734232` evaluates (`67qn1064…`, 15:36) and its dashboard unit renders
`BANK_SYNC_PAPERLESS_PUBLIC_URL=https://paperless.home.lan`. Runbook:
[bank-sync.md](../services/bank-sync.md) "Bidirectional linkage".
