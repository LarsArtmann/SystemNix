# pim-sync: fix in tree and proven, not deployed by me, owner gates open; status + self-review (2026-12-07 16:07)

Session scope: the owner's "fix it all!" on the empty `https://pimsync.home.lan` dashboard, resumed after the 11:09 report ("execute … until everything works"), interrupted at 16:07 for this report. This report covers only that work and what was noticed on the way.

**Scope line (verified / not verified).** Verified first-hand in this stretch, each with the command or artifact named in the tables below: the three Nix edits parse, format, evaluate and build in frozen detached worktrees; the selftest passes once positively and fails in four deliberate mutations; the locked pim-sync binary (`429367a`, built from a detached worktree of the upstream repo) behaves as claimed against a fake dead grant, on a loopback port and against the real Stalwart server with the real credential; the `--reseed` mode passes six fixture legs against a fake sops file. NOT verified: anything live. Nothing was deployed by this session, the live unit still has no `PIMSYNC_METRICS` and still points at `pbx.artmann.tech` (read at 16:07), the dashboard is unchanged, and no run has used a live Google grant. Also not verified: the People API 400 (needs a live grant), `nix-import-lint` at the current HEAD (red at `081447c55` on another session's file, not re-run), and the outcome of the forced deploy another session started at 16:06:27 (running at writing).

- **HEAD at writing:** SystemNix `9b7110c7a` (clean tree); pim-sync `9fa6cc5` on `master`, equal to `origin/master`; SystemNix lock at pim-sync `429367a`.
- **Running system at writing:** `/nix/store/pf53kp2sy6f23ag4xnqjd35vr3b5ycy2-nixos-system-evo-x2-27.05.20261201.c555305` (generation 1041), boot `9d597963…` (same boot as the 11:09 report).
- **Re-read at 16:26, after the body was written:** HEAD `fa95e0441` (this report, its index section in `docs/status/README.md` and the two row citations are committed); the forced deploy of 16:06:27 is inside its pre-deploy battery (section 11, 192 log lines, no switch yet); the live unit is unchanged (`PIMSYNC_DAV_URL=https://pbx.artmann.tech`, no `PIMSYNC_METRICS`, last start 16:22:12, exit 1).

## What changed for the owner, in one paragraph

The two causes that a host can fix are fixed and proven in tree: the sync will talk to the right DAV server (`https://mail.artmann.tech`; `pim-sync doctor` built from the locked rev passes every check there with the real credential) and it will write leg metrics that the dashboard and Prometheus read. The two causes only the owner can clear are unchanged: the four Google grants died seven days after consent because the OAuth app is still in Testing, and the People API 400 needs a live grant to bisect. Until those clear, the dashboard will show `no receipts, legs reporting` with four leg rows at `never`; receipts and the runs list stay empty until the live GO, because a dry run writes none.

## a) Fully done

| # | Item | Evidence |
|---|------|----------|
| 1 | **Host options set**: `pim-sync.davUrl = "https://mail.artmann.tech"` and `pim-sync.metricsFile = "/var/lib/pim-sync/metrics.prom"` in `platforms/nixos/system/configuration.nix`, with the stale "pbx DAV account" comment corrected | daemon commit `91e26332a` (14:19); evaluated unit: `Environment` carries `PIMSYNC_DAV_URL=https://mail.artmann.tech` and one `PIMSYNC_METRICS=/var/lib/pim-sync/metrics.prom` on the sync unit and on the ui unit |
| 2 | **Publisher finished**: takes its two paths as arguments (so it can run against fixture dirs), appends `pimsync_metrics_published_unix` with HELP/TYPE (a snapshot is replaced, never removed, so a published file needs its own clock), runs as `ExecStopPost=/nix/store/…-pim-sync-metrics-publish /var/lib/pim-sync/metrics.prom /var/lib/prometheus-node-exporter/textfile_collectors`; collector dir in `ReadWritePaths` | `modules/nixos/services/pim-sync.nix` (`91e26332a`, hint `b60030972`); evaluated shape in the proof worktree at `e5b9e79a7` |
| 3 | **The sibling's duplicate `Environment=PIMSYNC_METRICS` lines removed** from both units (the locked upstream module `nix/module.nix` already exports the variable to the sync unit through `commonEnvironment` and to the ui unit through its own `Environment`; the sibling's comment also called the file "JSONL", it is a Prometheus text snapshot) | `git show 429367a:nix/module.nix`; evaluated `Environment` lists hold the variable exactly once per unit |
| 4 | **Selftest pins made unconditional** and extended with fixture legs for the real publisher script (empty and absent snapshot publish nothing and exit 0, missing collector dir named, copy carries the snapshot plus HELP, TYPE and the stamp, mode 0644, no temp file left, a second run replaces, a drifted copy is replaced) | `flake/parts/checks/selftests.nix` (`91e26332a`); `nix build .#checks.x86_64-linux.pim-sync-secret-gate-selftest --no-link -L` rc 0, line `pim-sync secret gate OK (… metrics publisher copies, stamps, publishes 0644)` |
| 5 | **Negative proofs of the pins** (mutate, evaluate, restore; files byte-identical afterwards) | `metricsFile` unset: throws `evo-x2 must set services.pim-sync.metricsFile…`; `davUrl` set to the pbx vhost: throws `PIMSYNC_DAV_URL must be pinned…`; `ExecStopPost` disabled: throws `the metrics publisher must be the sync unit's only ExecStopPost…`; HELP line removed from the publisher: build fails `the publish stamp must carry a HELP line` |
| 6 | **Tree-wide static gates** in frozen worktrees | `nix flake check --no-build` rc 0 at `081447c55` + my edits + the FEATURES stamp (9m37s) and at `e5b9e79a7` (9m26s); `statix` and `deadnix` checks rc 0; `nix fmt -- <3 files>` traversed exactly 3, changed 1 |
| 7 | **Locked binary, dead grant** (fake client JSON, bogus refresh token, scratch dirs): both legs report `no counts: the leg failed before it had any` and the run STILL writes the metrics file (two snapshots, `last_success_unix 0`), so the dashboard gets legs even while Google is dead | `~/.cache/pim-sync-fix/exp-deadgrant.sh`, run rc 1 as expected, `metrics.prom` 1439 bytes |
| 8 | **Locked dashboard, route contract** on `127.0.0.1`: `/login` 200 anonymous, `/assets/ui.css` 200 anonymous, every other route 303 to `/login` for a browser (`Accept: text/html`) and 401 for any other client; with the bearer token `/`, `/partials/status`, `/api/summary.json`, `/runs` answer 200; with legs-only data the summary reads `"health":{"level":"warn","text":"no receipts, legs reporting",…}` and the page lists both leg rows at `never` | `~/.cache/pim-sync-fix/ui-probe.sh` and the Accept-header probe (ports 18411/18412, bounded by `timeout`) |
| 9 | **`pim-sync doctor` against the real server**: `carddav discovery at https://mail.artmann.tech` ok, `addressbook "Stalwart Address Book (bot.pim-sync@larsartmann.cloud)" at /dav/card/bot.pim-sync@larsartmann.cloud/default/`, caldav discovery ok, `doctor: all checks passed`, rc 0 | `~/.cache/pim-sync-fix/doctor-dav.sh` (root reads the credential, `setpriv` drops to lars, output filtered for the password); this also closes the runbook's "second hop not probed" |
| 10 | **`scripts/pim-sync-consent.sh --reseed`**: copies each rendered seed over its runtime copy (`pim-sync:pim-sync`, 0600, byte-verified, names only), refuses while a rendered seed differs from what sops holds (host has not deployed the latest consent), refuses the consent flags, names a missing seed; the consent flow's last line now points at it | daemon commit `6bbb9a351` (14:38); `shellcheck` rc 0; `shfmt` through `nix fmt` 0 changes; six fixture legs PASS in `~/.cache/pim-sync-fix/test-reseed.sh` against a FAKE sops file (no real token read) |
| 11 | **Seed census** (booleans only): all four rendered seeds equal their sops values byte for byte (no trailing newline), and all four runtime copies equal the seeds, i.e. they are the dead tokens | `~/.cache/pim-sync-fix/seed-census.sh` |
| 12 | **The pim-sync package at the locked rev is built**: `/nix/store/xlbllkj1m…-pim-sync-429367a…` is valid, `pim-sync version 0.1.0-dev`, deriver `…-pim-sync-429367a….drv` | `nix path-info`, `nix-store -q --deriver` |
| 13 | **Runbook** `docs/services/pim-sync.md`: a 2026-12-07 block with the four causes and the expected dashboard shape, the doctor result, the re-seed step in both ladders, the receipts verification line, five new gotchas (re-seed, DAV host and the `/run/secrets/rendered/` path, what "nothing observed yet" means, seven-day Testing grants, quiet failure, which routes need the token); stale "headless, no vHost" and "live with the next deploy" phrases corrected | daemon commit `20852b430` (15:48) |
| 14 | **The 2026-12-03 17:59 report annotated**: its 403 diagnosis ("Stalwart refuses the root, needs a fallback") marked wrong with the corrected cause and the doctor proof | `b60030972` (15:29), banner `ANNOTATED (2026-12-07…)` under the scope line |
| 15 | **TODO pair**: flip row updated in queue and library (grants dead, host causes fixed, `--reseed`, remainder) and re-tagged `[blocked:user]` in the queue to match the library and the routing rule; one row minted in both (`pim-sync People API 400: bisect the connections request shape with a live grant`, `[blocked:user]`); the receipts-line row ticked in both; the consent-test library row carries the reseed fixture legs | `20852b430`; `bash scripts/check-todo-system.sh` rc 0, `OK: TODO queue/library structure clean` |

## b) Partially done

| # | Item | What is missing |
|---|------|-----------------|
| 1 | **Deploy.** Every piece of the fix is committed (last: `b60030972`, 15:29) and evaluates; I fired no deploy. The trip-recency gate was closed from the 14:44:59 trip until 15:44:59 and closed again by the trip at 15:49:55 (free at 16:49:55). At 16:06:27 another session forced a deploy with `DEPLOY_FORCE_PRESSURE=2` (`/var/log/systemnix-deploys/2026-12-07_16-06-27.log`, running at writing); if it switches, it carries this fix and the live checks in (f) below are what remains | the switch, then: `systemctl cat pim-sync.service` shows `PIMSYNC_DAV_URL=https://mail.artmann.tech`, `PIMSYNC_METRICS`, the `ExecStopPost`; `/var/lib/pim-sync/metrics.prom` appears; `pim-sync.prom` 0644 in the collector dir; the dashboard shows `no receipts, legs reporting` with four rows; Gatus `pim-sync-dashboard` green |
| 2 | **Dashboard.** Live it still says "nothing observed yet" (nothing deployed). The product side is proven: legs will appear with the metrics file, receipts and runs only after the live GO | the deploy, then the owner gates |
| 3 | **Consent launcher test.** The `--reseed` legs run from `~/.cache/pim-sync-fix/test-reseed.sh`, not from the repo | the tracked `scripts/test-pim-sync-consent.sh` (library row "Commit a local regression test for the pim-sync consent launcher", open since 2026-11-29) |
| 4 | **Selftest coverage of the module.** The secret gate and the publisher run against fixtures; the config-check script (the go-live checklist) still has no fixture run (library row "Execute the rendered pim-sync-config-check once against fixtures", open since 2026-11-10) | parametrize its paths like the publisher's, then add legs |
| 5 | **Upstream repo.** Fix `429367a` is on `origin/master`; my docs commit `71734f4` is pushed too (`master` equals `origin/master` at writing, pushed by the automation, not by me). The `buildflow format --check` rc 0 proof I wanted before any push was not run in this stretch | that proof, on a quiet box |

## c) Not started

1. **Owner gate 1**: publish the OAuth app `pim-sync` (project `pim-sync-prod-larsartmann`) to In production. Console only. Until then every re-consent dies after seven days.
2. **Owner gate 2**: four consent clicks through `scripts/pim-sync-consent.sh` (your terminal, repo root).
3. **After those**: deploy, `scripts/pim-sync-consent.sh --reseed`, read the first dry-run in the journal.
4. **People API 400**: bisect `requestSyncToken` / the five-field `personFields` / `pageSize` with one live grant, status codes only. I considered a web-research subagent for a documented constraint and dropped it: it is speculative, and since `429367a` the run itself keeps Google's structured detail for the error.
5. **Live GO**: `live = true` + `maxChanges` (owner decision after the first dry-run report).
6. **Gatus freshness check** on `pimsync_metrics_published_unix` (the one freshness clock that moves under dry-run).
7. **CHANGELOG entry** for the SystemNix change; **AGENTS.md lessons** (restore-on-failure for Nix edits under the daemon; an upstream default URL is a fleet fact to verify, not inherit; owner gates belong in line one of a report).
8. **Cleanup**: my detached worktrees `~/.cache/pim-sync-fix/{wt,wt2}` (SystemNix) and `~/.cache/pim-sync-fix/up` (pim-sync), and two experiment dirs with scratch data under `~/.cache/pim-sync-fix/exp-*`.
9. Idea, not started: the leg table shows `never` but not why; a per-leg `last error` surface on the dashboard would have named the pbx 403 on day one.

## d) Totally fucked up!

Nothing in this stretch broke the tree, a build or a live service. The honest list:

1. **Carried from the morning (already in the 11:09 report):** a Nix syntax error of mine sat in HEAD for 47 minutes and failed every eval for every session. This stretch's protocol (edit in a detached worktree, parse-check in the same batch, restore on failure, port with anchors) was built from that and held.
2. **I did not use the one open deploy window.** The gate was open from 15:44:59 to 15:49:55; I was editing docs and never probed for it. A `[probe]` call before each doc step would have caught it, and the fix would be live now.
3. **What I forgot:** the CHANGELOG entry, the AGENTS lessons, the status index rows for my own reports and the worktree cleanup; the queue row I touched was `[blocked:deploy]` in the queue and `[blocked:user]` in the library for eight days (drift I fixed while editing, not something I had noticed before).
4. **Small self-inflicted costs, each caught in the same step:** `${PIPESTATUS[0]}` in my own command (the tool shell expands it empty; rule known); my fixture test counted the summary line as a re-seed line (test bug, script was right); my census printed symlink lengths from `stat -c %s` (the hash comparison was right); the first port of the follow-up edit failed its anchor because the formatter had not reflowed the shared-tree file yet (all three files restored by the batch, second port clean).
5. **Judgment calls you may want to overrule:** I removed another session's two `Environment` lines and its comment from the wrapper (redundant with the locked upstream module, and the selftest pins the variable now); I re-tagged the queue flip row; I ran `pim-sync doctor` with the real DAV credential as root-then-`setpriv`-to-lars (read-only request, password filtered).

## e) What we should improve

1. **Deploy gating is now the longest pole.** Three sessions waited on the same trip-recency gate today and one forced it. A deploy that only needs a switch could be queued behind the gate by one armed waiter per tree state instead of per session (`scripts/deploy-when-quiescent.sh` covers tree quiescence, the 16:10 report says a trip-age waiter now exists); until then, every session should `[probe]` before each non-urgent step.
2. **Pins must land with their host option in one batch.** The morning's breakage was a two-step landing (pins first, option later). The selftest now throws its own message when the option is unset, and the option and the pins were ported together.
3. **A test that tolerates its feature being off tests nothing.** The sibling's `metricsOff ||` guards made the new pins vacuous; the unconditional form plus the explicit `metrics != ""` guard is the right shape for a host contract.
4. **Rendered scripts should take their paths as arguments** (as the gate, and now the publisher, do): that is what makes the real store script runnable against fixtures.
5. **Upstream defaults that name a host are fleet facts.** The pbx default cost four days of failed runs and nobody saw it: the unit's `Environment` is one `systemctl show` away, and no check compared it with the server that actually serves DAV. The pin plus the selftest is the fix; the habit is to read the rendered unit once after any module that carries a URL default.
6. **Quiet failure.** 921 failed runs produced one toast per hour. A unit that fails every single run for a day should escalate beyond the hourly toast (a `system_service_state_failed`-style rule with a run-count condition); not done, outside this task.
7. **Ad hoc tests under `~/.cache` die with the cache.** Two open library rows say so; both scripts from today belong in `scripts/` when those rows run.
8. **`OnFailure` semantics and the dashboard are the only two signals for this timer today**; the freshness check on `pimsync_metrics_published_unix` is cheap and should follow the deploy.

## f) Next (ordered by impact; harvested where a row exists)

| # | Item | Owner / agent | Where it lives |
|---|------|---------------|----------------|
| 1 | Publish the OAuth app, then run `scripts/pim-sync-consent.sh` in your terminal | owner | flip row (`[blocked:user]`) |
| 2 | Read the outcome of the forced 16:06 deploy; if it switched, run the live checks of (b) 1 and record the generation in the runbook's 2026-12-07 block | agent | this report (b) 1 |
| 3 | If it did not switch: deploy when the gate is open, then the same live checks | agent | (b) 1 |
| 4 | After the consents: deploy, `scripts/pim-sync-consent.sh --reseed`, read the first dry-run (`journalctl -u pim-sync.service`), expecting the cap abort at 50 projected creates against the absent `Contacts` books | agent | flip row |
| 5 | Bisect the People API 400 with one live grant | agent, after 1 and 4 | own row (`[blocked:user]`) |
| 6 | Gatus freshness check on `pimsync_metrics_published_unix` | agent | flip row remainder |
| 7 | `scripts/sops-value-types.sh` + placeholder census before the credentials deploy (runbook step 4) | agent | flip row |
| 8 | Day-8 survival check of the NEW grants (2026-12-14 or later; the first set died on day 7) | agent | flip row |
| 9 | GO live: `live = true` + `maxChanges` above the first projected count | owner, then agent | flip row |
| 10 | Receipts verification after the first live run | agent | ticked row (line landed in the runbook) |
| 11 | SystemNix CHANGELOG entry for the davUrl pin, metricsFile, publisher and `--reseed` | agent | not harvested: doc step of this change |
| 12 | AGENTS.md lessons (worktree-first Nix edits under the daemon; verify a URL default against the real server; owner gates in line one) | agent | not harvested: doc step of this change |
| 13 | Status index rows for the 05-08, 11-09 and 16-07 reports in `docs/status/README.md` | agent | done with this report |
| 14 | Remove my worktrees and experiment dirs | agent | not harvested: one `git worktree remove` each |
| 15 | Tracked test for the consent launcher incl. the six reseed legs | agent | library row (2026-11-29) |
| 16 | Fixture legs for the rendered config-check script | agent | library row (2026-11-10) |
| 17 | `buildflow format --check` rc 0 on pim-sync `master` | agent | not harvested: precondition already recorded in the 11-09 report |
| 18 | Dashboard: show why a leg never succeeded (per-leg last error) | agent, idea | not harvested: product idea, belongs in the pim-sync repo's TODO if you want it |
| 19 | Escalate a unit that fails every run for a day beyond the hourly toast | agent, idea | not harvested: cross-service, `docs/todo/monitoring.md` material, not filed today to keep the queue net zero |
| 20 | `nix-import-lint` at current HEAD: red at `081447c55` on `platforms/nixos/rpi3/default.nix` (`../secrets/netbird-rpi3.yaml` untracked then), not re-run | owner of the rpi3 session | not mine; noted |

Deliberately not harvested beyond the two rows named in (a) 15: items 11 to 14 and 17 to 19 are either doc and cleanup steps of this very change (they go into the next report's close-out, not into a queue of 3,591 open rows) or ideas (ROADMAP fuel). The queue's open-row ratchet is already 36 over its cap, so this session stayed net zero: one row minted, one ticked.

## g) Questions I cannot answer myself

1. **The OAuth app.** Will you publish `pim-sync` to In production and run `scripts/pim-sync-consent.sh` from your terminal (four clicks), or should I only hand you the four consent URLs (`--no-browser`) and you click them later? I cannot do either: the console and the browser are yours, and without the publish the new grants die on day 7 again.
2. **The deploy.** Another session forced one at 16:06 with `DEPLOY_FORCE_PRESSURE=2` against the trip-recency gate. If it does not switch, do you want me to fire `nix run .#deploy` myself the next time the gate is open (HEAD then carries every other session's in-flight work), or leave deploys to the session that already has a waiter armed?
3. **The leg table.** Should the dashboard name the last error per leg (upstream feature: a small `last_error` surface beside `last success`), or is the journal enough for you? It is the one thing that would have shown the pbx 403 on the dashboard on day one.

## Harvest record

- Queue + library updated before this report: flip row (progress, re-tag), new row "pim-sync People API 400: bisect the connections request shape with a live grant", receipts row ticked, consent-test row progressed (`20852b430`).
- Deliberately NOT harvested, with reasons: (f) 11 to 14 and 17 (steps of this change, closed in the next close-out), (f) 18 and 19 (ideas), (f) 20 (another session's file).
- The 05-08 and 11-09 reports keep their explicit non-harvest records; this report supersedes their next-step lists.

## Notices from the way (not mine, not touched)

- The 13:02 deploy attempt of another session was blocked at §11 by `cv-9dbdad6-go-modules` ("committed go.mod/go.sum pair is out of sync"); the cv input has since floated to `ad887fe` and the 16:10 index entry reports a prepared fix and an interim lock rollback.
- `doc-counts` was red (`FEATURES.md` 61 vs 62 packages, `systemnix-lint` unstamped) until its owning session re-stamped at 13:19; I had the stamp ready in my worktree and did not port it.
- TODO gate at 15:48: rc 0; WARNs: 3,591 open queue rows (cap 3,555), 133 queue/library drifts, 139 unharvested §f reports; none of the three pim-sync reports is in the unharvested list.
