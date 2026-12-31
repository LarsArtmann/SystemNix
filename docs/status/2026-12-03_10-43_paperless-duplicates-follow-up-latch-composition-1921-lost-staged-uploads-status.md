# Paperless duplicates follow-up: the failed-task latch is mostly lost uploads, not duplicate rejections. Status and self-review

- **Created:** 2026-12-03 10:43 CET, agent session (Crush), backlog basis `docs/status/2026-12-02_17-20_paperless-consumer-delete-duplicates-review-race-live-dupes-status.md` and `docs/status/2026-12-03_06-01_paperless-ngx-setup-assessment-ingest-stall-embeddings-hard-dependency-latched-alerts-self-review-status.md`
- **Session:** 2026-12-03 07:27 CET (first probe) to 10:45 CET (this report). Read-only throughout: no repo edit before this file, no config change, no deploy, no restart, no DB write, no TODO edit.
- **Tree:** `db8814022` at session start, `1a5c8e2a3` at report time (daemon commits by other sessions). Working tree clean at 10:43.
- **Scope:** the follow-ups of the 17:20 duplicate-setting review, and what its open items 5, 7 and 15 (importer identity, failed `consume_file` by message, collector breakdown) led to. Nothing else was researched.
- **Boot:** `9d597963` throughout (same boot as both earlier reports).
- **Privilege:** `sudo -n true` returned 0 in this shell. Database reads ran as `postgres` with `default_transaction_read_only=on` and `timezone=Europe/Berlin` (passed through `sudo -u postgres env PGOPTIONS=...`; verified with `show timezone`). Two `ls` of `/proc/<pid>/root/tmp` ran as root. Journal, process list and unit files as `lars`.

## Headline at report time (10:45 CET)

The failed-task alert is latched at 4,012 and duplicate rejections are 121 of them (3 percent). The larger parts: 1,921 accepted uploads whose staged file was gone when the task ran, 1,825 `bulk_update` failures (the embeddings outage the 06:01 report diagnosed), 125 other real consume errors, 15 `llm_index`, 5 `sanity_check`. The live archive holds 31 duplicate checksum groups (31 extra copies), 9 more groups than the 2026-11-21 export showed. No fix was made in this session.

## Scope line: verified here, not verified here

**Verified here (each number below is one of these reads):**

- Read in full: the two status reports named above, `TODO_LIST.md` header and NOW block (lines 1 to 60), `docs/services/scanner.md:22-73`, `docs/services/paperless.md:108-143`, the head of `~/.local/state/nextd/NEXT.md`.
- Read in part: `modules/nixos/services/paperless.nix:626-665`, `:1436-1545`, `:1640-1689`. Rows `docs/todo/services.md:76`, `:598`, `docs/todo/monitoring.md:154`. `docs/agents/integration-registry.md`: grep hits only (lines 9, 18, 29, 243 to 250).
- Live reads 07:42 to 07:55 CET: unit file of `paperless-task-queue.service`, process list through `scripts/redact-argv.sh`, `findmnt /tmp`, `journalctl --list-boots`, `/proc/1448055/root/tmp`, task table (columns, status census, failure classes, per-day counts, the 2026-11-07 batch), document table (columns, counts, duplicate groups), `auth_user`.
- Live reads re-run for this report 10:45 CET: unacknowledged failures by type, duplicate groups, queue depth, `paperless_tasks.prom`.

**NOT verified here:**

- Why the 1,768 tasks of the 2026-11-07 batch waited up to almost four days, and which event removed their staged files. The journal starts 2026-11-26; no deploy log was read.
- That a stop of `paperless-task-queue.service` removes the scratch directory. Derived from the unit settings and systemd's `PrivateTmp` semantics; never witnessed.
- Whether `redis-paperless` survives a reboot. Tasks that vanished without a failed row are not counted anywhere in this report.
- Which program made the API uploads. Inferred from task metadata only; InboxClean's config, journal and ledger were not opened.
- Whether any lost upload was sent again later.
- The 31 duplicate groups one by one (task overlap, trigger source).
- The 542 failures of the "cannot consume staged file (other)" class row by row. They are counted through a broad pattern only.
- The per-day table counts paths without spaces only (1,378 of the 1,921).
- Trash purge age, the 3.1.3 source, the rest of `archive-qonto-corpus.sh`, the `bulk_edit.py` paths, the `scan-to-paperless.sh status` line.
- `nix flake check`, VM tests, builds. None run.
- CI run 46884809252 by itself. The probe classifies `nix-check.yml` as a whole as "auth/fetch of a private input (audiblesync)".

## a) Fully done

Read-only work. No fix.

| #  | Item                                                                                                                                                                                                                                                                                                                                                                         | Evidence                                                                                                                                                                                 | Privilege      |
| -- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------- |
| 1  | Session-start probe run with `--logs`: 4 of 9 workflows green; 4 of the 5 red ones fail on auth/fetch of a private input; queue 3,580 open (2,454 ready), +23 in 7 days; 10 failed units, `paperless-exporter.service` among them                                                                                                                                            | `~/.cache/paperless-dup-review/probe.log`                                                                                                                                                | lars           |
| 2  | Both earlier paperless reports read in full; existing rows located: `docs/todo/services.md:76` (duplicate cleanup, `[blocked:user]`), `:598` ("75 unacknowledged FAILED tasks", `[ready]`, count stale), `docs/todo/monitoring.md:154` (`[ready]`); no `TODO_LIST.md` row for the race or for a rejection metric; the 06:01 report harvested nothing and proposed three rows | files                                                                                                                                                                                    | lars           |
| 3  | `sudo -n` works in this shell                                                                                                                                                                                                                                                                                                                                                | `sudo -n true`, rc 0                                                                                                                                                                     | lars           |
| 4  | Live worker count is 2                                                                                                                                                                                                                                                                                                                                                       | `pgrep -af`: MainProcess pid 1448055, `ForkPoolWorker-584` (2724570), `ForkPoolWorker-587` (3945160); `ExecStart=.../06sy7q387...-paperless-ngx-3.5.1/bin/celery --app paperless worker` | lars           |
| 5  | Unacknowledged failures 4,012 at 10:45: `consume_file` 2,167, `bulk_update` 1,825, `llm_index` 15, `sanity_check` 5; the prom file shows the same four lines                                                                                                                                                                                                                 | task table, `/var/lib/prometheus-node-exporter/textfile_collectors/paperless_tasks.prom`                                                                                                 | postgres, lars |
| 6  | Acknowledged failures: `consume_file` 141, `llm_index` 32, `train_classifier` 31, `sanity_check` 4, `bulk_update` 2, `mail_fetch` 1                                                                                                                                                                                                                                          | status census                                                                                                                                                                            | postgres       |
| 7  | `consume_file` failures split: 230 duplicate rejections (121 unacknowledged, 2026-10-30 to 12-03; 109 acknowledged, 09-22 to 10-29) and 2,078 others (2,046 unacknowledged, 32 acknowledged)                                                                                                                                                                                 | `result_data ? 'duplicate_of'`                                                                                                                                                           | postgres       |
| 8  | By owner and trigger: `admin` (id 2) `api_upload`: 121 unacknowledged and 39 acknowledged rejections, 1,978 unacknowledged and 31 acknowledged other failures; `lars` (id 3) `web_ui`: 70 acknowledged rejections, 68 unacknowledged and 1 acknowledged other failures                                                                                                       | `owner_id`, `trigger_source`                                                                                                                                                             | postgres       |
| 9  | 1,921 failed tasks read "Cannot consume /tmp/paperless/tmp.../...: File not found.": 1,853 `admin` API uploads and 68 `lars` web uploads, 2026-10-30 to 12-03 (October 4, November 1,916, December 1)                                                                                                                                                                        | `error_message LIKE '%: Cannot consume /tmp/paperless/%File not found.%'`                                                                                                                | postgres       |
| 10 | The remaining 157 consume failures: office to PDF conversion 54 (53 on 2026-12-02), `SubprocessOutputError` 69, "Cannot produce archive PDF for image" 12, page size 8, CMYK 5, worker killed 6 (SIGTERM 5, SIGKILL 1), Ghostscript 1, PostgreSQL connection 1, other 1                                                                                                      | class per month                                                                                                                                                                          | postgres       |
| 11 | The 2026-11-07 batch: 1,768 lost-upload tasks, created 2026-11-03 09:01 to 11-06 22:03, started 11-07 02:43:31, last one done 06:06:12                                                                                                                                                                                                                                       | batch query                                                                                                                                                                              | postgres       |
| 12 | Lost uploads per day (paths without spaces only): 10-30: 3, 10-31: 1, 11-02: 95, 11-05: 4, 11-06: 1, 11-07: 1,266, 11-14: 1, 11-27: 7                                                                                                                                                                                                                                        | per-day query                                                                                                                                                                            | postgres       |
| 13 | Where uploads are staged: `/tmp` is tmpfs (48 GB); `paperless-task-queue.service` has `PrivateTmp=true`; `paperless-web.service` has `PrivateTmp=true` and `JoinsNamespaceOf=paperless-task-queue.service`; `/proc/1448055/root/tmp` contains `paperless/`; the host's `/tmp/paperless` does not exist                                                                       | `findmnt`, unit files, `ls`                                                                                                                                                              | lars, root     |
| 14 | Live archive (document counts read 07:5x, groups re-read 10:45): 6,559 documents, 0 in trash, 31 checksum groups with more than one live document, 62 copies, 31 extra, first and last added 2026-10-28 and 2026-12-02 (the 2026-11-21 manifest had 23 groups)                                                                                                               | duplicate-group query                                                                                                                                                                    | postgres       |
| 15 | Collector and alert as built: `paperless_tasks_failed_unack_total` counts `status='failure' AND NOT acknowledged` over all task types with no class split (`paperless.nix:1472`); Gatus "Paperless Failed Tasks" requires that gauge to be 0 (`:1671`); the module comment at `:639-648` describes the 2026-09-03 case only                                                  | file read                                                                                                                                                                                | lars           |
| 16 | Doc over-claims located: `docs/services/scanner.md:38` ("hash dedup makes an accidental true double harmless, live-proven 2026-10-19") and `:70` ("ADF jam re-feeds are silently dropped by hash")                                                                                                                                                                           | file read                                                                                                                                                                                | lars           |
| 17 | Queue at 10:45: 18 pending, 7 started (`paperless_tasks_pending_total 25`)                                                                                                                                                                                                                                                                                                   | task table, prom file                                                                                                                                                                    | postgres, lars |

## b) Partially done

1. **Importer identity.** API tasks of `admin` carry mail-shaped overrides (`title` is a mail subject such as "Details zum Projektstart", `created`, `correspondent_id`, `remote_ocr`, `tag_ids`), and the file names are mail inline images (`image001.png`, `inline`, `Outlook-....png`, `kewdbaq.jpeg`) and office attachments (`CV Lars Artmann.docx`, `Bewerbung Lars Artmann v4.pptx`). That points to a mail-attachment sync through the API, most likely InboxClean's papersync. Not confirmed from InboxClean's config, journal or ledger. S to M.
2. **Loss mechanism.** The scratch directory is private to the task-queue unit, so a stop of that unit should remove every file staged and not yet consumed. The 06:01 report proved one such stop each night (the exporter's `Conflicts=` at 01:30); deploys and reboots are the others. Not witnessed, not correlated with a specific stop. M.
3. **The 542 "other staged file" rows.** Counted as lost uploads only because the broad pattern totals 1,921 = 1,374 + 542 + 5. None was read on its own. S.
4. **Tasks lost without a trace.** `redis-paperless` durability was not checked. If the broker loses queued tasks on a reboot, those uploads have no failed row and no alert. S.
5. **The 31 duplicate groups.** Counted only. Per-group task overlap (did the two consume tasks run at the same time), trigger source and producer were not queried. S.
6. **Per-day table.** Counts file names without spaces only. S.
7. **`/tmp` cleanup rules.** A grep for tmpfiles rules on `/tmp` in `/etc/tmpfiles.d/` returned nothing; the rendered file was not opened. S.
8. **`docs/agents/integration-registry.md`.** Grep hits only, for the third session running. S.
9. **CI run 46884809252.** Classified only through the probe's per-workflow verdict. S.

## c) Not started

All of it. The owner's instruction for this session was to report and wait.

- Fixing `docs/services/scanner.md:38` and `:70`
- Correcting the comment at `modules/nixos/services/paperless.nix:639-648`
- Collector: separate gauges for duplicate rejections and lost staged uploads, rejections out of the failure latch
- Durable staging (`PAPERLESS_SCRATCH`) or a drain before the task-queue stops
- Re-upload of the 1,921 lost uploads
- Acknowledging the 121 duplicate rejections, the 1,825 `bulk_update` failures, or the rest of the 4,012
- Per-group characterization of the 31 duplicate groups; pruning them
- `PAPERLESS_TASK_WORKERS` decision; a checksum claim at the preflight (upstream)
- `docs/services/paperless.md` "Duplicate documents" section; re-stamping `docs/todo/services.md:598`
- Harvest into `TODO_LIST.md` and the domain libraries (see "Harvest state")
- Trash purge age on 3.5.1; the 3.1.3 `tasks.py`; rest of `archive-qonto-corpus.sh`; `bulk_edit.py` under rejection; the `scan-to-paperless.sh status` duplicate line; the mail-rule table
- VM tests (two identical files together; a staged upload surviving a task-queue restart)
- The TODO gate's WARN counts (`session-start-probe.sh --gate`)

## d) TOTALLY FUCKED UP

### Live problems in the system (severity: user-facing first)

1. **1,921 accepted uploads never became documents.** The API answered each upload with a task; when the task ran, the staged file was gone. 1,768 of them are one batch that waited up to almost four days in the queue (2026-11-03 to 11-07). 68 are the owner's own uploads through the web UI. Whether anything was sent again later is unknown. The alert that should have said so was already red on other rows. Blocks users.
2. **The latch says nothing.** 4,012 unacknowledged failures of six different meanings (1,825 embeddings outage, 1,921 lost uploads, 125 other consume errors, 121 duplicate rejections, 15 `llm_index`, 5 `sanity_check`) sit behind one gauge and one red check. Blinds monitoring.
3. **The staging area is volatile by construction.** Uploads are staged in a tmpfs private to the task-queue unit, and that unit stops every night (exporter), at every deploy and at every reboot. As long as a queued upload can wait past a stop, the class repeats. Inference from unit settings; not witnessed.
4. **31 duplicate checksum groups are live**, 9 more than on 2026-11-21. The 17:20 finding stands: the setting rejects a later arrival, not two arrivals inside one task duration.
5. **Docs and the module comment still over-claim** the scanner jam case (`scanner.md:38`, `:70`, `paperless.nix:639-648`).

### Session cost of my own errors

Nine of about twenty-five database calls were retries of my own mistakes:

1. **The read-only guard was not active for the first two batches.** I exported `PGOPTIONS` in my shell; `sudo` reset the environment, so `default_transaction_read_only` and the timezone never reached the session. Every statement was a `SELECT`; nothing was written. The timestamps of that batch printed in UTC. Fixed by passing the variable through `sudo -u postgres env PGOPTIONS=...` and checking `show timezone`.
2. **A guessed column.** `column "error_type" does not exist`; the value is in `result_data->>'error_type'`. The same lesson the 06:01 report wrote down (read `information_schema.columns` first), repeated after reading it.
3. **One query printed about 1,500 lines** because I grouped on the full error message and every message carries its file name. No output cap.
4. **A pattern that stopped at a space** split "File not found" into two classes; the follow-up query returned nothing; the broad `LIKE` settled it.
5. **Three hours of probing and no edit.** The working tree was clean at the end.

### Corrections to the 17:20 report

1. **Finding 4 (rejections are failed tasks, the alert is latched) is true and misleading.** Rejections are 121 of 4,012. Separating them is still right; it does not make the alert meaningful.
2. **Item e.1 and f.12 ("add a SHA-256 pre-check to the importer") does not close the race.** Reasoning, not experiment: a check before upload cannot see a copy that is itself still in the queue, and the window is the task duration (OCR, about 16 s per document on this box), not the upload interval. Inside one importer run the fix is a per-run set of content hashes; between two paths (mail and importer) it needs serialized workers or a checksum claim at the preflight in paperless.
3. **Item d.2 ("today's importer unknown").** Now inferred: a mail-attachment sync through the API as `admin` (b.1).
4. **Duplicate count.** 23 groups on the 2026-11-21 manifest, 31 live today.
5. **Item d.3 ("live worker count not confirmed").** 2, confirmed.
6. **Item d.6 ("the 2,164 failed `consume_file` tasks were not broken down").** Done in this session: 121 rejections, 1,921 lost uploads, 125 other.

### Self-review

**What did you forget?**

- To cap output and to check that a safety setting reached the process I meant to protect (the same lesson the 06:01 report recorded, one report later).
- To finish the core question first: the 31 groups are still uncharacterized while I followed the latch.
- To read the integration registry before service work, for the third session.
- To write anything down between 07:55 and the report: no row, no doc fix, no note.
- The two external-human items in the dispatch queue (`LarsArtmann/emeet-pixyd#26`, `LarsArtmann/typespec-asyncapi#295`) were seen and not reported until now.

**What could you have done better?**

- One guarded, output-capped query file under `~/.cache/paperless-dup-review/`, run once, instead of ad-hoc batches.
- Characterize the 31 duplicate groups (task start and end overlap) before opening the latch; that was the session's own subject.
- Land the two doc fixes in the first ten minutes; they needed no answer from anyone.

**What could you still improve?**

- The collector split (e.3), durable staging (e.1), the uploader contract (e.2), the backlog triage (e.4), the docs (e.6), and the rows (Harvest state).

## e) WHAT WE SHOULD IMPROVE

### Design (paperless)

1. **Durable staging.** Move `PAPERLESS_SCRATCH` to a directory under `/mnt/pool/services/paperless` (the task-queue unit's `ReadWritePaths` already covers the parent; the other units were not read) with a cleanup rule for files no task references; or drain the queue before the task-queue unit stops. Closes the lost-upload class across stops. Needs a VM test (a staged upload survives a task-queue restart) and a deploy. Impact H, effort M.
2. **Uploader contract.** Any program that uploads through the API reads the task result and sends the file again when the task fails or the file is lost. The InboxClean side lives in its own repo. Impact H, effort M.
3. **Collector classes.** `paperless_tasks_duplicate_rejected_unack` and `paperless_tasks_staged_file_lost_unack` as their own gauges, rejections out of `paperless_tasks_failed_unack_total`, and the queue-age gauge the 06:01 report proposed (its f4). Impact H, effort S.
4. **Backlog triage by class.** Acknowledge 121 rejections; re-upload 1,921; acknowledge 1,825 `bulk_update` once the index step is non-fatal (06:01 f3); review 125. Each is one owner go. Impact H, effort S each.
5. **The nightly stop.** Decide whether the exporter may keep stopping web, consumer, task-queue and scheduler (06:01 f41). Impact M, decision.
6. **Docs.** `scanner.md:38` and `:70` to "re-delivery of the same file"; the module comment to state byte-identical and later-arrival only; `docs/services/paperless.md` "Duplicate documents" to carry the limits, the trash-restore rule, the lost-upload rule and both pinned reports; `docs/todo/services.md:598` count 75 to 4,012. Impact M, effort S.
7. **The race.** A per-run set of content hashes in every uploader; then `PAPERLESS_TASK_WORKERS` or an upstream checksum claim for the two-path case. Impact M, effort S to M.
8. **Prune the 31 extra copies** once the owner picked which copy stays. Impact L, effort S.

### Process (mine, for the next session)

9. **Guarded reads by construction.** `sudo -u postgres env PGOPTIONS='-c default_transaction_read_only=on -c timezone=Europe/Berlin' psql ...`, then `show timezone` once. A bare `export` does not survive `sudo`.
10. **Cap every probe.** `| head -40`, and group on a class, never on a message that carries a file name.
11. **Columns before queries.** `information_schema.columns` for each table, once per session.
12. **Core first.** The question's own object (the 31 groups) before what it leads to.

## f) Next (ranked by impact)

Impact: C critical, H high, M medium, L low. Effort: S under 30 min, M 30 min to 2 h, L over 2 h.

| #  | Task                                                                                                                                                                                 | Impact | Effort | Category |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------ | ------ | -------- |
| 1  | Owner answers g.1 to g.3                                                                                                                                                             | C      | S      | Decision |
| 2  | Fix `docs/services/scanner.md:38` and `:70` ("re-delivery of the same file", not a re-scan)                                                                                          | M      | S      | Docs     |
| 3  | Correct the comment at `modules/nixos/services/paperless.nix:639-648` (byte-identical only; a later arrival only)                                                                    | M      | S      | Docs     |
| 4  | Collector: add the two class gauges, take rejections out of the failure latch, update the HELP lines; verify by eval and by running the new queries read-only (merges with 06:01 f6) | H      | S      | Feature  |
| 5  | Find the source of the 1,921 lost uploads (uploader ledger) and send them again, dry-run first                                                                                       | C      | M      | Bug      |
| 6  | Decide durable staging and implement it, with the VM test "a staged upload survives a task-queue restart"                                                                            | C      | M      | Bug      |
| 7  | Acknowledge the 121 duplicate-rejection tasks (after g.3)                                                                                                                            | H      | S      | Cleanup  |
| 8  | Acknowledge the 1,825 `bulk_update` failures once the index step is non-fatal (06:01 f3, f5)                                                                                         | H      | S      | Cleanup  |
| 9  | Review the 125 other unacknowledged consume errors (office conversion 53 on 12-02, `SubprocessOutputError`, CMYK, page size)                                                         | M      | M      | Bug      |
| 10 | Characterize the 31 duplicate groups: task start and end overlap, trigger source, producer                                                                                           | M      | S      | Bug      |
| 11 | Decide `PAPERLESS_TASK_WORKERS`, or file the upstream checksum-claim issue after the verify-before-filing gate                                                                       | M      | M      | Decision |
| 12 | Prune the 31 extra copies once g.1 is answered                                                                                                                                       | L      | S      | Cleanup  |
| 13 | Rewrite `docs/services/paperless.md` "Duplicate documents": limits, trash-restore rule, lost-upload rule, pinned reports                                                             | M      | S      | Docs     |
| 14 | Re-stamp `docs/todo/services.md:598` (75 to 4,012, by class)                                                                                                                         | M      | S      | Docs     |
| 15 | Harvest at most 3 queue rows with library twins, deduped against the 06:01 proposals (see "Harvest state")                                                                           | M      | S      | Docs     |
| 16 | Confirm the importer from InboxClean's config and journal; read its ledger for the lost rows                                                                                         | M      | S      | Bug      |
| 17 | Check `redis-paperless` durability: do queued tasks survive a reboot, and how many uploads vanished without a failed row                                                             | H      | S      | Bug      |
| 18 | Correlate the 11-02 (95) and 11-27 (7) losses with deploys and reboots from `/var/log/systemnix-deploys` and the boot list                                                           | M      | S      | Bug      |
| 19 | Prove the stop-removes-scratch mechanism (VM test leg or a throwaway unit)                                                                                                           | M      | S      | Quality  |
| 20 | Read the rendered `/etc/tmpfiles.d/` rules for `/tmp` and the `PAPERLESS_SCRATCH` handling in `paperless.nix`                                                                        | L      | S      | Docs     |
| 21 | Add the queue-age gauge and alert (06:01 f4) together with item 4                                                                                                                    | H      | S      | Feature  |
| 22 | Decide the exporter's nightly stop of the four app units (06:01 f41)                                                                                                                 | M      | M      | Decision |
| 23 | Read the rest of `scripts/archive-qonto-corpus.sh` `upload_document` (metadata on the surviving document)                                                                            | L      | S      | Bug      |
| 24 | Read the trash purge-age default on 3.5.1 and the module's `PAPERLESS_TRASH_*` settings                                                                                              | L      | S      | Docs     |
| 25 | Read the 3.1.3 `tasks.py` plugin order for the November pairs                                                                                                                        | L      | S      | Docs     |
| 26 | Read the `scan-to-paperless.sh status` duplicate line and correct it if wrong                                                                                                        | L      | S      | Docs     |
| 27 | Trace the `bulk_edit.py` paths under rejection                                                                                                                                       | L      | S      | Docs     |
| 28 | VM test: two identical files dropped together (characterization of today's behaviour)                                                                                                | M      | S      | Quality  |
| 29 | Read the mail-rule table (`paperless_mail_mailrule`) for two rules matching one message                                                                                              | M      | S      | Bug      |
| 30 | Record the guarded-query recipe in `docs/agents/monitoring.md`                                                                                                                       | L      | S      | Docs     |
| 31 | Run `scripts/session-start-probe.sh --gate` for the TODO gate's WARN counts                                                                                                          | L      | S      | Docs     |
| 32 | `--logs`-classify CI run 46884809252 by itself                                                                                                                                       | L      | S      | Pipeline |
| 33 | Session-start probe for the next session: queue 25 at 10:45, unacknowledged failures 4,012                                                                                           | L      | S      | Docs     |

## g) Questions I cannot answer myself

1. **Which copy of a duplicate stays, now and going forward?** For the 31 live groups: the oldest copy, or the one with the richer metadata? And when the same bytes arrive from mail and from an importer, which path's title, date and tags should win?
2. **How should staging become durable?** Moving `PAPERLESS_SCRATCH` onto `/mnt/pool/services/paperless` puts OCR and conversion scratch on the QLC pool and inside the nightly snapshots, in exchange for uploads that survive a stop. The alternative is leaving paperless as it is and making every uploader re-send after a loss. Which one do you want?
3. **What may an agent session do to the production system without asking each time?** (a) deploy, (b) write to the paperless database (acknowledge failed tasks, delete duplicate copies), (c) neither. `TODO_LIST.md` row "Deploy authority: queue-fired vs user-manual `nix run .#deploy`" has asked the deploy half since 2026-09-21.

## Harvest state

Nothing harvested. Reason, recorded here as the rules allow: the owner asked for this report and then a wait, and the intake rule caps new queue rows at 3 per session.

Existing rows this report touches, found by grep and not yet re-stamped:

- `docs/todo/services.md:598` ("Clean + triage the 75 unacknowledged FAILED paperless tasks"): covers f.7 to f.9 and f.14; the count is 4,012 today, by class in a.5 to a.10.
- `docs/todo/services.md:76` ("...duplicate cleanup...", `[blocked:user]`): covers f.12.
- `docs/todo/monitoring.md:154` ("Alert on the paperless FAILED-task backlog actually reaching a human"): covers f.4 and f.21.

Proposed queue rows, paired with twins in `docs/todo/services.md` and `docs/todo/monitoring.md`, ready for a go:

- **Paperless: make upload staging durable (1,921 accepted uploads lost at task start since 2026-10-30)** (f.5, f.6, f.17).
- **Paperless tasks collector: split duplicate rejections and lost staged uploads out of the failure latch, add queue age** (f.4, f.21; merges with 06:01 f6 and f4).
- **Paperless: triage the 4,012 unacknowledged failed tasks by class** (f.7 to f.9; a re-stamp of `services.md:598`, not a new row).

## Artifacts left on disk

`~/.cache/paperless-dup-review/probe.log` (session-start probe output). No secrets.
