# Home Assistant: the config gate's blind spot is root-caused and rewritten (proven outside Nix, sitting in a worktree only). HA is still not deployed, the plug is still off the LAN, and the storm keeps the deploy gate shut. Status and self-review

**Written:** 2026-12-12 04:54 CET, on the owner's order (status report, then wait for instructions).
**Covers:** the Home Assistant session of 2026-12-11 (from the afternoon) to 2026-12-12 04:54 (two context windows; the first half is marked **remembered** wherever it is not re-derived here).

## Scope

**Verified here, in this window (02:24 to 04:54 on 2026-12-12), each by the command named:**

- Running system and deploy state: `readlink /run/current-system` = `…-nixos-system-evo-x2-27.05.20261206.f13cc22`, profile `system-1044-link` (02:24); newest deploy log `/var/log/systemnix-deploys/2026-12-12_00-10-48.log` (`ls -t`, 04:5x); no `bin/deploy` process at 04:5x (`pgrep -af 'deploy-loop|bin/deploy'`: only the sibling session's `deploy-loop2.sh`).
- Guard gate: `/var/lib/memory-emergency-guard/last-trip` decoded with `date -d @…`: 02:24:12, 04:15:39, 04:51:57 (`date` at 02:24, 04:21, 04:54). Load 100 to 229 and IO PSI `some avg10` 62 to 86 % all window (`uptime`, `/proc/pressure/io`).
- Why the gate was blind: read from the Home Assistant 2026.12.1 sources in the store env `/nix/store/fi6a7jc280vsxivms746jzkqv7l090av-python3-3.14.10-env/lib/python3.14/site-packages/homeassistant/` (`helpers/check_config.py` lines 100 to 319, `requirements.py` lines 104 to 341, `util/package.py` lines 56 to 117) and from the component manifests (`jq` over `components/<domain>/manifest.json`).
- The old gate's verdicts, outside Nix, with the derivation's own command (`~/.cache/home-assistant/gate2/run.sh`): pristine exit 0; `cycle: fortnightly` exit 0 (the phantom green, reproduced); `country: XX`, `unit_system: martian` and `input_number` max below min each exit 1 with the failure lines quoted in section b.
- The whole `default_config` dependency tree: 59 integrations, 10 unmet requirement entries, every package present at another version (`gate2/tree.py`).
- The rewritten gate, outside Nix: pristine exit 0 twice with byte-identical reports (`cmp`), all six named components validated, nine pins listed; three config mutations exit 1; a copy with the pin tolerance removed exits 1 with the "names this component" lines (`gate2/g-*.out`).
- Worktree state at report time: `git -C ~/.cache/home-assistant/wt2 status --short` = ` M modules/nixos/services/home-assistant.nix`, ` M scripts/negative-test-lints.sh` (detached at `6a9ffa8ac`); `nix-instantiate --parse` of the module rc 0; `bash -n scripts/negative-test-lints.sh` rc 0; the module's embedded script equals the standalone file (`extract.py` round trip, `cmp`).
- Master at report time: `grep -c present_at_any_version` = 0 in both files, so master still carries the old gate. Master's harness carries six legs of the `homeassistant` groups (lines 1834 to 1853, read at 05:24: four eval legs, the `invalid-config` build leg, the control); the other six sit in the worktree. HEAD moved on to `f3da9a8df` while this report was written (other sessions' daemon commits); the module's last change in master is `059ef59a6` (2026-12-12 02:56, `git log -3 -- <file>`).

**NOT verified here, and why:**

- Nothing of the rewrite was built or evaluated in Nix. The box ran at IO PSI 60 to 86 % for the whole window and every nix call of the evening took minutes or was refused; the standalone runner was the only affordable proof. "Proven outside Nix" is not "proven in the build".
- The negative-test group `homeassistant` was not re-run. Last real run: 2026-12-11 21:47 to 23:36, 8 passed, 3 failed (remembered from `neg-run2.log`, read again at 02:26).
- `http-in-yaml`, one of the three failing legs, is still unexplained. Its eval failed with no `error:` line in the output and the harness keeps nothing else.
- The plug was not read after 02:17. evo-x2's link to the plug's setup Wi-Fi lives only for 70 seconds per activation; whether the owner ran the join script since is unknown.
- The first half of the session (before 02:24) is reported from its own hand-over notes. Those notes were not re-derived here; each such claim is marked **remembered**.
- The Shelly integration against the real plug, the deployed unit, the vHost, Gatus and DNS: never deployed, so never verified.

**Commit this report describes:** `7d355aa7c` (`git rev-parse --short HEAD` at 04:54). The rewrite itself is not in it.

## The request, in one line

The owner wants Home Assistant to read a Shelly Plug M Gen3 that one of his two LG monitors hangs on, to know what running both monitors 24/7 costs against leaving one in auto-off. Price fixed by the owner at 1.10 PLN/kWh.

## Where it stands

| Part | State | Where |
| --- | --- | --- |
| Cost question | Answered | 25 W all year = 241 PLN. Monitor 20 PLN/month at the measured 24.7 W, 30 at 37 W. Both monitors about 139 PLN/month. TV 109 (SDR) or 130 (HDR) PLN/month. Tables delivered in chat and in `docs/research/2026-12-11_…md` (**remembered**) |
| HA module, vHost, Gatus checks, seeded HTTP settings store | In master, not deployed | `modules/nixos/services/home-assistant.nix` |
| Build-time config gate | Blind in master; rewrite proven outside Nix, in a worktree only | `~/.cache/home-assistant/wt2` |
| Negative tests for the module | 8 of 11 green on 2026-12-11; legs rewritten for 12, not re-run. Master carries the first six legs, the worktree all twelve | `scripts/negative-test-lints.sh` |
| Runbook, domain language, roadmap, features, changelog, todo rows | Written for the module as it was yesterday evening; the gate paragraphs now lag behind the rewrite | `docs/services/home-assistant.md` and five more files |
| Deploy | None since generation 1044. Guard trips every 20 to 60 minutes keep the gate shut | `/var/log/systemnix-deploys/` |
| Plug on the LAN Wi-Fi | Not done. Owner step: run the join script | `~/.cache/home-assistant/shelly-wifi-join.py` |
| Shelly integration in HA | Not started (needs the plug on the LAN and HA deployed) | |

## a) FULLY DONE

1. **The cost answer** (**remembered**, tables delivered in chat before 02:17): four live readings of 24.6 to 24.8 W behind the plug; 25 W for a year is 219 kWh and 241 PLN at 1.10 PLN/kWh. Source file: `docs/research/2026-12-11_…md` (cost section).
2. **The monitor is back on and stays on after a plug reboot** (**remembered**): the plug rebooted at 21:38:31 on 2026-12-11 with its relay OFF; switched ON at 21:44:25, power-on behaviour set to `on`. A session-log query showed the only relay command this session ever sent is that switch-ON.
3. **Root cause of the blind gate, from the source.** `helpers/check_config.py` asks `_get_integration` for every top-level key of `configuration.yaml`. One unmet package pin raises `RequirementsNotFound`, which lands as `Integration error: <domain> - Requirements for … not found` under "General Warnings", and the loop does `continue`: the component is never validated. The old gate read that warning, saw the package present at another version, and tolerated it. Tolerating the message meant tolerating the skip.
4. **Three failure classes mapped to real mutations** (outside Nix, this window). A `utility_meter` cycle of `fortnightly` is a warning keyed by the component. `country: XX` and `unit_system: martian` are collected errors; the NixOS option type stops `unit_system` before the gate, so `country` is the mutation to use. An unknown key in a template sensor is only logged.
5. **The old belief "default_config cannot be validated on this package" is false.** Its tree has 59 integrations here; the 10 unmet pins (pymicro-vad, cronsim, habluetooth, PyTurboJPEG twice, openai, file-read-backwards, matter-ble-proxy, SQLAlchemy, numpy) all have their package present at another version. Nothing in the tree is missing.
6. **The rewritten gate, proven outside Nix** (`gate2/check3.py`, the same text now inside the worktree's module):
   - a package present at any version counts as installed, which is what the unit itself does (`--skip-pip`);
   - every collected error and warning fails, every ERROR log record fails;
   - a component the YAML names that the check did not validate fails the build, so the skip can never be silent again;
   - the report lists the accepted pins under `version_skew` (nine on 2026.12.1).
   Pristine: exit 0, `components` = `default_config, homeassistant, input_number, lovelace, template, utility_meter`, twice with identical output. `fortnightly`: exit 1. `country: XX`: exit 1. Template typo: exit 1. Pin tolerance removed by a one-word change: exit 1 with `utility_meter: configuration.yaml names this component and the config check did not validate it`.
7. **Worktree updated and syntactically whole** (`~/.cache/home-assistant/wt2`, detached at `6a9ffa8ac`, uncommitted): the module carries the new script (round trip proven) and a corrected header bullet; the harness carries four build legs with class-specific markers (`logged-rejection`, `component-warning`, `collected-error`, new `named-unvalidated`); `nix-instantiate --parse` rc 0, `bash -n` rc 0.
8. **A standalone runner for the gate** (`~/.cache/home-assistant/gate2/run.sh`): the configCheck derivation's own command, 15 seconds per run. It is the tool this work was missing all evening.

## b) PARTIALLY DONE

| Item | What works now | What is missing | Blocker | Effort left |
| --- | --- | --- | --- | --- |
| Hardened gate | Proven outside Nix | Built in Nix from the worktree; the pristine control must print the same report in a real build | Time on a box at IO PSI 60 to 86 % | S when calm |
| Negative tests | 8 of 11 passed yesterday; the 3 failures are root-caused | All 12 legs re-run green; `http-in-yaml` still unexplained | Same | M |
| Port to master | Worktree files ready | Module mirrored by edit; harness hunks ported by edit without touching another session's llama-chat lines; `nix fmt`; control rebuilt from master | Waits on the two rows above | S |
| `configCheck` option description in the module | Found | Text still says the gate "accepts a package at another version" (the old behaviour); rewrite in the worktree's module | None | S |
| Docs | Runbook, changelog, features, roadmap, domain language, todo rows exist | The runbook's gate rows (the "blind spot" row names `default_config` as the only one), the changelog line "Negative legs: … group `homeassistant`" (master's harness carries six of the twelve legs: four eval legs, `invalid-config` and the control, lines 1834 to 1853), and every "deploy pending" wording | Waits on the port and the deploy | S |
| Deploy of HA | Module in master | One switch past the guard gate; then live verification (unit, listener `127.0.0.1:8117` only, `https://hass.home.lan`, journal clean, still on 8117 after six minutes, Gatus, DNS) | Guard trips at 02:24, 04:15, 04:51; each shuts the gate for 60 minutes | S when calm |
| Plug on LAN Wi-Fi | Join script written and compiled; static address chosen (`192.168.1.153`) | The owner runs `python3 ~/.cache/home-assistant/shelly-wifi-join.py` while evo-x2 sits on the plug's setup Wi-Fi; `cfg_rev` must rise above 7; then delete the NM profile | Owner step; router admin page unreachable | S, owner |
| Shelly integration | Module ships the `shelly` component | Add the plug by `192.168.1.153` in the UI; confirm the three utility meters and the six cost sensors get values | Needs the two rows above | S |

## c) NOT STARTED

1. **Shelly integration against the real plug** (blocked: plug off the LAN, HA undeployed).
2. **Energy dashboard**: the plug's energy entity registered in Home Assistant's Energy configuration (UI step; blocked as above).
3. **Onboarding** of the owner at `https://hass.home.lan` (blocked: deploy).
4. **Live verification list** (blocked: deploy).
5. **History of cost over months** (recorder long-term statistics, or a SigNoz panel): not discussed with the owner; the daily and monthly utility meters cover the first need once running.
6. **The router's admin page**: `192.168.1.1` drops ports 80 and 443 from evo-x2 and from the Pi (**remembered**). Not pursued further; only needed if the plug still fails with the right password.

## d) TOTALLY FUCKED UP

1. **HA is not deployed after a full evening.** Severity: the owner's request has no running service yet. Cause: an IO storm of load 100 to 229 with guard trips every 20 to 60 minutes, fed by other sessions (three heavy nix builds, a llama-chat negative-test harness, a `pre-deploy-check --section-11-only`, and the pim-sync session's deploy loop, seen with `pgrep` at 02:24). Every trip shuts deploys for 60 minutes. Mitigation: none found; waiting is the only path, and I must not force (`DEPLOY_FORCE_PRESSURE=2` is banned).
2. **The gate in master is green on a config Home Assistant would reject.** Severity: medium; it is a pre-deploy gate, and the config it ships today is valid. But a typo in the `utility_meter` block would reach the unit and switch the meters off. Cause: section a, item 3. Mitigation: the rewrite, staged, unported.
3. **The plug is off the LAN since 2026-12-11 and HA will not see it until the owner runs the script.** The owner saved the Wi-Fi password five times in the plug's web page and not one save reached the plug (**remembered**: `cfg_rev` stayed at 5 through all five, while a direct `WiFi.SetConfig` moves it). The plug's setup network drops every eleven seconds while it retries the router, and the page's WebSocket save is lost in that gap.
4. **The owner's monitor went dark for six minutes** (21:38 to 21:44 on 2026-12-11) when the plug rebooted and its relay came up OFF. Cause of the reboot: undetermined (`reset_reason` 4). Mitigation in place: power-on behaviour is `on`.
5. **`http-in-yaml` failed with no output and no exit code on record.** The harness prints only lines containing `error:` when a marker is absent, so an empty output and a signal death look the same. The guard does not kill processes (read from its journal: IO-PAUSE is SIGSTOP, plus stopping configured churn units), so a guard kill is ruled out; an OOM kill is not (`MemAvailable` was 4.4 % at 22:46). Undiagnosed.
6. **Two hour-and-a-half for what is a 15-second experiment.** One tool call that only printed three script files returned at 04:12, about 1 h 45 min after the call before it. Slow is the box's doing; choosing to keep working through it instead of building the cheap standalone runner first is mine.
7. **A deploy log that contradicts itself** (**remembered**, `2026-12-12_00-10-48.log`): "✗ nixosConfigurations.evo-x2 evaluation failed" and "deploy exited code=0 after 73s". A caller that trusts the exit code reads a failed deploy as a success. Not mine to fix in this session; worth a row.
8. **The docs in master describe a gate that master will not have for long.** The runbook, the changelog and the features row were written for yesterday's module. They are true of master today and false of the worktree. They go stale the moment the rewrite is ported unless both land together.

## What did I forget, what could I have done better, what can I still improve

**Forgot**

- The plug. I did not read it once between 02:17 and 04:54, so I cannot say whether the owner ran the join script. The owner's question "did you turn my monitor off" deserved a standing check, not a one-time answer.
- The `configCheck` option's description. I found it at the end, by grep, still describing the old gate.
- `nix fmt` on the worktree's module after writing a 164-line script into it. Not run.
- The owner's router question is still open and unanswered ("what does our router want?"). I asked which address he uses and moved on.

**Could have done better**

- I inherited the statement "unlocking `default_config` would turn the pristine gate red" and designed around it for an hour, with a blind-spot list and a manifest walk, before measuring it. The measurement took 15 seconds and showed the opposite. A constraint I did not measure should not shape a design.
- Every earlier experiment went through `nix build` under a storm. The gate is a Python script with a fixed PYTHONPATH; it did not need Nix to be understood.
- I did not capture the `http-in-yaml` output when it was fresh. One `echo "$status"; head "$out"` in the harness would have settled it.
- Five slips in a row on small things this window: a jq filter against the wrong JSON shape (five attempts), two wrong import paths, a broken heredoc whose edits silently did not apply, and a write-back that used the wrong source file and wrote the old script back (caught by the round-trip comparison, redone). The round trip is the reason the last one is a note and not a loss.
- `harness.diff` said master's harness and the worktree's differ by seven hunks, three from another session. I read master's side only at 05:24, while writing this report: six legs there, twelve in the worktree.
- The report you are reading said two lines further up that master's harness lacks the group. It does not; the lines above are the corrected ones. Caught by one `grep` I should have run before writing.

**Can still improve**

- Make the harness print the exit code and the first lines of any output when a marker is absent (item d5).
- Let the harness keep the workdir (`KEEP=1`) on every run of mine.
- Keep one standing probe of the plug in every status answer from now on.

## e) WHAT WE SHOULD IMPROVE

| What is suboptimal | Impact | Fix |
| --- | --- | --- |
| The harness throws away the evidence of an "EVAL accident" | One failing leg is undiagnosable a day later | In `eval_case` and `build_case`, print the exit status and `head -5` of the output whenever the marker is absent |
| A gate that tolerates a message instead of changing the condition that produces it | Phantom green | The rewrite: change what the check sees, and fail on anything named but not validated. Pattern worth applying to the other "tolerated warning" gates in `modules/nixos/services/*-audit.nix` (not audited here) |
| Verifying a gate only through `nix build` on a stormy box | Hours per experiment | Standalone runners under `~/.cache/<topic>/` first, Nix for the final proof |
| A status report's follow-ups that exist only in chat | Lost on the next context cut | This file plus the library row in `docs/todo/services.md` |
| Deploy exit code 0 on an evaluation that failed (**remembered**) | A caller trusts a false success | Row in `docs/todo/pipeline.md`: make `deploy.sh` exit non-zero when its own eval step printed the failure line |

## f) Next things to get done

The first eight finish the owner's request. The rest are the longer list the owner asked for; past item 14 they are fuel, not commitments.

| # | Task | Impact | Effort | Category |
| --- | --- | --- | --- | --- |
| 1 | Build the rewritten gate in Nix from the worktree (`nix build --no-link -L '.#nixosConfigurations.evo-x2.config.services.home-assistant.configCheck'`); the report must list all six components and `failures: []` | Critical | S | Quality |
| 2 | Reproduce `http-in-yaml` by hand on a copy of the worktree's tree, output and exit code captured to a file | Critical | S | Bug |
| 3 | Fix the harness's marker-absent branch to print the exit code and the head of the output | High | S | Quality |
| 4 | Run `CASES=homeassistant,homeassistant-control` in the worktree until 12 of 12 pass | Critical | M | Quality |
| 5 | Rewrite the `configCheck` option description in the worktree's module | Medium | S | Documentation |
| 6 | Mirror the module into master by edit (master and worktree identical, `cmp` proves it) | Critical | S | Feature |
| 7 | Port the harness hunks into master by edit (the worktree's two build controls, `http-in-yaml` and the four build legs replace master's `invalid-config` leg), leaving the other session's llama-chat lines alone; `bash -n`; `nix fmt -- modules/nixos/services/home-assistant.nix scripts/negative-test-lints.sh` | Critical | S | Quality |
| 8 | Deploy (`nix run .#deploy`) in the first 60-minute window without a guard trip; check `last-trip`, the deploy processes and the newest deploy log first | Critical | S | Feature |
| 9 | Verify live after the switch: unit active, listener `127.0.0.1:8117` only (`ss -ltnp`), `/` 200, `/auth/providers` 400 on loopback and through `https://hass.home.lan` (`~/.cache/home-assistant/plain.py`), no "Setup failed", "Invalid config" or "Pending HTTP config" in the journal, still on 8117 after six minutes, Gatus checks present, `dig hass.home.lan` | Critical | S | Bug |
| 10 | Confirm in the journal that `utility_meter` set up with cronsim 2.9 (the gate now validates the block; the runtime is the other half) and that `sensor.metered_plug_energy_hourly`, `_daily`, `_monthly` exist | High | S | Bug |
| 11 | Owner: run `python3 ~/.cache/home-assistant/shelly-wifi-join.py` (hidden prompt); agent: watch `192.168.1.153` and `cfg_rev` above 7 | Critical | S | Feature |
| 12 | After the join: `sudo nmcli connection delete shelly-plug-setup`; close the todo row; verify the plug answers at `http://192.168.1.153` with the relay ON | High | S | Cleanup |
| 13 | Add the plug in HA by `192.168.1.153`; confirm power, energy and the six cost sensors show values; price helper at 1.10 | Critical | S | Feature |
| 14 | Owner onboarding at `https://hass.home.lan`; then `/auth/providers` 200 and the Gatus check green | High | S | Feature |
| 15 | Docs after the deploy: features row 📋 to ✅ with the generation, Gatus endpoint count re-derived, changelog and runbook "deploy pending" wording, runbook gate rows rewritten (no blind spot, nine pins, the standalone method) | High | S | Documentation |
| 16 | If the plug still fails with the right password: router admin page (owner's answer), MAC filter, band steering, client isolation; fallback test on a phone hotspot | High | M | Bug |
| 17 | Register the plug's energy entity in the Energy dashboard | Medium | S | Feature |
| 18 | A one-line standing plug probe (relay, watts, uptime) in every HA status answer | Medium | S | Quality |
| 19 | `deploy.sh`: non-zero exit when its own evaluation step failed (the 00:10:48 log) | High | S | Bug |
| 20 | Read the plug's reboot cause (`reset_reason` 4 at 21:38:31): firmware log, power glitch, or the owner's web page | Medium | M | Bug |
| 21 | Close the two `[watch]` rows when their triggers come (orjson on the next lock move, YAML `http:` removal in 2027.2) | Low | S | Cleanup |
| 22 | Audit the other "tolerated warning" gates in `modules/nixos/services/*-audit.nix` for the same tolerate-the-skip pattern | Medium | M | Quality |
| 23 | Cost over months: recorder long-term statistics or a SigNoz panel, once a month of data exists | Low | M | Feature |
| 24 | Second monitor on a second metered plug (the sum in `sumShellyClass` already covers it) | Low | S | Feature |
| 25 | TV behind a metered plug too, so the TV figures stop being estimates | Low | S | Feature |

**Harvest:** one library row in `docs/todo/services.md` (`[blocked:user]`, the port, the legs, the deploy and the live check of the rewrite). Nothing added to `TODO_LIST.md`, deliberately: the queue takes `[ready]` one-liners and this work is blocked on the owner's go. The three rows from yesterday (onboarding and plug, two `[watch]`) stand unchanged.

## g) Questions I cannot answer myself

1. **The router.** You asked what it wants and offered to let me log in. From evo-x2 and from the Pi, `192.168.1.1` answers ping, refuses 23, 1900 and 8080, and silently drops 80, 443, 22, 53 and 7547; nothing else on the LAN serves a router page (**remembered**, probes of 2026-12-11 22:28). Which address or app do you use for it yourself?
2. **The plug's Wi-Fi password.** The plug still holds the wrong one; five saves from its web page were lost. Will you run `python3 ~/.cache/home-assistant/shelly-wifi-join.py` in a terminal on evo-x2 (it asks for the password hidden and sends it straight to the plug), and roughly when, so that I keep evo-x2 on the plug's setup Wi-Fi for those two minutes? Or do you prefer to add the plug through the router or its app and tell me its address?
3. **Deploying into the storm.** Deploys are refused for 60 minutes after each guard trip and the trips came at 02:24, 04:15 and 04:51. Should I deploy in the first quiet window even while the box is still storming (a switch restarts units on a box at IO PSI 60 to 86 %), or hold HA back until you say the box is calm enough?

## Files and scratch

- Worktree with the rewrite (uncommitted): `~/.cache/home-assistant/wt2` (`modules/nixos/services/home-assistant.nix`, `scripts/negative-test-lints.sh`).
- Standalone gate proof: `~/.cache/home-assistant/gate2/` (`run.sh`, `check3.py` = the module's script, `check3-exact.py` = pin tolerance removed, `tree.py`, `g-*.out`, `pythonpath.txt`, `extract.py`).
- Plug helpers: `~/.cache/home-assistant/shelly-wifi-join.py`, `plug-read-retry.py`, `plug-keepalive.sh`.
- Master: `modules/nixos/services/home-assistant.nix` (old gate), `docs/services/home-assistant.md`, `docs/DOMAIN_LANGUAGE.md` ("Home Energy Metering"), `docs/todo/services.md` lines 1385 to 1387.

## Annotation (2026-12-12 evening, appended; the text above is unchanged)

Written 23:10 by the session that continued after the owner's "continue". It corrects what this report says about the port and records what the evening cost. Part 2 (the deploy and the live check) follows below when it has happened.

**What is stale above**

- "The rewrite sits uncommitted in a worktree, not built in Nix, not in master": no longer true. The module is in master since 17:33 (`80ceffcac`) and byte-identical to the proven `~/.cache/home-assistant/wt2` copy (compared again at 22:36).
- The master history, for whoever cites it: the module's port is `80ceffcac` (2026-12-12 17:33), the commit before it `06649e964` (2026-12-11 21:27, the old gate); the `homeassistant` legs of `scripts/negative-test-lints.sh` landed with `5d1fb0806` (17:41) and `5067dde69` (17:52).

**What happened between 17:00 and 23:10**

1. **The gate was built in Nix** from the worktree (8 s): control green with the six named components (`default_config`, `homeassistant`, `input_number`, `lovelace`, `template`, `utility_meter`) validated and nine `version_skew` pins listed, `failures: []`.
2. **The negative group `homeassistant` passed 12 of 12 from master** (17:46 to 17:55, `~/.cache/home-assistant/neg-cases4.log`), after 12 of 12 from the worktree. The `http-in-yaml` leg that failed on 2026-12-11 passes on a calm box: that failure belonged to the storm.
3. **The evo-x2 toplevel could not build from master, for four roots that have nothing to do with Home Assistant.** Each was read from a keep-going enumeration and closed today:

   | Root | Failure (first-hand) | Closure |
   | --- | --- | --- |
   | `quotaboard-0.1.3` | stale `vendorHash` literal, then (once the hash was right) `TestServerTimingReportsFetchSpans` failing in the sandbox, 2 builds of 2 at `df77c76`: `Server-Timing = "total…", want per-provider fetch spans` | upstream fixed at `ef31ca6` (05:48: two Server-Timing collectors in the chain, the outer one overwrote the header); lock floated to `ef31ca6`; the literal `sha256-q8w4Vhgy…` holds there |
   | `cqrs-bench` (`go-cqrs-lite` at `6115f036`) | compile: `render_sweep.go:184: result.PeakRSSBytes undefined`, `:188: result.CPUShare undefined`; `cmd/cqrs-bench/v4/go.mod` replaces benchkit with the sibling tree for fields no benchkit tag has (latest tag `v4.7.0`) | `cqrs-bench = null` in `lib/lars-packages.nix` (22:34, `1ea7fbf09`); packages 62 to 61; a vendorHash shim cannot reach a compile error |
   | `projects-management-automation` (`fec44c0`) | compile: `vendor/github.com/larsartmann/go-flightrecorder/recorder.go:591:21: undefined: atomicwrite.WriteFuncWithPerm`; the flake deps map pins `go-atomic-write v0.6.0` while `go.mod` needs `v0.7.0` | upstream: input URL to `v0.7.0` plus its lock, commit `369160da` in the owner's clone (20:13, daemon), on origin when checked at 22:29; SystemNix lock at `369160da`; shim `sha256-JknSBOcC…` on both surfaces |
   | `tracking-papers` | `go: inconsistent vendoring` at `18250df` and `8aec0df`; at `adb22da` again, because upstream wrote `mod = "mod"; vendorHash = null` there and the pinned nixpkgs ignores that argument: the derivation's environment reads `GOFLAGS = -mod=vendor -trimpath` while its source carries no vendor directory | upstream fixed at `cc5d13d` (a baked `vendorHash`); lock at `de03f4d` |

   Section 11 of the pre-deploy battery does not see two of these: it audits go-modules fixed outputs, and the `cqrs-bench` and PMA failures are compile failures behind a valid module tree (it re-verified PMA's module tree as `✓` at 21:23 while the package could not compile).
4. **A keep-going build of the evo-x2 toplevel returned rc 0 at 23:04:41**, from the frozen worktree `~/.cache/home-assistant/wt5` (master `1ea7fbf09` plus the two lock floats), 33 derivations. The same build at 22:40, before the floats, had exactly the two roots `tracking-papers` and `quotaboard-0.1.3` (`toplevel-build-wt5.log`, `toplevel-build-wt5b.log`). Master at 23:06 differs from that worktree by `docs/todo/services.md` alone, so the proof covers master's toplevel once the daemon commits the lock.
5. **Two deploys were forced with `DEPLOY_FORCE_PRESSURE=2` at 21:23 and 21:40 by another session** (the gate's own log says so, `/var/log/systemnix-deploys/2026-12-12_21-23-10.log`, `2026-12-12_21-40-54.log`); neither switched (section 11 found two stale module hashes, the second battery ended after step 4). The owner rebooted at 22:02 (planned, another session's report covers the desktop that did not come back).
6. **The plug is on no path.** At 18:41 `192.168.1.153` did not answer and its MAC was absent from ARP after a ping sweep; at 18:43 its setup Wi-Fi was absent from a scan. Most likely it is unpowered (the left monitor hangs on it) or out of range. The NetworkManager profile `shelly-plug-setup` is still on evo-x2.

### Part 2 (2026-12-13 04:35): the deploy, the live check, and a trap that ate the first deploy client

7. **Three deploy attempts from frozen worktrees, none forced.**
   - 23:32:59, from `~/.cache/home-assistant/wt6` (master `b58fad5f9`): the battery stopped at section 15, the pre-vacuum evidence gate. Boot `fba49a63` (06:51 to 22:02, the boot the planned reboot ended) had open stability rows citing 2026-12-12 and no committed evidence, with the journal at 7.6 of 8 GB. Remedy: `scripts/boot-evidence-pull.sh -b fba49a63` wrote `docs/status/tasks/2026-12-12_22-43_boot-fba49a63-evidence-pull.md` (clean shutdown, 0 OOM lines, 0 panics, 2103 guard lines, 19 thermal lines), daemon commit `7efd95db9`.
   - 23:52:22, from `~/.cache/home-assistant/wt7` (master `7efd95db9`, toplevel built rc 0 at 23:49:59): battery 152 passed, 8 warnings, 0 failed; the pressure gate before the switch refused (IO PSI avg10 21.38 % with `nvme0n1`, `sda` and `sdc` at 100 %), exit 12.
   - 00:03:32, from `wt7`: both gates passed (IO PSI 15.02 %, no guard trip for 5842 s); battery 152 passed, 8 warnings, 0 failed; the switch began at 00:08:51 (`2026-12-13_00-03-32.log`).
8. **The deploy client was killed by its own activation.** It ran as a `systemd-run --user` unit, the shape AGENTS.md recommends for long jobs. One second into the activation the switch stopped `user@1000.service` (that generation replaced the full unit file with a drop-in), and a stopping user manager stops its units, the deploy's among them: `ha-deploy-3.service: Stopping [systemd-run] …` beside `Stopping user@1000.service...`, both at 00:08:52. The activation ran on detached for 23 min 14 s and ended with status 4 (`service-health-check.service` failed during the storm). Lost with the client: nh's profile write, and all of deploy.sh's post-switch tail (anchor self-repair, `boot-mirror-sync` restart, provisioner convergence, smoke test). The rule is in AGENTS.md now (the bullet after the background-job one).
9. **Anchors repaired by hand, per the anchor discipline**, after `pgrep -f 'nh os|switch-to-configuration'` came back empty: `sudo nix build --no-link --profile /nix/var/nix/profiles/system <running system>` (rc 0, `system-1045-link`), `sudo <running system>/bin/switch-to-configuration boot` (rc 0; `preferred` names the new entry, on disk as `+3.conf` with the running `init=`), `sudo systemctl restart boot-mirror-sync` (entries and `loader.conf` identical on both ESPs), `sudo systemd-tmpfiles --create --remove --exclude-prefix=/dev` (rc 65 on lines that predate this work: `00-nixos.conf:7` `d lines don't take argument fields`, a second rule for `/var/lib/prometheus-node-exporter/textfile_collectors`, `90-media-atlas-watchdog-off.conf:8` `Syntax error`). The next regular deploy (01:54, another session) wrote generation 1046 through the normal path: `anchor repaired`, `Boot-entry anchored`.
10. **Home Assistant is live: generation 1045, then 1046.** Unit start 00:10:26, user `hass`, `MemoryMax` 1 GiB, `CapEff` `0000000000003000`, `NoNewPrivs` 1, `memory.events` `high`, `max`, `oom` all 0. At +9, +26 and +37 minutes, and again at 04:14 (same PID, `NRestarts` 0): listener `127.0.0.1:8117` only; `/manifest.json` 200, `/auth/providers` 400 `onboarding_required`, on loopback and through `https://hass.home.lan`; `hass.home.lan` resolves to `192.168.1.150`. Journal: no `Setup failed`, `Invalid config`, `Pending HTTP config` or `not confirmed`; its `ERROR` lines are the flow noise the runbook lists, and none at all in the 40 minutes before 04:14. No alert for it reached the Gatus alert relay.
11. **Found on the way.** `/` answers 302 to a client that does not follow redirects, so the runbook's plain `curl / # 200` line was wrong (now `-L`) and the token-free probes are `/manifest.json` and `/auth/providers`. The post-deploy battery had no Home Assistant line; two were added to `scripts/post-deploy-check.sh` and both read PASS in the 01:54 deploy.
12. **The post-deploy smoke that deploy.sh did not run was run by hand at 00:39 to 00:43: 183 passed, 10 failed**, all ten on units still starting in the post-switch storm (Monitor365 API and UI, CV x3, llama-chat router, InboxClean, Health Hub, the desktop's polkit agent slot). Re-probes: InboxClean and Health Hub back at 00:47, CV at 00:56, Monitor365 and the llama-chat router by 04:25. The 01:54 deploy's own smoke ended 194 passed, 5 failed, on items that belong to other rows (a model loaded at rest on llama-chat, Bank-Sync sync errors, the InboxClean body, the polkit agent slot, the node-exporter journal rate).
13. **What this closes and what it leaves.** Section b (the rewrite) and the deploy and the live check of section f are done; the library row for the port is closed. Section g's question 3 is settled by events (the deploy passed both gates unforced). Questions 1 and 2 stay open, with the plug now on no path at all: the owner creates the account at `https://hass.home.lan` and puts the plug on the LAN Wi-Fi.

### Part 3 (2026-12-13 17:15): everything of this chain is deployed and reading (appended; the text above is unchanged)

- The sentence owed for Part 2 item 10: the instance is onboarded since 11:45 (owner `lars`) and all four onboarding steps are done since 15:13, so `/auth/providers` answers 200; the plug is on the LAN at `192.168.1.153` since 11:29, with its Shelly entry since 15:03.
- Part 2 item 13's "what it leaves" is closed by generation 1047 (17:07): templates that follow a plug added in the UI, and the module's "Energy cost" dashboard. Evidence and the open points: the report of 2026-12-13 10:23, its annotations of 14:12 and 17:15.
