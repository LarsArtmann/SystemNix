# The Drive export of the business folder, done prompt: 159 documents uploaded and 576 tagged in Paperless, 11 receipts linked to bank-sync transactions, 222 ledger rows, the dashboard reading the archive live since generation 1110; the public archive address in tree and not live, 91 receipts unmatched, the Office consume path broken — full status a to g and self-review

**Scope line.** Written at 18-17 CET on `f1585bee9` (tree clean at the read). It covers the session behind the request to add the owner's Drive export of the business folder to Paperless and to relate it to bank-sync and its journal (the archive of 2026-12-30 22:33 UTC, 827 files), from its first commit of 2026-12-31 21:28 to this read. The first report is [the report of 06:25](./2027-01-01_06-25_drive-business-export-reconciled-into-paperless-159-uploads-11-receipt-links-5-ledger-rows-journal-evidence-linked-office-consume-path-found-broken-full-status-a-to-g-self-review.md) with its two addenda (07:50, 15:40); this one reads the live state again and answers what was forgotten and what could be better. It reports this session's work and what it noticed on the way, nothing else.

**Read fresh for this report** (command, time, result):

| Read                                                                                                                                                                                                                                               | Time        | Result on `37664cafa`                                                                                                                                                                                                                                                              |
| -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `nix build --no-link -L .#checks.x86_64-linux.{archive-corpus-tree-selftest,bank-sync-paperless,statix}` in a transient unit                                                                                                                       | 18:05       | all three rc=0 (18:07)                                                                                                                                                                                                                                                             |
| `GET /api/documents/?page_size=1`, `/api/tags/`, `/api/documents/?tags__id__in=1000020`, three `custom_field_query` counts, `/api/tasks/` (three pages) through `~/.cache/business-import/pl.sh`                                                   | 18:02–18:04 | 7,436 documents; tag `google-drive` (1000020) on 576 documents; `bank_sync_receipt` set on 1,519 documents, `bank_sync_statement` on 224, `bank_sync_tx_url` on 1,430; 149 `consume_file` tasks for the ids 1007225–1007399 in the newest 300 tasks (back to 00:12), all `success` |
| `sudo -n sqlite3 -readonly /mnt/pool/services/bank-sync/data.db 'select count(*) from paperless_uploads'`                                                                                                                                          | 18:02       | 222                                                                                                                                                                                                                                                                                |
| `GET https://banksync.home.lan/partials/transactions/documents/search?provider=qonto&id=<transaction id>`; `GET /partials/transaction?id=<id>&provider=qonto&balanceID=<balance id>` (`~/.cache/business-import/scratch/bslive2.sh`, `bslive3.py`) | 18:09       | 200; the row lists three documents (the bank's attachment and two `linked` from the archive), their anchors name `http://127.0.0.1:289…`                                                                                                                                           |
| `systemctl show -p … bank-sync.service`, `/proc/<pid>/environ` of the dashboard (`bslive.sh`)                                                                                                                                                      | 16:08       | `EnvironmentFiles` carries `/run/bank-sync-paperless/env (ignore_errors=yes)`; ordered after the mint; the process holds `BANK_SYNC_PAPERLESS_URL`, no public address                                                                                                              |
| `systemctl is-active` on the units (`scratch/fresh.sh`)                                                                                                                                                                                            | 18:02       | `bank-sync` active; `paperless-consumer` and `paperless-scheduler` active running; `paperless-facts` active; `llama-embeddings` and `llama-reranker` inactive                                                                                                                      |
| `readlink /nix/var/nix/profiles/system`, `nixos-version --json`, `git merge-base --is-ancestor`                                                                                                                                                    | 16:08       | generation 1110 from `efe993436`; `1cd734232` (the public address) is not in it                                                                                                                                                                                                    |
| `journalctl -u memory-emergency-guard --since -60min`, `pgrep -f 'bin/deploy\|nh os'`, `/proc/loadavg`                                                                                                                                             | 18:00       | 12 trips in the last hour, no holder, load 25.5 (485 at 15:43)                                                                                                                                                                                                                     |
| `wc -l ~/.cache/business-import/{links,unmatched}.tsv`                                                                                                                                                                                             | 18:02       | 12 lines (11 links); 92 lines (91 receipts)                                                                                                                                                                                                                                        |
| `bash scripts/check-doc-links.sh`, `dprint check` on the changed markdown, `bash scripts/check-todo-system.sh`                                                                                                                                     | 15:35–15:39 | links OK; dprint rc=0; gate rc=0 with three WARNs (213 unharvested §f-bearing reports, was 214; 144 queue/library drifts; 3,646 open queue rows over the ratchet cap of 3,555)                                                                                                     |
| newest deploy log `/var/log/systemnix-deploys/2027-01-01_15-38-04.log`                                                                                                                                                                             | 16:08       | `deploy exited code=3` after 1,735 s: 252 PASS, 6 FAIL (5 standing), switch at 15:49:38, boot entry anchored                                                                                                                                                                       |

**Remembered from earlier in this session, not re-read** (time of the original read in brackets): the upload passes (pass 1: 1 document, pass 2: 90, pass 3: 68 with `real-upload3.out`: `planned=827 document=644 … failed=0`; 01:36–05:39); 159 of 159 uploaded documents with a `consume_file` task `success` (09:10); the tag pass `tagged=432 converged=212` (05:25); the link pass `linked=11 … unmatched=91 no-amount=26 no-candidate=65` (05:5x); the ledger pass `rows=5 missing=0` (05:59); the read-back of pass 3's plan (550 distinct planned documents, 0 missing tags, 0 title or date differences among the uploads; 05:58); the journal's evidence links (06:25 report); the unmatched receipts by folder and year (86 in folders naming no bank, 4 Wise, 1 Qonto; 2024: 50, 2025: 27, 2022: 12, 2026: 1, no date: 1; 09:25); the Tika finding (Tika 4.3.0 answers 404 on `/tika/form/text`, the route tika-client 1.0.0 of paperless-ngx 3.6.2 calls; about 01:00); `doc-counts` and `features-drift` rc=0, `deadnix` rc=1 on three files of other sessions (08:00); the control and mutation runs of the wiring check (15:32).

**Not verified, and why:**

- The ten uploaded documents whose consume tasks lie before 00:12 (outside the three pages read now): they were read at 09:10 as `success`; a longer read was not made.
- Why 576 documents carry the tag `google-drive` while the read-back of 05:58 counted 550 distinct planned documents: not reconciled. The read-back covered pass 3's plan alone; passes 1 and 2 had plans of their own. A number of 26 is an open difference, not an explained one.
- Whether a failed Office consume deletes the original: the 8 failed `consume_file` tasks since 2026-12-31 23:10 name no document (09:10); the fate of the file was read once at about 01:00 and not again.
- Nothing was deployed by this session: the deploy gates were closed at every read (trips inside the last hour), and another session's deploy held the lock from 15:38 to 16:07.
- The whole-flake walk (`nix flake check --no-build --all-systems`) was not run: the tree-wide checks named above were built by name.
- The journal's side of the relation was not re-read today: it stands as the 06:25 report read it.
- The 21 failing legs of `scripts/test-system-health-walk-cache.sh` (older drift of an orphan test) were read once at 07:20 and not diagnosed.

## Verdict in seven lines

1. The export is in Paperless: 159 documents uploaded this session (ids 1007225–1007399); in the last pass 163 files were left out by rule (project assets, media, saved web pages, bank data, secret-looking names) and 20 rows skipped as covered elsewhere (the Office originals among them); none failed, none unreadable.
2. 576 documents carry the tag `google-drive` beside their entity tag; one misdated document was repaired.
3. 11 receipts are linked to bank-sync transactions by `bank_sync_receipt`, 5 statements are rows of its `paperless_uploads` ledger (222 rows now), and the journal's evidence links were closed in the first hours of the session.
4. bank-sync's dashboard reads the archive live since generation 1109 (12:05): a transaction's row lists its linked receipts with forms to link and unlink.
5. The anchors of that row name the archive's loopback address, which opens on this host alone; the public address is in tree (`1cd734232`), proven by three legs and the evo-x2 evaluation, and waits for the next deploy.
6. Not done: the 18 Office originals are text renderings only (Paperless's Office consume path is broken, a row is queued), 91 receipts are unmatched (86 in folders naming no bank), and the new documents are not in the semantic index (the embeddings and reranker servers are stopped).
7. What I forgot is in (d): the browser's address in the first wiring, the null default of an option, a header line I believed written.

## a) Fully done

Each item names its evidence; a number without a time in brackets was read fresh (the scope table).

1. **The reconciler.** `scripts/archive-corpus-tree.sh` plans a folder tree against the archive (checksum match, title, correspondent, entity tag, dates), uploads what is missing, links receipts by `bank_sync_receipt`, and records ledger rows; `scripts/test-archive-corpus-tree.sh` holds 188 checks; the flake app `archive-corpus-tree` (`flake/parts/apps.nix:578`); the runbook section "A Drive export into the archive" in [paperless.md](../services/paperless.md). Commits `fe49ef5ea` (2026-12-31 21:54) to `58b41b466`; `archive-corpus-tree-selftest` rc=0 on `37664cafa` (18:05).
2. **Uploads.** Three passes, 159 documents (ids 1007225–1007399), 71 correspondents, the tag `google-drive`, the tags `amex` and one per entity [01:36–05:39]. Fresh: 7,436 documents in the archive; 149 `consume_file` tasks of that id range in the newest 300 tasks, all `success`.
3. **Tags and metadata.** 576 documents carry `google-drive` (read through the documents endpoint and the tag's own count, which agree); entity tags on every planned document (0 missing at 05:58); the stray tag `converted` deleted and document 1007390 re-dated to 2021-02-21 (05:41); a summary line that counts `skipped` rows (test leg 1c).
4. **Links and ledger.** 11 receipts linked: `bank_sync_receipt` names the transaction on each of them [05:5x]; `links.tsv` 12 lines. Archive-wide, 1,519 documents carry a receipt key, 224 a statement key, 1,430 a transaction address (bank-sync's own archival and this pass together). Five rows in `paperless_uploads` (217 to 222), read again at 18:02 through `sudo -n sqlite3 -readonly`.
5. **The dashboard reads the archive.** `modules/nixos/services/bank-sync.nix` (`archiveWired`: the API address from the port registry and the minted token file, ordered after the mint) landed as `2bee9efc4` (07:11), is live since generation 1109 (switched 12:05 by another session) and is proven live: the search route answers 200 (404 at 06:53) and a transaction's row lists three documents where it listed one.
6. **The public archive address, in tree.** `BANK_SYNC_PAPERLESS_PUBLIC_URL=https://paperless.<domain>` on the same unit, read through `lib.optionalString` because `networking.domain` is null in nixpkgs' default (`1cd734232`, 15:41). `checks.x86_64-linux.bank-sync-paperless` has three legs now (the unit carries the address, the token file and the ordering; nothing of it with the archive off; no public address on a host without a domain); the control builds rc=0 on the tree and on a detached worktree, three mutations each fail exactly their leg (15:32, `~/.cache/business-import/nix/bs-{control,wt-control,m1,m2,m3}.log`); the evo-x2 toplevel of `1cd734232` evaluates (`67qn1064i8y…`, 15:36) and its dashboard unit renders `https://paperless.home.lan` (15:41).
7. **A formatter defect and two older victims of it.** The tree's shell formatter (shfmt through treefmt) spaces a hyphen inside an unquoted associative-array subscript into an arithmetic minus, so `${COUNT[skip-junk]:-0}` read key `0`. The reconciler was repaired (keys normalised in `bump()`, read with underscores); `scripts/update-vendor-hash.sh` (17 keys, printing "Unknown project" since `4691be1ff` of 2026-08-10) and `scripts/test-system-health-walk-cache.sh` (six keys, dead since `142d6ec5e` of 2026-12-13) were repaired by quoting the keys; the rule is in `AGENTS.md` (the bullet after the formatter bullet). Found 06:58, repaired 07:20.
8. **Documentation.** The [report of 06:25](./2027-01-01_06-25_drive-business-export-reconciled-into-paperless-159-uploads-11-receipt-links-5-ledger-rows-journal-evidence-linked-office-consume-path-found-broken-full-status-a-to-g-self-review.md) with two addenda; [bank-sync.md](../services/bank-sync.md) "Bidirectional linkage" (the live state, the public address, the Wise statement rows); [paperless.md](../services/paperless.md) "A Drive export into the archive". `check-doc-links.sh` OK (15:35), `dprint check` rc=0 on every changed markdown file.

## b) Partially done

| # | What works now (evidence)                                                                  | What remains open                                                                                                                             | Blocker                                                                                                                   | Effort    |
| - | ------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- | --------- |
| 1 | The public address is in tree, evaluated and tested (a6).                                  | It is not live: generation 1110 pinned its tree at 15:38:04, three minutes before the commit; the live anchors name the loopback (18:09).     | A deploy: the gates refuse while the guard trips inside the last hour (12 at 18:00); a waiter reports the first calm hour | S         |
| 2 | The 18 Office files are in the archive as text renderings (ids 1007376–1007393).           | The originals are not archived; the text renderings should go once the originals are in.                                                      | Paperless's Office consume path is broken (d1); the fix is the queued row `docs/todo/services.md:101`                     | M         |
| 3 | 11 receipts linked; 5 ledger rows.                                                         | 91 receipts unmatched: 86 in folders naming no bank, 4 Wise, 1 Qonto; 65 with no candidate in the ledger, 26 without an amount [09:25].       | The ledger lacks the transactions (the Wise statements wait for an approval); the tool matches amount and date only       | M         |
| 4 | Wise receipts are linked in the archive with the key bank-sync's own Wise archival writes. | They show on the row of the transfer ledger only; that ledger holds nine rows, and a statement row (`TRANSFER-<id>`) resolves no transfer id. | Upstream bank-sync's decision (`TransferIDFromRowID` matches lower-case ids on purpose); the Wise approval                | M (there) |
| 5 | The new documents are full-text searchable (their consume tasks succeeded).                | They are not in the semantic index: `llm_index` fails nightly (`dial tcp 127.0.0.1:8848: connection refused`).                                | `llama-embeddings` and `llama-reranker` are inactive (stopped by another session on 2026-12-30 14:09)                     | not mine  |
| 6 | The reconciler's summary counts every class it skips.                                      | The difference between 576 tagged documents and the 550 distinct planned documents of the read-back is unexplained (scope line).              | Not attempted: it needs the plans of passes 1 and 2 beside pass 3's                                                       | S         |

## c) Not started

1. **Re-upload of the 18 Office originals and removal of their text renderings** — waits for b2's row. Still wanted: the originals are the documents of record. Priority high.
2. **A read-back in the tree.** The read of a plan against the live archive (`EXISTS`, `created differs`, `UPLOAD`, tag and date checks) is `verify-archive.py`, a scratch file under `~/.cache`, which no backup covers; the tree's `scripts/` carry no Python since 2026-10-15, so it would be `nix run .#archive-corpus-tree -- --verify <plan>` in bash. Medium.
3. **A preview of the tag and link passes in a dry run.** A dry run reads no Paperless, so it prints `tagged=0` and no link preview by design; a read-only preview would show what a run changes. Medium.
4. **Matching tolerance for receipts without a folder bank** (a date window, a currency-aware amount). Waits for the owner's answer (g3).
5. **The unmatched list at a durable path.** `~/.cache/business-import/unmatched.tsv` (91 receipts, a reason each) is the owner's artifact and sits on the cache subvolume, outside every snapshot and backup. Small.
6. **Cleanup of the staging copy** (3.2 GB on the pool) and the manifest: both wait for the Tika row (the originals for the re-upload, the transaction dump for a re-run of the link pass).
7. **The 21 failing legs of `scripts/test-system-health-walk-cache.sh`.** The script runs again since 07:20; its legs are older drift of a test no check runs, and they need the module path. Low.
8. **A CHANGELOG entry for the import.** None was written: other sessions held pending edits in `CHANGELOG.md` all day. Low; the reports carry the record.

## d) What is broken, and what I forgot

**Broken on the host (found, not caused):**

1. **Paperless cannot consume Office files (and, by the queued row's title, e-mail).** Every `.docx` and `.xlsx` handed to the consume path fails its task: tika-client 1.0.0 of paperless-ngx 3.6.2 calls `/tika/form/text` and Tika 4.3.0 answers 404 [about 01:00; 8 failed `consume_file` tasks since 2026-12-31 23:10, none naming a document, 09:10]. Severity: user-facing and silent — a file dropped into the consume folder produces no document and no visible error. Mitigation: the text renderings of this export; the fix (pin the Tika server to a version whose routes the client calls, and probe the route in the post-deploy battery) is the queued row `docs/todo/services.md:101`.
2. **The semantic index is blind for everything consumed since 2026-12-30 14:09.** `llama-embeddings` and `llama-reranker` are inactive (fresh at 18:02); `llm_index` and a `bulk_update` fail nightly. Fourteen to fifteen batteries have carried it. Not this session's to start.
3. **The deploy battery of 15:38 ended `code=3`.** Five standing failures (the two servers above, the cvagent scan) and one new (`Service Sanity CPU`, the agent pool at 420 % under a load of 485). The host runs on generation 1110 with those gaps.
4. **The deploy gates were closed all day.** Between 05:59 and 10:55 one calm hour came; from 15:10 on the guard tripped 8 to 14 times an hour (15:10: 8, 15:43: 14, 18:00: 12). Nothing of the second half could be deployed by this session.

**What I forgot, in plain words:**

5. **The browser's address.** The first wiring (07:11) gave the dashboard the archive's API address and its token, and I never asked what the page does with that address. It builds its anchors from it, so every `linked` document opened `http://127.0.0.1:2892/…`, which is right on the host and wrong in any browser on another machine. I saw it at 15:15 by reading the live HTML, eight hours after the first commit; `run.go:182-188` of bank-sync said it in a comment since 2026-12-19. The fix is in tree and not live.
6. **An option's default.** My first public-address line interpolated `${config.networking.domain}`, which is null in nixpkgs' default; the control went red at 15:28 with `cannot coerce null to a string` and I repaired it in half an hour. On a host without a domain that line would have failed every evaluation of the module. The stub without a domain caught it; I had not looked.
7. **A header line I believed written.** The test's header lists what its legs pin; item 8 was missing from 07:11 to 15:20 although a script of mine had printed a fix. I read the header at 15:20 and wrote it.
8. **The pin of a deploy.** I committed at 15:41:41 while another session's deploy ran from the tree it pinned at 15:38:04, and assumed for a moment the deploy would carry the commit. It does not: a deploy builds the tree it named at its start. Checked at 16:08; generation 1110 does not have the address.

**What went wrong on the way, all caught in the same hour:**

9. A mutation leg written as "delete the line" would have been red on a syntax error, not on the assertion; rewritten to `lib.optional (false)` before it ran.
10. Four probes of the last hour returned empty before they returned a count: `-G` passed where the helper takes the path (`pl.sh` takes extra curl arguments after `METHOD PATH`), a `?name=` on `/api/tags/` that is no filter (it answered with an unrelated tag, which I took for a duplicate for one call), a test key with the wrong provider, and a regular expression with two capture groups. Rule kept: a probe prints its HTTP line before its count is trusted, and a count is read through the documents endpoint.
11. A Wise statement row with no documents looked like a defect of the wiring for four probes; the lookup function's own comment ("Wise statement row ids never match: they spell the prefix upper case") ended it. I should have read the function first.

## e) What we should improve

1. **Two addresses per integration.** A service that talks to another service on the loopback and shows links to it needs the public vHost as well (bank-sync now, journal-serve already had it). Make "API address and browser address" a line of the checklist for every integration module. Impact: one deploy cycle lost today. Fix: a sentence in [integration-registry.md](../agents/integration-registry.md) and a leg in each wiring test.
2. **Read an option's default before interpolating it.** `nix eval .#nixosConfigurations.<host>.options.<path>.default` or the nixpkgs source; a module used by more than one host must take the null default without coercing it. Impact: a red control today, an evaluation outage on another host tomorrow. Fix: keep the no-domain stub of this test as the pattern.
3. **Mutations that must fail by their assertion.** The mutation runs of a check live in a scratch script; `scripts/negative-test-lints.sh` is where the tree runs them. Fold the three dashboard mutations into it as a group, so the legs stay honest after this session. Impact: a leg that turns red for a syntax error reads as a pass of the method. Fix: one group, three fail cases, one control.
4. **A dry run that shows what it would change.** The reconciler's dry run writes nothing and reads nothing, so the tag and link passes cannot be previewed. Fix: `--preview`, GET calls only, the same counts as the real run.
5. **The read-back belongs in the tree.** `verify-archive.py` is scratch on an unbacked subvolume; the next import needs it again. Fix: `-- --verify <plan>` in the tool, in bash, with a test leg.
6. **Owner artifacts on a durable path.** A list meant for the owner's eyes (the unmatched receipts) must not live under `~/.cache`. Fix: the tool writes it under `~/.local/state/archive-corpus-tree/` and prints the path.
7. **A deploy says which commits it will not carry.** It pins the tree at its start and says nothing about commits that land while its battery runs; today that was the difference between live and not live. Fix: the summary prints `commits on master since the pinned tree: N` (the tree-distance library of the rollback gate has the read).
8. **A consume path is proven by consuming.** The Office path broke without one line in any battery. Fix: the queued row's probe (a tiny `.docx` through the real path, in the post-deploy battery), and a version coupling between tika-client and the Tika server in the Paperless module.
9. **Until that row closes, the owner should know.** A sentence for the person at the browser: Office files dropped into Paperless vanish today; upload PDFs. Fix: one paragraph in [paperless.md](../services/paperless.md), and the dashboard tile could carry a notice.

## f) Things to get done next

The session minted its three rows earlier today (`docs/todo/services.md:101` Office consume path, `:102` the anchors proof, `docs/todo/pipeline.md:213` the hyphenated keys; the first and the third have their queue rows in `TODO_LIST.md:101` and `:102`). The queue's intake rule allows three per session, so nothing new is harvested here: every item below says which existing row owns it or why it is not harvested. The queue is also 91 rows over its ratchet cap (3,646 against 3,555, read 15:39).

| #  | Task                                                                                                                                                            | Impact   | Effort | Category      | Harvest state                                                                           |
| -- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------ | ------------- | --------------------------------------------------------------------------------------- |
| 1  | Repair the Office consume path of Paperless (Tika server pinned to the routes the client calls), then archive the 18 originals and delete their text renderings | Critical | M      | Bug           | Harvested: `docs/todo/services.md:101` (ready)                                          |
| 2  | Deploy and prove the dashboard's anchors: the row's `linked` items name `https://paperless.<domain>`                                                            | High     | S      | Feature       | Harvested: `docs/todo/services.md:102` (blocked: deploy)                                |
| 3  | Refuse an unquoted hyphenated key in every shell file (a gate), and re-run the tests of every shell file the formatter touched                                  | High     | S      | Quality       | Harvested: `docs/todo/pipeline.md:213` (ready)                                          |
| 4  | Reconcile 576 tagged documents against the 550 of the read-back (the plans of passes 1 and 2 against the tag's document list)                                   | Medium   | S      | Quality       | Not harvested: session quota used; first row of the next session on this topic          |
| 5  | Fold the three dashboard-wiring mutations into `scripts/negative-test-lints.sh` as a group with a control                                                       | Medium   | S      | Quality       | Not harvested: quota (e3)                                                               |
| 6  | `archive-corpus-tree --verify <plan>`: the read-back in the tree, in bash, with a test leg                                                                      | Medium   | M      | Feature       | Not harvested: quota (e5, c2)                                                           |
| 7  | `archive-corpus-tree --preview`: a read-only preview of the tag and link passes                                                                                 | Medium   | M      | Feature       | Not harvested: quota (e4, c3)                                                           |
| 8  | Write the unmatched list under `~/.local/state/archive-corpus-tree/` and print its path                                                                         | Medium   | S      | Feature       | Not harvested: quota (e6, c5)                                                           |
| 9  | The deploy summary prints how many commits landed on master after the pinned tree                                                                               | Medium   | S      | Feature       | Not harvested: quota; pipeline library (`docs/todo/pipeline.md`)                        |
| 10 | "API address and browser address" in the integration checklist and in each wiring test                                                                          | Medium   | S      | Documentation | Not harvested: quota; `docs/agents/integration-registry.md`                             |
| 11 | A notice for the owner that Office files vanish in Paperless today (runbook paragraph)                                                                          | Medium   | S      | Documentation | Not harvested: quota; part of row 1's close-out                                         |
| 12 | Start (or rule on) `llama-embeddings` and `llama-reranker`, then let `llm_index` catch up so the new documents are in the semantic index                        | High     | S      | Bug           | Not harvested: another session's stop of 2026-12-30; its library owns it                |
| 13 | Approve the Wise profile in the Wise app so the statements import and the transfer ledger fills; then re-run the link pass (`nix run .#archive-corpus-tree`)    | High     | S      | Owner step    | Not harvested: the owner's hand (g2)                                                    |
| 14 | Decide the link policy for receipts in folders that name no bank (g3); if proposals are wanted, a date window and a currency-aware amount in the link pass      | Medium   | M      | Decision      | Not harvested: waits for the answer                                                     |
| 15 | Upstream bank-sync: decide whether a Wise statement row resolves its transfer id when it looks up documents                                                     | Medium   | M      | Decision      | Not harvested: another repository; recorded in [bank-sync.md](../services/bank-sync.md) |
| 16 | Trash the staging copy (3.2 GB) and the manifest once row 1 has closed                                                                                          | Low      | S      | Cleanup       | Not harvested: depends on row 1                                                         |
| 17 | Diagnose the 21 failing legs of `scripts/test-system-health-walk-cache.sh`, or retire the orphan test                                                           | Low      | S      | Cleanup       | Not harvested: quota; the orphan is the stability library's                             |
| 18 | Fix `deadnix`'s three findings in `modules/nixos/services/integration.nix`, `pkgs/television.nix`, `tests/test-storbi.nix`                                      | Low      | S      | Cleanup       | Not harvested: other sessions' files (read 08:00)                                       |
| 19 | A CHANGELOG entry for the import and the dashboard wiring                                                                                                       | Low      | S      | Documentation | Not harvested: `CHANGELOG.md` was held by other sessions all day                        |
| 20 | The owner keeps or trashes the source archive in `~/Downloads` (the pool staging copy exists until row 1 closes)                                                | Low      | S      | Owner step    | Not harvested                                                                           |

## g) Questions I cannot answer myself

1. **Which of the 163 files the tool left out of Paperless do you want in after all?** The last pass skipped by rule: 87 project assets, 30 media files, 21 saved web pages, 15 bank data exports (CSV and JSON, which belong in bank-sync), 5 files whose names look like secrets, 2 containers, 2 others and 1 junk file. The rule set is mine; the archive policy is yours. The five secret-looking files stay out unless you say otherwise, and their names are not written into this repository.
2. **Will you approve the Wise profile in the Wise app?** bank-sync's journal says the statements of a Wise balance are paused pending an SCA approval; the transfer ledger holds nine rows, so most Wise receipts cannot be matched to a transaction and their rows cannot show a linked document. Nothing on this side can do that step, and a re-run of the link pass after it is one command.
3. **For the 86 receipts in folders that name no bank: proposals or by hand?** The tool can match by amount and date against every transaction with a tolerance window and record a proposal for you to confirm in the dashboard, or it leaves them for you to link there by hand. Proposals cost false candidates; by hand costs your time. I cannot weigh the two for you.

## Self-review

- Every number in the scope table was read in this pass; every number with a time in brackets is marked as remembered. The tag count was read twice through different endpoints (the tag's `document_count` and the documents query), and they agree at 576.
- The 149 consume tasks of the fresh read against the 159 of 09:10: the three pages read reach back to 00:12 and the session's first ten uploads lie before it; the difference is the window, stated in the scope line rather than smoothed over.
- One difference is open and named as such (576 against 550); it is task f4.
- Nothing sensitive is in this file: no account numbers, no tax numbers, no amounts, no transaction descriptions, no names of the export's entity folders. Document ids, tag ids, unit names and vHost names are the only identifiers. One counterparty name appeared in the terminal output of a probe and is not repeated here.
- Section f mints no row: the session's three were minted at 07:11 (two queue rows) and 15:50 (one library row), and the queue is over its cap.
- The report was not deployed into any live state: nothing was switched, started or stopped by this session today.

## Addendum (21:15, on `${rev}`): the read-back is in the tree, 576 is reconciled, the Tika pairing is in the tree, nothing is deployed

**D, done.** `scripts/archive-corpus-tree.sh` has `--verify FILE` (`00fd9ecd2`,
`5d82e080c`): a read-back of a saved plan with GET requests only, one line per
document (`VERIFY-OK`, `VERIFY-DIFF <reason>`, `VERIFY-UNREADABLE`; a differing
day on a document that existed before the run is a `VERIFY-NOTE`, because the
run never re-dates it), the summary `# verify: planned=… ok=… differs=…
unreadable=… notes=…`, exit 2 on a difference. A real `--link` run without
`--unmatched-out` writes the unmatched list under the state home and names it
in the summary. The fixture suite is at 243 checks (35 new, one inversion of
the tag comparison shown red); `checks.x86_64_linux.archive-corpus-tree-selftest`
green in the main tree. The live read-back of pass 3's plan at 20:31:
`planned=644 ok=643 differs=1 unreadable=0 notes=101`. The one difference is
document 1007390, which I re-dated and untagged by hand at 05:41, after that
plan was written; the 101 notes are documents that existed before the run and
keep their own day.

**B, resolved.** Pass 3's plan names 578 distinct documents (644 lines: a file
that lies in two folders is printed twice): 510 existed before the run and 68
were uploaded in it. 576 of the 578 carry `google-drive`; the other two are two
files at the top of the staging root, outside the Drive folder, planned without
the Drive tag. The 550 of the 05:58 read-back were the distinct documents of
the plans of passes 1 and 2, before pass 3 ran. Nothing is missing.

**A correction of section b, row 2.** The renderings are 18 documents uploaded
from a folder named `converted` of the staged tree, ids 1007376 to 1007393:
16 text files, one PDF and one PNG. They stand in for 17 distinct Office
originals (18 files; two folders hold one of them twice).

**E, in the tree (`9c78bde4f`).** `services.tika.package` is
`pkgs/tika-server-standard.nix`: the runnable jar of Tika 3.3.1, the release
paperless-ngx 3.6.2 pairs with, wrapped the way nixpkgs wraps its own build. A
module assertion fails every evaluation of a host whose Tika is not of the 3.x
line; `checks.x86_64-linux.paperless-tika-routes` starts the paired server
inside the build and reads a marker through the three routes the client calls
(green on 3.3.1; red on 4.3.0 on the two text routes, which answer 404 there);
the post-deploy battery reads the route on the running server. Proven from the
main tree: the assertion fires on a configuration pinned back to nixpkgs' Tika
(the error names both versions), the evo-x2 toplevel evaluates, the check
builds, `statix` is green; the three findings of `nix-import-lint` are two
other sessions' untracked sops files. The runbook is
[paperless.md](../services/paperless.md), "The Tika pairing"; the integration
checklist has the rule of the two addresses (item 14).

**A, open.** The memory guard tripped every ten minutes all evening (ten trips
in the hour before 20:36), so the deploy's entry gate refused every window
between 15:10 and 21:15; nothing was switched by this session. A waiter reports
the first calm hour until 00:30.

**E4, prepared.** `meta/all-office.tsv` (session scratch) restores the kinds
the staging step gave the 18 Office files; a dry run with it plans
`document=662 upload=17 exists=645`: nine Word and eight Excel uploads, the
eighteenth file being the twin of another. After the deploy, in this order: the
upload, the read of each new document's text, the deletion of the 18 renderings
(ids 1007376 to 1007393), and the removal of `converted/` from the staged tree,
so that no later run uploads the renderings again.

**Self-review.** Every number of this addendum was read in this pass (the
commit ids from `git log`, the plan from the dry run of 20:48, the read-back
from its own output). Nothing sensitive is in it. The queue row of the Office
consume path left the queue when its fix reached the tree; its library row
(`docs/todo/services.md`) is `[blocked:deploy]`.
