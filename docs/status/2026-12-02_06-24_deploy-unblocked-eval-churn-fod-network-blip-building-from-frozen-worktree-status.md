# Status: deploy unblocked (2026-12-02 05:55-06:24) — eval churn + FOD network blip, now building from a frozen worktree

**Scope:** this session only: the `DEPLOY_FORCE_PRESSURE=2 nix run .#deploy` refusal the owner pasted, and the deploy I fired afterwards.

## a) Fully done

| # | Item                                                                             | Evidence                                                                                                                                                                                            |
| - | -------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1 | Diagnosed failure §2 (evo-x2 eval failed): shared-tree churn, not a config error | `nix eval …toplevel.drvPath` in the shared tree: rc=102 `contents have changed` while a parallel session had `pkgs/nix-import-lint/internal/nixlex/lexer_test.go` modified + 2 untracked test files |
| 2 | Proved eval in a detached worktree                                               | `~/.cache/deploy-fix/wt` at `7328ad985` rc=0, then moved to HEAD `59988bd66` (`git switch --detach`) rc=0, drv `f7kvs2ggj9fa…-nixos-system-evo-x2-27.05.20261129.e713fda.drv`                       |
| 3 | Diagnosed + fixed failure §11 (both legs): `library-policy-68974c30…-go-modules` | log: `charm.land/log/v2@v2.0.1: proxy.golang.org … TLS handshake timeout`; one `nix-store --realise --keep-going <drv>` retry rc=0, output `g4n4qsksag…-go-modules` now valid                       |
| 4 | Confirmed a deploy was needed                                                    | running deriver `s9awpdqsggc7…-evo-x2-26.11.20261124.58d0d3e.drv` != tree drv                                                                                                                       |
| 5 | Waited out the 60-min guard-trip window instead of forcing                       | fired at trip age 61 min, no `DEPLOY_FORCE_PRESSURE`                                                                                                                                                |
| 6 | Deploy fired from the frozen worktree                                            | `~/.cache/deploy-fix/wt`, log `~/.cache/deploy-fix/deploy.log`; battery **149 passed, 89 warnings, 0 failed** (owner's run: 146/92/3)                                                               |

## b) Partially done

| # | Item                     | State at 06:24                                                                                                                                                                                       |
| - | ------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1 | The deploy itself        | `nh os switch .` running (pid 624638), **2664 derivations** to build (nixpkgs float `58d0d3e` → `e713fda`, near-full rebuild), log shows 338 `building` lines, last in Rust `cargo-package-*` crates |
| 2 | Post-switch verification | NOT done: profile == current-system, boot-entry anchor, failed units, core services. deploy.sh does its own anchor assertion; my independent check is pending                                        |

## c) Not started (out of this session's scope, noticed)

- The 9 failed units the battery only warned about: `home-lars-.cache-go-build`, `go-mod`, `golangci-lint` automounts + mounts (the HM-symlink-vs-automount class from 2026-12-01, now on the three Samsung go-cache paths), `borgbackup-job-hetzner`, `btrbk-data`, `inboxclean-sync`. Deploy runs a blanket `reset-failed`; that clears the flag, not the fault.
- Running generation still `Requires` 7 non-boot-critical mounts (battery §4 warning).
- Stale `nixos-hermes` / `nixpkgs-llama-rag` advisory MISMATCH (§0) and the two unbuilt `ci_runner_cache_*` gatus metrics (§10).
- The log line count and the 338 count did not move between my last two reads (roughly 06:05 → 06:24); either a long silent build or a stall. Unverified at report time.
- Three stale `~/.cache/*` worktrees of mine/previous sessions exist (`deploy-wt/wt`, `wt2`); I added `deploy-fix/wt`. No cleanup.

## d) Screwed up

- First `pgrep` after firing the deploy was piped through `scripts/redact-argv.sh` from the worktree: it failed (`REDACT_SED` not resolvable relative to the worktree), so the holder check printed nothing. Harmless, but a failed probe is not a "no holder" reading; I re-ran without the pipe.
- Tried `git checkout --detach` in the worktree first; the hook blocked it. Should have reached for `git switch` directly.
- An early monitoring `sleep 1740` call was interrupted and returned nothing; wasted ~29 min of visibility.

## e) Improve

1. deploy.sh §2 should evaluate from a frozen copy of HEAD (worktree) or retry once on rc=102 `contents have changed` instead of failing the battery; this is the third recorded occurrence of the class.
2. vendor-freshness §11 should retry a non-hash FOD failure once (network class: `TLS handshake timeout`, `dial tcp`, HTTP 2 framing) before FAILing the battery; the owner's run was a pure network blip.
3. The §11 failure message says "NOT REALISED … hollow-leg class" even when the build failed for a network reason and the reason is printed above it; misleading wording.
4. Battery output is 7000+ lines with 80+ "ExecStart binary not built yet" warnings that are always present before a build; noise that buries the 3 real failures.
5. Monitoring: poll with shorter, bounded sleeps and capture once to a file; never rely on one long sleep.

## f) Next (this session's thread only, in order)

1. Confirm the build is progressing (store path count / `nix store ping`-style progress), not stalled at `darling_core`.
2. On finish: `readlink /run/current-system` == newest `system-N-link` by number.
3. Check the log for `✓ Boot-entry anchored` (or `repaired`).
4. Grep the deploy log for exit code 4 / `Activation failed`.
5. Read post-switch failed units via `ExecMainStatus`/`ExecMainCode`, not `Result`.
6. Verify the three go-cache automounts after switch: did the new generation drop them or still declare them.
7. `systemctl show local-fs.target -p Requires --value` on the new generation: count non-boot-critical mounts.
8. dnsblockd, Caddy, Pocket ID, SigNoz, Gatus liveness post-switch.
9. `nix-store -q --deriver` receipt for the `library-policy` FOD output still valid post-deploy.
10. Decide whether `DEPLOY_FORCE_PRESSURE=2` should require an explicit `--i-know` flag; the owner used it inside a trip window.
11. Queue: deploy.sh rc=102 retry/frozen-eval row (docs/todo/pipeline.md).
12. Queue: §11 network-class retry row (docs/todo/pipeline.md).
13. Queue: trim §12 "not built yet" noise to a count (docs/todo/pipeline.md).
14. Investigate `borgbackup-job-hetzner` failure (ExecMainStatus) after the deploy.
15. Investigate `btrbk-data` failure after the deploy.
16. Investigate `inboxclean-sync` (36 of 38 runs failed per 2026-11-29 report) after the deploy.
17. Go-cache automount vs HM symlink: confirm which generation owns the fix; the 2026-12-01 hardening asserted `home.nix` has no collision, yet 3 automounts fail live.
18. Clean up `~/.cache/deploy-wt/wt`, `wt2` and, after the deploy, `~/.cache/deploy-fix/wt` (`git worktree remove`).
19. Re-run `scripts/session-start-probe.sh` after the deploy to refresh workflow/backlog state.
20. Check the mid-battery tq dispatch (immich backup stale) did not edit the tree during the build; it was dispatched with `--cwd /home/lars/projects/SystemNix`.
21. Delete this report's follow-ups into TODO_LIST + docs/todo per the TODO system rule, or record why not harvested.
22. Record the "frozen worktree deploy" procedure as the default answer to eval rc=102 in docs/agents/nix-flakes.md.
23. After the deploy, re-run the standby `scripts/backlog-flow.sh` numbers only if queue rows were touched.
24. Watch the first scrub timer firing on the new generation (freeze #67 class): `journalctl -u btrfs-scrub` after next timer window.
25. Verify `preferred` in `/boot/loader/loader.conf` names the new generation's entry after a boot completes.
26. Verify the DMS settings backup step in the log succeeded (`Backing up DMS settings`).
27. Confirm `Reaping displaced buildcache cache dirs` did not remove live cache paths.
28. Check IO/memory guard trips during the 2664-drv build (`/var/lib/memory-emergency-guard/last-trip` mtime vs deploy start).
29. Confirm `ci_runner_cache_over_limit` / `ci_runner_cache_trim_time_seconds` metrics appear post-deploy (the §10 loan warning).
30. Confirm `papdashboard-icons` subset was built by the deploy (§16 "never realized" warning).
31. Confirm `check-contact-registry-drift.sh` missing warning (§21): file absent or renamed?
32. Trash at 18G (§20): owner decision, not agent.
33. Re-verify §11 after the switch reports 0 FAIL on a re-run of `pre-deploy-check.sh --section-11-only`.
34. Update the AGENTS.md "Prove a repaired toplevel from a FROZEN worktree" paragraph with this instance (eval churn on a clean tree, no FOD repair involved).
35. Ask whether parallel sessions should be paused during a deploy build (policy question, owner).
36. Verify post-deploy `post-deploy-check.sh` section results in the log end.
37. Confirm the SigNoz dashboards drift verdict ran (first live run pending per AGENTS.md).
38. Check the two other `library-policy-68974c30…-go-modules.drv` store drvs (`cqf9x3ss…`, `kqqmqihg…`) are stale leftovers and not reachable from the toplevel.
39. Check whether the lock wave that moved nixpkgs (`e713fda`) was intended; it forces the full 2664-drv rebuild on every host.
40. After switch, verify `niri`/DMS session survived (graphical session restarts on HM activation).
41. Verify HM generation for user `lars` switched too (home-manager generations list).
42. Confirm the `hermes` session check and tq double-pool check in the log passed.
43. Re-check `systemctl --failed` 30 min after switch (strike ledger cleared by blanket reset; second-failure class).
44. Confirm `boot-mirror-sync` SubState `waiting` and entry diff empty after the gen-install.
45. Record the deploy generation number and duration in CHANGELOG per repo convention.
46. Verify `ai-meter`, `cv`, `summit-planner` ExecStart layout post-build (§12 warnings "verify layout after build").
47. Confirm no `203/EXEC` in the journal for the newly built units in the first 15 min.
48. Check whether `--show-trace` would have made the §2 failure self-explanatory; if so, have pre-deploy §2 print the tail of the eval error.
49. Capture the final battery/build/switch phase timings from the log into the deploy log forensic path convention (`/var/log/systemnix-deploys/`).
50. Owner: rule on whether the guard-trip 60-min gate should stay when PSI is low and the trip is a single event.

## g) Questions I cannot answer myself

1. Was the nixpkgs float to `e713fda` (and the `nixos-hermes`/`nixpkgs-llama-rag` pins) deliberate, or should the lock be rolled back to `58d0d3e` so the deploy is a small delta instead of 2664 derivations?
2. The three Samsung go-cache automounts fail on the running generation: is the intended end state HM symlinks into `/mnt/buildcache` (mounts dropped from config) or real automounts (symlinks removed)? That decides whether the new generation fixes or still carries the fault.
3. Should parallel agent sessions be paused while a deploy builds (the eval churn class), or should deploy.sh alone absorb it via a frozen-copy eval?

## Deploy log pointers

- Log: `~/.cache/deploy-fix/deploy.log` (append-only during the run; `deploy rc=N` line lands at the end)
- Worktree: `~/.cache/deploy-fix/wt` at `59988bd66`
- Forensics: `/var/log/systemnix-deploys/<ts>.log` (30-day retention)
