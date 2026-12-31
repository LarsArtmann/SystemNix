# SEV1 bridge fix is live in generation 1042: verified from the running system, two "not live" claims of this batch corrected

**Date:** 2026-12-08 13:52 CET · **Host:** evo-x2 · **Task:** `Task-Queue-ID: 000001a24b5a0f5cc4f7bde7d54900000000` (item 1 of the five-row stability batch, the bridge crash fix `00e918d30`) · **Predecessors:** the 17:07 close-out report and the 22:35 and 11:46 continuation reports of the same task. Written after the generic "break it down, execute and verify" instruction; it is step 8 of the batch's own list (after any deploy, verify `sev1-bridge.service`).

**Verdict at writing:** the fix is live. Another session's forced deploy switched generation 1042 at 2026-12-07 21:58:49 with the fix in it. The live script carries the guard, the unit has not failed since the switch, and its run counter climbs. The 22:35 and the 11:46 reports of this batch said "not live". Both were written from one reading taken before 21:17 and are corrected by banners and here. The owner question "deploy path for the bridge fix" is moot. Two owner questions remain (DISARMED latch semantics, VM-test cadence).

---

## 1. Evidence (every row measured in this run)

| What                       | Command                                                                                                      | Result                                                                                                                                                                                                    |
| -------------------------- | ------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Profile generation         | `readlink /nix/var/nix/profiles/system`, `ls -l --time-style=full-iso` on the link                            | `system-1042-link`, link mtime 2026-12-07 21:58:49                                                                                                                                                       |
| Running system             | `readlink /run/current-system`                                                                               | `/nix/store/crpx57rywykchxld3fy2pkc4bhcs86lq-nixos-system-evo-x2-27.05.20261201.c555305`                                                                                                                  |
| Same path in the deploys   | `grep -n 'switch-to-configuration test' /var/log/systemnix-deploys/2026-12-07_21-17-44.log`                 | line 585 runs `switch-to-configuration test` on that exact store path                                                                                                                                    |
| Fix inside the built tree  | `git merge-base --is-ancestor 00e918d30 f8bdba54f`                                                           | true. `f8bdba54f` (21:35:07) is the last master commit before the build phase (log: quiescent probe "tree clean + cold for 300s", line 315; "HEAD is 172s old", line 321; build from +1230 s, so 21:38) |
| Live unit                  | `sed -n '1,30p' /run/current-system/etc/systemd/system/sev1-bridge.service`                                  | `ExecStart=/nix/store/31vgdzpymazizj44if3679gmiswzb1j1-sev1-bridge-check/bin/sev1-bridge-check`                                                                                                          |
| Live script                | `sed -n '52,62p'` on that script                                                                             | `prom_value()` begins with `[ -r "$1" ] \|\| return 0`; its awk line ends `2>/dev/null \|\| true`                                                                                                         |
| Failures before the switch | `journalctl -q -u sev1-bridge.service --since '2026-12-06 19:24' --until '2026-12-07 21:58:49'`, grep count  | 0 lines with `Failed with result`                                                                                                                                                                         |
| Failures after the switch  | same, `--since '2026-12-07 21:58:49'` (read 13:34)                                                           | 0 lines with `Failed with result`, 0 lines with `exit-code`, `Main process exited` or `Failed`; 5,205 `Finished` lines, 18,585 lines in all                                                              |
| Cadence across the switch  | journal 21:58:19 to 21:59:29                                                                                 | one run every 10 s, no gap                                                                                                                                                                                |
| Counter climbs             | `grep runs_total /var/lib/prometheus-node-exporter/textfile_collectors/sev1-bridge.prom`, two samples        | 870,783 at 13:34:42, 870,785 at 13:35:07; file mtime 13:31:27 read at 13:31:33                                                                                                                            |

The deploy itself: log `/var/log/systemnix-deploys/2026-12-07_21-17-44.log`, started 21:17:44, "deploy exited code=0 at 2026-12-07 22:28:11 after 4227s" (line 998). The entry gate found the guard tripped 1657 s earlier and named the `DEPLOY_FORCE_PRESSURE=2` override; the forced-deploy report of that session (`2026-12-07_22-39_deploy-unblocked-gen-1042-landed-…`) records `=2`. Activation ended exit 4 on three units that are not this one (line 697), boot entry anchored (line 710). This session did not deploy.

## 2. What the evidence does not show

Zero failures before the switch as well: the crash needs an absent guard prom file, and that file was present through the last 26.5 hours of generation 1041. The live journal therefore shows a bridge that runs, not the fix under its trigger. The proof under the trigger stays the VM scenario 12 of `tests/test-sev1-escalation.nix` (`checks.x86_64-linux.sev1-escalation`, green on 2026-12-07, red without the fix on the same tree).

## 3. Why two reports of this batch said "not live"

- The 22:35 report item a.2 is titled "Deploy state measured, not assumed". The measurement it quotes (`pf53kp2sy6f…`, `system-1041-link`, script `bg30n00vca9a…`) was taken before 21:17: its list of the day's deploy logs ends with the 18:21:31 attempt, and the next log starts at 21:17:44.
- That reading was reused at 22:35 (37 minutes after the switch) for a.2, the owner-decision item, g.1 and the box-state line, and again at 11:46 the next morning for item 5 of the next-steps list and g.1. Neither writing step re-read `/run/current-system` or the deploy-log directory.
- Rule for the next report: a deploy-state reading expires with the next parallel-session deploy. Read `/run/current-system`, the profile link and the newest file of `/var/log/systemnix-deploys/` in the same batch that writes the claim, and stamp the reading time into the sentence. The same holds for the owner questions: "deploy path" was asked twice for a fix that was already running.

## 4. Surfaces corrected in this commit

1. This report (new) and its README registration.
2. The 22:35 report: a correction banner under the title that names the superseded statements.
3. The 11:46 report: a correction banner under the title.
4. The 17:07 close-out report: an update banner (its statements were true at 17:07; the deploy it asked for happened).
5. `docs/status/README.md`: the new addendum and an inline correction sentence in the 22:35 addendum.
6. `CHANGELOG.md`: the entry's date tag ("deploy pending") and its last sentence ("Not deployed: …").
7. Queue row 4152 ("Alert when the SEV1 bridge itself stops running") and its library twin in `docs/todo/monitoring.md`: the stale "deploy pending" premise replaced by the live date. The tick rows of item 1 are unchanged; none of them states a deploy state.

## 5. What stays open from this batch

- Row 4151, "Alert when the SEV1 bridge itself stops running" (`docs/todo/monitoring.md` twin): the bridge freshness gauge and its Gatus conditions. In design, not implemented.
- Item 4 (PID 302440): the class-level verdict still has to replace the BLOCKED notes on four surfaces.
- The `[decision]` rows for the DISARMED latch semantics and the VM-test cadence.
- VM tests: 39 of 48 without a valid output at master `1e744481b`. Not started in this run: the guard tripped at 13:46, 13:53 and 14:07 (trips 15089 to 15091, "the writer is outside the pausable set"), so the low PSI read at 14:01 was the lull between two trips, not a calm window.

**Harvest state: HARVESTED.** No row is minted: the deploy-path question is closed by the deploy, the two remaining questions already have their `[decision]` rows (`3e51ed3c8`), and the bridge-freshness alert is row 4151.

**Box state at writing (14:08):** boot `9d597963`, load 26.7 / 39.8 / 71.6 at 14:04, io PSI some avg10 48.4 % at 14:06, MemAvailable about 37 GiB. No deploy, no systemctl mutation, no push by this session.
