# Forgejo both-way sync: diagnosis, live repairs, code in tree (NOT deployed) — status

**Session:** 2026-12-02 ~10:20 → 10:46 CET, host evo-x2, running generation 1037
(`/nix/store/zbkvfa7xmkgv2g3az3i6zp3pcwm3m2ks-nixos-system-evo-x2-27.05.20261129.e713fda`)
**Trigger:** owner asked "Does forgejo work superbly?", then "go fix it all properly; Sync in both directions",
then this status request (WAIT FOR INSTRUCTIONS afterwards).
**Prior reports of this session:**
`2026-12-02_06-24_…status.md` (deploy run), `2026-12-02_10-00_deploy-succeeded-gen-1037-…-status.md`.

Headline: the web app and both EXISTING sync legs are healthy; every journal error class is
root-caused; two live repairs were applied (one of them backfired and is contained); the
both-directions code is written but its fixture build is RED, nothing is deployed.

---

## a) FULLY DONE

| #   | Item                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       | Evidence                                          |
| --- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------- |
| a1  | Web app health: `forgejo.service` + `forgejo-runner-evo\x2dx2` active; `/`, `/api/healthz`, `/api/v1/version`, `/user/login` → 200 over HTTPS; 7 bootstrap oneshots exited clean                                                                                                                                                                                                                                                                                                           | live probe 10:2x                                  |
| a2  | Full repo census (536 repos): 484 non-empty pull mirrors, 3 empty mirrors, 48 native non-empty + 1 native empty (`lars/cvagent`)                                                                                                                                                                                                                                                                                                                                                           | `repos.jsonl`, `~/.cache/forgejo-fix/census.sh`   |
| a3  | GitHub → Forgejo direction measured fresh: oldest `mirror_updated` = 07:59 today (2 h interval) — no frozen mirror                                                                                                                                                                                                                                                                                                                                                                         | census                                            |
| a4  | Forgejo → GitHub direction measured: 41 push mirrors; of the 30 native repos with a `LarsArtmann/<name>` twin, 26 are in sync (default-branch head identical)                                                                                                                                                                                                                                                                                                                              | `pushcensus.out`                                  |
| a5  | Error class 1 `migration/cloning from 'github.com' is not allowed` ROOT-CAUSED as **DNS/WAN outage windows, not forgejo config**: clusters 11-28 (152, the gen-1034 dnsblockd cascade), 12-01 (543, emergency-boot morning), 12-02 (116, 05:59 and 09:31); dnsblockd journal shows DoT forwarder `i/o timeout` to 1.1.1.1/9.9.9.9 in the same windows; the 41 push mirrors carry the same text as `last_error` from the 05:59:40 tick. No `[migrations]` allowlist is configured or needed | `journalctl -u forgejo`/`-u dnsblockd` histograms |
| a6  | Error class 2 `failed to update mirror repository` (docs, project-discovery-daemon, go-workflow-auditlog) = `Could not resolve host: github.com` at 09:31 — same class as a5                                                                                                                                                                                                                                                                                                               | journal context lines                             |
| a7  | Error class 3 `Failed to get mirror: Mirror does not exist` = ONE zombie mirror, `lars/nixpkgs` (re-interval PATCH 500, quarantined 144 runs)                                                                                                                                                                                                                                                                                                                                              | journal + API                                     |
| a8  | Error class 4 stale commit-graph locks: 4 found (golangci-lint + DynamicMinecraftNetwork 08-12, auto-deduplicate 09-24, terraform-diagrams-aggregator 11-02), **removed** (trash-put, as root, with no git process alive); `remaining: 0`; 0 lock errors since 11:00                                                                                                                                                                                                                       | `~/.cache/forgejo-fix/repair.sh`                  |
| a9  | Found the real Forgejo → GitHub gap: 3 native repos with a GitHub twin and NO push mirror — `google-domain-detector` and `io-surface` are 8 days ahead of GitHub (forgejo 11-30, GitHub 11-22), `go-compliance` same head. Cause: hand-maintained `canonicalRepos` list never got them                                                                                                                                                                                                     | `detail.sh`                                       |
| a10 | Code written in tree (uncommitted, daemon will sweep): `forgejo-push-mirror` discovery (auto-attach to native repos with a history-proven GitHub twin, refuses unrelated same-name repos), new `forgejo-back-pull` (GitHub → Forgejo fast-forward-only reconciler), new `forgejo-commit-graph-lock-clean`, module wiring (2 services, 2 timers, option `services.forgejo.autoPushMirrors`, system-health monitoring)                                                                       | `git diff --stat`: 3 files, +634/−32              |
| a11 | Fixture tests written for all three (discovery 6 shapes, back-pull 7 scenarios incl. token-never-in-argv, lock cleaner 3 states)                                                                                                                                                                                                                                                                                                                                                           | `flake/parts/checks/fixtures-forgejo.nix` +155    |

## b) PARTIALLY DONE

| #  | Item                                                  | What is missing                                                                                                                                                                                                                                                                                                                                             |
| -- | ----------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| b1 | Both-directions code                                  | Fixture build `checks.x86_64-linux.forgejo-scripts-fixture` is **RED**: shellcheck in `forgejo-back-pull` — 2× SC2155 (declare-and-assign), 1× SC2295 (`${rel#https://$GITHUB_HOST/}` unquoted), 2× SC2261 (two `<<<` on one awk: `only_gh`). The push-mirror script itself builds clean and its 4 pre-existing fixtures pass; the new tests have never run |
| b2 | Zombie `lars/nixpkgs` repair                          | **BACKFIRED, contained** — see d1                                                                                                                                                                                                                                                                                                                           |
| b3 | Module wiring                                         | Not evaluated: no evo-x2 toplevel eval, no `nix flake check`, no `nix fmt`, no negative-test run for the new units (family condition audit, systemd shape audit, deploy-restart audit, stray-unit audit are unproven)                                                                                                                                       |
| b4 | Deploy of the earlier signoz E2BIG + `compgen` fixes  | Still NOT deployed (gen-1037 lacks them); `signoz-provision` still `failed` from its 08:06 run (live dashboard is correct from my manual PUT)                                                                                                                                                                                                               |
| b5 | Push-mirror `last_error` fields                       | 41 mirrors still show the 05:59 DNS-outage text; they clear at the next 8 h tick or a `push_mirrors-sync` POST — not triggered                                                                                                                                                                                                                              |
| b6 | This report's TODO rows / runbook updates / CHANGELOG | Not written (waiting for instructions)                                                                                                                                                                                                                                                                                                                      |

## c) NOT STARTED

- Issues / PR / label two-way sync (the R&D track, `docs/brainstorming/2026-10-16_two-way-github-forgejo-issue-sync.md`, TODO row 491). "Both directions" here covers GIT REFS of native repos only.
- GitHub-only branches flowing to Forgejo (back-pull reports them, never creates them — resurrection risk).
- Org-namespace push-mirror discovery (`[decision]` row 534): discovery is user-keyed only.
- Clearing the 41 `last_error` strings by forcing a push-mirror sync.
- Root cause of the WAN/DNS outage windows themselves (eno1 link flaps, DoT timeouts) — outside forgejo; stability domain.
- Worktree cleanup: `~/.cache/deploy-fix/wt` (mine), other sessions' `~/.cache/deploy-wt/wt{,2}` untouched.

## d) TOTALLY FUCKED UP

| #  | What                                                                                                                                                                                                                                                                                                                                                                                                                                          | Damage                                                                                                                                                                                                                        | State now                                                                                                                                                                                                                                              |
| -- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| d1 | I applied the runbook's zombie fix (DELETE + let the sync recreate) to `lars/nixpkgs` WITHOUT reading why it failed originally. Root cause found afterwards: `MigrateRepository: Clone timed out. Consider increasing [git.timeout] MIGRATE` — the 3.6 GB nixpkgs fork cannot clone inside the 600 s migrate timeout. The re-migrate ran 10 min, returned HTTP 500, and recreated the SAME zombie row (mirror, empty, `mirror_updated` 0001). | The 3.7 GB on-disk copy (never usable, repo was `empty`) is gone; `forgejo-github-sync.service` went `failed` at 10:45 (exit 1, one OnFailure page); phases 2–4 (reconcile, re-interval, avatars) were SKIPPED for that cycle | **Contained by itself**: the repo row exists again, so the script prints "Already mirrored" on the next run (11:34) and the unit returns to green. Net effect versus before: no fix, one failed cycle, a page. The real fix is a decision (question 2) |
| d2 | In my "What can and should we fix" answer I called the `not allowed` class a config fault ("no migration allowlist is set → fix top"). That premise was WRONG (it is DNS outage windows, a5). Caught before any config was changed                                                                                                                                                                                                            | None in the tree; a wrong statement reached the owner                                                                                                                                                                         | Corrected here                                                                                                                                                                                                                                         |
| d3 | I asserted in code comments that "a push mirror force-pushes". Source: TODO row 501 ("clobbers GitHub-only pushes"), not forgejo source. **Unverified claim**                                                                                                                                                                                                                                                                                 | Comment could be wrong; the auto-attach refusal logic is conservative either way                                                                                                                                              | Flagged; verify against v15 `services/mirror/push.go` before deploy                                                                                                                                                                                    |
| d4 | Shared tree carried foreign staged changes while I worked: `D lib/zz-hooktest-orphan.nix`, `M pkgs/nix-import-lint.nix` (another session). Not touched by me                                                                                                                                                                                                                                                                                  | None                                                                                                                                                                                                                          | Flagged per the concurrency rule                                                                                                                                                                                                                       |

## e) WHAT WE SHOULD IMPROVE

1. **Read the original failure before repeating a "proven" fix.** The runbook's zombie recipe was proven on a small repo; the timeout class needs `[git.timeout] MIGRATE` raised or a skip list. Add the timeout class to the runbook.
2. **`canonicalRepos` as a hand-maintained list is the drift class** (3 repos, 8 days stale on GitHub, zero alerts). Discovery by shared history closes it; add a Gatus/textfile metric `forgejo_push_mirror_missing` so a repo that cannot be auto-attached pages.
3. **Back-pull needs a metric set** (`forgejo_back_pull_{diverged,pulled,gh_only,ahead}`) and a fail-closed Gatus check like the dead-mirror check; today the only signal would be unit failure.
4. **The lock cleaner makes the 2026-11-24 silent-staleness bug invisible at the cause**; the upstream bug (prune without credential helper + failed prune reports SUCCESS) is still open — row 579.
5. **`[git.timeout] MIGRATE` vs repo size**: every future large-repo migrate will hit 600 s. Decide a value or a skip list, and make `forgejo-mirror-github` print the server's reason (it only prints `HTTP 500`).
6. **Runbook lines that say "transient, self-heals" hide volume**: 543 failures in one day was an outage, not a blip. Mirror-sync failures should be a DNS-outage symptom check in monitoring, not journal noise.
7. **AGENTS.md says sudo is dead in agent shells; it worked in this session** (`sudo -n true` rc 0, root writes done). Version-scoped rule again — record the probe result with the crush version.
8. **My probe hygiene**: helper scripts under `~/.cache/forgejo-fix/` source the sync env and the admin token at runtime (nothing secret stored on disk); they must be trashed at close-out. Lock files went to `/root/.local/share/Trash` via `trash-put` (4 zero-byte files).
9. **Residual clobber window is real**: between a GitHub-first push and the next back-pull run (≤10 min) a forgejo-side commit's `sync_on_commit` push can still overwrite it. GitHub webhooks would close it (R&D track).
10. **The fixture harness needed a URL-rewriting `git` stub**; worth extracting into the shared stub scaffolding row (TODO row 137) rather than a third hand-rolled copy.

## f) Next (ordered)

**Finish and ship the both-way sync**

1. Fix the 5 shellcheck findings in `forgejo-back-pull`; rebuild `forgejo-scripts-fixture` to green.
2. Verify from forgejo v15 source that push mirrors force-push (d3); fix the comment if not.
3. `nix fmt -- <3 files>`; `git status` check for unrelated rewrites.
4. `nix eval` evo-x2 toplevel (frozen worktree) — proves family/systemd/stray/deploy-restart audits accept the 2 new units.
5. `nix flake check --no-build --all-systems` (capture to `~/.cache/fc.log`).
6. `CASES=… bash scripts/negative-test-lints.sh` for every touched lint group.
7. Commit through the hook (`nix develop -c git commit`) with a real message; reword the daemon commits of my files.
8. Deploy from a frozen worktree at the committed rev (`scripts/deploy-when-quiescent.sh --fire`); carries signoz E2BIG + `compgen` fixes too.
9. Post-deploy: `signoz-provision` exit 0; drift leg prints PASS; `forgejo-back-pull` first run prints `N in sync`; lock-clean first run `removed 0`.
10. Verify `google-domain-detector`, `io-surface`, `go-compliance` got push mirrors and GitHub heads equal forgejo heads.
11. Prove the reverse leg live on a scratch repo: commit on the GitHub side → next back-pull fast-forwards forgejo (never on a real repo first).
12. Add `forgejo_back_pull_*` textfile metrics + fail-closed Gatus check (e2).
13. Add `forgejo_push_mirror_missing` metric (e1).
14. Add `forgejo-back-pull` to deploy.sh's post-switch start (it is timer-only today).
15. Runbook `docs/services/forgejo.md`: new "Both directions" section (contract, residual window, GitHub-only branches report-only), update the lock section (cleaner exists), add the migrate-timeout class to the zombie section.
16. TODO rows: services.md (nixpkgs timeout decision, issues two-way sync still open), monitoring.md (two metrics), upstream.md (prune bug row stays), pipeline.md (shared git-rewrite stub).
17. CHANGELOG entries for the lock repair and the new units.
18. Trash `~/.cache/forgejo-fix/`, `~/.cache/deploy-fix/wt`.
19. AGENTS.md: sudo-probe lesson (e7) + "read the original failure before a proven recipe".

**Decisions and follow-ups (owner or next session)**
20. `lars/nixpkgs`: raise `[git.timeout] MIGRATE` or skip-list (question 2).
21. Clear the 41 `last_error` strings with one `push_mirrors-sync` sweep after deploy.
22. Resolve the 15 native repos whose push mirror targets a non-`LarsArtmann` owner (labelled "forgejo-only" by my census; target unverified).
23. `hermes-agent/SystemNix` (fork on forgejo, GitHub head differs, no push mirror): decide whether forks are in scope.
24. Close TODO row 577 (auto-deduplicate lock) — lock removed, cause fixed by cleaner after deploy.
25. Close row 501's macOS origin question for the 3 newly attached repos (do their clones push forgejo-first? yes for the 2 ahead ones).
26. Org-namespace discovery (row 534).
27. Issues/PR two-way sync design doc (row 491) — still the owner's stated wish.
28. GitHub webhooks → forgejo-back-pull trigger to shrink the clobber window.
29. `forgejo-mirror-github`: surface the server error body on migrate failure (today `HTTP 500` only).
30. DNS/WAN outage windows: ticket in stability.md with the three timestamps and the DoT timeout evidence.
31. Signoz-provision: `http()` clears `$RESP` on curl failure; E2BIG row (already queued idea from the 10:00 report).
32. Pre-commit leg banning `compgen` in store-bash scripts (pipeline.md, from the 10:00 report).
33. `pre-reboot-check` reading `preferred` (question 2 of the 10:00 report, still open).
34. pim-sync 403/400, crm-liveness, inboxclean-sync — the 3 remaining failed units from the 10:00 report.
35. Daemon heuristic-commit rewording policy (question 3 of the 10:00 report).

## Probe commands used (reproducible)

- Census: `sudo -n bash ~/.cache/forgejo-fix/census.sh` / `pushcensus.sh` / `detail2.sh` (token from the sync unit's `EnvironmentFiles`, never printed)
- Errors by day: `journalctl -u forgejo --since … | rg -c "is not allowed"`
- Locks: `sudo find /var/lib/forgejo/repositories -maxdepth 6 -name '*.lock' -path '*commit-graph*'`
- Live mount safety (earlier question): `systemctl show local-fs.target -p Requires --value` → only `-.mount boot.mount nix.mount`

## Self-harvest

No TODO row was written this session (waiting for instructions). Items 16, 20, 30–35 are the harvest candidates and must land in `TODO_LIST.md` + the matching domain library before this report is considered closed.
