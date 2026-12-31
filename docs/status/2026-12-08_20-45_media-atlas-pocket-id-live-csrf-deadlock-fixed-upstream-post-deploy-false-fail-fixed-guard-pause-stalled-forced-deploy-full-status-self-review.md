# media-atlas signs in through Pocket ID (live since generation 1042), the upstream test deadlock is fixed, a false red in post-deploy is fixed, the forced-deploy stall is root-caused; the CV lockstep stays blocked by a foreign dependency wave

**Report time:** 2026-12-09 12:55 CET (named for the 2026-12-08 20:45 close it never reached: two provider usage limits cut the
session, the first on 2026-12-07 at 21:10, the second on 2026-12-08 at 20:35). **Pinned:** SystemNix `c14819941`, live generation
`system-1043` (`67h6lzd4`), media-atlas master `12dc1c9` (102 commits ahead of origin), CV `505af3520` (= origin/master),
browser-history `1352860`. **Deployed by this session:** nothing (a forced deploy of another session carried the wiring live).

**Task:** "Make sure /home/lars/projects/media-atlas is properly connected to OAuth!" Pocket ID at `https://auth.home.lan` is the sole
IdP (Layer 1, native OIDC). Continuation orders: manager mode with Z.ai subagents, ONE item per prompt, at most four in flight,
CV and browser-history edits allowed through subagents; then "resume Subagents and wait for all to be done".

## §0 Executive summary

- **The door is LIVE.** Generation 1042 switched on 2026-12-07 at 21:51 (a `DEPLOY_FORCE_PRESSURE=2` deploy of tree revision
  `f8bdba54f`, log `/var/log/systemnix-deploys/2026-12-07_21-17-44.log`, battery `149 passed, 14 warnings, 0 failed`). The hub runs
  `atlas-dda43cd` with `--auth-oidc-issuer https://auth.home.lan --auth-oidc-client-id media-atlas` and a secret delivered through
  `LoadCredential`. Door probe 2026-12-07 22:17:56 and again 2026-12-08 19:34 on generation 1043: `page=200 button=yes begin=302
  issuer=302 register=404`, verdict `media-atlas Pocket ID door: login page links the sign-in, begin redirects to the issuer with the
  registered client and callback, Pocket ID accepts the authorization request, registration closed`.
- **The owner step that remains:** the hub still holds no account (`identity.db`: `users_view` 0 rows, `user_sessions` 0 rows on
  2026-12-07 22:30 and on 2026-12-08 19:38). The FIRST Pocket ID login at `https://map.home.lan` creates the single account
  (`--auth-max-users 1`). No allow-list exists.
- **Upstream deadlock fixed** (media-atlas, local master, unpushed): `go test ./...` passes again at `a391b91` in 50 s.
- **One false red fixed in tree:** the post-deploy leg printed that healthy verdict behind `FAIL` in the 1042 deploy log.
- **One deploy blocker root-caused:** the memory guard's IO-PAUSE SIGSTOPped the nix-daemon worker of the 16:06 forced deploy for
  the full 3600 s cap; that deploy died after 5093 s with an otherwise green battery.
- **Not done:** the CV rev-pin lockstep (a foreign, uncommitted dependency wave has sat in the shared CV tree since 2026-12-08 18:11),
  the repository-prescribed golangci-lint run for the media-atlas change (the environment could not carry it), and every push.

## Addendum 2026-12-09 14:45: the hub is stopped by hand, the owner's 2026-12-08 21:48 sign-in failed inside Pocket ID, root-caused

**The verdict of §0 is corrected.** §0 calls the door LIVE and leaves one owner step. Two readings of 2026-12-09 change that: the hub is
stopped (its login page answers 502), and the sign-in the owner tried on 2026-12-08 did not complete. The wiring is not at fault. Pocket ID,
the sole IdP, refused the authorization with `SQLITE_BUSY` under the IO storm. A complete sign-in has still never happened live.

| Finding                                                               | Evidence (read-only, 2026-12-09 13:55 to 14:25, SystemNix `aae35ec09`, generation 1043, boot `9d597963`)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| --------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| The hub is DOWN since 2026-12-09 03:07:20, by a hand stop             | `systemctl show media-atlas.service`: `ActiveState=inactive SubState=dead UnitFileState=enabled Restart=always Result=success NRestarts=0`, `ActiveEnterTimestamp` 2026-12-08 19:01:58 (the 18:51 switch of generation 1043 had started it again), `InactiveEnterTimestamp` 2026-12-09 03:07:20. sudo journal: `TTY=pts/82 ... COMMAND=systemctl stop media-atlas.service` at 03:07:12; the same terminal stopped `overview.service` and `cv-agent.service` at 03:05:58, `pts/74` stopped `hermes.service` at 03:08:02. `GET https://map.home.lan/health/ready` through Caddy: `HTTP/1.1 502 Bad Gateway` at 14:22:16. NOT restarted by this session (a hand stop is the owner's storm containment). Start: `sudo systemctl start media-atlas.service`.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| The owner's two sign-in attempts of 2026-12-08 failed                 | Hub journal (journald ran 103 s late): `GET /auth/oauth/pocket-id/callback status=302 duration=137.506µs client_ip=192.168.1.22` at 21:50:32.402 and `duration=118.016µs` at 21:50:32.781, each followed by `GET / status=200`. The hub's life log holds exactly two `oauth_login_begin` from `192.168.1.22` (the other 428 of 430: 426 from `127.0.0.1`, the gatus check; 2 from a local probe). Pocket ID's journal for the same two requests (app time 21:48:48 and 21:48:58, `client_id=media-atlas`, `ip=192.168.1.22`, `referer=https://map.home.lan/`, Chrome on macOS): `ERR Failed to authorize request app=pocket-id version=2.19.3 error="database is locked (5) (SQLITE_BUSY)"`, then `HTTP request completed ... status=303 method=GET path=/authorize`, `latency=5.031880686s` and `6.323947732s`. Pocket ID answered an authenticated authorize with an error redirect, so the callback carried no `code`.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| Why the hub's log says nothing                                        | `usermgmt/v4.21.1`, `usermgmt/oauth2_http.go`, `handleOAuth2Callback`: `code == "" \|\| state == ""` calls `oauth2Error(w, r, 400, "code and state query parameters are required")`, which redirects 302 to `/?error=<message>` (media-atlas sets `OAuth2ErrorURL: "/"`, `internal/identity/bundle.go:102`) and logs nothing. The IdP's `error` and `error_description` are never read: the module's non-test code takes only `user_id`, `credential_name`, `format`, `code` and `state` from queries. `oauth_login_failed` (the state check) was never reached: 0 such lines. The hub's life log (3171 lines) holds 8 lines above INFO, none about the sign-in: two boot WARNs (next row) and five `ERROR loginpage: render error="context canceled"` beside `GET /` renders of 1.76 s, 10.78 s, 3.55 s and 3.18 s (a client gave up on the login page under the storm: 20:46:15, 21:38:11, 02:58:16, 02:58:44, 02:59:44), plus `WARN readiness lost reason=engine failed=1` at 02:59:24 (recovered 03:01:50). Nothing renders the `error` query either, so the owner most likely saw the bare login page (not observed in a browser).                                                                                                                                                                                                                                                                                                                                                                                                                       |
| The deployed hub's CSRF cookie has no `Secure` flag                   | Boot WARN of the deployed build, 2026-12-08 19:01:58: `WARN httputil: CSRFConfig: Secure is false ... CSRF cookies will be sent over plain HTTP`. At the locked rev `dda43cdc4` the hub derives only the SESSION cookie's flag from `--auth-public-url` (`internal/identity/bundle.go:97`, `Secure: new(derived.Secure)`); `internal/identity/csrf.go` (`csrfConfig`: Secure CSRF cookies plus trusted loopback proxies for an https deployment) does not exist there and landed on media-atlas master in `0bc9c40` (2026-12-07 03:52, unpushed, 300 lines with tests). Not a sign-in fault (the sign-in is a GET redirect chain); it touches `POST /logout` and the admin panel. Rides the lock float (services row "Float the SystemNix lock ..."). The second boot WARN, `admin panel is mounted but nobody holds admin`, is the empty account table.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| Scope: every Pocket ID client, nothing completed since 12-08 11:56:45 | How to read the endpoint: 303 is the redirect back to the client, for a completed authorization and for every failure alike; an unauthenticated request that needs a sign-in gets 302 to `/interaction`. A 303 with no failure line within 2 s is a completed authorization (per day: 12-06 7, 12-07 0, 12-08 1, 12-09 0; the five 303s of 12-07 are curl negative tests; every completed one came from the owner's Mac, 27 to 197 ms). Since 2026-12-08 18:55:31 (read until 16:45 on 12-09): 74 `Failed to authorize request` lines (27 `database is locked (5) (SQLITE_BUSY)`, 47 `context canceled`, callers that gave up while it stalled) and 26 `invalid_client` rejections from the client lookup itself (`Failed to create authorize request`, 20:29 to 22:07 on 12-08, crm and browser-history, none since). The three latest failures are 2026-12-09 15:04:31 (crm), 15:05:32 and 15:06:03 (browser-history), all `database is locked`, sent by a Go HTTP client on evo-x2 without a session (automated, not the owner), after 13 hours without a lock line: quiet hours do not prove recovery, the IdP still refuses authorizations under IO pressure (io PSI some avg10 69 % at 16:26). At 16:45 an unauthenticated `GET /authorize` for `media-atlas` answered `302` to `/interaction`: the client row is present. The lock episode itself is owned by `docs/status/2026-12-09_02-43_gen-1043-deploy-of-2026-12-08-reviewed-switch-restarted-nine-hand-stopped-units-pocket-id-sqlite-busy-episode-over-storm-on-status-self-review.md` (§f.1). |
| What a retry needs, checked statically                                | Pocket ID discovery (read 14:12): issuer `https://auth.home.lan`, token endpoint `/api/oidc/token`, auth methods `client_secret_basic, client_secret_post, none`, PKCE `S256`. Client row: PKCE on, `requiresReauthentication` false (`modules/nixos/services/pocket-id.nix:258`), no user or group restriction in the provisioner's client attributes. Hub unit: `PrivateNetwork=no`, `IPAddressDeny` empty, `RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX`, `SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt`; `auth.home.lan` resolves to 192.168.1.150 and its certificate (`CN=home.lan, O=DNS Blocker`, issuer `dnsblockd-CA`) verifies against that file (`Verify return code: 0`). The client secret is read at boot (`internal/identity/oidc.go`, `readSecretFile`), so the running hub had it. NOT proven live: the callback half (token exchange, userinfo, account creation); it is covered only in-process by media-atlas tests against a stub IdP (`TestZZHTTPSPostureOIDCLoginWithoutCustomLogger`).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |

**Done in this pass (2026-12-09 13:55 to 15:10):**

1. Root cause of the failed sign-in, from the two journals (above). The hub-side wiring needs no change for the retry.
2. media-atlas, local master (push pending): the hub logs the identity provider's error when a sign-in comes back without a code
   (observe-only line in the `forwarder` of `internal/cli/serve_auth.go`, `logOAuthCallbackOutcome`, never the values of `code` or
   `state`): landed on local master `66b7995` (three tests, `TestOAuthCallbackDiagnostic`, `...Trigger`, `...Sanitize`; the daemon's sweep
   left a non-compiling intermediate commit, `10771cc`, superseded by `66b7995`). Verified twice: subagent run and this session's own run at
   master `ee017f8`: `go build ./...` rc 0, `go vet ./internal/cli/` rc 0, `go test ./internal/cli/ -run OAuthCallback -count=1` PASS
   (5.128 s, 14.5 min wall under IO pressure); the subagent's whole-package run: `ok ... 21.029 s`. Not live: push, lock float and deploy.
3. Rows: `docs/todo/services.md` "media-atlas: first Pocket ID login ..." carries the state (hub stopped, retry conditions);
   `docs/todo/upstream.md` carries the library-level fix as an owner decision (fourth new row of this session, the live-failure exception
   of the queue header).
4. Runbook: `docs/services/media-atlas.md` "Pocket ID sign-in" has the bounce signature and the diagnostic order.

**Not done, owner steps:**

1. Start the hub (`sudo systemctl start media-atlas.service`), then sign in once at `https://map.home.lan`. Retry only while Pocket ID is
   calm: `journalctl -u pocket-id --since -30min --no-pager -o cat | grep -c "database is locked"` prints 0. That is necessary, not
   sufficient: three automated requests failed with the lock at 15:04 to 15:06 on 12-09 after 13 quiet hours.
2. If it bounces again: `journalctl -u pocket-id --since -15min --no-pager -o cat | grep -A1 "Failed to authorize"` names the IdP error
   (read the app timestamp, journald lags under load); the hub side shows in `journalctl -u media-atlas --since -15min`.
3. Decide the library fix (upstream row): one change in cqrs-htmx `usermgmt` serves media-atlas, crm and browser-history.
4. Unrelated, found while pinning the tree and NOT touched: commit `e54163cf5` (auto-commit daemon, 2026-12-09 13:49:17) holds
   `data/metastore/000001.vlog` (2147483646 bytes), `00001.mem` (134217728) and `DISCARD` (1048576): a parca 0.29.1 trial of another
   session (pid 3920022, started 13:48:03 by the crush process 1576278 with `--enable-persistence`, working directory = this repo)
   wrote its store into the repo root. The commit is not on origin (master ahead 3) and a push will be refused by GitHub's 100 MB
   limit until it is rewritten out; the store is still open (6 fds), so every later change lands in new commits.

**Self-review (this pass):** all numbers above come from captured logs under `~/.cache/media-atlas-oidc/rc/` (`atlas-life.log`,
`pid-since-2205.log`, `pid-2144-2200.log`, `oidc-discovery.json`), counted with `grep -c` (no `head` truncation). The first reading of the
303 count (15 since 22:05) used the wrong field order (`status` precedes `path` in Pocket ID's lines) and printed nothing; the corrected
query is the one quoted. "Silent login page" is read from source, not seen. Whether an authenticated authorize succeeds NOW is untested:
nobody has tried since 01:27. The parca attribution is from `/proc` (cmdline, cwd, parent chain), not from a shell history.

## §a FULLY DONE (every line was a command run and read back)

1. **Live wiring verified** on generation 1042 at 2026-12-07 22:17: hub pid 4079332, `readlink /proc/<pid>/exe` =
   `atlas-dda43cd/bin/atlas`, argv `serve --db /var/lib/media-atlas/atlas.db --addr 127.0.0.1:8493 --auth-public-url
   https://map.home.lan --auth-max-users 1 ... --auth-oidc-issuer https://auth.home.lan --auth-oidc-client-id media-atlas
   --auth-oidc-client-secret-file=<credential>`.
2. **Client and credential verified:** `pocket-id-provision` journal 21:51:26 `Created client 'MediaAtlas' with ID: media-atlas`,
   `Secret written to /var/lib/pocket-id/client-secrets/media-atlas`; the file is `-rw-r----- 1 pocket-id pocket-id 33`; the
   provisioner ran again at 21:59:14 (`Client 'MediaAtlas' already exists (ID: media-atlas). Updating...`) and the hub restarted
   21:51:28 and 22:02:05.
3. **Door probe** (`scripts/lib/media-atlas-auth-gate-probe.sh` through `media_atlas_oidc_probe`): rc=0 with the statuses above.
   The hub journal of 2026-12-08 19:36 to 19:38 shows the gatus check hitting `/auth/oauth/pocket-id/begin` every minute, 302.
4. **Anchors of generation 1042:** the activation ended with status 4 (`pim-sync.service` failed, another session's unit); deploy.sh
   self-repaired the profile (`✓ anchor repaired`, `system-1042`) and printed `✓ Boot-entry anchored: the loader's preferred entry
   boots the running system` (log lines 705 to 710).
5. **Post-deploy false red fixed and pinned.** Cause: `scripts/post-deploy-check.sh` pre-set `media_atlas_oidc_rc=1` before an `||
   rc=$?` that only writes on failure, so a healthy probe was graded FAIL (deploy log line 986). Fix: the leg starts at 0 (commit
   `1e621720f`). Pin: `scripts/test-post-deploy-probe-fixtures.sh` now extracts the call site and grades it with a stubbed probe in
   both directions; green on the fixed file, red on a copy with the old pre-set (`BAD: healthy probe prints PASS: got 'FAIL stub
   verdict'`). Suite: `post-deploy probe fixtures: 211 passed, 0 failed`, rc=0.
6. **Negative tests run** (not run when they were written): `CASES=mediaatlasoidc bash scripts/negative-test-lints.sh` from the
   frozen worktree at `75ce9f761`: `7 passed, 0 failed` in 1304 s; the five mutations (`issuer-drifted`,
   `client-id-renamed-both-sides`, `pkce-disabled`, `provider-key-renamed`, `hub-passkey-only`) threw the audit marker, the
   comment control stayed green, the pristine-eval control is green.
7. **media-atlas deadlock fixed upstream** (commits `b5e0d87` 18:52, `1f3fb52` 19:50, `aa0fe60` 20:08 on 2026-12-07, by a
   subagent that died on the provider limit before reporting): `withoutInsecureCSRFWarning` in `internal/identity/csrf.go` no
   longer wraps the slog default handler, it wraps the standard logger's writer with `insecureCSRFLineFilter` behind
   `insecureCSRFFilterMu`; `csrf_stock_logger_test.go` is the regression test (stock logger asserted by reflected type name,
   20 s watchdog); `AGENTS.md` gained the rule "Logger globals: no `slog.SetDefault` outside boot". Verified by me at the tree
   state of 2026-12-07: `go test -race ./internal/identity/` ok 6.939 s; `./internal/cli/` ok 15.5 to 15.7 s in five runs; the
   whole suite `ok` for 8 packages in 50 s from a frozen worktree at `a391b91`. Red leg from the subagent's saved logs: `exit=124
   elapsed=90s`, and the watchdog text `a record logged after Mount did not return within 20s`. Cheap verdicts at `bc42e9c`:
   `gofmt -l` prints nothing, `go vet ./internal/identity/` rc=0.
8. **browser-history tip compiles:** `go build ./...` rc=0 and `go vet ./api/` rc=0 at `1749378` in the main checkout (a detached
   worktree cannot resolve the `go.work` replace `../cqrs-htmx/adminui`; 4 commits ahead of origin on 2026-12-08 19:34).
9. **Docs landed** (daemon commits `9f214761d`, `8bd13a6a0`, `43ac9fd09`): runbook section `## Pocket ID sign-in (OIDC, Layer 1,
   live 2026-12-07)` in `docs/services/media-atlas.md` with a superseded banner, two rows marked done and one item marked
   superseded in the older "Session login" section; `docs/agents/sso-dns.md`: MediaAtlas in the Layer 1 row, the systemd-credential
   variant sentence, the SLO enumeration; two `CHANGELOG.md` bullets at the top of the list.
10. **TODO library brought in line:** `docs/todo/services.md` rows "wire the hub's Pocket ID login", "register the owner passkey"
    and "contain the open-registration window" closed with done notes, row "finish the M11 switch" stamped; two rows added ("first
    Pocket ID login ... allow-list decision open" `[blocked:user]`, "Float the SystemNix lock off the three held-back inputs once
    their upstream fixes are pushed" `[blocked:push]`); `docs/todo/upstream.md` rows on the begin-route panic and the three-past
    lock float closed; `docs/todo/stability.md` gained the decision row on IO-PAUSE stalling a deploy. `bash
    scripts/check-todo-system.sh` rc=0 (`OK: TODO queue/library structure clean`; its 145 unharvested-report WARN and DRIFT lines
    predate this session).
11. **Scratch worktrees removed:** SystemNix `~/.cache/media-atlas-oidc/wt`, media-atlas `csrf-red-wt`, `upstream-wt`,
    `bh-tip-wt`.
12. **The nix sandbox copy of the fixture suite fixed.** `nix build --no-link
    .#checks.x86_64-linux.post-deploy-probe-selftest` failed first (`cp: cannot create regular file
    '.../mut/lib/media-atlas-auth-gate-probe.sh': Permission denied`, `214 passed, 1 failed`): Leg F copied the
    lib over a read-only previous copy (store files are 0444), so every mutation after the first ran against a stale
    mutant. Reproduced on a local read-only staging with the committed script (`216 passed, 1 failed`, same lines). Fix in
    `scripts/test-post-deploy-probe-fixtures.sh`: `cp -f`, `chmod u+w`, and a fail-closed `bad` when the copy cannot be
    refreshed. The fixed script passes `217 passed, 0 failed` on the read-only staging, on the normal tree and in the sandbox;
    `post-deploy-probe-selftest`, `deadnix` and `statix` build rc=0 from HEAD plus that edit (89 s).

## §b PARTIALLY DONE

1. **The repository-prescribed golangci-lint run for the media-atlas change is unproven.** `buildflow -s golangci-lint
   --format finding` (2026-12-08 20:24) timed out loading packages after 5 minutes (`context deadline exceeded`) after the
   buildflow preflight FAILed its `GOMODCACHE=/mnt/buildcache/go-mod` probe (dead-mount class); it scanned 0 files. dprint has
   no Go plugin in that repository (`No files found to format with the specified plugins`), so the format and static verdicts are
   `gofmt -l` (prints nothing) and `go vet ./internal/identity/` (rc=0). The dry run of the same evening lists three error
   findings, none in the three identity files: docs-gates cadence, `internal/cli/serve_test.go` 364 lines over 350, and
   `AGENTS.md has 221 lines (maximum: 220)`. That last one WAS ours: commit `1f3fb52` took `AGENTS.md` from 211 to 220 lines
   with the nine-line "Logger globals" rule, which buildflow's counter reads as 221; at master `12dc1c9` the file is 218 lines
   again (other sessions' edits), so the finding is gone without action. The repository's record for the fix exists (CHANGELOG
   `### Fixed`, lines 313 to 319).
2. **The CV repair is not done and is owner-gated now.** Attribution corrected: the three moved pins (go-cqrs-lite, cqrs-htmx,
   go-business-rules), their lock nodes and the new first vendorHash `sha256-ft1iR9k+...` in `nix/packages.nix` belong to the
   foreign dependency wave, not to my subagent (its report: it changed no line; the mtimes 19:48 to 20:14 bracket its first
   read at 19:50:39). The FOD failure's real cause, read from `~/.cache/media-atlas-oidc/cv-fod.log` (rev `9dbdad651`): 165
   third-party `/go.mod h1:` lines that `go mod tidy` removes; they were dropped by `240f85d8a` on 2026-12-06 03:50 and re-added
   by daemon carrier commits `c964f99c7`, `47180258f`, `7a5b1cd43` (2026-12-06 21:48 to 2026-12-07 00:32), and they are a
   strict subset of the 168 lines the sibling branch `fix/go-sum-tidy-20261207` (`73b78f49f`) removes. The go-credentials-store
   and go-daemon lines are exempt in `tidyAssertExempt`, so moving the two pins alone cannot clear the error: a COMMITTED go.sum
   tidy must land first, then the two pins (`flake.nix` lines 76 and 81, to `00465f4a3814178bc63cf7f33a51c748f373be7a` and
   `d0b82592d541fcc3fac8630440ed82cc5a3ba4ee`), the lock, the vendorHash and the proofs. Why no agent can land it:
   `/home/lars/projects/CV/.tq/daemon-pause` has existed since 2026-12-07 07:02:50 (the pma journal: `flush: skipping paused
   repo project=/home/lars/projects/CV`; the last auto-commit in CV is `fce9f05a9` of 2026-12-07 06:51), and about 100
   files are dirty from other sessions. `nix run .#refresh-vendor-hash -- --check` refuses that graph (`ERROR: go.mod/go.sum is
   dirty`). SystemNix keeps cv at `ad887fe65`, which builds.
3. **Pushes** (media-atlas 102 commits ahead, CV, browser-history 4 ahead) are the owner's; until they land the SystemNix lock
   stays held at media-atlas `dda43cdc4`, cv `ad887fe65`, browser-history `e40814c06`, and every lock wave re-floats onto the tips.

## §c NOT STARTED

1. Comment notes in `flake.nix` on the three held-back inputs (the hold is documented in the runbook, the CHANGELOG and the library
   row instead; a comment in the input registry would rot).
2. Productizing the lock rollback helper (`~/.cache/media-atlas-oidc/rollback/lock-rollback-n.sh`) into `scripts/`; deliberately
   not harvested, the tree is cached and green with the hold.
3. The plan execution note in the media-atlas repository (a subagent is on it).

## §d TOTALLY FUCKED UP

1. **I shipped the post-deploy leg with the pre-set exit code** on 2026-12-07 morning. The fixture suite exercised the probe
   library, never the call site, so the first live run of the leg printed a false FAIL into a deploy log. Found by reading that log
   the evening it deployed.
2. **I described the CV tree as "only career-pipeline tests dirty" from a `git status --short | head -8`** and sent a subagent into
   it with that premise. The truncation hid the dependency wave. A status that was cut short is not a status.
3. **Two subagents died on provider limits mid-task** (the csrf fix before its report, the CV repair after partial edits in a
   shared tree) and two doc subagents died right before reporting. Their work had to be reconstructed from logs, file mtimes and
   diffs. A subagent that edits a shared tree needs an edit journal on disk, not only a final report.
4. **My patient deploy waiter fired twice and was refused twice** (exit 12: io PSI 22.82% with `sdb` at 102%; then a fully green
   22-minute battery followed by io PSI 40.16% at the re-check) and gave up at 22:14 after four hours while another session's forced
   deploy held the lock. The unforced path was never going to win a day of continuous storms; saying so at 18:44 instead of 22:14
   would have given the owner the force decision three and a half hours earlier.
5. **This report is 16 hours late**, and two library rows cited it before it existed.
6. `${PIPESTATUS[0]}` in the tool shell again: one exit code lost, re-run with a direct `$?`.
7. **I attributed the three CV pin moves to my subagent from file mtimes alone** and wrote it into the draft of this report; its
   report says it changed no line. Leaving the tree untouched was right, publishing the attribution was not.
8. **The fixture suite's Leg F never ran in the nix sandbox before today** (it was written on 2026-12-07 and only ever run from a
   writable checkout), so a check that could not pass sat in the tree for two days.

## §e WHAT WE SHOULD IMPROVE

1. deploy.sh should notice a SIGSTOPped nix-daemon worker while §11 is silent (`ps -o stat= -p <worker>` printing `T`) and name
   the guard pause, instead of waiting for the 3600 s cap (decision row in `docs/todo/stability.md`).
2. Every post-deploy leg that is graded from a probe's exit code needs a call-site pin like the one added here; a library-level
   fixture cannot see a pre-set variable.
3. Subagent prompts for shared-tree edits: require a journal file under `~/.cache/<topic>/edits.log` (path, old, new) written
   before each edit, so a dead agent's work is attributable without forensics.
4. Never truncate `git status` before describing a tree to a subagent.
5. A waiter needs a falsification condition (N refusals or a day of trips means the unforced path is closed): stop and report
   instead of burning the window.

## §f Up to 50 things to get done next

1. Owner: first Pocket ID login at `https://map.home.lan` creates the single account; decide on an allow-list. Harvested:
   `docs/todo/services.md` "media-atlas: first Pocket ID login at https://map.home.lan creates the single account slot,
   allow-list decision open" (`[blocked:user]`).
2. Owner: push media-atlas, CV and browser-history, then float the SystemNix lock node by node. Harvested: `docs/todo/services.md`
   "Float the SystemNix lock off the three held-back inputs once their upstream fixes are pushed" (`[blocked:push]`).
3. Owner: rule on the IO-PAUSE versus running deploy question. Harvested: `docs/todo/stability.md` "IO-PAUSE must not stall a
   running deploy" (`[decision]`).
4. CV: the owner (or the session that owns the dependency wave of 2026-12-08 18:11) commits or discards that wave and lifts or
   keeps the daemon pause; then the go.sum tidy (the sibling branch `73b78f49f` carries it), the two pins, the lock, the
   vendorHash and the proofs. Covered by row 2 above (not separately harvested: no agent can commit in CV while the daemon is
   paused).
5. media-atlas: run the prescribed golangci-lint when the buildcache mount answers. `AGENTS.md` needs no action (218 lines at
   master `12dc1c9`). Deliberately not harvested here: the repository's own queue owns its lint runs.
6. Run `nix flake check --no-build` and the check builds after the two script edits: DONE for the three check builds (`rc=0`, §a
   12); the full `--no-build` walk was not run (it costs about 20 GB RSS on a box that storms).
7. Delete the retired key file `/var/lib/media-atlas/hub-api-key` (owner). Harvested inside row 1's neighbour, the stamped
   "finish the M11 switch" row.
