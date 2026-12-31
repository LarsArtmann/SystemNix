# LG displays, third report: Monitor state renders again (live in generation 1061, proven in a scratch instance before and after), the post-deploy battery had stopped at its cvagent leg after six deploys and now reaches the new §29, and the firmware question is written up with its sources; status and self-review

**Date:** 2026-12-16 05:10 CET
**Session:** the LG display task, third report. The first two: [2026-12-15_03-12](./2026-12-15_03-12_lg-display-telemetry-live-since-gen-1055-crash-looping-on-watchdog-ddc-blind-i2c-nodes-unlabelled-firmware-no-agent-path-status-self-review.md) and [2026-12-15_12-27](./2026-12-15_12-27_lg-displays-watchdog-and-ddc-fixed-live-gen-1056-monitor-state-template-error-live-firmware-settled-by-research-status-self-review.md) (its HTML version: [12-27 report](./2026-12-15_12-27_lg-displays-watchdog-ddc-fixed-monitor-state-template-error-status.html); the new one: [HTML, 2026-12-16](./2026-12-16_05-10_lg-displays-monitor-state-live-template-proven-post-deploy-battery-repaired-section-29-firmware-with-sources.html)).
**HEAD at report time:** `d1348dbce`
**Live system:** generation 1061 (profile `system-1061-link`, switched by another session's deploy of 23:05, log `2026-12-15_23-05-06.log`, built from `7814415b1`, "deploy exited code=0 at 23:18:56 after 830s"). A later attempt (02:48, log `2026-12-16_02-48-43.log`) was refused by the storm gates and changed nothing. This session started no deploy.
**Research note:** [docs/research/2026-12-15_lg-displays-firmware-and-telemetry.md](../research/2026-12-15_lg-displays-firmware-and-telemetry.md). **Runbook:** [docs/services/display-telemetry.md](../services/display-telemetry.md).

## Scope line: what this report verified, and what it did not

**Verified here (command and output, read at the time given; every time CET):**

| Claim                                                           | How it was read                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| --------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `sensor.monitor_state` renders                                  | `GET /api/states/sensor.monitor_state` at 04:53 on 2026-12-16: `showing`, last changed 02:42:13, the moment the monitor came on. With it `monitor_power_mode` `on`, `monitor_input_source` `DisplayPort-1`, `monitor_picture_mode` `custom`, `monitor_firmware` `3.2`, `monitor_usage_hours` 2684, `tv_state` `absent`, `monitor_hours_showing_today` 2.146 and counting                                                                                                                                                            |
| The instance renders these templates without an error           | `journalctl -u home-assistant --since '2026-12-15 22:14:51'` (the unit's start): 0 lines matching `No test named`, `Template(Error                                                                                                                                                                                                                                                                                                                                                                                                  |
| The fix is one line and is in the tree                          | **The template defect is fixed and live.** The `displayStateOf` template of `modules/nixos/services/home-assistant.nix`., committed in `f78259005` (2026-12-15 15:35); the live `/etc/home-assistant/configuration.yaml` of 1061 carries the method form and no `is startswith`                                                                                                                                                                                                                                                     |
| The rendered templates are right, not merely error-free         | A scratch instance of the deployed `hass` (2026.12.1) on the loopback interface with the freshly rendered config: 9 of 9 samples render as expected (19:45): the seven states of the monitor, the television showing, and a stale sample that turns every display sensor `unavailable`                                                                                                                                                                                                                                              |
| The proof sees the defect                                       | The same harness on the config that still carries `is startswith` (17:49): the two samples in which the monitor shows a picture FAIL with `monitor=unknown`; the other six pass                                                                                                                                                                                                                                                                                                                                                     |
| A second defect of the same sensor                              | With no sample file (the first seconds after a deploy, when Home Assistant starts before the sampler) the availability template raised `UndefinedError`: 4 error lines in 10 s in the scratch log of 16:47. Fixed with `default(0)` before `float(0)`; the 19:45 run logged 0 template error lines from its first second                                                                                                                                                                                                            |
| Two assertions guard the two template-side defects at eval time | `scripts/negative-test-lints.sh`, legs `filter-as-jinja-test` and `sampler-notify-access-dropped`, run on `69368adbc` plus the patches: both PASS ("toplevel eval threw the audit marker"). The whole `homeassistant` group: 26 passed, 1 failed, and the one is another session's `cast` leg, which that session had already re-pointed at `apple_tv` in the shared tree                                                                                                                                                           |
| The post-deploy battery had stopped after its cvagent leg       | Six deploy logs (`08-45`, `11-59`, `18-39`, `22-09`, `22-41`, `23-05` of 2026-12-15) end with `PASS cvagent - dashboard unit active`, then `⚠ Some smoke checks failed`: no `=== §26`, no `=== §28`, no summary line. The six earlier logs of 2026-12-14 and the 00:28 deploy carry all three                                                                                                                                                                                                                                       |
| Why it stopped                                                  | `journalctl -u cvagent-scan.service --since '-26 hours' --grep 'done: scanned=' -o cat`: exit code 1, no output. The scan's last `done: scanned=` line is from 2026-12-14 07:48:51; its run of 2026-12-15 05:54:31 to 06:31:55 ended with `ExecMainStatus=1` and no such line. `post-deploy-check.sh` runs under `set -euo pipefail`, and the assignment that captures that read was unguarded. Proven with both forms in a shell under the same options: the unguarded capture ends the shell with rc 1, the guarded one continues |
| The repair works on the live system                             | Three journal reads guarded (`bb36430e5`), `scripts/test-post-deploy-journal-reads.sh` pins the guard on all 10 journal captures of the battery and its libs, flake check `post-deploy-journal-reads-selftest`. The whole battery run by hand at 04:07 from the shared tree: `FAIL cvagent scan - no 'done: scanned=' line in 26h` prints (the verdict that was written to be seen and never did), then §25 to §29 and the summary: `PASS: 227 FAIL: 4 SKIP: 5 WARN: 16`, exit 3, new failure against the baseline: `cvagent scan`  |
| §29 reads the sampler and Home Assistant                        | `./scripts/post-deploy-check.sh --section-29-only` at 04:0x: unit active, sample 10 s old (budget 120 s), `DDC/CI DP-1 - answers (21 readings, power mode on)`, no template error in Home Assistant's journal since `Tue 2026-12-15 22:14:51 CET`. Verdict table fixture-tested (`scripts/test-post-deploy-display-telemetry.sh`, 14 cases and a mutation leg), flake check `post-deploy-display-telemetry-selftest`; both checks build and pass in the nix sandbox from the shared tree (04:5x, rc 0)                              |
| The firmware answer                                             | Sources in the research note. Read first hand: LG's 32UL500-W and 32UR500-B product pages and the 32UL500-W support page (no USB, no firmware), cweiske.de's table of the LG codes, ddcutil issue 419 with its comments, factory-reset.com, webosbrew's rooting page. Read by research subagents and labelled so: LG's help library pages, the hotel mode sources                                                                                                                                                                   |

**Not verified here:** the television (off the network since 2026-12-15 04:24); LG's firmware list for it (a browser session); the monitor's service menu and its exact model; the next real deploy (the guarded battery was proven by a hand run, not from `deploy.sh`); the LG code names against this monitor's OSD.

## Summary

The owner's instruction was to break the work down, execute and verify one step at a time, and keep going until everything works. What was open at 12:27 was one live defect (a template that fails at render), hardening without proof, research of mixed provenance, no cleanup, no complete documentation and a first HTML report that described a state already old when it shipped.

Everything of that is done but the deploy itself, which was not needed in the end: other sessions' deploys carried the one-line fix live at 23:16, and I verified the result from the instance's API and its journal instead. On the way the work found four more defects. Two were in the Home Assistant sensors (an error line per poll while the sample file is missing; fixed), one in my own new battery section (it read the live Home Assistant unit from its fixtures and gated on a wants symlink that service does not have; both caught before anything shipped), and one that matters beyond this task: **the post-deploy battery has silently lost its last five sections after every deploy since 2026-12-15 08:45**, because a journal read that finds nothing exits 1 and that ended the script. That is fixed, pinned and proven on the live system.

## a) FULLY DONE

1. **The template defect is fixed and live.** The `displayStateOf` template of `modules/nixos/services/home-assistant.nix`. Proven from three sides: the instance's state (`showing`), its journal (0 error lines since 22:14:51), and a scratch instance (9 of 9, with the old template failing the same harness).
2. **The templates are total.** An empty sample no longer raises. Found by reading the scratch logs for the new battery leg's regex, proven by the same run (0 lines).
3. **Two eval assertions** with negative legs that PASS: a filter written as a Jinja test in any template sensor; `NotifyAccess` dropped from the watchdog-pinging sampler.
4. **Post-deploy §29** (`scripts/lib/display-telemetry-probe.sh`): the unit, the age of the sample, why a DDC/CI read gave nothing, and Home Assistant's journal. `--section-29-only`. Fixtures: 14 cases, a mutation leg, wiring pins; both flake checks green in the sandbox.
5. **The battery abort.** Three guarded reads, a fixture test that also catches any future unguarded journal capture in the battery and its libs, the live proof by a hand run through to the summary.
6. **Research, written with sources and labels.** [The note](../research/2026-12-15_lg-displays-firmware-and-telemetry.md) and its row in the research index.
7. **Runbook** [display-telemetry.md](../services/display-telemetry.md): the LG codes with what this monitor reads, the firmware answer, the Home Assistant sensors and their seven states, the watchdog and udev facts, §29, five new traps.
8. Cleanup: the three worktrees of this task, the throwaway browser profile, the scratch Home Assistant directories (they held a token) and the rendered configs.

## b) PARTIALLY DONE

1. **The guarded battery in a real deploy.** Proven by a hand run only. It runs the next time any session deploys; the deploy log then has to carry `=== §29 Display telemetry ===` and a `PASS:` summary line after `=== §24 cvagent`. The storm gates refused the 02:48 attempt of another session (io PSI 59 to 87 %, the memory guard tripped 86 s before), and forcing one to prove a script was not worth the risk.
2. **`docs/services/home-assistant.md`.** The display sensors are documented in display-telemetry.md; the pointer section in the Home Assistant runbook is written in the same pass as this report only if that file is clean (another session edits it tonight).

## c) NOT STARTED

Nothing of the task. Three things wait on the owner (section g).

## d) TOTALLY FUCKED UP

1. **The fix sat un-deployed for seven hours and forty minutes, and the sensor read `unknown` for about a day.** I committed the line at 15:35 and then went on to prove, harden and document, while every deploy until 23:16 was built from `69368adbc` (the other sessions deploy from frozen worktrees while the shared tree is not evaluable). I had a worktree at exactly that commit plus the fix from 16:0x on and did not deploy from it. The next deploy from the shared tree made it right without me. A live defect that is fixed in the tree is not fixed: the deliverable is the generation.
2. **The first version of §29 was wrong twice.** Its Home Assistant leg gated on `unit_enabled`, which answers no for a deployed Home Assistant (no wants symlink carries that service's name), and its fixtures read the live unit's state, so the test passed on this host and failed in the build sandbox. Both were caught by running the section against the live system and building the check; neither would have been caught by reading the code.
3. **Two sessions in a row ended by running too long.** Polling under the storm, one command at a time, with long waits in between.
4. **A URL in the runbook was written before it was opened.** The LG help library link was reconstructed from memory; a later fetch happened to confirm exactly that address. It is the right page today; the habit is not.

## Self-review: what I forgot, what I could have done better, what I can still improve

- Forgotten at 12:27 and found now: the battery abort was visible in every deploy log since the morning (a `deploy exited code=0` line right after a cvagent PASS), and I read those logs at 15:08 for the generation number only.
- Better: deploy first, prove second. A one-line template fix with a scratch proof needed nothing else before its deploy.
- Still to improve: the scratch harness is a file under `~/.cache` and the recipe is a paragraph in the runbook. It would be a flake check (a VM test with a loopback listener), and that is worth a row once the display sensors change again.

## e) WHAT WE SHOULD IMPROVE

1. A battery that dies silently should be impossible: `post-deploy-check.sh` can trap `ERR` and print the line and the section it died in. The fixture test now pins the journal class; the trap would name every other class.
2. `deploy.sh` prints "Some smoke checks failed, review above" and exits 0 when the battery dies midway; a battery that did not reach its summary is a different outcome from one that found a failure.
3. The scratch-instance proof of Home Assistant templates as a repeatable derivation.

## f) Next

- At the next deploy: read the log for `=== §29` and the summary line (b1).
- The battery by hand found four FAILs that are not this task's: `cvagent scan` (the nightly has not converged since 2026-12-14 07:48), `llama-chat router` (a model loaded at rest), `Desktop` (polkit agent slot unowned), `Service Sanity` (`nix-optimise.service` 1601 journal lines per minute). The first is in the library as a watch row; the other three belong to the sessions that own those units.

## g) Questions I cannot answer myself

1. **May the sampler write to the monitor?** Everything so far is a read. The two writes worth having are brightness (`0x10`) and standby (`0xD6`, against 24.7 W of standby draw). Yes or no.
2. **Should the television be paired with Home Assistant?** It needs a prompt accepted on its screen, and it has been off the network since yesterday morning.
3. **Which firmware version does the television report, and is "Check for updates" visible in its menu?** LG's list of files needs the owner's browser.

## Evidence and leftovers

- Scratch proof: `~/.cache/lg-monitor/proof/harness.out` (runs of 16:52, 17:49 control, 19:45), harness `~/.cache/lg-monitor/proof/scratch-harness.py`.
- Negative tests: `~/.cache/lg-monitor/proof/negtests-cases.log` (27 verdicts).
- Battery by hand: `~/.cache/lg-monitor/live/battery-040454.log`; check builds `~/.cache/lg-monitor/live/checks-build.log`.
- Sources: `~/.cache/lg-monitor/sources/` (LG pages, ddcutil issue 419).
- Deploy logs named above under `/var/log/systemnix-deploys/`.

## Amendment 2026-12-16 16:30

- The battery repair is proven inside two real deploys of this day (10:05 and 14:13: §29 with four PASS, then the summary line). See b) 1 of the [08:30 report](./2026-12-16_08-30_lg-displays-full-status-work-committed-live-fix-verified-guarded-battery-waits-for-a-real-deploy-two-test-leftovers-removed-status-self-review.md).
- Section g) 1 read the 24.7 W as the monitor's draw while it idles. The plug's recorder says otherwise: the monitor's standby reads 0.0 W, and the 24.7 W were a picture at brightness 30 all night. A DDC/CI standby write has no saving behind it. The dashboard's card carries the correction; the data is in the amendment of the 08:30 report.- Later the same day the owner said yes to pairing the television and then ruled that it gets no network connection at all: the integration prepared in between (`bf4c28ebe`) is removed again, never deployed. The dashboard's second card says so.
