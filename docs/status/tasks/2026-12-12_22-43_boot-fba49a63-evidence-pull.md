# Boot evidence pull: id8 fba49a63 (full: fba49a630a464f029f8017ca68e780f3)

Pulled 2026-12-12 22:43 UTC by scripts/boot-evidence-pull.sh (canonical sections; parameterizes the freeze-27/28 bespoke pulls).
Boot window: 2026-12-12 06:51:58 -> 2026-12-12 22:02:22 (journalctl --list-boots).
Pre-vacuum gate: this file is the docs/status evidence for boot id8 fba49a63 — commit it, then re-run scripts/pre-vacuum-evidence-gate.sh.

## Boot boundary (first 3 / last 12 lines — crash-vs-clean-shutdown discriminator)

### First 3 lines

```
Dec 12 06:51:58 evo-x2 kernel: Linux version 7.3.8 (nixbld@localhost) (gcc (GCC) 16.2.0, GNU ld (GNU Binutils) 2.46) #1-NixOS SMP PREEMPT_DYNAMIC @1796516357
Dec 12 06:51:58 evo-x2 kernel: Command line: initrd=\EFI\nixos\y5gnr4y4v7xh7pg5vyj3z596fyj7w9jq-initrd-linux-7.3.8-initrd.efi init=/nix/store/brsqjbad8016a1jpyfwvnvwpkgfhr3zl-nixos-system-evo-x2-27.05.20261206.f13cc22/init iommu.passthrough=0 crash_kexec_post_notifiers tpm.disabled=1 amdgpu.lockup_timeout=30000 amdgpu.gpu_recovery=1 amd_pstate=active amdgpu.ttm.pages_limit=31457280 amd_iommu=on module_blacklist=serial8250 nvme_core.default_ps_max_latency_us=0 console=tty2 console=tty1 delayacct root=fstab splash loglevel=7 lsm=landlock,yama,bpf crashkernel=512M nmi_watchdog=panic softlockup_panic=1
Dec 12 06:51:58 evo-x2 kernel: x86/split lock detection: #DB: warning on user-space bus_locks
```

### Last 12 lines

```
Dec 12 22:02:22 evo-x2 firewall-stop[2901054]: Warning: never matched protocol: ah. use extension match instead.
Dec 12 22:02:22 evo-x2 systemd[1]: Unmounting /run/secrets.d...
Dec 12 22:02:22 evo-x2 systemd[1]: Unmounting /run/wrappers...
Dec 12 22:02:22 evo-x2 systemd[1]: Unmounting /tmp...
Dec 12 22:02:22 evo-x2 systemd[1]: Stopping Flush Journal to Persistent Storage...
Dec 12 22:02:22 evo-x2 systemd[1]: systemd-random-seed.service: Deactivated successfully.
Dec 12 22:02:22 evo-x2 systemd[1]: Stopped Load/Save OS Random Seed.
Dec 12 22:02:22 evo-x2 umount[2901058]: umount: /tmp: target is busy.
Dec 12 22:02:22 evo-x2 systemd[1]: home-lars-.cache-doc.mount: Deactivated successfully.
Dec 12 22:02:22 evo-x2 systemd[1]: Unmounted /home/lars/.cache/doc.
Dec 12 22:02:22 evo-x2 systemd[1]: run-keys.mount: Deactivated successfully.
Dec 12 22:02:22 evo-x2 systemd[1]: Unmounted /run/keys.
```

## Census

- oom-lines: 0
- oom kill-pass join: 0 killed process(es) — 0 memcg-attested, 0 unit-joined, 0 unresolved
- guard-lines (memory-emergency-guard): 2103
- thermal-THROTTLE-lines: 19
- kernel panic/BUG/oops lines: 0 (real kernel crash signatures only: Oops:, Kernel panic, kernel BUG, BUG:, general protection fault, unable to handle kernel paging request; command-line echoes and [drm] lines are not counted)

## Kernel OOM lines (all)

```
```

## OOM kill-pass join — memcg per killed process (kernel-attested or systemd unit-join, never inferred)

```
```

## memory-emergency-guard lines (all)

```
Dec 12 06:52:06 evo-x2 post-crash-calm-gate[1663]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Dec 12 06:53:56 evo-x2 memory-emergency-guard-check[22063]: MEMORY EMERGENCY io escalation: 3 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 12 06:54:00 evo-x2 memory-emergency-guard-check[22063]: MEMORY EMERGENCY IO-TOP (trip #16013, zone 6, 3s sample): system.slice @357MB/s [slice], system.slice/monitor365-server.service @97MB/s [pattern], system.slice/run-p23746-i107048.service @71MB/s [no pattern], system.slice/btrfs-rescue-snapshot.service @41MB/s [no pattern], system.slice/cv-server.service @27MB/s [no pattern], system.slice/clickhouse.service @16MB/s [no pattern]
Dec 12 06:54:00 evo-x2 memory-emergency-guard-check[22063]: MEMORY EMERGENCY IO-PAUSE (trip #16013, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1797052438), no action this cycle — pressure persists under an already-paused tree (matching cgroups held no live headless process to signal: 1 pid(s) listed, 0 not in the process map, 1 distinct process group(s) passed the dedup, 0 cgroup.procs unreadable, 0 pausable; movers: system.slice @357MB/s [slice], system.slice/monitor365-server.service @97MB/s [pattern], system.slice/run-p23746-i107048.service @71MB/s [no pattern], system.slice/btrfs-rescue-snapshot.service @41MB/s [no pattern], system.slice/cv-server.service @27MB/s [no pattern], system.slice/clickhouse.service @16MB/s [no pattern])
Dec 12 06:54:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 06:54:27 evo-x2 memory-emergency-guard-check[33366]: MEMORY EMERGENCY still active (I/O PSI some avg60=47.29% sustained (max disk busy 99.8%, MemAvailable=74.5% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 12 06:54:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 06:54:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 06:55:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 06:56:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 06:56:21 evo-x2 post-crash-calm-gate[52643]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 06:56:30 evo-x2 memory-emergency-guard-check[53226]: MEMORY EMERGENCY io drained (io PSI some avg60=39.71% < 40%) — churn units re-armed (re-arm #879)
Dec 12 06:56:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 06:56:36 evo-x2 post-crash-calm-gate[61500]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 06:56:51 evo-x2 post-crash-calm-gate[62232]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 06:57:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 06:57:06 evo-x2 post-crash-calm-gate[66421]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Dec 12 06:57:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 06:58:00 evo-x2 memory-emergency-guard-check[76592]: MEMORY EMERGENCY io escalation: 4 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 12 06:58:04 evo-x2 memory-emergency-guard-check[76592]: MEMORY EMERGENCY IO-TOP (trip #16014, zone 6, 3s sample): system.slice @50MB/s [slice], system.slice/media-atlas.service @36MB/s [no pattern], system.slice/clickhouse.service @8MB/s [no pattern], system.slice/projects-management-automation.service @3MB/s [no pattern], system.slice/systemd-journald.service @1MB/s [no pattern], system.slice/backup-health-metrics.service @0MB/s [no pattern]
Dec 12 06:58:04 evo-x2 memory-emergency-guard-check[76592]: MEMORY EMERGENCY IO-PAUSE (trip #16014, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1797052438), no action this cycle — pressure persists under an already-paused tree (no pattern covers any driver; movers: system.slice @50MB/s [slice], system.slice/media-atlas.service @36MB/s [no pattern], system.slice/clickhouse.service @8MB/s [no pattern], system.slice/projects-management-automation.service @3MB/s [no pattern], system.slice/systemd-journald.service @1MB/s [no pattern], system.slice/backup-health-metrics.service @0MB/s [no pattern])
Dec 12 06:58:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 06:58:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 06:58:51 evo-x2 post-crash-calm-gate[95086]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Dec 12 06:59:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 06:59:06 evo-x2 post-crash-calm-gate[103790]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Dec 12 06:59:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 06:59:51 evo-x2 post-crash-calm-gate[109779]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Dec 12 07:00:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:00:06 evo-x2 post-crash-calm-gate[113636]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 07:00:21 evo-x2 post-crash-calm-gate[116135]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 07:00:33 evo-x2 memory-emergency-guard-check[119310]: MEMORY EMERGENCY io drained (io PSI some avg60=35.85% < 40%) — churn units re-armed (re-arm #880)
Dec 12 07:00:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:00:36 evo-x2 post-crash-calm-gate[128125]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 07:00:51 evo-x2 post-crash-calm-gate[129685]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 07:01:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:01:34 evo-x2 memory-emergency-guard-check[136592]: MEMORY EMERGENCY io escalation: 5 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 12 07:01:36 evo-x2 post-crash-calm-gate[143448]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Dec 12 07:01:37 evo-x2 memory-emergency-guard-check[136592]: MEMORY EMERGENCY IO-TOP (trip #16015, zone 6, 3s sample): system.slice @59MB/s [slice], system.slice/media-atlas.service @58MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern], system.slice/projects-management-automation.service @0MB/s [no pattern], system.slice/storage-collector.service @0MB/s [no pattern]
Dec 12 07:01:37 evo-x2 memory-emergency-guard-check[136592]: MEMORY EMERGENCY IO-PAUSE (trip #16015, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1797052438), no action this cycle — pressure persists under an already-paused tree (no pattern covers any driver; movers: system.slice @59MB/s [slice], system.slice/media-atlas.service @58MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern], system.slice/projects-management-automation.service @0MB/s [no pattern], system.slice/storage-collector.service @0MB/s [no pattern])
Dec 12 07:01:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:01:37 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.024s CPU time over 3.424s wall clock time, 19.2M memory peak, 1.9M written to disk.
Dec 12 07:01:51 evo-x2 post-crash-calm-gate[148940]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Dec 12 07:01:56 evo-x2 btrbk-admission[149529]: REFUSE: btrbk-pool — memory-emergency-guard tripped 0 min ago (window 60 min).
Dec 12 07:01:56 evo-x2 btrbk-admission[149528]: REFUSE: btrbk-root — memory-emergency-guard tripped 0 min ago (window 60 min).
Dec 12 07:01:56 evo-x2 btrbk-admission[149537]: REFUSE: btrbk-projects — memory-emergency-guard tripped 0 min ago (window 60 min).
Dec 12 07:02:04 evo-x2 memory-emergency-guard-check[150447]: GUARD CHURN-REARM HELD: io PSI some avg60=31.28% is under the 40% bar but the churn units were stopped 30s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 12 07:02:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:02:06 evo-x2 post-crash-calm-gate[154163]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Dec 12 07:02:34 evo-x2 memory-emergency-guard-check[158645]: GUARD CHURN-REARM HELD: io PSI some avg60=32.55% is under the 40% bar but the churn units were stopped 60s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 12 07:02:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:02:36 evo-x2 post-crash-calm-gate[163917]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Dec 12 07:02:51 evo-x2 post-crash-calm-gate[164947]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Dec 12 07:03:05 evo-x2 memory-emergency-guard-check[165475]: GUARD CHURN-REARM HELD: io PSI some avg60=32.98% is under the 40% bar but the churn units were stopped 91s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 12 07:03:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:03:06 evo-x2 post-crash-calm-gate[168389]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Dec 12 07:03:36 evo-x2 memory-emergency-guard-check[170967]: GUARD CHURN-REARM HELD: io PSI some avg60=39.53% is under the 40% bar but the churn units were stopped 122s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 12 07:03:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:04:06 evo-x2 memory-emergency-guard-check[183386]: MEMORY EMERGENCY io escalation: 6 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 12 07:04:09 evo-x2 memory-emergency-guard-check[183386]: MEMORY EMERGENCY IO-TOP (trip #16016, zone 6, 3s sample): user.slice/user-975.slice/user@975.service @46MB/s [no pattern], user.slice/user-975.slice @46MB/s [slice], user.slice @46MB/s [slice], system.slice @14MB/s [slice], system.slice/media-atlas.service @8MB/s [no pattern], system.slice/clickhouse.service @4MB/s [no pattern]
Dec 12 07:04:09 evo-x2 memory-emergency-guard-check[183386]: MEMORY EMERGENCY IO-PAUSE (trip #16016, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1797052438), no action this cycle — pressure persists under an already-paused tree (no pattern covers any driver; movers: user.slice/user-975.slice/user@975.service @46MB/s [no pattern], user.slice/user-975.slice @46MB/s [slice], user.slice @46MB/s [slice], system.slice @14MB/s [slice], system.slice/media-atlas.service @8MB/s [no pattern], system.slice/clickhouse.service @4MB/s [no pattern])
Dec 12 07:04:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:04:09 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.111s CPU time over 3.488s wall clock time, 19M memory peak, 280K written to disk.
Dec 12 07:04:36 evo-x2 memory-emergency-guard-check[200375]: MEMORY EMERGENCY io drained (io PSI some avg60=39.23% < 40%) — churn units re-armed (re-arm #881)
Dec 12 07:04:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:04:36 evo-x2 post-crash-calm-gate[201236]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Dec 12 07:04:51 evo-x2 post-crash-calm-gate[209252]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Dec 12 07:05:06 evo-x2 post-crash-calm-gate[209965]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Dec 12 07:05:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:05:36 evo-x2 post-crash-calm-gate[214731]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Dec 12 07:05:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:05:51 evo-x2 post-crash-calm-gate[218364]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Dec 12 07:06:06 evo-x2 post-crash-calm-gate[218764]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 07:06:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:06:21 evo-x2 post-crash-calm-gate[222433]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 07:06:36 evo-x2 post-crash-calm-gate[226749]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 07:06:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:06:51 evo-x2 post-crash-calm-gate[230661]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 07:07:06 evo-x2 post-crash-calm-gate[232194]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Dec 12 07:07:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:07:21 evo-x2 post-crash-calm-gate[237545]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Dec 12 07:07:36 evo-x2 post-crash-calm-gate[238145]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Dec 12 07:07:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:08:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:08:38 evo-x2 memory-emergency-guard-check[250940]: MEMORY EMERGENCY io escalation: 7 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 12 07:08:41 evo-x2 memory-emergency-guard-check[250940]: MEMORY EMERGENCY IO-TOP (trip #16017, zone 6, 3s sample): system.slice @64MB/s [slice], system.slice/llama-vlm-cap.service @31MB/s [pattern], system.slice/llama-vlm-e4b.service @30MB/s [no pattern], system.slice/clickhouse.service @2MB/s [no pattern], system.slice/gatus.service @0MB/s [no pattern], system.slice/crowdsec.service @0MB/s [no pattern]
Dec 12 07:08:41 evo-x2 memory-emergency-guard-check[250940]: MEMORY EMERGENCY IO-PAUSE (trip #16017, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1797052438), no action this cycle — pressure persists under an already-paused tree (matching cgroups held no live headless process to signal: 1 pid(s) listed, 0 not in the process map, 1 distinct process group(s) passed the dedup, 0 cgroup.procs unreadable, 0 pausable; movers: system.slice @64MB/s [slice], system.slice/llama-vlm-cap.service @31MB/s [pattern], system.slice/llama-vlm-e4b.service @30MB/s [no pattern], system.slice/clickhouse.service @2MB/s [no pattern], system.slice/gatus.service @0MB/s [no pattern], system.slice/crowdsec.service @0MB/s [no pattern])
Dec 12 07:08:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:09:08 evo-x2 memory-emergency-guard-check[265077]: MEMORY EMERGENCY still active (I/O PSI some avg60=44.56% sustained (max disk busy 97.0%, MemAvailable=61.8% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (31s < 150s, 119s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 12 07:09:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:09:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:09:51 evo-x2 post-crash-calm-gate[296125]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Dec 12 07:10:06 evo-x2 post-crash-calm-gate[304190]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Dec 12 07:10:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:10:21 evo-x2 post-crash-calm-gate[314527]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Dec 12 07:10:36 evo-x2 post-crash-calm-gate[325938]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Dec 12 07:10:39 evo-x2 memory-emergency-guard-check[327891]: GUARD CHURN-REARM HELD: io PSI some avg60=36.60% is under the 40% bar but the churn units were stopped 122s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 12 07:10:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:10:51 evo-x2 post-crash-calm-gate[337153]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 07:11:06 evo-x2 post-crash-calm-gate[344454]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 07:11:09 evo-x2 memory-emergency-guard-check[345914]: MEMORY EMERGENCY io drained (io PSI some avg60=34.74% < 40%) — churn units re-armed (re-arm #882)
Dec 12 07:11:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:11:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:11:51 evo-x2 post-crash-calm-gate[356623]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Dec 12 07:12:06 evo-x2 post-crash-calm-gate[357344]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Dec 12 07:12:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:12:21 evo-x2 post-crash-calm-gate[360612]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Dec 12 07:12:36 evo-x2 post-crash-calm-gate[364734]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Dec 12 07:12:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:12:51 evo-x2 post-crash-calm-gate[368060]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Dec 12 07:13:06 evo-x2 post-crash-calm-gate[368628]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Dec 12 07:13:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:13:21 evo-x2 post-crash-calm-gate[372334]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Dec 12 07:13:36 evo-x2 post-crash-calm-gate[372664]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Dec 12 07:13:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:13:51 evo-x2 post-crash-calm-gate[376270]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Dec 12 07:14:06 evo-x2 post-crash-calm-gate[381462]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Dec 12 07:14:16 evo-x2 memory-emergency-guard-check[381934]: MEMORY EMERGENCY IO-RESUME: SIGCONTinued 0 paused driver process group(s) — hard cap 3600s reached (calm or not)
Dec 12 07:14:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:14:21 evo-x2 post-crash-calm-gate[384770]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Dec 12 07:14:36 evo-x2 post-crash-calm-gate[389114]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Dec 12 07:14:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:14:51 evo-x2 post-crash-calm-gate[392503]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 6 min ago (window 60 min).
Dec 12 07:15:00 evo-x2 btrbk-admission[392817]: REFUSE: btrbk-root — memory-emergency-guard tripped 6 min ago (window 60 min).
Dec 12 07:15:06 evo-x2 post-crash-calm-gate[393287]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 6 min ago (window 60 min).
Dec 12 07:15:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:15:21 evo-x2 post-crash-calm-gate[396484]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 6 min ago (window 60 min).
Dec 12 07:15:36 evo-x2 post-crash-calm-gate[396938]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 6 min ago (window 60 min).
Dec 12 07:15:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:15:51 evo-x2 post-crash-calm-gate[400297]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Dec 12 07:16:06 evo-x2 post-crash-calm-gate[400714]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Dec 12 07:16:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:16:21 evo-x2 post-crash-calm-gate[403755]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Dec 12 07:16:36 evo-x2 post-crash-calm-gate[404150]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Dec 12 07:16:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:16:52 evo-x2 post-crash-calm-gate[411265]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 8 min ago (window 60 min).
Dec 12 07:17:07 evo-x2 post-crash-calm-gate[412287]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 8 min ago (window 60 min).
Dec 12 07:17:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:17:22 evo-x2 post-crash-calm-gate[416225]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 8 min ago (window 60 min).
Dec 12 07:17:37 evo-x2 post-crash-calm-gate[416900]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Dec 12 07:17:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:17:52 evo-x2 post-crash-calm-gate[421468]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Dec 12 07:18:07 evo-x2 post-crash-calm-gate[428273]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Dec 12 07:18:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:18:22 evo-x2 post-crash-calm-gate[432820]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Dec 12 07:18:37 evo-x2 post-crash-calm-gate[433850]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Dec 12 07:18:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:18:52 evo-x2 post-crash-calm-gate[443459]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Dec 12 07:19:07 evo-x2 post-crash-calm-gate[453248]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Dec 12 07:19:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:19:22 evo-x2 post-crash-calm-gate[461973]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Dec 12 07:19:37 evo-x2 post-crash-calm-gate[466057]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Dec 12 07:19:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:20:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:20:50 evo-x2 memory-emergency-guard-check[477704]: MEMORY EMERGENCY IO-TOP (trip #16018, zone 6, 3s sample): system.slice @178MB/s [slice], system.slice/forgejo-runner-evo\x2dx2.service @167MB/s [no pattern], system.slice/crowdsec.service @0MB/s [no pattern], system.slice/signoz.service @0MB/s [no pattern], system.slice/hermes.service @0MB/s [no pattern], user.slice/user-975.slice/user@975.service @0MB/s [no pattern]
Dec 12 07:20:50 evo-x2 memory-emergency-guard-check[477704]: MEMORY EMERGENCY IO-PAUSE (trip #16018, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (no pattern covers any driver; movers: system.slice @178MB/s [slice], system.slice/forgejo-runner-evo\x2dx2.service @167MB/s [no pattern], system.slice/crowdsec.service @0MB/s [no pattern], system.slice/signoz.service @0MB/s [no pattern], system.slice/hermes.service @0MB/s [no pattern], user.slice/user-975.slice/user@975.service @0MB/s [no pattern])
Dec 12 07:20:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:21:17 evo-x2 memory-emergency-guard-check[486738]: MEMORY EMERGENCY still active (I/O PSI some avg60=55.61% sustained (max disk busy 91.3%, MemAvailable=58.8% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 12 07:21:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:21:37 evo-x2 post-crash-calm-gate[493196]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Dec 12 07:21:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:22:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:22:22 evo-x2 post-crash-calm-gate[500439]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Dec 12 07:22:37 evo-x2 post-crash-calm-gate[500795]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Dec 12 07:22:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:22:52 evo-x2 post-crash-calm-gate[508883]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 07:23:07 evo-x2 post-crash-calm-gate[509558]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 07:23:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:23:22 evo-x2 post-crash-calm-gate[512893]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 07:23:37 evo-x2 post-crash-calm-gate[513198]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Dec 12 07:23:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:23:52 evo-x2 post-crash-calm-gate[516436]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Dec 12 07:24:07 evo-x2 post-crash-calm-gate[521330]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Dec 12 07:24:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:24:22 evo-x2 post-crash-calm-gate[524551]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Dec 12 07:24:37 evo-x2 post-crash-calm-gate[524874]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Dec 12 07:24:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:24:52 evo-x2 post-crash-calm-gate[531707]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Dec 12 07:25:01 evo-x2 btrbk-admission[532063]: REFUSE: btrbk-projects — memory-emergency-guard tripped 4 min ago (window 60 min).
Dec 12 07:25:07 evo-x2 post-crash-calm-gate[532358]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Dec 12 07:25:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:25:22 evo-x2 post-crash-calm-gate[535228]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Dec 12 07:25:37 evo-x2 post-crash-calm-gate[535660]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Dec 12 07:25:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:25:52 evo-x2 post-crash-calm-gate[538774]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Dec 12 07:26:07 evo-x2 post-crash-calm-gate[539203]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Dec 12 07:26:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:26:22 evo-x2 post-crash-calm-gate[542086]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Dec 12 07:26:37 evo-x2 post-crash-calm-gate[542407]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Dec 12 07:26:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:26:52 evo-x2 post-crash-calm-gate[549171]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 6 min ago (window 60 min).
Dec 12 07:27:07 evo-x2 post-crash-calm-gate[550389]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 6 min ago (window 60 min).
Dec 12 07:27:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:27:22 evo-x2 post-crash-calm-gate[554204]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 6 min ago (window 60 min).
Dec 12 07:27:37 evo-x2 post-crash-calm-gate[554778]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 6 min ago (window 60 min).
Dec 12 07:27:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:27:52 evo-x2 post-crash-calm-gate[557619]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Dec 12 07:28:07 evo-x2 post-crash-calm-gate[558188]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Dec 12 07:28:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:28:22 evo-x2 post-crash-calm-gate[561246]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Dec 12 07:28:37 evo-x2 post-crash-calm-gate[561566]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Dec 12 07:28:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:28:52 evo-x2 post-crash-calm-gate[568107]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 8 min ago (window 60 min).
Dec 12 07:29:07 evo-x2 post-crash-calm-gate[572701]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 8 min ago (window 60 min).
Dec 12 07:29:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:29:22 evo-x2 post-crash-calm-gate[575461]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 8 min ago (window 60 min).
Dec 12 07:29:37 evo-x2 post-crash-calm-gate[575863]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 8 min ago (window 60 min).
Dec 12 07:29:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:29:52 evo-x2 post-crash-calm-gate[578696]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Dec 12 07:30:07 evo-x2 post-crash-calm-gate[579323]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Dec 12 07:30:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:30:22 evo-x2 post-crash-calm-gate[582094]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Dec 12 07:30:37 evo-x2 post-crash-calm-gate[582416]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Dec 12 07:30:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:30:52 evo-x2 post-crash-calm-gate[588857]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Dec 12 07:31:07 evo-x2 post-crash-calm-gate[589295]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Dec 12 07:31:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:31:22 evo-x2 post-crash-calm-gate[591920]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Dec 12 07:31:37 evo-x2 post-crash-calm-gate[592343]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Dec 12 07:31:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:31:52 evo-x2 post-crash-calm-gate[595241]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Dec 12 07:32:07 evo-x2 post-crash-calm-gate[596058]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Dec 12 07:32:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:32:22 evo-x2 post-crash-calm-gate[598661]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Dec 12 07:32:37 evo-x2 post-crash-calm-gate[599049]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Dec 12 07:32:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:32:52 evo-x2 post-crash-calm-gate[605299]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 12 min ago (window 60 min).
Dec 12 07:33:07 evo-x2 post-crash-calm-gate[605896]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 12 min ago (window 60 min).
Dec 12 07:33:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:33:22 evo-x2 post-crash-calm-gate[608857]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 12 min ago (window 60 min).
Dec 12 07:33:37 evo-x2 post-crash-calm-gate[609312]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 12 min ago (window 60 min).
Dec 12 07:33:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:33:52 evo-x2 post-crash-calm-gate[612091]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 13 min ago (window 60 min).
Dec 12 07:34:07 evo-x2 post-crash-calm-gate[616557]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 13 min ago (window 60 min).
Dec 12 07:34:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:34:22 evo-x2 post-crash-calm-gate[619275]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 13 min ago (window 60 min).
Dec 12 07:34:37 evo-x2 post-crash-calm-gate[619597]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 13 min ago (window 60 min).
Dec 12 07:34:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:34:52 evo-x2 post-crash-calm-gate[625634]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 14 min ago (window 60 min).
Dec 12 07:35:07 evo-x2 post-crash-calm-gate[626286]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 14 min ago (window 60 min).
Dec 12 07:35:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:35:22 evo-x2 post-crash-calm-gate[628543]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 14 min ago (window 60 min).
Dec 12 07:35:37 evo-x2 post-crash-calm-gate[628948]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 14 min ago (window 60 min).
Dec 12 07:35:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:35:52 evo-x2 post-crash-calm-gate[631453]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 15 min ago (window 60 min).
Dec 12 07:36:07 evo-x2 post-crash-calm-gate[631993]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 15 min ago (window 60 min).
Dec 12 07:36:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:36:22 evo-x2 post-crash-calm-gate[634281]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 15 min ago (window 60 min).
Dec 12 07:36:37 evo-x2 post-crash-calm-gate[634695]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 15 min ago (window 60 min).
Dec 12 07:36:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:36:52 evo-x2 post-crash-calm-gate[640603]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 16 min ago (window 60 min).
Dec 12 07:37:07 evo-x2 post-crash-calm-gate[641757]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 16 min ago (window 60 min).
Dec 12 07:37:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:37:23 evo-x2 post-crash-calm-gate[644979]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 16 min ago (window 60 min).
Dec 12 07:37:38 evo-x2 post-crash-calm-gate[645581]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 16 min ago (window 60 min).
Dec 12 07:37:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:37:53 evo-x2 post-crash-calm-gate[648191]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 17 min ago (window 60 min).
Dec 12 07:38:08 evo-x2 post-crash-calm-gate[648886]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 17 min ago (window 60 min).
Dec 12 07:38:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:38:23 evo-x2 post-crash-calm-gate[651476]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 17 min ago (window 60 min).
Dec 12 07:38:38 evo-x2 post-crash-calm-gate[651792]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 17 min ago (window 60 min).
Dec 12 07:38:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:38:53 evo-x2 post-crash-calm-gate[657818]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 18 min ago (window 60 min).
Dec 12 07:39:08 evo-x2 post-crash-calm-gate[662118]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 18 min ago (window 60 min).
Dec 12 07:39:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:39:23 evo-x2 post-crash-calm-gate[664604]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 18 min ago (window 60 min).
Dec 12 07:39:38 evo-x2 post-crash-calm-gate[665018]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 18 min ago (window 60 min).
Dec 12 07:39:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:39:53 evo-x2 post-crash-calm-gate[667533]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 19 min ago (window 60 min).
Dec 12 07:40:08 evo-x2 post-crash-calm-gate[668153]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 19 min ago (window 60 min).
Dec 12 07:40:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:40:23 evo-x2 post-crash-calm-gate[670614]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 19 min ago (window 60 min).
Dec 12 07:40:38 evo-x2 post-crash-calm-gate[670958]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 19 min ago (window 60 min).
Dec 12 07:40:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:40:53 evo-x2 post-crash-calm-gate[677091]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 20 min ago (window 60 min).
Dec 12 07:41:08 evo-x2 post-crash-calm-gate[677548]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 20 min ago (window 60 min).
Dec 12 07:41:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:41:23 evo-x2 post-crash-calm-gate[679972]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 20 min ago (window 60 min).
Dec 12 07:41:38 evo-x2 post-crash-calm-gate[680278]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 20 min ago (window 60 min).
Dec 12 07:41:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:41:53 evo-x2 post-crash-calm-gate[682910]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 21 min ago (window 60 min).
Dec 12 07:42:08 evo-x2 post-crash-calm-gate[683673]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 21 min ago (window 60 min).
Dec 12 07:42:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:42:23 evo-x2 post-crash-calm-gate[686230]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 21 min ago (window 60 min).
Dec 12 07:42:38 evo-x2 post-crash-calm-gate[686587]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 21 min ago (window 60 min).
Dec 12 07:42:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:42:53 evo-x2 post-crash-calm-gate[692737]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 22 min ago (window 60 min).
Dec 12 07:43:08 evo-x2 post-crash-calm-gate[693348]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 22 min ago (window 60 min).
Dec 12 07:43:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:43:23 evo-x2 post-crash-calm-gate[696214]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 22 min ago (window 60 min).
Dec 12 07:43:38 evo-x2 post-crash-calm-gate[696578]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 22 min ago (window 60 min).
Dec 12 07:43:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:43:53 evo-x2 post-crash-calm-gate[699291]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 23 min ago (window 60 min).
Dec 12 07:44:08 evo-x2 post-crash-calm-gate[703782]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 23 min ago (window 60 min).
Dec 12 07:44:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:44:23 evo-x2 post-crash-calm-gate[706351]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 23 min ago (window 60 min).
Dec 12 07:44:38 evo-x2 post-crash-calm-gate[706784]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 23 min ago (window 60 min).
Dec 12 07:44:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:44:53 evo-x2 post-crash-calm-gate[712925]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 24 min ago (window 60 min).
Dec 12 07:45:01 evo-x2 btrbk-admission[713249]: REFUSE: btrbk-pool — memory-emergency-guard tripped 24 min ago (window 60 min).
Dec 12 07:45:08 evo-x2 post-crash-calm-gate[713623]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 24 min ago (window 60 min).
Dec 12 07:45:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:45:23 evo-x2 post-crash-calm-gate[716246]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 24 min ago (window 60 min).
Dec 12 07:45:38 evo-x2 post-crash-calm-gate[716566]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 24 min ago (window 60 min).
Dec 12 07:45:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:45:53 evo-x2 post-crash-calm-gate[719292]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 25 min ago (window 60 min).
Dec 12 07:46:08 evo-x2 post-crash-calm-gate[719707]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 25 min ago (window 60 min).
Dec 12 07:46:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:46:23 evo-x2 post-crash-calm-gate[722435]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 25 min ago (window 60 min).
Dec 12 07:46:38 evo-x2 post-crash-calm-gate[722751]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 25 min ago (window 60 min).
Dec 12 07:46:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:46:53 evo-x2 post-crash-calm-gate[729829]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 26 min ago (window 60 min).
Dec 12 07:47:08 evo-x2 post-crash-calm-gate[731076]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 26 min ago (window 60 min).
Dec 12 07:47:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:47:23 evo-x2 post-crash-calm-gate[735042]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 26 min ago (window 60 min).
Dec 12 07:47:38 evo-x2 post-crash-calm-gate[735559]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 26 min ago (window 60 min).
Dec 12 07:47:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:47:53 evo-x2 post-crash-calm-gate[738827]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 27 min ago (window 60 min).
Dec 12 07:48:08 evo-x2 post-crash-calm-gate[739403]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 27 min ago (window 60 min).
Dec 12 07:48:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:48:23 evo-x2 post-crash-calm-gate[742997]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 27 min ago (window 60 min).
Dec 12 07:48:38 evo-x2 post-crash-calm-gate[743309]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 27 min ago (window 60 min).
Dec 12 07:48:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:48:53 evo-x2 post-crash-calm-gate[750612]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 28 min ago (window 60 min).
Dec 12 07:49:08 evo-x2 post-crash-calm-gate[755733]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 28 min ago (window 60 min).
Dec 12 07:49:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:49:23 evo-x2 post-crash-calm-gate[759119]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 28 min ago (window 60 min).
Dec 12 07:49:38 evo-x2 post-crash-calm-gate[759449]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 28 min ago (window 60 min).
Dec 12 07:49:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:49:53 evo-x2 post-crash-calm-gate[763064]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 29 min ago (window 60 min).
Dec 12 07:50:08 evo-x2 post-crash-calm-gate[763722]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 29 min ago (window 60 min).
Dec 12 07:50:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:50:23 evo-x2 post-crash-calm-gate[767131]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 29 min ago (window 60 min).
Dec 12 07:50:38 evo-x2 post-crash-calm-gate[767496]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 29 min ago (window 60 min).
Dec 12 07:50:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:50:53 evo-x2 post-crash-calm-gate[774934]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 30 min ago (window 60 min).
Dec 12 07:51:08 evo-x2 post-crash-calm-gate[775381]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 30 min ago (window 60 min).
Dec 12 07:51:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:51:23 evo-x2 post-crash-calm-gate[778825]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 30 min ago (window 60 min).
Dec 12 07:51:38 evo-x2 post-crash-calm-gate[779136]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 30 min ago (window 60 min).
Dec 12 07:51:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:51:53 evo-x2 post-crash-calm-gate[782776]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 31 min ago (window 60 min).
Dec 12 07:52:08 evo-x2 post-crash-calm-gate[783533]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 31 min ago (window 60 min).
Dec 12 07:52:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:52:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:53:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:53:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:54:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:54:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:55:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:55:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:56:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:56:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:57:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:57:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:58:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:58:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:59:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 07:59:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:00:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:00:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:01:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:01:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:02:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:02:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:03:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:03:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:04:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:04:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:05:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:05:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:06:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:06:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:07:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:07:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:08:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:08:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:09:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:09:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:10:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:10:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:11:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:11:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:12:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:12:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:13:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:13:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:14:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:14:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:15:01 evo-x2 btrbk-admission[1019210]: REFUSE: btrbk-root — memory-emergency-guard tripped 54 min ago (window 60 min).
Dec 12 08:15:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:15:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:16:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:16:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:17:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:17:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:18:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:18:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:19:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:19:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:20:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:20:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:21:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:21:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:22:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:22:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:23:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:23:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:24:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:24:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:25:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:25:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:26:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:26:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:27:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:27:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:28:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:28:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:29:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:29:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:30:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:30:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:31:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:31:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:32:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:32:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:33:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:33:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:34:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:34:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:35:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:35:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:36:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:36:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:37:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:37:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:38:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:38:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:39:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:39:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:40:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:40:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:41:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:41:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:42:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:42:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:43:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:43:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:44:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:44:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:45:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:45:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:46:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:46:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:47:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:47:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:48:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:48:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:49:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:49:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:50:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:50:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:51:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:51:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:52:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:52:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:53:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:53:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:54:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:54:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:55:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:55:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:56:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:56:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:57:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:57:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:58:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:58:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:59:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 08:59:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:00:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:00:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:01:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:01:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:02:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:02:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:03:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:03:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:04:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:04:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:05:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:05:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:06:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:06:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:07:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:07:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:08:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:08:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:09:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:09:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:10:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:10:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:11:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:11:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:12:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:12:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:13:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:13:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:14:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:14:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:15:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:15:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:16:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:16:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:17:31 evo-x2 memory-emergency-guard-check[1614826]: MEMORY EMERGENCY IO-TOP (trip #16019, zone 6, 3s sample): system.slice @31MB/s [slice], system.slice/systemd-journald.service @3MB/s [no pattern], system.slice/btrbk-root.service @2MB/s [no pattern], system.slice/caddy.service @0MB/s [no pattern], system.slice/hermes.service @0MB/s [no pattern], system.slice/parca.service @0MB/s [no pattern]
Dec 12 09:17:31 evo-x2 memory-emergency-guard-check[1614826]: MEMORY EMERGENCY IO-PAUSE (trip #16019, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (no pattern covers any driver; movers: system.slice @31MB/s [slice], system.slice/systemd-journald.service @3MB/s [no pattern], system.slice/btrbk-root.service @2MB/s [no pattern], system.slice/caddy.service @0MB/s [no pattern], system.slice/hermes.service @0MB/s [no pattern], system.slice/parca.service @0MB/s [no pattern])
Dec 12 09:17:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:17:58 evo-x2 memory-emergency-guard-check[1622045]: MEMORY EMERGENCY still active (I/O PSI some avg60=40.04% sustained (max disk busy 97.1%, MemAvailable=74.6% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 12 09:17:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:18:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:19:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:19:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:20:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:20:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:21:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:21:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:22:04 evo-x2 gatus[16934]: 2026/12/12 09:22:04 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 12 09:22:04 evo-x2 gatus[16934]: 2026/12/12 09:22:04 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 12 09:22:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:22:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:23:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:23:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:24:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:24:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:25:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:25:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:26:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:26:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:27:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:27:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:28:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:28:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:29:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:29:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:30:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:30:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:31:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:31:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:32:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:32:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:33:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:33:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:34:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:34:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:35:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:35:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:36:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:36:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:37:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:37:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:38:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:38:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:39:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:39:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:40:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:40:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:41:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:41:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:42:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:42:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:43:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:43:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:44:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:44:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:45:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:45:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:46:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:46:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:47:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:47:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:48:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:48:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:49:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:49:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:50:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:50:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:51:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:51:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:52:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:52:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:53:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:53:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:54:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:54:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:55:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:55:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:56:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:56:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:57:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:57:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:58:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:58:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:59:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 09:59:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:00:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:00:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:01:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:01:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:02:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:02:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:03:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:03:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:04:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:04:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:05:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:05:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:06:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:06:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:07:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:07:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:08:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:08:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:09:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:09:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:10:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:10:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:11:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:11:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:12:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:12:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:13:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:13:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:14:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:14:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:15:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:15:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:16:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:16:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:17:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:17:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:18:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:18:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:19:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:19:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:20:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:20:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:21:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:21:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:22:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:22:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:23:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:23:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:24:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:24:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:25:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:25:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:26:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:26:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:27:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:27:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:28:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:28:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:29:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:29:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:30:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:30:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:31:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:31:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:32:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:32:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:33:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:33:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:34:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:34:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:35:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:35:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:36:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:36:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:37:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:37:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:38:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:38:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:39:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:39:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:40:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:40:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:41:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:41:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:42:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:42:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:43:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:43:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:44:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:44:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:45:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:45:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:46:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:46:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:47:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:47:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:48:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:48:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:49:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:49:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:50:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:50:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:51:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:51:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:52:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:52:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:53:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:53:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:54:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:54:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:55:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:55:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:56:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:56:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:57:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:57:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:58:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:58:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:59:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 10:59:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:00:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:00:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:01:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:01:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:02:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:02:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:03:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:03:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:04:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:04:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:05:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:05:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:06:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:06:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:07:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:07:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:08:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:08:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:09:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:09:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:10:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:10:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:11:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:11:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:12:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:12:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:13:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:13:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:14:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:14:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:15:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:15:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:16:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:16:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:17:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:17:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:18:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:18:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:19:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:19:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:20:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:20:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:21:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:21:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:22:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:22:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:23:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:23:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:24:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:24:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:25:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:25:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:26:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:26:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:27:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:27:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:28:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:28:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:29:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:29:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:30:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:30:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:31:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:31:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:32:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:32:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:33:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:33:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:34:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:34:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:35:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:35:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:36:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:36:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:37:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:37:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:38:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:38:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:39:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:39:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:40:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:40:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:41:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:41:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:42:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:42:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:43:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:43:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:44:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:44:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:45:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:45:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:46:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:46:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:47:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:47:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:48:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:48:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:49:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:49:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:50:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:50:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:51:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:51:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:52:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:52:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:53:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:53:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:54:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:54:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:55:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:55:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:56:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:56:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:57:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:57:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:58:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:58:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:59:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 11:59:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:00:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:00:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:01:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:01:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:02:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:02:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:03:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:03:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:04:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:04:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:05:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:05:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:06:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:06:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:07:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:07:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:08:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:08:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:09:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:09:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:10:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:10:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:11:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:11:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:12:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:12:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:13:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:13:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:14:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:14:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:15:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:15:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:16:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:16:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:17:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:17:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:18:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:18:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:19:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:19:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:20:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:20:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:21:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:21:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:22:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:22:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:23:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:23:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:24:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:24:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:25:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:25:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:26:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:26:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:27:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:27:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:28:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:28:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:29:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:29:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:30:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:30:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:31:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:31:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:32:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:32:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:33:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:33:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:34:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:34:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:35:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:35:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:36:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:36:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:37:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:37:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:38:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:38:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:39:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:39:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:40:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:40:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:41:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:41:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:42:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:42:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:43:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:43:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:44:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:44:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:45:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:45:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:46:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:46:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:47:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:47:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:48:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:48:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:49:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:49:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:50:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:50:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:51:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:51:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:52:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:52:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:53:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:53:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:54:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:54:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:55:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:55:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:56:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:56:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:57:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:57:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:58:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:58:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:59:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 12:59:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:00:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:00:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:01:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:01:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:02:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:02:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:03:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:03:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:04:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:04:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:05:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:05:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:06:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:06:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:07:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:07:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:08:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:08:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:09:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:09:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:10:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:10:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:11:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:11:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:12:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:12:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:13:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:13:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:14:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:14:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:15:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:15:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:16:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:16:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:17:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:17:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:18:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:18:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:19:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:19:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:20:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:20:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:21:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:21:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:22:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:22:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:23:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:23:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:24:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:24:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:25:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:25:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:26:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:26:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:27:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:27:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:28:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:28:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:29:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:29:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:30:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:30:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:31:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:31:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:32:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:32:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:33:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:33:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:34:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:34:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:35:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:35:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:36:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:36:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:37:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:37:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:38:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:38:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:39:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:39:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:40:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:40:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:41:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:41:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:42:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:42:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:43:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:43:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:44:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:44:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:45:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:45:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:46:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:46:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:47:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:47:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:48:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:48:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:49:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:49:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:50:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:50:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:51:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:51:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:52:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:52:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:53:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:53:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:54:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:54:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:55:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:55:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:56:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:56:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:57:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:57:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:58:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:58:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:59:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 13:59:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:00:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:00:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:01:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:01:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:02:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:02:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:03:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:03:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:04:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:04:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:05:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:05:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:06:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:06:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:07:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:07:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:08:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:08:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:09:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:09:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:10:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:10:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:11:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:11:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:12:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:12:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:13:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:13:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:14:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:14:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:15:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:15:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:16:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:16:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:17:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:17:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:18:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:18:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:19:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:20:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:20:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:21:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:21:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:22:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:22:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:23:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:23:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:24:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:24:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:25:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:25:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:26:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:26:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:27:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:27:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:28:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:28:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:29:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:29:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:30:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:30:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:31:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:31:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:32:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:32:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:33:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:33:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:34:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:34:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:35:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:35:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:36:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:36:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:37:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:37:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:38:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:38:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:39:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:39:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:40:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:40:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:41:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:41:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:42:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:42:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:43:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:43:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:44:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:44:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:45:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:45:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:46:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:46:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:47:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:47:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:48:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:48:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:49:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:49:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:50:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:50:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:51:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:51:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:52:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:52:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:53:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:53:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:54:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:54:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:55:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:55:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:56:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:56:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:57:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:57:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:58:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:58:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:59:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 14:59:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:00:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:00:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:01:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:01:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:02:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:02:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:03:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:03:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:04:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:04:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:05:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:05:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:06:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:06:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:07:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:07:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:08:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:08:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:09:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:09:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:10:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:10:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:11:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:11:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:12:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:12:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:13:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:13:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:14:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:14:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:15:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:15:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:16:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:16:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:17:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:17:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:18:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:18:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:19:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:19:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:20:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:20:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:21:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:21:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:22:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:22:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:23:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:23:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:24:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:24:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:25:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:25:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:26:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:26:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:27:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:27:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:28:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:28:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:29:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:29:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:30:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:30:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:31:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:31:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:32:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:32:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:33:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:33:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:34:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:34:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:35:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:35:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:36:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:36:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:37:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:37:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:38:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:38:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:39:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:39:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:40:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:40:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:41:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:41:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:42:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:42:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:43:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:43:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:44:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:44:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:45:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:45:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:46:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:46:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:47:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:47:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:48:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:48:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:49:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:49:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:50:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:50:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:51:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:51:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:52:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:52:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:53:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:53:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:54:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:54:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:55:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:55:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:56:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:56:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:57:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:57:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:58:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:58:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:59:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 15:59:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:00:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:00:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:01:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:01:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:02:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:02:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:03:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:03:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:04:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:04:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:05:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:05:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:06:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:06:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:07:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:07:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:08:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:08:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:09:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:09:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:10:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:10:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:11:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:11:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:12:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:12:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:13:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:13:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:14:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:14:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:15:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:15:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:16:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:16:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:17:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:17:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:18:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:18:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:19:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:19:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:20:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:20:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:21:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:21:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:22:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:22:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:23:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:23:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:24:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:24:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:25:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:25:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:26:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:26:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:27:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:27:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:28:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:28:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:29:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:29:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:30:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:30:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:31:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:31:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:32:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:32:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:33:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:33:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:34:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:34:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:35:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:35:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:36:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:36:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:37:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:37:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:38:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:38:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:39:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:39:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:40:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:40:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:41:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:41:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:42:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:42:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:43:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:43:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:44:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:44:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:45:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:45:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:46:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:46:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:47:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:47:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:48:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:48:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:49:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:49:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:50:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:50:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:51:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:51:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:52:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:52:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:53:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:53:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:54:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:54:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:55:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:55:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:56:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:56:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:57:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:57:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:58:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:58:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:59:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 16:59:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:00:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:00:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:01:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:01:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:02:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:02:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:03:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:03:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:04:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:04:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:05:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:05:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:06:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:06:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:07:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:07:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:08:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:08:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:09:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:09:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:10:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:10:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:11:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:11:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:12:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:12:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:13:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:13:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:14:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:14:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:15:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:15:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:16:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:16:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:17:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:17:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:18:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:18:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:19:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:19:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:20:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:20:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:21:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:21:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:22:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:22:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:23:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:23:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:24:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:24:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:25:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:25:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:26:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:26:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:27:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:27:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:28:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:28:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:29:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:29:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:30:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:30:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:31:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:31:56 evo-x2 memory-emergency-guard-check[3943880]: MEMORY EMERGENCY IO-TOP (trip #16020, zone 6, 3s sample): system.slice @82MB/s [slice], system.slice/sshd.service @34MB/s [no pattern], system.slice/llama-chat.service @31MB/s [pattern], system.slice/mr-sync-dashboard.service @9MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern], system.slice/clickhouse.service @2MB/s [no pattern]
Dec 12 17:31:56 evo-x2 memory-emergency-guard-check[3943880]: MEMORY EMERGENCY IO-PAUSE (trip #16020, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (matching cgroups held no live headless process to signal: 2 pid(s) listed, 0 not in the process map, 1 distinct process group(s) passed the dedup, 0 cgroup.procs unreadable, 0 pausable; movers: system.slice @82MB/s [slice], system.slice/sshd.service @34MB/s [no pattern], system.slice/llama-chat.service @31MB/s [pattern], system.slice/mr-sync-dashboard.service @9MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern], system.slice/clickhouse.service @2MB/s [no pattern])
Dec 12 17:31:56 evo-x2 memory-emergency-guard-check[3943880]: MEMORY EMERGENCY SEV1 IO-PAUSE DISARMED (trip #16020, zone 6): 3 consecutive zone-6 trips matched NO pausable tree (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — the IO-PAUSE action is structurally disarmed; extend ioPause.cgroupPatterns to the attributed writer
Dec 12 17:31:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:31:56 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.775s CPU time over 3.935s wall clock time, 20.2M memory peak, 248K read from disk, 152K written to disk.
Dec 12 17:32:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:32:52 evo-x2 memory-emergency-guard-check[3967261]: MEMORY EMERGENCY still active (I/O PSI some avg60=40.64% sustained (max disk busy 100.0%, MemAvailable=52.0% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (60s < 150s, 90s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 12 17:32:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:33:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:33:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:34:26 evo-x2 memory-emergency-guard-check[4005473]: MEMORY EMERGENCY IO-TOP (trip #16021, zone 6, 3s sample): system.slice @93MB/s [slice], system.slice/llama-chat.service @56MB/s [pattern], system.slice/sshd.service @16MB/s [no pattern], system.slice/cv-server.service @11MB/s [no pattern], system.slice/clickhouse.service @6MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern]
Dec 12 17:34:26 evo-x2 memory-emergency-guard-check[4005473]: MEMORY EMERGENCY IO-PAUSE (trip #16021, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (matching cgroups held no live headless process to signal: 2 pid(s) listed, 0 not in the process map, 1 distinct process group(s) passed the dedup, 0 cgroup.procs unreadable, 0 pausable; movers: system.slice @93MB/s [slice], system.slice/llama-chat.service @56MB/s [pattern], system.slice/sshd.service @16MB/s [no pattern], system.slice/cv-server.service @11MB/s [no pattern], system.slice/clickhouse.service @6MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern])
Dec 12 17:34:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:34:26 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.772s CPU time over 3.620s wall clock time, 19.3M memory peak, 216K written to disk.
Dec 12 17:34:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:35:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:35:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:36:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:36:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:37:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:37:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:38:04 evo-x2 gatus[16934]: 2026/12/12 17:38:04 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 12 17:38:04 evo-x2 gatus[16934]: 2026/12/12 17:38:04 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 12 17:38:14 evo-x2 gatus[16934]: 2026/12/12 17:38:14 [watchdog.handleAlertsToTrigger] Failed to send an alert for endpoint with key=monitoring_memory-emergency-guard: Post "http://localhost:8088/api/ingest": context deadline exceeded (Client.Timeout exceeded while awaiting headers)
Dec 12 17:38:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:38:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:39:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:39:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:40:04 evo-x2 gatus[16934]: 2026/12/12 17:40:04 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 12 17:40:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:40:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:41:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:41:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:42:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:42:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:43:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:43:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:44:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:44:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:45:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:45:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:46:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:47:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:47:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:48:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:48:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:49:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:49:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:50:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:50:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:51:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:51:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:52:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:52:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:53:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:53:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:54:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:54:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:55:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:55:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:56:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:56:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:57:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:57:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:58:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:58:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:59:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 17:59:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:00:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:00:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:01:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:01:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:02:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:02:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:03:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:03:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:04:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:04:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:05:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:05:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:06:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:06:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:07:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:07:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:08:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:08:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:09:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:09:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:10:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:10:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:11:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:11:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:12:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:12:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:13:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:13:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:14:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:14:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:15:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:15:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:16:18 evo-x2 memory-emergency-guard-check[710103]: MEMORY EMERGENCY IO-TOP (trip #16022, zone 6): cgroup walk unavailable (empty result or 5s timeout): nobody is paused on missing evidence
Dec 12 18:16:18 evo-x2 memory-emergency-guard-check[710103]: MEMORY EMERGENCY IO-PAUSE (trip #16022, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (cgroup walk unavailable, nobody is paused on missing evidence)
Dec 12 18:16:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:16:18 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.757s CPU time over 3.660s wall clock time, 17.9M memory peak, 56K read from disk, 212K written to disk.
Dec 12 18:16:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:17:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:17:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:18:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:18:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:19:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:19:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:20:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:20:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:21:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:21:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:22:05 evo-x2 gatus[16934]: 2026/12/12 18:22:05 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 12 18:22:05 evo-x2 gatus[16934]: 2026/12/12 18:22:05 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 12 18:22:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:22:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:23:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:23:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:24:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:24:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:25:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:25:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:26:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:26:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:27:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:27:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:28:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:28:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:29:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:29:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:30:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:30:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:31:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:31:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:32:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:32:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:33:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:33:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:34:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:34:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:35:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:35:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:36:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:36:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:37:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:37:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:38:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:38:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:39:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:39:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:40:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:40:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:41:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:41:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:42:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:42:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:43:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:43:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:44:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:44:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:45:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:45:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:46:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:46:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:47:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:47:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:48:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:48:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:49:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:49:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:50:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:50:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:51:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:51:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:52:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:52:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:53:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:53:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:54:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:54:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:55:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:55:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:56:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:56:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:57:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:57:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:58:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:58:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:59:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 18:59:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:00:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:00:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:01:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:01:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:02:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:02:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:03:29 evo-x2 memory-emergency-guard-check[2333553]: MEMORY EMERGENCY IO-TOP (trip #16023, zone 6, 3s sample): system.slice @21MB/s [slice], system.slice/sshd.service @13MB/s [no pattern], system.slice/clickhouse.service @4MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern], system.slice/gatus.service @0MB/s [no pattern], system.slice/indexer-web.service @0MB/s [no pattern]
Dec 12 19:03:30 evo-x2 memory-emergency-guard-check[2333553]: MEMORY EMERGENCY IO-PAUSE (trip #16023, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (1 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @21MB/s [slice], system.slice/sshd.service @13MB/s [no pattern], system.slice/clickhouse.service @4MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern], system.slice/gatus.service @0MB/s [no pattern], system.slice/indexer-web.service @0MB/s [no pattern])
Dec 12 19:03:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:03:30 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.879s CPU time over 3.569s wall clock time, 21.1M memory peak, 52K read from disk, 224K written to disk.
Dec 12 19:03:56 evo-x2 memory-emergency-guard-check[2355593]: MEMORY EMERGENCY still active (I/O PSI some avg60=52.25% sustained (max disk busy 96.4%, MemAvailable=46.3% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 12 19:03:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:04:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:04:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:05:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:05:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:06:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:06:59 evo-x2 btrfs-gc-admission[2417476]: REFUSE: nix-build-cleanup — memory-emergency-guard tripped 3 min ago (window 60 min).
Dec 12 19:06:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:07:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:08:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:08:04 evo-x2 gatus[16934]: 2026/12/12 19:08:04 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 12 19:08:04 evo-x2 gatus[16934]: 2026/12/12 19:08:04 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 12 19:08:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:09:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:09:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:10:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:10:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:11:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:11:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:12:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:12:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:13:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:13:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:14:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:14:04 evo-x2 gatus[16934]: 2026/12/12 19:14:04 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Guard Load-Bearing with description='Memory guard is LOAD-BEARING this boot: memory_emergency_guard_trips_this_boot crossed the per-boot threshold — the guard has repeatedly rescued the boot instead of one bounded event (the 2026-09-28 storm ran 432 trips/boot). Containment is working; the STORM DRIVER is the defect. Check, in order: (1) memory_emergency_guard_trips_this_boot + zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution: journalctl -u memory-emergency-guard --since -4h | grep -E 'IO-TOP [(]trip|top io since'; (3) current PSI/memory regime vs the trip thresholds. Do not restart the guard — find and shed the driver load it keeps stopping.' has been TRIGGERED
Dec 12 19:14:04 evo-x2 gatus[16934]: 2026/12/12 19:14:04 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Load-Bearing with description='Memory guard is LOAD-BEARING this boot: memory_emergency_guard_trips_this_boot crossed the per-boot threshold — the guard has repeatedly rescued the boot instead of one bounded event (the 2026-09-28 storm ran 432 trips/boot). Containment is working; the STORM DRIVER is the defect. Check, in order: (1) memory_emergency_guard_trips_this_boot + zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution: journalctl -u memory-emergency-guard --since -4h | grep -E 'IO-TOP [(]trip|top io since'; (3) current PSI/memory regime vs the trip thresholds. Do not restart the guard — find and shed the driver load it keeps stopping.' has been TRIGGERED
Dec 12 19:14:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:15:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:15:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:16:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:16:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:17:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:17:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:18:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:18:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:19:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:19:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:20:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:20:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:21:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:21:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:22:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:22:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:23:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:23:40 evo-x2 memory-emergency-guard-check[2866333]: MEMORY EMERGENCY IO-TOP (trip #16024, zone 6, 3s sample): system.slice @7MB/s [slice], system.slice/sshd.service @2MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern], system.slice/forgejo-runner-evo\x2dx2.service @2MB/s [no pattern], system.slice/tq-agent-pool.service @1MB/s [pattern], system.slice/tq-serve.service @0MB/s [no pattern]
Dec 12 19:23:40 evo-x2 memory-emergency-guard-check[2866333]: MEMORY EMERGENCY IO-PAUSE (trip #16024, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (2 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @7MB/s [slice], system.slice/sshd.service @2MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern], system.slice/forgejo-runner-evo\x2dx2.service @2MB/s [no pattern], system.slice/tq-agent-pool.service @1MB/s [pattern], system.slice/tq-serve.service @0MB/s [no pattern])
Dec 12 19:23:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:23:40 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.826s CPU time over 3.498s wall clock time, 22.3M memory peak, 100K read from disk, 152K written to disk.
Dec 12 19:24:07 evo-x2 memory-emergency-guard-check[2880346]: MEMORY EMERGENCY still active (I/O PSI some avg60=55.17% sustained (max disk busy 99.7%, MemAvailable=51.8% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 12 19:24:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:24:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:25:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:25:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:26:10 evo-x2 memory-emergency-guard-check[2918966]: MEMORY EMERGENCY IO-TOP (trip #16025, zone 6, 3s sample): system.slice @25MB/s [slice], system.slice/sshd.service @8MB/s [no pattern], system.slice/clickhouse.service @6MB/s [no pattern], system.slice/bank-sync.service @5MB/s [no pattern], system.slice/projects-management-automation.service @3MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern]
Dec 12 19:26:10 evo-x2 memory-emergency-guard-check[2918966]: MEMORY EMERGENCY IO-PAUSE (trip #16025, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (no pattern covers any driver; movers: system.slice @25MB/s [slice], system.slice/sshd.service @8MB/s [no pattern], system.slice/clickhouse.service @6MB/s [no pattern], system.slice/bank-sync.service @5MB/s [no pattern], system.slice/projects-management-automation.service @3MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern])
Dec 12 19:26:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:26:10 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.557s CPU time over 3.379s wall clock time, 21.5M memory peak, 120K read from disk, 232K written to disk.
Dec 12 19:26:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:27:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:27:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:28:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:28:40 evo-x2 memory-emergency-guard-check[2975597]: MEMORY EMERGENCY IO-TOP (trip #16026, zone 6, 3s sample): system.slice @16MB/s [slice], system.slice/sshd.service @10MB/s [no pattern], system.slice/clickhouse.service @3MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern], system.slice/pocket-id.service @1MB/s [no pattern], system.slice/gatus.service @0MB/s [no pattern]
Dec 12 19:28:40 evo-x2 memory-emergency-guard-check[2975597]: MEMORY EMERGENCY IO-PAUSE (trip #16026, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (1 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @16MB/s [slice], system.slice/sshd.service @10MB/s [no pattern], system.slice/clickhouse.service @3MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern], system.slice/pocket-id.service @1MB/s [no pattern], system.slice/gatus.service @0MB/s [no pattern])
Dec 12 19:28:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:28:40 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.403s CPU time over 3.242s wall clock time, 21.3M memory peak, 4K read from disk, 216K written to disk.
Dec 12 19:29:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:29:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:30:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:30:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:31:12 evo-x2 memory-emergency-guard-check[3034654]: MEMORY EMERGENCY IO-TOP (trip #16027, zone 6, 3s sample): system.slice @35MB/s [slice], system.slice/sshd.service @15MB/s [no pattern], system.slice/tq-serve.service @3MB/s [no pattern], system.slice/projects-management-automation.service @2MB/s [no pattern], system.slice/nix-daemon.service @1MB/s [pattern], system.slice/clickhouse.service @1MB/s [no pattern]
Dec 12 19:31:12 evo-x2 memory-emergency-guard-check[3034654]: MEMORY EMERGENCY IO-PAUSE (trip #16027, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (2 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @35MB/s [slice], system.slice/sshd.service @15MB/s [no pattern], system.slice/tq-serve.service @3MB/s [no pattern], system.slice/projects-management-automation.service @2MB/s [no pattern], system.slice/nix-daemon.service @1MB/s [pattern], system.slice/clickhouse.service @1MB/s [no pattern])
Dec 12 19:31:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:31:12 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.514s CPU time over 4.716s wall clock time, 21.8M memory peak, 64K read from disk, 216K written to disk.
Dec 12 19:31:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:32:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:32:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:33:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:33:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:34:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:34:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:35:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:35:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:36:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:36:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:37:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:37:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:38:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:38:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:39:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:39:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:40:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:40:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:41:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:41:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:42:11 evo-x2 memory-emergency-guard-check[3225578]: MEMORY EMERGENCY IO-TOP (trip #16028, zone 6): cgroup walk unavailable (empty result or 5s timeout): nobody is paused on missing evidence
Dec 12 19:42:11 evo-x2 memory-emergency-guard-check[3225578]: MEMORY EMERGENCY IO-PAUSE (trip #16028, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (cgroup walk unavailable, nobody is paused on missing evidence)
Dec 12 19:42:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:42:11 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.661s CPU time over 3.337s wall clock time, 19.4M memory peak, 40K read from disk, 216K written to disk.
Dec 12 19:42:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:43:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:43:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:44:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:44:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:45:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:45:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:46:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:46:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:47:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:47:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:48:04 evo-x2 gatus[16934]: 2026/12/12 19:48:04 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Dec 12 19:48:04 evo-x2 gatus[16934]: 2026/12/12 19:48:04 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Dec 12 19:48:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:48:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:49:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:49:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:50:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:50:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:51:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:51:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:52:18 evo-x2 memory-emergency-guard-check[3518536]: MEMORY EMERGENCY IO-TOP (trip #16029, zone 6, 3s sample): system.slice @345MB/s [slice], system.slice/sshd.service @116MB/s [no pattern], system.slice/nix-daemon.service @47MB/s [pattern], system.slice/projects-management-automation.service @4MB/s [no pattern], system.slice/backup-health-metrics.service @4MB/s [no pattern], system.slice/clickhouse.service @3MB/s [no pattern]
Dec 12 19:52:18 evo-x2 memory-emergency-guard-check[3518536]: MEMORY EMERGENCY IO-PAUSE (trip #16029, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (3 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @345MB/s [slice], system.slice/sshd.service @116MB/s [no pattern], system.slice/nix-daemon.service @47MB/s [pattern], system.slice/projects-management-automation.service @4MB/s [no pattern], system.slice/backup-health-metrics.service @4MB/s [no pattern], system.slice/clickhouse.service @3MB/s [no pattern])
Dec 12 19:52:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:52:19 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.262s CPU time over 4.226s wall clock time, 19.9M memory peak, 596K read from disk, 216K written to disk.
Dec 12 19:52:45 evo-x2 memory-emergency-guard-check[3543886]: MEMORY EMERGENCY still active (I/O PSI some avg60=46.16% sustained (max disk busy 97.3%, MemAvailable=38.9% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 12 19:52:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:53:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:53:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:54:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:54:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:55:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:55:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:56:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:56:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:57:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:57:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:58:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:58:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:59:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 19:59:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:00:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:00:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:01:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:01:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:02:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:02:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:03:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:03:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:04:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:04:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:05:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:05:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:06:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:06:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:07:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:07:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:08:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:08:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:09:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:09:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:10:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:10:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:11:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:11:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:12:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:12:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:13:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:13:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:14:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:14:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:15:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:15:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:16:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:16:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:17:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:17:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:18:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:18:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:19:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:19:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:20:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:20:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:21:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:21:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:22:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:22:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:23:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:23:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:24:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:24:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:25:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:25:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:26:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:26:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:27:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:28:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:28:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:29:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:29:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:30:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:30:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:31:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:31:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:32:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:32:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:33:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:33:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:34:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:34:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:35:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:35:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:36:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:36:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:37:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:37:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:38:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:38:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:39:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:39:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:40:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:40:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:41:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:41:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:42:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:42:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:43:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:43:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:44:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:44:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:45:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:45:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:46:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:46:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:47:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:47:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:48:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:48:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:49:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:49:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:50:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:50:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:51:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:51:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:52:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:52:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:53:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:53:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:54:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:54:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:55:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:55:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:56:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:56:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:57:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:57:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:58:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:58:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:59:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 20:59:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:00:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:00:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:01:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:01:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:02:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:02:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:03:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:03:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:04:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:04:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:05:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:05:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:06:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:06:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:07:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:07:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:08:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:08:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:09:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:09:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:10:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:10:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:11:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:11:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:12:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:12:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:13:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:13:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:14:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:14:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:15:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:16:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:16:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:17:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:17:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:18:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:18:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:19:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:19:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:20:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:20:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:21:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:21:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:22:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:22:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:23:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:23:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:24:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:24:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:25:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:25:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:26:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:26:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:27:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:27:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:28:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:28:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:29:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:29:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:30:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:30:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:31:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:31:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:32:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:32:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:33:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:33:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:34:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:34:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:35:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:35:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:36:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:36:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:37:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:37:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:38:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:38:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:39:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:39:46 evo-x2 memory-emergency-guard-check[1921236]: MEMORY EMERGENCY IO-TOP (trip #16030, zone 6, 3s sample): system.slice @66MB/s [slice], system.slice/nix-daemon.service @25MB/s [pattern], system.slice/sshd.service @21MB/s [no pattern], system.slice/forgejo-runner-evo\x2dx2.service @16MB/s [no pattern], system.slice/monitor365-server.service @3MB/s [pattern], user.slice/user-975.slice/user@975.service @1MB/s [no pattern]
Dec 12 21:39:47 evo-x2 memory-emergency-guard-check[1921236]: IO-PAUSE skip: pgid 1908 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 9 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (4 groups in this cgroup)
Dec 12 21:39:47 evo-x2 memory-emergency-guard-check[1921236]: IO-PAUSE skip: pgid 1899051 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 9 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (4 groups in this cgroup)
Dec 12 21:39:47 evo-x2 memory-emergency-guard-check[1921236]: IO-PAUSE skip: pgid 1922587 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 9 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (4 groups in this cgroup)
Dec 12 21:39:47 evo-x2 memory-emergency-guard-check[1921236]: IO-PAUSE skip: pgid 1923444 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 9 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (4 groups in this cgroup)
Dec 12 21:39:47 evo-x2 memory-emergency-guard-check[1921236]: MEMORY EMERGENCY IO-PAUSE (trip #16030, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (4 headless process group(s) beside other groups were not I/O-stalled in the trip sample (9 passes, bar 3): bystanders are never pausable; movers: system.slice @66MB/s [slice], system.slice/nix-daemon.service @25MB/s [pattern], system.slice/sshd.service @21MB/s [no pattern], system.slice/forgejo-runner-evo\x2dx2.service @16MB/s [no pattern], system.slice/monitor365-server.service @3MB/s [pattern], user.slice/user-975.slice/user@975.service @1MB/s [no pattern])
Dec 12 21:39:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:39:47 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.083s CPU time over 3.949s wall clock time, 17.5M memory peak, 68K read from disk, 208K written to disk.
Dec 12 21:40:01 evo-x2 btrbk-admission[1945967]: REFUSE: btrbk-forgejo — memory-emergency-guard tripped 0 min ago (window 60 min).
Dec 12 21:40:14 evo-x2 memory-emergency-guard-check[1965690]: MEMORY EMERGENCY still active (I/O PSI some avg60=46.00% sustained (max disk busy 96.6%, MemAvailable=22.6% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 12 21:40:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:40:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:41:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:41:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:42:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:42:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:43:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:43:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:44:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:44:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:45:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:45:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:46:04 evo-x2 gatus[16934]: 2026/12/12 21:46:04 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 12 21:46:04 evo-x2 gatus[16934]: 2026/12/12 21:46:04 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 12 21:46:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:46:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:47:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:47:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:48:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:48:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:49:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:49:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:50:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:50:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:51:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:51:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:52:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:52:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:53:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:53:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:54:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:54:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:55:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:55:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:56:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:56:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:57:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:57:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:58:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:58:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 21:59:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 22:00:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 22:00:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 22:01:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 22:01:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 12 22:01:59 evo-x2 systemd[1]: memory-emergency-guard.timer: Deactivated successfully.
Dec 12 22:01:59 evo-x2 gatus[16934]: 2026/12/12 22:01:59 [watchdog.monitorEndpoint] Canceling current execution of group=Monitoring; endpoint=Memory Emergency Guard; key=monitoring_memory-emergency-guard
```

## THERMAL THROTTLE lines

```
Dec 12 17:28:22 evo-x2 thermal-pstate-guard-check[3852431]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 12 17:34:59 evo-x2 thermal-pstate-guard-check[4019073]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=49C(hi:95/lo:80)
Dec 12 17:35:23 evo-x2 thermal-pstate-guard-check[4025734]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 12 18:20:18 evo-x2 thermal-pstate-guard-check[809723]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=66C(hi:95/lo:80)
Dec 12 18:20:58 evo-x2 thermal-pstate-guard-check[836429]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 12 18:56:17 evo-x2 thermal-pstate-guard-check[2177221]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=65C(hi:95/lo:80)
Dec 12 18:56:38 evo-x2 thermal-pstate-guard-check[2191190]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 12 19:06:20 evo-x2 thermal-pstate-guard-check[2411008]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=47C(hi:95/lo:80)
Dec 12 19:07:11 evo-x2 thermal-pstate-guard-check[2436430]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 12 19:13:55 evo-x2 thermal-pstate-guard-check[2623698]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=48C(hi:95/lo:80)
Dec 12 19:14:46 evo-x2 thermal-pstate-guard-check[2649433]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 12 19:23:44 evo-x2 thermal-pstate-guard-check[2878023]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=48C(hi:95/lo:80)
Dec 12 19:31:23 evo-x2 thermal-pstate-guard-check[3046574]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 12 19:43:22 evo-x2 thermal-pstate-guard-check[3248845]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=55C(hi:95/lo:80)
Dec 12 19:43:45 evo-x2 thermal-pstate-guard-check[3270815]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Dec 12 20:20:04 evo-x2 thermal-pstate-guard-check[233187]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=49C(hi:95/lo:80)
Dec 12 20:24:06 evo-x2 thermal-pstate-guard-check[313263]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 12 21:11:35 evo-x2 thermal-pstate-guard-check[1160705]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=65C(hi:95/lo:80)
Dec 12 21:18:32 evo-x2 thermal-pstate-guard-check[1455328]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
```

## Kernel panic/BUG/oops lines

```
```

## pstore (EFI) crash dump and kdump capture line (read from the next boot)

systemd-pstore.service archives the EFI pstore dump of a panic at the start of the boot AFTER the crash, so this section reads the NEXT boot, not this one. With a crash image loaded the surviving dump is often the log of the CAPTURE kernel (512 MiB kernel: "N pages RAM" below 2000000), not of the main kernel: the token says whose log it is (decoded by scripts/lib/pstore-records.sh).
Records: journalctl -b <next boot> -o json SYSLOG_IDENTIFIER=systemd-pstore, the validated unprivileged selector (on systemd 262 _SYSTEMD_UNIT=systemd-pstore.service and _COMM=systemd-pstore match nothing; /var/lib/systemd/pstore and /var/crash are root-only).
kdump: the journal of the 10 min after the cut, matched on the two lines kdump-save.service prints ("kdump-save: wrote /var/crash/" = saved, "kdump-save: vmcore-dmesg FAILED" = failed; modules/nixos/services/_kdump-capture-units.nix).
An empty read is never evidence: records=0 means "that boot archived no dump", never "no crash".
Next boot: fcff6e77fa164e3d8f014d7df9301396
kdump capture boot (the pulled boot itself carries elfcorehdr= on its kernel command line): no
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
kdump dump census: none (no dump directory and no deadman note of the capture window [cut - 60 s, cut + 900 s] in /var/crash (the boot after this one is no visible kdump capture boot: no kexec, or a capture boot that left no journal and wrote nothing)).

## Remote log tail — ClickHouse death window (signoz_logs.distributed_logs_v2)

Death window per M22: [journal cut -> next boot], epoch-ns UTC. At a watchdog death the local journal loses its final ~30-90s to flush lag; when the OTel->ClickHouse pipeline is alive the remote tail is FRESHER than the journal cut (#36: newest row 5s before the cut), and when the collector died pre-death the pipeline is silently DARK (#37: 4h19m outage).
Window: 1797109342000000000 -> 1797109400000000000 epoch-ns UTC (2026-12-12 21:02:22 -> 2026-12-12 21:03:20 UTC)
Control window (positive control, 2026-11-26): 1797108742000000000 -> 1797109342000000000 epoch-ns UTC (2026-12-12 20:52:22 -> 2026-12-12 21:02:22 UTC), the 600 s before the cut; the verdict below rests on BOTH windows, so 0 rows after the cut alone are never read as a dead pipeline.
Verdict: alive-behind. The pipeline was alive BEFORE the journal cut: the control window (the 600 s before the cut) holds 21093 row(s), newest 1797109320053410619 = 2026-12-12 21:02:00 UTC, 21 s before the cut. The death window holds 0 rows because the remote tail is BEHIND the journal cut, so the empty window is NOT evidence of a dead pipeline (until 2026-11-26 this state was reported as a dark pipeline). ClickHouse holds nothing newer than the cut: the final flush gap of the journal is NOT covered by the remote tail for this boot.

```
```
