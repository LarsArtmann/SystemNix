# The Airspace dashboard is live on evo-x2 since generation 1080 by another session's deploy; the Flightradar24 entry is the owner's open step; the close-out of 21:40 was stale and is corrected; the lock audit of the 08:20 wave is repaired (2026-12-23 01:48)

The state of the Airspace work at 01:48 on 2026-12-23, on `711cd4523`. The session ran from 2026-12-21 about 10:00 and was interrupted four times (the clock jumped from 18:10 to 06:58, from 07:50 to 11:46, from about 17:50 to 20:12 and from about 21:45 to 01:10).

**The ask.** Add `AlexandrErohin/home-assistant-flightradar24` and `LarsArtmann/airspace-3d-card` to the Home Assistant of evo-x2: read, understand, research, reflect, break it down, execute and verify one step at a time, keep going until everything works.

**In one paragraph.** The integration, the card, its Lovelace resource, the dashboard and an Overview shortcut are declared in Nix, gated at build time and proven on a scratch instance of the deployed package and in a headless browser. Another session deployed the tree at 17:24 on 2026-12-22, so the pieces are live since generation 1080 (Home Assistant started 17:38:51) and carried unchanged by generation 1081 (Home Assistant restarted 22:17:56) and by generation 1082 (01:29 on 2026-12-23, Home Assistant not restarted). My close-out message of about 21:40 said "in tree, deploy pending": it was stale when written, because I re-read the Home Assistant package and never the running generation. Found at 01:10 while pinning this report; the four documents that carried the stale state are corrected. The one thing the feature still lacks is the owner's: the Flightradar24 entry, without which the card says that its sensor is not found and shows demo traffic.

**Scope line.** Verified for this report, between 01:10 and 02:04: the running generation (`readlink /run/current-system` and `/nix/var/nix/profiles/system`: `system-1081-link`, written 22:26, at 01:10; `system-1082-link`, written 01:29, at 02:04; generation 1080's link 17:46); that all three generations carry `etc/home-assistant/airspace.yaml` and the same pre-start script (the unit file and the dashboard file byte-identical between 1081 and 1082, and 1082 did not restart Home Assistant); the unit (`systemctl show`: active since 22:17:56, no restart, the package `xj6p9jj2…homeassistant-2026.12.2`); the live files under `/var/lib/hass` read with sudo (the card link, the two component links, `.storage/lovelace_resources`, hit counts in `.storage/frontend.system_data`, the domains of the config entries); the served file over loopback (200, `text/javascript`); the unit's journal since 17:30 on 2026-12-22. Verified earlier on 2026-12-22: the config gate (rc 0 at 21:15), the selftest (rc 0 at 20:40), the negative group with its controls (8 of 8 on `98b43207f`, about 20:30), the evo-x2 system evaluation (rc 0 on `50140facb`, 20:56), the pinned formatter on the three Nix files (clean), `statix` (rc 0), `nix-import-lint` (red: three dangling references, none in a file of this change); at 01:40, after a one-line fix, `checks.x86_64-linux.overview` and `checks.x86_64-linux.deadnix` (both rc 0). NOT verified: nothing on the live instance through a signed-in session (I create no session there), so the dashboard was not opened on it, the Flightradar24 form was not opened on it, and the Overview shortcut was read in a store and not seen rendered; no Flightradar24 call was made from anywhere; the deploy logs of generations 1080 and 1081 were not read (other sessions' deploys; their reports of 21:12 and 21:55 exist); the full `nix flake check --no-build --all-systems` walk and the VM tests were not run after this change (load of the box; the targeted evaluations and the harness's toplevel evaluations stand in); the three `nix-import-lint` findings were not compared with the queued row; the errors of other integrations in the live journal were read once and not diagnosed.

## Timeline

| When | What |
| --- | --- |
| 2026-12-21, 10:00 to 14:00 | Sources read (the component 2.8.0 of nixpkgs, its libraries, the fork's release). The card built from the source tag failed (the tag carries no `dist/`), so the package takes the release asset. Module wiring, the gate extension, the enable line. |
| 2026-12-21, 14:36 to 14:52 | A scratch script with an empty variable copied `/` into a cache directory (section d). Trashed and purged. |
| 2026-12-21, 16:37 to 17:58 | The card package, the module and its tests land in twenty commits of the auto-commit daemon (16:37 to 17:58, from `69286ba2a` to `5c5d99692`). The gate refuses two first drafts (a dashboard name without a hyphen; a card type no resource declared). |
| 2026-12-22, 06:58 to 07:25 | Selftest and negative group written and green. |
| 2026-12-22, 08:21 to about 12:30 | Every evaluation of the tree throws on the lock audit after another session's 08:20 lock wave (section d). |
| 2026-12-22, about 12:35 | Nine follows lines and a re-lock: the evaluations work again. |
| 2026-12-22, 14:31 | Scratch instance of the deployed package: onboarding, resources, dashboard, served file, the integration's config form, all read over the API. |
| 2026-12-22, 17:24 to 17:38:51 | Another session deploys generation 1080. The pre-start logs "dashboard resources applied from Nix" at 17:38:37 and Home Assistant starts at 17:38:51: the first live start of the Airspace pieces. Unknown to this session until 01:10. |
| 2026-12-22, 17:50 to 21:40 | After a pause: the browser proof (ten runs, section d), the negative group on the day's tree, the formatter, the toplevel evaluation, the documents. The close-out message of about 21:40 says "deploy pending" (stale). |
| 2026-12-22, 22:17:56 | Generation 1081 restarts Home Assistant (another session's deploy); the Airspace pieces are the same store paths. |
| 2026-12-23, 01:10 to 02:05 | Re-pin for this report: live since 1080. Four documents corrected, the deadnix check repaired by one line, this report, three rows harvested. |
| 2026-12-23, 01:29 | Generation 1082 is switched by another session; Home Assistant is not restarted. Read again at 02:04 for this report: the same files and the same live state. |

## a) Fully done

1. **The card package.** `pkgs/airspace-3d-card.nix` takes the published release file of LarsArtmann/airspace-3d-card 0.2.4 by hash (the tag tarball has no `dist/`). Evidence: `/nix/store/2mp7l1dmd9vcwq27aciij8y06q61h2m8-airspace-3d-card-0.2.4`, 658394 bytes; the live link under `/var/lib/hass/www/community/airspace-3d-card` names it (read 01:10).
2. **The module.** `services.home-assistant.airspace` in `modules/nixos/services/home-assistant.nix`: the component `flightradar24` beside `auth_oidc`, the card link, the resource merge before every start (`services.home-assistant.resourcesScript`), the dashboard rendered from Nix, the Overview shortcut, two assertions. Evidence: daemon commits through `707b8f405` (20:43); the config gate's report at 21:15 (`config_flows` holds `flightradar24`, `custom_cards` holds the card, `failures` empty).
3. **The gate extension.** The config gate loads every custom component the way its config flow loads it and proves every `custom:` card type against the file of its resource. Evidence: it refused two drafts of this change on 2026-12-21; three negative legs fail it on purpose.
4. **Tests.** `checks.x86_64-linux.home-assistant-airspace-selftest` (rc 0 at 20:40 on the day's tree); the group `haairspace` of `scripts/negative-test-lints.sh` with its controls (8 of 8 on `98b43207f`, and the comment control).
5. **Enabled on evo-x2.** `airspace.enable = true` in `platforms/nixos/system/configuration.nix` since 2026-12-21.
6. **The scratch proof** (a Home Assistant of the deployed package on `127.0.0.1:18117`, 2026-12-22): the resource entry, the dashboard list and config over the websocket, the served file byte-identical to the package, the integration's config form (radius 1000, scan interval 20), the card registered and rendered in the headless Helium three times without a location and once over 3D terrain with a stand-in location and demo traffic. The screenshots are under `~/.cache/ha-fr24/scratch/` (`airspace-terrain-late.jpg`).
7. **The lock audit repair** of 2026-12-22: nine follows lines in the identity-follows group of `flake.nix`, the lock from 489 nodes to 467, byte-identical to the re-lock made first in a detached worktree; the evo-x2 system evaluated again at 20:56.
8. **The documents**: the runbook section "Airspace" with five traps and four hand checks (`docs/services/home-assistant.md`), a section in `docs/DOMAIN_LANGUAGE.md`, the row of `FEATURES.md`, two entries in `CHANGELOG.md`, four lessons in `AGENTS.md`. The stale state was corrected at 01:15 in the runbook, the domain language, `FEATURES.md` and `CHANGELOG.md`.
9. **Live, by other sessions' deploys**: generation 1080 (Home Assistant started 17:38:51 on 2026-12-22) and generation 1081 (22:17:56). Generation 1082 (01:29 on 2026-12-23) carries the same files and left the unit running (read at 02:04). Read at 01:10: the card link, the component link, the one resource entry with the declared id, the file served with `Cache-Control: public, max-age=2678400`, the dashboard declared in the live `configuration.yaml`, the shortcut in the Overview store, the loader's line for the custom integration at both starts, no Lovelace or dashboard error in the journal since.
10. **The deadnix tree check** was red since 2026-12-22 00:43 on one unused binding in `tests/test-overview.nix` (another session's file). Removed at 01:38; `checks.x86_64-linux.overview` and `checks.x86_64-linux.deadnix` both rc 0.

## b) Partially done

1. **The dashboard end to end.** Live and declared, but without the Flightradar24 entry the card reads no sensor: it says `SENSOR.FLIGHTRADAR24_CURRENT_IN_AREA NOT FOUND` and shows demo traffic (seen on the scratch instance with a location; the live instance holds eleven entries and none of that domain). Open: the owner's step (section g). Blocker: the owner's hands in the interface. Effort: S.
2. **A real Flightradar24 poll** from inside the unit's sandbox. Not attempted: it needs the entry. Effort: S once the entry exists.
3. **The Overview shortcut.** Declared, merged (the live store holds `/airspace-3d` and "Airspace"), and never seen rendered: the scratch instance ran only the resources script, not the Overview merge. Effort: S (one look at the Overview after a sign-in, or one more scratch run with the Overview script).
4. **The battery.** The post-deploy battery has no section for these pieces; the runbook has four hand checks. Harvested as the one queue row of this report (section f, item 3). Effort: M.
5. **The proof scripts.** Everything that proved the pieces lives under `~/.cache/ha-fr24/scratch/` and goes with the next cleanup of that directory; nothing of it is in the tree (the sleep work of another session keeps its own harness as `scripts/home-assistant-sleep-scratch.sh`).

## c) Not started

1. A section of the post-deploy battery for the Airspace pieces (queued, item 3).
2. A VM test or a repository script that starts the real unit with these pieces (the scratch instance stood in; no test boots the pre-start on a machine).
3. An update path for the card package (`passthru.updateScript`, or a bump line in the runbook): the version and the hash are changed by hand.
4. A Gatus check on the served card file. Not required by the integration registry (the dashboard adds no vHost).
5. The extras of the component's 2.9.0 (a Most Tracked card, an area-tracking switch): not wanted by the card; nixpkgs is at 2.8.0.
6. The full `nix flake check --no-build --all-systems` walk after the change (not run: load; see the scope line).
7. `scripts/session-start-probe.sh` at the session start (not run).

## d) What went wrong

1. **A stale close-out, mine.** The message of about 21:40 on 2026-12-22 said "Nothing was deployed" and "live from its next deploy", and four documents said the same. Generation 1080 had carried the change since 17:38:51. Cause: I re-pinned the Home Assistant package (2026.12.2 on the live unit) and took it for the live state; the generation was last read at 14:40. This is the trap written in `AGENTS.md` since 2026-12-14 ("a not deployed claim ages with the session: re-pin the live state before any close-out"). Damage: a wrong state told to the owner for three and a half hours; no wrong action followed. Fixed at 01:15 in `docs/services/home-assistant.md` (four places and a new row of the table), `docs/DOMAIN_LANGUAGE.md`, `FEATURES.md` and `CHANGELOG.md`. The chat message stands as sent.
2. **A copy of `/` (2026-12-21, 14:36 to 14:52).** `cp -r "$F/." dest` with `F` empty copied `/boot`, `/dev`, `/proc` and `/srv` into `~/.cache/ha-fr24/fe` (2067 inodes, 28 MB of regular files, three sparse files of 274 GB of logical size). It stopped at `/home`: no secret was reached. Trashed and purged. Lesson in `AGENTS.md` (`${F:?}` on every path variable of a recursive copy).
3. **Four hours without an evaluation (2026-12-22, 08:21 to about 12:30).** Another session's 08:20 lock wave left nine identity duplicates in `flake.lock`; the lock audit threw at every `getFlake`. Repaired as the audit prints (section a, item 7). The wave's own breakage (`pastebot-parity-audit`) failed every evo-x2 build at 12:35 and was fixed by its session (the system evaluated at 20:56).
4. **The tree checks that build were red.** `nix-import-lint`: three dangling references in `platforms/nixos/broadwell/forgejo-runner.nix` (one) and `platforms/nixos/rpi3/default.nix` (two), other sessions' files; a row for the two of the Pi exists in `docs/todo/pipeline.md` (the nix-import-lint allowance row); whether it covers the broadwell reference was not verified. `deadnix`: fixed (section a, item 10). Neither check runs in the pre-commit hook, which evaluates and does not build, so both stayed red for a day or more.
5. **The browser harness cost ten runs.** In order: the finder was passed as a function and never called; a missing import; a REST endpoint that is a websocket command on 2026.12; a first navigation that was lost; the page read as hidden, so the frontend suspended itself and the panel went blank; and no software WebGL in the headless Helium, so the card left the page at its first render. Each was found by reading the failure; about one and a half hours.
6. **The edit tool mangled three regions** of the module on 2026-12-21 (re-indentation on a whitespace-equivalent match). Repaired the same day; lesson in `AGENTS.md`.
7. **Intake**: this report mints one queue row and closes none. The session's work came from the owner's direct request, not from the queue.
8. **Seen in the live journal, not mine, not diagnosed**: at every start "Cannot register panel at energy-cost, it is already defined" (another session's dashboard is declared twice); "Error occurred loading flow for integration ibeacon" and "apple_tv: No module named" when the list of integrations loads; "Something is blocking Home Assistant from wrapping up the start up phase" five minutes after each of the two starts.
9. **Still queued, not mine**: the Sleep tile of the Overview never activates because the module reads `services.home-assistant-sleep` while the sleep module declares `services.home-assistant.sleep` (`TODO_LIST.md`, the row of 2026-12-22 21:12).

## e) What to improve

1. **A one-command answer to "is my change live".** I failed a written rule; a tool would have made it a reflex. A small script that walks `/nix/var/nix/profiles/system-*-link` in order and prints the first generation carrying a given path (here `/etc/home-assistant/airspace.yaml`: 1080) turns the close-out check into one line. Impact: every session's close-out; effort S.
2. **The lock audit's repair should be a command.** The audit printed the nine lines at 08:21; they were applied at 12:35. A flake app that reads the audit's message and applies the lines and the re-lock would make the next wave a two-minute repair. Impact: four hours were lost today across every session; effort M.
3. **The tree's build-time lint checks run nowhere regular.** `deadnix` and `nix-import-lint` were red for a day and about three days; the queued row "Pre-deploy battery: run the tree-wide statix and deadnix checks before the switch" covers two of the three; `nix-import-lint` belongs beside them.
4. **One scratch harness for Home Assistant.** Two sessions built one this week (sleep, Airspace): the same seeding of the HTTP store, onboarding over the API, rotating refresh tokens, a headless browser with the visibility override and the GPU flags for WebGL. Shared in `scripts/`, it saves the next session two to three hours.
5. **Test each new line of a harness before the long run.** Five of the ten browser runs failed on a line never run before (a call, an import, an endpoint, a wait, a flag). One dry call per line costs seconds.
6. **The selftest could pin the hyphen rule** of `lovelace.dashboards` keys as an assertion, so the rule is refused by Nix and not only by Home Assistant's own check. Effort S.
7. **Say the state in one place.** Four documents and one message carried the deploy state of one feature; each went stale separately. The runbook is the one place; the feature row and the changelog could point to it instead of repeating the state.

## f) Next

Harvested rows: item 1 in `docs/todo/services.md` as `[blocked:user]`; item 3 in `TODO_LIST.md` and `docs/todo/services.md` as `[ready]`. Items 4, 5 and 11 to 15 are deliberately not harvested, with the reason beside each.

1. **The owner adds the Flightradar24 entry on the live instance** (Settings, Devices and services, Add integration; the radius in metres), and the card is then read with real aircraft, the integration's lines in the journal, and one poll proven from inside the unit's sandbox. Impact Critical; effort S; Feature. Harvested (library only).
2. **The Overview shortcut "Airspace" is seen rendered** on the live Overview after a sign-in. Impact Medium; effort S; Verification. Not harvested on its own: it is the owner's first look after item 1 and rides that row.
3. **The post-deploy battery gets a section for the Airspace pieces** (the card link, the one resource entry by URL path, the served file, the dashboard key in the live configuration, the pre-start line of the journal). Impact High; effort M; Quality. Harvested (queue and library).
4. **A repository scratch harness for Home Assistant** shared by the sleep and the Airspace proofs. Impact Medium; effort M; Quality. Not harvested: it merges a script of another session's work; the design belongs to a session that owns `scripts/`.
5. **A script that names the first generation carrying a path** (section e, item 1). Impact Medium; effort S; Tooling. Not harvested: an idea of this session, to be ruled with the next close-out lesson.
6. **A flake app that applies the lock audit's lines and re-locks** (section e, item 2). Impact High; effort M; Tooling. Not harvested: the lock audit rows of `docs/todo/pipeline.md` were not read for this report.
7. **`nix-import-lint` joins the pre-deploy battery's lint section.** Impact Medium; effort S; Quality. Not harvested: it extends the queued row of `TODO_LIST.md` ("Pre-deploy battery: run the tree-wide statix and deadnix checks before the switch"); the row should be widened, not a second one minted.
8. **The third dangling reference** (`platforms/nixos/broadwell/forgejo-runner.nix`, found by this session's run of 21:20) is compared with the queued nix-import-lint row. Impact Low; effort S; Bug. Not harvested: it may be in that row.
9. **An update path for the card package** (`passthru.updateScript` or a bump line). Impact Low; effort S; Cleanup. Not harvested: no release to take.
10. **A VM test or a repository script that starts the unit with the Airspace pieces.** Impact Medium; effort L; Test. Not harvested: the battery section (item 3) covers the live read first.
11. **The energy-cost panel is declared twice** (the journal line of every start). Impact Low; effort S; Bug. Not harvested: another session's dashboard, seen once; that session's queue rows were not read.
12. **The missing requirements of `ibeacon` and `apple_tv`** under `--skip-pip` (two errors when the list of integrations loads). Impact Low; effort M; Bug. Not harvested: pre-existing, seen once.
13. **Home Assistant takes five minutes to wrap up its start** (the warning of both starts). Impact Medium; effort M; Performance. Not harvested: not measured.
14. **The hyphen rule of dashboard keys as an assertion** (section e, item 6). Impact Low; effort S; Quality. Not harvested: below the intake budget of this session.
15. **A Gatus check on the served card file.** Impact Low; effort S; Monitoring. Not harvested: the battery section (item 3) reads the same file.
16. **The formatter on the documents of the Home Assistant area** (`FEATURES.md`, `docs/services/home-assistant.md`, one table of `AGENTS.md`): content older than this change would be realigned, some of it changed word for word. Impact Low; effort M; Cleanup. Not harvested: the known tree-wide class ("not yours to fix wholesale").

## g) Questions

1. **Which radius do you want for the Flightradar24 entry?** The card's rings reach 20 km, so 25000 m fills it; the component's README warns that a larger area brings Flightradar24's rate limiting. I could not find a documented limit, and the choice is a trade between what the card shows and how hard the integration polls (default every 20 s).
2. **Do you accept the two data flows this feature adds?** The integration sends the centre and the radius of the circle around the home to Flightradar24 with every poll, so Flightradar24 learns roughly where the home is; and the browser of whoever opens the dashboard loads terrain tiles from AWS and airport tiles from jsDelivr. The repository stays free of coordinates (an assertion fails the evaluation otherwise), but this is a decision about a third party, not about a file.
3. **Should the Overview carry a tile for the Flightradar24 sensor beside the shortcut** (for example the number of aircraft within 5 km), once the entry exists? I left it out because the sensor does not exist until you add the entry, and a tile for a missing entity shows "not found".

## What this report does not prove

- That the dashboard opens on the live instance: nobody signed in there for this work; the proof in a browser was made on a scratch instance of the same package.
- That the integration works against Flightradar24: no entry exists on the live instance and none was added on the scratch one.
- That the Overview shortcut renders: it was read in a store.
- Who fired the deploys of generations 1080 and 1081 and how their batteries ended: other sessions' reports cover them.
- That the three `nix-import-lint` findings are queued: one row exists for two of them.

## Harvest record

- `TODO_LIST.md`, `[ready]`: "Post-deploy battery: a section for the Airspace dashboard of Home Assistant" (item 3), with its pair in `docs/todo/services.md`.
- `docs/todo/services.md`, `[blocked:user]`: "Home Assistant Airspace: add the Flightradar24 entry on the live instance and read the card with real aircraft" (items 1 and 2).
- Minted one queue row and two library rows, closed none (section d, item 7). Every other item of section f names why it was not harvested.
