# Paperless `PAPERLESS_CONSUMER_DELETE_DUPLICATES` review: status and self-review

- **Session:** 2026-12-02 15:19 to 17:20 CET, review only (no repo edits, no deploys)
- **Tree:** session started at `82cb44979`, HEAD at close-out `819b3c649` (daemon commits by other sessions in between)
- **Scope:** the one setting `PAPERLESS_CONSUMER_DELETE_DUPLICATES` and everything it touches. Nothing else was researched.
- **Boot:** `9d597963` throughout the session (no reboot signature seen)

## a) Fully done (each claim names its evidence)

| #  | Item                                                                | Evidence                                                                                                                                        | Privilege                     |
| -- | ------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------- |
| 1  | Setting located, declared once                                      | `modules/nixos/services/paperless.nix:648` = `true`; repo-wide grep finds no second declaration                                                 | lars                          |
| 2  | Parser accepts `true` on the live version                           | 3.5.1 source `paperless/settings/parsers.py:13-29` (`str_to_bool`), read from the store path the live unit runs (`06sy7q…-paperless-ngx-3.5.1`) | lars                          |
| 3  | No UI/DB override exists for this key                               | `rg` over `paperless/config.py`, `models.py`, migrations: zero hits                                                                             | lars                          |
| 4  | Same `EnvironmentFile` on all four live units                       | `/run/current-system/etc/systemd/system/paperless-{consumer,task-queue,scheduler,web}.service`                                                  | lars                          |
| 5  | Check site and semantics on 3.5.1                                   | `documents/consumer.py:1052-1103` (`ConsumerPreflightPlugin.pre_check_duplicate`), `documents/tasks.py:185-281`                                 | lars                          |
| 6  | Check runs first, before OCR, barcodes, workflows, AI               | `documents/tasks.py:201-216` plugin order                                                                                                       | lars                          |
| 7  | Match = SHA-256 vs original AND archive checksum, trash included    | `documents/utils.py:217`, `consumer.py:1056-1062` (`global_objects`)                                                                            | lars                          |
| 8  | Rejection unlinks the incoming file and marks the task FAILED       | `consumer.py:1082`, `:1096`                                                                                                                     | lars                          |
| 9  | No second check at save time, no unique index on `checksum`         | `documents/models.py:277-293` (`db_index=True` only), `consumer.py:271-279`, `:901-911`                                                         | lars                          |
| 10 | Setting is live on 3.5.1                                            | 13 rejections in the journal 10:39 to 13:15 today (the message exists only inside the enabled branch)                                           | lars, `journalctl`            |
| 11 | Archive holds live byte-identical duplicates from after the setting | export manifest of 2026-11-21: 4900 docs, 23 duplicate groups, 22 all-live, all added 2026-10-28 to 2026-11-11, pair spread 0 to 29 s           | lars (file is world-readable) |
| 12 | Failed-task alert is latched                                        | `paperless_tasks_failed_unack_total` 3514 at 15:2x, 3574 at 17:20; `consume_file` 2164                                                          | lars                          |
| 13 | Test coverage exists                                                | `tests/test-paperless.nix:223` asserts the rendered env in the VM test                                                                          | lars                          |

Working data: `~/.cache/paperless-dup-review/docs.jsonl` (4900 document records pulled from `/mnt/pool/services/paperless/export/manifest.json`).

## b) Partially done

1. **Race diagnosis.** Source reading shows the window (check at task start, row written at task end) and `PAPERLESS_TASK_WORKERS = 2` (`paperless.nix:629`, `settings/__init__.py:716`). The 22 pairs fit it. NOT proven by experiment.
2. **Trash window.** "30 days" is the paperless default quoted from the module comment; the purge-age setting was not read.
3. **CI red run 46884809252.** Looked once at the failed log (vm-tests matrix, fetch stage). Failure class not named.
4. **Scanner claim.** `scanner.md:38` and `:70` read, `scan-to-paperless.sh` grepped. The `status` subcommand's own "duplicates" line was not read.
5. **PDF edit/merge/split paths.** Call sites listed (`bulk_edit.py:562-1122`). Behaviour under rejection not traced.

## c) Not started

- Producer-side SHA-256 dedupe for bulk importers
- Fixing `scanner.md` lines 38 and 70
- Correcting the module comment at `paperless.nix:639-647`
- `PAPERLESS_TASK_WORKERS` decision (keep 2 or go to 1)
- Duplicate census and prune after today's import
- Alert that separates `document_already_exists` from real failures
- TODO rows in `TODO_LIST.md` and `docs/todo/services.md` for the above
- Runbook update in `docs/services/paperless.md`

## d) Got wrong or dropped

1. **Skipped the routing-table pre-read.** `docs/agents/integration-registry.md` was not opened and `docs/services/paperless.md` was read only around three line ranges.
2. **Did not find out what today's import is.** The consumer-journal grep for consume paths returned nothing and I stopped there. The producer of the `bunq_invoice_*.pdf` files is unknown.
3. **Live worker count not confirmed.** The `pgrep` returned empty (bad pattern) and I fell back to the config value.
4. **Live env value not read directly.** The env file is `paperless`-owned. Proof is behavioural (journal), which I stated, but the 2026-10-19 proof I cited was on 3.1.x, not 3.5.1.
5. **Did not read 3.1.3 source.** The November pairs were stored under 3.1.3; I assumed the same code shape.
6. **The 2164 failed `consume_file` tasks were not broken down.** Most predate the journal window (2026-11-25 17:14), so the journal cannot answer it; the DB can, and I did not reach it.
7. **`archive-qonto-corpus.sh` read only to line 570.** Whether it applies metadata to the existing document after a duplicate was not checked. Finding 2 (metadata loss) may be wrong for that path.
8. **The alternative explanation for 3 to 29 s spreads was not excluded** (task queue backlog delaying the second preflight past the first commit would mean the setting failed outright, which is worse).
9. **No `--logs` classification of the CI run** despite the system note asking for it.
10. **Originals `0600`** blocked a today-census; I did not look for another route (exporter run, DB as the `paperless` user).

## e) What we should improve

1. **Close the race at the producers.** Every bulk importer should check SHA-256 against the API before delivering (the pattern in `scripts/archive-qonto-corpus.sh:525-529`).
2. **Decide on worker count.** `PAPERLESS_TASK_WORKERS = 1` closes the same-poll case and halves OCR throughput.
3. **Decide which path wins metadata** (mail attachment vs bank-sync). Options: reorder delivery, or patch metadata onto the surviving document when a task returns `duplicate_of`.
4. **Separate metric for rejections.** `paperless_tasks_duplicate_rejected_total` plus a breakdown of failed `consume_file` by status message, so the latch does not hide real failures.
5. **Acknowledge or clear the 3574 failed-task backlog**; until then the Gatus check says nothing.
6. **Correct the two scanner lines** to "re-delivery of the same file".
7. **State the limit in the module comment**: byte-identical only, sequential arrivals only.
8. **Negative test**: two identical files dropped together into a VM-test consume dir must yield one document. Today it would yield two.

## f) Next (ordered)

1. `[owner]` Decide: pause today's import until the importer dedupes by SHA-256?
2. `[owner]` Decide which path's metadata wins (mail vs bank-sync).
3. Fix `docs/services/scanner.md:38` and `:70`.
4. Correct `paperless.nix:639-647` comment.
5. Identify today's importer (producer of `bunq_invoice_*.pdf`, `*.docx` drops).
6. Read the rest of `archive-qonto-corpus.sh` `upload_document`.
7. Query failed `consume_file` tasks by status message (as `paperless`).
8. Confirm live worker count (`/proc` or journal overlap).
9. Read 3.1.3 `tasks.py` to confirm same plugin order for the November pairs.
10. Read `docs/agents/integration-registry.md` paperless entry.
11. Read `PAPERLESS_TRASH` purge-age default in 3.5.1.
12. Add SHA-256 pre-check to the importer from item 5.
13. Decide `PAPERLESS_TASK_WORKERS`.
14. Add duplicate-rejected metric to the tasks collector.
15. Break down failed `consume_file` in the collector.
16. Acknowledge `document_already_exists` tasks.
17. Clear the remaining failed-task backlog to 0.
18. Rerun the export, then run the duplicate census including today.
19. Prune live duplicates (keep which copy is item 2's answer).
20. Add VM negative test for concurrent identical files.
21. Update `docs/services/paperless.md` "Duplicate documents" section.
22. Read `scan-to-paperless.sh status` duplicate line and correct if wrong.
23. Trace `bulk_edit.py` paths under rejection.
24. Add TODO rows to `TODO_LIST.md` and `docs/todo/services.md`.
25. Harvest this report's items into the domain library.
26. `--logs` classify CI run 46884809252.
27. Note the export manifest mtime (2026-11-21) against the directory mtime (2026-12-02) in the backup row.
28. Check whether `inboxclean paperless` dedupes before upload.
29. Check whether paperless mail rules dedupe.
30. Decide on a near-duplicate review step for the scan campaign.
31. Write the trash-restore rule into the runbook.
32. Expose the env file value through the tasks collector (read-only proof of delivery).
33. Re-verify on the next paperless version bump (pin this report in the runbook).
34. Session-start probe for the next session: pending queue was 75 at 17:20.
35. Re-rank NOW block after items 1 and 2 are answered.

## g) Questions I cannot answer myself

1. Which copy should own a document when the same bytes arrive from mail and from bank-sync: the mail copy (subject title) or the bank-sync copy (invoice date, number, tags)?
2. A bulk import is running today (13 rejections, 75 tasks pending at 17:20). What is it, and should it pause until it dedupes?
3. After today's import: prune the live duplicates automatically (keeping the oldest), or list them for manual review first?
