# 2026-12-03 14:00 — Paperless duplicates follow-up, execution session after "get shit done": three read-only research subagents still running, collector and staging design settled from source and live state, NOTHING edited, built or deployed. Status and self-review

**Scope line.** One session run, 2026-12-03 12:52 → 14:04 CET, after the owner's "Use Subagents via z.ai and GLM-5.3-flash to get things done efficiently/cheaply. get shit done!" and before "FULL COMPREHENSIVE & DETAILED STATUS UPDATE! RIGHT NOW! THEN WAIT FOR INSTRUCTIONS!". Every number below comes from a command that ran in this session unless the line says `inherited` (then it names its source). **Edits to the repo: none** (this report is the only file this session wrote). **Deploy: none. Build: none. Eval: none. Database writes: none**: every query ran through `sudo -u postgres env PGOPTIONS='-c default_transaction_read_only=on -c timezone=Europe/Berlin' psql -tA -d paperless -c "…"`, proven in the first batch by `show timezone` → `Europe/Berlin` and `show default_transaction_read_only` → `on`. HEAD at report time (14:03:55): `4330336cf`.

**NOT verified here:** the three subagents' questions (running 58 minutes at 14:00, no report yet, their last tool calls read from `agent_status`); the stop-destroys-staging mechanism (still an inference from `PrivateTmp=true` plus the nightly `Conflicts=` stop; the source proof is what subagent S2 is reading); HEAD's deployability (read from two other sessions' reports, the deploy battery was not run by me); the generation NUMBER of the running system (only its store path was read); lines 31 to 55 of the live `paperless-task-queue.service` (not printed, so "no `PAPERLESS_SCRATCH` in the live unit" rests on the module grep alone); `tests/test-paperless.nix` (not read); what drives the load of 162 at 14:04 (out of scope by the owner's instruction).

**Correction (appended 14:1x CET, same session).** All three research subagents (S1 duplicate groups, S2 staging mechanics, S3 importer loss correlation) ended at about 14:05 with `too many requests: Usage limit reached for 5 hour. Your limit will reset at 2026-12-03 22:23:16`. None delivered a report. Everything below that describes them as running is stale: the "NOT verified here" clause on the three questions stands, and §a.14, §b.3–5, f.5 and any "In flight" line are void until the investigations are re-run in the main session or after 22:23. Partial files written by S1 under `~/.cache/paperless-dup-review/` (and the `mechanics/`, `importer/` directories) are incomplete and unverified; none of their numbers is quoted in this report.

**S1 result (resumed after the reset, read-only).** 31 duplicate-checksum groups, 62 copies, 31 extras, never more than 2 per group. All 31 are concurrent `api_upload` pairs by owner 2 with the same filename, task intervals overlapping, done gap 0 to 27 s: a race the paperless duplicate check cannot catch. No sequential and no unexplained group; every copy has exactly one successful consume task. `archive_checksum` is absent on both copies in 8 groups and disagrees in the other 23. Metadata: later copy richer in 13, earlier richer in 15 (8 richer plus 7 tied), identical in 3. The per-group keep recommendation (keep-newest 13, keep-oldest 15, either 3) is the subagent's judgment and is NOT executed (owner question g.2). Files: `~/.cache/paperless-dup-review/dupgroups.*` and `dupgroups.notes.md`. A scan for failed first-consume tasks by filename was not completed.

**S2 result (resumed, read-only; notes in `~/.cache/paperless-dup-review/mechanics/findings.md`).** Source paths under the paperless-ngx 3.5.1 store tree. (1) **Correction to design decision 1 in §e:** the setting is `PAPERLESS_SCRATCH_DIR` (`paperless/settings/__init__.py:125-128`), default `/tmp/paperless`; the name `PAPERLESS_SCRATCH` used in §e is silently ignored and must not ship. (2) Staging is done by the WEB process (`documents/views.py:3472-3477`, document-version endpoint 2200-2223): `mkdtemp(dir=SCRATCH_DIR)` plus the uploaded bytes, and the absolute path travels inside the task message. (3) The worker's `PrivateTmp=true` puts that directory in a unit-private tmpfs, so every task-queue stop destroys all staged uploads. Pending messages outlive the stop in redis; after the restart the consumer's preflight fails them permanently (`consumer.py:1040-1050`, "File not found"; `consume_file` has no retry). That is the mechanism behind the 1,921 `ConsumerError` rows (the S3 report owns the importer correlation). (4) Other findings: early ack (no `acks_late`), so a task killed mid-run stays `STARTED` and is never re-delivered; `CELERY_TASK_TIME_LIMIT` 1800 s against the systemd default 90 s stop timeout; redis-paperless has no `Restart=` and persists RDB-only; the web-created `tmpXXXX` directories are never removed (14 empty ones live in the worker's private `/tmp/paperless`); the 01:30 exporter stops the worker every night through `Conflicts=`. (5) A durable scratch on the pool needs no sandbox change (both units already carry `ReadWritePaths` on the data directory) and must exist with owner `paperless`, mode 0700. The subagent proposes a tmpfiles rule for that; the §e reasoning (create it from the unit, because tmpfiles-setup runs before the pool mount lands, `paperless.nix:823-825`) stands and is the variant to implement. Not verified by S2: a live stop test, kombu's unclean-kill restore behaviour, the split between "re-ran and failed" and "stuck STARTED" among the 1,921 rows.

**S3 result (resumed, read-only; notes under `~/.cache/paperless-dup-review/importer/`).** (1) The `api_upload` / owner-2 (`admin`) uploader is InboxClean papersync: `internal/papersync/pipeline_upload.go:528` calls go-paperless v0.5.2 `Upload`, which POSTs to `/api/documents/post_document/`; the live `inboxclean-sync` journal shows "uploaded: 1" at 2026-12-02 22:51:54, matching the one lost task created 22:51:52. It dedupes against its own ledger (`paperless_uploads` in `/var/lib/inboxclean/inboxclean.db`, sha256 per account) before uploading. It polls task outcomes but never re-sends. (2) Re-send path: `inboxclean paperless --verify --prune` deletes ledger keys whose sha256 matches no archived document, so the next 30-minute sync re-uploads them; that is the tool the existing `docs/todo/services.md:76` row already names (dry-run first). (3) Loss correlation over the 1,921 rows (13 created-day clusters; 1,170 from 11-03, 528 from 11-06): the task-queue journal starts 2026-11-26 23:36, so 10 clusters (1,911 rows) have no stop evidence at all. For the three clusters inside the journal (11-25, 11-26, 12-02) the only task-queue stop between upload and failed execution is the 01:30 `paperless-exporter` run (`Conflicts=`), at 2026-11-27 01:30:02 and 2026-12-03 01:30:02. So the exporter stop is confirmed for 10 rows and the plausible candidate for the rest. (4) Unexplained: why queued tasks waited hours to days before the worker ran them while the queue was idle; the 130 non-"File not found" consume failures; the `importer-macbook-m2` user (id 5), which no file in this repo or InboxClean configures.

## Headline at report time (14:04 CET)

| Question | Answer | Evidence |
| -------- | ------ | -------- |
| Did anything change in the repo, the running system or the database? | **No.** Research and reading only | `git status --short` empty at 12:52 and at 14:03; no deploy log written; all queries under the read-only guard |
| What was the session asked to do? | Execute the paperless follow-up with subagents ("get shit done") | owner message 12:5x |
| What is in flight? | Three read-only subagents on `zai`/`glm-5.3-flash` (S1 duplicate groups, S2 staging mechanics, S3 importer and loss correlation), 58 minutes each, `$0.01` each so far, read access only | `agent_status` at 14:00:08 |
| What did the session establish? | The failed-task latch split by `error_type`; 25 ghost task rows that break any naive queue-age gauge; the measured consume wait times; where `PAPERLESS_*` settings reach the units; which path a durable staging directory can use | sections a.5 to a.12 |
| Is HEAD deployable? | **No, for reasons outside paperless** (inherited) | `2026-12-03_07-25_forgejo-…` and `2026-12-03_12-05_forgejo-…` verdict tables: the 22:05 deploy attempt died in pre-deploy §11 on 1 stale vendorHash and 5 go-modules FODs "NOT REALISED"; `flake.lock` moved again at 12:16 (`a384c3eaf`) |
| Box state | Load 162 / 154 / 119 at 14:04 (70 / 81 / 75 at 12:52), io PSI `some avg60=24.36`, `MemAvailable` 45.2 GB, `SwapFree` 39.2 GB, boot `9d597963` unchanged | `/proc/loadavg`, `/proc/pressure/io`, `/proc/meminfo` |
| Unacknowledged failed tasks (recount 14:03) | **4,012**: 121 duplicate rejections + 1,921 lost staged uploads + 1,825 `bulk_update` + 125 other consume errors + 20 `llm_index`/`sanity_check` | one guarded query, section a.6 |
| Live archive (recount 14:03) | 6,560 documents, **31 duplicate checksum groups, 62 copies, 31 extra** (6,559 documents at 10:45) | one guarded query |

## a) Fully done

Nothing here is a change to the system. These are reads, counts and decisions, each with its evidence.

1. **Session opened per the repo discipline (12:52 to 12:57).** `scripts/session-start-probe.sh` rc 0: 4 of 9 workflows green (`dns-blocklist-drift.yml` and `nixpkgs-compat.yml` 2026-12-03, `hermes-bump.yml` 2026-11-30, `llama-rag-pin-expiry.yml` 2026-12-01); red: `flake-update.yml`, `go-deps-audit.yml` (last green 2026-10-31), `negative-tests.yml`, `nix-check.yml` (last green 2026-07-29), `secret-history-scan.yml`. Queue 3,580 open rows (2,454 ready), net +26 in 7 days. 13 failed units: `borgbackup-job-hetzner`, `btrbk-data`, `crm-alarm-memory-budget`, `crowdsec-setup`, `cv-scan`, `cvagent-scan`, `inboxclean-sync`, `monitor365-pool-copy`, `nix-optimise`, `paperless-exporter`, `pim-sync`, `post-crash-calm-gate`, `service-health-check` (10 at 10:45). Probe WARN: the tq read model trails the journal by 21,221 facts.
2. **State pinned twice.** 12:52: HEAD `cba55d284`, tree clean, boot `9d597963-cd19-4dba-af68-b2e1d2391879`; the 15 daemon commits since `0c76dba83` were read file by file: none touched `modules/nixos/services/paperless.nix`, `docs/services/paperless.md` or `docs/services/scanner.md`; `docs/todo/services.md` moved once (`08e796a12`, 11:49) and `TODO_LIST.md` once (`599d597b2`, 11:11), both rows NOT diffed by me. 14:03: HEAD `4330336cf`, 3 more commits, 7 files (`flake/parts/checks/fixtures-storage.nix`, `flake/parts/checks/selftests.nix`, `lib/lars-packages.nix`, `modules/nixos/services/_signoz-packages.nix`, `modules/nixos/services/sops.nix`, `platforms/nixos/system/backup.nix`, `tests/test-ai-meter.nix`), none paperless.
3. **Skills viewed per the load rule:** `next-queue`, `docs-health`, `buildflow`, `nix-review`, `status-report`, `brutal-self-review`, and the status-report section guide.
4. **nextd worklist read** (`~/.local/state/nextd/NEXT.md`, generated 12:45): 2 external-human items, `LarsArtmann/emeet-pixyd#26` (issue, needs first response, @eagleusb) and `LarsArtmann/typespec-asyncapi#295` (pull request, needs review, @baywet), 0 days since activity. **Not claimed**: the owner's instruction for this session is the paperless work.
5. **Failed tasks by `error_type` (first complete census; `~/.cache/paperless-dup-review/errortypes.txt`).** One guarded `GROUP BY task_type, result_data->>'error_type', (result_data ? 'duplicate_of'), message ~ 'File not found'`:

   | task_type | `error_type` | class | total | unacknowledged | first seen | last seen |
   | --------- | ------------ | ----- | ----- | -------------- | ---------- | --------- |
   | consume_file | (none) | duplicate rejected (`duplicate_of`) | 230 | 121 | 2026-09-23 | 2026-12-03 |
   | consume_file | ConsumerError | staged file lost (`File not found`) | 1,921 | 1,921 | 2026-10-30 | 2026-12-02 |
   | consume_file | ConsumerError | other (office conversion, Ghostscript, …) | 150 | 123 | 2026-09-25 | 2026-12-02 |
   | consume_file | WorkerLostError | | 6 | 2 | 2026-10-28 | 2026-11-06 |
   | consume_file | OperationalError | | 1 | 0 | 2026-10-25 | 2026-10-25 |
   | bulk_update | OpenAIError | embeddings endpoint down (06:01 report a.10) | 1,503 | 1,501 | 2026-10-02 | 2026-12-03 |
   | bulk_update | ValueError | | 211 | 211 | 2026-10-31 | 2026-10-31 |
   | bulk_update | TimeLimitExceeded | | 101 | 101 | 2026-10-31 | 2026-11-22 |
   | bulk_update | WorkerLostError | | 11 | 11 | 2026-10-31 | 2026-12-02 |
   | bulk_update | SearchIndexLockError | | 1 | 1 | 2026-11-22 | 2026-11-22 |
   | llm_index | OpenAIError | | 44 | 12 | 2026-09-25 | 2026-11-30 |
   | llm_index | TimeLimitExceeded | | 2 | 2 | 2026-10-31 | 2026-11-02 |
   | llm_index | APITimeoutError | | 1 | 1 | 2026-10-30 | 2026-10-30 |
   | mail_fetch | TimeoutError | | 1 | 0 | 2026-10-26 | 2026-10-26 |
   | sanity_check | SanityCheckFailedException | | 8 | 4 | 2026-10-04 | 2026-11-29 |
   | sanity_check | TimeLimitExceeded | | 1 | 1 | 2026-11-15 | 2026-11-15 |
   | train_classifier | ValueError | | 30 | 0 | 2026-09-03 | 2026-09-04 |
   | train_classifier | WorkerLostError | | 1 | 0 | 2026-10-07 | 2026-10-07 |

   Column sums: unacknowledged 4,012 (consume_file 2,167, bulk_update 1,825, llm_index 15, sanity_check 5), matching the 10:45 counts. The two classes the collector must split are stable in the data: a rejection has NO `error_type` and carries `duplicate_of`; a lost upload is `ConsumerError` with `File not found` in the message (1,921 of 1,921 unacknowledged, still arriving on 2026-12-02).
6. **Recount at 14:03.** 4,012 unacknowledged = 121 + 1,921 + 1,825 + 125 + 20 (one guarded query with `FILTER` clauses). 31 checksum groups, 62 copies, 31 extra, 6,560 live documents.
7. **Queue state: 25 rows read `pending` or `started`, and none of them is alive.** One guarded `GROUP BY status, task_type`:

   | status | task_type | rows | created |
   | ------ | --------- | ---- | ------- |
   | pending | check_workflows | 1 | 2026-11-02 22:05 |
   | pending | consume_file | 8 | 2026-10-25 13:44:19 |
   | pending | mail_fetch | 8 | 2026-08-20 → 2026-11-05 |
   | pending | train_classifier | 1 | 2026-11-02 22:05 |
   | started | bulk_update | 5 | 2026-10-31 → 2026-11-22 |
   | started | llm_index | 1 | 2026-10-30 03:30 |
   | started | mail_fetch | 1 | 2026-08-21 |

   Nothing recent sits in the queue (task rows of the last 6 hours are all `success`, 6 to 10 per hour). So `paperless_tasks_pending_total` has read 25 regardless of the real queue, and a queue-age gauge built on `MIN(date_created)` over these rows would read months and alarm forever. The workers have restarted many times since August, so these rows are tasks whose message is gone (inference from the dates; not traced per row).
8. **Consume wait times measured (successful `consume_file` tasks, 30 days, n = 2,743):** p50 642 s, p90 3,492 s, p95 3,926 s, p99 4,403 s, max 13,192 s (`percentile_cont`). Per day: 11-20 12 tasks max 2 s; 11-21 457 tasks max 2,085 s; 11-23 3 / 13 s; 11-24 7 / 16 s; 11-27, 11-28, 11-29 1 each, under 0.1 s; 12-01 10 / 223 s; 12-02 1,169 / 13,192 s; 12-03 13 / 2,486 s. A busy day and a stalled day both produce hour-long waits, so a wait threshold alone cannot tell them apart (decision in e.1).
9. **Consumers of the task metrics (grep over the repo minus `docs/status/` and `CHANGELOG.md`):** `paperless_tasks_failed_unack_total` is read by ONE condition, `modules/nixos/services/paperless.nix:1671` ("Paperless Failed Tasks"); `paperless_tasks_failed_by_type` and `paperless_tasks_pending_total` are emitted (lines 1473, 1517, 1520) and read by no condition and no dashboard; the alert text at line 1673 tells a human to look at `failed_by_type`. No SigNoz rule mentions any `paperless_tasks_*`.
10. **Live unit files read** (`sudo -n grep` / `cat` on `/etc/systemd/system/paperless-*.service`, `redis-paperless.service`, `paperless-exporter.timer`):
    - Every `PAPERLESS_*` setting is an `Environment="PAPERLESS_X=…"` line of each unit (`PAPERLESS_TASK_WORKERS=2` is line 59 of the worker unit), so one `cfg.settings` entry reaches web, scheduler, task-queue and consumer alike.
    - task-queue: `RequiresMountsFor=/mnt/pool/services/paperless`, `PrivateTmp=true`, `ProtectSystem=strict`, `ReadWritePaths=` `/mnt/pool/services/paperless/consume`, `/mnt/pool/services/paperless`, `/mnt/pool/services/paperless/media`, `MemoryMax=2G`, `Restart=on-failure`, `User=paperless`, `SupplementaryGroups=redis-paperless`, `ExecStart=…-paperless-ngx-3.5.1/bin/celery --app paperless worker --loglevel INFO`.
    - web: `JoinsNamespaceOf=paperless-task-queue.service`, `PrivateTmp=true`, the same three `ReadWritePaths`, `ExecStart=… granian --interface asginl --ws paperless.asgi:application`. consumer: `JoinsNamespaceOf=` the same unit, `PrivateTmp=true`, same paths, `MemoryMax=1G`. scheduler: `PrivateTmp=true`, same paths, `After=redis-paperless.service`.
    - exporter: `Conflicts=` consumer, scheduler, task-queue and web; `OnFailure=` the same four units; timer `OnCalendar=01:30:00`, `Persistent=true`.
    - redis-paperless: `ExecStart=… redis-server /var/lib/redis-paperless/redis.conf`, `StateDirectory=redis-paperless`, `PrivateTmp=true`; persistence flags not read by me (S2).
    - The repo module sets no `SCRATCH` anywhere: `rg -n 'scratch|SCRATCH' modules/nixos/services/paperless.nix` → 0 hits.
11. **Module lines read:** `modules/nixos/services/paperless.nix` 590–715 (comment 639–648, `PAPERLESS_TASK_WORKERS` 629, trash dir 622), 728–927 (trash tmpfiles rule 737–742; the warning at 823–825 that a tmpfiles rule under `/mnt/pool` can fire before the mount and create the path on the root filesystem; `mountGate` with `RequiresMountsFor` 754–759; the four unit overrides 765–831), 1425–1560 (collector), 1632–1706 (the two Gatus checks).
12. **Existing rows read, not edited:**
    - `docs/todo/services.md:76` `[blocked:user]`: names the duplicate cleanup as user-gated AND names its tool: `inboxclean paperless --backfill --prune` (preview with `--dry-run`).
    - `docs/todo/services.md:598` `[ready]` "Clean + triage the 75 unacknowledged FAILED paperless tasks": the count is 4,012 today; its scope ("clear/acknowledge them first") covers acknowledging the duplicate rejections.
    - `docs/todo/monitoring.md:154` `[ready]`: "Alert on the paperless FAILED-task backlog actually reaching a human".
    - `TODO_LIST.md:102`: "Deploy authority: queue-fired vs user-manual `nix run .#deploy`", BLOCKED, "asked unanswered by 3+ closeouts", open since 2026-09-21.
13. **Docs read (parts):** `docs/agents/monitoring.md` 1–120 and `docs/agents/integration-registry.md` 1–110: the two-leg anchored `pat()` shape for a value check, the `[BODY]` TrimSpace trap (a `\n`-anchored line must never be the last emission), alert texts must not contain `"` or `\`, and pre-deploy §10 lends new Gatus metrics to the deploy that creates them.
14. **Three read-only subagents dispatched at 13:00** (`zai`, `glm-5.3-flash`, access `read`): **S1 `dup-groups`** per-group table of the 31 groups with task overlap, owners, metadata richness and a keeper recommendation; **S2 `staging-mechanics`** the 3.5.1 source for `SCRATCH`, staging, deletion, celery recovery, redis persistence, the host wiring, live scratch state; **S3 `importer-loss-correlation`** the InboxClean upload code and ledger, and each loss cluster against worker stops, deploys and reboots. At 14:03 S1 had written `dupgroups.{copies.jsonl,meta.tsv,pair.tsv,tasks.jsonl,tasks.tsv}` under `~/.cache/paperless-dup-review/`; none has reported.
15. **Design decisions taken under "get shit done"** (none implemented; each is one owner veto away): durable staging under the data directory (e.1); the collector's metric set (e.3); a stall verdict based on completions rather than on wait time (e.1); "get shit done" read as a yes for deploying and for acknowledging tasks within the `[ready]` row, and NOT read as a yes for pruning documents (g.2).

## b) Partially done

1. **The Nix change is designed and written nowhere.** Done: the collector queries, metric names, HELP wording, the Gatus check shape and the staging path are fixed (e.1, e.3). Open: every line of `modules/nixos/services/paperless.nix` 639–648 and 1455–1545, the scratch setting, `nix-instantiate --parse`, the evo-x2 eval, the read-only run of the new queries, a fixture. Blocker: none technical; the session was stopped by the owner's status request. Effort M.
2. **Doc fixes are located and not edited:** `docs/services/scanner.md:38` and `:70`, the comment at `paperless.nix:639-648`, `docs/services/paperless.md` "Duplicate documents" (line 122), `docs/todo/services.md:598`, and new: `docs/agents/monitoring.md:24`. Effort S. These needed no research and should have been done first (d).
3. **Characterization of the 31 duplicate groups:** delegated to S1, files appearing, no report. Effort S once it lands.
4. **Staging mechanism:** inferred from the unit files (`PrivateTmp=true` on the owning unit, the web unit joining its namespace, the nightly `Conflicts=` stop); the source proof is S2's. Effort S once it lands.
5. **Importer identity:** the repo already says InboxClean's papersync (`paperless.nix:643-646`, `services.md:76`); the code-level confirmation and the re-send path are S3's. Effort S once it lands.
6. **Harvest:** three rows proposed in the 10:43 report, none minted (see "Harvest state").

## c) Not started

| # | Work | Why not | Still wanted? |
| - | ---- | ------- | ------------- |
| 1 | Collector edit, parse, eval, fixture | status request arrived first | yes, first code step |
| 2 | Durable staging edit and VM leg "a staged upload survives a task-queue restart" | waits on S2's source reading | yes |
| 3 | Deploy of either | HEAD undeployable for foreign reasons; box at load 162; owner question g.1 | yes, when g.1 is answered |
| 4 | Acknowledge the 121 duplicate-rejection tasks | read as allowed by `services.md:598`, not done: the owner's request came first | yes |
| 5 | Acknowledge the 1,921 lost-upload tasks | owner question g.3 | unknown until g.3 |
| 6 | Re-send the lost uploads | lives in the InboxClean repo; needs S3's reading of its ledger | yes |
| 7 | Prune the 31 extra copies | user-gated row (`services.md:76`); owner question g.2 | unknown until g.2 |
| 8 | Acknowledge the 1,825 `bulk_update` failures | only after the index step is non-fatal (06:01 f3) | yes, later |
| 9 | Ghost-row cleanup and policy | found at 13:1x; not designed beyond e.4 | yes |
| 10 | Negative-test legs for the collector and the staging | not begun | yes |
| 11 | `FEATURES.md`, `CHANGELOG` and runbook updates | follow the change | yes |
| 12 | Pre-read of `docs/agents/nix-flakes.md` and `docs/agents/systemd.md` (the routing table's "read first" for Nix and systemd work) | **forgotten**; neither was read this session | yes, before the first `paperless.nix` edit |

## d) TOTALLY FUCKED UP

### Live problems in the system (severity: users first)

1. **1,921 accepted uploads were never archived, and the mechanism is still live.** Last loss 2026-12-02; nothing is deployed that would stop the next one. Every task-queue stop (the exporter's nightly `Conflicts=` at 01:30, every deploy, every reboot) destroys whatever is staged in the unit's private `/tmp` (inference until S2 reports). Mitigation: none. Blocks users: those documents are missing from the archive.
2. **The box was at load 162 with io PSI 24 % at 14:04**, up from 70 at 12:52. Not diagnosed (the owner limited this report to the session's own work). A deploy battery run into that state measures the storm, not the change.
3. **HEAD cannot be deployed** by two other sessions' evidence (stale fixed-output derivations after the lock waves). Mitigation: wait for the deploy-fix session, or the minimal-worktree deploy of g.1.
4. **25 ghost task rows** sit in `pending`/`started` since August: `paperless_tasks_pending_total` is permanently 25 and the UI's task list shows work that does not exist. No upstream recovery was found by me (S2 is reading the source). Blocks nobody directly; it blinds the queue signal.
5. **13 failed units**, among them `paperless-exporter` (the portable export is stale since 2026-11-21 per the 06:01 report).
6. **Three paperless status reports in one day carry three separate next-lists** (06:01: 41 items; 10:43: 33; this one), and none was harvested because each session was told to wait. The backlog lives in reports no dispatch reads.

### Session cost of my own errors

1. **72 minutes, zero edits.** The owner said "get shit done"; the session produced reads, counts, a design and three delegated investigations. The no-research doc fixes (10:43 f.2, f.3, f.13, f.14) were the first item of my own next-steps list and I skipped them for research.
2. **Context burned on oversized reads, against my own 10:43 rule "cap every probe":** `docs/agents/monitoring.md` lines 1–120 (single lines of about 1,000 characters); 40 lines × 900 characters of each of the two forgejo deployability reports where the verdict table was enough; 60 lines of `NEXT.md`; a 60-line outline grep of the 06:01 report.
3. **Re-derived a fact the repo states.** The summary I inherited said "importer identity: inferred, not confirmed"; `paperless.nix:643-646` and `services.md:76` had the answer in lines I had already read. S3 still adds the code and the loss correlation, but I wrote its prompt before reading what the repo knew.
4. **A grep that could not match:** `Environment=PAPERLESS_(…)` missed the live form `Environment="PAPERLESS_TASK_WORKERS=2"` (quote after `=`); noticed and corrected by printing the unit file. Had I trusted the first result I would have concluded the settings are not unit `Environment=` lines.
5. **S2's prompt carried no rule about secret values** (S3's did), although S2 reads a unit file, a redis config and env files. Sent to it at 14:05 by `agent_send`. Until its report arrives: nothing from it goes into a doc unchecked.
6. **"Forgotten" list:** the two `docs/agents` pre-reads (c.12); `TODO_LIST.md`'s NOW block was not re-read this session (line 102 only); the generation number of the running system was not read.

### Self-review questions

1. **What did you forget?** The cheap edits first; the two agent pre-reads; that a queue-age gauge must survive the ghost rows (the data caught it, the design had not); S2's secret rule.
2. **What is stupid that we do anyway?** Deploying from a HEAD that other sessions change three times an hour while it cannot deploy at all; an alert whose only exit is a human clicking "acknowledge" in a UI nobody opens; status reports as the backlog.
3. **What could you have done better?** Edit, verify, then delegate the research in parallel. Cap every read at 300 characters per line.
4. **What can you still improve?** Everything in c) and f).
5. **Did you lie?** No. One earlier claim of mine was weaker than the evidence (below, "Corrections"). Numbers quoted as inherited are marked.
6. **How can we be less stupid?** A verdict built on completions (e.1) instead of a wait threshold; one metric name per concept; harvest at authoring time unless told to wait, and say so in the report.
7. **Ghost systems?** (a) `inboxclean paperless --backfill --prune` is a tested prune tool for exactly the 31 extra copies and has not been used for them (row `services.md:76`, user-gated). Integrate it: it is the sanctioned path (g.2). (b) `paperless_tasks_pending_total` and `paperless_tasks_failed_by_type` are emitted and read by nothing. Either give them a reader or mark them informational (f.13).
8. **Scope creep?** Yes, small: a queue verdict gauge and a ghost-row window were not in any row; both are needed for the 06:01 queue-age proposal to work at all, and both are the owner's to veto.
9. **Did we remove something useful?** Nothing was removed.
10. **Split brains?** (a) Two names and two thresholds for one metric: `paperless_tasks_oldest_pending_consume_age_seconds` at 15 minutes (06:01 e.4) against `paperless_tasks_queue_oldest_wait_seconds` (10:43 f.21) against a 6-hour verdict (this session's first idea, replaced by e.1). One must win: the 06:01 name. (b) `docs/agents/monitoring.md:24` calls the `failed_unack_total 0` check an "unverified candidate"; it is now verified and the line is stale. (c) The known one: `paperless.nix:646` says a rejected duplicate "never re-uploads" while `scanner.md:38` and `:70` speak of a re-scan.
11. **Tests?** No test pins the paperless task metrics (`rg` over `tests/`, `flake/`, `scripts/`, `lib/`: one comment hit in `tests/test-helpers.nix:87`), and no VM leg covers staging. The change should add a fixture for the class split and the VM leg in c.2. `tests/test-paperless.nix` exists and was not read.
12. **Inherited claims re-verified?** Re-read at the source this session: worker count 2 (unit line 59); `PrivateTmp`, `JoinsNamespaceOf`, `ReadWritePaths` on the three units; exporter `Conflicts=` ×4 and the 01:30 timer; the 4,012 split (recounted); 31 groups (recounted). Not re-verified: "HEAD undeployable" (two reports, no run); the stop mechanism (inference).

### Corrections to earlier reports

- **10:43 report, "Importer identity: inferred, not confirmed"**: the repo itself names InboxClean's papersync and its per-account ledgers (`modules/nixos/services/paperless.nix:643-646`; `docs/todo/services.md:76` names the prune command). Code-level confirmation stays open (S3).
- **10:43 f.21 and 06:01 e.4**: one queue-age metric, name `paperless_tasks_oldest_pending_consume_age_seconds`. The 06:01 threshold of 15 minutes contradicts the measured waits (a.8: p50 642 s, p99 4,403 s on ordinary batch days); a threshold cannot separate busy from stalled, a completions check can (e.1).
- **`docs/agents/monitoring.md:24**: "unverified candidates of the same class: `paperless_tasks_failed_unack_total 0`" is now verified.** It is a level gauge (an unacknowledged count), not a counter, and it latches until a human acknowledges: 4,012 rows have waited since 2026-10-30. Duplicate rejections (121, growing with every statement mailed to two mailboxes) will keep re-firing it until they leave the total.

## e) WHAT WE SHOULD IMPROVE

### Design (paperless)

1. **Durable staging and a stall verdict.**
   - `PAPERLESS_SCRATCH = "${dataDir}/scratch"` (the pool-backed data directory): all four units already carry it in `ReadWritePaths`, `RequiresMountsFor` guarantees the mount before any unit starts, and the directory is writable by the paperless user. The directory is created by the unit after the mount, NOT by a tmpfiles rule (`paperless.nix:823-825`: a tmpfiles rule under `/mnt/pool` can pre-create the path on the root filesystem). Orphaned staged files (failed or interrupted tasks) get an age-based cleanup. VM leg: a staged upload survives a task-queue restart. Open until S2 reports: what else paperless keeps in `SCRATCH` (OCR and archive scratch), which decides whether the pool is the right disk.
   - Stall verdict for the collector: `paperless_tasks_consume_queue_ok` is 0 only when a `consume_file` task CREATED in the last 24 hours is older than 30 minutes AND no `consume_file` task has COMPLETED in the last 30 minutes. The 24-hour window keeps the 25 ghost rows out; the completions clause separates a busy batch day (12-02: 1,169 tasks, waits up to 3.7 hours, completions flowing) from a stall (no completions). The level stays visible as `paperless_tasks_oldest_pending_consume_age_seconds` (-1 = no such task).
2. **The ghost rows.** Clean the 25 stale rows and decide a rule for future ones (a worker stop leaves `started` rows forever). Until then `paperless_tasks_pending_total` is not a queue depth.
3. **Collector classes.** Four new gauges: `paperless_tasks_duplicate_rejected_unack`, `paperless_tasks_staged_file_lost_unack` (`error_type = 'ConsumerError'` and `File not found` in the message), `paperless_tasks_oldest_pending_consume_age_seconds`, `paperless_tasks_consume_queue_ok`. Duplicate rejections leave BOTH `paperless_tasks_failed_unack_total` and `paperless_tasks_failed_by_type`, so `sum(by_type)` stays equal to the total. A separate Gatus check "Paperless Consume Queue" (two-leg anchored form, alert text free of `"` and `\`), because the "Paperless Failed Tasks" check is latched at 4,012 and would hide a second condition.
4. **Backlog triage by class.** Acknowledge 121 rejections (in scope of `services.md:598`); lost uploads and `bulk_update` per g.3 and 06:01 f3; review the 125.
5. **The uploader contract.** Every API uploader reads the task result and sends the file again when the task fails (InboxClean's own repo).
6. **The nightly stop.** Decide whether the exporter may keep stopping the four app units at 01:30 (06:01 f41).
7. **The race.** A per-run content-hash set in every uploader; then serialized workers or an upstream checksum claim for the two-path case.
8. **Prune through the tool that exists**: `inboxclean paperless --backfill --prune`, dry-run output first.

### Process (mine, for the next session)

9. **Edit first, research second.** The doc fixes needed ten minutes and nothing else.
10. **`cut -c1-300` on every read of `docs/agents/*` and `docs/status/*`.**
11. **One name, one threshold per metric**, chosen from the earlier reports before a new one is proposed.
12. **Read the repo's own statements about a fact before delegating its confirmation.**
13. **Every subagent prompt carries the secret rule**, whatever it reads.

## f) Next (ranked by impact)

Impact: C critical, H high, M medium, L low. Effort: S under 30 min, M 30 min to 2 h, L over 2 h. "Carried" items repeat a 10:43 item unchanged in substance; the number in brackets is that item.

| # | Task | Impact | Effort | Category |
| - | ---- | ------ | ------ | -------- |
| 1 | Owner answers g.1 to g.3 | C | S | Decision |
| 2 | Doc fixes that need no research: `docs/services/scanner.md:38` and `:70`; comment `paperless.nix:639-648`; `docs/services/paperless.md` "Duplicate documents"; `docs/agents/monitoring.md:24`; `docs/todo/services.md:598` (75 to 4,012 by class) [2, 3, 13, 14] | M | S | Docs |
| 3 | Collector: the four gauges, rejections out of total and by-type, HELP lines, the "Paperless Consume Queue" Gatus check; parse, eval, read-only run of the new queries, a fixture that pins the class split [4, 21] | H | M | Feature |
| 4 | Durable staging: `PAPERLESS_SCRATCH` under the data directory, created by the unit after the mount, orphan cleanup, VM leg "a staged upload survives a task-queue restart" [6, 19] | C | M | Bug |
| 5 | Read the three subagent reports and fold them in (groups table, source proof, importer code, loss correlation) | M | S | Docs |
| 6 | Deploy per g.1: HEAD once deployable, or a worktree pinned at the running revision plus this change only | H | M | Deploy |
| 7 | Acknowledge the 121 duplicate-rejection tasks [7] | H | S | Cleanup |
| 8 | Re-send the 1,921 lost uploads from InboxClean, dry-run first [5] | C | M | Bug |
| 9 | Prune the 31 extra copies with `inboxclean paperless --backfill --prune`, dry-run output first, keeper rule from the groups table [12] | L | S | Cleanup |
| 10 | Acknowledge the 1,825 `bulk_update` failures once the index step is non-fatal [8] | H | S | Cleanup |
| 11 | Review the 125 other unacknowledged consume errors [9] | M | M | Bug |
| 12 | Ghost rows: clean the 25 stale `pending`/`started` rows and add a rule so a worker stop cannot leave them (new) | M | S | Cleanup |
| 13 | Give `paperless_tasks_pending_total` and `paperless_tasks_failed_by_type` a reader, or mark them informational (new) | L | S | Monitoring |
| 14 | Uploader content-hash set per run; then serialized workers or an upstream checksum claim [11] | M | S | Bug |
| 15 | Decide the exporter's nightly stop of the four app units [22] | M | M | Decision |
| 16 | Read the critical-rules blocks of `docs/agents/nix-flakes.md` and `docs/agents/systemd.md` before the first `paperless.nix` edit (new) | M | S | Quality |
| 17 | Before any deploy: name the job behind the load and wait for it (new) | H | S | Deploy |
| 18 | Harvest at most 3 queue rows with library twins, deduped against the 06:01 proposals; the intake rule asks for as many rows closed as minted [15] | M | S | Docs |
| 19 | Annotate the 06:01 and 10:43 reports where this one supersedes them (queue-age name, importer status) (new) | L | S | Docs |
| 20 | `redis-paperless` durability: do queued tasks survive a restart [17] | H | S | Bug |
| 21 | Loss correlation per cluster against worker stops, deploys and reboots [18] | M | S | Bug |
| 22 | Upstream issue for the checksum claim, after the verify-before-filing gate | M | M | Upstream |
| 23 | SigNoz rule (or-absent form) on the queue age if an earlier-than-30-minutes stall alarm is wanted once the verdict has run quiet (new) | L | S | Monitoring |
| 24 | `docs/services/paperless.md`: runbook for durable staging, ghost rows and the lost-upload rule | M | S | Docs |
| 25 | `FEATURES.md` rows for durable staging and the collector classes, after the deploy (new) | L | S | Docs |
| 26 | VM characterization: two identical files dropped together [28] | M | S | Quality |
| 27 | Read the mail-rule table for two rules matching one message [29] | M | S | Bug |
| 28 | `scan-to-paperless.sh status` duplicate line [26] | L | S | Docs |
| 29 | `bulk_edit.py` paths under rejection [27] | L | S | Docs |
| 30 | Rest of `scripts/archive-qonto-corpus.sh` `upload_document` [23] | L | S | Bug |
| 31 | Trash purge age on 3.5.1 and the module's `PAPERLESS_TRASH_*` settings [24] | L | S | Docs |
| 32 | 3.1.3 `tasks.py` plugin order for the November pairs [25] | L | S | Docs |
| 33 | Record the guarded-query recipe in `docs/agents/monitoring.md` [30] | L | S | Docs |
| 34 | `--logs`-classify CI run 46884809252 [32] | L | S | Pipeline |
| 35 | One merged pass over the three paperless reports' next-lists into the domain libraries, so the backlog leaves `docs/status/` (new) | M | M | Docs |
| 36 | Session-start probe for the next session, with `--gate` [31, 33] | L | S | Docs |

## g) Questions I cannot answer myself

1. **Deploy path.** HEAD cannot be deployed today for reasons outside paperless, and the box was at load 162 at 14:04. When the paperless change is written and evaluated: do I deploy it from a worktree pinned at the revision of the running system plus this change only (small blast radius, but a deploy from something that is not HEAD), or do I leave it in HEAD for the next full deploy by whoever repairs the fixed-output derivations (no extra risk from me, live date unknown)? Tried: read both deployability reports and the list of deploy logs; did not run the deploy battery, because the owner said wait.
2. **Prune.** `docs/todo/services.md:76` marks the duplicate cleanup as user-gated and names the tool (`inboxclean paperless --backfill --prune`, dry-run first). Is "get shit done" the go for that command on the 31 extra copies (I post the dry-run list first and keep the oldest copy unless the groups table shows a richer one), or do you run it yourself? Tried: read the row and the module comment; the per-group table is S1's, still running.
3. **Lost uploads.** The 1,921 lost-upload tasks keep "Paperless Failed Tasks" red until someone acknowledges them. Acknowledge now (the alert can go green while those documents stay missing until InboxClean re-sends), or keep them unacknowledged as the visible record of the loss until the re-send has happened? Tried: counted them by class and day; whether InboxClean can re-send is what S3 is reading in its code.

## Harvest state

Nothing harvested. Reason, recorded here as the rules allow: the owner asked for this report and then a wait, and the intake rule caps new queue rows at 3 per session. Section f is the harvest input.

Existing rows this report touches (found by grep, not re-stamped): `docs/todo/services.md:598` (count 75 → 4,012), `docs/todo/services.md:76` (prune, user-gated), `docs/todo/monitoring.md:154`, `TODO_LIST.md:102` (deploy authority).

Proposed queue rows, unchanged from the 10:43 report, paired with twins in `docs/todo/services.md` and `docs/todo/monitoring.md`: durable staging (f.4, f.8, f.20); collector class split and queue verdict (f.3; merges 06:01 f4 and f6); triage the 4,012 by class (f.7 to f.11; a re-stamp of `services.md:598`). The ghost-row item (f.12) folds into the collector row to stay within the cap.

## In flight at report time

The three subagents are read-only and report on their own. They are left running because their results are the input to f.5; say stop and they are stopped.

## Artifacts left on disk

`~/.cache/paperless-dup-review/errortypes.txt` (the `error_type` census of a.5), `~/.cache/paperless-dup-review/dupgroups.*` (S1, in progress), `~/.cache/paperless-dup-review/mechanics/` (S2), `~/.cache/paperless-dup-review/importer/` (S3), `probe.log` and `docs.jsonl` (earlier sessions). No secrets written by this session.
