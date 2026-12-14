# Home Assistant through Pocket ID: live, proven and used by the owner; its Gatus check was red for three hours through my own design error; the standby figure is measured

**Session:** this instance, 2026-12-13 20:30 to 2026-12-14 22:40 CET, evo-x2. It continues the 20:27 report of 2026-12-13 (metering) and covers the Pocket ID sign-in, the deploy attempts, the red Gatus check and its fix, the close-out, and what was read again at 22:00.

**Scope line.** Describes `cd74e5976` (`git rev-parse --short HEAD`, 2026-12-14 21:57:15). At 22:20 the working tree carried uncommitted edits of two other sessions (`modules/nixos/services/home-assistant.nix`, `modules/nixos/services/journal-import.nix`, `AGENTS.md`, three runbooks) beside mine.

**Verified here (read from the host between 22:00 and 22:30, each by a fresh command):**

| What | How | Reading |
| --- | --- | --- |
| Anchors | `readlink -f` of `/run/current-system` and of the profile | equal; newest generation `system-1053-link` |
| Home Assistant unit | `systemctl show home-assistant.service` | active, `NRestarts` 0, started 2026-12-14 04:27:20 |
| Sign-in component in the running config | `grep -c '^auth_oidc:' /etc/home-assistant/configuration.yaml` | 1 |
| Gatus "Home Assistant Sign-in" | `sudo -n sqlite3 -readonly /var/lib/private/gatus/gatus.db`, `endpoint_uptimes` | 60 of 60 in every hour from 08:00 to 21:00, 2 of 2 at 22:00; 109 of 109 results since 07:30 |
| The sign-in door from outside | `oidc-live-verify.py` through Caddy, 22:02 | `/auth/authorize` 302, welcome 302, redirect page 200, Pocket ID `authorize` 302 to its interaction, that page 200 |
| The owner's sign-in | Pocket ID `audit_logs`; Home Assistant `.storage/auth` (no token value read or printed) | `NEW_CLIENT_AUTHORIZATION` for `Home Assistant` at 07:31 and `CLIENT_AUTHORIZATION` one second later; owner account `Lars` carries `homeassistant` and `auth_oidc` credentials; a browser session of `https://hass.home.lan/` created 07:31:01, last used 14:36:50 |
| Power history | `sudo -n sqlite3 -readonly /var/lib/hass/home-assistant_v2.db` | hourly averages 24.3 to 24.8 W from 2026-12-13 15:03 to 2026-12-14 14:36; relay `off` 14:36:57, `on` 14:37:02; 0.0 W from 14:37:21 to 22:09 |
| Deploy attempts of today | `/var/log/systemnix-deploys/2026-12-14_*.log` | nine logs; results in the table under (d) |
| Guard trips | `journalctl -u memory-emergency-guard`, 24 hours to 07:08 | 186 trips; busiest process groups in the trip samples: agent pool 28, nix-daemon 20, sshd 16, user manager 13, `system-health-metrics` 9 |
| Queue | `scripts/backlog-flow.sh` | 3598 open rows (3593 at the start of this session); cap 3555 |
| Todo gate, docs | `bash scripts/check-todo-system.sh` | rc 0 after every edit of this report's session |

**NOT verified here:**

- **Style of my last document edits (22:07 to 22:30).** `nix fmt` could not evaluate the flake: another session's edit in progress fails to parse (`modules/nixos/services/home-assistant.nix:283:88`, `syntax error, unexpected ')'`). The edits up to 10:55 were formatted clean; the later ones are not checked.
- **The two red checks I keep naming.** `nix-import-lint` on another session's `platforms/nixos/rpi3/default.nix` and the `PAP_ICONS_DIR` control were last run by me at 02:31; I repeated them at 10:55 from memory and did not run them again.
- **The deploys of 14:30 and 21:59.** I read their summary lines only. The 21:59 one was still running at 22:02 (started with `DEPLOY_FORCE_PRESSURE=2`, "proceeding into the extreme band", "proceeding into a trip-recent window"); its outcome is not read.
- **Why a tool call of this session stood still from 03:44 to 05:54.** Same boot, no reboot; the cause was not investigated.
- **The dashboard after the passkey.** I hold the audit rows, the credential and the session times; the parallel session quotes the owner's confirmation ("Yes the login via Pocket ID seemed to have worked."). I did not see a dashboard.
- **The second display's draw, the plug's accuracy below 1 W, and who switched the relay at 14:36:57** (Home Assistant's browser session of the owner was last used seven seconds before; that is an inference).
- **Everything outside this task:** other hosts, CI, other services. Not looked at.

Related report of the parallel session, written at the same time on the same subject: `docs/status/2026-12-14_22-05_home-assistant-pocket-id-sign-in-closed-with-evidence-from-both-sides-…md` (uncommitted at 22:20). Where it states the sign-in is closed, my own reading at 22:25 agrees.

## Self-review: what did I forget, what could I have done better, what can I still improve

**What I forgot.**

1. **To read the first result of the new Gatus check.** I added a check, deployed it (through another session's deploy), and verified the sign-in door but not the monitor. My verification script's Gatus part crashed at 05:57 on an API that answers 401; I went on and found the red check only at 06:05, 97 minutes after it went red. It raised two alerts while the sign-in worked.
2. **"Is this deploy needed?" before 09:00.** The fix was already live since 07:40 (another session's raw switch). I had a gate, a frozen tree and a waiter, and fired without comparing the running system with the tree. Cost: eight minutes of battery, a redundant generation 1050, exit 3.
3. **The exact numbers.** I wrote "186 executions, 16 successes" for the red hours into three documents; 186 is the number of failures (202 executions). Found while collecting facts for this report and corrected (CHANGELOG, `docs/todo/pipeline.md`, `docs/agents/monitoring.md`; the earlier report has Addendum 5).
4. **To re-verify before repeating.** The two "still red on master" checks in my 10:55 summary were a memory of a 02:31 run.
5. **To say early that the gate would not open.** The owner wrote "do!" at 03:44; I answered that I was waiting. That other sessions forced three deploys through shut gates that day, so that waiting was a choice with a price, I said only at the end.

**What I could have done better.**

1. **Test a monitor against its real store before trusting it.** The twin session's comment "Gatus does not follow the 302" was an assumption; I carried it through port, lint and eval. One sqlite read after the first deploy would have shown it. A check that can never pass passed every build.
2. **Probe scripts with a known value.** Four sloppy probes cost time and one wrong lead: the walk resolved Pocket ID's relative `Location` against Home Assistant's origin (a false 404); a profile comparison of two differently shaped paths printed a false MISMATCH; a hash slice printed the same suffix for every generation; a trip count matched a name inside a pattern list and blamed `system-health-metrics` for 175 of 186 trips (it is the top process in 9).
3. **A conclusion from one observation.** At 22:02 I concluded from `/auth/providers` that the owner had not signed in. The owner had signed in at 07:31; the live provider list simply does not show it.
4. **Waiting four hours in the foreground.** Rule-correct, but a blocking poll is the weakest form of waiting: the turn had to be kept alive by hand, and the 03:44 to 05:54 standstill went unnoticed for two hours.
5. **The queue.** Earlier in this session I minted three queue rows against an exceeded cap; later I used library rows only.

**What I can still improve** is section (e); the concrete items are in (f).

**Did I lie?** No deliberate lie. Four statements were stronger than their evidence or simply wrong, each named above; none is left standing in a document.

## a) FULLY DONE

| Item | Evidence | Scope |
| --- | --- | --- |
| Home Assistant signs in through Pocket ID | commit `1f12ac09c` (2026-12-14 03:37:21); live since generation 1049 (unit start 04:27:20); door walked at 05:57, 06:1x, 10:50 and 22:02; Pocket ID client row `home-assistant\|1\|1`; owner's sign-in at 07:31:01 in Pocket ID's audit log and in Home Assistant's auth store | `modules/nixos/services/home-assistant.nix` (`services.home-assistant.pocketId.enable`, default on; client `home-assistant`; `auth_oidc` component linked; nine assertions; registry entry public with PKCE; rollback switch and break-glass URL documented) |
| Its guard rails | `CASES=homeassistant,homeassistant-control,controls bash scripts/negative-test-lints.sh` in the worktree, 01:17 to 02:31: 33 passed, 5 failed, all five explained (one harness form of mine, fixed and proven by hand; two checks that my fix later turned green; two of other sessions) | 19 negative legs and a control in group `homeassistant` of `scripts/negative-test-lints.sh` |
| Post-deploy smoke line "Home Assistant sign-in" | `PASS` in the deploys of 04:17, 09:00 and 14:30 (their logs) | `scripts/post-deploy-check.sh`, with a 30 second retry window (the component takes the login page 4 to 7 seconds after the listener) |
| Gatus check "Home Assistant Sign-in", second form | commit `48f23ec4e` (06:34:49); live since 07:40; `HEALTHY` at 07:44:38; 60 of 60 in every full hour from 08:00 to 21:00 | probes `/auth/oidc/callback`, expects 400 |
| Documentation of the sign-in | in `cd74e5976`: runbook `docs/services/home-assistant.md` (How to use it, Security, Measured, Rollback, Traps), `FEATURES.md` row, `docs/DOMAIN_LANGUAGE.md` row, `docs/agents/integration-registry.md` row, `README.md` Gatus count 352, CHANGELOG entry | all read back from HEAD at 22:12 |
| Lesson written down | `docs/agents/monitoring.md`, bullet "Gatus follows a 302" | next to the recipe for reading a check's verdict from sqlite |
| Metering (from the earlier part of the session) | sensors live: 1.255 kWh since 2026-12-13 15:03, 0.359 kWh today, 0.39 PLN today, 0.64 PLN this month (recorder, 22:03) | generation 1047 of 2026-12-13 17:07 |
| The standby figure | 0.0 W with the relay on, from 14:37:21 to 22:09 (7.5 hours); row ticked in `docs/todo/services.md`; answer in the runbook | recorder |
| Records | the 20:27 report with Addenda 3, 4 and 5; two library rows added (`gatus-pattern-lint` redirect rule in `docs/todo/pipeline.md`; Shelly `unknown` around switches in `docs/todo/services.md`); one decision row (no claim on ad-hoc work) | todo gate rc 0 |
| Scratch of this session | worktrees `wt17` and `wt-deploy` removed (`git worktree list` shows none of mine); no intent file; no background unit of mine | helper scripts remain under `~/.cache/home-assistant/` (see f) |

**The owner's original question, answered with the plug:** the display drew 24.3 to 24.8 W in every hour of 23.5 hours, night included. At 1.10 PLN per kWh that is about 0.65 kWh and 0.65 PLN a day, about 20 PLN a month, to run it around the clock. Its off state costs nothing the plug reports (0.0 W for 7.5 hours). So auto-off saves the whole pro-rata, about 20 PLN a month, and "both around the clock" costs about 40 PLN a month if the second display draws the same. The second display is not metered.

## b) PARTIALLY DONE

| Item | What works | What is open | Blocker | Effort |
| --- | --- | --- | --- | --- |
| The cost comparison of both displays | one display measured in both states | the second display has no plug; which off state the display is in since 14:37 is unknown (auto-off, or sleep for want of a signal) | a second plug, or the owner's word that the first display's figure is enough | S with a plug |
| Monitoring of the sign-in | three Gatus checks green; smoke line in every deploy | "Home Assistant Backend" accepts any answer under 500 (row in `docs/todo/services.md`: tighten to 200) | none | S |
| Post-deploy smoke on master | Home Assistant's three lines pass | four other lines failed in the 14:30 deploy (see d); the last two completed deploys exited 3 | owners of those services | M each |
| The sign-in row in `docs/todo/services.md` | ticked at 22:10 by the parallel session; my reading agrees | its verification text, written by me, still asks for `Pocket ID` in `/auth/providers`, which the live instance does not show | a one-line correction of a ticked row | S |
| Style of my last edits | edits to 10:55 formatted clean | the 22:07 to 22:30 edits unchecked (formatter blocked by another session's parse error) | a parseable tree | S |
| Energy counters across switches | totals come from the plug | the power sensor read `unknown` four times around switches on 2026-12-14; the hourly, daily and monthly meters may skip a delta | row added, library only | S to M |

## c) NOT STARTED

1. **Why `/auth/providers` lists only the local provider after a Pocket ID sign-in.** The rehearsal (2026-12-13 22:21) listed `Pocket ID` after one sign-in; the live instance does not. Not explained; low priority (the sign-in works), but it is a false lead for the next verifier.
2. **A first-result proof for new Gatus checks inside the deploy.** Today it is a manual sqlite read.
3. **A lint against redirect-asserting Gatus checks.** Row added, no code.
4. **A live answer to "what did auto-off save" on the dashboard.** Hours on and off per day, and the money for the off hours, are not derived from the power history.
5. **Metering the second display.**
6. **The onboarding secret files.** `~/.config/home-assistant/owner-account.txt` (the owner's Home Assistant password) and `api-token` (a long-lived script token) exist since 2026-12-13 11:45, mode 0600. Pocket ID works now; whether the password file should exist at all is the owner's call (question 2).
7. **The four red smoke lines and the collector** (Bank-Sync, Desktop, llama-chat router, Service Sanity CPU, `system-health-metrics`): rows of other sessions exist; I read state and did not work on them.
8. **Cause of the two-hour standstill of a tool call.**
9. **Backup decision for `/var/lib/hass`** (an open decision row).

## d) TOTALLY FUCKED UP

1. **A monitor that could never pass, written by this session.** The first form of "Home Assistant Sign-in" asserted `[STATUS] == 302` on `/auth/authorize`. Gatus follows the redirect to the endpoint's own host and port over https; the loopback port answers plain HTTP; every result was `status 0` with `http: server gave HTTP response to HTTPS client`. Red from 04:28 to 07:44: 202 executions, 186 failed, two alerts. Severity: a false alarm for 3 hours 16 minutes; no user impact; the door itself worked all along. Root cause: an untested assumption carried from the twin session and kept by me. Mitigation: fixed (`48f23ec4e`), green since 07:44:38; the lint is proposed.
2. **Deploy gates are a rule for some sessions and a suggestion for others.** Today's logs: 04:17 (forced, "proceeding anyway"), 14:30 (forced), 21:59 (forced, "into the extreme band against the twice-fatal evidence", "into a trip-recent window against the freeze-#40 evidence"), beside two refusals (03:48, another session's, and 06:58, mine; both exit 12) and four hours of waiting that ended in no window. Severity: the guard's doctrine (freeze #5, freeze #40) protects against a class of crashes this box has had; the override text itself cites a watchdog death. Root cause: policy, not code: any session may set the variable. Mitigation: none in code; question 1.
3. **A raw switch with no profile generation (07:39:57, another session).** `systemd-run`, `nh` `NixosActivate` switch, no deploy log, no generation between 1049 (04:37) and 1050 (09:05). It carried my Gatus fix live. Anchors agree again since the next deploys. The class is documented in AGENTS.md; it recurred.
4. **Four red post-deploy smoke lines at 15:00, all still open at 22:10:** `Bank-Sync - sync cycles failing since restart` (unit active since 10:35:22, `ERROR patch stream: render profiles` at 22:10:01), `Desktop - graphical session ACTIVE but polkit agent slot UNOWNED`, `llama-chat router - a model is LOADED at rest`, `Service Sanity CPU - crm-server.service=127%CPU`. Not caused by this session; both completed deploys since 09:00 exited 3, so the regression signal is lost while it lasts.
5. **A metrics collector trips and gets frozen by the guard.** `system-health-metrics.service` at 30 MB/s on 07:04:35; the guard stopped its process group; the run ended with `Failed with result 'timeout'` at 07:09:21. The same trip shut the deploy gate for me (exit 12 after a green battery). It is the top process in 9 of 186 trips of that day. Rows exist (`docs/todo/monitoring.md`: "a metrics collector must not be able to fail a switch").
6. **Storm and gate, the whole day.** 186 guard trips in 24 hours; hourly counts of 10 to 23 between 21:00 and 03:00; at 22:02 a trip one minute old, io PSI 90, load 144, while a forced deploy ran.
7. **Home Assistant's journal noise.** 21 `ERROR` lines per start (`apple_tv`, `cast`, `husqvarna_automower_ble`: packages not in the build). Known, decision row open.
8. **Observed at 22:20, not mine:** `modules/nixos/services/home-assistant.nix` in the shared tree did not parse (line 283, another session mid-edit; a display-telemetry block of about 229 new lines). While that lasts every evo-x2 evaluation of every session fails at this module.

## e) WHAT WE SHOULD IMPROVE

| What is suboptimal | Impact | Fix |
| --- | --- | --- |
| A new monitor is "done" when it builds | a check that can never pass shipped and alarmed for three hours | `scripts/post-deploy-check.sh`: for every Gatus endpoint this generation adds or changes, wait for its first result (up to three intervals) and read it from `gatus.db`; print it with the smoke lines |
| Nothing stops a redirect-asserting Gatus check | the same class recurs | `gatus-pattern-lint`: fail `[STATUS] == 30x` and `[HEADERS] Location` in a registry check, with a negative leg (row added) |
| The deploy gate is bypassable by one variable | rule-following sessions lose hours; the guard's evidence is ignored three times a day | owner decision (question 1); if the override is to be rare, let `deploy.sh` accept it only with an owner token file that a session cannot create |
| No gate wait inside the deploy itself | hand-written waiters in every session (this one wrote two) | `deploy.sh --wait-for-gate` with the last-trip logic (queue row exists for `deploy-when-quiescent.sh --fire`) |
| No "already live" check before a deploy | one redundant deploy today | `deploy.sh` prints at entry whether the tree's toplevel equals the running system's deriver, and refuses without a flag |
| No claim on ad-hoc module work | two sessions built the same change for an hour | decision row added (`docs/todo/pipeline.md`) |
| Gatus reading is a recipe in a document | my script crashed on the API first | a committed `scripts/gatus-read.sh <name>` wrapping the sqlite recipe |
| Verification scripts live in a cache directory | the next session rewrites them | move `oidc-live-verify.py` and the sqlite reader into `scripts/` behind the manifest port |
| Onboarding secrets stay on disk after their job | a plaintext owner password in `~/.config` | owner decision (question 2); then delete, or move to sops |
| The dashboard does not answer the owner's question | the answer is in a runbook | sensors "hours on today", "hours off today", "saved by auto-off this month" from the power history, and a dashboard tile |
| `nix fmt` needs a parsing tree | three edited documents unchecked | run the formatter from a worktree when the shared tree is mid-edit, or format Markdown with the pinned `dprint` binary directly |

## f) Things to get done next (ranked; "routed" says where the item went)

Harvest: the queue is at 3598 open rows against a cap of 3555, so nothing new went into `TODO_LIST.md`. Seven follow-ups of this report are library rows (items 2, 3, 4, 5, 6, 20, 28: three under the Home Assistant rows of `docs/todo/services.md`, four in `docs/todo/pipeline.md`, each titled with the owed queue twin). Items 7, 8 and 18 wait on the owner's answers below; the rest are covered by open rows of other sessions or belong to the session that owns the failure. Deliberately not harvested: item 22 (a committed reader script; fold it into item 3), item 24 (cause of the standstill; no owner and no reproducible case), item 30 (scratch), because they are notes to whoever picks up items 3 and 24.

| # | Task | Impact | Effort | Category | Routed |
| --- | --- | --- | --- | --- | --- |
| 1 | Correct the verification text of the ticked sign-in row (no `Pocket ID` in `/auth/providers`) | Low | S | Documentation | here; the row is `docs/todo/services.md` "the owner's first sign-in through Pocket ID" |
| 2 | `gatus-pattern-lint`: refuse redirect-asserting registry checks, with a negative leg | High | M | Quality | library row, `docs/todo/pipeline.md` |
| 3 | Post-deploy: prove the first result of every added or changed Gatus check from `gatus.db` | High | M | Quality | library row, `docs/todo/pipeline.md` |
| 4 | Home Assistant: find what reads `unknown` around switches; pin the plug's address; compare total, daily and monthly energy across one switch | Medium | S to M | Bug | library row, `docs/todo/services.md` |
| 5 | Home Assistant: explain why `/auth/providers` lists only the local provider after a Pocket ID sign-in | Low | S | Bug | library row, `docs/todo/services.md` |
| 6 | Home Assistant: hours on, hours off and the money saved by auto-off, as sensors and a dashboard tile | Medium | M | Feature | library row, `docs/todo/services.md` |
| 7 | Meter the second display with a second plug | Medium | S | Feature | question 3 |
| 8 | Delete or relocate the Home Assistant onboarding password file and the script token | Medium | S | Security | question 2 |
| 9 | Tighten the Gatus "Home Assistant Backend" check to a 200 answer | Low | S | Quality | open row, `docs/todo/services.md` |
| 10 | Decide the backup of `/var/lib/hass` (auth store, recorder) | High | M | Decision | open row, `docs/todo/services.md` |
| 11 | Stop the discovery errors of integrations whose packages are not in the build | Low | S | Cleanup | open decision row |
| 12 | Home Assistant 2026.12.2 (orjson lock move) and 2027.2 (YAML `http:` removed) | Medium | M | Watch | two open watch rows |
| 13 | Post-deploy smoke `Bank-Sync`: sync errors since restart | High | M | Bug | owner action pending (Wise SCA); open rows in `docs/todo/services.md` and `TODO_LIST.md` |
| 14 | Post-deploy smoke `Desktop`: polkit agent slot unowned | Medium | M | Bug | open rows in `docs/todo/desktop.md` and `TODO_LIST.md` (one blocked on the owner) |
| 15 | Post-deploy smoke `llama-chat router`: a model loaded at rest | High | M | Bug | llama rows in `docs/todo/ai-stack.md` (not checked for an existing row) |
| 16 | Post-deploy smoke `Service Sanity CPU`: `crm-server` above one core for ten seconds | Medium | S | Bug | its own project; not routed here |
| 17 | `system-health-metrics`: a collector must not trip the guard nor be frozen into a timeout | High | M | Bug | open rows in `docs/todo/monitoring.md` and `docs/todo/stability.md` |
| 18 | Deploy gate policy for the pressure override | High | S | Decision | question 1 |
| 19 | Gate wait with last-trip logic for `deploy-when-quiescent.sh --fire` and `deploy.sh` | High | M | Quality | queue row exists |
| 20 | "Already live" check at the start of a deploy | Medium | S | Quality | library row, `docs/todo/pipeline.md` |
| 21 | Raw switch without a profile generation: make the anchor check run after every switch, whatever started it | High | M | Quality | class documented in AGENTS.md; rows in `docs/todo/stability.md` |
| 22 | A committed `scripts/gatus-read.sh` and a committed Home Assistant sign-in walk | Medium | S | Cleanup | here (e) |
| 23 | `nix fmt` on the documents edited after 10:55 | Low | S | Documentation | here, once the tree parses |
| 24 | Find the cause of the two-hour standstill of a tool call (03:44 to 05:54) | Low | S | Investigation | here |
| 25 | Queue: close at least 43 rows before any new queue row | Medium | M | Process | the ratchet row in `TODO_LIST.md` |
| 26 | `nix-import-lint` (rpi3 netbird reference) and the `PAP_ICONS_DIR` control | Medium | S | Bug | other sessions; last seen 02:31 |
| 27 | Re-read the Gatus count in `README.md` and `docs/DOMAIN_LANGUAGE.md` at the next deploy (352 at 06:3x; other sessions add checks) | Low | S | Documentation | the `doc-counts` check |
| 28 | Negative leg that pins the sign-in check to `/auth/oidc/callback` with `[STATUS] == 400` | Medium | S | Quality | library row, `docs/todo/pipeline.md` |
| 29 | Re-anchor check after tonight's forced deploy (21:59) and read its smoke summary | High | S | Verification | the session that started it |
| 30 | Trash the helper scripts under `~/.cache/home-assistant/` once items 22 and 24 are done | Low | S | Cleanup | here |

## g) Questions I cannot answer myself

1. **The deploy gate.** Three deploys today went through shut gates with `DEPLOY_FORCE_PRESSURE=2`, one "into the extreme band"; my two attempts were refused and I waited four hours for a window that did not come. I cannot see who is allowed to force, and the rule in AGENTS.md says only that it exists. Should the override be yours alone (for example `deploy.sh` accepts it only when a token file exists that a session cannot create), or may any session force when it has waited long enough, and if so after how long?
2. **The Home Assistant password file.** `~/.config/home-assistant/owner-account.txt` holds the owner's Home Assistant password in clear text since the onboarding, beside a long-lived script token. Pocket ID sign-in works, and the password page stays reachable as the break-glass door. Delete the password file (then that door needs a password only you know), or keep both because agents' scripts use the token?
3. **The second display.** It has no plug, so "both around the clock" (about 40 PLN a month) assumes it draws what the first one draws. Do you want it metered (where does a second plug go, and is there one), or is the first display's figure enough for the decision?

## Files and scratch

- Edited and left for the auto-commit daemon: `CHANGELOG.md`, `docs/services/home-assistant.md`, `docs/agents/monitoring.md`, `docs/todo/services.md`, `docs/todo/pipeline.md`, the 2026-12-13 20:27 report (Addendum 5), this report.
- Read only: Pocket ID and Home Assistant stores through read-only sqlite and a JSON read that prints no token; Gatus sqlite; the recorder; deploy logs; the guard's journal.
- Scratch of this session that remains: `~/.cache/home-assistant/` (helper scripts and logs; no secret in them). The twin session's worktree and its two root-owned scratch directories were gone at 22:12; I did not remove them.
