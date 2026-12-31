# The door of paperless-facts is live and green since 09:22; second full status of the session: two claims of its first report corrected (the 421 was not harmless, and the 8-probe threshold was already live), the edge outage of 6 min 25 s this session caused, and what remains — full status a to g with self-review

**Report time:** 2026-12-31 18:24 CET · **HEAD at write:** `402f6d9cb` · **Host:** evo-x2 · **Live generation:** 1105, revision `0474a4b52` (`/nix/var/nix/profiles/system`, read at 18:08)

## Scope

The owner asked for a full status update with a self-review, then to wait. This report covers this session only — the question "what is broken with https://paperless-facts.home.lan/" and the order to execute and verify step by step until everything works — and what the session noticed on the way. The first report of the session (`docs/status/2026-12-31_14-10_paperless-facts-door-closed-eleven-days-…`, 14:10) carries the timeline and the evidence; this one adds what changed since 14:10, corrects two claims, and answers the three questions of the self-review in more depth than the first. Between 14:53 and 18:08 the session was idle; nothing else was executed.

**State at 18:08 (commands and artifacts):**

- **The door:** `GET /` through the vHost (TLS, SNI `paperless-facts.home.lan`) answers `302 Found`, `Location: /api/census?format=text`; the cloud mirror answers the same. Caddy `active`, started 09:32:25 (generation 1104's switch), the loaded configuration equal to the rendered one (compared at 13:05, key-sorted adapted JSON).
- **The Gatus record** (`/var/lib/private/gatus/gatus.db`, sudo sqlite3): "Paperless Facts page" made 57 probes between 13:22 and 18:06 CET, none failed; the newest (18:06:34 CET) answered 200 in 43 ms. The check first ran at 09:47:36 CET (it went live with generation 1104); of its 104 probes to 18:06, 103 passed and one failed, at 10:56:41 CET on `lookup paperless-facts.home.lan: no such host` (below the threshold of three, so no page).
- **The tree:** clean at 18:08 and at 18:24. The daemon committed every edit of the session; the last ones (the formatted tables of three documents and the first report) in `801b7358c`, `5cb0e2e2b`, `9c7ffa4b9` at 14:54, the two runbook corrections of this report's writing before 18:24.
- **Correction 1 — the 421 was not harmless, and `strict_sni_host` was not "on by default".** The first report (Scope, item 3) and the session's own note in `docs/services/caddy.md` called the 421 a wart "the browser heals by itself" and the option a default. Both were wrong: the option is opt-in and this tree turned it on (2026-07-03, `a5e688cfe`), and Chrome keeps the coalesced connection in its pool and serves background fetches from it — another session read 95 of those 421s on one connection of `ciview` alone (twelve hours of a five-minute poll), 91 in `dash`, 37 in `quotaboard`, 29 each in `banksync` and `immich`, removed the line from the `servers` block (`9560f7b6d`, 09:21:40, in tree), and it is live since generation 1104 (Caddy restarted 09:32:25). That session replaced the session's 421 note in `docs/services/caddy.md` with its own (the section "421 Misdirected Request … the guard is gone"). The adapted configuration Caddy loaded and the one rendered at 13:05 carry no `strict_sni_host` line, which is the off state.
- **Correction 2 — two stale claims in the runbook the session rewrote.** `docs/services/paperless-facts.md` said twice that the health check's threshold of eight failed probes was "in tree, live from the next deploy"; the rendered Gatus file has carried `failure-threshold: 8` since at least generation 1103 (read on 2026-12-31). The same file called the Gatus API "tokenless, loopback"; it answered `401 token is missing or invalid` to the session's probe at 13:1x. Both corrected at 18:1x (the second with the sqlite read that answers the same question).

**Not verified / not done (and why):**

- **No lint ran over the session's Nix files through the hooks.** The daemon commits with `--no-verify`. Built green: four checks (`integration-registry`, `registry-matrix-drift`, `paperless-facts-units`, `gatus-config-parse`), the harness group `rootredirect`, and three document checks (`features-drift`, `doc-counts`, `registry-matrix-drift`); one evo-x2 toplevel evaluation on the final Nix bytes (the lock worktree, 06:43, rc 0, which forces every eval-time audit). Not run: `statix`, `deadnix`, `nix-import-lint`, the tree's formatter check, and the whole `nix flake check --no-build`.
- **The post-deploy battery was never read for a line about the door** (the door answers 302; a smoke that expects 200 at the root would read it as a failure, one that follows redirects sees the census).
- **The dashboard tile was not looked at on a screen.** The access log shows the dashboard's 567 probes answered 302 and then 200.
- **Whether the 421 is gone from every access log since 09:32** was not re-read by this session; the other session's note says so, and the loaded configuration agrees.

## a) FULLY DONE

1. **The door works.** The registry option `vHost.rootRedirect` (option, the assertion `rootRedirectMisplaced`, the fan-out), the Caddy renderer, the entry's `vHost.rootRedirect = "/api/census?format=text"`, and the third Gatus check "Paperless Facts page"; proven by the scratch Caddy A/B (`RESULT: 0 failed`), eight render pins and five negative legs in `tests/test-integration.nix`, the harness group `rootredirect` (four cases with their control), four door pins in `paperless-facts-units`, the registry matrix row, the wire, and 103 green probes of the check between 09:47 and 18:06 (one failed on name resolution).
2. **The documents:** the runbook of paperless-facts (header, surfaces, two one-liners, three bullets, the two corrections of today), `docs/agents/integration-registry.md` step 6 (the option and the door check for API-only services), `docs/services/caddy.md` (the root redirect helper, the loaded-against-rendered comparison, the validate rule and the repair; the 421 note now the other session's), `docs/agents/nix-flakes.md` (the wave of 2026-12-30 and the repair), `AGENTS.md` (the bullet on the older configuration, the validate as root, and one batch for a producer and its option), `docs/DOMAIN_LANGUAGE.md` ("Door"), `CHANGELOG.md`, `FEATURES.md`.
3. **The rows:** one queue row ("Lock repair: script the repair of a poisoned narHash …"), four library rows (the tile `href` sweep `[decision]`, the float of paperless-facts `[watch]`, `hot-tier.healOwnership` `[blocked:push]`, the lock repair `[ready]`), three rows updated (`docs/todo/services.md:1501`, `:1502`, `docs/todo/pipeline.md:1331`). The TODO gate rc 0 and names none of them; `bash scripts/check-doc-links.sh` rc 0.
4. **The edge was brought back after the session took it down** (d 1), and the two files that caused it are caddy's again (`sudo find /var/log/caddy -maxdepth 1 ! -user caddy` prints nothing).

## b) PARTIALLY DONE

1. **The proof of the session's own Nix files.** Four checks, one harness group and one toplevel evaluation are green; the tree-wide linters and the whole flake check are not run. Remains: `nix build --no-link .#checks.x86_64-linux.statix .#checks.x86_64-linux.deadnix .#checks.x86_64-linux.nix-import-lint`, the formatter check, and `nix flake check --no-build --all-systems` from a frozen worktree (17 to 25 minutes on this box). Blocker: none; not done because the owner asked for this report. Effort: S to M.
2. **The battery has no line the session knows of for the door.** Remains: read `scripts/post-deploy-check.sh` for the paperless-facts section, add one line that follows redirects and expects the census, build its check. Effort: S.
3. **The comparison of Caddy's loaded and rendered configuration is a command in the runbook, not a gate** (`docs/todo/services.md:1502`, the owner's choice). Effort: S once chosen.
4. **The validate of the rendered Caddyfile has its safe form, not its place** (`docs/todo/services.md:1501`). Effort: S.
5. **The hot-tier pre-start heals the directory, not its files** (`docs/todo/upstream.md`, `[blocked:push]`). Effort: S upstream, plus a push and a float.
6. **The 421 is fixed by another session** (in tree `9560f7b6d`, live generation 1104); the session's part — the wire proof that the request with another SNI answered 421 — stands, its verdict did not.

## c) NOT STARTED

1. The lock repair script (queue row, `[ready]`).
2. The sweep of every dashboard tile's `href` (decision row; question 1 of (g)).
3. The float of paperless-facts to a rev at or past `0c662d1` (`[watch]`; rides the next lock wave).
4. A VM test that runs the real rendered site in a Caddy the way the scratch proof did (the proof is a script under `~/.cache`, gone with that directory one day).
5. A door check for the cloud mirror `paperless-facts.larsartmann.cloud` (it answers 302 since 09:27; nothing watches it).

## d) TOTALLY FUCKED UP!

1. **This session took every vHost down for 6 min 25 s (09:15:48 to 09:22:13).** `sudo caddy validate` at 09:05, run as root to prove the rendered file before a restart, created the two access logs of the new vHost `stargazer-log` as `root:root 640`; the restart at 09:15:47 stopped the edge and its start died at `setting up custom log 'log113' … permission denied`. Repair at 09:22:13 by `chown caddy:caddy` of the two files and a start. Inside the window 59 Gatus endpoints failed 86 probes and five pollers failed a run. The session's own first report has the timeline; the rule and the repair are in `docs/services/caddy.md` "Ops" and in `AGENTS.md`.
2. **The session called the 421 harmless and wrote that into the runbook and its first report.** It had proven on the wire that a request on a reused connection is refused, and it reasoned that a browser retries; it did not look at what a browser does with a connection it keeps. The access logs of five services showed polling pages stuck on 421s for hours, and another session removed the guard the same morning. Wrong twice in one sentence ("harmless", "on by default"), and confident both times.
3. **The session rewrote two lines of the runbook at 06:4x and left two false claims standing in them for eleven hours** ("in tree, live from the next deploy" for a threshold that was live; "tokenless" for an API that answers 401). It had the Gatus file in hand at 13:1x and did not compare.
4. **An inconsistent pair sat committed for eight minutes (04:20:40 to 04:28:19):** the fan-out of `rootRedirect` before `caddy.nix` declared the option; every evo-x2 evaluation of the tree failed meanwhile.
5. **Two scratch listeners bound every interface of the host for about two minutes** (`http://127.0.0.1:39443` as a site address listens on `*:39443`), for about two minutes in total.
6. **The harness of the proof was wrong three times before it was right** (`strip()` read the wrong variable; a `Host:` header the server did not have, an empty 200 read as a pass; `$!` is a job handle in the tool shell).
7. **A `yq` query for `.failureThreshold` printed the defaults for every check** (the file's keys are kebab-case, `failure-threshold`); caught by reading the YAML before anything was written.
8. **The lock repair was done twice:** another session committed the same hash line at 06:36 while this session cut a worktree at 06:41 and produced the identical line in 2 min 50 s. `git log -- flake.lock` was read at 06:44, after the work.
9. **The session-start discipline was skipped** (no `scripts/session-start-probe.sh`, no boot id); HEAD and the live generation were pinned at every resume instead.
10. **The first close-out (14:53) went out without the linters and without the battery read**, both listed as "could improve" only after the owner asked.
11. **One queue row was minted while the queue stands 91 rows over its ratchet cap** (3,646 against 3,555, the gate's WARN). The header's incident exception covers it; it is said here so the number is not a surprise.

## e) WHAT WE SHOULD IMPROVE

1. **A proof that creates state in the directory of a service is not a read-only check.** `caddy validate` loads the configuration and opens its logs. Impact: High. Effort: a rule (landed), plus the heal of files below.
2. **`hot-tier.healOwnership` should heal the files inside the mount point, not the directory alone** (upstream `nixos-modules`). Impact: High (class of (d) 1). Effort: S, push and float.
3. **The battery should compare Caddy's loaded configuration with the rendered one and restart the unit on a difference.** Two occurrences are on record: the one in `docs/todo/services.md:1502` and today's (about two and a half hours). Impact: High. Effort: S. Category: Verification.
4. **A validate of the rendered Caddyfile as the service user before the switch** (the command is proven). Impact: Medium. Effort: S. Category: Verification.
5. **Every dashboard tile's `href` should end in a 200.** The door was a green tile on a 404 for eleven days; nothing else looks at tiles. Impact: Medium. Effort: M. Category: Monitoring.
6. **The repair of a poisoned lock hash as a script** (queue row). Impact: High (seven hours of cold evaluations lost today; three minutes once scripted). Effort: S. Category: Tooling.
7. **A daemon lock wave that verifies its floats before it commits** (`docs/todo/pipeline.md:1331`, `:1332`). Impact: High. Category: Upstream.
8. **A diagnosis of "harmless" needs the client's behaviour, not the protocol's.** The 421 verdict came from the wire; the access logs of five services held the counter-evidence for months. Rule for the next one: before writing "harmless", grep the access logs for the status across all sites (one command: `sudo jq` over `/var/log/caddy/access-*.log`). Category: Method.
9. **A document line that is rewritten is compared with the system, line by line, while the file is open.** Two false claims stood in lines the session edited. Category: Method.
10. **The scratch proof of a vHost change belongs in a VM test**, so it runs again when the renderer changes. Impact: Medium. Effort: M. Category: Tests.
11. **A door check for the cloud mirror** (the same entry, the same three lines). Impact: Low. Effort: S. Category: Monitoring.
12. **The Gatus API asks for a token; the runbooks that quote the tokenless curl need the sqlite form or a token path.** Impact: Low. Effort: S. Category: Documentation.

## f) UP TO 50 THINGS TO GET DONE NEXT

1. Run the linters no hook ran over the session's Nix files: `statix`, `deadnix`, `nix-import-lint`, the formatter check; then `nix flake check --no-build --all-systems` from a frozen worktree. Priority: high. Effort: S to M.
2. Read `scripts/post-deploy-check.sh` for the paperless-facts section and add a door line that follows redirects and expects `Documents:`; build its check. Priority: high. Effort: S.
3. The Caddy comparison gate (`docs/todo/services.md:1502`), on the answer to (g) 2. Priority: high. Effort: S.
4. `hot-tier.healOwnership` heals files (upstream), on the answer to (g) 3. Priority: high. Effort: S, push, float.
5. The lock repair script (queue row "Lock repair: …"). Priority: high. Effort: S.
6. The lock wave verification (`docs/todo/pipeline.md:1331`, `:1332`). Priority: high.
7. The validate step as the service user (`docs/todo/services.md:1501`). Priority: medium. Effort: S.
8. The tile `href` sweep, on the answer to (g) 1 (`docs/todo/services.md`, decision row). Priority: medium. Effort: M.
9. A VM test that loads the real rendered site in a Caddy and asserts the redirect, the census and the untouched paths. Priority: medium. Effort: M.
10. A door check for `paperless-facts.larsartmann.cloud`. Priority: low. Effort: S.
11. Float paperless-facts at the next lock wave and read the sync unit's written bytes (`[watch]` row). Priority: low.
12. The existing row "paperless-facts: give the hourly sync a freshness stamp and watch its age" (`TODO_LIST.md:832`). Priority: medium.
13. Add to `docs/agents/monitoring.md` (or the Gatus runbook) that the API asks for a token since 2026-12-31 and name the sqlite read; grep the runbooks for `9410/api` and correct each. Priority: low. Effort: S.
14. A read of the fleet's alert noise: the Gatus database held 100 to 250 failed probes per ten minutes all day for reasons outside this session; the standing-failure read of the battery (`STANDING: N`) names them. Priority: medium. Not this session's.
15. A second door in the same class may exist: the sweep of item 8 is the answer; until then every tile whose service is an API is suspect, and the place to look is the registry's list of services without a page of their own. Priority: medium. Effort: M.
16. Record in `docs/CONTRIBUTING.md` the two method rules of (e) 8 and 9. Priority: low. Effort: S.
17. The evidence of the scratch proof (`~/.cache/paperless-facts-triage/`) into the tree as the test of item 9, or dropped. Priority: low.

## g) QUESTIONS FOR THE OWNER (up to 3)

1. **Should every dashboard tile's `href` be checked to answer 200 (or a redirect that ends in 200), and should that page or only report?** One Gatus check per tile pages on a closed door (the paperless-facts door would have paged on day one); one battery line is silent between deploys. Which alert load you want is not in the tree.
2. **Where should the comparison of Caddy's loaded and rendered configuration live:** a post-deploy battery section that restarts the unit on a difference (my recommendation), or an ordering in `caddy.nix` that keeps a self-restarted unit from reading `/etc` early? The row `docs/todo/services.md:1502` is an open row of yours.
3. **May `hot-tier.healOwnership` in `nixos-modules` chown the files inside the mount point as well?** It changes the collection's contract check and negative harness, and needs a push and a float of the input.

## Self-review

**What did you forget?**

- That a browser keeps a connection: the 421 verdict stopped at the protocol.
- That the lines I rewrite are mine from then on: two false claims stood in the runbook's Gatus row for eleven hours after I rewrote it.
- The hooks: nothing ran `statix`, `deadnix`, `nix-import-lint` or the formatter check over my Nix files, and the first close-out did not say so.
- The battery: a new door that answers 302 may meet a smoke that expects 200; I never read it.
- The linters of the documents I did not format: `docs/agents/integration-registry.md` must stay as generated (byte-identical to `nix build .#registry-matrix`), so it will keep failing `dprint check`; I should have written that into the file's header or the formatter's excludes so the next session does not "fix" it and break the drift check.
- The queue's ratchet: I minted one row at 91 over the cap and said so only here.
- The cloud mirror: it answers the redirect and nothing watches it.
- The session-start probe and a boot id at every resume.

**What could you have done better?**

- Not run `caddy validate` as root. The unit's own start would have created the two logs as caddy; the rendered file had been adapted already.
- After the failed start, `stat` the file the journal named, with sudo, in the first minute. Five of the six minutes went into a listing my user could not read and I misread as empty.
- Read `git log -- flake.lock` before cutting the lock worktree.
- Write "harmless" only after the access logs of every site were read for the status.
- Compare each rewritten runbook line with the live system before leaving the file.
- Run the linters right after the last Nix edit, not after being asked.

**What could you still improve?**

- Everything of (f) 1 to 3 and 5 is mine to do without a decision: the lint pass, the battery line, the lock repair script.
- The VM test of the scratch proof ((f) 9) would turn today's evidence into a standing check.
- The two method rules of (e) 8 and 9 belong in `docs/CONTRIBUTING.md` so they outlive this session.
- The note that `docs/agents/integration-registry.md` is generated and must stay unformatted, where the formatter's reader will find it.

**What is still open?**

- (b) 1 to 6, (c) 1 to 5, and the three questions of (g). Nothing is broken: the door is green, the edge is up, the tree is clean.
