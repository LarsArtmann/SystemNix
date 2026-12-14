# Home Assistant metering is finished and live: plug on the LAN, instance onboarded, template fix and module dashboard deployed as generation 1047; standby figure still unmeasured, discovery error noise open (full status and self-review)

**Scope.** This report covers one chain of work on evo-x2, from the morning status report (10:23) to 20:40: the Shelly Plug M Gen3 behind an LG display, the Home Assistant instance that meters it, the template fix for the zero-forever defect, the "Energy cost" dashboard, and the deploy that carried both. Other services appear only where the deploy battery or the activation named them.

## What was verified, and how (report time 20:27 to 20:45 CET, HEAD `d3302c474`)

| Claim | Command or artifact | Result |
| ----- | ------------------- | ------ |
| Generation | `readlink /run/current-system`, `readlink /nix/var/nix/profiles/system` | both `dkk65zclk…-nixos-system-evo-x2-27.05.20261209.a349d4b`, profile `system-1047-link` (the rev `343e26c5b` built at 15:45) |
| Unit | `systemctl show home-assistant.service` | `active`, `Result=success`, `NRestarts=0`, started 16:43:35 |
| Sensors | `live-add-shelly.py --read` (`GET /api/states` with the off-repo token) | 25.0 W, 0.81 kWh, cost today 0.15 PLN, 0.66 PLN per day and 20.09 PLN per month at this power; cycles daily 0.134 kWh, hourly 0.012 kWh, monthly 0.134 kWh |
| Plug | `plug-verify-lan.py 3` (`Shelly.GetStatus` at `192.168.1.153`, no credentials) | on the LAN for 32014 s (8 h 53 min), rssi -41, 24.8 W, 809.9 Wh since it was first powered, relay on |
| Journal since the unit's start | `journalctl -u home-assistant.service --since "2026-12-13 16:43:35"` | 1872 lines: 0 `Received invalid sensor state`, 0 template errors, 0 `Setup failed`, 0 `Invalid config`; 60 `ERROR` lines, all discovery noise (section d, item 1) |
| Onboarding | `GET /api/onboarding`, `analytics/preferences` | all four steps done; preferences `base`, `usage`, `statistics`, `diagnostics`, `snapshots` all false |
| Dashboard | websocket `get_panels`, `lovelace/dashboards/list`; screenshots `final2-energy-cost.jpg`, `final3-history.jpg` through a headless browser | panel `/energy-cost` in mode `yaml`, "Energy cost", in the sidebar; eight tiles and two graphs with live values on the two tabs |
| Repair issues | websocket `repairs/list_issues` | three: the orjson update alert (open, true), the plug's open access point (ignored), one more not read in full |
| Power since the plug was added | `GET /api/history/period/2026-12-13T15:03:00+01:00` on `sensor.metered_plug_power` | 268 samples to 20:29: minimum 0.0 W (the one value before the 15:03 restart), maximum 25.6 W, nothing between 0.1 and 15 W |
| Nix lint of the tree | `nix build --no-link --keep-going .#checks.x86_64-linux.statix .#checks.x86_64-linux.deadnix` in a detached worktree at `d3302c474` | rc 0 |
| Earlier in the session, from logs | `neg-wt11.log` (15 passed, 0 failed, 15:40:55), `build-wt12.log` (rc 0, 15:45:14), `deploy-wt12-console.log` (16:34:13 to 17:07:10, rc 0, `✓ Boot-entry anchored`) | the harness, the toplevel build and the deploy of the rev that runs now |

**Not verified here:**

- The display's standby draw. It never slept while the plug was metering: 15 to 25.6 W for five and a half hours this evening. The saving of an auto-off display cannot be computed from measurements yet.
- The nine units the activation reported as failed (pim-sync, bank-sync, service-health-check, nix-optimise, inboxclean-sync, forgejo-restore-drill, cvagent-scan, borgbackup-job-hetzner, bank-sync-rev-drift) and the two failing smoke checks of the battery (sshd at 238 % CPU, clickhouse at 1758 journal lines a minute). They were read, not investigated.
- Whether master after `343e26c5b` is deployed: it is not. Generation 1047 is `343e26c5b`; HEAD is `d3302c474`. Nothing of Home Assistant is missing from the running generation; other sessions' commits since 15:42 are.
- The whole negative-test suite (only the two Home Assistant groups ran), `nix flake check --no-build --all-systems`, and shellcheck on the four harness lines added (the file parsed and executed all legs).
- Whether any Gatus alert about Home Assistant reached Discord. Not read.
- A sign-in with the password in a real browser. The screenshots used the script token set into the page's storage; the password file was written by the onboarding script and never typed.
- The third repair issue (the output was cut after the first two).

## The request, in one line

The owner wants Home Assistant to meter one LG display through a Shelly Plug M Gen3 and to answer what running both displays around the clock costs against leaving one in auto-off. The standing instruction was to break it down, execute and verify one step at a time, and keep going until everything works.

## Where it stands

| Part | State |
| ---- | ----- |
| Cost answer at the measured draw | One display at 25 W: 0.66 PLN a day, 20.09 PLN a month, about 241 PLN a year (price 1.10 PLN per kWh). Two displays, if both draw 25 W: about 40 PLN a month. Only one is measured. |
| Metering | Live since 15:03. Continuous through the deploy restart (the cycle meters kept their values). |
| Owner's part left | Sign in at `https://hass.home.lan` as `lars` (password in `~/.config/home-assistant/owner-account.txt`), read "Energy cost". |
| Deployed | Generation 1047: template fix and module dashboard. |
| Open | Standby figure, discovery error noise, package bump to 2026.12.2 (orjson alert), backup decision, Gatus check wording, router page cache with the keys. |

## a) FULLY DONE

1. **The plug is on the LAN Wi-Fi.** Joined 11:29 with the 2.4 GHz key from the router page cache (the key stored on the plug was wrong). Verified again at 20:27: uptime 32014 s, `got ip`. The temporary profile `shelly-plug-setup` on evo-x2 is deleted (15:25, `nmcli connection delete`, rc 0).
2. **The instance is onboarded.** Owner account `lars` (11:45), analytics step closed, `core_config` and `integration` steps closed through the API (15:13). All four steps read done; the preferences that would send anything are all false.
3. **The plug's Shelly entry exists and the sensors read.** Entry created 15:03 (`create_entry` 200 in 1.0 s). On generation 1046 the old templates stayed at 0.0 until one restart of the unit (third reproduction, then 24.6 W). On 1047 the fixed templates read from the first start.
4. **The template fix is in master and deployed.** Commits `e92964f1a` and `dd57d0b69` (module and harness), harness 14 passed, 0 failed (`neg-wt9.log`, 11:21). The templates walk `states.sensor` by config-entry domain and device, sum power per device, take the largest energy reading per device, and render `{{ none }}` until a number exists.
5. **The "Energy cost" dashboard is declared in the module and deployed.** Commit `c385b0b12`: `lovelace.dashboards."energy-cost"` in YAML mode, the file rendered from Nix (`/etc/home-assistant/energy-cost.yaml`), linked into `/var/lib/hass` at every unit start, and an assertion that fails the eval when the dashboard names an entity the module does not define. Harness leg `dashboard-unknown-entity` in `343e26c5b`. Live: panel mode `yaml`, screenshots of both tabs.
6. **The deploy.** `gate-then-deploy.sh` waited from 15:46 and fired at 16:34:13, the first minute of the third 60-minute trip-free window of the day; rc 0 at 17:07:10; profile and boot entry anchored (`✓ anchor repaired`, `✓ Boot-entry anchored`). Battery: `Home Assistant (localhost:8117) (200)`, `Home Assistant backend (200, onboarding finished)`.
7. **Documentation.** Runbook `docs/services/home-assistant.md` (Live line, sensors, dashboard section, seven measured rows, eight traps, security, verification), `docs/services/router.md` (the PSK is served by the page; admin page unreachable from evo-x2), `docs/DOMAIN_LANGUAGE.md` (Metered plug), `FEATURES.md` (row 77 now ✅), `CHANGELOG.md`, `AGENTS.md` (the signed-in page check), the two earlier reports (annotations appended), `docs/status/README.md`.
8. **Queue.** The onboarding row in `docs/todo/services.md` is closed; three follow-ups were queued during the session.
9. **Hygiene.** Router page cache 0600 in a 0700 directory (was 0644); the headless browser profiles that held the script token are trashed and purged from the trash (`trash-list` count 0); the worktrees of this task are removed; 1.8 GB of scratch (`upstream/`) and the rehearsal homes are in the trash.
10. **Lint.** `statix` and `deadnix` tree checks green at `d3302c474`, run at report time because the auto-commit daemon skips the pre-commit hook.

## b) PARTIALLY DONE

1. **The owner's question, the measured half.** Works: on-power 25 W and its cost. Open: the standby draw and the saving of auto-off. Blocker: the metered display has not slept since the plug was added; it may be the display that never auto-offs. Effort: S once it sleeps (read the History tab or the minimum of `sensor.metered_plug_power`), or move the plug to the other display for a night.
2. **The deploy battery.** Works: the service's own checks pass. Open: two smoke checks failed and the activation ended with exit code 4 on nine units of other services; none read beyond their names. Effort: M, and not this service's.
3. **Running generation against master.** Generation 1047 is `343e26c5b`; master is at `d3302c474`. A later deploy carries the rest. Effort: one deploy window.
4. **Gatus "Home Assistant Backend".** Still "under 500" (passes for a rebuilt instance too). Queued today as a ready row.
5. **Backup of `/var/lib/hass`.** Nothing irreplaceable, nothing backed up. Queued as a decision.

## c) NOT STARTED

| Item | Why not | Still wanted? |
| ---- | ------- | ------------- |
| Standby, SDR and HDR readings of the display | Needs the display in those states; every reading so far is "on" | Yes, it is the other half of the question |
| Home Assistant's Energy dashboard | The `energy` component is shipped and not configured; the six sensors and the dashboard answer the question | Owner's call (question of the 10:23 report, still open) |
| A plug for the second display | Only one plug; a real figure for the second display needs its own | Owner's call |
| Delete or move the router page cache that holds both Wi-Fi keys | Owner's data | Yes (queued, blocked on the owner) |
| The owner's own password and the fate of the script token | Owner's choice | Yes |
| Home Assistant 2026.12.2 (orjson alert) | Needs a nixpkgs lock move; watch row exists | Yes, with the next lock wave |
| The nine failed units of the activation | Other services, not investigated | Their own rows decide |

## d) TOTALLY FUCKED UP

1. **A healthy unit logs an `ERROR` about every four minutes.** 60 lines in 3 h 44 min since 16:43: `apple_tv` 28, `cast` 2, `husqvarna_automower_ble` 1, and `Task exception was never retrieved` 29. Severity: low for function, real for diagnosis (any error-rate alert on this journal is useless, and a genuine error drowns). Root cause: `default_config` keeps discovery running; it meets devices on the LAN and calls config flows of three integrations whose Python packages (`pyatv`, `pychromecast`, the husqvarna dependencies) are not in the nixpkgs package; the handler raises `UnknownHandler` inside a task nobody retrieves. Mitigation: none; documented in the runbook since 2026-12-11 as noise. Not fixed: the fix is a decision (ship the packages, or drop those integrations from discovery).
2. **I produced an error burst myself at 15:10.** Completing onboarding through `POST /api/onboarding/core_config` set up four integrations; three cannot load on this build (`metno`, `radios`, `gtts` missing): two flows never started, `google_translate` got an entry in `setup_error`. Cleaned at 15:14 (entries deleted, journal quiet afterwards). Root cause: I called the step without reading what it does on a trimmed package set.
3. **A rebuilt instance is not safe to onboard from the browser.** The first-run dialog ends with that same step, so an owner who clicks through it gets the errors of item 2 and a failed integration under Settings. The runbook now says to finish through the API; nothing in the module prevents it.
4. **The plug's local API has no authentication.** Reads need no credentials (verified today); a `Switch.SetConfig` was accepted without credentials on 2026-12-11 (runbook). Any device on the LAN can switch the relay, which powers the display, or change the plug's Wi-Fi settings. Severity: low on a home LAN, not nothing. Mitigation: none. Fix is the owner's decision (the device's own authentication, a firewall rule, or accept).
5. **Both Wi-Fi keys sat in a world-readable file for six weeks.** `/data/backups/router-audit-2026-10-29/router-review-cache-20261030-0412.tar.gz` (0644 in 0755, 2026-10-30 to 2026-12-13). Permissions fixed today; whether the keys rotate is the owner's call.
6. **The switch ended with exit code 4.** Nine units of other services failed to start between 16:43 and 17:00. The deploy's recovery anchored profile and boot entry, so the generation is safe. Of the nine, `bank-sync-rev-drift` and `borgbackup-job-hetzner` have no row in `docs/todo/services.md` (grep count 0 at 20:45); the other seven have.
7. **Two post-deploy smoke checks failed** (`§18 Service Sanity`: sshd at 238 % CPU, clickhouse at 1758 journal lines a minute) and one is `STORM-SUSPECT` (CV browser render). Read as post-switch storm; not investigated.
8. **The session ran too long twice.** It was cut for length at the first resume and compacted once (138 messages, about 104000 tokens). Early outputs were far larger than needed.

## What did I forget, what could I have done better, what can I still improve

**Forgotten or done late**

- To read the handler before calling an onboarding step (item d 2).
- To lint my own Nix. The daemon commits with `--no-verify`, so the 145 lines added to the module reached master and a deploy without `statix` or `deadnix`; both ran at report time, green. Had they not been green, the fix would have needed another deploy window.
- To re-check that ignoring the plug's repair issue took effect. The call answered success at 15:32; I confirmed `ignored: true` only at 20:35.
- To look for a standby reading earlier. The power history says the display never slept; I noticed at report time.
- To ask whether the repo already has a patient deploy path before writing `gate-then-deploy.sh`. It has (`scripts/deploy-when-quiescent.sh --fire`); mine was a weaker private copy, and the deploy ran under it. The repo script has no guard-trip wait either (grep 0 lines), which is the gap that cost 2 h 41 min today.
- To check whether a Gatus or Discord alert fired for Home Assistant.
- Small slips, all caught: a wrong hour in an annotation header (corrected), a cleanup command that would have deleted my own verification script (blocked by the shell guard), a History-tab screenshot that captured the Cost tab (the tab has an index URL, re-taken), a history query written outside its session (re-run).

**Could have been done better**

- The dashboard declaratively from the start. I built it as runtime state through the websocket API at 15:09 and again in the module at 15:21. The module's own rule says that whatever does not depend on the plug's entity ids is declarative.
- Outputs: most tool output before 14:00 was printed whole. Cutting every read to the needed lines would have saved a large share of the context that got compacted.
- The build of `d7978e2fd` (31 minutes) was obsolete the moment the dashboard joined the change. Deciding the scope of the deploy before building would have saved one toplevel build.
- Proof by effect before prose: the restart workaround was called "inferred" for five hours while one restart would have measured it (it took 40 seconds at 15:03).

**Can still improve** (section e and f carry these as work items)

- The discovery noise, the first-run side effects and the plug's open API are three small design gaps in a service that otherwise works.
- The dashboard's second tab will stay empty until the first day closes; fine, but the runbook should say so.
- The module has no unit-level test of the link step for the dashboard file (the live start proves it once).

## e) WHAT WE SHOULD IMPROVE

| # | What is suboptimal | Impact | Fix |
| - | ------------------ | ------ | --- |
| 1 | Daemon-committed Nix reaches a deploy without `statix`/`deadnix`: CI is red and the hook is skipped | A lint debt can land in a generation unnoticed | A leg in the pre-deploy battery that builds the two tree checks of the rev being deployed (queued) |
| 2 | `scripts/deploy-when-quiescent.sh` does not know the memory guard's 60-minute window | A fire into a shut gate is refused (rc 12); today the gate was shut from 14:27 to 16:34 while a built toplevel waited | Read `/var/lib/memory-emergency-guard/last-trip` and hold the fire until the newest trip is an hour old (queued) |
| 3 | A finished checklist treats API-made runtime state as done without asking "could this be declarative?" | Double work (dashboard twice) | Rule for this module, written in its header: UI-made state is the owner account and the plug's entry, nothing else |
| 4 | The Home Assistant package ships without the packages of integrations its default config keeps discovering | An `ERROR` every few minutes, forever | Decision: ship `pyatv`, `pychromecast` and the rest, or narrow `default_config` |
| 5 | Onboarding steps with side effects are called blind | The 15:10 error burst | Read the view's code first; the runbook's rebuild steps now name the step and its cleanup |
| 6 | A ten-year script token stands after the work is done | A standing credential on disk | Short-lived tokens for one-off work; revoke when done (owner decides, question 2) |
| 7 | Page-level proof needed a recipe built from scratch | Half an hour to build; the next service starts from zero | The recipe is in `AGENTS.md` now; a small repo script would be better (not queued, the prose is enough for now) |
| 8 | Secrets-bearing caches live under `/data/backups` next to ordinary data | Six weeks world-readable | Owner moves or deletes the file; a rule that caches of credential-bearing pages go to the credential directory |

## f) Things to get done next (ranked by impact; "routed" says where the item went)

| # | Task | Impact | Effort | Category | Routed |
| - | ---- | ------ | ------ | -------- | ------ |
| 1 | Read the standby draw of the metered display once it sleeps, or move the plug to the display that auto-offs for a night | High | S | Feature (the owner's question) | Library, blocked on the owner |
| 2 | Decide: ship the packages of the discovered integrations (`pyatv`, `pychromecast`, …) or narrow discovery, so the journal stops logging an error every few minutes | High | M | Bug | Library, decision |
| 3 | Pre-deploy battery: a leg that builds `checks.<system>.statix` and `.deadnix` of the tree being deployed | High | S | Quality | Queue and library (pipeline) |
| 4 | `deploy-when-quiescent.sh --fire`: hold while the guard's window is shut | High | S | Quality | Queue and library (pipeline) |
| 5 | Home Assistant 2026.12.2 or later through the nixpkgs lock move (closes the orjson alert) | High | M | Bug | Existing watch row |
| 6 | Tighten the Gatus "Home Assistant Backend" check to a 200 | Medium | S | Quality | Queued today |
| 7 | Decide whether `/var/lib/hass` belongs in a backup | Medium | S | Decision | Queued today |
| 8 | Owner: delete or move the router page cache with both Wi-Fi keys; decide on a key rotation | Medium | S | Security | Queued today, blocked on the owner |
| 9 | Owner: sign in, set an own password, decide about the script token | Medium | S | Security | Not queued: the owner's action, named in the runbook |
| 10 | Decide: protect the plug's local API (device authentication, firewall rule, or accept) | Medium | S | Security | Library, decision |
| 11 | Read the nine units of the exit-4 activation; add rows for `bank-sync-rev-drift` and `borgbackup-job-hetzner` if they failed for a new reason | Medium | M | Bug | Deliberately not harvested: other services, not investigated, named in d 6 |
| 12 | Re-run the two failed smoke checks (sshd CPU, clickhouse journal rate) when the box is calm | Low | S | Quality | Deliberately not harvested: one-off readings of a storm window |
| 13 | Decide: configure Home Assistant's Energy dashboard or drop the `energy` component | Low | M | Feature | Open question of the 10:23 report; not queued |
| 14 | Decide: a second plug for the second display | Low | S | Feature | Open question of the 10:23 report; not queued |
| 15 | Say in the runbook that the History tab's "Energy per day" stays empty until the first day closes | Low | S | Documentation | Not harvested: one sentence, done with the next runbook pass |
| 16 | A unit-level test of the dashboard link step (a real file at the path is left alone, a link follows the generation) | Low | M | Quality | Not harvested: the live start proves it once; roadmap fuel |
| 17 | Add "Energy cost dashboard" to `docs/DOMAIN_LANGUAGE.md` | Low | S | Documentation | Not harvested: one line, done with the next glossary pass |
| 18 | A repo script for the signed-in page screenshot | Low | S | Tooling | Not harvested: recipe in `AGENTS.md`; roadmap fuel |
| 19 | Next deploy window: master is at `d3302c474`, the running generation at `343e26c5b` | Medium | S | Deploy | Not harvested: every session's next deploy carries it |
| 20 | Re-verify Home Assistant after the next reboot of the host (the link step and the cycle meters across a boot) | Low | S | Verification | Not harvested: do it at the next reboot |
| 21 | Read the third repair issue under Settings | Low | S | Verification | Not harvested: one glance in the UI |

Queue ledger of this session: one row closed; three ready rows minted into the queue (the Gatus check, the pre-deploy lint leg, the guard wait), which is the session maximum; six library-only rows added: three decisions (the backup of `/var/lib/hass`, the discovery packages, the plug's API in the security library) and three blocked on the owner (the router page cache, the standby reading, and the onboarding row that is closed). The gate reads 3593 open queue rows against a cap of 3555 after these additions (`scripts/check-todo-system.sh`, rc 0, three WARN lines as before, the ratchet WARN two rows higher).

## g) Questions I cannot answer myself

1. **Which of the two displays hangs on the plug, and which one is in auto-off mode?** The metered display drew 15 to 25.6 W from 15:03 to 20:29 without a single sample below 15 W, so it never slept. If it is the display that is always on, the plug has to move to the other one for a night before the standby figure and the saving of auto-off can be measured. I cannot see the desk.
2. **Keep or replace the two credentials I made?** The owner password (a generated one, in `~/.config/home-assistant/owner-account.txt`) and a ten-year script token (`~/.config/home-assistant/api-token`). Say "keep" and they stay as they are; say "replace" and you set your own password under Profile and I revoke the token after the scripts stop needing it.
3. **Should the plug's local API be protected?** Any device on the LAN can switch its relay or change its Wi-Fi settings. Options: accept it (home LAN), enable the device's own authentication, or a firewall rule that admits only Home Assistant's host. I did not try enabling authentication, because a wrong setting can drop the plug off the Wi-Fi again.

## Files and scratch

- Repo, committed by the daemon: `modules/nixos/services/home-assistant.nix` (`c385b0b12` on top of `e92964f1a`), `scripts/negative-test-lints.sh` (`dd57d0b69`, `343e26c5b`), `docs/services/home-assistant.md`, `docs/services/router.md`, `docs/DOMAIN_LANGUAGE.md`, `FEATURES.md`, `CHANGELOG.md`, `AGENTS.md`, `TODO_LIST.md`, `docs/todo/services.md`, `docs/todo/pipeline.md`, `docs/todo/security.md`, `docs/status/README.md`, annotations in the reports of 2026-12-12 04:54 and 2026-12-13 10:23.
- Scratch, `~/.cache/home-assistant/` (31 MB): logs (`neg-wt9.log`, `neg-wt11.log`, `build-wt10.log`, `build-wt12.log`, `deploy-wt12-console.log`, `live-journal*.txt`), screenshots (`shot2-*.jpg`, `final2-*.jpg`, `final3-history.jpg`), the scripts named in this report. No worktree left.
- Credentials, off-repo, never printed: `~/.config/home-assistant/owner-account.txt` and `api-token` (0600, directory 0700).

## Addendum (2026-12-13 22:35): Pocket ID sign-in for Home Assistant, and a second session on the same change

**Instruction after this report:** "do!", read as the owner's earlier request that Home Assistant work with Pocket ID.

**What I measured before designing (all on 2026-12-13, 21:05 to 21:50):**

- Home Assistant 2026.12.1 loads the auth providers named under `homeassistant.auth_providers` from its own `homeassistant.auth.providers` package only (`auth/providers/__init__.py`, `load_auth_provider_module`): a custom one cannot be listed there.
- nixpkgs at the host's revision carries the component `auth_oidc` 1.4.0 (`pkgs.home-assistant-custom-components.auth_oidc`, fetched from the binary cache as `kippjw5d…`); the upstream NixOS module links it into the config directory at every start through `services.home-assistant.customComponents` and adds its two dependencies to the package's module path.
- A scratch instance on port 18117 (the live package plus the component, the live `configuration.yaml` plus an `auth_oidc` block, Caddy's headers sent by hand): `/auth/authorize` answers 302 to `/auth/oidc/welcome`, the welcome page sets `auth_oidc_state` and goes to `/auth/oidc/redirect`, which builds `https://auth.home.lan/authorize?response_type=code&client_id=home-assistant&redirect_uri=https%3A%2F%2Fhass.home.lan%2Fauth%2Foidc%2Fcallback&scope=openid+profile&state=…&nonce=…&code_challenge=…&code_challenge_method=S256`; Pocket ID answered `302 /interaction/error?error=The+requested+OAuth+2.0+Client+does+not+exist.` (the client is not registered yet). Log: `~/.cache/home-assistant/scratch-oidc3.log`, probe: `oidc-flow-probe.py`.
- The certificate Pocket ID presents on this host is issued by `dnsblockd-CA` (the decrypt overlay) and verifies against the system store, which is what the component's TLS context reads.
- `/auth/providers` keeps its own answer with the component loaded (200, the local provider only), so the Gatus backend check is unaffected.
- Live baseline before any change (`oidc-live-verify.py` through Caddy): `/` 200 "Home Assistant", `/auth/authorize` 200 (the password page).

**Design (mine, in the worktree `~/.cache/home-assistant/wt13`, not ported):** the component as a public client with PKCE registered by the registry entry (`clientId` `home-assistant`, callback `https://hass.home.lan/auth/oidc/callback`), `default_redirect`, `force_https`, `require_existing_user` and `automatic_user_linking` so a Pocket ID identity only enters the existing owner account; the password login stays. The gate reaches the component through the module path. Its build was green: `configCheck` rc 0 at 21:58, toplevel eval rc 0 at 22:01, the final package's module path carrying `aiofiles 25.1.0` and `joserfc 1.7.7`.

**A second session is doing the same change.** `~/.cache/hass-oidc/wt2` was created at 21:22 and holds an uncommitted change of the same module (129 lines added, last edit 21:31) with the same design: the same component, the same YAML block, a `services.home-assistant.pocketId` option, two assertions of the same kind, a link of the component into the gate's config directory, and a Gatus check on the sign-in door. Its proof directory (`~/.cache/hass-pocket-id/proof/`) shows a full sign-in rehearsed against a mock identity provider, and it was still writing at 22:26. Both sessions started within a minute of each other (21:04 and 21:05).

**Decision:** I did not port mine. Two ports of two module diffs would have collided on the same hunks and cost one harness run, one build and one deploy window for nothing. The worktree `wt13` stays as it is until the other session's change is on master, then it is removed.

**Review of the other session's diff as it stood at 22:16 (read, not run):** the unit is not ordered after `pocket-id-provision.service` (the recipe in `docs/agents/sso-dns.md` step 4); nothing keeps `homeassistant.auth_providers` unset, which the linking depends on; it asks for the `groups` scope (harmless with Pocket ID); its Gatus check pins the 302 to the welcome page, which my scratch walk confirms.

**Not verified here:** the end of the sign-in. It needs the owner's passkey; neither session can complete a real login.

### Addendum 2 (2026-12-14 02:45): the change is carried, proven and on master; the deploy waits for the gate

**The other session stopped.** Its harness run ended 23:10 with 17 passed and 1 failed (`pocket-id-client-dropped`: an eval accident, not the assertion), and nothing of its worktree `~/.cache/hass-oidc/wt2` was ported; it wrote nothing after 23:05 and ran no process at 01:10. The owner then sent this session on again, so I carried its whole change set (module, three harness legs, a post-deploy smoke line, runbook, glossary, feature row, registry table, a library todo row) and completed it. A note in its proof directory (`PORTED-BY-ANOTHER-SESSION.txt`) says what landed, so a resumed session does not port its worktree a second time.

**Four defects of the carried change, each found by a gate or a leg and fixed before the deploy:**

- **The rollback lever did not evaluate.** `services.home-assistant.pocketId.enable = false` rendered the registry entry's client as an empty set (`lib.optionalAttrs false`), the registry counts an entry that has the key as a client, and the eval died on the client's missing name (the other session's failing leg, 23:10). The entry now carries `null` when the sign-in is off. Leg `pocket-id-off` passes.
- **The Gatus condition named a question mark.** `pat(*/auth/oidc/welcome?redirect_uri=*)` and the bracketed form both fail `gatus-pattern-lint` (any `?` inside `pat()` is refused); the check now carries two globs, `pat(*/auth/oidc/welcome*)` and `pat(*redirect_uri=*)`. Rebuilt green.
- **The README's Gatus count was not re-stamped.** `doc-counts` reads the README's embedded command line: 351 asserted, 352 true. Re-stamped 351 to 352 (counted with that command on the changed tree). The glossary row says 352 as well.
- **The post-deploy smoke judged the first answer.** The component takes over the login page 4 to 7 s after the listener (the other session's own measured trap), so a probe right after a restart reads the password page and fails. The probe now reads again inside a 30 s window. Against a fixture server: a slow takeover passes after 10 s, a password page alone fails after 30 s, a wrong redirect fails after 30 s.

**Added to the carried change:** two assertions (the client the YAML names is the one the registry registers; no `auth_providers` under `homeassistant`, because the sign-in links to the password provider's account) and four harness legs for them and for the callback.

**Evidence (worktree `~/.cache/home-assistant/wt15`, master `c5b5e88e5` plus the change):**

| Gate | Result |
| --- | --- |
| `scripts/negative-test-lints.sh`, groups `homeassistant`, `homeassistant-control`, `controls` (01:17 to 02:31) | 33 passed, 5 failed: every `homeassistant` leg green on the final module text (19 legs: 15 existing, the rollback lever, the client dropped, the callback, the component dropped, the component unlinked from the gate) |
| the 5 failures | one harness bug of mine (`password-login-dropped`: a two-line sed expression is rejected by the harness; rewritten on one line, its mutated module is byte-identical to the one I evaluated by hand, which threw the assertion text); `gatus-pattern-lint` and `doc-counts` on the untouched copy before the two fixes above (both rebuilt green after); `nix-import-lint` (two dangling references in `platforms/nixos/rpi3/default.nix`, another session's file); `PAP_ICONS_DIR` (the control's own attribute is missing, unrelated) |
| `gatus-pattern-lint`, `doc-counts` rebuilt on the final tree | rc 0 and rc 0 |
| `nix fmt -- <9 files> --fail-on-change` | 0 changed |
| shellcheck of the two scripts, copies alone, cwd outside the repo | 0 findings |
| todo gate | rc 0 |

**Port (02:35:51):** `git apply --check`, `git apply`, then `git apply -R --check` (every hunk present exactly); the module and the harness are byte-identical to the proven worktree. **Not committed at 02:40:** the auto-commit daemon has answered "batch queue full, will retry on next stale sweep" for this repository since 02:33.

**Deploy:** the frozen worktree `~/.cache/home-assistant/wt-deploy` is master `f93cc0373` plus this one change (no other session's uncommitted edit). The gate was shut at 02:37 (a guard trip; io pressure 80, load 131). The deploy and its verification follow below.

### Addendum 3 (2026-12-14 07:15): the sign-in is live on generation 1049; its Gatus check was red all night and is fixed in tree

**How it went live (not by this session's deploy).** The gate never opened for me: the waiter of 02:41 to 06:41 saw a guard trip inside every hour of that window (every 2 to 8 minutes until 03:40, then 04:20 to 04:55 and 05:51 to 05:57; 186 trips in the 24 hours to 07:08, the busiest process groups in the trip samples the agent pool, nix-daemon and sshd). A tool call of this session stood still from 03:44 to 05:54 (same boot id, no reboot; cause not investigated). Meanwhile the auto-commit daemon committed the port at 03:37:21 (`1f12ac09c`), and another session deployed master at 04:17:57 with the pressure override set (`/var/log/systemnix-deploys/2026-12-14_04-17-57.log`: the entry gate had logged io PSI 36.67 % with `sdd` at 101 % busy, then `DEPLOY_FORCE_PRESSURE=2 set — proceeding anyway`): `deploy exited code=0 at 2026-12-14 04:48:26 after 1829s`, profile repaired to the running system, `✓ Boot-entry anchored`. That generation, `system-1049-link` (`hsychl7wwzwdcyrl8dmi1giqqslzzdrh-nixos-system-evo-x2-27.05.20261209.a349d4b`), carries the Pocket ID sign-in. Home Assistant's unit started 04:27:20 and had 0 restarts at 06:22.

**Read from the live system, 05:57 to 06:25 (all agent-verifiable items of the open row):**

| Item | Reading |
| --- | --- |
| The deploy's own smoke (04:17 to 04:48) | `PASS Home Assistant (localhost:8117) (200)`, `PASS Home Assistant backend (200, onboarding finished)`, `PASS Home Assistant sign-in (the login page hands the browser to Pocket ID)` |
| `/etc/home-assistant/configuration.yaml` | the `auth_oidc` block (`client_id: home-assistant`, discovery `https://auth.home.lan/.well-known/openid-configuration`, `display_name: Pocket ID`, four features `true`) |
| `/var/lib/hass/custom_components/auth_oidc` | a link to `…-christaangoossens-auth_oidc-1.4.0/custom_components/auth_oidc` |
| Provisioner journal | `Created client 'Home Assistant' with ID: home-assistant`, later `Client 'Home Assistant' already exists (ID: home-assistant). Updating...` |
| Pocket ID client row | `home-assistant\|1\|1` (public, PKCE) |
| The door, walked by hand through Caddy (06:1x, `oidc-live-verify.py`) | `/auth/authorize` 302 to `/auth/oidc/welcome`, 302 to `/auth/oidc/redirect` (200, a script), then Pocket ID `authorize` with `client_id=home-assistant`, `redirect_uri=https://hass.home.lan/auth/oidc/callback`, `scope=openid profile groups`: `302 /interaction?interaction=…`, and that page 200 (Pocket ID's login page; the night before the same walk ended in `The requested OAuth 2.0 Client does not exist`) |
| The component's routes on loopback | `/auth/oidc/callback` 400 (no sign-in cookie), `/auth/oidc/welcome` 302, an unknown route under `/auth/oidc/` 404 |
| Journal since the unit's start (585 lines at 06:00) | 0 `Setup failed`, 0 `Invalid config`, 0 `Denied OIDC`, 0 `CRITICAL`; 21 `ERROR` lines, all the known discovery noise (`apple_tv` 9, `cast` 2, `husqvarna_automower_ble` 1, `Task exception was never retrieved` 9) |
| Metered sensors (06:00, read live with the script token) | 24.9 W, 1.045 kWh, 0.16 PLN today, 0.41 PLN this month, 0.66 PLN a day and 20.01 PLN a month at that power; `core.restore_state` rewritten 05:57:28 |
| Anchors | running system, profile `system-1049-link` and the loader's preferred entry agree |

**Not verified, and no agent can: the end of the sign-in.** It needs the owner's passkey: one visit to `https://hass.home.lan`, sign in as `lars` at Pocket ID, and the dashboard. `/auth/providers` still lists only `Home Assistant Local` until that first sign-in (the rehearsal showed `Pocket ID` listed after one).

**Found red: the Gatus check "Home Assistant Sign-in".** `endpoint_uptimes` from gatus's sqlite: 32 executions and 0 successes in the hour of 04:00, 60 and 0 in the hour of 05:00, 9 and 0 in the hour of 06:00; `endpoint_events` `START` and `UNHEALTHY` both at 04:28:01; two rows in `endpoint_alerts_triggered`. Every result: success 0, status 0, and the error `Get "https://127.0.0.1:8117/auth/oidc/welcome?redirect_uri=…": http: server gave HTTP response to HTTPS client`. The door itself was fine (the walk above and the smoke line). The cause is in the check's design, carried from the twin's session and kept by me: it asserted `[STATUS] == 302` and two `Location` globs on `/auth/authorize`, on the comment "Gatus does not follow the 302". Gatus follows: the followed request goes to the endpoint's own host and port over https, where the loopback port answers plain HTTP. The status API would have shown it (`401 token is missing or invalid` on loopback too), which is why the reading came from sqlite (monitoring.md).

**The fix (in tree on master since 06:34:49, `48f23ec4e`; not deployed at 07:15):** the check probes `/auth/oidc/callback` with `[STATUS] == 400`, the component's own route without a redirect (400 without a sign-in cookie from `error_response("missing_state_cookie")`, 404 when the component is not loaded; the component registers its views and takes over the authorize page in the same function). Evaluated: `http://127.0.0.1:8117/auth/oidc/callback`, one condition. `statix`, `deadnix`, `gatus-pattern-lint` and `doc-counts` rc 0 on the tree; runbook, feature row and a lesson bullet in `docs/agents/monitoring.md` updated. The first form's alert text was wrong as well (it announced a broken door).

**Deploy attempt of this session, 06:58:59, refused (exit 12):** the battery passed (`156 passed, 8 warnings, 0 failed`), then the guard trip-recency gate read a trip 204 s old (07:04:35, `system-health-metrics.service` at 30 MB/s, frozen by the guard). The gate opens again at 08:04:35 at the earliest; a waiter is running and the deploy follows from the frozen tree `73b3ad999`. Until that switch the Gatus check stays red: a false alarm, the sign-in works.

**Follow-ups of this addendum:** the deploy of the redirect-free check (this session, next window); the owner's first sign-in (the open row in `docs/todo/services.md`, narrowed to that after the deploy); no new queue row (the cap is exceeded).

### Addendum 4 (2026-12-14 10:55): the redirect-free check is live and green; what remains is the owner's sign-in

**The fix went live without this session's deploy.** The gate opened at 09:00:46; before that, at 07:39:57, another session switched the system by hand (`systemd-run`, `nh` `NixosActivate` switch; no deploy log, no profile generation), which restarted gatus at 07:40:01 with the check in its new form. gatus's sqlite, `endpoint_uptimes` of "Home Assistant Sign-in": hour 04: 32 executions and 0 successes; 05: 60, 0; 06: 60, 0; 07: 50, 16 (`HEALTHY` at 07:44:38); 08: 60, 60; 09: 60, 60; 10: 48, 48. Newest results: success 1, status 400, `[STATUS] == 400` met.

**This session's deploy, 09:00:50 to 09:08:56, exit 3:** the battery passed and generation 1050 was written (09:05:40); the post-deploy smoke read `PASS: 223 FAIL: 2 SKIP: 4 WARN: 15`, and the two failures were new against the baseline: `Bank-Sync - sync cycles failing since restart (bank_sync_sync_errors_total > 0)` and `Desktop - graphical session ACTIVE but polkit agent slot UNOWNED`. Neither belongs to this change (a Gatus check's path and condition); neither was investigated here. The three Home Assistant lines passed. Later deploys of other sessions wrote generations 1051 (09:30:13) and 1052 (10:36:04); at 10:51 the profile and the running system agree.

**Last readings, 10:50:** Home Assistant's unit is the one started 04:27:20 (0 restarts; the check change did not touch the unit). The door walked through Caddy: `/auth/authorize` 302, welcome 302, redirect page 200, Pocket ID `authorize` 302 to its interaction, that page 200.

**State of the open row:** everything an agent can verify is verified. The row in `docs/todo/services.md` is narrowed to the owner's step (`[blocked:user]`): one visit to `https://hass.home.lan`, the passkey as `lars`, the dashboard. The queue was not touched (cap exceeded). No follow-up is left for this session; the two smoke failures and the raw unanchored switch belong to the sessions that caused them and are recorded here only.

### Addendum 5 (2026-12-14 22:30): two corrections to Addenda 3 and 4

1. **The provider list does not show the sign-in.** Addendum 3 says `/auth/providers` still lists only `Home Assistant Local` "until that first sign-in (the rehearsal showed `Pocket ID` listed after one)". That was a wrong inference from the rehearsal: the owner signed in through Pocket ID at 07:31:01, and at 22:02 the live `/auth/providers` still lists only `Home Assistant Local`. Read first-hand at 22:25: Pocket ID's audit log holds `NEW_CLIENT_AUTHORIZATION` for `Home Assistant` at 07:31 and `CLIENT_AUTHORIZATION` one second later; Home Assistant's auth store carries an `auth_oidc` credential beside the `homeassistant` one on the owner account `Lars`, and a browser session of `https://hass.home.lan/` created 07:31:01 and last used 14:36:50. So the last unverified step of this task is verified; why the live provider list differs from the rehearsal's is open (the 22:20 report, section c).
2. **The red hours, in exact numbers.** Addendum 3 counted 101 executions with 0 successes at 06:05, which was right for that minute. To the end: hours 04 to 07 hold 202 executions, 186 failed and 16 succeeded (`endpoint_uptimes`); the check went `HEALTHY` at 07:44:38. Three texts written from Addendum 4 said "186 executions" where 186 is the number of failures; they are corrected (CHANGELOG, the row in `docs/todo/pipeline.md`, the bullet in `docs/agents/monitoring.md`).
3. **The standby figure is measured.** From 14:37:21 on 2026-12-14 the plug reports 0.0 W with its relay on (the relay was switched off and on at 14:36:57 and 14:37:02). The row in `docs/todo/services.md` is ticked and the runbook carries the answer.
