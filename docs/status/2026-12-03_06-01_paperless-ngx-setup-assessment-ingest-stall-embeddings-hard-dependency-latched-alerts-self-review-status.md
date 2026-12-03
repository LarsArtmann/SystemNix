# Paperless-ngx setup assessment: status and self-review

- **Session:** 2026-12-02 19:38 CET (first probe) to 2026-12-03 06:01 CET (this report). Review only until this file: no repo edit, no config change, no deploy, no restart, no TODO edit.
- **Tree:** session started at `937bbbd2a`, HEAD at report time `c4b3ec3b1` (daemon commits by other sessions in between). Two files were modified by another session at report time and are not mine: `modules/nixos/services/rust-cache.nix`, `platforms/nixos/system/snapshots.nix`.
- **Scope:** the question "How well did we set up our paperless-ngx?" and everything this session touched while answering it. Nothing else was researched.
- **Boot:** `9d597963` throughout (booted 2026-12-02 14:41 CET after a crash; no further reboot signature seen).
- **Privilege:** `sudo -n` worked in this shell (rc 0), so database reads ran as `postgres`, files as root, HTTP probes as `lars`.

## Scope line: verified here, not verified here

**Verified here (each number below is one of these reads):**

- Read in full: `modules/nixos/services/paperless.nix` (1,741 lines), `docs/services/paperless.md` (513 lines), `docs/status/2026-12-02_17-20_paperless-consumer-delete-duplicates-review-race-live-dupes-status.md`.
- Read in part: `platforms/nixos/system/configuration.nix:800-955`, `modules/nixos/services/caddy.nix:928-1003`, `platforms/nixos/system/backup.nix:60-135`, `platforms/nixos/system/snapshots.nix:780-830`, `modules/nixos/services/paperless-triage.nix` (grep hits only), `lib/ports.nix` (grep hits only).
- Paperless 3.5.1 source, store path `00cc2rbw…-paperless-ngx-3.5.1/lib/paperless-ngx/src`: `documents/tasks.py:495-508` and `:852-862`, `documents/signals/handlers.py:215-275`, grep hits in `paperless_ai/indexing.py`.
- Live reads 2026-12-02 19:38 to 20:27 CET: `systemctl list-units`, `ss -ltnp`, `journalctl`, two decoded task tracebacks, textfile metrics under `/var/lib/prometheus-node-exporter/textfile_collectors/`, Gatus database (read-only sqlite), `sudo -u postgres psql -d paperless` (read-only), media census as root, HTTP probes through Caddy on `192.168.1.150:443`.
- Live reads re-run for this report 2026-12-03 05:55 to 06:10 CET: queue state, task metrics, triage metrics, Gatus latest results, exporter and dump journal, duplicate groups, the `:8848` listener, unit relations of `paperless-exporter.service`, the store path of generation 1039, signal wiring in `documents/apps.py` and `documents/signals/handlers.py:1491-1493`.

**NOT verified here:**

- No `nix flake check`, no VM test, no build (host load average 97 to 134, IO PSI 40 to 58 percent; a 20 GB eval walk was the wrong load to add). The state of `checks.x86_64-linux.paperless*` at HEAD is unknown.
- Whether any offsite Borg run, `restic-app-dumps` run or restore drill succeeded for paperless paths. Only the include lists were read.
- Whether `paperless.home.lan` is reachable outside LAN/VPN. Probes went to the LAN address only.
- Whether paperless locks out repeated failed logins. Two attempts to read `settings.py` in the live store path failed; cause unknown.
- The bodies of existing TODO rows. Titles were grepped at session start (output truncated, 42 lines unseen).
- `docs/agents/integration-registry.md` (the routing table says read it first for service work). Not read.
- Any other status report about paperless. About 40 files mention it; only the 17:20 report was read.
- Why a `llama-server` under `hermes.service` holds port 8848 since 05:40 (see d.8). Stopped at the owner's scope instruction.
- Everything in section b).

## Headline at report time (06:01 CET)

The assessment of 2026-12-02 20:27 stands with six corrections (d.3). Overnight the ingest stall eased but is not over: something started answering on the embeddings port at 05:40:14, metadata tasks succeed again since 06:01:16, and 125 of them plus 13 documents are still queued ahead of the scheduler's nightly jobs.

## a) Fully done

Assessment items only. No fix was made.

| # | Item | Evidence | Privilege |
| - | ---- | -------- | --------- |
| 1 | Module, runbook, config block, Caddy vHost and backup include lists read | files and line ranges in the scope line | lars |
| 2 | Unit state at 19:4x: web, consumer, scheduler, task-queue, tika, gotenberg, paperless-gpt active; triage and the timers waiting | `systemctl list-units 'paperless*' '*tika*' '*gotenberg*'` | lars |
| 3 | Listeners loopback only: 2892, 8106, 3199 on `127.0.0.1`; 9998 on the v4-mapped loopback | `ss -ltnp` | lars |
| 4 | SSO-only serving: login page 200 with `oidc/pocket-id` and `getElementById` present and no `type="password"`; `/admin/` and `/admin/login/` 403; HSTS, nosniff, `X-Frame-Options`, `Referrer-Policy`, `Permissions-Policy`; no `Server` header | `openssl s_client` probes via `~/.cache/paperless-review/probe.sh` | lars |
| 5 | REST API password surface open: `POST /api/token/` 400 "Unable to log in with provided credentials"; Basic on `/api/documents/` 401 "Invalid username/password" (the app evaluates both) | same probes, bogus credentials | lars |
| 6 | Accounts: 5 users. `admin`, `root`, `importer-macbook-m2` have usable passwords and are superusers; `root` and `importer-macbook-m2` joined 2025-01-19, own 100 and 0 documents; `lars` (the SSO user, 1 Pocket ID link) has no usable password | `auth_user`, `socialaccount_socialaccount` | sudo |
| 7 | Archive census at 19:4x: 6,545 live documents, 0 in trash; 2026-10: 1,697, 2026-11: 3,533, 2026-12: 1,177; 16 tags, 1,012 correspondents, 9 custom fields with 2,217 values, 7 saved views, 1 workflow with 0 runs, 2 API tokens, database 139.9 MB | one union query | sudo |
| 8 | Processing backlog: inbox tag `new` on 6,347 of 6,545; 4,904 untyped; `needs-review` 1,892 at 20:24; `paperless-gpt-auto-complete` 610; `paperless-gpt-failed` 98 | name-keyed tag census, 20:24 | sudo |
| 9 | Triage: 722 pass and 1,967 review at 20:2x (26.9 percent pass); 836 and 2,312 at 05:55; 1,259 lifetime `verdict_down` refusals; backlog 0 | `paperless_triage.prom` | sudo |
| 10 | Root cause of the failing metadata tasks: `bulk_update_documents` (`documents/tasks.py:313-343`) calls `update_llm_index` synchronously (`paperless_ai/indexing.py:501`, `_embed_nodes` at `:361`); ai-meter answers 502 "upstream unreachable ... 127.0.0.1:8848 ... connection refused" and the task is marked failed. Consumption and `document_updated` queue the index update as a separate task instead (`documents/apps.py:31,34`, `documents/signals/handlers.py:1491-1493`, task at `documents/tasks.py:856-860`), so consume itself does not fail on it. Whether a queued index task is retried while the endpoint is down was not read | decoded tracebacks `~/.cache/paperless-review/tb-{system,api_upload}.json`, source read | sudo, lars |
| 11 | Dependency chain: `llama-embeddings.service` has `Requires=post-crash-calm-gate.service`; the gate started 14:41:49 and refused at 15:41:58 after 60 minutes ("IO PSI some avg10=58.56%", 240 probes); the unit never started this boot | `systemctl show`, `journalctl -u post-crash-calm-gate` | lars |
| 12 | Correlation on 2026-12-02 (CET): `bulk_update` successes 4, 15, 44, 60, 60, 25 in hours 05, 10, 11, 12, 13, 14 (208); failures 27, 58, 57, 4 in hours 15 to 18 (146); zero successes after the 14:41 boot. 1,146 failures of this class since 2026-11-02 | hourly query with `set timezone='Europe/Berlin'` | sudo |
| 13 | Stall at 20:27: 117 `bulk_update` pending (oldest 18:25), 2 started, 1 `consume_file` pending since 18:51, `mail_fetch`, `train_classifier`, `check_workflows` pending; last consume success 13:40:03 | queue query | sudo |
| 14 | Gatus: 14 paperless-family endpoints; at 20:0x red were Backup Freshness paperless, Encrypted Tag Consistency, Failed Tasks, Triage Verdict Endpoint, llama.cpp Embeddings, Embeddings Inference | `endpoint_results`, latest row per endpoint | sudo |
| 15 | Alert latch: "Paperless Failed Tasks" requires `paperless_tasks_failed_unack_total 0` (`paperless.nix:1671`); value 3,650 at 19:35, 3,661 at 19:5x, 4,011 at 05:55. "Paperless Triage Verdict Endpoint" requires the absence of a lifetime counter (`paperless-triage.nix:845`; counter persisted in the state file at `:250`, `:284`, `:574`) | module read, prom files | lars, sudo |
| 16 | Oldest unacknowledged failure: 2026-10-30 03:34 (`llm_index`). By type at 05:55: `consume_file` 2,166, `bulk_update` 1,825, `sanity_check` 5, `llm_index` 15 | query | sudo |
| 17 | Exporter: `manifest.json` dated 2026-11-21 01:31 (120,956,611 bytes); runs on 11-29, 11-30, 12-02 and 12-03 01:31:33 all end in `FileNotFoundError` on the original of document 1005204; Gatus "Backup Freshness: paperless" red | journal, `ls`, Gatus | lars, sudo |
| 18 | Media integrity: 5 live documents without an original on disk (1005204, 1005598, 1005599, 1005600, 1005602); 0 missing archives; 397 files on disk referenced by no document row (1,259.5 MiB); media 5.18 GiB across 9,418 files; 4,064 live documents have no archive checksum | read-only census as root over `documents_document` | sudo |
| 19 | Database dump: 12-02 02:09:56 and 12-03 02:01:54 finished; the six newest dumps are 29.4 to 29.5 MB each in `/mnt/pool/backups/paperless` (not counted beyond those six) | journal, `ls` | lars, sudo |
| 20 | Backup wiring: media directory in the offsite Borg paths (`backup.nix:91`) with export, index, llm_index, trash and consume excluded (`:145-149`); dump directory in `restic-app-dumps` (`restic-app-dumps.nix:67`); pool subvolume snapshotted nightly 23:45, 7 days and 4 weeks (`snapshots.nix`, `btrbk.instances.pool`) | file reads | lars |
| 21 | Collation: database 2.44, actual 2.44 (the "2.42 vs 2.44" row is satisfied on this database) | `pg_database_collation_actual_version` | sudo |
| 22 | Native AI points at FastFlowLM: `llmEndpoint` uses `ports.fastflowlm` (`paperless.nix:47`, setting at `:658`); `fastflowlm.enable = false` (`configuration.nix:1581`); nothing listens on 52625; every AI column of the one `paperless_applicationconfiguration` row is NULL (no database override) | config read, `ss`, query | lars, sudo |
| 23 | Encrypted statements: 203 documents tagged `encrypted` (11 in October, 172 in November, 20 in December); decrypt password configured (1); `paperless_encrypted_consistency_ok 0` | prom, query | sudo |
| 24 | Text extraction since October: 1,142 of 6,407 documents have empty `content` (17.8 percent): PDF 368 of 4,214, PNG 433 of 1,225, JPEG 327 of 827, TIFF 2 of 27, GIF 5 of 16, docx 0 of 43, xlsx 0 of 21, txt 0 of 10; 878 carry the `gmail` tag; the `empty-content` tag is on 6 documents | queries | sudo |
| 25 | Duplicates: 31 checksum groups with more than one live document, 31 extra copies (19:5x and 05:57) | query | sudo |
| 26 | Consume on 2026-12-02: 1,167 succeeded, 68 failed (5.5 percent), last success 13:40:03; failure messages: docx to PDF conversion empty error (8), embedded PNG `SubprocessOutputError` (9), CMYK without ICC (4), page size out of range (2), `duplicate_of` rejections | queries | sudo |
| 27 | Keyword tag matching is additive on consume: `set_tags` is connected to `document_consumption_finished` with `replace=False` (`documents/signals/handlers.py:215-268`, `documents/apps.py:27`); the only `replace=True` caller is the manual `document_retagger` | source read | lars |
| 28 | Report-time state (06:01): `bulk_update` 125 pending (oldest 02:15), 2 started, last success 06:01:16; `consume_file` 13 pending (all created 05:55), last success 01:02:19; `mail_fetch` 21 pending (since 02:33), `train_classifier` 3 and `check_workflows` 3 (since 03:05), `llm_index` 1 (since 03:30) | queue query | sudo |
| 29 | Overnight `bulk_update` by hour (CET): failures 55, 55, 55, 60, 60 in 19h to 23h with 0 successes; 50 successes and 10 failures in 00h; 55 successes in 01h; 5 successes in 02h, then 55, 60, 24 queued in 02h to 04h. Not a deploy: `paperless-exporter.service` carries `Conflicts=paperless-scheduler.service paperless-task-queue.service paperless-web.service paperless-consumer.service`, the 01:30:00 timer start stopped those four units, the export failed at 01:31:33 and task-queue was active again at 01:31:38. The running generation is 1039, activated 2026-12-02 13:42 | hourly query, journal, `systemctl show -p Conflicts`, profile link | sudo, lars |
| 30a | The same stop happens every night the export runs: the web UI and ingest are down for the export's duration (68 seconds while it fails fast; longer once it succeeds) | unit relations and journal above | lars |
| 30 | Port 8848 (`lib/ports.nix:172`, `llama-embeddings`) is served since 05:40:14 by `llama-server` pid 3392048 (`--port 8848 --embedding --alias bge-m3`) in cgroup `system.slice/hermes.service`; `llama-embeddings.service` is inactive; Gatus "llama.cpp Embeddings" green at 05:58; task-queue logged 432 "upstream unreachable" lines since 02:00, the last retry at 05:41:11 | `ss`, `/proc`, Gatus, journal | sudo, lars |

## b) Partially done

1. **Gatus conditions.** Status read for all 14 endpoints; condition text read for three of the red ones (Failed Tasks, Triage Verdict, Encrypted Consistency). The first timestamp rendering showed 1970 (wrong divisor); fixed by printing the raw column. Remaining: the conditions of Backup Freshness paperless and the two embeddings checks. S.
2. **Consume failures.** Top 12 messages grouped by last traceback line. Not attributed to a producer; two more failures overnight (21:22 to 22:51) not examined. S.
3. **Empty-text census.** Counted and split by MIME type and tag. Not explained (OCR failure, text-free photo, encrypted). The repair script `scripts/paperless-repair-empty-content.sh` was not read or run. M.
4. **Legacy accounts.** Identified. Password age, hash strength and use were not assessed (`last_login` empty for both). S.
5. **Overnight embeddings timeline.** Hourly success table read. No lifecycle line for `llama-embeddings.service` appears in the journal after 20:00, so what answered between about 23:00 and 02:00 is unknown. M.
6. **Worker hold time.** "Each failing task holds a worker up to the 30 minute limit" rests on 101 lifetime `TimeLimitExceeded(1800)` failures and on two tasks seen started at 19:41 and gone by 20:14. No single task was timed directly. S.
7. **Proposed fix mechanism.** I recommended "deploy with the embedding index disabled". I saw `AIConfig().llm_index_enabled` gates (`indexing.py:562`, `tasks.py:852`) but did not read how it is derived, so I do not know which setting turns it off. S.
8. **Existing rows.** Mapping of findings to open rows is by title only: services.md lines 91, 76, 1256, 1328, 1018; monitoring.md lines 152 to 158; ai-stack.md line 174. S to verify.
9. **Lockout side effect of my probe.** Unknown. Two attempts to read `settings.py` in the live store path `06sy7q…` failed. S.
10. **VM tests.** Six files exist (`test-paperless`, `-gpt`, `-triage`, `-inboxclean-paperless`, `-bank-sync-paperless`, `-drive-paperless-e2e`); none run. One `[watch]` row says `test-paperless-gpt` wiring is red (title read). S to M in a calm window.

## c) Not started

All of it deliberately: the owner asked for an assessment, then for this report and a wait.

- Ending the stall (start `llama-embeddings.service` in a calm window, or a deploy that makes the index step non-fatal).
- Resolving who owns port 8848 (d.8).
- Any fix, restart, deploy, config edit, acknowledge, tag cleanup, duplicate prune, account change.
- Harvest into `TODO_LIST.md` and the domain libraries (see "Harvest state").
- An addendum to `docs/status/README.md`.
- Runbook corrections (`oidc.env` against `pocket-id.env`, "3.1.1 live" against 3.5.1).
- A separate `docs/reviews/*brutal-self-review.html`. The self-review is section h) of this file because the owner asked for one status file.
- `scripts/session-start-probe.sh` and the TODO NOW block: not run or read at session start.
- Project memory updates: none written. The lessons in e) are candidates for `docs/agents/monitoring.md`.

## d) TOTALLY FUCKED UP

### Live problems in the system (severity: user-facing first)

1. **Ingest stalls whenever the embeddings server is down.** From 15:00 on 2026-12-02 until about 23:00 every `bulk_update` task failed (55 to 60 per hour) and each held one of the two workers for up to 30 minutes, so documents and the scheduler's jobs waited hours (one document from 18:51 was still unconsumed at 20:27). Between about 00:00 and 02:00 something answered on 8848 and 110 tasks succeeded; from 02:00 tasks queued again until a `llama-server` under `hermes.service` took the port at 05:40:14 (a.30). At 06:01 13 documents from 05:55 are still queued and `llm_index` has waited since 03:30. Root cause in a.10 and a.11. Nothing is fixed; the next embeddings outage repeats it. Blocks users.
2. **Two alerts can never go green.** Failed Tasks has 4,011 unacknowledged failures, the oldest from 2026-10-30; Triage Verdict asserts the absence of a counter that only grows. Today's outage raised no new alarm. Blocks nobody directly; it blinds monitoring.
3. **The portable export is stale since 2026-11-21**: no completed run in 12 days at report time, the failure journal-proven for 11-29, 11-30, 12-02 and 12-03, always on one document whose original is gone. The dump and the offsite Borg paths still cover the data, so this is one broken leg of three. Mitigation: none.
3a. **Every nightly export stops the app.** The exporter unit conflicts with the scheduler, task-queue, web and consumer units, so the UI and ingest go down each night at 01:30 (a.29, a.30a). Upstream design, working as declared; whether that nightly pause is wanted was never decided in what I read.
4. **203 documents are stored undecryptable while a decrypt password is configured** (172 of them added in November). Their content is empty; they cannot be searched or extracted.
5. **The built-in AI suggestions and chat have no backend**: configured for FastFlowLM, which is disabled.
6. **API password login is open** and three superuser accounts have usable passwords, two of them imported from a 2025 instance.
7. **Quality backlog**: 97 percent of documents in the inbox, 75 percent untyped, 1,892 awaiting review, 17.8 percent of documents since October without text, 31 duplicate pairs.
8. **Port ownership**: the registered embeddings port is held by a child of `hermes.service`, not by `llama-embeddings.service`. Gatus reports the embeddings service healthy because something answers `/health`. Inference, not tested: the declared unit will fail to bind when the calm gate lets it start while that process lives.

### Session cost of my own errors

About 12 of roughly 45 probe calls in the assessment were retries of my own mistakes: 11 `busctl` reads with a unit path missing `.service`; 9 SQL statements with guessed column names; 3 Gatus queries on a column that does not exist, then the 1970 timestamps; 2 media passes reporting 2,481 false "missing originals" before the right 5; 2 traceback extractions that printed nothing (a regex filter, then `~` expanding to `/root` under `sudo`).

### Corrections to what I told the owner at 20:27

1. "3,661, the oldest from 09-22" is wrong as stated. 2026-09-22 is the oldest `consume_file` failure of any kind; `train_classifier` failures go back to 09-03; the oldest **unacknowledged** failure is 2026-10-30 03:34. How long the check has been continuously red is not determined.
2. "A scan dropped at 18:51" was a JPEG uploaded through the API (`trigger_source api_upload`, filename `uaonyboemudafi.jpeg`), and it was consumed overnight.
3. "The database dump ran tonight" meant the run at 02:09 the previous night. Tonight's run finished at 02:01:54.
4. "Three accounts have usable passwords, including two superusers imported in 2025": all three are superusers; `admin` is the designed break-glass account.
5. "I changed nothing" was true for the repository and configuration, but the probe sent three unauthenticated requests to production paperless through Caddy, two of them with bogus credentials. I did not say so in the answer.
6. "Each failing task holds a worker up to the 30-minute limit" is an inference from indirect evidence (b.6).

### Self-review questions

1. **What did you forget?** The session-start probe and NOW block; the routing-table pre-read; the other paperless reports; leading with Gatus (the cheapest full signal: the exporter and the latch were red before I ran a single database query); the database session timezone; the id-to-name check; declaring the production touch; verifying how the index can be switched off before recommending it.
2. **What is stupid that we do anyway?** A search index update can fail a metadata edit and starve document intake. Alerts count lifetime events, so they are red most of the time and nobody reads them. An export is killed by one missing file instead of skipping it. A configured feature (native AI) has pointed at a disabled service since at least 2026-11-10.
3. **What could you have done better?** Read `information_schema.columns` before the first query on each table; set the timezone in every session; resolve tag ids by name before using them; decode JSON columns with a parser; use absolute paths under `sudo`; use the full unit name in `busctl` paths; check the plain service list before forensics.
4. **What can you still improve?** The items in e) "Process", and finishing everything in b).
5. **Did you lie?** Not deliberately. Six statements were imprecise or under-disclosed; they are listed above and stand corrected.
6. **How can we be less stupid?** Make the index step non-fatal, make alerts reflect the present, make the exporter skip, and add one queue-age metric.
7. **Ghost systems** (built, never effective): native paperless AI (dead endpoint); the `empty-content` tag, its repair script and the saved view "No text (needs attention)" (6 tagged against 1,142 empty); the LLM index whenever embeddings are down; the two latched alerts. Not ghosts: `paperless-db-restore` (documented dormant), Tika and Gotenberg (serving; 8 docx conversions failed on 12-02).
8. **Scope creep?** One detour of four calls chasing a phantom tag removal (e, Process 17) and four calls on offsite coverage, which the "how well is it backed up" verdict needed. The `hermes` port observation was cut at two calls.
9. **Did we remove something useful?** No. Review only.
10. **Split brains found:** native AI endpoint (FastFlowLM) against the 2026-10-27 single-endpoint direction the other three consumers follow; runbook `oidc.env` and "3.1.1 live" against code `pocket-id.env` and 3.5.1; PostgreSQL session timezone UTC against host CET, so task times read one hour early through `psql`; lifecycle tags created by the provisioner with matching algorithm 1 while `enforceTagMatchingNone` lists none of them; the declared embeddings unit against the process that really holds the port; the Gatus name "llama.cpp Embeddings" against what the check proves.
11. **Tests:** six paperless test files exist and none was run. Missing by evidence: embeddings down must not fail `bulk_update` or starve consume; two identical files dropped together yield one document (the 17:20 report's item 8); exporter tolerates a missing original; alert conditions can return to green.
12. **Inherited claims re-verified:** the duplicate race was taken from the 17:20 report unproven (it says so itself); I only recounted the pairs. The "30 days" trash figure and the calm-gate decision row were not re-read.

## e) WHAT WE SHOULD IMPROVE

### Design (paperless)

1. **Make the index update non-fatal.** Catch embedding failures inside `bulk_update`, or queue the update like consume does (`update_document_in_llm_index`). Impact: ends the stall class. Effort M.
2. **Stop index work while the endpoint is down.** Skip the embedding call when ai-meter reports the upstream unreachable, or add a `ConditionChildOf`/health probe, so two workers are not spent on retries. Impact: no queue starvation during an outage. Effort M.
3. **Keep intake ahead of index work.** A separate queue or priority for `consume_file`, or a lower prefetch, so metadata tasks cannot hold both workers. Needs a look at which broker paperless uses here. Effort M.
4. **One queue-age metric.** `paperless_tasks_oldest_pending_consume_age_seconds` in the tasks collector, alert above 15 minutes. The stall was invisible for hours. Effort S.
5. **Alerts about the present.** A gauge `..._verdict_down_now` for triage; acknowledge-by-class; a separate counter for duplicate rejections (the 17:20 report's item 4). Effort S each.
6. **Exporter skips and reports** documents whose original is gone, instead of aborting; and a decision on its nightly stop of the app units (d.3a). Effort M.
7. **Close the API password surface at Caddy** (Basic under `/api/*`, and `/api/token/` if no password client is wanted) and disable the two 2025 accounts. Effort S.
8. **Native AI endpoint**: point it at llama-chat through ai-meter, or switch `PAPERLESS_AI_ENABLED` off. Effort S.
9. **One owner per registered port.** If `hermes` needs bge-m3, give it its own port in `lib/ports.nix`; the eval-time port audit cannot see a child process binding a port. Effort S, owner input needed.
10. **Decide the embeddings route** (existing `[decision]` row): keep, then socket-activate it without the calm-gate `Requires`; retire, then disable the index. Effort S.
11. **Database timezone** `Europe/Berlin` for the paperless database, or a runbook note that task times read in UTC. Effort S.
12. **Run `scripts/paperless-repair-empty-content.sh`** (dry-run first) on the 1,142 candidates and put it on a timer. Effort M.
13. **Classify the 203 encrypted documents**: wrong password against not decryptable; fix or re-tag. Effort M.
14. **Lifecycle tags**: confirm `match` is empty for every provisioned tag and either add them to `enforceTagMatchingNone` or record why algorithm 1 is harmless for single-word names. Effort S.
15. **Runbook drift**: env file name, live version, and a section pinning this report's findings. Effort S.
16. **Tests** for the four missing cases in d) question 11. Effort S to M each.

### Process (mine, for the next session)

17. **Tags by name.** I read ids off a multi-column dump, took `1000009` for `needs-review` when it is `qonto`, and spent four calls on a "758 tags vanished" alarm that did not exist. I never told the owner. Rule: count by name, and print the id-to-name map before using an id.
18. **State the timezone.** The first hourly table was in UTC while I reasoned in CET. Caught before the answer; five calls were spent on a wrong picture.
19. **Columns before queries.** Nine failed statements.
20. **Run the session-start steps** the next time: probe script, NOW block, routing table, and load matching skills before acting.
21. **Declare every production touch in the answer**, including read-only requests with bogus credentials.

## f) Next (41, ranked by impact)

Impact: C critical, H high, M medium, L low. Effort: S under 30 min, M 30 min to 2 h, L over 2 h.

| # | Task | Impact | Effort | Category |
| - | ---- | ------ | ------ | -------- |
| 1 | Let the queue drain and confirm it: after 8848 answers, `bulk_update` and `consume_file` pending reach 0 and `llm_index` runs | C | S | Bug |
| 2 | Decide who owns port 8848; if `hermes` keeps an embeddings server, move it to its own port in `lib/ports.nix` | C | S | Bug |
| 3 | Make the LLM index update non-fatal in `bulk_update` and starvation-proof (e.1 to e.3), with a VM test | C | M | Bug |
| 4 | Add the queue-age metric and alert (e.4) | H | S | Feature |
| 5 | Acknowledge failed tasks by class so "Paperless Failed Tasks" reads true again | H | S | Cleanup |
| 6 | Add a duplicate-rejected counter and exclude rejections from the failure latch | H | S | Feature |
| 7 | Replace the lifetime-counter absence check for triage with a "down now" gauge | H | S | Bug |
| 8 | Decide the 5 documents without originals (g) and unblock the exporter | H | S | Bug |
| 9 | Make the exporter skip missing originals and log them | H | M | Bug |
| 10 | Block Basic under `/api/*` and `/api/token/` at Caddy (T13) | H | S | Security |
| 11 | Deactivate or password-disable `root` and `importer-macbook-m2` | H | S | Security |
| 12 | Re-point or disable native paperless AI (e.8) | H | S | Bug |
| 13 | Classify and fix the 203 encrypted documents (e.13) | H | M | Bug |
| 14 | Run the empty-content repair on the 1,142 candidates and schedule it (e.12) | H | M | Quality |
| 15 | Decide keep or retire for the bge-m3 route and wire the unit accordingly (e.10) | H | S | Decision |
| 16 | Audit every `127.0.0.1:<port>` endpoint in unit environments against the unit that owns the port and how it is started | M | M | Quality |
| 17 | VM test: embeddings unreachable, `bulk_update` and consume still complete | H | M | Quality |
| 18 | VM test: two identical files dropped together give one document | M | S | Quality |
| 19 | Prove or disprove the duplicate race by experiment, then decide `PAPERLESS_TASK_WORKERS` | M | S | Decision |
| 20 | Prune the 31 duplicate pairs once the owner picked which copy's metadata wins | M | S | Cleanup |
| 21 | Identify today's importer (API uploads like `uaonyboemudafi.jpeg`, `bunq_invoice_*.pdf`) and add a SHA-256 pre-check there | M | M | Bug |
| 22 | Investigate the 8 docx conversion and 15 image consume failures on 12-02 | M | M | Bug |
| 23 | Decide on the 4,904 untyped documents (auto-typing through paperless-gpt, or leave) | M | L | Decision |
| 24 | Decide a review workflow for the 6,347 documents in the inbox | M | M | Decision |
| 25 | Verify offsite Borg and `restic-app-dumps` last good runs and restore one dump | H | M | Quality |
| 26 | Verify `paperless.home.lan` exposure beyond LAN/VPN | M | S | Security |
| 27 | Read and annotate the existing rows this report touches (b.8) instead of minting | M | S | Cleanup |
| 28 | Harvest at most 3 rows from this table under the intake rule (see "Harvest state") | M | S | Documentation |
| 29 | Pin the findings in `docs/services/paperless.md`: index dependency, latch semantics, port ownership | M | S | Documentation |
| 30 | Fix runbook drift: `oidc.env`, "3.1.1 live" | L | S | Documentation |
| 31 | Verify the lifecycle tags' `match` value and the matching-none list (e.14) | L | S | Quality |
| 32 | Set or document the database timezone (e.11) | L | S | Quality |
| 33 | Confirm `train_classifier`, `check_workflows` and `llm_index` run once the queue drains | L | S | Bug |
| 34 | Run the paperless VM tests in a calm window and record the result | M | S | Quality |
| 35 | Mark the tasks stuck in `started` since 2026-08-21, 10-30, 10-31 and 11-02 as failed or revoked | L | S | Cleanup |
| 36 | List and remove the 397 unreferenced media files (1.26 GiB) | L | S | Cleanup |
| 37 | Check whether failed logins can lock out (`django-axes`), so bogus-credential probes are safe | L | S | Documentation |
| 38 | Check `inboxclean-sync` health (Gmail `rate_limit`, exit 75 at 19:51 on 12-02); it feeds the `gmail` path | M | S | Bug |
| 39 | Add the paperless impact to the calm-gate decision row (a gated dependency held intake for hours) | M | S | Documentation |
| 40 | Record the general lessons (SQL timezone, columns first, names over ids) in `docs/agents/monitoring.md` | L | S | Documentation |
| 41 | Decide whether the exporter may keep stopping web, consumer, task-queue and scheduler every night; if not, export from a dump or a read-only route | M | M | Decision |

## g) Questions I cannot answer myself

1. **Is semantic search worth keeping?** If yes, the embeddings server must become a wanted, socket-activated dependency without the calm gate, and f3 keeps the index. If no, the index is switched off and the whole failure class disappears with less code. I read the `[decision]` row title and the 2026-10-27 endpoint direction; intent is yours.
2. **The 5 documents without originals (1005204 "Faktura Pro Forma FPF-93-2023", 1005598 and 1005602 Lufthansa bookings, 1005599 and 1005600 two invoices): delete them, or do you still have the files to upload again?** Deleting by hand is a data decision; the exporter stays red until one of the two happens.
3. **Do you use, or plan to use, the paperless mobile app or any password-based API client?** It decides whether `/api/token/` may be closed along with Basic (row T13 has asked this since 2026-09-03).

Also waiting on instruction, not a question: whether the f3 change may be deployed inside the current IO storm or waits for a calm window.

## h) Harvest state

Nothing harvested. Reason, recorded here as the rules allow: the owner asked for this report and then a wait, and the intake rule caps new queue rows at 3 per session. Most findings already have rows by title (services.md 91, 76, 1256, 1328, 1018; monitoring.md 152 to 158; ai-stack.md 174); verifying and annotating those is f27.

Proposed first three queue rows, paired with `docs/todo/services.md` and `docs/todo/monitoring.md` twins, ready for a go:

- **Make the paperless LLM index update non-fatal: embeddings down must not fail `bulk_update` or starve consume** (f3, f4).
- **Resolve the owner of port 8848: a `llama-server` under `hermes.service` holds the registered embeddings port** (f2).
- **Return the two latched paperless alerts to a meaningful state** (f5 to f7).

## Artifacts left on disk

`~/.cache/paperless-review/`: `probe.sh` (bogus credentials only), `docs.txt`, `docs.tsv` (document ids with file names), `tb-*.json`, `tq.log`, `triage.log`, `tq0300.log`. No secrets. Trash them when the follow-ups are done.
