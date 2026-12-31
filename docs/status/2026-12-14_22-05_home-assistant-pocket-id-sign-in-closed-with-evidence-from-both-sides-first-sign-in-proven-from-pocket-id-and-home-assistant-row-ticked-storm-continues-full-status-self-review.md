# Home Assistant signs in through Pocket ID: closed with evidence from both sides, the row is ticked; the storm goes on

**Session:** this instance, 2026-12-14 05:49 to 22:10 CET, evo-x2. The build and the first deploy are in the 05:49 report of the same day (`docs/status/2026-12-14_05-49_home-assistant-pocket-id-sign-in-…`); this report covers what came after and sums the whole task up.
**Task (the owner's words):** "Can you make Home Assistant work with Pocket ID?"
**Outcome in one line:** it works and is proven from both sides: Pocket ID's own log holds the owner's authorization for Home Assistant at 07:31:01, Home Assistant's session of the owner began the same second and was in use until 14:36:50, the owner confirmed it, and the monitoring of the sign-in has been green since 07:44.

Self-review: every "live" claim was read from the host at 22:05 unless it says otherwise. One statement in my last message to the owner was stronger than its evidence (section d, item 1).

## 1. Evidence (read 22:05)

| Question                                          | Reading                                                                                                                                                                                                                                                                                                                                                   |
| ------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Did the owner sign in through Pocket ID?          | Pocket ID's audit log: `NEW_CLIENT_AUTHORIZATION` and `CLIENT_AUTHORIZATION` for the client "Home Assistant" at 2026-12-14 07:31:01, one refresh session, still active. Home Assistant's auth store: the owner account `Lars` carries the `homeassistant` and the `auth_oidc` credential. The owner: "Yes the login via Pocket ID seemed to have worked." |
| Did the dashboard session work after the sign-in? | Home Assistant's browser session for `https://hass.home.lan` was created at 07:31:01 and last used at 14:36:50 (a token of kind `normal`, read without its value)                                                                                                                                                                                         |
| Is the sign-in door open?                         | `GET /auth/authorize?…` with Caddy's headers answers `302` to `https://hass.home.lan/auth/oidc/welcome?…` (read at 11:2x, generation 1052)                                                                                                                                                                                                                |
| Is it watched?                                    | Gatus "Home Assistant Sign-in": latest result 22:04:38 succeeded (status 400 on `/auth/oidc/callback`), 0 failures in the last 60 results. Live config read from the unit's `GATUS_CONFIG_PATH`                                                                                                                                                           |
| Is the deploy sound?                              | profile generation 1053 equals `/run/current-system`; `home-assistant` runs since 04:27:20; no auth error in its journal since                                                                                                                                                                                                                            |
| Does the script token still work?                 | `systemnix-scripts` (long-lived token) last used 2026-12-14 06:00:02, its nightly use                                                                                                                                                                                                                                                                     |

## 2. a) Fully done

1. The feature: Home Assistant signs in through Pocket ID (layer 1), public client with PKCE, plain vHost, owner-only by username linking, the password page kept as the break-glass login. Live since generation 1049 (04:27:20), now on 1053.
2. The rehearsal before the deploy (mock provider and the real Pocket ID, in the unit's sandbox), the config gate, the negative legs, the docs. Details: 05:49 report.
3. The owner's sign-in, proven from Pocket ID's log, Home Assistant's store and session tokens, and the owner's own words.
4. The Gatus check: the first form followed the redirect and failed (one false Discord alert at 04:30:01); the second form probes the component's own route. Green since 07:44; 0 failures in the last 60 results at 22:05.
5. The queue: the row "Home Assistant: the owner's first sign-in through Pocket ID (the last unverified step)" (`docs/todo/services.md`) is ticked at 22:10 with the evidence above; the TODO gate answers `OK: TODO queue/library structure clean` (rc 0). The earlier deploy row was removed by the other instance's session at 10:57.
6. The runbook's **Live** line names the sign-in and the Gatus state (written by the other instance's session).
7. Cleanup: my three worktrees are removed (their diffs kept under `~/.cache/hass-pocket-id/proof/`), every scratch root and scratch unit is gone.
8. The 05:49 report carries a dated update block (11:20).

## 3. b) Partially done

1. **Sign-out behaviour.** Read from the component's source only: it has no sign-out code. Whether "Log out" in Home Assistant lets the next visit straight back in depends on how long Pocket ID keeps its session, which I did not read, and on nothing I tested.
2. **`/auth/providers` with a sign-in cookie** was shown in the rehearsal; live it was read without the cookie only (it then lists the local provider alone, by design of Home Assistant).
3. **The exit codes 3 of the deploys at 09:00, 09:23 and 10:21** were not read. The 10:21 log has no Home Assistant line beside its PASS lines, so nothing says they concern this service.
4. **The rehearsal harness** (`mock_idp.py`, `browser.py`, `scratch.sh`, logs; 668 KB) exists only under `~/.cache/hass-pocket-id/proof/`. The runbook does not point at it, so nothing dangles, but the tool is lost with the next cache cleanup.
5. **The 05:49 report's follow-ups:** none harvested by me. Done by the other instance's session: the row and the runbook line. Open, see section f.

## 4. c) Not started

1. The owner's two decisions (section g).
2. Second person's access, the companion app, a component watch at each Home Assistant bump, the backup row for the auth link, the leg tightening, the sign-out note in the runbook: section f, items 7 to 13.
3. Two lessons into the repo's agent guides (twin check; how to read one Gatus result): section e, items 1 and 4. Not harvested: the owner asked for a report and a stop, and both are one-line additions the owner may want to word differently.

## 5. d) What went wrong

**This segment**

1. I told the owner, as a fact, that "Log out" lets the next visit straight back in. I had read the component's source and nothing else. It should have said: expected, not verified.
2. I closed on "seemed to have worked" plus the credential in the store. Pocket ID's own log, the stronger proof, was one query away and I ran it only tonight.
3. I guessed four wrong paths for the Gatus config file before reading `GATUS_CONFIG_PATH` from the unit's environment, which was the first thing to read.
4. In the 11:20 update block I wrote the owner's sign-in time as "about 07:35" (the time of the reply). The sign-in was at 07:31:01.
5. I did not read the exit-3 codes of three deploys I cite.

**The whole task (detail in the 05:49 report)**

6. A second instance of this conversation worked on the same task beside me for about three hours before I noticed. It landed the better version and closed the row and the runbook; my parallel evals and harness runs added load to an I/O storm for nothing.
7. I resumed on a stale base and wrote an onboarding provisioner that was already moot.
8. Five defects in my first render, each caught by a proof, none by reading.
9. The first Gatus check of the sign-in (the twin's and mine alike) expected a 302 and forgot that Gatus follows redirects; the owner got one false alert at 04:30.

## 6. e) What to improve

1. **A twin check after every resumption.** The plan tombstone covers plan files only. Proposed bullet for AGENTS.md, "Session Discipline": "Resumed after an interruption: before repeating a step, look for a second instance on the same topic: `ls -dt ~/.cache/*/<topic>*`, `git worktree list`, and `pgrep -af <topic>`. From 2026-12-13 22:00 two instances of one conversation built the same change for three hours under an I/O storm; one `ls` would have shown it."
2. **Prove a user's step from the system's side too**, before asking and after a hedged answer: the IdP's audit log and the app's session record settle "seemed to" without a second question.
3. **Say "not verified" when it is not**, in user-facing messages as in reports.
4. **Read the unit's environment first** (`systemctl show <unit> -p Environment`): it names the config path. For Gatus results the scriptable read is the database (`/var/lib/private/gatus/gatus.db`, table `endpoint_results`; the HTTP API answers 401 without a token). One line in `docs/agents/monitoring.md` would save the next session the search.
5. **A Gatus check on a route that redirects must probe the leaf route** with its own status; Gatus follows a 302 to its own host and fails. One line beside the `gatus-pattern-lint` rule.
6. **Keep the rehearsal harness** beyond the cache: archive it (the repo carries no Python scripts) or port it.
7. **A scratch directory for a unit with `PrivateTmp=yes` lives under `/var/lib`**, and `gio trash` refuses `/var/tmp`; one line in the runbook's traps.

## 7. f) Next (ranked)

1. Owner: change the break-glass password under Profile (it was generated by an agent session on 2026-12-13), or decide on item 2.
2. Owner: keep the local password account, or disable it so Pocket ID is the only way in (Pocket ID down would then close Home Assistant).
3. Owner: the other instance of this conversation still writes under `~/.cache/home-assistant/` (22:04); say whether it goes on and who removes its worktrees `wt13` and `wt15`.
4. Add the twin check to AGENTS.md (text in e1).
5. Add the Gatus-result read to `docs/agents/monitoring.md` (e4).
6. Add the redirect rule beside the Gatus pattern lint (e5).
7. Test sign-out once (owner) and write the result into the runbook's "How to use it": Home Assistant's "Log out" against the Pocket ID session.
8. Archive or port the rehearsal harness (e6).
9. Companion app: sign in once from the phone (same door, another client id); untested.
10. Second person's access, if wanted: a Home Assistant account with that person's Pocket ID username comes first (`require_existing_user` denies everyone else).
11. The existing watch row for the next Home Assistant bump gets one sentence: the `auth_oidc` component is a custom integration outside Home Assistant's support; read its journal line after each bump.
12. The backup row for `/var/lib/hass` now also covers the `auth_oidc` link and the settings store; say so in that row.
13. Tighten the negative leg `oidc-component-unlinked` to the config gate's exact report line.
14. Read the exit-3 codes of the 09:00, 09:23 and 10:21 deploys (not Home Assistant's, by their logs).
15. Session length: if the owner is signed out more often than wanted, read Pocket ID's session lifetime before touching Home Assistant.
16. Runbook traps: the scratch rule (e7).
17. Confirm at the next nightly run that `systemnix-scripts` is still used (06:00; last seen 2026-12-14).
18. Nothing to do: the ticked row leaves with the next prune pass to CHANGELOG.
19. Optional, owner: one line in the Discord channel that the 04:30 "Home Assistant Sign-in" alert was a false alarm of a check that was replaced.

## 8. g) Questions for the owner

1. Should the local password account stay as the break-glass login (then please change the agent-generated password), or should it be disabled so that Pocket ID is the only way in?
2. The other instance of this conversation was still writing under `~/.cache/home-assistant/` at 22:04. Is it meant to go on, and may I remove its worktrees once it is done?
3. Do you want the Home Assistant phone app on this instance? Its sign-in uses the same door with another client id and has not been tested.
