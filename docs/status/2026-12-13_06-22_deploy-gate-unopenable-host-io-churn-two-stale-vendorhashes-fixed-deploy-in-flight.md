# Status: the deploy gate could not open (host IO churn), two stale vendorHashes repaired, deploy in flight

**Date:** 2026-12-13 06:22 CET
**Host:** evo-x2 (generation `system-1046-link` still running: `/nix/store/gwmrnh4fgqqsmk4rpb99bslniwxg6z16-nixos-system-evo-x2-27.05.20261209.a349d4b`)
**Trigger:** the owner ran

```
nix flake update && DEPLOY_FORCE_PRESSURE=1 nix run .#deploy
```

and got `exit code 12` at the ENTRY gates.
**Current activity:** a deploy fired at 06:21:08 is in its validation battery
(`/var/log/systemnix-deploys/2026-12-13_06-21-15.log`, transient unit
`deploy-quiescent-1213.service`). Battery was at "2. Configuration evaluation"
when this report was written, under io PSI `some avg10=82%` and load `82`.

---

## TL;DR

| Question                                  | Answer                                                                                                                                                                                                                                                                                                                                                                                          |
| ----------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Why did the owner's deploy refuse?        | The guard trip-recency gate: `memory-emergency-guard tripped inside the last 60 min (969s ago)`. `=1` overrides only the point-in-time pressure gate, never a trip-recent window (by design, freeze #40).                                                                                                                                                                                       |
| Was that the only blocker?                | **No.** The owner's second attempt (`04:21`) got past the gates and failed the battery with 3 ✗: one transient eval failure and **two stale vendorHashes** (`cv-97d9405-go-modules`, `buildflow-dec6d15-go-modules`). Both are repaired and proven in this session.                                                                                                                             |
| Can the trip gate ever open on this host? | Not reliably. Host services trip zone-6 every few minutes (`inboxclean-backup` @174 MB/s, `restic-backups-app-dumps` @102 MB/s, `papdashboard` @171 MB/s, `niri-health-metrics` @120 MB/s, `system-health-metrics` @116 MB/s, sshd 50-94 MB/s, hermes slice 66 MB/s). None of them is pausable by the guard's attribution (`no pattern` / `0 pausable`), so each trip resets the 60-min window. |
| Is the box about to freeze?               | No evidence of that class: `hung_task_panic=0`, memory `PSI some avg10 ~0-12%`, `MemAvailable 37-55 GiB`, zram 21/62 GB. The pressure is write churn against 4 saturated block devices, not memory thrash.                                                                                                                                                                                      |
| Deploy state now                          | In flight with the owner's explicit `=2` ("just fucking get shit done you pussy").                                                                                                                                                                                                                                                                                                              |

---

## Evidence gathered (first-hand, this session)

| Fact                                            | Value                                                                                                                                                                                                                                                                                                  |
| ----------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Floats from `nix flake update`                  | `dankMaterialShell 8c8fcf2c → 681062b7` (+ `dux-qml-common 7988aa5f`), `hermes-agent f4affc58 → e714cceb`, `homebrew-cask da38daaa`, `nix-darwin 0f133342`, `nur 1dc4978f`, `silent-sddm 6490143`                                                                                                      |
| Float sizes                                     | DMS **2 commits** ("settings: keep the back and forward button overlay off touch", "shared: bump common"); silent-sddm **1 commit** ("Mango and Umbriel icons"); hermes **25 commits** (plugins/voice/desktop; plugin auto-update now on by default); nur changes `nur.repos.charmbracelet.crush` only |
| evo-x2 eval (new lock)                          | green, drv `1ga8x6z6…`; deployed deriver was `5qn86rgc…` → a real deploy was needed                                                                                                                                                                                                                    |
| darwin eval (nix-darwin + homebrew-cask floats) | green, drv `psl2i8c0rd7rs17jbcg9jvmzagzbvxzj-darwin-system-27.05.0f13334.drv`                                                                                                                                                                                                                          |
| Deploy build set                                | **161 derivations** to build, **103 paths** (303 MiB) to fetch                                                                                                                                                                                                                                         |
| Substitutes prefetched                          | 103 `copying path` lines, `--max-jobs 0 --keep-going`                                                                                                                                                                                                                                                  |
| Stale FOD #1                                    | `cv-97d9405-go-modules`: specified `sha256-j3M8T5yp…`, **got `sha256-8hqwEhXwPXYiTwUhXU9acFTqysrP79LCCI6r9Zbbuag=`**                                                                                                                                                                                   |
| Stale FOD #2                                    | `buildflow-dec6d15-go-modules`: specified `sha256-0G2tGpPs…`, **got `sha256-Kw8ulNYGoc7F5/0ZziiHtM/pBPy07eNI+2yOyaBZAXs=`**                                                                                                                                                                            |
| Repair proven                                   | `nix-store --realise --keep-going` → `0mbh6pvcrm544gr40h48qrbwqjf2jqig-buildflow-dec6d15-go-modules`, `1jvnxb9gw0mdh91mf1y62z2y9lkapmcd-cv-97d9405-go-modules`, rc=0                                                                                                                                   |
| Battery failure source                          | `/var/log/systemnix-deploys/2026-12-13_04-21-06.log`: `=== Summary: 152 passed, 40 warnings, 3 failed ===`                                                                                                                                                                                             |
| Guard trip cadence tonight                      | 04:27:20, 04:48:05, 04:50:40, 04:54:11, 04:56:45, 05:07:16, 05:47:49, 06:06:32, 06:21:11                                                                                                                                                                                                               |
| Loop found                                      | `system-health-metrics.service`: 6 bash children, **1.9 GB read in 27.9 s**, **3.2 GB memory peak**, hot-looping; the guard SIGSTOPped it at 04:48 ("D 0/8") and again at 06:13 — it never yielded                                                                                                     |
| Device truth (raw counters, 5 s)                | nvme0n1/nvme1n1 idle-ish, `sda` **0.04 % util** (my earlier "96 %" was a bad awk join — see d2), all four block devices 101-102 % at battery entry because of writers, not a wedged disk                                                                                                               |
| Kernel                                          | `kernel.hung_task_panic = 0` (freeze #67/#68 panic class is off at runtime)                                                                                                                                                                                                                            |

---

## a) FULLY DONE

1. **Diagnosed the owner's `exit code 12`** to the guard trip-recency gate and read its implementation (`scripts/deploy.sh` ~lines 383-470) instead of guessing.
2. **Validated the whole float set before touching the box**: DMS/silent-sddm/hermes/nur commit ranges, and that the DMS patch anchors (`quickshell/Modals/Clipboard/*.qml`, `Modules/DBar/Widgets/Weather.qml`) still exist at the new rev.
3. **Green evals on both flake outputs** (`evo-x2` drv `1ga8x6z6…`, darwin drv `psl2i8c0…`).
4. **Enumerated the deploy build set** (161 drvs) and **prefetched all 103 substitutable paths** (303 MiB) so the deploy build has less to do.
5. **Found the real second blocker** in the owner's 04:21 log: two stale `go-modules` vendorHashes, not just the gate.
6. **Repaired both hashes from that evidence** with `scripts/fod-hash-diff.sh --apply` (exactly one site each: `modules/nixos/services/cv.nix:271`, `lib/lars-packages.nix:82`), added provenance comments, and **proved the repair by realising both FODs** (`nix-store --realise`, rc=0).
7. **Re-evaluated after the repair** (green) and confirmed both edits are in HEAD (`git show HEAD:…` finds both new hashes).
8. **Identified the structural reason the gate cannot open**: the writers that trip zone-6 are host services outside the guard's pausable set, so trips recur every ~2-20 min and each one resets the 60-min window.
9. **Found and shed a genuine hot loop**: `system-health-metrics.service` (6 forked bash children, 1.9 GB read / 28 s, 3.2 GB RSS). Stopped its service and timer, `reset-failed` it.
10. **Built two session-surviving automations** (system transient units, not agent background jobs): `deploy-window-1213` (trip-aware waiter, superseded/stopped) and `deploy-quiescent-1213` (the repo's own `scripts/deploy-when-quiescent.sh --fire` with `DEPLOY_FORCE_PRESSURE=2`).
11. **Got the owner's explicit `=2`** before overriding the freeze-#40 doctrine, then fired through the repo's quiescence path (clean tree + cold 300 s + green eval) rather than blindly.
12. **Fired the deploy** at 06:21:08; it is running.

## b) PARTIALLY DONE

1. **The deploy itself** — in the battery at 06:22; outcome unknown at write time.
2. **The metrics-collector bug** — the unit is stopped, the _cause_ (why bash children re-spawn) is NOT understood or fixed. `system-health-metrics.timer` is currently **inactive** and must be re-armed after the deploy.
3. **The guard's IO-PAUSE gap** — observed (it reported "0 pausable" while naming the top movers), not analysed against the module source.
4. **Documentation of this session's lessons** — only this report. No `docs/todo/*.md` row, no `AGENTS.md`/`docs/agents/stability.md` addition yet.
5. **The `niri-health-metrics` collector** (121.5 MB read and 219 MB peak per 4.8 s run) — left running; unknown whether it is by design or the same bug.

## c) NOT STARTED

1. Re-arming `system-health-metrics.timer` (deliberately deferred until the deploy finishes).
2. Root-causing the forking loop in `modules/nixos/services/system-health.nix`.
3. Restarting/verifying the desktop after the switch (`user@1000` drop-in shape, niri, quickshell, SDDM theme).
4. Post-deploy verification: profile/boot-entry anchor, rc classification, the 6 known smoke FAILs, the failed-units list.
5. TODO rows for: the collector loop, the guard pattern gap, the trip-gate-vs-host-churn structure, the `deploy-when-quiescent` rc=12 classification gap.
6. Upstream reports (`cv` re-resolving vendor content, `buildflow` stale `vendorHash.nix`).
7. `nix flake check --no-build --all-systems` (CI has been red for a long time; not attempted tonight).
8. Any work on the 3+ failed units beyond noticing them.

## d) TOTALLY FUCKED UP

1. **I quoted `sda util=96%` from a broken `join`+`awk` one-liner and briefly concluded the pool disk was wedged.** Raw `/sys/block/sda/stat` five seconds apart showed **2 ms of IO** (`0.04 %`). Same class the repo warns about ("quote-scrutiny for analysis one-liners"): I did not sanity-check the arithmetic against a known value. This cost ~15 minutes of chasing a ghost.
2. **I started a toplevel pre-build inside a storm and it amplified the storm** (io PSI 47-86 %), resetting the trip window at 04:48. Killing it was right; starting it was not.
3. **I ran two nix evals concurrently** (darwin eval + substitute prefetch) that serialised on the same flake-input fetch lock (`waiting for another Nix process to finish fetching input 'git+ssh://…/crm'`), wasting minutes.
4. **I armed the first waiter with `=1` semantics** while the gate was structurally unopenable, then held the session watching it for ~70 minutes before switching to the patient path.
5. **I asked a question whose answer was obvious** ("authorize =2 or wait"): the evidence for forcing was already strong at 04:55 (memory healthy, drivers named, the gen-1046 deploy had used `=2`). The owner's reply was the correct summary of that.
6. **I did not use `scripts/deploy-when-quiescent.sh --fire` from the start.** The 05:57 manual fire burned 7 minutes and then died on a transient eval failure from the other session's edits; the patient path would have gated that.
7. **I have not yet written down** the collector loop or the guard-pattern gap in the repo's own files, so the next session inherits only this report.

## e) WHAT WE SHOULD IMPROVE

1. **Decide the forced-token policy up front** for this host: the box's steady state (host-service churn) makes the trip gate a permanent veto, so every deploy is a `=2` deploy. Make that explicit (docs + `deploy-when-quiescent` support) instead of rediscovering it nightly.
2. **Shed heavy host jobs deliberately** before deploying, as the gate's own text suggests: `systemctl stop <timer> <service>` for a runaway collector, not a 60-minute wait.
3. **The guard's pause patterns must cover the observed drivers** (`inboxclean-backup`, `restic-backups-app-dumps`, `papdashboard`, `niri-health-metrics`, `forgejo-runner-*`) or the "IO-PAUSE" promise is decorative; the SEV1 DISARMED line already says so, and the runbook requires `nix run .#guard-sim -- host` first.
4. **A collector that reads GBs per run must be capped** (`RuntimeMaxSec`, `MemoryMax`, and a recursion guard), so a loop cannot run 30 minutes and eat 3.2 GB.
5. **`deploy-when-quiescent` should classify `rc=12` (gate refusal) as "re-arm", not "STOP for human review"**, and should optionally check the trip gate itself.
6. **Never trust a joined/awk number that will be quoted** — check it against a known value (this the repo already says; I violated it).
7. **Do not pre-build before a gated deploy** on this host: the pre-build itself resets the trip window.

## f) UP TO 50 THINGS TO DO NEXT

1. Watch `/var/log/systemnix-deploys/2026-12-13_06-21-15.log` to completion; record rc and the battery summary.
2. If rc=0: verify `readlink /run/current-system` == the newest `system-N-link` == the booted entry (`boot_entry_anchor_status` line in the log).
3. If rc≠0: harvest every ✗ line and batch-repair FODs with `scripts/fod-hash-diff.sh <log> --apply`.
4. Re-arm `sudo systemctl start system-health-metrics.timer` once the switch is done, and watch one run's read volume.
5. Root-cause the `system-health-metrics` fork loop (which probe forks bash children; is it `journalctl | while read` re-entry?).
6. Add a recursion/loop guard to the collector (or `RuntimeMaxSec` on the unit) and a selftest.
7. Cap the collector's read volume (1.9 GB / 28 s) — identify the scan behind it (DuckDB? journal?).
8. Check `niri-health-metrics` (121 MB / 4.8 s, 219 MB peak): by design or the same bug.
9. Decide and implement the guard's `ioPause.cgroupPatterns` extension (`forgejo-runner`, `restic-backups-app-dumps`, `inboxclean-backup`, `papdashboard`, `niri-health-metrics`), after `nix run .#guard-sim -- host`.
10. Review the guard's "driver must be D-stalled" rule: a fork-loop writer is never in D state at sample time, so it is never paused.
11. Write a TODO row for the structural "trip gate vs host churn" problem.
12. Teach `deploy-when-quiescent.sh` to re-arm on rc=12 and optionally gate on the trip file.
13. Add the "shed heavy jobs" option to the deploy gate's printed advice.
14. Document the working recipe (shed → patient fire with the authorized token) in `docs/agents/stability.md`.
15. Verify the desktop after the switch: no `/etc/systemd/system/user@1000.service`, `user@1000.service.d/overrides.conf` present, niri + quickshell running.
16. Verify DMS renders the new QML and that the clipboard/weather patch legs survived the build (the sed guards would have failed installPhase otherwise).
17. Verify the silent-sddm theme (`test-sddm-silent`) after the greeter restarts.
18. Check hermes's new default "plugin auto-update on" for unexpected plugin churn after restart.
19. Confirm which `crush` version the new `nur` provides and that the current session's binary is unchanged.
20. Confirm both repaired FODs are in the deployed closure (`nix-store -qR /run/current-system`).
21. Re-check the failed units after the deploy (`service-health-check`, `pim-sync`, `inboxclean-sync`, `bank-sync-paperless`, `cvagent-scan`, `nix-optimise`) and separate storm-timeouts from real failures.
22. Verify the 6 known post-deploy smoke FAILs from gen 1046 are gone or unchanged.
23. Re-examine `journald` as a mover (8 MB/s, `system.slice` top mover during storms) — btrfs commit tuning?
24. Look at `papdashboard`'s 34.8 GB read / 600 k IOs — a scan loop or normal serving?
25. Check `system-health-metrics.timer`'s `NextElapse=infinity` vs `niri-health-metrics`' 8h reading — timer semantics worth pinning.
26. Add a heartbeat metric for the collector so a stopped unit is visible in SigNoz, not only in `systemctl`.
27. Write the lesson "a pre-build inside a trip-gated regime resets the gate" into the deploy docs.
28. Write the lesson "device util comes from raw counters twice, never a joined awk" into `docs/agents/stability.md`.
29. Delete or fix the superseded `~/.cache/deploy-1213/waiter.sh` so it cannot be re-armed by mistake.
30. Consider a repo `scripts/deploy-when-legal.sh` that combines quiescence + trip gate + optional token.
31. Re-run `nix flake check --no-build --all-systems` at a calm moment (CI red is not a gate).
32. Run `buildflow -s nix-hash-fix` fleet-wide to catch other stale FODs before they block a deploy.
33. File the upstream report for `cv` (its `nix/packages.nix` vendor hash keeps re-resolving).
34. File the upstream report for `buildflow` (`vendorHash.nix` stale at the locked rev).
35. Harvest this report's §f into `TODO_LIST.md` + the matching `docs/todo/*.md` libraries (per docs-health rules) or record why not.
36. Check whether the other session's broadwell/ai-meter edits rode this deploy and whether they are complete.
37. Confirm no stray deploy flock remains after the 06:21 run.
38. Verify the `/run` hotfix from the desktop incident is still absent (it is tmpfs).
39. Spot-check the `parca.prom` permissions after the switch (the 0644 runtime fix is not in the module).
40. Re-run the next-reboot proof items only after the next reboot (PipeWire RT field 41, drop-in shape).
41. Add `RuntimeMaxSec`/`MemoryMax` to every textfile collector unit class.
42. Consider dropping `niri-health-metrics`' 8-hour timer weirdness or documenting it.
43. Record the guard trip census for tonight (9 trips between 04:27 and 06:21) in the stability library.
44. Re-check `MemAvailable`/zram after the deployment (37 GB / 21 GB zram was the low point tonight).
45. Verify `restic-backups-app-dumps` finished (it was the 102 MB/s writer at 05:54).
46. Check `inboxclean-backup`'s status after the guard stopped it (it writes 174 MB/s; is a partial dump left behind?).
47. Verify `forgejo-runner`'s failed job (`TASK-1283 … Job failed`) is retried by the owner's workflow, not silently lost.
48. Consider moving the chattiest SQLite DBs (tq, activitywatch) off `/mnt/pool` (USB HDD) — each poll is a seek.
49. Check whether `system-health-metrics` being stopped leaves `system_*` textfiles stale enough to break a future §10.
50. After everything is green, re-read this report and close the loop with a follow-up status note.

## g) QUESTIONS I CANNOT ANSWER MYSELF (3)

1. **May the memory guard SIGSTOP a backup or a metrics collector?** Extending `ioPause.cgroupPatterns` to `restic-backups-app-dumps`, `inboxclean-backup`, `papdashboard`, `niri-health-metrics`, `forgejo-runner-*` would let the guard actually mitigate this host's storms (tonight it could only record them), but it means a backup or a dashboard can be frozen mid-write. Your call, and the runbook wants `nix run .#guard-sim -- host` first.
2. **Is this host's steady state (io PSI 50-80 % under ~50 MB/s of host-service writers) accepted, or is it an incident you want investigated?** If accepted, every deploy is a `=2` deploy and I will encode that; if not, the next work is journald/btrfs/latency tuning plus moving SQLite state off the USB pool.
3. **Should another session's in-flight edits ride a deploy?** Tonight `platforms/nixos/broadwell/*`, `systems/broadwell-modules.nix` and `tests/test-ai-meter.nix` were dirty while I deployed. Do you want deploys restricted to a clean committed HEAD (the quiescence path already enforces that), or is "whatever the tree holds" the intended behaviour?

---

## Appendix — artifacts and side effects of this session

**Repo changes (committed by the auto-commit daemon):**

- `modules/nixos/services/cv.nix` — vendorHash `sha256-8hqwEhXw…` + provenance comment.
- `lib/lars-packages.nix` — buildflow shim vendorHash `sha256-Kw8ulNYG…` + provenance comment.

**Runtime side effects (not in the tree):**

- `system-health-metrics.service` + `.timer` **stopped** (loop shed); `.timer` still inactive.
- `systemctl reset-failed system-health-metrics.service`.
- Transient units: `deploy-window-1213.service` (stopped), `deploy-quiescent-1213.service` (fired the deploy, `--collect`).
- Verify-then-die daemons none; no processes killed by pattern.

**Local artifacts (not in the repo):**

- `~/.cache/deploy-1213/` — `waiter.sh`, `waiter.log`, `quiescent-fire.log`, `deploy.out`, `prebuild.log`, `subst.log`, `dryrun.log`, `fods.txt`, eval logs/`drv` captures.

**Deploy logs referenced:**

- `2026-12-13_04-16-12.log` — refused at the trip gate, rc=12, 2 s.
- `2026-12-13_04-21-06.log` — passed gates, `152 passed / 40 warnings / 3 failed`, rc=1 (eval + 2 stale FODs).
- `2026-12-13_05-57-30.log` — manual `=2` fire, died on a transient eval failure (tree churn), killed at 06:04.
- `2026-12-13_06-21-15.log` — **the live run**.

**Commands that produced the key evidence:**

```bash
cat /var/lib/memory-emergency-guard/last-trip                  # trip epochs
head -1 /proc/pressure/io; head -1 /proc/pressure/memory       # PSI
journalctl -u memory-emergency-guard --since -30min | rg 'IO-TOP|IO-PAUSE'
bash scripts/fod-hash-diff.sh /var/log/systemnix-deploys/2026-12-13_04-21-06.log          # report
bash scripts/fod-hash-diff.sh /var/log/systemnix-deploys/2026-12-13_04-21-06.log --apply  # repair
nix-store --realise --keep-going /nix/store/clh2w55s…-buildflow-dec6d15-go-modules.drv \
  /nix/store/4mj6c4x3…-cv-97d9405-go-modules.drv              # proof
cat /sys/block/sda/stat                                         # device truth (0.04 % util)
systemctl show -p MainPID --value system-health-metrics.service # the looping collector
```
