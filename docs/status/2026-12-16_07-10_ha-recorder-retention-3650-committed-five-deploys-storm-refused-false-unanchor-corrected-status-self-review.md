# Home Assistant recorder retention: 10 days → 365 (deployed) → 3650 (committed, storm-gated) — status + self-review

**Scope line.** This report VERIFIES: the retention change chain (module edit → rendered YAML → HA config-check gate → toplevel eval), the deployed 365 state (gen 1059, live key grepped in `/etc/home-assistant/configuration.yaml`, unit journal read), the boot-anchor state (entry files read via sudo on both ESPs), and every deploy outcome quoted (its own log line in `/var/log/systemnix-deploys/`). It does NOT verify: anything about the other five sessions' work riding the same deploys (their content is theirs), the root cause of the chronic memory-emergency-guard storm (another session's running investigation), or whether HEAD `41fc27865` still evals green (my eval proof covers `9362f1f7a`; a later-rev proof is owed before any deploy per the frozen-worktree doctrine). **Pinned HEAD at report time: `41fc27865`.** Live system: generation **1061** (`n8n406d7…`), unit start 2026-12-15 22:14:51 CET, live `recorder.purge_keep_days: 365`.

**One-line summary:** the owner's question "how long do we keep Home Assistant metrics" was **10 days** (implicit schema default); it is now **365 days, deployed and live**, and the owner raised it the same night to **3650 (~10 years)** — that change is committed and fully proven in tree but **not deployed**: five deploy attempts failed across an 18-hour chronic IO storm, and I did not force the stability gate.

---

## Timeline (all times CET)

| When                             | What                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 2026-12-15 ~01:00                | Measured the live recorder: 8,673 states / 2,179 events / 3,596 short-term statistics in the instance's first ~2 days, DB 2.8 MB. Confirmed from the locked package source (`recorder/__init__.py`): `CONF_PURGE_KEEP_DAYS` default **10**, no `recorder:` key anywhere in the tree, so `default_config` applied the 10-day default.                                                                                                                                            |
| 2026-12-15 13:37                 | `recorder.purge_keep_days = 365` landed in the module's `haConfig` (`692c21f6a`, daemon commit). Render proven, HA config-check gate green, toplevel eval green.                                                                                                                                                                                                                                                                                                                |
| 2026-12-15 13:04 / 13:42         | Deploy attempts by other sessions refused rc=12 (guard-trip recency: trip 4 min prior; gate demands ≥60 min clean).                                                                                                                                                                                                                                                                                                                                                             |
| 2026-12-15 14:38–20:25           | My deploy orchestrator waited two windows (40 + 300 polls): the guard tripped every ~3 minutes the whole time — the 60-min-clear condition never came. Gave up both times without forcing the gate.                                                                                                                                                                                                                                                                             |
| 2026-12-15 22:07                 | First 60-min trip-free window. My watcher fired `deploy-when-quiescent.sh --fire` four times: 3× rc=13 (flock held by **another session's armed watcher**, pid 3793403) and 1× rc=12. That other session's deploy (log `2026-12-15_22-09-59`) carried the whole committed wave and landed **generation 1059**: exit 0 at 22:25:06 after 907 s, "✓ Boot-entry anchored". My orchestrator's next round correctly SKIPped via the drv-equality check (live deriver == wanted drv). |
| 2026-12-15 22:14:51              | `home-assistant.service` restarted with the 365-day config. Verified live: `/etc/home-assistant/configuration.yaml:76-77` reads `recorder: / purge_keep_days: 365`; journal since: 0 `Invalid config`, 0 `Setup failed` (only the pre-existing oversized-attributes warnings for the phone sensor). NRestarts 0.                                                                                                                                                                |
| 2026-12-15 23:13                 | Later waves by other sessions moved `/run/current-system` to **generation 1061**; the HA unit config is identical across 1059→1061, so the unit did not restart again.                                                                                                                                                                                                                                                                                                          |
| 2026-12-16 03:25                 | Owner interrupted: "before you write the status report change it to 3650 days".                                                                                                                                                                                                                                                                                                                                                                                                 |
| 2026-12-16 04:00                 | `recorder.purge_keep_days = 3650` committed (`1b367ebeb`, daemon). Render proven (3650 in the generated YAML), HA config-check gate green. Shared-tree toplevel eval died rc=102 (tree churn); re-proven in a frozen detached worktree at `9362f1f7a`: rc 0, drv `dkc53rgy…` (6m19s).                                                                                                                                                                                           |
| 2026-12-16 02:48 / 04:40 / 06:45 | Three further deploys by other sessions all **failed rc=1** inside the storm battery (I/O PSI 59–87 % with disk busy 102 %, guard trips 86–166 s before checks). None switched. Five deploy failures total across 18 h.                                                                                                                                                                                                                                                         |
| 2026-12-16 ~05:02                | False-alarm interlude (see §d1): I briefly read the boot entry as dangling, ran one benign repair (`switch-to-configuration boot` + `boot-mirror-sync` restart, both green), then **corrected myself**: the `+3`-suffixed entry file exists and boots exactly gen 1061. The box was never unanchored.                                                                                                                                                                           |
| 2026-12-16 07:08                 | Final probe: load **333+**, io PSI avg10 **98.4 %** (total saturation), guard trip 132 s old, another session's deploy in flight (it exited rc=1 at 07:09:55 after 1471 s — the fifth failure). Deploy of 3650 deferred; no gate forced.                                                                                                                                                                                                                                        |

## a) FULLY DONE

1. **Answered the original question.** "How long do we keep Home Assistant metrics?" → **10 days**, because the config had no `recorder:` key and `default_config` pulls the recorder in with the schema defaults (`CONF_PURGE_KEEP_DAYS = 10`, read from the locked 2026.12.1 package source, not from docs).
2. **365-day retention implemented, deployed, live-verified.** `modules/nixos/services/home-assistant.nix` `haConfig` carries `recorder.purge_keep_days = 365` (later 3650 — see §b1); rendered as a top-level `recorder:` key; HA's own build-time config-check gate passes; deployed in generation 1059 (22:25:06, profile and boot entry anchored); live YAML grepped; unit journal clean since restart; ~500 MB/year at the measured write rate.
3. **3650 raise fully proven in tree** (owner amendment): commit `1b367ebeb`, rendered YAML reads `purge_keep_days: 3650`, HA config-check gate green, frozen-worktree toplevel eval green at `9362f1f7a` (drv `dkc53rgy…`).
4. **Purge semantics verified from the locked source** (not assumed): `purge_keep_days` ages out `states`, `events`, `statistics_runs` and `statistics_short_term` (`_select_statistics_runs_to_purge` / `_select_short_term_statistics_to_purge` in `recorder/purge.py`); the long-term `statistics` table (hourly kWh rollups the energy dashboard aggregates) is **not** governed by it and is kept indefinitely.
5. **Runbook updated**: `docs/services/home-assistant.md` gained a "Retention" section (why a decade floor, why not `auto_purge = false`, what purge does and does not touch, measured growth), updated through the 3650 amendment.
6. **Boot-anchor state fully verified** after the false alarm: `loader.conf` `preferred nixos-1d8ac…conf` resolves to `nixos-1d8ac…+3.conf` (resolve-both-shapes), whose `options init=` is `/nix/store/n8n406d7…` = `/run/current-system` = profile `system-1061-link`. Mirrors agree (`diff -rq` empty, sync `ExecMainStatus=0`).
7. **Deploy discipline held under an 18-hour chronic storm**: five deploy attempts failed (three other sessions', four of them while I watched), and I did not once use `DEPLOY_FORCE_PRESSURE=2` — the override is the owner's, and the 02:48/04:40/06:45 logs (PSI 59–87 %, disk 102 %, "crash #3 precursor class") justify the gate.

## b) PARTIALLY DONE

1. **The 3650 deploy itself.** Committed and proven in tree, **not deployed** — live is still gen 1061 with 365. Every deploy path is currently failing inside the storm (the 06:45 attempt, a _different session's_, exited rc=1 after 1471 s while I wrote this). The change rides the next gated deploy; until then the runbook honestly says the key is live as 365 since gen 1059.
2. **This report** — written as asked, but the deploy outcome section may age within hours if another session lands the wave; per the "re-pin live state before any close-out" rule, re-check `readlink /run/current-system` + the live YAML before acting on §b1.

## c) NOT STARTED

1. **Post-deploy readback of 3650** (grep live YAML, HA journal, runbook generation note) — impossible until a deploy carries it.
2. **A render-pin regression check** (a flake check asserting the rendered `configuration.yaml` carries `recorder.purge_keep_days >= 365`, precedent: `browser-policy-guards`) — deliberately not built this session; the value is already eval-visible and gate-checked by HA itself, but nothing pins the _number_ against a future edit.
3. **A Home Assistant module test** — `tests/` has 97 files, none for `home-assistant`; nothing was added this session (recorded as a deliberate skip: the build-time HA config-check gate already exercised the rendered config end to end).

## d) TOTALLY FUCKED UP

1. **I claimed a critical hazard that did not exist.** At ~04:45 I read `loader.conf`'s `preferred nixos-1d8ac…conf`, failed to find that plain filename on the ESP, and declared the box unanchored ("next reboot silently reverts the fleet") — then walked straight into the documented trap while "verifying": the entry file carries the boot-counting suffix (`nixos-1d8ac…+3.conf`), an unprivileged `ls` of the root-only entries dir failed silently and read as "only one entry", and I treated an empty read as evidence — three rules AGENTS.md pins with fixtures, violated in one investigation. I even launched a repair against it (benign: three redundant entries, a mirror re-sync), aborting once correctly when a live deploy appeared. Corrected ~20 minutes later by the survey loop. **Zero damage, but the claim was the exact false-hazard class the discipline exists to prevent, and I published it mid-session before resolving it.** The correction: the box was anchored the whole time.
2. **Shared-tree toplevel eval after the 3650 edit died rc=102** (3 min lost). The worktree-first discipline is written down precisely for this; I reached for it only after the failure.
3. **Four bounced `--fire` attempts in the 22:07 window** (~50 min of my polling): the foreign watcher held the flock and its deploy carried the wave; my retries after the first rc=13 added nothing but log lines. The SKIP check on round 2 at least proved the wave had landed. No data loss anywhere in this session; no stability gate was overridden.

## e) WHAT WE SHOULD IMPROVE

1. **Make the boot-anchor 10-second check impossible to get wrong**: `pre-reboot-check` §12 exists, but the hand-check needs a one-liner that resolves preferred → `+3` → `init=` in one command (extend `scripts/boot-evidence-pull.sh` or add `scripts/boot-anchor-check.sh`).
2. **Worktree-first for toplevel evals whenever io PSI > ~40 % or dirty files exist** — encode the probe into the docs' "verify" recipes instead of leaving it as a scar.
3. **A quiet waiter**: my orchestrator logged one line per poll (340 lines per window). Log state _changes_ only, and record trip cadence (trips/hour) so "chronic storm" is measurable instead of anecdotal.
4. **Chronic-storm deploy policy** — the trip-recency gate assumes _episodic_ storms; during 18 h of trips every ~3 min it is a permanent deploy freeze and sessions keep burning failed batteries (five rc=1/12 in this window alone). This needs an owner ruling (override authority, scheduling, or a chronic-mode criterion).
5. **An armed-watcher registry**: two quiescence sequencers raced tonight (mine and pid 3793403's); the DISARM-LIST printed the foreign one, but nothing coordinates them fleet-wide.
6. **A `tq-commit.sh`-style daemon-pause helper for SystemNix** (the CV repo has one; here my files rode footerless heuristic commits — content landed, attribution is "Daemon: true", but message-worthy commits were not worth a rewrite once HEAD moved).
7. **HA DB growth is unmonitored**: no metric tracks `home-assistant_v2.db` size; at 3650-day retention a runaway would be silent. A textfile collector line or Gatus check closes it.

## f) Up to 50 things we should get done next

Grouped, impact-ordered. **This list is a brainstorm, not the queue**: per intake control I minted **zero** queue rows this session (the cap is 3 new rows and close-as-many-as-minted; nothing I did closes an existing row), so none of these are in `TODO_LIST.md` — they live here for triage. Items marked (existing) already have a row — do not mint twins.

**This change:**

1. Deploy the 3650 wave (rides the next gated deploy) and read it back: live YAML grep, HA journal since unit start, runbook generation note.
2. Add the render-pin flake check (`recorder.purge_keep_days >= 365` in the rendered YAML) so the floor cannot silently regress.
3. Add a DB-size metric (textfile collector + Gatus check with an audible threshold) before the 10-year floor makes growth invisible.
4. Exclude the phone sensor's oversized attributes from the recorder (the `motorola_edge_60_active_notification_count` >16 KB warning fires on every setup and drops the attributes anyway).
5. Decide the Bluetooth integration question (documented open decision in the runbook: keep the scanner or disable the entry; ends the one failing discovery flow).
6. HA 2026.12.2 orjson fix — nixpkgs lock move (existing row in `docs/todo/services.md` per the runbook Security section).
7. Reduce discovery noise (`apple_tv`, `cast`, `husqvarna_automower_ble` ERROR lines every boot) once the Bluetooth decision lands.

**Deploy pipeline (the storm):**
8. Owner ruling on chronic-storm deploys (see §e4) — five failed batteries in one night is the cost of the status quo.
9. Root-cause the 18-h trip storm itself (movers: `tq-agent-pool` @28 MB/s, user slices; the guard logged "nothing pausable" — likely the 2026-12-14 movie-storm class recurring; may already be under another session's investigation — the NOW block says the llama idle-check and crm-server fixes wait on the same deploy).
10. Worktree-eval fallback in `deploy-when-quiescent.sh` (gate C retries in a detached worktree on rc=102 instead of failing).
11. Quiet, cadence-aware waiter (§e3) if wait-mode is ever wanted again.
12. Armed-watcher registry (§e5).
13. `boot-anchor-check.sh` one-liner (§e1).
14. Daemon-pause helper for SystemNix (§e6).

**The box (observed in passing, owner-triage):**
15. The 06:45 deploy failed _after_ "RACE RISK: HEAD moved 226s ago" — consider a HEAD-staleness abort instead of a warning.
16. `docs/services/home-assistant.md` still carries pre-existing dprint misalignment (Units table etc.) — fix in a quiet session with the staged-only flow (not during shared churn).
17. `history_stats` sensors produce no long-term statistics (8 `statistics_meta` rows are all Shelly/template) — decide whether the hours-in-state sensors should feed the energy/overview dashboards historically.
18. Re-verify the "10 days" answer's surface area: any other service reading HA history (display-telemetry comparisons, the research notes) silently gained depth — no action likely, just awareness.
19–50. Nothing else specific to this session's work; the honest remainder of a "50" is the standing queue: the NOW block's ten pointers (root-disk pin by the runaway sqlite copy, secret rotations, CI PAT, the 2026-11-07 block ruling, offsite Borg first archive, the gated-deploy wave, stale snapshots, llama storm, unharvested reports, negative-test harness) and the backlog-flow numbers before quoting any queue figure.

## g) Questions I cannot figure out myself

1. **Is 3650 days the intended policy or a placeholder for "forever"?** If the intent is "keep effectively forever, purge only as a safety net", the honest shape is `auto_purge = false` (no ceiling at all) plus a monitored DB size — decide which contract this is, because the two drift apart in disk terms (~5 GB vs unbounded).
2. **What is the ruling on deploys during a chronic storm?** Five failed batteries in one night, each wasting 13–35 minutes under PSI 87–98 %. May non-urgent config changes use `DEPLOY_FORCE_PRESSURE=2` deliberately (e.g. off-hours), or must every deploy wait for a 60-min trip-free window even when the storm lasts days?
3. **Should the phone's state attributes stay in the recorder at all?** `motorola_edge_60_active_notification_count` exceeds the 16 KB attribute cap every start (Home Assistant refuses to store them). Excluding its attributes is one line in `recorder` config; leaving it costs a recurring journal warning and pointless payload traffic. I have no opinion on whether the entity matters to you.

---

_Report by the Home Assistant retention session, 2026-12-16 07:1x CET. Waiting for instructions._
