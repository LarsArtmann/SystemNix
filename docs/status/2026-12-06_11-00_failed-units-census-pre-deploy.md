# Failed units census — pre-deploy — 2026-12-06 11:00 (evo-x2)

Census taken **2026-12-06 10:45:10 CET** (`systemctl --failed`, read-only). 17 units were in `failed` state at census time. `Result=` fields are unreliable here (`deploy.sh` blanket `reset-failed` clears them); the table uses durable fields: `ExecMainStatus`/`ExecMainCode` and the unit journal. `ExecMainCode=2/status=15` = start timed out and systemd SIGTERMed it; `ExecMainStatus=0` with `failed` state = failure in a control process (`ExecStartPre`/gate), main never ran.

| Unit                            | ExecMainStatus/Code | StateChangeTimestamp        | Journal cause (one line)                                                                                                                                                 |
| ------------------------------- | ------------------- | --------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| bank-sync-paperless.service     | 69 / 1 (exited)     | Sun 2026-12-06 03:02:32 CET | Paperless-ngx rejects uploads (`[rejection:paperless.client_error]`) for 3 old Wise statements + receipts; both archival modes failed                                    |
| borgbackup-job-hetzner.service  | 0 / 0 (never ran)   | Sun 2026-12-06 06:30:00 CET | ExecStartPre `borg-offsite-key-check`: no SSH key installed on the StorageBox; unit says generate ed25519 key, install via install-ssh-key, store in borg_ssh_key secret |
| browser-history-agent.service   | 1 / 1 (exited)      | Sun 2026-12-06 10:44:21 CET | Failed at 10:44:21 (cause line already reset-blocked); timer re-ran it 10:49:19 and it **finished successfully** — self-cleared from the failed list after census        |
| btrbk-data.service              | 0 / 0 (never ran)   | Sat 2026-12-05 23:30:00 CET | Deliberate tripwire: gate SKIPS nightly pool send due to known `/data` EIO (docs/todo/storage.md P0); expected until T04–T08 repair removes the gate                     |
| crm-alarm-memory-budget.service | 2 / 1 (exited)      | Sun 2026-12-06 10:43:17 CET | Alarm firing by design: 355319 swap pages, heap ping-ponging through zram; FIX says raise MemoryMax in modules/nixos/services/crm.nix and deploy                         |
| cv-scan.service                 | 15 / 2 (killed)     | Sun 2026-12-06 06:26:00 CET | start operation timed out (pipeline API calls had returned 200 at 06:23; TERM at TimeoutStartSec)                                                                        |
| cvagent-scan.service            | 15 / 2 (killed)     | Sun 2026-12-06 07:50:22 CET | start operation timed out mid-repo-walk (1h50m runtime, 51.7G read / 73.7G written, swap peak 1.8G)                                                                      |
| disk-growth-check.service       | 1 / 1 (exited)      | Sun 2026-12-06 00:22:46 CET | WARNING: /data grew 8.3GB in 24h vs 5G/day threshold (683GB total) — tripwire exit 1 by design                                                                           |
| forgejo-restore-drill.service   | 15 / 2 (killed)     | Sun 2026-12-06 07:00:03 CET | start operation timed out: dump path found (forgejo-20261206-033735.zip) but drill killed after 1h (1.6G mem peak, 5.8G swap peak)                                       |
| inboxclean-backup.service       | 15 / 2 (killed)     | Sun 2026-12-06 05:00:00 CET | start operation timed out: online .backup ran 29m59.999s then TERM at 30min timeout (2.8G mem peak)                                                                      |
| inboxclean-sync.service         | 75 / 1 (exited)     | Sun 2026-12-06 10:22:28 CET | Gmail `list_history.rate_limit` — TEMPFAIL, self-described temporary, no data lost, retry later                                                                          |
| monitor365-pool-copy.service    | 1 / 1 (exited)      | Sun 2026-12-06 03:29:03 CET | `cp: cannot stat '/mnt/pool/services/monitor365/backups/monitor365.duckdb.backup_20261206T020031Z.db': Permission denied`                                                |
| nix-optimise.service            | 1 / 1 (exited)      | Sun 2026-12-06 03:47:26 CET | `nix-store --optimise`: `getting status of /nix/store/8w9649...-source: No such file or directory` — dangling store path (GC inconsistency)                              |
| paperless-exporter.service      | 1 / 1 (exited)      | Sun 2026-12-06 01:32:00 CET | Python copyfile FileNotFoundError: source PDF missing from /mnt/pool originals (2023/…/Faktura Pro Forma FPF-93-2023 …pdf) — dangling index entry                        |
| pim-sync.service                | 1 / 1 (exited)      | Sun 2026-12-06 10:46:29 CET | Google OAuth `invalid_grant` ("Token has been expired or revoked") + Stalwart CardDAV PROPFIND 403 — needs re-auth, not a deploy                                         |
| rust-cache-gc.service           | 1 / 1 (exited)      | Sun 2026-12-06 05:15:09 CET | bash bug in generated start script: `line 133: local: can only be used in a function` (started at 19% usage, healthy)                                                    |
| service-health-check.service    | 1 / 1 (exited)      | Sun 2026-12-06 10:32:16 CET | Exits 1 because it _lists_ other failed units (paperless-exporter, rust-cache-gc, gdd-crtsh user unit) — symptom mirror, not independent failure                         |

## Reading

**Blanket-reset artifact: none.** All 17 `StateChangeTimestamp`s are distinct and spread naturally across the night (23:30 → 10:46). No shared-timestamp cluster, so this census reflects genuine accumulated failures, not a recent `reset-failed` sweep. The two `ExecMainStatus=0` rows (borgbackup-job-hetzner, btrbk-data) are `ExecStartPre`/gate failures with no `Result=` residue to lean on — exactly the case where durable fields carry the truth.

**Chronic, already known (8 — all on the known list):** inboxclean-sync (Gmail rate limit, transient), borgbackup-job-hetzner (missing StorageBox SSH key), btrbk-data (deliberate EIO tripwire), nix-optimise (dangling store path), browser-history-agent (failed at census, self-healed at 10:49:19 — note: failed count is now 16), forgejo-restore-drill (timeout), monitor365-pool-copy (Permission denied on pool copy), disk-growth-check (8.3GB/day tripwire).

**Chronic but _not_ on the known list (7):** all already failing before 2026-12-05, so not new either: crm-alarm-memory-budget (since ≤Dec 04), cv-scan (≤Dec 04), cvagent-scan (≤Dec 04), inboxclean-backup (≤Dec 04), paperless-exporter (≤Dec 04), pim-sync (≤Dec 04), service-health-check (≤Dec 04). Recommend adding these to the known-chronic registry.

**New since 2026-12-05 (2):** bank-sync-paperless (first-ever failure; Paperless-ngx rejecting Wise uploads) and rust-cache-gc (first-ever failure; `local` outside function bug at line 133 of the generated start script). Both need real fixes.

**Resolved by a deploy by itself: none.** There is no DNS-resolution or OIDC-gate cascade signature in any journal line this cycle, so the usual "cascades clear on a healthy start" category is empty. Notably pim-sync's `invalid_grant` is a revoked Google OAuth token (permanent until interactive re-auth), not the deploy-time OIDC gate — do not expect the deploy to clear it.

**Need a fix (by priority):**

1. **rust-cache-gc** — real code regression, first occurrence; trivial bash fix.
2. **bank-sync-paperless** — new; investigate why Paperless-ngx client-errors on Wise uploads (2021–2022 windows).
3. **pim-sync** — re-auth Google OAuth token; check Stalwart CardDAV 403 (dav/card permission).
4. **monitor365-pool-copy** — file permission on `/mnt/pool/services/monitor365/backups/`.
5. **paperless-exporter** — dangling document index entry (missing original PDF); needs skip-and-continue or index cleanup.
6. **borgbackup-job-hetzner** — generate/install StorageBox SSH key per the unit's own instructions (offsite backups are currently _not happening_).
7. **cv-scan / cvagent-scan / forgejo-restore-drill / inboxclean-backup** — jobs outgrew `TimeoutStartSec` (1h–30m ceilings); raise timeouts or make jobs resumable/incremental.
8. **nix-optimise** — dangling store path; will likely self-resolve on next GC, else `nix-store --verify`.
9. **crm-alarm-memory-budget** — raise `MemoryMax` in `modules/nixos/services/crm.nix` per the alarm's own FIX line; this alarm is working correctly and should stay failing until then.
10. **btrbk-data / disk-growth-check** — deliberate tripwires (known `/data` EIO P0; 8.3GB/day growth); leave failing, fix the underlying storage issue (T04–T08).

**No action:** inboxclean-sync (Gmail rate limit, retries on next timer), service-health-check (mirrors other failures; clears as the list shrinks), browser-history-agent (already cleared itself).

Deploy-side note for the post-deploy census: this pre-deploy baseline is 17 units (16 live as of 10:54:41 CET). The deploy's blanket `reset-failed` will wipe `Result=`; re-read `ExecMainStatus`/`StateChangeTimestamp` and the timers' next firings rather than trusting a shrinking `systemctl --failed` list.

Nothing was restarted, stopped, enabled, or reset; all commands were read-only (`systemctl --failed/show`, `journalctl`, `date`). File intentionally left uncommitted (auto-commit daemon sweeps new files).
