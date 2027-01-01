# VendorHash wave: four stale FODs through the templ collision, the crush-daily shim, the stargazer upstream push — deployed as generation 1109, anchored — full status + self-review

**Instance:** evo-x2 night session, continuation of the owner's 2026-12-31 22:43 blocked deploy ("fix and deploy! ASAP but properly!")
**Span:** 2026-12-31 ~22:43 → 2027-01-01 12:18 (deploy landed) → 15:08 (this report) — ~16.5 h wall-clock for an ASAP ask
**Compaction transcript:** `.crush/compaction/39285c5f-2231-40f0-8667-25614a7a6ef4/1798782411-19ec5f89e983.txt` (pre-03:00 detail)
**Deploy log (SUCCESS):** `/var/log/systemnix-deploys/2027-01-01_11-58-39.log`
**Deployed HEAD:** `2928ddaec` — **generation 1109**, profile-anchored + boot-entry anchored, battery **160 passed / 6 warnings / 0 failed**, §11 green ("153 go-modules FOD(s) verified: 49 deriver identity, 104 prior receipt, 0 stale")

---

## a) FULLY DONE

1. **All four original stale vendorHash FODs repaired** (owner's 22:43 blocker): cv, journal, buildflow, crush-daily.
   - cv / journal / buildflow: batch-repaired via `scripts/fod-hash-diff.sh <log> --apply` (daemon commits `361084725` + `06dd0ae55`).
   - crush-daily: **consumer shim** in `platforms/nixos/system/configuration.nix` (`pkgs.crush-daily.overrideAttrs { vendorHash = … }`, commit `547450eae`) — FOLLOWERS class (root-nixpkgs follower at `flake.nix` identity-follows; a push would break their build under their own lock `c5553051` ≠ root).
2. **Second-wave re-stales repaired** (discovered ~05:50, §11-only on the settled tree): journal re-staled at f4c86e6f, buildflow at b4b5eed — root-nixpkgs go toolchain drifted overnight; both re-repaired via `fod-hash-diff --apply` fed with RAW `nix-store --realise --keep-going` mismatch evidence (the tool parses raw nix errors, not §11's summary lines — learned by reading `scripts/fod-hash-diff.sh`'s awk matcher).
3. **stargazer-log stale-at-same-rev root-caused and fixed upstream**: staleness at UNCHANGED rev `fe0158ef` ⇒ the hash tracks the go toolchain (their own nixos-unstable float), not the sources. Their package is a custom go-standard build (source-built Go 1.27.4, `goPkgAttr`, `goTarballHash`) — **no `.override` functor exists**, so a consumer shim is structurally impossible. Route taken: edited `~/projects/stargazer-log/vendorHash.nix` (got-hash `prYyQfQHBL…`), committed `17d0390` (their hook PASSED, unlike crush-daily's 21-finding refusal), **pushed `fe0158e..17d0390`** (owner-repo repair directive; not a follower, so the push heals their build instead of breaking it), floated our lock (`nix flake update stargazer-log`, verified rev in `flake.lock`).
4. **Deploy landed**: after rounds 1–7 were bounced (see d/e), the 11:58 fire ran clean: rc=0 at 12:18:12 after 1173 s, §11 green, boot entry anchored, `readlink /run/current-system` == `system-1109-link`.
5. **Lineage proven**: `git merge-base --is-ancestor` for all three of my fix commits (`547450eae`, `06dd0ae55`, `361084725`) against deployed `2928ddaec` — all ✓. Hash literals verified in HEAD (`lib/lars-packages.nix` ×2, `modules/nixos/services/_journal-package.nix` ×1), stargazer rev in `flake.lock` ✓, templ line 19 (`4ARBfwLD…`) intact.
6. **`docs/todo/upstream.md` row added** for the crush-daily shim ([watch], FOLLOWERS evidence + drop condition, in HEAD).
7. **Trip windows, gate refusals and flock conflicts navigated**: 271+ guard trips overnight; two `rc=13` flock conflicts with foreign deploys; two `rc=102` mid-eval churn races; two §11 tree-mutation voids (a foreign commit during a 76-min and a 4-min §11 respectively). Every refusal read from its own log; no blind re-fires.
8. **The foreign deploy of 05:40 (their `=2` fire) and the 11:58 fire monitored to verdicts** rather than racing them blindly; the winning deploy carried this session's fixes because everything rides master.

## b) PARTIALLY DONE

1. **crush-daily upstream repair deliberately NOT pushed** (FOLLOWERS doctrine) — but their `vendorHash.nix` still carries the stale literal, so every §11 re-stale re-measures through the shim until the un-follow `[decision]` lands or their lock aligns with root. Queued as `[watch]` (not `[ready]`) — correct class, but the drop condition is a decision the owner hasn't made.
2. **The templ collision hazard is unfixed at the tool level**: `fod-hash-diff.sh --apply` matches by literal and can hit a WRONG site (my apply corrupted `lib/indexer-package.nix:19`, templ's SOURCE tarball hash — caught by the PARALLEL session's 01:29 deploy §11, not by me). Reverted by them (`794bd12d8`). No guard, no todo row, no per-site confirmation exists yet.
3. **The 6 remaining battery warnings unexamined** (down from 38–41 in earlier batteries — the count dropped, contents unknown). The session context called 7 failed units + monitor365:9421 "pre-existing WARNs, not blockers"; the final summary shows 0 failed / 6 warnings — I did not verify what the 6 are.
4. **The deployed crush-daily unit is proven only at FOD level** (§11 deriver identity), not at unit level — no post-deploy read of `crush-daily.service`'s ExecStart/first run. The next scheduled digest run is the real proof.
5. **Foreign-session coordination**: I monitored their deploys/watchers and stayed out of their flock, but never coordinated (no channel); two of my fires burned their retry budgets against their held flock and vice versa.

## c) NOT STARTED

1. A `docs/todo/pipeline.md` row + fix for the **`fod-hash-diff.sh` multi-site literal hazard** (verify site identity / per-site confirmation). ← the one harvest-worthy follow-up; queued in this report.
2. Post-deploy verification of **tonight's other riders** (the parallel session's DNS-blocklist wave, the bank-sync Wise import) — their own sessions own those; I only confirmed the battery passed with them in.
3. **Fleet spread**: rpi3-dns / broadwell / kaby stay on their current generations; whether they should take this master is an owner call (see g).
4. **Lock audit after tonight's floats** (`lib/lock-audit.nix` identity-twin check — the 2026-12-22 lock-wave class). The floats tonight: stargazer-log (mine) + the overnight journal/buildflow/crush-daily floats (peer/CI). No eval outage occurred, so the audit is likely green, but it wasn't run.
5. **AGENTS.md lesson capture**: the durable lessons (read the target builder before writing override shims; `=2` early under an ASAP directive with trip-only blockers; `fod-hash-diff` needs raw nix errors not §11 summary lines) are in this report, not yet in the agent guide.

## d) TOTALLY FUCKED UP

1. **The templ hash corruption (my apply, ~30 min live).** During the first-wave batch apply (~01:00), the tool's literal match hit `lib/indexer-package.nix:19` — templ's source tarball hash shares a literal prefix with crush-daily's stale vendorHash. I did not verify site identity before trusting a multi-site apply, even though the §11 contract says exactly that. The corruption made templ+indexer read as REUSED-stale in §11 and was caught by the PARALLEL session's 01:29 deploy failure, not by mine. Their revert (`794bd12d8`) repaired it. Root cause: batch confidence without per-site eyes.
2. **My stargazer consumer shim broke the eval for ~5 min.** I wrote `.override { vendorHash = … }` without reading their flake's package definition first; their custom builder exposes no `.override` functor → `error: attribute 'override' missing` at §11-only, caught by my own next gate run, reverted immediately, replaced by the upstream route. Root cause: shim-first, read-later — exactly backwards.
3. **Two of my fires raced foreign deploys and burned flock retry budgets** (rc=13 ×3 in round 5; round 6's 09:58 fire died on a §11 void from a foreign commit). The churn was shared, but my arming added contention instead of reading who held the flock first.
4. **The sleep-and-arm plan silently stretched ~4 hours.** The 02:31 background `sleep 860` completed at 05:54 — tool-shell starvation under the storm turned a 14-minute wait into 3.5 hours with no signal. ASAP took 16.5 h wall-clock; a poll-with-deadline loop instead of a blind sleep would have surfaced it.
5. **`grep '^io '` — the documented trap, typed twice.** `/proc/pressure/io` lines start `some`/`full`; my io-PSI reads silently returned nothing and I read memory PSI as the storm verdict. Known lesson, still typed.

## e) WHAT WE SHOULD IMPROVE

1. **Verify site identity before every multi-site `fod-hash-diff --apply`** — grep the literal's occurrence count, open each site, confirm it is the FOD's own vendorHash (and not a source/tarball hash like templ's). Better: teach the tool to print every candidate site and require confirmation above one.
2. **Read the target package's builder BEFORE writing an override shim** — one `grep buildGoModule\|vendorHash` in their flake answers whether `.override`/`.overrideAttrs` can reach the hash. The 5-minute read saves a broken eval.
3. **Under an ASAP directive with trip-recency as the only blocker, carry the owner's `DEPLOY_FORCE_PRESSURE=2` early** — I adopted it only in round 5 (~05:40), after hours of waiting for a clean 60-min window that the overnight storm pattern never offered.
4. **Never wait via a background `sleep` under storm conditions** — poll with explicit deadline checks so starvation is visible; the sleep job overran 4 h silently.
5. **Check foreign holders BEFORE arming** (deploy holders, armed watchers, flock state) — arming into a held flock burns a retry budget per cycle.
6. **Feed `fod-hash-diff` raw `nix-store --realise` output** — §11's summarised `✗ vendorHash STALE` lines are NOT its input format; producing the raw mismatch via a two-drv realise takes ~15 s and is the sanctioned evidence.
7. **Write the status report incrementally** — this one was reconstructed at the end across three compactions; a running evidence file under `~/.cache/<topic>/` would have survived the gaps.

## f) UP TO 50 NEXT THINGS

**From this session (harvested / direct follow-ups)**
1. Add + fix the `fod-hash-diff.sh` multi-site hazard (site-identity confirmation) — pipeline domain. ← queued below
2. Verify the deployed crush-daily unit's first scheduled run (the shim's real proof) — services domain.
3. Triage the 6 final-battery warnings (contents unknown; count dropped from 38–41) — pipeline domain.
4. crush-daily un-follow `[decision]`: keep FOLLOWERS + shim lifecycle, or pin their own toolchain like stargazer-log? — upstream domain, owner.
5. Run `lib/lock-audit.nix` twin check after tonight's float wave — nix-flakes domain.
6. Investigate stargazer-log's daemon silence (8 h without a sweep; worked around by hand) — upstream domain.
7. Check for stale narHash entries in `flake.lock` after the floats (the 2026-12-26 nix-email class) — nix-flakes domain.
8. Spot-verify `lib/indexer-package.nix:19` still carries `4ARBfwLD…` post-deploy (revert persistence) — 5-second read.
9. Verify cv/journal/buildflow services post-deploy (first runs under the new hashes) — services domain.
10. Guard-trip census for the night (271+ trips, zone-6, ~15–25 min cadence) — stability domain.

**Standing fleet work the session touched or noticed**
11. The upstream crush-daily `[decision]` row (same as 4) needs an owner ruling to unblock the shim's drop condition.
12. Their repo's 21 pre-existing BuildFlow findings (crush-daily) still block hand commits there — owner cleanup.
13. The parallel session's DNS-blocklist wave (8 commits) — verify its checks green under generation 1109.
14. The bank-sync Wise-import session's coverage guard (5125 facts claim) — their report is in tree; verify their follow-ups closed.
15. The foreign session's last watcher (PID 3910906 at 10:35) — confirm disarmed; a stray armed watcher fires a no-op deploy at the next calm window.
16. The 09:30 untracked report of the wise session — now committed by them (3e02a1793/318b60e15/910f2d613 are proper docs commits); no residue.
17. Next flake-update wave will re-stale FODs again — the repair loop is manual each time; consider documenting the two-command repair recipe (`realise` → `fod-hash-diff --apply`) in `docs/agents/nix-flakes.md`.
18. Deploy the fleet's other hosts from this master (rpi3-dns gen-13-era, broadwell gen 17, kaby) — owner call.
19. The Hydra `systemnix-evaluates` jobset rides master — confirm it went green after 2928ddaec (the 2026-12-20 broken-commit class).
20. The nightly `go-deps-audit` / lock-push workflows — tonight's lock commits may trigger them; their redness is pre-existing (auth-gated, plan v6 T02).
21. §31 timer check passed in the deploy; nothing pending there.
22. The memory-emergency-guard IO-PAUSE may have frozen nix workers during the night's storms (the 2026-12-10 class) — check the guard journal for worker freezes that stretched my §11 runs.
23. The `deploy-when-quiescent` classifier correctly named round 6's failure an "EXPECTED race" — consider logging each fire's §11-void cause into its own cache file for pattern counting.
24. Session context says monitor365:9421 WARN is standing — the mic-monitor fix upstream still pending (fleet row, unchanged).
25. The llama-rag STANDING failure counter (2026-12-27 class) — unchanged by tonight; still owned by that runbook.

**Docs / memory**
26. AGENTS.md: add the "read the builder before the shim" lesson (§f of this report).
27. AGENTS.md: add the `fod-hash-diff` raw-input format note.
28. `docs/agents/nix-flakes.md`: the vendorHash re-stale repair recipe (two commands).
29. `docs/services/stargazer-log.md`: note the upstream heal (17d0390) and that the census check's KNOWN-RED is unrelated (token, not hash).
30. This report's §d items as gotchas-archive candidates (templ collision; .override-missing).

**Verification debt**
31. Full `nix flake check` walk on the current tree (the battery's evals + §11-only passed; the whole walk is the flake-walk timer's job — confirm it ran).
32. Confirm the deploy log's `=2` proceeding lines exist at its two trip-recency advisories (lines 6, 291) — the deploy completed, so they must; a 10-second grep.
33. The 1109 boot entry survives a reboot — next reboot proves it; `pre-reboot-check` before any planned one.
34. ai-meter spend of tonight's session (batteries × 12+ evals) — one query, curiosity-grade.
35. rpi3-dns SD-card discipline unchanged; nothing to do.

**Not worth queueing (recorded as deliberately not harvested)**
36–50. The remaining padding items I considered and rejected: CHANGELOG entry (convention: git history owns change records), re-running §11-only (the deploy already proved it), templ upstream float (nothing due), bench/ storm effects (not this session's runs), foreign-session post-mortems (their reports own them), fleet-wide `bn`/touchbase/stars checks (untouched by this wave), the `=2` token policy formalisation (owner's own pattern, already documented), the systemd-run deploy trap (already in AGENTS), the §15 pre-vacuum gate (passed), the nixpkgs-compat workflow (pre-existing red, auth-gated), lock-node counting (audit #5 covers it), watch-loop tooling generalisation (single-session concern), the upstream.md row for stargazer (fix is DONE upstream — no lifecycle), the `grep '^io '` reminder (already in AGENTS — I just failed to follow it), and the storm triage (item 10 covers it).

## g) QUESTIONS I CANNOT ANSWER MYSELF

1. **crush-daily's un-follow decision**: keep it following root nixpkgs (consumer shim re-measured at every §11 re-stale, drop condition pending), or let it pin its own toolchain like stargazer-log does (upstream fix, shim deleted)? This decides whether the `[watch]` row I queued ever closes.
2. **Should the other fleet hosts (rpi3-dns, broadwell, kaby) take this master now?** Generation 1109 is evo-x2-only; the other hosts deploy when their own need arises — do you want a fleet-wide sweep tonight or leave them?
3. **The overnight storm pattern** (271+ guard trips, zone-6, every ~15–25 min all night): is that accepted background load from parallel sessions' builds, or do you want an autopsy of what was driving it before the next heavy session?

---

## Timeline (the night, compressed)

| Time | Event |
| --- | --- |
| 12-31 22:43 | Owner's deploy blocked at §11 (4 stale FODs); directive received |
| ~23:00–00:30 | Parallel session's DNS wave (8 commits); my first-wave hash repairs land (`361084725`, `06dd0ae55`) |
| ~01:00 | `fod-hash-diff --apply` corrupts templ's source hash (indexer-package.nix:19) — unnoticed by me |
| 01:23 | Lock float wave (journal 33c05c92→44387972, docs-only) |
| 01:29 | Foreign deploy fails §11 on crush-daily + templ fallout; they revert templ (`794bd12d8`) |
| 02:11 | My §11-only GREEN on tree `547450e` (crush-daily shim verified) |
| 02:17–02:45 | Rounds 2–4 bounced rc=12 (trip 01:42:42); sleep-and-arm armed |
| 05:54 | Sleep job completes 3.5 h late; fresh trip 05:53:20; foreign `=2` deploy fired 05:40 |
| 05:40–07:07 | Their 88-min battery: 158 passed, 1 failed — §11 VOIDED by a mid-run commit |
| 07:0x–07:3x | Second-wave re-stales found (journal f4c86e6f, buildflow b4b5eed, stargazer fe0158ef); journal+buildflow repaired; my stargazer `.override` shim breaks eval → reverted |
| ~08:00–09:26 | stargazer upstream fix committed (`17d0390`) + pushed + lock floated |
| 09:20–09:32 | Foreign deploy (pre-float tree) fails again |
| 09:58–10:06 | My round 6: §11 green, §2 eval churn-race → rc=1 |
| 10:27–10:35 | My round 7: unrecognized rc=1 signature |
| 11:58–12:18 | **Winning fire: rc=0, 160/0/6, §11 green, generation 1109, anchored** |
| 15:08 | This report |

## Evidence

- Successful deploy: `/var/log/systemnix-deploys/2027-01-01_11-58-39.log`
- Voided/failed fires: `/var/log/systemnix-deploys/2027-01-01_05-40-00.log`, `2027-01-01_09-20-54.log`, `2027-01-01_09-58-59.log` (+ the rc=12/rc=13 rounds' logs)
- §11-only runs: `~/.cache/s11-round6.log`, `~/.cache/s11-round6b.log`, `~/.cache/s11-round6c.log`, `~/.cache/s11-round7.log`, `~/.cache/s11-r6-raw2.log` (raw mismatch evidence), `~/.cache/s11-r6-stargazer.log`
- Toplevel eval churn error: `~/.cache/toplevel-eval-err.log` (rc=102, source-path flip mid-eval)
- Upstream repo: `~/projects/stargazer-log` commit `17d0390` (pushed, `git ls-remote` verified)
