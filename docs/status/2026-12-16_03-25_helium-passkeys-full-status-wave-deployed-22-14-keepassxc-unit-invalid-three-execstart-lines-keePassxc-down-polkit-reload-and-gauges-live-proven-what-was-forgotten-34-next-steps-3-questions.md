# Helium passkeys, full status, 2026-12-16 03:25: the wave was deployed at 22:14 and the keepassxc unit is INVALID (three `ExecStart=` lines), so KeePassXC has been down for five hours; the polkit reload and the two gauges are live and proven; what I forgot, what to improve, 34 next steps, 3 questions

> **Update 2026-12-16 09:45:** KeePassXC runs again since 04:26:13, through the transient unit `keepassxc-manual.service` started by hand. The one-line unit, `systemd-shape-audit` class 12 and an alert on the vault gauges are in tree and proven on the rendered unit file; the pressure gate had refused every attempt since 02:00; the owner deployed it at 10:31 as generation 1062 (see the update in that report). What was done since this report, what it broke, and the armed deploy are in [the 09:45 report](./2026-12-16_09-45_helium-passkeys-keePassxc-runs-again-by-transient-unit-one-line-unit-audit-class-12-and-alert-in-tree-proven-on-the-rendered-file-deploy-armed-for-the-next-calm-window-status.md); a parallel session's read of the first fix is in [the 08:50 report](./2026-12-16_08-50_deploy-refused-by-four-keepassxc-assertions-on-a-home-manager-list-fixed-by-parallel-session-and-proven-marker-corrected-head-un-evaluable-70-minutes-not-deployed-what-was-forgotten-30-next-steps-3-questions-status-self-review.md).

`date`: 2026-12-16 03:25:12 CET, run at the start of this report; written until 03:55. HEAD at report time `fd17c34e6`. Previous reports: [2026-12-15 17:37](./2026-12-15_17-37_helium-passkeys-wayland-gate-polkit-reload-vault-gauges-in-master-ccc681c33-gate-proven-live-in-the-user-manager-deploy-refused-by-io-storm-docs-updated-status-self-review.md) and [2026-12-15 07:27](./2026-12-15_07-27_helium-passkeys-gate-selftest-10-of-10-in-sandbox-polkit-fix-redesigned-to-reload-if-changed-nothing-in-master-probe-evals-still-red-live-state-moved-since-12-12-status-self-review.md). Plan: `docs/planning/2026-12-06_20-22_SUPERB-helium-passkeys-policy-fix-vault-reachability-and-regression-pins.md`, marker EXECUTING.

**Scope line.** This report covers one task only: the Helium passkeys wave of T10 (the `keepassxc` user unit) and T11 (Quick Unlock's polkit action), worked as a manager session on 2026-12-15 from 14:00 to 18:25 and re-read live at 03:25 on 2026-12-16. Everything below was read in one of those two windows and names its command; nothing else in the repository was researched, on the owner's instruction.

**Verified this morning (03:25 to 03:42), each with its command:**

- which deploys ran and how they ended: the tails of the logs under `/var/log/systemnix-deploys/`;
- the running generation equals the newest profile generation (`readlink /run/current-system` against `system-1061-link`, stamped 23:16:18);
- the text of the deployed unit (`cat -A ~/.config/systemd/user/keepassxc.service`) and systemd's verdict on it (`systemd-analyze --user verify`), the unit's state (`systemctl --user show keepassxc.service`), its journal since 22:00, the KeePassXC processes (`pgrep -af '/bin/keepassxc'`);
- the two gauges on the node exporter (raw HTTP on the port `lib/ports.nix` names, 9400);
- polkit's PID, its journal since 22:00, and `pkaction --action-id org.keepassxc.KeePassXC.unlockDatabase`;
- the vault file's place and mode (`ls -la`), the box (load, `/proc/pressure/io`, the guard's last-trip file), the tree (`git status --short`, `git worktree list | wc -l`).

**NOT verified:** what the owner saw in Helium while KeePassXC was down (no browser was driven); whether KeePassXC, started by hand tonight, would find the vault by itself (the keys I looked for in `~/.config/keepassxc/keepassxc.ini` do not exist under those names; the setting was not traced further); that the one-string fix proposed in section d renders one line (not evaluated, on the instruction to wait); whether any other unit of the tree has the same defect (11 multi-line `ExecStart = [` sites were counted, none read).

## Read this first: a regression of my own, live since 22:14:50

The wave went out with the 22:09 deploy of another session (rc 0 at 22:25:06). The polkit half works. The `keepassxc` half does not: the unit file home-manager rendered is invalid, systemd refuses to start it, and the KeePassXC main process has not run since the old instance was stopped at 22:14:50.

```
ExecStart=/nix/store/4cx5dplhsx78dxlvn499r3vkclvcs62x-wayland-wait-gate/bin/wayland-wait-gate
ExecStart=/nix/store/3sdrvcns7682szzs3m3ckr3nilppli0a-keepassxc-2.8.0/bin/keepassxc
ExecStart="/home/lars/Documents/KeePassXC/MyAllKey's.kdbx"
```

```
keepassxc.service:7: Executable path contains special characters: /home/lars/Documents/KeePassXC/MyAllKey's.kdbx
keepassxc.service: Unit configuration has fatal error, unit will not be started.
```

State at 03:27: a graphical session is active (`graphical-session.target` active, one `seat0` session), `ActiveState=inactive`, `ExecMainExitTimestamp=Tue 2026-12-15 22:14:50 CET`, the only KeePassXC process is `keepassxc-proxy` (pid 117151), and the gauges say the same: `system_keepassxc_running 0`, `system_keepassxc_proxy_alive 1`. The journal of the unit holds at least seven of those refusals between 22:50:07 and 23:13:32 (the last 14 lines were read).

Until this is fixed, a passkey ceremony in Helium finds no KeePassXC. **If you need it tonight:** start KeePassXC from the launcher and open `~/Documents/KeePassXC/MyAllKey's.kdbx`; the file is no longer at `~/MyAllKey's.kdbx` (moved on 2026-12-15, mode 600).

## The three questions of the owner

**What did I forget?**

1. The rendered unit text. I proved the Nix value, I proved a hand-written unit with the same argument, and I wrote that this "does not prove the deployed unit text". One evaluation (`systemd.user.units."keepassxc.service".text`) or one `cat` of the generated file would have shown three lines. I did not run it.
2. An owner for the moment after the deploy. I closed the session at 18:25 with "deploy pending" and the live proofs left to "whoever deploys". Three deploys followed; nobody ran them.
3. The alert. The report of 17:37 listed "alert on a graphical session without KeePassXC" as an open idea and moved on. It is the one thing that would have told you at 22:15.
4. That a hand-written probe proves the hand that wrote it: the same mistake as the eval-level proof, one layer up.
5. The old path in KeePassXC's own memory of recent files, and that the move leaves a by-hand start without a database.
6. `lint-static` as a built check, the full `nix flake check --no-build` walk, the TODO gate and the docs-gates battery on the new reports, and the two library rows in `docs/todo/desktop.md` (lines 210 and 211 still say `[blocked:deploy]`): none ran.

**What could I have done better?**

1. Render, then read: a unit's `text`, a collector's script, a policy's file. Every "proven" of this wave that rested on an attribute value was a weaker proof than I called it.
2. Keep the session's claims narrower: the 17:37 report says "in master and proven"; "in master, eval-proven, not deployed, unit text never read" was the true sentence.
3. Stay for the deploy or hand the live proofs to a named watcher, not to the next session.
4. Spend context where it decides something. The first session was cut for length: long polls, a `git grep` with a broken pattern that printed thousands of lines, and five banners each with their own subagent.
5. Before removing worktrees with `--force`: three of them held uncommitted drafts (8, 9 and 8 files); I did not diff them. They were earlier waves of this task and their final form is in `ccc681c33`, but that is an assumption, not a reading.
6. Trashing the 1.1 GB of evidence before the deploy: the logs the 17:37 report cites are in the trash now.

**What can I still improve?** Sections e and f: the fix first (f 1 to 9), then the checks that make this class impossible (e 1, e 4, f 12 to 16).

## a) FULLY DONE

| What                                                                                                                                                                                                                                                                                      | Evidence (command, time)                                                                                                                                                                                                        |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Wave in master: `ccc681c33` (2026-12-15 14:33, 8 files, +508/−13)                                                                                                                                                                                                                         | `git show ccc681c33 --stat`                                                                                                                                                                                                     |
| `pkgs/wayland-wait-gate.nix`: waits for a listening `wayland-<n>` socket, then execs the command; selftest 10 of 10 in the build sandbox, rebuilt from the committed tree                                                                                                                 | `nix build --no-link .#checks.x86_64-linux.wayland-wait-gate-selftest` (14:57), `/nix/store/mvnbr5rd…-wayland-wait-gate-selftest`                                                                                               |
| The gate itself on the host, in the real user manager: one argument with its apostrophe, compositor `wayland-1` found in 0 s, hand-over, exit 0                                                                                                                                           | journal of the probe unit, 16:09:50; probe output; `systemd-analyze --user verify` silent                                                                                                                                       |
| Polkit reloads on every switch (T11): `reloadIfChanged = true`, `reloadTriggers` cleared, rules and policy as restart triggers, four assertions, three negative legs                                                                                                                      | Live: PID 2019 unchanged since 2026-12-12 22:03:30, `NRestarts=0`; `Reloading Authorization Manager...` then `Reloaded Authorization Manager.` at 22:14:49, 22:49:55 and 23:13:20, one per switch; `pkaction` prints the action |
| The two gauges are honest (match the command line, not the wrapper's `comm`)                                                                                                                                                                                                              | Live: `system_keepassxc_running 0`, `system_keepassxc_proxy_alive 1` on the exporter at 03:27, and that is the true state                                                                                                       |
| Six-case eval probe (untouched green, no nixpkgs warning, five mutations red) and six negative legs PASS in a worktree (`keepassxcunit` 2, `polkitreload` 3, `waylandgate` 1)                                                                                                             | 2026-12-15, before the port; recorded in the 07:27 and 17:37 reports. Note: the two `keepassxcunit` legs prove the wrong thing (section d)                                                                                      |
| Formatter canonical, `browser-policy-guards`, `statix`, `deadnix` green on the committed tree                                                                                                                                                                                             | `nix build --no-link .#checks.x86_64-linux.<check>` in a clean worktree at `ccc681c33` (15:30)                                                                                                                                  |
| Vault moved: `~/Documents/KeePassXC/MyAllKey's.kdbx`, directory 700, file 600, sha256 `082488cd…a5f` unchanged                                                                                                                                                                            | `stat`, `sha256sum` before and after the move (2026-12-15); re-read `ls -la` at 03:42: the old path is gone                                                                                                                     |
| Docs of 2026-12-15: sections in `docs/agents/systemd.md` (polkit reload) and `docs/agents/desktop.md` (the gate), CHANGELOG entry, FEATURES row, plan rows T10.6 to T10.8 and T11.5 to T11.6, plan marker, four correction banners on older reports, the 17:37 report with its README row | `git log -1 -- <file>`; all in HEAD                                                                                                                                                                                             |
| Cleanup: this task's eight worktrees removed, its 1.1 GB cache directory trashed, the probe unit and its script removed                                                                                                                                                                   | `git worktree list`, `ls` at 18:06                                                                                                                                                                                              |

Two of those docs are now known to be wrong in one sentence each: the desktop section says the unit's `ExecStart` "is the argument list", and the CHANGELOG entry and FEATURES row say the unit "runs `wayland-wait-gate keepassxc …`". They are in f 9.

## b) PARTIALLY DONE

1. **T10, the unit.** The gate is right, the unit is not: three `ExecStart=` lines, never started (section d). The old bare unit, by contrast, had run KeePassXC from 2026-12-13 00:14:21 until 22:14:50. So on this half the deploy made the owner worse off than before.
2. **The live proofs.** T11.6 is done (polkit). T10.8 is not: no KeePassXC process names the vault, the gauge reads 0.
3. **The docs.** Written and committed; the sentences about the unit's shape are wrong and the "deploy pending" stamps (CHANGELOG, FEATURES, plan rows T10.8 and T11.6) are stale: the wave is deployed since 22:14.
4. **The plan.** Marker EXECUTING; T20 (tick rows, docs-gates on the reports, marker EXECUTED) not done.
5. **Deploy under storm.** My own four attempts of the afternoon were refused (13:04 and 13:42 rc 12; another session's 15:56 rc 1). The evening's three deploys (22:09, 22:41, 23:05) went through without me. The 02:48 attempt died at 03:22 on a tree other sessions were editing (nix rc 102, "the contents have changed"), with io PSI 87 % and a guard trip 166 s before.

## c) NOT STARTED

1. The fix of the unit (one string instead of a list), its assertions, its negative legs, its deploy. Not applied: the instruction was to report and wait.
2. The alert "a graphical session is active and `keepassxc.service` is not".
3. The same gate for `helium.service`.
4. A check that the vault file is in a backup set (`~/Documents` was not looked up in any backup configuration).
5. A KeePassXC that starts by hand with a clear message when the file is missing.
6. Ticking the two `[blocked:deploy]` rows of `docs/todo/desktop.md` (lines 210, 211) and restamping their text, which still describes 2026-12-05.
7. O3, the upstream comment on keepassxc#10471: owner-gated, not posted.
8. The owner ceremony (first login with a passkey) and the MacBook steps.

## d) TOTALLY FUCKED UP

**D1. The `keepassxc` unit is invalid in production since 2026-12-15 22:14:50.**

- **Cause.** I wrote the unit's start as a list:
  ```nix
  ExecStart = [
    (lib.getExe pkgs.wayland-wait-gate)
    (lib.getExe pkgs.keepassxc)
    (systemdExecArg keepassxcVault)
  ];
  ```
  In the systemd module options a list is a list of LINES, so home-manager wrote three `ExecStart=` lines, and for a `Type=simple` unit systemd takes the last line as the command: the database became the "executable" and failed its path check (systemd 262.2). A command with arguments is ONE string.
- **Impact.** No KeePassXC main process for five and a half hours at report time, during an active graphical session; the vault does not open at login; passkeys in Helium have no KeePassXC behind them. The severity for you is yours to judge; I did not drive a browser.
- **Why five proofs missed it.** (1) The two home-manager assertions compare the elements of that list: they test the value I wrote, with the same wrong idea of what a list means. (2) The two `keepassxcunit` legs break and restore the same value. (3) My live probe at 16:09 used a hand-written unit with ONE line; it proved the gate and systemd's quoting, and I wrote down that it did not prove the deployed text. (4) The plan's done bar for T10.4 was "`systemd.user.services.keepassxc` renders", an attribute-level bar. (5) No post-deploy check reads this unit and no alert reads the gauge, which was hollow until the same deploy.
- **The fix, ready, not applied.** In `platforms/nixos/desktop/niri-wrapped.nix`:
  ```nix
  ExecStart = "${lib.getExe pkgs.wayland-wait-gate} ${lib.getExe pkgs.keepassxc} ${systemdExecArg keepassxcVault}";
  ```
  with the two assertions turned onto that string (a prefix and a suffix test), ONE NEW assertion on the rendered text: `config.systemd.user.units."keepassxc.service".text` carries exactly one `ExecStart=` line; the two `keepassxcunit` legs rewritten for the string and a third leg, `list-instead-of-string`, that puts the three-element list back and must fail on the new assertion. Then the deploy (the gates must clear; two other sessions are editing `scripts/negative-test-lints.sh` and `flake/parts/checks/selftests.nix` right now, so the tree is hot) and the T10.8 proofs. About one hour of work plus the deploy window.
- **Not a fix:** a hand-made drop-in under `~/.config/systemd/user/keepassxc.service.d/` would start KeePassXC tonight but hide the defect and die at the next activation; I did not make one, because starting a window on your desktop at 03:30 is your call (question 1).

**D2. My report of 17:37 overclaimed.** "In master and proven", and a "to finish it" list that began with the deploy as if the code were right. The true state was: eval-proven, rendered text never read.

**D3. The session was cut for length at about 16:50**, between two subagent reports; nothing was lost, but the second half ran with a compressed context and I re-derived state by probing instead of knowing it.

**D4. Small ones.** One of 17 subagents ended without a report (its checks were redone by hand). A FEATURES row the agent could not realign (the file was already not canonical). A 17:37 statement about the daemon that was stale within twenty minutes (patched).

## e) WHAT WE SHOULD IMPROVE

1. **An eval-time audit for this exact class:** a unit that is not `Type=oneshot` whose `ExecStart` is a list with more than one element fails the evaluation. The repo has `modules/nixos/services/systemd-shape-audit.nix` for system units and assertions in the modules for user units; the count of candidate sites is 11 multi-line `ExecStart = [` in `modules/`, `platforms/`, `systems/` (none read). That audit makes D1 impossible for every author, not just for me.
2. **"Proven" has a floor for anything systemd runs:** the generated `text` of the unit, read. An attribute value is a draft. This belongs beside the existing lessons in `docs/agents/systemd.md`.
3. **Every deploy has a named owner for its first hour.** Three deploys tonight carried a change whose author had left; the live proofs belonged to nobody. deploy.sh prints what it restarted; it could print, per changed unit of the session's plan, "live proof owed".
4. **An alert on `system_keepassxc_running 0` while `graphical-session.target` is active.** The gauge told the truth from 22:15 on; nobody listened. Same for every "informational, no alert" gauge in `system-health.nix`: a gauge without a reader is decoration.
5. **A post-deploy leg for user units in `scripts/post-deploy-check.sh`:** for each user unit the switch changed, `systemctl --user show <unit> -p LoadState` must say `loaded`; `error` here is a one-line check that would have failed at 22:15 and 22:50 and 23:13.
6. **The IO storm is a production problem, not a deploy problem:** io PSI 52 to 95 % for more than fifteen hours, guard trips every minute, load 210 at three in the morning. The two sources I measured at 16:05 are `projects-management-automation.service` (52 %) and `forgejo-runner-evo-x2-cache-repair.service` (46 %). Until they are scheduled or weighted, every deploy is a lottery and every agent session is slow.
7. **`nix-import-lint` is red at HEAD since at least 2026-12-13** (dangling reference to `platforms/nixos/secrets/netbird-rpi3.yaml` in `platforms/nixos/rpi3/default.nix:349` and `:354`), and CI is dark, so nobody is told. A red tree check needs a reader: a Gatus check on "HEAD builds its checks", or the pre-commit hook on every commit.
8. **Deploys die on a moving tree** (rc 102 "the contents have changed", 15:56 and 02:48). A deploy from a frozen worktree at a pinned commit, as AGENTS.md already recommends for proofs, would remove the other sessions from the equation.
9. **Formatting debt blocks safe formatting:** `FEATURES.md` carries 92 table rows with a pipe inside backticks, the plan file and `docs/status/README.md` are not dprint-canonical, so nobody can run the formatter on them without the word-count ritual. One escape pass, once.
10. **80 worktrees are registered in this repository** (`git worktree list | wc -l`, 03:42), many from sessions that ended days ago (`healthcheck/wt` to `wt7`, `deploy-0606/wt4`). A sweeper for worktrees older than a week would give back disk and make `git` faster.
11. **`docs/status/` has no index check.** `docs/research/` fails evaluation when a file lacks its README row; status reports rely on memory. I added two rows by hand today and nearly forgot the second.
12. **The queue's intake rule parks follow-ups in reports:** "close as many rows as you mint" stopped me from minting the alert row (no queue row was closed that session), so the idea lived only in a report. Library rows (`[blocked:deploy]`, `[decision]`) should be free to mint; only queue rows need the cap.
13. **The correction-banner step should be one command.** Five banners cost five subagents; the docs-health ANNOTATE mode exists for exactly this.

## f) Things to get done next

Ordered by what they decide. Tags as the TODO libraries use them.

**The regression (do these first)**

1. `[ready]` **Fix the `keepassxc` unit:** `ExecStart` as one string; the two assertions on the string; the new one-`ExecStart`-line assertion on the rendered text (`platforms/nixos/desktop/niri-wrapped.nix`). Proof: `nix eval` of `systemd.user.units."keepassxc.service".text` shows one line, in a throwaway worktree.
2. `[ready]` **Rewrite the `keepassxcunit` legs for the string and add `list-instead-of-string`** (`scripts/negative-test-lints.sh`; another session is editing that file, so coordinate). Proof: `CASES=keepassxcunit bash scripts/negative-test-lints.sh`, three PASS.
3. `[ready]` **Render and read the unit text in a build-time check**, so the file is proven before any deploy: a `checks.x86_64-linux.keepassxc-unit-text` that greps the generated text for exactly one `ExecStart=` line and the quoted vault argument.
4. `[blocked:deploy]` **Deploy the fix from a frozen worktree at a pinned commit** when the box is calm (no guard trip for 60 min, io PSI some avg10 under 20 %); keep the turn alive; read the log after `deploy exited`.
5. `[blocked:deploy]` **Live proofs T10.8:** `systemctl --user show keepassxc.service -p LoadState -p ActiveState` reads `loaded` and `active`; `/proc/<pid>/cmdline` of the main process names `MyAllKey's.kdbx`; `pgrep -cf '^/nix/store/[^ ]*/bin/keepassxc( |$)'` prints 1; `system_keepassxc_running 1`; the journal carries `wayland-wait-gate: compositor listening on wayland-…`; after a re-login still exactly one instance.
6. `[blocked:deploy]` **Correct the docs with the fix:** the sentence in `docs/agents/desktop.md` ("its `ExecStart` is the argument list"), the CHANGELOG entry and the FEATURES row ("runs `wayland-wait-gate keepassxc …`", "deploy pending"), the plan rows T10.7 and T10.8, and a new lesson in `docs/agents/systemd.md`: a list in a systemd option is a list of lines.
7. `[blocked:user]` **Owner: first login after the fix.** KeePassXC should open on the vault by itself and ask for its password; Quick Unlock should re-open it with the desktop password. If you need passkeys before the fix: start KeePassXC by hand and open `~/Documents/KeePassXC/MyAllKey's.kdbx`.
8. `[ready]` **Tick and restamp `docs/todo/desktop.md` lines 210 and 211** (still `[blocked:deploy]`, text of 2026-12-05): row 211 is live (T11), row 210 waits for the fix.
9. `[ready]` **Flip T11 to live where it says pending:** plan row T11.6, the CHANGELOG entry's polkit half, the 17:37 report (a banner: deployed 22:14; T11 live and proven; T10 invalid, see this report).

**So it cannot happen again**

10. `[ready]` **Eval-time audit:** a non-oneshot unit whose `ExecStart` is a list with more than one element fails the evaluation (`modules/nixos/services/systemd-shape-audit.nix` for system units; a home-manager assertion for user units). Negative legs in `scripts/negative-test-lints.sh`.
11. `[ready]` **Read the 11 multi-line `ExecStart = [` sites** in `modules/`, `platforms/`, `systems/` and decide each (a one-element list is fine).
12. `[ready]` **Post-deploy leg for user units:** every user unit the switch changed must read `LoadState=loaded` (`scripts/post-deploy-check.sh`).
13. `[decision]` **Alert when `system_keepassxc_running` is 0 while `graphical-session.target` is active** (the owner-gated idea of 2026-12-12; tonight is its case).
14. `[ready]` **Audit the other "informational, no alert" gauges** in `system-health.nix`: which of them have a reader.
15. `[ready]` **Make KeePassXC start by hand harmless when the file is missing:** an `ExecStartPre` test that writes one clear journal line.
16. `[decision]` **Route `helium.service` through `wayland-wait-gate`**, and every other graphical user unit systemd restarts.

**The vault**

17. `[ready]` **Confirm the vault file is in a backup set:** where `~/Documents` sits in btrbk, restic and the offsite Borg job (the offsite job backs up `/home/lars` and excludes `~/tmp` and `~/mnt`; the snapshot sets were not read).
18. `[decision]` **Which copy is the master, MacBook or evo-x2, and does the evo-x2 copy sync** (question 3).
19. `[decision]` **O3:** post the upstream comment on keepassxc#10471 without the mention, or drop it (`docs/drafts/2026-12-07_keepassxc-10471-trigger-unlock-comment.md`).

**The plan and its rows**

20. `[ready]` **Close plan T20** after f 4 to f 9: tick or annotate every row on both surfaces, `bash scripts/check-todo-system.sh`, the docs-gates battery on the reports of 2026-12-15 and this one, `scripts/plan-marker.sh <plan> done`.
21. `[ready]` **Point the plan's "Latest report" line at this report.**
22. `[ready]` **`docs/DOMAIN_LANGUAGE.md`:** a row for the Wayland gate in the Desktop table.

**Checks I did not run**

23. `[ready]` **Build `checks.x86_64-linux.lint-static`** from a clean worktree at HEAD.
24. `[ready]` **One full `nix flake check --no-build --all-systems` walk** on a quiet box, once item 25 is fixed.
25. `[ready]` **Fix the dangling reference that keeps `nix-import-lint` red:** add `platforms/nixos/secrets/netbird-rpi3.yaml` with `git add -f` if the file exists, or remove the two references in `platforms/nixos/rpi3/default.nix` (not this task's; no row found, none minted).

**The box and the pipeline (noticed, not touched)**

26. `[decision]` **Schedule or weight the two IO sources** (`projects-management-automation.service`, `forgejo-runner-evo-x2-cache-repair.service`): nightly window, or `IOWeight` and an idle IO class (question 2).
27. `[ready]` **A deploy sequencer that also waits out the pressure gates**, and one deploy per quiet window: tonight four sessions fought the same gate (rc 12 at 13:04, 13:42, 20:48, 22:28; rc 13 at 22:12, 22:17, 22:23).
28. `[ready]` **Deploy from a frozen worktree at a pinned commit** by default when other sessions are active (two deploys died on a moving tree today).
29. `[ready]` **Alert when the auto-commit daemon has not committed for 30 minutes while the tree is dirty** (15:35 to 17:55 on 2026-12-15).
30. `[ready]` **Alert when HEAD fails a tree check** (`nix-import-lint` has been red for two days; CI is dark).

**Hygiene on my path**

31. `[ready]` **Escape the 92 pipe-in-backticks cells of `FEATURES.md`, then format it once** with the word-count proof.
32. `[ready]` **A `status-index` check** for `docs/status/` (every report a README row, every row a report).
33. `[ready]` **Worktree sweeper:** 80 registered worktrees; remove those older than a week whose session is gone.
34. `[ready]` **A one-command correction banner** for status reports (the docs-health ANNOTATE step), instead of one subagent per file.

## g) Questions I can not answer myself

1. **May I fix the unit now?** The change is one string, three assertions and three legs (f 1 to f 3), in tree within the hour; the deploy waits for a calm box and a quiet tree. And for tonight: do you want KeePassXC started by hand on your desktop now, or do you start it yourself? I started nothing, because the instruction was to report and wait.
2. **The two production units behind the IO storm:** may `projects-management-automation.service` and `forgejo-runner-evo-x2-cache-repair.service` be moved into a nightly window or given a low IO weight and an idle IO class? They have refused or slowed every deploy since 13:04, and I must not touch production units without your word.
3. **The vault:** which copy is the master, the MacBook's or evo-x2's, and should the evo-x2 copy be kept in step by something, or is it a snapshot you replace by hand? (O3, post or drop, is still open too; it is not urgent.)
