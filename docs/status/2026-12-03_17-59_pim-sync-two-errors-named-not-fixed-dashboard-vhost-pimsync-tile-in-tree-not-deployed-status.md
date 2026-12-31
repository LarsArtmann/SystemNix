# pim-sync: failure diagnosis, dashboard vHost `pimsync.home.lan`, self-review — status (2026-12-03 17:59)

Session scope: three owner asks about pim-sync — "what is wrong with it", "does it have a web UI and why no PapDashboard tile", "add pimsync.home.lan". This report covers only that work and what was noticed on the way.

> **ANNOTATED (2026-12-07, pim-sync follow-up): the 403 diagnosis in this report is WRONG.** The 403 did not come from Stalwart's discovery root; it came from the DAV host. The unit ran with `PIMSYNC_DAV_URL=https://pbx.artmann.tech` (upstream's default `davUrl` until pim-sync `429367a`), and that vhost is the telephony web app, which answers every PROPFIND with `403 [rejection:csrf_invalid]`. Against the Stalwart vhost `https://mail.artmann.tech` the same bot credential gets `/.well-known/carddav` 307 to `/dav/card`, `PROPFIND /dav/card/` 207 with the principal, and `pim-sync doctor` built from `429367a` passes every check: discovery needs NO fallback (follow-ups f.1 and f.3 are Won't-implement as written). The 400 is still open (request shape; bisecting needs a live grant), and the grants themselves were refused from 2026-12-06 06:30, seven days after the consents (Testing publishing status). Fix and evidence: `docs/services/pim-sync.md` (2026-12-07 block) and `docs/status/2026-12-07_05-08_pim-sync-empty-dashboard-root-caused-wrong-dav-host-expired-testing-tokens-upstream-error-reporting-fix-local-nothing-deployed-owner-gates-open-status.md`.

- **HEAD at writing:** `60d6225ee` (tree not clean: `flake.lock`, `pkgs/knowledge-graph-site.nix` modified by another session)
- **Running system:** `/nix/store/vfysz5w17sznbkf7sn351pkbwvzwd3vz-nixos-system-evo-x2-27.05.20261129.e713fda`; `pim-sync-ui` still runs the `264da6d` package at the mesh bind, so nothing from this session is live

## a) Fully done

| # | Item                                                                                                                                                                                                       | Evidence                                                                                                            |
| - | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| 1 | Live failure of `pim-sync.service` read and attributed to two independent errors (below)                                                                                                                   | journal captured to `~/.cache/pim/diag/journal-{since-1129,today}.log` (21,242 and 3,490 lines); `systemctl status` |
| 2 | Stale "no HTTP surface" registry entry replaced: vHost `pimsync`, tile, Gatus check on `/login`, port `pim-sync-ui`                                                                                        | `modules/nixos/services/pim-sync.nix`, commit `f07699c37`                                                           |
| 3 | DNS name `pimsync` added to the cross-host list                                                                                                                                                            | `platforms/common/dns-local.nix`, same commit                                                                       |
| 4 | Dashboard bind moved to `127.0.0.1:8111` (Caddy proxies `localhost:<port>`; the upstream option takes one address)                                                                                         | `platforms/nixos/system/configuration.nix`, same commit                                                             |
| 5 | Dead ordering behind `netbird-evox2.service` removed from the ui unit; comments in `lib/ports.nix`, wrapper header and `configuration.nix` corrected                                                       | same commit (5 files)                                                                                               |
| 6 | Runbook `docs/services/pim-sync.md` updated (dashboard paragraph and State line)                                                                                                                           | same commit                                                                                                         |
| 7 | Toplevel eval of evo-x2 rc=0 in a frozen worktree at `9e92ecc93` (all eval audits green, tile-coverage included); rendered ui `ExecStart`, vHost, tile, check URL and icon presence read back and matching | section b.4                                                                                                         |
| 8 | Generated service matrix regenerated; CHANGELOG entry written                                                                                                                                              | swept into `60d6225ee` by another session's commit                                                                  |

## b) Partially done

1. **The two pim-sync errors are named, not fixed.** Nothing in tree, in the lock, or queued addresses either.
2. **Registry matrix:** regenerated at `9e92ecc93`. Since then `60d6225ee` gave summit-planner a subdomain and added knowledge-graph; the matrix block in `docs/agents/integration-registry.md` is probably stale again. Not re-checked.
3. **Deploy:** not attempted. The vHost, tile, bind change and DNS name are live only after `nix run .#deploy`.

## c) Not started

- Live confirmation of the CardDAV 403 cause against Stalwart (probe root path vs principal path with the bot credential, status codes only).
- Capture of the People API error body (`googleapi.ParseError` keeps only message and reason; the details are dropped, so this needs a probe or an upstream change).
- A post-deploy smoke of `https://pimsync.home.lan/login` and of the new Gatus check.
- Queue rows for everything in §e/§f (see the note under §e).

## d) What went wrong in this session

1. **I answered a diagnosis question without finishing the diagnosis.** The first answer gave the 403 as a likely cause and the 400 as unknown; both are still exactly that. I stopped at reading code because the live probes need the service credential.
2. **Four edits were attempted without a prior `view` read of the file** and were refused by the tool; then two `multiedit` legs failed on exact-match and needed three more rounds. Cost: about five extra tool calls, no wrong file state.
3. **Shared-tree eval died rc=102** (`contents have changed`) because other sessions were editing `flake.nix` and `flake.lock`. I should have gone to the frozen worktree first, as AGENTS.md prescribes for busy trees.
4. **I typed `git checkout --detach` inside the worktree** to move it to a newer rev; a hook blocked it. Unnecessary: the worktree was already at the right commit.
5. **A comment I drafted claimed the mesh bind might be "restored" later** and one runbook sentence claimed mesh-only devices would reach the vHost's external path. Both were guesses; the first was dropped, the second reworded to "not verified" before the commit landed.
6. **Regenerating the whole matrix pulled in a foreign delta** (`buildcache` checks 4 → 5). Correct per the regeneration rule, but I did not say so in the first answer.

## Diagnosis as it stands (first-hand)

`pim-sync.service` fails every timer run since 2026-11-29 13:46 with exit 1 and triggers OnFailure each time (a Discord alert every ~5 minutes). It is dry-run (`live = false`); no contact or calendar can change.

| Leg                         | Error                                                  | Code site at the deployed rev `264da6d`                                                                                                                              | State                                                                                                                                                                        |
| --------------------------- | ------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| contacts-out, both accounts | `PROPFIND /dav/card/: status 403` during discovery     | `internal/carddav/discovery.go` `Discover`: Depth-0 PROPFIND for `current-user-principal` on the DAV root, no fallback                                               | Runbook records PROPFIND 200 on `/dav/card/bot.pim-sync%40larsartmann.cloud/` (2026-11-18); inference: Stalwart refuses the root to a non-admin account. Not confirmed live. |
| contacts-in, both accounts  | `people api 400: Request contains an invalid argument` | `internal/gcontacts/client.go`: `GET people/me/connections?personFields=names,emailAddresses,organizations,phoneNumbers,metadata&pageSize=200&requestSyncToken=true` | Cause not found. Unchanged request shape at upstream HEAD as far as I read.                                                                                                  |

- The journal's `IN : google sync (incremental): … errors=0` lines are summaries of an empty report for a leg that already failed. They read as success and are not.
- Upstream moved on: deployed `264da6d`, lock `dc0d5b2b` (44 commits later), upstream HEAD `3584889` (14 more). The discovery code is unchanged at upstream HEAD (`internal/davwire/collection.go`), so a lock float alone will not fix the 403. Nothing in the upstream tree mentions either error (grep over `HEAD`).
- Nobody owns this: the status reports list `pim-sync` as "noticed, not triaged"; no queue row names the 400 or the 403.

## e) What to improve

1. **Fix the two errors, not the symptom.** The 403 is an upstream defect (discovery needs a principal-path fallback); fix in `~/projects/pim-sync` with a Stalwart-shaped test, then float the lock. The 400 needs its cause first.
2. **Stop the alert storm meanwhile.** Options: `systemctl disable --now pim-sync.timer` (owner's kill switch), or upstream exits non-failing while dry-run and unreachable. An option is an owner decision.
3. **Upstream should keep Google's error `details`** so a 400 says which argument is invalid.
4. **Upstream should not print a zero report summary for a leg that failed before listing.**
5. **Monitor the SYNC timer, not only the dashboard.** The registry entry now describes the vHost; the sync failure is visible only through `system-health` unit state and the OnFailure alert.
6. **Mesh access:** the dashboard leaves `100.112.252.86:8111` at the deploy. If mesh-only devices matter, either the vHost must resolve for them or a second listener is needed; upstream's `dashboard.addr` takes one address.
7. **Queue hygiene:** this report's follow-ups are deliberately NOT harvested into `TODO_LIST.md` / `docs/todo/services.md` yet, because the owner said to stop and wait after the report. They are listed here so the next dispatch can harvest them (queue rules: at most 3 new rows a session).

## f) Next tasks (ranked)

1. Diagnose the People API 400 with the real error body (probe with the service token, print status and reason only).
2. Live-probe Stalwart: `PROPFIND /dav/card/` vs `/dav/card/<principal>/` as the bot account, status codes only.
3. Fix the CardDAV discovery fallback upstream (`internal/davwire`), with a test server answering 403 on the root.
4. Float the pim-sync lock after the fix (probe-build the rev first).
5. Decide and apply the alert-storm stopgap for the timer.
6. Deploy and smoke `https://pimsync.home.lan/login`, the Gatus check and the tile.
7. Re-run `nix build .#registry-matrix` after `60d6225ee` and reconcile the doc block.
8. Upstream: preserve `googleapi.Error` details in the message.
9. Upstream: suppress the empty-report summary lines for a leg that failed before listing.
10. Harvest this report's follow-ups into the queue and `docs/todo/services.md`.
11. Annotate the four status reports that list `pim-sync` as "noticed, not traced" (2026-11-30 01:40, 2026-11-30 03:17, 2026-12-02 10:00, 2026-12-02 19:51) with a pointer to this one.
12. Correct the queue row "pim-sync flip: ingest tokens → deploy → first dry-run journal review" (TODO_LIST 3630): its REMAINING text predates the deploy; the dry-run happened and fails.
13. Check whether the 44 undeployed upstream commits touch `internal/gcontacts` in a way that bears on the 400.
14. Add `metricsFile` + a Gatus freshness check on the sync legs once live (ladder step 3, existing row).
15. Decide whether mesh-only devices need the dashboard (§e item 6).
16. Retire the stale "headless" wording anywhere else it survives (grep `headless` near pim-sync in docs/planning).
17. Confirm `pimsync` resolves on rpi3-dns after deploy (shared DNS list).
18. Add a regression leg to `checks.x86_64-linux.pim-sync-secret-gate-selftest` (or a sibling) pinning the vHost + tile + `/login` check, so the tile cannot be dropped silently again.
19. Consider making the registry refuse a `checks = [ ]` entry that has a port (a dashboard with no health check was possible until today).
20. Post-deploy: verify `pim-sync-ui` listens on `127.0.0.1:8111` only and the mesh port is closed (`ss -ltnp`).
21. Verify the dashboard's cookie login works behind the `protected` vHost from a LAN browser.
22. Verify the oauth2-proxy path from outside once, or document that it is untested.
23. Record in `docs/services/caddy.md` (vHost table) that `pimsync` exists, if that table is hand-maintained (not checked).
24. Update `docs/agents/sso-dns.md` if it keeps a vHost inventory (not checked).
25. Add the People API request shape to the runbook once the 400 is understood.
26. Add a "known failures" block to `docs/services/pim-sync.md` State header pointing at this report.
27. Check whether OnFailure alerts are deduplicated anywhere; if not, file the storm as a monitoring row.
28. Make the daemon's auto-commit of another session's work visible in this report's attribution (done in a.8; nothing further).
29. Decide whether the upstream `dashboard.addr` should accept several listeners (upstream feature request) so mesh and loopback can coexist.
30. Re-verify the `/login` Gatus condition against the live UI after deploy (expected 200 anonymous; code-read only today).

## g) Verification log

- `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` in the shared tree: rc=102 (`contents have changed`, parallel lock wave).
- Same in detached worktree at `9e92ecc93`: rc=0.
- Rendered: ui `--addr 127.0.0.1:8111 … --auth-token-file /run/secrets/pim-sync/ui-token`; vHost `pimsync` port 8111 layer `protected`; tile name `pim-sync`, href `https://pimsync.home.lan`, icon `google-contacts.png` present in the icon set; check `http://127.0.0.1:8111/login`, `[STATUS] == 200`.
- `nix fmt` on the four files: 0 changed. `nix-instantiate --parse`: ok.
- Not run: `nix flake check`, a toplevel build, any deploy, any live HTTP probe.
