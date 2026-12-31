# Green tree proven; the blocker is a saturated USB build cache, not the upstream tips; an owner-forced deploy is in flight

**Date:** 2026-12-07 16:39 CET
**Session:** ad-hoc continuation of the 16:10 rc=102 session (handoff summary → "get this all done", manager-mode with subagent fan-out)
**Host:** evo-x2, NixOS 27.05.20261201.c555305
**HEAD at authoring:** `75ce9f761`
**Running generation:** `system-1041` (`/run/current-system` → `pf53kp2s…`), **nothing deployed by this session**
**Live deploy at authoring:** PID 3076843, started 16:06:15, `DEPLOY_FORCE_PRESSURE=2`, log `2026-12-07_16-06-27.log`, 33 m 57 s elapsed, at §11

---

## §0 Executive summary

The handoff I inherited said the deploy was blocked by "three upstream LarsArtmann tips red at their locked revs". **That premise is false for the current tree.** One 90-second `nix build … --dry-run` proves it: the evo-x2 toplevel would build **24 trivial derivations** (nixos-version, unit files, the activation script) and **zero** go-modules FODs. Direct store queries show every relevant output already `VALID`.

The deploy is blocked by exactly one thing: **`/mnt/buildcache` — a 223.6 G USB SanDisk SSD behind a single `usb-storage` command slot — is at 100 % busy**, which pins `io PSI` at 79–92 %, which makes `memory-emergency-guard` trip every ~30 s (14 815 zone-6 trips lifetime, 160 today), which makes `deploy.sh`'s 60-minute trip-recency gate unreachable forever. The writer I caught in the act is **another crush session's `check-coverage`** running `go test` across many `go-*` packages, plus **four concurrent `nix` processes** from three sessions.

There is nothing left for me to fix in Nix. An owner-launched forced deploy is already in the pre-deploy battery; my job became (a) stand down my own armed watcher so the two cannot collide, (b) stop my own subagents so they stop feeding the saturated disk, (c) prove the tree is green so the owner knows the forced deploy will not fail on a build, and (d) root-cause the storm.

---

## §a FULLY DONE

1. **Proved the toplevel is fully cached and green.** `nix build .#nixosConfigurations.evo-x2.config.system.build.toplevel --dry-run --no-link` → `RC=0`, "these 24 derivations will be built", all of them trivial (`nixos-version`, `etc.drv`, `activate.drv`, `system-units.drv`, `dbus-1`, `polkit`, `pocket-id-provision`, `signoz-provision`, `pim-sync-config-check`). **No `*-go-modules` drv in the list.**
2. **Proved the FOD set is valid** (`nix-store -q --outputs` + `-e`):
   - `95mcr1mf…-browser-history-server-e40814c-go-modules` → **VALID**
   - `l663lbai…-browser-history-agent-e40814c-go-modules` → in closure
   - `v25hjxxi…-cv-ad887fe-go-modules` → **VALID**
   - `mcyvf0xj…-branching-flow-0.6.7-go-modules` → **VALID**
     This retires the previous session's two open worries: the `branching-flow` re-pin **and** the two `browser-history` FOD re-pins are all correct (a wrong `vendorHash` yields an invalid output, so a valid output is the proof).
3. **Proved the four packages themselves build** — `atlas-dda43cd`, `browser-history-server-e40814c`, `cv-ad887fe`, `branching-flow-0.6.7`: every output `VALID`. So `media-atlas @ dda43cdc4` (the rev the daemon re-floated at 15:35) is **already built**; the `internal/cli` 600 s test hang does not block the deploy at all.
4. **Confirmed the closure really contains them** — toplevel drv `l3flismxm0k2p24vfwmryi2la5gaqjnh-nixos-system-evo-x2-27.05.20261201.c555305.drv`, `nix-store -qR` → **32 960 paths**, with the expected `cv-ad887fe`, `browser-history-*-e40814c`, `atlas-dda43cd`, and `branching-flow-0.6.7` drvs present.
5. **Root-caused the deploy-blocking IO storm** (this is the session's main finding):

   | Measurement            | Value                                                                               |
   | ---------------------- | ----------------------------------------------------------------------------------- |
   | `io PSI some`          | `avg10=92.32 avg60=90.80` at 16:29; `avg10=86.62 avg60=79.19 avg300=80.07` at 16:39 |
   | `sdb` identity         | `SanDisk SDSSDA240G`, 223.6 G, **TRAN=usb**, `/mnt/buildcache` (ext4)               |
   | `sdb` busy now         | **+5028 ms per 5000 ms** and **+4023 ms per 4000 ms** → 100 %                       |
   | `sdb` busy since boot  | **218 378 s of 438 670 s uptime = 49.8 % average**                                  |
   | `sdb` bytes since boot | 2.10 TB read / **1.19 TB written**                                                  |
   | Guard lifetime trips   | zone-counts `73 48 1 5 14 14815` → **zone 6 = 14 815** trips                        |
   | Guard trips today      | **160** `IO-TOP (trip` lines                                                        |
   | Trip cadence           | one every **~30 s** (16:23:55 age 15 s, 16:26:55 age 43 s, 16:28:55 age 10 s)       |

6. **Identified the actual writer by parent-chain walk** (not inference):
   `146976 benchkit.test` ← `3976950 go test ./benchkit/v4/... ./catalog/v4/... ./claiming/v4/...` ← `3976931 bash` in `/home/lars/projects/go-…` ← `3976066 check-coverage` ← **`654124 crush -y`** ← fish. **Another agent session**, writing Go test coverage into `/mnt/buildcache/go-tmp/go-build…`.
7. **Ruled out ext4 journal corruption on `sdb`** — the hypothesis the todo file hints at. `dmesg`: `EXT4-fs (sdb1): recovery complete` at boot 96.9 s, then a clean remount; no `EXT4-fs error` anywhere; `jbd2/sdb1-8` is **S** (sleeping), not stuck. So the 100 % busy is **throughput contention**, not a damaged filesystem. (The only jbd2 kernel trace is a 2026-12-06 00:55 hung-task stack dump, the freeze-68 writeback-congestion class, not corruption.)
8. **Found the live deploy and stood down my own** — `3076843 deploy` (started 16:06:15 from pts/7 via fish/sshd), children `3093408 sudo tee`, `3095807 pre-deploy-check`, `3975200 pre-deploy-check`, `3975201 nix build …toplevel --dry-run`. Killed background job `05B` (my armed `deploy-when-quiescent.sh --fire` waiter) so it cannot collide on the deploy flock.
9. **Corrected a mis-attribution in the handoff.** The handoff called PIDs 3095807/3127693 "two other sessions running `pre-deploy-check`". They are **children of the owner's own live deploy** (parent = 3076843 `deploy`). They are not competition to be killed; they are the deploy's own battery. That reframes the previous session's "they are generating the very IO load that keeps tripping the guard" — true, but the load is the deploy's own §11, not a foreign session.
10. **Verified my own edits survived the daemon's churn**: `flake.lock` still holds `cv=ad887fe65`, `browser-history=e40814c06`; `lib/lars-packages.nix` still holds `sha256-8dSHit8i…`; `browser-history.nix` still holds both `sha256-vSJZvXr6…` and `sha256-P1XU5kS8…`. (The daemon re-floated `media-atlas` 36dadcb→dda43cdc at 15:35 in `e0df07884` — harmless, since dda43cdc is already built.)
11. **Confirmed `sudo` works in this session's shell** — `sudo -n true` → `rc=0` (×1). This contradicts the AGENTS.md "sudo is DEAD in agent shells" rule for this session and is what let me read `/proc/<pid>/io`, `btrfs scrub status`, and `dmesg`.
12. **Confirmed §11's tree stamp is currently safe** — `git log --since '16:06' --name-only` shows **zero** changes under `modules/ platforms/ flake.nix flake.lock flake/ lib/ pkgs/ overlays/ systems/` across five daemon commits (16:09, 16:16, 16:23, 16:30, 16:33). So the live deploy's §11 will **not** void on tree mutation.
13. **Checked the `last-trip` glued-epoch trap** the deploy.sh comment warns about: the file is a single clean line `1796657928`. No torn write now.
14. **Stopped two subagents whose work the dry-run had already obviated** (`bh-build-verify`, `atlas-test-hang`) so they would stop `go build`/`go test`-ing onto the saturated USB disk during the live deploy.
15. **Located the existing owner decision that owns the real fix** — `docs/todo/stability.md:27` (`[decision] fstrim.timer saturates the USB buildcache SSD`, with the retire-the-USB-SSD option) and `:28` (`[blocked:user] fsck the buildcache USB SSD`). No new row is needed for the diagnosis; the session adds measurements to an already-owned decision.

## §b PARTIALLY DONE

1. **The deploy.** In flight (33 m 57 s at authoring), at §11, **no log output since 16:21:56** (18 min silent). Four concurrent `nix` processes are serialising on the store lock: two `nix build .#checks.x86_64-linux.go-test-cover --keep-going`, one `nix eval --json .#nixosConfigurations.evo-x2.config.warnings`, and the pre-deploy §11 `nix build …toplevel --dry-run` (17 m 46 s). I cannot tell whether §11 is progressing or wedged; the log is silent either way.
2. **The "lift the rollback" story.** Blocked on push authority — but for the first time it is honestly optional: the tree is green _with_ the rollback, so nothing depends on the push today.
3. **Verification of the live deploy's outcome.** Watcher `092` waits for PID 3076843 to exit and will print the log tail. No anchor check, no boot-entry check, no post-deploy-check has run.
4. **`nix flake check --no-build --all-systems`** — deliberately not run. It costs ~20 GB RSS and 4–7 min of the exact IO that is starving the live deploy. The darwin eval after the lock surgery remains unproven.
5. **The `docs/todo/pipeline.md:1320` owner row** — still a ~3 KB single line from the previous session, still carrying a narrative that belongs in a report. Not trimmed (editing it mid-§11 is safe for the tree stamp but pointless while the outcome is unknown).
6. **CV's tidy branch** — `fix/go-sum-tidy-20261207` @ `73b78f49f` exists in `~/.cache/cv-tidy-wt`, go.sum minus 168 module-graph-only lines. Unpushed, and its pre-commit silently skipped the build leg (load 59).
7. **Understand `overview.service`'s IO counter.** `systemctl show …IOReadBytes` reports **5.59 TB**, but `/proc/3444111/io read_bytes` is only **4.5 GB**, and `io.stat` shows 5.57 TB on device `259:0` (the whole `nvme0n1`) with `dios=0`. That counter discrepancy is unresolved and looks like a cgroup-vs-device accounting artifact, not 5.5 TB of real reads. I should not have quoted "122 GB" from the guard line as if it were a rate.

## §c NOT STARTED

1. `scripts/post-deploy-check.sh` (including §17 memory throttling and §19 storage-history freshness).
2. Anchor verification of the live deploy — `readlink /run/current-system` vs newest `system-*-link`, and the `✓ Boot-entry anchored` line (an exit-4 activation silently skips the boot entry).
3. `nix flake check --no-build --all-systems`.
4. Any fix to `scripts/deploy-when-quiescent.sh` — it still models gates A (clean tree), B (cold tree), C (green eval) and **not** deploy.sh's guard-recency gate, and it does not check for a live `bin/deploy` flock holder. That is the gap that produced the previous session's 5 h 15 m poll into a predictable rc=12.
5. `overview.service` added to the guard's `ioPause` pattern list. It appears in every trip line as `[no pattern]`, so it is structurally unpausable.
6. Anything at all to relieve `/mnt/buildcache`. No GOCACHE/go-tmp relocation, no build admission gate, no per-session build serialisation.
7. `nix fmt --fail-on-change` on `lib/lars-packages.nix` and `modules/nixos/services/browser-history.nix` (unedited this session, but the previous session never formatted them).
8. The media-atlas `doCheck` / upstream-hang decision (now moot for deployability, still open as a project question).
9. The `browser-history` `pages.go` → `dashboard.go` merge completion — **also moot**: the local checkout at `a18b43c` already has a single `historyFilterKeys`, no duplicate `withWeighted`/`withoutWeighted`, and no bare `// TokenUsage`. Upstream moved past the breakage on its own.
10. Cleanup: `~/.cache/cv-tidy-wt` worktree, and the stale `~/.cache/deploy-wt/bh*` trees other sessions left.

## §d TOTALLY FUCKED UP

1. **I trusted the handoff's framing for a full exchange before measuring.** The single highest-value command of the whole arc is `nix build …toplevel --dry-run --no-link`, ~90 s, and it collapses "three upstream repos are red and I cannot push" into "everything is cached". The previous session burned hours on the wrong problem; I spent my first two tool calls on trip-age and lock diffing instead of that dry run. **Lesson: when handed a diagnosis, re-prove its load-bearing premise before doing anything else.**
2. **I did not check for a live `deploy.sh` first.** AGENTS.md says explicitly: "before firing `nix run .#deploy`, check for a live flock holder (`pgrep -f 'bin/deploy'`)". I instead spent ~25 minutes on IO forensics and only discovered the owner's running deploy while tracing PIDs. The flock check is 1 second and would have reframed everything immediately.
3. **I dispatched two subagents whose questions were already answered.** `bh-build-verify` and `atlas-test-hang` were both resolved by the dry-run's validity list. I launched `go build ./...` and a `timeout 660 go test` onto the very USB disk that was starving the live deploy — and the `go build ./...` was still crawling at 8 m 54 s, itself a symptom of the contention I was studying. I then stopped them, but I should never have started them.
4. **I mis-read the cgroup IO counter and quoted "122 GB" as though it were meaningful.** `IOReadBytes=5.59 TB` with `read_bytes=4.5 GB` for the process is a discrepancy that invalidates the number, and I presented it in an interim report without flagging it.
5. **I inherited and repeated someone else's mis-attribution.** The handoff's "two other sessions are running `pre-deploy-check`" is wrong — those PIDs are the owner's own deploy's battery. I repeated it to the user before checking parents.
6. **I armed a 2.5 h watcher in the previous session against a gate it does not model.** `deploy-when-quiescent.sh` never checks trip recency, so `05B` could only ever fire into an rc=12. That arm was structurally doomed and I should have known from reading the script.
7. **I let a background job run 5 h 15 m and 1 h 3 m doing nothing but fail to reach an unreachable condition.** Polling `stat last-trip` for 3660 s while the guard trips every 30 s can never succeed; a watcher should have a _falsifiable_ condition ("if trips keep arriving for 10 min, stop and tell me the gate is unreachable") rather than a deadline.
8. **The previous session edited `docs/todo/pipeline.md` with a whole-file Python rewrite.** Wrong tool for a one-line-row file; it is exactly the corruption class the file's own rules warn about.
9. **Nothing was deployed.** After ~5 h of the previous session plus this one, the host still runs `system-1041`, and the deploy that is finally happening is the owner's, not mine.

## §e WHAT WE SHOULD IMPROVE

1. **Make "prove what is stale" step 0 for every deploy-blocking session.** A one-line, documented recipe: `nix build .#nixosConfigurations.<host>.config.system.build.toplevel --dry-run --no-link` and read the list. If it is all trivial drvs, _nothing is broken_ and the problem is environmental. Put this in AGENTS.md's Build & Deploy section (or in the nix-flakes reference) as the first bullet of deploy triage.
2. **Make "is a deploy already running?" step 0b.** `pgrep -f 'bin/deploy'` plus the newest `/var/log/systemnix-deploys/*.log` tail. Two sessions arming deploys at each other is a recurring waste.
3. **`deploy-when-quiescent.sh` must model every gate deploy.sh applies**, or it is a trap. Minimum: the guard-recency read (`stat`/`cat` of `last-trip` + a 3600 s compare) and the flock holder. Better: import the same function from a shared lib so the two cannot drift.
4. **Give watchers a falsification condition, not just a deadline.** "If `last-trip` mtime advances N times in M minutes, the goal is structurally unreachable — stop and report" beats a 2.5 h sleep.
5. **Never arm a subagent for a question a cheap local command answers.** The dry-run's validity list is cheaper than any build and answers hash-correctness definitively.
6. **`/mnt/buildcache` on USB is a single-slot command bridge serving every Go build on the host.** This is the actual systemic defect. Options, all owner calls, all already listed at `stability.md:27`: exclude it from fstrim, move GOCACHE+go-tmp to NVMe, or retire the device under the Samsung hot-tier doctrine. Until one lands, every concurrent agent build is a deploy blocker.
7. **Add `overview.service` to the guard's pausable patterns.** It shows as `[no pattern]` in essentially every trip line, i.e. the guard identifies it as a mover but cannot act on it.
8. **Stop quoting cgroup `IOReadBytes` as a rate.** Use `/proc/<pid>/io` deltas over a fixed window, or `io.stat` with an explicit note about whole-disk doubling.
9. **A "green tree, storm blocked" handoff note should be a first-class outcome.** Two consecutive sessions could have started from "the tree is cached; the gate is environmental" and saved 5 h.
10. **Prefer reading `docs/status/` before diagnosing.** The previous session's own status report already contained the viable plan. I found it late again.

## §f Up to 50 things to get done next

1. Let PID 3076843's deploy finish; read `~/.cache/…/2026-12-07_16-06-27.log` tail for `deploy exited code=`.
2. If rc=0: `readlink /run/current-system` must equal the newest `system-*-link` by **number**, never mtime.
3. Grep the deploy log for `✓ Boot-entry anchored` / `✓ Boot-entry anchor repaired`; an exit-4 activation skips the boot entry silently.
4. Run `scripts/post-deploy-check.sh`; read §17 (memory throttling) and §19 (storage-history freshness) explicitly.
5. Re-run `bash scripts/pre-deploy-check.sh --section-11-only` on the settled tree and record the PASS line verbatim — this is the confirmation the two `browser-history` FOD re-pins already have on paper (store-valid) but not in a gate receipt.
6. Run `nix flake check --no-build --all-systems` at a quiet moment; the darwin eval after the lock surgery is unproven.
7. Add the guard-recency read + flock check to `deploy-when-quiescent.sh` (design: share one function with deploy.sh).
8. Add a falsification stop to that watcher (N trips in M minutes ⇒ abort with a message).
9. Add `overview.service` to `memory-emergency-guard`'s ioPause patterns.
10. Decide `/mnt/buildcache`'s fate (fstrim exclusion / relocate GOCACHE / retire) — `stability.md:27` is the row.
11. If any owner repo is wanted upstream again: push `fix/go-sum-tidy-20261207` (CV), then `nix flake update cv`.
12. `browser-history`: float to the local tip `a18b43c` (already fixed upstream), which retires `e40814c` entirely.
13. `media-atlas`: float to `43b1111` once the `internal/cli` hang is settled, or record a `doCheck = false` with the measured reason.
14. Trim `docs/todo/pipeline.md:1320` to revs + hashes + LIFT command; move the narrative to a report.
15. `nix fmt --fail-on-change` for `lib/lars-packages.nix` and `modules/nixos/services/browser-history.nix`.
16. `git -C ~/projects/CV worktree remove ~/.cache/cv-tidy-wt` after the push lands.
17. `git worktree prune` in `~/projects/browser-history` (several stale `~/.cache/deploy-wt/bh*` trees).
18. Record the `sudo -n true` → rc=0 datapoint against the AGENTS.md "sudo is DEAD" rule (it is stale for this session shape).
19. Correct the handoff's "two other sessions run pre-deploy-check" claim wherever it was written down.
20. Add a `docs/status/` cross-reference so the next session starts from this report, not from the rc=102 one.
21. Consider a host-level "build admission" gate: at most one heavy Go/nix build at a time when `io PSI some avg60 > 50 %`.
22. Measure whether `GOCACHE`/`go-tmp` on NVMe would actually remove the storm (a controlled A/B at a calm window).
23. Investigate the 5.59 TB vs 4.5 GB cgroup/process IO discrepancy in `overview.service`; document the correct counter to use.
24. Check whether the `nix build .#checks.x86_64-linux.go-test-cover` runs (two of them, PIDs 18574 and 4097572) are wanted at all, or leftover CI-shaped work.
25. Sweep for other orphaned `pre-deploy-check` / `nix build --dry-run` processes from earlier sessions and reap them at a calm window.
26. Verify the guard's `last-trip` file is not being written by two writers concurrently (a single clean line today, but the deploy.sh comment says it held two epochs earlier today).
27. Re-check `btrfs scrub status` on `/`, `/data`, `/mnt/pool`: all three read `aborted`/`interrupted` (`/` Nov 30, `/data` Nov 29, `/mnt/pool` Dec 7). Decide whether that is acceptable.
28. Confirm no `fstrim` run is imminent (weekly Monday 00:00 +rand on sdb — the `stability.md:27` row) before scheduling any heavy work.
29. Retire the now-stale `KNOWN_NEW_METRICS` entry for `node_boot_time_seconds` (the live deploy warned about it at log line 139).
30. Investigate the 11 failed units reported by the live deploy's check 4 (log line 77).
31. Clear the `1 stale build sandbox in /nix/var/nix/builds` via `nix-build-cleanup.service` (log line 94).
32. Decide whether `system_helium_passkey_policy_ok` is actually going to appear post-switch (log line 169 warns it is known-new).
33. Reconcile `docs/todo/stability.md:28`'s fsck hand with today's evidence (journal recovered cleanly at boot) — the row may be answerable as "no longer needed" or "still do it at the next calm window".
34. Add the "green tree, storm blocked" pattern to the deploy triage docs as a named outcome.
35. Record the exact dry-run command + expected shape (24 trivial drvs) in the nix-flakes reference.
36. Add `docs/todo/pipeline.md` row: "deploy-when-quiescent.sh does not model the trip-recency gate" if none exists.
37. Audit `scripts/lib/eval-relevant-paths.sh` to confirm `docs/status/` is genuinely out of the stamp (today's five daemon commits touched only docs, and §11 did not void — good evidence, worth pinning in a comment).
38. Check whether the auto-commit daemon's lock floats can be made to _prove_ the new rev builds before committing (today it re-floated `media-atlas` to a tip whose tests hang, and only luck made the FOD valid).
39. Consider a guard trip-budget alert: 160 IO-TOP trips in one day should page, not just log.
40. Add `benchkit.test`/`check-coverage` to the guard's nobility list so a single agent session's test sweep cannot starve the box (or at least name it in the trip line).
41. Measure `check-coverage`'s cost across the `go-*` package set; if it is minutes long, it belongs on a schedule, not in an agent loop.
42. Verify `ioPause` actually paused anything today (it did: 6 pgids of `system-health-metrics` at 16:28:48, and 2 nix-daemon pgids at 16:23:44) — so the mechanism works, the offenders are just not in the pattern list.
43. Re-read `docs/todo/stability.md:123` (`Drop /mnt/pool from autoScrub`) — the JMS567 USB link is shared with buildcache, so pool scrubs are another USB leg.
44. After the deploy: confirm `preferred` in `/boot/loader/loader.conf` names an entry whose `init=` is the running store (boot-counting suffix `+3` shape included).
45. Consider whether the `overview` `/risk` matrix (`go-hotspot` per repo) should run on a timer rather than per request.
46. Keep the `05B`-style watcher pattern but always pair it with a live flock pre-check.
47. Document that `cmd | head` reports head's status — the previous session's worst bug — in the shell-gotchas list if not already there.
48. Add the worktree-under-`~/.cache` `go.work` trap (false-green builds) to the Go ecosystem doc.
49. Re-run the FOD census after the next daemon lock wave — `media-atlas` and `branching-flow` both moved inside 30 minutes today.
50. When the storm is genuinely fixed, revisit whether the whole `DEPLOY_FORCE_PRESSURE=2` need disappears (it should: no trips ⇒ the gate passes honestly).

## §g Three questions I cannot answer myself

1. **Push authority.** May I push to `LarsArtmann/*` (concretely `fix/go-sum-tidy-20261207` in CV, and a `browser-history` fast-forward to `a18b43c`) — or does every push stay owner-gated? Nothing today depends on it (the tree is green with the rollback), but lifting the rollback requires it. I cannot infer the policy from the repo: doctrine says "repair upstream and push", and SSH `git ls-remote` succeeds, which is not the same as permission.
2. **`/mnt/buildcache` policy.** Of the options at `stability.md:27` — (a) exclude sdb from fstrim, (b) move the timer window, (c) nodiscard + manual trim, (d) retire the USB SSD onto the Samsung hot tier — which do you want? It is a hardware/ownership call with cost, and it is the single item that would stop this entire class of deploy block. I will not touch mounts or a mounted filesystem's policy without your word.
3. **Do you want the forced deploy to be allowed to finish, or should I be ready to intervene?** It is running `DEPLOY_FORCE_PRESSURE=2` into `io PSI avg60 ≈ 80–90 %`, which is the freeze-#40 shape (that one died 9 min after the switch). I am deliberately not touching it. If it fails at activation, do you want (i) a plain report and wait, or (ii) me to contain the storm first (stop the non-essential USB-writing units) and then re-run the gate honestly rather than forcing again?

## §h Harvest disposition (AGENTS.md: a report self-harvests its §f at authoring time)

**Deliberately not harvested yet, and why:** a forced deploy is live on the host and every §f item either depends on its outcome (items 1-5, 44), touches a file that an in-flight §11 tree stamp reads (items 7-9, 29-32, 36-38 — `modules/`, `lib/`, `scripts/*.sh` are all eval-relevant via `script-port-audit.nix`), or is an owner decision this report already routes (§g 1-3). Harvesting now would either race the live battery or mint rows whose text changes once `deploy exited code=` is known. The items that are pure documentation (18, 19, 35, 47, 48) are safe to land as soon as the deploy settles.

**Already owned elsewhere, so no new row:** the `/mnt/buildcache` decision (`docs/todo/stability.md:27`), the sdb fsck hand (`:28`), the pool-scrub question (`:123`), the trip-recency gate behaviour (`scripts/deploy.sh:379-470` docstring), the CV tidy branch (`~/.cache/cv-tidy-wt`, branch `fix/go-sum-tidy-20261207`).

**Genuinely new rows this session should mint once the deploy settles:** (a) `deploy-when-quiescent.sh` does not model deploy.sh's trip-recency gate nor a live flock holder; (b) give deploy watchers a falsification condition, not just a deadline; (c) `overview.service` is `[no pattern]` in the guard's ioPause list; (d) deploy triage must start with `--dry-run --no-link` to separate "tree broken" from "environment storming".

---

## Evidence index

| What                | Command / path                                                                                                                                        |
| ------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| Green-tree proof    | `nix build .#nixosConfigurations.evo-x2.config.system.build.toplevel --dry-run --no-link` → RC=0, 24 drvs, 0 FODs                                     |
| FOD validity        | `nix-store -q --outputs /nix/store/<drv>.drv` + `-e` on each output                                                                                   |
| Closure             | `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` → `l3flismx…`; `nix-store -qR` → 32 960 paths (`/tmp/closure.txt`) |
| IO pressure         | `head -3 /proc/pressure/io` (92.32 / 86.62 avg10 readings)                                                                                            |
| sdb identity + busy | `sudo lsblk -no NAME,SIZE,TRAN,MODEL,MOUNTPOINT /dev/sdb`; `sudo awk '$3=="sdb"{print $13}' /proc/diskstats` deltas                                   |
| Writer chain        | `/proc/<pid>/comm`, `stat`, `cmdline` walk from 146976 → 654124                                                                                       |
| ext4 health         | `sudo dmesg \| grep -iE 'sdb\|EXT4-fs.*sdb\|JBD2'`                                                                                                    |
| Guard trips         | `journalctl -u memory-emergency-guard --since today`; `/var/lib/memory-emergency-guard/zone-counts`; `/var/lib/memory-emergency-guard/last-trip`      |
| Live deploy         | `/var/log/systemnix-deploys/2026-12-07_16-06-27.log`; `ps -o etime -p 3076843`                                                                        |
| §11 stamp safety    | `git log --since '2026-12-07 16:06' --name-only` (no eval-relevant paths)                                                                             |
| My edits intact     | `grep -c` on `lib/lars-packages.nix` and `modules/nixos/services/browser-history.nix`; `flake.lock` rev read                                          |
| Existing owner rows | `docs/todo/stability.md:27`, `:28`, `:123`; `scripts/deploy.sh:379-470` (`deploy_trip_recency_gate`)                                                  |
