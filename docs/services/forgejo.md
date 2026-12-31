# Forgejo — GitHub Mirror Sync Runbook

Self-hosted Forgejo (`https://forgejo.home.lan`, internal `http://localhost:3000`) mirrors every
GitHub repo owned by `LarsArtmann` as **pull mirrors** — a read-only backup with GitHub-outage
immunity for flake inputs. This runbook covers the sync model, reconcile semantics, monitoring,
and break-glass operations. Full audit narrative: `docs/status/archived/2026-09-18_07-43_forgejo-mirror-sync-audit-and-fixes.md`.

## Sync model (who creates what)

| Surface                                                 | Cadence                                                                                                                                                                                                  | What it does                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| ------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `forgejo-github-sync.timer` → `forgejo-mirror-github`   | 1h + boot 5m + every deploy (`deploy.sh` starts it `--no-block`) — hourly since 2026-10-12, was 6h                                                                                                       | Lists `GET /user/repos?visibility=all&affiliation=owner` (owned, public+private+forks) **plus every org** (`/user/orgs` → `/orgs/<org>/repos?type=all`, owner directive 2026-10-02) and creates any MISSING mirror via `POST /repos/migrate` — org repos under same-named forgejo orgs (org create-if-missing, org uid resolved per migrate). Never touches existing mirrors. Fails LOUD if GitHub answers a non-array (rate limit/auth) on ANY listing.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| `forgejo-reconcile-mirrors` (2nd ExecStart, same unit)  | same                                                                                                                                                                                                     | Heals renames, classifies transfers/deletions (below) — owner/name PAIR-keyed across the user + org namespaces (out-of-scope namespaces like `starred` are skipped + counted). Publishes `forgejo_mirror_*` metrics (+ `forgejo_mirror_org_mirrors`). Pending-deletes + known-stale-pairs files switched to pairs 2026-10-02 (known-stale.txt stays flat-named for the mirror-health collector).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| `forgejo-reinterval-mirrors` (3rd ExecStart, same unit) | same                                                                                                                                                                                                     | Converger (2026-10-12): PATCHes every pull mirror's `mirror_interval` to `mirror.DEFAULT_INTERVAL` (2h). The setting applies to NEW mirrors only — the 461 pre-existing mirrors stayed at 8h0m0s until this phase rewrote them (one-shot migration on first post-deploy run, then a no-op of ~470 localhost GETs per hour). Idempotent; PATCH failures warn + count and exit 1 AFTER the full pass (the next hourly run retries).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| `forgejo-avatar-sync` (4th ExecStart, same unit)        | same                                                                                                                                                                                                     | Avatar parity (2026-10-16): converges every ORG avatar to its GitHub original — orgs are created by the mirror phase with NO avatar and wear the default icon otherwise. Byte-compare converge (hash GitHub's avatar vs the bytes at the forgejo `avatar_url`; skip when equal), `POST /orgs/{org}/avatar` (`{"image": base64}` → 204, verified against the deployed swagger v15.0.10). Stateless — a manual UI avatar change is re-converged next run. Failures warn + count, exit 1 after the full pass. Publishes `forgejo_avatar_*` textfile metrics. The USER avatar is deliberately OUT of scope by default (owner decision 2026-10-16: **OIDC > GitHub**) — `oauth2_client.UPDATE_AVATAR` keeps it on the Pocket ID picture claim at SSO login; set `FORGEJO_AVATAR_SYNC_USER=true` to opt the user back into GitHub sync. Fixture-tested in `forgejo-scripts-fixture` (upload payload round-trip, in-sync skip, default-off user, POST-500 warn-then-exit-1). |
| `forgejo-ensure-repos.timer` → `forgejo-ensure-repos`   | COLLAPSED 2026-10-02 (`enable = false`)                                                                                                                                                                  | Was a declarative 2-repo daily belt-and-suspenders (dnsblockd, BuildFlow); redundant since the 2026-09-18 general listing and retired with the org-inclusive extension.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| `forgejo-mirror-starred`                                | manual only                                                                                                                                                                                              | Starred repos into the `starred` org — OUT of reconcile scope (the reconcile namespace whitelist skips it automatically).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| Forgejo internal pull loop                              | `mirror.DEFAULT_INTERVAL` 2h via 30m `cron.update_mirrors` (PULL_LIMIT 150 = 300/h sweep capacity vs ~470 mirrors → an eligible sweep drains well under the 2h interval; oldest-`updated_unix` rotation) | The actual `git fetch` per mirror. **Worst-case content staleness: ~2h** (was 8h before 2026-10-12).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |

Auth: `forgejo-sync.env` (sops template; `FORGEJO_TOKEN` from `forgejo-generate-token.service`,
`GITHUB_TOKEN`, `GITHUB_USER`). The unit runs as `lars` with `ProtectHome=false` (gh CLI fallback auth).

## Reconcile semantics (renames / transfers / deletions)

Forgejo v15 sets `http.followRedirects=false` on pull mirrors (SSRF hardening) and GitHub answers
moved repos with 301 — a rename/transfer FREEZES the mirror silently, and there is **no API to
update a pull mirror's remote address** (verified against the deployed swagger). The reconcile
script probes stale names (mirror exists in Forgejo but not in the GitHub listing) via
`gh api repos/<user>/<name>` redirect-following:

- **Renamed within the account** → stale mirror deleted only when (a) the canonical-named mirror
  already exists, (b) the verdict repeated on the previous run (state file
  `~/.local/state/forgejo-mirror-reconcile/pending-deletes.txt` — two-run confirmation), and
  (c) a final `.mirror == true` re-check. Otherwise: recorded, retried next run.
- **Transferred away** (e.g. `Artmann-Minecraft`) → REPORT ONLY, kept frozen. Owner decision
  pending: delete or re-mirror into a Forgejo org namespace.
- **Upstream deleted** → REPORT ONLY. The Forgejo copy is the **only remaining copy** (32 such
  archives at audit) — never clean these up casually.
- **Probe failure** → `gh api` exit code + owner/name shape check decide (404-JSON bodies on
  stdout are NOT trusted — live bug 2026-09-18, fixed same day). A network blip can
  misclassify as archived for one report-only run; the next run heals.

## Monitoring

- Gatus **"Forgejo Mirror Sync"**: `system_forgejo_mirror_*` (system-health; forgejo's own sync
  queue health — stalled/erroring/scrape errors).
- Gatus **"Forgejo Mirror Reconcile"**: `forgejo_mirror_*` textfile metrics
  (`forgejo_mirror_reconcile.prom`, published by the reconcile script on every COMPLETED run).
  Absent metrics = the unit has never completed a run. Red until the first post-2026-09-18-PM
  deploy's run.
- Unit failure: `forgejo-github-sync` in `system-health` extraMonitoredServices + OnFailure
  (Discord).
- Live counts: `curl -s localhost:9100/metrics | grep forgejo_mirror_` (after first completed run).

## Operational facts

- **First mass migration (private repos): DONE 2026-09-18 09:42–10:09** — 349 repos processed,
  225 mirrors created, 0 failed, 27 min wall. Private coverage went from 2/200+ to full.
- Storage: mirrors live under `/var/lib/forgejo` (root fs, btrbk-snapshotted forever pool-side).
  Size measurement needs the forgejo user (`sudo -u forgejo du -sh /var/lib/forgejo`).
- Transient `pull mirror failed to meet migration URL requirements: migration/cloning from
  'github.com' is not allowed` in the forgejo journal = DNS blip during the per-sync allowlist
  recheck — self-heals, no action.
- `commit-graph.lock` warnings on golangci-lint / DynamicMinecraftNetwork mirrors: stale lock
  files in bare repos; cosmetic. Cleanup: remove
  `/var/lib/forgejo/repositories/lars/<name>.git/objects/info/commit-graph.lock` as forgejo user.
- **Zombie mirror** (repo row `mirror=true` but the mirror record missing): any
  `mirror_interval` PATCH 500s with journal `Failed to get mirror: Mirror does not exist`, and
  `mirror_updated` = `0001-01-01` / `empty: true` (never synced — a migrate that half-failed).
  mirror-github's existence check keeps "re-creating" it in place, so it never heals on its own.
  Fix (proven 2026-10-12 on `lars/nix-international-telephony`): verify upstream EXISTS via
  `gh api repos/<owner>/<name>` and the copy is `empty` (nothing to lose), then DELETE the repo
  and start the sync — mirror-github recreates it with a healthy mirror record at
  `DEFAULT_INTERVAL`. If upstream is deleted, the copy is a frozen archive — do NOT delete.
  (Your interactive `$FORGEJO_TOKEN` probe needs the sudo'd admin token: the env var only exists
  inside the sync unit via EnvironmentFile.)

## Break-glass

- **Force a sync now**: `sudo systemctl start forgejo-github-sync.service` (converged runs take
  minutes; watch `journalctl -u forgejo-github-sync -f`).
- **Stop all mirroring**: `sudo systemctl disable --now forgejo-github-sync.timer` (the Forgejo
  internal 8h pulls continue for existing mirrors — set `mirror.DEFAULT_INTERVAL` or stop forgejo
  to halt those).
- **Delete a wrong mirror**: `curl -X DELETE -H "Authorization: token $FORGEJO_TOKEN"
  http://localhost:3000/api/v1/repos/lars/<name>` (or the web UI). The next sync run recreates it
  only if it still exists on GitHub under the same name.
- **Re-mirror at a new address** (after a rename you want to follow manually): delete the stale
  mirror; the mirror script creates the new-name one on the next run automatically.

## Staged-primary capability (Phase 1, shipped INERT 2026-09-18)

Plan: `docs/planning/2026-09-18_16-44_FORGEJO-PRIMARY-STAGED-FOUNDATION.md`. Everything in this
section exists in code + fixture tests but is dormant until the G1/G2 owner gates deploy it.

### Canonical repos + push mirrors (`services.forgejo.canonicalRepos`)

- Default `[]` — the sync unit's third phase (`forgejo-push-mirror`) is absent entirely.
- A listed repo (native, `mirror == false`) gets a GitHub **push mirror** attached idempotently:
  `interval 8h` + `sync_on_commit` (the interval field is mandatory — the pre-2026-09-18 code
  omitted it and every POST 400'd; the fixture check asserts the payload carries it).
- The script REFUSES repos still marked pull-mirror (a push mirror on a pull mirror is incoherent
  — the next pull clobbers forgejo-side commits). Flip first.
- Auth: the PAT from `forgejo-sync.env` is stored by forgejo as the push remote credential.
- Fleet-migration pilot (2026-10-28, master plan
  `GoReleaser-Wizard/docs/planning/2026-10-12_15-17_forgejo-primary-migration-master-plan.md`):
  `dnsblockd` is listed. Its `.forgejo/workflows/{ci,release}.yml` + `.goreleaser.yaml`
  (gitea_urls → forgejo.home.lan) were pushed to GitHub master FIRST so the full-import flip
  preserves them; after the flip this entry attaches the push mirror via phase 5.

### Release shadow (`forgejo-release-shadow`, shipped 2026-10-28)

Copies a Forgejo release (notes + assets) to the public GitHub twin, keeping GitHub the download
surface for proxy.golang.org / Homebrew / public clones while Forgejo is the release origin.
Called by each canonical repo's Forgejo Actions release workflow (the goreleaser-wizard
`--ci-provider forgejo` template ships the step):

- `GITHUB_TOKEN` empty → exit 0 (shadow is opt-in per runner; a missing
  `RELEASE_SHADOW_GITHUB_TOKEN` user-level Forgejo secret never blocks a release).
- `FORGEJO_TOKEN` is the Forgejo API token (`secrets.GITHUB_TOKEN` inside Forgejo Actions);
  `FORGEJO_TAG` optional (defaults to the repo's latest Forgejo release).
- Idempotent: an existing GitHub release with ≥ the Forgejo asset count is a no-op; a deficient
  one REFUSES (heal manually — silently appending to a half-uploaded release risks duplicates).
- GitHub tag must exist before shadowing (goreleaser pushes the tag to the Forgejo remote only;
  the push mirror forwards it within sync_on_commit latency — or push tags explicitly).
- Fixture-tested in `forgejo-scripts-fixture` (skip/disabled, happy path, already-mirrored,
  deficient, missing-release).

### Branch protection (`forgejo-branch-protect`, shipped 2026-10-28, sync phase 6)

Protects the default branch of every `canonicalRepos` entry (staged-primary plan T22): normal
pushes stay open (`enable_push: true` — the owner is the instance's only writer), while the API
defaults established by the rule block force pushes and branch deletion. Idempotent (skips repos
already listing the default branch), refuses pull mirrors loudly (protection is for primaries;
it converges as repos flip). Runs in the sync unit right after the push-mirror phase under the
same `FORGEJO_CANONICAL_REPOS` env. Fixture-tested in `forgejo-scripts-fixture` (create, already-
protected no-POST, mirror refuse, empty-list no-op).

### Flipping a repo to native (`forgejo-flip@<name>`)

```bash
sudo systemctl start forgejo-flip-check@<name>.service   # dry-run: preconditions + plan
journalctl -u forgejo-flip-check@<name>                  # read the plan
sudo systemctl start forgejo-flip@<name>.service         # EXECUTE (OnFailure paged)
```

What it does: DELETE the disposable mirror → `POST /repos/migrate` with `mirror:false` + FULL
import (issues, PRs, labels, milestones, releases, wiki, LFS) → verify (native flag, default
branch, issue count) → attach the push mirror → verify listed. Refuses: non-mirror repos
(primary data!), pending reconcile verdicts, starred-org repos, repos missing on GitHub.
**Mid-flip failure recovery** (migrate fails after the delete): re-run the flip, or
`forgejo-mirror-github` recreates the mirror — GitHub never lost anything.

**Lossiness of the one-time import** (plan F35): reactions, some review-thread metadata,
cross-repo references, and GitHub-only features (projects, insights) do not transfer. Issue/PR
bodies, comments, labels, milestones, releases, and wiki DO. Reactions/PR-review edge cases are
acceptable for the sovereignty goal; if a repo matters historically, snapshot its GitHub state
before flipping.

### Dead-mirror detection (`forgejo-mirror-health`, 5-min timer)

Detects mirrors whose syncs FAIL persistently (the 12-day redirect-freeze class). Signal:
forgejo's `notice` table — every FAILED pull-mirror sync writes a Type=1 row
(`services/mirror/mirror_pull.go` → `CreateRepositoryNotice`), independent of the TouchMirror
bug that makes `mirror_updated` advance on failures (verified against v15.0.8 source AND live
data: all 385 mirrors incl. the frozen ones carry fresh `mirror_updated`). Known-stale names
(renamed/transferred/upstream-deleted — they 404 forever by design) are subtracted via the
reconcile script's `~/.local/state/forgejo-mirror-reconcile/known-stale.txt` (published atomically
every completed run). Gatus **"Forgejo Dead Mirror Candidates"** fails closed (absent metric =
scrape error = red). Expect ONE red cycle right after the first deploy carrying this batch (the
stale file does not exist until the first reconcile run completes — deploy.sh's post-switch sync
start publishes it within minutes).

**Persistence bar (added 2026-12-01, in tree, deploy pending): the check's first live firing was a false
positive.** The `notice` table records failures only (a successful sync writes nothing), so "fails
persistently" is read as a count. Every mirror syncs every 2h (the re-interval converger's target; all
486 `mirror.interval` rows read 2h on 2026-12-01), so a mirror failing EVERY sync writes 12 notices
per 24h window. A repo is a **dead candidate** only when its failed syncs in the window reach the bar
`WINDOW / SYNC_INTERVAL - 1` (= 11; `FORGEJO_DEAD_WINDOW` and `FORGEJO_MIRROR_SYNC_INTERVAL` override
both — the fixture uses two slots per window). Fewer failures mean syncs succeeded in between: the repo
is a **flaky candidate**, journaled as `flaky candidate: <name> (<n> failed sync(s) in 24h, below the
persistence bar of 11, not known-stale)` and counted in `forgejo_mirror_health_flaky_candidates`
(advisory value, no Gatus condition, written in the same atomic publish as the dead line). Before the
bar ONE failed sync paged for 24h under the text "failing every sync for 24h+": on 2026-12-01 04:45 the
check flagged ten healthy mirrors (httputil, prompt-registry, encore, fluffball, hornbach-productbackbone,
nsfw-classifier, projects-management-automation, taskwarrior at 04:31/05:00; artmann-technologies-design-system,
go-etag at 12:30), each with exactly one `Could not resolve host: github.com` failure from the
emergency-boot morning's DNS gaps, each synced clean at its next slot. Cost of the bar: a truly dead
mirror pages about 22h after its first failure (the window), which is what the alert text always
claimed; transient failures stay visible in the flaky line and the journal. Without a deploy the red
clears by itself as the notices age out of the window (last one at 12:30 on 2026-12-01). Record:
[docs/status/tasks/2026-12-01_20-25_task-000001a22fb5b21d5822b8d5cc4c00000000.md](../status/tasks/2026-12-01_20-25_task-000001a22fb5b21d5822b8d5cc4c00000000.md).

Note: the notices table accumulates one row per failed sync. The 2026-09-18 frozen-mirror flood
(~1.6k rows/day) is GONE — the frozen mirrors were resolved via reconcile and the live census
(2026-10-16, full-table review) reads **102 rows total** (2026-08-17 → today, all Type=1, zero
Type=2). The only ACTIVE generator is `lars/auto-deduplicate`'s PRUNE step ("Failed to prune
mirror repository ... could not read Password ... terminal prompts disabled", ~2.5h cadence since
2026-09-24). ~~the mirror's FETCH/UPDATE itself succeeds and stays fresh~~ **FALSIFIED + ROOT-CAUSED
2026-11-24 (task 000001a20e33, deployed v15.0.10 source + live journal): TWO stacked defects, and the
mirror is SILENTLY STALE, not healthy —**

1. **Trigger:** every sync's `git fetch` dies `fatal: Unable to create '.../auto-deduplicate.git/./objects/info/commit-graphs/commit-graph-chain.lock': File exists` — a STALE commit-graph lock left by an interrupted/concurrent git process on 2026-09-24. That stderr matches `checkRecoverableSyncError` ("Unable to create" + ".lock"), so the code logs "failed to update mirror repository due to broken references → Attempting Prune" (journal-proven every cycle).
2. **Prune-leg credential bug (v15.0.10 `services/mirror/mirror_pull.go`):** since the DB-side encrypted credential store, `remote.origin.url` in the repo config is SANITIZED (no creds); the fetch authenticates via `AddAuthCredentialHelperForRemote` — but `pruneBrokenReferences` runs `git remote prune origin` WITHOUT that helper → `GIT_TERMINAL_PROMPT=0` → "could not read Username for 'https://github.com': terminal prompts disabled" → the notice. Same bug present in current forgejo main (unfixed upstream as of 2026-11-24).
3. **Silent-staleness bug:** when the prune fails, the recoverable branch leaves `err = nil`, so `runSync` falls through and returns SUCCESS (`m.UpdatedUnix = now`, "Successfully updated") — the mirror claims fresh while NO refs were updated. The ~2.5h notices are the only signal; the mirror content is frozen at its 2026-09-24 state.

**FIX (one owner sudo line; agent shells are NNP-sudo-dead and /var/lib/forgejo is forgejo-owned):** `sudo rm /var/lib/forgejo/repositories/lars/auto-deduplicate.git/objects/info/commit-graphs/commit-graph-chain.lock` then the next sync recovers (fetch succeeds, prune never runs — enable_prune=0 unnecessary). Verify: the ~2.5h notice cadence stops within one mirror interval; journal shows a clean `SyncMirrors [repo: <Repository 182:lars/auto-deduplicate>]` cycle without "Attempting Prune". NOTE: `lars/golangci-lint` showed the same commit-graph.lock class 2026-11-24 15:16:59 (its own WriteCommitGraph leg) — if its sync starts failing the same way, same fix (stale lock = leftover of a killed git process, the 2026-10-12 commit-graph storm class). Upstream bug report (prune lacks the credential helper + failed-prune returns success) queued in docs/todo/upstream.md. Original (falsified) reading: "stale remote-tracking refs
accumulate — no data loss". Its e-invoicing twin healed when the reconcile deleted the
renamed-upstream stale mirror 2026-10-11 (`e-invoicing` → `ksef-sandbox` on GitHub; the canonical
mirror now syncs clean). The prune class IS now visible: forgejo-mirror-health publishes
`forgejo_mirror_health_prune_candidates` (Type=1 "Failed to prune mirror repository
(<owner>/<name>) references: ..." rows parsed from the parenthesized path, known-stale-subtracted
like dead candidates — the 2026-10-16 update-notice-only blindness is fixed, 2026-11-22 landed).
The Gatus "Forgejo Dead Mirror Candidates" check anchors the line's PRESENCE — its VALUE is
advisory (the remote-prune-failure class leaves the fetch fresh, no data loss). Admin
UI → Site Administration → Monitor → Notices has a purge; with 102 rows it is cosmetic — the 22
August empty-reason rows + the 08-21 migrate-credential one-off are the purge-safe set.

**forgejo-mirror-health "DB not readable" — red-from-birth, FIXED in-tree 2026-10-16 and deployed
(the live unit file renders the CAP pair, read 2026-12-01):** the unit runs as root but `harden{}` bounded it to `CAP_FOWNER` only; root WITHOUT
`CAP_DAC_READ_SEARCH` cannot traverse forgejo's 0700 StateDirectory, so EVERY 5-min run since
2026-09-18 (ship day, e71362b4) printed "DB not readable" and emitted
`forgejo_mirror_health_scrape_errors 1` — Gatus "Forgejo Dead Mirror Candidates" never had a
green window (the 2026-10-11 02:17 report's "one benign counter" read was this permanent gap,
not the 01:52 family-stop window). Fix: `CapabilityBoundingSet = "CAP_FOWNER
CAP_DAC_READ_SEARCH"` — the same pair as `forgejo-subvol-backup-metrics`; the
capability-grant-audit only governs non-root units (root acquires bounding caps, which is why
the bounding entry alone works here). Post-deploy verify: no "not readable" journal line,
`forgejo_mirror_health_scrape_errors 0`.

### Census (`forgejo-census`)

`sudo systemctl start forgejo-census && journalctl -u forgejo-census` — native-vs-mirror split
per owner (the flip-rollout tracking numbers; census results land here at gate G2).

### Storage (Samsung-TLC subvol — G1 EXECUTED 2026-10-11)

`services.forgejo.dedicatedSubvolume` (true since 2026-09-30) mounts the Samsung-TLC
subvol `hot/forgejo` AT `/var/lib/forgejo` (Set-B: own 8h btrbk leg to
`/mnt/pool/backups/forgejo-subvol`, freshness Gatus `forgejo_subvol_backup_fresh`;
collector body shared with the projects leg — completion is the received subvolume's
`ro=true` flag, never its mtime, and `_incomplete_receives` names an in-flight stream).
Migration runbook: `scripts/migrate-forgejo-subvol.sh` header (prepare → build → finalize →
deploy; abort path included). **Early-deploy safety:** the family condition-gates on the
`.subvol-migrated` marker that `finalize` writes INTO the subvol — a deploy landing before
`finalize` leaves forgejo DOWN (loud, Gatus), never minting fresh state on an empty/stale
subvol. deploy.sh restarts `forgejo-subvol-bootstrap` (is-active-gated, indirect unit) so
bootstrap fixes converge.

**Backup legs (S13 enumeration — single source of truth, 2026-10-27):**

1. **Daily pool zip** 03:32 → `/mnt/pool/backups/forgejo/forgejo-*.zip` (~27G; content
   measured 2026-10-27: repos 96.5%, `forgejo-db.sql` 49M, data 73M — growth driver is
   plain repo content, not LFS/packages). Retention shape (7d×27G ≈ 189G pool) still an
   open owner call.
2. **8h btrbk subvol leg** (Set-B above) → `/mnt/pool/backups/forgejo-subvol`.
3. ~~Weekly stateDir dump~~ — **REMOVED 2026-10-27 (storage-crisis plan S3)**:
   `services.forgejo.dump.enable = false`; it was a redundant third leg hoarding 123G on
   the Samsung (+27G/wk). The 123G `/var/lib/forgejo/dump/*` trash is gated on a green
   restore drill (drill TimeoutStartSec raised 30→60min the same day after an IO-storm
   timeout killed a force-run mid-verification).
4. **Sunday restore drill** (`forgejo-restore-drill.service`, 06:00 Sun; CAP fix
   deployed 2026-10-27 gen-956 — the two consecutive Sunday false-negatives were the
   empty CapabilityBoundingSet, not the backups).

**G1 executed 2026-10-11 01:45–02:07 CEST** (umount → du gate 67G → prepare 71.75G →
finalize: 53,172 entries + 43 sampled checksums verified, rename-only swap → deploy
system-864). Forgejo 15.0.9 lives on the subvol; evidence trail in
`docs/todo/services.md` (G1-window row) + `docs/status/2026-10-11_02-17_*`. Remaining
owner tail: burn-in (≥2 btrbk legs at the 05:40/13:40/21:40 cadence + one full mirror
cycle) → `sudo trash /var/lib/forgejo.qlc-pre-subvol` (reclaims 67G on the QLC). Seed state: LANDED 2026-10-11 07:13 via owner-manual start in a calm window —
`forgejo.20261011T0706` received clean, du-verified **70.41GiB** (attempt 1 at 05:40 was
storm-killed by memory-emergency-guard trip #2663 mid-receive — by-design Zone-6 churn
stop). The stray partial was cleaned 2026-10-11 08:37 (`btrbk clean` deleted
`forgejo.20261011T0540`) — runs exit-0 again from the next slot. Burn-in
2/2 legs COMPLETE (leg 2: 13:40:14 run Finished — 14.7s, 242M, back-filled the cleaned
0540 as a cheap incremental); the qlc shadow was trashed 2026-10-11 18:35 (67G → root
trash on the SAME fs — the QLC space frees only on `trash-empty`). Remaining hardening:
an F24-style RESTORE drill (restore a pool snapshot to scratch + diff). Mtime-based freshness
cannot see content or completeness — two phantom modes live-observed 2026-10-11, see
`docs/status/2026-10-11_06-10_forgejo-backup-verification-phantom-window-seed-storm-kill.md`.
Watch:
forgejo.service MemoryHigh hits during first-boot mirror catch-up (25k in ~minutes,
storm-attributed — re-check calm; watermark audit if sustained).

## Themes / UI (Catppuccin, 2026-09-23)

**Architecture:** delta themes in `modules/nixos/services/_forgejo-themes/` — each file
`@import`s the upstream `theme-forgejo-{dark,light,auto}.css` (STABLE unhashed filenames in the <!-- format:allow -->
package data output; verified v15.0.9) and overrides CSS variables only. `forgejoThemes`
(forgejo.nix) maps filename → source file; tmpfiles `L+` symlinks install into
`/var/lib/forgejo/custom/public/assets/css/` on every activation (forgejo serves custom assets
over built-ins). `ui.DEFAULT_THEME = "catppuccin-auto"`; picker offers catppuccin trio + forgejo
trio (arc-green removed: never shipped in v15, 404'd in the picker).

**Eval-time audit:** every `ui.THEMES` entry must resolve to a backing `theme-<name>.css`
(custom: `forgejoThemes` keys; upstream: the declared `upstreamThemeNames` list) or the
tmpfiles-rules eval throws naming the dead entry; `ui.DEFAULT_THEME` must be listed. Negative
probe (throwaway expr, no tree mutation):

```bash
nix eval --impure --expr 'let f = builtins.getFlake (toString /home/lars/projects/SystemNix);
  lib = f.inputs.nixpkgs.legacyPackages.x86_64-linux.lib;
  sys = f.nixosConfigurations.evo-x2.extendModules { modules = [ {
    services.forgejo.settings.ui.THEMES = lib.mkForce "catppuccin-auto,arc-green"; } ]; };
  in builtins.length sys.config.systemd.tmpfiles.rules'
# → error: forgejo theme audit: ui.THEMES entries with no backing theme-<name>.css: arc-green ...
```

**Auto-theme dark-mode cascade trap (hit live 2026-09-30, fixed same day):** `@media
(prefers-color-scheme: dark)` grants NO cascade priority — document order wins at equal
specificity, so ANY variable the auto delta's LIGHT `:root` block sets that its DARK block does
NOT re-declare shadows upstream's dark-block value in dark mode (live: delta-light's
`--color-body: #f7f8fc` sat after the imported upstream file and beat its `var(--steel-800)`
→ near-white page body under steel-text = the washed-out half-dark look). The explicit
catppuccin-mocha/latte deltas are immune (single override block, no opposing scheme block).
**Rule:** every var added to the auto delta's light block must be re-pinned in its dark block;
verify with the shadowed-set diff (delta-light ∩ upstream-dark − delta-dark must be empty),
not by eye.

**Adding a theme:** drop a delta css in `_forgejo-themes/`, add it to `forgejoThemes`, add the
name to the `ui.THEMES` CSV, deploy. **Package-bump checklist:** re-verify `upstreamThemeNames`
against the new package's `data/public/assets/css/` (upstream renamed theme files → themes
degrade to base + overrides, visible not fatal). Post-deploy smoke (post-deploy-check.sh) pins:
theme asset 200 + `@import`, `data-theme="catppuccin-auto"`, title slogan (`APP_SLOGAN` renders
in every page title), meta description (`"ui.meta"` quoted flat section key: `settings` is
2-level, a 3-level `ui.meta.DESCRIPTION` fails eval). Settings changes restart forgejo via the
unit's preStart interpolation of the generated app.ini (no restartTriggers needed). Users who
saved a personal theme keep it (account preference beats DEFAULT_THEME).

**Phase 2 (owner-gated):** custom logo/favicon via `custom/public/assets/img/logo.svg` +
`favicon.svg` through the same tmpfiles pattern.

---

## Agent Notes (migrated from AGENTS.md 2026-10-01)

Knowledge below moved verbatim from the root AGENTS.md restructure — it is the authoritative deep context for this service.

### Forgejo GitHub Mirror Sync (repo backup mirror, audited + fixed 2026-09-18)

**How the sync works (2 create-only surfaces + forgejo's internal pull loop):** `forgejo-github-sync.timer` (6h + boot 5m) runs `forgejo-mirror-github` (lists GitHub repos — owned + ALL orgs since 2026-10-02, org repos mirrored into same-named forgejo orgs — and creates any MISSING Forgejo pull mirror via `POST /repos/migrate`, never touches existing ones) and `forgejo-reconcile-mirrors` as its second ExecStart (owner/name pair-keyed, org namespaces included, `starred` org out-of-scope); `forgejo-ensure-repos` was COLLAPSED 2026-10-02 (redundant daily declarative list); `forgejo-mirror-starred` mirrors starred repos into the `starred` org (manual). Forgejo itself pulls every mirror every 8h (`mirror.DEFAULT_INTERVAL`) via the 30m `cron.update_mirrors` (PULL/PUSH_LIMIT 50, `ORDER BY updated_unix ASC` rotation). Forgejo is a READ mirror (flake-input GitHub-outage immunity); sync health = `system_forgejo_mirror_*` metrics + Gatus "Forgejo Mirror Sync".

- **Renames/transfers BREAK the mirror silently (forgejo design + fixed by reconcile):** forgejo v15 sets `http.followRedirects=false` on every pull mirror (SSRF hardening, `ModernizePullMirrorConfig`), and GitHub answers renamed/transferred paths with 301 — so the moment a repo moves, its mirror STOPS syncing and freezes. There is NO forgejo API to update a pull mirror's remote address (verified against the deployed `swagger.v1.json` — only `mirror-sync` + push mirrors exist), and the name-keyed mirror script creates a DUPLICATE under the new name while the stale one stays broken. The `forgejo-reconcile-mirrors` oneshot (every 6h after the mirror phase) closes this: stale names (in Forgejo but not in the GitHub listing) are probed via `gh api` redirects — renamed-in-account → stale mirror DELETED only when the canonical-name mirror exists AND the verdict repeats on a second run (state file `~/.local/state/forgejo-mirror-reconcile/pending-deletes.txt`); transferred-away → REPORT ONLY; upstream deleted → REPORT ONLY (the Forgejo copy is the only remaining copy — keep these!). Transient probe failures retry, never classify. Fixture-tested (all 5 branches) via PATH-stubbed gh/curl. Limits: forgejo repo names are assumed == GitHub names (true for everything the scripts created); `starred`-org mirrors are out of scope (owner-name → upstream mapping is ambiguous through dashes).
- **Private repos were NEVER auto-mirrored until 2026-09-18:** the listing endpoint was `GET /users/$USER/repos?type=all` — PUBLIC only (GitHub API limitation; `/user/repos` is required for private). Only the 2 declarative repos (dnsblockd, BuildFlow) of 200+ private repos were covered. Fixed: the listing is now `GET /user/repos?visibility=all&affiliation=owner` (owned, all visibilities, forks included; org/collaborator repos deliberately stay out of scope — every live mirror is LarsArtmann-owned, verified). First post-deploy run migrates ~200 repos at 2-8s each (synchronous migrate API) — `TimeoutStartSec = 2h` on the unit for exactly that; idempotent, converges across timer runs.
- **Push mirrors NEVER worked (18/18 attempts 400) — dead code REMOVED:** the scripts' push-mirror POST omitted the mandatory `interval` field and forgejo's `time.ParseDuration("")` rejected every attempt (`POST .../push_mirrors 400` — the "may already exist" warning was a lie). A push mirror on a PULL mirror is also incoherent (the next pull clobbers forgejo-side commits). If forgejo→GitHub push is ever wanted: re-add the POST WITH `interval: "8h"` and first settle the pull-vs-push clobber design.
- **Live state at audit (2026-09-18): 158 mirrors, 0 renames in flight, 32 upstreams deleted (frozen archives — old Minecraft-plugin era repos; the Forgejo copies are the ONLY remaining copies), 2 transferred to `Artmann-Minecraft` org (DarkBlocks, DialogesWebInterface — frozen + syncing-fails against the redirect; owner decision: delete or re-mirror into a forgejo org).** Transient `SyncMirrors ... pull mirror failed to meet migration URL requirements: migration/cloning from 'github.com' is not allowed` = DNS blip during forgejo's `LookupIP` recheck (external-builtin allowlist can't match an unresolvable host) — self-heals, no action. Two ALIVE mirrors (golangci-lint, DynamicMinecraftNetwork) log a per-sync `commit-graph.lock` warning from a stale lock file in their bare repos — cosmetic, cleanup needs the forgejo user: remove `/var/lib/forgejo/repositories/lars/<name>.git/objects/info/commit-graph.lock`.
- **Continuation hardening (2026-09-18 afternoon, same audit's follow-ups):** (1) mirror-github's GitHub listing now fails LOUD on non-array responses (`jq -e 'type == "array"'` per page) — before, a rate-limited listing made `.[]` yield nothing, `length < 100` broke the loop, and the run "succeeded" with ZERO repos (phantom-green class); (2) the reconcile script PUBLISHES outcome metrics (`forgejo_mirror_{total,stale_names,upstream_deleted_archived,transferred,pending_deletes}`, `forgejo_mirror_reconcile_{scrape_errors,last_run_timestamp}`) directly into the node_exporter textfile dir (sticky 1777, the unit is the ONLY writer of `forgejo_mirror_reconcile.prom` → mktemp+chmod 644+mv needs no CAP_FOWNER; publish is best-effort-warn, `FORGEJO_MIRROR_TEXTFILE_DIR` env override exists for fixture tests) — published ONLY on a completed run, so mid-run death leaves last-good values and the UNIT-state alert owns that failure mode (`forgejo-github-sync` in `system-health.extraMonitoredServices`); (3) Gatus "Forgejo Mirror Reconcile" (registry check on the forgejo entry): absent metrics = no completed run ever = red by design until the first post-ship run; (4) `forgejo-github-sync.service` carries `ioTier.background` + `MemoryMax = 1G` + `startLimitBurst 5/300s` + `serviceOneshotDefaults` (the unit itself only runs curl/jq/gh — migration git clones happen inside forgejo.service's cgroup); (5) deploy.sh STARTS `forgejo-github-sync.service` `--no-block` post-switch (timer-gated — the SERVICE unit is not enabled, only the timer; the indirect-unit `is-enabled` rc=1 trap) so every deploy converges mirrors + reconcile immediately instead of at the next 6h tick, and the first-run mass migration never blocks a deploy. Both scripts fixture-verified end-to-end (PATH-sed-injected stubs — runtimeInputs shadow plain PATH stubs, the DMS lesson): mirror happy-path (existing/new/created/exit 0) + rate-limit (exit 1 with message); reconcile two-run rename delete + archived/transferred classification + prom contents. Residual: `/var/lib/forgejo` size measurement needs the forgejo user (0700 + backup dir unreadable from lars) — measure after the first mass migration to project btrbk root-snapshot growth.
- **Staged-primary Phase 1 SHIPPED INERT (2026-09-18 evening; plan `docs/planning/2026-09-18_16-44_FORGEJO-PRIMARY-STAGED-FOUNDATION.md` §10 addendum has the status table):** `services.forgejo.canonicalRepos` (default `[]` = phase absent) + `forgejo-push-mirror` as sync-unit phase 3 (ALWAYS sends `interval:"8h"` — the missing field that 400'd all 18 historical attempts; refuses repos still `mirror==true`, the pull-vs-push clobber guard); `forgejo-flip-repo` + `forgejo-flip@`/`forgejo-flip-check@` template units (delete disposable mirror → `mirror:false` FULL re-migrate incl. issues/PRs/wiki/LFS → attach push mirror; template units carry the sync env + OnFailure so no secret ever lands on a command line); `forgejo-mirror-health` 5-min collector + Gatus "Forgejo Dead Mirror Candidates". **The plan's dead-mirror heuristic was FALSIFIED before building (source + live-verified): TouchMirror advances `mirror.updated_unix` on FAILED syncs too (v15.0.8 `SyncPullMirror` → `TouchMirror` writes the same column), so ALL mirrors incl. the frozen ones carry fresh `mirror_updated`, and idle-healthy mirrors carry frozen `updated_at` — the pair cannot separate dead from idle. Authoritative per-repo signal: the `notice` TABLE (every failed sync writes a Type=1 `Failed to update mirror repository '<path>.git'` row via `CreateRepositoryNotice`); known-stale names are subtracted via `known-stale.txt`, now persisted atomically by every completed reconcile run.** Fixtures: flake checks `forgejo-scripts-fixture` (stubbed curl/gh/sqlite3, PATH-sed-injected into writeShellApplication wrapper COPIES — the wrapper's own runtimeInputs shadow plain PATH stubs) and `migrate-forgejo-subvol-fixture` (7 guard branches; the checksum-tamper case must preserve size+mtime so rsync quick-check SKIPS the file — a plain tamper is healed by the delta rsync before verification runs). Fixture-authoring traps hit live: never name a capture var `out` in a nix build script (shadows the derivation output path → the final `echo PASS > "$out"` redirects into a garbage filename); the PATH-injection sed must RE-ADD the opening quote it matched; stubs need the store-bash shebang (`/usr/bin/env` is absent in the sandbox). Deploy-order note: expect one red dead-mirror cycle on the first deploy carrying this batch (the stale file appears only after the first reconcile run).

### Forgejo UI/UX (Catppuccin delta themes, 2026-09-23)

**Theme system:** `modules/nixos/services/_forgejo-themes/` holds small DELTA css files that `@import` the upstream `theme-forgejo-{dark,light,auto}.css` (stable unhashed filenames in the package `data` output, v15.0.9-verified) and override variables only; the `forgejoThemes` attrset + tmpfiles `L+` rules install them into `/var/lib/forgejo/custom/public/assets/css/`. `ui.DEFAULT_THEME = "catppuccin-auto"`; arc-green was REMOVED from `ui.THEMES` (never shipped in v15, 404'd in the picker). **Eval-time audit:** every `ui.THEMES` entry must resolve to a backing `theme-<name>.css` (custom = `forgejoThemes` keys; upstream = the `upstreamThemeNames` list, re-verify on package bumps) or the tmpfiles eval throws naming the entry; `ui.DEFAULT_THEME` must be listed. Runbook + negative probe: `docs/services/forgejo.md` "Themes / UI". Settings traps learned en route: `settings` is 2-level ONLY (a 3-level `ui.meta.DESCRIPTION` fails the INI-atom type; use the quoted flat section key `"ui.meta"`); app.ini changes need NO restartTriggers (the generated app.ini store path is interpolated into the unit preStart, so the unit file changes and stc restarts forgejo); `APP_SLOGAN` renders in every page TITLE, `other.SHOW_FOOTER_POWERED_BY=false` kills the footer link, `picture.DISABLE_GRAVATAR=true` stops external avatar fetches. Post-deploy smoke pins the contract (theme asset @import, `data-theme="catppuccin-auto"`, title slogan, meta description). Phase 2 (logo/favicon via `custom/public/assets/img/`) is owner-gated. **Auto-theme dark-mode cascade trap (fixed 2026-09-30): `@media (prefers-color-scheme: dark)` grants NO cascade priority — document order wins at equal specificity, so ANY variable the delta's light `:root` block sets but the delta's dark block does NOT re-declare shadows upstream's dark-block value in dark mode** (live: delta-light's `--color-body: #f7f8fc` sat after the imported upstream file and beat its `var(--steel-800)` → near-white page body under steel-text = the washed-out half-dark look; the explicit mocha/latte deltas are immune — single override block, no opposing scheme block). Rule: every var added to the auto delta's light block must be re-pinned in its dark block; verify with the shadowed-set diff (delta-light ∩ upstream-dark − delta-dark must be empty), not by eye.

- **Forgejo SSH keys** — Forgejo doesn't read NixOS `openssh.authorizedKeys.keys`. Provisioned via admin API (`forgejo-ssh-keys` oneshot).
- **Forgejo `GET /admin/users/{u}/keys` → 405** — Use public `GET /api/v1/users/{u}/keys` for dedup. POST stays on admin path.
- **Commit-signature verification has TWO gates** (found 2026-11-11 on webphone-android, proven by controlled badge flips): the committer email must be an ACTIVATED `email_address` row on the account (provisioning default `lars@local` matches no real git identity), AND the signing key must carry `public_key.verified=1` — a flag NO API or CLI can set (web-UI token challenge only; admin/API-added keys land `verified=0` and the forge skips them). Missing either renders every SSH-signed commit "No known key found for this signature in database". Declarative: `services.forgejo.userEmails` (sqlite INSERT — Forgejo 15's admin email route allows GET/DELETE only, POST 405s) and `services.forgejo.verifiedSigningKeys` (sqlite UPDATE by fingerprint), both converged idempotently by the `forgejo-ssh-keys` oneshot.

---

## G2 pilot flips — EXECUTED 2026-10-16 (eventcatalog-hub + domains)

First two canonical (forgejo-native primary) repos, both flipped live via
`forgejo-flip@<name>` with the dry-run twin first (units were already deployed
inert — no deploy needed to flip):

- **`eventcatalog-hub`** — mirror:false + full import verified (0 issues, 0
  releases, no wiki = zero lossiness exposure), push mirror to GitHub attached
  (8h + sync_on_commit). Local `~/projects/eventcatalog-hub` origin switched to
  `forgejo@evo-x2.home.lan:lars/eventcatalog-hub.git`, GitHub remote kept as
  `github` fallback. CI (`build.yml`) now triggers on REAL forgejo pushes
  (previously mirror-sync events); rehearsal `workflow_dispatch` run returned
  204.
- **`domains`** — owner-ratified in the parallel 06:37 session (canonicalRepos
  landed there); flip executed 2026-10-16 ~07:00. Local origin switched the
  same way.

### Flip bug found + fixed same day: `service: "git"` silently skips issue import

The flip script's migrate payload used `service: "git"` + `issues: true` — the
git service imports GIT DATA ONLY; issue/PR/label/milestone import requires
`service: "github"`. The post-flip verify caught it live on domains (GitHub had
2 open issues, forgejo imported 0 → die BEFORE attaching the push mirror), but
the same miss had already passed VACUOUSLY on eventcatalog-hub (0 open issues —
its CLOSED issues/PR history did NOT import and stays GitHub-only; accepted for
the catalog pipeline repo). Fix: `service: "github"` (all flips in this
deployment are GitHub-sourced). Domains redone cleanly: 1 issue + 1 PR, parity
with GitHub both sides. **Lesson: `open_issues_count` on the GitHub repo API
includes PRs — verify the issue/PR SPLIT, not just the count.**

### `audiblesync` flip — EXECUTED 2026-11-26 07:24 (owner call on the 05:37 question)

`audiblesync` had sat in `canonicalRepos` since 2026-11-15 under a comment that
claimed a flip which never ran: the repo stayed a pull mirror and
`forgejo-push-mirror` (phase 5) refused it on every hourly sync — invisible until
the 2026-11-25 re-interval fix stopped aborting the run before phase 5. Flip
sequence as run: `forgejo-flip-check@audiblesync` dry-run (all preconditions
green) → `forgejo-flip@audiblesync` (12 s): `mirror: false`, `master` + the
dependabot branch at GitHub's SHAs, 4 PRs imported (1 open, 3 closed; the bot
author lands as Ghost), push mirror attached (8h + `sync_on_commit`) → one
hand-triggered `push_mirrors-sync` (no-op push, no error) → local
`~/projects/audiblesync` origin switched to
`forgejo@evo-x2.home.lan:lars/audiblesync.git` in the same command (GitHub kept
as `github`). A sibling session was mid-wave in that clone (unpushed local
commits): the flip imports GitHub, and those commits were descendants of the
imported `master`, so the next push to the new origin fast-forwards Forgejo
and the mirror carries them to GitHub — no split state at any point. Pre-flip
only-on-Forgejo inventory: 0 stars, 1 watcher (the owner), no issues, releases,
topics or Actions state — nothing lost. GitHub Dependabot keeps opening PRs on
the GitHub twin and the mirror keeps closing them (the domains/gogenfilter
post-flip pattern since 2026-10-16; the "Renovate dual-run posture" decision
row owns that question).

### ⚠ GitHub-side push freeze (active for flipped repos)

Once a repo is forgejo-primary, the 8h push-mirror interval makes ANY
GitHub-only push a CLOBBER RISK (the push mirror replaces the GitHub ref with
forgejo's). Both local clones are switched (`origin` = forgejo, `github` =
fallback). **Any OTHER clone (macOS `/Users/larsartmann/...`!) must switch
origin BEFORE its next push** — the parallel session's migration queue tracks
this for domains; the hub needs the same treatment on the Mac.

---

## Code search (bleve repo indexer — enabled 2026-10-16)

`[indexer]` in forgejo.nix: `REPO_INDEXER_ENABLED`, bleve, global code search
across ALL repo types (incl. the ~470 mirrors — v15 `REPO_INDEXER_REPO_TYPES`
default covers mirrors). v15 key names verified against the v15.0 cheat sheet:
INCLUDE/EXCLUDE are comma glob lists, `MAX_FILE_SIZE` is BYTES (512 KiB here),
vendored dirs excluded by default. Aggressive EXCLUDE (minified/maps/svg/fonts/
pb-generated/dist/node_modules) + 512 KiB cap keep the index to source files.

**Placement:** `/mnt/hot/forgejo-index` — plain dir on the Samsung hot toplevel,
deliberately OUTSIDE the forgejo subvol so the 8h btrbk leg never ships
rebuildable derived data and index churn never bloats pool sends; outside QLC
`@` snapshots so churn never pins root bytes. forgejo.service
`RequiresMountsFor` the dir (same NVMe as stateDir — no new failure surface).
First-enable indexing of ~470 repos runs as a background queue; disk is ~595G
free on the Samsung. Index loss = rebuild (derived artifact).

## The CI runner's checkout credentials (2026-12-29)

Host-mode jobs have no credential plumbing of their own, and
`actions/checkout`'s fetch of the internal server URL died with
`could not read Username for 'http://localhost:3000'` on every job of
every repository until 2026-12-29 (with or without the workflow's
run-token input — Forgejo does not wire it into the action in host mode).
The fix is runner-side:

- `forgejo-ci-checkout-token.service` mints, or reuses (scope-marker
  keyed, like the ciview mint), a narrow read-only token of the owner:
  `read:repository`, plus `read:user` only because the validity probe
  (`/api/v1/user/repos`) composes both categories. Staged at
  `/var/lib/forgejo/ci-checkout.token`, 0400 forgejo.
- A `+`-prefixed ExecStartPost delivers it to
  `/run/forge-ci-checkout-token`, 0440 `root:gitea-runner-cache` (the
  ciview deliver idiom: the runner's DynamicUser reads it across
  switch-renumbered uids; a missing file only degrades to the old
  checkout failure, never a dead runner).
- The runner unit registers a git credential helper through `GIT_CONFIG_*`
  env for the two internal forge URLs (`localhost:3000`,
  `127.0.0.1:3000`). Host-mode jobs inherit the unit env, and git inside
  the checkout action consults the helper, which reads the token file per
  checkout — the token is never on an argv or in a unit file.
- The deploy battery re-runs the mint through the ciview-pattern gated
  restart block in `scripts/deploy.sh`; a changed token needs no consumer
  restart (the helper reads the file at every checkout).
- `broadwell`'s runner is NOT covered: its jobs fetch evo-x2's forge over
  the LAN URL, which the helper does not answer. Give it the same shape
  if CI there ever needs checkouts.

Repo-side note: the workflows of the four mirrored repos carry a
`with: token:` line on checkout (inert on the forge, correct on real
GitHub runners). The next friction layer after checkout is repo content:
private GitHub modules in pinned-binary install steps need job-level
auth of their own (2026-12-30 probe: `could not read Username for
'https://github.com'` in pim-sync's gates job).

## Runner warm-cache (2026-10-16)

Host-mode jobs inherit the runner unit's env: `GOMODCACHE`/`GOCACHE`/
`npm_config_cache` → `/mnt/buildcache/ci-runner-cache/*` (the house build-cache
SSD, unsnapshotted). DynamicUser can't own tmpfiles dirs → static group
`gitea-runner-cache` owns them, runner joins via `SupplementaryGroups`;
`RequiresMountsFor /mnt/buildcache/ci-runner-cache` keeps the runner off the
QLC root (loud Gatus, never shadow-dir churn).

## Runner cache cap (2026-11-29)

The tree above had no bound and reached 94.19 GiB in 1,064,551 files on the
220 GiB SSD it shares with the standard Go caches, whose 90% watermark GC
then wipes `go-build`. Composition that day: 70 GiB Go build caches (62 of
them the hub's `ec-hub/gocache-shared`), 16 GiB in nine `run-*` dirs, 6 GiB
modules, 0.6 GiB npm. Owner directive: cap it at about 50 GB and clean it
automatically.

- **Options:** `services.forgejo.runnerCacheTrim`: `limitBytes` (50 GiB),
  `targetBytes` (40 GiB, the floor a trim evicts down to), `minAgeSeconds`
  (86400), `calendar` (06:00 and 18:00).
- **Unit:** `forgejo-runner-evo\x2dx2-cache-trim.service` + timer, root,
  idle IO tier, mount-gated (`RequiresMountsFor` the tree,
  `ConditionPathIsMountPoint /mnt/buildcache`, so a dead automount's shadow
  dir is never "trimmed"). Body and policy: `scripts/ci-runner-cache-trim.sh`
  (fixture `scripts/test-ci-runner-cache-trim.sh`, checks
  `ci-runner-cache-trim-selftest` and `ci-runner-cache-trim-rendered`).
- **Policy:** one metadata walk sizes the tree (each inode once). Over the
  limit, whole units are evicted oldest first until the floor is reached, in
  the order job state (`run-*` dirs) → npm (`_cacache` + `_npx`) → Go build
  cache files (each `<shard>/<id>-a` index entry and `<id>-d` data file on
  its own) → Go module versions (zip + extracted tree) and `cache/vcs`
  clones. Go toolchains stay: a re-download costs ~100 MiB per job that
  needs one. A unit is evictable only when its newest file is at least a
  day old, so the last day of CI output is never touched. Anything the
  classifier does not recognise is counted as `other` and never deleted.
- **In-flight safety:** nothing is deleted while the runner cgroup holds
  more than one process (a job is running); the run logs `deferred` and the
  next tick retries. The same applies in an io-storm window
  (`/proc/pressure/io` `some avg10` ≥ 45): the walk of a million inodes is
  its own IO class and waits for a calm window.
- **Cost:** the walk is metadata-bound on the DRAM-less USB SSD: 30 s warm,
  over 15 min cold under load. That is why it is a timer unit and not a
  deploy or boot unit.
- **Metrics:** `ci-runner-cache.prom` in the textfile collector dir:
  `ci_runner_cache_bytes`, `ci_runner_cache_after_bytes`,
  `ci_runner_cache_over_limit`, `ci_runner_cache_deferred`,
  `ci_runner_cache_evicted_bytes`, `ci_runner_cache_class_bytes{class=…}`,
  `ci_runner_cache_trim_time_seconds`. No Gatus condition rides on them;
  the disk-level "Build Cache Usage" check stays the alert.
- **By hand:** `sudo env CI_CACHE_DRY_RUN=1 CI_CACHE_PLAN_FILE=/tmp/plan
  bash scripts/ci-runner-cache-trim.sh` prints the plan and deletes nothing;
  drop the two variables to apply it. The cap is soft between ticks: a
  burst of hub runs (each leaves 4-5 GiB of state plus build cache) can
  overshoot for up to half a day.
- **Not covered:** `/mnt/buildcache/ec-hub` (the hub's default state root
  for non-CI runs) is outside the tree.

## Hub workflow first-run hardening (2026-10-16)

The hub `build.yml` had NEVER executed on the forgejo host runner (queued
through the outage) — first runs surfaced three migration gaps, all fixed:

- **GitHub Actions secrets do NOT migrate** with the repo (the migrate API
  has no secrets surface). The job's `ls-remote` preflight failed as "mirror
  missing or token cannot read it" — the `lars/go-daemon` mirror EXISTED; the
  job token was the missing piece. Fixed: forgejo CLI
  `admin user generate-access-token --token-name ci-dist-push --scopes
  read:repository,write:repository` (token API needs basic auth; the CLI is
  the path) → repo Actions secrets `GIT_CLONE_TOKEN` + `DIST_PUSH_TOKEN`.
  `EC_LICENSE` deliberately NOT set — its step is fail-open (key-free build,
  banner only).
- **Unit PATH toolchain**: run 96 died at `tar (child): gzip: Cannot exec` —
  the vendored-tarball extraction in build.sh execs gzip, and the unit PATH
  carried only nix/jq/python3. The unit now supplies the full set the
  workflow invokes outside nix shells: nix, jq, python3, go, git, nodejs
  (npm), gzip, gnutar, gcc, curl.
- **Push auth for human clones**: the nix-declared forgejo key ("nix-declared")
  has no private half on this machine — `git push origin` failed
  publickey after the origin flip. Fixed: `id_ed25519.pub` registered as
  forgejo key `lars-evo-x2-id_ed25519` (revocable; UI-equivalent). Probe:
  `ssh -T forgejo@evo-x2.home.lan` (user `forgejo`, NOT `git`).
- **ProtectSystem=strict + warm-cache env (runs 98/99)**: the nixpkgs runner
  module defaults `ProtectSystem=strict` — the unit's mount namespace binds
  the WHOLE hierarchy ro+nosuid, so `mkdir $GOCACHE/00` died EROFS even with
  correct 2770 group perms (EROFS ≠ EACCES is the fingerprint; verify with
  `grep sdb1 /proc/$(systemctl show -p MainPID --value …)/mounts`). Fixed:
  `ReadWritePaths = [ "/mnt/buildcache/ci-runner-cache" ]` — the mount
  gating (`unitConfig.RequiresMountsFor`) was already in place, satisfying
  the /mnt/ ReadWritePaths eval rule. Related tmpfiles gotcha: tmpfiles `d`
  modes ONLY the final path component — the undeclared PARENT
  `ci-runner-cache/` landed root:root 0755 and broke group writes; the
  parent now has its own `d` rule (2770, setgid so children inherit the
  group).

Domain CI note: the domains terraform runs (`Nix checks…`, `Plan/Apply
Changes`) were failing on the same runner INDEPENDENTLY of the hub work
(secrets class, same migrate gap) — owned by the dmarc/terraform session.

## New signals (2026-10-16): sync backlog + auth-failure audit

- `system_forgejo_mirror_sync_stale_count` (system-health-metrics, sqlite):
  mirrors whose last sync ATTEMPT is >4h old (2× the 2h interval). TouchMirror
  advances `updated_unix` on failures too, so this climbs ONLY when the queue
  is not running — the partial-wedge shape the freshest-age `sync_stalled`
  flag cannot see. Gatus "Forgejo Mirror Sync" asserts PRESENCE (a post-boot
  catch-up legitimately reads high); the >20 threshold pages via SigNoz rule
  "Forgejo Mirror Sync Backlog".
- `system_forgejo_auth_failures_24h` (journal walk, `401 Unauthorized|Failed
  authentication`): the SSO-only instance's rejected-auth volume. Baseline
  ~15/day (anonymous git probes from the runner retry ladder); hundreds+ = a
  revoked/rotted token looping (the 2026-10-12 sync-token class — it logged
  thousands/hour with zero pages). Presence in Gatus; >500/24h pages via
  SigNoz rule "Forgejo Auth Failures".
- v15 has NO audit-log subsystem; journald→SigNoz already ingests forgejo's
  log stream — these two metrics make the security-relevant slices PAGEABLE.

## Git-over-SSH fix (2026-10-16)

sshd had `allowUsers = [ primaryUser ]` only — the forgejo user could NEVER
authenticate, so forgejo's managed authorized_keys (forced `forgejo serv key-N`
commands, written by forgejo-ssh-keys) were unreachable. `allowUsers` now
includes `forgejo`; the forced commands expose exactly the git transport. Push
URL shape: `forgejo@evo-x2.home.lan:<owner>/<repo>.git`.

## Actions overview/dashboard — research CLOSED, no native tool exists (2026-10-16)

Research chain complete (source-level, live-probe-backed; full evidence in
`docs/status/2026-10-16_07-05_forgejo-actions-dashboard-research-complete.md`).
Do NOT re-research — the verified facts:

- **2026-12-26: the overview exists, as a viewer beside the forge.** [ciview.md](./ciview.md):
  CI View (github:danielfrg/ciview, Apache-2.0, archived) reads this Forgejo with a
  read-only token of the owner (`forgejo-ciview-token.service`) and shows the workflows
  of every repository whose Actions unit is on, behind `ciview.home.lan`. The native
  gap below stands; the candidates considered and the reason for this one are the last
  section of the runbook.
- **NO native instance-wide Actions overview** — web routes AND API both lack it
  (only repo/org-scoped history; the one cross-repo API query returns
  waiting/running jobs only). No implementing PR anywhere: gitea#31692 +
  #33162 are OPEN proposals (no maintainer work, no linked PRs); Forgejo tracks
  no equivalent request (3 search surfaces). No third-party dashboard tool
  exists (delightful-forgejo + GitHub + web search; Grafana registry
  bot-blocked from CLI). Nobody is building this.
- **No metrics path at either component** — runner has no Prometheus endpoint;
  the server's `/metrics` registers exactly ONE collector codebase-wide
  (`routers/web/web.go:405`) with zero Actions counters. Dead end, do not revisit.
- **Deployed version live-verified 15.0.10** (`GET /api/v1/version`,
  2026-10-16) → the #14843 Actions log-transfer regression IS present
  (retried `UpdateLog(NoMore)` 500s → zombie-reap as failed 10–15 min). Fix =
  v15.0 backport **PR 14856, still open, no milestone** — ride the next 15.0.x
  patch carrying it. Watch row: `docs/todo/services.md`.
- **The DIY feed (if the cohort outgrows bookmarks)**: poll
  `GET /api/v1/repos/{owner}/{repo}/actions/tasks?status=failure&page=&limit=`
  per Actions-enabled repo (exists on v15.0, status enum:
  unknown/waiting/running/success/failure/cancelled/skipped/blocked; LIVE on
  the instance 2026-10-16 ~07:40 — unauthenticated requests 404-mask like any
  private repo, so the scoped read-only token is REQUIRED, confirming the
  prerequisite) into a
  textfile metric — the `system_forgejo_mirror_sync_stale_count` house pattern
  (Gatus presence + SigNoz rule). Prerequisite: the scoped read-only Forgejo
  token `[decision]` row. Org-scope live-queue probe:
  `GET /api/v1/orgs/{org}/actions/runners/jobs` (waiting/running ONLY — a
  "jobs stuck = runner wedged" Gatus check; route live but needs a real ORG —
  `lars` is a user, so org-scope is moot for a single-user instance).
  v17-only workflow-job webhooks are
  the push alternative but pin an LTS-major jump. Swagger note: `/api/swagger`
  (UI) serves 200 while the JSON spec at `/api/swagger.v1.json` 404s on both
  loopback and vhost — cosmetic; the API itself demonstrably works.
- Per-repo Actions tabs + browser bookmarks remain the sufficient answer at the
  current cohort size (eventcatalog-hub + domains, G2-flipped 2026-10-16).

## Go module registry (first publish 2026-10-16)

Publish-only proxy (NOT a pull-through cache — modules not uploaded 404; it
never fetches proxy.golang.org on miss). First module:
`github.com/larsartmann/go-cqrs-lite v1.7.1`.

- **Publish** (v15 contract verified live): `PUT /api/packages/lars/go/upload`
  with the module zip as MULTIPART `file` field (`curl -F "file=@x.zip"` — the
  docs' "zip in the body" phrasing is wrong, a raw body 500s
  "Content-Type isn't multipart/form-data"). Zip source for public modules:
  `https://proxy.golang.org/<module>/@v/<version with / → %2F>.zip` (canonical
  go.dev zip). Same name+version re-upload = 409 (immutable; delete first).
  Subdirectory tags (`watermill/v4.7.0`) are NESTED modules — publish the
  root module path.
- **Consume** (local dev, forgejo-first with graceful fallback):
  `GOPROXY="http://localhost:3000/api/packages/lars/go,https://proxy.golang.org" go build ./...`
  — verified v1.7.1 downloads FROM FORGEJO with sumdb verification intact
  (bytes are proxy.golang.org's). Private modules additionally need
  `GOPRIVATE` + `.netrc` credentials (not yet exercised — no private module
  published yet).
- Expansion path (owner: "one day lars.software"): vanity import meta tags +
  this registry = self-hosted module distribution; blocked only on a public
  ingress story.

## Org-namespace push mirrors (2026-10-17)

Repos canonical on forgejo that belong to a GitHub ORG cannot use the
declarative canonicalRepos path — forgejo-push-mirror (phase 3 of
forgejo-github-sync) hardcodes the remote as `$GITHUB_USER/<name>` and
cannot target an org namespace. `scripts/forgejo-attach-org-push-mirrors.sh`
fills the gap: enumerates an org's repos at RUNTIME (GitHub API + forgejo
API), attaches `interval 8h` + `sync_on_commit` push mirrors idempotently,
refuses pull mirrors, stores the PAT as the push credential (same secret
class as pull migrations). NO repo or org names are hardcoded in the script
— the org is passed as argv and the names come from the APIs — because org
repo names are private and this repo is public.

Live state (2026-10-17): one org onboarded (17 repos, all natively pushed
via git push-to-create, mirrors attached + initial sync verified — GitHub
HEADs equal forgejo HEADs on all 17). Local checkouts for that org live
under `~/projects/games/` with origin = forgejo. The org is deliberately
NOT listed anywhere in this repo's tracked files (name-leak avoidance; the
org name itself appears only in already-leaked history — see the
2026-10-17 status report for the leak inventory). Declarative org-namespace
support in forgejo-github-sync would subsume this script eventually.

## New forgejo-native repo (user namespace) — order matters (2026-10-19)

**Native FIRST, GitHub second.** Reversing the order breaks the repo's
primary-ness: the moment a same-named GitHub repo exists, the hourly
`forgejo-mirror-github` (phase 1) creates a **pull** mirror, the repo becomes
GitHub-primary and read-only on forgejo, and repairing it needs
`forgejo-flip@<name>` (delete + re-import). Nothing enforces the order today —
the 2026-10-19 `company-master-data` setup avoided the trap by reasoning alone
(a near-miss; a reserved-native guard is queued).

Procedure (verified end-to-end 2026-10-19 on `lars/company-master-data`):

1. In the local clone, add the forgejo remote and push-to-create:
   `git remote add origin forgejo@evo-x2.home.lan:lars/<name>.git` then
   `git push origin <branch>`. `repository.ENABLE_PUSH_CREATE_USER=true` plus
   `DEFAULT_PUSH_CREATE_PRIVATE=true` create the repo **private** with no API
   call. The pushed branch becomes the default branch — the
   `repository.DEFAULT_BRANCH = "main"` setting does NOT apply to
   push-to-create (every fleet repo is `master` for this reason).
2. Create the GitHub side: `gh repo create LarsArtmann/<name> --private …`, add
   it as the `github` remote, push.
3. Add the repo name to `forgejo.canonicalRepos` in
   `platforms/nixos/system/configuration.nix`, then deploy. Phase 5 attaches the
   push mirror (`interval 8h` + `sync_on_commit`) idempotently and owns it from
   then on.
4. Verify: `git push origin <branch>`, then poll `git ls-remote github` until
   the ref matches. The 2026-10-19 round-trip propagated in ~12 s via
   `sync_on_commit`; an 8h interval means the timer alone would hide failures
   for hours.

Hand-attaching before a deploy lands (the `company-master-data` fallback):
`POST /api/v1/repos/<owner>/<repo>/push_mirrors` with `remote_address`,
`remote_username`, `remote_password` and `interval` — `interval` is mandatory
(`8h0m0s`), plus `sync_on_commit=true`. Needs the admin token (root-only).

Known gaps (queued in `docs/todo/services.md`):

- No user-namespace equivalent of `scripts/forgejo-attach-org-push-mirrors.sh`;
  a hand attach is a raw API POST today.
- No reserved-native guard in phase 1 (the step-order rule above).
- The push-mirror credential is the sops `GITHUB_TOKEN` (repo scope). A repo
  that gains `.github/workflows/*` gets its mirror pushes rejected for missing
  `workflow` scope — the class that froze `domains` for 96 commits.

## Runner boot ordering-cycle — start job deleted on every boot/switch (2026-10-25/26)

The runner "dying all the time" was a systemd ordering-cycle deadlock, not a
crash: three ordering edges formed a loop and the cycle-breaker deleted the
runner's start job from EVERY boot/switch transaction.

1. runner `After=forgejo.service` (forgejo.nix — deliberate: the
   `forgejo-gen-runner-token` ExecStartPre needs the forgejo API up).
2. forgejo `After=multi-user.target` — injected by `mkDnsGate`
   (lib/default.nix, the 2026-10-18 "application readiness, never a boot
   gate" audit).
3. runner `Before=multi-user.target` — implicit: the nixpkgs module defaults
   `wantedBy = [ "multi-user.target" ]`, and a long-running unit in a
   target's `.wants` is ordered BEFORE that target (multi-user waits for it;
   caddy carries the same edge).

Loop: multi-user/start → runner/start → forgejo/start → multi-user/start.
First boot carrying edge 2 was 2026-10-25 22:23 → runner dead ~11h (journal:
"Job gitea-runner-evo\x2dx2.service/start deleted to break ordering cycle").
Deploy switches hit the same transaction: the restart job lost its START leg
(2026-10-26 20:00:18 gen-953 switch: stop executed, start deleted — runner
left dead; each restart also force-cancelled in-flight CI tasks because the
runner's `shutdown_timeout=0s`).

Fix (2026-10-26, forgejo.nix): `wantedBy = lib.mkForce [ "forgejo.service" ]`
— the family pattern (forgejo-oidc-setup et al.). An explicit `After=` on the
wanted target suppresses the implicit before-edge, so the chain is acyclic:
multi-user → forgejo → runner. Verify after next boot: journal must NOT
contain "deleted to break ordering cycle" for this unit.

### Resolution + class fix (2026-10-26 late evening)

The instance fix went LIVE in gen-954 (22:55) and the same class bit three
more units at that switch (geometrikks, crowdsec-bouncer-register, crowdsec
— chain `geometrikks ← bouncer-register ← crowdsec ← crowdsec-prereq ←
gate After=multi-user`). All four downed units were manually started 23:37
(script-internal sudo; runner poller launched, picked up queued CI tasks
199-201, geometrikks streaming, bouncer converged).

Class fix (owner: "fix it properly"): the root shape — `after =
[ "multi-user.target" ]` on gate builders and hand-rolled post-gate units —
was replaced by `late-applications.target`
(modules/nixos/services/late-applications.nix): the graph's SINGLE
After=multi-user carrier. Migrated units (wantedBy → late-applications,
backward edge dropped): forgejo, gatus, oauth2-proxy, miniflux,
miniflux-oidc-setup (→ wantedBy miniflux.service, family pattern),
browser-history, crowdsec, crowdsec-bouncer-register, geometrikks, searx,
hermes, hermes-github-verify, llama-chat, netbird-evox2-login,
tq-agent-pool (mkForce over upstream), boot-metrics-emit (after → late,
timer-driven). Gate builders mkDnsGate/mkOidcGate no longer emit the edge.

Enforcement: `modules/nixos/services/ordering-cycle-audit.nix` (eval-time:
full-graph cycle detection with implicit target-membership edges +
suppression modeling, plus a boot-blocker reachability check) with
negative-test legs (`scripts/negative-test-lints.sh` group
`orderingcycle`) and a runtime tripwire (post-deploy-check §21: journal
grep for `deleted to break ordering cycle` + runner-activity canary).
Full doctrine: docs/agents/systemd.md → "Boot critical-path discipline".
Deploy status: **LIVE in gen-955 (07:09 2026-10-27)** after a 4h weather
window (parallel test-suite IO storm + a full root fs unblocked by a 5.5G
trash purge); post-switch: zero cycle deletions, late-applications.target
active with all 14 members, runner alive through the switch. The instance
fix has been live since gen-954 with the runner draining CI since 23:37.
Boot-time verify still pending (next reboot must show zero cycle deletions
and a runner pulled via forgejo.service.wants).

## Runner stop classes — the FOURTH one is mount-stop propagation (2026-11-03)

An INACTIVE runner has four distinct causes. Diagnose by journal timestamp
order, never by the smoke line's prose (that line used to _assert_ a cause,
"deleted by a cycle breaker", and it misrouted the first responder of the
2026-11-03 incident):

| # | Class                      | Signature                                                                                                                     |
| - | -------------------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| 1 | Ordering cycle             | `journalctl \| grep 'deleted to break ordering cycle'` > 0 in the window                                                      |
| 2 | Crash loop                 | `start-limit-hit` on `gitea-runner-*`, non-zero exit codes                                                                    |
| 3 | Manual/ensure-driven stop  | someone ran `systemctl stop`; journal shows no peer unit                                                                      |
| 4 | **Mount-stop propagation** | `mnt-buildcache.mount: Deactivated successfully` immediately followed by `Stopping Gitea Actions Runner` (7 ms on 2026-11-03) |

**Class 4 mechanism (2026-11-03, 21:11:01):** the runner carries
`RequiresMountsFor=/mnt/buildcache/ci-runner-cache` (see "Runner warm-cache"
above — that gate is correct and stays), which compiles to
`Requires=mnt-buildcache.mount` + `After=`. `buildcache-usb-recovery` is fired
by deploy.sh after EVERY switch and used to stop that mount unconditionally,
so any deploy TERMed the runner through stop propagation even with a perfectly
healthy mount. Recovery fell to the 5-minute `gitea-runner-ensure` timer
(72 s dark CI), and the post-deploy smoke sampled that gap:

```
21:11:01.895  Starting Recover buildcache mount after USB hotplug   (sudo TTY pts/42 = deploy.sh)
21:11:01.913  mnt-buildcache.automount: Deactivated successfully
21:11:01.915  mnt-buildcache.mount: Deactivated successfully
21:11:01.920  Stopping Gitea Actions Runner...
21:11:01.944  gitea-runner: Deactivated successfully
21:11:01.958  automount re-armed, /mnt/buildcache remounted from /dev/sdb1
21:12:13      gitea-runner-ensure: not active — clearing start-limit, starting (no-block)
```

**Fix (committed 2026-11-03, deploy pending):** the recovery script gained a
step-0 healthy fast path (`buildcache healthy (/mnt/buildcache) - no
teardown`) and `converge_consumers()`, and the runner is registered in
`services.buildcache.recoveryRestartUnits` from `forgejo.nix` (where the unit
lives) so a _real_ remount brings it straight back instead of leaving the
ensure timer to cover. An eval gate rejects any future buildcache-bound daemon
that is not registered. Full doctrine: `docs/agents/storage.md` → "A recovery
unit fired on EVERY deploy must be a no-op when healthy".

**Verifying a deploy no longer trips it:** the runner must keep the SAME PID
across the switch (`pgrep -f act_runner` before/after) and
`journalctl -u buildcache-usb-recovery --since -10min` must show
`buildcache healthy (/mnt/buildcache) - no teardown` instead of a mount stop.

## GitHub transport retry + offline breaker (2026-12-04, `ba563c3f8`)

`forgejo-github-sync` and `forgejo-back-pull` used to die with curl's exit
code on ONE name-resolution or TLS blip (exit 6 and 35 in the unit journal;
dnsblockd's DoT forwarder dials time out in bursts — measured 12-02: 40
bursts, the ten longest 106 s to 701 s). Every later phase was skipped and
OnFailure paged for a hiccup.

| Piece                     | Where                                             | Behaviour                                                                                                                                                                                                                                                                |
| ------------------------- | ------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `net_retry <what> <cmd>…` | `netRetryPrelude` in `_forgejo-scripts.nix`       | 5 attempts (`FORGEJO_NET_TRIES`), pause 5 s doubling to 60 s (`FORGEJO_NET_BACKOFF`), 75 s span. Exit 0 = answer, 22 = final (never retried), 1 = transport failure after the last attempt                                                                               |
| `net_attempt`             | same                                              | Only `git …` / `timeout N git …` are classified: exit 128 whose stderr names no transport reason (login refused, repo gone) becomes 22; a `timeout` kill (124) stays retryable                                                                                           |
| `gh_fetch <url>`          | `ghFetchPrelude`                                  | GitHub API GET on `net_retry`; used by all nine listing calls (mirror-github ×3, reconcile ×3, avatar-sync ×2, mirror-starred ×1)                                                                                                                                        |
| Offline breaker           | `net_retry`                                       | After one call spends its whole backoff, every later call of that run gets ONE attempt; the first success ends it. State lives in a temp FILE: every caller runs `net_retry` inside `$(…)`, so a shell variable was always lost (caught by the `bp-breaker` fixture leg) |
| WAN gate                  | `forgejo-*-wait-wan` (`ExecStartPre`, `+` prefix) | Polls `https://api.github.com/` every 5 s for up to 900 s; any HTTP status counts as reachable; one closing line on exit 1                                                                                                                                               |
| Unit ceilings             | `forgejo.nix`                                     | sync `TimeoutStartSec=2h`, back-pull `30min`; `gate-timeout-audit` knows the `-wait-wan` class (floor 18 min)                                                                                                                                                            |

**What a retry can and cannot do.** The 75 s span rides out blips, not the
measured multi-minute bursts. A burst longer than that still fails the run,
now with ONE named line (`Error: GitHub API GET … failed 5 time(s) (exit 6) —
later calls in this run get one attempt`) instead of a bare exit code, and
back-pull stops spending 75 s per repo (44 × 75 s outran its ceiling).

**Reading the journal:** `journalctl -u forgejo-github-sync --since -1d |
grep -E 'GitHub reachable|retry [0-9]+/|offline since|later calls'`. Healthy
= `forgejo-github-sync: GitHub reachable (HTTP 200` then no retry lines. A
`retry 1/4` line followed by a green run is the retry working. A `later
calls` line means a burst outlasted the span: the root cause is dnsblockd,
not forgejo.

**Knobs for a manual run:** `sudo systemd-run --wait -p Environment=FORGEJO_NET_TRIES=9 …`
is not wired; the env names exist for the fixture legs. Change the defaults
in the prelude and rebuild the fixture.

**Build traps met here (cost one failed build):** `writeShellApplication`
runs shellcheck with optional checks on, so SC2329 ("function is never
invoked") fails the build — a function passed only as an argument counts as
unused; and a unit wrapper's PATH is runtimeInputs + coreutils, no grep/awk
(the fixture sandbox has both and hides it). Build the script derivation
FIRST (`nix build .#checks.x86_64-linux.forgejo-scripts-fixture`), then
write harnesses.

Fixture legs (`forgejo-scripts-fixture`): `bp-netretry`, `bp-netexhaust`,
`bp-ls-fail`, `bp-breaker`, `mirror-netretry`, `mirror-netexhaust`,
`mirror-netanswer`, `wan-ok`, `wan-flaky`, `wan-dead`, `wan-404`. Negative
legs: `CASES=gatetimeout bash scripts/negative-test-lints.sh` (wan-floor,
dns-floor, comment-control).

Open: breaker reset after a success and a `timeout`-killed git call have no
dedicated leg; the reconcile stale probe (`gh api`) still cannot separate
404 from a transport blip (blip = one report-only run).

### Reliability posture (2026-11-24 "make it more reliable" wave)

The availability model is convergence, not redundancy: ONE runner unit on
evo-x2 (labels `[native]`, capacity 2), no second runner for `native` on any
host — "at least 1 available" has a single point of failure by design. (A
second runner exists since 2026-12-16, on broadwell: label `broadwell`,
capacity 1, opt-in per workflow with `runs-on: broadwell`, a step to take
load off this host; it is no redundancy for `native`.
[broadwell.md](broadwell.md), "The runner".) Three layers bound the dark
windows:

| Layer                                                                                                          | Covers                                                             | Worst-case gap |
| -------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------ | -------------- |
| `Restart=always` + `RestartSec=5s` (mkForce over the v13 module's plain on-failure, forgejo.nix serviceConfig) | In-place deaths incl. clean exit (on-failure missed exit-0 deaths) | ~5 s           |
| `forgejo-runner-ensure` timer, 1-min cadence (was 5 min)                                                       | Manual/stop-propagated stops (Restart NEVER fires for those)       | ~75 s          |
| `recoveryRestartUnits` buildcache row                                                                          | Real remounts (converged inside the recovery run itself)           | same-run       |

Job survival across restarts: `runner.shutdown_timeout=60s` (was `0s`) lets
short tasks finish on a restart SIGTERM instead of being force-cancelled;
`TimeoutStopSec=120s` outlives the drain so the graceful wait is never cut to
SIGKILL. Long host-mode nix builds still die at a switch stop — a bigger
drain would stall every deploy, retries belong at the CI level. By-design
dark windows that remain: the per-switch restart inside every switch
transaction (~3 min live, gen-1029 23:38:29→23:41:48) and the boot-time
`After=forgejo.service` ordering (the token ExecStartPre needs the forgejo
API). Deliberate downtime still = MASK the unit — the 1-min ensure
deliberately does not fight a mask (each tick's start fails loudly in the
journal; a plain `stop` gets re-converged within ~1 min).

## Token-API & Actions semantics (setup-forgejo classes, 2026-10-11/12)

Facts pinned from the 03:46/05:05/05-37 sessions (source + journal verified), so
the next script or workflow edit does not re-derive them against the service:

- **v15 token-API auth semantics:** `routers/api/v1/permissions/req_basic_or_rev_proxy_auth.go`
  requires `ctx.Authentication().IsPasswordAuthentication()` on the token routes
  (`POST`/`DELETE` `/users/{u}/tokens`). A PAT authenticates as TOKEN auth whether
  sent as `Authorization: token …` header OR as the basic-auth password → both 401
  "auth method not allowed". GET with token header is fine (id resolution worked
  live). **No token can ever revoke a token in v15.**
- **Revoke-via-sqlite is the only leak-free revoke primitive:** `forgejo admin user`
  has no token-delete subcommand and `generate-access-token` rejects duplicate
  names (`cmd/admin_user_generate_access_token.go`). Pattern: python3-stdlib
  sqlite delete scoped by `uid`+`name` (parameterized, rowcount reported,
  loud-fail), plus the API cross-check `WHILE THE SETUP TOKEN STILL LIVES` —
  never authenticate the cleanup's cross-check with the token it just deleted
  (the 05:17 run 401'd exactly that way; sqlite rowcount + revoke-time cross-check
  now carry the guarantee).
- **`forgejo.db` vs `gitea.db` fossil:** the live DB is
  `/var/lib/forgejo/data/forgejo.db` (rendered app.ini `_forgejo-scripts.nix`,
  `system-health.nix` all agree). A stale `gitea.db` fossil sat in the same dir
  with real tables — a sqlite DELETE against it reports rowcount 0 as success.
  Never hardcode the DB path: parse it from the rendered app.ini.
- **Runner label name-vs-schema semantics:** forgejo-runner label syntax is
  `name:schema` (`native:host`); the daemon declares **NAMES ONLY** (`Declare(ls.Names())`),
  and v15 task assignment matches `runs-on` via `ItRunsOn` — an **exact-string set
  comparison**. `runs-on: native:host` matches no declared name → silent queue
  forever. Workflows must use `runs-on: native` (declared NAME).
- **`on: push` fires on mirror sync:** a Forgejo pull-mirror sync generates a push
  event (run #3 ran concurrent with the sync, 13 min apart). Expect auto-dispatch
  of any push-triggered workflow after every mirror update.
- **Branch payload shape:** Forgejo's `GET /repos/{o}/{r}/branches/{b}` returns
  `commit.id` — NOT GitHub's `commit.sha` (a `.sha`-only jq extracts nothing from
  a 200 OK → the class-7 "mirror behind" false negative; the script now
  loud-fails on an empty sha after a 200).
- **Workflow cron schedules are UTC (server time):** `23 3 * * *` fires 05:23
  CEST here. Scheduled runs log `head commit is missing in event payload` when
  creating commit statuses — characteristic, not a fault.
- **`nixpkgs` in the workflow rides the SYSTEM flake registry** (`nix shell
  nixpkgs#…` resolves via the host's registry to a local store path — host-state
  dependency, NOT pinned by the workflow). Runner unit PATH carries
  git/nix/jq/python3/node/curl/wget; trusted-users covers the DynamicUser runner.
