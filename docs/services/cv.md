# CV — Service Runbook

Resume/CV generator (`cv serve`, Go + Typst) from the private
[CV repo](https://github.com/LarsArtmann/CV). Public site at
**https://cv.home.lan**.

## Layout

| Concern           | Where                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| ----------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Service           | `cv-server.service` (upstream module: CV repo `nix/nixos-module.nix`)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| SystemNix wrapper | `modules/nixos/services/cv.nix`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| Port              | `8098` (`lib/ports.nix`), loopback only; Caddy `protectedVHost` front                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| State dir         | `/var/lib/cv` (owned `cv:cv`, 0700)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| Config            | generated `config.yaml` symlinked into the state dir from `services.cv-server.settings`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| Secrets           | sops `platforms/nixos/secrets/cv.yaml` → template `cv-env` (`CV_API_KEY`), owned `cv:cv` 0400; sops `cv-credentials-store.yaml` → `CREDENTIALS_MASTER_KEY_V1` (same template)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| Persistence       | `/var/lib/cv/data/pipeline.sqlite` (event store; `pipeline.event_store_driver=sqlite`)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| Backups           | `/mnt/pool/backups/cv/pipeline-<ts>.sqlite`, nightly 03:17 (`cv-backup.timer`)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| Scan automation   | `cv-scan.timer` every 6h (:23): POST `/api/pipeline/scan` + `/evaluate-tracked` + `/auto-apply` (X-API-Key)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| Agent pass        | `cv-agent.timer` daily 04:41: POST `/api/agent/pass` (async; findings → `/api/agent/status`). Backend = the agent brain on z.ai glm-5.3-flash (`CV_AGENT_API_KEY`, sops `cv_agent_api_key`, live 2026-11-02; lessons distill at ≥10 new outcomes). Shares the z.ai 5h quota with the fleet — 2026-11-08 04:41 pass died `Usage limit reached`; retry lands next day. Funnel-side LLM keys (tailor/coach) are NOT provisioned — see the audit pointer below                                                                                                                                                                                                            |
| Session probe     | `cv-profile-probe.timer` weekly Mon 09:41: `cv profile accounts --probe --all` — exit 3 = invalid session → unit fails → `OnFailure=notify-failure@%n` (critical desktop notification via notify-send, syslog-error fallback when the desktop session is absent). Alert routing was journal-only in practice until 2026-09-08: the `XDG_RUNTIME_DIR=/run/user/${uid}` interpolation rendered EMPTY (`users.users.lars.uid` is null at eval and Nix `or` does not catch null) so notify-send could never reach the session bus — fixed by pinning `uid = 1000` in configuration.nix (same root cause as boot.nix's hardcoded user-1000 slice); live on the NEXT deploy |
| Monitoring        | Gatus: `CV` (liveness 60s), `CV Page Renders` (/cv HTML 5m), `CV PDF Export` (%PDF 5m), `CV Funnel Freshness` (sse-stats 30m), `CV Pipeline Store Health` (/health 5m)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| Tracing           | OTLP-HTTP → localhost:4318, service `cv-application` (SigNoz)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| Upstream pin      | flake input `cv` (rev-locked, git+ssh; no `follows` — vendorHash stability)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| Health surfaces   | `/health` (hand-rolled: checks incl. `pipeline-store` ping of the SQLite store; `database` = local libsql analytics DB, ENABLED 2026-11-29 at `/var/lib/cv/data/analytics.db`; `graphrag` = enabled the same day with the offline hash embedder) + go-health probes `/health/live                                                                                                                                                                                                                                                                                                                                                                                                                                         |

> **Lock-state breadcrumb (2026-09-03):** the 2026-09-02 bump to `6615eec`
> failed its go-modules FOD upstream (source-only churn; the handoff-era
> `tH3s…` got-hash went stale the same way). A parallel session rolled the
> lock back to `7dee7292` to unblock the 00:3x deploy train — the deployed
> binary therefore predates `pipeline-store`, and the "CV Pipeline Store
> Health" Gatus check + smoke line stayed red BY DESIGN until the next
> deploy. Chain repaired 2026-09-03: fresh got-hash probed lock-free at
> origin/master, pasted upstream (CV `4ac7ca7b`, pushed; CV's own
> `checks.vendor-hash` CI gate validates it), SystemNix re-locked to
> `4ac7ca7b`, hermetic FOD + full package build GREEN, `nix flake check
> --no-build` rc=0. Deploys were pending the IO-PSI gate + the user reboot.

> **Lock-state breadcrumb (2026-09-17):** the morning `nix flake update`
> moved `cv` `c37b8f59` → `6aba2678`, whose go-modules FOD fails upstream
> (stale vendorHash — CV's CI is dead, so no signal), and local HEAD
> (`b4aeaa0d`, mid-flight in a parallel session) additionally fails at the
> `cv-prepared-source-dev` FOD (`interpreter directive changed` on
> `_local_deps/go-cqrs-lite/scripts/check-error-taxonomy.sh`). Deploy
> unblocked by rolling the lock node back to the last buildable `c37b8f59`
> (FOD re-probed GREEN from our flake). Re-bump once the CV session lands
> a rev with both the vendorHash refresh and the dev-source shebang issue
> fixed — probe first: `nix build --impure --no-link --expr '(builtins.getFlake (toString /home/lars/projects/CV)).packages.x86_64-linux.cv.goModules'`.

> **Lock-state breadcrumb (2026-10-08, hold LIFTED):** CV master reverted
> the go.mod floor to 1.26.7 and `nix/packages.nix` back to
> `goPkg = pkgs.go_1_26` (transient-floor toolchain pin reverted WITH the
> floor — ship/CI/devshell parity), so the go-modules FOD builds against
> our nixpkgs follow again. The `cv` lock moved forward to `b2cab453`
> (docs/tests/scripts-only delta over the previously deployed `b3a9172` —
> all excluded from the packaged src), the package was verified buildable
> from the SystemNix tree
> (`nix build .#nixosConfigurations.evo-x2.config.services.cv-server.package`
> → `cv-b2cab45`), deployed 2026-10-08 (deploy smoke: `/health/live`
> `b2cab45`, real-PDF export, PipelineStore pass), and live-verified via
> `https://cv.home.lan/health/live`. `nix flake lock --update-input cv` is
> free again — keep the probe-before-bump discipline (CV CI is still dead).

## State dir contract

- `assets/` and the 8 `data/<content>/` subdirs are **wiped and re-copied**
  from the package on every start (ExecStartPre `cv-server-content-sync`).
  Never store anything mutable there.
- `data/` ROOT files (`pipeline.sqlite`, `analytics.db`, `dead-portals.json`,
  `graphrag.sqlite`) are runtime-mutable and never touched by the sync.

## Credential storage — three tiers, one rule

**Rule: no secret value ever lives in the repo, in a chat message, in a CLI
flag, or in a file an agent can read.** Which tier holds a credential is
decided by _who generates it_ and _who must rotate it_:

| Tier                                      | Holds                                                                                                                                                                                                                                                                                                                          | At rest                                                                                                                                                                               | Reader                                                                                        | Rotation                                                                                                             |
| ----------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| **sops-nix**                              | machine secrets: `CV_API_KEY`, the agent brain + chat LLM keys, the Stalwart mailbox password, evaluation citizenships, and the credentials-store MASTER KEY. Coaching/tailor keys are NOT here — they are runtime-minted ai-meter client keys (rotate = reboot or delete `/run/ai-meter-keys/cv-*` + restart `ai-meter-keys`) | age-encrypted in `platforms/nixos/secrets/cv*.yaml` → `/run/secrets/rendered/cv-env` (0400 `cv:cv`); minted proxy keys → `/run/ai-meter-keys/cv-{coaching,tailor}.env` (0400 `cv:cv`) | systemd injects the env vars; the process never opens the files                               | sops keys: owner edits sops + deploy; proxy keys: boot-time mint (`restartUnits` rolls the service on the sops half) |
| **sealed store** (`go-credentials-store`) | HUMAN logins: portal username+password (`kind=password`) and captured sessions (`kind=session_blob`)                                                                                                                                                                                                                           | `credentials.db`, AES-GCM sealed, `data/credentials-store/` (0700 `cv:cv`) — useless without the sops master key                                                                      | only a process holding `CREDENTIALS_MASTER_KEY_V1` (cv-server, cv-relogin)                    | admin UI write; relogin rewrites sessions; master key rotates via sops                                               |
| **session files**                         | the storageState JSON a successful login/capture writes                                                                                                                                                                                                                                                                        | `data/accounts/<platform>/state.json` (0600, service user)                                                                                                                            | `cv profile accounts/apply/relogin`, the A.Team cookie chain (`CV_ATEAM_SESSION_COOKIE_FILE`) | rewritten by every successful (re)login; disposable                                                                  |

**Why not sops for the portal passwords too?** A job-portal password is a
_user_ credential: it has to be re-sealed per platform, rotated when the site
password changes, and consumed by a browser flow — not handed to a process env
that `ps`, journald and backups can see. Keeping it out of sops means the
plaintext exists only inside the sealed store and, for the seconds a login
runs, in the generated script's child-process env (`CV_RELOGIN_USER` /
`CV_RELOGIN_PASSWORD` — never in the script file, a flag, or a log line).

Live state (verified 2026-11-09): `CV_CREDENTIALS_STORE_ENABLED=1` +
`CV_CREDENTIALS_STORE_DIR=/var/lib/cv/data/credentials-store` (cv.nix
`services.cv-server.environment`) with `CREDENTIALS_MASTER_KEY_V1` from the
sops `cv-env` template; the journal proves the boot
(`credentials store booted activeKeyID=v1 keys=1`, 2026-11-08 17:57) and the
flag is fail-closed (flag on + unusable key = the service refuses to start).
The prod store is still **EMPTY** (`meta_stream_log` 0 events) — seeding is
the first owner act, and the login loop below is inert until it happens. The
older `master-key-v1.b64` state-file fallback still exists upstream but the
env var wins; this deployment provisions only the env key.

### The app's own login loop (`cv-relogin`, 2026-11-09)

`cv-relogin.timer` (**daily 09:11** — 30 min BEFORE `cv-profile-probe` at 09:41, so
the probe verifies the _fresh_ session) runs `cv-relogin.service` as the **cv**
user from `/var/lib/cv`. The run is **expiry-gated**: it first reads `cv profile
accounts --json` (the probe's own `sessionState`/`earliestExpiry`
classification) and only launches a browser for a platform that is seeded AND
due — `sessionState` not `fresh`, or `earliestExpiry` inside
`services.cv-server.relogin.leadDays` (default 7). Due platforms run `cv
profile relogin --platform <id> --headless` for
`services.cv-server.relogin.platforms` (default `ateam`, `freelancermap`,
`gun.io` — the three specs carrying `login_url` + `session_cookie`). It
resolves each login from the sealed store (master key via the
systemd-injected `cv-env` template) and rewrites
`<stateDir>/data/accounts/<platform>/state.json`. One journal line per
platform: `<platform> state=<s> expiry=<date|-> -> refresh|skip(...)`. Failures
route through `OnFailure` (Discord).

> **Deploy state (2026-11-09 12:0x, gen-992):** LIVE. `cv-relogin.timer` is
> active (next Mon 09:11) and a hand-run `systemctl start cv-relogin` proved
> the loop end-to-end: the unit ran as `cv`, read the sealed store's read
> model and WARN-skipped all three platforms (unseeded) with exit 0 — no page,
> exactly the designed inert state. `cv-backup` also proved its new leg
> (`credentials-20261109T120405.sqlite` beside the pipeline snapshot). Landing
> required reverting the 08:02 unproven blanket float first (see the
> 2026-11-09 CHANGELOG entry): the host toplevel proof was red on a
> nested-nixpkgs `patchelf-0.15.2` patch failure and a go-taskqueue vendorHash
> re-stale.

- **Seed once, then unattended**: `/admin/credentials/` on
  https://cv.home.lan (Pocket-ID passkey or API key) → New credential →
  platform = `ateam` / `freelancermap` / `gun.io`, kind = `password`,
  username = the login email, secret = the password. The admin UI is the ONLY
  write path (the store SDK exposes no public create/rotate API), so seeding
  is a HUMAN act — never an agent one, never chat/CLI/plaintext.
- **Seeding walkthrough (exact clicks)**:
  1. Open `https://cv.home.lan/admin/credentials/` (Pocket-ID passkey; the
     API key works via the `X-API-Key` header for scripted checks).
  2. "New credential" → platform: pick the slug EXACTLY (`ateam`,
     `freelancermap`, `gun.io` — the loop matches slugs, not display names).
  3. kind: `password`. Username: the portal login email. Secret: the portal
     password (pasted into the form field — it never touches a shell).
  4. Save. Expect the row to appear in the list with kind `password`; within
     one collector window (≤6h) `cv_stored_logins{platform="<slug>",kind="password"}`
     flips to 1 in `/var/lib/prometheus-node-exporter/textfile_collectors/cv-credentials.prom`.
  5. No deploy needed: the next daily 09:11 run picks it up. Verify with
     `journalctl -u cv-relogin -n 10` after the window.
  6. Rotate = re-seed the row (admin UI) — there is no in-place rotate API
     yet (upstream row in `docs/todo/upstream.md`).
- **Unseeded = WARN, not page**: before each platform the unit counts
  `kind=password` rows for it in the store's read model; `0` ⇒ journal WARN +
  skip (the pending owner act). An _unreadable_ store (bad key/schema) FAILS
  the unit — that is real breakage. Seed later and the next tick starts
  working with no deploy.
- **Exit contract (2026-11-09 v2)**: `0` ok (refreshed / nothing due) · `10`
  skipped-unseeded — `SuccessExitStatus=10` keeps it a GREEN run, never a page ·
  `20` a due relogin failed (2FA/SSO, drifted form, bad credential — pages) ·
  `30` store/gate broken: store missing/unreadable or `accounts --json` failed
  (fail-closed — pages). A credential lost _between gate and run_
  (`ErrNoStoredLogin` in the output) is WARN-class like unseeded.
- **Which identity, and why**: the store dir/key and every session file are
  `cv`-owned 0700, and the operator checkout is closed to that user — so this
  service user is the only identity that can both decrypt the credential and
  write the session the _served_ CLI reads. Sessions refreshed here are
  read by cv-run consumers (the served CLI; any system job that sets
  `CV_ATEAM_SESSION_COOKIE_FILE=<stateDir>/data/accounts/ateam/state.json`).
  The operator's own `/home/lars/projects/CV/data/accounts` ledger stays
  separate by design (it is not readable by `cv`, and vice versa).
- **2FA/SSO platforms fail headless** — that is the honest verdict, not a
  bug: run `cv profile relogin --platform <id>` headed from the checkout and
  finish the challenge by hand. A drifted login form fails the same way; pin
  `automation_spec.login_fill` selectors after one capture.
- **Runtime deps are pinned in the unit, not implicit**: `pkgs.bun`, system
  `chromium` (`CHROMIUM_EXECUTABLE_PATH`), nixpkgs `playwright-core` exposed as
  `node_modules/playwright` on `NODE_PATH` (the served state dir has no
  `node_modules`; verified live 2026-11-09 as the `cv` user). `MemoryMax 3G` /
  `CPUQuota 200%` — the harden default 512M throttles a browser.
- **Verify**: `journalctl -u cv-relogin -n 30` (one line per platform) and
  `cv profile accounts` for the freshness verdict; the probe is the
  independent proof (`exit 3` = still invalid). `systemctl status cv-relogin`
  shows `exit 10` as green (SuccessExitStatus) — unseeded is a pending owner
  act, not a failure.
- **Metrics** (`cv-credentials-metrics`, 6-hourly textfile): read the loop's
  state from `cv_stored_logins{platform,kind}` (rows in the sealed store's
  read model — counts only, never secret material) and
  `cv_relogin_last_result{platform}` (0 refreshed/not-due · 10 unseeded or
  lost login · 20 failed) with `cv_relogin_last_result_age_seconds` for
  staleness. `cv_credentials_scrape_errors=1` = the collector cannot read the
  store (fail-closed). SigNoz drafts: "CV Relogin Loop Unseeded" (zero
  kind=password rows for the configured platforms) and "CV Credentials Scrape
  Broken". Raw file:
  `/var/lib/prometheus-node-exporter/textfile_collectors/cv-credentials.prom`.
- **Agent boundary (deliberate)**: the sealed store + master key are
  `cv`-owned 0700 and `cv-relogin` is a SYSTEM unit (agent sessions get
  polkit-denied), so an agent can neither read a password nor trigger a login.
  Agents read journals/metrics; humans seed; the app logs in. Session material
  is bearer-grade — never print it, never copy it out of the state dir.
- **Backup**: `cv-backup` (03:17) snapshots BOTH `pipeline.sqlite` and
  `credentials.db` (`credentials-<ts>.sqlite`, 14-day retention, read-only
  `.backup`, 0600 artifacts). The artifact is ciphertext — useless without the sops master
  key — and it retires the "state dir lost ⇒ re-seed every login" failure
  mode the store's write-API gap made permanent.
- **Restore drill (PROVEN 2026-11-09, F7 legs)**:
  1. `cp /mnt/pool/backups/cv/credentials-<ts>.sqlite <scratch>/credentials.db`
     - `chown -R cv:cv <scratch>` — the restored db MUST be cv-owned: SQLite
       writes a `-shm`/`-wal` companion on open (even read-URI), so a
       non-writable dir fails with `attempt to write a readonly database`
       (a dir artifact, NOT corruption — root reads of the artifact stay green).
  2. Parity: `sqlite3 'file:.../credentials.db?mode=ro' 'select count(*)
     from meta_stream_log;'` == the live count at snapshot time (a live store
     that moved on since shows a HIGHER count — expected drift, not mismatch).
  3. Decryptability proof: as cv, with `CV_CREDENTIALS_STORE_DIR=<scratch>`
     and `CV_CREDENTIALS_STORE_ENABLED=1` (fatal-on-failure), run
     `cv profile relogin --platform ateam --headless`. Expected:
     typed `No stored login credentials …` — that error PROVES the store
     booted + decrypted the restored copy and then missed the ateam row
     (never seeded). A store-boot/decrypt failure errors differently and
     exits nonzero under StoreOn.
- **Losing the store WITH a rotated key = re-seed** (the failure mode to
  know): backups are ciphertext under the key that sealed them. If the sops
  key is rotated AFTER a backup, older snapshots decrypt to garbage — keep
  the pre-rotation backup + the old key together (sops revision history), or
  take a fresh `cv-backup` immediately after every rotation (runbook above
  links the rotation procedure).
- **Master-key rotation**: `sudo sops --set` a new
  `cv_credentials_master_key` … note the file was created public-key-only
  (bank-sync-encryption pattern) while the host key still decrypts it at
  activation; `sops --set` needs the host PRIVATE key (sudo). Losing the key =
  sealed credentials undecryptable (re-seed).
- **Not wired (honest gaps)**: post-relogin `session_blob` rotation INSIDE the
  store needs the upstream public write API (`cv profile relogin` refreshes
  the accounts file, not the sealed blob — rows in `docs/todo/upstream.md`),
  and the Tailor/coach funnel LLM keys are still unprovisioned.

## Continuous funnel automation

`cv-scan.timer` fires every 6 hours and drives the server over HTTP with
the same `CV_API_KEY` the server reads (sops `cv-env` template). Boot-race
close (2026-10-17): `after/wants cv-server` alone was not enough — cv-server
is Type=simple, so systemd marks it Started at fork, ~15s before the Go app
binds 8098 (2026-10-17 boot: scan curl exit-7 at 18:14:18, listener up
18:14:31). A bounded 60s fail-open `/dev/tcp` ExecStartPre wait now covers
that gap; if cv-server is genuinely down the curls fail loudly as designed.

1. `POST /api/pipeline/scan` — empty body scans ALL portals from
   `pipeline.portals` in `cv.nix` settings (the generated config.yaml IS
   the whole config — keep that list in sync with the CV repo's
   config.yaml). Every newly discovered job is evaluated inline (score +
   recommendation + ANÜ/eligibility blockers land in the same pass).
2. `POST /api/pipeline/evaluate-tracked` — no-force pass that only picks
   up rows whose scan-time evaluation failed (idempotent otherwise).
3. `POST /api/pipeline/auto-apply` — funnel tail (gate Q2, 2026-09-02):
   tailors the top recommended applications into the approval queue and
   sweeps approved-but-unsent sends. Never sends un-approved
   (`send_on_approve`: the dashboard Approve click IS the confirmation).
   503 = auto-apply disabled in config (gate Q1 not flipped) — logged as a
   WARN, not a failure.

Both endpoints are async + 409-guarded, so an overlap with a
dashboard-triggered run is harmless. Failures (non-200/409, e.g. a wrong
key after rotation) fail the unit → onFailure alert.

4. `POST /api/pipeline/approve-above?min=2.9` — owner directive
   2026-11-09 (100% autonomy): the score bar IS the approval gate. The
   2026-11-10 00:15 run of this step bulk-granted ~670 approvals at once
   and, with `default_to` (since removed) mis-configured that same night,
   produced the [CATCHALL] incident: 727 send-marks, 535 unrecorded
   transport successes, 165 applications mailed to the owner's own
   catchall, and 2-3 duplicate applications to ~20 real recruiters before
   the Resend daily quota capped the bleed. Post-incident contract
   (owner rulings 2026-11-10): **From is `applications@artmann.tech`**
   (replies land natively at Google where the owner reads them; DNS
   verification records live in the domains repo `resend_artmann_tech`),
   **no `default_to` ever again** (email-less postings fail safe with
   ErrNoRecipient; portal rows wait for `cv portal-apply`), and the CV
   repo carries the code-side hardening (send semaphore cap 2,
   unrecorded-send resend block, HTML alternative MIME part — rides the
   NEXT cv-input lock bump, owner-gated push).
5. **At-most-once send claims (2026-11-10 evening, owner ruling "1 proper
   email per project per recruiter, ever" — CV repo commit `be687de00`,
   ADR `docs/adr/2026-11-10_at-most-once-send-claims.md`, rides the same
   owner-gated push):** every real send is durably claimed
   (`send.claimed` event) BEFORE the transport runs; claimed approvals
   are excluded from the sweep/boot-replay source, survive restarts, and
   release only on definitive non-delivery — the storm's re-mail engines
   (recording failure → re-armed approval → sweep/boot-replay resend)
   are structurally dead. A cross-application (project, recipient)
   ledger refuses sends to a pair any application already mailed or
   claimed, INCLUDING the storm's historical sends (protected
   retroactively after the first post-deploy restart folds them).
   Ambiguous outcomes (context timeout mid-transaction) park the row in
   `send_claimed` for operator resolution — resolved through the CV
   repo's `cv claims` verb (recipe below, landed 2026-11-11).

## AMBIGUOUS send-claim triage recipe (the `cv claims` verb, 2026-11-11)

**Misroute-wave live-state breadcrumb (2026-11-12):** the `cv misroute` verb
(`application.misrouted` correction event) shipped through cv@`7c81dc944`
(FOD shim `kJ19EtgX…`, float-proof-20261111-115852) and is verified live on
the host through the later float `76f8e41` (deriver + `cv misroute --help`
smoke, 2026-11-12 22:01). The R3.1 store enumeration (536 catchall apps,
zero real-recipient overlap) predates later store churn — RE-ENUMERATE from
a fresh live snapshot before any misroute batch.

**Batch executed + the invocation trap (2026-11-12 23:0x–23:2x):** ALL 539
corrections are LIVE (536 catchall + 3 non-delivery relay-bounce pairs;
`vacated` confirmed per row, fold-demoted to ready, server rehydrated
49,513 events). The v1 batch failed 536/536 CLEAN because the CLI ran as
lars: agent shells resolve NO config.yaml (CWD has none, no
`~/.cv/config.yaml`) and cannot read the cv:cv 0700 store anyway — every
row died `ErrNeedsEventStore`. The working invocation (store-direct, needs
cv-server STOPPED for the lease):

```
sudo -n -u cv env CV_PIPELINE_MAILBOX_PASSWORD=validation-only \
  CV_OIDC_CLIENT_SECRET=validation-only \
  sh -c "cd /var/lib/cv && /run/current-system/sw/bin/cv misroute app-X \
    --reason catchall --to applications@artmann.tech --note '<evidence>'"
```

(CWD `/var/lib/cv` resolves the generated config.yaml, which carries the
ABSOLUTE event-store DSN; the two dummy env values only satisfy config
validation — misroute never uses mailbox/oidc, and no real secret is
touched.) Batch discipline that worked: 1-row dry-run → fresh-snapshot
event + real-decider fold verify (`ApplyApplicationEvent`) → full batch →
rehydration-count check (+N events exactly). Post-batch, the dashboard's
per-app events endpoint renders "Misrouted correction (reason) — vacated
<addr>" lines live (verified 200 + markers on `76f8e41`).

An `AMBIGUOUS` journal line means a transport call died with the context
cancelled mid-transaction — the relay may STILL have delivered. The row
parks in `send_claimed` forever by design; the resolution is a human
decision, made through the CV repo's `cv claims` verb (store-direct, so
it exits 16 while the live server owns the store — stop the server
first or run after it exits):

```bash
# 1. See the parked rows (app, company/role, recipient, claim age)
cv claims

# 2. Pull the transport evidence around the claim time
journalctl -u cv-server --since '<claimed-at from the list>'

# 3a. Verified NOT delivered (relay refused / journal shows rejection)?
#     Back to approved; the next auto-apply sweep re-drives the send.
cv claims --release app-939 --reason "relay journal: 550 before DATA"

# 3b. Verified delivered (recruiter reply / mailbox copy)?
#     Records the send + consumes the approval; the pair stays occupied.
cv claims --confirm-sent app-939
```

Never resolve on a guess — release on an actually-delivered mail
re-mails the recruiter (the one unrecoverable funnel failure);
confirm-sent on an undelivered mail burns the pair forever.

## Weekly gun.io check (user timer, no root)

`scripts/gunio-weekly-check.sh` (CV checkout) is the monitoring cluster's
weekly core: profile verify (session + criteria + baseline diff), then ONE
`funnel --refresh-baseline` fetch (since 2026-09-21 the jobs-feed diff, the
transition ledger, the baseline refresh, and the funnel bridge all fold into
that single polite GET). Registered 2026-09-08 as a systemd USER timer
(deadportals no-root precedent), with the rc semantics wired:

- **rc 1 (drift/probe failure) = ALERT** — the unit fails, `OnFailure`
  triggers the user unit `~/.config/systemd/user/cv-gunio-weekly-alert.service`
  (critical desktop notification, syslog fallback).
- **rc 3 (funnel candidates) = TO-DO** — `SuccessExitStatus=3` keeps the unit
  green; the runbook lands in `journalctl --user -u cv-gunio-weekly`.
- Transient timer `cv-gunio-weekly.timer`, Sun 21:00 — dies at user logout;
  re-register with `bash scripts/gunio-weekly-check.sh --print-timer`.
  **2026-11-08:** found DEAD ≥21 days (no journal entries, only the alert unit
  file survived — nothing alerts on absence); re-registered 17:28 with
  `CHROMIUM_EXECUTABLE_PATH=/run/current-system/sw/bin/chromium` (stable across
  upgrades; the 2026-09-08 registration pinned a nix-store path). Durable
  system-timer shape + absence alerting queued (docs/todo/services.md).

AI-integration state snapshot (2026-11-08 audit,
`docs/status/2026-11-08_17-45_cv-ai-jev-integration-audit.md`; letter half
updated 2026-11-11; coaching+tailor wired 2026-11-12): agent brain + cv-site
chat + the funnel coaching/tailor sections are live LLM surfaces. Coaching +
tailor ride Synthetic (`syn:large:text`) THROUGH the ai-meter proxy
(`/v1/synthetic` route, owner decision 2026-11-11 "wire synthetic.new via our
ai-meter proxy"): keys are the runtime-minted ai-meter client keys
(`CV_COACHING_API_KEY` / `CV_TAILOR_API_KEY` in
`/run/ai-meter-keys/cv-{coaching,tailor}.env`, NOT sops — the mint files are
OPTIONAL systemd EnvironmentFiles on cv-server so a dead ai-meter degrades to
the 503 shape instead of blocking the boot), and every letter/tailoring call
is token-metered per client (`cv-coaching` / `cv-tailor` in the ai-meter
ledger + SigNoz). The coaching key ALSO flips the cover-letter writer to LLM
drafting (`provideLetterWriter` gates on exactly this key — the 2026-11-10
template-storm class is closed) plus LLM reply-classification refinement and
the alert router's refiner. cv-site chat still rides its DIRECT synthetic sops
key (2026-11-02 wiring, unmetered — migrating it through the proxy is the
queued follow-up). Jev/TypeSafe is NOT wired into the funnel at all (dormant
decisionmodel module, mock provider, empty ledger).

Registration env (the user manager has NO devshell env — verified by live
runs 2026-09-08): `WorkingDirectory=/home/lars/projects/CV`,
`PATH=/run/current-system/sw/bin:/etc/profiles/per-user/lars/bin`,
`CHROMIUM_EXECUTABLE_PATH=<nix-store chromium>` and
`PLAYWRIGHT_BROWSERS_PATH=$HOME/tmp/playwright` (the verify step launches
the session probe). The script itself now pins `GOEXPERIMENT=jsonv2`
(defaulted) — without it `go run ./cmd/cv` cannot compile outside the
devshell and EVERY timer run false-drifts rc 1.

## Evaluation knobs

- **`pipeline.evaluation.min_day_rate`** (default 0 = off, upstream
  2026-09-02): EUR-per-day price floor — an advertised rate whose upper
  bound converts below it skips the verdict regardless of score (hourly
  rates convert at ×8 first; postings without an advertised rate are
  never skipped). Set it in `cv.nix` `settings.pipeline.evaluation` when
  the operator picks a value (CV repo proposed 600; env override
  `CV_EVALUATION_MIN_DAY_RATE` also exists). A forced re-eval pass
  (manual command above) re-stamps stored apps after enabling it.

**Forced re-scoring is manual** — when criteria change (keywords, CV data,
blockers like the 2026-08-29 eligibility axis), run once:

```bash
key=$(sudo awk -F= '$1=="CV_API_KEY"{print $2}' /run/secrets/rendered/cv-env)   # or read from sops
curl -s -X POST -H "X-API-Key: $key" -H 'Content-Type: application/json' \
  -d '{"force":true,"workers":8}' http://localhost:8098/api/pipeline/evaluate-tracked
```

A periodic force pass is deliberately NOT timer-driven: it appends one
`job.evaluated` event per tracked application per run even when verdicts
are identical — pure event-store bloat.

**Deploy-order dependency**: the timer's POSTs need a CV package whose
server skips CSRF for `X-API-Key`-bearing requests (CV repo 2026-08-29+).
Older packages answer 403 `csrf_invalid`. Bump the `cv` flake input in the
same deploy that activates this timer.

## Ignition runbook (root on evo-x2, ~10 min, in order)

One-time sequence that takes the funnel from dormant to live. Steps 1–3 are
the deploy chain; step 4 is the production-store decision (default: SEED —
the 755 evaluated dev rows ARE the shortlist; fresh history only if the dev
store is considered noise).

```bash
# 1. Deploy the bumped input. VENDORHASH IS A MOVING TARGET (2026-08-30
#    lesson: re-pinned 4× in one day — MSaj28 → IsEVNQQ → 5fFa31AH → … —
#    because the CV tree moves under concurrent sessions and the go-modules
#    FOD hash tracks tree state). Protocol, never a frozen value: read the
#    CURRENT vendorHash at CV's nix/packages.nix on the rev you are about
#    to push, confirm that rev carries it, and if the FOD still fails it
#    names the truth — paste the `got:` hash into nix/packages.nix
#    vendorHash, let the daemon commit, re-bump the input, build again.
#    Probe the got-hash BEFORE touching the lock (no tree churn, no worktree):
nix build --impure --no-link --print-out-paths --expr \
  'let cv = builtins.getFlake "git+ssh://git@github.com/LarsArtmann/CV?rev=<FULL_REV>"; in cv.packages.x86_64-linux.default.goModules'
#    (fails with `got:` = the hash for EXACTLY that rev; a hash from an older
#    rev is worthless — source-only churn re-invalidates it, 2026-09-03.)
nix flake lock --update-input cv   # verify the lock rev includes the vendorHash fix
nix run .#deploy                   # watch for cv-server + cv-scan units in the switch
nix run .#post-deploy-check        # CV section: /health/live + /export/pdf
curl -s http://localhost:8098/health/live   # version stamp = the new rev

# 2. First-tick proof (the exact timer path, run once by hand)
systemctl start cv-scan.service
journalctl -u cv-scan -n 10                  # two "-> 200 (ok)" lines
systemctl list-timers | grep cv-scan         # next tick at 00/06/12/18:23
journalctl -u cv-server --since "-10 min" | grep 'dashboard scan completed'

# 3. Decide the production store (peek, then SEED unless populated)
ls -la /var/lib/cv/data/                     # pipeline.sqlite present? size?

# 4. SEED path (default): server STOPPED, dev store copied in, lease NOT copied
systemctl stop cv-server
cp /home/lars/projects/CV/data/pipeline.sqlite /var/lib/cv/data/pipeline.sqlite
rm -f /var/lib/cv/data/pipeline.sqlite.lease   # stale dev lease would block boot
chown cv:cv /var/lib/cv/data/pipeline.sqlite && chmod 600 /var/lib/cv/data/pipeline.sqlite
systemctl start cv-server
journalctl -u cv-server --since "-2 min" | grep -iE 'rehydrat|events'   # replay proof
#    then check the dashboard (cv.home.lan/pipeline) shows ~755 applications
```

After step 4, paste the first-tick journal excerpt into the root-proof block
in "Pending root-gated proofs" below (evidence canon) — then the funnel is
live and this section is historical.

## Common operations

```bash
systemctl status cv-server
journalctl -u cv-server -f

# After editing settings in cv.nix (or any new CV rev):
nix flake lock --update-input cv   # only for upstream revs
nix run .#deploy                   # switch restarts changed units

# Verify (no root needed):
curl -s http://localhost:8098/health/live   # {"status":"pass","version":"<rev>",...}
curl -s http://localhost:8098/export/pdf | head -c8   # %PDF-1.7

# Trigger a funnel scan out-of-band (same path the 6h timer uses):
systemctl start cv-scan.service && journalctl -u cv-scan -n 5
journalctl -u cv-server --since "-10 min" | grep -E 'scan completed|bulk evaluation'
```

## Incident playbook

- **`/export/pdf` 404 while `/cv` renders**: the typst template
  (`/var/lib/cv/assets/typst/cv.typ`) went missing under the running
  process (happened 2026-08-27). `systemctl restart cv-server` — the
  content sync re-copies assets. The `CV PDF Export` Gatus check catches
  this class; the HTML check cannot.
- **CRM-mirror parked apps / sync errors growing (tile class)**: parked
  (dead-lettered) apps + a growing "Sync errors" counter mean the CV→Kith
  links are poisoned — historically the CRM-side view-key split (repaired
  2026-11-08, see `docs/services/crm.md` traps + the 11-08 status report;
  revival = fix the CRM side, then restart cv-server). `GET
  /api/pipeline/crm-status` (X-API-Key) carries `deadLettered`/`syncErrors`;
  the dead-letter WARN line in the cv-server journal names the fix.
- **`StoreLeaseHeldError`**: another process holds
  `<dsn>.lease`. Find the pid in the error; stop that process first.
- **SIGSEGV restart loop (`sessions_chatstore.go:112` nil-deref,
  `addr=0x8`)**: boot rehydration fails all 3 attempts with
  `career-pipeline: query all events: context deadline exceeded` → the
  chatstore lazy service never resolves → the samber/do healthcheck probe
  derefs the nil receiver and kills the process every few minutes-hours.
  REV-INDEPENDENT (verified 2026-11-03: identical code e168e6d..HEAD; the
  2026-11-03 16a656f4 rev-pin does NOT fix it — it panics identically).
  Root cause: `pipeline_events` outgrew the 5 s `sqliteOperationTimeout`
  on full-scan `All()` (first SIGSEGV 2026-11-02 14:06, continuous since).
  The service alternates panicking/degraded but keeps restarting — CRM
  sync works in the windows between panics. Fix is upstream CV: nil-guard
  `HealthCheck` + chunked (or bootstrap-timeout-raised) rehydration —
  see the TODO row in docs/todo/upstream.md. Verify live state:
  `journalctl -u cv-server --since -1h | grep -cE 'SIGSEGV'`.

## Pending root-gated proofs (paste into ONE root shell)

Non-root verification completed 2026-09-08 (evidence below): nightly backups
land pool-side through TODAY (`pipeline-20260908T031700.sqlite` 7.3M, 8
artifacts, 14-day retention), `backup_healthy{backup="cv"} 1` in the
backup-coordination textfile metrics (age 17h, maxAge 25h), the prod
`/pipeline` dashboard shows **0 dead portals** with all 14 configured portals
`ok`, OTel spans for `cv-application` are LIVE in SigNoz (12,169 spans in
`signoz_traces.signoz_index_v3`; a hand-triggered `/export/pdf` at 20:34:45
produced its span at 20:34:45.28 — same second), the Gatus `CV PDF Export`
cycle was observed end-to-end (200s at 5m cadence, ~160-170ms each, in the
cv-server journal), and the server's peak RSS under `MemoryMax=1G` (the cap
until 2026-12-14 04:27; 2G live since generation 1049, for the journal's page
cache) /
`GOMEMLIMIT=768MiB` is **187 MiB** (`VmHWM 191852 kB`, `VmRSS` ~71-76 MB
steady-state) with Gatus driving an export every 5 minutes.

Still open for a root shell when convenient:

```bash
# 1. Asset-vanishing incident forensics (2026-08-27, ~10:15–10:45 window):
#    the journal names exactly what vanished; journalctl is NOT volatile
journalctl -u cv-server --since "2026-08-27 10:15" --until "2026-08-27 11:00" --no-pager

# 2. Restart-drill persistence proof (the actual product claim):
#    a tracked application written via HTTP survives a full restart.
curl -s http://localhost:8098/health/live        # baseline healthy
systemctl restart cv-server && sleep 8
curl -s http://localhost:8098/health/live        # back up, same version
#    then compare tracked applications before/after via the dashboard
#    (state-dir listing is the same root shell: ls -la /var/lib/cv/data/)
```

## Restore drill (root)

```bash
systemctl stop cv-server
cp /mnt/pool/backups/cv/pipeline-<ts>.sqlite /var/lib/cv/data/pipeline.sqlite
chown cv:cv /var/lib/cv/data/pipeline.sqlite && chmod 600 /var/lib/cv/data/pipeline.sqlite
systemctl start cv-server   # rehydration replays events, no snapshot needed
```

A real restore drill remains pending (owner root shell; the 8 backup
artifacts above are restorable round-trip-tested upstream).

### Root-shell prerequisites (prep list, 2026-10-03 — one sitting)

Collect these BEFORE starting so the drill never half-completes:

1. **Root shell on cv.home.lan** — `ssh root@cv.home.lan` (the dev machine's
   `art@` user cannot `su`; this was the 2026-09-16 blocker).
2. **Pick the backup + record its expected shape**: `ls -la
   /mnt/pool/backups/cv/ | tail`, note the newest `pipeline-*.sqlite` size
   and (pre-stop) the CURRENT app count for comparison:
   `curl -s http://localhost:8098/api/pipeline/applications | jq length`
   (run before stopping — the restored count must match the backup's point
   in time, not the live one).
3. **Stop order matters**: stop `cv-scan.timer` FIRST (a 6h tick landing
   mid-drill would append events into the restoring store), then
   `cv-server.service`.
4. **Copy, never move** — leave the backup file in place (`cp`), restore
   into the state dir per the block above.
5. **Rehydrate proof** (the drill's pass criteria): after start, (a)
   `/health/ready` serves 200, (b) the applications count matches the
   backup's expected count from step 2, (c) `journalctl -t cv-server` shows
   no payload-decode failures during replay, (d) `/api/pipeline/sse-stats`
   `funnelStale` is `false` after the first scan tick resumes.
6. **Restart the timer** (`cv-scan.timer` start) and watch one tick.
7. **Record the drill**: date + backup filename + counts in this file —
   the runbook row is only closed by a recorded pass.

## Rotating `CV_API_KEY`

1. Generate: `openssl rand -hex 32`.
2. Edit the value in `platforms/nixos/secrets/cv.yaml` via sops
   (`--input-type yaml`!), keeping the key name `cv_api_key`.
3. Deploy — `restartUnits` on the `cv-env` template rolls the service.
4. Present as `X-API-Key` on guarded routes (`/api/pipeline/*`, `/metrics`, …).

## Deliberate non-features

- **`cv` CLI not on PATH**: the sqlite event store takes one writer per
  file; CLI + server on the same DSN fail-fast (lease) by design. Server
  writes go through HTTP; bulk CLI work happens in the dev checkout.
- **GraphRAG/CRM off**: 503-with-hint until their config keys are set (each
  would need its own sops entry). AI coaching/tailor LEFT this list
  2026-11-12 (synthetic via ai-meter, `coaching:`/`tailor:` blocks live); the
  /api/coaching/salary endpoint never needed a key (heuristic predictor).
- **Operator sign-in (since the 2026-09-11 deploy, cv 68e5f99)**: the guarded
  operator pages (`/admin`, `/pipeline`) authorize the browser via the
  session cookie from one sign-in at `https://cv.home.lan/admin` (paste the
  `CV_API_KEY` from the sops `cv-env`). Sessions are process-local: every
  server restart signs the browser out, and `/pipeline` now says so honestly
  (server-rendered locked banner + sign-in link) instead of silently 401-ing
  its SSE/stats requests.

---

## Agent Notes (migrated from AGENTS.md 2026-10-01)

Knowledge below moved verbatim from the root AGENTS.md restructure — it is the authoritative deep context for this service.

### CV Server (`cv.home.lan`, services.cv-server)

- **Consumes the upstream module** (`inputs.cv.nixosModules.default`, PRIVATE repo via git+ssh) — never hand-roll service logic here; the wrapper (`modules/nixos/services/cv.nix`) only layers sops env, port, GOMEMLIMIT/MemoryMax, onFailure, and the nightly `cv-backup` oneshot (online sqlite `.backup` of `/var/lib/cv/data/pipeline.sqlite` → `/mnt/pool/backups/cv`, registered in backup-coordination).
- **CV uses nixpkgs `go_1_26` directly** (the inline go.dev 1.26.6 source-tarball override was DROPPED upstream 2026-08-31, CV `c24b94c2`, once the locked nixpkgs shipped 1.26.7 ≥ the go.mod floor 1.26.7) — do NOT follow its nixpkgs input (vendorHash stability, discordsync precedent). **BRANCH-REF GOVERNED HOLD (2026-09-17 → LIFTED 2026-10-08):** CV master `65c8fcd5` had bumped the go.mod floor to 1.27.1 > nixpkgs `go_1_26` = 1.26.7, killing the go-modules FOD (`go.mod requires go >= 1.27.1 (running go 1.26.7; GOTOOLCHAIN=local)`), so the lock held the proven `ef1ce387`. Upstream reverted the floor to 1.26.7 AND its `goPkg` pin to `go_1_26` on 2026-10-08 (a toolchain pin that satisfied a transient floor is reverted WITH the floor — CV AGENTS.md), the lock moved forward to `b2cab453`, the package builds from our nixpkgs follow, and the deploy is live-verified (breadcrumb above). Keep the probe-before-bump discipline: `nix build github:LarsArtmann/CV/<rev>#default.goModules` first (CV CI is dead, no upstream signal).
- **Runtime shape is upstream-owned**: config.yaml generated from `services.cv-server.settings` (deep-merged over host/port), content synced read-write into `/var/lib/cv` by ExecStartPre (securefs allowlist is CWD-based — store symlinks would be rejected), pinned typst injected via forced service PATH (`/run/current-system/sw/bin:<typst>/bin`; nixpkgs' default PATH is plain-priority, a plain assignment conflicts).
- **Secret**: `platforms/nixos/secrets/cv.yaml` (age-encrypted to evo-x2) → `cv-env` template → `CV_API_KEY`. Read/rotate: sops as your user with the SOPS_AGE_KEY one-liner (Sops + Age section): `SOPS_AGE_KEY=$(sudo cat /etc/ssh/ssh_host_ed25519_key | ssh-to-age -private-key) sops platforms/nixos/secrets/cv.yaml`. Plain `sudo sops` FAILS — root carries no age identity (live-verified 2026-09-06). Guard verified: `/metrics` answers 401 without `X-API-Key`.
- **Continuous funnel**: `cv-scan.timer` (every 6h at :23) POSTs `/api/pipeline/scan` (empty body = ALL `pipeline.portals` from settings) + `/api/pipeline/evaluate-tracked` (no-force) + `/api/pipeline/auto-apply` (funnel tail, gate Q2 2026-09-02: tailors top recommendations into the approval queue + sweeps approved-but-unsent; 503 = auto-apply disabled in config → WARN not failure) with `X-API-Key` from the same `cv-env` template. Lease-safe (the server owns the sqlite). Requires the cv input to carry the 2026-08-29 X-API-Key CSRF bypass — older packages 403 `csrf_invalid`. Forced full re-scoring stays MANUAL (docs/services/cv.md) — a periodic force pass is pure event bloat. Portals live in `cv.nix` settings because the generated config.yaml IS the whole config; keep in sync with the CV repo's config.yaml (2026-09-13 sync: the drift ran ~4 days — upstream added the defense-search .de portal + wwr/remotive/remoteok feeds on 09-09/09-12 AFTER the 09-09 05:37 cv.nix sync, so production funneled 15 of 19 portals; now 19/19, deployed + verified in the rendered cv-config.yaml). CV's own GitHub CI is DEAD since ~2026-09-10 (Actions hosted-minutes exhausted for private repos — every job fails runnerless with zero steps; see CV repo AGENTS.md Honest Gaps): input bumps there get NO upstream CI signal — probe the rev locally (`nix build github:LarsArtmann/CV/<rev>#default.goModules`) before moving the lock.
- **Funnel freshness + session probes (2026-08-30)**: the "CV Funnel Freshness" Gatus check hits `/api/pipeline/sse-stats` with `$CV_API_KEY` (rendered into `gatus-env` when cv-server is enabled — same sops key as the scan timer) and string-matches `"funnelStale":false`; `mkHttpCheck` gained an optional `headers` passthrough for it. `services.cv-server.profileProbe` (OFF by default, chromium package parameterized; ENABLED on evo-x2 since 2026-08-30) runs `cv profile accounts --probe --all` weekly as the operator user from the CV checkout — exit 3 (invalid session) FAILS the unit into onFailure alerting on purpose. The one-time IGNITION runbook (deploy -> first tick -> SEED the prod store) lives in docs/services/cv.md.
- **sse-stats latency pages (2026-12-13 and 2026-12-14; the client ceiling is live since generation 1048, the memory envelope since generation 1049):** the three Gatus checks that read `/api/pipeline/sse-stats` (Funnel Freshness, Outbound Bounce, Reply Loop Telemetry) share one client ceiling, `sseStatsClientTimeout` in `modules/nixos/services/cv.nix` (240s, live since 2026-12-14 00:38). Why: the endpoint's own worst case is 185s (a 5s cap on the indexed window read, then a fallback that scans the whole pipeline journal on the store's one SQLite connection under a 180s cap). Under the old 30s ceiling every failed result still in the Gatus result store (since 2026-12-11) was a client timeout or a refused connection, never a stale verdict, and each of the three "CV funnel stale" pages (2026-12-08 21:23, 2026-12-09 00:53, 2026-12-12 04:53) followed three ticks whose answers took more than 30s in the cv-server log, while the scans kept discovering jobs every 6h: three "stale" pages for a latency problem. **The ceiling alone is not enough in a heavy storm (2026-12-14 01:13, IO pressure about 80 %):** three fallback scans ran out of the 180s budget (they did not get through the 494 MB journal in 185s), the server logged `status=200` for responses the clients never got (`EOF` after 185 to 201s), and it served no other request for three minutes. The scan is slow because the journal is cold. Two reasons, both measured: cv-server at `MemoryMax` 1G never held more than 160 MB of the 494 MB journal in its file cache (anon 380 to 620 MB under a derived `MemoryHigh` of 819 MiB; 49.7k `memory.events high` by 01:15 and 27 GiB reclaimed in 8.5 h), and host-wide reclaim drops what is left (its file cache fell from 132 MiB to 35 MiB between 01:24 and 01:38 with no cgroup event, while kswapd reclaimed 30 to 160 MiB/s across the host and `MemAvailable` fell from 41 GiB to 9 GiB). With warm pages the same endpoint answered in 10 ms to 1.3 s on six ticks between 23:02 and 01:38. `MemoryMax` has been 2G since generation 1049 (cv-server restarted 2026-12-14 04:27:22; `GOMEMLIMIT` stays at 768MiB) to remove the first reason; it cannot protect against the second. Under the live ceiling alone (00:38 to 04:27) the check failed on two storm ticks (01:13 and 03:12, EOF at about 200s) and once on the deploy restart, each followed by a pass, so no page fired; the first storm tick under the 2G envelope is still open. Read a page from one of these checks in this order: `journalctl -u cv-server --since -24h | grep -E 'dashboard scan completed|funnel staleness read failed'`. `new_jobs>0` on the newest scan line means the funnel is fresh and the page was a latency page; a `funnel staleness read failed` line in the same window names the fallback scan (the request line next to it says `status=200` even when the client got no answer). While a fallback scan runs (up to 180s) every other store read of cv-server queues behind it and `/health` answers 503 (87s on 2026-12-13 21:22; 106 of 154 probes between 01:09 and 01:17 on 2026-12-14). The upstream defect, a failed window read escalating to a request-path full scan, is queued in `docs/todo/upstream.md`. Evidence: [the 2026-12-13 task report](../status/tasks/2026-12-13_22-40_task-000001a263f697cb7250937f420900000000.md).
- **Pipeline-store health check (2026-09-02, pairs with the bump; SHAPE MIGRATED 2026-09-17)**: Gatus "CV Pipeline Store Health" hits `/health` (unauthenticated, GeneralRateLimit only) and body-asserts the SQLite funnel store's check — since the go-health rich-format migration (deployed `ed8b92f`, the 2026-09-15 defense-portal bundle), `/health` returns 40 per-component checks keyed by fully-qualified Go type (`typetostring.GetType`) with compact `{"status":"..."}` values, so the anchored pattern is `pat(*eventstore.PipelineStore":{"status":"pass"*)` — NO leading quote before `eventstore` (the key's quote sits at `github.com/...`; a quoted short-suffix pattern can NEVER match — live-verified against the served body 2026-09-17). The `database` check is the optional libsql analytics DB — DISABLED (a benign "not configured" warn) until 2026-11-29, now ENABLED against the local file `/var/lib/cv/data/analytics.db` (`database.url` in cv.nix; a real sqlite connection check, so a fail there is a genuine defect). GraphRAG is likewise enabled since 2026-11-29 (`graphrag.enabled = true`, offline hash embedder, index built on demand via POST `/api/graphrag/index` — an empty index is not a health failure). "warn"/"fail"/absent all fail the pat, and in-memory-backend degradation also fails: production is sqlite by config, so a degraded verdict means the persistence config regressed (the config-validation gap the CV repo flagged). DEPLOY-ORDER: requires a cv input ≥ the go-health migration — older binaries carry the compact legacy key (`"pipeline-store":{"name":"pipeline-store","status":"healthy"}`) and sit permanently red. NOTE: overall `/health` status is `warn` while `ChatService` reports `groq: enabled but api_key empty` (defense-portal chat config, no sops key wired) — no Gatus check pages on the overall status, but it is an owner decision: wire a groq key or disable the provider. NO tmpfiles rule for `/mnt/pool/backups/cv` (removed 2026-09-02 — nofail pool + tmpfiles-setup After=local-fs.target = root-fs shadow dir during DAS outages, the 226 masking class; cv-backup-dir oneshot is the only creator). `pipeline.evaluation.min_day_rate` (EUR/day price floor) is SET to 600 in cv.nix (owner decision 2026-09-03, ratifying the CV repo's proposal — deployed and verified in the rendered config 2026-09-13), see docs/services/cv.md.
- **CI auth for private inputs**: deploy keys ("SystemNix CI (read-only)" on CV + go-cqrs-lite + branching-flow, secrets `NIX_DEPLOY_KEY_CV`/`NIX_DEPLOY_KEY_GO_CQRS_LITE`/`NIX_DEPLOY_KEY_BRANCHING_FLOW`) + ssh-agent step in nix-check.yml AND flake-update.yml (the weekly lock bot — auth ported 2026-09-29; before that the bot failed ALL five weekly runs since 2026-08-31, dying unauthenticated on the first private input); the public go-nix-helpers git+ssh URL is rewritten to HTTPS. **Deploy keys only cover git+ssh ROOT inputs** — 32 private repos ride `github:`-type (api.github.com tarball) lock nodes (root + subtrees pinned by upstream flakes at follows-unreachable depth), which the job-scoped `GITHUB_TOKEN` CANNOT read (repo-scoped; every fetch 404s — CI dark for 120+ runs, root-caused 2026-09-03). The workflows fall back to `NIX_GITHUB_RO_TOKEN` (fine-grained PAT, Contents: Read-only) via nix-installer `access-tokens`; until that secret exists CI stays dark. Local evals work because `~/.config/nix/nix.conf` carries the user's gh OAuth token in `access-tokens` — same fetcher, proof the mechanism works.
- **checks.cv gate disposition (2026-09-25): PASS → stays wired.** First full serialized run on the healed host (post `/run/binfmt` repair): driver builds green, VM test exit 0 in ~93s — server boot, `/health/live`, generated config.yaml, typst content sync, real-PDF export (`%PDF` magic), cv-scan timer + timer-shaped scan-POST live-proven, session-probe timer, pool backup dir self-create + backup landing all verified. Gate placement decision: keep in `nix flake check` (deploy-time verification), NOT pre-commit — a ~90s VM boot is far too heavy for per-commit gating. Re-run evidence procedure: `nix build .#checks.x86_64-linux.cv.driver`, then `<driver>/bin/nixos-test-driver < <driver>/test-script`.

---

## Related

- `docs/services/cvagent.md` — the daily scan+mesh engine whose exports land in this checkout's `data/projects-v2/` (its read-only dashboard at `cvagent.home.lan` reads the same store the export writes)

## Mail-path canary (activated by the next cv-server deploy, 2026-12-26)

`pipeline.mailcheck {enabled=true; interval_seconds=21600;}` is in cv.nix
(carrier f628343e1): the server mails a self-addressed probe through the SAME
transport the applications use and watches it to ARRIVAL in the polled Stalwart
inbox, so the Resend relay outage is observable daily instead of rediscovered
per probe. Surfaces after the switch lands: one `mailcheck:` journal line per
probe (first at boot+30s), the `mailcheck` key on `/api/pipeline/sse-stats`,
and the "CV Mail-Path Canary" Gatus check (hourly, `X-API-Key` from the
existing gatus-env `CV_API_KEY`). The check is RED BY DESIGN until the owner's
Resend-verification leg heals the relay (`delivered:false` is the alert
contract); its `alert` stays deliberately empty under the KNOWN-RED doctrine —
replace it with the page text only after a probe has read `delivered:true`.
Diagnose: `journalctl -u cv-server | grep mailcheck`, postfix `status=` lines,
`dig CNAME send.artmann.tech`. The same restart consumes the cv-be794ef
generation (Oct-26 fail-closed rehydration + the north-star strip).
