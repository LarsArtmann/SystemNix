# pim-sync dashboard: the failing leg's cause is built and proven, the freshness gate is live, the deploy is armed and waits for a calm box

**Report time:** `date` → 2026-12-11 17:42:11 CET; this file was written until about 17:55.
**Session window:** 2026-12-08 13:39 → 2026-12-11 17:55, in three stretches. The gaps between them are tool round trips that took hours (2026-12-08 22:15 → 2026-12-09 15:59 → 2026-12-11 16:21), so every step was batched into a script with guards.
**Owner ask:** `https://pimsync.home.lan` read "nothing observed yet / no leg metrics / no receipts / no runs recorded": "fix it all!", in manager mode through Z.ai subagents (one item per prompt). The Z.ai pool hit its five-hour limit twice (last reset announced for 2026-12-09 01:22:27), so most of the work ran in worker mode.
**HEAD at report time:** `f28ff0931` (2026-12-11 17:37); shared tree clean.
**Previous reports:** `2026-12-07_05-08_pim-sync-empty-dashboard-root-caused-wrong-dav-host-expired-testing-tokens-upstream-error-reporting-fix-local-nothing-deployed-owner-gates-open-status.md` and its follow-up of the same day. They fixed causes 1 and 2 (DAV host, leg metrics). This report makes causes 3 and 4 visible on the dashboard itself.

## 0. Where everything is

| What | Where | State |
| --- | --- | --- |
| Upstream last-error feature | `github:LarsArtmann/pim-sync` `171a972`, on `origin/master` since 2026-12-08 22:48 | committed and pushed (daemon commit); gates green 2026-12-08 |
| Wrapper: Gatus freshness check, metrics expirer, config-check arguments | `modules/nixos/services/pim-sync.nix` (`a940d8db4`) | in the running system (unit files read 2026-12-11 16:31) |
| Contract selftest, extended | `flake/parts/checks/selftests.nix`: `pim-sync-secret-gate-selftest` | built rc 0 in a frozen worktree and in the shared tree |
| Consent launcher test as a flake check | `flake/parts/checks/selftests.nix`: `pim-sync-consent-launcher-selftest` (new); `scripts/test-pim-sync-consent.sh` (`1832f4735`, `74b3f255c`) | built rc 0 (2026-12-11 16:58) |
| Gatus pattern mutation legs | `tests/test-gatus-patterns.nix` (`d61c61c40`, `601a8f555`) | VM test `gatus-patterns` rc 0 (2026-12-08) |
| Lock float | `flake.lock`, node `pim-sync` → `171a9724…` | committed inside the daemon's lock wave; proven alone on `8cb60cd7` + the float |
| Deploy | loop `~/.cache/pim-sync-fix/lock/deploy-loop.sh`, log `deploy-loop.log`, payload = frozen worktree `~/.cache/pim-sync-fix/lock/wt` (`8cb60cd7` + the float) | armed 17:24, not fired at report time |
| Proof logs | `~/.cache/pim-sync-fix/lock/{float.log,toplevel.log}`, `consent-check/`, `last-error/`, `audit/`, `fresh/` | 2026-12-08 to 2026-12-11 |

## Scope line

### Verified in this session

| Claim | Command or artifact | When |
| --- | --- | --- |
| The page's "live refresh stalled" sentence is the `hidden` banner `#poll-stalled` of every page, not a finding; `/partials/status` and `/api/summary.json` answer 200 with the bearer token | `internal/ui/page.templ:82`; bearer probes | 12-08 16:11 |
| Gatus `pim-sync-dashboard` green: 104 of 104 results in 24 h | gatus sqlite, read-only | 12-08 |
| Upstream gates: golangci-lint 0 findings, `go test ./... -count=1` 24 packages ok, art-dupl 0 clone groups, erraudit, file-size and structure linters rc 0, counts script 2 citations match, `nix build .#default` rc 0, `nix flake check` rc 0 | `~/.cache/pim-sync-fix/last-error/{final3-run.log,final-main-run.log,nixcheck-main.log,hashfix.log,nixbuild-main2.log}` | 12-08, flake check 21:55:12 |
| Upstream `vendorHash.nix` repaired after another session's dependency bump (`33b9467`): specified `sha256-7ufx…` at HEAD | `buildflow -s nix-hash-fix --fix` rc 0 | 12-08 21:41 |
| `171a972` is `origin/master`; HEAD carries `internal/metrics/sanitize.go` and `LastError` in `internal/metrics/metrics.go` | `git ls-remote origin master`, `git show HEAD:…` | 12-11 16:21 |
| The two locks agree on nixpkgs `c5553051`, go-nix-helpers `7309f0df` and flake-parts `63bf28d1`, so the hash repaired under pim-sync's own lock holds under SystemNix's follows | `~/.cache/pim-sync-fix/resume/locks.py` | 12-09 16:15 |
| Wrapper changes are in the running system: `ExecStartPre` = seed script, then the config check with three arguments; `ExecStopPost` = publisher; `pim-sync-metrics-expire.timer` `active` / `waiting`; the expirer ran 16:30:02 → 16:30:03 | `/etc/systemd/system/pim-sync*.service`, `busctl get-property … /org/freedesktop/systemd1/unit/pim_2dsync_2dmetrics_2dexpire_2etimer`, journal | 12-11 16:31 |
| Gatus `pim-sync-metrics-published` exists and is green: 99 of 99 results | `sudo -n sqlite3 -readonly …/gatus.db` | 12-11 16:31 |
| The sync still fails every tick on the dead grants: "the Google grant of this account is dead: the token refresh answered invalid_grant", exit 1 | `journalctl -u pim-sync --since "2026-12-10 00:00:00"` | 12-11 16:27:21 |
| `pim-sync-secret-gate-selftest` with the new guards and fixture legs builds rc 0 | frozen worktree, then the shared tree | 12-08 21:55:44 |
| `pim-sync-consent-launcher-selftest` builds rc 0: "OK: 19 legs" inside the nix sandbox | `-L` build logs `consent-check/build2.log` (16:45) and the shared tree (16:58) | 12-11 |
| shellcheck clean on the consent test after the shebang change | `shellcheck scripts/test-pim-sync-consent.sh` rc 0 | 12-11 16:43 |
| Lock float: `nix flake update pim-sync` moved `429367ad` → `171a9724` in a frozen worktree at `8cb60cd7`; the evo-x2 toplevel built rc 0 in 5 min 07 s; its closure holds `pim-sync-171a9724…`, whose binary contains `pimsync_leg_last_error` and `pimsync_leg_last_run_unix` | `~/.cache/pim-sync-fix/lock/float.log` | 12-11 16:31 → 16:36 |
| The proven toplevel removes nothing from the running system: 823 units on each side, none only live, no etc entry only live; 14 etc files differ (the two pim-sync units and store paths of `system-health-metrics`, `pocket-id-provision`, `signoz-provision`, polkit and dbus restart triggers) | `diff -rq` of both `etc` trees, `comm` of both unit lists | 12-11 17:14 |
| The running system is not anchored: `/run/current-system` is `brsqjbad8…`, switched 2026-12-11 15:22:08 by a raw `nh os switch` from the shared tree (`PWD=/home/lars/projects/SystemNix`, `pts/29`); the profile is still generation 1043 from 2026-12-08 19:00 | `readlink` of profile and current-system, `journalctl _COMM=sudo` | 12-11 17:10 |
| ExecStartPre audit closed: 23 of 444 units carry two or more steps, four mix in-repo and upstream steps, no step outside pim-sync depends on an earlier one | one eval of all `serviceConfig.ExecStartPre` at `8bd13a6` (`~/.cache/pim-sync-fix/audit/`), attribution by grep | 12-09 22:09, 12-11 16:21 |
| Three rows ticked in step (queue 788 and 3647 with their library twins 1343 and 1159; library row 1344); TODO gate rc 0 both times | `scripts/check-todo-system.sh`: "OK: TODO queue/library structure clean" | 12-11 16:58, 17:27 |

### NOT verified here

- **That the new pim-sync package runs on the host.** The deploy had not fired at report time.
- **Which commit the 15:22 switch deployed.** It ran from the shared tree, so it is master of that minute plus whatever was uncommitted then; the daemon had committed everything by 16:14. The content comparison above is the evidence that the proven toplevel is a superset, not a commit identity.
- **Why the running `system-health-metrics` script carries a comment the tree does not** ("7.6 days", "19 minutes" live against "7.4 days", "36 minutes" at `8cb60cd7`). Comment text only; which one is newer was not determined.
- **`nix flake check --no-build` on the floated tree.** Deliberately not run: the walk costs about 20 GB of RSS and the box had 20 to 26 GB available under an IO storm. The toplevel build evaluates every eval-time guard and assertion; the two changed checks were built on their own.
- **pim-sync's own `docs-gates`** (audit-all, cadence, freshness over its status corpus): red before this work and red after; not touched.
- **An independent review of the exposition-format code** was dispatched to a Z.ai subagent at 17:35 and had not reported at report time.

## a) FULLY DONE

| # | Item | Evidence |
| --- | --- | --- |
| A1 | The "live refresh stalled" question answered (hidden banner), Gatus state of both pim-sync endpoints read from sqlite | scope table |
| A2 | Stale docs flipped on 2026-12-08: the CHANGELOG pim-sync bullet and the runbook's 2026-12-07 block say what is live | `8bd13a6a0` |
| A3 | Upstream feature: `pimsync_leg_last_run_unix{leg,account}` for every leg run; `pimsync_leg_last_error{leg,account,outcome,error}` written only for a leg that is not green, with a sanitized error text and the outcome `partial` or `failed`; the dashboard chip turns red ("no receipts, N of M leg(s) failing") or amber, the table gains "last run" and "last error" columns, the summary JSON gains `last_run`, `last_outcome`, `last_error`; 15 new tests | `171a972`; `FEATURES.md` and `CHANGELOG.md` there |
| A4 | Upstream `vendorHash.nix` repaired (not my breakage: `33b9467` bumped go.mod without it); `cmd/pim-sync/legreport.go` deduplicated (a clone from this task's own earlier commit) | `hashfix.log`; art-dupl 0 |
| A5 | Wrapper: option `services.pim-sync.metricsMaxAgeSeconds` (default 1800); `pim-sync-metrics-expire` (oneshot as `pim-sync`, every 5 min) removes the collector copy when its stamp is older than that or missing, and never touches the 0600 snapshot; Gatus check `pim-sync-metrics-published` requires the stamp line in node-exporter's output | `a940d8db4`; in the running system |
| A6 | The config check takes its three paths as arguments, and `pim-sync-secret-gate-selftest` now runs the real store scripts against fixtures (7 config-check legs, 7 expirer legs) and pins the expirer, the Gatus check and the argument order | build rc 0 twice |
| A7 | Gatus pattern mutation legs in `tests/test-gatus-patterns.nix`: a fresh body passes, HELP and TYPE comment lines, a torn line and a name without a value each fail | `gatus-patterns` rc 0, "All 29 Gatus endpoints are GREEN" |
| A8 | Consent launcher regression test committed and made a flake check; its stubs run under the test's own bash because a nix sandbox has no working `/usr/bin/env`; the check reads the verdict from the log (one SKIP, FAIL or GUARD line fails it, fewer than 19 legs fails it) | `74b3f255c`; build rc 0 |
| A9 | ExecStartPre audit (row 788 / library 1343) and the config-check fixture run (row 3647 / library 1159) and the consent test row (library 1344) ticked in step | gate rc 0 |
| A10 | Lock float proven on a frozen worktree; the shared tree's lock now also names `171a9724` | `float.log` |
| A11 | Scratch cleaned: worktrees `wt`, `wt2`, `wt-fresh`, `deploy-wt`, `up`, `up-feature` removed after their diffs were saved under `~/.cache/pim-sync-fix/backup-2026-12-11/`; the `exp-*` probe dirs (no real token in them, scanned against the live value) and a stray `result` link in the pim-sync root trashed | `git worktree list` |

## b) PARTIALLY DONE

| Item | What is there | What is open | Blocker | Effort |
| --- | --- | --- | --- | --- |
| **Deploy of the new pim-sync package** | The toplevel is built and in the store; a loop waits for load ≤ 50, IO PSI avg60 ≤ 15 and no memory-guard trip for 65 minutes, checks that the payload removes nothing from the running system, then runs `nix run .#deploy` from the frozen worktree and classifies the outcome (storm-class failures cool down 20 min, anything else stops); 60 attempts at most | The switch and the live verification (new unit files, `pimsync_leg_last_error` in the collector file, the chip and the two columns through the bearer token) | the box: six deploy attempts on 2026-12-11 before this one were refused or blocked (the 15:46 battery: IO PSI 96 % with disk busy 103 %, memory guard tripped 28 s earlier, 77 metrics absent; summary 74 passed, 11 warnings, 77 failed) | S once calm |
| **The anchor** | The deploy creates a profile generation and a boot entry, which repairs the unanchored running system | Until then a reboot returns to generation 1043 (2026-12-08) | same | comes with the deploy |
| **Owner gates** | Nothing changed: seeds untouched since 2026-11-29, the unit fails every 5 min with `invalid_grant` | publish the OAuth app, four consents, GO for `live = true` | owner | owner |

## c) NOT STARTED

- First dry-run journal review after a reseed; the People API 400 bisect with a live grant; the live flip (all behind the owner gates, rows 3650 and 3651).
- Wiring `pim-sync-metrics-published` age into a Gatus check directly: Gatus cannot compare a timestamp with now, which is why the expirer exists.

## d) WHAT WENT WRONG

- **D1. Manager mode failed on the pool.** The Z.ai five-hour limit hit twice; two subagents died (one after 2.5 h of reading without an edit). The rest ran in worker mode, which is slower but predictable.
- **D2. Round trips grew from minutes to hours** (22:15 on 12-08 → 15:59 on 12-09 → 16:21 on 12-11 between consecutive tool calls). The fix was to batch each step into one guarded script and to let the deploy wait in a loop instead of a turn.
- **D3. Two defects of mine in the consent check before it was green.** A basic-regex `grep -c` made the PASS-leg count read 0 (it needs `-E`), and my port script called `python3 -` without the editor path, a silent no-op with rc 0, so the shared tree lacked the attribute and its build failed. Both were caught by the proof steps, not by reading.
- **D4. A wrong claim in my own hand-over notes:** the consent test does not "print SKIP with rc 0" when a tool is missing; it exits 77 (header and lines 105 to 110).
- **D5. Two blind probes.** A read of the live Gatus config returned nothing because `/var/lib/private/gatus` is root-only (replaced by the sqlite read); `journalctl --since "today 00:00"` returned an empty journal where `--since "2026-12-10 00:00:00"` returned the entries.
- **D6. A wrong escaped unit path** (`pimSync2d…`) answered "Invalid object path"; the working form is `pim_2dsync_2d…`.
- **D7. The first no-revert guard used the profile symlink's mtime** (2026-12-08 19:00) and would have passed against a running system switched later by hand. It was replaced by the unit and etc comparison before each attempt.
- **D8. The shared tree's `flake.lock` was already dirty with another session's lock wave** when my float patch was ready; the patch did not apply and I did not touch the file. The wave itself carries the same pim-sync rev and is committed now.
- **D9. The upstream commit is a heuristic daemon commit** ("chore: auto-commit 27 changed file(s)"), so git history there does not describe the feature; `CHANGELOG.md` and `FEATURES.md` in that repo do.

## e) IMPROVEMENTS MADE

- The dashboard now has a single freshness clock with a reader: the publisher stamps, Gatus checks the stamp's presence, the expirer removes a copy whose stamp is older than 30 minutes. A silent sync can no longer look like a fresh one.
- Every contract of the wrapper that can be checked against the rendered evo-x2 config is pinned by the selftest, and its fail-loud paths are now run, not only rendered.
- The consent launcher test runs in CI-like conditions (nix sandbox) and fails on a SKIP, so a missing tool cannot read as a pass.
- The deploy loop carries a superset guard: it refuses a payload that would remove a unit or an etc entry from the running system.

## f) NEXT ITEMS

| Item | Where it is tracked |
| --- | --- |
| Deploy and verify the new pim-sync package live (row stays open until then) | `TODO_LIST.md` row "pim-sync dashboard: land the upstream last-error feature, float the lock, deploy" and its library row |
| After a calm window: confirm the running system is anchored (profile equals current-system, boot entry present) | covered by the same row; if the loop ends without a switch, this needs its own row |
| Owner gates: publish the app, four consents, reseed, first dry-run review, People 400 bisect, GO for live | rows 3650 and 3651 (blocked:user), unchanged |
| Upstream `docs-gates` red | deliberately not harvested: it predates this task, lives in another repository and was not touched |
| A full `nix flake check --no-build` of the floated tree | deliberately not harvested as a row: the pre-commit hook runs it on the next hand-made commit; on this box it needs a calm window |

## g) QUESTIONS FOR THE OWNER

1. The grants: every leg that touches Google dies with `invalid_grant` five times an hour since 2026-12-06 because the OAuth app is in Testing status (seven-day tokens). Publishing it ("In production") and re-running `scripts/pim-sync-consent.sh` is the one step that makes the sync run; do you want to do it now, or should the dashboard keep showing the failure as the steady state?
2. Deploy path: the payload is master `8cb60cd7` plus the pim-sync lock float, built and proven in a frozen worktree. The shared tree also holds a lock wave of about 1,300 lines (committed since) that moves many inputs at once and is not proven. I am not deploying the wave with it; say if you want one deploy for both.
3. The running system was switched by hand at 08:13 and 15:22 by the kaby session (`nh` outside `deploy.sh`; its README addendum of 17:15 records that the system has no profile generation and no boot entry). The armed pim-sync deploy would create both from master `8cb60cd7` plus the float, which also anchors everything of master that the 15:22 switch made live. If the kaby session wants its own anchor first, tell me and I will stop the loop.
