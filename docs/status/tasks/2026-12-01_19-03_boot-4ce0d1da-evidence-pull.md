# Boot evidence pull: id8 4ce0d1da (full: 4ce0d1da7b4346438d5737681fb54f0f)

Pulled 2026-12-01 19:03 UTC by scripts/boot-evidence-pull.sh (canonical sections; parameterizes the freeze-27/28 bespoke pulls).
Boot window: 2026-12-01 03:46:24 -> 2026-12-01 03:53:31 (journalctl --list-boots).
Pre-vacuum gate: this file is the docs/status evidence for boot id8 4ce0d1da — commit it, then re-run scripts/pre-vacuum-evidence-gate.sh.

## Boot boundary (first 3 / last 12 lines — crash-vs-clean-shutdown discriminator)

### First 3 lines

```
Dec 01 03:46:24 evo-x2 kernel: Linux version 7.3.6 (nixbld@localhost) (gcc (GCC) 16.2.0, GNU ld (GNU Binutils) 2.46) #1-NixOS SMP PREEMPT_DYNAMIC @1795419864
Dec 01 03:46:24 evo-x2 kernel: Command line: initrd=\EFI\nixos\qf7inwllv5hwcph3gf3kbfx34qza0bmg-initrd-linux-7.3.6-initrd.efi init=/nix/store/q0g8bhvcj9jfzx8di472p66kbxgajwym-nixos-system-evo-x2-26.11.20261124.58d0d3e/init iommu.passthrough=0 crash_kexec_post_notifiers tpm.disabled=1 amdgpu.lockup_timeout=30000 amdgpu.gpu_recovery=1 amd_pstate=active amdgpu.ttm.pages_limit=31457280 amd_iommu=on module_blacklist=serial8250 nvme_core.default_ps_max_latency_us=0 console=tty2 console=tty1 delayacct root=fstab loglevel=7 lsm=landlock,yama,bpf crashkernel=512M nmi_watchdog=panic softlockup_panic=1
Dec 01 03:46:24 evo-x2 kernel: x86/split lock detection: #DB: warning on user-space bus_locks
```

### Last 12 lines

```
Dec 01 03:53:31 evo-x2 systemd[1]: Unmounting /home/lars/tmp...
Dec 01 03:53:31 evo-x2 systemd[1]: Unmounting /mnt/btrfs-root...
Dec 01 03:53:31 evo-x2 systemd[1]: Unmounting /run/keys...
Dec 01 03:53:31 evo-x2 systemd[1]: Unmounting /run/secrets.d...
Dec 01 03:53:31 evo-x2 systemd[1]: Unmounting /run/wrappers...
Dec 01 03:53:31 evo-x2 systemd[1]: Unmounting /tmp...
Dec 01 03:53:31 evo-x2 systemd[1]: Stopping Flush Journal to Persistent Storage...
Dec 01 03:53:31 evo-x2 systemd[1]: systemd-timesyncd.service: Deactivated successfully.
Dec 01 03:53:31 evo-x2 systemd[1]: Stopped Network Time Synchronization.
Dec 01 03:53:31 evo-x2 systemd[1]: systemd-timesyncd.service: Consumed 45ms CPU time over 7min 2.666s wall clock time, 4M memory peak, 532K read from disk, 1K incoming IP traffic, 5.1K outgoing IP traffic.
Dec 01 03:53:31 evo-x2 systemd[1]: systemd-random-seed.service: Deactivated successfully.
Dec 01 03:53:31 evo-x2 systemd[1]: Stopped Load/Save OS Random Seed.
```

## Census

- oom-lines: 0
- oom kill-pass join: 0 killed process(es) — 0 memcg-attested, 0 unit-joined, 0 unresolved
- guard-lines (memory-emergency-guard): 14
- thermal-THROTTLE-lines: 1
- kernel panic/BUG/oops lines: 0 (real kernel crash signatures only: Oops:, Kernel panic, kernel BUG, BUG:, general protection fault, unable to handle kernel paging request; command-line echoes and [drm] lines are not counted)

## Kernel OOM lines (all)

```
```

## OOM kill-pass join — memcg per killed process (kernel-attested or systemd unit-join, never inferred)

```
```

## memory-emergency-guard lines (all)

```
Dec 01 03:48:24 evo-x2 memory-emergency-guard-check[38199]: MEMORY EMERGENCY IO-RESUME: SIGCONTinued 0 paused driver process group(s) — hard cap 3600s reached (calm or not)
Dec 01 03:48:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 03:48:57 evo-x2 memory-emergency-guard-check[54056]: MEMORY EMERGENCY IO-TOP (trip #13976, zone 6, 3s sample): system.slice @207MB/s [slice], system.slice/crm-server.service @85MB/s [pattern], system.slice/dnsblockd.service @59MB/s [no pattern], system.slice/project-discovery-daemon.service @32MB/s [no pattern], system.slice/system-paperless.slice @14MB/s [slice], system.slice/system-paperless.slice/paperless-task-queue.service @14MB/s [no pattern]
Dec 01 03:48:57 evo-x2 memory-emergency-guard-check[54056]: MEMORY EMERGENCY IO-PAUSE (trip #13976, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (matching cgroups held no live headless process to signal: 1 pid(s) listed, 0 not in the process map, 1 distinct process group(s) passed the dedup, 0 cgroup.procs unreadable, 0 pausable; movers: system.slice @207MB/s [slice], system.slice/crm-server.service @85MB/s [pattern], system.slice/dnsblockd.service @59MB/s [no pattern], system.slice/project-discovery-daemon.service @32MB/s [no pattern], system.slice/system-paperless.slice @14MB/s [slice], system.slice/system-paperless.slice/paperless-task-queue.service @14MB/s [no pattern])
Dec 01 03:48:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 03:48:57 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.023s CPU time over 3.744s wall clock time, 17.6M memory peak, 20K read from disk, 224K written to disk.
Dec 01 03:49:24 evo-x2 memory-emergency-guard-check[69214]: MEMORY EMERGENCY still active (I/O PSI some avg60=52.95% sustained (max disk busy 100.0%, MemAvailable=71.1% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 01 03:49:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 03:49:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 03:50:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 03:50:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 03:51:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 03:51:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 03:51:55 evo-x2 systemd[1]: memory-emergency-guard.timer: Deactivated successfully.
```

## THERMAL THROTTLE lines

```
Dec 01 03:48:04 evo-x2 thermal-pstate-guard-check[33150]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
```

## Kernel panic/BUG/oops lines

```
```

## pstore (EFI) crash dump and kdump capture line (read from the next boot)

systemd-pstore.service archives the EFI pstore dump of a panic at the start of the boot AFTER the crash, so this section reads the NEXT boot, not this one. With a crash image loaded the surviving dump is often the log of the CAPTURE kernel (512 MiB kernel: "N pages RAM" below 2000000), not of the main kernel: the token says whose log it is (decoded by scripts/lib/pstore-records.sh).
Records: journalctl -b <next boot> -o json SYSLOG_IDENTIFIER=systemd-pstore, the validated unprivileged selector (on systemd 262 _SYSTEMD_UNIT=systemd-pstore.service and _COMM=systemd-pstore match nothing; /var/lib/systemd/pstore and /var/crash are root-only).
kdump: the journal of the 10 min after the cut, matched on the two lines kdump-save.service prints ("kdump-save: wrote /var/crash/" = saved, "kdump-save: vmcore-dmesg FAILED" = failed; modules/nixos/services/_kdump-capture-units.nix).
An empty read is never evidence: records=0 means "that boot archived no dump", never "no crash".
Next boot: d9dee340a4a849fb871347b9c612b872
token=none
kernel=none
basis=none
records=0
lines=0
pages_ram=
max_uptime_s=0
min_kb=
deadlocked=0
panic_lines=0
kinds=none
epochs=unknown
bytes=0
part_range=0..0
gaps=
journal_entries=0
archive_hits=0
fetch=ok

Records (0; dump order, highest part first: Part1 holds the newest lines):

```
```

kdump: capture UNKNOWN: no kdump-save journal line in the 10 min after the cut and no pstore dump was archived by the next boot (token=none). Expected after a clean shutdown or a cut that took no panic path; when the ledger calls this boot a crash, read /var/crash and /var/lib/systemd/pstore as root before concluding nothing was captured.

## Remote log tail — ClickHouse death window (signoz_logs.distributed_logs_v2)

Death window per M22: [journal cut -> next boot], epoch-ns UTC. At a watchdog death the local journal loses its final ~30-90s to flush lag; when the OTel->ClickHouse pipeline is alive the remote tail is FRESHER than the journal cut (#36: newest row 5s before the cut), and when the collector died pre-death the pipeline is silently DARK (#37: 4h19m outage).
Window: 1796093611000000000 -> 1796093656000000000 epoch-ns UTC (2026-12-01 02:53:31 -> 2026-12-01 02:54:16 UTC)
Control window (positive control, 2026-11-26): 1796093011000000000 -> 1796093611000000000 epoch-ns UTC (2026-12-01 02:43:31 -> 2026-12-01 02:53:31 UTC), the 600 s before the cut; the verdict below rests on BOTH windows, so 0 rows after the cut alone are never read as a dead pipeline.
Verdict: alive-behind. The pipeline was alive BEFORE the journal cut: the control window (the 600 s before the cut) holds 6 row(s), newest 1796093479000000000 = 2026-12-01 02:51:19 UTC, 132 s before the cut. The death window holds 0 rows because the remote tail is BEHIND the journal cut, so the empty window is NOT evidence of a dead pipeline (until 2026-11-26 this state was reported as a dark pipeline). ClickHouse holds nothing newer than the cut: the final flush gap of the journal is NOT covered by the remote tail for this boot.

```
```
