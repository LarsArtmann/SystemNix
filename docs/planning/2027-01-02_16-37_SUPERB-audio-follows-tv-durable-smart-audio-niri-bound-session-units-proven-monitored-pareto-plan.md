# SUPERB Pareto plan: audio follows the TV durably — smart-audio and its sibling session units bound to niri.service, proven, monitored, cleaned up

**Date:** 2027-01-02 16:37 CET (`date` CLI)
**Tree baseline:** SystemNix `master` at `899012c1d`, three commits ahead of origin (`0bb1cead5` smart-audio.nix, `165b30716` desktop.md, `899012c1d` the 16:28 status report), clean working tree.
**Live baseline (read at 16:37):** generation `90faf514e` (2026-12-29); `smart-audio.service` active since 2027-01-02 16:04:45 with the user drop-in `~/.config/systemd/user/smart-audio.service.d/10-niri-binding.conf` and the symlink `~/.config/systemd/user/niri.service.wants/smart-audio.service`; default sink `alsa_output.pci-0000_c6_00.1.hdmi-stereo-extra2` (HDMI 3 / TV, node 65, vol 0.98); focused window Helium on workspace `chat` / DP-2. The deployed generation still carries `WantedBy=/PartOf=graphical-session.target` in `/etc/systemd/user/smart-audio.service`, and `focus-new-windows.service`, `offline-banner.service`, `sev1-overlay.service` and `shutdown-overlay.service` are still defined there as `PartOf=/WantedBy=graphical-session.target` (restored by hand at 16:05 after the 2026-12-31 teardown).
**Prior plans and reports read for Step 0:** [the 2026-12-04 smart-audio report](../status/2026-12-04_03-05_smart-audio-stability-focus-follows-mouse-xwayland-death-status.md); [the 2027-01-02 16:28 report](../status/2027-01-02_16-28_audio-switching-tv-fixed-smart-audio-dead-since-display-manager-restart-bound-to-niri-service.md); `docs/todo/desktop.md` rows 205, 209, 212; the `docs/agents/desktop.md` Smart-Audio section; `modules/nixos/desktop/smart-audio.nix`, `focus-new-windows.nix`, `session-boot-audit.nix`, `niri-config.nix`; the 2027-01-02 12:02 SUPERB plan (format and granularity); the pareto-planning skill (with the owner's prompt divergences: Markdown instead of HTML, steps of at most 12 minutes).
**Method:** pareto-planning skill, three claims verified before ranking: the tree already carries the `niri.service` binding (`0bb1cead5`), the live `/etc/systemd/user/smart-audio.service` does not yet, and the four sibling units are still `graphical-session.target`-bound.

## Request

After the audio-to-TV repair session, the owner asked for the Pareto breakdown (the 1 % that delivers 51 %, the 4 % that delivers 64 %, the 20 % that delivers 80 %, and the rest to reach 100 %), a comprehensive plan of 30-to-100-minute tasks in a table, every task split into steps of at most 12 minutes in a second table, both sorted by importance/impact/effort/customer value, the whole plan written with context and an execution graph into `docs/planning/<date>_<time>_SUPERB-name.md`, then `git status`, a very detailed commit, and a push. Do not verschlimmbessern.

## What was found (in six lines)

1. **The code fix is in tree but not in a generation.** `0bb1cead5` binds `smart-audio.service` to `niri.service`; the running generation `90faf514e` predates it and `/etc/systemd/user/smart-audio.service` still says `graphical-session.target`, so a second source of truth lives only in the user drop-in and its wants symlink.
2. **The live audio path is currently correct.** `smart-audio.service` is active, routed DP-2 on start (node 65), default sink is `hdmi-stereo-extra2` at volume 0.98, and the Helium stream followed.
3. **Why it died:** a `sudo systemctl restart display-manager.service` on 2026-12-31 07:23:36 stopped every `PartOf=graphical-session.target` unit with the old session; `graphical-session.target` stayed active (its `ActiveEnterTimestamp` never moved from 2026-12-30 19:52:20), so the new `niri.service` at 07:24:42 did not re-start the target's wants and smart-audio stayed cleanly `inactive` for two days.
4. **The same teardown left four more units dead** (`focus-new-windows`, `offline-banner`, `sev1-overlay`, `shutdown-overlay`); they are restored by hand only and stay `graphical-session.target`-bound in the tree.
5. **The blind spot is monitoring:** the user-unit monitor alerts on `failed` units, not on a session-wanted unit that is cleanly `inactive`; nothing noticed smart-audio was gone for two days.
6. **Docs drift exists in the same area:** `FEATURES.md` still claims WirePlumber profile priority rules and a smart-audio JSON IPC/Gatus socket check, neither of which the current modules carry.

## The result this plan buys, and how it is measured

The outcome: audio follows the TV after any login, display-manager restart or niri restart; the same class of session units cannot silently die; the binding is proven by an in-tree selftest and a live monitor; the interim override is gone; the root cause of the target state bug is documented or bounded.

| Check                          | True when                                                                                                                                                                                                                     | Share |
| ------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----- |
| C1 the binding is live         | a generation carries `0bb1cead5`; `/etc/systemd/user/smart-audio.service` reads `WantedBy=niri.service` and `PartOf=niri.service`; the user drop-in and wants symlink are removed; `DropInPaths` is empty; audio is on the TV | 40 %  |
| C2 it survives restarts        | after a real niri restart (healthcheck or logout/login) `smart-audio.service` is active with no manual step and routes to the focused output; no error in its journal                                                         | 20 %  |
| C3 the class is fixed or ruled | `focus-new-windows` and the three overlays are bound to `niri.service` (or the owner rules the scope), the audit of session-bound units is written, and a machine check guards the rule                                       | 15 %  |
| C4 it cannot silently regress  | an in-tree selftest proves stale-socket rejection, socket wait, settle/cooldown and profile-already skip; a health signal flags a wanted-but-inactive session unit or a wrong default sink                                    | 15 %  |
| C5 understood and tidy         | the `graphical-session.target` state bug has a capture procedure and proven-or-bounded explanation; FEATURES/runbooks/todo rows are true; no interim residue; the closing report names all                                    | 10 %  |

## Step 1: the Pareto breakdown

**The 1 % (T01 to T03, about 3 hours, one deploy): about 51 %.** A normal deploy turns the in-tree binding into the generation, then the user drop-in and its symlink go, then one live restart proves `PartOf=niri.service` works. This buys C1 and C2 whole; without it, the durable fix lives in a hand-written override that a future cleanup or a session restart can erase.

**The 4 % (T04 to T10, about 8.5 hours): to about 75 %.** Bind the four sibling units to `niri.service`, audit the remaining session-bound units, make the rule machine-checked, port the smart-audio selftest into the repo, add the missing health signal, and correct the two false FEATURES rows. This buys C3 and most of C4.

**The 20 % (T11 to T22, about 11 hours): to about 90 %.** Prove or bound the `graphical-session.target` state bug, let the daemon reconnect on event-stream EOF, validate config loudly, write the recovery recipe and domain terms, harvest the todo rows, clean residue, and run the live proofs (switch, audible tone, volume, healthcheck, ordering). This finishes C4 and C5 and closes the failure modes behind the incident.

**The other 80 % of the work (T23 to T27, about 5 hours): the last 10 %.** Metrics for switches/current output, the TV-only-vs-focus-following owner decision, the game-mode design record, the Python-to-Go re-review, and the closing verification report. This is value-add and hygiene; it must not delay tiers 1 and 2.

## The gates only the owner opens

| Gate | The question                                                                                                                                                                                            | Unlocks  |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- |
| G1   | fire the deploy now (io PSI some avg10 around 34 % was read at 16:28; today's 09:06 deploy ended exit 3 on an unrelated NEW smoke failure), or leave the durable binding for the next scheduled deploy? | T01      |
| G2   | a quiet minute for the audible test tone and a deliberate DP-1 to DP-2 focus switch (the switch tears the ALSA sink)                                                                                    | T18      |
| G3   | is the DP-1 monitor audio ever wanted, or should the router simply pin the TV? And is a "game mode" (pin audio and focus while a fullscreen window is focused) in scope?                                | T24, T25 |

## Step 2: the comprehensive plan (27 tasks, 30 to 100 minutes each, sorted)

Columns: tier, who (me or owner), minutes (estimates under this box's load), impact/effort/value (1 to 5), after (dependencies), done when (binary proof).

| #   | Task                                                                                                                                                                                                                                                                                            | Tier | Who   | Min | Impact | Effort | Value | After              | Done when                                                                                                                                                                                   |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---- | ----- | --- | ------ | ------ | ----- | ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| T01 | Deploy the tree state by the deploy ritual (quiescence, pressure gates, frozen worktree identity proof, foreground deploy, read `deploy exited`, anchors) so generation carries `0bb1cead5` and the new unit                                                                                    | 1    | me    | 100 | 5      | 3      | 5     | G1                 | `deploy exited code=0` with `PASS:` summary; `git merge-base --is-ancestor 0bb1cead5` against the running generation revision; `/etc/systemd/user/smart-audio.service` names `niri.service` |
| T02 | Remove the interim user binding and prove the live unit shape: trash `10-niri-binding.conf` and `niri.service.wants/smart-audio.service`, daemon-reload, assert `DropInPaths` empty, WantedBy and PartOf and After carry `niri.service` only, audio still TV                                    | 1    | me    | 45  | 5      | 1      | 5     | T01                | `systemctl --user show smart-audio.service -p DropInPaths -p WantedBy -p PartOf -p After`; journal shows no error; default sink `hdmi-stereo-extra2`                                        |
| T03 | Prove the lifecycle on the live compositor: restart `niri.service` once in a calm window (or wait for a niri-drm-healthcheck restart), verify smart-audio stopped and restarted via PartOf, re-routed to focused output, no start-limit                                                         | 1    | me    | 45  | 4      | 2      | 4     | T02                | journal shows Stop then Start plus `Audio routed to`; service active; no failed unit                                                                                                        |
| T04 | Bind `focus-new-windows.service` to `niri.service` (`after`/`partOf`/`wantedBy`) in tree, parse/eval, commit; live restore via runtime drop-in/symlink until next deploy                                                                                                                        | 2    | me    | 80  | 4      | 2      | 3     | T02                | eval prints `niri.service` in the three options; unit active; `systemctl --user show` PartOf includes niri.service                                                                          |
| T05 | Bind `offline-banner.service` and `sev1-overlay.service` to `niri.service` in tree, parse/eval, commit                                                                                                                                                                                          | 2    | me    | 80  | 3      | 2      | 3     | T02                | same three options eval to `niri.service`; both active                                                                                                                                      |
| T06 | Bind `shutdown-overlay.service` to `niri.service`, and audit every `PartOf=` or `WantedBy=graphical-session.target` user unit into a classification table (niri-bound daemon vs XDG autostart) in `docs/agents/desktop.md`                                                                      | 2    | me    | 60  | 3      | 2      | 2     | T05                | the audit table names every hit; no intended daemon left on the target                                                                                                                      |
| T07 | Make the binding rule machine-checked: eval assertion or extension in `session-boot-audit` (or a new guard) with a negative test, plus the comment that `WantedBy=niri.service` is allowed                                                                                                      | 2    | me    | 60  | 3      | 3      | 2     | T06                | check green on tree; a planted `WantedBy=graphical-session.target` mutation fails; `nix-instantiate --parse` clean                                                                          |
| T08 | Port the 2026-12-04 selftest harness into the repo as a flake check or selftest: stale socket ignored, late socket accepted, settle blip rejected, cooldown enforced, profile-already skip logs                                                                                                 | 2    | me    | 100 | 5      | 3      | 3     | none               | `nix build .#checks.x86_64-linux.<name>` green; a planted regression makes it red                                                                                                           |
| T09 | Monitoring: add a textfile metric and Gatus check that flags a wanted session unit cleanly `inactive` (start with smart-audio) and a wrong default sink vs focused output, with proof against live values                                                                                       | 2    | me    | 90  | 4      | 3      | 4     | T02                | metric in `:9100/metrics`; Gatus row green live; stop smart-audio in a scratch unit test makes it red                                                                                       |
| T10 | Correct `FEATURES.md`: smart-audio row (verify JSON IPC and Gatus socket claim against the module) and PipeWire audio row (WirePlumber profile rules removed 2026-09-19); run doc-counts if touched                                                                                             | 2    | me    | 45  | 3      | 1      | 2     | none               | rows match code; `bash scripts/check-doc-links.sh` OK; doc-counts check green if applicable                                                                                                 |
| T11 | Root-cause or bound the `graphical-session.target` active-with-stopped-wants state: write a capture procedure (systemd user debug or transaction log around display-manager restart), reproduce in scratch if possible, fix teardown in tree if warranted, document in `docs/agents/desktop.md` | 3    | me    | 100 | 4      | 4      | 3     | T03                | a written explanation or bounded hypothesis with exact commands; doc updated; fix landed or decision row                                                                                    |
| T12 | Daemon resilience: reconnect to niri event stream in-process instead of exiting and waiting `RestartSec=30s`; revisit RestartSec; parse/build/test                                                                                                                                              | 3    | me    | 90  | 3      | 3      | 3     | T08                | build green; simulated EOF reconnects without service restart or with short delay; journal clean                                                                                            |
| T13 | Strict config validation: invalid `SMART_AUDIO_OUTPUTS`, non-numeric settle/cooldown fail loud with clear message; add negative test leg                                                                                                                                                        | 3    | me    | 45  | 2      | 1      | 2     | T08                | two bad env cases exit nonzero with `FATAL` text; green case runs                                                                                                                           |
| T14 | Runbook truth pass: add recovery recipe (`systemctl --user start smart-audio`, `wpctl status`) and the interim-override cleanup checklist to `docs/agents/desktop.md`, remove stale claims                                                                                                      | 3    | me    | 45  | 3      | 1      | 2     | T02                | doc reads current live state; links OK                                                                                                                                                      |
| T15 | Harvest the open work: add library rows in `docs/todo/desktop.md` with Source pointers; at most 3 new queue rows in `TODO_LIST.md` per intake rule; add `docs/DOMAIN_LANGUAGE.md` terms (`session binding`, `niri-bound unit`)                                                                  | 3    | me    | 60  | 2      | 2      | 2     | none               | `bash scripts/check-todo-system.sh` WARN count not higher; terms defined; rows paired                                                                                                       |
| T16 | Residue cleanup: remove `/tmp/sa-extracted.py` and `/tmp/sa-tree.py`, move or delete `~/.cache/systemnix-smart-audio/` after T08, remove empty drop-in dirs, check no other user override residue                                                                                               | 3    | me    | 45  | 2      | 1      | 2     | T08                | the paths print absent or the harness lives in repo; `systemctl --user show -p DropInPaths` clean for session units                                                                         |
| T17 | End-to-end proof after the next real login or logout-login: smart-audio and all four sibling units start with no manual step; audio follows focused output; record in report                                                                                                                    | 3    | me    | 60  | 4      | 1      | 4     | T04, T05, T06      | journal and unit states after real session start; no manual starts in the transcript                                                                                                        |
| T18 | Live switch and audible proof with owner consent: play a short test tone on TV; focus DP-1 and back to DP-2; count journal switches; confirm settle and cooldown; no sink flap                                                                                                                  | 3    | me    | 60  | 4      | 2      | 4     | G2                 | tone heard (owner-confirmed); journal shows one switch per settled focus; TV back as default                                                                                                |
| T19 | Volume/mute persistence and healthcheck interaction: observe sink volume around a profile flip; confirm niri-drm-healthcheck restart does not duplicate or rapid-loop smart-audio; document                                                                                                     | 3    | me    | 45  | 2      | 1      | 2     | T03                | readings on paper; doc line in desktop.md; no restart counter growth                                                                                                                        |
| T20 | Systemd unit sanity: `systemd-analyze verify` the rendered unit, prove no ordering cycle with niri.service Before graphical-session.target, decide keeping or dropping `After=graphical-session.target`, check X-RestartIfChanged interaction                                                   | 3    | me    | 45  | 2      | 2      | 2     | T02                | verify output clean; eval/rationale recorded in module comment or doc                                                                                                                       |
| T21 | Post-deploy deployed-vs-tree proof and lint: compare deployed store daemon with tree script, run parse/statix/deadnix on touched Nix files and targeted tests/checks                                                                                                                            | 3    | me    | 45  | 3      | 2      | 2     | T01                | store script equals tree text; statix/deadnix clean on touched files; check green                                                                                                           |
| T22 | Documentation truth pass and formatting: welcome files `docs/agents/desktop.md`, `docs/agents/README.md` routing, `AGENTS.md` routing if needed, dprint on touched files only; `check-doc-links.sh`                                                                                             | 3    | me    | 60  | 2      | 2      | 2     | T10, T14           | links green; dprint check green on touched files; no unrelated churn                                                                                                                        |
| T23 | Metrics or a written decline: `smart_audio_current_output` and `smart_audio_switches_total` textfile collector, or a decision row saying why not                                                                                                                                                | 4    | me    | 60  | 2      | 2      | 2     | T09                | metric exported live or decision row with Source                                                                                                                                            |
| T24 | Owner decision TV-only vs focus-following (G3): write the decision record with consequences and cost; if TV-only, implement the one-line pin and retire the router                                                                                                                              | 4    | owner | 60  | 3      | 2      | 3     | G3                 | decision written; code either pinned or unchanged with reason                                                                                                                               |
| T25 | Game-mode design record (G3): pin audio and focus to TV while a fullscreen window is focused; decision only, no code until ruled                                                                                                                                                                | 4    | me    | 60  | 2      | 2      | 2     | G3                 | draft decision record opens and closes with the owner's answer                                                                                                                              |
| T26 | Re-review smart-audio language choice against the 2026-12-07 ROADMAP trigger; record verdict, no rewrite unless the trigger is met                                                                                                                                                              | 4    | me    | 45  | 1      | 1      | 1     | none               | verdict line in ROADMAP or decision note with evidence                                                                                                                                      |
| T27 | Closing verification and report: check C1 to C5, write status report with every item state, tick or annotate this plan, ensure tree clean and pushed                                                                                                                                            | 4    | me    | 60  | 2      | 1      | 2     | T03, T09, T17, T21 | report placed with counted filename; `git status` clean; plan rows annotated; C1 to C5 evidence listed                                                                                      |

## Execution graph

```mermaid
flowchart TD
  subgraph T1["Tier 1, the 1 percent: the deployed binding, about 51 percent"]
    direction TB
    G1{"Owner G1: deploy now or wait?"}
    T01["T01 deploy by ritual, 100 min"]
    T02["T02 remove interim drop-in, prove unit, 45 min"]
    T03["T03 live niri restart proof, 45 min"]
  end
  G1 --> T01
  T01 --> T02
  T02 --> T03

  subgraph T2["Tier 2, the 4 percent: sibling class, tests, monitoring, docs, to about 75 percent"]
    direction TB
    T04["T04 bind focus-new-windows, 80 min"]
    T05["T05 bind offline-banner + sev1-overlay, 80 min"]
    T06["T06 bind shutdown-overlay + audit units, 60 min"]
    T07["T07 machine-check the rule, 60 min"]
    T08["T08 smart-audio selftest in repo, 100 min"]
    T09["T09 monitor wanted-inactive units + sink, 90 min"]
    T10["T10 FEATURES drift fix, 45 min"]
  end
  T02 --> T04
  T04 --> T05
  T05 --> T06
  T06 --> T07
  T08 --> T09
  T02 --> T09
  T10 -.-> T22

  subgraph T3["Tier 3, the 20 percent: root cause, resilience, proofs, docs, to about 90 percent"]
    direction TB
    T11["T11 root-cause target state bug, 100 min"]
    T12["T12 reconnect loop + RestartSec, 90 min"]
    T13["T13 config validation + negative tests, 45 min"]
    T14["T14 recovery recipe + cleanup checklist, 45 min"]
    T15["T15 harvest rows + domain terms, 60 min"]
    T16["T16 residue cleanup, 45 min"]
    T17["T17 real login/restart proof, 60 min"]
    T18["T18 live switch + audible proof, 60 min"]
    T19["T19 volume + healthcheck interaction, 45 min"]
    T20["T20 systemd analyze + ordering review, 45 min"]
    T21["T21 deployed-vs-tree + lint, 45 min"]
    T22["T22 docs truth pass + format, 60 min"]
    G2{"Owner G2: quiet minute for tone + switch"}
  end
  T03 --> T11
  T03 --> T17
  T03 --> T19
  T03 --> T20
  T01 --> T21
  T08 --> T12
  T08 --> T13
  T02 --> T14
  T04 --> T17
  T06 --> T17
  G2 --> T18
  T18 --> T19
  T02 --> T22
  T14 --> T22
  T10 --> T22

  subgraph T4["Tier 4, the other 80 percent of the work: the last 10 percent"]
    direction TB
    T23["T23 audio metrics or decline, 60 min"]
    T24["T24 TV-only vs focus-following decision, 60 min"]
    T25["T25 game-mode design record, 60 min"]
    T26["T26 language choice re-review, 45 min"]
    T27["T27 closing verification + report, 60 min"]
    G3{"Owner G3: TV-only? game mode?"}
  end
  T09 --> T23
  T02 --> T24
  G3 --> T24
  T24 --> T25
  T03 --> T27
  T09 --> T27
  T17 --> T27
  T21 --> T27
```

## Step 3: the fine breakdown (steps of at most 12 minutes each)

Each step names its own proof. "lease" commits under the daemon-pause marker with its deadman armed first; "ritual" deploys by the deploy section of [AGENTS.md](../../AGENTS.md) (frozen worktree, derivation identity, foreground, wait for `deploy exited`). The only files this plan writes in tier 1 and 2 are under `modules/nixos/desktop/`, `docs/agents/desktop.md`, `flake/parts/checks/` (or `scripts/`), and `docs/todo/`.

### Tier 1, the deployed binding

| Step   | What                                                                                                                                                                | Min | Done when                                                                                            |
| ------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --- | ---------------------------------------------------------------------------------------------------- |
| T01.01 | Reads before anything: `git status --short`, `git rev-parse HEAD`, live generation revision against HEAD, `git branch -r --contains` for the three unpushed commits | 3   | the three readings on paper; push of the plan commit has landed or is named as the only missing step |
| T01.02 | Pressure and holders: `/proc/pressure/io`, `/proc/pressure/memory`, `pgrep -af 'bin/deploy'`, newest deploy log tail without `deploy exited`                        | 3   | no holder; pressure and gate refusal read before firing                                              |
| T01.03 | Quiet-window check if gates refuse: read `/var/log/systemnix-deploys/` and guard trips since last hour; decide wait or owner force                                  | 4   | decision recorded; no retry loop into a storm                                                        |
| T01.04 | Detached worktree at HEAD under `~/.cache/audio-plan/wt`                                                                                                            | 2   | worktree exists; `git -C` HEAD equals main HEAD                                                      |
| T01.05 | Identity proof: `nix build --no-link --print-out-paths` of the target eval in worktree and main tree, outputs to a file                                             | 10  | equal paths, or the dirt named and deploy waits                                                      |
| T01.06 | Toplevel eval in the worktree (`nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath`) captured to a file                               | 10  | a drv path; no `attribute missing`, no `contents changed`                                            |
| T01.07 | Fire `nix run .#deploy` in the foreground (never background, never transient)                                                                                       | 5   | the deploy process is running                                                                        |
| T01.08 | Wait in bounded polls for the log's `deploy exited`; read tail only after that line                                                                                 | 12  | exit code and summary line on paper, 45 to 90 minutes expected                                       |
| T01.09 | Anchors: profile equals `/run/current-system`; boot entry names the running generation; generation revision is an ancestor of or equal to HEAD                      | 5   | three reads agree; `git merge-base --is-ancestor 0bb1cead5 <rev>` rc 0                               |

### Tier 1 continued, cleanup and live lifecycle proof

| Step   | What                                                                                                                                                  | Min | Done when                                                                                              |
| ------ | ----------------------------------------------------------------------------------------------------------------------------------------------------- | --- | ------------------------------------------------------------------------------------------------------ |
| T02.01 | Read live unit: `systemctl --user show smart-audio.service -p DropInPaths -p WantedBy -p PartOf -p After -p ExecStart`                                | 3   | drop-in and symlink still listed as expected before removal                                            |
| T02.02 | Trash `~/.config/systemd/user/smart-audio.service.d/10-niri-binding.conf` and the `niri.service.wants/smart-audio.service` symlink; remove empty dirs | 3   | `ls` prints nothing for both paths                                                                     |
| T02.03 | `systemctl --user daemon-reload`; re-read the four properties                                                                                         | 3   | DropInPaths empty; WantedBy/PartOf/After name niri.service and pipewire/wireplumber from the /etc unit |
| T02.04 | Audio proof: `wpctl status` default sink, `wpctl get-volume 65`, journal tail of smart-audio since restart                                            | 4   | sink is `hdmi-stereo-extra2`, volume not muted, no error line                                          |
| T02.05 | Verify `niri.service` Wants includes smart-audio from the /etc symlink and no duplicate unit from user dir remains                                    | 3   | dependency listing names smart-audio once                                                              |
| T03.01 | Pick a calm moment (no video playing or owner-approved window); read current focused output and default sink                                          | 3   | baseline recorded                                                                                      |
| T03.02 | Restart `niri.service` via the established path (or wait for niri-drm-healthcheck to do it) and time the restart                                      | 5   | niri active again; smart-audio journal shows Stop followed by Start                                    |
| T03.03 | Read smart-audio start log and routing line; confirm `Profile already` skip or one switch                                                             | 4   | `Audio routed to` the focused output; no error                                                         |
| T03.04 | Confirm start-limit counters and `NRestarts` did not grow beyond one                                                                                  | 2   | `systemctl --user show -p NRestarts` on paper                                                          |
| T03.05 | Record the readings in the runbook's live section or the next report                                                                                  | 3   | lines written with timestamp and node id                                                               |

### Tier 2, sibling units, guard, selftest, monitoring, docs

| Step   | What                                                                                                                                                     | Min | Done when                                                    |
| ------ | -------------------------------------------------------------------------------------------------------------------------------------------------------- | --- | ------------------------------------------------------------ |
| T04.01 | Read `modules/nixos/desktop/focus-new-windows.nix` unit block and current live state                                                                     | 4   | exact lines to edit and live unit state on paper             |
| T04.02 | Edit after/partOf/wantedBy to niri.service with comment; `nix-instantiate --parse` same command                                                          | 5   | parse OK; diff limited to unit block + comment               |
| T04.03 | Targeted eval of the three options via `nix eval --apply`                                                                                                | 8   | `niri.service` in all three                                  |
| T04.04 | Add runtime drop-in and wants symlink for focus-new-windows; daemon-reload; verify active                                                                | 6   | `PartOf` and `WantedBy` include niri.service; service active |
| T04.05 | Commit by pathspec under lease with deadman                                                                                                              | 8   | `git show --stat HEAD` names the module only                 |
| T05.01 | Read `offline-banner.nix` and `shutdown-overlay.nix` or `sev1-overlay.nix` unit blocks                                                                   | 6   | both edit sites identified                                   |
| T05.02 | Edit offline-banner and sev1-overlay to niri.service; parse                                                                                              | 6   | parse OK                                                     |
| T05.03 | Eval both units' after/partOf/wantedBy                                                                                                                   | 8   | both list niri.service                                       |
| T05.04 | Runtime drop-in + wants for both; start them; verify active                                                                                              | 8   | both active, PartOf and WantedBy include niri.service        |
| T05.05 | Commit under lease                                                                                                                                       | 8   | commit names the two modules                                 |
| T06.01 | Edit shutdown-overlay to niri.service; parse and eval                                                                                                    | 8   | options list niri.service                                    |
| T06.02 | Runtime drop-in + wants; start; verify active                                                                                                            | 6   | active and listed                                            |
| T06.03 | Enumerate every NixOS and HM user unit with `PartOf` or `WantedBy` graphical-session.target (`rg` plus `systemctl --user list-dependencies`)             | 8   | list on paper                                                |
| T06.04 | Classify each row (niri-bound daemon vs XDG autostart) and write the table in `docs/agents/desktop.md`                                                   | 10  | table complete; none missing                                 |
| T06.05 | Commit under lease                                                                                                                                       | 8   | commit names module and doc                                  |
| T07.01 | Read `session-boot-audit.nix` pull/install graph logic to find the smallest extension                                                                    | 6   | insertion point named                                        |
| T07.02 | Implement the guard: a compositor daemon unit must bind niri.service, or an allowlist with reason for target-bound exceptions                            | 10  | eval passes on clean tree                                    |
| T07.03 | Add the negative mutation (one unit moved back to graphical-session.target) and prove it fails                                                           | 8   | red output captured                                          |
| T07.04 | Add the explanatory comment for `WantedBy=niri.service` and run parse                                                                                    | 4   | parse OK; comment present                                    |
| T07.05 | Commit under lease                                                                                                                                       | 8   | commit names check file only                                 |
| T08.01 | Inspect `~/.cache/systemnix-smart-audio/` stub harness and choose repo shape (`scripts/test-smart-audio.sh` or flake selftest entry)                     | 8   | shape chosen; stubs identified                               |
| T08.02 | Extract the edited daemon into a test fixture or run it with stubbed PATH (niri, pw-dump, wpctl)                                                         | 10  | daemon starts against stubs                                  |
| T08.03 | Leg: stale socket file plus no answering niri returns None; late socket appears and wait succeeds                                                        | 10  | two assertions green                                         |
| T08.04 | Leg: 0.2 s focus blip rejected; 0.5 s dwell inside cooldown rejected; switch spacing at least 2 s                                                        | 10  | assertions green; logs match                                 |
| T08.05 | Leg: profile-already skip does not call `wpctl set-profile`                                                                                              | 6   | assertion green                                              |
| T08.06 | Wire into `flake/parts/checks/selftests.nix` or a new check with a run command                                                                           | 8   | `nix build .#checks.x86_64-linux.<name>` green               |
| T08.07 | Commit under lease                                                                                                                                       | 8   | commit names harness and check wiring                        |
| T09.01 | Decide metric shape: textfile collector flag for a wanted unit inactive, and sink-matches-focus check; read existing `system-health` user-unit collector | 8   | shape named; collector owner file named                      |
| T09.02 | Implement metric for wanted-but-inactive session units (systemd user manager query via machined bus proxy or smart-audio unit check)                     | 10  | metric value present in `:9100/metrics`                      |
| T09.03 | Implement sink check: default sink equals profile of focused niri output (or derive from `wpctl status` and `niri msg`)                                  | 10  | metric reflects current true state                           |
| T09.04 | Add Gatus check with threshold and runbook text; negative test by stopping a scratch unit or faking input                                                | 10  | check green live; fake bad state red                         |
| T09.05 | Commit under lease and deploy-ride note                                                                                                                  | 8   | commit names collector and Gatus config                      |
| T10.01 | Read `FEATURES.md` smart-audio and PipeWire rows against the modules                                                                                     | 5   | claims marked true/false                                     |
| T10.02 | Rewrite both rows to truth                                                                                                                               | 6   | diff read; no false claims                                   |
| T10.03 | Run `bash scripts/check-doc-links.sh` and doc-counts if touched                                                                                          | 5   | green                                                        |
| T10.04 | Commit under lease                                                                                                                                       | 5   | commit names FEATURES only                                   |

### Tier 3, root cause, resilience, proofs, docs

| Step   | What                                                                                                                                                                   | Min | Done when                                         |
| ------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --- | ------------------------------------------------- |
| T11.01 | Write the capture plan: how to capture systemd user manager transaction debug or journal dumps around the next display-manager restart, without disturbing the session | 8   | procedure in a scratch note                       |
| T11.02 | Read niri-session shutdown path and niri-shutdown.target conflict semantics against the 2026-12-31 journal                                                             | 10  | candidate race list on paper                      |
| T11.03 | Reproduce in a scratch user manager or check existing logs for portal restart timing; attempt bounded reproduction                                                     | 10  | result: reproduced or not with reasons            |
| T11.04 | Decide fix: explicit stop of graphical-session.target at teardown, or keep niri-bound units, or both; write decision in docs/agents/desktop.md                         | 10  | decision text written                             |
| T11.05 | Implement in-tree fix if chosen; parse/eval; commit under lease                                                                                                        | 10  | eval green; commit names change                   |
| T12.01 | Design reconnect loop around `subprocess.Popen(event-stream)`: on EOF log and re-find socket with backoff                                                              | 8   | pseudocode on paper                               |
| T12.02 | Implement loop keeping settle/cooldown state across reconnects                                                                                                         | 10  | python compiles; daemon still starts              |
| T12.03 | Decide RestartSec change (e.g. 5 s) with start-limit budget check                                                                                                      | 4   | value chosen with reason                          |
| T12.04 | Test with stub: event stream ends then new socket appears; no service restart needed                                                                                   | 10  | assertion green                                   |
| T12.05 | Build daemon derivation and eval unit; commit under lease                                                                                                              | 8   | build green; commit names module                  |
| T13.01 | Add env parsing validation with clear FATAL messages for invalid JSON and non-numeric seconds                                                                          | 8   | code compiles                                     |
| T13.02 | Add negative test legs to T08 harness for both invalid cases                                                                                                           | 8   | red by design; green on clean                     |
| T13.03 | Commit under lease                                                                                                                                                     | 6   | commit names module and harness                   |
| T14.01 | Read docs/agents/desktop.md Smart-Audio section and list stale or missing lines                                                                                        | 5   | list on paper                                     |
| T14.02 | Add recovery recipe, cleanup checklist, and current-state lines                                                                                                        | 8   | text lands; links OK                              |
| T14.03 | Commit under lease                                                                                                                                                     | 5   | commit names doc only                             |
| T15.01 | Read TODO system house rules and queue intake cap                                                                                                                      | 4   | cap remembered (at most 3 queue rows)             |
| T15.02 | Add at most 3 queue rows for the top agent-actionable items with Source pointers                                                                                       | 8   | rows full-line; gate WARN not higher              |
| T15.03 | Add library rows (monitoring blind spot, session-binding class, selftest) to `docs/todo/desktop.md`                                                                    | 8   | rows paired or intentionally library-only         |
| T15.04 | Add `docs/DOMAIN_LANGUAGE.md` terms session binding, niri-bound unit                                                                                                   | 5   | terms defined                                     |
| T15.05 | Run `bash scripts/check-todo-system.sh` and commit under lease                                                                                                         | 8   | gate WARN count not higher; commit names all      |
| T16.01 | Remove `/tmp/sa-extracted.py`, `/tmp/sa-tree.py` and confirm absence                                                                                                   | 2   | paths absent                                      |
| T16.02 | Decide keep-or-delete `~/.cache/systemnix-smart-audio/` after T08 port; trash if redundant                                                                             | 4   | path gone or repo harness named                   |
| T16.03 | Find empty `smart-audio.service.d` dirs and stale user overrides; remove if empty                                                                                      | 4   | listing empty                                     |
| T16.04 | Commit any tracked cleanup under lease                                                                                                                                 | 4   | tree matches expectations                         |
| T17.01 | Wait for or coordinate next real logout/login or niri restart; record the time                                                                                         | 6   | time recorded                                     |
| T17.02 | After login: check smart-audio and four sibling units active with no manual command in transcript                                                                      | 8   | five `is-active` read active                      |
| T17.03 | Check audio default sink equals focused output and journal has no error                                                                                                | 5   | readings on paper                                 |
| T17.04 | Write the result into the next status report or runbook live section                                                                                                   | 5   | line written                                      |
| T18.01 | Get owner consent (G2) and quiet video window                                                                                                                          | 2   | consent recorded                                  |
| T18.02 | Play a short test tone on TV (`speaker-test` or `pw-play`) and ask owner if audible                                                                                    | 6   | owner confirms audible                            |
| T18.03 | Focus a DP-1 workspace, wait settle, read sink and journal switch line                                                                                                 | 6   | one switch logged, sink extra1                    |
| T18.04 | Focus TV workspace again, wait settle, read sink and journal switch line                                                                                               | 6   | one switch logged, sink extra2                    |
| T18.05 | Count switches over the test window and confirm cooldown spacing                                                                                                       | 4   | count on paper; no flapping                       |
| T19.01 | Read sink volume before and after one profile switch                                                                                                                   | 6   | values on paper                                   |
| T19.02 | Read niri-drm-healthcheck journal and NRestarts after a restart event or check timer state                                                                             | 6   | no rapid restarts; reading on paper               |
| T19.03 | Add findings to desktop.md and commit under lease                                                                                                                      | 6   | doc line; commit                                  |
| T20.01 | Run `systemd-analyze verify` on the rendered user units (or scratch copy)                                                                                              | 8   | no ordering cycle or error lines                  |
| T20.02 | Review `After=graphical-session.target` need and X-RestartIfChanged interaction; decide                                                                                | 5   | decision written in comment/doc                   |
| T20.03 | Commit any change under lease                                                                                                                                          | 5   | commit names file                                 |
| T21.01 | Compare deployed store daemon path and content hash with tree-extracted script after deploy                                                                            | 8   | equal text or mismatch named                      |
| T21.02 | Run `nix build --no-link --print-out-paths` of daemon derivation from tree and compare                                                                                 | 8   | same store path                                   |
| T21.03 | Run statix/deadnix on touched Nix files (pinned linters) and parse checks                                                                                              | 8   | clean                                             |
| T21.04 | Record results in the next report                                                                                                                                      | 3   | lines written                                     |
| T22.01 | Read `docs/agents/desktop.md`, `docs/agents/README.md` routing and `docs/DOMAIN_LANGUAGE.md` for touched facts                                                         | 6   | list of edits                                     |
| T22.02 | Apply doc edits; run `bash scripts/check-doc-links.sh`                                                                                                                 | 8   | links green                                       |
| T22.03 | Run `dprint check` on touched markdown files only                                                                                                                      | 6   | clean or formatted carefully with no table damage |
| T22.04 | Commit under lease                                                                                                                                                     | 8   | commit names docs only                            |

### Tier 4, the last 10 percent

| Step   | What                                                                                       | Min | Done when                           |
| ------ | ------------------------------------------------------------------------------------------ | --- | ----------------------------------- |
| T23.01 | Decide metric shape for smart-audio switches and current output; check collector placement | 6   | decision on paper                   |
| T23.02 | Implement metric or write decline decision row                                             | 10  | metric present live or row written  |
| T23.03 | Prove negative/positive leg and commit under lease                                         | 8   | proof on paper; commit              |
| T24.01 | Prepare owner question G3 with costs and consequences                                      | 6   | one-paragraph question written      |
| T24.02 | Record owner answer in decision record                                                     | 5   | answer written                      |
| T24.03 | If TV-only: implement pin; else leave router and note reason                               | 10  | code or doc diff                    |
| T24.04 | Commit under lease                                                                         | 6   | commit names record or code         |
| T25.01 | Draft game-mode design: trigger (fullscreen on TV), behavior, failure cases, cost          | 10  | draft in brainstorm or decision dir |
| T25.02 | Ask owner and record answer; no code without a yes                                         | 6   | answer written                      |
| T25.03 | Commit under lease                                                                         | 5   | commit names draft                  |
| T26.01 | Re-read ROADMAP re-review triggers and hash module size                                    | 6   | trigger state on paper              |
| T26.02 | Record verdict; no rewrite                                                                 | 5   | line in ROADMAP or decision note    |
| T26.03 | Commit under lease                                                                         | 4   | commit names file                   |
| T27.01 | Collect evidence for C1 to C5 with commands and timestamps                                 | 8   | evidence list written               |
| T27.02 | Write closing status report with counted filename                                          | 10  | file placed, name at most 255 bytes |
| T27.03 | Annotate this plan with each item state (non-destructively)                                | 8   | annotations visible                 |
| T27.04 | Final `git status`, commit under lease, push; report summary                               | 8   | clean tree; pushed ref named        |

## What this plan must not do (the guards against a well-meant repair)

1. Do not start a deploy from a background job or a transient unit, and never activate a built toplevel by hand: deploy in the foreground by the ritual, read `deploy exited`.
2. Do not run a raw `nh os switch`; it writes no profile generation and no boot entry.
3. Do not force-deploy through a storm: a gate's refusal is a verdict, not an obstacle.
4. Do not `rm` anything: `trash` the interim drop-in, symlink, scratch scripts and cache harness, and confirm with a listing.
5. Do not let the user drop-in stay after the deploy: it would repeat the stale-override class the same session found and removed.
6. Do not move session daemons off `niri.service` back to `graphical-session.target`: the target state bug is the reason this plan exists.
7. Do not add `Wants=graphical-session.target` to any unit reachable from `default.target` (the 2026-08-18 black-screen rule); `session-boot-audit` must stay green.
8. Do not restart `niri.service` while a game or call is live or before owner consent for T03/T18; a compositor restart kills X11 clients and interrupts playback.
9. Do not vibrate the TV sink for tests without G2: each profile flip tears the ALSA sink; never run test loops over the live TV.
10. Do not touch secrets, never place a credential in a command line, and never quote any token in a report.
11. Do not stage other sessions' dirty files; commit by pathspec under the daemon-pause lease with the deadman armed first; if the auto-commit daemon wins, amend only while HEAD is unpushed and verify identity.
12. Do not add more than 3 new queue rows (todo intake cap); prefer library rows for watch/decision items.
13. Do not run whole-tree formatters; only touched files, and verify markdown tables keep their words (dprint can drop columns).
14. Do not claim a unit is live because the eval passed: prove the delivered layer in `/etc/systemd/user`, the live unit state, and the journal.
15. Do not build a monitoring flag that cannot go red; every new check needs a negative leg (stopped unit or fake bad value).
16. Do not rewrite the Python daemon in Go under this plan (T26 is a review/verdict only); no speculative rewrites.
17. Do not leave the plan half-annotated: T27 names every item either done, open with a row, or dropped with a reason.

## How to start

- **Now, with no gate:** T02 is blocked on T01; T08 (selftest), T10 (FEATURES drift), T15 (todo harvest), and T26 (language review) wait on no deploy and can start immediately.
- **With G1:** T01, then T02, T03, T21.
- **With G2:** T18, then T19.
- **With G3:** T24, T25.
