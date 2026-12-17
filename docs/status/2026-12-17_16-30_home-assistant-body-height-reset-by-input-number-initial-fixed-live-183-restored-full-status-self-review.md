# Home Assistant reset body height from 183 cm to 0 at every restart: `input_number` with `initial` never restores; fixed in tree, live since generation 1068 and verified at 183.0 through the restart; full status and self-review (2026-12-17 16:30)

**When:** 2026-12-17 11:25 to 16:30 CET (fix session 11:25 to 11:45; status update written at 16:30)
**Scope:** the owner's report "Why does Homeassistant reduce my Height from 183cm to ZERO? FIX!" — diagnosis from the running Home Assistant source and the recorder history, the module/assertion/docs/negative-test change, verification, and the live observation.
**Tree:** our three edits landed in daemon heuristic commits `1d8f8027e` (docs, shared with another session's status report), `64f484abd` (module) and `a61c59b4e` (negative tests), all at 11:28:11–11:28:12. **Live:** the fix switched with generation 1068 (`/nix/store/75j6kv85nfsj90ghf3dncdbzmmi9igrg-nixos-system-evo-x2-27.05.20261209.a349d4b`), Home Assistant restarted 11:37:28 CET; the live state read 183.0 at 11:38 and still 183.0 at 16:30 CET (current generation 1069 `/nix/store/8bqvbb2rw82s1qrc918hcapcwwfqrxz7-…`, switched 13:39).

## a) FULLY DONE

1. **Root cause found in the running package, not guessed:** Home Assistant 2026.12.1 `input_number/entity.py` sets `self._attr_native_value = config.get(CONF_INITIAL)` in `__init__`, and `async_added_to_hass` returns immediately when `self._attr_native_value is not None` (`if self._attr_native_value is not None: return`), before `async_get_last_number_data()` is read. With `initial` configured, Home Assistant therefore never restores a value set in the UI and resets it to `initial` at every start. Without `initial`, it restores the last value and falls back to `native_min_value` when none exists.
2. **History confirmed the failure instead of a guess:** `/api/history/period/2026-12-16T00:00:00Z?filter_entity_id=input_number.body_height` returned: `2026-12-16T00:00Z 50.0` (the first-night floor bug), `2026-12-16T09:21:01Z 0.0` (the 2026-12-16 fix's `initial: 0` deploy), `2026-12-16T14:52:03Z 183.0` (the owner set the height), `2026-12-16T21:17:40Z 0.0` (the 22:17 CET restart reset it). The owner set 183.0 again at `2026-12-17T10:22:54Z` (11:22 CET, just before asking). The helper had been sitting at 0 through the 09:27 UTC restart (same state, so no new recorder row).
3. **Fix in `modules/nixos/services/home-assistant-health.nix`:** removed `initial = 0;` from `heightHelper`, kept `min = 0`, `max = 250`, `step = 1`. The comment now records the real mechanism (`__init__` assignment → early return → no restore) and the 2026-12-16/17 incident dates. A fresh instance still starts at its minimum, 0, so 0 continues to mean "not set" and `sensor.body_mass_index` stays `unknown` until a height exists.
4. **Eval assertion updated:** now `heightHelper.min == 0 && !(heightHelper ? initial)`, message: `services.home-assistant.health: input_number.body_height needs min = 0 and no initial (with initial set Home Assistant never restores a value set in the UI and resets it at every start; without it the helper starts at its minimum, 0, until a value is set)`.
5. **Negative legs updated in `scripts/negative-test-lints.sh`:** `height-helper-with-initial` (adds `initial = 0;` after `min = 0;`) and `height-helper-floor-at-50` (`min = 50`), both expecting the new marker; harness comment updated.
6. **Docs updated:** `docs/services/home-assistant.md` "Set the height once" now names `min: 0` and NO `initial`, the `input_number/entity.py` mechanism, the 183→0 reset at 2026-12-16 22:17 and the 50-floor first-night history; `docs/DOMAIN_LANGUAGE.md` "Body height" row updated (table width preserved at 524 chars/line so no formatter churn).
7. **Focused verification passed (`~/.cache/health-connect/height-fix-verify.sh`):** a copy of the tracked tree at the fix: green toplevel eval PASS; `with-initial` mutation failed with the expected assertion marker; `floor-50` mutation failed with the expected assertion marker.
8. **Home Assistant's own config check built green with the fixed helper:** `nix build --impure --no-link --print-out-paths --expr '…evo-x2.config.services.home-assistant.configCheck'` built three derivations and returned `/nix/store/s2x2yh4nml6kazdfr09lqy0hdyadlia2-home-assistant-config-check` (HA schema accepts the omitted optional `initial`).
9. **Live deployed config inspected:** `/etc/home-assistant/configuration.yaml` lines 47–54 now read `body_height: icon…, max: 250, min: 0, mode: box, name: Body height, step: 1, unit_of_measurement: cm` — no `initial`.
10. **Live proof of persistence:** `python3 ~/.cache/health-connect/hass.py state input_number.body_height sensor.body_mass_index` at 11:38 CET (after the 11:37:28 restart) read `input_number.body_height = 183.0` and `sensor.body_mass_index = 33.4`; at 16:30 CET the same read is still `183.0` / `33.4` after the later generation 1069 switch. `sensor.body_weight` read 111.8 kg (new phone upload; `114.7/1.83²` was the earlier 34.3 reading).
11. **The carrying deploy observed:** another session's deploy started 11:25:55 (after a 11:24:46 refusal exit 12) with `DEPLOY_FORCE_PRESSURE=1` then `=2`; its pre-deploy battery re-evaluated the tree as `[tree a61c59b]` (our commits were already at HEAD) and reported 156 passed, 6 warnings, 0 failed; it switched at 11:37, wrote generation 1068 at 11:46:45, and exited code 3 at 11:53:36 (post-deploy smoke: 3 failures, NEW failure `Health Hub` vs the previous baseline; unrelated to this fix).
12. **Static checks:** `nix-instantiate --parse modules/nixos/services/home-assistant-health.nix` and `bash -n scripts/negative-test-lints.sh` passed. `dprint check` on the four touched files flags only two pre-existing blocks outside our rows (`docs/DOMAIN_LANGUAGE.md:123` and `docs/services/home-assistant.md:258-266`), not the edited helper docs.

## b) PARTIALLY DONE

1. **Verification is focused, not the whole `hahealth` harness group.** I ran the exact three shapes (green, `initial` added, floor 50) in a replica of the harness's copy/mutate/eval method, not `CASES=hahealth,hahealth-control scripts/negative-test-lints.sh` (10 eval cases); the other 7 legs were not run this session.
2. **The fresh-instance case (no restored value) is proven by the package source, not by a fresh live instance.** The live instance had a saved 183.0; the fallback to `min` = 0 was read from `input_number/entity.py` and is pinned by the assertion, but no scratch instance was started without restore state.
3. **Explanations landed in the helper trap/module comment and runbook, but the prior status report's open follow-up (`2026-12-16_15-49…` §f.6: "Explain why the helper read 0 after the deploy … write the answer into the helper's trap") was not annotated in that report.** The helper trap and runbook now carry the answer; the historical report was not edited.
4. **The live state reflects a user change during the session:** the owner set 183.0 at 11:22 CET; the fix then restored it across the 11:37 restart. The observation "183 persists" is therefore one restart (plus the 13:39 generation switch) with a saved state, not a multi-restart matrix.

## c) NOT STARTED

1. **Audit of the other Home Assistant helpers that declare `initial`:** the live `/etc/home-assistant/configuration.yaml` shows `input_number.electricity_price` with `initial: 1.1` (lines 55–57) and `input_text.announcement` with `initial: ''` (lines 65–67). `electricity_price` is documented as an owner-edited UI value; by the same `input_number/entity.py` mechanism it should reset to 1.10 at every restart (not tested live this session). `input_text`'s `initial` behavior was not checked at all. No code or test change was made for either.
2. **No CHANGELOG.md entry** for the 2026-12-17 body-height reset fix.
3. **No semantic commit messages / daemon-pause lease:** the three edits were swept into separate heuristic `chore: auto-commit … (heuristic)` commits; no footer/attribution and no one-commit story.
4. **No own deploy run:** the fix went live through another session's deploy (11:25:55, forced through the pressure gates) that happened to re-evaluate the tree after our edits. We did not initiate or claim a deploy, and did not run `nix run .#deploy` ourselves.
5. **No end-to-end runtime test in a scratch Home Assistant** (the previous report's suggested trial instance): the restore path is proven by source reading + one live restart, not by an automated HA test.
6. **No cleanup of the two unrelated dprint-unformatted blocks** in the touched docs files (deliberately not reformatted; they predate this session).
7. **No investigation of the carrying deploy's exit-3 `Health Hub` smoke failure** (noticed at 11:53, not our fix; left alone).

## d) TOTALLY FUCKED UP (what I forgot / did wrong)

1. **I edited the shared tree while another session's deploy was in flight.** The deploy started 11:25:55; our edits were committed at 11:28:12 during its run. AGENTS' deploy-vs-executor rule says a deploy battery's tree-stamp is voided by any eval-relevant mid-battery change (nix rc=102 risk, wasted cycle, or `git add`/tracked-files traps). It happened to work because the battery re-evaluated at `[tree a61c59b]`, and the deploy switched; that is luck, not discipline. I only noticed the deploy process after editing.
2. **I trusted the previous session's wrong comment instead of checking the source.** The bug was introduced by the 2026-12-16 fix's claim "A value the owner sets in the UI is restored before `initial` is read"; the previous session's own open follow-up #6 asked why the helper read 0, and that one source read (`input_number/entity.py`) plus one API history query would have answered it then. I did not revisit it until the owner reported the regression.
3. **I did not check what other helpers share the trap before shipping** — only during the status pass did I read the deployed config and see `electricity_price.initial` and `input_text.announcement.initial`. The same class of bug is likely live for the electricity price right now.
4. **I let the daemon commit the work as three footerless heuristic commits** instead of using the daemon-pause lease and a meaningful message. The module, docs and tests landed in three separate auto-commits, one of them shared with a foreign status report.
5. **I did not run the exact negative-test group** (`CASES=hahealth,hahealth-control`) after editing; I ran a custom focused script with the same eval shape. The harness's sed no-op detection and all other `hahealth` legs were therefore not exercised end-to-end this session.
6. **I did not prove the fresh-start (no restored value) state at runtime** and did not check `input_text`'s equivalent behavior; I wrote "without it the helper starts at its minimum, 0" from source only.
7. **I did not add a CHANGELOG entry** despite the prior health fix being recorded there.
8. **I did not annotate the 2026-12-16 report's open follow-up #6** with the now-known answer; the answer lives only in the module/runbook.
9. **I ran the focused verification while another deploy/pre-deploy battery was running under a storm** (PSI ~15–27% some avg10/60 at the time; the carrying deploy was forced with `DEPLOY_FORCE_PRESSURE=2`). It completed, but it added load to an already stormy box instead of waiting for a calm moment or a detached unit.
10. **I did not preserve or harvest a TODO row** for the noticed helper audit; the report records it as deliberately not harvested (see the intake note below).

## e) WHAT WE SHOULD IMPROVE

1. **Before touching the shared tree, always check for live deploy holders (`pgrep -af 'bin/deploy|nh os'`, newest `/var/log/systemnix-deploys/*.log`) and prefer a detached worktree for verification/edit if one is running.**
2. **Read the package source a config claims to rely on before writing a "restore before initial" comment into a module or runbook** — the installed `homeassistant` package is in `/nix/store/<…>-homeassistant-2026.12.1/lib/python3.14/site-packages/`; one `grep -n` in `input_number/entity.py` disproved the assumption.
3. **Treat Home Assistant `initial:` as a reset-on-every-restart directive, not a default.** Audit every `input_number`/`input_text` helper and state the rule in the runbook's trap section.
4. **Use the daemon-pause lease for a single semantic commit** (module + assertion + negative legs + docs + CHANGELOG) rather than three heuristic auto-commits; include the fix's why in the commit message.
5. **Make the helper's regression test a build-time/runtime pair:** keep the eval assertion, plus a small automation or fixture that starts a scratch HA (or a pure Python test against `InputNumber.async_added_to_hass`) proving "with initial → resets; without initial → restores; no state → min".
6. **Update CHANGELOG, the prior report's follow-up and the TODO/domain surfaces in the same pass as the fix** — the answer is currently duplicated in the module comment and runbook, and absent from the historical report/CHANGELOG.
7. **When a fix depends on a value the owner set in the UI, record the evidence in the report** (the recorder history query) instead of only the final live state; this session did that, but only because the first live read showed 183.0 and needed the 22:17 reset explained.
8. **Check the carrying deploy's final exit code and post-switch outcome** before claiming "live"; here the deploy switched but exited 3 at smoke time for `Health Hub`, which a reader of "live since 1068" should know is independent of this fix.
9. **Document the `input_number` source line in the runbook as a pointer** (`input_number/entity.py` `__init__` sets `_attr_native_value = initial`; `async_added_to_hass` early-returns on non-None) so the next helper doesn't repeat the mistake.
10. **When a session notices a same-class live defect (electricity_price), either fix it or queue it**; the queue intake rule blocked minting a row without closing one, so the report explicitly carries it instead — that should be harvested at the next session.

## f) NEXT — up to 50 concrete follow-ups

### Immediate (same class, small)

1. Audit `input_number.electricity_price` in `modules/nixos/services/home-assistant.nix`: remove `initial: 1.1` or replace the default mechanism so an owner-edited price survives restarts; choose a fresh-instance default with the owner (see g.1).
2. Same audit for `input_text.announcement` (`initial: ''`): decide whether announcement text should persist across restarts (see g.2); if not, document that clearing is intentional.
3. Add an eval assertion + negative leg for every helper that must persist (electricity_price, announcement) matching the `body_height` pattern `min = 0 && !(heightHelper ? initial)` (or the appropriate `input_text` shape).
4. Add a runbook trap sentence in `docs/services/home-assistant.md` under "The sensors"/"Set the height once": any helper with `initial:` resets at every restart in HA 2026.12.1; persistence requires omitting `initial`.
5. Record the 2026-12-17 fix in `CHANGELOG.md` (the missing entry), including generation 1068 live and the `input_number/entity.py` cause.
6. Add an addendum/annotation to `docs/status/2026-12-16_15-49_home-assistant-health-three-runtime-defects-fixed-live-gen-1063-proven-on-the-instance-dashboard-page-unseen-night-copy-as-hass-pending-status.md` (its §b.4 / §f.6 now answered) or a clear pointer in its README row.
7. Prepend this report to `docs/status/README.md` with the same heading/Report/summary shape as the other 2026-12-17 entries.
8. Harvest the electricity_price/announcement audit as one `[ready]` row in `TODO_LIST.md` + `docs/todo/services.md` on the next pass (deliberately not minted this session; see Harvest note).
9. Decide whether the `body_height` live value 183 should be the documented canonical example in the runbook (it already carries the reset narrative; add the restored value/date).
10. Check whether any other `input_number`/`input_text`/`input_boolean` helper in the rendered configuration has `initial` (grep `/etc/home-assistant/configuration.yaml` and the module's `home-assistant*.nix`); report the full list.

### Verification / regression hardening

11. Run the exact command `CASES=hahealth,hahealth-control bash scripts/negative-test-lints.sh` at a calm moment and record all 10 legs' verdicts; confirm the new `height-helper-with-initial` sed mutation triggers its marker and `height-helper-floor-at-50` does too.
12. Add a small pure-Python or scratch-HA regression test for `InputNumber`: `initial` set → saved value ignored; `initial` absent + saved value → restored; `initial` absent + no saved value → `min`. Prefer a flake check if it runs in <1 min.
13. Add a live probe script (or extend the post-deploy battery) that reads `input_number.body_height`, asserts it equals the expected persisted value across an HA restart, and warns if it is 0 while a non-zero value was saved.
14. Extend `~/.cache/health-connect/height-fix-verify.sh` (or move it under `scripts/` as a repo selftest) so the three eval shapes are repeatable rather than a one-off cache script; reference it in the report/runbook.
15. Verify a *fresh* Home Assistant instance (no restore state) starts `input_number.body_height` at 0 and `sensor.body_mass_index` at `unknown` after the fix; the source read predicts this.
16. Check the restore-state file behavior: confirm `.storage/core.restore_state` saves after a UI change before a restart (the 183.0 restore proves it at least once); test a change immediately followed by a restart.
17. Check the HA recorder history for `input_number.body_height` around the 11:37 restart to confirm the saved state was read (the API showed 183.0 with last_changed 10:37:36 UTC; add the post-restart row to evidence if useful).
18. Run a `dprint check` on the two docs files at a later pass; fix the pre-existing unformatted block only in an isolated change (do not mix with this fix).
19. Review the new negative-test sed expression `s|^        min = 0;$|        min = 0;\n        initial = 0;|` on GNU sed and under the harness's no-op detection (it ran manually; run the harness to pin it).
20. Ensure the eval assertion message and the negative-test marker stay identical after future edits; add the marker text to the docs if it's meant to be user-facing.

### Process / concurrency / deploy

21. Before any future edit during a live deploy, check `pgrep -af 'bin/deploy|nh os'` and `ls -t /var/log/systemnix-deploys/ | head`; if a deploy is live, develop in a detached worktree and port after it finishes.
22. If a fix must ride an in-flight deploy, coordinate with the owning session or record that the battery re-evaluated at the new tree hash (`[tree a61c59b]` here) and verify the switch picked up the new file.
23. Use `<repo>/.tq/daemon-pause` lease for shared doc/module edits that must land as one semantic commit, with the deadman timer per AGENTS.
24. Decide whether a redeploy is needed after a fix is carried by another session's deploy: verify `/run/current-system` drv vs the tree's drv (here 1068 carried it; 1069 kept it).
25. Investigate the carrying deploy's exit-3 `Health Hub` smoke failure (log `/var/log/systemnix-deploys/2026-12-17_11-25-55.log`) before the next deploy if it is still in the baseline.
26. Confirm the carrying deploy's boot-entry anchor status (the log tail showed the switch; read for `✓ Boot-entry anchored` before treating it as a full deploy verdict — not read this session).
27. Check why two `bin/deploy` processes were visible at 11:38 (pid 2258441 and 2738182) after the switch; ensure the flock/queue behavior is understood and no stray deploy is repeating a switched wave.
28. Wait for calm (PSI < 20%, no guard trip in 60 min) before running the full hahealth harness or a fresh HA test; this session ran under a forced-pressure deploy.
29. Add a small line to the runbook's deploy notes: the 2026-12-17 fix rode generation 1068 through another session's forced deploy; the README/report cross-link should mention that.

### Documentation / knowledge hygiene

30. Add the `input_number`-initial trap to `docs/DOMAIN_LANGUAGE.md` or the `Body height` term's footnote so future health helpers inherit the rule.
31. Add a "Why 183 resets" pointer to `docs/status/2026-12-16_15-49…` or the Health section's history so a reader of the earlier report does not believe the old "restored before initial is read" claim.
32. Review all docs strings that still say "the helper starts at `0` with a floor of `0` (`initial: 0`, `min: 0`)" for stale wording; `docs/services/home-assistant.md` was updated, search the rest of the repo for `initial: 0`/`restored before`.
33. Update the status README summary line for this report with the one-line outcome and link.
34. Check `CHANGELOG.md`'s Health entry (2026-12-15) still says "input_number.body_height starts at 0 with a floor of 0 and the index reads `unknown`" (true) and add the 2026-12-17 restore fix beside it.
35. Record the lost-state incident dates (2026-12-16 22:17 CET and 2026-12-17 09:27 UTC) in the module comment/runbook as currently done; verify no other doc asserts a different time.

### Owner-facing / UX

36. Ask the owner whether the Health dashboard's BMI tile should explain "height not set" when the helper is 0 (currently it just shows `unknown`); a hint card/template could make the 0 state discoverable.
37. Ask whether the phone's `height` sensor (`unknown`) should ever override the manual helper if Health Connect later provides a value; the template currently prefers phone height over the helper.
38. Confirm with the owner whether the reading 111.8 kg at 11:37 UTC (BMI 33.4) is the expected new weigh-in (the previous live weight was 114.7 kg / BMI 34.3); no action is taken without confirmation.
39. Consider showing the helper's unit ("cm") and the restored date/last change on the dashboard tile, analogous to `sensor.last_weighed`.
40. Consider making the `body_height` helper's `min` 100 cm (if 0 is only the sentinel) and adding a validation warning when the value is below a plausible range; currently min 0 is intentional for the "not set" sentinel.

### Broader checks

41. Search all SystemNix Nix modules that render `services.home-assistant.config` for other `initial =` values (`input_number`, `input_text`, `input_select`, `input_boolean`) and list their intended semantics.
42. Check whether `electricity_price` is currently 1.10 or an owner-edited value in live state, and whether it already reset on a restart (read `input_number.electricity_price` state and its history before changing anything).
43. Add a note in `docs/services/home-assistant.md` "How to use it" for resetting a helper whose `initial` was removed on a fresh instance (how to set the first value).
44. Audit `home-assistant-health.nix` comments for other claims about HA behavior that have not been read from the package source (e.g. restore of `sensor.last_weighed`, statistics restart behavior).
45. Add the new module assertion to the plan/coverage index if status docs track assertion classes (grep for `input_number.body_height needs`).
46. Run `nix build .#checks.x86_64-linux.home-assistant-config-check` or the equivalent check at the next clean tree to ensure the configCheck derivation remains cached/valid after further Home Assistant module edits.
47. Inspect the 2026-12-17 13:39 generation 1069 deploy log for whether Home Assistant restarted again and whether `input_number.body_height` stayed 183.0 (the state check says it did; record the restart evidence if a report claims persistence across generations).
48. Check the `input_text.announcement` entity's actual state after restart to see whether its `initial: ''` behavior has the same reset effect before deciding a fix.
49. Consider adding a generic eval assertion in the Home Assistant module: any helper whose name ends in a persisted UI value must not carry `initial` unless its doc explicitly says "reset on start".
50. Close out the previous report's `2026-12-16_15-49…` open item #6 by linking this report's §a/§d and the module/runbook line.

**Harvest note:** the direct follow-up "audit Home Assistant helpers with `initial` (electricity_price and announcement)" is **deliberately not harvested into `TODO_LIST.md` / `docs/todo/services.md` in this report**, because the queue intake rule says a session closes at least as many rows as it mints and this session closed no existing queue row. It is recorded in §f.1–3, .9–10 and §g.1–2 for the next session/pass to harvest. No [x] rows were pruned and no queue files were changed.

## g) QUESTIONS FOR THE OWNER (things I cannot figure out myself)

1. **Electricity price persistence and fresh default:** should `input_number.electricity_price` stop resetting your UI-edited price to 1.10 at every restart (same `initial` mechanism)? If yes, what should a brand-new instance with no restored state start at — keep 1.10 (robust default) or something else, given `min` is currently 0?
2. **Announcement text persistence:** should `input_text.announcement` keep its last text across restarts, or is clearing to empty on every restart intentional (e.g. to avoid a stale message being announced accidentally)?
3. **Height source precedence:** the BMI template prefers the phone's `sensor.<phone>_height` when it has a number, else the manual `input_number.body_height` (currently 183 cm; phone height is `unknown`). If Health Connect ever reports a height, should the phone value keep overriding your manual helper, or should the manual 183 cm stay authoritative?

## Evidence (commands and outputs, all read-only unless noted)

- Package source: `/nix/store/9l5w3vib8hy4slahpx1paz0vr4bk5mh0-homeassistant-2026.12.1/lib/python3.14/site-packages/homeassistant/components/input_number/entity.py` (`__init__` assigns `_attr_native_value = self._initial_value`; `async_added_to_hass` returns when `_attr_native_value is not None`).
- Live history: `/api/history/period/2026-12-16T00:00:00Z?filter_entity_id=input_number.body_height` via `/home/lars/.cache/health-connect/hass.py` / REST token file: 50.0 → 0.0 (09:21:01Z 12-16) → 183.0 (14:52:03Z 12-16) → 0.0 (21:17:40Z 12-16); owner re-set 183.0 at 10:22:54Z 12-17.
- Live states: `python3 ~/.cache/health-connect/hass.py state input_number.body_height sensor.body_mass_index sensor.body_weight` → at 11:38 CET `183.0`, `33.4`, `111.8 kg`; at 16:30 CET still `183.0`, `33.4`.
- Deployed config: `/etc/home-assistant/configuration.yaml` lines 47–54 (`body_height` with `min: 0`, no `initial`), lines 55–57 (`electricity_price` with `initial: 1.1`), lines 65–67 (`announcement` with `initial: ''`).
- Focused eval: `bash ~/.cache/health-connect/height-fix-verify.sh` → green PASS; `with-initial` PASS (expected marker); `floor-50` PASS (expected marker).
- Config check: `nix build --impure --no-link --print-out-paths --expr 'let f = builtins.getFlake "path:/home/lars/projects/SystemNix"; in f.nixosConfigurations.evo-x2.config.services.home-assistant.configCheck'` → `/nix/store/s2x2yh4nml6kazdfr09lqy0hdyadlia2-home-assistant-config-check`.
- Carrying deploy: `/var/log/systemnix-deploys/2026-12-17_11-25-55.log` — pre-deploy `156 passed, 6 warnings, 0 failed`, `[tree a61c59b]`, switch at 11:37, `deploy exited code=3 at 2026-12-17 11:53:36 after 1661s` with NEW smoke failure `Health Hub`; generation 1068 link at 11:46:45.
- Live generation at 16:30: `/run/current-system` → `/nix/store/8bqvbb2rw82s1qrc918hcapcwwfqrxz7-nixos-system-evo-x2-27.05.20261209.a349d4b` (system-1069-link, 13:39:06).

