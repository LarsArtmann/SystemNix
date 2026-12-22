# The browser remote of the television: module, scripts, dashboard, selftest and negative legs are written and proven in a worktree; nothing is ported to the tree yet, and nothing is deployed (2026-12-21 09:56)

> **Superseded in part (2026-12-22 21:50):** the module is in the tree since `84b0b9649` and live since generation 1080 (2026-12-22 17:38), and the remote ran on the set the same evening. The state now is in [the report of 2026-12-22 21:12](./2026-12-22_21-12_tv-browser-remote-live-generation-1080-second-wave-in-tree-set-without-power-full-status.md); what stays open from this report is the pointer-step series, the dashboard seen in a browser and the certificate question.

The state of the browser remote at 09:56 on 2026-12-21, on `a9312d931`. Live generation `27.05.20261216.23bf328`. It continues the report of 03:41 of the same day.

**The ask.** Remote control of the television's native browser from Home Assistant (open a page, pointer, click, scroll, back, text entry), from a dashboard and from scripts. The session was told to work as a manager with subagents of Z.ai (the only pool allowed, at most two at once), then, after the pool ran into its five-hour limit, to carry on itself.

**In one paragraph.** Everything of the remote now exists in a detached worktree and passes what can be passed without a full system evaluation: the module (written by a subagent from this session's spec and reviewed), the enable line on evo-x2, the Overview shortcut, a selftest of the input client that runs green in the Nix build sandbox (39 checks), a new `--state` leg of the pairing selftest, and a negative group with its control. Home Assistant's own config gate passes on the rendered configuration, and all 3068 assertions of evo-x2 hold. The runbook section and the glossary rows are in the tree. Not done: the port of five files into the tree, the full toplevel evaluation (broken at an earlier commit by another session's work), the negative harness run, three documents, the deploy, and the live proof on the set.

## Where everything is

| Piece                                                                    | Where                                                  | State                                                                                                                         |
| ------------------------------------------------------------------------ | ------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------- |
| Input client                                                             | inside the new module, as `pkgs.writeText`             | byte-identical to the client proven against the set at 03:41                                                                  |
| Module `home-assistant-television-browser.nix` (981 lines)               | worktree, new file                                     | written by the subagent `tv-browser-module` (glm-5.4) from this session's spec; reviewed; one assertion added by this session |
| `modules/nixos/services/home-assistant.nix` (+13 lines)                  | worktree                                               | a binding, the Overview shortcut to `/tv-browser`, the path in `overviewDashboards`                                           |
| `platforms/nixos/system/configuration.nix` (+5 lines)                    | worktree                                               | `television-browser.enable = true`                                                                                            |
| `flake/parts/checks/selftests.nix` (+394 lines)                          | worktree                                               | the `--state` leg of `home-assistant-television-selftest`, and the new `home-assistant-television-input-selftest`             |
| `scripts/negative-test-lints.sh` (+13 lines)                             | worktree                                               | the group `hatv` (two fail legs) and `hatv-control`                                                                           |
| Runbook section "The browser remote"                                     | `docs/services/lg-tv.md`, lines 104 to 161             | in the tree, `dprint check` passes                                                                                            |
| Glossary rows (Browser remote, Input client, Input socket, Pointer step) | `docs/DOMAIN_LANGUAGE.md`, lines 130 to 133            | in the tree, `dprint check` passes                                                                                            |
| First report of the day                                                  | `docs/status/2026-12-21_03-41_tv-browser-remote-...md` | the measurements on the set and the design                                                                                    |

The worktree is `~/.cache/television-browser/wt`, cut at `8a7db4e63`; its diff is five files, 1406 insertions and no deletion. Its logs are under `~/.cache/television-browser/verify/` and `~/.cache/television-browser/agent-a/`.

### a) Fully done

1. The measurements, the design and the input client (the report of 03:41).
2. The pairing module's `--state` argument and its read-only `stateDirectory` option (in the tree since 02:26).
3. The runbook section and the glossary rows (subagents, reviewed: every word of the glossary change was compared with the file before the edit).
4. The selftest of the input client: three fake TLS televisions in one build, 39 checks (the frames that reach the socket, five runs refused before any session, a missing and a foreign key, a closed port, a bare socket path, a refused socket with the set's reason in the message, the ping answered in every session, the register manifest, the key in no output). Proven in the build sandbox from the tree's own derivation: a rebuild in check mode gives 39 passes, 0 failures, in 5 s.
5. The `--state` leg of the pairing selftest: written, built and passed in the sandbox (the key, the receipt and the device id land where the argument says, and nothing under the config directory's own `television`; without the argument they land there).
6. The module: its option evaluates to the client's store path, the scripts, helpers, services and dashboard render as designed, and Home Assistant's config gate passes on the rendered configuration (`"failures": []`; the three `shell_command` services through the allow list, `webostv.button` and `webostv.command` through their `services.yaml`).
7. All 3068 assertions of evo-x2 hold with the worktree's changes (one evaluation, 128 s), among them the module's two (the remote needs the pairing module; the dashboard names only entities the module defines) and the Overview's (the new shortcut's path is a served dashboard).

### b) Partially done

1. The five files of the worktree: proven as far as listed, not ported. Not yet run on them: the full toplevel evaluation, the negative harness, the formatter after the last edits (the five files were formatted; three lines of another session that the formatter touched were put back, so that the patch carries only this session's hunks).
2. The runbook: it documents the module and the selftest as "in the tree, live with the next deploy that carries it"; they are in the worktree until the port.

### c) Not started

1. The port of the five files into the tree (one batch, the new module tracked in the same command).
2. The full toplevel evaluation of evo-x2 with the port, and `nix flake check --no-build` for the syntax of everything.
3. The negative harness: `CASES=hatv-control` first, then `CASES=hatv`.
4. A `FEATURES.md` row, a `CHANGELOG.md` entry, and a routing row in `AGENTS.md`.
5. The deploy, the battery, and the live proof through Home Assistant's API with the set's screen looked at.
6. A clean series for the pointer step; the screenshot of the dashboard; the purge of the scratch (`probe_key`, `key.pem`); the queue rows for what remains.

### d) What went wrong

1. **The subagent pool ran out.** The module agent was cut at 07:25 by the five-hour usage limit of Z.ai (it resets at 15:35:58), a few minutes before its report. On the owner's word it was resumed once and reported; nothing else was dispatched after the limit, so the remaining work was done directly.
2. **My spec for the module had two defects**, both caught by the subagent: `inherit scripts;` renders a `scripts` key and not Home Assistant's `script` section, and a button helper read a name that was not bound. The untested spec would have failed the config gate.
3. **The first sandbox runs of the selftest failed on my own errors:** the builder of `runCommand` runs with errexit (the legs that expect exit 1 and 2 killed it), and my generator indented the fake's lines twice. Both fixed; a third run timed out on a busy nix database under load; the fourth passed.
4. **A false green in my earlier local test:** the "bare socket path" leg set its environment variable for the client, but the fake reads it at its own start, so that leg never saw a bare path. The selftest now starts three fakes, one per mode.
5. **The full toplevel evaluation of evo-x2 was broken in the tree at `264a65f78`** by another session's work (`services.ai-meter.dashboard` is read-only and set by the ai-meter input and by the tree's module; and two assertions: a loopback Gatus URL on port 9100 that is not registered, and a negative price in `services.ai-meter.costs`). At `8a7db4e63` all assertions pass; the toplevel was not retried there.
6. **Three lines of another session are unformatted in HEAD** (`home-assistant.nix` 3138 and 3409, `selftests.nix` 845); the formatter in the worktree changed them and I put them back.
7. **A hunt of five commands for the deployed Home Assistant package** before a path out of the transcript ended it; and the earlier items of the 03:41 report stand (the unverified pairing change in HEAD, the step law noted cleaner than it is, the scratch that was not cleaned, since done).
8. The earlier local test file and the sandbox logs are still under `~/.cache/television-browser/`.

### e) What to improve

1. The step sizes on the dashboard are approximations of a timing-dependent law; one clean series would let the runbook and the labels say what a step is.
2. The negative harness group is only as good as its control, and the control needs a tree whose toplevel evaluates: run it right after the port.
3. The config gate covers the feature types of the main dashboard only (no feature types are used here); the other modules' dashboards are still outside it.
4. The client asks for all 27 permissions of the pairing record because the one the input socket needs is not known.
5. A failed script stops with a message that only a trace shows; the dashboard's notice covers the set being off. A visible notice for a failed run would need a service such as `persistent_notification.create`, which the gate does not know.
6. Nothing here is proven as the `hass` user inside Home Assistant's sandbox; that proof comes with the deploy.
7. `printf` in the tool shell zeroes a hexadecimal argument with letters (one leg passed for the wrong reason until the keys were written as literals); a line in `AGENTS.md` beside the `printf --` lesson is owed.

### f) Next

1. Retry the full toplevel evaluation in the worktree at its current commit; if it passes, the port has its proof.
2. Port the five files in one batch: the new module copied and tracked in the same command, the four tracked files through `git apply` of the worktree's diff; parse and evaluate in the tree right after.
3. `nix flake check --no-build` for the syntax of the whole flake.
4. `CASES=hatv-control bash scripts/negative-test-lints.sh`, then `CASES=hatv`: two fail legs must throw their markers, the control must pass.
5. The row in `FEATURES.md` (beside "Television Dashboard", line 64) and the entry in `CHANGELOG.md`.
6. The routing row in `AGENTS.md` (the table row after the paperless-facts row), formatted through a copy with the word comparison first.
7. Re-read the runbook section against the final module (names, the tap and hold rule, the notice).
8. Read the pressure and the deploy gates; deploy on the owner's word.
9. After the switch: the log to its `deploy exited` line, the two anchors, the battery summary, the unit's preStart link for `tv-browser.yaml`.
10. Prove it live through Home Assistant's API: the helper, the six scripts against the probe page, the dashboard's YAML served at `/tv-browser/tv-browser.yaml`.
11. Look at the set's screen once during a run of each kind (open, move, click, scroll, back, type).
12. One clean series for the pointer step; adjust the runbook.
13. A screenshot of the dashboard through headless Helium; trash the browser profile and read the port and the process list afterwards.
14. Return the set to HDMI 2 and to the state the owner names.
15. Purge the scratch: `probe_key`, `key.pem`, the old logs; remove the worktree.
16. Verify the sleep reference (`home-assistant.nix` 2227 and 2228) by evaluation.
17. Queue what remains into `TODO_LIST.md` and the library rows when the session stops.
18. The `printf` lesson in `AGENTS.md`.
19. Find the one permission the input socket needs, to shrink the register's ask.
20. Extend the config gate to the feature types of every module's dashboard.

### g) Questions

1. **The deploy.** The remote is live only after `nix run .#deploy`, which restarts Home Assistant and carries whatever else the tree holds. May this session deploy once the worktree's patch is in the tree and the full evaluation passes, or do you deploy?
2. **The set's screen.** The live proof needs about three minutes of the television showing its browser (open, pointer, click, scroll). The set is on and shows HDMI 2 since 01:19. When may the session take the screen, and should the set end on HDMI 2 and on, or in standby?
3. **Two lines of another session.** `home-assistant.nix` 2227 and 2228 read `services.home-assistant-sleep`, while the sleep module declares `services.home-assistant.sleep`. By reading, the Overview never gains its Sleep tile and shortcut; this was not evaluated and not touched. If that is confirmed, may this session correct the two lines, or does its session own them?

## What this report does not prove

- That a frame from the client changes the page in the browser: the set accepted the three sessions and their scroll frames at 03:41, and nothing was watched.
- That any of it runs as the `hass` user inside Home Assistant's sandbox, or that the scripts' Jinja renders as designed: the config gate checks the YAML, not a run.
- That the toplevel of evo-x2 evaluates with the port: the assertions do, the toplevel was last tried at an older commit and failed there for another session's reason.
- That the two fail legs of `hatv` throw their markers, and that their control passes: not run.
- That the dashboard renders in the frontend: its YAML is generated and parsed, not shown.

## Follow-ups

Nothing of section f is queued in `TODO_LIST.md` or a domain library: deliberately not harvested, because the work is in flight in this session. When the session stops, items 12, 16 and 18 to 20 become rows.
