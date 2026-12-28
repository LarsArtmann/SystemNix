# Kith CRM (crm-server)

LarsArtmann's own event-sourced personal CRM (Go + go-cqrs-lite) at
`github:LarsArtmann/crm` — the Twenty replacement. The journal
(`~/.local/share/crm/ledger.db`) is the source of truth; projections are
disposable. Upstream repo: `/home/lars/projects/crm` (runbooks in
`docs/ops/` there: CV-SYNC.md, PASSKEY-RECOVERY.md, RESTORE-DRILL.md).

**Contacts ownership (2026-11-13):** Stalwart owns people (registry:
`docs/agents/data-ownership.md` §Contact surfaces). This service owns
relations, deals and tasks, and serves a read-only people projection plus
`/api/contacts` to webphone and InboxClean. It never writes back to Stalwart.

**Delegated (2026-11-08, SUPERB phase-2 F1):** the product deployment
contract (options + the crm-server unit — loopback bind, the sqlite pair,
auth/OIDC flags, the DNS gate, portable hardening) lives upstream at
`crm/nix/nixos-module.nix`, imported via `inputs.crm.nixosModules.default`
(floats on `?ref=refs/heads/master` since 2026-11-13; last verified rev
`f6ccd43`). `modules/nixos/services/crm.nix` layers only site
specifics: the vendorHash shim ledger (no override live since 2026-12-05;
re-add only on first-hand FOD evidence), primary-user identity, the sops
API-token template, the Pocket ID client-secret bridge, pool backups,
alarms, and the catalog + integration fan-out.

## Surfaces

| Surface     | Value                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| ----------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Unit        | `crm-server.service` (system, `User=lars`)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| Port        | `ports.crm` = 8091 (loopback only: `127.0.0.1:8091`)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| vHost       | `crm.home.lan` — **plain layer** (own auth), claimed only once Twenty is frozen (see Cutover)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| Auth        | **Pocket ID OIDC ONLY** (2026-10-17, `-passkeys=false`): the login page serves the provider button alone (`-auth`, `-secure true`, client `crm`, callback `/auth/oauth/pocket-id/callback`, PKCE); passkey ceremonies 401, the passkey settings page is off, registered credentials stay dormant in identity.db. Secret via `crm-oidc-env` bridge → `CRM_OIDC_CLIENT_SECRET` (never argv). `/healthz` + bearer API stay outside the session gate. **NO DEGRADE PATH**: an unreachable issuer or missing secret fails the BOOT (no fallback sign-in exists). **DNS-wait gate** (2026-10-12): the unit's `ExecStartPre` waits (bounded 120s, fail-open) for `auth.home.lan` to resolve before starting — discovery is one-shot at startup; post-deploy-check §20 verdicts the `oidc sign-in` readiness line |
| Machine API | `-api-token` bearer → `/api` + `/rest` (Twenty-compatible surface for the CV pipeline sync). Query contract (live-verified 2026-11-21): list endpoints accept ONLY `filters[0][field]`, `filters[0][value]`, `filters[0][operand]`, `limit` (≤60) — every other param (`page`, `offset`, `orderBy`, `direction`, …) is a typed 400 naming the param and the supported set (`twentyRequestFilter`, strict since 2026-11-03). A client that "silently" sees empty/wrong data here is swallowing 400 error envelopes — log the raw body                                                                                                                                                                                                                                                                      |
| Secret      | `crm_api_token` in `platforms/nixos/secrets/crm.yaml` (age-public-key-encrypted; same value as the pre-module `~/.local/share/crm/api-token`) → sops template `crm-server-env` → `EnvironmentFile`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| Gatus       | "Kith CRM" on `/healthz` (loopback, 5m) — live from day one                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| Backup      | `crm-backup.timer` 03:40 nightly — WAL-safe sqlite snapshots (backup API) of BOTH durable dbs → `/mnt/pool/backups/crm/{ledger,identity}-YYYY-MM-DD.db` (ledger 0644, identity 0600 — passkey/session bearer material), 30-day retention. LIVE since 2026-10-08 03:47 (first artifact). Timer note: a freshly-written stamp (first load of the unit) suppresses Persistent catch-up — first run waits for the next calendar slot. `api-token` deliberately NOT backed up (sops-owned, repo-recoverable)                                                                                                                                                                                                                                                                                                   |
| State       | `~/.local/share/crm/` (journal + identity.db — adopted in place, 2026-09-18 standing decision: NO /var/lib migration)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |

## Cutover (2026-10-02 micro-plan, T19–T44)

**T42 EXECUTED 2026-10-08** (owner-authorized after backup-green: first pool
artifact 03:47 integrity-ok + restore drill green with the production binary).
`twenty.enable = false` landed in `platforms/nixos/system/configuration.nix`;
that deploy flips `services.integration.crm-server.vHost.layer` from `"none"`
to `"plain"` atomically — the registry keys vHosts by subdomain, so the two
can never both claim it. The homepage tile, the "Kith CRM" Gatus check
(HTTPS, `/login`), and the post-deploy-check gate switch over with it.
Twenty's containers stop; its Docker data stayed intact until the retirement
decision — the Twenty module + its runbooks were deleted 2026-10-08 with the
Docker removal (data reclaim tracked in `docs/todo/services.md`). Known
post-flip gap (re-based 2026-10-17): `crm.larsartmann.cloud`
also proxies here, but the Pocket ID client's callback allowlist carries
`crm.home.lan` only — a cloud-originated sign-in bounces at the IdP. The
2026-10-08 multi-RP-ID WebAuthn draft (per-domain passkeys) is OBSOLETE:
passkeys are off; a cloud sign-in would need a second registered callback,
not WebAuthn work. The cloud vHost stays as-is meanwhile.

Sign-in: visit `https://crm.home.lan` → the login page offers the Pocket ID
button alone; the existing user is linked by provider+subject (first
Pocket ID login 2026-10-10 linked it by email). Escape hatch if Pocket ID
is unreachable long-term: `services.crm-server.auth.enable = false` +
deploy lifts the session gate entirely (the bearer API path is documented
in the crm repo `docs/ops/PASSKEY-RECOVERY.md`; re-enabling passkeys
upstream restores the dormant credentials).

## Native OIDC (Pocket ID, 2026-10-10; ONLY method since 2026-10-17)

Pocket ID is the ONLY sign-in method (Layer 1 in
`docs/agents/sso-dns.md`): the login page renders the provider button
alone (`-passkeys=false` leaves the WebAuthn provider unconfigured
upstream), success mints the CRM session, and the user was linked at the
first Pocket ID login (usermgmt matchOrCreateUser: provider+subject
first, email fallback). Requirement REMAINS: the Pocket ID account email
must equal the registration email — a different email hits the
`MaxUsers=1` registration-closed rejection (linking works regardless of
Pocket ID's per-user `email_verified`, which defaults FALSE fleet-wide).
LAN coverage is the REASON for native OIDC here: the oauth2-proxy Layer 2
gate bypasses LAN clients, and `crm.home.lan` IS a LAN hostname. Wiring:
registry `oidc` entry (clientId `crm`) → `pocket-id-provision` mints the
client + secret → `crm-oidc-env` oneshot bridges the secret into
`/var/lib/crm-oidc/client-secret.env` → crm-server `EnvironmentFile`
reads it as `CRM_OIDC_CLIENT_SECRET`. Deploy-restart coupling lives in
`scripts/deploy.sh` (is-active-gated restart block, deploy-restart-audit
gate). **Fail semantics (changed 2026-10-17)**: with no passkey fallback,
an unreachable issuer at start OR a missing bridge secret is BOOT-FATAL
(the `-oidc-*` family turns partial / discovery errors) — the unit
restart-loops into start-limit-hit, Gatus catches the 502, and §20 of
post-deploy-check flags the missing `oidc sign-in enabled` line. Fix
Pocket ID, then restart crm-server.

## Stalwart people projection (T13, flip-ready DISABLED 2026-11-13)

`services.crm-server.carddavProjection` (options in
`modules/nixos/services/crm.nix`; its sops values, units and timers are the
config of a sibling module in that module's `imports` list, because the
units are generated) runs the crm repo's read-only
`-carddav-projection` one-shot (Stalwart book → journal events, actor
`carddav-projection`, deletions = notes). ONE unit and ONE timer per
account of `accounts` (default: `default` and `work`):
`crm-carddav-projection-<account>.service` and `.timer`. The crm binary
derives the book from the account (pim-sync convention: `Contacts` for the
default account, `Contacts (<name>)` for the rest) and keeps its state
file beside the journal, so the unit passes `-carddav-in-account <account>`
and neither a book nor a state flag.

Both DAV values are secrets the owner keeps in sops: the password
(`secrets/crm.yaml`, key `crm_stalwart_dav_password`) and the login
(`secrets/pim-sync.yaml`, key `pim_sync_stalwart_dav_user`, the pim-sync
DAV account; this module declares it too, so the projection stands on its
own when pim-sync is off). They reach the unit through the
`crm-carddav-dav-env` template as `CRM_CARDDAV_PASSWORD` and
`CRM_CARDDAV_USER`; the config-check `ExecStartPre` refuses a PLACEHOLDER
loudly.

verified 2026-12-28: the evo-x2 toplevel evaluates with the module
disabled, and a throwaway `extendModules` eval with it enabled yields the
two units and timers, the account on each `ExecStart`,
`EnvironmentFile=/run/secrets/rendered/crm-carddav-dav-env`,
`OnFailure=notify-failure@%n.service`, `After=pim-sync.service` and no
failed assertion. Not deployed: the module stays disabled until the flip.
The unit needs the crm build of 2026-12-28 or later (the state file beside
the journal, the field owner rule); the `crm` input floats, so a later
deploy carries both. It is deliberately NOT chained to
the pim-sync timer: pim-sync runs every 5 min when live, so the projection
relies on being IDEMPOTENT (journal converge) instead of scheduling; the
`After=pim-sync.service` ordering covers the common queue case.

Flip ladder (plan graph T5 → T9 → T13 — books must exist first):

1. 🧑 Owner: paste the `bot:pim-sync` DAV password into
   `platforms/nixos/secrets/crm.yaml` key `crm_stalwart_dav_password`
   (sops editor, never a command line). The scaffold holds a PLACEHOLDER;
   the unit's config-check ExecStartPre refuses it loudly.
2. **agent**: flip `carddavProjection.enable = true` (nothing else is
   required: `url` defaults to `https://mail.artmann.tech`, `accounts` to
   the default and the work account) → deploy → verify the first
   one-shot's journal line for each account (`Stalwart projection ...
   errors=0`) and a manual `-carddav-dry-run` pass. Before the flip the
   crm runbook's gate applies: a rehearsal on a copy of the journal and the
   owner's GO for the production write (the crm repo's
   `docs/ops/CARDDAV-PROJECTION.md`).
3. **agent**: freshness metric + Gatus check land HERE, not before —
   `crm_projection_last_success_unix` is written best-effort by the
   wrapper shell; the collector group wiring follows the btrfs-health
   textfile precedent, and the Gatus anchored-pat freshness check rides
   the same flip (a freshness alarm before the first real run would red
   permanently — the pim-sync metrics doctrine, mirrored).

## Traps

- **`crm-server` "read 150G, wrote 137G" with the root disk at 100% busy is a memory-budget thrash, not a disk fault (2026-11-29).** The journal's page cache and the post-boot heap are charged to the unit (`harden` → `MemoryMax`, `MemoryHigh` = 80% of it). Under the old 1 GiB cap the 1.54 GB `ledger.db` (1.44 GiB) could never stay cached: the 14:18→14:53 run took 13 min 5 s to compose the engine, then pinned the QLC root disk (`nvme0n1`) with ~4 KB re-reads while the kernel pushed the Go heap to zram and faulted it back. Its `Consumed` line: 150.4G read, 137.5G written, 36.5M reads + 36.1M writes; the writes are exactly one 4 KB page each (147.7 GB, swap pages and nothing else) and the reads average 4,428 bytes (at least 12.1 GB from the disk, up to 149 GB from zram) — system-wide `pswpin` was 36.87M in that boot and the whole root disk saw 14.6 GB of real writes. The by-phone storm in the same journal (`typed reader scan contact-views: context canceled` at exactly 3 s, 41 per minute from 14:44) is the same fault seen from the API: the phone-index rebuild runs under the first caller's context behind the index mutex, so once a rebuild outruns the webphone's 3 s timeout every poll cancels it and the next one restarts it. None completed until the unit was stopped at 14:53. It recurs on cold boots (freeze #52/#53 "62.96 GB in 17 min", the 2026-11-19 recovery boot "207.4 GB in 50 min"): a fresh boot charges the journal's pages to the unit again, while the 14:12 restart after the 13:28 deploy did not storm (consistent with the pages of a stopped unit staying cached under the parent slice; inferred, not measured). A/B on cold reflink copies of the ledger with the deployed binary in a sandbox user unit: 6G cap → engine composed in 34-74 s, zero `memory.high` events, zero swap pages, peak 2.8-3.2G, by-phone 150/150 at 200 (p50 9 ms, max 220 ms). After the listener opens the server burns 3+ CPU-minutes and grows its heap past 1.5 GiB before its first request (1.9 GiB observed under the 2 Hz by-phone poll); `GOMEMLIMIT=768MiB` is a soft ceiling, that phase runs the GC against a larger live heap. Fix in tree since 2026-11-29, live with the next deploy: `MemoryMax = "10G"` (throttle line 8G) plus `crm-alarm-memory-budget` every 10 min (ledger against budget, `memory.high` events, swap pages, storage MB/s per window). **Do not start `crm-server` before that deploy**: the live unit still carries the 1 GiB cap and storms again on its first cold scan. Interim without a deploy (owner, root; not run in the 2026-11-29 session): `sudo systemctl set-property --runtime crm-server.service MemoryMax=10G MemoryHigh=8G`, then `systemctl start crm-server`, and expect one cold read of the ledger (about 1.4 GB, 34-74 s). After any start read `/sys/fs/cgroup/system.slice/crm-server.service/memory.events` (`high 0`) and `memory.stat` (`pswpin 0`), then wait for the `crm-alarm-memory-budget` PASS line. **A hand stop does not survive a switch, and a same-boot restart storms too (2026-11-30).** The 2026-11-29 23:51 deploy (gen 1036, built from a tree without the fix) started the stopped unit in its activation at 00:00:11, and deploy.sh's restart block started it again at 00:09:00. The first run moved 93G read + 87.9G written in 8 min 51 s (its `Consumed` line); the second had moved 344G read + 349G written, all 4 KB swap pages, with 948,097 `memory.high` events by 07:42 (the unit cgroup's counters; fresh since that start by inference, not measured: the 00:09:03 `Consumed` line read 93G for the 00:00 run, below the 150.4G of the 14:20 run in the same boot). It answered `by-phone` with 500 78 times between 00:24 and 00:35, 4 times at 01:36 and 9 times from 02:22 to 02:24 (none after), then in 0.4 to 1 ms at 98 to 122 MB (07:42 to 07:57). `/healthz` stays inside the Gatus conditions through such a storm: the Kith CRM check triggered once, at 15:04:27 on 2026-11-29 (three strikes after the 14:53 stop), and resolved at 00:19:37, so the check reports the stop, never the storm. Root-cause record: `docs/status/2026-11-29_17-00_root-disk-pinned-by-crm-memory-budget-thrash-diagnosed-fix-in-tree-status.md`.
- **Pocket ID login bounces back to the login page = token_exchange/invalid_client, i.e. the bridge file's secret is not in Pocket ID's DB.** Diagnose: `journalctl -u crm-server | grep oauth_login_failed` (CRM side) + `journalctl -u pocket-id | grep invalid_client` (IdP side — client auth fails BEFORE grant/PKCE checks, so an `invalid_client` there is always the shared secret, never redirect/PKCE wiring). 2026-10-14 root cause: the crm client row was created THREE times on Oct 10 (Pocket ID crashed exit-1 twice under SQLite contention; each crash-recovery lost the just-created row while the provisioner's secret FILE survived outside the DB) — every re-create minted a fresh auto-secret and the skip-if-exists guard kept the orphaned file forever. Heal is declarative: `pocket-id-config.provision.regenerateSecretsFor = [ "crm" ]` → deploy → verify → REMOVE the entry (its guard fails later provision runs past the 24h window). Never hand-edit either side.
- **Provisioner create-echo used to leak `createdSecret` into the pocket-id journal** (fixed 2026-10-14: echo is now `jq del(.createdSecret)`-redacted, and force-regeneration PRUNES pre-rotation secrets so leaked/lost values die with the rotation). The Oct 10 journal still contains three now-dead secrets plus one the 2026-10-14 rotation pruned — treat pre-fix provision logs as credential-bearing.
- **A silent sign-in outage is now a LOUD one (2026-10-17)**: with
  `-passkeys=false` there is no passkey fallback — an unreachable Pocket
  ID or a missing bridge secret fails the crm-server BOOT (partial
  `-oidc-*` family / discovery error) instead of degrading. If
  crm-server restart-loops: `journalctl -u crm-server -b | tail -20`
  names the missing input. Never "fix" this by removing the `-oidc-*`
  flags — that keeps the boot alive with NO sign-in method and upstream
  refuses it anyway.
- **The token is load-bearing for CV**: the same `crm_api_token` value
  activates the CV syncer (`CV_CRM_API_KEY` in sops.nix's cv-env template).
  Rotating = rotate BOTH the secret and nothing else (CV reads it from the
  same sops key).
- **Restore**: stop crm-server, move the journal aside, copy a pool
  snapshot back, start (full drill: crm repo `docs/ops/RESTORE-DRILL.md`).
- **Artifact verification (quarterly)**: the sanctioned headless check is
  `crm-server -db <copy of the newest pool artifact> -export /tmp/crm-verify.jsonl`
  — auth-free, emits the exact rebuild truth (proven 2026-10-08: 29,053
  events). Page-render probes on scratch boots always gate at the login
  page (the journal persists auth-on).
- **The package builds from the PUSHED tip** of `github:LarsArtmann/crm`
  (flake input). Unpushed local commits are NOT deployed — push, then
  `nix flake update crm` (the bare-argument form; `nix flake lock
  --update-input crm` silently no-ops on this nix), then deploy.
- **Unfree package (2026-12-05)**: crm is private, so its package meta is
  honestly `licenses.unfree` (since `bd1c8c4`). The allowance has to ship in
  crm's own flake (`config.allowUnfree = true` in its `perSystem` nixpkgs
  import, the journal pattern); a consumer cannot grant it, and every rev
  WITHOUT it refuses to evaluate in any pure eval: SystemNix's battery then
  dies at step 1 with `Refusing to evaluate package 'kith-crm-…' … unfree
  license`. Never float the `crm` lock into that range (`bd1c8c4` through
  `fbc165c`); `97e646f` carries the allowance and is the first buildable rev
  of the era. Mechanism and the proof recipe for an
  unpushed upstream fix: `docs/agents/go-ecosystem.md` (unfree paragraph).
- **CV-mirror view-key split (2026-10-27 → REPAIRED 2026-11-08)**: the branded-id era
  left 1,993 deal + 178 company view rows keyed `StreamMarker:<ulid>` while /rest echoed
  and looked up bare ids — every CV-stored link 404'd, re-links re-found the same ghost,
  3 CV apps parked. Repaired by a server-stopped transactional view rekey (5 dual-generation
  company forks adjudicated to their bare twins); full record + audit: `docs/status/2026-11-08_06-55_cv-crm-view-key-repair-parked-revival-status.md`, crm repo
  `docs/ops/CV-SYNC.md` "View-key repair". Residual: 1,234 one-shot notes-fold 409s per CV
  restart (notes onto storm-closed deals — CV-side classification row queued). **A full
  projection replay re-forks prefixed views for every marker-form journal stream until the
  crm fold normalizes stream keys — use the surgical-rekey pattern (or fix the fold) before
  any `crm-reset-projections` replay.**
- **"I won that deal, but `/deals?stage=won` shows none" is the CV sync
  un-winning hand-won deals, not a lost write (diagnosed 2026-12-07).**
  crm's `twentyTransitionDeal` (`internal/machineapi/twenty.go:1151` at
  the deployed `97e646f`, same logic at HEAD) reopens and re-stages ANY
  closed deal whose `/rest` PATCH carries an open stage, whoever closed it;
  the contract in crm `docs/ops/CV-SYNC.md` ("a new CV event that maps to
  an open stage" reopens) has no "closed by a person" case. `verified` from
  the journal (read-only stream reads): SOLCOM job 1085341, deal
  `01M76ERVNJJ5DBY7PN4401FFWT` (end client INNIO), won 2026-11-26 08:41:30
  by the user, reopened 2026-12-02 15:09:08 by `bot:cv-pipeline` and
  re-staged `qualified` with reason `cv sync: evaluated`, the same CV stage
  word it had carried since 2026-11-12 (`inferred`: the CV store was not
  read), re-won by hand 2026-12-06 19:41:49. NTT DATA "Lead Cloud Platform
  Architect für GCP", deal `01M7XVJZ1JTYHZ3NPWPM04KX9K`, won 2026-12-03
  13:27, reopened 2026-12-06 13:38 by the bot into `negotiation`, still
  open there at 2026-12-07 01:50. Two of the three user `deal.won` events
  in the journal (scan of 1,661,579 deal events) were undone this way, so
  INNIO sat outside the Won view for four days after a hand win. The page
  is not empty now: the deployed binary on a reflink copy of the ledger
  (plus WAL, no-auth, scratch loopback port, `systemd-run --user` with
  `MemoryMax` + `RuntimeMaxSec`) renders the Won column with count 1, but
  the board card (`internal/httpapi/deals.templ:128`) names the deal's
  company (the agency, Solcom Austria GmbH) and contact and never the end
  client, so the string INNIO appears nowhere on that page (it is the
  deal's `end_client_id`, rendered on the detail page only). Recipe:
  `scripts/journal-receipts.py Deal <ulid>`; a `deal.reopened` by
  `bot:cv-pipeline` after a user `deal.won` is this trap. Open (owner
  decisions against crm's "CV owns pipeline truth" standing decision,
  nothing changed in either repo): let the CV sync reopen only a close it
  made itself (`CloseReason` prefixed `cv sync:`) so a person's won/lost
  stands, and show the end client on the board card.
