# Projects subvol backup endpoint: red for 12.6 days, the manual recovery, the read-only completion collector, and the frozen live metric (2026-11-29)

**Session:** 2026-11-29 13:26 → 23:40 (one continuous session; wall-clock span includes a 8&#8209;hour model-latency gap, see §d.3)
**Question that opened it:** "What is wrong or broken `https://status.home.lan/endpoints/storage_projects-subvol-backup-(nightly)`?"
**Verdict:** the check was HONEST — the backup was 12.6 days stale. The backup is now current (received 13:44:53, `ro=true`, 368 top-level entries). The freshness collector was NOT honest — it read `fresh=1` mid&#8209;receive, and it now cannot read anything at all because its timer was dropped by the 13:45:45 switch. The code fix is in tree and fixture&#8209;proven; it is NOT live (deploy blocked by eight stale vendorHashes, §b.1/§c.1).

---

## §a Fully done

1. **Diagnosed the red endpoint down to the refusal line.** The metric at 13:20 read `projects_subvol_backup_scrape_errors 0`, `last_age_seconds 1087348` (12.58 d), `top_level_entries 362`, `fresh 0`; threshold is 36 h. Newest received subvol: `/mnt/pool/backups/projects-subvol/projects.20261116T2310` (Nov 16 23:17). Only three receives exist since the Oct 28 cutover: Oct 28 18:03, Nov 1 23:10, Nov 16 23:10.
2. **Named every refused night available in the journal** (`btrbk-admission`, all at the 23:10 slot):

   | Night  | Refusal reason                                                                        |
   | ------ | ------------------------------------------------------------------------------------- |
   | Nov 22 | IO PSI `some avg10=83.35%` (>= 80% band)                                              |
   | Nov 23 | guard tripped 0 min before                                                            |
   | Nov 24 | IO PSI `some avg10=95.43%`                                                            |
   | Nov 25 | guard tripped 28 min before                                                           |
   | Nov 26 | guard tripped 10 min before                                                           |
   | Nov 27 | guard tripped 1 min before                                                            |
   | Nov 28 | guard tripped 4 min before (and `btrbk-data` 23:30 / `btrbk-pool` 23:45, 24 / 39 min) |

3. **Proved the collision, not just the storms.** `btrbk-root` runs 23:00:00 → 23:12:37 (12 m 37 s, 24.2 GB read / 18.6 GB written); `btrbk-projects` is offered 23:10 (`platforms/nixos/system/snapshots.nix:820` vs `:640`). The 23:10 refusal on Nov 22/24 is a _raw PSI_ reading taken while the root send was still writing. The Nov 28 trip `#13922` at 23:05:36 is zone&#8209;6 IO with disk busy 99.3% and MemAvailable 48.4%, and the sample names `btrbk-root.service` among the movers.
4. **Recovered the backup live.** Waited out the 60&#8209;min trip window (last trip 12:27:38), started `btrbk-projects.service` at 13:28:06; the ExecCondition legs passed; snapshot `projects.20261129T1328` at 13:28:09; incremental send parent `projects.20261116T2310`; `btrfs receive` finished 13:44:53 (16 m 47 s). Received subvol: `ro=true`, 368 top-level entries, dir mtime 13:44:46.
5. **Found the second defect by watching that receive.** At 13:30:00 the deployed collector published `fresh 1`, `last_age_seconds 2`, `top_level_entries 1450` **while `btrfs receive` was still running**: `btrfs receive` writes into the FINAL subvolume name, so mtime + ">= 50 entries" describes an in&#8209;flight stream as a finished backup.
6. **Established the completion signal.** The in&#8209;flight `projects.20261129T1328` was `ro=false`; the completed `projects.20261116T2310` was `ro=true`. Proved `btrfs property get -ts <dir> ro` works under the unit's `CapabilityBoundingSet=CAP_FOWNER CAP_DAC_READ_SEARCH` in a transient systemd sandbox (rc 0, `ro=true`).
7. **Wrote the shared collector** `scripts/subvol-backup-freshness.sh` (one body for the projects and forgejo legs): publishes only the newest COMPLETE receive, adds `<prefix>_subvol_backup_incomplete_receives`, keeps the content floor, keeps `scrape_errors 1` fail&#8209;closed on a missing target, atomic mktemp+`chmod 644`+rename publish, WARN&#8209;not&#8209;FAIL on a foreign&#8209;owned leftover.
8. **Wrote its fixture** `scripts/test-subvol-backup-freshness.sh` (8 legs): complete&#8209;receive freshness; **partial never displaces a complete** (the 2026-11-29 phantom); partial&#8209;only → `fresh 0`/`age -1`; partial over a STALE complete keeps the honest age; content floor; missing target → `scrape_errors 1` with no `fresh` line; no temp files left; usage exits 64.
9. **Wired both units** to the script: `projects-subvol-backup-metrics` (`snapshots.nix`) and `forgejo-subvol-backup-metrics` (`forgejo.nix`), each with `--max-age 129600/43200` and `--min-entries 50/3`, `path` dropped, harden caps kept with a proven&#8209;capability comment.
10. **Fixture check landed**: `checks.x86_64-linux.subvol-backup-freshness-selftest` in `flake/parts/checks/selftests.nix`; built green (`/nix/store/8bn6dbj2…-subvol-backup-freshness-selftest`).
11. **Mutation&#8209;proved the regression leg**: dropping the `ro=true` test makes the fixture fail exactly on `partial-newer` (`expected 'projects_subvol_backup_last_age_seconds 600'`), run against a scratch copy so the tree was never mutated.
12. **Post&#8209;deploy check made honest** (`scripts/post-deploy-check.sh:2693`): `fresh=0` with `incomplete_receives >= 1` passes as "receive in flight"; any other `fresh=0` is now a WARN with the real age, instead of the stale "expected until the first 23:10 send post-cutover" pass.
13. **Verified the real data path**: running the new collector against the live target produces `last_age_seconds` growing from 29740 → 29755 between two runs, `top_level_entries 368`, `fresh 1`, `incomplete_receives 0`.
14. **Static gates clean**: `shellcheck --severity=warning` clean on both new scripts and `post-deploy-check.sh`; `nix-instantiate --parse` clean on all three edited Nix files; `nix fmt -- <paths>` idempotent; targeted `nix eval` of BOTH collector unit scripts renders the expected `exec /nix/store/…/bin/subvol-backup-freshness …`.
15. **Docs + CHANGELOG**: `docs/services/projects-subvol.md` (completion rule, `_incomplete_receives`, catch&#8209;up timers), `docs/services/forgejo.md` (shared body), a CHANGELOG entry under the 2026-11-29 wave.
16. **Harvest**: one `[blocked:deploy]` row added to `docs/todo/storage.md` (live verify the ro collector + the restored timer set). Deliberately NOT queued in `TODO_LIST.md` — intake control forbids net queue growth without a close, and no row was closed this session.
17. **The endpoint is green again** (real backup, 13:44:53) — but see §b.2: the green is currently served from a frozen file.

---

## §b Partially done

1. **The fix is in tree, NOT live.** Gen-1035 (switch 13:45:40, profile 13:57:28) runs the OLD inline collector: `/run/current-system/etc/systemd/system/projects-subvol-backup-metrics.service` still carries `PATH=…coreutils…gnugrep…` and the `unit-script-…-start` ExecStart. Deploy is blocked by **eight stale vendorHash FODs** (see §a.1 of the evidence appendix and §c.1), pre-existing.
2. **The live metric is frozen, so the endpoint is green on stale content.** `projects-subvol-backup-metrics.timer` was stopped at 13:45:45 and does not exist in gen-1035; the `.prom` file's mtime is **13:45:00** and its content is `age 14`, `fresh 1`. node&#8209;exporter serves the last textfile forever, so Gatus reads `fresh 1` from a 10&#8209;hour&#8209;old file. This collector has no `*_metrics_fresh` self&#8209;check (unlike `system-health`'s collectors), so its death is invisible. That gap is not mine to fix in this session but it is the reason the green is currently a lie.
3. **Catch&#8209;up timers are live but unproven.** `btrbk-root-catchup.timer`, `btrbk-projects-catchup.timer`, `btrbk-pool-catchup.timer` are in gen-1035 (the merge kept them; it is the DECLARED timers the same merge dropped, §d.1). Tonight: guard trip 22:50:09 → root refused at 23:00 ("9 min ago"), projects refused at 23:10 ("19 min ago"). Next offers: root 00:15, projects 00:25, pool 00:45. The projects offer at 00:25 lands ten minutes into the root send that starts at 00:15 — the same collision, moved one hour later (no cross&#8209;leg serialization).
4. **Post&#8209;deploy's new branch is logic&#8209;checked, not live&#8209;proven** (no in&#8209;flight receive happened after the edit).
5. **The forgejo collector got the same fix, but forgejo's own timer** (`forgejo-subvol-backup-metrics.timer`) is a separate declared timer — check it survives the next deploy (it is not in `declaredTimers`).
6. **`btrfs property get` was proven under the caps, not the full `harden{}` sandbox** (no `RestrictNamespaces`/`PrivateTmp`/`ProtectSystem=full` combination test).

---

## §c Not started

1. **Deploy unblock:** eight stale `*-go-modules` FODs from the 18:23 battery — `crush-daily`, `file-and-image-renamer`, `inboxclean`, `journal`, `kith-crm`, `papdashboard`, `visionreviewd`, `buildflow` (log `/var/log/systemnix-deploys/2026-11-29_18-23-32.log`, tree `cfba2cd`). The documented repair is `scripts/fod-hash-diff.sh <log> --apply` + re-enumerate; not run (see §g.1).
2. **Cross&#8209;leg serialization** of the catch&#8209;up timers (or a schedule re&#8209;space) — not implemented; see §e.4/§f.14.
3. **Admission policy for self&#8209;authored trips** — the root send's own IO trips the guard, whose 60&#8209;min window then refuses the sibling legs; the 2026-11-14 owner ruling keeps the window untouched, so no change was made (policy question, §g.2).
4. **A collector&#8209;alive gauge** (`projects_subvol_backup_metrics_fresh` or a `last_run_timestamp`) — proposed in §e.5, not written.
5. **A `_incomplete_receives` alert/Gatus condition** — the metric exists but nothing pages on a stuck receive (§g.3).
6. **An eval pin on the collector's ExecStart contents** (the storage fixture pins slots/ExecConditions, not the collector wiring).
7. **A killed&#8209;receive test** (SIGKILL mid&#8209;stream → `ro=false` left on disk, freshness must stay 0 and `incomplete_receives` must count it) — inferred from the live in&#8209;flight artifact, not fixture&#8209;proven.
8. **`btrbk-data` / `btrbk-pool` recovery** — both refused on Nov 28; their freshness was not verified in this session.
9. **Gatus API / dashboard confirmation** of the endpoint's current state (only the `.prom` file was read).

---

## §d Totally fucked up (mine, honestly)

1. **I claimed the catch&#8209;up timer was not deployed, twice, from a stale generation.** At 13:2x the live system was gen-1034 (Nov 28 16:59), which had no catch&#8209;up; the 13:45:40 switch installed gen-1035 WITH the catch&#8209;up timers. My first answer ("the catch&#8209;up fix exists only in the working tree") and my fix list repeated that. Corrected later in the session, but the owner read the wrong version first. **Rule:** re-read `readlink /run/current-system` after ANY event that could switch it, before asserting "not deployed".
2. **I proposed "deploy" without checking the deploy gate and the pre-existing FOD blocker.** Deploy was impossible at that moment (60&#8209;min trip window) and is still impossible (8 stale FODs). A pre-flight read of `ls -t /var/log/systemnix-deploys/` would have said so in seconds.
3. **I misread the clock by ~8.5 hours.** An epoch subtraction (`now = 1795986041`) read as "13:51" because I anchored on 13:26 without re-running `date`; it was 22:00. The `last_age 29755` then looked wrong and cost an extra probe. **Rule:** `date` before interpreting any age arithmetic.
4. **I did not notice the collector timer's death for ~9 hours.** The receive finished 13:52 s before the switch that dropped the timer; `stat` on the `.prom` would have shown it frozen at 13:45. I only looked at the unit and the file at 23:37, i.e. after the user asked for a status report. **The endpoint I "fixed" was, from 13:45 onwards, green on a dead collector.**
5. **My first fixture stub used `#!/usr/bin/env bash`**, which cannot run in a nix build sandbox; the nix check caught it (host run passed). Fixed with this bash's absolute path in the shebang. The fixture's own stderr on the host also masked it.
6. **I did not read the deploy log during the session**, so I missed `[R.] unit-projects-subvol-backup-metrics.timer <none>` — the single line that explains the frozen metric AND the freeze #67 (another session diagnosed that).
7. **I never verified the Gatus endpoint itself** (only the textfile). "The check is green" was an inference, not an observation.
8. **I touched a shared tree while a parallel session was switching generations.** My send ran 13:28→13:44:53; the switch landed 13:45:40 and the box panicked at 14:16:52 (freeze #67, scrub storm). My receive was complete, but the overlap was luck, not planning.
9. **I did not test the killed&#8209;receive path or the full harden sandbox** (§c.7/§b.6).
10. **Not mine, but part of the mess I reported into:** gen-1035 dropped seven declared timers plus the scrub `Persistent=false` pin (`root-prune-guard`, `btrbk-pool-clean`, `btrfs-verify-*`, `pool-metrics`, `rust-cache-projects-links`, `projects-subvol-backup-metrics`) through a shallow `//`; the catch&#8209;up scrubs stacked and the box panicked (freeze #67). The tree now carries the `imports` fix plus two eval assertions (another session's work, live only at the NEXT deploy). Until then those timers are ABSENT: no root-space prune guard, no snapshot/pool verification, no projects collector.

---

## §e What we should improve

1. **Completion must be a property of the artifact, never of mtime or a listing.** `ro=true` is the btrfs&#8209;native "the stream finished" bit. Apply the same rule to every `btrfs receive` consumer before trusting a new directory name.
2. **Every textfile collector needs a liveness self&#8209;metric** (`*_metrics_fresh` or a `last_run_timestamp`) and a Gatus condition on it. A frozen `.prom` is served forever and makes every "fresh=1" downstream green — the exact failure mode that hid tonight's dead timer.
3. **The Gatus check cannot distinguish "backup stale" from "collector dead".** Split the signal: one condition on `fresh`, one on collector liveness (`scrape_errors` is written BY the collector; its absence is silence, not evidence).
4. **Serialize the nightly/catch&#8209;up legs.** Root takes ~12.5 min and writes 18.6 GB; the projects offer 10 min later is the same collision nightly and again at 00:15/00:25. Options: `After=`/`Conflicts=` between the legs, a `btrbk-run-all` coordinator, or a lock (`flock`) held by any send unit. Nothing in the current design stops two legs from streaming together.
5. **Stop letting a backup author the embargo on its siblings.** The guard trip is real evidence of IO pressure, but when the top mover IS a btrbk send, the 60&#8209;min window then refuses the other btrbk legs. A per&#8209;source attribution ("trip caused by btrbk-X → do not embargo btrbk-Y, re-check live PSI at start") would keep the freeze doctrine and drop the self&#8209;starvation. Owner policy (§g.2).
6. **Deploy&#8209;pipeline guard: a unit&#8209;set delta gate.** The deploy log printed `[R.] unit-…timer <none>` and nobody read it. A post-switch assertion "count of loaded timers did not decrease" (or the existing `declaredTimers` assertion, which only proves the EVAL set, not the built generation) would have caught gen-1035 before the panic.
7. **The `declaredTimers` assertion is not enough.** It checks `config.systemd.timers` at eval; the loss happened in the merge into the systemd block, so eval was already wrong and the assertion was added AFTER the incident (it would have fired only on the fixed tree). A `checks`&#8209;level render test of the built unit directory (list expected timers in the store output) is the real protection.
8. **Deploy must re-check the generation switch's unit diff** (`switch-to-configuration` prints stopped units; deploy.sh should FAIL on a stopped timer).
9. **Dirty-tree deploys caused this class twice today** (`2026-11-29_13-28-49.log` admits "tree NOT quiescent"). The quiescence advisory is WARN&#8209;only; the patient path exists (`deploy-when-quiescent.sh --fire`) but a human/agent session must choose it.
10. **FOD staleness is the standing deploy gate.** Eight packages blocked the 18:23 battery. Until they are repaired no fix (mine or anyone's) can land. The repair loop is documented and automatable; it needs an owner/session to own it.
11. **My report should have been written at 14:00, not 23:38.** The 8&#8209;hour gap turned a small fix into a report about a dead collector.

---

## §f Next work (50)

**Deploy path (1–8)**

1. Run `bash scripts/fod-hash-diff.sh /var/log/systemnix-deploys/2026-11-29_18-23-32.log` (review blast radius) then `--apply`; re-enumerate the toplevel `--keep-going`.
2. Re-prove the toplevel in a FROZEN worktree at a named rev (shared-tree rc=102 class).
3. Deploy in a calm window; confirm `✓ New profile generation` AND `✓ Boot-entry anchored`.
4. After the switch: `systemctl show projects-subvol-backup-metrics.timer -p ActiveState` = active, and the 7 other restored timers active.
5. Verify the new collector ExecStart resolves to `…/bin/subvol-backup-freshness`.
6. Verify the live `.prom` gains `_incomplete_receives` and a fresh `last_age_seconds`.
7. Confirm `btrbk-projects.timer` and `btrbk-*-catchup.timer` all active after the switch.
8. Run `scripts/post-deploy-check.sh` and confirm the projects section + the timer legs pass.

**Collector & monitoring (9–20)**
9. Add `projects_subvol_backup_metrics_fresh` (and forgejo's twin): collector rewrites a timestamp/liveness gauge each run; page when stale > 15 min.
10. Add a Gatus condition on that liveness metric (second condition on the same endpoint).
11. Add an alert on `_incomplete_receives > 0 for > 2 h` (stuck receive).
12. Add `_incomplete_receives` to the service dashboard / SigNoz panel.
13. Emit the name of the newest COMPLETE receive (label or separate gauge) for one-glance diagnosis.
14. Serialize the btrbk legs (lock or `After=`) — see §e.4.
15. Re-space the nightly slots if serialization is rejected (e.g. root 23:00, projects 23:20, data 23:40, pool 23:55 — verify the btrbk-freshness slot fixtures).
16. Add a fixture leg for a killed receive (`ro=false` left behind by SIGKILL).
17. Add a fixture leg for a receive whose `btrfs property get` fails (unreadable subvolume).
18. Add a fixture leg for the collector's atomic publish over a foreign-owned leftover.
19. Test the collector under the FULL harden sandbox (transient unit with the exact properties).
20. Add an eval pin on the collector's ExecStart argv (so a silent un-wiring fails eval).

**Admission & scheduling policy (21–30)**
21. Owner ruling on per-source trip attribution (§g.2); if approved, teach `maintenance-entry-gate` to accept the attribution.
22. Measure how often a guard trip's top mover is a btrbk leg (journal census over 30 days).
23. Evaluate whether the 80% PSI band still refuses sends whose only competitor is the previous leg (census of refusal PSI at 23:10).
24. Add a `btrbk` coordination lock so a root send delays (not refuses) projects.
25. Make the catch-up freshness leg aware of an IN-FLIGHT receive (do not offer a second run onto a streaming target).
26. Add a `randomizedDelaySec` or jitter so catch-up offers do not pile onto the hour.
27. Verify the catch-up stand-down on a FAILED unit with a real failure (fixture exists; live unproven).
28. Consider a single `btrbk-all` daily coordinator with per-leg admission, replacing four timers.
29. Add a metric for "nights since a leg last ran" (not just freshness) so a refused week is visible before the 36 h threshold.
30. Revisit the 36 h threshold if serialization makes a missed night more likely.

**Tests & verification (31–38)**
31. Re-run the 8 refusal/acceptance mutations of the fixture after any collector refactor.
32. Add the collector check to the CI negative-test harness if checks are not already gated.
33. Prove the post-deploy "receive in flight" branch with a fixture (feed a synthetic `.prom`).
34. Add a pre-deploy check that the collector's `.prom` mtime is < 15 min old (frozen-file gate).
35. Add a check that every `btrbk-*` service's ExecCondition pair is present AND its timer exists in the BUILT generation (not only eval).
36. Add a unit-set render test (`checks`) listing the declared timers in the store output.
37. Add a fixture for `btrbk-freshness` against a target directory that contains a partial receive.
38. Re-verify the forgejo collector after deploy with a forced small send in a scratch namespace.

**Operations & docs (39–46)**
39. Update `docs/services/projects-subvol.md` with the live recovery receipt + the frozen-file incident.
40. Add the "collector frozen => green" class to `docs/agents/monitoring.md`.
41. Update the freeze #67 record cross-references in `docs/gotchas-archive.md`.
42. Record the 13:45:45 unit-stop list in the deploy post-mortem (`docs/status/2026-11-29_…freeze67…`).
43. Re-check `root-prune-guard` absence: QLC root has had no >90% prune since 13:45 — measure `df` now.
44. Re-check `btrfs-verify-*` absence: last verification timestamps per prefix.
45. Re-check `btrbk-pool-clean` absence: stray/partial receives accumulating pool-side.
46. Note in the runbook that the shadow-cleanup soak gate now needs two more receives again (pool inventory pruned to 3).

**Hygiene (47–50)**
47. Decide whether `btrbk-data`/`btrbk-pool` freshness needs the same ro&#8209;based collector (data is snapshot-only; pool is snapshot-only).
48. Remove the now-unused `pkgs.gnugrep` from any other collector's `path` list (audit).
49. Add `scripts/subvol-backup-freshness.sh` to the `scripts-verify` inventory if it is opt&#8209;in.
50. Re-run `scripts/session-start-probe.sh` after the next successful deploy to confirm the queue/backlog side is unchanged.

---

## §g Questions (things I cannot decide or find out myself)

1. **The eight stale FODs (deploy gate).** Do you want this session (or a follow-up) to run the documented batch repair `scripts/fod-hash-diff.sh <18-23 log> --apply` and re-prove the toplevel, or is that wave owned by the parallel session that floated the inputs? Everything else on this list is blocked behind that answer.
2. **Admission policy for self-authored trips.** Your 2026-11-14 directive kept the 60&#8209;min guard-trip window untouched ("a trip is still hard evidence"). Tonight's evidence: the root send's own IO trips the guard at ~23:0x, and that trip refuses projects/data/pool for an hour. Do you want per&#8209;source attribution (a trip whose top mover is a btrbk leg does not embargo the other btrbk legs, live PSI still gates), or keep the blanket window and rely on serialization + catch-up?
3. **Paging on a dead/frozen collector.** Should the endpoint gain a real liveness condition (`*_metrics_fresh` + a stuck-receive alert), which changes what pages at 03:00, or do you prefer one Gatus check on `fresh` only and the evidence in the runbook? I cannot judge your paging tolerance.

---

## Evidence appendix (commands + timestamps)

- **Endpoint + metric (13:20):** `cat /var/lib/prometheus-node-exporter/textfile_collectors/projects_subvol_backup.prom` → `last_age_seconds 1087348`, `fresh 0`; `ls -la /mnt/pool/backups/projects-subvol` → `projects.20261028T1803`, `projects.20261101T2310`, `projects.20261116T2310`.
- **Refusals:** `journalctl -u btrbk-projects --since "2026-11-16" --until "2026-11-29"` → the seven REFUSE lines in §a.2; `journalctl -u btrbk-data`/`-u btrbk-pool` Nov 28 23:30/23:45.
- **Root send:** `journalctl -u btrbk-root --since "2026-11-28 22:55" --until "2026-11-29 00:10"` → `Starting 23:00:00`, `Finished 23:12:37`, `Consumed 1min 31s CPU / 12min 37s wall, 24.2G read, 18.6G written`.
- **Trip:** `journalctl -u memory-emergency-guard --since "2026-11-28 22:00" --until "2026-11-29 00:00"` → `MEMORY EMERGENCY IO-TOP (trip #13922, zone 6, 3s sample): … btrbk-root.service @19MB/s …`, then `still active … MemAvailable=48.4%`.
- **Manual run:** `date -d @1795951653` = 12:27:38 (window end 13:27:38); `sudo systemctl start --no-block btrbk-projects.service` at 13:28:06, rc 0; journal `btrfs subvolume snapshot -r /mnt/hot/users/lars/projects /mnt/hot/.snapshots/projects.20261129T1328` 13:28:09; `btrfs send -p …20261116T2310 …20261129T1328` 13:28:12; `Finished Takes BTRFS snapshots…` 13:44:53.
- **Phantom green:** `.prom` at 13:30:00 → `last_age_seconds 2`, `top_level_entries 1450`, `fresh 1`; `btrfs receive` still listed by `pgrep -af`.
- **Completion signal:** `btrfs property get -ts …/projects.20261129T1328 ro` → `ro=false` (13:30) then `ro=true` (13:45+); `…projects.20261116T2310 ro` → `ro=true`.
- **Sandbox proof:** `systemd-run --pipe --wait -p CapabilityBoundingSet="CAP_FOWNER CAP_DAC_READ_SEARCH" -p ProtectSystem=strict -p PrivateTmp=yes btrfs property get -ts … ro` → `ro=true`, rc 0.
- **New collector live probe:** two runs 15 s apart → `last_age_seconds 29740` then `29755`, `top_level_entries 368`, `fresh 1`, `incomplete_receives 0`.
- **Checks:** `bash scripts/test-subvol-backup-freshness.sh` → 8 PASS; `nix build .#checks.x86_64-linux.subvol-backup-freshness-selftest` → `/nix/store/8bn6dbj2…`; mutation (scratch copy, `&& [ "$ro" = "ro=true" ]` removed) → `FAIL partial-newer`, rc 1.
- **Unit evals:** `nix eval --raw .#nixosConfigurations.evo-x2.config.systemd.services.projects-subvol-backup-metrics.script` → `exec /nix/store/7xsb2xf3…/bin/subvol-backup-freshness --dir … --max-age 129600 --min-entries 50 …`; same for forgejo (`--max-age 43200 --min-entries 3`).
- **Generation/switch:** `ls -l /nix/var/nix/profiles/system-1035-link` → 13:57:28; `journalctl _COMM=sudo --since 13:40` → `nh __privileged … Switch … q0g8bhvc…` at 13:45:40; `journalctl -u projects-subvol-backup-metrics.timer` → `Stopped Periodic projects subvol backup freshness collection` at 13:45:45.
- **Timer loss:** deploy log `2026-11-29_13-28-49.log` → `[R.] unit-projects-subvol-backup-metrics.timer <none>` and `stopping the following units: … btrbk-pool-clean.timer, btrfs-verify-pool-backups.timer, btrfs-verify-snapshots.timer, …, pool-metrics.timer, projects-subvol-backup-metrics.timer, root-prune-guard.timer, rust-cache-projects-links.timer …`; `systemctl show` for each → `inactive`; store unit listing for gen-1035 → only the SERVICE, no timer.
- **Tree fix (another session):** `snapshots.nix` now uses `imports = [{ systemd.timers = …catch-up…; }]` and carries the `declaredTimers` assertion + the scrub `Persistent=false` assertion; the comment cites "four scrubs in one second at 13:45:54, panic 14:16:52 (freeze #67)".
- **Deploy state:** last attempts `2026-11-29_18-23-32.log` (8 stale FODs, 283 s, exit 1), `17-21-47` (1554 s, exit 1), `12:53/13:02/15:22/17:17` exit 12 (trip gate), `17:30/17:37` exit 13 (lock); live gen-1035 since 13:57; last guard trip 22:50:09.
- **Tonight:** `journalctl -u btrbk-root --since "2026-11-29 22:55"` → REFUSE "tripped 9 min ago" 23:00; projects → REFUSE "19 min ago" 23:10.
- **Commits:** the auto-commit daemon swept every surface (`63e9b4e68`, `2e07a9fc4`, and later heuristic commits); at 23:37 `git status` is clean for all eight touched files. No commit was created by me.
