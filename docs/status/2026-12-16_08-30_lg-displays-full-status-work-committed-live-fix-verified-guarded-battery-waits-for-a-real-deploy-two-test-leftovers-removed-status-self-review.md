# LG displays, full status: everything of the task is committed and the live fix is verified from the instance itself; the repaired post-deploy battery still waits for a real deploy; two leftovers of my own tests found on the live unit and removed; status and self-review

**Date:** 2026-12-16 08:30 CET (written until 08:55)
**Session:** the LG display task, fourth report. Earlier: [03:12](./2026-12-15_03-12_lg-display-telemetry-live-since-gen-1055-crash-looping-on-watchdog-ddc-blind-i2c-nodes-unlabelled-firmware-no-agent-path-status-self-review.md), [12:27](./2026-12-15_12-27_lg-displays-watchdog-and-ddc-fixed-live-gen-1056-monitor-state-template-error-live-firmware-settled-by-research-status-self-review.md), [05:10](./2026-12-16_05-10_lg-displays-monitor-state-live-template-proven-post-deploy-battery-repaired-section-29-firmware-with-sources-status-self-review.md) (its [HTML dashboard](./2026-12-16_05-10_lg-displays-monitor-state-live-template-proven-post-deploy-battery-repaired-section-29-firmware-with-sources.html)).
**HEAD at report time:** `70f90f290` (08:45:04)
**Live system:** generation 1061 (profile `system-1061-link` = `/run/current-system`), boot `fcff6e77`, up 82.5 h. No deploy has switched since 2026-12-15 23:16: every attempt from 02:48 to 08:28 of 2026-12-16 was refused or blocked. This session started none.
**Instruction being reported on:** "READ, UNDERSTAND, RESEARCH, REFLECT. Break this down into multiple actionable steps. Think about them again. Execute and Verify them one step at the time. Repeat until done. Keep going until everything works and you think you did a great job!"

## Scope line: what this report verified, and what it did not

**Verified here (command and output, read at the time given):**

| Claim | How it was read |
| --- | --- |
| Monitor state renders on the live instance | `GET /api/states/sensor.monitor_state` at 04:53, 05:27 and 08:31:20 on 2026-12-16: `showing`; `monitor_power_mode` `on`, `tv_state` `absent` |
| The instance renders without a template error | `journalctl -u home-assistant --since '2026-12-15 22:14:51'` piped to `grep -c -E 'No test named\|Template(Error\|RuntimeError\|VariableError)\|Error rendering'`: 0 at 04:53, 05:27 and 08:31. The same grep over the whole boot: 11 `No test named 'startswith'` lines, the first at 2026-12-15 04:04:45, the last at 17:55:45 |
| How long the defect was live | `git log -S'is startswith("DisplayPort")'`: the line entered the tree in `aeaf54a75` (2026-12-14 23:06, the feature's first generation 1055) and left in `f78259005` (2026-12-15 15:35); live until generation 1061 switched at 23:16. About 24 hours |
| Every deliverable is in HEAD | `git log -1 --format=%h -- <file>` for 18 files (revisions in section a); `git status --short` at 08:31 lists no file of this task as dirty (its 13 entries belong to other sessions: a cursor theme, a lock wave, `FEATURES.md`, `README.md`) |
| The sampler unit is the deployed one alone | After this morning's cleanup: `systemctl cat display-telemetry.service` names one unit file (`/etc/systemd/system/display-telemetry.service`); `systemctl show`: `NotifyAccess=all`, `WatchdogUSec=2min`, `NeedDaemonReload=no`, `ActiveState=active`, `NRestarts=0`, running since 2026-12-15 08:57:59 |
| The repaired battery reaches its summary | The whole battery run by hand at 04:07 from the shared tree (`~/.cache/lg-monitor/live/battery-040454.log`): `FAIL cvagent scan - no 'done: scanned=' line in 26h` prints, then §25 to §29, then `PASS: 227 FAIL: 4 SKIP: 5 WARN: 16`, exit 3 |
| §29 alone on the live system | `./scripts/post-deploy-check.sh --section-29-only` at 04:0x: 4 PASS (unit active, sample 10 s old, DDC/CI answers with 21 readings, no template error since 22:14:51) |
| Both new flake checks build in the nix sandbox | `nix build .#checks.x86_64-linux.post-deploy-journal-reads-selftest .#checks.x86_64-linux.post-deploy-display-telemetry-selftest --no-link --print-out-paths -L`: exit 0 at 04:5x, both outputs valid (`~/.cache/lg-monitor/live/checks-build.log`) |
| The fixture tests do not depend on the host | Both run with a `systemctl` stub that exits 1 first on `PATH`: "all expectations held" (10 captures; 14 cases) |
| The HTML dashboard is whole | `splice-report.sh --lint-report`: exit 0; `check-report-citations.sh`: 1 of 1 citations resolved; `html.parser`: no unbalanced tag; 4 local link targets exist; render in headless Helium viewed at 05:5x (links amber, tables, cards, footer) |
| The sampler has no monitoring between deploys | `grep -r -l -i 'display-telemetry\|display_telemetry\|monitor_state' modules/ lib/ platforms/ systems/`: four files, the sampler's two modules, `home-assistant.nix` and the import; nothing of Gatus, SigNoz or a textfile collector |
| Deploys since midnight | `/var/log/systemnix-deploys/2026-12-16_{02-48-43,04-40-13,06-45-24,08-25-51,08-27-21,08-28-04}.log`: `deploy exited code=1` (storm gates; a toplevel dry-run that failed on the keepassxc unit; rc 102, tree moved), and three times `code=12` in 3 to 4 s; none reaches a battery section |

**Not verified here:** the repaired battery inside a real `deploy.sh` run (no deploy passed the gates; proven by the hand run only); anything on the television (off the network since 2026-12-15 04:24); LG's firmware list (browser session); the monitor's exact model and its OSD against the LG code names; the todo gate's verdict on the two rows filed at 08:45 (the gate ran green at 08:45 with the rows in the working tree; their commit follows by the daemon); a `git status` taken after this file was written.

## a) FULLY DONE

1. **The template defect is fixed and live.** The `displayStateOf` template in `modules/nixos/services/home-assistant.nix` (`.startswith("DisplayPort")` instead of `is startswith(...)`, `f78259005`). Live in generation 1061 since 2026-12-15 23:16; read from the instance at 04:53, 05:27 and 08:31.
2. **The proof sees the defect.** A scratch instance of the deployed `hass` on the loopback interface: 9 of 9 samples render as expected on the fixed templates (19:45), and the template with `is startswith` fails the same harness on the two samples in which the monitor shows a picture (17:49). `~/.cache/lg-monitor/proof/harness.out`, `harness-control.out`.
3. **The templates are total.** An empty sample no longer raises (`default(0)` before `float(0)` in the telemetry sensor); 0 error lines from the first second of the 19:45 run; live since 1061 (`/etc/home-assistant/configuration.yaml` carries both).
4. **Two eval assertions with negative legs that pass.** `filter-as-jinja-test` and `sampler-notify-access-dropped` in `scripts/negative-test-lints.sh` (`d1348dbce`); the module assertions in `home-assistant.nix` and `modules/nixos/services/display-telemetry.nix` (`68243c46b`). Group result on `69368adbc` plus the patches: 26 passed, 1 failed (another session's `cast` leg, which that session had already re-pointed).
5. **Post-deploy §29.** `scripts/lib/display-telemetry-probe.sh` (`9362f1f7a`), the section and `--section-29-only` in `scripts/post-deploy-check.sh`, the fixture test `scripts/test-post-deploy-display-telemetry.sh` (`2439f225b`: 14 cases, wiring pins, a mutation leg with its control), the flake check in `flake/parts/checks/selftests.nix` (`f0ab9062a`). Live: 4 PASS at 04:0x.
6. **The battery abort is fixed and pinned.** Three guarded journal reads (`bb36430e5`), `scripts/test-post-deploy-journal-reads.sh` (`dc0cdb7a7`: the exit-1 trap with a stub `journalctl`, the guard on all 10 journal captures of the battery and its libs, a mutation leg), the flake check `post-deploy-journal-reads-selftest`. Proven on the live system by the hand run through to the summary.
7. **The research is written with sources and labels.** `docs/research/2026-12-15_lg-displays-firmware-and-telemetry.md` (`919ef25e8`) and its row in `docs/research/README.md` (`ad95023ba`). Read first hand among them this session: the two LG product pages and the 32UL500-W support page, cweiske.de, ddcutil issue 419, factory-reset.com, webosbrew's rooting page (re-read 2026-12-16). The monitor has no firmware to install; the hotel-mode statements of the first report are lore without a citable source.
8. **The runbook** `docs/services/display-telemetry.md` (`450d67ae0`): the LG codes with what this monitor reads, the firmware answer, the sensors and their seven states, how a template is proven, watchdog and udev facts, §29, five traps.
9. **The shared documents.** `CHANGELOG.md` (`308504924`); `AGENTS.md` (the post-deploy row names §29; a Session Discipline bullet on the exit-1 journal read and the unpinned fixture; in HEAD, verified by marker); `docs/DOMAIN_LANGUAGE.md` (four terms, `f876a4c8d`); `docs/agents/systemd.md` (the `NotifyAccess` section, `e24fba5e0`); `docs/services/home-assistant.md` (the pointer to the display sensors, `f876a4c8d`); `docs/status/README.md` (the 05:10 entry, `864347b89`); a dated superseded-banner on the 12:27 report.
10. **The reports.** The 05:10 Markdown report (`61702cfbe`) and the HTML dashboard (`3cc4b94c0`): lint 0, citations 1 of 1, parsed, rendered and viewed. One stylesheet rule added to that file and named in its footer: the shell of the report kit styles no link colour, and the browser default is unreadable on its dark ground.
11. **The todo library.** `docs/todo/desktop.md`: two `[decision]` rows (DDC/CI writes; pairing the television and its firmware version, `3b73c327e`) and, filed at 08:45 for this report, a `[ready]` row (the sampler has no monitoring between deploys) and a `[blocked:deploy]` row (read the next real deploy's log for §29). `docs/todo/services.md`: one `[watch]` row (the cvagent scan, `690c41e2e`). No queue row was minted.
12. **Cleanup.** Three worktrees removed (`git worktree remove --force`, 77 other sessions' worktrees untouched); the scratch Home Assistant directories, the rendered configs, the captured unit environment and the browser profile trashed (4 of those files held a token or a secret); and this morning the two leftovers of my own tests on the live system: the runtime drop-in `/run/systemd/system/display-telemetry.service.d/90-notify-access.conf` (written 2026-12-15 04:45 to stop the watchdog kill loop before a deploy could) and the root-owned test directory `/run/lg-monitor-test`, both moved to `~/.cache/lg-monitor/leftovers/`, then `systemctl daemon-reload` and the unit read back (the table above). The unit was not restarted.

## b) PARTIALLY DONE

1. **The repaired battery in a real deploy.** Works: the hand run reaches §29 and the summary. Open: the same from `deploy.sh`. Blocker: no deploy passed the gates between 02:48 and 08:28 (storm gates at io PSI 59 to 87 % and guard trips; a toplevel dry-run that failed on another session's keepassxc unit; a tree that moved mid-eval; three entry refusals with exit 12). Effort: S, once a deploy switches; then one grep and a dated note on the 05:10 report.
2. **A pointer in `docs/agents/desktop.md`.** Owed: three sentences (the i2c bus is relabelled in the sampler's activation, `ddcutil` works for the user without a group change, `/dev/i2c-10` is `crw-rw----+` with an ACL). Not written: the file was being edited by another session each time I looked (23 lines of theirs pending at 08:31). Effort: S.
3. **The evidence cache.** `~/.cache/lg-monitor` is 164 MB in 88 entries. Kept on purpose: `proof/`, `live/`, `sources/`, `leftovers/`, `capabilities.txt`, `getvcp-all.txt`. Not yet sorted: `run-*.txt`, `eval-*.json`, the build logs, the pre-edit backups. Effort: S, at the close of the task.

## c) NOT STARTED

1. **DDC/CI writes to the monitor** (brightness, standby). Not started because nothing may be written without the owner's word; a library row holds the question.
2. **The television: pairing, firmware version, "Check for updates".** Not started: it is off the network and pairing needs a prompt accepted on its screen.
3. **The monitor's exact model and its OSD against the LG code names.** Not started: needs a hand at the monitor.
4. **A build-time render of every Home Assistant template.** A design, not a leftover of this task: section e) 1.

## d) TOTALLY FUCKED UP

1. **`monitor_state` read `unknown` for about 24 hours, and two reports called their generations good.** The line entered with the feature (`aeaf54a75`, 2026-12-14 23:06) and was live in generations 1055 to 1060. Severity: one sensor wrong, and `monitor_hours_showing_today` of 2026-12-15 is short because of it. Root cause: a filter written as a Jinja test; no step renders a template before deploy, and the instance logs the error where no check read it. Fixed (`f78259005`), proven, guarded by an assertion. Left behind: the hours of 2026-12-15 in the recorder are wrong and stay wrong.
2. **The post-deploy battery lost its last five sections after six deploys.** From the 08:45 deploy of 2026-12-15 to the 23:05 one, §25 to §28 (among them the kdump capture contract, the infra health bridge, Parca) and the summary were never reached, while deploy.sh printed `deploy exited code=0`. Severity: high as a class: every "deployed and checked" of that day is "deployed". Root cause: an unguarded `$(journalctl … --grep …)` capture under `set -euo pipefail`; `journalctl --grep` exits 1 on no match. Fixed in tree (`bb36430e5`) and proven by a hand run; a real deploy is still owed.
3. **I left a hand-made drop-in on a live unit for 28 hours.** `/run/systemd/system/display-telemetry.service.d/90-notify-access.conf` was the runtime repair of 2026-12-15 04:45; it stayed after the deploy that made it redundant, so for a day the live unit was "the deployed unit plus my override", and a deploy that had dropped `NotifyAccess` would have looked fine until a reboot. Found this morning by a premise check for this report, not by a cleanup step. Severity: low (the setting it carried is the one the deployed unit has); removed, unit read back. Second leftover of the same tests: `/run/lg-monitor-test`, root-owned, with test samples.
4. **The nightly cvagent scan has not converged since 2026-12-14 07:48:51.** Its run of 2026-12-15 05:54:31 to 06:31:55 ended with `ExecMainStatus=1` and no `done:` line. Severity: medium, for the CV domain; its FAIL was written on 2026-11-17 (`ad5b3660a`) and never printed while the battery died in front of it. Row filed (watch). Not investigated by me.
5. **Three more FAILs of the battery by hand, not this task's:** `llama-chat router` (a model loaded at rest; the queue's NOW block names the idle-check fix as waiting on a deploy), `Desktop` (polkit agent slot unowned; the Helium passkeys session's area), `Service Sanity` (`nix-optimise.service` at 1601 journal lines per minute; I found no row for it). Not touched.
6. **No deploy has switched for nine hours.** Since 23:16 on 2026-12-15 every attempt was refused: the storm, an invalid unit of another session, a tree that moved. Several sessions' fixes wait on it. Not forced by me; the gates are right to refuse at io PSI 87 %.
7. **The report kit's shells style no link colour.** Every link in a dark report of that kit is the browser's default blue on a near-black ground, in mine of 12:27 as in this one until I added one rule. Severity: low, but it is in every report of the series. Mitigation here: the rule and a line in the footer. The real fix belongs to the kit (two templates).

## Self-review: what I forgot, what I could have done better, what I can still improve

**What I forgot**
- The `/run` drop-in and the test directory: I made a runtime repair, deployed the real fix, and never came back for the repair. It took a premise check 28 hours later to find it.
- The pointer for `docs/agents/desktop.md`, planned at 12:27 and still owed.
- That a deploy log is evidence for more than the number I open it for: the battery abort sat in six logs I had read.
- That a date I have not looked up is a guess: "the verdict was written on 2026-11-10" went into a library row and was wrong (`git log -S` says 2026-11-17); caught one minute later, before its commit.

**What I could have done better**
- Deploy first, then prove and harden. The fix was one line at 15:35; the sensor stayed wrong until another session's deploy at 23:16.
- Run each new battery section against the live system and build its check in the sandbox before calling it done; both errors of §29 were invisible to reading.
- Keep sessions short: three ended by running too long, polling under the storm one command at a time.

**What I can still improve**
- A build-time render of the templates, so the next `is startswith` cannot ship (e1).
- Monitoring for the sampler between deploys (f3).
- The owed pointer (b2) and the cache (b3).

## e) WHAT WE SHOULD IMPROVE

1. **Render every Home Assistant template at build time.** Impact: two defects of this task were render errors that every structural check passed. Fix: a check that loads `configuration.yaml` with `python3Packages.jinja2` and renders each template against an empty and a typical state; anything that raises fails the build.
2. **A battery that dies must say so.** Impact: six deploys reported `code=0` without a summary. Fix: an `ERR` trap in `post-deploy-check.sh` that prints the line and the section it died in, and a deploy.sh exit that differs when the battery ended before its summary line.
3. **`unit_enabled` should fall back to the unit file.** Impact: it answers no for a service pulled by a target's `Wants=` (Home Assistant); one call site already double-guards with `test -e`, §29 gates on the load state. Fix: make that the helper's own behaviour.
4. **A runtime repair needs its removal row at creation time.** Impact: d3. Fix: the row in the same command that writes the drop-in.
5. **The report kit needs a link colour.** Fix in `html-report-kit`: `main a { color: var(--accent) }` in both templates.
6. **The scratch proof of a Home Assistant config as a derivation.** Impact: today it is a Python file under `~/.cache` and a paragraph of recipe.
7. **`AGENTS.md` is past what a session can hold.** Its Project Context arrives truncated in this very session. Fix: move Session Discipline bullets that have a domain home into `docs/agents/*.md` and leave one line behind.
8. **A fixture test is "done" only after it ran with its live reads failing** (a `systemctl` stub that exits 1) and its check was built in the sandbox.

## f) Next, ranked by impact (with where each one lives)

| # | Task | Impact | Effort | Category | Lives where |
| --- | --- | --- | --- | --- | --- |
| 1 | After the next deploy that switches: read its log for `=== §29 Display telemetry ===` and the `PASS: N FAIL: M …` line after §24; annotate the 05:10 report | Critical | S | Verification | harvested: `docs/todo/desktop.md`, `[blocked:deploy]` row |
| 2 | Find why the nightly cvagent scan has not converged since 2026-12-14 07:48, or correct its 26 h window | High | M | Bug | harvested: `docs/todo/services.md`, `[watch]` row (queue twin owed) |
| 3 | Monitor the sampler between deploys: the age of its sample as a gauge with a rule, or a Gatus check | High | S | Feature | harvested: `docs/todo/desktop.md`, `[ready]` row (queue twin owed) |
| 4 | Render every Home Assistant template at build time | High | M | Quality | not harvested: a design (e1); ROADMAP material until ruled |
| 5 | Decide on DDC/CI writes to the monitor (brightness, standby) | High | S | Decision | harvested: `docs/todo/desktop.md`, `[decision]` row; owner |
| 6 | Pair the television and read its firmware version | High | M | Feature | harvested: `docs/todo/desktop.md`, `[decision]` row; owner |
| 7 | `ERR` trap in the post-deploy battery; a deploy.sh exit for an incomplete battery | Medium | S | Quality | not harvested (e2); the same design work as 4 |
| 8 | `unit_enabled`: fall back to the unit file | Medium | S | Quality | not harvested (e3) |
| 9 | A removal row for every runtime drop-in, written when the drop-in is | Medium | S | Process | not harvested (e4); AGENTS.md material |
| 10 | `llama-chat router`: a model loaded at rest (battery FAIL 04:07) | Medium | M | Bug | existing: the queue's NOW block, llama idle-check fix; that session's unit |
| 11 | `Desktop`: polkit agent slot unowned (battery FAIL 04:07) | Medium | M | Bug | existing: the Helium passkeys session's reports of 2026-12-16 03:2x |
| 12 | `Service Sanity`: `nix-optimise.service` at 1601 journal lines a minute (battery FAIL 04:07) | Medium | M | Bug | no row found by grep; for the stability domain, not filed by me |
| 13 | The report kit's link colour, in both templates | Medium | S | Quality | other repository (SKILLS); told the owner here |
| 14 | The pointer in `docs/agents/desktop.md` (b2) | Medium | S | Documentation | owed by me in this task |
| 15 | The scratch proof as a derivation or a VM test | Medium | L | Quality | not harvested (e6) |
| 16 | Move Session Discipline bullets with a domain home out of `AGENTS.md` | Medium | M | Documentation | not harvested (e7) |
| 17 | `docs/services/home-assistant.md` carries its "Health" section twice | Low | S | Documentation | not filed by me; the Home Assistant session's file |
| 18 | After a week of plug readings: compare hours showing and standby draw with the estimate of the 2026-12-11 note | Low | S | Measurement | covered by that note's refresh trigger |
| 19 | If 5 is a yes: put the monitor to standby when the desk is idle, and prove each write once | Low | M | Feature | depends on 5 |
| 20 | Name the monitor's model (service menu or the sticker) and compare its OSD with the LG code names | Low | S | Research | depends on the owner at the desk |
| 21 | Sort `~/.cache/lg-monitor` (b3) | Low | S | Cleanup | mine, at the close of the task |
| 22 | A deploy that gets past the gates, for everything that waits on one | High | S | Operation | not mine to force; the gates were right six times |

Twenty-two items, not fifty: the rest of what I could list would be padding.

## g) Questions I cannot answer myself

1. **May the sampler write to the monitor?** Brightness (`0x10`) and standby (`0xD6`, against 24.7 W of standby draw over ten idle hours). I have kept every read of this task free of writes, because an input switch over DDC/CI is what stopped an LG monitor of the same family answering (ddcutil issue 419). Yes or no?
2. **The television: should it be paired with Home Assistant, and what does its menu say?** Pairing needs a prompt accepted on its screen, and LG's list of firmware files needs your browser. Which firmware version does it report, and is "Check for updates" visible under General, About This TV?
3. **Who deploys, when the box calms?** Everything pending in the tree, mine included, waits for one deploy that passes the gates. Shall I run `nix run .#deploy` myself when they allow it and read its log for §29, or do you leave deploys to the sessions that own the other pending changes?

## Evidence and leftovers

- Battery by hand: `~/.cache/lg-monitor/live/battery-040454.log`; check builds: `~/.cache/lg-monitor/live/checks-build.log`; todo gate: `~/.cache/lg-monitor/live/todo-gate-0850.log`.
- Scratch proof: `~/.cache/lg-monitor/proof/harness.out`, `harness-control.out`, `negtests-cases.log`.
- The two removed leftovers: `~/.cache/lg-monitor/leftovers/90-notify-access.conf`, `leftovers/lg-monitor-test/`.
- Deploy logs named above under `/var/log/systemnix-deploys/`.
- Report dashboard: the 05:10 HTML file named in the header; its body fragment and render under `~/.cache/lg-monitor/report/`.

## Amendment 2026-12-16 16:30, after two more deploys and a reading of the plug's recorder

1. **b) 1 is closed: the repaired battery ran inside two real deploys.** `2026-12-16_10-05-43.log`: `=== §29 Display telemetry ===` with four PASS (sample 13 s old), then `PASS: 222 FAIL: 5 SKIP: 4 WARN: 18 STORM-SUSPECT: 2`, `deploy exited code=3` (the cvagent scan as the new failure against the baseline). `2026-12-16_14-13-25.log`: four PASS (sample 7 s old), then `PASS: 222 FAIL: 5 SKIP: 5 WARN: 17 STORM-SUSPECT: 2`, `code=0`. Live generation at 16:20: 1063. The library row is ticked.
2. **A premise of this report was wrong.** Sections d) and f) (item 19) and the 05:10 dashboard took the 24.7 W as what the monitor draws while idle, with a DDC/CI standby write as the saving. From the plug's recorder (`sensor.metered_plug_power`, Home Assistant's history API, read 15:30). Standby: 0.0 W from 2026-12-15 18:04:21 to 2026-12-16 02:42:00 while the sampler read the power mode `off`; at 02:42:00 the plug rose in six seconds and the monitor read `showing` at 02:42:13. Awake: 22.0 to 22.3 W at brightness 20 (02:47 to 03:12, 06:15 to 13:00), 24.6 to 24.9 W at brightness 30 (03:13 to 06:07), 43.5 W at brightness 100 (06:07 to 06:09). The nights of 2026-12-14 and 2026-12-15 read 24.3 to 25.2 W every hour: the monitor on, showing a picture. The phone (its battery power sensor exists since 2026-12-15 09:34) charged on that morning (08:34 to 11:00 UTC, hourly means +8.0, +4.7, +5.9 W) and discharging from 23:20 to 01:17 the following night (-0.13 to -0.64 W); the plug's idle windows are flat within 0.2 W, so no charge rides in them.
   Consequences: f) 19 is withdrawn; the DDC/CI question is about brightness alone (the library row is rewritten); a night of the monitor left on costs about 0.2 kWh.
3. **The television is prepared, not paired.** The owner said to go ahead. `services.home-assistant.displays.television.enable` (on for evo-x2) lists `webostv` among the integrations the unit loads (`bf4c28ebe`): `nix eval` of the configuration lists it, the unit's `PYTHONPATH` carries `aiowebostv`, and the build-time config check loads it as a config flow with `failures: []` (`~/.cache/lg-monitor/live/config-check-nixlog.txt`). Generation 1063 predates the change. What remains: one deploy; the television on and on the network (it did not answer on 192.168.1.10 at 15:2x); one pairing step in Home Assistant's interface and one prompt accepted on its screen. The library has a `[blocked:deploy]` row for it; the firmware-version question is its own `[decision]` row.
4. **Item 3 is out again: the owner keeps the television off every network (ruling of 2026-12-16, about 16:50).** The integration and its option are removed from the module and the host (15 lines, the exact reverse of `bf4c28ebe`; `nix eval` lists `default_config, shelly, energy, xiaomi_ble, cast, wyoming` again). Nothing of it was ever deployed. What remains possible without a network is the cable: the sampler's `tv_state` from the kernel's view of `DP-2`. An HDMI CEC path (power state, volume, input over the cable) would need an adapter: `ls /dev/cec*` is empty on this host while the television's link is down (`DP-2` `enabled: false` at 16:50), and whether one appears with the link up is unprobed. The library has one `[decision]` row for it; the pairing row and the firmware-version row are gone. The Home Assistant runbook, the glossary and the changelog carry the same correction.
5. **Probed with the television on (2026-12-18 06:10, `card1-DP-2` `connected`, `enabled`, `dpms On`; `sensor.tv_state` `showing`).** No CEC adapter: `ls /dev/cec*` and `/sys/class/cec/` empty. No DDC/CI: `ddcutil detect` reads the EDID on `/dev/i2c-11` (`LG TV SSCR2`, product code 0x0001, 2021) and ends in `DDC communication failed`. No network: no answer on port 3000, no entry in `/proc/net/arp`. The cable gives the model and the link state; everything else would need a USB CEC adapter.
