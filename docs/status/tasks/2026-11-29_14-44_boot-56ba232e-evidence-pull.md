# Boot evidence pull: id8 56ba232e (full: 56ba232e443f41aaba86cbd15ff8def1)

Pulled 2026-11-29 14:44 UTC by scripts/boot-evidence-pull.sh (canonical sections; parameterizes the freeze-27/28 bespoke pulls).
Boot window: 2026-11-28 10:46:06 -> 2026-11-29 14:16:34 (journalctl --list-boots).
Pre-vacuum gate: this file is the docs/status evidence for boot id8 56ba232e — commit it, then re-run scripts/pre-vacuum-evidence-gate.sh.

## Boot boundary (first 3 / last 12 lines — crash-vs-clean-shutdown discriminator)

### First 3 lines

```
Nov 28 10:46:06 evo-x2 kernel: Linux version 7.3.5 (nixbld@localhost) (gcc (GCC) 16.2.0, GNU ld (GNU Binutils) 2.46) #1-NixOS SMP PREEMPT_DYNAMIC @1794910461
Nov 28 10:46:06 evo-x2 kernel: Command line: initrd=\EFI\nixos\zw52sl67fam8mzql38b1lg7078p0113f-initrd-linux-7.3.5-initrd.efi init=/nix/store/zp0384i8b7bqm7qrq7jaciz00cwz2mfk-nixos-system-evo-x2-26.11.20261121.2786a2a/init iommu.passthrough=0 crash_kexec_post_notifiers tpm.disabled=1 amdgpu.lockup_timeout=30000 amdgpu.gpu_recovery=1 amd_pstate=active amdgpu.ttm.pages_limit=31457280 amd_iommu=on module_blacklist=serial8250 nvme_core.default_ps_max_latency_us=0 console=tty2 console=tty1 delayacct root=fstab loglevel=7 lsm=landlock,yama,bpf crashkernel=512M nmi_watchdog=panic softlockup_panic=1
Nov 28 10:46:06 evo-x2 kernel: x86/split lock detection: #DB: warning on user-space bus_locks
```

### Last 12 lines

```
Nov 29 14:16:32 evo-x2 vngsgnyvwmpmmzv39afy1vb1ap6aalvk-monitor365-server-start[1781878]: 2026-11-29T13:16:32.584499Z  WARN monitor365_server::handlers::event_upload: invalid collector_health payload — ignoring device_id="evo-x2"
Nov 29 14:16:32 evo-x2 vngsgnyvwmpmmzv39afy1vb1ap6aalvk-monitor365-server-start[1781878]: 2026-11-29T13:16:32.587346Z  INFO monitor365_server::mw: Request completed method=POST path=/api/v1/events/upload/binary status=200 elapsed_ms=56 request_id=cefec5b8036a741b2d1286980a383f91
Nov 29 14:16:32 evo-x2 vngsgnyvwmpmmzv39afy1vb1ap6aalvk-monitor365-server-start[1781878]: 2026-11-29T13:16:32.600708Z  INFO monitor365_server::mw: Request completed method=GET path=/api/v1/events/download/evo-x2 status=200 elapsed_ms=12 request_id=8bcad7c9-c035-4011-95fc-a91ef63aaeef
Nov 29 14:16:32 evo-x2 browser-history-server[3549969]: {"time":"2026-11-29T14:16:32.712626875+01:00","level":"INFO","msg":"http request","method":"GET","path":"/metrics","status":200,"duration":867183,"request_id":"01M8KQ6EJ7MNCNQAWN2M008FN5"}
Nov 29 14:16:33 evo-x2 discordsync[1449445]: {"time":"2026-11-29T14:16:33.173323822+01:00","level":"INFO","source":{"function":"github.com/larsartmann/DiscordSync/internal/api.traceAwareLogging.func1.1","file":"github.com/larsartmann/DiscordSync/internal/api/middleware.go","line":59},"msg":"request","method":"GET","path":"/health","status":200,"duration":210683,"client_ip":"127.0.0.1","request_id":"6b0c25b100016465a0fb393256f232cc","trace_id":"54d154010aae4a390451c6efab51a017","span_id":"231752f101ffb86e"}
Nov 29 14:16:33 evo-x2 discordsync[1449445]: {"time":"2026-11-29T14:16:33.179902882+01:00","level":"INFO","source":{"function":"github.com/larsartmann/DiscordSync/internal/api.traceAwareLogging.func1.1","file":"github.com/larsartmann/DiscordSync/internal/api/middleware.go","line":59},"msg":"request","method":"GET","path":"/health","status":200,"duration":107077,"client_ip":"127.0.0.1","request_id":"6b0c25b100016466bad897c897496502","trace_id":"30e368b7ac1b540772843436fa147cba","span_id":"31fcbd45c8e3ffea"}
Nov 29 14:16:33 evo-x2 cv[2965824]: INFO  Health check completed overall_status=warn checks_count=45 uptime=30m13s
Nov 29 14:16:33 evo-x2 cv[2965824]: INFO  request method=GET path=/health status=200 duration=311.781µs client_ip=127.0.0.1 request_id=6b0c25b100000662a8564805679b652d
Nov 29 14:16:33 evo-x2 cv[2965824]: INFO  Health check completed overall_status=warn checks_count=45 uptime=30m13s
Nov 29 14:16:33 evo-x2 cv[2965824]: INFO  request method=GET path=/health status=200 duration=162.705µs client_ip=127.0.0.1 request_id=6b0c25b10000066345f4ee6011f7f99d
Nov 29 14:16:33 evo-x2 vngsgnyvwmpmmzv39afy1vb1ap6aalvk-monitor365-server-start[1781878]: 2026-11-29T13:16:33.333190Z  WARN monitor365_server::mw: Request completed method=GET path=/api/v1/devices/evo-x2/config status=404 elapsed_ms=6 request_id=67b7b2f9d2687a3f4e1d1678595d0122
Nov 29 14:16:34 evo-x2 server[2964241]: INFO request method=GET path=/api/questions status=200 duration=502.595µs client_ip=127.0.0.1 request_id=6b0c25b2000001d48c56065667d62ae3
```

## Census

- oom-lines: 0
- oom kill-pass join: 0 killed process(es) — 0 memcg-attested, 0 unit-joined, 0 unresolved
- guard-lines (memory-emergency-guard): 3677
- thermal-THROTTLE-lines: 154
- kernel panic/BUG/oops lines: 0 (real kernel crash signatures only: Oops:, Kernel panic, kernel BUG, BUG:, general protection fault, unable to handle kernel paging request; command-line echoes and [drm] lines are not counted)

## Kernel OOM lines (all)

```
```

## OOM kill-pass join — memcg per killed process (kernel-attested or systemd unit-join, never inferred)

```
```

## memory-emergency-guard lines (all)

```
Nov 28 10:47:31 evo-x2 post-crash-calm-gate[1667]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Nov 28 10:48:07 evo-x2 memory-emergency-guard-check[13634]: MEMORY EMERGENCY IO-TOP (trip #13904, zone 6, 3s sample): system.slice @337MB/s [slice], system.slice/system-health-metrics.service @148MB/s [pattern], system.slice/overview.service @46MB/s [no pattern], system.slice/usb-flap-metrics.service @32MB/s [no pattern], system.slice/run-p14222-i123423.service @23MB/s [no pattern], system.slice/inboxclean-canary-metrics.service @20MB/s [no pattern]
Nov 28 10:48:07 evo-x2 memory-emergency-guard-check[13634]: IO-PAUSE skip: pgid 1456 in system.slice/system-health-metrics.service was not I/O-stalled in the trip sample (0 of 14 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (14 groups in this cgroup)
Nov 28 10:49:07 evo-x2 memory-emergency-guard-check[13634]: MEMORY EMERGENCY IO-PAUSE (trip #13904, zone 6): SIGSTOPped 8 headless driver process group(s) 7417 7418 7427 7429 7432 7438 7442 7451 [drivers: system.slice/system-health-metrics.service(pgid 7417, D 14/14) system.slice/system-health-metrics.service(pgid 7418, D 14/14) system.slice/system-health-metrics.service(pgid 7427, D 13/14) system.slice/system-health-metrics.service(pgid 7429, D 14/14) system.slice/system-health-metrics.service(pgid 7432, D 14/14) system.slice/system-health-metrics.service(pgid 7438, D 14/14) system.slice/system-health-metrics.service(pgid 7442, D 14/14) system.slice/system-health-metrics.service(pgid 7451, D 14/14) ] — sockets stay SERVING; attribution: none; auto-resume at io PSI avg60 < 20% sustained 600s, hard cap 3600s; the pause cap (8 groups) is reached, further drivers stay running until a later trip
Nov 28 10:49:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:49:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:49:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:50:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:50:41 evo-x2 memory-emergency-guard-check[58846]: MEMORY EMERGENCY IO-TOP (trip #13905, zone 6, 3s sample): system.slice @235MB/s [slice], system.slice/dnsblockd.service @221MB/s [no pattern], system.slice/monitor365-server.service @7MB/s [pattern], system.slice/cvagent.service @3MB/s [no pattern], system.slice/projects-management-automation.service @2MB/s [no pattern], user.slice/user-1000.slice/user@1000.service @1MB/s [no pattern]
Nov 28 10:50:41 evo-x2 memory-emergency-guard-check[58846]: MEMORY EMERGENCY IO-PAUSE (trip #13905, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1795857225), no action this cycle — pressure persists under an already-paused tree (2 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @235MB/s [slice], system.slice/dnsblockd.service @221MB/s [no pattern], system.slice/monitor365-server.service @7MB/s [pattern], system.slice/cvagent.service @3MB/s [no pattern], system.slice/projects-management-automation.service @2MB/s [no pattern], user.slice/user-1000.slice/user@1000.service @1MB/s [no pattern])
Nov 28 10:50:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:51:07 evo-x2 memory-emergency-guard-check[70092]: MEMORY EMERGENCY still active (I/O PSI some avg60=64.13% sustained (max disk busy 100.0%, MemAvailable=79.7% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Nov 28 10:51:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:51:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:52:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:52:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:52:47 evo-x2 post-crash-calm-gate[100695]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Nov 28 10:53:17 evo-x2 post-crash-calm-gate[116231]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Nov 28 10:53:17 evo-x2 memory-emergency-guard-check[110212]: MEMORY EMERGENCY IO-TOP (trip #13906, zone 6, 3s sample): system.slice @452MB/s [slice], system.slice/project-discovery-daemon.service @371MB/s [no pattern], system.slice/dnsblockd.service @56MB/s [no pattern], system.slice/projects-management-automation.service @8MB/s [no pattern], system.slice/crm-server.service @6MB/s [pattern], system.slice/clickhouse.service @3MB/s [no pattern]
Nov 28 10:53:17 evo-x2 memory-emergency-guard-check[110212]: MEMORY EMERGENCY IO-PAUSE (trip #13906, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1795857225), no action this cycle — pressure persists under an already-paused tree (1 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @452MB/s [slice], system.slice/project-discovery-daemon.service @371MB/s [no pattern], system.slice/dnsblockd.service @56MB/s [no pattern], system.slice/projects-management-automation.service @8MB/s [no pattern], system.slice/crm-server.service @6MB/s [pattern], system.slice/clickhouse.service @3MB/s [no pattern])
Nov 28 10:53:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:53:32 evo-x2 post-crash-calm-gate[118521]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Nov 28 10:53:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:53:47 evo-x2 post-crash-calm-gate[124785]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Nov 28 10:54:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:54:17 evo-x2 post-crash-calm-gate[134431]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Nov 28 10:54:32 evo-x2 post-crash-calm-gate[136887]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Nov 28 10:54:44 evo-x2 memory-emergency-guard-check[141646]: MEMORY EMERGENCY io drained (io PSI some avg60=38.00% < 40%) — churn units re-armed (re-arm #616)
Nov 28 10:54:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:54:47 evo-x2 post-crash-calm-gate[146044]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Nov 28 10:55:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:55:44 evo-x2 memory-emergency-guard-check[157335]: MEMORY EMERGENCY io escalation: 3 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Nov 28 10:55:47 evo-x2 post-crash-calm-gate[164144]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Nov 28 10:55:47 evo-x2 memory-emergency-guard-check[157335]: MEMORY EMERGENCY IO-TOP (trip #13907, zone 6, 3s sample): system.slice @124MB/s [slice], system.slice/systemd-journald.service @2MB/s [no pattern], system.slice/hermes-perms-heal.service @2MB/s [no pattern], system.slice/crm-server.service @2MB/s [pattern], system.slice/media-atlas.service @1MB/s [no pattern], system.slice/cv-server.service @1MB/s [no pattern]
Nov 28 10:55:47 evo-x2 memory-emergency-guard-check[157335]: MEMORY EMERGENCY IO-PAUSE (trip #13907, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1795857225), no action this cycle — pressure persists under an already-paused tree (3 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @124MB/s [slice], system.slice/systemd-journald.service @2MB/s [no pattern], system.slice/hermes-perms-heal.service @2MB/s [no pattern], system.slice/crm-server.service @2MB/s [pattern], system.slice/media-atlas.service @1MB/s [no pattern], system.slice/cv-server.service @1MB/s [no pattern])
Nov 28 10:55:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:56:02 evo-x2 post-crash-calm-gate[166634]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Nov 28 10:56:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:56:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:57:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:57:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:58:14 evo-x2 memory-emergency-guard-check[215115]: MEMORY EMERGENCY io escalation: 4 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Nov 28 10:58:17 evo-x2 post-crash-calm-gate[222339]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Nov 28 10:58:18 evo-x2 memory-emergency-guard-check[215115]: MEMORY EMERGENCY IO-TOP (trip #13908, zone 6, 3s sample): system.slice @8MB/s [slice], user.slice/user-1000.slice @4MB/s [slice], user.slice @4MB/s [slice], system.slice/crm-server.service @4MB/s [pattern], user.slice/user-1000.slice/session-16.scope @4MB/s [pattern], system.slice/hermes-perms-heal.service @1MB/s [no pattern]
Nov 28 10:58:18 evo-x2 memory-emergency-guard-check[215115]: MEMORY EMERGENCY IO-PAUSE (trip #13908, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1795857225), no action this cycle — pressure persists under an already-paused tree (10 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @8MB/s [slice], user.slice/user-1000.slice @4MB/s [slice], user.slice @4MB/s [slice], system.slice/crm-server.service @4MB/s [pattern], user.slice/user-1000.slice/session-16.scope @4MB/s [pattern], system.slice/hermes-perms-heal.service @1MB/s [no pattern])
Nov 28 10:58:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:58:18 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.186s CPU time over 3.637s wall clock time, 18.2M memory peak, 152K written to disk.
Nov 28 10:58:32 evo-x2 post-crash-calm-gate[225670]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Nov 28 10:58:44 evo-x2 memory-emergency-guard-check[244332]: MEMORY EMERGENCY io drained (io PSI some avg60=39.02% < 40%) — churn units re-armed (re-arm #617)
Nov 28 10:58:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:58:47 evo-x2 post-crash-calm-gate[253630]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Nov 28 10:59:02 evo-x2 post-crash-calm-gate[267765]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Nov 28 10:59:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:59:17 evo-x2 post-crash-calm-gate[278489]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Nov 28 10:59:32 evo-x2 post-crash-calm-gate[287139]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Nov 28 10:59:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 10:59:47 evo-x2 post-crash-calm-gate[297060]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Nov 28 11:00:02 evo-x2 post-crash-calm-gate[304190]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Nov 28 11:00:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:00:17 evo-x2 post-crash-calm-gate[314175]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Nov 28 11:00:32 evo-x2 post-crash-calm-gate[322080]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Nov 28 11:00:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:00:47 evo-x2 post-crash-calm-gate[341448]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Nov 28 11:01:02 evo-x2 post-crash-calm-gate[352918]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Nov 28 11:01:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:01:17 evo-x2 post-crash-calm-gate[377884]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Nov 28 11:01:32 evo-x2 post-crash-calm-gate[397195]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Nov 28 11:01:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:01:47 evo-x2 post-crash-calm-gate[405423]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Nov 28 11:02:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:02:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:02:47 evo-x2 post-crash-calm-gate[425565]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Nov 28 11:03:02 evo-x2 post-crash-calm-gate[428287]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Nov 28 11:03:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:03:17 evo-x2 post-crash-calm-gate[438694]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Nov 28 11:03:32 evo-x2 post-crash-calm-gate[446193]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Nov 28 11:03:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:03:47 evo-x2 post-crash-calm-gate[453174]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Nov 28 11:04:02 evo-x2 post-crash-calm-gate[461956]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Nov 28 11:04:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:04:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:05:16 evo-x2 memory-emergency-guard-check[501473]: MEMORY EMERGENCY io escalation: 5 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Nov 28 11:05:19 evo-x2 memory-emergency-guard-check[501473]: MEMORY EMERGENCY IO-TOP (trip #13909, zone 6, 3s sample): system.slice @34MB/s [slice], system.slice/llama-chat.service @8MB/s [pattern], user.slice/user-1000.slice @7MB/s [slice], user.slice @7MB/s [slice], user.slice/user-1000.slice/session-21.scope @6MB/s [pattern], system.slice/media-atlas.service @6MB/s [no pattern]
Nov 28 11:05:19 evo-x2 memory-emergency-guard-check[501473]: MEMORY EMERGENCY IO-PAUSE (trip #13909, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1795857225), no action this cycle — pressure persists under an already-paused tree (14 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @34MB/s [slice], system.slice/llama-chat.service @8MB/s [pattern], user.slice/user-1000.slice @7MB/s [slice], user.slice @7MB/s [slice], user.slice/user-1000.slice/session-21.scope @6MB/s [pattern], system.slice/media-atlas.service @6MB/s [no pattern])
Nov 28 11:05:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:05:19 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.564s CPU time over 3.590s wall clock time, 20.6M memory peak, 20K read from disk, 216K written to disk.
Nov 28 11:05:32 evo-x2 post-crash-calm-gate[512506]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Nov 28 11:05:46 evo-x2 memory-emergency-guard-check[523962]: MEMORY EMERGENCY still active (I/O PSI some avg60=41.28% sustained (max disk busy 100.0%, MemAvailable=61.8% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Nov 28 11:05:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:05:47 evo-x2 post-crash-calm-gate[527023]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Nov 28 11:06:02 evo-x2 post-crash-calm-gate[530959]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 0 min ago (window 60 min).
Nov 28 11:06:16 evo-x2 memory-emergency-guard-check[533503]: GUARD CHURN-REARM HELD: io PSI some avg60=37.65% is under the 40% bar but the churn units were stopped 60s ago (minimum 150s): the stop holds for one IO action cooldown
Nov 28 11:06:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:06:17 evo-x2 post-crash-calm-gate[536364]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Nov 28 11:06:32 evo-x2 post-crash-calm-gate[541346]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Nov 28 11:06:46 evo-x2 memory-emergency-guard-check[550306]: GUARD CHURN-REARM HELD: io PSI some avg60=36.01% is under the 40% bar but the churn units were stopped 90s ago (minimum 150s): the stop holds for one IO action cooldown
Nov 28 11:06:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:06:47 evo-x2 post-crash-calm-gate[553316]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Nov 28 11:07:02 evo-x2 post-crash-calm-gate[558369]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Nov 28 11:07:16 evo-x2 memory-emergency-guard-check[561894]: GUARD CHURN-REARM HELD: io PSI some avg60=33.29% is under the 40% bar but the churn units were stopped 120s ago (minimum 150s): the stop holds for one IO action cooldown
Nov 28 11:07:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:07:17 evo-x2 post-crash-calm-gate[564238]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Nov 28 11:07:32 evo-x2 post-crash-calm-gate[568233]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Nov 28 11:07:46 evo-x2 memory-emergency-guard-check[571860]: MEMORY EMERGENCY io drained (io PSI some avg60=34.20% < 40%) — churn units re-armed (re-arm #618)
Nov 28 11:07:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:07:47 evo-x2 post-crash-calm-gate[575183]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Nov 28 11:08:02 evo-x2 post-crash-calm-gate[583214]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Nov 28 11:08:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:08:17 evo-x2 post-crash-calm-gate[599604]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Nov 28 11:08:33 evo-x2 post-crash-calm-gate[609841]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Nov 28 11:08:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:08:48 evo-x2 post-crash-calm-gate[630489]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Nov 28 11:09:03 evo-x2 post-crash-calm-gate[648096]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Nov 28 11:09:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:09:18 evo-x2 post-crash-calm-gate[668813]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Nov 28 11:09:33 evo-x2 post-crash-calm-gate[685435]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Nov 28 11:09:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:09:48 evo-x2 post-crash-calm-gate[691080]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Nov 28 11:10:03 evo-x2 post-crash-calm-gate[705814]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Nov 28 11:10:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:10:18 evo-x2 post-crash-calm-gate[717354]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Nov 28 11:10:33 evo-x2 post-crash-calm-gate[723887]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Nov 28 11:10:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:10:48 evo-x2 post-crash-calm-gate[734719]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Nov 28 11:11:01 evo-x2 gatus[128387]: 2026/11/28 11:11:01 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Nov 28 11:11:01 evo-x2 gatus[128387]: 2026/11/28 11:11:01 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Nov 28 11:11:03 evo-x2 post-crash-calm-gate[739788]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Nov 28 11:11:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:11:33 evo-x2 post-crash-calm-gate[752268]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 6 min ago (window 60 min).
Nov 28 11:11:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:11:48 evo-x2 post-crash-calm-gate[758913]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 6 min ago (window 60 min).
Nov 28 11:12:03 evo-x2 post-crash-calm-gate[774084]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 6 min ago (window 60 min).
Nov 28 11:12:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:12:18 evo-x2 post-crash-calm-gate[792263]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Nov 28 11:12:33 evo-x2 post-crash-calm-gate[809417]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Nov 28 11:12:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:12:48 evo-x2 post-crash-calm-gate[824836]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Nov 28 11:13:01 evo-x2 gatus[128387]: 2026/11/28 11:13:01 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Nov 28 11:13:03 evo-x2 post-crash-calm-gate[830385]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Nov 28 11:13:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:13:47 evo-x2 memory-emergency-guard-check[848245]: MEMORY EMERGENCY IO-RESUME: SIGCONTinued 0 paused driver process group(s) — hard cap 3600s reached (calm or not)
Nov 28 11:13:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:14:03 evo-x2 post-crash-calm-gate[870912]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 8 min ago (window 60 min).
Nov 28 11:14:18 evo-x2 post-crash-calm-gate[889858]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Nov 28 11:14:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:14:33 evo-x2 post-crash-calm-gate[906688]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Nov 28 11:14:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:14:48 evo-x2 post-crash-calm-gate[919028]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Nov 28 11:15:03 evo-x2 post-crash-calm-gate[936682]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Nov 28 11:15:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:15:18 evo-x2 post-crash-calm-gate[948551]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Nov 28 11:15:33 evo-x2 post-crash-calm-gate[960988]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Nov 28 11:15:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:15:48 evo-x2 post-crash-calm-gate[968491]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Nov 28 11:16:03 evo-x2 post-crash-calm-gate[975657]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Nov 28 11:16:03 evo-x2 btrfs-gc-admission[975863]: REFUSE: btrfs-compsize — memory-emergency-guard tripped 10 min ago (window 60 min).
Nov 28 11:16:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:16:18 evo-x2 post-crash-calm-gate[991917]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Nov 28 11:16:33 evo-x2 post-crash-calm-gate[999817]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Nov 28 11:16:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:16:48 evo-x2 post-crash-calm-gate[1021569]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Nov 28 11:17:03 evo-x2 post-crash-calm-gate[1030950]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Nov 28 11:17:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:17:18 evo-x2 post-crash-calm-gate[1047897]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 12 min ago (window 60 min).
Nov 28 11:17:33 evo-x2 post-crash-calm-gate[1054878]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 12 min ago (window 60 min).
Nov 28 11:17:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:17:48 evo-x2 post-crash-calm-gate[1066674]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 12 min ago (window 60 min).
Nov 28 11:18:03 evo-x2 post-crash-calm-gate[1080473]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 12 min ago (window 60 min).
Nov 28 11:18:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:18:18 evo-x2 post-crash-calm-gate[1105304]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 13 min ago (window 60 min).
Nov 28 11:18:33 evo-x2 post-crash-calm-gate[1115365]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 13 min ago (window 60 min).
Nov 28 11:18:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:18:48 evo-x2 post-crash-calm-gate[1126810]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 13 min ago (window 60 min).
Nov 28 11:19:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:19:59 evo-x2 memory-emergency-guard-check[1181739]: MEMORY EMERGENCY IO-TOP (trip #13910, zone 6, 3s sample): user.slice @204MB/s [slice], user.slice/user-1000.slice @201MB/s [slice], user.slice/user-1000.slice/session-29.scope @188MB/s [pattern], system.slice @151MB/s [slice], system.slice/overview.service @111MB/s [no pattern], system.slice/nix-daemon.service @19MB/s [pattern]
Nov 28 11:19:59 evo-x2 memory-emergency-guard-check[1181739]: IO-PAUSE skip: pgid 220938 in user.slice/user-1000.slice/session-29.scope was not I/O-stalled in the trip sample (0 of 9 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (4 groups in this cgroup)
Nov 28 11:19:59 evo-x2 memory-emergency-guard-check[1181739]: IO-PAUSE skip: pgid 221251 in user.slice/user-1000.slice/session-29.scope holds a controlling TTY — owner-interactive work is never pausable
Nov 28 11:19:59 evo-x2 memory-emergency-guard-check[1181739]: IO-PAUSE skip: pgid 224109 in user.slice/user-1000.slice/session-29.scope holds a controlling TTY — owner-interactive work is never pausable
Nov 28 11:19:59 evo-x2 memory-emergency-guard-check[1181739]: MEMORY EMERGENCY IO-PAUSE (trip #13910, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (2 matching process group(s) hold a controlling TTY, owner-interactive work is never pausable; movers: user.slice @204MB/s [slice], user.slice/user-1000.slice @201MB/s [slice], user.slice/user-1000.slice/session-29.scope @188MB/s [pattern], system.slice @151MB/s [slice], system.slice/overview.service @111MB/s [no pattern], system.slice/nix-daemon.service @19MB/s [pattern])
Nov 28 11:20:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:20:00 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.093s CPU time over 13.342s wall clock time, 18.6M memory peak, 136K read from disk, 348K written to disk.
Nov 28 11:20:17 evo-x2 memory-emergency-guard-check[1208483]: MEMORY EMERGENCY still active (I/O PSI some avg60=45.75% sustained (max disk busy 99.5%, MemAvailable=60.9% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Nov 28 11:20:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:20:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:21:04 evo-x2 post-crash-calm-gate[1252191]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Nov 28 11:21:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:21:19 evo-x2 post-crash-calm-gate[1265605]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Nov 28 11:21:34 evo-x2 post-crash-calm-gate[1276502]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 1 min ago (window 60 min).
Nov 28 11:21:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:21:49 evo-x2 post-crash-calm-gate[1287551]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Nov 28 11:22:04 evo-x2 post-crash-calm-gate[1303018]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Nov 28 11:22:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:22:19 evo-x2 post-crash-calm-gate[1310148]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Nov 28 11:22:34 evo-x2 post-crash-calm-gate[1323118]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 2 min ago (window 60 min).
Nov 28 11:22:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:22:49 evo-x2 post-crash-calm-gate[1340644]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Nov 28 11:23:04 evo-x2 post-crash-calm-gate[1353587]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Nov 28 11:23:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:23:19 evo-x2 post-crash-calm-gate[1376397]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 3 min ago (window 60 min).
Nov 28 11:23:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:23:49 evo-x2 post-crash-calm-gate[1394094]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Nov 28 11:24:04 evo-x2 post-crash-calm-gate[1400287]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Nov 28 11:24:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:24:19 evo-x2 post-crash-calm-gate[1411673]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Nov 28 11:24:34 evo-x2 post-crash-calm-gate[1423784]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 4 min ago (window 60 min).
Nov 28 11:24:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:24:49 evo-x2 post-crash-calm-gate[1445729]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Nov 28 11:25:04 evo-x2 post-crash-calm-gate[1463894]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Nov 28 11:25:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:25:19 evo-x2 post-crash-calm-gate[1476914]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Nov 28 11:25:34 evo-x2 post-crash-calm-gate[1490815]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Nov 28 11:25:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:25:50 evo-x2 post-crash-calm-gate[1506037]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 6 min ago (window 60 min).
Nov 28 11:26:05 evo-x2 post-crash-calm-gate[1524042]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 6 min ago (window 60 min).
Nov 28 11:26:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:26:20 evo-x2 post-crash-calm-gate[1539502]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 6 min ago (window 60 min).
Nov 28 11:26:35 evo-x2 post-crash-calm-gate[1552961]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 6 min ago (window 60 min).
Nov 28 11:26:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:26:50 evo-x2 post-crash-calm-gate[1562551]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Nov 28 11:26:56 evo-x2 systemnix-deploy-tail[1567132]: ✗ memory-emergency-guard tripped 10× in the last 60 min — episodic IO-storm window (freeze #5 class)
Nov 28 11:27:05 evo-x2 post-crash-calm-gate[1569597]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Nov 28 11:27:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:27:20 evo-x2 post-crash-calm-gate[1580831]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Nov 28 11:27:35 evo-x2 post-crash-calm-gate[1609353]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Nov 28 11:27:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:27:50 evo-x2 post-crash-calm-gate[1629438]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 8 min ago (window 60 min).
Nov 28 11:28:05 evo-x2 post-crash-calm-gate[1641517]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 8 min ago (window 60 min).
Nov 28 11:28:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:28:20 evo-x2 post-crash-calm-gate[1656838]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 8 min ago (window 60 min).
Nov 28 11:28:35 evo-x2 post-crash-calm-gate[1672087]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 8 min ago (window 60 min).
Nov 28 11:28:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:28:50 evo-x2 post-crash-calm-gate[1685269]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Nov 28 11:29:05 evo-x2 post-crash-calm-gate[1698147]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Nov 28 11:29:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:29:20 evo-x2 post-crash-calm-gate[1713971]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Nov 28 11:29:35 evo-x2 post-crash-calm-gate[1720079]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Nov 28 11:29:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:29:50 evo-x2 post-crash-calm-gate[1730005]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Nov 28 11:30:05 evo-x2 post-crash-calm-gate[1739895]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Nov 28 11:30:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:30:20 evo-x2 post-crash-calm-gate[1751315]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Nov 28 11:30:35 evo-x2 post-crash-calm-gate[1758869]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Nov 28 11:30:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:30:50 evo-x2 post-crash-calm-gate[1769378]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Nov 28 11:31:05 evo-x2 post-crash-calm-gate[1777620]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Nov 28 11:31:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:31:21 evo-x2 post-crash-calm-gate[1786574]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Nov 28 11:31:36 evo-x2 post-crash-calm-gate[1797779]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Nov 28 11:31:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:31:51 evo-x2 post-crash-calm-gate[1812904]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 12 min ago (window 60 min).
Nov 28 11:32:06 evo-x2 post-crash-calm-gate[1825694]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 12 min ago (window 60 min).
Nov 28 11:32:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:32:21 evo-x2 post-crash-calm-gate[1836310]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 12 min ago (window 60 min).
Nov 28 11:32:36 evo-x2 post-crash-calm-gate[1844879]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 12 min ago (window 60 min).
Nov 28 11:32:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:32:51 evo-x2 post-crash-calm-gate[1857471]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 13 min ago (window 60 min).
Nov 28 11:33:06 evo-x2 post-crash-calm-gate[1869472]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 13 min ago (window 60 min).
Nov 28 11:33:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:33:21 evo-x2 post-crash-calm-gate[1884918]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 13 min ago (window 60 min).
Nov 28 11:33:36 evo-x2 post-crash-calm-gate[1897339]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 13 min ago (window 60 min).
Nov 28 11:33:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:33:51 evo-x2 post-crash-calm-gate[1923284]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 14 min ago (window 60 min).
Nov 28 11:34:06 evo-x2 post-crash-calm-gate[1928681]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 14 min ago (window 60 min).
Nov 28 11:34:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:34:21 evo-x2 post-crash-calm-gate[1938518]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 14 min ago (window 60 min).
Nov 28 11:34:36 evo-x2 post-crash-calm-gate[1944406]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 14 min ago (window 60 min).
Nov 28 11:34:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:34:51 evo-x2 post-crash-calm-gate[1955176]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 15 min ago (window 60 min).
Nov 28 11:35:06 evo-x2 post-crash-calm-gate[1964418]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 15 min ago (window 60 min).
Nov 28 11:35:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:35:21 evo-x2 post-crash-calm-gate[1972874]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 15 min ago (window 60 min).
Nov 28 11:35:36 evo-x2 post-crash-calm-gate[1978531]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 15 min ago (window 60 min).
Nov 28 11:35:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:35:51 evo-x2 post-crash-calm-gate[1987571]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 16 min ago (window 60 min).
Nov 28 11:36:06 evo-x2 post-crash-calm-gate[1992651]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 16 min ago (window 60 min).
Nov 28 11:36:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:36:21 evo-x2 post-crash-calm-gate[2000538]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 16 min ago (window 60 min).
Nov 28 11:36:36 evo-x2 post-crash-calm-gate[2007119]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 16 min ago (window 60 min).
Nov 28 11:36:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:36:51 evo-x2 post-crash-calm-gate[2019744]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 17 min ago (window 60 min).
Nov 28 11:37:06 evo-x2 post-crash-calm-gate[2026494]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 17 min ago (window 60 min).
Nov 28 11:37:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:37:21 evo-x2 post-crash-calm-gate[2034189]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 17 min ago (window 60 min).
Nov 28 11:37:36 evo-x2 post-crash-calm-gate[2037304]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 17 min ago (window 60 min).
Nov 28 11:37:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:37:51 evo-x2 post-crash-calm-gate[2044926]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 18 min ago (window 60 min).
Nov 28 11:38:06 evo-x2 post-crash-calm-gate[2050207]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 18 min ago (window 60 min).
Nov 28 11:38:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:38:21 evo-x2 post-crash-calm-gate[2059718]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 18 min ago (window 60 min).
Nov 28 11:38:36 evo-x2 post-crash-calm-gate[2064081]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 18 min ago (window 60 min).
Nov 28 11:38:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:38:51 evo-x2 post-crash-calm-gate[2077962]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 19 min ago (window 60 min).
Nov 28 11:39:06 evo-x2 post-crash-calm-gate[2081529]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 19 min ago (window 60 min).
Nov 28 11:39:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:39:21 evo-x2 post-crash-calm-gate[2088511]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 19 min ago (window 60 min).
Nov 28 11:39:36 evo-x2 post-crash-calm-gate[2094133]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 19 min ago (window 60 min).
Nov 28 11:39:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:39:51 evo-x2 post-crash-calm-gate[2100574]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 20 min ago (window 60 min).
Nov 28 11:40:06 evo-x2 post-crash-calm-gate[2106596]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 20 min ago (window 60 min).
Nov 28 11:40:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:40:21 evo-x2 post-crash-calm-gate[2120380]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 20 min ago (window 60 min).
Nov 28 11:40:36 evo-x2 post-crash-calm-gate[2133125]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 20 min ago (window 60 min).
Nov 28 11:40:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:40:51 evo-x2 post-crash-calm-gate[2148810]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 21 min ago (window 60 min).
Nov 28 11:41:06 evo-x2 post-crash-calm-gate[2153205]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 21 min ago (window 60 min).
Nov 28 11:41:09 evo-x2 sudo[2157827]:     lars : PWD=/home/lars/projects/SystemNix ; USER=root ; COMMAND=/run/current-system/sw/bin/journalctl -b -1 -u memory-emergency-guard --since '2026-11-28 10:30:00' --no-pager -o short
Nov 28 11:41:14 evo-x2 sudo[2160154]:     lars : PWD=/home/lars/projects/SystemNix ; USER=root ; COMMAND=/run/current-system/sw/bin/journalctl -b -1 -u memory-emergency-guard --since '2026-11-28 09:40:00' --no-pager -o short
Nov 28 11:41:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:41:21 evo-x2 post-crash-calm-gate[2167115]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 21 min ago (window 60 min).
Nov 28 11:41:37 evo-x2 post-crash-calm-gate[2174746]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 21 min ago (window 60 min).
Nov 28 11:41:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:41:51 evo-x2 post-crash-calm-gate[2182680]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 22 min ago (window 60 min).
Nov 28 11:42:06 evo-x2 post-crash-calm-gate[2189407]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 22 min ago (window 60 min).
Nov 28 11:42:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:42:21 evo-x2 post-crash-calm-gate[2196961]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 22 min ago (window 60 min).
Nov 28 11:42:36 evo-x2 post-crash-calm-gate[2202003]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 22 min ago (window 60 min).
Nov 28 11:42:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:42:51 evo-x2 post-crash-calm-gate[2213516]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 23 min ago (window 60 min).
Nov 28 11:43:06 evo-x2 post-crash-calm-gate[2219464]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 23 min ago (window 60 min).
Nov 28 11:43:08 evo-x2 sudo[2220996]:     lars : PWD=/home/lars/projects/SystemNix ; USER=root ; COMMAND=/run/current-system/sw/bin/journalctl -b -1 -u memory-emergency-guard --since '2026-11-28 10:40:00' --no-pager -o cat
Nov 28 11:43:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:43:21 evo-x2 post-crash-calm-gate[2228907]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 23 min ago (window 60 min).
Nov 28 11:43:36 evo-x2 post-crash-calm-gate[2233652]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 23 min ago (window 60 min).
Nov 28 11:43:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:43:51 evo-x2 post-crash-calm-gate[2240257]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 24 min ago (window 60 min).
Nov 28 11:44:06 evo-x2 post-crash-calm-gate[2245223]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 24 min ago (window 60 min).
Nov 28 11:44:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:44:22 evo-x2 post-crash-calm-gate[2251170]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 24 min ago (window 60 min).
Nov 28 11:44:37 evo-x2 post-crash-calm-gate[2256247]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 24 min ago (window 60 min).
Nov 28 11:44:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:44:52 evo-x2 post-crash-calm-gate[2264919]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 25 min ago (window 60 min).
Nov 28 11:45:07 evo-x2 post-crash-calm-gate[2269403]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 25 min ago (window 60 min).
Nov 28 11:45:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:45:22 evo-x2 post-crash-calm-gate[2274226]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 25 min ago (window 60 min).
Nov 28 11:45:37 evo-x2 post-crash-calm-gate[2277970]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 25 min ago (window 60 min).
Nov 28 11:45:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:45:52 evo-x2 post-crash-calm-gate[2282665]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 26 min ago (window 60 min).
Nov 28 11:46:07 evo-x2 post-crash-calm-gate[2288202]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 26 min ago (window 60 min).
Nov 28 11:46:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:46:37 evo-x2 post-crash-calm-gate[2305797]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 26 min ago (window 60 min).
Nov 28 11:46:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:46:52 evo-x2 post-crash-calm-gate[2320623]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 27 min ago (window 60 min).
Nov 28 11:47:07 evo-x2 post-crash-calm-gate[2347983]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 27 min ago (window 60 min).
Nov 28 11:47:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:47:22 evo-x2 post-crash-calm-gate[2355962]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 27 min ago (window 60 min).
Nov 28 11:47:37 evo-x2 post-crash-calm-gate[2364618]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 27 min ago (window 60 min).
Nov 28 11:47:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:48:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:48:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:49:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:49:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:50:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:50:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:51:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:51:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:52:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:52:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:53:11 evo-x2 gatus[128387]: 2026/11/28 11:53:11 [watchdog.handleAlertsToResolve] Failed to send an alert for endpoint with key=monitoring_memory-emergency-guard: Post "http://localhost:8088/api/ingest": context deadline exceeded (Client.Timeout exceeded while awaiting headers)
Nov 28 11:53:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:53:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:54:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:54:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:55:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:56:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:56:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:57:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:57:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:58:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:58:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:59:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 11:59:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:00:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:00:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:01:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:01:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:02:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:02:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:03:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:03:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:04:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:04:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:05:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:05:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:06:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:06:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:07:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:07:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:08:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:08:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:09:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:09:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:10:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:10:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:11:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:11:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:12:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:12:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:13:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:13:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:14:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:14:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:15:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:15:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:16:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:16:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:17:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:17:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:18:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:18:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:19:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:19:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:20:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:20:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:21:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:21:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:22:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:22:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:23:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:23:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:24:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:24:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:25:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:25:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:26:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:26:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:27:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:27:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:28:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:28:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:29:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:29:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:30:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:30:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:31:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:31:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:32:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:32:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:33:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:33:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:34:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:34:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:35:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:36:04 evo-x2 memory-emergency-guard-check[3969613]: MEMORY EMERGENCY IO-TOP (trip #13911, zone 6, 3s sample): system.slice @21MB/s [slice], system.slice/run-p3969962-i4018789.service @11MB/s [no pattern], system.slice/clickhouse.service @4MB/s [no pattern], system.slice/media-atlas.service @3MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern], system.slice/gatus.service @1MB/s [no pattern]
Nov 28 12:36:04 evo-x2 memory-emergency-guard-check[3969613]: MEMORY EMERGENCY IO-PAUSE (trip #13911, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (5 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @21MB/s [slice], system.slice/run-p3969962-i4018789.service @11MB/s [no pattern], system.slice/clickhouse.service @4MB/s [no pattern], system.slice/media-atlas.service @3MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern], system.slice/gatus.service @1MB/s [no pattern])
Nov 28 12:36:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:36:04 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.488s CPU time over 4.576s wall clock time, 22.3M memory peak, 36K read from disk, 224K written to disk.
Nov 28 12:36:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:37:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:37:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:38:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:38:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:39:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:39:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:40:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:40:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:41:03 evo-x2 gatus[128387]: 2026/11/28 12:41:03 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Nov 28 12:41:03 evo-x2 gatus[128387]: 2026/11/28 12:41:03 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Nov 28 12:41:06 evo-x2 memory-emergency-guard-check[4078056]: MEMORY EMERGENCY IO-TOP (trip #13912, zone 6, 3s sample): system.slice @4MB/s [slice], system.slice/media-atlas.service @3MB/s [no pattern], system.slice/papdashboard.service @1MB/s [no pattern], system.slice/gatus.service @0MB/s [no pattern], system.slice/clickhouse.service @0MB/s [no pattern], user.slice @0MB/s [slice]
Nov 28 12:41:06 evo-x2 memory-emergency-guard-check[4078056]: MEMORY EMERGENCY IO-PAUSE (trip #13912, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (1 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @4MB/s [slice], system.slice/media-atlas.service @3MB/s [no pattern], system.slice/papdashboard.service @1MB/s [no pattern], system.slice/gatus.service @0MB/s [no pattern], system.slice/clickhouse.service @0MB/s [no pattern], user.slice @0MB/s [slice])
Nov 28 12:41:06 evo-x2 memory-emergency-guard-check[4078056]: MEMORY EMERGENCY SEV1 IO-PAUSE DISARMED (trip #13912, zone 6): 3 consecutive zone-6 trips matched NO pausable tree (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — the IO-PAUSE action is structurally disarmed; extend ioPause.cgroupPatterns to the attributed writer
Nov 28 12:41:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:41:06 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.423s CPU time over 3.543s wall clock time, 21.8M memory peak, 216K written to disk.
Nov 28 12:41:08 evo-x2 systemd[4476]: Started [systemd-run] /nix/store/jrbrr93d8zj7np9ss67p1kh9yjf3ppbc-libnotify-0.8.9/bin/notify-send -u normal -t 30000 "SEV1: IO-PAUSE DISARMED" "memory-emergency-guard zone-6 IO-PAUSE matched NO pausable tree 3 trips in a row — the storm writer is outside every ioPause.cgroupPattern and the guard CANNOT shed IO. Extend the patterns to the attributed writer (journalctl -u memory-emergency-guard | grep 'IO-PAUSE').".
Nov 28 12:41:33 evo-x2 memory-emergency-guard-check[4093496]: MEMORY EMERGENCY still active (I/O PSI some avg60=41.97% sustained (max disk busy 96.1%, MemAvailable=64.2% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (31s < 150s, 119s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Nov 28 12:41:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:42:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:42:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:43:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:43:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:44:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:44:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:45:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:45:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:46:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:46:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:47:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:47:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:48:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:48:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:49:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:49:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:50:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:50:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:51:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:51:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:52:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:52:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:53:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:53:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:54:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:54:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:55:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:55:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:56:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:56:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:57:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:57:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:58:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:58:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:59:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 12:59:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:00:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:00:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:01:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:01:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:02:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:02:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:03:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:03:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:04:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:04:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:05:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:05:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:06:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:06:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:07:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:07:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:08:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:08:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:09:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:09:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:10:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:10:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:11:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:11:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:12:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:12:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:13:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:13:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:14:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:14:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:15:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:15:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:16:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:17:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:17:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:18:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:18:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:19:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:19:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:20:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:20:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:21:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:21:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:22:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:22:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:23:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:23:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:24:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:24:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:25:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:25:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:26:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:26:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:27:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:27:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:28:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:28:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:29:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:29:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:30:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:30:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:31:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:31:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:32:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:32:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:33:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:33:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:34:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:34:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:35:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:35:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:36:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:36:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:37:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:37:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:38:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:38:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:39:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:39:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:40:00 evo-x2 btrbk-admission[2215368]: REFUSE: btrbk-forgejo — memory-emergency-guard tripped 58 min ago (window 60 min).
Nov 28 13:40:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:40:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:41:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:41:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:42:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:42:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:43:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:43:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:44:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:44:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:45:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:45:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:46:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:46:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:47:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:47:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:48:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:48:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:49:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:49:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:50:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:50:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:51:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:51:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:52:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:52:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:53:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:53:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:54:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:54:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:55:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:55:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:56:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:56:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:57:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:57:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:58:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:58:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:59:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 13:59:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:00:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:00:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:01:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:01:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:02:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:02:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:03:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:03:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:04:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:04:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:05:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:05:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:06:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:06:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:07:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:07:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:08:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:08:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:09:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:09:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:10:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:10:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:11:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:11:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:12:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:12:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:13:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:13:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:14:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:14:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:15:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:15:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:16:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:16:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:17:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:17:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:18:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:19:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:19:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:20:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:20:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:21:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:21:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:22:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:22:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:23:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:23:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:24:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:24:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:25:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:25:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:26:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:26:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:27:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:27:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:28:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:28:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:29:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:29:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:30:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:30:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:31:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:31:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:32:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:32:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:33:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:33:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:34:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:34:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:35:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:35:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:36:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:36:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:37:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:37:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:38:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:38:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:39:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:39:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:40:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:40:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:41:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:41:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:42:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:42:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:43:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:43:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:44:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:44:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:45:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:45:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:46:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:46:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:47:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:47:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:48:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:48:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:49:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:49:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:50:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:50:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:51:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:51:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:52:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:52:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:53:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:53:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:54:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:54:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:55:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:55:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:56:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:56:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:57:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:57:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:58:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:58:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:59:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 14:59:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:00:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:00:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:01:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:01:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:02:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:02:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:03:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:03:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:04:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:04:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:05:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:05:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:06:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:06:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:07:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:07:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:08:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:08:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:09:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:09:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:10:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:10:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:11:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:11:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:12:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:12:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:13:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:13:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:14:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:14:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:15:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:15:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:16:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:16:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:17:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:17:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:18:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:18:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:19:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:19:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:20:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:20:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:21:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:21:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:22:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:22:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:23:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:23:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:24:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:25:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:25:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:26:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:26:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:27:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:27:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:28:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:28:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:29:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:29:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:30:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:30:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:31:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:31:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:32:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:32:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:33:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:33:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:34:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:34:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:35:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:35:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:36:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:36:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:37:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:37:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:38:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:38:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:39:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:39:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:40:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:40:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:41:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:41:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:42:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:42:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:43:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:43:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:44:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:44:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:45:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:45:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:46:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:46:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:47:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:47:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:48:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:48:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:49:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:49:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:50:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:50:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:51:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:51:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:52:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:52:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:53:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:53:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:54:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:54:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:55:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:55:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:56:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:56:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:57:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:57:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:58:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:58:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:59:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 15:59:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:00:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:00:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:01:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:01:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:02:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:02:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:03:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:04:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:04:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:05:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:05:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:06:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:06:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:07:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:07:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:08:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:08:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:09:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:09:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:10:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:10:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:11:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:11:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:12:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:12:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:13:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:13:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:14:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:14:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:15:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:15:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:16:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:16:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:17:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:17:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:18:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:18:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:19:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:19:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:20:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:20:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:21:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:21:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:22:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:22:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:23:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:23:20 evo-x2 gatus[128387]: 2026/11/28 16:23:20 [watchdog.monitorEndpoint] Canceling current execution of group=Monitoring; endpoint=Memory Emergency Guard; key=monitoring_memory-emergency-guard
Nov 28 16:23:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:24:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:24:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:25:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:25:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:26:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:26:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:27:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:27:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:28:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:28:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:29:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:29:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:30:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:30:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:31:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:31:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:32:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:32:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:33:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:33:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:34:15 evo-x2 memory-emergency-guard-check[1482394]: MEMORY EMERGENCY IO-TOP (trip #13913, zone 6, 3s sample): system.slice @272MB/s [slice], system.slice/overview.service @67MB/s [no pattern], system.slice/nix-daemon.service @46MB/s [pattern], system.slice/crowdsec.service @30MB/s [no pattern], system.slice/inboxclean-canary-metrics.service @30MB/s [no pattern], system.slice/mail-relay-verdicts.service @24MB/s [no pattern]
Nov 28 16:34:15 evo-x2 memory-emergency-guard-check[1482394]: MEMORY EMERGENCY IO-PAUSE (trip #13913, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (30 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @272MB/s [slice], system.slice/overview.service @67MB/s [no pattern], system.slice/nix-daemon.service @46MB/s [pattern], system.slice/crowdsec.service @30MB/s [no pattern], system.slice/inboxclean-canary-metrics.service @30MB/s [no pattern], system.slice/mail-relay-verdicts.service @24MB/s [no pattern])
Nov 28 16:34:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:34:15 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.149s CPU time over 4.741s wall clock time, 18.9M memory peak, 120K read from disk, 240K written to disk.
Nov 28 16:34:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:35:12 evo-x2 memory-emergency-guard-check[1569544]: MEMORY EMERGENCY still active (I/O PSI some avg60=41.94% sustained (max disk busy 100.0%, MemAvailable=34.5% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (60s < 150s, 90s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Nov 28 16:35:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:35:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:36:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:36:46 evo-x2 memory-emergency-guard-check[1642159]: MEMORY EMERGENCY IO-TOP (trip #13914, zone 6, 3s sample): system.slice @266MB/s [slice], system.slice/nix-daemon.service @112MB/s [pattern], system.slice/overview.service @101MB/s [no pattern], user.slice @50MB/s [slice], user.slice/user-1000.slice @50MB/s [slice], system.slice/llama-vlm-cap-idle.service @38MB/s [no pattern]
Nov 28 16:36:46 evo-x2 memory-emergency-guard-check[1642159]: IO-PAUSE skip: pgid 937726 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (16 groups in this cgroup)
Nov 28 16:36:46 evo-x2 memory-emergency-guard-check[1642159]: IO-PAUSE skip: pgid 1121693 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (16 groups in this cgroup)
Nov 28 16:36:46 evo-x2 memory-emergency-guard-check[1642159]: IO-PAUSE skip: pgid 1257117 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (16 groups in this cgroup)
Nov 28 16:36:46 evo-x2 memory-emergency-guard-check[1642159]: IO-PAUSE skip: pgid 1448084 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (16 groups in this cgroup)
Nov 28 16:36:46 evo-x2 memory-emergency-guard-check[1642159]: IO-PAUSE skip: pgid 1520401 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (16 groups in this cgroup)
Nov 28 16:36:46 evo-x2 memory-emergency-guard-check[1642159]: IO-PAUSE skip: pgid 1573110 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (16 groups in this cgroup)
Nov 28 16:36:46 evo-x2 memory-emergency-guard-check[1642159]: IO-PAUSE skip: pgid 1599504 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (16 groups in this cgroup)
Nov 28 16:36:46 evo-x2 memory-emergency-guard-check[1642159]: IO-PAUSE skip: pgid 1627750 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (16 groups in this cgroup)
Nov 28 16:36:46 evo-x2 memory-emergency-guard-check[1642159]: IO-PAUSE skip: pgid 1634655 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (16 groups in this cgroup)
Nov 28 16:36:46 evo-x2 memory-emergency-guard-check[1642159]: IO-PAUSE skip: pgid 1642498 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (16 groups in this cgroup)
Nov 28 16:36:46 evo-x2 memory-emergency-guard-check[1642159]: IO-PAUSE skip: pgid 1644331 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (16 groups in this cgroup)
Nov 28 16:36:46 evo-x2 memory-emergency-guard-check[1642159]: IO-PAUSE skip: pgid 1646159 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (16 groups in this cgroup)
Nov 28 16:36:46 evo-x2 memory-emergency-guard-check[1642159]: IO-PAUSE skip: pgid 1646347 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (16 groups in this cgroup)
Nov 28 16:36:52 evo-x2 memory-emergency-guard-check[1642159]: MEMORY EMERGENCY IO-PAUSE (trip #13914, zone 6): SIGSTOPped 3 headless driver process group(s) 1565118 1630206 1630677 [drivers: system.slice/nix-daemon.service(pgid 1565118, D 3/6) system.slice/nix-daemon.service(pgid 1630206, D 5/6) system.slice/nix-daemon.service(pgid 1630677, D 5/6) ] — sockets stay SERVING; attribution: system.slice +29034MB, system.slice/nix-daemon.service +8533MB, system.slice/overview.service +5978MB; auto-resume at io PSI avg60 < 20% sustained 600s, hard cap 3600s
Nov 28 16:36:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:36:53 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.945s CPU time over 11.457s wall clock time, 18.1M memory peak, 3.2M read from disk, 188K written to disk.
Nov 28 16:37:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:37:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:38:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:38:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:39:17 evo-x2 memory-emergency-guard-check[1806882]: MEMORY EMERGENCY IO-TOP (trip #13915, zone 6, 3s sample): system.slice @162MB/s [slice], system.slice/system-health-metrics.service @80MB/s [pattern], system.slice/nix-daemon.service @32MB/s [pattern], system.slice/forgejo-runner-evo\x2dx2-cache-repair.service @16MB/s [no pattern], system.slice/btrfs-balance-watch.service @11MB/s [no pattern], system.slice/niri-health-metrics.service @10MB/s [no pattern]
Nov 28 16:39:17 evo-x2 memory-emergency-guard-check[1806882]: IO-PAUSE skip: pgid 1785541 in system.slice/system-health-metrics.service was not I/O-stalled in the trip sample (1 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (12 groups in this cgroup)
Nov 28 16:39:31 evo-x2 memory-emergency-guard-check[1806882]: MEMORY EMERGENCY IO-PAUSE (trip #13915, zone 6): SIGSTOPped 8 headless driver process group(s) 1796827 1796828 1796830 1796837 1796846 1796848 1796849 1796850 [drivers: system.slice/system-health-metrics.service(pgid 1796827, D 8/8) system.slice/system-health-metrics.service(pgid 1796828, D 7/8) system.slice/system-health-metrics.service(pgid 1796830, D 7/8) system.slice/system-health-metrics.service(pgid 1796837, D 8/8) system.slice/system-health-metrics.service(pgid 1796846, D 7/8) system.slice/system-health-metrics.service(pgid 1796848, D 8/8) system.slice/system-health-metrics.service(pgid 1796849, D 8/8) system.slice/system-health-metrics.service(pgid 1796850, D 7/8) ] — sockets stay SERVING; attribution: system.slice +30906MB, system.slice/nix-daemon.service +7705MB, system.slice/overview.service +6125MB; auto-resume at io PSI avg60 < 20% sustained 600s, hard cap 3600s; the pause cap (8 groups) is reached, further drivers stay running until a later trip
Nov 28 16:39:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:39:31 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.865s CPU time over 18.240s wall clock time, 19.8M memory peak, 4.3M read from disk, 196K written to disk.
Nov 28 16:39:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:40:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:40:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:41:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:41:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:42:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:42:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:43:18 evo-x2 memory-emergency-guard-check[2027179]: MEMORY EMERGENCY IO-TOP (trip #13916, zone 6, 3s sample): system.slice @198MB/s [slice], system.slice/nix-daemon.service @81MB/s [pattern], system.slice/usb-flap-metrics.service @50MB/s [no pattern], system.slice/llama-vlm-cap-idle.service @45MB/s [no pattern], system.slice/dnsblockd.service @6MB/s [no pattern], user.slice @6MB/s [slice]
Nov 28 16:43:18 evo-x2 memory-emergency-guard-check[2027179]: IO-PAUSE skip: pgid 937726 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (23 groups in this cgroup)
Nov 28 16:43:18 evo-x2 memory-emergency-guard-check[2027179]: IO-PAUSE skip: pgid 1257117 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (23 groups in this cgroup)
Nov 28 16:43:18 evo-x2 memory-emergency-guard-check[2027179]: IO-PAUSE skip: pgid 1520401 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (23 groups in this cgroup)
Nov 28 16:43:18 evo-x2 memory-emergency-guard-check[2027179]: IO-PAUSE skip: pgid 1565118 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (23 groups in this cgroup)
Nov 28 16:43:18 evo-x2 memory-emergency-guard-check[2027179]: IO-PAUSE skip: pgid 1627750 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (23 groups in this cgroup)
Nov 28 16:43:18 evo-x2 memory-emergency-guard-check[2027179]: IO-PAUSE skip: pgid 1630206 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (23 groups in this cgroup)
Nov 28 16:43:18 evo-x2 memory-emergency-guard-check[2027179]: IO-PAUSE skip: pgid 1630677 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (23 groups in this cgroup)
Nov 28 16:43:18 evo-x2 memory-emergency-guard-check[2027179]: IO-PAUSE skip: pgid 1634655 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (23 groups in this cgroup)
Nov 28 16:43:18 evo-x2 memory-emergency-guard-check[2027179]: IO-PAUSE skip: pgid 1673447 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (23 groups in this cgroup)
Nov 28 16:43:18 evo-x2 memory-emergency-guard-check[2027179]: IO-PAUSE skip: pgid 1803884 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (23 groups in this cgroup)
Nov 28 16:43:18 evo-x2 memory-emergency-guard-check[2027179]: IO-PAUSE skip: pgid 1868475 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (23 groups in this cgroup)
Nov 28 16:43:18 evo-x2 memory-emergency-guard-check[2027179]: IO-PAUSE skip: pgid 1985662 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (23 groups in this cgroup)
Nov 28 16:43:18 evo-x2 memory-emergency-guard-check[2027179]: IO-PAUSE skip: pgid 1988095 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (23 groups in this cgroup)
Nov 28 16:43:18 evo-x2 memory-emergency-guard-check[2027179]: IO-PAUSE skip: pgid 2016044 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (23 groups in this cgroup)
Nov 28 16:43:43 evo-x2 memory-emergency-guard-check[2027179]: MEMORY EMERGENCY IO-PAUSE (trip #13916, zone 6): SIGSTOPped 8 headless driver process group(s) 1722514 1746989 1942890 1982262 1988618 1991190 2013431 2017486 [drivers: system.slice/nix-daemon.service(pgid 1722514, D 46/8) system.slice/nix-daemon.service(pgid 1746989, D 8/8) system.slice/nix-daemon.service(pgid 1942890, D 7/8) system.slice/nix-daemon.service(pgid 1982262, D 8/8) system.slice/nix-daemon.service(pgid 1988618, D 8/8) system.slice/nix-daemon.service(pgid 1991190, D 22/8) system.slice/nix-daemon.service(pgid 2013431, D 105/8) system.slice/nix-daemon.service(pgid 2017486, D 113/8) ] — sockets stay SERVING; attribution: system.slice +28870MB, system.slice/nix-daemon.service +13238MB, user.slice +8995MB; auto-resume at io PSI avg60 < 20% sustained 600s, hard cap 3600s; the pause cap (8 groups) is reached, further drivers stay running until a later trip
Nov 28 16:43:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:43:43 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.497s CPU time over 28.836s wall clock time, 22.5M memory peak, 15.6M read from disk, 308K written to disk.
Nov 28 16:43:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:44:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:44:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:45:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:45:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:46:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:46:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:47:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:47:45 evo-x2 memory-emergency-guard-check[2239401]: MEMORY EMERGENCY io escalation: 3 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Nov 28 16:47:48 evo-x2 memory-emergency-guard-check[2239401]: MEMORY EMERGENCY IO-TOP (trip #13917, zone 6, 3s sample): user.slice @134MB/s [slice], user.slice/user-975.slice @96MB/s [slice], user.slice/user-975.slice/user@975.service @96MB/s [no pattern], system.slice @88MB/s [slice], system.slice/dnsblockd.service @72MB/s [no pattern], user.slice/user-1000.slice @38MB/s [slice]
Nov 28 16:47:48 evo-x2 memory-emergency-guard-check[2239401]: IO-PAUSE skip: pgid 2802436 in user.slice/user-1000.slice/session-457.scope was not I/O-stalled in the trip sample (0 of 10 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (3 groups in this cgroup)
Nov 28 16:47:48 evo-x2 memory-emergency-guard-check[2239401]: IO-PAUSE skip: pgid 2802947 in user.slice/user-1000.slice/session-457.scope holds a controlling TTY — owner-interactive work is never pausable
Nov 28 16:47:48 evo-x2 memory-emergency-guard-check[2239401]: IO-PAUSE skip: pgid 2813405 in user.slice/user-1000.slice/session-457.scope holds a controlling TTY — owner-interactive work is never pausable
Nov 28 16:47:48 evo-x2 memory-emergency-guard-check[2239401]: MEMORY EMERGENCY IO-PAUSE (trip #13917, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1795880202), no action this cycle — pressure persists under an already-paused tree (2 matching process group(s) hold a controlling TTY, owner-interactive work is never pausable; movers: user.slice @134MB/s [slice], user.slice/user-975.slice @96MB/s [slice], user.slice/user-975.slice/user@975.service @96MB/s [no pattern], system.slice @88MB/s [slice], system.slice/dnsblockd.service @72MB/s [no pattern], user.slice/user-1000.slice @38MB/s [slice])
Nov 28 16:47:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:47:48 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.207s CPU time over 3.942s wall clock time, 20.9M memory peak, 232K written to disk.
Nov 28 16:48:15 evo-x2 memory-emergency-guard-check[2260642]: MEMORY EMERGENCY still active (I/O PSI some avg60=40.38% sustained (max disk busy 100.0%, MemAvailable=59.8% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Nov 28 16:48:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:48:45 evo-x2 memory-emergency-guard-check[2272953]: GUARD CHURN-REARM HELD: io PSI some avg60=39.00% is under the 40% bar but the churn units were stopped 61s ago (minimum 150s): the stop holds for one IO action cooldown
Nov 28 16:48:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:49:15 evo-x2 memory-emergency-guard-check[2284479]: GUARD CHURN-REARM HELD: io PSI some avg60=39.90% is under the 40% bar but the churn units were stopped 91s ago (minimum 150s): the stop holds for one IO action cooldown
Nov 28 16:49:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:49:45 evo-x2 memory-emergency-guard-check[2303406]: GUARD CHURN-REARM HELD: io PSI some avg60=39.35% is under the 40% bar but the churn units were stopped 121s ago (minimum 150s): the stop holds for one IO action cooldown
Nov 28 16:49:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:50:15 evo-x2 memory-emergency-guard-check[2320911]: MEMORY EMERGENCY io drained (io PSI some avg60=39.97% < 40%) — churn units re-armed (re-arm #619)
Nov 28 16:50:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:50:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:51:15 evo-x2 memory-emergency-guard-check[2348878]: MEMORY EMERGENCY io escalation: 4 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Nov 28 16:51:18 evo-x2 memory-emergency-guard-check[2348878]: MEMORY EMERGENCY IO-TOP (trip #13918, zone 6, 3s sample): system.slice @15MB/s [slice], system.slice/monitor365-server.service @8MB/s [pattern], user.slice/user-1000.slice @4MB/s [slice], user.slice @4MB/s [slice], system.slice/llama-vlm-cap.service @2MB/s [pattern], system.slice/crm-server.service @2MB/s [pattern]
Nov 28 16:51:18 evo-x2 memory-emergency-guard-check[2348878]: MEMORY EMERGENCY IO-PAUSE (trip #13918, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1795880202), no action this cycle — pressure persists under an already-paused tree (25 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @15MB/s [slice], system.slice/monitor365-server.service @8MB/s [pattern], user.slice/user-1000.slice @4MB/s [slice], user.slice @4MB/s [slice], system.slice/llama-vlm-cap.service @2MB/s [pattern], system.slice/crm-server.service @2MB/s [pattern])
Nov 28 16:51:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:51:19 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.090s CPU time over 3.842s wall clock time, 21.2M memory peak, 216K written to disk.
Nov 28 16:51:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:52:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:52:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:53:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:53:47 evo-x2 memory-emergency-guard-check[2428474]: MEMORY EMERGENCY io escalation: 5 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Nov 28 16:53:49 evo-x2 memory-emergency-guard-check[2428474]: MEMORY EMERGENCY IO-TOP (trip #13919, zone 6, 3s sample): system.slice @72MB/s [slice], system.slice/overview.service @60MB/s [no pattern], user.slice/user-1000.slice @7MB/s [slice], user.slice @7MB/s [slice], system.slice/monitor365-server.service @5MB/s [pattern], user.slice/user-1000.slice/session-379.scope @4MB/s [pattern]
Nov 28 16:53:49 evo-x2 memory-emergency-guard-check[2428474]: MEMORY EMERGENCY IO-PAUSE (trip #13919, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1795880202), no action this cycle — pressure persists under an already-paused tree (20 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @72MB/s [slice], system.slice/overview.service @60MB/s [no pattern], user.slice/user-1000.slice @7MB/s [slice], user.slice @7MB/s [slice], system.slice/monitor365-server.service @5MB/s [pattern], user.slice/user-1000.slice/session-379.scope @4MB/s [pattern])
Nov 28 16:53:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:53:49 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.195s CPU time over 3.729s wall clock time, 21M memory peak, 152K written to disk.
Nov 28 16:54:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:55:06 evo-x2 gatus[2300715]: 2026/11/28 16:54:58 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Nov 28 16:55:06 evo-x2 gatus[2300715]: 2026/11/28 16:54:58 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Nov 28 16:54:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:55:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:56:16 evo-x2 memory-emergency-guard-check[2522459]: MEMORY EMERGENCY io escalation: 6 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Nov 28 16:55:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:56:20 evo-x2 memory-emergency-guard-check[2522459]: MEMORY EMERGENCY IO-TOP (trip #13920, zone 6, 3s sample): system.slice @44MB/s [slice], system.slice/overview.service @33MB/s [no pattern], system.slice/systemd-journald.service @3MB/s [no pattern], system.slice/llama-vlm-cap.service @2MB/s [pattern], user.slice/user-1000.slice @2MB/s [slice], user.slice @2MB/s [slice]
Nov 28 16:56:20 evo-x2 memory-emergency-guard-check[2522459]: MEMORY EMERGENCY IO-PAUSE (trip #13920, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1795880202), no action this cycle — pressure persists under an already-paused tree (18 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @44MB/s [slice], system.slice/overview.service @33MB/s [no pattern], system.slice/systemd-journald.service @3MB/s [no pattern], system.slice/llama-vlm-cap.service @2MB/s [pattern], user.slice/user-1000.slice @2MB/s [slice], user.slice @2MB/s [slice])
Nov 28 16:56:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:56:20 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.278s CPU time over 4.009s wall clock time, 22.5M memory peak, 160K written to disk.
Nov 28 16:56:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:56:49 evo-x2 gatus[2300715]: 2026/11/28 16:56:49 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Nov 28 16:56:49 evo-x2 gatus[2300715]: 2026/11/28 16:56:49 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Nov 28 16:57:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:57:47 evo-x2 memory-emergency-guard-check[2585577]: MEMORY EMERGENCY io drained (io PSI some avg60=34.56% < 40%) — churn units re-armed (re-arm #620)
Nov 28 16:57:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:58:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:58:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:59:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 16:59:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:00:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:00:39 evo-x2 gatus[2300715]: 2026/11/28 17:00:39 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Guard Load-Bearing with description='Memory guard is LOAD-BEARING this boot: memory_emergency_guard_trips_this_boot crossed the per-boot threshold — the guard has repeatedly rescued the boot instead of one bounded event (the 2026-09-28 storm ran 432 trips/boot). Containment is working; the STORM DRIVER is the defect. Check, in order: (1) memory_emergency_guard_trips_this_boot + zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution: journalctl -u memory-emergency-guard --since -4h | grep -E 'IO-TOP [(]trip|top io since'; (3) current PSI/memory regime vs the trip thresholds. Do not restart the guard — find and shed the driver load it keeps stopping.' has been TRIGGERED
Nov 28 17:00:39 evo-x2 gatus[2300715]: 2026/11/28 17:00:39 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Load-Bearing with description='Memory guard is LOAD-BEARING this boot: memory_emergency_guard_trips_this_boot crossed the per-boot threshold — the guard has repeatedly rescued the boot instead of one bounded event (the 2026-09-28 storm ran 432 trips/boot). Containment is working; the STORM DRIVER is the defect. Check, in order: (1) memory_emergency_guard_trips_this_boot + zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution: journalctl -u memory-emergency-guard --since -4h | grep -E 'IO-TOP [(]trip|top io since'; (3) current PSI/memory regime vs the trip thresholds. Do not restart the guard — find and shed the driver load it keeps stopping.' has been TRIGGERED
Nov 28 17:00:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:01:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:01:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:02:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:02:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:03:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:03:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:04:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:04:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:05:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:06:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:06:51 evo-x2 memory-emergency-guard-check[3012885]: MEMORY EMERGENCY io escalation: 7 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Nov 28 17:06:54 evo-x2 memory-emergency-guard-check[3012885]: MEMORY EMERGENCY IO-TOP (trip #13921, zone 6, 3s sample): system.slice @76MB/s [slice], system.slice/dnsblockd.service @65MB/s [no pattern], system.slice/crm-server.service @5MB/s [pattern], user.slice @4MB/s [slice], user.slice/user-1000.slice @4MB/s [slice], system.slice/llama-chat.service @3MB/s [pattern]
Nov 28 17:06:55 evo-x2 memory-emergency-guard-check[3012885]: MEMORY EMERGENCY IO-PAUSE (trip #13921, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1795880202), no action this cycle — pressure persists under an already-paused tree (14 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @76MB/s [slice], system.slice/dnsblockd.service @65MB/s [no pattern], system.slice/crm-server.service @5MB/s [pattern], user.slice @4MB/s [slice], user.slice/user-1000.slice @4MB/s [slice], system.slice/llama-chat.service @3MB/s [pattern])
Nov 28 17:06:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:06:55 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.282s CPU time over 3.946s wall clock time, 23.1M memory peak, 12K read from disk, 152K written to disk.
Nov 28 17:07:21 evo-x2 memory-emergency-guard-check[3038120]: MEMORY EMERGENCY still active (I/O PSI some avg60=41.67% sustained (max disk busy 100.0%, MemAvailable=47.4% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Nov 28 17:07:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:07:51 evo-x2 memory-emergency-guard-check[3058244]: GUARD CHURN-REARM HELD: io PSI some avg60=39.38% is under the 40% bar but the churn units were stopped 60s ago (minimum 150s): the stop holds for one IO action cooldown
Nov 28 17:07:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:08:22 evo-x2 memory-emergency-guard-check[3073684]: GUARD CHURN-REARM HELD: io PSI some avg60=39.31% is under the 40% bar but the churn units were stopped 90s ago (minimum 150s): the stop holds for one IO action cooldown
Nov 28 17:08:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:08:51 evo-x2 memory-emergency-guard-check[3107045]: GUARD CHURN-REARM HELD: io PSI some avg60=36.92% is under the 40% bar but the churn units were stopped 120s ago (minimum 150s): the stop holds for one IO action cooldown
Nov 28 17:08:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:09:21 evo-x2 memory-emergency-guard-check[3123755]: MEMORY EMERGENCY io drained (io PSI some avg60=36.53% < 40%) — churn units re-armed (re-arm #621)
Nov 28 17:09:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:09:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:10:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:10:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:11:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:11:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:12:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:12:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:13:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:13:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:14:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:14:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:15:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:15:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:16:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:16:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:17:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:17:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:18:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:18:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:19:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:19:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:20:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:20:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:21:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:21:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:22:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:22:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:23:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:23:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:24:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:24:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:25:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:25:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:26:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:26:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:27:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:27:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:28:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:28:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:29:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:29:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:30:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:30:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:31:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:31:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:32:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:32:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:33:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:33:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:34:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:34:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:35:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:35:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:36:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:36:54 evo-x2 memory-emergency-guard-check[4086325]: MEMORY EMERGENCY IO-RESUME: SIGCONTinued 5 paused driver process group(s) — hard cap 3600s reached (calm or not)
Nov 28 17:36:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:37:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:37:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:38:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:38:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:39:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:39:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:40:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:40:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:41:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:41:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:42:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:42:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:43:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:43:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:44:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:44:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:45:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:45:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:46:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:46:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:47:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:47:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:48:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:48:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:49:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:49:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:50:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:50:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:51:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:51:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:52:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:52:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:53:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:53:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:54:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:54:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:55:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:55:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:56:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:57:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:57:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:58:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:58:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:59:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 17:59:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:00:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:00:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:01:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:01:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:02:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:02:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:03:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:03:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:04:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:04:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:05:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:05:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:06:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:06:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:07:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:07:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:08:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:08:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:09:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:09:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:10:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:10:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:11:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:11:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:12:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:12:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:13:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:13:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:14:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:14:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:15:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:15:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:16:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:16:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:17:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:17:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:18:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:18:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:19:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:19:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:20:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:20:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:21:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:21:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:22:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:22:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:23:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:23:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:24:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:24:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:25:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:25:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:26:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:26:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:27:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:27:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:28:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:28:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:29:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:29:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:30:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:30:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:31:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:31:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:32:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:32:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:33:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:33:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:34:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:34:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:35:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:35:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:36:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:36:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:37:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:37:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:38:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:38:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:39:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:39:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:40:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:40:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:41:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:41:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:42:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:42:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:43:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:43:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:44:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:44:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:45:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:45:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:46:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:46:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:47:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:47:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:48:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:48:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:49:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:49:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:50:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:50:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:51:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:51:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:52:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:52:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:53:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:53:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:54:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:54:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:55:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:55:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:56:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:56:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:57:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:57:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:58:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:58:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:59:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 18:59:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:00:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:00:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:01:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:01:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:02:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:02:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:03:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:03:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:04:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:04:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:05:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:05:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:06:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:06:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:07:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:07:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:08:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:08:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:09:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:09:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:10:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:10:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:11:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:11:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:12:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:12:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:13:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:13:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:14:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:14:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:15:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:15:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:16:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:16:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:17:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:17:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:18:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:18:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:19:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:19:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:20:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:20:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:21:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:21:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:22:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:22:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:23:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:23:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:24:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:24:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:25:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:25:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:26:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:26:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:27:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:27:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:28:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:28:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:29:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:29:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:30:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:30:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:31:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:31:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:32:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:32:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:33:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:33:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:34:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:34:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:35:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:35:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:36:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:36:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:37:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:37:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:38:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:38:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:39:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:40:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:40:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:41:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:41:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:42:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:42:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:43:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:43:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:44:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:45:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:45:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:46:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:47:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:47:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:48:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:49:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:49:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:49:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:50:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:50:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:51:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:52:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:52:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:53:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:53:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:54:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:54:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:55:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:55:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:56:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:56:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:57:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:57:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:58:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:58:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:59:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 19:59:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:00:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:00:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:01:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:01:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:02:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:02:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:03:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:03:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:04:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:04:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:05:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:05:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:06:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:06:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:07:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:07:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:08:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:08:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:09:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:09:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:10:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:10:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:11:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:11:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:12:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:12:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:13:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:13:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:14:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:14:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:15:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:15:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:16:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:16:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:17:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:17:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:18:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:18:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:19:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:19:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:20:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:20:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:21:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:21:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:22:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:22:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:23:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:23:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:24:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:24:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:25:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:25:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:26:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:26:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:27:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:27:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:28:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:28:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:29:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:29:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:30:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:30:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:31:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:31:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:32:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:32:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:33:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:33:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:34:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:34:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:35:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:35:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:36:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:36:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:37:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:37:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:38:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:38:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:39:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:39:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:40:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:40:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:41:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:41:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:42:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:42:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:43:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:43:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:44:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:44:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:45:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:45:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:46:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:46:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:47:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:47:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:48:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:48:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:49:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:49:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:50:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:50:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:51:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:51:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:52:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:52:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:53:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:53:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:54:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:54:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:55:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:55:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:56:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:56:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:57:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:57:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:58:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:58:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:59:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 20:59:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:00:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:00:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:01:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:01:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:02:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:02:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:03:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:03:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:04:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:04:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:05:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:05:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:06:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:06:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:07:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:07:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:08:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:08:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:09:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:09:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:10:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:10:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:11:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:11:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:12:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:12:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:13:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:13:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:14:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:14:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:15:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:15:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:16:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:16:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:17:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:17:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:18:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:18:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:19:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:19:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:20:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:20:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:21:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:21:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:22:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:22:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:23:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:23:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:24:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:24:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:25:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:25:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:26:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:26:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:27:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:27:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:28:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:28:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:29:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:29:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:30:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:30:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:31:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:31:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:32:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:32:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:33:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:33:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:34:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:34:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:35:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:35:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:36:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:36:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:37:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:37:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:38:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:38:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:39:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:39:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:40:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:40:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:41:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:41:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:42:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:42:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:43:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:43:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:44:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:44:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:45:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:45:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:46:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:46:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:47:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:47:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:48:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:48:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:49:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:49:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:50:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:50:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:51:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:51:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:52:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:52:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:53:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:53:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:54:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:54:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:55:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:55:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:56:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:56:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:57:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:57:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:58:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:58:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:59:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 21:59:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:00:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:00:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:01:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:01:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:02:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:02:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:03:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:03:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:04:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:04:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:05:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:05:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:06:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:06:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:07:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:07:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:08:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:08:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:09:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:09:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:10:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:10:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:11:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:11:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:12:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:12:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:13:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:13:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:14:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:14:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:15:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:15:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:16:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:16:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:17:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:18:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:18:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:19:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:19:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:20:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:20:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:21:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:21:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:22:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:22:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:23:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:23:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:24:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:24:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:25:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:25:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:26:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:26:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:27:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:27:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:28:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:28:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:29:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:29:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:30:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:30:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:31:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:31:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:32:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:32:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:33:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:33:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:34:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:34:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:35:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:35:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:36:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:36:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:37:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:37:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:38:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:38:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:39:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:39:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:40:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:40:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:41:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:41:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:42:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:42:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:43:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:43:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:44:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:44:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:45:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:45:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:46:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:46:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:47:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:47:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:48:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:48:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:49:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:49:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:50:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:50:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:51:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:51:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:52:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:52:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:53:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:53:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:54:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:54:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:55:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:55:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:56:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:56:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:57:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:57:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:58:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:58:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:59:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 22:59:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:00:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:00:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:01:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:01:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:02:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:02:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:03:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:03:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:04:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:04:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:05:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:05:36 evo-x2 memory-emergency-guard-check[848134]: MEMORY EMERGENCY IO-TOP (trip #13922, zone 6, 3s sample): system.slice @91MB/s [slice], system.slice/run-p848471-i26035097.service @60MB/s [no pattern], system.slice/btrbk-root.service @19MB/s [no pattern], system.slice/clickhouse.service @8MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern], system.slice/dnsblockd.service @1MB/s [no pattern]
Nov 28 23:05:36 evo-x2 memory-emergency-guard-check[848134]: MEMORY EMERGENCY IO-PAUSE (trip #13922, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (1 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @91MB/s [slice], system.slice/run-p848471-i26035097.service @60MB/s [no pattern], system.slice/btrbk-root.service @19MB/s [no pattern], system.slice/clickhouse.service @8MB/s [no pattern], system.slice/systemd-journald.service @2MB/s [no pattern], system.slice/dnsblockd.service @1MB/s [no pattern])
Nov 28 23:05:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:06:03 evo-x2 memory-emergency-guard-check[857631]: MEMORY EMERGENCY still active (I/O PSI some avg60=44.69% sustained (max disk busy 99.3%, MemAvailable=48.4% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Nov 28 23:06:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:06:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:07:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:07:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:08:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:08:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:09:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:09:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:10:00 evo-x2 btrbk-admission[918002]: REFUSE: btrbk-projects — memory-emergency-guard tripped 4 min ago (window 60 min).
Nov 28 23:10:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:10:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:10:38 evo-x2 gatus[2300715]: 2026/11/28 23:10:38 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Nov 28 23:10:38 evo-x2 gatus[2300715]: 2026/11/28 23:10:38 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Nov 28 23:11:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:11:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:12:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:12:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:13:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:13:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:14:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:14:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:15:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:15:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:16:05 evo-x2 btrfs-gc-admission[1011545]: REFUSE: btrfs-compsize — memory-emergency-guard tripped 10 min ago (window 60 min).
Nov 28 23:16:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:16:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:17:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:17:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:18:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:18:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:19:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:19:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:20:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:20:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:21:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:21:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:22:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:22:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:23:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:23:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:24:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:24:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:25:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:25:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:26:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:26:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:27:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:27:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:28:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:28:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:29:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:29:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:30:01 evo-x2 btrbk-admission[1224306]: REFUSE: btrbk-data — memory-emergency-guard tripped 24 min ago (window 60 min).
Nov 28 23:30:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:30:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:31:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:31:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:32:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:32:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:33:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:33:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:34:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:34:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:35:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:35:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:36:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:36:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:37:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:37:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:38:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:38:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:39:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:39:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:40:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:40:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:41:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:41:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:42:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:42:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:43:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:43:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:44:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:44:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:45:02 evo-x2 btrbk-admission[1449901]: REFUSE: btrbk-pool — memory-emergency-guard tripped 39 min ago (window 60 min).
Nov 28 23:45:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:45:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:46:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:46:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:47:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:47:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:48:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:48:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:49:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:49:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:50:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:50:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:51:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:51:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:52:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:52:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:53:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:53:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:54:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:54:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:55:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:55:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:56:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:56:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:57:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:57:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:58:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:58:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:59:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 28 23:59:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:00:00 evo-x2 btrfs-gc-admission[1667088]: REFUSE: nix-gc — memory-emergency-guard tripped 54 min ago (window 60 min).
Nov 29 00:00:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:00:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:01:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:01:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:02:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:02:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:03:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:03:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:04:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:04:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:05:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:05:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:06:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:06:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:07:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:07:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:08:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:08:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:09:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:09:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:10:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:10:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:11:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:11:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:12:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:12:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:13:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:13:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:14:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:14:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:15:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:15:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:16:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:16:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:17:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:17:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:18:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:18:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:19:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:19:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:20:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:20:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:21:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:21:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:22:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:22:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:23:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:23:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:24:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:24:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:25:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:25:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:26:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:26:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:27:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:27:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:28:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:28:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:29:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:29:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:30:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:30:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:31:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:31:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:32:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:32:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:33:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:33:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:34:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:34:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:35:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:35:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:36:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:36:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:37:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:37:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:38:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:38:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:39:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:39:44 evo-x2 tq[954091]: 2026/11/29 00:39:44 INFO dlqfix: rescued dead=000001a21b854409b50892df397400000000 autopsy=000001a22174d7cf40a746b9b0b700000000 summary="ROOT CAUSE (in this repo, already fixed and live): inboxclean-web.service sat on the memory-emergency-guard ioChurnUnits list, so every zone-6 io escalation stopped the dashboard and took its :8099 listener with it (34 stops from 2026-11-26 06:38 to 2026-11-27 10:22, 6 alert episodes). The fix moved the unit to ioPause.cgroupPatterns (7134cb3c5 + 64da0d753, pinned by the guard-churn-listener-selftest in f0569fc80) and went live with gen-1033 at 2026-11-27 10:28; the regression alert of 2026-11-27 06:37:51 fired BEFORE that deploy, on the old generation. Re-verified live 2026-11-29 00:31 CET on gen-1034: deployed guard script has 0 inboxclean-web in CHURN_UNITS and 1 in IO_PAUSE_PATTERNS; 111 io escalations since the fix, 0 stops and 0 SIGSTOPs of the dashboard (its only restart is the gen-1034 activation at 16:23, 77 s, below the 3x5m alert threshold); 455 of 455 /health/projections requests 200; endpoint 200 with email_state; last Gatus alert for the check 2026-11-27 06:37:51, relay resolved 09:32:32. WHY THE TASK DIED: both attempts ran into the agent executor default 30-minute task wall, not the pool task-timeout of 180m (claimed 2026-11-27 12:59:25, failed 13:29:26; claimed 2026-11-28 09:49:48, dead 10:19:49). Incident-minted fix tasks carry no timeout_minutes, so defaultAgentTaskTimeout applies (go-taskqueue internal/executor/agent.go:99, outside this repo); both runs spent the whole budget verifying and writing the close-out and never recorded a verdict. The 10:59 to 11:15 continuation ran outside the queue after the cancel (footer commit 83c12b213). CHANGE BY THIS AUTOPSY: no config change needed; a dated addendum on the task report records the diagnosis and a 3-command re-verification for the rescued dispatch. Raising the 30-minute default for incident fix tasks is an owner call in go-taskqueue, not changed here."
Nov 29 00:39:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:40:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:40:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:41:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:41:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:42:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:42:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:43:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:43:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:44:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:44:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:45:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:45:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:46:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:46:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:47:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:47:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:48:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:48:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:49:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:49:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:50:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:50:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:51:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:51:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:52:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:52:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:53:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:53:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:54:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:54:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:55:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:55:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:56:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:56:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:57:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:57:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:58:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:58:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:59:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 00:59:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:00:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:00:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:01:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:01:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:02:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:02:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:03:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:03:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:04:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:04:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:05:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:05:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:06:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:06:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:07:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:07:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:08:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:08:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:09:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:09:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:10:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:10:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:11:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:11:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:12:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:12:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:13:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:13:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:14:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:14:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:15:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:15:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:16:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:16:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:17:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:17:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:18:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:18:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:19:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:19:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:20:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:20:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:21:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:21:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:22:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:22:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:23:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:23:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:24:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:24:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:25:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:25:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:26:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:26:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:27:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:27:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:28:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:28:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:29:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:29:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:30:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:30:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:31:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:31:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:32:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:32:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:33:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:33:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:34:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:34:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:35:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:35:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:36:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:36:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:37:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:37:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:38:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:38:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:39:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:39:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:40:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:40:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:41:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:41:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:42:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:42:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:43:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:43:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:44:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:44:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:45:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:45:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:46:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:46:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:47:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:47:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:48:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:48:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:49:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:49:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:50:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:50:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:51:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:51:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:52:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:52:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:53:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:53:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:54:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:54:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:55:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:55:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:56:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:56:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:57:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:57:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:58:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:58:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:59:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 01:59:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:00:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:00:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:01:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:01:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:02:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:03:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:03:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:04:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:04:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:05:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:05:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:06:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:06:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:07:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:07:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:08:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:08:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:09:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:09:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:10:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:10:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:11:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:11:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:12:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:12:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:13:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:13:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:14:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:14:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:15:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:15:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:16:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:16:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:17:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:17:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:18:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:18:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:19:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:19:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:20:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:20:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:21:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:21:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:22:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:22:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:23:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:23:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:24:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:24:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:25:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:25:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:26:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:26:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:27:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:27:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:28:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:28:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:29:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:29:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:30:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:30:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:31:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:31:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:32:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:32:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:33:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:33:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:34:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:34:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:35:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:35:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:36:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:36:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:37:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:37:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:38:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:38:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:39:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:39:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:40:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:40:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:41:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:41:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:42:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:42:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:43:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:43:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:44:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:44:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:45:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:45:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:46:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:46:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:47:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:47:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:48:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:48:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:49:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:49:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:50:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:50:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:51:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:51:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:52:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:52:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:53:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:53:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:54:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:54:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:55:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:55:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:56:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:56:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:57:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:57:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:58:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:58:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:59:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 02:59:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:00:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:00:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:01:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:01:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:02:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:02:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:03:19 evo-x2 memory-emergency-guard-check[1870943]: MEMORY EMERGENCY IO-TOP (trip #13923, zone 6, 3s sample): system.slice @463MB/s [slice], system.slice/tq-agent-pool.service @218MB/s [pattern], system.slice/clickhouse.service @89MB/s [no pattern], system.slice/system-immich.slice/immich-server.service @51MB/s [no pattern], system.slice/system-immich.slice @51MB/s [slice], system.slice/systemd-journald.service @0MB/s [no pattern]
Nov 29 03:03:19 evo-x2 memory-emergency-guard-check[1870943]: IO-PAUSE skip: pgid 954091 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 12 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (4 groups in this cgroup)
Nov 29 03:03:19 evo-x2 memory-emergency-guard-check[1870943]: IO-PAUSE skip: pgid 1593219 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 12 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (4 groups in this cgroup)
Nov 29 03:03:19 evo-x2 memory-emergency-guard-check[1870943]: IO-PAUSE skip: pgid 1864581 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 12 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (4 groups in this cgroup)
Nov 29 03:03:19 evo-x2 memory-emergency-guard-check[1870943]: IO-PAUSE skip: pgid 1867473 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 12 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (4 groups in this cgroup)
Nov 29 03:03:19 evo-x2 memory-emergency-guard-check[1870943]: MEMORY EMERGENCY IO-PAUSE (trip #13923, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (4 headless process group(s) beside other groups were not I/O-stalled in the trip sample (12 passes, bar 3): bystanders are never pausable; movers: system.slice @463MB/s [slice], system.slice/tq-agent-pool.service @218MB/s [pattern], system.slice/clickhouse.service @89MB/s [no pattern], system.slice/system-immich.slice/immich-server.service @51MB/s [no pattern], system.slice/system-immich.slice @51MB/s [slice], system.slice/systemd-journald.service @0MB/s [no pattern])
Nov 29 03:03:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:03:19 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.433s CPU time over 3.656s wall clock time, 18M memory peak, 156K read from disk, 160K written to disk.
Nov 29 03:03:45 evo-x2 memory-emergency-guard-check[1885097]: MEMORY EMERGENCY still active (I/O PSI some avg60=49.97% sustained (max disk busy 82.1%, MemAvailable=46.5% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Nov 29 03:03:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:04:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:04:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:05:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:05:49 evo-x2 memory-emergency-guard-check[1924824]: MEMORY EMERGENCY IO-TOP (trip #13924, zone 6, 3s sample): system.slice @293MB/s [slice], system.slice/tq-agent-pool.service @188MB/s [pattern], system.slice/clickhouse.service @56MB/s [no pattern], system.slice/system-immich.slice/immich-server.service @49MB/s [no pattern], system.slice/system-immich.slice @49MB/s [slice], system.slice/hermes.service @1MB/s [no pattern]
Nov 29 03:05:49 evo-x2 memory-emergency-guard-check[1924824]: IO-PAUSE skip: pgid 954091 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 12 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (3 groups in this cgroup)
Nov 29 03:05:49 evo-x2 memory-emergency-guard-check[1924824]: IO-PAUSE skip: pgid 1593219 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 12 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (3 groups in this cgroup)
Nov 29 03:05:49 evo-x2 memory-emergency-guard-check[1924824]: IO-PAUSE skip: pgid 1891366 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 12 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (3 groups in this cgroup)
Nov 29 03:05:49 evo-x2 memory-emergency-guard-check[1924824]: MEMORY EMERGENCY IO-PAUSE (trip #13924, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (3 headless process group(s) beside other groups were not I/O-stalled in the trip sample (12 passes, bar 3): bystanders are never pausable; movers: system.slice @293MB/s [slice], system.slice/tq-agent-pool.service @188MB/s [pattern], system.slice/clickhouse.service @56MB/s [no pattern], system.slice/system-immich.slice/immich-server.service @49MB/s [no pattern], system.slice/system-immich.slice @49MB/s [slice], system.slice/hermes.service @1MB/s [no pattern])
Nov 29 03:05:49 evo-x2 memory-emergency-guard-check[1924824]: MEMORY EMERGENCY SEV1 IO-PAUSE DISARMED (trip #13924, zone 6): 3 consecutive zone-6 trips matched NO pausable tree (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — the IO-PAUSE action is structurally disarmed; extend ioPause.cgroupPatterns to the attributed writer
Nov 29 03:05:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:05:49 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.383s CPU time over 3.480s wall clock time, 19M memory peak, 792K read from disk, 152K written to disk.
Nov 29 03:05:59 evo-x2 systemd[4476]: Started [systemd-run] /nix/store/a1aclwsp1h91yrha9m2m1y3iisb532si-libnotify-0.8.9/bin/notify-send -u normal -t 30000 "SEV1: IO-PAUSE DISARMED" "memory-emergency-guard zone-6 IO-PAUSE matched NO pausable tree 3 trips in a row — the storm writer is outside every ioPause.cgroupPattern and the guard CANNOT shed IO. Extend the patterns to the attributed writer (journalctl -u memory-emergency-guard | grep 'IO-PAUSE').".
Nov 29 03:06:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:06:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:07:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:07:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:08:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:08:38 evo-x2 gatus[2300715]: 2026/11/29 03:08:38 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Nov 29 03:08:38 evo-x2 gatus[2300715]: 2026/11/29 03:08:38 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Nov 29 03:08:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:09:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:09:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:10:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:10:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:11:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:11:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:12:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:12:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:13:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:13:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:14:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:14:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:15:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:15:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:16:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:16:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:17:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:17:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:18:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:18:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:19:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:19:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:20:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:20:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:21:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:21:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:22:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:22:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:23:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:23:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:24:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:24:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:25:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:25:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:26:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:26:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:27:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:27:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:28:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:28:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:29:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:29:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:30:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:30:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:31:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:31:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:32:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:32:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:33:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:33:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:34:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:34:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:35:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:35:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:36:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:36:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:37:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:37:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:38:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:38:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:39:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:39:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:40:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:40:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:41:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:41:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:42:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:42:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:43:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:43:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:44:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:44:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:45:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:45:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:46:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:46:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:47:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:47:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:48:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:48:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:49:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:49:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:50:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:50:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:51:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:51:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:52:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:52:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:53:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:53:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:54:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:54:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:55:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:55:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:56:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:56:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:57:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:57:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:58:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:58:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:59:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 03:59:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:00:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:00:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:01:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:01:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:02:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:02:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:03:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:03:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:04:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:04:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:05:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:05:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:06:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:06:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:07:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:07:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:08:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:08:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:09:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:09:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:10:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:10:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:11:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:11:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:12:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:12:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:13:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:13:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:14:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:14:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:15:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:15:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:16:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:16:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:17:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:17:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:18:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:18:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:19:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:19:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:20:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:20:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:21:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:22:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:22:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:23:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:23:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:24:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:24:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:25:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:25:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:26:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:26:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:27:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:27:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:28:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:28:05 evo-x2 sudo[4096214]:     lars : PWD=/home/lars/projects/SystemNix ; USER=root ; COMMAND=/run/current-system/sw/bin/cat /var/lib/memory-emergency-guard/last-trip
Nov 29 04:28:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:29:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:29:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:30:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:30:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:31:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:31:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:32:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:32:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:33:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:33:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:34:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:34:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:35:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:35:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:36:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:36:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:37:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:37:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:38:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:38:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:39:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:39:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:40:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:40:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:41:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:41:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:42:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:42:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:43:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:43:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:44:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:44:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:45:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:45:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:45:40 evo-x2 systemd[4476]: Started [systemd-run] /nix/store/a1aclwsp1h91yrha9m2m1y3iisb532si-libnotify-0.8.9/bin/notify-send -u normal -t 30000 "SEV1: MEMORY GUARD DEAD; IO-PAUSE DISARMED" "memory-emergency-guard metrics are missing/stale (-1s old). The automated freeze protection is DOWN. systemctl status memory-emergency-guard | memory-emergency-guard zone-6 IO-PAUSE matched NO pausable tree 3 trips in a row — the storm writer is outside every ioPause.cgroupPattern and the guard CANNOT shed IO. Extend the patterns to the attributed writer (journalctl -u memory-emergency-guard | grep 'IO-PAUSE').".
Nov 29 04:45:50 evo-x2 systemd[4476]: Started [systemd-run] /nix/store/a1aclwsp1h91yrha9m2m1y3iisb532si-libnotify-0.8.9/bin/notify-send -u normal -t 30000 "SEV1: IO-PAUSE DISARMED" "memory-emergency-guard zone-6 IO-PAUSE matched NO pausable tree 3 trips in a row — the storm writer is outside every ioPause.cgroupPattern and the guard CANNOT shed IO. Extend the patterns to the attributed writer (journalctl -u memory-emergency-guard | grep 'IO-PAUSE').".
Nov 29 04:46:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:46:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:47:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:47:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:48:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:48:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:49:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:49:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:50:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:50:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:51:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:51:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:52:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:52:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:53:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:53:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:54:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:54:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:55:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:55:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:56:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:56:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:57:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:57:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:58:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:58:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:59:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 04:59:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:00:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:00:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:01:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:01:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:02:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:02:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:03:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:03:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:04:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:04:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:05:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:05:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:06:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:06:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:07:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:07:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:08:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:08:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:09:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:09:23 evo-x2 sudo[2205087]:     lars : PWD=/home/lars/projects/SystemNix ; USER=root ; COMMAND=/run/current-system/sw/bin/cat /var/lib/memory-emergency-guard/last-trip
Nov 29 05:09:23 evo-x2 sudo[2205197]:     lars : PWD=/home/lars/projects/SystemNix ; USER=root ; COMMAND=/run/current-system/sw/bin/cat /var/lib/memory-emergency-guard/last-trip
Nov 29 05:09:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:10:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:10:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:11:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:11:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:12:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:12:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:13:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:13:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:14:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:14:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:15:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:15:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:16:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:16:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:17:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:17:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:18:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:18:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:19:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:19:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:20:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:20:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:21:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:21:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:22:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:22:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:23:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:23:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:24:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:24:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:25:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:25:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:26:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:26:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:27:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:27:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:28:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:28:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:29:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:29:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:30:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:30:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:31:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:31:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:32:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:32:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:33:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:33:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:34:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:34:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:35:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:35:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:36:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:36:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:37:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:37:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:38:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:38:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:39:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:39:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:40:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:40:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:41:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:41:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:42:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:42:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:43:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:43:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:44:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:44:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:45:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:45:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:46:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:46:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:47:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:47:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:48:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:48:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:49:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:49:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:50:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:50:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:51:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:51:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:52:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:52:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:53:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:53:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:54:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:54:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:55:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:55:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:56:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:56:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:57:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:57:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:58:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:58:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:59:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 05:59:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:00:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:00:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:01:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:01:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:02:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:02:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:03:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:03:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:04:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:04:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:05:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:05:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:06:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:06:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:07:02 evo-x2 systemd[4476]: Started [systemd-run] /nix/store/a1aclwsp1h91yrha9m2m1y3iisb532si-libnotify-0.8.9/bin/notify-send -u normal -t 30000 "SEV1: MEMORY GUARD DEAD; IO-PAUSE DISARMED" "memory-emergency-guard metrics are missing/stale (-1s old). The automated freeze protection is DOWN. systemctl status memory-emergency-guard | memory-emergency-guard zone-6 IO-PAUSE matched NO pausable tree 3 trips in a row — the storm writer is outside every ioPause.cgroupPattern and the guard CANNOT shed IO. Extend the patterns to the attributed writer (journalctl -u memory-emergency-guard | grep 'IO-PAUSE').".
Nov 29 06:07:06 evo-x2 systemd[4476]: Started [systemd-run] /nix/store/a1aclwsp1h91yrha9m2m1y3iisb532si-libnotify-0.8.9/bin/notify-send -u normal -t 30000 "SEV1: IO-PAUSE DISARMED" "memory-emergency-guard zone-6 IO-PAUSE matched NO pausable tree 3 trips in a row — the storm writer is outside every ioPause.cgroupPattern and the guard CANNOT shed IO. Extend the patterns to the attributed writer (journalctl -u memory-emergency-guard | grep 'IO-PAUSE').".
Nov 29 06:07:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:07:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:08:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:08:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:09:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:09:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:10:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:10:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:11:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:11:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:12:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:12:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:13:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:13:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:14:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:14:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:15:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:15:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:16:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:17:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:17:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:18:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:18:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:19:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:19:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:20:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:20:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:21:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:21:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:22:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:22:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:24:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:24:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:25:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:25:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:26:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:26:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:27:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:27:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:28:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:28:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:28:55 evo-x2 88mxaf1ihj9cgs722wy31m5993z6gipv-monitor365-start[2925307]:   2026-11-29T05:28:55.697015Z  WARN  New scheduled job detected, identifier: memory-emergency-guard.timer, source: systemd_timer
Nov 29 06:29:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:29:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:30:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:30:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:31:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:31:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:32:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:33:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:33:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:34:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:34:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:35:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:35:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:36:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:36:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:37:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:37:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:38:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:38:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:39:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:39:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:40:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:40:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:41:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:41:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:42:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:42:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:43:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:43:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:44:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:44:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:45:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:45:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:46:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:46:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:47:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:47:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:48:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:48:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:49:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:49:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:50:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:50:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:51:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:51:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:52:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:52:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:53:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:53:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:54:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:54:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:55:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:55:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:56:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:56:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:57:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:57:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:58:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:58:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:59:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 06:59:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:00:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:00:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:01:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:01:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:02:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:02:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:03:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:03:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:04:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:04:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:05:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:05:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:06:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:06:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:07:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:07:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:08:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:08:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:09:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:10:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:10:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:10:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:11:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:11:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:12:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:13:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:13:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:14:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:14:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:15:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:15:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:16:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:17:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:17:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:18:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:18:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:19:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:19:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:20:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:20:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:21:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:21:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:22:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:22:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:23:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:23:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:24:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:24:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:24:44 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 289ms CPU time over 10.551s wall clock time, 3.6M memory peak, 1.3M read from disk, 4K written to disk.
Nov 29 07:26:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:26:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:27:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:27:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:28:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:28:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:29:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:29:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:30:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:30:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:30:56 evo-x2 88mxaf1ihj9cgs722wy31m5993z6gipv-monitor365-start[2925307]:   2026-11-29T06:30:56.977253Z  WARN  New scheduled job detected, identifier: memory-emergency-guard.timer, source: systemd_timer
Nov 29 07:31:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:31:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:32:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:32:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:33:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:33:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:34:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:34:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:35:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:35:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:36:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:36:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:37:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:37:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:38:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:38:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:39:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:39:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:40:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:40:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:41:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:41:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:42:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:42:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:43:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:43:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:44:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:44:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:45:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:45:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:46:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:46:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:47:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:47:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:48:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:48:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:49:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:49:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:50:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:50:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:51:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:51:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:52:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:52:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:53:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:53:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:54:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:54:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:55:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:56:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:56:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:57:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:57:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:58:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:58:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:59:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 07:59:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:00:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:00:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:01:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:01:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:02:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:02:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:03:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:03:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:04:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:04:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:05:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:05:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:06:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:06:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:07:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:07:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:08:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:08:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:09:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:09:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:10:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:10:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:11:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:11:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:12:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:12:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:13:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:13:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:14:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:14:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:15:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:15:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:16:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:16:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:17:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:17:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:18:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:18:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:19:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:19:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:20:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:20:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:21:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:21:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:22:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:22:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:23:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:23:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:24:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:24:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:25:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:25:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:26:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:26:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:27:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:27:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:28:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:28:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:29:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:29:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:30:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:30:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:31:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:31:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:32:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:32:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:33:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:33:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:34:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:34:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:35:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:35:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:36:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:36:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:37:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:37:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:38:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:38:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:39:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:39:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:40:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:40:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:41:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:41:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:42:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:42:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:43:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:43:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:44:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:44:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:45:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:45:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:46:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:46:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:47:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:47:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:48:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:48:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:49:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:49:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:50:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:50:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:51:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:51:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:52:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:52:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:53:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:53:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:54:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:54:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:55:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:55:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:56:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:56:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:57:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:57:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:58:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:58:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:59:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 08:59:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:00:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:00:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:01:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:01:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:02:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:02:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:03:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:03:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:04:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:04:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:05:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:05:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:06:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:06:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:07:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:07:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:08:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:08:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:09:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:09:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:10:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:10:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:11:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:11:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:12:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:12:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:13:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:13:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:14:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:14:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:15:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:15:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:16:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:16:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:17:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:17:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:18:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:18:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:19:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:19:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:20:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:20:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:21:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:21:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:22:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:22:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:23:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:23:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:24:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:24:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:25:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:25:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:26:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:26:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:27:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:27:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:28:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:28:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:29:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:29:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:30:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:30:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:31:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:31:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:32:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:32:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:33:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:33:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:34:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:34:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:35:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:35:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:36:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:36:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:37:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:37:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:38:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:38:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:39:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:39:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:40:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:40:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:41:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:42:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:42:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:43:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:43:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:44:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:44:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:45:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:45:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:46:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:46:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:47:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:47:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:48:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:48:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:49:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:49:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:50:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:50:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:51:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:51:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:52:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:52:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:53:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:53:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:54:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:54:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:55:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:55:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:56:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:56:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:57:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:57:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:58:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:58:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:59:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 09:59:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:00:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:00:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:01:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:01:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:02:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:02:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:03:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:03:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:04:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:04:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:05:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:05:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:06:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:06:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:07:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:07:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:08:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:08:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:09:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:09:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:10:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:10:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:11:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:11:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:12:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:12:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:13:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:13:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:14:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:14:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:15:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:15:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:16:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:16:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:17:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:17:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:18:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:18:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:19:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:19:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:20:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:20:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:21:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:21:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:22:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:22:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:23:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:23:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:24:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:24:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:25:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:25:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:26:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:26:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:27:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:27:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:28:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:28:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:29:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:29:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:30:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:30:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:31:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:31:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:32:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:32:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:33:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:33:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:34:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:34:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:35:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:35:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:36:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:36:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:37:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:37:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:38:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:38:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:39:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:39:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:40:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:40:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:41:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:41:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:42:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:42:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:43:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:43:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:44:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:44:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:45:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:45:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:46:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:46:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:47:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:47:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:48:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:48:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:49:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:49:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:50:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:50:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:51:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:51:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:52:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:52:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:53:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:53:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:54:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:54:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:55:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:55:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:56:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:56:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:57:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:57:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:58:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:58:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:59:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 10:59:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:00:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:00:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:01:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:01:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:01:54 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 226ms CPU time over 505ms wall clock time, 5.4M memory peak, 2.1M read from disk, 4K written to disk.
Nov 29 11:02:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:02:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:03:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:03:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:04:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:04:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:05:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:05:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:06:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:06:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:07:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:07:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:08:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:08:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:09:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:09:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:10:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:10:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:11:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:11:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:12:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:12:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:13:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:13:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:14:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:14:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:15:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:15:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:16:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:16:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:17:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:17:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:18:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:18:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:19:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:19:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:20:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:20:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:21:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:21:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:22:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:22:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:23:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:23:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:24:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:24:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:25:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:25:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:26:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:26:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:27:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:28:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:28:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:29:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:29:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:30:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:30:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:31:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:31:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:32:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:32:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:33:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:33:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:34:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:34:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:35:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:35:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:36:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:36:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:37:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:37:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:38:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:38:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:39:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:39:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:40:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:40:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:41:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:41:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:42:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:42:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:43:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:43:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:44:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:44:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:45:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:45:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:46:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:46:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:47:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:47:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:48:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:48:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:49:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:49:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:50:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:50:15 evo-x2 systemd[4476]: Started [systemd-run] /nix/store/a1aclwsp1h91yrha9m2m1y3iisb532si-libnotify-0.8.9/bin/notify-send -u normal -t 30000 "SEV1: MEMORY GUARD DEAD; IO-PAUSE DISARMED" "memory-emergency-guard metrics are missing/stale (-1s old). The automated freeze protection is DOWN. systemctl status memory-emergency-guard | memory-emergency-guard zone-6 IO-PAUSE matched NO pausable tree 3 trips in a row — the storm writer is outside every ioPause.cgroupPattern and the guard CANNOT shed IO. Extend the patterns to the attributed writer (journalctl -u memory-emergency-guard | grep 'IO-PAUSE').".
Nov 29 11:50:23 evo-x2 systemd[4476]: Started [systemd-run] /nix/store/a1aclwsp1h91yrha9m2m1y3iisb532si-libnotify-0.8.9/bin/notify-send -u normal -t 30000 "SEV1: IO-PAUSE DISARMED" "memory-emergency-guard zone-6 IO-PAUSE matched NO pausable tree 3 trips in a row — the storm writer is outside every ioPause.cgroupPattern and the guard CANNOT shed IO. Extend the patterns to the attributed writer (journalctl -u memory-emergency-guard | grep 'IO-PAUSE').".
Nov 29 11:50:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:51:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:51:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:52:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:52:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:53:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:53:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:54:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:54:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:55:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:55:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:56:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:56:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:57:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:57:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:58:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:58:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:59:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 11:59:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:00:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:00:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:01:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:01:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:02:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:02:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:03:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:03:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:04:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:04:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:05:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:05:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:06:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:07:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:07:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:08:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:09:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:09:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:10:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:10:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:11:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:11:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:12:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:12:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:13:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:13:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:14:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:14:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:14:53 evo-x2 pma[952829]:   │ modules/nixos/services/memory-emergency-guard.nix
Nov 29 12:15:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:15:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:16:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:16:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:17:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:17:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:18:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:18:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:19:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:19:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:20:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:20:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:21:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:21:36 evo-x2 memory-emergency-guard-check[3532313]: MEMORY EMERGENCY IO-TOP (trip #13925, zone 6, 3s sample): system.slice @81MB/s [slice], user.slice/user-1000.slice @65MB/s [slice], user.slice @65MB/s [slice], user.slice/user-1000.slice/user@1000.service @20MB/s [no pattern], system.slice/overview.service @15MB/s [no pattern], system.slice/nix-daemon.service @14MB/s [pattern]
Nov 29 12:21:36 evo-x2 memory-emergency-guard-check[3532313]: MEMORY EMERGENCY IO-PAUSE (trip #13925, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (28 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @81MB/s [slice], user.slice/user-1000.slice @65MB/s [slice], user.slice @65MB/s [slice], user.slice/user-1000.slice/user@1000.service @20MB/s [no pattern], system.slice/overview.service @15MB/s [no pattern], system.slice/nix-daemon.service @14MB/s [pattern])
Nov 29 12:21:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:21:36 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.246s CPU time over 3.682s wall clock time, 22.2M memory peak, 432K read from disk, 160K written to disk.
Nov 29 12:22:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:22:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:23:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:23:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:24:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:24:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:25:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:25:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:26:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:26:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:26:40 evo-x2 gatus[2300715]: 2026/11/29 12:26:40 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Nov 29 12:26:40 evo-x2 gatus[2300715]: 2026/11/29 12:26:40 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Nov 29 12:26:50 evo-x2 gatus[2300715]: 2026/11/29 12:26:50 [watchdog.handleAlertsToTrigger] Failed to send an alert for endpoint with key=monitoring_memory-emergency-guard: Post "http://localhost:8088/api/ingest": context deadline exceeded (Client.Timeout exceeded while awaiting headers)
Nov 29 12:27:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:27:38 evo-x2 memory-emergency-guard-check[3810573]: MEMORY EMERGENCY IO-TOP (trip #13926, zone 6, 3s sample): system.slice @152MB/s [slice], user.slice @71MB/s [slice], user.slice/user-1000.slice @66MB/s [slice], system.slice/overview.service @38MB/s [no pattern], user.slice/user-1000.slice/user@1000.service @27MB/s [no pattern], system.slice/nix-daemon.service @22MB/s [pattern]
Nov 29 12:27:38 evo-x2 memory-emergency-guard-check[3810573]: MEMORY EMERGENCY IO-PAUSE (trip #13926, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (41 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @152MB/s [slice], user.slice @71MB/s [slice], user.slice/user-1000.slice @66MB/s [slice], system.slice/overview.service @38MB/s [no pattern], user.slice/user-1000.slice/user@1000.service @27MB/s [no pattern], system.slice/nix-daemon.service @22MB/s [pattern])
Nov 29 12:27:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:27:38 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.572s CPU time over 5.693s wall clock time, 21.5M memory peak, 416K read from disk, 188K written to disk.
Nov 29 12:28:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:28:49 evo-x2 gatus[2300715]: 2026/11/29 12:28:49 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Nov 29 12:28:58 evo-x2 memory-emergency-guard-check[3861858]: MEMORY EMERGENCY still active (I/O PSI some avg60=42.64% sustained (max disk busy 100.0%, MemAvailable=51.2% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (84s < 150s, 66s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Nov 29 12:28:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:28:59 evo-x2 gatus[2300715]: 2026/11/29 12:28:59 [watchdog.handleAlertsToTrigger] Failed to send an alert for endpoint with key=monitoring_memory-emergency-guard: Post "http://localhost:8088/api/ingest": context deadline exceeded (Client.Timeout exceeded while awaiting headers)
Nov 29 12:29:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:29:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:30:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:30:45 evo-x2 gatus[2300715]: 2026/11/29 12:30:45 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Nov 29 12:30:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:31:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:32:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:32:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:33:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:33:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:34:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:34:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:35:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:35:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:36:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:36:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:37:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:37:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:38:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:39:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:40:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:40:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:41:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:41:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:42:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:42:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:43:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:43:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:44:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:44:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:44:48 evo-x2 88mxaf1ihj9cgs722wy31m5993z6gipv-monitor365-start[2925307]:   2026-11-29T11:44:48.120063Z  WARN  New scheduled job detected, identifier: memory-emergency-guard.timer, source: systemd_timer
Nov 29 12:45:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:45:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:46:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:46:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:47:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:47:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:48:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:48:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:49:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:49:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:50:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:50:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:51:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:51:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:52:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:52:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:53:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:53:12 evo-x2 systemnix-deploy-tail[886661]: ✗ memory-emergency-guard tripped inside the last 60 min (1539s ago, read from /var/lib/memory-emergency-guard/last-trip) — episodic IO-storm window (freeze #5 class)
Nov 29 12:53:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:54:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:54:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:55:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:55:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:56:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:56:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:57:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:57:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:58:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:58:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:59:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 12:59:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:00:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:00:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:01:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:01:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:02:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:02:10 evo-x2 systemnix-deploy-tail[1408246]: ✗ memory-emergency-guard tripped inside the last 60 min (2077s ago, read from /var/lib/memory-emergency-guard/last-trip) — episodic IO-storm window (freeze #5 class)
Nov 29 13:02:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:03:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:03:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:04:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:04:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:05:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:05:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:06:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:06:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:07:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:07:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:08:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:08:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:09:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:09:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:10:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:10:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:11:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:11:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:12:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:12:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:13:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:13:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:14:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:14:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:15:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:15:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:16:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:16:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:17:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:17:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:18:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:18:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:19:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:19:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:20:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:20:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:21:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:21:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:22:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:22:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:23:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:23:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:24:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:24:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:25:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:25:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:26:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:26:31 evo-x2 btrfs-gc-admission[2283656]: REFUSE: nix-build-cleanup — memory-emergency-guard tripped 58 min ago (window 60 min).
Nov 29 13:26:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:27:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:27:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:28:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:28:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:29:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:29:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:30:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:30:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:31:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:31:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:32:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:32:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:33:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:33:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:34:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:34:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:35:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:35:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:36:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:36:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:36:49 evo-x2 systemd[4476]: Started [systemd-run] /nix/store/a1aclwsp1h91yrha9m2m1y3iisb532si-libnotify-0.8.9/bin/notify-send -u normal -t 30000 "SEV1: MEMORY GUARD DEAD; IO-PAUSE DISARMED" "memory-emergency-guard metrics are missing/stale (-1s old). The automated freeze protection is DOWN. systemctl status memory-emergency-guard | memory-emergency-guard zone-6 IO-PAUSE matched NO pausable tree 5 trips in a row — the storm writer is outside every ioPause.cgroupPattern and the guard CANNOT shed IO. Extend the patterns to the attributed writer (journalctl -u memory-emergency-guard | grep 'IO-PAUSE').".
Nov 29 13:36:57 evo-x2 systemd[4476]: Started [systemd-run] /nix/store/a1aclwsp1h91yrha9m2m1y3iisb532si-libnotify-0.8.9/bin/notify-send -u normal -t 30000 "SEV1: IO-PAUSE DISARMED" "memory-emergency-guard zone-6 IO-PAUSE matched NO pausable tree 5 trips in a row — the storm writer is outside every ioPause.cgroupPattern and the guard CANNOT shed IO. Extend the patterns to the attributed writer (journalctl -u memory-emergency-guard | grep 'IO-PAUSE').".
Nov 29 13:37:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:37:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:38:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:38:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:39:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:39:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:40:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:40:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:41:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:41:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:42:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:42:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:43:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:43:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:44:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:44:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:45:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:45:45 evo-x2 gatus[2300715]: 2026/11/29 13:45:45 [watchdog.monitorEndpoint] Canceling current execution of group=Monitoring; endpoint=Memory Emergency Guard; key=monitoring_memory-emergency-guard
Nov 29 13:45:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:46:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:46:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:47:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:47:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:48:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:48:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:49:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:49:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:50:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:50:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:51:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:51:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:52:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:52:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:53:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:53:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:54:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:54:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:55:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:55:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:56:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:56:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:57:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:57:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:58:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:58:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:59:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:59:54 evo-x2 memory-emergency-guard-check[3365676]: MEMORY EMERGENCY IO-TOP (trip #13927, zone 6, 3s sample): system.slice @549MB/s [slice], system.slice/system-btrfs\x2dscrub.slice @157MB/s [slice], system.slice/system-btrfs\x2dscrub.slice/btrfs-scrub@mnt-pool.service @151MB/s [no pattern], system.slice/inboxclean-canary-metrics.service @105MB/s [no pattern], system.slice/signoz-evaluator-deadman.service @57MB/s [no pattern], system.slice/mail-relay-verdicts.service @53MB/s [no pattern]
Nov 29 13:59:54 evo-x2 memory-emergency-guard-check[3365676]: MEMORY EMERGENCY IO-PAUSE (trip #13927, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (27 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @549MB/s [slice], system.slice/system-btrfs\x2dscrub.slice @157MB/s [slice], system.slice/system-btrfs\x2dscrub.slice/btrfs-scrub@mnt-pool.service @151MB/s [no pattern], system.slice/inboxclean-canary-metrics.service @105MB/s [no pattern], system.slice/signoz-evaluator-deadman.service @57MB/s [no pattern], system.slice/mail-relay-verdicts.service @53MB/s [no pattern])
Nov 29 13:59:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 13:59:54 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.092s CPU time over 3.957s wall clock time, 25.8M memory peak, 84K read from disk, 224K written to disk.
Nov 29 14:00:20 evo-x2 memory-emergency-guard-check[3391443]: MEMORY EMERGENCY still active (I/O PSI some avg60=50.91% sustained (max disk busy 100.0%, MemAvailable=49.1% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Nov 29 14:00:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:00:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:01:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:02:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:02:40 evo-x2 memory-emergency-guard-check[3439845]: MEMORY EMERGENCY IO-TOP (trip #13928, zone 6, 3s sample): system.slice @305MB/s [slice], system.slice/system-btrfs\x2dscrub.slice @193MB/s [slice], system.slice/system-btrfs\x2dscrub.slice/btrfs-scrub@mnt-pool.service @189MB/s [no pattern], system.slice/overview.service @56MB/s [no pattern], system.slice/dnsblockd.service @17MB/s [no pattern], system.slice/nix-daemon.service @11MB/s [pattern]
Nov 29 14:02:40 evo-x2 memory-emergency-guard-check[3439845]: MEMORY EMERGENCY IO-PAUSE (trip #13928, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (20 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @305MB/s [slice], system.slice/system-btrfs\x2dscrub.slice @193MB/s [slice], system.slice/system-btrfs\x2dscrub.slice/btrfs-scrub@mnt-pool.service @189MB/s [no pattern], system.slice/overview.service @56MB/s [no pattern], system.slice/dnsblockd.service @17MB/s [no pattern], system.slice/nix-daemon.service @11MB/s [pattern])
Nov 29 14:02:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:02:40 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.216s CPU time over 5.026s wall clock time, 24.5M memory peak, 112K read from disk, 184K written to disk.
Nov 29 14:03:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:03:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:04:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:04:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:05:10 evo-x2 gatus[2965689]: 2026/11/29 14:05:10 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Nov 29 14:05:10 evo-x2 gatus[2965689]: 2026/11/29 14:05:10 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Nov 29 14:05:10 evo-x2 memory-emergency-guard-check[3505494]: MEMORY EMERGENCY IO-TOP (trip #13929, zone 6, 3s sample): system.slice @495MB/s [slice], system.slice/system-btrfs\x2dscrub.slice @323MB/s [slice], system.slice/system-btrfs\x2dscrub.slice/btrfs-scrub@mnt-pool.service @314MB/s [no pattern], system.slice/dnsblockd.service @127MB/s [no pattern], user.slice/user-1000.slice @56MB/s [slice], user.slice @56MB/s [slice]
Nov 29 14:05:10 evo-x2 memory-emergency-guard-check[3505494]: MEMORY EMERGENCY IO-PAUSE (trip #13929, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (17 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @495MB/s [slice], system.slice/system-btrfs\x2dscrub.slice @323MB/s [slice], system.slice/system-btrfs\x2dscrub.slice/btrfs-scrub@mnt-pool.service @314MB/s [no pattern], system.slice/dnsblockd.service @127MB/s [no pattern], user.slice/user-1000.slice @56MB/s [slice], user.slice @56MB/s [slice])
Nov 29 14:05:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:05:10 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.719s CPU time over 5.025s wall clock time, 24.8M memory peak, 232K written to disk.
Nov 29 14:05:20 evo-x2 gatus[2965689]: 2026/11/29 14:05:20 [watchdog.handleAlertsToTrigger] Failed to send an alert for endpoint with key=monitoring_memory-emergency-guard: Post "http://localhost:8088/api/ingest": context deadline exceeded (Client.Timeout exceeded while awaiting headers)
Nov 29 14:05:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:06:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:06:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:07:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:07:10 evo-x2 gatus[2965689]: 2026/11/29 14:07:10 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Nov 29 14:07:40 evo-x2 memory-emergency-guard-check[3587250]: sort: fflush failed: 'standard output': Broken pipe
Nov 29 14:07:40 evo-x2 memory-emergency-guard-check[3587250]: sort: write error
Nov 29 14:07:40 evo-x2 memory-emergency-guard-check[3576635]: MEMORY EMERGENCY IO-TOP (trip #13930, zone 6, 3s sample): system.slice @619MB/s [slice], system.slice/system-btrfs\x2dscrub.slice @253MB/s [slice], system.slice/system-btrfs\x2dscrub.slice/btrfs-scrub@mnt-pool.service @249MB/s [no pattern], system.slice/overview.service @183MB/s [no pattern], system.slice/dnsblockd.service @5MB/s [no pattern], system.slice/clickhouse.service @3MB/s [no pattern]
Nov 29 14:07:40 evo-x2 memory-emergency-guard-check[3576635]: MEMORY EMERGENCY IO-PAUSE (trip #13930, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (18 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @619MB/s [slice], system.slice/system-btrfs\x2dscrub.slice @253MB/s [slice], system.slice/system-btrfs\x2dscrub.slice/btrfs-scrub@mnt-pool.service @249MB/s [no pattern], system.slice/overview.service @183MB/s [no pattern], system.slice/dnsblockd.service @5MB/s [no pattern], system.slice/clickhouse.service @3MB/s [no pattern])
Nov 29 14:07:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:07:40 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.659s CPU time over 4.235s wall clock time, 23.5M memory peak, 612K read from disk, 216K written to disk.
Nov 29 14:08:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:08:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:09:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:09:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:10:15 evo-x2 memory-emergency-guard-check[3701774]: MEMORY EMERGENCY IO-TOP (trip #13931, zone 6, 3s sample): system.slice @331MB/s [slice], system.slice/system-btrfs\x2dscrub.slice @274MB/s [slice], system.slice/system-btrfs\x2dscrub.slice/btrfs-scrub@mnt-pool.service @265MB/s [no pattern], system.slice/buildcache-gc.service @12MB/s [no pattern], system.slice/monitor365-server.service @10MB/s [pattern], system.slice/llama-chat.service @9MB/s [pattern]
Nov 29 14:10:15 evo-x2 memory-emergency-guard-check[3701774]: MEMORY EMERGENCY IO-PAUSE (trip #13931, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (17 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @331MB/s [slice], system.slice/system-btrfs\x2dscrub.slice @274MB/s [slice], system.slice/system-btrfs\x2dscrub.slice/btrfs-scrub@mnt-pool.service @265MB/s [no pattern], system.slice/buildcache-gc.service @12MB/s [no pattern], system.slice/monitor365-server.service @10MB/s [pattern], system.slice/llama-chat.service @9MB/s [pattern])
Nov 29 14:10:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:10:15 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.657s CPU time over 3.801s wall clock time, 24.7M memory peak, 56K read from disk, 216K written to disk.
Nov 29 14:10:41 evo-x2 memory-emergency-guard-check[3722196]: MEMORY EMERGENCY still active (I/O PSI some avg60=63.89% sustained (max disk busy 100.0%, MemAvailable=46.7% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Nov 29 14:10:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:11:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:11:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:12:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:12:53 evo-x2 memory-emergency-guard-check[3787052]: MEMORY EMERGENCY IO-TOP (trip #13932, zone 6): cgroup walk unavailable (empty result or 5s timeout): nobody is paused on missing evidence
Nov 29 14:12:54 evo-x2 memory-emergency-guard-check[3787052]: MEMORY EMERGENCY IO-PAUSE (trip #13932, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (cgroup walk unavailable, nobody is paused on missing evidence)
Nov 29 14:12:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:12:54 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.114s CPU time over 3.500s wall clock time, 23.6M memory peak, 248K written to disk.
Nov 29 14:13:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:13:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:14:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:14:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:15:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:15:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Nov 29 14:16:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
```

## THERMAL THROTTLE lines

```
Nov 28 10:54:14 evo-x2 thermal-pstate-guard-check[131579]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 11:04:01 evo-x2 thermal-pstate-guard-check[460564]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=65C(hi:95/lo:80)
Nov 28 11:04:21 evo-x2 thermal-pstate-guard-check[471445]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 11:10:22 evo-x2 thermal-pstate-guard-check[720378]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=65C(hi:95/lo:80)
Nov 28 11:10:42 evo-x2 thermal-pstate-guard-check[730017]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 11:16:44 evo-x2 thermal-pstate-guard-check[1010856]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=74C(hi:95/lo:80)
Nov 28 11:17:03 evo-x2 thermal-pstate-guard-check[1030980]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 11:39:43 evo-x2 thermal-pstate-guard-check[2095267]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=66C(hi:95/lo:80)
Nov 28 11:40:03 evo-x2 thermal-pstate-guard-check[2102969]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 11:46:20 evo-x2 thermal-pstate-guard-check[2290550]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=61C(hi:95/lo:80)
Nov 28 11:46:39 evo-x2 thermal-pstate-guard-check[2307939]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 28 11:52:52 evo-x2 thermal-pstate-guard-check[2541275]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=59C(hi:95/lo:80)
Nov 28 11:53:12 evo-x2 thermal-pstate-guard-check[2560831]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Nov 28 11:59:23 evo-x2 thermal-pstate-guard-check[2822619]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=72C(hi:95/lo:80)
Nov 28 11:59:53 evo-x2 thermal-pstate-guard-check[2839632]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 28 12:06:02 evo-x2 thermal-pstate-guard-check[3056773]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=54C(hi:95/lo:80)
Nov 28 12:07:14 evo-x2 thermal-pstate-guard-check[3095633]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 28 12:14:13 evo-x2 thermal-pstate-guard-check[3335096]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=61C(hi:95/lo:80)
Nov 28 12:14:32 evo-x2 thermal-pstate-guard-check[3342152]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 12:20:46 evo-x2 thermal-pstate-guard-check[3537859]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=58C(hi:95/lo:80)
Nov 28 12:21:08 evo-x2 thermal-pstate-guard-check[3546224]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 28 12:27:51 evo-x2 thermal-pstate-guard-check[3795955]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=60C(hi:95/lo:80)
Nov 28 12:28:52 evo-x2 thermal-pstate-guard-check[3831177]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 28 12:49:15 evo-x2 thermal-pstate-guard-check[61075]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=51C(hi:95/lo:80)
Nov 28 12:54:41 evo-x2 thermal-pstate-guard-check[159755]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Nov 28 13:27:57 evo-x2 thermal-pstate-guard-check[1261798]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=61C(hi:95/lo:80)
Nov 28 13:30:22 evo-x2 thermal-pstate-guard-check[1474717]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 13:46:52 evo-x2 thermal-pstate-guard-check[2500297]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=70C(hi:95/lo:80)
Nov 28 13:47:12 evo-x2 thermal-pstate-guard-check[2518182]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 28 13:53:59 evo-x2 thermal-pstate-guard-check[2914142]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=72C(hi:95/lo:80)
Nov 28 13:54:19 evo-x2 thermal-pstate-guard-check[2941012]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 14:06:42 evo-x2 thermal-pstate-guard-check[3390850]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=67C(hi:95/lo:80)
Nov 28 14:07:12 evo-x2 thermal-pstate-guard-check[3405219]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 28 14:13:38 evo-x2 thermal-pstate-guard-check[3575584]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=63C(hi:95/lo:80)
Nov 28 14:14:18 evo-x2 thermal-pstate-guard-check[3611028]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 28 14:20:41 evo-x2 thermal-pstate-guard-check[3774454]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=61C(hi:95/lo:80)
Nov 28 14:21:01 evo-x2 thermal-pstate-guard-check[3782716]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 14:27:18 evo-x2 thermal-pstate-guard-check[3943878]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=59C(hi:95/lo:80)
Nov 28 14:27:43 evo-x2 thermal-pstate-guard-check[3953957]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 14:35:07 evo-x2 thermal-pstate-guard-check[100770]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=65C(hi:95/lo:80)
Nov 28 14:35:27 evo-x2 thermal-pstate-guard-check[107217]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 28 14:41:43 evo-x2 thermal-pstate-guard-check[289072]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=65C(hi:95/lo:80)
Nov 28 14:42:03 evo-x2 thermal-pstate-guard-check[297522]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 15:24:09 evo-x2 thermal-pstate-guard-check[2327738]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=66C(hi:95/lo:80)
Nov 28 15:24:30 evo-x2 thermal-pstate-guard-check[2333376]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 15:30:46 evo-x2 thermal-pstate-guard-check[2610799]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=76C(hi:95/lo:80)
Nov 28 15:31:05 evo-x2 thermal-pstate-guard-check[2632570]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Nov 28 15:46:27 evo-x2 thermal-pstate-guard-check[3392757]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=67C(hi:95/lo:80)
Nov 28 15:46:47 evo-x2 thermal-pstate-guard-check[3406000]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Nov 28 16:09:37 evo-x2 thermal-pstate-guard-check[246196]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=78C(hi:95/lo:80)
Nov 28 16:09:57 evo-x2 thermal-pstate-guard-check[253272]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Nov 28 16:25:10 evo-x2 thermal-pstate-guard-check[995782]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=65C(hi:95/lo:80)
Nov 28 16:25:30 evo-x2 thermal-pstate-guard-check[1018413]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Nov 28 16:31:32 evo-x2 thermal-pstate-guard-check[1377612]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=65C(hi:95/lo:80)
Nov 28 16:31:52 evo-x2 thermal-pstate-guard-check[1403733]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 16:38:14 evo-x2 thermal-pstate-guard-check[1736523]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=69C(hi:95/lo:80)
Nov 28 16:38:33 evo-x2 thermal-pstate-guard-check[1754965]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Nov 28 16:45:03 evo-x2 thermal-pstate-guard-check[2134857]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=66C(hi:95/lo:80)
Nov 28 16:45:23 evo-x2 thermal-pstate-guard-check[2144690]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 28 16:51:35 evo-x2 thermal-pstate-guard-check[2362471]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=56C(hi:95/lo:80)
Nov 28 16:51:54 evo-x2 thermal-pstate-guard-check[2370334]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Nov 28 16:57:59 evo-x2 thermal-pstate-guard-check[2597081]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=75C(hi:95/lo:80)
Nov 28 17:01:09 evo-x2 thermal-pstate-guard-check[2806391]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Nov 28 17:10:33 evo-x2 thermal-pstate-guard-check[3191396]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=75C(hi:95/lo:80)
Nov 28 17:10:52 evo-x2 thermal-pstate-guard-check[3201629]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 28 17:18:06 evo-x2 thermal-pstate-guard-check[3518851]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=73C(hi:95/lo:80)
Nov 28 17:18:36 evo-x2 thermal-pstate-guard-check[3539684]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 28 17:24:57 evo-x2 thermal-pstate-guard-check[3754700]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=61C(hi:95/lo:80)
Nov 28 17:25:17 evo-x2 thermal-pstate-guard-check[3759738]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Nov 28 17:31:28 evo-x2 thermal-pstate-guard-check[3938871]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=57C(hi:95/lo:80)
Nov 28 17:31:48 evo-x2 thermal-pstate-guard-check[3944768]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 17:37:54 evo-x2 thermal-pstate-guard-check[4138086]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=69C(hi:95/lo:80)
Nov 28 17:39:35 evo-x2 thermal-pstate-guard-check[67156]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 17:45:48 evo-x2 thermal-pstate-guard-check[244399]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=52C(hi:95/lo:80)
Nov 28 17:46:09 evo-x2 thermal-pstate-guard-check[255038]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 28 17:52:49 evo-x2 thermal-pstate-guard-check[494114]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=46C(hi:95/lo:80)
Nov 28 17:54:11 evo-x2 thermal-pstate-guard-check[518742]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Nov 28 18:08:59 evo-x2 thermal-pstate-guard-check[814075]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=50C(hi:95/lo:80)
Nov 28 18:13:57 evo-x2 thermal-pstate-guard-check[904558]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Nov 28 18:29:10 evo-x2 thermal-pstate-guard-check[1208382]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=47C(hi:95/lo:80)
Nov 28 18:33:43 evo-x2 thermal-pstate-guard-check[1298802]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Nov 28 18:48:49 evo-x2 thermal-pstate-guard-check[1584810]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=50C(hi:95/lo:80)
Nov 28 18:53:47 evo-x2 thermal-pstate-guard-check[1677482]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Nov 28 19:06:48 evo-x2 thermal-pstate-guard-check[2299946]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=73C(hi:95/lo:80)
Nov 28 19:07:22 evo-x2 thermal-pstate-guard-check[2325444]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 19:22:13 evo-x2 thermal-pstate-guard-check[3126987]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=79C(hi:95/lo:80)
Nov 28 19:23:27 evo-x2 thermal-pstate-guard-check[3185820]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 19:29:49 evo-x2 thermal-pstate-guard-check[3415716]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=72C(hi:95/lo:80)
Nov 28 19:30:09 evo-x2 thermal-pstate-guard-check[3428723]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Nov 28 19:58:04 evo-x2 thermal-pstate-guard-check[723796]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=71C(hi:95/lo:80)
Nov 28 20:01:26 evo-x2 thermal-pstate-guard-check[941744]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 20:19:00 evo-x2 thermal-pstate-guard-check[1739259]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=70C(hi:95/lo:80)
Nov 28 20:20:23 evo-x2 thermal-pstate-guard-check[1791545]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 28 20:40:13 evo-x2 thermal-pstate-guard-check[2777955]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=63C(hi:95/lo:80)
Nov 28 20:40:34 evo-x2 thermal-pstate-guard-check[2794164]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Nov 28 20:46:50 evo-x2 thermal-pstate-guard-check[2944021]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=44C(hi:95/lo:80)
Nov 29 00:14:25 evo-x2 thermal-pstate-guard-check[1898814]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Nov 29 00:24:37 evo-x2 thermal-pstate-guard-check[2084736]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=50C(hi:95/lo:80)
Nov 29 00:28:48 evo-x2 thermal-pstate-guard-check[2172073]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 29 00:35:49 evo-x2 thermal-pstate-guard-check[2324139]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=47C(hi:95/lo:80)
Nov 29 00:48:49 evo-x2 thermal-pstate-guard-check[2689111]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 29 00:58:50 evo-x2 thermal-pstate-guard-check[2889657]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=48C(hi:95/lo:80)
Nov 29 01:15:00 evo-x2 thermal-pstate-guard-check[3422621]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Nov 29 01:29:44 evo-x2 thermal-pstate-guard-check[3756984]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=45C(hi:95/lo:80)
Nov 29 02:09:09 evo-x2 thermal-pstate-guard-check[557710]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Nov 29 02:18:55 evo-x2 thermal-pstate-guard-check[799293]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=51C(hi:95/lo:80)
Nov 29 02:33:47 evo-x2 thermal-pstate-guard-check[1089711]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 29 02:54:08 evo-x2 thermal-pstate-guard-check[1655179]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=53C(hi:95/lo:80)
Nov 29 02:54:38 evo-x2 thermal-pstate-guard-check[1663579]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 29 03:08:09 evo-x2 thermal-pstate-guard-check[1965685]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=42C(hi:95/lo:80)
Nov 29 03:09:09 evo-x2 thermal-pstate-guard-check[1984858]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Nov 29 03:19:23 evo-x2 thermal-pstate-guard-check[2185075]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=52C(hi:95/lo:80)
Nov 29 03:23:45 evo-x2 thermal-pstate-guard-check[2378547]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Nov 29 03:32:47 evo-x2 thermal-pstate-guard-check[2681157]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=45C(hi:95/lo:80)
Nov 29 03:33:47 evo-x2 thermal-pstate-guard-check[2701354]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Nov 29 03:43:41 evo-x2 thermal-pstate-guard-check[2889474]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=45C(hi:95/lo:80)
Nov 29 03:53:54 evo-x2 thermal-pstate-guard-check[3099682]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 29 04:04:28 evo-x2 thermal-pstate-guard-check[3409448]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=53C(hi:95/lo:80)
Nov 29 04:04:47 evo-x2 thermal-pstate-guard-check[3416252]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Nov 29 04:14:19 evo-x2 thermal-pstate-guard-check[3650135]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=49C(hi:95/lo:80)
Nov 29 04:18:50 evo-x2 thermal-pstate-guard-check[3753965]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Nov 29 04:34:15 evo-x2 thermal-pstate-guard-check[208224]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=59C(hi:95/lo:80)
Nov 29 04:34:34 evo-x2 thermal-pstate-guard-check[213504]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 29 04:40:47 evo-x2 thermal-pstate-guard-check[465312]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=66C(hi:95/lo:80)
Nov 29 04:41:07 evo-x2 thermal-pstate-guard-check[480744]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 29 05:49:17 evo-x2 thermal-pstate-guard-check[153223]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=76C(hi:95/lo:80)
Nov 29 06:13:05 evo-x2 thermal-pstate-guard-check[1100749]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Nov 29 08:41:32 evo-x2 thermal-pstate-guard-check[2415800]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=60C(hi:95/lo:80)
Nov 29 08:42:46 evo-x2 thermal-pstate-guard-check[2453695]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 29 08:55:57 evo-x2 thermal-pstate-guard-check[3112973]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=73C(hi:95/lo:80)
Nov 29 08:56:47 evo-x2 thermal-pstate-guard-check[3181792]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Nov 29 09:09:45 evo-x2 thermal-pstate-guard-check[3627231]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=73C(hi:95/lo:80)
Nov 29 09:11:59 evo-x2 thermal-pstate-guard-check[3678614]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Nov 29 09:19:46 evo-x2 thermal-pstate-guard-check[3908357]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=66C(hi:95/lo:80)
Nov 29 09:24:06 evo-x2 thermal-pstate-guard-check[4056094]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 29 09:34:17 evo-x2 thermal-pstate-guard-check[56160]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=56C(hi:95/lo:80)
Nov 29 09:34:37 evo-x2 thermal-pstate-guard-check[62898]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 29 09:46:51 evo-x2 thermal-pstate-guard-check[436049]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=63C(hi:95/lo:80)
Nov 29 09:47:42 evo-x2 thermal-pstate-guard-check[461614]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 29 09:54:57 evo-x2 thermal-pstate-guard-check[747091]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=66C(hi:95/lo:80)
Nov 29 09:55:37 evo-x2 thermal-pstate-guard-check[780129]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Nov 29 10:04:05 evo-x2 thermal-pstate-guard-check[997523]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=62C(hi:95/lo:80)
Nov 29 10:04:25 evo-x2 thermal-pstate-guard-check[1004447]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Nov 29 10:12:32 evo-x2 thermal-pstate-guard-check[1197963]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=63C(hi:95/lo:80)
Nov 29 10:16:57 evo-x2 thermal-pstate-guard-check[1461625]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Nov 29 11:50:13 evo-x2 thermal-pstate-guard-check[1777529]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=74C(hi:95/lo:80)
Nov 29 11:50:33 evo-x2 thermal-pstate-guard-check[1794674]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Nov 29 12:01:42 evo-x2 thermal-pstate-guard-check[2385868]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=74C(hi:95/lo:80)
Nov 29 12:02:02 evo-x2 thermal-pstate-guard-check[2409669]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Nov 29 12:35:18 evo-x2 thermal-pstate-guard-check[4151098]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=72C(hi:95/lo:80)
Nov 29 12:36:00 evo-x2 thermal-pstate-guard-check[663]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Nov 29 14:03:46 evo-x2 thermal-pstate-guard-check[3479054]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=48C(hi:95/lo:80)
Nov 29 14:06:46 evo-x2 thermal-pstate-guard-check[3549496]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Nov 29 14:16:21 evo-x2 thermal-pstate-guard-check[3886227]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=54C(hi:95/lo:80)
```

## Kernel panic/BUG/oops lines

```
```

## pstore (EFI) crash dump and kdump capture line (read from the next boot)

systemd-pstore.service archives the EFI pstore dump of a panic at the start of the boot AFTER the crash, so this section reads the NEXT boot, not this one. With a crash image loaded the surviving dump is often the log of the CAPTURE kernel (512 MiB kernel: "N pages RAM" below 2000000), not of the main kernel: the token says whose log it is (decoded by scripts/lib/pstore-records.sh).
Records: journalctl -b <next boot> -o json SYSLOG_IDENTIFIER=systemd-pstore, the validated unprivileged selector (on systemd 262 _SYSTEMD_UNIT=systemd-pstore.service and _COMM=systemd-pstore match nothing; /var/lib/systemd/pstore and /var/crash are root-only).
kdump: the journal of the 10 min after the cut, matched on the two lines kdump-save.service prints ("kdump-save: wrote /var/crash/" = saved, "kdump-save: vmcore-dmesg FAILED" = failed; modules/nixos/services/_kdump-capture-units.nix).
An empty read is never evidence: records=0 means "that boot archived no dump", never "no crash".
Next boot: 40396d10b1fa4e7eac2e04c4ff80a210
token=main-kernel-panic-captured
kernel=main
basis=uptime
records=15
lines=283
pages_ram=
max_uptime_s=99046
min_kb=
deadlocked=0
panic_lines=1
kinds=Panic#1
epochs=1795958206
bytes=24846
part_range=15..1
gaps=
journal_entries=15
archive_hits=0
fetch=ok

Records (15; dump order, highest part first: Part1 holds the newest lines):

```
- record=Panic#1 Part15 archive=1795958206/001/dmesg-efi_pstore-179595820615001 bytes=1636 first-line: <30>[   85.967201] systemd[1]: Starting File System Check on /dev/disk/by-uuid/4F53-C156...
- record=Panic#1 Part14 archive=1795958206/001/dmesg-efi_pstore-179595820614001 bytes=1631 first-line: <29>[   86.813464] systemd[1]: home-lars-.cache-go\x2dbuild.automount: Directory /home/lars/.cache/go-build to mount over is not empty, mounting anyway.
- record=Panic#1 Part13 archive=1795958206/001/dmesg-efi_pstore-179595820613001 bytes=1670 first-line: <30>[   86.892626] systemd[1]: First Boot Complete skipped, unmet condition check ConditionFirstBoot=yes
- record=Panic#1 Part12 archive=1795958206/001/dmesg-efi_pstore-179595820612001 bytes=1618 first-line: <6>[   88.230498] Bluetooth: BNEP (Ethernet Emulation) ver 1.3
- record=Panic#1 Part11 archive=1795958206/001/dmesg-efi_pstore-179595820611001 bytes=1653 first-line: <46>[15062.405514] systemd-journald[1127]: Under memory pressure, flushing caches.
- record=Panic#1 Part10 archive=1795958206/001/dmesg-efi_pstore-179595820610001 bytes=1667 first-line: <29>[20259.934739] systemd[1]: /etc/systemd/system/cups.socket:5: ListenStream= references a path below legacy directory /var/run/, updating /var/run/cups/cups.sock → /run/cups/cups.sock; please upd...
- record=Panic#1 Part9 archive=1795958206/001/dmesg-efi_pstore-179595820609001 bytes=1639 first-line: <28>[20270.907381] systemd[1]: nix-daemon.service: This usually indicates unclean termination of a previous run, or service implementation deficiencies.
- record=Panic#1 Part8 archive=1795958206/001/dmesg-efi_pstore-179595820608001 bytes=1643 first-line: <29>[20270.992424] systemd[1]: systemd-udevd.service: Consumed 2.351s CPU time over 5h 37min 39.548s wall clock time, 82.5M memory peak, 11.1M memory swap peak, 50.8M read from disk, 19.3M written to ...
- record=Panic#1 Part7 archive=1795958206/001/dmesg-efi_pstore-179595820607001 bytes=1686 first-line: <6>[32298.387819] usb 3-1: Product: MC001
- record=Panic#1 Part6 archive=1795958206/001/dmesg-efi_pstore-179595820606001 bytes=1676 first-line: <6>[66821.053372] input: SEMICO   USB Gaming Keyboard  System Control as /devices/pci0000:00/0000:00:08.3/0000:c8:00.0/usb3/3-2/3-2:1.1/0003:1A2C:4852.000B/input/input33
- record=Panic#1 Part5 archive=1795958206/001/dmesg-efi_pstore-179595820605001 bytes=1675 first-line: <6>[82422.630200] usb 3-1: USB disconnect, device number 9
- record=Panic#1 Part4 archive=1795958206/001/dmesg-efi_pstore-179595820604001 bytes=1687 first-line: <46>[93375.981317] systemd-journald[937808]: Under memory pressure, flushing caches.
- record=Panic#1 Part3 archive=1795958206/001/dmesg-efi_pstore-179595820603001 bytes=1632 first-line: <29>[97192.543199] systemd[1]: /etc/systemd/system/cups.socket:5: ListenStream= references a path below legacy directory /var/run/, updating /var/run/cups/cups.sock → /run/cups/cups.sock; please upd...
- record=Panic#1 Part2 archive=1795958206/001/dmesg-efi_pstore-179595820602001 bytes=1644 first-line: <6>[99046.865895]  schedule+0x28/0xa0
- record=Panic#1 Part1 archive=1795958206/001/dmesg-efi_pstore-179595820601001 bytes=1689 first-line: <6>[99046.866116]  ? do_syscall_64+0x90/0x5f0
```

kdump: capture SAVED: kdump-save.service ran in the capture boot and wrote the dmesg of the crashed kernel under /var/crash (1 kdump-save journal line(s) in the 10 min after the cut, listed below; read the vmcore-dmesg.txt as root).

```
2026-11-29T14:17:03+01:00 evo-x2 kdump-save-start[968]: kdump-save: wrote /var/crash/20261129-141702/vmcore-dmesg.txt
```

## Remote log tail — ClickHouse death window (signoz_logs.distributed_logs_v2)

Death window per M22: [journal cut -> next boot], epoch-ns UTC. At a watchdog death the local journal loses its final ~30-90s to flush lag; when the OTel->ClickHouse pipeline is alive the remote tail is FRESHER than the journal cut (#36: newest row 5s before the cut), and when the collector died pre-death the pipeline is silently DARK (#37: 4h19m outage).
Window: 1795958194000000000 -> 1795958207000000000 epoch-ns UTC (2026-11-29 13:16:34 -> 2026-11-29 13:16:47 UTC)
Control window (positive control, 2026-11-26): 1795957594000000000 -> 1795958194000000000 epoch-ns UTC (2026-11-29 13:06:34 -> 2026-11-29 13:16:34 UTC), the 600 s before the cut; the verdict below rests on BOTH windows, so 0 rows after the cut alone are never read as a dead pipeline.
Verdict: alive-behind. The pipeline was alive BEFORE the journal cut: the control window (the 600 s before the cut) holds 19172 row(s), newest 1795958182502491000 = 2026-11-29 13:16:22 UTC, 11 s before the cut. The death window holds 0 rows because the remote tail is BEHIND the journal cut, so the empty window is NOT evidence of a dead pipeline (until 2026-11-26 this state was reported as a dark pipeline). ClickHouse holds nothing newer than the cut: the final flush gap of the journal is NOT covered by the remote tail for this boot.

```
```
