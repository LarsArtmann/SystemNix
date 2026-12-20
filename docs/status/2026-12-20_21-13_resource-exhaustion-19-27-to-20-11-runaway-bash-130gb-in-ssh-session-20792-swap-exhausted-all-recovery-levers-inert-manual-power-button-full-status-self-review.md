# One bash grew to 130 GB in an SSH session scope, zram ran dry, and every recovery lever was inert or looking elsewhere; only the power button ended it at 20:11

**Scope line.** This report records the read-only forensic analysis of the evo-x2 resource-exhaustion incident of 2026-12-20 19:27-20:11 CET, requested by the owner after the manual power-button cut. It was written at 2026-12-20 21:13 CET on the boot that started 20:11:36 (the crashed boot's last journal entry is 20:11:19). The session changed nothing in the tree; it added one evidence file, `~/.cache/incident-20261220-2011/window-1925-2011.log` (81,219 lines, one `journalctl -b -1 --since "2026-12-20 19:25"` pass). The rest of that evidence directory (`boot-1.log`, `ring.log`, `metrics.tsv`, `guard-oomd-watchdog.log`, `window-1900-1935.log`, `pbx-msgs.jsonl`) was gathered by the earlier, now-compacted part of the same session.

**Verified here, with the reading**

- Boot `-1` (`fcff6e77...`) ran 2026-12-13 18:23:22 to 2026-12-20 20:11:19 CET with no shutdown sequence and no kernel panic line. Boot `0` first logs at 20:11:36.
- The hog: `system_process_mem_bytes{pid="2696870",comm="bash"}` in cgroup `user.slice/user-1000.slice/session-20792.scope`, 12 census samples from 2026-12-20T18:27:47Z to 19:10:30Z (19:27:47 to 20:10:30 CET), 23.78 GB rising through 84.5 GB (19:30:00) to 130.68 GB (20:10:30). Its cgroup read 86 to 86.8 GB in the ring samples.
- It was born around 19:27:07 CET: PID order between journalged PIDs 2696358 (`sev1-bridge-check`, 19:27:06) and 2700376 (19:27:17); the node_exporter series shows `AnonPages` 30.6 GB at 19:26:47, 33.5 GB at 19:27:17, 57.4 GB at 19:27:47, 86.1 GB at 19:28:47, plateau near 100 GB afterwards.
- The cliff: `MemAvailable` 65.7 GB at 19:26:47, 40.2 GB, 22.3 GB, 10.5 GB, 5.2 GB at 19:29:47, 6.6 GB at 19:30:17; `SwapFree` 37.9 GB, 11.7 GB at 19:29:47, 0.0 GB at 19:30:17; the memory guard's own reads: `MemAvailable=3.4%` at 19:29:59, minimum `2.1%` at 19:36:30.
- `session-20792` was `New session '20792' of user 'lars' with class 'user' and type 'tty'` at Dec 19 23:52:00, from `sshd-session[867632]: Connection from 192.168.1.22 port 54907`, `Accepted publickey for lars ... found at /etc/ssh/authorized_keys.d/lars:1`, `Starting session: shell on pts/6 for lars from 192.168.1.22`. After 23:52:00 the journal never names session 20792 again, and systemd-oomd never marked its scope.
- systemd-oomd[512637]: first `Marked ... for killing` at 19:31:36 (`session-20655.scope`, `91.27% > 60.00% for > 30s with reclaim activity`); 136 marks, 134 `systemd-oomd killed ... process(es)` lines, 7,648 processes in the 19:25-20:11 window. Top targets: `activitywatch.service` x6, `shutdown-overlay.service` x5, `sev1-overlay.service` x5, `nextd.service` x5, `dms.service` x5, `credentials-store.service` x4, `polkit-gnome.service` x3, `emeet-pixyd.service` x3, `session-20313.scope` x2, `niri.service` x2. `niri.service` lost 53 processes at 19:42:17 and 1 at 19:49:05, restarted 6 times, and a new wayland session (23284) appeared 19:49:28. Zero marks on `session-20792.scope`.
- memory-emergency-guard-check: trips #17598 (18:54:40, zone 6, IO-PAUSE), #17599 (19:14:54, zone 6), then memory-floor trips #17600 19:29:59, #17601 19:42:33, #17602 19:52:32, #17603 20:02:37. Every one says `no socket or sacrifice unit is configured: observe-only mode` and acts on `I/O churn units only`; cooldowns 600 s (at 19:36:30: `MEMORY EMERGENCY still active (MemAvailable=2.1% below absolute floor) but action cooldown active (30s < 600s, 570s remaining; last trip zone=1)`).
- sev1-bridge repeated `SEV1 active (...): IO-PAUSE DISARMED` from 19:25, and from about 20:07 `3 condition(s): MEMORY STALL SUSTAINED; ZRAM SWAP CRITICAL; IO-PAUSE DISARMED`. One desktop `notify-send` at 19:31:53.
- No kernel OOM kill after 16:05:23; all 24 kernel OOM lines of boot `-1` are `nix` (Dec 14/18/20 16:05, last `nix invoked oom-killer ... Killed process ... (nix) anon-rss:8198200kB`). No `blocked for more than` hung-task line after 19:25 (`kernel.hung_task_panic = 0`, `platforms/nixos/system/boot.nix:497`). `nmi_watchdog=panic` and `softlockup_panic=1` are on the cmdline; neither fired.
- watchdogd 4.1: unit `watchdogd.service` runs `/nix/store/b2bxbl40fg27mxyjaja1dwddqc2g76n7-watchdogd-4.1/bin/watchdogd -n -f /nix/store/y4vb1zgbsvkdix5624ypxry98nz435sy-watchdogd.conf`; that config has `timeout = 90`, `interval = 10`, `safe-exit = true`, `meminfo { critical = 0.980000; enabled = true; interval = 300; logmark = false; warning = 0.950000 }`. `platforms/nixos/system/boot.nix` (around lines 730-770) documents critical 0.98 as "Reboot at 98% RAM usage (OOM imminent, system likely unresponsive)".
- watchdogd 4.1 `share/doc/watchdogd/features.md`: "The RAM usage monitor only triggers on systems without swap. This is detected by reading the file `/proc/meminfo`, looking for the `SwapTotal:` value." evo-x2 has zram swap, so the 0.98 reboot is disabled by the plugin itself (and 2.1% available = 97.9% used, just under 0.98 anyway, at a 300 s poll).
- Hardware watchdog: `sp5100_tco` and `watchdog` loaded (`lsmod`), `/dev/watchdog` and `/dev/watchdog0` present; systemd `RuntimeWatchdogUSec=0`, `RebootWatchdogUSec=10min`. No WDT reset in 40 minutes means watchdogd kept petting every 10 s: the box was slow, not hard-frozen.
- journald: `Under memory pressure, flushing caches.` at 20:03:10, 20:06:19, 20:06:25, 20:07:07; last journal line 20:11:19 (`clickhouse-server ... High CPU usage: 100% busy (>= 90%) for at least 600 second(s)`). systemd[1] SIGKILLed `monitor365-server.service` and `monitor365.service` after stop timeouts at 19:36:36; systemd watchdog timeouts fired for compliance-hub and quotaboard (19:32:27, 19:32:29), emeet-pixyd (19:32:35) and nextd (19:43:23, 19:47:02).
- The census ring holds 720 samples from 2026-12-19T18:52:12Z to 2026-12-20T19:20:14Z; its last sample is 9 minutes into the new boot.
- The deploy watcher (`~/.cache/lg-monitor/tv/deploy-fire.log`, job 22F since 18:59:30) never fired; it alternated `waiting: tree dirty` / `hot eval-relevant path(s)` and was killed by its session at 19:25:54 (log mtime 19:26:17). The 20:26-20:43:46 `~/.cache/lg-monitor/tv/deploy.log` entries (rc=12 pressure gate and guard-trip gate, 9 attempts) belong to the post-reboot world and are not incident evidence.
- Around 19:27 the crush sessions active in `SystemNix/.crush/crush.db` were c8a4ad2c (`git worktree add` 19:26:52, `systemd-run --user --unit=tv-wt-eval ... nix eval` at 19:27:21, separate cgroup, unit pid 2701933, finished rc=0 19:28:34, output `/nix/store/9azg8q3gbpcl4n6kp1jp6p278zdg3nz6-nixos-system-evo-x2-27.05.20261216.23bf328.drv`), 796e8d5a (toplevel eval job from 19:21), 785740d8 (two `nix eval --impure` jobs 19:18 and 19:22), 3ed3bed6 (`timeout 2400 bash scripts/post-deploy-check.sh` from 19:23:55), 24d3d80e, 09757f40, e593e38d, ce91813c. No recorded tool call starts at 19:27:07.
- Both crush binaries checked (`crush-1.0.0` and `crush-1.1.0`) embed `mvdan.cc/sh/v3 v3.15.0`; the bash tool is in-process (`comm="crush"`), so a child `bash` is a script, a hook (`bash /nix/store/...sh`), or a shell the session ran, not the tool shell itself.

**NOT verified here**

- The command line and script name of pid 2696870. The census records pid and comm only (argv can carry secrets), the process died with the power cut, and the crush tool-call timeline has no start at 19:27:07.
- Why systemd-oomd never marked `session-20792.scope`: `/etc/systemd/oomd.conf` and the `ManagedOOM*` properties of `user.slice`, `user-1000.slice` and the session scopes were not read, and the cause of the selection is not established.
- Whether watchdogd was actually running and petting during boot `-1`: inferred from the absence of a 90 s WDT reset; its unit start was not read for boot `-1`, and `journalctl -b -1 -u watchdogd` since 19:00 printed nothing (config has `logmark = false`).
- Whether the whole 19:27-19:30 jump is the one bash: the ring shows 23.78 GB at 19:27:47 and the global anon series fits, but there is no per-second attribution.
- Why the census ring stopped at 2026-12-20T19:20:14Z, 9 minutes after the new boot.
- Live zram size at the incident (`SwapTotal`, `SwapFree` in `/proc/meminfo` now was not compared to the incident's 37.9 GB swap).
- Whether the filesystem was clean after the hard cut and whether anything besides the journal tail was lost.

## What happened

1. An SSH session (20792, ttys/6, from 192.168.1.22) opened Dec 19 23:52 and stayed open for about 20 hours; it hosted a fish-to-crush TUI (the tool shell of that session lives in the session's `.scope`, verified live on the current boot by cgroup probe).
2. At about 19:27:07 a child `bash` (pid 2696870) in that session's scope began taking anonymous memory: 23.8 GB within 40 seconds, 84.5 GB by 19:30, 130.7 GB by 20:10:30. The exact script is unknown.
3. Global `AnonPages` went from 30.6 GB to 86 GB in three minutes, `MemAvailable` fell from 65.7 GB to 5.2 GB, and zram swap went from 37.9 GB free to zero by 19:30:17. From then on the host sat at about 100 GB anonymous with no swap: reclaim livelock, not a hard failure. ClickHouse logged 100% CPU for 10+ minutes; systemd service watchdog timeouts and stop timeouts fired; journald flushed caches; the network-facing services stayed partly alive and journald wrote until 20:11:19.
4. The kernel OOM killer never ran in the incident (reclaim kept satisfying allocations; its only OOM kills in that boot were earlier cgroup kills of nix).
5. systemd-oomd started marking units at 19:31:36 and over 40 minutes killed 134 unit victims and 7,648 processes, including niri (twice, 53 processes at 19:42:17), dms, nextd, activitywatch, the overlays, credentials-store, polkit-gnome and emeet-pixyd, plus session scopes (session-22600.scope, 43 processes, 19:46:23). It never marked session-20792.scope, the 86 GB cgroup.
6. The memory-emergency-guard was in observe-only mode (no socket or sacrifice unit configured): its four zone-1 trips stopped only I/O-churn units, every 10 minutes, leaving the hog untouched. Its SEV1 state only reached a desktop notification at 19:31:53.
7. The last-resort hardware watchdog (90 s, watchdogd petting every 10 s) cannot fire while the kernel still schedules watchdogd; it did not. watchdogd's `meminfo` reboot at 98% RAM is disabled by the plugin on swap systems (zram counts as swap). systemd's own `RuntimeWatchdogUSec=0`; `kernel.hung_task_panic=0` only logs; no CPU lockup tripped `softlockup_panic` or `nmi_watchdog=panic`.
8. Nothing in the stack owned the decision to kill the biggest cgroup or reboot. At 20:11:19 the owner pressed the power button; boot 0 begins logging at 20:11:36.

## a) FULLY DONE

- **Answered the owner's question** with a causal chain, numbers and evidence paths: runaway bash in session-20792.scope; the 19:27-19:30 cliff to swap exhaustion; every non-recovery mechanism named with its reason (kernel OOM never fired, oomd 0 marks on the hog, memory guard observe-only, watchdogd meminfo dead on zram, hardware WDT kept fed, hung_task_panic=0, no panic).
- **Reconstructed the incident timeline** from node_exporter `metrics.tsv` and the census ring: `AnonPages` 30.6 to 86.1 GB in 2 minutes, `MemAvailable` 65.7 GB to 5.2 GB, `SwapFree` 37.9 GB to 0.0 GB at 19:30:17, plateau about 100 GB anon; hog `bash` 2696870 from 23.78 GB at 19:27:47 to 130.68 GB at 20:10:30 (12 samples).
- **Identified the owner session**: `session-20792.scope`, SSH tty from 192.168.1.22 port 54907 opened Dec 19 23:52:00 on pts/6 with key auth; zero further journal lines for it.
- **Counted the oomd response** from the 19:25-20:11 window: 136 marks, 134 unit kills, 7,648 processes; first mark 19:31:36 (session-20655.scope 91.27%); niri killed 53 processes at 19:42:17 and 1 at 19:49:05; new wayland session at 19:49:28; zero marks on session-20792.scope.
- **Read the memory-emergency-guard verdict**: trips #17600, #17601, #17602, #17603 at 19:29:59, 19:42:33, 19:52:32, 20:02:37, all observe-only; MemAvailable readings 3.4%, 2.1%, 3.2%, 3.1%, 4.3%; 600 s cooldown; earlier IO trips #17598 (18:54:40) and #17599 (19:14:54).
- **Read the watchdogd truth from the plugin documentation instead of assuming**: `meminfo` only triggers on systems without swap (from `/proc/meminfo` `SwapTotal:`) against a configured `critical = 0.98`, `interval = 300` (from the rendered `/nix/store/y4vb...-watchdogd.conf`); 90 s WDT with 10 s pet interval.
- **Rules out the distracting candidates**: kernel OOM (0 lines after 16:05:23, all earlier ones `nix`), the deploy watcher (never fired, killed 19:25:54), crush's bash tool itself (in-process mvdan/sh in 1.0.0 and 1.1.0), the nix evals near 19:27 (separate transient cgroup, finished rc=0 at 19:28:34).
- **Checked what the system's own clocks/watchdogs did**: `RuntimeWatchdogUSec=0`, `RebootWatchdogUSec=10min`, cmdline `nmi_watchdog=panic softlockup_panic=1`, `kernel.hung_task_panic = 0` at `boot.nix:497`; journal tail 20:11:19, new boot 20:11:36.
- **Captured a reusable window file** `~/.cache/incident-20261220-2011/window-1925-2011.log` (81,219 lines) from one slow `journalctl -b -1` pass.

## b) PARTIALLY DONE

- **Attribution of the 130 GB bash.** Started (PID window 19:27:06-19:27:17 from journalged PIDs 2696358 and 2700376, session 20792 identified, eight crush sessions active within minutes inspected) but stopped before the command text: no tool call matches 19:27:07, argv is not logged, and candidates were not exhausted (no grep of all tool_call strings for scripts around 19:26-19:28, no look at the session's own terminals, no check of which agent session ran on pts/6).
- **Explanation of the guard's observe-only state.** Quoted from four log lines; the module and the evo-x2 host config (`services.memory-emergency-guard` sacrifice/socket options) were not read, so whether this is a missing configuration or a default cannot be said.
- **Explanation of oomd's miss.** The counts and targets are read; the config (`/etc/systemd/oomd.conf`, `ManagedOOMMemoryPressureLimit`, `ManagedOOM*` unit properties) was not read, and the reason session-20792.scope was never selected is open.
- **watchdogd liveness in boot `-1`.** Inferred from no WDT reset; the unit's start line in boot `-1` and the `/dev/watchdog` holder were not read (the `-u watchdogd` read since 19:00 was empty because `logmark = false` and it logs little).
- **Census ring end.** Last sample 2026-12-20T19:20:14Z (9 minutes after the new boot), 720 samples total since 2026-12-19T18:52:12Z; why it stopped is not investigated.
- **Follow-up harvesting.** §f rows are recorded here only; not entered into `TODO_LIST.md` or `docs/todo/` (see Harvest log).

## c) NOT STARTED

- **No config change of any kind.** memory-emergency-guard action, oomd tuning, watchdogd/meminfo replacement, per-session memory caps, census argv logging, alerting: none written, none tested, none deployed (this turn was read-only forensics plus this report).
- **No TODO rows and no AGENTS.md lesson.** Written down only in this report.
- **No README digest entry** for this report in `docs/status/README.md`.
- **No verification of the post-reboot state** beyond what the analysis touched: services killed during the incident (monitor365, niri, dms, etc.) were not re-checked; the 20:26-20:43 deploy refusals were noted only.
- **No stress/VM test** that would prove any future guard/oomd/reboot behavior.
- **No review of earlier kernel OOM kills** (the 24 `nix` lines at Dec 14/18/20 16:05) as a recurring class.

## d) TOTALLY FUCKED UP

- **One SSH session's bash reached 130 GB with no ceiling.** `session-20792.scope` has no `MemoryHigh` / `MemoryMax`; the box has 128 GB RAM and zram, and a single process in an unprivileged session ate the whole machine for 40 minutes. Severity: any agent session can repeat it today.
- **systemd-oomd killed 7,648 processes and never the one cgroup that mattered.** It killed the compositor niri twice (53 processes at 19:42:17), dms, nextd, activitywatch, overlays, credentials-store and session scopes, while `session-20792.scope` (86 GB) got zero marks. It spent 40 minutes churning the desktop and services instead of relieving pressure.
- **The memory-emergency-guard is effectively a smoke detector with no sprinkler.** Every zone-1 trip says `no socket or sacrifice unit is configured: observe-only mode`; its only action is stopping I/O-churn units, its cooldown is 600 s, and it never touches the largest cgroup. Four trips in 33 minutes changed nothing.
- **The configured "Reboot at 98% RAM usage" in watchdogd is a dead knob on this host.** watchdogd 4.1's meminfo plugin only triggers on systems without swap, and evo-x2 runs zram swap, so the `critical = 0.98` reboot that `boot.nix` describes as "OOM imminent" could never fire; additionally the observed minimum was 2.1% available (97.9% used) and the poll is 300 s.
- **The hardware watchdog (90 s) cannot catch resource exhaustion.** It only resets when watchdogd stops petting for 90 s; a thrashing kernel still scheduled watchdogd every 10 s for 40 minutes, so the last resort never engaged.
- **No panic path existed either.** `kernel.hung_task_panic = 0` (intentional since 2026-12-02) only logs; no CPU lockup; no kernel OOM in the window, because reclaim kept satisfying allocations via page-cache eviction; `RuntimeWatchdogUSec=0`.
- **The forensics cannot name the culpable command.** The census keeps pid and comm only, and it died with the power cut; the crush DB has no pid-to-session mapping and no tool call at 19:27:07. The 2.17 GB `boot-1.log` preserved the effect but not the argv.
- **The observability that was supposed to record the episode stopped early.** The census ring's last sample is 2026-12-20T19:20:14Z, 9 minutes after the new boot, and its samples are 5-minute-granular in the ring; the owner's question could only be answered by joining four different artifacts.
- **The owner learned of the emergency only from a desktop notification (19:31:53) on a desktop that oomd then killed.** No surviving out-of-band alert (phone/SigNoz/Gatus on the memory floor) is evidenced in this session.
- **Not mine, noticed in passing:** post-reboot deploy attempts (20:26-20:43:46, 9 attempts in `deploy.log`) were refused by the pressure gate and the guard-trip gate (`memory-emergency-guard tripped inside the last 60 min`), so no fix could have been deployed in the first hour after the cut even if one had existed.

## e) WHAT WE SHOULD IMPROVE

**What I forgot (this session's self-review)**

- I reached the "critical 0.98 barely missed" story before reading `watchdogd`'s `features.md`; only then did the swap gate show the monitor was inert by design. Read the plugin's documented preconditions first, then do the arithmetic.
- I did not read the memory-emergency-guard module or its host config, so "observe-only because no sacrifice unit" is only quoted, not explained; I cannot say from this session whether FastFlowLM was retired or never wired.
- I did not read oomd's config or `ManagedOOM*` properties, so why session-20792.scope was skipped is unproven.
- I did not verify watchdogd was running and petting in boot `-1`; I inferred it from the missing reset.
- I did not map `session-20792` to a crush session (no pid/cgroup registry exists in `crush.db`), and I stopped looking for the bash script after checking tool-call timestamps rather than grepping the candidate sessions' tool-call inputs for scripts and loops around 19:20-19:28.
- I did not check the ring's early stop at 19:20:14Z or the live zram numbers.
- I let the session grow to compaction (the earlier part reached about 236k tokens) before writing anything durable; the report should exist before the second half of the digging.

**What we should improve (system)**

- **Give the memory guard a real action.** Either configure its socket/sacrifice unit or extend it to select the largest anonymous-memory cgroup/process under `user.slice` when a zone-1 floor trip fires, outside a protected list; log pid, comm, cgroup and a redacted argv0; lower or justify the 600 s cooldown so an unrelieved breach escalates; add an eval assertion that prevents "observe-only mode" on evo-x2 from being silent.
- **Fix systemd-oomd's aim.** Read and tune the managed-OOM settings on the user slice and sessions so the biggest pressuring cgroup is the victim, not the compositor and small daemons; consider `ManagedOOMPreference=avoid` for niri and dms (verify support on this systemd), and pin the behavior with a test that starts a memory hog in a session scope.
- **Replace the dead memory-reboot lever.** On zram hosts watchdogd's meminfo cannot fire; build a swap-aware memory-health trigger (a small daemon/timer or watchdogd script hook) that acts when `MemAvailable` is below a floor and `SwapFree` is zero for N seconds; decide with the owner whether the action is reboot or cgroup kill; document the swap caveat in `boot.nix` so the comment stops lying.
- **Cap user sessions.** Set `MemoryHigh` / `MemoryMax` on interactive session scopes (or on the user manager's slice hierarchy) so one process cannot take 130 GB; leave room for the desktop's reclaim floor; pick values with the owner.
- **Instrument the culprit.** Extend the census ring's process line with the cgroup and a redacted argv0/script basename, keep enough ring history to cover the last hour before pressure, protect the census/writer and watchdogd with `OOMScoreAdjust`/`CPUWeight`/`MemoryLow`, and capture an incident bundle (top `/proc/<pid>` status and `smaps_rollup`, cgroup tree, `/proc/meminfo`, `/proc/pressure/*`, journal tail) automatically on a floor breach.
- **Wire a survivable alert.** Add a SigNoz/Gatus alert on `node_memory_MemAvailable_bytes` floor with `SwapFree` zero (and/or on sev1-bridge state) that reaches the owner without the desktop; the desktop toast at 19:31:53 was the only visible surface and niri was killed minutes later.
- **Kill the "dead knob" class.** Audit every configured emergency lever against its documented preconditions (watchdogd meminfo vs swap, oomd managed scopes, guard socket, hung_task_panic=0, systemd watchdog); a config assertion per lever so an inert safety mechanism cannot ship silently.
- **Teach the fleet.** Add an AGENTS.md / stability lesson: heavy agent work (nix evals, loops, large scripts) runs in bounded transient units, never as an unbounded bash in an SSH session; and a session checkout cannot map a PID to its agent session today, so add that mapping.

## f) UP TO 50 THINGS WE SHOULD GET DONE NEXT

1. Get the owner ruling on auto-recovery policy: reboot vs kill the biggest unprotected cgroup vs both, and which cgroups must never be killed (blocks items 3-12).
2. Identify the 19:27:07 bash command: ask the owner (question 1), check pts/6 and host 192.168.1.22, then grep all crush tool-call inputs in the eight active sessions for `bash` scripts and loops from 19:20 to 19:28.
3. Read `modules/nixos/services/memory-emergency-guard.nix` and the evo-x2 config to explain "no socket or sacrifice unit is configured: observe-only mode"; decide whether to configure a socket/sacrifice unit or add a cgroup-kill action.
4. Extend memory-emergency-guard: on a zone-1 floor trip, select and kill the largest anonymous-memory cgroup/process under user.slice outside a protected list; log pid, comm, cgroup, redacted argv0.
5. Revisit the 600 s action cooldown: allow escalation when the floor stays breached after an action.
6. Audit systemd-oomd: read `/etc/systemd/oomd.conf` and `systemctl show` `ManagedOOM*` on `user.slice`, `user-1000.slice`, session scopes; establish why `session-20792.scope` got 0 of 136 marks.
7. Tune oomd so the highest-pressure/largest cgroup is chosen; make sure the compositor and dms are not killed in a loop (verify the available preference knob before enabling).
8. Add tests for the new guard/oomd behavior: unit fixtures plus a VM or bounded live test that starts a hog in a session scope and proves it is killed before niri/dms.
9. Replace/repurpose watchdogd's meminfo reboot: add a swap-aware memory-health trigger (MemAvailable floor + SwapFree zero for N seconds) with the action from question 2; test with planted fixtures.
10. Remove or correct the misleading `boot.nix` watchdogd comment ("Reboot at 98% RAM usage") and document the swap precondition.
11. Add `MemoryHigh` / `MemoryMax` on interactive user session scopes (or slice level) so one session cannot exceed an agreed budget; pair with the desktop reclaim floor.
12. Decide whether to set `ManagedOOMSwap` / managed pressure on the user slice or rely on the custom memory trigger (verify option names and behavior on this systemd).
13. Protect `watchdogd`, `system-health`'s census/textfile collector and the sev1 bridge under pressure: `OOMScoreAdjust`, `CPUWeight`, `MemoryLow`; raise the census's ability to run when the box thrashes.
14. Extend the `system_process_mem_bytes` census line with the process's cgroup and a redacted argv0; keep the no-secrets policy for argv.
15. Add an automatic incident bundle on a memory floor trip: top processes' `/proc/<pid>/status` and `smaps_rollup`, cgroup tree, `/proc/meminfo` and `/proc/pressure/*`, journal tail, saved to a durable path.
16. Investigate why the census ring stopped at 2026-12-20T19:20:14Z (9 minutes after the new boot); check its timer/unit now.
17. Investigate the 24 kernel OOM lines of boot `-1` (all `nix`, Dec 14/18/20 16:05): whether concurrent nix evals are a recurring cgroup-OOM class and cap them.
18. Provide and document a standard bounded wrapper for agent nix evals: `systemd-run --user --collect -p MemoryMax=... -p MemorySwapMax=0 ...` (existing practice, but not codified for every agent).
19. Add a crush/hook-side reminder or workflow guard that dangerous large-memory commands run under the bounded wrapper, not as a bare bash in a session.
20. Add a session-SSH memory/idle hygiene check: `session-20792` sat open for 20 hours; consider SSH session limits or a stale-session sweep (verify first whether that is desired).
21. Verify watchdogd was running and petting in boot `-1` (read its unit start line from boot `-1` journal; check `/dev/watchdog` holder); add `logmark = true` or a heartbeat file if it is kept.
22. Add a survivable alert: SigNoz/Gatus rule on `MemAvailable` floor plus `SwapFree == 0` (and a sev1-bridge state check) routed to the phone/Discord, not only `notify-send` on the desktop.
23. Add an eval/config assertion that catches "memory safe mechanisms in observe-only/dead-config state" on evo-x2 (extends the 3rdparty-policy-style dead-knob guard).
24. Audit every emergency lever documented in `boot.nix`/modules against its real preconditions: watchdogd meminfo, oomd managed scopes, guard socket/sacrifice, `RuntimeWatchdogUSec=0`, `hung_task_panic=0`, systemd unit watchdogs.
25. Reconcile kernel panic settings after this incident: decide whether `hung_task_panic=0` stays (owner ruling) and whether any memory-stall signal should panic (probably not; record the decision).
26. Check whether the post-reboot deploy refusals (pressure gate and guard-trip gate, 20:26-20:43:46) behaved as designed; document the first-hour gate behavior.
27. Review the oomd-killed units and systemd watchdog timeouts (monitor365, niri, dms, nextd, compliance-hub, quotaboard, emeet-pixyd) and confirm all recovered cleanly after the reboot.
28. Confirm the live state of the fixed victims: `systemctl --failed`, `monitor365-server`, `niri`, `dms`, `nextd`, `activitywatch`, `clickhouse-server`, `watchdogd`.
29. Write the AGENTS.md lesson (Session Discipline or stability) with the incident summary and the bounded-work rule; link this report.
30. Add the harvested follow-up rows to `docs/todo/stability.md` (and TODO_LIST NOW if the owner approves) after the ruling; add the runbook updates to `docs/services/memory-emergency-guard.md` and `docs/agents/stability.md`.
31. Add a CHANGELOG entry with the first fix commit (frozen-history rule: new entries only with actual changes).
32. Add the digest entry for this report to `docs/status/README.md` (newest-first section like the other reports).
33. Decide what to do with the evidence set `~/.cache/incident-20261220-2011/` (2.17 GB `boot-1.log` etc.): keep until every item is closed, then archive/trash deliberately; never `/tmp`.
34. Write a small parser script (outside the repo or in scripts/ with selftest) for ring.log + metrics.tsv so the next incident timeline is one command, not ten greps.
35. Verify zram/total memory baseline (`SwapTotal`, `MemTotal`) and record it in the report/appendix of the fix PR.
36. Check whether the 19:27:21 `tv-wt-eval` unit (`nix eval` at ~2 GB) and other concurrent evals contributed meaningfully; quantify if they should be serialized by the agent workflow.
37. Review the `sev1-bridge` alert text at 19:31:53: it did not mention the 130 GB bash or MemAvailable percentage; improve its message to include the top offender summary next time.
38. Check whether `systemd-oomd`'s kill of `session-22600.scope` at 19:46:23 was itself a working session and whether its 43 processes were important; record for the owner.
39. Verify how the power cut affected the filesystem: btrfs scrub/health check and journald tail if a durable record is wanted (not in scope earlier).
40. Decide whether an SSH/crush session should have a `MemoryHigh` soft limit that triggers systemd-oomd pressure (if session scopes can be marked ManagedOOM) rather than a hard OOM kill.
41. Add a per-session memory budget to `crush` config/runbook if a crush-specific wrapper can enforce it (research whether crush spawns commands in a cgroup or only inherits the session scope).
42. Document the PID-timing inference method and the 16 GB `crush.db` read-only query recipe (`file:...?mode=ro`, `created_at` in ms, `idx_messages_created_at`) in the forensics notes so the next session does not rediscover it.
43. Confirm that `kernel.hung_task_timeout_secs`/logs had no blocked-task lines during the incident (already counted zero after 19:25); keep the reading in the appendix.
44. Inspect why `journald` only began flushing caches at 20:03 (30+ minutes into the thrash) and whether a journal pressure warning can be earlier.
45. Add a stress-test plan for the new limits on a non-production or owner-approved window (e.g., `stress-ng --vm 1 --vm-bytes 64G` inside a test scope with a cap) to prove the kill/reboot path.
46. Confirm whether `MemoryMax` on `user@1000.service` already exists or was missed; the earlier `MemorySwapMax = 4G` on the tq pool is not a user-session cap.
47. Recheck the census ring's interval and retention so that a 45-minute incident is fully covered, including after a reboot.
48. Add the incident's timeline to the owner-facing summary in the next status update (if wanted) with the exact numbers quoted here.
49. Review whether `niri.service` and `dms.service` need `ManagedOOMPreference=avoid` or a restore guard so oomd cannot kill the desktop repeatedly.
50. After the fixes: rerun a synthetic incident drill and compare recovery time against the 40 minutes this one took; record the result in a follow-up report.

## g) QUESTIONS FOR THE OWNER (cannot be answered from evidence or logs)

1. **What was the command running in the SSH session from 192.168.1.22 (`session-20792`, pts/6) at about 19:27:07 CET?** The census keeps no argv; do you remember the terminal/script, and is 192.168.1.22 one of your machines?
2. **What should a future breach do when `MemAvailable` hits the floor with swap exhausted: auto-reboot (fast recovery, risk to in-flight state), kill the largest unprotected cgroup (keeps the box alive, may kill an agent's work), or both (kill first, reboot only if the floor holds)?** And which cgroups/processes must stay protected: the interactive desktop (niri/dms), or only infrastructure?
3. **May interactive SSH/crush sessions be capped with a memory budget (for example `MemoryHigh` 32-48 GB, `MemoryMax` 64 GB per session scope), accepting that a legitimate heavy `nix eval` would have to run in its own bounded transient unit instead?**

## Harvest log

- §f is deliberately NOT harvested into `TODO_LIST.md` or `docs/todo/` in this session: the owner asked for this report only, most fixes wait on the rulings of questions 2 and 3, and shared queue-file edits need a daemon-pause lease; harvest after the ruling.
- The only file written outside this report's evidence directory was `docs/status/2026-12-20_21-13_resource-exhaustion-19-27-to-20-11-runaway-bash-130gb-in-ssh-session-20792-swap-exhausted-all-recovery-levers-inert-manual-power-button-full-status-self-review.md` (this file).

## Addendum 2026-12-20 22:37 CET — the fixes are in tree (deploy pending)

Owner ruling after this report: "do!" with the objection that lowering the user-hierarchy ceiling to 48/64 GB "could backfire aka block valid work". Discovery while implementing: `user-1000.slice` ALREADY carries `MemoryHigh = "80G"`, `MemoryMax = "90G"`, `MemorySwapMax = "48G"` in `platforms/nixos/system/boot.nix` and live in `/sys/fs/cgroup/user.slice/user-1000.slice/` (85899345920, 96636764160, 51539607552 bytes). The incident's hog sat just under them (session scope 86-86.8 GB RAM; swap up to the slice's 48G cap + system swap's rest). Those ceilings were NOT lowered; the fix acts at the emergency instead.

In tree (daemon auto-commits; NOT deployed):

- `modules/nixos/services/memory-emergency-guard.nix`: new `memoryKill` options (`enable`, `minTargetGiB` 8, `minIntervalSeconds` 60, `protectUnits`, `reboot.enable` / `afterSeconds` 120 / `swapFreePercent` 2). On a memory-zone trip (zones 1-5, never zone 6) the guard scans leaf unit cgroups under `/sys/fs/cgroup` (`memory.current` + `memory.swap.current`), skips slices, `user@*.service` and `protectUnits`, and SIGKILLs the largest through `systemctl kill --kill-who=all --signal=SIGKILL <unit>`; logs unit/cgroup/bytes (argv never read); state `memory-kills.count` + `last-memory-kill` (+ attempt throttle); metrics `memory_emergency_guard_memory_kills_total`, `_last_memory_kill_timestamp_seconds`, `_swap_free_percent`. If `MemAvailable` stays below the 5% floor AND swap free <= 2% for 120 s continuously, it logs `MEMORY EMERGENCY REBOOT` and runs `systemctl reboot --force`; the clock is `memory-reboot-since` and is cleared on recovery. Test seams: `CGROUP_MEM_SRC`, `MEMORY_KILL_DRY_RUN_FILE`, `MEMORY_REBOOT_DRY_RUN_FILE`. The action-taken wording is no longer "observe-only mode" when memoryKill is on.
- `platforms/nixos/system/configuration.nix`: evo-x2 enables `memoryKill.enable = true` and `memoryKill.reboot.enable = true`.
- `platforms/nixos/desktop/quickshell.nix` and `modules/nixos/desktop/niri-config.nix`: `ManagedOOMPreference = "omit"` on `dms.service` and `niri.service`, so oomd prefers other units (the incident's 134 unit kills included niri twice, 53 processes at 19:42:17, and dms five times).
- `tests/test-memory-emergency-guard.nix`: scenarios 10 (a fixture cgroup tree with protected sshd 85 GiB, slice parents, an eligible 10 GiB session scope and a 14 GiB dummy `memory-hog-fixture.service`; the real guard must SIGKILL the dummy via real systemd and never the protected unit) and 11 (zone-1 fixture with `SwapFree: 0 kB`: reboot clock starts, fires after 2 s into the dry-run file, and is cancelled by a healthy run). `flake/parts/checks/selftests.nix` host-shape pins updated for the two new baked lines; `scripts/guard-sim.sh` passes the new env seams (no real cgroup scan / reboot in the sim).
- `docs/services/memory-emergency-guard.md`: new section "Memory kill + last-resort reboot (2026-12-20 incident)".

Verification run this session: `checks.x86_64-linux.memory-emergency-guard` VM test rc 0 (all scenarios incl. 10 and 11); `checks.x86_64-linux.memory-emergency-guard-host-shape-build` rc 0 (shellcheck + new host-shape pins); `guard-trip-persist-selftest` and `guard-reader-shape-selftest` rc 0; `guard-sim` scenarios 14/14 and `guard-sim --units host` 4/4; local namespaced dry-run harness proved selection (14 GiB hog chosen over protected 85 GiB sshd / 10 GiB scope), metrics, reboot start/fire/cancel; `nix eval` of evo-x2's guard ExecStart rc 0; evo-x2 toplevel eval was still running at authoring (background job).

Still pending: deploy (the pressure/guard-trip gates may refuse until the box is quiescent), `docs/status/README.md` digest entry, §f harvest into `docs/todo/` + AGENTS.md lesson, census argv0/cgroup instrumentation, incident bundle on floor breach, phone/SiGNoz alert for `MemAvailable + SwapFree=0`, and owner answer to question 1 (the 130 GB bash's command; 192.168.1.22/`pts/6`). The default answer to question 2 is now implemented (kill first; reboot on persistent floor+swap exhaustion); question 3's hierarchy cap was NOT applied because the existing 80G/90G/48G caps were live and lowering them was the owner's stated backfire risk.
