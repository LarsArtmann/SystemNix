# The done prompt arrived again at 06:41: the Airspace state is unchanged since 01:48 (live on generation 1082, the Flightradar24 entry still the owner's step); what the first report forgot: the harvest ran without its skill's procedure, the integration registry was not read, and one of its sentences miscounted the unharvested items (2026-12-23 06:52)

The state of the Airspace work at 06:52 on 2026-12-23, on `5d714bf9c`. Second report of the same session: the prompt arrived again four and a half hours after the first (`docs/status/2026-12-23_01-48_airspace-dashboard-live-since-generation-1080-by-another-session-flightradar24-entry-open-stale-close-out-corrected-lock-audit-repaired-full-status-self-review.md`), which holds the timeline and the evidence of the work; this one re-verifies that state and answers the three questions of the prompt a second time, against the first report.

**The ask.** Add `AlexandrErohin/home-assistant-flightradar24` and `LarsArtmann/airspace-3d-card` to the Home Assistant of evo-x2, step by step, until everything works; then report what was forgotten, what could be better, what to improve, with sections a) to g).

**In one paragraph.** Nothing changed for the feature since 01:48: the card, its resource, the dashboard and the Overview shortcut are live on evo-x2 since generation 1080 (Home Assistant started 2026-12-22 17:38:51), carried by generations 1081 and 1082 (1082 since 01:29, the unit not restarted), and the Flightradar24 entry is still missing on the live instance, so the card still has no sensor. What the first report forgot: I harvested its two rows by hand without loading the procedure of the skill that owns harvesting; I never read the integration registry that the routing table of `AGENTS.md` names for every service-module change (a grep of it at 06:52 finds no rule about a Lovelace dashboard; it was not read in full); and the first report's sentence about which items were not harvested names only some of them (a dated correction note stands beside it now).

**Scope line.** Verified for this report, between 06:41 and 06:55: the clock; `git rev-parse --short HEAD` (`5d714bf9c`) and an empty `git status --short`; the running generation (`readlink /nix/var/nix/profiles/system`: `system-1082-link`, written 01:29); the unit (`systemctl show`: active since 2026-12-22 22:17:56); the live files under `/var/lib/hass` read with sudo through `~/.cache/ha-fr24/scratch/live-check4.sh` (the card link, one component link for the integration, one entry in `.storage/lovelace_resources`, the shortcut in `.storage/frontend.system_data`, zero entries of the integration's domain, the dashboard key in the live `configuration.yaml`); against the tree: `scripts/post-deploy-check.sh` names no Airspace (0 lines), the two deploy batteries name no `nix-import-lint` (0 lines), `pkgs/airspace-3d-card.nix` has no `updateScript` (0 lines), so the three rows of the first report describe open work; a sweep of every `.md` and `.nix` file for "deploy pending", "next deploy", "not deployed" and "in tree" beside "airspace" or "flightradar": the hits are the lesson in `AGENTS.md`, the reports and their index row, and the corrected sentences of `FEATURES.md` and `docs/DOMAIN_LANGUAGE.md` (nothing of this change says "deploy pending" any more); `docs/agents/integration-registry.md` grepped for "lovelace" and "dashboard" (three hits, none a rule about a dashboard); `ss -ltn` for the ports of the scratch instance and its browsers (18117, 9333 to 9335: none listening). NOT verified: everything the first report lists as not verified (the dashboard in a browser on the live instance, any real Flightradar24 call, the Overview shortcut rendered, the deploy logs of 1080 to 1082, the full `nix flake check` walk); and for this pass: the Home Assistant journal was not read for errors between 02:05 and 06:41; `docs/agents/integration-registry.md` was grepped, not read; the `docs-gates` battery (freshness, annotate, routing, cadence) ran over neither Airspace report; `scripts/session-start-probe.sh` was not run.

## What changed since the 01:48 report

- The feature: nothing. Generation 1082 runs since 01:29; Home Assistant was last started at 22:17:56 on 2026-12-22; the integration's entry is still missing.
- The tree: the daemon committed everything that was pending at 02:10 (the lesson extension in `AGENTS.md`); the working tree is empty at 06:52.
- The first report: one dated correction note added at 06:55 under its section f) (see below). Nothing else of it was rewritten.

## What the first report forgot

1. **The harvest ran without its procedure.** I wrote the two rows from the rules of the TODO system in `AGENTS.md` and did not load the skill that owns harvesting (the status-report skill names it as the step after a report). Checked afterwards against its five steps: the three questions are not rowed as tasks (right); "verify against code" was done only now, at 06:52, and the three rows stand; the rows cite the report and name the files, without line numbers.
2. **The integration registry was not read.** The routing table of `AGENTS.md` says to read `docs/agents/integration-registry.md` before any service-module change. I read the service runbook and not that file on 2026-12-21. A grep at 06:52 finds no rule about a Lovelace dashboard, a card resource or a custom component in it; the file was not read in full, so "nothing was required" is a grep's answer, not a reading's.
3. **One sentence of the first report miscounts.** It says items "4, 5 and 11 to 15" are not harvested; the items not harvested are every item except 1 and 3 (2, 4 to 10, and 11 to 16), each with its reason. A dated correction stands beside the sentence now.
4. **The owner's step was told late.** The Flightradar24 entry could be added from the first live start (17:38:51 on 2026-12-22). The owner reads it in a report of 01:48; the close-out of 21:40 said nothing was deployed. Had that close-out been right, the three questions would have reached the owner about eight hours earlier, and the dashboard could have shown real aircraft the same evening.
5. **I edited the first report twice in the minutes after writing it** (to add generation 1082). Right for a file of the same session minutes old, and a habit to watch: a report is a snapshot; a later fact goes into a new report or a dated note.
6. **Not run at any point of the session**: `scripts/session-start-probe.sh`, the `docs-gates` battery over the reports, a re-rank of the NOW block of the queue.

## a) Fully done

Unchanged from the first report (its section a, ten items): the card package; the module and its option; the build-time gate extension; the selftest and the negative group with its controls; the enable line; the scratch proof on the deployed package and the browser proof (card registered and rendered three times without a location and once over terrain with demo traffic); the lock audit repair; the runbook, the domain language, `FEATURES.md`, `CHANGELOG.md` and `AGENTS.md`; live on generations 1080 to 1082 by other sessions' deploys, read again at 06:41; the `deadnix` tree check repaired.

Added by this pass: the sweep for stale deploy phrases (clean for this change); the three rows checked against the code; the absence of leftover listeners of the scratch work.

## b) Partially done

Unchanged from the first report: the dashboard end to end (no sensor until the owner's entry); a real Flightradar24 poll from the unit's sandbox; the Overview shortcut (in the live store, never seen rendered); the post-deploy battery section (queued); the proof scripts (under `~/.cache/ha-fr24/scratch/`, nothing in the tree).

## c) Not started

Unchanged from the first report: the battery section; a VM test or a repository script for the unit's pre-start; an update path for the card package; a Gatus check on the card file; the component's 2.9.0 extras; the full `nix flake check --no-build --all-systems` walk after the change; the session-start probe. Added: the `docs-gates` battery over the two Airspace reports.

## d) What went wrong

Unchanged from the first report (its section d, nine items): the stale close-out of about 21:40; the copy of `/` on 2026-12-21; four hours of failing evaluations after another session's lock wave; ten runs of the browser harness; the edit tool's re-indentation; three `nix-import-lint` findings in other sessions' files; one queue row minted and none closed; the errors of other integrations seen in the live journal and not diagnosed; the Sleep tile of the Overview, queued by another session.

Added by this pass: the harvest without its procedure; the registry not read; the miscounted sentence; the owner's step told late.

## e) What to improve

Unchanged from the first report (its section e, seven items): a one-command answer to "is my change live"; a command that applies the lock audit's repair; the build-time lint checks run nowhere regular; one scratch harness for Home Assistant; test each new line of a harness before the long run; the hyphen rule as an assertion; the deploy state in one document only.

Added:

8. **Load the procedure of a step before doing it by memory.** The harvest took two minutes by hand and was checked afterwards; loading the skill first would have made the check the step itself.
9. **Read the document the routing table names for the kind of file before the change**, as a fixed step of the first hour: here `docs/agents/integration-registry.md`.
10. **Tell the owner an owner's step the moment it becomes possible**, in the progress message, not in the final report.

## f) Next

Carried from the first report with the state of 06:52; harvested rows unchanged (items 1 and 3).

1. **The owner adds the Flightradar24 entry on the live instance** (the radius in metres), then the card is read with real aircraft and one poll is proven from the unit's sandbox. Impact Critical; effort S; Feature. Harvested on 2026-12-23 at 01:50 (library, blocked on the owner); still open at 06:41 (zero entries).
2. **The Overview shortcut is seen rendered** on the live Overview. Impact Medium; effort S; Verification. Not harvested (rides item 1).
3. **The post-deploy battery gets a section for the Airspace pieces.** Impact High; effort M; Quality. Harvested on 2026-12-23 at 01:50 (queue and library); still open at 06:52 (the script names no Airspace).
4. **A repository scratch harness for Home Assistant.** Impact Medium; effort M; Quality. Not harvested (merges a script of another session).
5. **A script that names the first generation carrying a path.** Impact Medium; effort S; Tooling. Not harvested (an idea of this session).
6. **A flake app that applies the lock audit's lines and re-locks.** Impact High; effort M; Tooling. Not harvested (the lock audit rows were not read).
7. **`nix-import-lint` joins the pre-deploy battery's lint section.** Impact Medium; effort S; Quality. Not harvested (widens a queued row); still open at 06:52 (neither battery names it).
8. **The third dangling reference** (`platforms/nixos/broadwell/forgejo-runner.nix`) is compared with the queued row. Impact Low; effort S; Bug. Not harvested.
9. **An update path for the card package.** Impact Low; effort S; Cleanup. Not harvested; still open at 06:52 (no `updateScript`).
10. **A VM test or a repository script that starts the unit with the Airspace pieces.** Impact Medium; effort L; Test. Not harvested.
11. **The energy-cost panel is declared twice.** Impact Low; effort S; Bug. Not harvested (another session's dashboard).
12. **The missing requirements of `ibeacon` and `apple_tv`.** Impact Low; effort M; Bug. Not harvested.
13. **Home Assistant takes five minutes to wrap up its start.** Impact Medium; effort M; Performance. Not harvested.
14. **The hyphen rule of dashboard keys as an assertion.** Impact Low; effort S; Quality. Not harvested.
15. **A Gatus check on the served card file.** Impact Low; effort S; Monitoring. Not harvested.
16. **The formatter over the Home Assistant documents.** Impact Low; effort M; Cleanup. Not harvested.
17. **The `docs-gates` battery runs over the two Airspace reports** (freshness, annotate, routing, cadence), so their items are counted by the tool that owns them. Impact Medium; effort S; Quality. Not harvested: one command of the next docs pass, no row needed unless it fails.
18. **The deploy-state phrases of other features in the Home Assistant row of `FEATURES.md`** ("in tree, deploy pending", "live on evo-x2 from its next deploy") and in the runbook's lines on the home location and the zones ("in tree, deploy pending at authoring") are read against the running generation, as this change's were. Impact Medium; effort S; Docs. Not harvested: other sessions' features, each phrase qualified by its author; named here because the sweep of this pass found them.
19. **The first-generation script of item 5 gets a line in the close-out rule of `AGENTS.md`** once it exists. Impact Low; effort S; Tooling. Not harvested (depends on item 5).

## g) Questions

The same three as the first report; none can be answered from the tree or the instance.

1. **Which radius do you want for the Flightradar24 entry?** 25000 m fills the card's 20 km ring; the component's README warns that a larger area brings Flightradar24's rate limiting (poll every 20 s by default).
2. **Do you accept the two data flows?** The integration sends the centre and the radius around the home to Flightradar24 with every poll; the browser of whoever opens the dashboard loads terrain tiles from AWS and airport tiles from jsDelivr. The repository and the nix store hold no coordinates (an assertion fails the evaluation otherwise).
3. **Should the Overview carry a tile for the Flightradar24 sensor beside the shortcut** (for example aircraft within 5 km), once the entry exists?

## What this report does not prove

- Everything the first report does not prove: the dashboard in a browser on the live instance, a real Flightradar24 call, the Overview shortcut rendered, the deploy logs of 1080 to 1082, the full `nix flake check` walk.
- That the integration registry asks nothing of this change: the file was grepped for two words, not read.
- That the Home Assistant journal between 02:05 and 06:41 holds no new error: not read.
- That the two Airspace reports pass the `docs-gates` battery: not run.

## Harvest record

- No row minted by this report. The two rows of the first report (one queue row with its library pair, one library row blocked on the owner) were checked against the tree at 06:52 and stand.
- Items 2 and 4 to 19 are deliberately not harvested; the reason stands beside each.
- One queue row minted by the session in total, none closed (the work came from the owner's direct request).
