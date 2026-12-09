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

## §b PARTIALLY DONE

1. **The golangci-lint verdict for the media-atlas change is missing.** `buildflow -s golangci-lint --format finding` (2026-12-08
   20:24) timed out loading packages after 5 minutes (`context deadline exceeded`) after the buildflow preflight FAILed its
   `GOMODCACHE=/mnt/buildcache/go-mod` probe (dead-mount class). The dry run of the same evening reports three error findings, none
   in the three identity files: docs-gates cadence, `internal/cli/serve_test.go` 364 lines over 350, and `AGENTS.md has 221 lines
   (maximum: 220)`. Whether the nine-line "Logger globals" rule is the line that overflowed the limit is being measured by a
   subagent follow-up.
2. **The CV rev-pin lockstep is not repaired.** Known: `flake.nix` pins go-credentials-store at the v0.4.3 commit
   (`cb8dea55e596`) while `go.mod` requires v0.4.5 (`00465f4a3814`, which requires go-daemon v0.5.0 = `d0b82592d541`), and that
   mismatch is what failed the SystemNix vendor FOD on 2026-12-07. Blocked: the shared CV tree has carried an uncommitted
   repository-wide dependency wave since 2026-12-08 18:11 (root `go.mod` `go 1.27.2` to `1.27.4`, about fifteen version bumps,
   `go.sum` minus 268 plus 100 lines, five nested modules' go.mod and go.sum dirty too, plus another session's eventstore and data
   work). `nix run .#refresh-vendor-hash -- --check` refuses that dirty graph (`ERROR: go.mod/go.sum is dirty`). The subagent sent
   for the repair died on a provider deadline after moving three OTHER pins (go-cqrs-lite, cqrs-htmx, go-business-rules, with
   their lock nodes) and leaving a new first vendorHash `sha256-ft1iR9k+...` in `nix/packages.nix`; all of it uncommitted. Nothing
   of that is proven, and the two pins that matter are untouched. SystemNix keeps cv at `ad887fe65`, which builds.
3. **Pushes** (media-atlas 102 commits ahead, CV, browser-history 4 ahead) are the owner's; until they land the SystemNix lock
   stays held at media-atlas `dda43cdc4`, cv `ad887fe65`, browser-history `e40814c06`, and every lock wave re-floats onto the tips.
4. **Not re-run after the script edits:** `nix flake check --no-build` and the check builds that wrap the fixture suite.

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
4. CV: whoever owns the dependency wave of 2026-12-08 18:11 commits or discards it; then the two pins, the lock, the vendorHash
   and the proofs. Covered by row 2 above (not separately harvested; the wave itself is that session's to report).
5. media-atlas: bring `AGENTS.md` back under 220 lines if the "Logger globals" rule is the overflow, and run the prescribed lint
   when the buildcache mount answers. Deliberately not harvested here: it is the media-atlas repository's own queue, the follow-up
   subagent of this session writes the record there.
6. Run `nix flake check --no-build` and the check builds after the two script edits (this session runs them before closing; see
   the addendum).
7. Delete the retired key file `/var/lib/media-atlas/hub-api-key` (owner). Harvested inside row 1's neighbour, the stamped
   "finish the M11 switch" row.
