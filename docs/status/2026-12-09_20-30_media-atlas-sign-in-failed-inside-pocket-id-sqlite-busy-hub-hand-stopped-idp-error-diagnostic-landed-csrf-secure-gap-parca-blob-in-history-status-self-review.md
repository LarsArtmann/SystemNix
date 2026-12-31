# media-atlas Pocket ID sign-in: the owner's two attempts of 2026-12-08 failed inside Pocket ID (SQLITE_BUSY), the hub is stopped by the owner's hand since 2026-12-09 03:07, the hub-side IdP error log line is on media-atlas master, the deployed build's CSRF cookie lacks Secure, a 2 GB blob sits in master history; status and self-review written 2026-12-09 20:30 (evo-x2)

**Report time:** 2026-12-09 20:30:50 CET (Wednesday). **Host:** evo-x2, live generation `system-1043` (`67h6lzd4`), boot `9d597963`. No deploy by
this session. **Pinned:** SystemNix `11eb1ef77` (20:30:50, one dirty file of another session), media-atlas master `fd3ace9` (the diagnostic landed
at `66b7995`; my own verification ran at `ee017f8`). CV and browser-history were not re-read in this pass.

**Request:** continuation of "Make sure /home/lars/projects/media-atlas is properly connected to OAuth!" (manager mode, Z.ai subagents, one
item per prompt, at most four in flight). This pass began with "Check again now!!!!!!!!", then this status report with self-review.

> **Scope line.**
> **Verified here** (read-only unless named; 2026-12-09 13:55 to 19:54 CET): the subagent list (`agent_status`, twice); `git rev-parse`,
> `git status`, `git log`, `git diff` in SystemNix and media-atlas; `systemctl show media-atlas.service` through a probe script; the sudo journal
> for the 03:05 to 03:08 stops; the hub journal from 2026-12-08 18:58 to its stop (3171 lines, captured); the Pocket ID journal from 2026-12-06
> 00:00 to 2026-12-09 19:54 (captured, counted with `grep -c` and an awk census over app timestamps); `GET`s through Caddy with `openssl s_client`
> (hub `health/ready` 502, IdP `healthz` 204, the discovery document, one `/authorize` for `media-atlas`); the IdP certificate chain (`openssl
> s_client`, `x509`); the hub unit's network posture (`systemctl show`); library source at `usermgmt/v4.21.1` (git and the module cache);
> media-atlas source at `dda43cdc4` and at master; `/proc` forensics for the parca process; in media-atlas, the only writes outside docs:
> `go build ./...` rc 0, `go vet ./internal/cli/` rc 0, `go test ./internal/cli/ -run OAuthCallback -count=1` PASS (5.128 s) at `ee017f8`;
> `scripts/check-todo-system.sh` rc 0 four times.
> **NOT verified here:** that a real sign-in completes end to end (needs the owner's passkey and the hub running); whether Pocket ID's authorize
> write works right now (no request since 15:06); what the owner saw in his browser (the login page was read in source, not observed); the whole
> `internal/cli` package in my own test run (the subagent's run: `ok ... 21.029s`); golangci-lint for the media-atlas change (the environment
> cannot carry it); `nix flake check` (no Nix file changed in this pass); the markdown legs of the pre-commit hook (the daemon commits with
> `--no-verify`); the CV and browser-history trees; who sent the three automated authorize requests of 15:04 to 15:06; why journald ran 103 s
> late; everything other sessions reported between 16:40 and 20:30.

## State at 19:54 (2026-12-09)

**OPEN.** The task is not done from the owner's view: his sign-in did not complete and the hub is stopped. The media-atlas wiring is not at
fault in anything read here. What blocks a working sign-in is the identity provider under IO pressure, plus the hub being off.

| Item                      | State                                                                                                                                    | Read        |
| ------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- | ----------- |
| Hub `media-atlas.service` | `inactive` since 2026-12-09 03:07:20 (hand stop); `https://map.home.lan/health/ready` 502                                                | 19:53       |
| Owner's sign-in           | two attempts on 2026-12-08 21:48, both refused by Pocket ID (`database is locked (5) (SQLITE_BUSY)`); no attempt since                   | 14:05       |
| Pocket ID                 | `active`, `healthz` 204; 0 authorize failures and 0 lock lines since 15:07; io PSI some avg10 12.6 %                                     | 19:53       |
| Pocket ID authorizations  | none completed since 2026-12-08 11:56:45 (74 failed writes, 26 `invalid_client` rejections since 18:55:31)                               | 16:45       |
| media-atlas client row    | present: unauthenticated `/authorize` answered 302 to `/interaction`                                                                     | 16:45       |
| media-atlas master        | diagnostic landed (`66b7995`), CSRF posture fixed since `0bc9c40`; push, lock float and deploy pending                                   | 20:30       |
| SystemNix lock            | still media-atlas `dda43cdc4`, cv `ad887fe65`, browser-history `e40814c06` (not re-read in this pass)                                    | 12-09 13:05 |
| SystemNix history         | commit `e54163cf5` holds a 2147483646-byte blob; files removed at 19:13, commit still an ancestor of master, 51 ahead of origin at 19:53 | 19:54       |
| Docs of this pass         | report addendum, README, two runbooks, `sso-dns.md`, two row updates, one new row: all daemon-committed, TODO gate rc 0                  | 19:53       |

## Timeline (CET)

| Time                        | Event                                                                                                                                                                                                       |
| --------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 12-08 11:56:45              | Pocket ID's last completed authorization (the owner's Mac, 128 ms)                                                                                                                                          |
| 12-08 18:55:31              | first `SQLITE_BUSY` in Pocket ID, four minutes into the switch of generation 1043 (owned by the 02:43 review)                                                                                               |
| 12-08 19:01:58              | the switch restarts the hub; boot WARN `httputil: CSRFConfig: Secure is false`                                                                                                                              |
| 12-08 21:48:48 and 21:48:58 | the owner's two sign-ins: Pocket ID logs `Failed to authorize request ... database is locked` and answers 303 (5.03 s, 6.32 s); the hub's callback answers 302 in 137 µs and 118 µs (journal time 21:50:32) |
| 12-09 01:26:31              | last lock failure of the night (automated request for crm)                                                                                                                                                  |
| 12-09 03:05 to 03:08        | the owner stops `overview`, `cv-agent`, `media-atlas` and `hermes` by hand (sudo journal, pts/82 and pts/74)                                                                                                |
| 12-09 13:48 to 13:49        | another session's parca trial writes `data/metastore` into the repo root; the daemon commits it (`e54163cf5`)                                                                                               |
| 12-09 13:55                 | this pass starts (subagent check, state re-pin)                                                                                                                                                             |
| 12-09 14:45                 | addendum with the first census written (corrected twice afterwards, see self-review)                                                                                                                        |
| 12-09 15:04:31 to 15:06:03  | three automated authorize requests (crm once, browser-history twice) fail with the lock after 13 quiet hours                                                                                                |
| 12-09 15:27 to 15:57        | the diagnostic lands on media-atlas master (daemon commits `afd6b15`, `10771cc`, `b7447cf`, `66b7995`)                                                                                                      |
| 12-09 16:16 to 16:30        | my own verification run at `ee017f8` (build, vet, three tests PASS)                                                                                                                                         |
| 12-09 16:45                 | live `/authorize` for `media-atlas` answers 302 to `/interaction`                                                                                                                                           |
| 12-09 19:13                 | `data/metastore` leaves the tree (another session); the commit and its blob stay reachable                                                                                                                  |
| 12-09 19:54                 | last readings: hub `inactive`, 502; Pocket ID quiet since 15:07                                                                                                                                             |

## a) FULLY DONE

Every line below was a command run and read back in this pass (2026-12-09 13:55 to 19:54).

1. **Subagents accounted for.** Nine dispatches over the whole session: seven finished (massimo, akiko, madeline, betty, tiago, linda, and
   celeste in this pass), one failed after work that was verified earlier (freddy, the CSRF deadlock fix), one was interrupted before its
   first tool call (`atlas-plan-execution-note`, 0 calls; linda redid its job, media-atlas `1b60a64`). Nothing is running.
2. **Why the sign-in failed, from the IdP's own log.** Pocket ID at app time 21:48:48 and 21:48:58: `ERR Failed to authorize request
   app=pocket-id version=2.19.3 error="database is locked (5) (SQLITE_BUSY)"`, each followed by `status=303 method=GET path=/authorize`,
   `client_id=media-atlas`, `ip=192.168.1.22`, `referer=https://map.home.lan/`, `latency=5.031880686s` and `6.323947732s`.
3. **Why the hub's log was silent.** `usermgmt/v4.21.1`, `usermgmt/oauth2_http.go`, `handleOAuth2Callback`: empty `code` or `state` leads to
   `oauth2Error(w, r, 400, "code and state query parameters are required")`, a 302 to `/?error=<message>` and no log line. The module's
   non-test code takes only `user_id`, `credential_name`, `format`, `code` and `state` from query strings (module cache, `rg`).
4. **The hub's whole life log classified.** 3171 lines: 430 `oauth_login_begin` (426 from `127.0.0.1`, the gatus check; 2 from a local probe;
   2 from the owner's Mac), 0 `oauth_login_failed`, 8 lines above INFO: two boot WARNs and five `ERROR loginpage: render error="context
   canceled"` beside `GET /` renders of 1.76 s, 10.78 s, 3.55 s and 3.18 s, plus `readiness lost reason=engine failed=1` (02:59:24,
   recovered 03:01:50).
5. **Census of Pocket ID authorizations.** A 303 without a failure line within 2 s is a completed one: 7 on 12-06, 0 on 12-07 (its five 303s
   are curl negative tests), 1 on 12-08, 0 on 12-09; all completed ones came from the owner's Mac. Since 2026-12-08 18:55:31: 74 `Failed to
   authorize request` (27 `database is locked`, 47 `context canceled`) and 26 `invalid_client` (`Failed to create authorize request`,
   20:29 to 22:07 on 12-08, crm and browser-history, none since).
6. **Hand stop attributed.** sudo journal: `TTY=pts/82 ... COMMAND=systemctl stop media-atlas.service` at 03:07:12; unit
   `InactiveEnterTimestamp` 03:07:20. Not restarted by this session.
7. **Static checks of the hub side, all clean.** Discovery: issuer `https://auth.home.lan`, token endpoint `/api/oidc/token`,
   `client_secret_basic, client_secret_post`, PKCE `S256`. Client row: PKCE on, `requiresReauthentication` false
   (`modules/nixos/services/pocket-id.nix:258`), no user or group restriction; live `/authorize` 302 at 16:45. Unit: `PrivateNetwork=no`,
   `IPAddressDeny` empty, `RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX`, `SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt`; the IdP
   certificate (`CN=home.lan, O=DNS Blocker`, issuer `dnsblockd-CA`) verifies against it (`Verify return code: 0`). The client secret is read
   at boot (`internal/identity/oidc.go`, `readSecretFile`).
8. **The hub-side diagnostic landed** (media-atlas master `66b7995`): `logOAuthCallbackOutcome` in the `forwarder` of
   `internal/cli/serve_auth.go` logs one WARN (`atlas: oauth callback returned by the identity provider with an error`) with `provider`,
   `idp_error`, `idp_error_description` (control characters dropped, clipped to 64 and 200 runes), `has_code`, `has_state`; one INFO when
   `code` or `state` is missing; never the values of `code` or `state`; the response is unchanged. Tests: `TestOAuthCallbackDiagnostic`
   (bounce Location pinned, exactly one WARN, no secret in the output, clipping, single line), `...Trigger` (8 legs), `...Sanitize` (4 legs).
   Verified twice: subagent (`go test ./internal/cli/ -count=1`: `ok ... 21.029s`) and me at `ee017f8` (`go build ./...` rc 0, `go vet
   ./internal/cli/` rc 0, the three tests PASS in 5.128 s, 14.5 min wall under IO pressure). CHANGELOG entry present.
9. **CSRF gap attributed to revisions.** At the locked rev `dda43cdc4` the hub derives only the session cookie's flag (`bundle.go:97`);
   `internal/identity/csrf.go` does not exist there and landed in `0bc9c40` (2026-12-07 03:52, 300 lines with tests).
10. **The 2 GB blob attributed.** `data/metastore/{000001.vlog,00001.mem,DISCARD,KEYREGISTRY,LOCK,MANIFEST}` written at 13:48:03 by parca
    0.29.1 (pid 3920022, `--enable-persistence`, working directory = this repo, parent chain bash 3920013, crush 1576278, sshd), committed by
    the daemon at 13:49:17 (`e54163cf5`); blob `ab7843dd` is 2147483646 bytes, a loose object of 20.7 MB.
11. **Docs, daemon-committed, TODO gate rc 0** (four runs, last 19:53): addendum in
    `docs/status/2026-12-08_20-45_media-atlas-pocket-id-live-csrf-deadlock-fixed-upstream-post-deploy-false-fail-fixed-guard-pause-stalled-forced-deploy-full-status-self-review.md`
    and in `docs/status/README.md`; `docs/services/media-atlas.md` (bounce paragraph, diagnostic order, silent-bounce failure mode, lock
    hold reason); `docs/services/pocket-id.md` (what a user sees during a lock storm); `docs/agents/sso-dns.md` (the two causes of a bounce);
    `docs/todo/services.md` rows "media-atlas: first Pocket ID login ..." and "Float the SystemNix lock ..." updated;
    `docs/todo/upstream.md` new decision row on the library fix.

## b) PARTIALLY DONE

1. **media-atlas Pocket ID sign-in.** Works: the first half (login page, begin, the IdP accepting the request unauthenticated; door probe
   green on generations 1042 and 1043). Open: the second half (token exchange, userinfo, account creation) has never run live; the owner's
   only two attempts were refused by the IdP. Blocker: the hub is stopped by the owner, the IdP fails under IO pressure, a passkey is needed.
   Effort: S for the owner's retry, M if it fails again.
2. **Hub-side diagnostic.** Landed on media-atlas master `66b7995`, not live. Blocker: push (owner), lock float, deploy. Effort: M (float,
   FOD proofs, deploy window).
3. **CSRF `Secure` posture.** Fixed on media-atlas master since `0bc9c40`; the deployed build `atlas-dda43cd` still issues the cookie without
   `Secure`. Same blocker and effort as item 2.
4. **CV rev-pin lockstep.** Not repaired; owner-gated (foreign dependency wave, daemon pause); not re-read in this pass. Effort: M after the
   owner's commit.
5. **browser-history.** Tip compiled at `1352860` on 2026-12-07; push pending; not re-read in this pass. Effort: S.

## c) NOT STARTED

1. The library fix (log the IdP error in the callback, render `error` on the login page) in cqrs-htmx `usermgmt`. Not started: owner decision
   (library-wide or per app), and that repository is outside what this session may edit. Wanted: it serves media-atlas, crm and browser-history.
2. Pocket ID's SQLite lock under IO storms. Owned by the generation 1043 review (its §f.1 and §f.34); no row minted here to avoid a duplicate.
3. Rewriting `e54163cf5` out of master history. Owner step on a shared tree with five or more committing sessions.
4. golangci-lint for the media-atlas change. Blocked: the environment cannot carry the run (buildcache preflight fails under the storm).
5. A sign-in probe that needs no human passkey. Not started: design choice (test identity, virtual authenticator).
6. An alert on IdP-side authorize failures. Not started: gatus stays green through an SSO outage because no check signs in.
7. A size guard on the auto-commit path. Not started: the daemon's code lives in another repository.

## d) TOTALLY FUCKED UP

### d.1 The system

| Item                         | What is broken                                                                                                     | Severity                                                                    | Root cause                                                                                      | Mitigation                                                                      |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------- |
| Hub down                     | `https://map.home.lan` answers 502 since 2026-12-09 03:07:20 (nearly 17 hours at the last reading)                 | blocks users                                                                | the owner's storm containment, by hand                                                          | `sudo systemctl start media-atlas.service` (owner)                              |
| No SSO login completes       | Pocket ID completed no authorization after 2026-12-08 11:56:45; 74 writes failed, 26 `invalid_client`              | blocks every new sign-in of every client                                    | SQLite lock timeouts under the IO storm (generation 1043 review owns the analysis)              | retry in a calm window; real fix not started                                    |
| Silent bounce                | an app on `cqrs-htmx/usermgmt` v4.21.1 returns the visitor to the login page with no reason and no log             | user-facing: the owner saw his sign-in "do nothing"                         | the library reads only `code` and `state`                                                       | media-atlas master logs the IdP error (not deployed); library fix is a decision |
| CSRF cookie without `Secure` | the deployed build issues it without the flag (boot WARN 2026-12-08 19:01:58)                                      | hardening gap: `POST /logout` and the admin panel; the sign-in is untouched | rev `dda43cdc4` derives only the session cookie's flag                                          | fixed on master since `0bc9c40`; rides the lock float                           |
| 2 GB blob in history         | `e54163cf5` holds a 2147483646-byte blob; master is at least 51 commits ahead of origin                            | the next push of SystemNix will be refused by GitHub's 100 MB limit         | a parca trial with the repo as working directory, plus an auto-commit daemon with no size guard | rewrite the commit out before pushing (owner); guard not built                  |
| Green through an outage      | the `MediaAtlas Pocket ID sign-in` and `MediaAtlas login page` checks stayed green while every real sign-in failed | monitoring blind spot                                                       | no check signs in                                                                               | none yet                                                                        |

### d.2 This session (my own)

1. **I wrote a wrong census into five files, and it stayed wrong for 90 minutes.** The 14:45 addendum said "71 of 71 authenticated
   authorizations failed ... nobody has tried since 01:27" and "Pocket ID answers 303 only for an authenticated session". Both halves were
   wrong: three automated requests had already failed at 15:04 to 15:06, and unauthenticated requests fail at the same write. I found it at
   16:37 in a routine last probe and corrected all five places before the final report. Cause: I wrote live counters 90 minutes after reading
   them and inferred "who sent it" without reading `user_agent` and `ip`.
2. **I reported "0 ERROR/WARN lines in the hub's log" from a pattern that could not match.** I grepped `level=ERROR`; the hub writes `ERROR`.
   The real count is 8. Caught while drafting the table, fixed in the report. This is the "validate one known value through the pipeline" rule
   I did not apply.
3. **A security-relevant WARN sat unread for 21 hours.** `CSRFConfig: Secure is false` was in the hub's boot log since 2026-12-08 19:01:58;
   the earlier pass grepped OAuth keywords only. Found today at 14:40.
4. **I wrote five doc statements about the diagnostic as fact while the subagent was still writing the code.** They became true
   (`66b7995`, verified twice), but a failed subagent would have left five false claims in runbooks and the README.
5. **The first reading of the 303 count printed nothing** (wrong field order: `status` precedes `path` in Pocket ID's lines) and I nearly
   took the empty output for "no 303s". Corrected in the next command.
6. **The parca blob reached the owner about three hours after I found it** (13:56 found, final message after 16:40), because the turn ran
   on. It was not urgent enough to drop the task, but it should have led the report the moment the push risk was clear.
7. **I minted a fourth queue row** (`docs/todo/upstream.md`, the library decision) under the header's live-failure exception. A judgement
   call, recorded here so it can be reversed.
8. **Not run by me:** the whole `internal/cli` package (subagent's run only), golangci-lint, the markdown legs of the pre-commit hook.

## e) WHAT WE SHOULD IMPROVE

1. **Read every boot WARN of a unit under investigation, not keyword matches.** Impact: one late security finding (d.2 item 3). Fix: when a
   service is the subject, print all lines above INFO of its life log first.
2. **Write live counters in the same command that reads them.** Impact: five stale statements (d.2 item 1). Fix: no count older than the
   current tool call goes into a file; re-read right before the edit.
3. **Validate a grep pattern against a known positive before trusting a zero.** Already a repo rule; I skipped it (d.2 item 2). Fix: for log
   counts, print one matching line next to the count.
4. **Do not describe in-flight work as landed.** Impact: five statements at risk (d.2 item 4). Fix: write "in flight" or wait for the
   verification run.
5. **Make IdP-side sign-in failures visible in the IdP's own monitoring.** Impact: hours of failed logins with green checks. Fix: a journal
   alert on `Failed to authorize request` and `invalid_client` (the generation 1043 review proposes neighbors in its §f.26 and §f.27), plus a
   textfile counter fed by the new hub log line.
6. **Prove a sign-in without a human.** Impact: the second half of the flow has never been exercised live; every failure is discovered by the
   owner. Fix: a headless browser with a virtual authenticator against a test identity, or a Pocket ID test client, run by the post-deploy
   check.
7. **Teach the door probe about IdP calm.** Impact: a green door next to a dead IdP. Fix: a leg that counts the IdP's lock lines of the last 30
   minutes and downgrades the verdict.
8. **Fix the bounce once in the library.** Impact: every app on `cqrs-htmx/usermgmt`. Fix: log the IdP error in `handleOAuth2Callback` and
   render the `error` query on the login page.
9. **Guard the auto-commit path against large blobs.** Impact: a 2 GB blob reached master history 71 seconds after it was written. Fix: a
   maximum blob size on the daemon (its own repository) and `data/` in the repo's `.gitignore`.
10. **Shorten the feedback loop for repo-wide hazards.** Impact: a three-hour delay (d.2 item 6). Fix: end the turn and report when a finding
    affects every session, before optional work.

## f) Up to 50 things to get done next (ranked by impact)

| #  | Task                                                                                                                                             | Impact   | Effort | Category      | Harvest                                                                                    |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------------ | -------- | ------ | ------------- | ------------------------------------------------------------------------------------------ |
| 1  | Owner: start the hub, sign in once at `https://map.home.lan`, confirm the map opens                                                              | Critical | S      | Bug           | `docs/todo/services.md` "media-atlas: first Pocket ID login ..." (updated 14:45 and 19:47) |
| 2  | Pocket ID: find the write-lock holder and make authorize survive IO storms (placement, busy timeout)                                             | Critical | M      | Bug           | generation 1043 review §f.1 and §f.34 (not minted here, would duplicate)                   |
| 3  | Owner: rule library-wide or per app for the silent bounce                                                                                        | High     | S      | Decision      | `docs/todo/upstream.md` decision row (new, 16:05)                                          |
| 4  | Owner: rewrite `e54163cf5` out of master history before the next push                                                                            | High     | S      | Cleanup       | not harvested: owner action on a shared tree                                               |
| 5  | Auto-commit path: maximum blob size guard and `data/` in `.gitignore`                                                                            | High     | S      | Feature       | not harvested: the daemon's code is in another repository; mint after item 4               |
| 6  | Owner: push media-atlas, CV, browser-history; float the lock nodes; deploy                                                                       | High     | M      | Bug           | `docs/todo/services.md` "Float the SystemNix lock ..." (updated 14:55)                     |
| 7  | After the float: force one bounce and read the new WARN line; read the CSRF cookie's `Secure` flag                                               | Medium   | S      | Quality       | inside item 6's row                                                                        |
| 8  | Pocket ID: alert on `Failed to authorize request` and `invalid_client` in its journal                                                            | High     | S      | Feature       | generation 1043 review §f.26 and §f.27 (neighbors; not minted here)                        |
| 9  | media-atlas: show the failure to the visitor (render the `error` query or a hub-owned failure page)                                              | Medium   | S      | Feature       | part of item 3's decision                                                                  |
| 10 | media-atlas: run the repository's golangci-lint when the buildcache answers                                                                      | Medium   | S      | Quality       | not harvested: the repository's own queue owns its lint runs                               |
| 11 | Sign-in probe without a human passkey (virtual authenticator or test client)                                                                     | Medium   | L      | Feature       | ROADMAP fuel, not harvested                                                                |
| 12 | Door probe: add an "IdP calm" leg (lock lines of the last 30 minutes)                                                                            | Medium   | S      | Feature       | not harvested: design choice belongs with item 8                                           |
| 13 | Owner: decide on an allow-list before the single account slot is claimed                                                                         | Medium   | S      | Decision      | item 1's row                                                                               |
| 14 | CV: commit or discard the dependency wave, lift the daemon pause, then the go.sum tidy and the pins                                              | Medium   | M      | Bug           | item 6's row                                                                               |
| 15 | Owner: rule on IO-PAUSE versus a running deploy                                                                                                  | Medium   | S      | Decision      | `docs/todo/stability.md` decision row (2026-12-09 13:05)                                   |
| 16 | Identify the Go client that sent the three authorize requests of 15:04 to 15:06                                                                  | Low      | S      | Cleanup       | not harvested: unknown owner                                                               |
| 17 | media-atlas: squash or drop commit `10771cc` when pushing (the subagent reported it as a non-compiling intermediate of the test; not re-checked) | Low      | S      | Cleanup       | not harvested: push hygiene, owner                                                         |
| 18 | Repo rule candidates from section e items 1 to 4 into `AGENTS.md`                                                                                | Medium   | S      | Documentation | not harvested: the owner's word                                                            |
| 19 | Run `nix flake check --no-build` after the next Nix change (none in this pass)                                                                   | Low      | S      | Quality       | no row needed                                                                              |
| 20 | Owner: say whether agents may start a hand-stopped unit when asked to test it                                                                    | Medium   | S      | Decision      | question 1 below                                                                           |

Nineteen rows: a larger list would be padding. Items 11 and 12 are design options, not commitments.

## Harvest record

Updated this pass: two rows in `docs/todo/services.md`, both library-only tags (`[blocked:user]`, `[blocked:push]`), so no queue one-liner
applies. New: one decision row in `docs/todo/upstream.md` (fourth new row of the session; the header's live-failure exception, see d.2 item
7). Deliberately not harvested: items 2 and 8 (owned by the generation 1043 review, minting here would duplicate), items 4, 5, 10, 16, 17 and
18 (owner action, another repository, or unknown owner; each names where it belongs).

## g) Questions I cannot answer myself

1. **The hub.** You stopped it at 03:07 with three other units. Do you want it started now for the sign-in retry, and should a hand-stopped
   unit stay off-limits to agents even when you ask for a login test? I did not restart it.
2. **The library.** May a subagent change cqrs-htmx `usermgmt` locally (log the IdP error in the callback, render `error` on the login
   page), or do you want this per app? Your order allowed edits in media-atlas, CV and browser-history only.
3. **The history.** Commit `e54163cf5` (the 2 GB parca blob) sits in unpushed master history. Do you rewrite it out yourself, or should a
   session do it while other sessions keep committing?

## Self-review (this session only)

**What I forgot:** the hub's boot WARNs (found 21 hours late); that a door probe cannot see the authenticated half, which I stated but did
not put first; the markdown legs of the pre-commit hook; to re-read two files before editing them after other sessions changed them (the
edit tool refused, no harm).

**What I could have done better:** everything in d.2, in this order: counters written 90 minutes stale (item 1), a grep pattern that could
not match (item 2), docs written ahead of verification (item 4), a late flag of a repo-wide hazard (item 6).

**What I can still improve:** the next pass starts with the owner's retry and reads both journals in the same minute; the door probe and the
monitoring gaps (section e items 5 to 7) are the durable fixes; the four process rules (section e items 1 to 4) are candidates for
`AGENTS.md` on your word.

**Cold inventory of what exists:** one code change on an unpushed branch, seven documentation files, zero deploys, one service down by your
hand, one identity provider that has completed no login for over a day, one push blocked by a blob.

## Evidence index

Captures under `~/.cache/media-atlas-oidc/rc/`: `atlas-life.log` and `atlas-life-ts.log` (hub, 3171 lines), `pid-3days.log` (Pocket ID
2026-12-06 to 2026-12-09 01:27, 44118 lines), `pid-since-1400.log`, `pid-since-1507.log`, `pid-2144-2200.log`, `oidc-discovery.json`,
`authorize-row-check.raw`, `atlas-verify.log` (my verification run), `census.awk`, `todo-gate-{0,1,2,3}.log`.
