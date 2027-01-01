# bank-sync (Wise) — Agent Notes

> Module: upstream flake via SystemNix wrapper. Bullets migrated verbatim from AGENTS.md on 2026-10-01 (restructure). SCA runbook: [bank-sync-sca.md](./bank-sync-sca.md).

## Gotchas

- **The post-deploy battery judges sync cycles on the live state, not on the since-start counter (2026-12-16):** the old leg failed on any `bank_sync_sync_errors_total` above zero, on the premise that a deploy restarts the unit. It does not, so one storm-time `SQLITE_BUSY` (the SQLite store on the HDD pool under an I/O storm: `database is locked (5)`, `context deadline exceeded`, syncs of 3 to 16 minutes) kept every later deploy red until the next restart; 2026-12-16 10:42 exited 3 on four errors while the service had recovered by itself 30 minutes after each one. The verdict (`scripts/lib/bank-sync-sync-state.sh`, fixture-pinned by `scripts/test-bank-sync-sync-state.sh`): FAIL on the sustained-failure sentinel, a provider two failures deep, an unreadable provider depth, a cause that is not a storage timeout, or unreadable metrics; WARN when every provider is back at 0 or one is a single failure deep with only storage-timeout causes. The sustained-failure alert stays with `Bank-Sync Sync Sustained`.

- **The 2026-11-14 exit-65 "crash-loop" was a FALSE-POSITIVE preflight verdict — fixed UPSTREAM at bank-sync 8e170d05, input floated, no data surgery (owner-pin doctrine lift wave)** — the 13:53 gen-1007 switch built bank-sync 93ead5fc whose vendored go-cqrs-lite (9673552f, catalog/v4.12.0 era) keys streams BARE (`<type>:<id.Get()>`, the 2026-10-17 disk-truth wave) while the prod journal legitimately holds the pre-wave DISPLAY-form keys (`BalanceSync:StreamMarker:<id>` — d15e0a48-era rendering, 123k rows at v2700, first-hand sqlite). The current cqrs adapters SERVE that journal fine via the sticky legacy-key fallback (`system/v4/stream_key.go: resolveStreamKey` — loads AND appends stay on the legacy key), but the snapshot-alignment preflight counted only the bare form: all 65 healthy streams read "journal has 0 event(s)" → `[Corruption:cqrs.journal_snapshot_divergence]` → exit 65, 13:53→evening. **The same-day ad8a90c9 rollback pin NEVER restored service** — the deploy was pressure-gate-blocked (DEPLOY_FORCE_PRESSURE=2 band; two WDT freezes in that class), so the pinned rev never shipped and the crash-loop continued on the live 93ead5fc binary. Fix (bank-sync 8e170d05): `resolveJournalCount` mirrors `resolveStreamKey` (legacy-form count first, bare only when no legacy rows) — the engine and the preflight now agree on the key basis; genuine divergence (zero rows under BOTH forms) still refuses with the migrate-journal remedy. Regression test `TestPreflightAcceptsLegacyKeyedJournal` pins the exact prod key shape. SystemNix input floats on `?ref=refs/heads/master` (owner directive 2026-11-14: LarsArtmann inputs are NEVER pinned — `ownerPinViolations` in lib/flake-input-pin-audit.nix enforces it at eval). Lesson over the 2026-10-12 bullet below: a key-rendering change in cqrs needs every COUNT/SUM surface in consumers to go through the same sticky resolution the engine uses — any bare-form count is a latent false-corruption verdict against pre-wave journals.
- **go-cqrs-lite pin d15e0a48 changes stream-key rendering — bank-sync `eb7818c6` cannot start against any pre-existing journal (2026-10-12/13 crash-loop; fixed by rollback 2026-10-13)** — the Oct-12 re-pin (go-cqrs-lite `7142e43` → `d15e0a48`) changed `id.ParseStreamID`/`StreamID.String()` from verbatim composite keys (`BalanceSync:profile:wise:14757634`) to brand-prefixed namespaced-hash round-trips (`BalanceSync:StreamMarker:01M0D6ER…`). Journal rows use pre-re-pin spellings (readable composite keys `BalanceSync:profile:wise:14757634`; an older ULID variant `BalanceSync:<ulid>` coexists — 8,260 distinct stream_ids total), all 45 snapshots readable — the NEW-pin key (`BalanceSync:StreamMarker:01M0D6ER…`) matches ZERO rows of either spelling, so the preflight's `StreamVersion` count returned 0 for all 45 streams → `[Corruption:cqrs.journal_snapshot_divergence]` → exit 65 crash-loop, 502 on banksync.home.lan. **The data was never lost** (journal 171,945 rows, snapshots aligned: readable keys, version ≤ count) and the daemon's own remedy is a NO-OP for this class: `bank-sync migrate-journal` is a legacy-events→journal copy (already done 2026-10-05; re-run = "already migrated") — the remedy text is wrong for key-basis mismatches. Fix: SystemNix `flake.lock` rolled the bank-sync input back to `67dd64526` (last buildable pre-bump rev, pins `7142e43`, carries the 2026-10-07 sentinel gauges so both Gatus checks stay valid); deployed 2026-10-13 14:53, daemon up, `/health/ready` 200. **Re-bump past `67dd64526` is BLOCKED** until upstream restores old-key read compatibility — see [docs/todo/upstream.md](../todo/upstream.md). If a future pin changes the WRITE path too, streams silently fork under new keys — the preflight refusing loudly is the 2026-10-03-class guard working; never bypass it. **RE-FLOAT + DURABLE PIN (2026-10-14):** the lock-only rollback was floated forward again within hours by the evening re-lock wave (`618d4593`, 2026-10-13 21:21) — the 2026-10-14 01:32 deploy crash-looped bank-sync on the identical exit-65 class, AND the crash-loop made activation exit 4, which skips nh's profile anchoring (`UNANCHORED` — a reboot would have reverted the whole deploy). Fix: `nix flake lock --override-input bank-sync github:LarsArtmann/bank-sync/67dd64526e5a55d86ff40ab49ce4a07794922962` PLUS a hard `?rev=` pin on the flake.nix input URL (makes `nix flake update bank-sync` and blanket re-locks NO-OPs by design — the documented-reason class of the pin policy). Deployed 2026-10-14 02:00 as system-881: `/health/ready` 200, commands dispatching; lift the pin by editing the flake.nix URL after upstream lands the fix.
- **Wise SCA (Strong Customer Authentication) gates bank-sync balance statements (~every 90 days, UK/EEA profiles)** — Wise answers `GET /v1/profiles/{id}/balance-statements/{id}/statement.json` with **403 + EMPTY body**; verdict + one-time token (OTT) live in the `x-2fa-approval-result`/`x-2fa-approval` RESPONSE HEADERS, which wise-go < v0.6.1 discarded (a bare unexplained 403 → zero transactions synced). Since bank-sync 2026-09-16 the OTT VALUE is never logged (bool `approval_token_issued` only). Renewal, in order: **the dashboard approval flow** (bank-sync ≥ 2026-09-16, `run` mode — Sync State card → "Wise approval needed" → Approve now: probe → channel → OTP → verify → auto-sync, riding the daemon's own Wise creds; OTT held in a server-side session, never rendered), then the CLI `bank-sync sca status` / `sca approve` (same Wise env as the daemon; `sca status` is the ONLY sanctioned token-value surface), then break-glass env drop-in `BANK_SYNC_WISE_SCA_APPROVAL_TOKEN=<ott>` for exactly one cycle (the service still carries `EnvironmentFile = ["-/var/lib/bank-sync-sca/token.env"]` — root-owned 0400, `-` makes absence a no-op). Full runbook: `docs/services/bank-sync-sca.md`. A plain 403 WITHOUT 2FA headers = personal-token regional restriction instead (statements unsupported outside US/CA/AU/NZ/SG/MY) — different fix. **Re-armed again 2026-09-30** (618 cumulative challenges; `bank_sync_sync_errors_total 3` kept the deploy smoke red — the counter is restart-cumulative, so only a post-approval restart clears it); approval pending the user's OTP via the dashboard flow.
- **Wise phone number CHANGED → `bank.empty_sca_token` on EVERY balance + dashboard SCA probes (2026-10-09 20:31 onset)** — changing the number on Wise resets the profile's 2FA/SCA state; Wise then 403s statements with the `x-2fa-approval-result` verdict header but NO `x-2fa-approval` OTT, so nothing is approvable (transfers fallback refuses loudly on a token-less challenge by design — cycles FAIL instead of degrading). Distinct from a plain 403 without 2FA headers (regional restriction) and from the challenge-healthy wrong-number class (codes sent, undeliverable). Remedy runs on wise.com first (web statement view re-arms OTT issuance), THEN the dashboard approve flow with the new number; full decision tree + journal forensic: [bank-sync-sca.md](./bank-sync-sca.md). Monitoring note: `bank_sync_sca_approval_pending` stays 0 through this class (verdict-only 403s error out instead of producing an ApprovalBlocked verdict) — only `bank_sync_sync_sustained_failure` pages (132-cycle streak by 2026-10-14).
- **Wise API rejects non-UTC timestamps with 422 `wrong.date.format` (fixed 2026-08-21, wise-go v0.8.1)** — Wise demands `YYYY-MM-DDTHH:mm:ssZ`; a numeric zone offset (`+02:00`) is refused. wise-go < v0.8.1 formatted caller-local `time.Time` as-is, and bank-sync's sync window `to` bound is host-local `time.Now()` — EVERY `/v1/transfers` call 422'd for ~2.5 days (2026-08-19..21), including the SCA transfers fallback that exists to ride out statement challenges (silent partial degradation: balances synced, transfers didn't; only per-run "15 sync failure(s)" journal lines revealed it). wise-go's `formatWiseTimestamp` now normalizes all outgoing query timestamps (`createdDateStart/End`, `intervalStart/End`, rates `time`) to UTC; callers may pass any zone. Symptom signature: `wise: api error (422): wrong.date.format` with `createdDateEnd=…%2B02%3A00` in the URL
- **bank-sync SQLite migration v5 MUST be idempotent + record its version (fixed 2026-08-21)** — the original v5 ran a bare `ALTER TABLE … ADD COLUMN last_error_code` and never wrote version 5 to `schema_migrations` (only v4 recorded itself; the fresh path seeds 1-5). On the pool DB (v4-era) the first start applied the column, and the FIRST RESTART crash-looped with `duplicate column name: last_error_code` → exit 69 → start-limit-hit (bank-sync down until the heal). migrateToV5 now checks `PRAGMA table_info`, skips an existing column, and records version 5 in the same transaction. General rule for this schema: every incremental migration must (a) record its version atomically with its changes and (b) tolerate re-execution — SQLite `ALTER TABLE ADD COLUMN` has no `IF NOT EXISTS`
- **bank-sync statement_coverage RFC3339 corruption — tolerant read + V10 canonicalization (fix committed locally 2026-09-06, UNPUSHED; writer never identified)** — `[corruption] db.scan: unparseable sync_states.statement_coverage` fired on every 5-min sync per balance because the mapper parsed the column with a single canonical layout while the stored values were bare RFC3339 (`2026-09-06T13:36:24Z`). Fix (bank-sync `a9b0b8e..60015cc`): `parseStoredTimestamp` tolerant multi-layout read (canonical + RFC3339 variants, static sentinel for err113) + migration V10 canonicalizing existing rows (V4 discipline: raw-BLOB read, Go rewrite, one tx incl. version record; `''` sentinel untouched) + 3 Ginkgo specs. **Forensics that did NOT add up (2026-09-06, exhaustive):** NO bank-sync binary can write that format — proven three ways: the only writer (SyncStateProjection `internal/cqrs/projections.go:~206`) binds `time.Time` (born that way in 5a66473); modernc v1.53–v1.57 defaults to `t.String()` (`… +0000 UTC`) and `_time_format=sqlite` (in every V8-era binary via `ensureSQLiteDriverOptions`, Aug 19) writes canonical `2006-01-02 15:04:05.999999999-07:00` (driver source + live probe both verified); and the DEPLOYED binary run end-to-end (`bank-sync demo` against a scratch DB) wrote canonical `2026-09-06 14:20:28+00:00`. No triggers, no schema defaults, no sqlc writes (read layer is pure SELECT), no second process (full /proc cmdline+fd scans), no timers/cron/user units. Yet the values ADVANCED every ~15:04 min from 2026-08-31 12:30 until 2026-09-06 13:51:49 — exactly when SCA paused the last statement-backed syncs — tracking statement-sync successes (the reads' "falling back to initial window" then re-trigger). The fix is correct regardless: tolerant reads stop the error loop, V10 heals history, and if the phantom RFC3339 writer returns post-SCA-approval, tolerant reads keep working (mixed formats are harmless; the corruption ERROR was the only failure). Watch after SCA approval: if new RFC3339 values appear, the writer is statement-sync-coupled and INSIDE the daemon despite the proofs — dump goroutines then. Counter resets + corruption lines stop only after push + `nix flake lock --update-input bank-sync` + deploy (vendorHash likely stable: go.mod untouched)

## Sync sentinels + rev-drift tripwire (module 2026-10-07)

**Daemon-side gauges** (exported on `/metrics` by bank-sync master after the 2026-10-07 sentinel commits): `bank_sync_sca_approval_pending` (1 while any balance waits on a Wise SCA approval), `bank_sync_sync_consecutive_failures{provider}` (streak; success resets), `bank_sync_sync_sustained_failure` (1 once any streak reaches 4 cycles ≈ 1h at the 15m default; streaks re-seed after daemon restarts so the sentinel survives them).

**Gatus checks** (registry `services.integration.bank-sync.checks`): `Bank-Sync SCA Approval` and `Bank-Sync Sync Sustained` probe `/metrics` every 5m and require the anchored value line `pat(*\n<metric> 0\n*)` — HELP/TYPE comments can never satisfy the pattern (phantom-green guard). Gatus default failure-threshold adds ~15m debounce before the Discord push. Alerting on these replaces the "ratio > 0.9 over 1h" PromQL idea — the daemon owns the windowing, gatus only reads the text. `Bank-Sync Legal Entities` (since 2026-12-30) probes `/partials/entities` every 5m and requires one `data-entity-name` line per configured entity: the tripwire of the legal-entities block (the paragraph below).

**`Bank-Sync Sync Sustained` has two failure modes (2026-12-04 06:43 false alarm):** the anchored zero line, and a 200 from `/metrics` inside gatus's default 10s client timeout (gatus 5.38.0 `client/config.go`; the check pins no `client.timeout`). The second mode says nothing about syncs. On 2026-12-04 the check fired after three consecutive probes over the ten minutes before 06:43:26, during the IO/thermal storm (CPU Thermal Alert 05:16, 07:05, 07:13, 07:49; twelve unrelated checks red in 05:00-08:30), while every scheduled cycle succeeded (05:13:46 to 06:16:01 and 06:31:01 to 07:34:22, 1h02m and 1h03m under the storm) and `bank_sync_sync_consecutive_failures{provider="wise"}` read 0. `Sync Health` and `SCA Tokenless Streak` fired in the same minute and the liveness check ten minutes earlier: the scrape, not the gauge (the 05:28 pair fired the same way). The alert text names both causes. **Discriminate:** siblings red in the same minutes plus a streak of 0 once the endpoint answers = scrape. **Why the exporter stalls under load** (cgroup read 2026-12-05 10:20, unit up since 2026-12-02 14:47): `MemoryMax = "512M"` puts `MemoryHigh` at 410 MiB and the cgroup is pinned there (`memory.peak` 410 MiB, `memory.events` `high 8088`, `memory.swap.peak` 632 MiB, 8.2M file refaults, about 34 GB re-read), so the SQLite page cache keeps being recycled through the storm's IO queue. The `/metrics` handler itself is in-memory and bounded (about 2s: one storage probe and one projection probe, 1s deadline each), so the latency is process stalls, not the render. A dispatched fix task needs the journal and the sibling checks for this class, not a Wise investigation. Raising the cap is not changed here: the watermark change belongs to the open [§17 memory-watermark tuning sweep](../todo/stability.md) row, which already names bank-sync (2,981 high events at the gen-1018 battery, 8,088 at this reading).

**Deploy order is load-bearing**: the checks reference gauges only the post-2026-10-07 bank-sync binary exports. The switch that adds these checks MUST also carry the flake.lock bank-sync input bump to that rev (push bank-sync master → update input → one switch). Switching with a stale lock turns both checks red the moment gatus reloads and fires a spurious SCA-pending push.

**Rev-drift tripwire** (`bank-sync-rev-drift.service` + hourly Persistent timer): compares `readlink /proc/<MainPID>/exe` of the running daemon against `${package}/bin/bank-sync` for the current generation; mismatch (failed restart, manual start from an old generation, GC'd store path surfacing as `(deleted)`) exits 1 → `notify-failure@` desktop push. Runs as root (reading another unit's /proc exe needs it; harden{} sets no Proc* keys by design). Ordering-only `after` — never `wants`: a tripwire must not start the service it monitors. **Root is not enough (2026-10-08, 40/40 false-positive class):** harden{}'s default `CapabilityBoundingSet = ""` strips ALL capabilities from root too — the readlink got EACCES, and the NixOS script wrapper's implicit `#!/bin/bash -e` then killed the unit SILENTLY before the diagnostic echoes (mirrors the nix-build-cleanup CAP_DAC_OVERRIDE precedent; same mechanism as the service-health-check d4 bug fixed the same day). Fix: `harden { CapabilityBoundingSet = "CAP_SYS_PTRACE"; }` + `readlink … || true`; first green tick 2026-10-08 19:02:45 — the running binary had matched all along.

## Paperless archival (weekly, AUTOMATED — zero-secret go-live 2026-10-01)

Weekly Sunday 03:00 oneshot (`bank-sync-paperless.service` + Persistent timer) archives statements + transfer receipts into the local Paperless-ngx via `bank-sync paperless --receipts`. NO manual token step exists: the DRF token is minted at archival time by the `bank-sync-paperless-token` oneshot — `drf_create_token admin` is `get_or_create` (same token every run), runs as the paperless user against the PG socket, and writes `/run/bank-sync-paperless/env` (tmpfs only, 0400 bank-sync via root ExecStartPost handover). The URL derives from `lib/ports.nix` (paperless 2892). Enabled 2026-10-01 in configuration.nix; Persistent catches up the missed Sunday run on the first post-deploy boot. Rotation: `drf_create_token -r admin` (reset) once, then any subsequent archival run re-materializes the NEW token into the env file — the old one dies with the next mint. Eval regression: `tests/test-bank-sync-paperless.nix` (mint + archival + coupling assertion: archival on requires `services.paperless.enable`). History: the 2026-09-13 wiring (`50ddba86`) shipped enable-gated on a paste-the-DRF-token-into-sops step that never happened (the sops file held PLACEHOLDERs from creation until its removal). Since 2026-12-19 `paperlessArchive.proofs = true` appends `--mt103`: each Wise transfer's SWIFT MT103 proof of payment is archived as a plain text document (`wise-transfer-<id>-mt103.txt`, receipt key `<provider>/mt103/<transfer id>`) beside its receipt. The flag needs a bank-sync input at or past `a21431cc`; the eval cases `oneshot-archives-no-proofs-by-default` and `oneshot-archives-proofs-when-enabled` pin the unit line.

**Mercury attachments ride the same timer (2026-12-30).** `bank-sync-paperless-mercury.service` runs `bank-sync paperless --provider mercury --receipts` as `bank-sync` with the daemon env file and the minted Paperless token. `paperless --provider` takes ONE provider per run, and Mercury files its documents as attachments on transaction rows, so the provider gets a unit of its own on `bank-sync-paperless.timer`: ordered AFTER `bank-sync-paperless.service` (two archive runs never pile their consumption tasks on Paperless at once), requiring only `bank-sync-paperless-token.service` (a failed Wise run must not skip Mercury), and present only when the Wise archival units are. It needs a bank-sync input at or past commit `8ba35f03` (the Mercury archive, and archived accounts listed as balances); backfill an archived account's history first (`docs/runbooks/backfill.md` of bank-sync). First live run: 2026-12-30.

## Fresh-start cutover (2026-10-16, owner-ratified — pin lift + one-time journal archive)

The 2026-10-14 hard pin (`67dd64526`) is LIFTED. The ceiling existed only because the prod journal could not be read under the `d15e0a48` key basis; the resolution is to stop carrying the old journal at all: every fact in it is Wise-derived (transfers/statements/rates — the owner already ruled the full-history backfill 2021→today), so the cutover ARCHIVES the dataDir once and boots the floated binary on an empty journal. The key-basis mismatch becomes a recorded migration instead of a crash.

**Mechanism** (`bank-sync-fresh-start.service` in `modules/nixos/services/bank-sync.nix`): marker-gated root oneshot, ordered `Before` the daemon AND `bank-sync-storage-dir` (the fresh subvolume is created only after the old one moved), `RequiresMountsFor` the pool (226-class gated). On the first post-deploy boot it renames `/mnt/pool/services/bank-sync` → `/mnt/pool/services/bank-sync-pre-keybump-20261016` (same-FS atomic rename; the switch has already stopped the daemon in its stop phase). Every later boot sees the archive and no-ops. NOTHING is deleted: the archive keeps its ownership, its content, and the pre-move btrbk snapshots; the frozen subvolume intentionally drops OUT of `snapshots.nix` (frozen data needs no new snapshots — the restore path is the archive itself).

**Rehearsal protocol (supersedes the old "dry-run vs DB copy" bump ask):** for ANY bank-sync input bump, build the new binary from the LOCKED rev (`nix build .#nixosConfigurations.evo-x2.config.services.bank-sync.package`) and boot it once on an EMPTY scratch DB — `BANK_SYNC_DEMO_DB=<scratch>/r.db <pkg>/bin/bank-sync demo --addr 127.0.0.1:<random-high-port>` under `timeout`, expect the dashboard+daemon listening lines and ZERO `journal_snapshot_divergence`, then kill + remove the scratch (the 2026-10-16 rehearsal: pass, rc=124 timeout-kill of a healthy server, no leftovers). The copy-rehearsal is obsolete: post-cutover there IS no old-journal compat surface to rehearse against — a fresh start IS the remedy for any future key-basis break.

**Post-cutover checklist (deploy day):** (1) journal shows the `bank-sync-fresh-start: moved …` line exactly once, then no-ops; (2) `/health/ready` 200 + `banksync.home.lan` serves an empty Sync State; (3) the SCA sentinel stays legitimately red until the owner's Wise re-approval (phone-change class, `bank.empty_sca_token`) — expect the sustained-failure push ~1h post-cutover until then; (4) after re-approval: dashboard → full-history backfill 2021-01-01→today, verify `bank_sync_sync_total` climbs and balances/transactions repopulate; (5) after the first backfilled Sunday archival: check Paperless for duplicate statements (coverage re-widened over already-archived periods); (6) the weekly canary (Sunday 00:00+jitter) errors while SCA is blocked — expected, not a new failure class.

**If a future rev breaks the key basis again:** same remedy, new archive suffix — bump the marker date in the oneshot (the unit is the template), rehearse on empty scratch, deploy. Never float against a journal the new binary cannot read; never bypass the preflight.

## Qonto corpus: statements + attachments + fee invoices (2026-11-11)

The pre-Wise Qonto era now lives in Paperless-ngx as a **complete,
convergent corpus** rather than a one-shot upload:

- **Staging**: `<dataDir>/qonto-corpus/` (233 MB, 1028 documents; btrbk-pool
  snapshotted with the DB). Layout: `statements/{technologies,holding}/` (40
  monthly PDFs), `attachments/{technologies,holding}/` (956 per-transaction
  scans + 32 Qonto fee invoices). Seeded from the owner's Drive export
  (`~/Downloads/drive-extract-20261019`); `--source` re-stages a fresh export.
- **Reconciler**: `scripts/archive-qonto-corpus.sh` (= `nix run
  .#archive-qonto-corpus`, or the `bank-sync-qonto-corpus` oneshot: every boot,
  10 min in (its timer's `OnBootSec`), plus weekly Sun 05:00; it is NOT
  wanted by `multi-user.target` on purpose (2026-11-25): a oneshot there is
  inactive after every run, so each deploy's switch transaction restarted it
  and held the activation for its duration, 28 min behind a paperless storm
  that day). It is checksum-driven: each file is looked up by SHA-256
  in Paperless before upload, so re-runs never duplicate; metadata patches are
  diffed (a converged run issues zero writes); ledger inserts are
  `INSERT OR IGNORE`. It heals the archive after a Paperless DB loss — the
  property the old marker-gated unit lacked.
- **Metadata**: correspondent `Qonto`, document types `Bank Statement` /
  `Bank Receipt` / `Invoice`, tags `bank-sync` + `qonto` (unmatched docs also
  get `bank-sync-unmatched`).

### Bidirectional linkage

Every linked document carries a custom field pointing at the bank-sync
transaction, and every matched transaction has a ledger row pointing at the
document:

| Direction                          | Store                                                | Value                                                                                                                                             |
| ---------------------------------- | ---------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| document → transaction             | Paperless custom field `bank_sync_receipt`           | `qonto/receipt/<transaction-uuid>`                                                                                                                |
| document → transaction (clickable) | Paperless custom field `bank_sync_tx_url` (URL type) | `https://banksync.home.lan/transactions?tx=<transaction-id>&provider=qonto` (plus `&balanceID=<balance id>` when the ledger row named an account) |
| document → statement month         | Paperless custom field `bank_sync_statement`         | `qonto/<balance-id>/<YYYY-MM>`                                                                                                                    |
| transaction → document             | bank-sync `paperless_receipt_uploads`                | `(provider=qonto, external_id=<uuid>, kind=receipt, document_id, checksum, filename, tx_date)`                                                    |
| statement month → document         | bank-sync `paperless_uploads`                        | `(provider=qonto, balance_id, window_start/end, document_id, checksum)`                                                                           |

The clickable address's base comes from `BANK_SYNC_DASHBOARD_PUBLIC_URL` in
the `bank-sync-env` template (`modules/nixos/services/sops.nix`, set on
2026-12-22 to `https://banksync.home.lan`, the Caddy vHost): without it
bank-sync skips the stamp. The stamp runs on upload only, so documents
archived before that date carry no address until a repair pass exists.

Attachments/invoices are matched deterministically and locally:
filename date (Europe/Berlin, ±1 day) + absolute amount + counterparty text;
ties resolve least-used so same-day/same-amount documents spread across their
transactions. Fee invoices extract the paid total from the PDF
(`Bezahlter Betrag`, falling back to `Gesamtbetrag`) and match the invoice
month or the following charge month. Unmatched documents are still archived;
they carry `qonto/receipt-local/<hash>` or `qonto/invoice/<hash>` and the
`bank-sync-unmatched` tag, so nothing is silently misfiled.

**Both directions since 2027-01-01 (live since generation 1109, switched at
12:05 that day)**: the Paperless side carries the custom fields above (the
address field is clickable). The dashboard's transaction row reads the
archive live for the documents whose `bank_sync_receipt` names the
transaction (bank-sync ADR-032, upstream since 2026-12-19: the row lists them
as `linked`, and its forms link and unlink a document). That read exists only
while the dashboard's archive is configured, so the unit carries the address
and the minted token since 2027-01-01 (`modules/nixos/services/bank-sync.nix`,
`archiveWired`: `BANK_SYNC_PAPERLESS_URL` and
`-/run/bank-sync-paperless/env`; pinned by
`checks.x86_64-linux.bank-sync-paperless`, two legs). Before that the row
listed the ledger's own documents alone: the deployed build of 2026-12-31 had
the read, the unit had no archive (the link routes answered 404, read
2027-01-01 06:53). Proven live at 15:15: the row of the Qonto transaction
behind document 1007301 lists three documents (the bank's attachment and two
`linked` ones from the archive), and
`GET /partials/transactions/documents/search?provider=<provider>&id=<transaction id>`
answers 200.

Two limits read the same hour. (1) An anchor of the page named the loopback
address of the archive (`http://127.0.0.1:2892/documents/<id>/details`, right
on this host alone); since 15:20 the unit also carries
`BANK_SYNC_PAPERLESS_PUBLIC_URL=https://paperless.<domain>` (bank-sync ADR-032
D9), live from the next deploy. (2) A Wise statement row (`TRANSFER-<id>`)
looks up documents by its row id alone: upstream derives the bare transfer id
only from the lower-case ids of the transfer ledger, so a receipt keyed
`wise/receipt/<transfer id>` — the form bank-sync's own Wise archival writes —
appears on the row of the transfer ledger and on no statement row; while the
statements of the Wise balances wait for an approval in the Wise app, such a
receipt is linked in the archive and invisible in the row. A folder tree of
documents (a Drive export) is reconciled into the archive and linked here with
`nix run .#archive-corpus-tree` ([paperless.md](./paperless.md), "A Drive
export into the archive").

### Verification

```console
nix run .#archive-qonto-corpus -- --dry-run          # plan + link counts, no writes
nix run .#archive-qonto-corpus                        # converge the live archive
journalctl -u bank-sync-qonto-corpus -n 40
systemctl start bank-sync-qonto-corpus                # manual heal

# Corpus completeness (checksums, live)
sudo -u postgres psql -d paperless -Atc \
  "select lower(checksum) from documents_document where checksum is not null" | sort -u > /tmp/pl
# compare against the staged corpus' sha256sum set; 1028/1028 expected

# Ledger rows (bank-sync DB)
sqlite3 -readonly /mnt/pool/services/bank-sync/data.db \
  "select count(*) from paperless_uploads where provider='qonto';"        # 40
sqlite3 -readonly /mnt/pool/services/bank-sync/data.db \
  "select count(*) from paperless_receipt_uploads where provider='qonto';" # one per matched transaction
```

`bank-sync paperless --provider qonto --verify` (statements) and
`--verify --receipts` (receipts) are the upstream drift tripwires: they read
these ledger rows and fail if any recorded checksum is gone from the archive.

### History (why the old unit was replaced)

The 2026-10-20 archival uploaded all 40 statements into the Wave-6 **blank**
Postgres cluster (the hot-db mount landed on an empty subvol). The 2026-10-21
01:51 recovery copied the pre-incident cluster back, wiping those rows; the
`qonto-statements-paperless.done` marker survived and made every later run a
no-op — a silent archive hole. The corpus also contains 12 tech statements
(2024-01→2025-02) that never existed in the earlier staged tree, and ~700
attachment scans that were never archived. The 2026-11-11 reconciliation
re-uploaded the full 1028-document set (the 26 holding statements were
re-ingested by the drive corpus import in the meantime, untagged) and replaced
the marker gate with checksum convergence.

Qonto **Business API** credentials are still not wired:
`bank-sync paperless --provider qonto --receipts` remains optional for future
live attachment syncs, but the historical archive no longer depends on them.

### The import timer and its stamp (2026-12-20)

`bank-sync-qonto-import.service` imports the four staged CSVs into the daemon's
`data.db` (the two fragments, then the two full-history exports; rows that are
already imported are skipped). It runs 15 minutes after every boot and once a
day at 07:00 with up to 30 minutes of random delay
(`bank-sync-qonto-import.timer`: `OnBootSec = "15min"`,
`OnCalendar = "*-*-* 07:00:00"`, `RandomizedDelaySec = "30m"`, no
`Persistent`). It is never a job of a switch. Until 2026-12-20 it was wanted by
`multi-user.target`, so every switch started it beside the restarting daemon,
and the two met in the daemon's startup preflight on the same database
(SQLITE_BUSY, exit 69, 2026-12-19 23:43); an I/O storm held one run for 16
minutes until its timeout killed it while the activation waited (2026-12-20
03:06).

`scripts/lib/bank-sync-qonto-import-gate.sh` stands in front of it:

- `ExecCondition` (`check`): exit 1 when the staged files are byte-identical
  to the last complete import, and systemd skips the unit without opening the
  database; exit 0 when a file changed or was never imported and
  `bank-sync.service` is `active` (its own readiness gate done; polled for up
  to 300 seconds); exit 255 when the daemon never got there, which fails the
  unit.
- `ExecStartPost` (`stamp`): writes `.import.sha256` in the stage directory
  after every file was imported. A run that fails on any file leaves the old
  stamp in place and imports again at the next timer run.

The stage directory `<dataDir>/qonto-import` belongs to `bank-sync` (`0750`):
the stage unit creates it as root, and the first timer run (2026-12-20, 16:54
to 17:07) imported every file and then failed writing the stamp
(`Permission denied`). The ownership repair is live since generation 1077.

```console
systemctl list-timers bank-sync-qonto-import.timer
journalctl -u bank-sync-qonto-import.service --since today | grep -E 'import completed|every staged CSV|gate'
sudo -u bank-sync cat /mnt/pool/services/bank-sync/qonto-import/.import.sha256
```

A complete run ends with `every staged CSV imported; stamp … written`. The
first timer run after the repair (2026-12-21, 07:19:40 to 07:58:49) took 38
minutes: the two full-history files were skipped row by row (`imported=0`,
963 and 117 rows, `errors=0`), their completion lines 17 minutes apart.
Nothing waits on the unit, so the length costs nothing. A skipped run prints
no `import completed` line at all.

## Mercury provider (wired 2026-11-22, token pasted 2026-11-29, daemon enabled 2026-12-11)

Upstream has shipped a full Mercury adapter since 2026-10-29 (REST client
`mercury-go/`, `internal/bank/mercury/`, config section `mercury.api_key`,
doctor check, error templates, dashboard provider option, e2e tests) — it is
an API-key provider like Wise: NO interactive auth command, a read-only
Bearer token from https://app.mercury.com/settings/tokens
(`secret-token:…`; Mercury auto-deletes tokens unused for 45 days, so the
weekly canary keeps it alive).

SystemNix wiring (deployed-tree state):

- `platforms/nixos/secrets/bank-sync.yaml` carries `mercury_api_key`
  (a read-only token since 2026-11-29; an empty env var is "not configured"
  to bank-sync, so nothing errors while it waits).
- sops template `bank-sync-env` renders it as `BANK_SYNC_MERCURY_API_KEY`
  and the module passes the same file via `services.bank-sync.mercuryApiKeyFile`
  (upstream option → unit EnvironmentFile).
- `services.bank-sync.provider = "all"` (in tree 2026-12-11). The upstream
  module defaults this to `"wise"` and renders `run --provider wise`, so a
  pasted Mercury token changed nothing: the daemon synced Wise only, Mercury
  never entered the database, and `/banks` listed Wise alone while the weekly
  `canary --provider all` health-checked a provider the syncer never touched.
  With `"all"` the daemon resolves one adapter per CONFIGURED provider
  (`resolveAllProviders` skips the rest with a "not configured" warning) —
  Wise and Mercury here, Revolut/Qonto/DeutscheBank stay skipped until their
  credentials land.
- Once `provider = "all"` is deployed the dashboard gains a Mercury provider,
  `doctor` runs the mercury check, and the provider-agnostic sentinels
  (`bank_sync_sync_consecutive_failures{provider=mercury}`,
  `bank_sync_sync_sustained_failure`) cover it. The Gatus sync-freshness body
  pattern still pins `provider="wise"`; Mercury's streak has its own series.

Owner go-live (the only manual step): create the read-only token in Mercury,
then paste it WITHOUT a command line (fish_history rule):

```console
SOPS_AGE_KEY=$(sudo cat /etc/ssh/ssh_host_ed25519_key | ssh-to-age -private-key) sops platforms/nixos/secrets/bank-sync.yaml
# set  mercury_api_key: secret-token:…   (sops opens your editor)
nix run .#deploy        # re-renders the template + restarts bank-sync
```

Verify: `bank-sync doctor` (mercury check passes), the dashboard Sync State
gains Mercury balances, `bank_sync_sync_total` climbs on the first cycle.

Which legal entity owns a provider's accounts is a books fact, never a
deployment fact: it belongs in `~/books/journal.yaml` (`entities` plus
`source_mappings.bank_sync.balances`, bank-sync balance id to entity), a file
nothing in this tree parses. bank-sync is owner-blind for Mercury: the adapter
names its one profile "Mercury", and the bank's `legalBusinessName`, which
arrives on every account row, is not stored. So this tree names providers and
secret keys and never the entity behind them; a name read from the dashboard,
an export or the mesh log is "a business profile" in every file here
(owner, 2026-12-14).

**Prod showed one "Unassigned" row and no entity for seven weeks: two gaps,
both closed 2026-12-30.** `/banks` (ADR-028) rolled every account (28, 4
closed) into `Unassigned` because (1) the daemon loaded NO config file: the
`entities:` block is config-file only by design (`pkg/config`: a list of
structs has no environment seam, unlike `BANK_SYNC_MESH_NATS_URL`), and the
upstream NixOS module configured the daemon through environment files alone
and declared no option for a file; and (2) `bank-sync run`, the command the
module starts, built its own server option list without
`server.WithEntities`, so a correct file on `--config` changed nothing while
`config validate` passed it. The second gap was found by rehearsing the fix
on a copy of the production database: the file alone left one Unassigned
row, the fixed command listed the two entities beside it. Both are fixed
upstream (`37b5feca`): `services.bank-sync.legalEntities` renders the list
into a store file and the unit starts with `--config <file>`, and `run`
wires the registry (`TestEveryDashboardServerWiresEntities` pins every
`server.New` call site). This tree declares the two entities of the books
through that option (`modules/nixos/services/bank-sync.nix`, ids
`artmann-holding-gmbh` and `artmann-technologies-gmbh`); a provider's
profile name is not one of them (ruling above), so that profile's accounts
stay under `Unassigned`, and so do the accounts of every other owner the
books do not map (read on the host on 2026-12-31: six accounts of a profile
named after its provider, six of a personal profile, seven of two business
profiles, and one Qonto account of the holding entity, which the books
mapped later that day — `legalEntities` lists its balance too, so from the
deploy that carries that edit it sits under the holding). That row is
expected to remain (3 + 5 owned, 20 unowned on the host on 2026-12-31 and
in the rehearsal of 2026-12-30; 4 + 5 owned, 19 unowned from the deploy
that carries the edit of 2026-12-31). Three guards hold it:

- `checks.x86_64-linux.bank-sync-legal-entities`: the host's unit starts
  with the file, every entity owns accounts and carries no registration
  number, the registry carries the tripwire, and the daemon's own validator
  accepts the rendered file after `test -s` (it prints `configuration is
  valid` for a path that does not exist) while refusing a double-mapped
  control.
- The upstream module's eval check (real validator, four eval-throw legs)
  and its VM test (`entities` node, red on the unfixed command).
- The Gatus check "Bank-Sync Legal Entities": `/partials/entities` must
  list both entities. The fragment is the observable that needs no account;
  the page's own card shows only once a profile exists.

Proof on the host: `nix eval --raw
.#nixosConfigurations.evo-x2.config.services.bank-sync.configFile`, then
`bank-sync config validate --config <that path>`, and
`curl -s http://127.0.0.1:8097/partials/entities | grep -o 'data-entity-name="[^"]*"'`
(two names; they sit on one line, so `grep -c` prints 1). Status: live since
generation 1105 (switched 2026-12-31 10:50, built from `0474a4b52`); the
fragment lists both entities on the host since 11:13.

**The switch that carried it cost 22 minutes of bank-sync downtime, and the
entities file played no part (2026-12-31):** that deploy was forced into an
IO storm (PSI some avg10 65 to 70 %, disk busy 101 %); the unit stopped at
10:46:54 and failed its readiness gate seven times (`/health/ready did not
answer 200 within 90s`) until 11:09:14. **Measured from the journal
(2026-12-31):** each of the seven starts then ran to its whole start budget
and was killed at 180 s (`Main process exited, code=killed, status=9/KILL`,
three minutes after `encryption enabled`), so in that weather the step
between `encryption enabled` and `CQRS infrastructure initialized` (the
store's open) took more than three minutes, against 25 s on the calm start
that succeeded. A longer readiness gate alone would have saved none of the
seven under the 3-minute budget; the budget, the store's place on the pool
or the restart policy in that weather are the levers, and none is decided.
The switch of 06:58 to 07:20 into the same weather failed
nine times on the previous binary, which carried no file. The tripwire
recorded the outage as five `connection refused` probes (10:48 to 11:08):
read a red `Bank-Sync Legal Entities` beside a unit that is restarting as
the outage, never as a lost entity.

**The unit's `BANK_SYNC_SYNC_INTERVAL=5m` reaches no config key
(2026-12-30).** The key is `sync.sync_interval`, whose environment name is
`BANK_SYNC_SYNC_SYNC_INTERVAL`; the upstream module's `syncInterval`
renders the shorter name, which lands on nothing, and its module eval test
pins that name. The journal says what runs: `starting continuous sync
interval=15m0s`, the application default (the rendered env file carries
four keys, none for the interval). The sentinel arithmetic above (4 cycles
≈ 1h) is right; the module's "5m" and its "prod de facto runs 5m" comment
are not. Which interval is wanted is an owner decision (the module's own
comment defers it to its ROADMAP Q16): 5m means three times the API calls
and SCA exposure.

## Wise statement archive (one-off import 2027-01-01: camt.053 and QIF into 11 balances)

Wise's statement download is one ZIP per profile; each holds, per account
and currency, files in several encodings whose periods differ (camt.053 XML,
MT940, QIF, CSV, PDF). The daemon's live sync reads the API's
`statement.json`, which an approval-blocked profile cannot serve (the SCA
bullets under Gotchas), and until 2027-01-01 the importer read the CSV
export alone. bank-sync `9b9dd6e8` (the rev the SystemNix lock carries since
01-01 03:36; live since generation 1109, switched 2027-01-01 12:05 with
bank-sync `eb59f8dd`) reads QIF and camt.053 under one id law, stores a leg of a
multi-balance transaction as `<id>@<balance id>` instead of dropping it,
guards the coverage watermark against `statement_coverage` itself (a
completing statement now lands on an approval-blocked profile), and refuses
a Wise balance on `import camt053` (`camt.wise_statement`). MT940 and PDF
are refused by name: every MT940 set of the download has a camt twin, and
the PDF is a print of it. The upstream runbook is
`docs/runbooks/wise-statements.md` in the bank-sync checkout.

### What ran on 2027-01-01, as the `bank-sync` user against the live store

| Step  | What                                                                                                     | Result                                                                                                                                                           |
| ----- | -------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 06:06 | online backup: `sqlite3 data.db ".backup data.db.pre-wise-statement-import.20270101-060616.bak"` (232 s) | integrity ok, 1,853 rows, schema 17; 813 MB beside the store                                                                                                     |
| 06:12 | dry run of the plan: 14 files, `import wise-statement --dry-run`                                         | 14 × rc 0, would import 5,125 facts, nothing written                                                                                                             |
| 06:16 | the import of the same 14 files without `--dry-run`, finished 06:19                                      | 14 × rc 0; 5,125 new facts (372 legs); Wise rows 153 → 5,278                                                                                                     |
| 06:20 | the 135 files of the download copied to the pool                                                         | `/mnt/pool/services/bank-sync/wise-statements/20261231T200035Z-1-001/` (16 directories, `bank-sync`, mode 700)                                                   |
| 06:21 | the daemon's next cycles (seven by 07:08)                                                                | 0 errors; the row count of every imported balance unchanged (the first cycle re-served the transfer ledger of three balances, 17, 4 and 9 facts already present) |

The balances (ids only: no profile name, account number or payee belongs in
this tree):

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

The three QIF-extended balances deduplicated exactly: the QIF history
reported its camt twin's entry count as already present (1562, 321, 208),
because one Wise fact carries one id in every encoding. 35 fallback rows of
the old sync are superseded from the statement end (the read rule hides
them); 2 stay visible because they are dated after the statements' end. Not
imported: the two QIF-only accounts of one profile (108 records, no balance
in the store) and the two profiles whose downloads are not in this ZIP set
(the decision rows in `docs/todo/services.md`).

### The recipe for the next archive

The one-off lives in no unit. Every line runs as the service user from a
scratch directory outside both repositories, and the order is the point:

1. **Map, never name.** One directory per ZIP; per file
   `<currency>_<from>_<to>.<ext>` the balance id of that profile and
   currency, read from `sync_states` (`balance_id` of the rows with
   `provider = 'wise'`; the query is under the recipe). The importer takes
   the balance id per call and never mints one.
2. **Build the CLI of the rev the daemon runs**, or newer on the same
   schema: the import reads the daemon's encrypted snapshots. Prove which
   rev a built binary is through `git log` in the checkout, not through the
   file name.
3. **Back up first**: the `.backup` line above, then read
   `PRAGMA integrity_check` and the row count of the copy back.
4. **Dry-run every file.** It proves the decoders and the map and writes
   nothing; it does not prove the write (next point).
5. **The key**: the import needs `BANK_SYNC_SECURITY_ENCRYPTION_KEY` from
   `/run/secrets/rendered/bank-sync-env`. Load it by name in the shell of
   the run (`set -a; . /run/secrets/rendered/bank-sync-env; set +a`) and
   print nothing of it. Without it every file fails with `decode snapshot:
   unexpected EOF` or `cbor: … extraneous data` while the dry run passes,
   because the dry run reads no snapshot.
6. **Import between two sync cycles**: the cadence read 7 to 16 minutes on
   2027-01-01 and `journalctl -u bank-sync` names the last `running
   scheduled sync`. A colliding cycle waits on the store's busy timeout, and
   the rehearsal saw `SQLITE_BUSY` failures in read-model handlers of a
   concurrent one-off sync: avoid the collision, do not rely on it.
7. **Read the result back** with the queries below, per balance, and
   compare with the dry run's numbers before the next cycle runs. Then ask
   the server itself: `GET /api/v1/transactions?provider=wise&balanceID=<id>&limit=1`
   on the loopback port answers `total`, and the expected figure is the
   stored rows minus the fallback rows the read rule hides (a `transfer-in-`
   row dated at or before the balance's statement coverage):

   ```bash
   bash -c 'exec 3<>/dev/tcp/127.0.0.1/8097; printf "GET /api/v1/transactions?provider=wise&balanceID=<id>&limit=1 HTTP/1.0\r\nHost: 127.0.0.1\r\n\r\n" >&3; cat <&3'
   ```

   On 2027-01-01 the eleven balances answered 175, 68, 54, 3, 195, 22, 12,
   2566, 951, 1063 and 18.

```sql
SELECT balance_id, amount_currency, count(*) FROM transactions
 WHERE provider = 'wise' GROUP BY 1, 2 ORDER BY cast(balance_id AS INTEGER);
SELECT balance_id, statement_coverage, last_sync_at FROM sync_states
 WHERE provider = 'wise' AND statement_coverage != '' ORDER BY cast(balance_id AS INTEGER);
```

### Where the copies are

- The store and the statements archive: `/mnt/pool/services/bank-sync`, a
  subvolume of the pool's snapshot set (`platforms/nixos/system/snapshots.nix`).
  No offsite set carries it: the Borg job's path list
  (`services.offsite-borg.paths`) names immich, paperless and grimmory, and
  no job copies it under `/mnt/pool/backups`. The store is a projection of
  Wise, the Qonto corpus and the archive; whether it joins the offsite set
  is an open owner question (`docs/todo/services.md`).
- The owner's download itself stays under `/home/lars/Downloads` (which the
  offsite job backs up).
- The pre-import backup `data.db.pre-wise-statement-import.20270101-060616.bak`
  (813 MB) sits beside the store until the owner trashes it.

### What the import did downstream (read 2027-01-01 18:10 to 19:50; nothing repaired yet)

The seam of ADR-0009 publishes the WHOLE balance after every sync cycle (one
`transactions.v1` envelope per balance, up to `exportDefaultLimit` 10,000
rows, bank-sync `cmd/bank-sync/mesh.go`), and nothing on that path was sized
for a balance of 2,584 rows. Three findings, each measured:

- **The size ceiling.** The publisher and the journal each declare a stream
  whose largest message is 16 MiB (`meshMaxMsgSize` in bank-sync,
  `defaultMaxMsgSize` in the journal's `internal/mesh`), but the NATS server
  of `journal-mesh.nix` sets no `max_payload` and keeps its 1 MiB default.
  Since the import every Wise cycle ends `mesh seam published … published=19
  failed=1` with `WARN mesh publish failed balance_id=50739256 … nats:
  maximum payload exceeded` (45 of 45 cycles from 06:16 to 18:40). The
  largest balance (2,584 rows, about 1.5 MB) is the books' main EUR account,
  so none of its facts reach the journal; 57978904 (1,063 rows, 643,214
  bytes) still fits. The failure is a WARN in a log: no metric, no check,
  no sync error (`0 sync failures` beside it all day).
- **The disk.** `generated_at` differs per cycle, so the message id (a hash
  of the envelope) is new every time and the two-minute duplicate window
  dedupes nothing: every cycle stores every envelope again, under `MaxAge`
  90 days with no `MaxBytes`, in `/var/lib/nats` on the root filesystem.
  Before the import 2 to 4 files and 17 to 33 MB a day; on 2027-01-01,
  110.9 MB in 18 files by 18:40, with 4.9 GB free on the root at 19:23.
  With the largest balance publishing it would be about 290 MB a day, 26 GB
  at steady state. **Do not raise `max_payload` before the republish is
  bounded** (the decision rows are in `docs/todo/services.md`). bank-sync
  `1af9a337` (in its master since 2027-01-01 20:58, not yet in this
  lock) ends the republish: a balance goes out only when its rows or
  coverage changed, or on a new UTC day, and the failure line names
  the envelope's bytes and the server's `max_payload`; live here from
  the first deploy that floats it. `20106449` (the same master, 21:40)
  bounds the stream to 1 GiB and puts that ceiling on the live stream
  at the same first start: nats-server's create is create-only, so a
  stream that exists gets a limit only through an update, which the
  sync host now sends when the ceiling differs (a refusal is a
  warning; the oldest message goes when the ceiling is reached).
- **Two paths, two laws.** The books had received the same statement history
  on 2026-12-30 through bank-sync's OTHER statement command: `export
  wise-statement` turns a file into facts directly and qualifies every id by
  its balance (`<id>@<balance id>`, bank-sync `9d07c1d8` of 12-29, because
  one multi-currency Wise transaction is one row on each balance's
  statement). `import wise-statement` keeps the raw ids in the store (a leg
  is stored as `<id>@<balance id>`), and the mesh publishes store rows as
  they are. Of the rows the books hold under both laws (same base id, same
  balance: 1,245) no fact is identical to its twin: `description` differs
  in 1,163, `reference` in 1,175, `merchant` in 214, `amount` and `fees`
  in 207, `type` in 12, `date` in 4. The 156 legs whose id both paths share
  were refused by the journal as `ingest.transaction_mutated`.

What reached the books on 2027-01-01: `journal-mesh` was down from 02:41 to
15:50 (another session's config mismatch, ended by generation 1110's
restart), and its replay of 15:51 to 16:14 ingested the import's envelopes
for six of the seven mapped Wise balances (the seventh is the one that
fails): 2,104 facts (1,943 Wise
rows with a raw id, 127 legs, 34 Qonto and Mercury rows). The reconcile that
followed recorded 414 fee entries (`fee-FEE-CARD-*` 305, `fee-FEE-BALANCE-*`
74, `fee-FEE-TRANSFER-*` 35) and raised 1,690 exceptions. **303 of the 414
book the same lines (account, amount, currency; 302 also the same period)
as the one entry of 12-30 or 12-31 that carries their id plus the balance
suffix**: double bookings in the live books. Of the rest, 102 raw entries
have no older twin (`FEE-CARD`, `FEE-TRANSFER`: fees of the deeper history),
two have two older twins and were not judged, and seven are leg entries.
The largest balance is spared only by the size ceiling. The
books are the owner's: nothing there was reversed, waived or repaired.

Rules, each paid for once:

1. Before anything enters the store that the books map, read what the books
   already hold: `meta_stream_log` of `~/books/journal.db` (read-only) by
   day and id shape. The import of 06:16 was verified against the store and
   the dashboard, never against the books.
2. Two delivery paths of one seam must agree on the id and the content of a
   row. The journal keys a fact by its id and refuses a mutation, so a
   second path under another law duplicates or conflicts; it never merges.
3. A WARN that nothing reads is an outage waiting. After an import, read
   `journalctl -u bank-sync | grep -E 'mesh seam published|mesh publish
   failed'` and compare `published=` with `failed=`.
4. The payloads of the journal's events are deflate-compressed CBOR inside
   base64 (`value.payload`): `base64 -d | strings` prints nothing. Decode
   with a small CBOR reader (tag `deflate`, inflate, CBOR) before comparing
   facts; entry ids are `Entry:<fact id>` with a `fee-` or `bank-` prefix,
   so a double booking shows as two entry streams whose ids differ by one
   `@<balance id>` suffix.
