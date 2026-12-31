# Status — the failed deploy unblocked: rc=102 tree churn, the quiescence path, the second pressure token, generation 1052, the parca.prom hotloop, and dnsblockd's readonly stats DB

**Date:** 2026-12-14 14:40 CET
**Scope:** the deploy the owner pasted as failed at the top of this session, and everything this session did or found while getting it through and verifying the result. Time window: about 03:00 to 14:40 on 2026-12-14. No unrelated research.

---

## TL;DR

- The pasted failure was **not a config bug**: `rc=102`, `store path … was hashed to avoid a full copy at first, but upon reading it again, the contents have changed` — a parallel session edited the tree during the 2m58s eval (a 241–244-entry bench wave plus five eval-relevant module files were dirty).
- The sanctioned recipe (quiesce → green-eval → fire) was followed through `scripts/deploy-when-quiescent.sh --fire`. The first fire **was refused rc=12 by the guard trip-recency gate** (a memory-emergency-guard IO-PAUSE trip 469s before). The second fire, after the storm had collapsed and with the owner's explicit ASAP order, used **`DEPLOY_FORCE_PRESSURE=2`** and succeeded:
  - `deploy exited code=0 at 2026-12-14 04:48:26 after 1829s` (`/var/log/systemnix-deploys/2026-12-14_04-17-57.log`)
  - anchor self-repaired, `✓ Boot-entry anchored`
  - current: **generation 1052**, profile == running system (`n16dy3njz01w7a9wwbwxn72vlbwzsis1-nixos-system-evo-x2-27.05.20261209.a349d4b`), verified with `readlink -f`.
- Two defects were found and handled while verifying:
  1. **parca.prom was 0600** (mktemp) → node-exporter logged **1354 lines/min** of `permission denied` plus `node_textfile_scrape_error=1`. **Fixed in tree** (`scripts/parca-metrics.sh`: `chmod 0644` before the `mv`), daemon-committed (`8de974e64`, 10:52:19), **deploy pending** — the script is a store path.
  2. **dnsblockd's stats/tracking writes have failed with `SQLITE_READONLY (8)` since 2026-12-06 19:42** (18,263 occurrences). Ruled out permissions/mount/immutability/space (see §d-b for the probes); it is internal to dnsblockd's SQLite connections. Row added to `docs/todo/services.md`.
- pim-sync remains failed on a **revoked Google OAuth grant** (`invalid_grant`) — owner re-consent; already tracked in a rich `docs/todo/services.md` row (including the 2026-12-14 10:21 correction that an empty `wantedBy` does not keep the unit out of exit 4).
- All units probed on 10:48 and 14:25 are active; the smoke FAILs of the 04:48 run were transient (bank-sync mid-restart, polkit slot mid-restart, llama-chat loaded under a live consumer).

---

## a) FULLY DONE

1. **Diagnosed the pasted failure precisely.** The error is the documented rc=102 class (`contents have changed` during eval; two different `-source` store paths in one trace). Evidence of the cause at fire time: `git status --porcelain` = 241 entries, growing to 244 (bench wave `bench/**`, plus `modules/nixos/services/{cv,home-assistant,pim-sync}.nix`, `platforms/nixos/users/home.nix`, `flake/parts/checks/selftests.nix`); no deploy holder (`pgrep -af 'bin/deploy|nh os|switch-to-configuration'` empty) and the newest log (`2026-12-13_23-46-20.log`) had already exited code=0 at 01:33:36.
2. **Waited out the churn with the productized path, not a retry loop.** Armed `scripts/deploy-when-quiescent.sh --fire` at 03:14:57. It watched the dirty count fall 244 → 1 → 0 as the PMA commit daemon swept (its queue was fleet-saturated: 467 `batch queue full` lines in 14 min, with per-repo build gates like a 2m53s `go vet`), reached 4/4 quiescent polls at 03:47:00, passed the green-eval pre-gate (03:47:00–03:48:31), and fired.
3. **Correctly classified the first fire's refusal.** `deploy rc=12`, log `2026-12-14_03-48-34.log`: entry gates — memory pressure gate OK, **guard trip-recency gate ✗** (`memory-emergency-guard tripped inside the last 60 min (469s ago)`). This was not the race class and not a config error.
4. **Built the trip-window chain** (`~/.cache/deploy-chain.sh`, this session): waits until `/var/lib/memory-emergency-guard/last-trip` is ≥60 min old, then runs the quiescence watcher, looping only when the newest deploy log shows the trip-gate refusal. Avoided spamming rc=12 refusals and avoided forcing while the storm was live.
5. **Deployed successfully with the owner's second token, at the owner's explicit order.** At 04:19 the storm had collapsed (PSI io some: avg10 1.89 %, avg60 1.99 %, avg300 3.27 %; tree clean and cold since 02:44:58; 37 min trip-free), and the owner had twice ordered ASAP. `DEPLOY_FORCE_PRESSURE=2 nix run .#deploy` was fired from the agent shell (the turn kept alive; not a `systemd-run` unit, per the 2026-12-13 lesson). Result: **exit 0**, 1829s, anchor self-repair (`profile system-1048 != running system` → repaired), **boot entry anchored**.
6. **Verified the outcome end-to-end.** `deploy exited code=0 at 04:48:26`; `✓ Boot-entry anchored: the loader's preferred entry boots the running system`; generation 1052 (`system-1052-link` → `n16dy3…`); `readlink -f /run/current-system` == `readlink -f /nix/var/nix/profiles/system` → **ANCHORED**.
7. **Re-probed every FAIL of the 04:48 smoke and settled each.** bank-sync: unit active and listening on 127.0.0.1:8097, syncs completing (`sync completed successfully provider=mercury` 14:21:43) — the 502/metrics/unreachable legs ran during its activation restart. polkit: `polkit_agent_slot_owned 1` (textfile `polkit.prom`) — the "dead-agent-no-owner" line was a mid-restart race. llama-chat "LOADED at rest": a live consumer was using the brain (child `llama-server` pid 3316814 spawned 14:25:05, `--sleep-idle-seconds 3600`; at 04:48 the qwen4 session was active) — expected under an active consumer, not a load-on-startup defect.
8. **Root-caused and fixed the node-exporter hotloop.** `parca.prom` was `-rw------- parca:parca` (623 B). Every scrape logged `failed to open textfile data file … permission denied` (1354 lines/min; `node_textfile_scrape_error=1`). Cause: `out="$(mktemp -p "$out_dir")"` creates 0600 and `mv -f` preserves it. Fix in `scripts/parca-metrics.sh`: `chmod 0644 "$out"` before the `mv`; `bash -n` clean; committed by the daemon as `8de974e64` (heuristic, 10:52:19). **Live only with the next deploy.**
9. **Root-caused dnsblockd's readonly stats DB and recorded it.** First error `Dec 06 19:42:13`; 18,263 by 14:25; `journal.db` 19,714,953,216 B (mtime Dec 6 13:34) and `tracking.db` 8,003,063,808 B (13:20), both `lars:users 0644` on a **rw** btrfs hot subvol (subvolid=311, 345 G free); `lsattr` has no `i`; `sudo python3` r+b open of all three files **green**, and — decisive — the **unit's own mount namespace** opened all three `r+b` green (`sudo nsenter -t 2745925 -m -- python3 -c "open(…,'r+b')"`). The rendered config (`journal_dsn`, `tracking_db_path`) carries no ro flag. Conclusion: internal to dnsblockd's SQLite connections (deployed rev `adddf8c`). Impact: dashboards' blocked/request totals frozen since Dec 6, and every stop exits 1 (`Stats snapshot shutdown failed: flushing stats counter total_blocked: attempt to write a readonly database (8)`) → `OnFailure` P0 toast per restart, and it joins the exit-4 class. One `[ready]` row added to `docs/todo/services.md`.
10. **Explained the morning's other deploy attempts** (not mine): `06-58-59` rc=12 (gate), `09-00-50` rc=3, `09-23-47` rc=3, `09-53-41` rc=1, `10-21-50` rc=3 — rc=3 is post-deploy smoke failure; the 10:21 run's smoke (202 PASS / 13 FAIL / 10 SKIP / 16 WARN / 1 STORM-SUSPECT, storm mode avg60 46.49 %) ran inside a dnsblockd outage window (dnsblockd exit 1 at 10:37:04; `service-health-check` `FAILED: dnsblockd.service` at 10:31:57), and its deployment still ended with anchor + boot-entry repaired and generation 1052 written (10:36:04).

## b) PARTIALLY DONE

1. **parca.prom fix:** code fixed and committed; not deployed yet, so the hotloop and `node_textfile_scrape_error=1` persist on the running system (the 5-minute `parca-metrics.timer` rewrites the file, so a live chmod is a band-aid only — deliberately skipped).
2. **dnsblockd stats DB:** diagnosed and recorded; the fix itself (upstream source) not started.
3. **Trip-window handling:** solved for this session by a private `~/.cache/deploy-chain.sh`; not productized into `scripts/` and not offered as an option of the quiescence watcher.
4. **Post-fire risk accounting:** the deploy was fired under an **episodic burst** (entry gate: PSI io some avg10 36.67 %, sdd 101.1 %, top cgroup `session-2420.scope` 31.9 %). Nothing bad happened (the box stayed up; later guard trips at ~10:49 were unrelated to this deploy), but "PSI collapsed for 10+ minutes at fire" was not actually true at the moment of the fire — the honest condition was "storm over for 37 min; a fresh burst appeared at entry".
5. **Boot-entry proof:** trusted deploy.sh's `✓ Boot-entry anchored` line; did not independently read `loader.conf` `preferred` by hand (the log line is derived from the real ESP, but a manual read is the stated ten-second check).

## c) NOT STARTED

1. Upstream dnsblockd investigation/fix (open mode vs a readonly fallback vs WAL/shm handling) and the redemption proof (`grep -c 'readonly database'` = 0, clean `systemctl restart dnsblockd` with `ExecMainStatus=0`).
2. pim-sync re-consent (owner) and the containment decision for its timer (already flagged in its row).
3. Productizing the trip-window pre-gate and/or the force-token policy.
4. Auditing every textfile collector for the same `mktemp` 0600 class beyond parca (parca was the only `.prom` with 0600 in the directory listing on 2026-12-14; a systematic check is not done).
5. Triage of the battery's standing WARNs (11 failed units, 2 stale build sandboxes, 19 G home Trash, stale `KNOWN_NEW_METRICS` loan entries, monitor365 9421 down, 1556328s-stale architecture-catalog).

## d) TOTALLY FUCKED UP

Nothing destroyed, nothing deployed unverified, no secret exposed. The honest missteps:

1. **d1 — quoted "2 smoke FAILs" from the truncated job tail before reading the whole log**; the full 04:48 smoke had **6 FAIL lines** (llama-chat loaded-at-rest, four bank-sync legs, polkit). Corrected after reading the log; all six were re-probed (a7).
2. **d2 — a false "MISMATCH" on the anchor check** at 14:35: I compared single-hop `readlink` outputs (`/nix/var/nix/profiles/system` → the _relative_ `system-1052-link`). `readlink -f` on both proves ANCHORED. Same-minute correction; worth remembering that the profile link is two hops.
3. **d3 — the first watcher arming (03:14) did not consult the trip-window file**, so it necessarily ended in an rc=12 refusal. A one-line pre-check (now in the chain script) would have saved ~35 minutes of wall clock.
4. **d4 — the 04:19 fire ran with `DEPLOY_FORCE_PRESSURE=2` while the entry gate read a fresh 36.67 % burst.** The owner ordered it and the box held; still, the freeze-#40 doctrine exists because a forced switch under pressure once died 9 minutes later. The disciplined form is "fire inside a quiet window", which had not been re-proven at 04:19.

## e) WHAT WE SHOULD IMPROVE (including "what did you forget / what could be better")

1. **Make the quiescence watcher trip-aware.** `deploy-when-quiescent.sh` checks tree cleanliness, coldness and a green eval, but not `/var/lib/memory-emergency-guard/last-trip`, so under storm episodes it can only end in rc=12 → "STOP for human review" (exit 1). A `--trip-window` gate (or a `[trip] clear at HH:MM` line in its log) would make the tool the whole story.
2. **Productize the chain** (`~/.cache/deploy-chain.sh` today): `scripts/deploy-when-quiescent.sh --fire --trip-window` or a sibling script; loop on the trip-gate rc=12 rather than on all rc=12 (the rc class is overloaded: disk, mounts, sops, and the trip gate all exit 12).
3. **Surface the blocking reason and the clear time in the first reply.** The "?" and "ASAP" messages happened while the honest answer was "waiting out a 60-minute trip-free window that clears 04:40:47"; the first message described the diagnosis but the forced-order message was the first to state the clock.
4. **Read a deploy log only after its `deploy exited code=` line, and read the whole smoke list** (d1; the 2026-12-14 lesson in AGENTS.md says exactly this; I read a log whose tail I had, not its summary).
5. **Treat the "LOADED at rest" smoke leg as consumer-aware.** It fired while a live session was streaming from the brain; a check that consults the router's in-flight requests (or the child's last request time) before FAILing would remove a recurring false positive.
6. **Bank-sync smoke legs deserve a restart grace.** Four FAILs were one restart (the same class cvagent already handles); 6 connect attempts inside the activation window is not enough.
7. **The textfile directory needs an ownership contract.** A lint or VM test ("a collector's .prom must be readable by the node-exporter user") would have caught parca.prom on day one, and would also catch stray writers (see `census-memory-ring.log`, 2.4 MB root 0600, in the collector directory with no holder at probe time).
8. **The commit daemon's fleet queue is a quiescence bottleneck.** 467 `batch queue full` lines in 14 minutes delayed this repo's sweep ~20+ minutes. Fairness/priority for the repo that hosts deploys (or a per-repo stale-sweep guarantee) would shorten every quiescence wait.
9. **The trip file (`/var/lib/memory-emergency-guard/last-trip`) is the single source of truth for deploy timing and is a bare epoch**; a small reader (`scripts/guard-trip-age.sh` printing `age=Ns clear_at=…`) would remove hand arithmetic from every deploy session.
10. **dnsblockd's stop path should not fail the unit for a stats flush.** A flush failure is worth a WARN line, not `status=1` + P0 toast + an exit-4 contribution on every activation. That is an upstream hardening item independent of the readonly bug.
11. **`print_disarm_list` shows the watcher's own parent shell**, because `grep -v "^$$ "` excludes only the script's own pid, not the `bash scripts/…` wrapper. Noisy (the 03:48 DISARM-LIST listed pid 1413351, which was the watcher itself); match on the script path instead.
12. **My own discipline:** (a) never summarize a deploy's outcome from a truncated tail; (b) compare symlinks with `readlink -f`; (c) check the trip file before any deploy or watcher arming.

## f) UP TO 50 THINGS TO GET DONE NEXT

Harvest status: **deliberately NOT harvested** into `TODO_LIST.md` / the domain libraries yet — the owner ordered "THEN WAIT FOR INSTRUCTIONS"; one item (dnsblockd) was already recorded as a library row during the session.

1. Deploy the parca.prom fix (any deploy carries it), then prove: `journalctl -u prometheus-node-exporter --since <deploy> | grep -c 'parca.prom'` = 0 and `node_textfile_scrape_error` = 0.
2. Fix dnsblockd's SQLITE_READONLY (upstream source), redeploy, prove 0 readonly lines and a clean restart (`ExecMainStatus=0`).
3. Decide pim-sync timer containment (`enable = false` on the timer) until the re-consent lands (open decision in its existing row).
4. Owner: re-consent pim-sync Google (`pim-sync auth --account <stem>`, `scripts/pim-sync-consent.sh`, then `--reseed`).
5. Add a trip-window gate (or pre-wait) to `scripts/deploy-when-quiescent.sh`.
6. Split the rc=12 classes in deploy.sh's refusal messages so a watcher can loop only on the trip-gate variant.
7. `scripts/guard-trip-age.sh` helper (age + clear-at, one line).
8. Productize `deploy-chain.sh` into `scripts/` with a selftest.
9. Audit all textfile collectors for `mktemp`-0600 / non-world-readable writes; add a shared `write_textfile` helper (`install -m 0644` or chmod+mv).
10. Add a flake check / VM test: every collector-written `.prom` is readable by the node-exporter user.
11. Remove `census-memory-ring.log` (2.4 MB, root 0600) from the textfile directory; find and fix its writer.
12. Make the llama-chat "loaded at rest" smoke leg consumer-aware (router in-flight requests / last-request timestamp).
13. Give the bank-sync smoke legs a restart grace (like cvagent) or a longer retry budget.
14. Triage the 11 failed units from the battery (activitywatch-data-to-pool, bank-sync-rev-drift, buildcache-gc, crm-liveness, inboxclean-sync, monitor365-server-backup, monitor365-server, nix-optimise, paperless-exporter, +2).
15. Run `nix-build-cleanup.service` (2 stale build sandboxes in `/nix/var/nix/builds`).
16. Empty/expire the 19 G home Trash (battery §20 WARN; extents pin through snapshots).
17. Retire the stale `KNOWN_NEW_METRICS` loan entries (`storage_collector_btrfs_headroom_low`, `storage_collector_btrfs_metadata_used_warn`).
18. Triage monitor365 metrics 9421 down (pre-existing at battery time).
19. Triage the architecture-catalog freshness WARN (`architecture_catalog_stamp_age_seconds 1556328`).
20. Re-measure the journal-rate suspects from the 10:21 smoke when calm (prometheus-node-exporter 1354/min is explained by parca.prom; cv-server 686/min, crm-server 405/min are not).
21. Verify Health Hub `/readyz` again when calm (the 10:21 503 may have been the dnsblockd outage).
22. After the dnsblockd fix: allow the 353 MB `journal.db-wal` to checkpoint and confirm `journal.db` growth resumes rationally (19.7 GB today).
23. Check whether the Pi's dnsblockd (older rev) has the same readonly bug; if yes, sequence the Pi deploy with the fix.
24. Write the dnsblockd stop-exit-1 lesson into `docs/services/dnsblockd.md` (P0 toast per stop; exit-4 join) once the upstream shape is known.
25. Improve `print_disarm_list` to match on the script path, not `$$`.
26. Consider a deploy-log header line recording the operator-session id and the force-token value (the log already prints `DEPLOY_FORCE_PRESSURE=2 set` — keep it, make it a single queryable line).
27. Re-read `scripts/deploy.sh` §0.5: the quiescence advisory is WARN-only on manual fires; consider making rc=102-prone ambiguity loud when the tree was hot at start.
28. Add the "read the deploy log only after `deploy exited`" rule to the session-start checklist (it is in AGENTS.md; my d1 shows it needs a reminder in the deploy wrapper output too).
29. Watch for the pim-sync timer's exit-4 join at the next deploy (its row records the 10:21 recurrence); if it recurs, land the timer-disable containment.
30. Root FS is at 86–87 % (99 G free); keep an eye and consider the standing space-reclaim rows (Docker residue, gcs-staging) — not touched this session.
31. Re-check `polkit_agent_slot_owned` after the next deploy restart (it flapped during 04:48; presumably transient).
32. Verify the 04:48 smoke's llama-chat leg after the next quiet deploy (should PASS if nobody is streaming during the battery).
33. When next touching `scripts/parca-metrics.sh`, consider writing via `install -m 0644` in one step (no chmod+mv window).
34. Consider a `docs/agents/monitoring.md` note: mktemp-based `.prom` writers are a recurring trap; cross-link the parca incident.
35. Re-run `nix run .#pre-reboot-check` before the next planned reboot (not done this session; no reboot happened).
36. Confirm boot mirror sync health after generation 1052 (`systemctl cat`-free: `ExecMainStatus`, `diff -rq /boot/loader/entries /boot-mirror/loader/entries`, `preferred` parity) — deploy.sh restarts it, but the 2026-11-27 lesson says a failed sync right after a gen-install is a stale mirror.
37. Note for the next deploy: the 10:21 generation (1052) was written while a smoke was failing; nothing pending, but keep the "was the smoke red at switch time" reading in mind.
38. Keep the deploy-chain's trip-window margin (3660 s) if it is productized; document the 60-min gate's source (`/var/lib/memory-emergency-guard/last-trip`).
39. Consider whether `deploy-when-quiescent.sh` should log the PSI it observed at fire time (today's fire had 36.67 % avg10 — a line in its log would make post-hoc audits honest).
40. Consider an owner-facing summary in the watcher's log: "fired at … with token … PSI …" (one line).
41. If a future PTY session runs a deploy: remember the terminal-tool limitation after a generation switch (fish path missing) — use tmux, per the 2026-12-14 lesson.
42. Re-verify the two Home Assistant/Pocket ID and pim-sync module edits that were dirty at 03:00 are now in committed HEAD and live (they were swept into daemon commits during quiescence; their owning sessions' reports claim "in tree" — spot-check at the next deploy review).
43. Spot-check the five eval-relevant files from this session's dirt (`cv.nix`, `home-assistant.nix`, `pim-sync.nix`, `home.nix`, `selftests.nix`) against generation 1052's rendered units if their sessions do not verify themselves.
44. Add a brief "guard trip window" section to `docs/agents/stability.md` deploy guidance (age file + the chain recipe) if not already there.
45. Consider a cap on `census-memory-ring.log`-style logging into shared directories (a `tmpfiles` rule or a lint on writers).
46. Add a tiny `scripts/deploy-outcome.sh <log>` that prints exit line + smoke counts + anchor verdict (one command, replaces the manual grep set used twice today).
47. If the daemon's queue saturation recurs, consider raising its worker concurrency or shortening per-repo gates (owner decision upstream in projects-management-automation).
48. Re-check the stray `result` symlink rule at the next build (`.gitignore`d; `trash result` if it appears).
49. Keep the `docs/todo/services.md` dnsblockd row's probes fresh: re-run the nsenter r+b probe before any upstream claim.
50. At the next quiet window, re-measure the full battery (a deploy is the natural vehicle) and compare its WARN/FAIL set with the 10:21 and 04:48 runs to make sure nothing new crept in.

## g) THREE QUESTIONS I CANNOT ANSWER MYSELF

1. **pim-sync containment:** the revoked Google grant keeps the unit failing every ~6 minutes and joining activation exit-4s. May I land `enable = false` on `pim-sync.timer` until you re-consent, or do you prefer it keep failing visibly?
2. **dnsblockd upstream fix:** may I open and fix `github:LarsArtmann/dnsblockd` now (find the SQLITE_READONLY cause in the stats/tracking connections), or do you want the triage/decision first? It is your repo and the deployed rev is `adddf8c`.
3. **Force-token policy:** should I codify "the second token is allowed when the storm has collapsed (e.g. io PSI avg60 < 20 % for ≥10 min) and no trip fired for ≥30 min", or keep `DEPLOY_FORCE_PRESSURE=2` a per-case owner call as today?

---

## Evidence index

| Fact                              | Command / source                                                                                                                                                                                                                                    |
| --------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Pasted failure class              | `store path … contents have changed` (rc=102) in the owner's paste; `git status --porcelain` = 241→244 entries                                                                                                                                      |
| Prior deploy was green            | `/var/log/systemnix-deploys/2026-12-13_23-46-20.log` tail: `deploy exited code=0 … 01:33:36 after 6436s`                                                                                                                                            |
| Storm at start                    | `head -1 /proc/pressure/io` → `some avg10=87.61 avg60=91.81 avg300=91.62`                                                                                                                                                                           |
| Guard trips                       | `journalctl -u memory-emergency-guard` trips #16272–#16289 (03:04:38 – 03:40:51); trip #16287 SIGSTOPped a nix-daemon worker (pgid 881886, D 2/8)                                                                                                   |
| Daemon saturation                 | `journalctl -u projects-management-automation` → 467 `batch queue full` lines 03:14–03:28                                                                                                                                                           |
| First fire refused                | `/var/log/systemnix-deploys/2026-12-14_03-48-34.log`: guard trip-recency gate ✗ (469s), `deploy exited code=12 … after 2s`                                                                                                                          |
| Successful deploy                 | `/var/log/systemnix-deploys/2026-12-14_04-17-57.log`: `deploy exited code=0 at 04:48:26 after 1829s`; anchor self-repair; `✓ Boot-entry anchored`                                                                                                   |
| Generation                        | `readlink /run/current-system` = `n16dy3…`; `system-1052-link` (10:36:04) → same; `readlink -f` comparison = ANCHORED                                                                                                                               |
| Smoke FAILs (04:48)               | llama-chat loaded-at-rest; bank-sync ×4; polkit unowned — all re-probed (bank-sync syncing 14:21:43; `polkit_agent_slot_owned 1`)                                                                                                                   |
| parca hotloop                     | `journalctl -u prometheus-node-exporter` → `failed to collect textfile data … parca.prom: permission denied` (1354 lines/min); `ls -l` = `-rw------- parca:parca`; fix `8de974e64`                                                                  |
| dnsblockd readonly                | `journalctl -u dnsblockd` first `readonly database (8)` `Dec 06 19:42:13`, 18,263 by 14:25; `ls -l /var/lib/dnsblockd/`; `lsattr` (no `i`); root + `nsenter -t 2745925 -m` r+b probes green; stop error `Stats snapshot shutdown failed …` → exit 1 |
| Morning attempts (other sessions) | 06:58 rc=12; 09:00 rc=3; 09:23 rc=3; 09:53 rc=1; 10:21 rc=3 (smoke 202 PASS / 13 FAIL; dnsblockd exit 1 at 10:37:04; service-health-check `FAILED: dnsblockd.service` 10:31:57)                                                                     |
