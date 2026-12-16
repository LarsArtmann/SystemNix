> **Corrected 2026-12-16 03:55.** The wave was deployed at 22:14 (another session's 22:09 deploy). The polkit half is live and proven (a reload at every switch, PID unchanged) and the two gauges are live and honest. The `keepassxc` half is not: the unit rendered three `ExecStart=` lines, systemd refuses it, and KeePassXC has not run since 22:14:50. The "proven" of this report covered an attribute value and a hand-written probe, never the generated unit text. Record and fix: [the full status of 2026-12-16 03:25](./2026-12-16_03-25_helium-passkeys-full-status-wave-deployed-22-14-keepassxc-unit-invalid-three-execstart-lines-keePassxc-down-polkit-reload-and-gauges-live-proven-what-was-forgotten-34-next-steps-3-questions.md).

# Helium passkeys, 2026-12-15 17:37: the Wayland gate, the polkit reload and the two vault gauges are in master (`ccc681c33`) and proven; the gate ran in the real user manager; the deploy is refused by an IO storm; docs written, four older reports corrected; status and self-review

`date`: 2026-12-15 17:37 CET. HEAD at report time `f78259005` (master; the daemon's last
commit is 15:35:05 and the tree carries 28 uncommitted files of several sessions). Previous
report: `2026-12-15_07-27_helium-passkeys-gate-selftest-10-of-10-in-sandbox-polkit-fix-redesigned-to-reload-if-changed-nothing-in-master-probe-evals-still-red-live-state-moved-since-12-12-status-self-review.md`.
Plan: `docs/planning/2026-12-06_20-22_SUPERB-helium-passkeys-policy-fix-vault-reachability-and-regression-pins.md`,
marker EXECUTING. This wave: T10 (the `keepassxc` user unit through the Wayland gate,
opening the vault) and T11 (Quick Unlock's polkit action read after a switch).

**Scope line.** This report covers the manager session of 2026-12-15, 14:00 to 17:37: the
port of the wave into master, its proofs in a clean worktree at the committed revision, one
live proof of the gate on the host, the vault move, the documentation, and the deploy that
did not happen. Read it beside the two reports before it (07:27 and 2026-12-12 04:58).
Every fact below comes from a command run in this session and names it.

## a) State at 17:37

| What                         | State                                                                                                                                                                                                                                                                                                                                                      | How verified                                                                                                                                             |
| ---------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Wave in master               | `ccc681c33` (14:33, daemon commit, 8 files, +508/−13): `pkgs/wayland-wait-gate.nix` (new), its overlay entry and check, `niri-wrapped.nix` (unit and two assertions), `keepassxc-quick-unlock.nix` (four assertions, policy as a restart trigger), `networking.nix` (polkit reload), `system-health.nix` (two gauges), `negative-test-lints.sh` (six legs) | `git show ccc681c33 --stat`                                                                                                                              |
| Selftest                     | 10 of 10 in the build sandbox, rebuilt from the committed tree at 14:57                                                                                                                                                                                                                                                                                    | `nix build --no-link .#checks.x86_64-linux.wayland-wait-gate-selftest` in the worktree at `ccc681c33`: `/nix/store/mvnbr5rd…-wayland-wait-gate-selftest` |
| The assertions fire          | Six-case eval probe: untouched green with no polkit warning, five mutations red with the expected messages. Six negative legs PASS in the worktree (`keepassxcunit` 2, `polkitreload` 3, `waylandgate` 1)                                                                                                                                                  | `CASES=keepassxcunit,polkitreload,waylandgate bash scripts/negative-test-lints.sh`                                                                       |
| Lints on the committed tree  | `nix fmt --fail-on-change` canonical (the worktree is clean after the run); `browser-policy-guards`, `statix`, `deadnix` rc 0                                                                                                                                                                                                                              | `nix build --no-link .#checks.x86_64-linux.<check>` in `~/.cache/helium-passkeys/wt-verify`, logs under `~/.cache/helium-passkeys/wg/`                   |
| `nix-import-lint`, same tree | RED: two findings, neither of this wave (section e)                                                                                                                                                                                                                                                                                                        | `check-nix-import-lint.log`                                                                                                                              |
| Gate on the host             | Proven in the real user manager at 16:09:50, before any deploy (section b)                                                                                                                                                                                                                                                                                 | Journal of the probe unit                                                                                                                                |
| Vault file                   | `~/Documents/KeePassXC/MyAllKey's.kdbx`; directory 700, file 600; sha256 `082488cd6a6f6e3707d2a0a338944385d071c80cda2956fdafd035759c735a5f`, the reading of 2026-12-12                                                                                                                                                                                     | `stat` and `sha256sum` before and after the move                                                                                                         |
| Deploy                       | NOT deployed: the live unit still has the bare `ExecStart` (`ActiveState=active`, `NRestarts=0`) at 17:18                                                                                                                                                                                                                                                  | `systemctl --user show keepassxc.service -p ExecStart -p ActiveState -p NRestarts`                                                                       |
| Docs                         | `docs/agents/systemd.md` (committed 15:02) and `docs/agents/desktop.md` (committed 15:35). Written, UNCOMMITTED at report time: the CHANGELOG entry, the FEATURES row, the plan rows T10.6 to T10.8 and T11.5 to T11.6, four report banners, this report and its README row                                                                                | `git log -1 -- <file>` and `git status --short`                                                                                                          |

The owner's two assumptions of the handover hold as stated: the vault file was moved as
proposed (hash-checked, reversible), and the upstream comment O3 was not posted.

## b) The gate in the real user manager

A proof before the deploy, on the gate's built store path
(`/nix/store/4cx5dplhsx78dxlvn499r3vkclvcs62x-wayland-wait-gate`), with a probe script in
place of KeePassXC and the database argument written exactly as the unit renders it:

```
ExecStart=/nix/store/4cx5…-wayland-wait-gate/bin/wayland-wait-gate --max-wait-sec 10 /home/lars/.cache/helium-passkeys/wg/argprobe.sh "/home/lars/Documents/KeePassXC/MyAllKey's.kdbx"
```

The unit was linked into the user manager (`systemctl --user link`), started once and
removed again. Three readings:

- `systemd-analyze --user verify` on the unit file: no output, rc 0.
- The journal: `wayland-wait-gate: compositor listening on wayland-1 after 0s; starting argprobe.sh`; the unit ended with `Result=success`, `ExecMainStatus=0`.
- The probe's output: one argument, `/home/lars/Documents/KeePassXC/MyAllKey's.kdbx`, and `WAYLAND_DISPLAY=wayland-1`.

So systemd reads the quoted apostrophe as one argument, the gate finds the running niri
under the user manager's environment, and it hands the argument list over unchanged. The
unit file and the probe script are trashed; `LoadState=not-found` afterwards. What this does
NOT prove: the deployed unit text (a deploy has not run) and KeePassXC itself opening the
file (T10.8).

## c) The deploy: refused all afternoon, by the box and by the tree

| Attempt                    | Result                                                                             | The gate's words                                                                                                                                          |
| -------------------------- | ---------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 11:59:25                   | rc 0 after 2786 s (before this wave's commit: the live unit is still the bare one) | `/var/log/systemnix-deploys/2026-12-15_11-59-25.log`                                                                                                      |
| 13:04:15                   | rc 12 after 4 s                                                                    | `I/O PSI some avg10 = 95.61% (>= 20%) WITH disk busy = 102.4% (>= 20%)`                                                                                   |
| 13:42:32                   | rc 12 after 1 s                                                                    | `memory-emergency-guard tripped inside the last 60 min (253s ago…)`                                                                                       |
| 15:56:19 (another session) | rc 1 at 16:21 after 1484 s                                                         | the same two pressure lines, and `toplevel --dry-run FAILED (exit 102) [tree f782590*]`: `the contents have changed` (a tree another session was editing) |

The box at 16:05: load 210, io PSI some avg10 92.78 %; at 17:29: load 223, io PSI some avg10
95.43 %, the last guard trip 82 s before. The pressure sits in production units nobody of
this session touched (cgroup `io.pressure` some avg10 at 16:05:
`projects-management-automation.service` 51.8, `forgejo-runner-evo-x2-cache-repair.service`
45.6, `nix-daemon.service` 26.9). No deploy was forced.

**To finish it, in this order.**

1. Wait for a calm box (no guard trip for 60 min, io PSI some avg10 under 20 %) and for a clean, cold tree (the daemon must sweep the 28 pending files first; `scripts/deploy-when-quiescent.sh --probe` says whether it is).
2. From the agent shell, turn kept alive: `cd /home/lars/projects/SystemNix && bash scripts/deploy-when-quiescent.sh --fire`. Read the log only after its `deploy exited` line.
3. Live proofs (plan rows T10.8 and T11.6): `pgrep -cf '^/nix/store/[^ ]*/bin/keepassxc( |$)'` prints 1 and `/proc/<pid>/cmdline` names the database; `system_keepassxc_running 1` on the node exporter while a graphical session is active; polkitd's PID unchanged across the switch, a `Reloading Authorization Manager` line in `journalctl -u polkit` after it, and `pkaction --action-id org.keepassxc.KeePassXC.unlockDatabase` printing the action; profile and boot entry anchored.
4. Flip "deploy pending" to live in the CHANGELOG entry (top of the file), the FEATURES.md row `KeePassXC`, the plan rows T10.8 and T11.6 with the marker, and tick the two `[blocked:deploy]` rows of `docs/todo/desktop.md` ("Decide KeePassXC availability for passkeys…", "Enable KeePassXC Quick Unlock on evo-x2…").

## d) Docs of this wave

- `docs/agents/systemd.md`: "polkit reads a new action only after a reload, and a switch reloads a unit only with `X-ReloadIfChanged` (2026-12-15)", lines 155 to 177, with its index row. The file is dprint-canonical since.
- `docs/agents/desktop.md`: "GUI user units start through the Wayland gate (2026-12-15)", lines 149 to 166, with its index row; dprint removed one pre-existing double blank line (word histogram identical).
- `CHANGELOG.md`: the new entry at the top (in tree since `ccc681c33`, deploy pending) and a correction note on the 2026-12-10 entry, which had called the bare unit "starts at login".
- `FEATURES.md`, row `KeePassXC`: the vault posture now names the gate, the database and the polkit reload. The file was already not dprint-canonical (92 rows with a pipe inside backticks; a whole-file format would cut cells), so nothing was formatted.
- The plan: the "Latest report" link, the done bar of T10.6 corrected (`pgrep -x keepassxc` never matched the wrapper's `comm`), and the rows T10.7, T10.8, T11.5, T11.6. The file was already not dprint-canonical at HEAD.
- Correction banners on four reports whose claims did not hold: 2026-12-08 11:16, 2026-12-10 19:31 and 2026-12-11 22:31 (the bare unit, the polkit restart design, the hollow gauges), and 2026-12-12 04:58 (the `reloadTriggers` beside `reloadIfChanged`); a pointer banner on the 07:27 report.

## e) Found, not of this wave

- **`nix-import-lint` is red at `ccc681c33` for a foreign reason:** `platforms/nixos/rpi3/default.nix:349` and `:354` reference `platforms/nixos/secrets/netbird-rpi3.yaml`, which is not in the tree (`.gitignore:145`, `secrets*`; the references came with `0d13e976f`, 2026-12-13 20:54). `nix flake check` fails on it for every session until the file is added with `git add -f` or the reference is removed. The gate's own count shows the new file of this wave is referenced: 441 `.nix` files, 437 used, 4 intentional orphans, 0 orphans.
- **The auto-commit daemon stood still from 15:35:05 to 17:55.** At 17:29 the tree held 28 modified files of several sessions, four of them staged (`CHANGELOG.md`, `docs/services/broadwell.md` among them): the staged-entry stall class of AGENTS.md is suspected, and the daemon's own unit is I/O-stalled (above). Nothing was committed by hand. It resumed on its own at 17:55:26 (`aae6f3a75`, 30 files) and swept the rest by 18:06, so every doc of this wave, this report included, is in HEAD; the "uncommitted" reading of section a is that of 17:29.

## f) Open items

Deliberately not minted as queue rows: the queue's intake rule lets a session mint only what it closes, and this session closed no queue row.

1. The deploy and its live proofs (section c).
2. An alert on "a graphical session is active and `keepassxc.service` is not" (the owner-gated idea of the 2026-12-12 report; the gauges are honest since `ccc681c33` and nobody is told when they read 0).
3. The same gate for `helium.service`, which has the same start-without-display exposure.

## g) Questions to the owner

1. **O3**, the upstream comment on keepassxc#10471 (`docs/drafts/2026-12-07_keepassxc-10471-trigger-unlock-comment.md`): post it without the mention, or drop it? Not posted.
2. **Two unsynced copies of the vault** (MacBook and evo-x2): which one is the master, and is the evo-x2 copy a snapshot you replace by hand, or should something keep it in step?
3. The earlier "eval-outage lock handling" question is still open.

## h) Self-review

- **Answered, not a sub-proof:** the question of this wave was "is the fix in master and proven"; it is. The question "is it live" is answered with no, and section c says what is left.
- **What is not verified:** that the evo-x2 toplevel builds with the eight files (no full build ran; the 15:56 dry-run of another session died on tree churn before it said anything about the closure); that polkitd reloads on a real switch; the two gauges on a live collector. All three are deploy-time proofs.
- **Re-read before writing:** the polkit lines were quoted from `platforms/nixos/system/networking.nix:113-125` after a first draft of a banner named a `mkForce` line that sits there, not in the module that asserts it.
- **Lost on the way:** one subagent (`simon-verify-committed-tree`) finished without a report; its two finished checks were read from their logs and the other four were run by the manager.
- **Formatting:** `dprint fmt` ran on `desktop.md` and `systemd.md` only, each with a word-histogram proof; `CHANGELOG.md` is not in dprint's file set (rc 14 without `--allow-no-files`); `FEATURES.md` and the plan were left as they were for the reason in section d.
- **Cleanup:** the eight worktrees under `~/.cache/helium-passkeys/` are removed and the directory (1.1 GB) trashed after this report was written; nothing in it is needed for the deploy.
