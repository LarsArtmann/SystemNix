# architecture-catalog (Federated EventCatalog Hub)

`catalog.home.lan` — a license-free, zero-runtime-daemon EventCatalog of
every service's events/commands/services, built by CI and served as a static
tree. Upstream hub repo: `github.com/LarsArtmann/eventcatalog-hub` (mirrored
at `forgejo.home.lan/lars/eventcatalog-hub`). Module:
`modules/nixos/services/architecture-catalog.nix`
(`services.architecture-catalog`). Plan:
`docs/planning/archived/2026-09-22_23-27_EVENTCATALOG-FEDERATION-HUB.md`; execution
record: `docs/status/2026-09-23_13-26_eventcatalog-hub-session3-t5-t13-executed.md`.

## Architecture (owner-decided Option B — license-free)

| Piece        | Value                                                                                                                                                                                                                                                                       |
| ------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| UI           | `https://catalog.home.lan` — Layer 2 `protected` STATIC vHost (oauth2-proxy for external, LAN bypass, `file_server`; no port, no daemon)                                                                                                                                    |
| Serving root | `/var/lib/architecture-catalog/current` — RELATIVE symlink into `generations/<timestamp>` (keep 3), all files `a+rX` for Caddy                                                                                                                                              |
| Sync         | `architecture-catalog-sync.service` (oneshot) + hourly `Persistent` timer — depth-1 clone of `lars/eventcatalog-hub-dist`'s `dist` branch (the `lars/eventcatalog-hub` Forgejo repo is a read-only GitHub pull-mirror and cannot carry the dist — run-38 lesson 2026-10-11) |
| Freshness    | `architecture-catalog-metrics` (5-min textfile collector) → `architecture_catalog_*` gauges                                                                                                                                                                                 |
| Monitoring   | Gatus "Architecture Catalog" (+ llms.txt, silent) + "Architecture Catalog Freshness"; `architecture-catalog-sync` in system-health                                                                                                                                          |
| Backup       | none — fully rebuildable from the `dist` branch                                                                                                                                                                                                                             |
| AI surface   | `/llms.txt` + `/llms-full.txt` (200-verified 2026-10-12); raw schemas live under `/schemas/<kind>/…` (plain files, no dir index — `/schemas.txt` does NOT exist; runbook claimed it until 2026-10-12. MCP server is Scale-license gated — deliberately not wired)           |

Data flow: each source repo's Go binary exports an EventCatalog tree
(bank-sync: `bank-sync catalog --format eventcatalog`; cqrs-htmx:
`examples/catalog-demo -eventcatalog … -export-only`; go-cqrs-lite:
`example/mesh-demo export -domain orders|billing -skip-bootstrap`) → hub CI (Forgejo
Actions, nightly 03:23 UTC = 05:23 CEST (cron `23 3 * * *` is TZ-less UTC — corrected 2026-10-12 from the run-38-era prose) + push-triggered) union-merges sources, lints, builds
`dist/`, pushes the `dist` branch of `lars/eventcatalog-hub-dist` (dedicated plain repo — the hub repo is a read-only mirror) → the sync unit pulls it hourly, gates on
`index.html`, atomically swaps `current`, prunes to 3 generations. Boot ordering
(2026-10-17): after/wants `caddy.service` + `forgejo.service` (the clone goes over
HTTPS through Caddy) on top of the mkDnsGate DNS wait, plus a bounded 120s fail-open
`/dev/tcp` wait for `${host} port 443` — the 2026-10-17 18:14 boot had DNS ready but
Caddy 7s from binding and the sync died into start-limit noise.

**Platform inventory leg (owner directive 2026-10-17: EVERYTHING in
catalog.home.lan + known deployment locations, zero included):** SystemNix
`scripts/catalog-inventory.sh` (flake app `catalog-inventory`; `--self-test`
fixtures the jq union — `checks.catalog-inventory-selftest`) evals the
union of `services.catalog` + `services.integration` across
evo-x2/rpi3-dns/Lars-MacBook-Air into `inventory.json` (74 services /
66 deployments / 9 zero-deploy at introduction), committed to the hub by
`scripts/generate-inventory.sh` (LOCAL regeneration — CI never evals
SystemNix, private flake inputs). Regeneration is AUTOMATED
(2026-10-17): the `catalog-inventory-sync` HOURLY timer (module
`modules/nixos/services/catalog-inventory-sync.nix`, :47 + 15min jitter,
niced/idle-IO, `CATALOG_INVENTORY_REQUIRE_ALL_HOSTS=1` so a failed host
eval aborts instead of shrinking the union) rewrites `inventory.json` in
the hub checkout — the write path NO-OPS on content-identical exports
while the committed stamp is <24h old (hourly cadence without 24
no-op commits/day); the hub's auto-commit daemon commits it, and the owner
push carries it into CI. Hub-side staleness gate
(`scripts/check-inventory-staleness.sh`, WARN at 14d) rides both
build.sh and CI. Hub CI renders the committed file
(`render-inventory.py`, merged LAST — first-source-wins bodies, deployment
badges union through merge.py: green chip per host, orange "not deployed"
at zero). Adding a SystemNix service + one regeneration = it appears on
catalog.home.lan; no hub-side hand edits. Verified end-to-end locally
2026-10-17: full EC build 602 pages, chips render in dist HTML.

## Go-live checklist (owner steps, in order)

0. Deploy the SystemNix generation carrying the runner PATH fix (nix, jq,
   python3 on `gitea-runner-evo-x2` — forgejo.nix). The hub workflow parses
   sources.json with `jq`, runs `merge.py` with `python3`, and shells go via
   `nix shell nixpkgs#go_1_27`; without the PATH fix the first CI run fails
   at `jq` (command not found). **DONE 2026-09-30 (system-810).**
1. forgejo must be UP first (2026-10-07 live-verified prereq): the
   Samsung-subvol G1 finalize must have landed — until it does,
   `forgejo.service` (and the whole family) condition-skips on the missing
   `.subvol-migrated` marker and everything 502s. Owner:
   `sudo ./scripts/migrate-forgejo-subvol.sh finalize` (+ `nix run .#deploy`),
   then probe `https://forgejo.home.lan` answers. Open rows:
   `docs/todo/services.md` G1 entries. **DONE 2026-10-11 01:57.**
2. `sudo bash ~/projects/eventcatalog-hub/scripts/setup-forgejo.sh` — mints
   the read-scoped `GIT_CLONE_TOKEN`, creates the hub pull mirror, enables
   Actions, mirror-syncs source repos, dispatches the first run, and stores
   the SERVING-side sync token at
   `/var/lib/forgejo/.eventcatalog-hub-setup/sync-token` (root-only 0600).
   Re-runnable: it rotates the CI + sync tokens instead of failing on the
   unique token-name constraint. **DONE 2026-10-11 ~03:15 (3rd run green);
   CI live — run 51 published `dist` to `lars/eventcatalog-hub-dist`
   (2026-10-11).**
3. Watch `https://forgejo.home.lan/lars/eventcatalog-hub/actions` — expect
   green + a `dist` branch. First-run watch-list: nix-daemon reachability
   for the DynamicUser runner, `npm` resolving inside the runner PATH
   (nodejs rides it), job-token git-push (PUSH_TOKEN fallback documented in
   the workflow). **DONE 2026-10-11 (run 38 fully green at 173 pages; run
   51 published `dist` to `lars/eventcatalog-hub-dist` after the
   mirror-rejection fix, hub c00a61a).**
4. Paste the sync token (read from the root-only file, never printed):
   ```
   SOPS_AGE_KEY=$(sudo cat /etc/ssh/ssh_host_ed25519_key | ssh-to-age -private-key) sops platforms/nixos/secrets/architecture-catalog.yaml
   ```
   — CRITICAL SHAPE (2026-10-12 lesson, 3-deploy odyssey): the yaml's key
   is the LOWERCASE secret name `architecture_catalog_sync_token`, and its
   VALUE must be the WHOLE env line `ARCHITECTURE_CATALOG_SYNC_TOKEN=<token>`
   (prefix included) — sops-nix renders the value verbatim as the unit's
   EnvironmentFile, so a bare token or a second uppercase key both ship a
   file systemd cannot parse. Read the token via
   `sudo cat /var/lib/forgejo/.eventcatalog-hub-setup/sync-token`.
   **DONE 2026-10-12 (owner paste; the 03:15 sync token was still valid).
   Re-done 2026-10-12 evening (agent paste, owner-authorized): the setup
   script's 3 runs that day had rotated the token out from under the
   deployed secret (serving frozen at the 03:26 build; converged 23:20).**
   **EVERY future `setup-forgejo.sh` run re-rotates the sync token** — after
   any re-run, re-paste the new value into the sops yaml + deploy, or serving
   401s again (the 2026-10-12 orphan class; root-cause follow-up hub-side:
   rotate-only-when-missing). Script-level semantics it relies on (v15
   token routes reject token-authed POST/DELETE — revoke is sqlite-only;
   branch payloads use `commit.id`; cron is UTC): see
   `docs/services/forgejo.md` → "Token-API & Actions semantics".
5. `nix run .#deploy` (the module + DNS + smoke §15 are already in-tree),
   then `nix run .#post-deploy-check` — §15 stops warning once
   `/var/lib/architecture-catalog/current/index.html` exists. **DONE
   2026-10-12 (system-872 smoke: vHost 200 + EventCatalog title marker +
   `fresh=1`; §15 passes).**
6. Converge immediately instead of waiting for the timer:
   `sudo systemctl start architecture-catalog-sync`, then watch Gatus.
   **DONE 2026-10-12 11:35 — `serving generation 20261012-113522 from
   lars/eventcatalog-hub-dist@dist`; the sync PAT read the dist repo first
   try (the PAT-scope watch-item did not fire); `dist_present 1`,
   `fresh 1`, `scrape_errors 0`.**

## PLACEHOLDER-inert pre-go-live behavior (by design — HISTORICAL, go-live completed 2026-10-12)

Until step 3 lands a real token, the sync unit exits 0 with a journal WARN
(skip, never a crash loop), `architecture_catalog_dist_present 0` /
`fresh 0` report honest absence, and the Gatus checks stay RED as the
standing not-live-yet signal (discordsync-Turso doctrine — do not silence
them). The vHost serves 404s meanwhile (no `current` symlink).

## Freshness semantics

The CI writes `build-stamp.json` (`builtAt`) into `dist/`. The collector
derives `architecture_catalog_stamp_age_seconds` and flips
`architecture_catalog_fresh` at `freshMaxAgeHours` (36h default). Budget
arithmetic (stamped 2026-10-12 from live config): nightly cron fires 03:23
UTC; GitHub→Forgejo pull mirrors sync every 2h (`forgejo.nix`
`mirror.DEFAULT_INTERVAL = "2h"` — the hub scripts' "6h" comments are
stale); the serving sync pulls hourly. Worst-case end-to-end staleness ≈ 27h
(≤2h mirror + ≤24h to next nightly + ≤1h sync). A FULLY missed nightly
breaches the budget (48h build gap → ~12h of red until the next nightly —
"absorbs one missed nightly" was optimistic; push builds usually cover the
gap first). Fail-closed: a scrape
failure emits ONLY `architecture_catalog_scrape_errors 1` so the anchored
Gatus pats go red instead of phantom-greening on a frozen textfile. Dist
present but stamp unreadable = scrape error (unexpected tree). "Freshness"
pages when EITHER the hub CI stopped building OR the sync stopped pulling
while the last-good generation keeps serving — the alert text names both
debug targets.

CI-leg forensics (2026-11-03 outage lesson): the forgejo journal retains
only ~1 day, so journal-only diagnosis goes blind within a day of onset —
diagnose the build leg with the hub repo's `scripts/ci-log.sh` (`--list`,
`--steps <run>`, `<run>`; reads the root forgejo action DB,
self-elevates). The 2026-10-28→11-03 outage (served stamp frozen at
6.7 days, sync leg green every hour) was the hub's
`check-package-lock-sync` gate killing every CI build ~18s in on a
package.json bump without a lock regen — the 5th landmine recurrence;
fixed hub-side 2026-11-03 (lock regen to core 5.8.0 + a
`.githooks/pre-commit` prevention gate, armed via `core.hooksPath`;
remains owner-push-gated at report time).

The hub's `stale-sources.yml` probe (every 6 h) answers OVERDUE once the
served stamp is too old and dispatches one rebuild per probe. A rebuild
that dies on a late step spends the whole source build first (about 21 min
on this host), so a dead late step costs that much CI every 6 hours until
it is fixed.

**2026-11-26 17:47 to 2026-12-15, 19 days (the second outage of this
shape):** the sync leg ran green every hour, the probe went OVERDUE 74
times through 2026-12-15 01:17, and every build it dispatched died. Two
hub-side causes in sequence, read from the hub's `scripts/ci-log.sh`:

1. 85 build runs (#467 to #602) died within 11-39 s at the hub's
   docs-index gate: a status report
   (`docs/status/2026-11-26_17-15_career-funnel-catalog-truth-and-command-sourcing-status.md`)
   was not named in the hub's `docs/status/README.md`. Cleared by 18:33 on
   2026-12-09.
2. 28 build runs (#603 to #662) built every source and then died at
   `sha256sum: tools/erraudit/erraudit-v0.7.0-src.tgz: No such file or
   directory`. Hub commit `0f14460` (2026-12-09 02:01, an unattributed
   auto-commit) had deleted the vendored erraudit tarball and
   `.buildflow.yml` from the working tree. The actor is not established;
   the hub's `.buildflow.yml` had vanished the same way on 2026-11-14.

The tarball was written back from `0f14460^` on 2026-12-15 04:41 and
matches the pin in `scripts/error-insights.sh` (`f726f946…`). It reached
the hub's `origin` with the owner's pushes that morning (`5db79ca` at
08:10; `83dd69a` at 09:22 also carries `scripts/check-vendored-artifacts.sh`,
a hub guard that fails seconds after checkout when the tarball is missing
or off its pin). Run #668 passed that guard and died at 09:30:44 with
`RUN signal: terminated`: the 08:45 deploy's activation stopped the runner
unit (a switch restarts `forgejo-runner-evo\x2dx2`), and a killed job is
not retried.

**Third cause (run #670, the probe's dispatch at 13:18, the first build on
the fixed tree):** it died at the `crm` export build. The mirror's crm tip
`0e4ad83b` carried placeholder vendor hashes in its `flake.nix`
(`sha256-AAAA…` for the `templ` 0.3.1100 override and for crm's own
modules): `hash mismatch in fixed-output derivation
…templ-0.3.1100-go-modules.drv`. The crm checkout filled both the same
day (`f7f98d4c` at 12:21, `f3393723` at 13:46, on GitHub). CI clones the
Forgejo mirror, which syncs every 2 hours. Run #671 (15:20, after an
owner-approved `scripts/mirror-sync-sources.sh crm` and
`scripts/ci-dispatch.sh build.yml`) got past the hashes and died at crm's
compile error: `internal/httpapi/dashboard_templ.go` was stale against
`dashboard.go` at `f3393723`, and the crm checkout's own tip was
mid-flight as well (27 commits unpushed at 15:27). The hub clones every
source's branch tip. crm's compiling tip (`911047f4`) reached the mirror
at 16:34, and two more host events stopped the next builds: #672 and
#673 hung in the Forgejo preflight because every TLS handshake on
`192.168.1.150:443` hung after Caddy's certificate-maintenance goroutine
panicked at 16:10:27 (restarted with the owner's approval at 17:57:49),
and #674 was killed at 19:11:31 by a deploy's activation: the build-cache
recovery tore a healthy mount down on every activation (its healthy fast
path compared device numbers through a bare `stat` on a by-id symlink;
fixed in `modules/nixos/services/buildcache.nix` the same day, live from
22:22). Run #677 (19:57 to 21:09, 71 minutes under the storm) was the
first green build since #464: 2434 pages, every lint clean, 4 of 12
sources rendered unauditable for error insights (crm, nix-email,
telephony, zlota44). The 22:00 sync served it, and the probe at 01:17
read FRESH.

The post-deploy §15 WARN names the stale leg: every successful sync writes
a generation named for its start time, so a serving generation under 3 h
old proves the sync leg and leaves the hub CI build as the stale one.

## Operations

- **Manual sync:** `sudo systemctl start architecture-catalog-sync` (idempotent;
  a fresh generation every run, pruned to `maxGenerations`).
- **Inventory regeneration:** AUTOMATIC — the `catalog-inventory-sync`
  HOURLY timer (:47 + 15min jitter) rewrites the hub checkout's
  `inventory.json` when content changed (no-op otherwise, ≤1 stamp
  refresh/day) and the hub auto-commit daemon commits it (the owner
  push carries it into CI; agents never push). Manual/immediate:
  `bash ~/projects/eventcatalog-hub/scripts/generate-inventory.sh`
  (`--check` = drift probe, `--self-test` = guard fixtures). A failed
  host eval in the timer is FATAL by design
  (`CATALOG_INVENTORY_REQUIRE_ALL_HOSTS=1`) — the committed union
  never silently shrinks; the unit's `onFailure` fires instead.
- **Inventory-sync tool requirements (these keep the eval alive):** the
  eval re-fetches the PRIVATE `git+ssh` flake inputs whenever the fetcher
  cache is cold, and `XDG_CACHE_HOME` points into the unit's
  StateDirectory, so the unit carries `git` + `openssh` on PATH — nix's
  git fetcher shells out to `git`, and `git` shells out to `ssh`
  (2026-11-22: both were absent, `error: executing git: No such file or
  directory` aborted every run and failed the deploy activating around
  it). `GIT_SSH_COMMAND` pins `ssh -o ControlMaster=no -o BatchMode=yes`
  because `ProtectHome=read-only` leaves `~/.ssh/sockets` unbindable and
  the user config's `ControlMaster auto` then exits 255 — multiplexing
  must stay off for this unit. Both are load-bearing; dropping either
  re-breaks the timer.
- **Rollback:** `sudo ln -s generations/<older-stamp> /var/lib/architecture-catalog/.current.tmp && sudo mv -T /var/lib/architecture-catalog/.current.tmp /var/lib/architecture-catalog/current`
  — same atomic-rename shape the sync uses; `current` must stay a RELATIVE
  symlink (it is swapped via `mv -T`, never edited in place).
- **Token rotation:** mint a new read-scoped PAT in Forgejo, sops-paste it
  (step 3 shape). The sops secret's `restartUnits` restarts the sync unit, so
  a rotation converges within one tick.
- **Adding a source:** hub-repo change, not a deploy — add the entry to
  `sources.json` (build + export commands + tree path) per its README; CI
  picks it up on the next run. Onboarding a NEW repo means teaching it the
  export convention first (go-cqrs-lite `catalog/README.md`).
- **Nothing lands in deploy.sh:** the `-sync` unit matches no converger
  pattern and the hourly `Persistent` timer converges after every
  boot/deploy on its own.

## Breaking-change gates (governance)

EventCatalog's built-in Architecture Change Detection is Scale-license
gated; the license-free recipe lives in the hub repo
(`scripts/check-architecture-changes.sh` + README wiring) but is wired into
NO source repo yet (2026-10-12 audit of bank-sync / cqrs-htmx /
go-cqrs-lite CI configs — adoption is blocked on the source-repo CI
ownership decision, hub session report §g.3; the hub-side gate is ready
and self-tested). Designed for SOURCE repos' PR pipelines — it fails on
message removal (events/commands/queries,
incl. a whole kind tree vanishing), service removal, same-version
schema changes, and producer/consumer shrinkage. Structured diffs arrive
when go-cqrs-lite ships `catalog.index.json` (routed in its TODO_LIST).

## Linter posture

The hub lints the MERGED tree in CI (`@eventcatalog/linter` via
`.eventcatalogrc.js`); two rules ride at `warn` pending exporter upgrades
(`refs/resource-exists` — unversioned service dirs; `best-practices/owner-required`
— message owners). Strict `linkValidation` (broken links/anchors = error) is
always on. Re-arm triggers are documented in the hub TODO_LIST.

## Gotchas

- The Gatus title pattern `pat(*<title>EventCatalog*)` was verified against
  a REAL dist build — EventCatalog's config `title` does not reach the
  template. Do not "fix" it to a config-derived pattern.
- The metrics collector had a doubled-`then` syntax bug found and fixed
  2026-09-23 BEFORE first deploy (raw `script =` strings are NOT linted —
  only eval-checked; `bash -n` the extracted text when touching it).
- The sync needs DNS (dnsblockd answering `forgejo.home.lan`) — `mkDnsGate`
  budget 180s covers the boot blocklist load; gate-timeout floor enforced by
  `gate-timeout-audit.nix`.
- Clone failures journal with the token REDACTED (sed over the captured
  stderr) — never loosen that.
- Host-mode CI jobs inherit the runner UNIT's PATH — the nixpkgs module's
  default set lacks `nix`/`jq`/`python3`; forgejo.nix's runner override adds
  them. New workflow tooling must either ride those or extend that list.

---

## Agent Notes (migrated from AGENTS.md 2026-10-01)

Knowledge below moved verbatim from the root AGENTS.md restructure — it is the authoritative deep context for this service.

### Architecture Catalog (federated EventCatalog hub, 2026-09-23, deploy owner-gated)

**Module:** `modules/nixos/services/architecture-catalog.nix` (`services.architecture-catalog`) — serves the STATIC `dist/` tree that the `eventcatalog-hub` CI (Forgejo runner, bare-host) publishes to the `dist` branch of `forgejo.home.lan/lars/eventcatalog-hub`, at `catalog.home.lan` (Layer 2 `protected` STATIC vHost — registry entry with `vHost.root`, NO port, NO daemon; caddy.nix gained the `root`-based `staticVHost` renderer and integration.nix the `vHost.root` option + relaxed `vhostIncomplete` for root-without-port). Plan: `docs/planning/archived/2026-09-22_23-27_EVENTCATALOG-FEDERATION-HUB.md`; runbook (go-live checklist, ops, semantics): `docs/services/architecture-catalog.md`; execution record: `docs/status/2026-09-23_13-26_eventcatalog-hub-session3-t5-t13-executed.md`.

- **Zero runtime daemons by design (owner Option B, license-free):** the box only PULLS. `architecture-catalog-sync` (hourly Persistent oneshot, `mkDnsGate`-gated, token-REDACTED depth-1 clone of the `dist` branch) gates on `index.html`, `chmod -R a+rX`, atomically swaps the RELATIVE `current` symlink (`mv -T`, never `ln -sfn` — readers can catch the unlink gap), prunes to `maxGenerations` (3). EventCatalog's MCP server, federation, and Architecture Change Detection are ALL Scale-license gated — llms.txt/llms-full.txt are the agent surface (schemas.txt never existed — corrected 2026-10-12), and breaking-change gates are the hub's free diff recipe (`scripts/check-architecture-changes.sh`, mirrors the paid semantics: message removal across events/commands/queries incl. whole-kind-tree disappearance, service removal, same-version schema change, producer/consumer shrinkage → exit 1; fixture-tested 8 scenarios).
- **PLACEHOLDER-inert until go-live:** sops `architecture-catalog.yaml` (`ARCHITECTURE_CATALOG_SYNC_TOKEN`, root-owned env-file) ships PLACEHOLDER; the sync unit skips cleanly (exit 0 + WARN) and the 3 Gatus checks stay RED as the standing not-live-yet signal (discordsync-Turso doctrine). Go-live = `sudo bash ~/projects/eventcatalog-hub/scripts/setup-forgejo.sh` (idempotent — revoke-before-mint rotates both PATs; mints the serving-side sync token to root-only `/var/lib/forgejo/.eventcatalog-hub-setup/sync-token`, value never printed) → watch first CI run → sops-paste the sync token from that file → deploy → `sudo systemctl start architecture-catalog-sync`. Freshness: `architecture_catalog_fresh` from CI's `build-stamp.json` (`builtAt`), 36h budget (nightly 03:23 UTC + push builds are <24h; worst-case end-to-end ≈27h, see Freshness semantics), collector fail-closed (scrape error emits ONLY `scrape_errors 1`).
- **Runner-unit PATH is the host-mode CI job PATH contract (fixed 2026-09-30, landed `0751be6a`):** `gitea-runner-<host>` jobs run on the bare host and inherit the RUNNER UNIT's PATH — the nixpkgs forgejo-runner module's default set carries neither `nix`, `jq`, nor `python3`, so the hub workflow's first `build.yml` run would have died at the first `jq` call. forgejo.nix adds `path = [ pkgs.nix pkgs.jq pkgs.python3 ]` to the runner unit override; future workflow steps either ride this PATH or extend it. Deploy prerequisite: this generation must be live BEFORE the setup script's first dispatch (runbook step 0).
- **`wantedBy` lesson from health-dashboard was applied pre-emptively** but a different bug class shipped instead: the metrics collector's raw `script = ''''` string carried a doubled `then` (`]; then; then`) — a shell SYNTAX error invisible to `nix flake check` (only eval-checked) that would have killed the collector at first runtime; caught + fixed 2026-09-23 pre-deploy by `bash -n`-ing the extracted text (all 4 collector paths + all sync guards functionally fixture-tested). Rule: raw systemd `script` strings are NOT linted — `bash -n` the extracted text whenever touching them.
- **No deploy.sh entry (verified against `deploy-restart-audit`):** `architecture-catalog-sync` matches no converger pattern; the hourly Persistent timer converges after every boot/deploy. The `-metrics` collector rides its own 5-min timer (mktemp+CAP_FOWNER textfile pattern).
- **Sources live in the hub repo, not SystemNix:** `sources.json` (4 sources as of 2026-10-12: bank-sync, cqrs-htmx, go-cqrs-lite `mesh-orders` + `mesh-billing` — one repo feeding two domain sources) — adding a source is a hub-repo change picked up by the next CI run; new repos adopt the export convention first (go-cqrs-lite `catalog/README.md`, `catalog/cmd/catalog-export` template). Upstream exporter follow-ups (`catalog.index.json`, skip-bootstrap, versioned-dir ref format, message owners) are routed in go-cqrs-lite's TODO_LIST; hub-owned follow-ups in the hub's TODO_LIST; SystemNix-owned (VM test, SigNoz tile) in `docs/todo/services.md`.
