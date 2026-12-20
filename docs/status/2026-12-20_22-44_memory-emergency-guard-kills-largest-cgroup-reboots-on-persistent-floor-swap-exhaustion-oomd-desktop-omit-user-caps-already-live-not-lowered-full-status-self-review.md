# The memory guard now kills the largest cgroup and reboots after 120 s of floor plus swap exhaustion; oomd is told to spare niri and dms; the user-1000 ceilings were already live and were not lowered

**Scope line.** This report covers the implementation session that followed the 2026-12-20 19:27-20:11 incident forensics (the earlier report is `docs/status/2026-12-20_21-13_resource-exhaustion-19-27-to-20-11-runaway-bash-130gb-in-ssh-session-20792-swap-exhausted-all-recovery-levers-inert-manual-power-button-full-status-self-review.md`). It was written at 2026-12-20 22:44 CET on the new boot (started 20:11:36). The owner's instruction was "do!" on the proposed fixes, with one objection: lowering lars's user hierarchy to `MemoryHigh` 48 G / `MemoryMax` 64 G "seems like it could backfire aka block valid work". That objection changed the design. All changes are in tree and auto-committed by the daemon; **nothing is deployed**.

**Verified here, with the reading**

- `user-1000.slice` already carried the user-hierarchy ceilings: `platforms/nixos/system/boot.nix` (block around lines 694-711) sets `MemoryHigh = "80G"`, `MemoryMax = "90G"`, `MemorySwapMax = "48G"` and `MemoryLow = desktopFloor`; live sysfs values are `85899345920` (80 GiB), `96636764160` (90 GiB), `51539607552` (48 GiB) under `/sys/fs/cgroup/user.slice/user-1000.slice/`. `MemorySwapMax = "48G"` came in `c085c9797` (2026-11-14). The incident's session scope sat at 86-86.8 GB RAM with swap up to the slice cap, i.e. just under these limits; they were NOT lowered.
- New `memoryKill` options on `services.memory-emergency-guard` (`modules/nixos/services/memory-emergency-guard.nix:2272`): `enable` (default false), `minTargetGiB` 8, `minIntervalSeconds` 60, `protectUnits` (sshd, systemd-journald, systemd-logind, dbus-broker, systemd-udevd, systemd-oomd, watchdogd, memory-emergency-guard, sev1-escalation, niri, dms, pipewire, wireplumber, pipewire-pulse, polkit-gnome, credentials-store), and `reboot.enable` / `afterSeconds` 120 / `swapFreePercent` 2. Baked constants plus test seams `CGROUP_MEM_SRC`, `MEMORY_KILL_DRY_RUN_FILE`, `MEMORY_REBOOT_DRY_RUN_FILE` were added (`:158-190`, `:245-255`).
- `memory_kill_largest()` (`:420`) and `cgroup_mem_scan()` scan leaf unit cgroups under `/sys/fs/cgroup` for `memory.current` + `memory.swap.current`, skip non-unit paths, `user@*.service`, slices and `protectUnits`, require `>= minTargetGiB`, take the largest, and run `systemctl kill --kill-who=all --signal=SIGKILL <unit>` (or record to the dry-run file). On a memory-zone trip (zones 1-5; zone 6 is io-class and skips it) it runs outside the 600 s socket cooldown; state is `memory-kills.count`, `last-memory-kill`, `last-memory-kill-attempt`; metrics are `memory_emergency_guard_memory_kills_total`, `memory_emergency_guard_last_memory_kill_timestamp_seconds`, `memory_emergency_guard_swap_free_percent`. argv is never read. Log line: `MEMORY EMERGENCY memory kill: SIGKILLed largest cgroup <unit> (...)`.
- Last-resort reboot block (`:1450-1500`, `MEMORY EMERGENCY REBOOT:` at `:1488`): while `MemAvailable` is below the absolute floor (5%) and swap free is at or below 2% continuously for 120 s, the guard logs and runs `systemctl reboot --force`; the clock file `memory-reboot-since` is created on the first qualifying run, logs `reboot clock started`, and is removed with `reboot clock cancelled` when pressure clears. It runs on every guard tick, independent of the 600 s cooldown.
- Action wording updated: when `memoryKill.enable` is true and the socket/sacrifice lists are empty, the trip now logs `I/O churn units + largest-cgroup memory kill (no socket or sacrifice unit is configured)` instead of "observe-only mode", and the pre-action line says "stopping the I/O churn units and attempting the largest-cgroup memory kill".
- evo-x2 enables both (`platforms/nixos/system/configuration.nix:2274`): `memoryKill.enable = true; memoryKill.reboot.enable = true;`.
- oomd preference: `ManagedOOMPreference = "omit"` added to `dms.service` (`platforms/nixos/desktop/quickshell.nix:465`, in the `Service` block) and to the generated `niri.service` text (`modules/nixos/desktop/niri-config.nix:161`, `[Service]` section). A `systemd-analyze verify` probe confirmed `ManagedOOMPreference` belongs in `[Service]`, not `[Unit]` (an [Unit] copy warned "Unknown key"); `systemd-run --user -p ManagedOOMPreference=omit` was accepted (`ManagedOOMPreference=omit` shown by `systemctl show`).
- Test changes (`tests/test-memory-emergency-guard.nix`): node config enables `memoryKill` with `minTargetGiB = 1`, `minIntervalSeconds = 0`, `reboot.enable = true`, `reboot.afterSeconds = 2`; a dummy `memory-hog-fixture.service` (`sleep infinity`) is defined and restarted in `bring_units_up`; `run_guard()` now passes `CGROUP_MEM_SRC=/tmp/gt/<case>-memcg` and `MEMORY_REBOOT_DRY_RUN_FILE=/tmp/gt/<case>-reboot.log`; `reset_state()` clears the new state files; scenario 10 builds a fixture tree (protected sshd 85 GiB, slice parents, `user@1000.service`, eligible `session-20792.scope` 10 GiB, `memory-hog-fixture.service` 12 GiB + 2 GiB swap) and asserts the real `systemctl kill` kills only the dummy unit, `last-memory-kill` names it, and the memory-kill counter is 1; scenario 11 appends `SwapTotal: 10000000 kB` / `SwapFree: 0 kB` to a zone-1 fixture, asserts the reboot clock starts, fires into the dry-run file after 3 s (afterSeconds=2), and is cancelled by a healthy run.
- Host-shape pin check (`flake/parts/checks/selftests.nix`): the host-shape config now sets `memoryKill.enable = true`, `memoryKill.reboot.enable = true`, and the build pins `MEMORY_KILL_ENABLE="true"` and `MEMORY_REBOOT_ENABLE="true"` alongside the existing empty-list pins.
- `scripts/guard-sim.sh`: both `run_guard` and `run_guard_calm_inputs` export `CGROUP_MEM_SRC="$SIM/memcg"` (non-existent) and `MEMORY_REBOOT_DRY_RUN_FILE`; the host-shape wording check at line 631 was updated to the new action line.
- `docs/services/memory-emergency-guard.md`: new section "Memory kill + last-resort reboot (2026-12-20 incident)" plus updated observe-only paragraph; dprint-clean after formatting (stdin word-multiset compare differed only in a table separator row's dash count).
- Addendum at the end of the 21:13 incident report records the owner's objection, the existing 80/90/48 caps, the changes, the verification and the pending items.
- Verification results: `nix-instantiate --parse` OK on all edited Nix files; `bash -n scripts/guard-sim.sh` OK; `checks.x86_64-linux.memory-emergency-guard-host-shape-build` rc 0 (shellcheck + pins); `checks.x86_64-linux.memory-emergency-guard` VM test rc 0 (full suite including new scenarios 10 and 11); `guard-trip-persist-selftest` and `guard-reader-shape-selftest` rc 0; `nix run .#guard-sim -- host` 14/14 passed; `nix run .#guard-sim -- --units host` 4/4 passed; live `systemctl --user kill --kill-who=all --signal=SIGKILL` test on a transient `sleep` unit returned 0 and the unit became inactive; a local namespaced dry-run harness (guard binary from the evo-x2 eval) selected `memory-hog-fixture.service` at 14.0 GiB over the protected 85 GiB sshd, the skipped user manager/slices and the 10 GiB session scope, exported the new metrics (`memory_kills_total 1`, timestamp), started the reboot clock, fired it at 130 s into the dry-run file, and cancelled it on a healthy fixture; `nix eval` of evo-x2's guard ExecStart rc 0; full evo-x2 toplevel eval rc 0 in 1m49s, drv `/nix/store/2fi07pmnk67wkq21clkrkvv5hcpjqkbb-nixos-system-evo-x2-27.05.20261216.23bf328.drv`.
- Daemon commits: the tree changes were swept into heuristic auto-commits around 22:25-22:35 (`0a06254cf`, `d2c1c8880`, `621438e9c`, `2eb3e99e7`, `bbe19f93a`, `8a59cb859`, `d21c55bc5`, `d1070ae13`); the report addendum and the dprint-formatted runbook were still uncommitted at writing.

**NOT verified here**

- The new scan was never executed against the real `/sys/fs/cgroup` tree inside the guard's own hardened unit (`harden {}` + `MemoryMax = 64M`, `CapabilityBoundingSet = "CAP_FOWNER CAP_DAC_OVERRIDE"`). The harness always pointed `CGROUP_MEM_SRC` at a fixture or a non-existent path. Whether root reads `/sys/fs/cgroup/**/memory.current` and how much memory/time the find+awk takes on the host's cgroup tree under 64M are unproven.
- The real reboot branch: only the dry-run file path ran. `systemctl reboot --force` was never executed (no real reboot test), and its data-loss semantics (skips service shutdown) were not discussed with the owner.
- `ManagedOOMPreference = "omit"` on niri/dms: only parse + the full evo-x2 eval ran (which exercises the HM option). The rendered unit files were not opened, `systemd-analyze verify` was not run on them, and oomd's "omit" requires extended-attribute support on the cgroup filesystem (from `systemd.resource-control` docs); live xattr support and the property on the started units are unproven until deploy. The effect on oomd's selection was not tested.
- `guard-sim` was last run before the `last-memory-kill-attempt` throttle edit; after that edit only the host-shape build, the local harness and the VM test ran. The other guard `*-selftest` checks (stall-evidence, pause-skip, disarmed-fire-once, churn-listener, restore-io-gate) were not rebuilt.
- No niri/dms VM tests were run for the `ManagedOOMPreference` additions; only the full evo-x2 toplevel eval.
- Nothing is deployed: the running system still has the old guard (observe-only memory trips) and oomd preferences. Deploy gates were not probed and no deploy was attempted.
- Why systemd-oomd never marked `session-20792.scope` in the incident (0 of 136 marks) is still unexplained; `/etc/systemd/oomd.conf` and `ManagedOOM*` properties were not read in this session either.
- The 130 GB bash command in `pts/6` (session 20792, from 192.168.1.22) remains unknown; the question was not answered by the owner and no new evidence was found.
- The census ring's early stop at 2026-12-20T19:20:14Z and the rest of the observability items (argv0/cgroup in the census, incident bundle, alerting) were not touched.

## What happened

1. The owner said "do!" and objected to the proposed 48G/64G cap on lars's user hierarchy as a risk to valid work. I checked `boot.nix` and live `/sys/fs/cgroup` and found the slice already capped at 80G high / 90G max / 48G swap since 2026-11-14; the incident happened under those caps. I left the caps untouched and put the fixes at the emergency instead.
2. I added `memoryKill` (largest leaf unit cgroup SIGKILL on memory-zone trips, protected list, own 60 s cadence, dry-run seams, state and metrics) and `memoryKill.reboot` (forced reboot after 120 s of MemAvailable below floor plus swap free <=2%, clock cleared on recovery) to the memory-emergency-guard script and options, enabled both on evo-x2, and updated the action wording so an evo-x2 trip no longer claims "observe-only".
3. I added `ManagedOOMPreference = "omit"` to dms.service and the generated niri.service so the desktop is not a preferred oomd victim (the incident's oomd killed niri twice and dms five times while missing the 86 GB scope).
4. I extended the VM test with a fixture cgroup tree and a dummy hog unit (real SIGKILL through systemd) and a swap-exhausted zone-1 fixture for the reboot clock, extended the host-shape selftest pins, and taught `guard-sim` the two new env seams and the new host wording.
5. I verified: host-shape shellcheck build, full guard VM test rc 0, two selftests, guard-sim 14/14 scenes and 4/4 units, a local namespaced harness, live `systemctl kill` syntax, and the full evo-x2 toplevel eval rc 0. Nothing was deployed.

## a) FULLY DONE

- **Verified the existing user hierarchy caps and kept them**: read `boot.nix` and live sysfs (80G/90G/48G), corrected the earlier assumption instead of pushing the 48G/64G lowering; no cap change was made.
- **Memory kill implementation**: `cgroup_mem_scan` + `memory_kill_largest` in `modules/nixos/services/memory-emergency-guard.nix` (options at `:2272`, function at `:420`), leaf-only selection, protected units, min target, 60 s cadence with attempt throttle, state files, three new metrics, test seams, truthful log lines, enabled on evo-x2 (`configuration.nix:2274`).
- **Last-resort reboot implementation** (`:1450-1500`): swap-free parsing (`:363`), 120 s persistent floor+swap-exhaustion clock, `reboot clock started`/`cancelled` logs, `systemctl reboot --force`, dry-run seam, enabled on evo-x2.
- **oomd desktop preference**: `ManagedOOMPreference = "omit"` in `quickshell.nix:465` (dms) and `niri-config.nix:161` (niri).
- **Tests**: `tests/test-memory-emergency-guard.nix` scenarios 10 and 11 with a dummy unit, fixture cgroup tree, swap-exhausted fixture, reset/runner env; `flake/parts/checks/selftests.nix` host pins; `scripts/guard-sim.sh` env seams and updated wording check.
- **Docs**: runbook section + updated observe-only paragraph (dprint clean); addendum in the 21:13 incident report.
- **Verification**: parse checks, `bash -n`, host-shape build check, full VM test rc 0, two guard selftests, guard-sim 14/14 + 4/4, live kill syntax test, local dry-run harness (selection/metrics/reboot start-fire-cancel), evo-x2 guard ExecStart eval, full evo-x2 toplevel eval rc 0.

## b) PARTIALLY DONE

- **Hardened-unit reality check**: selection, metrics and reboot logic are proven with fixture paths and dry-run seams, but the production path that scans the real `/sys/fs/cgroup` inside `harden {}` with `MemoryMax = 64M` has not been run; the 64M budget and read permissions are assumed.
- **oomd protection**: the property is set in config and accepted by systemd on a probe, but the rendered units, the xattr requirement of `omit`, and the effect on oomd were not verified live or by a test.
- **Reboot policy**: implemented as `systemctl reboot --force` per the earlier proposal, but the owner never explicitly approved the forced (non-graceful) semantics; dry-run only.
- **guard-sim and selftest coverage**: ran before the final attempt-throttle edit; only two of the static guard selftests were rebuilt; niri/dms tests were not run.
- **Deploy and memory of the change**: fixes are committed in tree only, not deployed; TODO rows, AGENTS.md lesson, README digest entries and CHANGELOG entry are not written.

## c) NOT STARTED

- **Deploy** (`nix run .#deploy`), gate/quiescence checks, post-switch proof (guard timer emits the new metrics; `ManagedOOMPreference=omit` visible on the running niri/dms units; e.g. `getfattr` on the cgroup).
- **oomd investigation and tuning**: read `/etc/systemd/oomd.conf` and `ManagedOOM*` properties, explain the 0-marks miss on `session-20792.scope`, decide further changes.
- **Alerting/observability**: SigNoz/Gatus alert on `MemAvailable` floor with `SwapFree=0` routed to phone/Discord; census process rows with cgroup + redacted argv0; automatic incident bundle on a floor breach; census ring early-stop investigation (19:20:14Z new boot).
- **Hygiene**: TODO harvest (§f of both reports), AGENTS.md lesson (bounded transient units for heavy agent work), README digest entries, CHANGELOG entry, addendum to earlier runbook paragraphs beyond the new section.
- **Owner questions**: the `pts/6` command / 192.168.1.22 identity; deploy timing; protect-list policy.
- **Incident follow-up**: check recovery of units killed in the incident (monitor365, niri, dms, nextd, compliance-hub, quotaboard, emeet-pixyd, activitywatch), the 24 earlier kernel `nix` OOM kills, and a bounded synthetic drill.

## d) TOTALLY FUCKED UP

- **My prior recommendation was based on a wrong premise**: I proposed lowering lars's user hierarchy to MemoryHigh 48G / MemoryMax 64G without checking that `user-1000.slice` already had 80G/90G/48G live in `boot.nix` and sysfs. The owner had to object ("could backfire aka block valid work") before I looked; lowering it would have throttled legitimate desktop and agent work far below the emergency line while the real defect (no actor kills the hog or reboots) stayed unfixed.
- **First build of the guard script failed shellcheck SC2034** because `$MEMORY_REBOOT_SWAP_FREE_PERCENT` was written inside a single-quoted awk program (`'BEGIN { exit !(f <= $MEMORY_REBOOT_SWAP_FREE_PERCENT) }'`): shellcheck saw the variable as unused and awk would have read an awk field named `MEMORY_REBOOT_SWAP_FREE_PERCENT` (0), so the reboot threshold would silently behave wrong. Fixed with `-v bar="$MEMORY_REBOOT_SWAP_FREE_PERCENT"`.
- **My local harness was wrong before it was useful**: it put a recording `systemctl` stub on `PATH`, but the writeShellApplication wrapper prepends runtimeInputs (the real systemd) ahead of `PATH`, so the stub never ran; the guard invoked the real `systemctl kill memory-hog-fixture.service`, which failed because no such system unit existed in the harness. The FAILED line was a harness artifact, not a guard defect; the harness was switched to the dry-run seam.
- **The harness exposed a real log-spam risk**: after a failed `systemctl kill`, the `last-memory-kill` file was not written, so the guard would retry and log FAILED every 30 s; added `last-memory-kill-attempt` with the same 60 s cadence to throttle retries.
- **The fixes are not deployed**: the running box still has the old observe-only guard and no oomd omit; a repeat memory emergency before deploy would still end the same way.
- **The oomd blind spot is mitigated, not solved**: omitting niri/dms protects the desktop, but the reason oomd picked 134 small units and never the 86 GB session scope is still unexplained, so other services can still be oomd victims in a future hog event.
- **A forced reboot is a destructive default nobody explicitly approved**: `systemctl reboot --force` skips orderly shutdown; implementing it as the default without a separate sign-off is a behavior risk the owner should rule on.

## e) WHAT WE SHOULD IMPROVE

**What I forgot / could have done better**

- I should have verified the existing caps (config + live cgroup values) before proposing a cap change; one `grep MemoryHigh boot.nix` and one `cat /sys/fs/cgroup/.../memory.max` would have prevented the wrong recommendation.
- I should have read the guard module's constants and test seams before editing the 2200-line script; it worked, but the awk quoting bug (SC2034) and the stub-PATH surprise would have been avoided by reading how tests and wrappers set PATH first.
- I did not exercise the guard's real scan under the unit's sandbox (`harden`, 64M, capability set) with the real cgroup tree or the real `systemctl kill` path (only the live manual kill syntax test); a transient-unit dry-run against `/sys/fs/cgroup` would close that gap.
- I did not run the rendered `niri.service`/`dms.service` unit verification or xattr check for `ManagedOOMPreference=omit` before calling the oomd part done.
- I did not rerun `guard-sim` after the final attempt-throttle edit, nor rebuild the remaining guard selftests; I relied on host-shape build + VM test + harness.
- I did not deploy, and I did not ask before implementing a forced-reboot action (I carried the earlier default rather than confirming the data-loss tradeoff).
- The user asked for a full status update twice; the first one was delayed by compaction and the second is this one at 22:44 after the implementation. The report should have been drafted before the last round of edits.

**System improvements still to make**

- Make the guard's real-cgroup path provable: a VM/transient test with the real `/sys/fs/cgroup` under `MemoryMax=64M`, `harden{}` and a dry-run kill file; measure wall time and peak RSS on a host-sized cgroup tree.
- Decide and document the reboot mode (forced vs graceful) and add an explicit guard-options assertion that the reboot path cannot ship with an untested dry-run-only setting.
- Resolve the oomd selection question with real config evidence (`/etc/systemd/oomd.conf`, `ManagedOOM*` on slices/scopes), and consider tuning the candidate criteria so the biggest hog, not per-cgroup PSI casualties, is chosen.
- Close the observability gap from the incident: census argv0 and cgroup, incident bundle on floor breach, phone-visible alert, ring-collector early-stop fix, and the old `pts/6` question if the owner can answer it.
- Add the guard's new behavior to the AGENTS.md/stability guidance and TODO system (harvest after deploy).
- Deploy with a clean-worktree proof and a plan for the desktop restart the niri/dms unit text change causes.

## f) UP TO 50 THINGS WE SHOULD GET DONE NEXT

1. Get the owner's ruling on `systemctl reboot --force` versus graceful reboot (question 2); change the guard + test if the ruling differs.
2. Deploy the wave via `nix run .#deploy` when the owner approves (the niri/dms `ManagedOOMPreference` lines will change their user units and can restart the desktop session at the switch); check gates and quiescence first.
3. Before or after deploy, run a transient-unit sandbox test of the real guard ExecStart against the real `/sys/fs/cgroup` with `MEMORY_KILL_DRY_RUN_FILE` and `MEMORY_REBOOT_DRY_RUN_FILE` set: prove reads succeed under `harden{}`, `MemoryMax=64M`, `CapabilityBoundingSet`, and measure scan wall time/peak memory on the host tree.
4. Confirm the guard's systemd unit still builds in both shapes after every further edit (`memory-emergency-guard-host-shape-build`) and run the full guard VM test again if the script changes.
5. Re-run `nix run .#guard-sim -- host` (14 scenes) and `--units host` (4 legs) after the final attempt-throttle edit; rebuild the remaining guard-*-selftest checks.
6. Verify the evaluated `niri.service` and `dms.service` unit text contains `ManagedOOMPreference=omit` in `[Service]`; run `systemd-analyze verify` on the rendered units.
7. After deploy, read `systemctl --user show niri.service dms.service -p ManagedOOMPreference` (expect `omit`), and check extended attributes on the live cgroup directories (`getfattr -d` / systemd's xattr mechanism) because `omit` requires xattr support per systemd.resource-control.
8. Read `/etc/systemd/oomd.conf` and `ManagedOOM*` properties for `user.slice`, `user-1000.slice`, and session scopes; document why `session-20792.scope` was never marked in the 2026-12-20 incident.
9. Decide further oomd tuning from item 8 (for example candidate criteria or pressure limits) and add a VM/live test for a hog in a session scope.
10. Add an eval assertion/check pinning the `memoryKill.protectUnits` list (sshd, journald, logind, dbus-broker, udev, oomd, watchdogd, guard, sev1, niri, dms, pipewire, wireplumber, polkit-gnome, credentials-store) so a careless list edit cannot silently expose the desktop or control plane.
11. Verify/discuss whether `dnsblockd`, `caddy`, `postgresql`, `redis`, `clickhouse-server`, `monitor365-server`, `llama-chat`, `tq-agent-pool` or other services should be added to or removed from `protectUnits` (question 3).
12. Add a VM test leg for zone 6 asserting `memory_kill_largest` never runs on an IO-class trip (no memory-kill line in a zone-6 trip).
13. Add VM/harness legs for: protected unit larger than the hog (skipped, next eligible chosen), no candidate above `minTargetGiB` (no kill, no counter), failed `systemctl kill` (attempt throttle logs once per interval), and two kill-eligible hogs across two ticks (minInterval behavior).
14. Test the reboot block on a swap-less fixture and decide whether `swap_free_pct = -1` (no swap/unknown) should count as exhausted or skip the reboot (currently skipped).
15. Run the niri/dms VM tests (`tests/test-niri-session.nix`, `tests/test-niri-session-config.nix` or equivalents) after the niri unit text change, not only the toplevel eval.
16. Add the AGENTS.md/stability lesson: the 2026-12-20 class, why `user-1000` 80/90/48G did not prevent it, how the guard kill/reboot works, and the rule that heavy agent commands run in bounded transient units.
17. Harvest the follow-up rows from both reports into `docs/todo/stability.md` (and TODO_LIST NOW if the owner agrees) after the deploy/ruling; maintain queue/library pairing.
18. Add `docs/status/README.md` digest entries for the 21:13 forensics report and this 22:44 implementation report.
19. Add a CHANGELOG entry with the deploy/fix commit (do not touch the frozen historical entries).
20. Add the operator commands to the guard runbook: `cat /var/lib/memory-emergency-guard/last-memory-kill`, `memory-kills.count`, `memory-reboot-since`, `last-memory-kill-attempt`, and how to clear/test the kill via dry-run env.
21. Extend the census (`system-health.nix` process memory census) with each process's cgroup and a redacted argv0/basename, keeping the no-secrets rule, so a future hog is named without the 16 GB crush DB dig.
22. Protect the census ring writer and `watchdogd` from starvation/OOM (`OOMScoreAdjust`, `CPUWeight`, `MemoryLow`), and investigate why the ring stopped at 2026-12-20T19:20:14Z (9 minutes after the new boot).
23. Add an automatic incident bundle on a memory-floor trip: top processes' `/proc/<pid>/status` + `smaps_rollup`, cgroup tree memory files, `/proc/meminfo`, `/proc/pressure/*`, journal tail; write to a durable path.
24. Add a phone/Discord alert: SigNoz or Gatus rule on `node_memory_MemAvailable_bytes` floor with `SwapFree` near zero (and/or the sev1-bridge state); the incident's only visible signal was a desktop toast before oomd killed the desktop.
25. Confirm `systemd-oomd` stopped killing desktop units after the omit change during any future pressure event; record a post-deploy probe or journal check.
26. Check that the units killed in the incident (monitor365-server, niri, dms, nextd, compliance-hub, quotaboard, emeet-pixyd, activitywatch) recovered after reboot and no failures remain.
27. Review the 24 earlier kernel OOM lines in boot -1 (all `nix`, Dec 14/18/20 16:05) as a recurring cgroup-OOM class and cap concurrent nix evals or document the bounded-unit rule.
28. Provide a documented bounded wrapper for agent nix evals (`systemd-run --user --collect -p MemoryMax=... -p MemorySwapMax=0 ...`) and update the workflow guidance.
29. Revisit whether `user-1000`'s 80G/90G/48G ceilings are still the right numbers now that the guard acts; do not lower them without an owner ruling (the owner's backfire concern).
30. Decide whether the `memoryKill` action should run on all memory zones 1-5 or only zone 1/2 (a PSI-dominated Zone 4/5 trip with healthy MemAvailable will currently also kill the largest cgroup; review whether that is desired).
31. Check the `memoryKill` scan behavior when the largest cgroup is an SSH session scope hosting the owner's crush/agent session: document that killing it ends that session and its uncommitted work (behaviour is intended for an emergency).
32. Confirm the guard's `memoryKill` action runs inside the 600 s cooldown as designed (it does) and verify from the VM test output/journals that a second tick inside cooldown still attempts a kill after `minIntervalSeconds` and logs the expected lines.
33. Confirm `memory_emergency_guard_memory_kills_total`, `_last_memory_kill_timestamp_seconds`, `_swap_free_percent` are accepted by node_exporter/Gatus (no pat/parse failures) after deploy.
34. Re-run the full evo-x2 toplevel eval after any further tree change; keep the clean-worktree proof discipline for deploys.
35. Probe the deploy gates (pressure, guard-trip recency, quiescence) right before firing the deploy; the earlier post-reboot deploy attempts were refused by pressure and guard-trip gates.
36. Clean up scratch harness files under `~/.cache/` (guard-memkill._, oomdpref-probe-_) while keeping the incident evidence directory until all items close.
37. Confirm the daemon commits include the report addendum and the dprint-formatted runbook; keep `git status` clean and re-read files if another session touches them.
38. Add a bounded synthetic incident drill (owner-approved window) that starts a memory hog in a test scope, verifies the guard kills the largest eligible cgroup and, with a planted swap-exhausted fixture, the reboot clock/dry-run; compare detection time to the 3-minute cliff of 2026-12-20.
39. If the owner answers question 1, record the `pts/6` command and the identity of 192.168.1.22 in the incident report and the guard runbook; add any script that caused it to the bounded-unit guidance.
40. Review the guard module header comment at the top of `memory-emergency-guard.nix` (still framed around the FastFlowLM sacrifice) and add the 2026-12-20 memory-kill/reboot class pointer.
41. Decide whether to add a one-shot "memory floor" metric/alert to system-health and a Gatus check for `memory_emergency_guard_swap_free_percent == 0` with low avail.
42. Verify that the guard `protected` list check handles unit names with wildcard-like characters safely (currently exact string match) and that `memory-hog-fixture`-style transient names are never protected by accident.
43. Confirm `systemctl reboot --force` path works for a root-run systemd oneshot (no policy denial) using a dry-run-recorded invocation check or reading systemd semantics; do not test by actually rebooting without owner approval.
44. Document in the runbook that the 90 s hardware WDT cannot fire while watchdogd keeps petting, and that watchdogd 4.1's meminfo reboot is disabled on hosts with swap (the two dead levers this change replaces).
45. Verify `watchdogd` is still running and petting after the new deploy; its `meminfo` block remains dead config and should either be removed or annotated with the swap limitation in `boot.nix`/runbook.
46. Remove or correct the misleading `boot.nix` comment describing watchdogd `meminfo.critical = 0.98` as "Reboot at 98% RAM usage" (document the swap gate).
47. Check whether the reboot-clock state file is properly cleared on a manual reboot or normal shutdown (no stale `memory-reboot-since` across boots; the file persists in `/var/lib/memory-emergency-guard`, verify it is removed when pressure is healthy and consider boot-time cleanup).
48. Run `bash scripts/session-start-probe.sh` or the standard repo checks after all edits when the tree is quiescent; respect shared-tree churn.
49. Add the `ManagedOOMPreference=omit` lines to the runbook's desktop section (niri/dms) so the next incident reader knows why oomd spared them.
50. After deploy, rerun the guard-trip/evidence checks and write a short post-deploy verify note (generation, guard script path, live metrics, oomd properties) in the next status report.

## g) QUESTIONS FOR THE OWNER (cannot be answered from evidence or logs)

1. **What was the command in the SSH session from 192.168.1.22 (`session-20792`, pts/6) at about 19:27:07 CET that grew to 130 GB?** Do you remember the terminal/script, and is 192.168.1.22 one of your machines?
2. **Is `systemctl reboot --force` (skips orderly service shutdown, immediate reboot) acceptable as the last-resort action after 120 s of MemAvailable below 5% with swap exhausted, or do you want a graceful `systemctl reboot` instead (slower, may hang under pressure)?**
3. **When do you want the deploy, given the niri/dms unit-text changes will restart your desktop session at the switch — now, or at a quiet moment? Also, which services beyond the default protect list (sshd, journald, logind, dbus, udev, oomd, watchdogd, guard, sev1, niri, dms, pipewire, wireplumber, polkit-gnome, credentials-store) must never be chosen as the largest-cgroup victim (for example dnsblockd, caddy, databases, llama-chat, monitor365)?**

## Harvest log

- §f is deliberately NOT harvested into `TODO_LIST.md` or `docs/todo/` in this session: the owner asked for this status report now, the deploy and forced-reboot policy wait on questions 2-3, and shared queue edits need a daemon-pause lease; harvest after the ruling.
- Files changed in tree this session (auto-committed by the daemon except as noted): `modules/nixos/services/memory-emergency-guard.nix`, `platforms/nixos/system/configuration.nix`, `platforms/nixos/desktop/quickshell.nix`, `modules/nixos/desktop/niri-config.nix`, `tests/test-memory-emergency-guard.nix`, `flake/parts/checks/selftests.nix`, `scripts/guard-sim.sh`, `docs/services/memory-emergency-guard.md`, the addendum in `docs/status/2026-12-20_21-13_...md`, and this report.
- Verification artifacts: `/home/lars/.cache/guard-vmtest-223226.log` (VM test rc 0; rc file same stem `.rc`), `/home/lars/.cache/guard-memkill-test.sh` and its `guard-memkill.*` scratch dir, `/home/lars/.cache/evo-eval-*.err` (toplevel eval rc 0, output drv `/nix/store/2fi07pmnk67wkq21clkrkvv5hcpjqkbb-nixos-system-evo-x2-27.05.20261216.23bf328.drv`).
