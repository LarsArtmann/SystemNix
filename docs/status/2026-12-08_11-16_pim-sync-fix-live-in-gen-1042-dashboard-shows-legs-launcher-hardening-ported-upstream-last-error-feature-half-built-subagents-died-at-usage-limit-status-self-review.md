# Status 2026-12-08 11:16: pim-sync fix is LIVE in generation 1042 and the dashboard shows its legs; launcher hardening ported; upstream last-error feature half built; three subagents died at the Z.ai usage limit (full status, self-review, next tasks)

> Scope: this file reports the session segment 2026-12-07 16:26 to 2026-12-08 11:18 CET (after
> `docs/status/2026-12-07_16-07_pim-sync-fix-in-tree-proven-not-deployed-davurl-metricsfile-pins-publisher-fixture-legs-reseed-mode-runbook-owner-gates-open-status-self-review.md`,
> which stays the record for everything before). Task: the owner's "get this all done" on the empty
> `pimsync.home.lan` dashboard, first as manager of Z.ai subagents ("ONE item per prompt, max 4 at
> once"), then, after the pool died, as worker ("execute and verify one step at a time"). Owner
> instruction at 11:16: full status, then WAIT.
>
> **Verified here** (commands run 11:14 to 11:18, outputs read in this session):
> `date` = 2026-12-08 11:16:03 CET; `git rev-parse --short HEAD` = `1e744481b` (tree clean);
> `readlink /run/current-system` = `/nix/store/crpx57rywykchxld3fy2pkc4bhcs86lq-nixos-system-evo-x2-27.05.20261201.c555305`,
> profile `system-1042-link` created 2026-12-07 21:58:49, boot id `9d597963-cd19-4dba-af68-b2e1d2391879` (same boot);
> `bash ~/.cache/pim-sync-fix/verify-live.sh` (live unit shape, both metrics files, journal since, dashboard text);
> `journalctl -u pim-sync.service --since "2026-12-07 23:46:00" --until "2026-12-07 23:46:30"`;
> `rg -c` presence checks of the CHANGELOG and AGENTS.md bullets at HEAD; `rg -n verify_grant scripts/pim-sync-consent.sh`;
> `git -C ~/.cache/pim-sync-fix/up-feature status --short`; gate logs under `~/.cache/pim-sync-fix/last-error/`
> (`go build ./...` rc 0, `go vet` rc 0, `go test ./internal/metrics/... -count=1` rc 0,
> `go test ./cmd/pim-sync/ -count=1 -run 'TestSyncContacts|TestLegRun|TestSyncCalendar|TestWriteMetrics|Calendar'` rc 0);
> `tail` of `/var/log/systemnix-deploys/2026-12-07_21-17-44.log` (`deploy exited code=0 at 2026-12-07 22:28:11 after 4227s`);
> `~/.cache/pim-sync-fix/deploy-wait.log` (47 guard trips detected between 19:44 and 23:44, no attempt fired).
>
> **NOT verified here:** (1) the Gatus state of `pim-sync-dashboard` (the status API answered `401` to my
> unauthenticated call); (2) whether the dashboard notice "live refresh stalled: the last status poll failed"
> that my bearer-header `curl` saw is an artifact of a non-browser fetch or a real polling failure (no browser in
> this session); (3) the new `cmd/pim-sync` tests ran inside a `-run` filter and passed as a set, but I did not
> read their individual PASS lines, and no mutation (negative) proof exists yet for the new metrics tests;
> (4) the upstream feature has no UI half yet, so `templ generate`, the CSS freshness check, `golangci-lint`,
> `nix flake check` and the full `go test ./...` were never run on the worktree; (5) I did not deploy: another
> session's deploy carried the fix and I did not read its build output; (6) the draft consent test's "41 of 42"
> is the subagent's reading of its own run, not mine; (7) the People 400 bisect script ran against fake fixtures
> only (never with a real grant); (8) `nix flake check --no-build` was not re-run by me at any HEAD after
> `e5b9e79a7` (yesterday 16:xx).

## TL;DR

1. **The fix is live.** Another session's unforced deploy (started 21:17:44, exit 0 at 22:28:11) switched
   generation 1042 at 21:58:49 with the fix on board. The live unit exports `PIMSYNC_DAV_URL=https://mail.artmann.tech`
   and `PIMSYNC_METRICS=/var/lib/pim-sync/metrics.prom` and runs the publisher as `ExecStopPost`; the snapshot
   (0600) and the collector copy `pim-sync.prom` (0644) exist; the dashboard answers with four leg rows.
2. **What the dashboard shows now:** chip `no receipts, legs reporting` (warn); `contacts-out personal` and
   `contacts-out work` green (`last success 3m ago` / `2m ago`); `contacts-in personal` and `contacts-in work`
   `never`. The runs list stays empty until `live = true` (a dry run writes no receipt, by design).
3. **What still fails, and why:** both IN legs fail on every timer tick with `invalid_grant` "Token has been
   expired or revoked" (unit exit 1, last run 11:14:26 to 11:14:35). The OAuth app is in Testing publishing status;
   the four consents of 2026-11-29 died on day 7. Owner gate: publish the app, re-consent.
4. **Manager mode broke at 20:45:** the Z.ai pool answered "Usage limit reached for 5 hour" (reset 04:04:25);
   three of six subagents died (upstream feature, Gatus freshness, consent test). The first three had delivered:
   CHANGELOG entry, AGENTS.md lesson, bisect script. One more delivered before the cut (launcher hardening port).
   I then continued as worker: the metrics half and the producer half of the upstream last-error feature are
   written and green in a detached worktree; the UI half is open.
5. **Nothing was pushed, nothing committed by hand.** All repo changes were committed by the auto-commit daemon.

## a) FULLY DONE

| # | What                                                                                                                                                                                                                                                                                                                                                                                                                                                                          | Evidence                                                                                                                                                                                                                                                                                                                                                                          | Scope                                                                                                                 |
| - | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| 1 | Empty-dashboard root cause fixed and live: DAV host pinned to the Stalwart vHost, metrics file set, collector publisher wired as `ExecStopPost`                                                                                                                                                                                                                                                                                                                               | live unit lines read at 23:52 and 11:17 (`PIMSYNC_DAV_URL=https://mail.artmann.tech`, `PIMSYNC_METRICS=/var/lib/pim-sync/metrics.prom`, `ExecStopPost=…pim-sync-metrics-publish …`); `/var/lib/pim-sync/metrics.prom` (0600 `pim-sync`, 2072 B); `…/textfile_collectors/pim-sync.prom` (0644, 2350 B, stamp `1796724875` = 11:14:35 today); tree commits `91e26332a`, `b60030972` | `platforms/nixos/system/configuration.nix`, `modules/nixos/services/pim-sync.nix`, `flake/parts/checks/selftests.nix` |
| 2 | Dashboard shows its legs                                                                                                                                                                                                                                                                                                                                                                                                                                                      | authenticated fetch HTTP 200, 9045 B, text read: chip `no receipts, legs reporting`, four rows `contacts-in personal/work`, `contacts-out personal/work`                                                                                                                                                                                                                          | `https://pimsync.home.lan`                                                                                            |
| 3 | `scripts/pim-sync-consent.sh --reseed`                                                                                                                                                                                                                                                                                                                                                                                                                                        | six fixture legs re-run after the launcher port: rc 0, `PASS: reseed fixture legs 1-6 (6 checks)` (subagent run)                                                                                                                                                                                                                                                                  | `6bbb9a351`                                                                                                           |
| 4 | Launcher hardening ported from the 2026-11-29 draft: `verify_grant` (asks Google BEFORE storing: a calendar grant must list the expected email as its primary calendar, the two accounts' contact sets must differ, a grant Google cannot be asked about is not stored) and `open_url` without `systemd-run --wait`                                                                                                                                                           | `rg -n verify_grant` lines 32, 260, 395 at HEAD; daemon commit `7aadd0030` 19:20:28; shellcheck rc 0; `nix fmt` 0 changed; draft test 41 of 42 (red one is the known stale account-order expectation)                                                                                                                                                                             | `scripts/pim-sync-consent.sh` (392 to 467 lines)                                                                      |
| 5 | CHANGELOG entry for the fix                                                                                                                                                                                                                                                                                                                                                                                                                                                   | `rg -c` = 1 at HEAD; daemon commit `294b5c0ce`                                                                                                                                                                                                                                                                                                                                    | `CHANGELOG.md` line 9 (status parenthetical is now stale, see b)                                                      |
| 6 | AGENTS.md lesson: a failing timer goes quiet after its first toast; an unset metrics option is an empty dashboard; pin host endpoints; reseed after re-consent                                                                                                                                                                                                                                                                                                                | `rg -c -F` = 1 at HEAD, line 169                                                                                                                                                                                                                                                                                                                                                  | `AGENTS.md` Critical Rules                                                                                            |
| 7 | People 400 bisect prepared: `~/.cache/pim-sync-fix/bisect/bisect-people.sh`, six request variants, every secret through curl's stdin config, no temp files, exit 3 while the grant is dead                                                                                                                                                                                                                                                                                    | shellcheck rc 0; fixture run `rc=3`, `token refresh refused for token.json: invalid_client (The OAuth client was not found.)`; hygiene grep empty                                                                                                                                                                                                                                 | scratch, NOT tracked                                                                                                  |
| 8 | Upstream feature, metrics half (NOT committed, NOT ported): `Snapshot.LastRunUnix` + `LastError`; `Render` writes `pimsync_leg_last_run_unix` for every leg and `pimsync_leg_last_error{leg,account,error}` only for failing legs, sanitized at render (`SanitizeError`: control characters, URL query strings, token-shaped runs, 200-rune cap, idempotent); a pair-by-pair label parser that survives braces and quotes inside the error text; old-format files still parse | worktree `~/.cache/pim-sync-fix/up-feature`: `internal/metrics/{sanitize.go,metrics.go,parse.go,file.go,metrics_test.go,last_error_test.go}`; `go build ./...` rc 0, `go vet ./internal/metrics/` rc 0, `go test ./internal/metrics/... -count=1` rc 0                                                                                                                            | `internal/metrics`                                                                                                    |

## b) PARTIALLY DONE

1. **Upstream feature, producer half (worktree, not committed).** Done: `legRun` helper (`cmd/pim-sync/outcome.go`);
   `addSnapshots` takes both leg errors; `unstarted()` snapshots both legs when an account's legs cannot even be
   built (the "nothing observed yet" path); calendar IN, calendar OUT and CSV import producers wrapped;
   `cmd/pim-sync/last_error_metrics_test.go` (failing leg named with its cause, next green run clears it, account
   that could not start, helper table). Gates: build rc 0, vet rc 0, filtered tests rc 0.
   Open: verbose test run, a mutation proof, the UI half (`LegView.LastRun`/`LastError`, columns "last run" and
   "last error", chip escalation to `error`, `templ generate`, CSS freshness), `golangci-lint`, full test suite,
   port to `~/projects/pim-sync`, SystemNix lock float, FOD hash check, deploy. Blocker: none (M).
2. **The dashboard itself.** "No leg metrics" and "nothing observed yet" are gone. Still open by design or until
   the feature lands: "no runs recorded" (dry runs write no receipts), the two failing IN legs say `never` with no
   cause, the chip stays `warn` while two legs fail on every run.
3. **`scripts/test-pim-sync-consent.sh` (library row of 2026-11-29).** Draft exists
   (`~/.cache/pim/wt-hardening/scripts/test-pim-sync-consent.sh`, 306 lines, 41 of 42 against the ported
   launcher). NOT landed: the subagent died after creating only a before-snapshot of `/var/lib`. Needs the six
   reseed legs folded in and a guard that refuses production paths (S to M).
4. **Doc currency.** `CHANGELOG.md` line 9 says "deploy pending"; the runbook's 2026-12-07 block lacks the
   generation; the TODO flip row lists "agent deploys" as remaining (S).

## c) NOT STARTED

1. Gatus check `pim-sync-metrics-published` plus a `pim-sync-metrics-expire` timer (fail closed when the sync
   timer stops publishing). Worktree `~/.cache/pim-sync-fix/wt-fresh` was created, nothing edited.
2. Mutation legs for that check in `tests/test-gatus-patterns.nix`.
3. Wiring the consent test (host test: sudo, sops, ssh-to-age).
4. `pim-sync-config-check` against fixtures (library row of 2026-11-10).
5. "Audit wrappers that append to an upstream unit's ExecStartPre" (library row).
6. Cleanup: my worktrees `~/.cache/pim-sync-fix/{wt,wt2,up,wt-fresh,deploy-wt,up-feature}` and the scratch
   `exp-*` dirs (one holds a scratch UI token).
7. Upstream docs (CHANGELOG, FEATURES) for the two new series and two columns.
8. With a live grant: `--reseed`, the dry-run review, the People 400 bisect.

## d) TOTALLY FUCKED UP

1. **The sync does not sync.** Every run exits 1: `Contacts-In: … googleoauth: grant revoked: oauth2: "invalid_grant"
   "Token has been expired or revoked."` for both accounts (journal 23:46:09 to 23:46:19; same at 11:14 today).
   The unit has failed on every tick since 2026-12-06 06:30. The journal shows `Triggering OnFailure= dependencies.`
   on every run, but the notifier allows one toast per unit per hour. No data at risk (dry-run, nothing written).
   Fix is owner-only: publish the OAuth app to In production, re-consent.
2. **Z.ai pool exhausted at 20:45** ("Usage limit reached for 5 hour", reset 04:04:25). Three subagents died
   with nothing durable; I had four running on one pooled quota and had told none of them to log progress.
3. **Deploy starvation on this box.** My armed waiter never fired in four hours: the memory-emergency guard
   tripped 47 times (60-minute trip-recency gate). The two attempts of other sessions I read ended the same way
   (16:06: aborted after 85 min, §11 voided by a tree mutation; 18:21: refused after 22 min, io PSI 40 % with
   disk busy 81 %). At report time: load 74 / 70 / 43, last guard trip 11:15:26.

## e) WHAT WE SHOULD IMPROVE

1. **Subagent fan-out on a pooled quota:** at most two Z.ai agents at once, and every prompt orders a
   `progress.log` write after each step under `~/.cache/<topic>/`, so a death at the limit leaves a resume point.
2. **Manager-mode fallback:** when the owner switches me to manager, I should state up front what happens if the
   pool dies (fall back to worker) instead of losing an hour and a half to retries.
3. **Deploy waiter:** arm it for 8 h or more, log the trip census, and let it exit early when another session's
   deploy switches the system (I noticed the switch only because `readlink /run/current-system` was in my review).
4. **Trip-recency gate versus a guard that trips every five minutes:** as observed the gate blocks every unforced
   deploy for hours. That is a stability-domain decision (not mine), recorded here for the owner.
5. **Dashboard health:** the chip must go `error` when legs fail, and the published file must expire when the
   timer stops (both queued: the upstream feature, the Gatus freshness item).
6. **Self-review of my own edits:** my first hand-written `parse.go` carried a stray label (`-letter:`) and a dead
   statement; I caught it on a top-to-bottom re-read before the first build, and one edit was mis-targeted at
   another file (the tool refused it). Keep the re-read before the first build.

## f) Next tasks (ranked by impact; 16 real items, no padding)

| #  | Task                                                                                                                                                                                      | Impact   | Effort    | Category      | Row                                      |
| -- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | --------- | ------------- | ---------------------------------------- |
| 1  | Flip `CHANGELOG.md` line 9 and the runbook's 2026-12-07 block to "live in gen 1042 (2026-12-07 21:58:49)" with the first live readings                                                    | High     | S         | Documentation | flip row (no new row)                    |
| 2  | Owner: publish OAuth app `pim-sync` (project `pim-sync-prod-larsartmann`) to In production; run `scripts/pim-sync-consent.sh` (four clicks; `verify_grant` refuses a wrong-account grant) | Critical | S (owner) | Bug           | flip row                                 |
| 3  | Agent after 2: deploy if the tree moved, `scripts/pim-sync-consent.sh --reseed`, read the first dry-run in the journal                                                                    | Critical | S         | Bug           | flip row                                 |
| 4  | Run `~/.cache/pim-sync-fix/bisect/bisect-people.sh` with the real paths the minute the seeds are live; fix the request shape upstream; float the lock                                     | Critical | M         | Bug           | People 400 row                           |
| 5  | Finish the upstream last-error feature (UI half, templ, CSS freshness, golangci), port it, float the lock, prove package + selftest, deploy                                               | High     | M         | Feature       | new row                                  |
| 6  | Land `scripts/test-pim-sync-consent.sh` (draft, six reseed legs, production-path guard)                                                                                                   | High     | S to M    | Quality       | consent-test row                         |
| 7  | Gatus `pim-sync-metrics-published` + expire timer, with mutation legs                                                                                                                     | High     | M         | Monitoring    | flip row remainder                       |
| 8  | Check in a browser that the dashboard polls without the "live refresh stalled" notice                                                                                                     | Medium   | S         | Verification  | flip row                                 |
| 9  | Read the Gatus state of `pim-sync-dashboard` with an authenticated call                                                                                                                   | Medium   | S         | Verification  | none                                     |
| 10 | Verbose run of the new `cmd/pim-sync` tests and one mutation proof for the metrics tests                                                                                                  | Medium   | S         | Quality       | part of 5                                |
| 11 | `pim-sync-config-check` fixture legs                                                                                                                                                      | Medium   | M         | Quality       | 2026-11-10 row                           |
| 12 | ExecStartPre order audit across wrappers                                                                                                                                                  | Medium   | S to M    | Quality       | existing row                             |
| 13 | Cleanup: remove my worktrees, trash `exp-*` (scratch UI token), keep `bisect/`                                                                                                            | Low      | S         | Cleanup       | none                                     |
| 14 | Upstream docs for the new series and columns                                                                                                                                              | Medium   | S         | Documentation | part of 5                                |
| 15 | Add the subagent progress-log rule to the AGENTS.md subagent prompt rules                                                                                                                 | Medium   | S         | Documentation | none (owner ruling)                      |
| 16 | Stability domain: review the 60-minute trip-recency gate against an every-5-minute guard                                                                                                  | Medium   | M         | Decision      | not harvested (stability domain owns it) |

## g) Questions I cannot answer myself

1. The only blocker for a working sync: will you publish the OAuth app to In production and click the four
   consents (`scripts/pim-sync-consent.sh`)? Without it both IN legs fail every five minutes and the People 400
   cannot be bisected.
2. The two failing rows say `never` with no cause until the upstream feature lands. Should that feature ride its
   own lock float and deploy today (a second deploy on a box that trips the guard hourly), or wait for the
   consents so one deploy carries both?
3. For the rest of this work: stay in worker mode (me, step by step), or go back to Z.ai subagents (at most two
   at once) now that the limit reset at 04:04?

## Harvest record (authoring time, 2026-12-08 11:2x)

- Updated in BOTH surfaces (queue `TODO_LIST.md` + library `docs/todo/services.md`): the flip row
  (`pim-sync flip: ingest tokens → deploy → first dry-run journal review`, PROGRESS 2026-12-08: live in gen 1042)
  and the People 400 row (bisect script prepared; `metadata` is already among upstream's five fields).
- Updated in the library only: the consent-test row (hardening ported, test file not landed).
- Minted, in both surfaces: one `[ready]` row, "pim-sync dashboard: land the upstream last-error feature, float
  the lock, deploy".
- Intake balance of this session: 2 rows minted (People 400, last-error feature), 1 closed (receipts line).
  The second close is the feature row itself.
- Deliberately NOT harvested: f.15 (a process rule for the owner to rule on) and f.16 (the trip-recency gate
  belongs to the stability domain; I did not check whether `docs/todo/stability.md` already carries it).
- Gate: `bash scripts/check-todo-system.sh` rc 0, "OK: TODO queue/library structure clean", WARN 143
  unharvested §f-bearing reports (fleet count, none of them pim-sync; log `~/.cache/pim-sync-fix/todo-gate-1218.log`).
- Index: `docs/status/README.md` gained the section "Live pool addendum (2026-12-08 11:16, pim-sync fix live in gen 1042)".
- Re-read at 11:38: the report, the index and both TODO files were the only uncommitted changes of this session
  (`git status --porcelain`), the auto-commit daemon picks them up; nothing was committed or pushed by hand.
- Noticed, not mine: `CI ran and is failing on LarsArtmann/SystemNix@master: 3 of the last 5 runs are not green`
  (run 48039191411, "Nix flake check", 10:23 UTC), a pre-existing red per AGENTS.md; not inspected.
- Sessions WAITING for the owner (instruction of 11:16): no deploy, no further edits until answered.
