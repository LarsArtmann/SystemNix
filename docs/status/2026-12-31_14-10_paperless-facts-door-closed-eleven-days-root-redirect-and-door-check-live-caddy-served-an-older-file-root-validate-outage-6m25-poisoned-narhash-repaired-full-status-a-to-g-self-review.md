# The door of paperless-facts answered 404 for eleven days while both of its checks were green: the root redirect and a third check are live, the edge served an older file for two and a half hours, a validate as root took every vHost down for 6 min 25 s, and a poisoned lock hash that blocked every cold evaluation was repaired — full status a to g with self-review

**Report time:** 2026-12-31 14:10 CET · **HEAD at write:** `9010dbdc4` · **Host:** evo-x2 · **Live generation:** 1105, revision `0474a4b52` (`/nix/var/nix/profiles/system`, read at 13:05)

## Scope

The owner asked what is broken with `https://paperless-facts.home.lan/` and then to break the answer into steps, execute and verify them one at a time, and to keep going until everything works. One session, several interruptions (its context was compacted twice and the turn was cut three times; every "now" below is the clock of the command that read it). Files changed: `modules/nixos/services/integration.nix`, `caddy.nix`, `paperless-facts.nix`, `flake/parts/checks/paperless-facts-guards.nix`, `tests/test-integration.nix`, `scripts/negative-test-lints.sh`, the registry matrix and eight documents; one production unit was restarted by hand (Caddy) and that restart took the edge down for 6 min 25 s (section d). Nothing was committed by hand: the auto-commit daemon committed every edit within minutes.

**What was broken (all read on the box, 2026-12-30 and 31):**

1. **The root of the vHost answered the service's own "404 — Page not found".** The service is an API: its repository lists a browser UI as a non-goal and its smoke scripts pin `/` = 404 (`ROADMAP.md`, `AGENTS.md` of upstream at the deployed rev `a44b7b3`). The dashboard tile links to exactly that root (`"href":"https://paperless-facts.home.lan"`), so every click on the tile ended in the 404: 29,502 of 29,537 lines of the vHost's access log (99.9 %) were `GET /` answered 404, and all 8 visits of the owner's browser got the 404, from the first day (2026-12-20 15:25) to this one.
2. **Nothing watched the door.** Both Gatus checks of the entry probed the loopback port (`/healthz` every 30 s, `/api/review` every 5 min) and were green the whole time; PapDashboard probes each tile's `href` every 30 s and counts every answer under 500 as up, so the tile showed green on a 404.
3. **The first request of a browser visit answered 421 Misdirected Request**, empty body, and the browser retried. Proven on the wire: the same `GET /` with the SNI `paperless-facts.home.lan` answers 200; with the SNI `dash.home.lan` and `Host: paperless-facts.home.lan` it answers 421. Cause: HTTP/2 connection coalescing across `*.home.lan` (one address, one wildcard certificate) and Caddy's strict SNI-host check. Harmless (the browser opens its own connection); documented, not changed.
4. **Two notes, not defects of the vHost:** the hourly sync wrote 1.3 to 1.6 GB per run at the deployed rev (it rewrote the corpus; fixed upstream at `0c662d1`, 2026-12-31 00:39, after the locked `b749cf70`), and the ledger check flaps on `[RESPONSE_TIME] < 5000` under IO pressure (up to 20.9 s) because every request opens and parses the 47.4 MB ledger.

**Verified in this session (commands and artifacts):**

- **The fix in the tree:** registry option `vHost.rootRedirect` (`integration.nix`: option, the assertion `rootRedirectMisplaced` — a same-origin path on a proxied vHost, or the eval fails — and the fan-out), the renderer in `caddy.nix` (`@rootRedirect { method GET; path / }` and `redir @rootRedirect "<target>" 302`, first in the site, with the marker `# root-redirect:<target>`), the entry's `vHost.rootRedirect = "/api/census?format=text"`, and the third Gatus check "Paperless Facts page" (`https://paperless-facts.home.lan/`, every 5 min, 200 and a body with `Documents:`, client timeout 30 s, no response-time bound; the provider's default of three failed probes before it pages).
- **Scratch Caddy, A/B (15 checks pass):** the real rendered site with and without the six lines of the block, on `127.0.0.1:39443` with `admin off`, proxying to the live API: without the block `GET /` answers 404; with it 302 to `/api/census?format=text` (also for `/?x=1`), the target 200 `Documents: 7227|Needs review: 2870|…`, and `/healthz`, `/api/status`, `POST /`, `HEAD /`, `/api/` and a facts path answer as before. No listener and no process left (`~/.cache/paperless-facts-triage/scratch-proof.out`).
- **Checks built green on the repaired tree at 06:47:** `checks.x86_64-linux.integration-registry`, `registry-matrix-drift`, `paperless-facts-units`, `gatus-config-parse`; `CASES=rootredirect bash scripts/negative-test-lints.sh` gave the control and four legs green (05:52 to 06:00); `nix fmt -- <the five Nix files> --fail-on-change` rc 0 at 06:48.
- **Live, through the vHost (TLS, SNI `paperless-facts.home.lan`):** `GET /` answers `302 Found` with `Location: /api/census?format=text` at 09:27 and at 13:05; the target answers `200 OK` with the census text; the cloud mirror `paperless-facts.larsartmann.cloud` answers the same 302. Caddy's loaded configuration equals the rendered file (`autosave.json` against `caddy adapt` of `/etc/caddy/caddy_config`, key-sorted identical; 131 hosts, the redirect twice).
- **The Gatus record (`/var/lib/private/gatus/gatus.db`, read with sudo sqlite3):** "Paperless Facts page" has 75 results today: 27 answered 404 (07:04 to 09:15, the edge serving an older file), 1 `connection refused` (09:15 to 09:22, the outage of section d), 2 `no such host` (DNS blips inside the deploys of 09:32 and 10:47), and 48 answered 200 since 09:22 (1 to 52 ms). The two older checks: 105 and 107 results, none failed.
- **The access log since 09:22:13:** 567 tile probes answered 302 and then 200 (the dashboard follows the redirect), 56 probes of Gatus the same, and one visit of the owner's browser (`Mozilla/5.0 (Macintosh…)`) went `302` at the root to `200` on the census.
- **The lock outage:** `nix flake prefetch --json --refresh github:LarsArtmann/nix-email/eaeb7fa8…` gave `sha256-plfI3jkJ…` against the lock's `sha256-0d0J6eRC…`; the repair in a detached worktree (`nix flake lock --override-input nix-email <original>`, 2 min 50 s) wrote that hash and the evo-x2 toplevel evaluated there (rc 0); before it was ported, HEAD already carried the same hash line (`46ca9292c`, 06:36:07, another session), so the worktree was removed and nothing was ported by this session.

**Not verified / not done (and why):**

- **No deploy by this session.** The change reached the running generation through other sessions' deploys (generation 1102 at 06:53:43, 1103 at 08:01:19); whether the battery of those deploys carried a line for the door was not read (both activations ended with status 4 for reasons of their own, the report of 10:19 and the changelog entry of 06:53 name them).
- **The post-deploy battery's line for the door was never seen printing PASS.** The door is proven by the wire and by Gatus, not by the battery.
- **How the screen of the dashboard renders the tile now** was not looked at: the tile's `href` is unchanged (the root), and what it opens changed underneath it.
- **The 421 was not reproduced in a browser**; it was reproduced on the wire with `openssl s_client`, and the access log names the SNI of the first visit.
- **What the daemon's lock wave does to produce a wrong hash** is not known (the open row `docs/todo/pipeline.md:1331`); this session repaired one occurrence, it did not find the cause.

## a) FULLY DONE

1. **The door.** `vHost.rootRedirect` in the registry, its assertion, the Caddy renderer, the entry, and the check; proven by the scratch A/B, the render pins of `tests/test-integration.nix` (eight positive pins, five negative legs), the harness group `rootredirect` (a control and four legs), the guard pins of `checks.x86_64-linux.paperless-facts-units` (four door pins; the `pin` helper no longer splits on an apostrophe), and live on the wire.
2. **The registry matrix row** of paperless-facts regenerated byte-exact (three checks), `registry-matrix-drift` green.
3. **The runbook** `docs/services/paperless-facts.md`: header with the live state, the surfaces table (vHost, tile, Gatus, guards), two one-liners for the door, and three bullets (the 404 door with its triage order, the 421, the write churn upstream). `docs/agents/integration-registry.md` step 6 names the option and the door check for API-only services. `docs/services/caddy.md` carries the root redirect helper, the 421 note, the loaded-against-rendered comparison and the validate rule (all under "Ops" and the vHost map). `docs/DOMAIN_LANGUAGE.md`: the term "Door".
4. **The lock was evaluated again.** The poisoned hash is gone from HEAD since 06:36:07; every check above was built after it.
5. **The edge was brought back after this session took it down** (section d): Caddy `active (running)` since 09:22:13, five other vHosts (`auth`, `dash`, `hass`, `forgejo`, `tv`) answered 200 at 09:27 and `stargazer-log` gave no answer at that minute (another session's service, in flight that morning), the two root-owned log files are caddy's again, and nothing that is failed on the box now fails because of that window (the pollers that failed inside it cleared on their next run; `crm-alarm-projection-lag`, `pim-sync`, `grimmory-provision`, `borgbackup-job-hetzner` and `post-crash-calm-gate` fail for reasons that predate it or belong to the deploys of 09:32 and 10:47).

## b) PARTIALLY DONE

1. **The loaded-against-rendered comparison of Caddy exists as a command in the runbook, not as a gate.** Remains: the decision row `docs/todo/services.md:1502` (a battery section that compares and restarts, or an ordering in `caddy.nix`); this session added its second occurrence and the one-line comparison. Blocker: the owner's choice. Effort: S once chosen.
2. **The validate step has its safe form, not its place.** `sudo -u caddy env HOME=/var/lib/caddy caddy validate --config /etc/caddy/caddy_config --adapter caddyfile` answered "Valid configuration" at 13:36 and created nothing as root; whether the pre-deploy battery or the build runs it is the decision row `docs/todo/services.md:1501`. Effort: S.
3. **The hot-tier pre-start heals the directory, not its files.** The upstream module (`nixos-modules`, `hot-tier.healOwnership`) chowns the mount point alone; a file root made inside it keeps the service from starting. Row in `docs/todo/upstream.md`, `[blocked:push]`. Effort: S in the upstream repository, plus a float.

## c) NOT STARTED

1. A fleet sweep of every dashboard tile's `href` (the class of this door: a green tile on a 404): waiting on question 1 of (g); the decision row is written.
2. The repair of a poisoned lock hash as a script (the queue row "Lock repair: …"): written, not built.
3. The float of paperless-facts to a rev at or past `0c662d1`: rides the next lock wave; a `[watch]` row.

## d) TOTALLY FUCKED UP!

1. **This session took every vHost down for 6 min 25 s (09:15:48 to 09:22:13).** At 09:05:55 it ran `sudo caddy validate --config /etc/caddy/caddy_config` as root to prove the rendered file before a restart. `validate` loads the configuration in its own process, and loading opens every access log: the two files of the new vHost `stargazer-log` did not exist yet and were created `root:root 640`. At 09:15:47 `sudo systemctl restart caddy.service` stopped the edge (the stop ran into its five-second timeout, as at every stop); the start died at `loading initial config: … setting up custom log 'log113': opening log writer … permission denied`. The same command read the unit back (`after: failed`) and the journal named the file; the cause took six minutes to find because `ls -ld` showed the directory as caddy's and the two files were invisible to the session's user. Repair: `chown caddy:caddy` of every file under `/var/log/caddy` not owned by caddy, `systemctl start caddy.service`, 09:22:13. Inside the window: 59 Gatus endpoints with 86 failed probes (on a box that already held 100 to 250 failed probes per ten minutes that day for other reasons), and five pollers failed a run (`crm-liveness`, `crm-alarm-projection-lag`, `forgejo-github-sync`, `pim-sync`, `service-health-check`), each on a timer; `crm-liveness` and `forgejo-github-sync` cleared at 09:39 and 10:17, the others were failing before. The runbook of Caddy recommended `caddy validate` without naming a user; it names the user now and the repair. Severity: high; every service behind the edge, including the sign-in page, was unreachable for six minutes on a morning when two other sessions were already repairing an outage of their own.
2. **An inconsistent pair sat committed for eight minutes (04:20:40 to 04:28:19).** The fan-out in `integration.nix` passed `rootRedirect` before `caddy.nix` declared the option, and the daemon committed the first half alone: every evo-x2 evaluation of the tree failed with "The option … does not exist" until the second half landed. A producer attribute and the option that receives it belong in one batch.
3. **Two scratch listeners of the proof bound every interface of the host** (`http://127.0.0.1:39443` as the site address listens on `*:39443`, measured in `ss -ltn`) for about two minutes in total, before `bind 127.0.0.1` went into the site; one debug instance outlived its run by about 100 seconds and was killed by pid. Nothing but a proxy to a loopback API of the LAN was behind it.
4. **The harness of the proof was wrong three times before it was right:** `strip()` read its input variable instead of its argument, the `Host:` header named a site key the server did not have (an empty 200 read as a pass), and `$!` in the tool shell is a job handle, not a pid.
5. **A `yq` read of the Gatus file printed alert thresholds of 1/1 for all three checks**, because the keys are `failure-threshold` and the query asked for `failureThreshold`; the YAML read by eye corrected it before anything was written (the page check pages after three failed probes, the health check after eight).
6. **The session-start discipline was skipped:** no `scripts/session-start-probe.sh`, no boot id. HEAD and the live generation were pinned at every resume instead.

## e) WHAT WE SHOULD IMPROVE

1. **A unit that owns a hot-tier directory should heal its files, not only the directory** (`nixos-modules`, `healOwnership`): `find <mount point> -mindepth 1 ! -user <user> -exec chown …`, with the contract check and a negative leg. Impact: High (the class of (d) 1). Effort: S upstream. Category: Robustness.
2. **The battery should compare the configuration Caddy loaded with the rendered one and restart the unit on a difference** (`docs/todo/services.md:1502`, second occurrence today). Impact: High (two and a half hours of an older edge today, sixteen hours on 2026-12-19). Effort: S. Category: Verification.
3. **A validate of the rendered Caddyfile as the service user before the switch** (`docs/todo/services.md:1501`; the command is proven). Impact: Medium. Effort: S. Category: Verification.
4. **Every dashboard tile's `href` should end in a 200** — a check per tile through its vHost, or one battery line; the legitimate exceptions (401 roots, redirect roots) listed first. Impact: Medium (the door was one of 370 tiles' possible). Effort: M. Category: Monitoring.
5. **The repair of a poisoned lock hash as a script** (queue row): parse the eval's error, re-override the node in a detached worktree, evaluate, show the one-line diff, port on `--apply`. Impact: High (seven hours of cold evaluations lost today; three minutes once scripted). Effort: S. Category: Tooling.
6. **A daemon lock wave that verifies its floats before it commits** (`docs/todo/pipeline.md:1331`, `[blocked:push]`, and the shim decision at `:1332`). Impact: High. Category: Upstream.
7. **A producer attribute and its receiving option in one batch**, and a `caddy validate` never as root: two rules of this session, both in `AGENTS.md` and the Caddy runbook. Category: Documentation.

## f) UP TO 50 THINGS TO GET DONE NEXT

1. The heal of files in `hot-tier.healOwnership` (upstream, `[blocked:push]`), then the float. Priority: high.
2. The Caddy comparison gate (`docs/todo/services.md:1502`). Priority: high.
3. The lock repair script (queue row). Priority: high.
4. The validate step as the service user (`docs/todo/services.md:1501`). Priority: medium.
5. The tile `href` sweep, on the answer to (g) 1 (`docs/todo/services.md`, decision row). Priority: medium.
6. The lock wave verification (`docs/todo/pipeline.md:1331`, `:1332`). Priority: high.
7. Float paperless-facts at the next wave and read the sync unit's written bytes after it (`[watch]` row). Priority: low.
8. The existing row "paperless-facts: give the hourly sync a freshness stamp and watch its age" (`TODO_LIST.md:832`) is unchanged and still open. Priority: medium.
9. Read once whether the post-deploy battery prints a line for the door and make it PASS on 302 if it has none (the smoke of a vHost answers 200; the door answers 302 by design, and a smoke that follows redirects sees the census). Priority: medium.

## g) QUESTIONS FOR THE OWNER (up to 3)

1. **Should every dashboard tile's `href` be checked to answer 200 (or a redirect that ends in 200)?** As one Gatus check per tile it pages on a closed door; as one battery line it is silent between deploys. The door of paperless-facts was a green tile on a 404 for eleven days.
2. **Where should the comparison of Caddy's loaded and rendered configuration live:** a battery section that restarts the unit on a difference (my recommendation: it is the same shape as the battery's other self-heals), or an ordering in `caddy.nix` that keeps a self-restarted unit from reading `/etc` early?
3. **May `hot-tier.healOwnership` chown the files inside the mount point as well?** It is a change in `nixos-modules` (its contract check and negative harness change with it) and needs a push and a float.

## Self-review

**What did you forget?**

- That the lock outage was being repaired by another session while this one repaired it in a worktree: two repairs of one line, one of them wasted (three minutes). Reading `git log -- flake.lock` before the worktree was cut would have shown the 06:36 commit; it was read at 06:44.
- The post-deploy battery: no line of it was read for the door, and the door answers 302 where a smoke may expect 200 (item 9 of (f)).
- The dashboard's screen: the tile was verified in the access log and through the wire, never looked at.
- That `caddy validate` is a load, not a parse: the runbook line called it "validate config without restarting", and the difference between `adapt` and `validate` was known to the session (it had used both) and not thought of at the moment it mattered.

**What could you have done better?**

- Restart Caddy without the validate: the rendered file had been adapted, the two new vHosts of other sessions were the only difference to the file Caddy knew, and the unit's own start would have created their logs as caddy. A proof that creates state in the directory of a service is not a read-only check.
- Find the cause of the failed start by the journal's file name at once (`access-stargazer-log.larsartmann.cloud.log`), then `stat` that one file with sudo, instead of listing a directory the session's user cannot read.

**What is still open?**

- (b) 1 to 3, (c) 1 to 3, and the three questions of (g).

## Harvest ledger

- Minted: `TODO_LIST.md` + `docs/todo/pipeline.md` — "Lock repair: script the repair of a poisoned narHash from the eval error" (`[ready]`).
- Minted: `docs/todo/services.md` — "Every dashboard tile's `href` should end in a 200: decide the sweep" (`[decision]`); "paperless-facts: float to a rev past `0c662d1` at the next lock wave and read the sync's written bytes" (`[watch]`).
- Minted: `docs/todo/upstream.md` — "nixos-modules: `hot-tier.healOwnership` chowns the mount point alone, not the files root made inside it" (`[blocked:push]`).
- Updated: `docs/todo/services.md:1501` (the validate step: the safe form as the service user, proven) and `:1502` (the second occurrence of the older configuration); `docs/todo/pipeline.md:1331` (the fifth wave with a wrong hash, and the repair of today).
- Deliberately not harvested: the two rules of (e) 7 (they are documentation, landed in `AGENTS.md` and `docs/services/caddy.md`); the 421 (documented in the Caddy runbook, nothing to build); item 9 of (f) waits for the read it names.
