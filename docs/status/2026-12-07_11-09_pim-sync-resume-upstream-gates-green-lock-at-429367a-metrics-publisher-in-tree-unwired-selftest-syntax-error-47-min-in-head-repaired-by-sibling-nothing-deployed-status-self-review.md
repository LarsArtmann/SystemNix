# pim-sync resume: upstream gates green, lock at 429367a, metrics publisher in tree but unwired, and I put a syntax error into HEAD for 47 minutes. Nothing deployed. Status and self-review (2026-12-07 11:09)

**Scope line.** This report covers ONE resumed segment (06:45 to 08:05 of my own edits) plus a state
re-read at 11:09 to 11:20 after a three-hour interrupt. VERIFIED, each by a command in this segment:
the three upstream gates and their logs; the upstream docs gates before and after my fix; both repo
HEADs and the lock rev (re-read at 11:1x); the parse state of the two Nix files I edited, now and in
the 08:16 commit; who committed what and when (`git log` per file); the live unit environment, the
running generation and the boot id (11:09 to 11:14). NOT verified, and why: no Nix eval and no Nix
build touched my SystemNix edits (none was run before the interrupt, and the instruction at 11:09 was
report-then-wait); `buildflow format --check` was not re-run after the docs fix; the upstream package
was not built from the lock; which other sessions were hurt by the syntax error in HEAD between 08:16
and 09:03 (I did not read their logs); who pushed `429367a` and who repaired my file (git shows
commits, not sessions). `scripts/session-start-probe.sh` and the NOW block were skipped again.
SystemNix HEAD at report time: `c3a016aaa`. pim-sync HEAD: `9fa6cc5`, `origin/master` `429367a`.

## 0. The three questions, in three lines

1. Is another session working on pim-sync right now? Someone repaired my broken file at 09:03 and
   extended my wrapper at 10:04 and 10:07. If yes, who owns the remaining steps?
2. Will you publish the OAuth app (Testing to In production), and do I open the four consent URLs
   for you to click, or do you run `scripts/pim-sync-consent.sh` yourself?
3. May I deploy HEAD as it stands (it carries several other sessions' in-flight work), and may I
   push pim-sync `master`, which is 9 ahead with 8 commits that are not mine?

## a) Fully done

| #  | Item                                | Evidence (command, time)                                                                                                                                                               |
| -- | ----------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1  | Upstream `erraudit` gate            | `erraudit lint ./... --type-aware`, rc 0, 06:53                                                                                                                                        |
| 2  | Upstream clone gate                 | `art-dupl check`, rc 0, "No new clones detected (baseline: 1 groups)", 231 files, 06:53                                                                                                |
| 3  | Upstream docs gates red to green    | `bash scripts/docs-gates.sh`: FAIL audit-all + annotate before, "PASS: all doc gates green" after, about 07:20                                                                         |
| 4  | The two docs findings were not mine | Identical text in `~/.cache/pim-sync-fix/docsgates-base.log`; `git diff --stat a686001 429367a -- docs` touches only `ERROR_MODEL.md` and `oauth-setup.md`                             |
| 5  | Docs fix committed                  | Daemon commit `84d6197`, amended to `71734f4` (07:29) after `git show --stat HEAD` showed exactly my two files; still in history at 11:1x                                              |
| 6  | Lock floated                        | `nix flake update pim-sync`: `a686001` to `429367adbb9d`; re-read at 11:1x, unchanged; committed by the daemon                                                                         |
| 7  | `429367a` is on `origin/master`     | Found in sync after `git fetch` at 06:45. I did not push it                                                                                                                            |
| 8  | Wrapper: config-check hints         | `modules/nixos/services/pim-sync.nix`: client JSON only via `scripts/pim-sync-consent.sh --client-json` (flag exists, line 35 of the launcher); DAV host `mail.artmann.tech`           |
| 9  | Wrapper: metrics publisher          | `pim-sync-metrics-publish` (mktemp, chmod 644, cat, `mv -f` into the textfile dir), `ExecStopPost` and `ReadWritePaths` on the sync unit, both `mkIf (metricsFile != "")`; file parses |
| 10 | Selftest pins                       | `checks.pim-sync-secret-gate-selftest`: DAV URL, metrics on both units, publisher as the only `ExecStopPost`, collector dir writable; file parses now                                  |
| 11 | Two comment lies of mine corrected  | 11:1x: hint 4 no longer claims a re-seed; the header no longer claims the DAV URL is "pinned HERE"                                                                                     |

The docs fixes: an inline keep verdict on item 47 of the archived 2026-11-13 12:00 report (several
reports a day remain the practice: 2026-11-29 has three, 2026-12-03 has two), and one missing space
around inline code at line 50 of the 2026-12-04 05:18 report. The verdict on item 47 is mine, not
the owner's; overrule it if you want one report per session.

## b) Partially done

| # | Item                         | What is missing                                                                                                                                                                                                                                                                           |
| - | ---------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1 | SystemNix metrics wiring     | `pim-sync.metricsFile` and an explicit `pim-sync.davUrl` are NOT set in `platforms/nixos/system/configuration.nix` (lines 1104 to 1105: `enable`, `live`, nothing after). The publisher is inert, the selftest pins are vacuous by design (`metricsOff \|\|`), the dashboard is unchanged |
| 2 | Verification of my Nix edits | Zero evals, zero builds, no `nix fmt`. The publisher's `writeShellApplication` (shellcheck with optional checks) has never been built                                                                                                                                                     |
| 3 | Upstream gates               | `buildflow format --check` last ran at 06:59 (rc 69, docs-gates only) and was not re-run after the fix; `nix build .#default`, `nix flake check`, templ and ui-css freshness not run for `429367a`. go.mod is untouched by that commit, so the vendorHash should hold (inference)         |
| 4 | Upstream push state          | `master` is 9 ahead of origin: my `71734f4` plus eight daemon commits 06:50 to 08:18, five of them on `scripts/review-citations.py` (another session, unreviewed). Nothing pushed                                                                                                         |
| 5 | Re-seed after a re-consent   | Not implemented. The hint now tells the truth (seeds reach sops, a redeploy materialises them); the runbook gap stands                                                                                                                                                                    |
| 6 | Commit hygiene               | My SystemNix edits ride heuristic daemon commits (`c75d115e4` at 08:16). Not amended: HEAD has long moved and the instruction is to wait                                                                                                                                                  |
| 7 | Report index                 | `grep -c 2026-12-07_05-08 docs/status/README.md` is 0. This report has no row either                                                                                                                                                                                                      |

## c) Not started

- `configuration.nix`: the two options (planned step 1).
- `nix fmt -- <three files>`, then `nix build .#checks.x86_64-linux.pim-sync-secret-gate-selftest --no-link`, then an evo-x2 toplevel eval.
- Locked dashboard check at `429367a`: `/login` 200, API 401, `/health`, `/version` (the Gatus contract).
- Consent launcher re-seed mode and the runbook line.
- Deploy, post-deploy verification, dashboard leg panel, Gatus `pim-sync-dashboard`.
- Docs: runbook, annotation of the 2026-12-03 17:59 report, TODO pair, CHANGELOG, AGENTS.md lesson.
- Owner gates: publish the OAuth app, four consents. Then the People API 400 bisect.

## d) TOTALLY FUCKED UP

1. **I committed a Nix syntax error into the shared HEAD and it stayed there 47 minutes.** My
   inserted selftest pins had one closing parenthesis too many. The parse check in the same batch
   reported it; my chained repair failed on its own text assertion; the batch went on with `;` and
   nothing restored the file. The daemon committed it as `c75d115e4` at 08:16. Proven at 11:1x:
   `git show c75d115e4:flake/parts/checks/selftests.nix | nix-instantiate --parse` fails. Another
   session repaired it at 09:03 (`e3a292b9f`, "manually fixed nix syntax errors"). This is the class
   AGENTS.md records for 2026-11-25 and 2026-11-26, the second time in this exact file. What it cost
   the other sessions between 08:16 and 09:03 is not known to me.
2. **I wrote claims ahead of the code.** Hint 4 said the consent launcher re-seeds runtime tokens
   (it does not). The header said the DAV URL is "pinned HERE" (no pin existed; the host inherits the
   upstream default). Both corrected at 11:1x. The publisher went into the tree unwired: a
   capability that exists and does nothing.
3. **No verification before pausing.** Three files changed, no eval, no build, no formatter. The
   2026-12-03 lesson in AGENTS.md says to build a `writeShellApplication` derivation first because a
   parse check proves nothing.
4. **A twin executor went unnoticed.** At 10:04 and 10:07 another session added lines to MY wrapper
   (`b09876c20`, `20bbcb15f`): `PIMSYNC_METRICS` as `Environment` on both units and a `trap` line in
   the publisher. The upstream module at the locked rev already sets that variable on both units
   (`nix/module.nix` lines 99 and 365), so the additions look redundant, and their comment calls the
   metrics file "JSONL" (it is Prometheus text). Unverified by eval. I saw this only at 11:1x.
5. **Carried over, unchanged:** the dashboard is still empty; `pim-sync.service` still exits 1 every
   five minutes (11:08:35, next 11:14:16); the live unit still carries
   `PIMSYNC_DAV_URL=https://pbx.artmann.tech`; no `metrics.prom` exists under `/var/lib/pim-sync`.

## What did I forget? What could I have done better? What could I still improve?

**Forgot**

- A restore-on-failure in the parse batch. The rule is written down; I ran the check without the
  recovery half.
- To finish a cross-file change in one batch. Wrapper, host block and selftest were three steps
  apart, so the daemon committed a third of a change twice.
- To re-read the boot id at the first state check at 11:09 (read at 11:14: same boot).
- The `buildflow format --check` re-run after the fix.
- That a "verified" line needs its command: the upstream "gates green" claim still has one gate
  whose green I infer.

**Could have done better**

- Do eval-forced edits in a detached worktree, or `cp file file.pre` and restore in the same
  `||` branch that reports the parse failure.
- Never write a comment about behaviour that does not exist yet; write it with the code.
- Check for a sibling on the same item before resuming (`ls -t docs/status | head`, per-file
  `git log`), the way I finally did at 11:1x.
- Surface the owner-only gates in the first line of every message since 05:08.

**Can still improve**

- Make the metrics pins non-vacuous once the option is set (drop `metricsOff ||`), so removing the
  option fails the check instead of passing it.
- Give the publisher fixture-testable arguments (source and destination as arguments, like the
  secret gate) and a staleness marker, so a dead sync cannot leave a fresh-looking `pim-sync.prom`.
- Teach the config check to read the token `expiry` and the DAV host status, so "grant expired" and
  "wrong vhost" are named before any leg runs.

## Live state at 11:09 to 11:14

- Boot id `9d597963-cd19-4dba-af68-b2e1d2391879` (same boot as at 05:08). `/run/current-system` is
  still `…evo-x2-27.05.20261201.c555305` (generation 1041). Nothing was deployed.
- `pim-sync.service`: `Result=exit-code`, `ExecMainStatus=1`, last start 11:08:35. `pim-sync-ui`
  active. `/var/lib/pim-sync` holds `receipts`, `state`, `tokens` (all 2026-11-29), no metrics file.
- Box is calm now: load 32.21 / 21.82 / 17.13, io PSI some avg10 15.42 (06:45: 45.79 and 66.27;
  04:37: 300 and 75 to 86).
- Other sessions were active the whole time: SystemNix took dozens of daemon commits (dns-blocker,
  ai-meter, papdashboard, rpi3, planning docs); pim-sync has been idle since 08:18.

## e) WHAT WE SHOULD IMPROVE

1. **Edit protocol for eval-forced files:** restore-on-failure in the same batch as the edit, no
   `;` after a failed parse. This is the second occurrence in `flake/parts/checks/selftests.nix`;
   the written rule did not prevent it, so make it mechanical (a tiny `scripts/edit-nix-safe.sh`
   wrapper, or a pre-commit refusal of an unparsable staged `.nix` file).
2. **Cross-file changes land in one batch.** Half a change in a daemon tree is a shared breakage.
3. **Claim visibility:** a NOW-block row or a plan marker for the pim-sync plan, so a second session
   sees an owner before touching the wrapper.
4. **Truthful hints:** the config-check hints are user-facing errors. They must describe what
   exists.
5. **Alert honesty for timer units:** one desktop toast per unit per hour is not "Discord every 5
   minutes". A unit that has failed 900 times in a row deserves a louder, rarer signal.
6. **Upstream:** `pim-sync` should refuse a token whose grant has plainly expired (expiry 7 days
   old) with one sentence, instead of a Google `invalid_grant` per leg per run.
7. **Upstream:** the second DAV hop (`PROPFIND /dav/pal/<user>/` for `addressbook-home-set`) is
   still unprobed.

## f) Things to get done next (ranked; 1 to 9 are the path to a working dashboard)

1. `platforms/nixos/system/configuration.nix`: set `pim-sync.davUrl = "https://mail.artmann.tech"`
   and `pim-sync.metricsFile = "/var/lib/pim-sync/metrics.prom"` with the why-comments, in ONE batch
   with items 2 and 3.
2. `nix fmt -- modules/nixos/services/pim-sync.nix flake/parts/checks/selftests.nix platforms/nixos/system/configuration.nix`.
3. Make the selftest pins non-vacuous (remove `metricsOff ||`); reconcile the sibling's lines in the
   wrapper (duplicate `PIMSYNC_METRICS`, "JSONL" comment).
4. `nix build .#checks.x86_64-linux.pim-sync-secret-gate-selftest --no-link` (builds the publisher
   under shellcheck and runs the gate fixtures), then the evo-x2 toplevel eval, from a frozen
   worktree.
5. Run the locked dashboard (`429367a`) locally with a scratch token: `/login`, `/`, an API path,
   `/health`, `/version`. Gatus probes `/login`.
6. Full toplevel build with `--keep-going` from the worktree to enumerate stale FODs before any
   deploy.
7. Consent launcher: a re-seed mode (copy seed to runtime when they differ, names only), plus the
   runbook line.
8. Deploy when quiescent (`scripts/deploy-when-quiescent.sh --fire`, no override). Read the section
   11 line and the boot-entry anchor line in the log.
9. Verify live: unit environment, first run in the journal (no 403; expect Google `invalid_grant`
   until the consents), `metrics.prom`, `pim-sync.prom` 0644 in the collector dir, dashboard "no
   receipts, legs reporting", Gatus green.
10. Owner: publish the OAuth app (Testing to In production).
11. Owner: four consents via the launcher; deploy the seeds; re-seed; verify the Google legs.
12. Bisect the People API 400 (metadata only, then fields, then `requestSyncToken`, then page size)
    with a status-only probe; fix the request shape upstream.
13. Upstream: prove `buildflow format --check` rc 0; `nix build .#default`; templ and ui-css
    freshness.
14. Ruling on the pim-sync push (9 ahead, 8 not mine).
15. Runbook `docs/services/pim-sync.md`: the four root causes, the re-seed step, metrics, the
    `/run/secrets/rendered/` path, a known-failures block.
16. Annotate the 2026-12-03 17:59 report: "Stalwart refuses root, needs fallback" is wrong.
17. TODO pair (queue one-liner plus `docs/todo/services.md`), at most 3 new rows.
18. SystemNix CHANGELOG entry.
19. AGENTS.md lessons: restore-on-failure for Nix edits; an upstream default URL is a fleet fact;
    owner gates go in line one.
20. Rows in `docs/status/README.md` for the 05:08 and the 11:09 reports.
21. Staleness marker for `pim-sync.prom` (a run-timestamp metric, or delete the copy when the source
    is gone).
22. Gatus freshness check on `pimsync_leg_last_success_unix` at the live flip (existing plan).
23. A "failed N times in a row" signal for timer units.
24. Upstream: token-expiry pre-check in the config path.
25. Upstream: DAV preflight (one `PROPFIND` depth 0, status code only) before the legs run.
26. A registry check that no service points at `pbx.artmann.tech` except telephony.
27. A plan marker or NOW-block claim for this plan.
28. Owner ruling on the "two reports per session" convention.
29. Review the sibling's `scripts/review-citations.py` commits before any push.
30. Re-float the lock after the next upstream push; vendorHash via section 11.
31. Owner review of the first dry-run report, then the `live = true` decision.
32. Probe the second DAV hop for `addressbook-home-set`.
33. Publisher fixtures (paths as arguments).
34. An end-to-end leg with a fake DAV and a fake Google proving `metrics.prom` and the published
    copy in dry-run.
35. Re-read boot id, generation and per-file `git log` in the FIRST call of every resume.
36. `scripts/session-start-probe.sh` and the NOW block at resume.
37. Roadmap: a Prometheus rule and a SigNoz panel for the legs once metrics flow.
38. Roadmap: run the launcher once against the go-google-oauth SDK output (its URL grep was never
    run live since the SDK swap).

## g) Three questions I cannot answer myself

1. **Is another session on pim-sync right now?** The 09:03 repair and the 10:04 to 10:07 wrapper
   edits are not mine. If a session owns the remaining steps I stop here; if not, I continue at
   item 1 of section f.
2. **The OAuth app.** Will you move `pim-sync` (project `pim-sync-prod-larsartmann`) from Testing to
   In production, and shall I open the four consent URLs for you to click, or do you run
   `scripts/pim-sync-consent.sh` yourself? Without this the Google legs fail with `invalid_grant`
   whatever I deploy.
3. **Deploy and push.** HEAD carries other sessions' in-flight work (dns-blocker, ai-meter,
   papdashboard, rpi3). May I deploy HEAD as it stands once the box is quiescent, and may I push
   pim-sync `master`?

## Harvest record

Deliberately not harvested: the instruction at 11:09 was report, then wait. The follow-ups equal
those of the 05:08 report, whose non-harvest is recorded there. No queue row was minted and none
was closed in this segment. Items 1 to 9 of section f are the standing work list for whoever
continues.
